

Batching is a way to send many SQL statements to the database in one round trip instead of one-statement-one-round-trip. The driver collects up the statements you queue, ships them together, and the database executes them as a group — cutting down dramatically on network latency overhead when you have a lot of similar `INSERT`/`UPDATE`/`DELETE` statements to run. You already saw a batch example in passing in the transactions lesson (the `BatchUpdateException` case) — this lesson covers the mechanism itself properly: what a batch actually is, how to size it, what the return values mean, and the Postgres-specific setting that changes performance by an order of magnitude.

### The core API

```java
PreparedStatement ps = conn.prepareStatement("INSERT INTO logs (msg, level) VALUES (?, ?)");

for (LogEntry entry : entries) {
    ps.setString(1, entry.message());
    ps.setString(2, entry.level());
    ps.addBatch();          // queue this set of parameter values, don't execute yet
}

int[] results = ps.executeBatch();  // send everything, execute as a group
```

`addBatch()` doesn't run the statement — it just captures whatever you've currently bound with `setString`/`setInt`/etc. and appends it to an internal queue on the `PreparedStatement`. You're reusing the same prepared SQL template for every entry, only the bound values change between `addBatch()` calls — that's the whole efficiency story: the SQL is parsed and planned once, and only the parameter payload differs per row.

### Reading the result: `int[]`

`executeBatch()` returns one `int` per statement you batched, in order, telling you the outcome of each:

```java
int[] results = ps.executeBatch();
// results[i] == row count affected by batch entry i, OR
// Statement.SUCCESS_NO_INFO (-2)  — succeeded, but the driver can't report how many rows, OR
// Statement.EXECUTE_FAILED (-3)   — this specific entry failed (only appears if the driver
//                                     continues past individual failures rather than aborting)
```

`SUCCESS_NO_INFO` shows up more than you'd expect — some drivers (and some batching modes, covered below) can't track per-row affected counts when statements are sent to the database as one combined unit, so they report success without a count rather than lying about the number.

### What failure looks like — and why it's not uniform across drivers

This is the part that differs most across database drivers, and it's worth being precise about since it determines how your error handling needs to behave. JDBC's spec allows two different strategies when one entry in a batch fails:

- **Stop-on-first-failure**: the driver aborts the whole batch at the first error and throws `BatchUpdateException` immediately — none of the entries after the failure were attempted.
- **Continue-on-failure**: the driver attempts every entry regardless of earlier failures, and reports which ones failed via `EXECUTE_FAILED` in the returned array, still wrapped in a `BatchUpdateException` at the end.

```java
try {
    int[] results = ps.executeBatch();
} catch (BatchUpdateException e) {
    int[] completed = e.getUpdateCounts();  // whatever counts were gathered before/during the failure
    for (int i = 0; i < completed.length; i++) {
        if (completed[i] == Statement.EXECUTE_FAILED) {
            System.out.println("Batch entry " + i + " failed");
        }
    }
    conn.rollback();   // decide: undo everything, or commit the successes anyway
}
```

PostgreSQL's driver defaults to stop-on-first-failure — a bad row partway through a 10,000-row batch aborts the remaining entries rather than skipping just the bad one. If you need "skip failures, keep going" semantics on Postgres, you generally have to catch per-statement failures outside of `executeBatch()` entirely (smaller batches with individual error handling) rather than relying on continue-on-failure batch behavior.

### Batch size: why "one giant batch" is usually wrong

Nothing stops you from calling `addBatch()` 500,000 times before one `executeBatch()` — but it's rarely the right move. Everything queued sits in client-side memory until you call `executeBatch()`, and on failure with stop-on-first-failure drivers, a single bad row near the end means redoing the entire batch. The standard pattern is a bounded chunk size, flushing periodically:

```java
int batchSize = 1000;
int count = 0;

for (LogEntry entry : entries) {
    ps.setString(1, entry.message());
    ps.setString(2, entry.level());
    ps.addBatch();

    if (++count % batchSize == 0) {
        ps.executeBatch();   // flush this chunk
        ps.clearBatch();     // reset the queue for the next chunk (good practice even if some drivers auto-clear)
    }
}
ps.executeBatch();  // flush whatever's left under batchSize
```

There's no universal "correct" batch size — it depends on row size, network latency to the database, and how much memory you're willing to hold queued client-side. A few hundred to a few thousand is the typical range people land on through testing, not a number JDBC prescribes.

### Batching and transactions

Batching and transactions are independent concepts that combine naturally, and it's worth being clear they're not the same mechanism. With `autoCommit=true` (the default), each `executeBatch()` call is its own implicit transaction — the whole batch commits or the whole batch's attempted portion is whatever the driver's failure strategy left behind, but you have no manual control over it. For genuine "all 1000 rows or none of them" atomicity, you need both together:

```java
conn.setAutoCommit(false);
try {
    ps.executeBatch();
    conn.commit();      // only now does any of it become permanent
} catch (BatchUpdateException e) {
    conn.rollback();    // undo the entire batch, even the entries that individually "succeeded"
    throw e;
}
```

Without `setAutoCommit(false)`, there's no way to undo the rows that succeeded before a mid-batch failure on a continue-on-failure driver — they're already committed.

### The Postgres-specific setting that changes everything: `reWriteBatchedInserts`

This is the single most impactful batching detail specific to PostgreSQL, and it's easy to miss because it's not part of standard JDBC — it's a connection URL parameter the pgJDBC driver reads:

```
jdbc:postgresql://localhost:5432/trash?reWriteBatchedInserts=true
```

By default, pgJDBC sends each batched `INSERT` as its own separate wire-protocol message — still one network round trip for the whole batch (better than no batching at all), but still _N_ separate `INSERT` statements for the server to parse and plan. With `reWriteBatchedInserts=true`, the driver rewrites a batch of single-row `INSERT`s into one genuinely multi-row `INSERT` statement (`INSERT INTO t VALUES (...), (...), (...), ...`) before sending it — this is documented by the driver's own authors to produce multi-fold throughput improvements on bulk inserts, because the server now parses and plans one statement instead of many. It only rewrites plain `INSERT` statements (not `UPDATE`/`DELETE`), and only ones without `ON CONFLICT` clauses in older driver versions — check your driver version's release notes if you depend on this with upsert statements.

### Batching vs. `COPY`

Worth knowing as the ceiling above batching: for genuinely bulk data loading (tens of thousands of rows or more) into Postgres, its native `COPY` command — exposed through pgJDBC's `CopyManager`, a Postgres-specific extension outside standard JDBC — is faster still than even rewritten batch inserts, because it bypasses the SQL statement parser entirely and streams rows directly into the table. Batch `INSERT`s are the right tool for "a few hundred to a few thousand rows as part of normal application logic"; `COPY` is the right tool for "load this entire file into the database," which is a different enough use case that it's worth its own lesson if you ever need it rather than covering it here.



[[Hibernate & JDBC]]