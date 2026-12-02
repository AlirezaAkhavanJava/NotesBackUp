

Every `ResultSet` you've used so far has behaved the same way: read forward, row by row, once, until you hit the end. That's actually just the _default_ configuration — one of three independent axes JDBC lets you configure when you create a `Statement`/`PreparedStatement`: whether you can move backward and jump around (**type**), whether you can write changes back through the result set itself (**concurrency**), and whether the result set survives a commit (**holdability**). All three are set together, at creation time:

```java
Statement stmt = conn.createStatement(
    ResultSet.TYPE_SCROLL_INSENSITIVE,
    ResultSet.CONCUR_UPDATABLE,
    ResultSet.HOLD_CURSORS_OVER_COMMIT);
```

### Scrollability — the `TYPE_*` constants

```java
ResultSet.TYPE_FORWARD_ONLY         // default — next() only, no going back
ResultSet.TYPE_SCROLL_INSENSITIVE   // can move freely; snapshot taken at query time, doesn't see later changes
ResultSet.TYPE_SCROLL_SENSITIVE     // can move freely; reflects changes made to the underlying data while open
```

With `TYPE_FORWARD_ONLY`, `next()` is the only navigation method available — calling `previous()` or `absolute()` throws `SQLException`. This is the cheapest option and the one you've been using the entire time without naming it.

`TYPE_SCROLL_INSENSITIVE` opens up real navigation:

```java
ResultSet rs = stmt.executeQuery("SELECT * FROM accounts ORDER BY id");
rs.last();                       // jump to the final row
int totalRows = rs.getRow();     // row number — a cheap way to get a count without a second query
rs.absolute(5);                  // jump directly to row 5
rs.relative(-2);                 // move back 2 rows from wherever you are
rs.previous();                   // step back one row
rs.beforeFirst();                // reset to the position before row 1
```

"Insensitive" means the result set is effectively a snapshot — once fetched, changes another transaction commits to those same rows afterward won't appear if you re-read them through this `ResultSet`. `TYPE_SCROLL_SENSITIVE` is the opposite: it's meant to reflect concurrent changes as you navigate. In practice, **very few JDBC drivers genuinely implement true sensitivity** — it requires the driver to re-query or track changes live, which is expensive and poorly standardized. PostgreSQL's driver, for instance, does not implement `TYPE_SCROLL_SENSITIVE` as a live view — requesting it typically gets silently downgraded to insensitive behavior. Treat `TYPE_SCROLL_SENSITIVE` as something to check your specific driver's documentation for rather than relying on by default.

### Concurrency — the `CONCUR_*` constants

```java
ResultSet.CONCUR_READ_ONLY    // default — can't modify rows through the ResultSet
ResultSet.CONCUR_UPDATABLE    // can call updateRow(), insertRow(), deleteRow() directly on the ResultSet
```

An updatable result set lets you change data without writing a separate `UPDATE`/`INSERT`/`DELETE` statement — you mutate the in-memory row, then tell the driver to push it to the database:

```java
Statement stmt = conn.createStatement(
    ResultSet.TYPE_SCROLL_SENSITIVE, ResultSet.CONCUR_UPDATABLE);
ResultSet rs = stmt.executeQuery("SELECT id, balance FROM accounts WHERE id = 1");

if (rs.next()) {
    rs.updateBigDecimal("balance", rs.getBigDecimal("balance").add(BigDecimal.TEN));
    rs.updateRow();          // pushes the change to the database NOW
}
```

Inserting a new row through an updatable result set uses a special cursor position:

```java
rs.moveToInsertRow();                      // switch to a blank virtual row
rs.updateString("name", "Bob");
rs.updateBigDecimal("balance", BigDecimal.ZERO);
rs.insertRow();                            // commits this new row to the database
rs.moveToCurrentRow();                     // return to wherever you were before
```

And deleting:

```java
rs.absolute(3);
rs.deleteRow();   // deletes that row from the database immediately
```

Two things worth being precise about. First, "updatable" here means through the `ResultSet` object's own methods — it has nothing to do with whether you _separately_ run `UPDATE` statements on a `CONCUR_READ_ONLY` result set's connection, which you can always do regardless of this setting. Second, not every query is updatable even if you ask for `CONCUR_UPDATABLE` — a query with a `JOIN`, `GROUP BY`, `DISTINCT`, or no primary key visible in the selected columns typically can't be made updatable, because the driver has no unambiguous way to map a result row back to a single underlying table row. Requesting it in those cases either downgrades silently to read-only or throws, depending on the driver — check `rs.getConcurrency()` after the fact if you need to be sure which you actually got.

In practice, updatable result sets are used far less than you might expect in modern code — an ordinary `UPDATE ... WHERE id = ?` `PreparedStatement` is simpler, more portable, and doesn't require holding a cursor open. Updatable result sets mainly earn their keep in interactive, grid-style UI code (desktop apps binding a table widget directly to a cursor) rather than typical web-backend code.

### Holdability — the `HOLD_*` constants

```java
ResultSet.HOLD_CURSORS_OVER_COMMIT     // the cursor survives a commit() on the connection
ResultSet.CLOSE_CURSORS_AT_COMMIT      // the cursor is closed automatically when you commit
```

This one is about what happens to an open `ResultSet` when you call `commit()` on its connection while you're still iterating it. The JDBC-mandated default (and PostgreSQL's actual default) is `CLOSE_CURSORS_AT_COMMIT` — if you commit mid-iteration, the result set becomes unusable afterward. Requesting `HOLD_CURSORS_OVER_COMMIT` keeps it alive across the commit boundary, which matters if your code structure genuinely needs to commit a transaction partway through processing a long result set without losing its place. Holdability is set at the `Connection` level too — `conn.getHoldability()`/there's a `DatabaseMetaData.getResultSetHoldability()` default — and the statement-level constructor argument overrides that connection default for that one statement.

### How Postgres physically delivers rows — and why fetch size matters here

This is the piece that connects result set configuration to real performance, and it's where PostgreSQL's behavior is sharply different from what you might assume. By default, the Postgres JDBC driver fetches an **entire query result into client-side memory in one shot** when you call `executeQuery()` — even for a forward-only, read-only result set. For a query returning a few thousand rows this is fine; for a query returning millions of rows it can exhaust client heap before you've even called `next()` once.

The fix is `setFetchSize`, which switches pgJDBC to genuine server-side cursor fetching — pulling rows from the server in chunks as you iterate, rather than all at once:

```java
conn.setAutoCommit(false);   // REQUIRED on Postgres for fetch size to take effect — see below
PreparedStatement ps = conn.prepareStatement("SELECT * FROM logs");
ps.setFetchSize(500);        // fetch 500 rows at a time from the server as you iterate

ResultSet rs = ps.executeQuery();
while (rs.next()) {
    process(rs);
}
```

The `setAutoCommit(false)` requirement is a specific, well-documented pgJDBC quirk: Postgres server-side cursors only exist within a transaction, so if autocommit is `true`, pgJDBC silently ignores `setFetchSize` and falls back to fetching everything at once regardless of what you asked for. This is a common source of "I set fetch size and nothing changed" confusion — the fix is almost always a forgotten `setAutoCommit(false)`.

SQLite has no equivalent server-side cursor concept — it's an embedded, file-based engine with no client/server round trip to chunk over, so `setFetchSize` on the SQLite driver is effectively a no-op hint with nothing underneath it to change.

### Choosing a configuration in practice

For the overwhelming majority of application code — read a result, map it to a DTO, move on — `TYPE_FORWARD_ONLY` + `CONCUR_READ_ONLY` (the defaults you've been using all along) is the right and cheapest choice. Reach for `TYPE_SCROLL_INSENSITIVE` only when you genuinely need to navigate backward or jump to an arbitrary row (rare outside of specific UI/reporting code), and for large forward-only result sets, `setFetchSize` is the setting that actually matters for memory behavior on Postgres — far more often relevant day-to-day than scrollability or updatability.

[[Hibernate & JDBC]]
