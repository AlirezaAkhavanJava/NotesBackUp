


A transaction is a group of one or more SQL statements that the database guarantees will either all take effect or none will — there's no in-between state visible to anyone else. JDBC doesn't invent this; it just exposes the database's own transaction engine through `Connection.commit()` and `Connection.rollback()`. You've already seen these methods used — this lesson goes into what actually backs them: isolation levels, what can go wrong mid-transaction, and how to handle it correctly.

The textbook shorthand for what a transaction guarantees is **ACID**: Atomicity (all-or-nothing), Consistency (the database moves from one valid state to another), Isolation (concurrent transactions don't see each other's half-finished work), Durability (once committed, it survives a crash). JDBC's `commit`/`rollback` calls are how you, from Java, control the Atomicity boundary. Isolation is controlled separately — through the setting covered next — and Durability/Consistency are mostly the database engine's job, not something your JDBC code manages directly.

### Isolation levels: what "isolated" actually means

Two transactions running at the same time, touching overlapping rows, can interfere with each other in specific, well-defined ways. JDBC defines constants on `Connection` for the four standard isolation levels, each one closing off more of these interference patterns at the cost of more locking/contention:

```java
conn.setTransactionIsolation(Connection.TRANSACTION_READ_UNCOMMITTED); // weakest
conn.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);
conn.setTransactionIsolation(Connection.TRANSACTION_REPEATABLE_READ);
conn.setTransactionIsolation(Connection.TRANSACTION_SERIALIZABLE);     // strongest
```

The three interference patterns these levels protect against:

- **Dirty read** — transaction A reads a row that transaction B has changed but not yet committed. If B then rolls back, A read data that never actually existed.
- **Non-repeatable read** — A reads a row, B commits a change to that same row, A reads it again within the same transaction and gets a different value.
- **Phantom read** — A runs a query returning a set of rows, B commits a new row that matches A's query condition, A re-runs the same query and sees a row that wasn't there before.

|Level|Dirty read|Non-repeatable read|Phantom read|
|---|---|---|---|
|`READ_UNCOMMITTED`|possible|possible|possible|
|`READ_COMMITTED`|prevented|possible|possible|
|`REPEATABLE_READ`|prevented|prevented|possible|
|`SERIALIZABLE`|prevented|prevented|prevented|

A connection's default isolation level comes from the database, not JDBC. **PostgreSQL defaults to `READ_COMMITTED`**, which is why it's the level you'll be working under unless you raise it explicitly. SQLite, because it serializes all writes behind a single database-wide lock, effectively behaves closer to `SERIALIZABLE` for write transactions regardless of what you request — raising the isolation level doesn't buy you much there the way it does on Postgres.

Call `setTransactionIsolation` _before_ starting the transaction's first statement — changing it mid-transaction is undefined/driver-dependent behavior, and most drivers will reject it outright.

### Handling failure during commit and rollback themselves

`commit()` and `rollback()` both throw `SQLException` — they are not guaranteed to succeed. A commit can fail (constraint violation deferred to commit time, lost connection mid-flush), and if it does, the transaction's fate is ambiguous from the client's point of view: the database may have committed anyway right before the connection dropped, or not at all. This is why a bare `try { ...; conn.commit(); } catch (SQLException e) { conn.rollback(); }` pattern has a subtle gap — if `commit()` itself threw because the connection died, `rollback()` on that same dead connection will also throw, masking the original error:

```java
try {
    doWork(conn);
    conn.commit();
} catch (SQLException e) {
    try {
        conn.rollback();
    } catch (SQLException rollbackEx) {
        // log both — don't let the rollback failure swallow the original cause
        e.addSuppressed(rollbackEx);
    }
    throw e;
}
```

`Throwable.addSuppressed` (standard since Java 7, not JDBC-specific) is the right tool here — it keeps both exceptions attached instead of losing one.

### Savepoints: partial rollback within one transaction

A savepoint marks a point inside an open transaction that you can roll back to without discarding everything before it — useful when one piece of a larger unit of work is allowed to fail independently:

```java
conn.setAutoCommit(false);
insertOrder(conn, order);

Savepoint beforeOptionalStep = conn.setSavepoint("beforeShippingLabel");
try {
    generateShippingLabel(conn, order);   // might fail — not critical to the order itself
} catch (SQLException e) {
    conn.rollback(beforeOptionalStep);    // undoes only the label step, order insert survives
}

conn.commit();   // commits the order, with or without the label
```

Two things worth knowing about savepoints: they only exist within the scope of one open transaction — `commit()` or `rollback()` with no argument releases all savepoints set since the transaction began — and `SERIALIZABLE`/`READ_UNCOMMITTED`-level support for savepoints varies by database, so check the driver docs if you're relying on them under a non-default isolation level. SQLite supports savepoints as a native concept (`SAVEPOINT`/`RELEASE` in its own SQL dialect) and the JDBC driver maps `Connection.setSavepoint()` onto that directly.

### Partial failure in batched statements

When you `executeBatch()` inside a transaction, a failure partway through doesn't necessarily stop cleanly — behavior differs by driver, and JDBC defines `BatchUpdateException` specifically for this case:

```java
try {
    int[] updateCounts = ps.executeBatch();
} catch (BatchUpdateException e) {
    int[] completed = e.getUpdateCounts();  // how many batch entries succeeded before the failure
    conn.rollback();                         // undo everything — batch success is all-or-nothing
                                              // only if you want atomicity across the whole batch
    throw e;
}
```

`getUpdateCounts()` on the exception tells you how far the batch got before failing — some drivers stop at the first error (`Statement.EXECUTE_FAILED` entries fill the rest), others keep going and report mixed results. Whether you treat a batch as "all must succeed" (call `rollback()`) or "take what succeeded" (call `commit()` anyway and inspect the counts) is an application decision JDBC doesn't make for you.

### The transaction/connection-pool interaction, restated precisely

One rule worth being explicit about, since it trips people up in pooled code: a transaction's lifetime cannot outlive the single physical `Connection` it was opened on. You cannot start a transaction on one borrowed connection, return it to the pool, borrow a _different_ connection later, and continue the same transaction — each `Connection` object from a pool may be a completely different physical database session. This is why transactional work in a pooled application always holds one connection open for the full duration of the unit of work (which is exactly what Spring's `@Transactional` does — it pins one connection to the current thread for the method's duration via `TransactionSynchronizationManager`, though the full mechanics of that are a separate lesson).

**Short summary of a related concept — distributed (XA) transactions:** everything above is a _local_ transaction — one connection, one database. When a single unit of work must span two different databases (or a database and a message queue) atomically, JDBC has a separate, more complex API (`javax.sql.XADataSource`, `XAConnection`, the two-phase commit protocol) built for exactly that. It's a different mechanism from what's covered here, not an extension of `Connection.commit()`, and it's rarely needed outside of enterprise integration scenarios — worth knowing it exists, not something to dig into unless you hit a concrete need for it.


[[Hibernate & JDBC]]