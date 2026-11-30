Flyway's architecture centers on one simple idea: it keeps a single table inside your database that acts as the ledger of everything it has ever done to that schema. Everything else — the file-naming convention, the commands, the lifecycle — exists to keep that ledger accurate and to decide what still needs to run.

### The schema history table

The first time Flyway runs against a database, it creates a table (by default called `flyway_schema_history`) with a row for every migration that has been applied:

```sql
SELECT installed_rank, version, description, type, script, checksum, success
FROM flyway_schema_history
ORDER BY installed_rank;
```

|installed_rank|version|description|type|script|checksum|success|
|---|---|---|---|---|---|---|
|1|1|create orders table|SQL|V1__create_orders_table.sql|-1839201|true|
|2|2|add discount code to orders|SQL|V2__add_discount_code_to_orders.sql|582910|true|

This table is what makes Flyway idempotent and safe to run repeatedly: before applying anything, Flyway reads this table, compares it against the migration files it finds on disk, and only applies the ones that aren't already recorded as successful.

### Migration types

Flyway organizes migrations into a few distinct kinds, each with its own naming rule:

**Versioned migrations** — the main kind, applied once, in order, never re-applied:

```
V1__create_orders_table.sql
V2__add_discount_code_to_orders.sql
V2.1__add_index_on_customer_id.sql
```

`V` + version number + double underscore + description. The version determines order; you can use dotted versions (`2.1`) to slot a migration between two existing ones if needed.

**Repeatable migrations** — re-applied every time their checksum changes, always run _after_ all pending versioned migrations:

```
R__recreate_order_summary_view.sql
```

These are for things without a natural version, most commonly views, stored procedures, or functions, where you just want "whatever's in this file" to reflect the current state rather than tracking a change history.

**Undo migrations** (Flyway Teams/paid feature) — a matching down-script for a versioned migration:

```
U2__add_discount_code_to_orders.sql
```

For your setup, you'll mostly live in versioned migrations, with the occasional repeatable one for views.

### Migration locations and resolution

By default Flyway scans `src/main/resources/db/migration` on the classpath (configurable via `spring.flyway.locations`). At startup, it builds two lists:

1. **Resolved migrations** — what it finds in that folder, by scanning file names and parsing version/description out of them.
2. **Applied migrations** — what `flyway_schema_history` says has already run.

It then diffs the two. Anything resolved but not applied is **pending**, and gets executed in version order inside a single operation.

### The lifecycle, step by step

When Spring Boot starts up (with `spring.flyway.enabled=true`, which is the default once Flyway is on the classpath), this is what actually happens before your application context finishes initializing:

```
1. Connect to the database using the configured DataSource
2. Check whether flyway_schema_history exists
      → if not, create it (unless baseline is configured — more below)
3. Scan configured locations for migration files
4. Validate: compare resolved migrations against applied ones
      → checksum mismatch on an already-applied migration → fail fast
      → missing migration that history says should exist → fail fast
5. Determine pending migrations (resolved, not yet applied)
6. Sort pending migrations by version
7. For each pending migration, in order:
      a. Execute it, usually wrapped in a transaction (per-statement for DDL on
         some databases, since not all DDL is transactional)
      b. Record a new row in flyway_schema_history
      c. If it fails partway: mark success = false, and stop — Flyway will not
         attempt later migrations until this is resolved
8. Hand control back to Spring Boot, which continues starting the app
```

That `validate` step in #4 is what gives you the safety guarantee from before: if someone edited `V2__...sql` after it already ran against this database, the checksum won't match, and Flyway refuses to start the app rather than silently running against a schema it can't trust.

### The commands behind the lifecycle

Spring Boot calls these for you automatically, but it's worth knowing them as the actual Flyway API, since you'll use some directly via the CLI or Maven/Gradle plugin:

```java
Flyway flyway = Flyway.configure()
    .dataSource(url, user, password)
    .load();

flyway.migrate();   // runs step 1–8 above
flyway.info();       // shows resolved vs applied, without running anything
flyway.validate();   // runs just the validation step, throws if mismatched
flyway.baseline();   // marks an existing (pre-Flyway) database as a starting point
flyway.repair();     // removes failed migration entries, realigns checksums
flyway.clean();      // drops everything in the schema — dev/test only, never prod
```

`baseline()` deserves a mention because it's the answer to "what about databases that already have tables before I introduced Flyway?" — it inserts a synthetic row into `flyway_schema_history` at a chosen version (commonly `V1`) marked as already applied, so Flyway treats everything up to that point as a given and only manages migrations from that version onward.

`repair()` is your recovery tool: if a migration fails halfway (say, a `CREATE TABLE` that violates a constraint), the history table has a row with `success = false`, and Flyway will refuse to proceed on the next startup until you either fix the data/script and let it retry, or run `repair()` to remove the broken entry so it can be re-attempted cleanly.

[[Spring Framework]]
