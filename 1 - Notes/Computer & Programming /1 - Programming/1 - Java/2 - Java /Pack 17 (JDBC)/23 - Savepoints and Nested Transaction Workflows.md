
Standard SQL and JDBC have no concept of a true "nested transaction" — you cannot open a transaction inside another transaction, each with its own independent commit. There is exactly one top-level transaction boundary per connection at a time, started implicitly (or by turning off autocommit) and ended by one `commit()` or `rollback()`. Savepoints are the mechanism that approximates nested-transaction _behavior_ within that single outer transaction — they let you mark intermediate points and undo back to them, without ever creating a second, independent transaction.

You've seen `setSavepoint()` used once already, in the commit/rollback lesson, as a quick example. This lesson covers the mechanics properly: the two forms of savepoint, the precise difference between releasing and rolling back to one, how savepoints invalidate each other, and where this connects to the "nested transaction" propagation you'll eventually meet in Spring.

### Creating savepoints: named and unnamed

```java
Savepoint sp1 = conn.setSavepoint();                 // unnamed
Savepoint sp2 = conn.setSavepoint("afterOrderInsert"); // named
```

Both return a `Savepoint` object — a handle, not a value — that you pass back into `rollback(Savepoint)` or `releaseSavepoint(Savepoint)` later. Naming one is purely for your own code readability and debugging (`sp2.getSavepointName()` returns it); the database treats named and unnamed savepoints identically. An unnamed savepoint's `getSavepointId()` returns a driver-generated numeric id instead — calling `getSavepointName()` on an unnamed one throws `SQLException`, and vice versa.

Savepoints only exist while a transaction is open. Calling `setSavepoint()` while `autoCommit` is `true` throws `SQLException` — there's no multi-statement transaction for a savepoint to mark a point inside of.

### Rollback-to-savepoint vs. release

These are the two things you can do with a savepoint, and they do genuinely different things:

```java
conn.rollback(sp1);       // undoes every statement run since sp1 was set, transaction stays open
conn.releaseSavepoint(sp1); // forgets sp1 exists — does NOT undo anything
```

`rollback(Savepoint)` discards all changes made after that savepoint, but leaves the transaction itself open and leaves everything _before_ the savepoint intact — this is the "partial undo" behavior. `releaseSavepoint` does the opposite kind of thing: it just deletes the marker, keeping every change made so far. You'd release a savepoint once you're confident you no longer need the ability to roll back to that point — mainly useful for freeing up database-side bookkeeping in a transaction that's creating many savepoints over a long sequence of work.

Neither of these ends the transaction. The only things that end it are `commit()` and `rollback()` with no argument — and both of those automatically release _every_ savepoint that was ever set within that transaction, named or not.

### Savepoints invalidate forward, not backward

This is the rule most likely to catch you off guard: rolling back to an earlier savepoint silently invalidates any savepoint created _after_ it. Using an invalidated savepoint afterward throws `SQLException`.

```java
conn.setAutoCommit(false);

insertCustomer(conn);
Savepoint spCustomer = conn.setSavepoint("afterCustomer");

insertOrder(conn);
Savepoint spOrder = conn.setSavepoint("afterOrder");

insertShippingLabel(conn);
// something goes wrong with the shipping label AND the order needs redoing
conn.rollback(spCustomer);   // undoes order insert AND shipping label

conn.rollback(spOrder);      // SQLException — spOrder no longer exists, it was rolled past
```

Think of savepoints as a stack in the order they were created: rolling back to one pops everything created after it off that stack, including other savepoints.

### A realistic nested-workflow example

Here's the pattern that actually earns the name "nested transaction workflow" — a sequence where an outer unit of work wants some inner steps to be independently undoable without scrapping the whole thing:

```java
conn.setAutoCommit(false);
try {
    createOrder(conn, order);

    Savepoint beforeInventoryReserve = conn.setSavepoint();
    try {
        reserveInventory(conn, order);
    } catch (InsufficientStockException e) {
        conn.rollback(beforeInventoryReserve);   // undo just the reservation attempt
        markOrderAsBackordered(conn, order);     // continue the outer transaction differently
    }

    Savepoint beforeDiscount = conn.setSavepoint();
    try {
        applyPromotionalDiscount(conn, order);
    } catch (PromotionExpiredException e) {
        conn.rollback(beforeDiscount);           // undo just the discount attempt, order survives
    }

    conn.commit();   // whatever combination of steps succeeded becomes permanent together
} catch (SQLException e) {
    conn.rollback();  // full abort — only for genuinely fatal, unexpected failures
    throw e;
}
```

Each inner `try` block behaves like its own tiny transaction — it can fail and be undone in isolation — but there is still only one physical transaction and one eventual `commit()`. That's the real meaning of "nested" here: logically nested recovery scopes, inside one physical transaction.

### Why this is not the same as a real nested transaction

Two limitations worth being precise about, since they're exactly where the analogy to "nested transactions" breaks down:

- **You can't commit a savepoint independently.** Everything done since the very first statement of the outer transaction remains uncommitted — and entirely undoable by an outer `rollback()` — right up until the single final `commit()`. A savepoint only lets you undo part of the work; it never lets you lock part of the work in early.
- **A rollback to any savepoint, or a full rollback, discards locks acquired after that point** — but never _before_ it, and the locks held by work before the first savepoint are held for the entire outer transaction's duration regardless of what inner savepoints do.

### Driver and database support

Both drivers you use support `java.sql.Savepoint` fully. One PostgreSQL-specific behavior worth knowing: if a statement inside a transaction causes an actual database error (not an application-level exception, but something Postgres itself rejects — a constraint violation, a syntax error), Postgres puts the **entire transaction** into an aborted state where _every subsequent statement_ is rejected with "current transaction is aborted" — until you either roll back entirely or roll back to a savepoint taken _before_ the failing statement. This makes savepoints functionally necessary on Postgres anytime you want to attempt something that might hit a database-level error and continue the transaction afterward — without a savepoint to rescue you, one bad statement poisons everything already done in that transaction, even though nothing's been committed yet.

### Short summary of a related concept — Spring's `NESTED` vs. `REQUIRES_NEW` propagation

You haven't been taught `@Transactional` propagation yet, but since this topic is exactly what one of its settings is built on, it's worth a short preview: Spring's `Propagation.NESTED` is implemented using precisely the JDBC savepoint mechanism shown above — a nested `@Transactional` method with `NESTED` propagation sets a savepoint on entry and rolls back to it on failure, all within the _same_ physical connection and outer transaction. `Propagation.REQUIRES_NEW`, by contrast, is a completely different mechanism — it suspends the outer transaction, borrows a _second, separate_ physical connection from the pool, and runs a fully independent transaction with its own commit, unrelated to the outer one's fate. They're often confused because both sound like "a transaction within a transaction," but only `NESTED` actually uses savepoints; `REQUIRES_NEW` is two entirely separate transactions on two separate connections.


[[Hibernate & JDBC]]
