

You already have the surface-level picture of isolation from the transactions lesson — the four levels, and which of dirty/non-repeatable/phantom reads each one blocks. This lesson goes one layer deeper: _how_ a database actually enforces isolation under the hood, what that implementation choice means for your JDBC code in practice, and the anomalies and failure modes the simple four-level table doesn't show you.

### Two different ways to implement "isolation"

JDBC's isolation constants describe a _contract_ — what anomalies are and aren't allowed — but say nothing about mechanism. Databases implement that contract one of two ways:

- **Locking** — a transaction reading or writing a row takes a lock on it; other transactions needing a conflicting lock simply wait. This is how older/simpler engines and `SERIALIZABLE` in some databases work.
- **MVCC (Multi-Version Concurrency Control)** — the database keeps multiple versions of a row and gives each transaction a consistent _snapshot_ to read from, rather than making readers wait on writers. This is what **PostgreSQL** uses for everything from `READ_COMMITTED` upward.

This distinction matters to you directly: under MVCC, readers never block writers and writers never block readers (only writer-vs-writer on the same row contends). Under a pure locking model, a long-running read can hold up writes. Knowing Postgres is MVCC-based explains why, in practice, Postgres `SELECT`s rarely get stuck waiting — a very different experience than some other engines at the same isolation level.

### What `READ_COMMITTED` actually means on Postgres, mechanically

Postgres's default (`READ_COMMITTED`) works like this: **every individual statement** inside the transaction gets its own fresh snapshot of the database as of the moment that statement starts. So if another transaction commits a change between your transaction's first and second `SELECT`, the second `SELECT` sees it — this is exactly the non-repeatable read the level is defined to allow. It's not that Postgres "forgets" isolation partway through; each statement is deliberately re-snapshotted.

```java
conn.setAutoCommit(false);
conn.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);

ResultSet r1 = stmt.executeQuery("SELECT balance FROM accounts WHERE id = 1");
// ... another connection commits a change to account 1 here ...
ResultSet r2 = stmt.executeQuery("SELECT balance FROM accounts WHERE id = 1");
// r2 can show a different balance than r1 — expected under READ_COMMITTED
```

### What `REPEATABLE_READ` changes

Under `REPEATABLE_READ`, Postgres takes **one snapshot at the start of the transaction** and every statement in that transaction reads from that same snapshot, no matter what commits elsewhere in the meantime. Both queries above would now return the same balance. The trade-off: if your transaction then tries to _write_ a row that another transaction has concurrently modified and committed, Postgres won't silently let you overwrite based on stale data — it raises a serialization error instead (covered below), rather than quietly producing a lost update.

### Anomalies the basic three definitions don't cover

Two more concurrency problems exist that aren't "dirty/non-repeatable/phantom read," and they're exactly what `SERIALIZABLE` exists to close off:

- **Lost update** — transaction A reads a row, transaction B reads the same row, both compute a new value based on what they read, both write it back. Whichever commits second silently overwrites the first's change — not because anyone read dirty data, but because neither saw the other's write before computing. Classic example: two transactions both reading `balance = 100`, both independently deducting 30, both writing `balance = 70` — one deduction is lost entirely.
- **Write skew** — two transactions each read overlapping data, each makes a decision based on what they read, and each writes to a _different_ row — individually each write looks fine, but the combination violates a constraint that spanned both rows (e.g., "at least one doctor must be on call": two doctors each independently check that the other is still on call and both take themselves off, leaving none).

`REPEATABLE_READ` does not protect against write skew — that requires `SERIALIZABLE`.

### `SERIALIZABLE` on Postgres: SSI and the retry requirement

Postgres implements `SERIALIZABLE` using **Serializable Snapshot Isolation (SSI)** — rather than locking everything up front, it lets transactions proceed optimistically on snapshots and detects, at commit time, whether the actual interleaving that happened could have produced a result no serial (one-at-a-time) execution of those same transactions could produce. If it finds such a conflict, it aborts one of the transactions with a serialization failure — SQLState `40001`.

This has a concrete consequence for your Java code: **using `SERIALIZABLE` correctly on Postgres requires a retry loop**, because transaction failure under contention is an expected, routine outcome, not an exceptional one:

```java
int maxRetries = 3;
for (int attempt = 0; attempt < maxRetries; attempt++) {
    try (Connection conn = dataSource.getConnection()) {
        conn.setAutoCommit(false);
        conn.setTransactionIsolation(Connection.TRANSACTION_SERIALIZABLE);

        doTransferWork(conn);
        conn.commit();
        break;                               // success, stop retrying
    } catch (SQLException e) {
        if ("40001".equals(e.getSQLState()) && attempt < maxRetries - 1) {
            continue;                        // serialization failure — safe to retry from scratch
        }
        throw e;
    }
}
```

`SQLException.getSQLState()` is the standard, driver-independent way to check for this — don't parse the exception message, which is driver- and locale-specific. `40001` is the ANSI SQL standard code for "serialization failure" specifically so application code can catch it portably.

### The level you ask for isn't always the level you get

`setTransactionIsolation` is a _request_ — JDBC requires drivers to support `READ_COMMITTED` at minimum, but anything stronger is only honored if the specific database actually implements it. You can check what's actually supported before relying on it:

```java
DatabaseMetaData meta = conn.getMetaData();
boolean supportsSerializable =
    meta.supportsTransactionIsolationLevel(Connection.TRANSACTION_SERIALIZABLE);
```

And you can always read back what level a connection is _actually_ running at:

```java
int actual = conn.getTransactionIsolation();
```

This is worth checking rather than assuming, especially with SQLite: its JDBC driver reports `TRANSACTION_SERIALIZABLE` as the only level it truly honors, because SQLite's own locking model (one writer at a time, database-wide) makes weaker levels meaningless — requesting `READ_UNCOMMITTED` on SQLite is effectively a no-op that the driver may silently upgrade or ignore. SQLite's WAL (write-ahead log) journal mode changes the concurrency story further — it lets readers proceed without blocking on an in-progress writer — but that's a SQLite configuration setting (`PRAGMA journal_mode=WAL`), not something JDBC's isolation API controls or even knows about.

### Scope and timing rules, stated precisely

A few rules that are easy to get subtly wrong:

- **Set it before the transaction starts.** Calling `setTransactionIsolation` while a transaction is already in progress is undefined behavior per the JDBC spec — some drivers throw, some silently ignore it, some apply it only to the _next_ transaction. Always set it immediately after obtaining the connection, before the first statement.
- **It's a connection-level setting, not a statement-level one.** Every statement run on that connection, until changed, uses whatever level was last set.
- **Pooled connections don't reset isolation level by default the way they reset autocommit.** HikariCP resets autocommit on return to the pool, but the isolation level a previous borrower set can persist onto the next borrower unless you configure `dataSource.transactionIsolation` on the pool or set it explicitly yourself every time you borrow a connection. Relying on "whatever the last user left it at" is a real, easy-to-hit bug in pooled applications — treat isolation level the same way you treat autocommit: set it explicitly at the start of every unit of work that cares about it.

```java
try (Connection conn = dataSource.getConnection()) {
    conn.setTransactionIsolation(Connection.TRANSACTION_REPEATABLE_READ); // don't assume the pool's default is what you need
    conn.setAutoCommit(false);
    // ...
}
```

### `setReadOnly` is a hint, not an isolation level

`conn.setReadOnly(true)` is sometimes confused with a weaker isolation level — it isn't one. It's an optimization hint telling the driver/database "no writes are coming in this transaction," which some engines use to skip write-related bookkeeping (Postgres, for instance, can avoid assigning a transaction ID for a pure read-only transaction, which is cheaper). It has no defined effect on which anomalies are visible — isolation level and read-only-ness are two independent settings you can combine.


[[Hibernate & JDBC]]
