

A JDBC `Connection` represents one open session with a database — a live network socket (or local handle, for SQLite) that has state: a transaction in progress, an isolation level, autocommit mode, session-level settings. It's not a lightweight object you create and forget; it's a resource with a beginning, a middle, and an end, and mismanaging any of those three stages is where most "connection leak" and "why is my transaction half-committed" bugs come from.

This builds directly on the driver architecture you just learned: the lifecycle below is what happens to the object that `Driver.connect()` hands back.

### 1. Birth — obtaining a connection

Without a pool, you get a connection in one of two ways:

```java
Connection conn = DriverManager.getConnection(url, user, password);
// or, in a Spring Boot app with HikariCP:
Connection conn = dataSource.getConnection();
```

These look similar but mean very different things underneath. `DriverManager.getConnection` asks a driver to physically open a brand-new connection to the database right now — TCP handshake, authentication, the works. `dataSource.getConnection()` on a pooled `DataSource` usually does _not_ create anything new: it hands you a connection that was already opened earlier and is sitting idle in the pool, borrowed for your use. This distinction matters for everything that follows — "closing" a pooled connection doesn't do what you'd expect (more on that in step 4).

Either way, a freshly obtained `Connection` starts in a defined state: **autocommit is `true` by default**. Every individual statement you run is its own implicit transaction, committed the instant it finishes.

### 2. Configuring the session

Before doing real work, you often adjust session state on the connection object itself:

```java
conn.setAutoCommit(false);                              // start manual transaction control
conn.setTransactionIsolation(Connection.TRANSACTION_READ_COMMITTED);
conn.setReadOnly(true);                                  // hint to the driver/DB for optimization
```

Turning off autocommit is the standard move whenever you need more than one statement to succeed or fail together — a transfer between two bank rows, for example, where both the debit and the credit must commit atomically.

### 3. The active phase — statements and transactions

With autocommit off, the connection now tracks an open transaction. You create `Statement`/`PreparedStatement` objects _from_ the connection (`conn.prepareStatement(...)`), run your SQL, and the effects stay pending — invisible to other connections — until you explicitly end the transaction:

```java
try {
    conn.setAutoCommit(false);

    PreparedStatement debit = conn.prepareStatement(
        "UPDATE accounts SET balance = balance - ? WHERE id = ?");
    debit.setBigDecimal(1, amount);
    debit.setLong(2, fromId);
    debit.executeUpdate();

    PreparedStatement credit = conn.prepareStatement(
        "UPDATE accounts SET balance = balance + ? WHERE id = ?");
    credit.setBigDecimal(1, amount);
    credit.setLong(2, toId);
    credit.executeUpdate();

    conn.commit();          // both updates become permanent together
} catch (SQLException e) {
    conn.rollback();        // either one failing undoes both
    throw e;
}
```

`commit()` ends the transaction successfully and starts a new one (since autocommit is still `false`). `rollback()` discards every change made since the last commit. A connection that's never had `commit()` or `rollback()` called, with pending changes, is a transaction left dangling — the row locks it holds stay held, blocking other connections, until something ends it or the connection itself dies.

Savepoints let you roll back _part_ of a transaction without discarding all of it:

```java
Savepoint sp = conn.setSavepoint();
// ... risky statement ...
conn.rollback(sp);   // undo just the statements since sp, transaction still open
```

### 4. Death — closing the connection

```java
conn.close();
```

For a raw `DriverManager` connection, this is final: the socket closes, the database session ends, the object becomes unusable. Calling any method on it after this throws `SQLException`.

For a **pooled** connection (HikariCP via a `DataSource`), `close()` is intercepted by a proxy. It does not close the underlying socket — it resets session state (autocommit back to true, isolation level back to default, etc.) and returns the physical connection to the pool for the next borrower. This is why forgetting to call `close()` on a pooled connection is so dangerous: nothing closes automatically, the connection never returns to the pool, and eventually the pool runs out of connections entirely under load — a connection leak, even though the "real" TCP socket to the database is fine.

The safe pattern is always try-with-resources, since `Connection` implements `AutoCloseable`:

```java
try (Connection conn = dataSource.getConnection()) {
    // use conn
} // close() guaranteed to run here, even on exception
```

This single habit eliminates almost all connection-leak bugs, pooled or not.

### Health checks along the way

A connection can die silently between the time it's handed to you and the time you use it — network blip, database restart, idle timeout on the server side. `isValid(int timeout)` lets you ask the driver to check:

```java
if (!conn.isValid(2)) {   // 2-second timeout on the check
    // treat as dead, get a fresh one
}
```

Pools like HikariCP run this (or a configured test query) automatically before handing a connection out, so you usually don't call it yourself in a Spring Boot app — but it's the mechanism underneath `connection-test-query`/validation settings you've seen in pool configuration.

### Putting the stages together

|Stage|Raw `DriverManager`|Pooled `DataSource`|
|---|---|---|
|Obtain|Opens a real socket|Borrows an idle connection|
|Configure|You set autocommit/isolation|Pool resets to defaults each borrow|
|Use|Statements, commit/rollback|Same|
|Close|Socket actually closes|Returned to pool, socket stays open|

Everything in the middle two rows — the part where you run SQL and manage transactions — is identical either way. The lifecycle only diverges at birth and death, which is exactly where pooling earns its keep: opening a real database connection is expensive (handshake, auth, session setup), so reusing the physical connection across many logical borrow/return cycles is the entire point of a pool.


[[Hibernate & JDBC]]