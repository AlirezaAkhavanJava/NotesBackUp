

Both of these are JDBC's reflection APIs — ways to ask the database _about itself_ rather than for your actual data. `ResultSetMetaData` describes the shape of a specific result set you just got back (column names, types, how many columns), and `DatabaseMetaData` describes the capabilities and structure of the entire database you're connected to (what tables exist, what the driver supports, what SQL features are available). Neither is something you reach for in everyday CRUD code where you already know your schema — their value shows up the moment you write code that has to work with queries or schemas it doesn't know in advance, which is exactly the situation tools, ORMs, and generic utilities are in.

### `ResultSetMetaData` — describing a result you already have

You get it from an existing `ResultSet`:

```java
ResultSet rs = stmt.executeQuery("SELECT id, name, balance FROM accounts");
ResultSetMetaData meta = rs.getMetaData();

int columnCount = meta.getColumnCount();
for (int i = 1; i <= columnCount; i++) {   // JDBC columns are 1-indexed, same as ResultSet.getXxx(int)
    System.out.println(
        meta.getColumnName(i) + " : " + meta.getColumnTypeName(i) +
        " (nullable=" + (meta.isNullable(i) == ResultSetMetaData.columnNullable) + ")");
}
```

The key methods worth knowing by what they actually answer:

- `getColumnCount()` — how many columns this result set has
- `getColumnName(i)` / `getColumnLabel(i)` — the underlying column name vs. the display label (these differ when your SQL uses `AS`: `SELECT balance AS current_balance` gives `getColumnName` = `"balance"`, `getColumnLabel` = `"current_balance"`)
- `getColumnTypeName(i)` — the database's own name for the type (`"numeric"`, `"varchar"`, `"int8"` on Postgres)
- `getColumnType(i)` — the type as a `java.sql.Types` constant (`Types.NUMERIC`, `Types.VARCHAR`), i.e. the JDBC-standardized, database-independent type code
- `isNullable(i)` — whether the column allows `NULL`
- `getPrecision(i)` / `getScale(i)` — digit counts for numeric columns
- `isAutoIncrement(i)` — whether the column is a generated/identity column

### Why this exists: writing code that doesn't know the query in advance

This is the real use case. Imagine a generic "export any query result to CSV" utility — it can't hardcode column names, because it doesn't know what query will be passed to it:

```java
void exportToCsv(ResultSet rs, Writer out) throws SQLException, IOException {
    ResultSetMetaData meta = rs.getMetaData();
    int columnCount = meta.getColumnCount();

    for (int i = 1; i <= columnCount; i++) {
        out.write(meta.getColumnLabel(i));
        out.write(i < columnCount ? "," : "\n");
    }

    while (rs.next()) {
        for (int i = 1; i <= columnCount; i++) {
            out.write(String.valueOf(rs.getObject(i)));
            out.write(i < columnCount ? "," : "\n");
        }
    }
}
```

`getObject(i)` paired with metadata is the generic-code pattern — instead of calling the type-specific `getString`/`getBigDecimal`/`getTimestamp` (which requires knowing the column's type ahead of time), you pull the value as whatever Java type the driver thinks is appropriate and let the caller deal with it. This is precisely the kind of code JDBC's reflection APIs exist for — tools like database clients, generic reporting utilities, and ORMs doing dynamic result mapping all lean on this instead of hardcoded `getXxx` calls.

### `DatabaseMetaData` — describing the whole database and driver

You get it from the `Connection`, and its scope is much bigger than one query:

```java
DatabaseMetaData dbMeta = conn.getMetaData();

System.out.println(dbMeta.getDatabaseProductName());    // "PostgreSQL"
System.out.println(dbMeta.getDatabaseProductVersion());  // e.g. "16.2"
System.out.println(dbMeta.getDriverName());               // "PostgreSQL JDBC Driver"
System.out.println(dbMeta.getDriverVersion());
```

Beyond basic identification, it has three broad kinds of methods: **schema discovery**, **feature/capability checks**, and **SQL dialect limits**.

#### Schema discovery

These methods don't return simple values — they return `ResultSet`s, each with a documented, fixed column layout, functioning like a built-in query against the database's own catalog:

```java
ResultSet tables = dbMeta.getTables(null, "public", "%", new String[]{"TABLE"});
while (tables.next()) {
    System.out.println(tables.getString("TABLE_NAME"));
}

ResultSet columns = dbMeta.getColumns(null, "public", "accounts", "%");
while (columns.next()) {
    System.out.println(
        columns.getString("COLUMN_NAME") + " : " + columns.getString("TYPE_NAME"));
}

ResultSet pks = dbMeta.getPrimaryKeys(null, "public", "accounts");
ResultSet fks = dbMeta.getImportedKeys(null, "public", "accounts");  // foreign keys pointing OUT of this table
```

The arguments follow a consistent pattern across these methods: `(catalog, schemaPattern, tableNamePattern, ...)`, where `%` is a SQL wildcard and `null` means "don't filter on this." This is genuinely how database tools (DBeaver, IntelliJ's database view, pgAdmin internals) populate their schema tree — they're calling exactly these methods, not reading Postgres's `information_schema` by hand, because this layer is meant to be database-independent: the same code using `getTables`/`getColumns` works against Postgres, SQLite, or any other JDBC-compliant database without change.

#### Capability checks

These answer "does this database/driver support X" as a plain boolean, which matters for code meant to run against more than one database:

```java
boolean supportsTransactions = dbMeta.supportsTransactions();
boolean supportsBatch = dbMeta.supportsBatchUpdates();
boolean supportsSerializable =
    dbMeta.supportsTransactionIsolationLevel(Connection.TRANSACTION_SERIALIZABLE);
boolean supportsGetGeneratedKeys = dbMeta.supportsGetGeneratedKeys();
```

You've actually already used one of these — `supportsTransactionIsolationLevel` came up in the isolation lesson as the correct way to check whether a requested isolation level will really be honored, rather than assuming.

#### SQL dialect and limits

```java
String identifierQuoteString = dbMeta.getIdentifierQuoteString();  // `"` for Postgres, quoting reserved words
int maxColumnsInTable = dbMeta.getMaxColumnsInTable();              // 0 means "no specific limit reported"
String sqlKeywords = dbMeta.getSQLKeywords();                       // non-standard reserved words this database adds
```

A `0` returned from most of these numeric limit methods specifically means "the driver doesn't report a limit," not "the limit is zero" — worth knowing before writing code that treats `0` as a hard cap.

### Where this shows up in practice, and where it doesn't

You won't call these methods in ordinary application CRUD code — you already know your schema at compile time, so hardcoding `rs.getString("name")` is simpler and clearer than looking it up dynamically. This API earns its place specifically in:

- **ORMs and mapping frameworks** — Hibernate uses `DatabaseMetaData` during startup (and `hbm2ddl`/schema validation) to check what the actual database schema looks like against what your entities expect, and MapStruct-adjacent generic mapping code can lean on `ResultSetMetaData` to map arbitrary query results to objects by column name.
- **Database tools and admin utilities** — anything that has to show you a table list, column list, or constraint list without knowing ahead of time what database it's pointed at.
- **Database-agnostic libraries** — code that has to adapt its SQL generation or error handling based on what the connected database actually supports, rather than assuming one specific vendor's behavior.
- **Generic export/import/reporting utilities** — anything handed an arbitrary `SELECT` and asked to do something structural with its output, as in the CSV example above.

### A caveat specific to your two databases

Postgres's `DatabaseMetaData` implementation is thorough — schema, catalog, and most capability methods return accurate, complete information, because Postgres has a rich internal catalog (`pg_catalog`) for the driver to query against. SQLite's is noticeably thinner: SQLite has a much simpler internal schema representation (`sqlite_master`), so some `DatabaseMetaData` methods — particularly around foreign key metadata and certain capability flags — return less complete or less precise information than you'd get from Postgres for the same conceptual query. If you're writing genuinely database-agnostic code against both, don't assume feature parity between the two drivers' metadata support — test against both rather than assuming SQLite mirrors Postgres here.

[[Hibernate & JDBC]]
