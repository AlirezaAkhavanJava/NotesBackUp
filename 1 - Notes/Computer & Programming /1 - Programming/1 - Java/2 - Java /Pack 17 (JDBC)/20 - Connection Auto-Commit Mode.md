

Auto-commit is a flag on every JDBC `Connection` that decides where transaction boundaries get drawn. When it's `true` (the JDBC-mandated default for every new connection), the driver wraps **each individual SQL statement** in its own implicit transaction and commits it the instant it finishes executing. You never see a transaction at all in your code — it's invisible, automatic, one statement in, one commit out. When it's `false`, that automatic wrapping stops, and a transaction stays open across however many statements you run until you explicitly call `commit()` or `rollback()`.

You touched this in the connection lifecycle lesson already — this is the deeper look at what the flag actually controls and why the default exists.

### What "commit" costs, mechanically

Every commit is a round trip to the database and, depending on the engine, a fsync-level durability guarantee — Postgres has to flush the relevant WAL (write-ahead log) records to disk before it can tell the client the commit succeeded. That's not free. With autocommit on, running 1,000 `INSERT`s means 1,000 separate commits, 1,000 separate durability flushes:

```java
// autocommit = true (default) — 1,000 round trips AND 1,000 fsyncs
for (int i = 0; i < 1000; i++) {
    PreparedStatement ps = conn.prepareStatement("INSERT INTO logs (msg) VALUES (?)");
    ps.setString(1, "entry " + i);
    ps.executeUpdate();   // commits immediately, every time
}
```

Turn autocommit off, batch the work, and commit once:

```java
conn.setAutoCommit(false);
PreparedStatement ps = conn.prepareStatement("INSERT INTO logs (msg) VALUES (?)");
for (int i = 0; i < 1000; i++) {
    ps.setString(1, "entry " + i);
    ps.addBatch();
}
ps.executeBatch();
conn.commit();          // one fsync for all 1,000 rows
conn.setAutoCommit(true); // restore default before returning connection to a pool
```

Same end result in the database, drastically fewer durability flushes. This is the main performance reason autocommit gets turned off deliberately for bulk work, independent of any correctness concern.

### Why the default is `true` at all

If autocommit defaulted to `false`, every `Connection` you ever opened would start a transaction that just sits there, open, holding whatever locks its first statement acquired, until someone remembers to commit or roll it back. For simple one-off queries — the overwhelming majority of JDBC usage — nobody wants to think about transaction management. Autocommit being `true` by default means "just run the statement and be done," which matches what a single `SELECT` or a single `UPDATE` usually needs.

The cost of this default is that it's _wrong_ the moment you need two or more statements to succeed or fail as a unit. Autocommit commits statement #1 the instant it finishes — there is no way to undo it afterward if statement #2 then fails. That's the entire reason `setAutoCommit(false)` exists: to turn off the per-statement boundary so you can draw your own.

```java
conn.setAutoCommit(false);
try {
    debitAccount(conn, fromId, amount);
    creditAccount(conn, toId, amount);
    conn.commit();
} catch (SQLException e) {
    conn.rollback();   // undoes BOTH — impossible under autocommit=true,
                        // since the debit would already be permanently committed
    throw e;
}
```

### What `setAutoCommit` actually does when you call it mid-session

Calling `setAutoCommit(false)` on a connection that currently has no open transaction simply starts one for you implicitly — the next statement you run becomes part of it. Calling `setAutoCommit(true)` on a connection that has an _open, uncommitted_ manual transaction is specified by JDBC to **commit that transaction first**, then switch the mode. This is a common source of surprise bugs: code that flips autocommit back on at the end of a method, assuming it's a no-op mode switch, is actually forcing a commit as a side effect.

```java
conn.setAutoCommit(false);
stmt.executeUpdate("UPDATE accounts SET balance = balance - 100 WHERE id = 1");
// no commit() called here...
conn.setAutoCommit(true);   // ...but this line commits it anyway, as a side effect
```

### DDL and autocommit

Whether DDL statements (`CREATE TABLE`, `ALTER TABLE`) participate in transactions at all is database-specific, not a JDBC guarantee. PostgreSQL supports **transactional DDL** — a `CREATE TABLE` inside a manual transaction can be rolled back like any other statement. Many other databases (MySQL historically, for instance) implicitly commit any open transaction the moment a DDL statement runs, regardless of your autocommit setting — DDL forces a commit point whether you asked for one or not. Since you work with Postgres and SQLite: Postgres gives you true transactional DDL; SQLite also supports it, but with its own locking model (a DDL statement takes a stronger lock on the whole database file during the transaction). The takeaway for portable code: never assume a schema change inside a transaction is safely reversible unless you know the specific database's behavior.

### Autocommit and pooled connections

This is the piece that connects straight back to your `DataSource`/HikariCP learning. A connection borrowed from a pool could have been left in _either_ autocommit state by whoever used it before you — unless the pool resets it. HikariCP does reset `autoCommit` to the pool-configured default (true, unless you've set `dataSource.autoCommit=false` in your Hikari config) every time a connection is returned via `close()`. That's exactly why relying on "I'll just leave autocommit off and remember to turn it on later" is fragile in pooled code — explicitly set the mode you need at the start of every borrowed connection's use, rather than assuming a prior state:

```java
try (Connection conn = dataSource.getConnection()) {
    conn.setAutoCommit(false);   // don't assume — set it explicitly every time
    // ... transactional work ...
    conn.commit();
}
```

### How this maps onto `@Transactional` in Spring

You haven't been taught `@Transactional` in depth yet, but it's worth naming the connection: when Spring manages a transaction for you, it is doing exactly the `setAutoCommit(false)` / `commit()` / `rollback()` dance shown above, on the connection borrowed for that method, automatically — tying it to method entry/exit and exception handling instead of you writing it by hand. The JDBC-level mechanics in this lesson are the ground floor that mechanism is built on.


[[Hibernate & JDBC]]