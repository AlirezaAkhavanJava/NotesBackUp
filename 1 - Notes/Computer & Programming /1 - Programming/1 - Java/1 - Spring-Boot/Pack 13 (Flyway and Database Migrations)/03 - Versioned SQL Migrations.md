
Versioned migrations are the backbone of Flyway: each one is a single, timestamped (or numbered) SQL script that represents one committed change to the schema, applied exactly once, in strict ascending order, and never touched again after it runs. The "versioned" part is the key distinction from repeatable migrations — a version number is baked into the filename, so Flyway can always answer "does the database already have this, and if not, where does it fit in the sequence?"

### Naming and version parsing rules

The filename format is `V<version>__<description>.sql`, and Flyway is strict about parsing it:

```
V1__create_orders_table.sql
V1_1__add_status_column.sql
V2__add_discount_code.sql
V2.0.1__fix_discount_code_default.sql
```

A few rules that matter in practice:

- The version part can use `.` or `_` as separators between numeric components — Flyway normalizes them, so `V1_1` and `V1.1` are the _same version_. Pick one convention and stick to it; mixing them in the same project is asking for confusion, not conflicts.
- Versions are compared **numerically per component**, not as strings. `V10` runs after `V2`, not before it (unlike a plain string sort, which would put `"10"` before `"2"`).
- The description (after the double underscore) is cosmetic — it shows up in `flyway_schema_history` and in `info()` output, but Flyway doesn't parse it for behavior. Still, write it like a commit message: `add_discount_code_to_orders`, not `update` or `fix2`.
- A single underscore inside the version itself is a separator between version components; the _double_ underscore is what separates the version from the description. This trips people up with names like `V1_create_table.sql` — Flyway reads that as version `1` with description `create table`? No — actually it requires the double underscore to find the description boundary at all, so a single underscore there causes a parse failure. Always use `__`.

### One migration, one logical change

The convention — and it's worth treating as a hard rule, not a suggestion — is that each versioned file does one coherent thing:

```sql
-- V3__add_orders_customer_index.sql
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
```

```sql
-- V4__add_orders_status_check_constraint.sql
ALTER TABLE orders ADD CONSTRAINT chk_orders_status
    CHECK (status IN ('PENDING', 'PAID', 'CANCELLED'));
```

Rather than:

```sql
-- V3__orders_changes.sql  (avoid this)
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
ALTER TABLE orders ADD CONSTRAINT chk_orders_status
    CHECK (status IN ('PENDING', 'PAID', 'CANCELLED'));
ALTER TABLE orders ADD COLUMN notes TEXT;
```

The second version still works mechanically — Flyway doesn't care how many statements are in a file — but it kills your audit trail. If the `CHECK` constraint rejects existing data mid-script, you get a partial failure and no clean way to know which _specific_ intended change broke it, because three unrelated changes were bundled as one unit.

### Out-of-order migrations

By default (`spring.flyway.out-of-order=false`), if you add `V2_1__add_something.sql` after `V3` has already been applied to a database, Flyway treats this as a problem — a lower version showing up after a higher one was already run usually means a branch-merge conflict, and Flyway refuses to apply it silently:

```
Detected resolved migration not applied to database: 2.1
```

This is deliberate. Picture two developers on separate feature branches: Dev A merges a migration numbered `V5`, Dev B — working from an older base — had already written `V4_2` locally and merges it later. Without this check, `V4_2` would silently run _after_ `V5` in some environments and _before_ it in others, depending on when each person pulled. Setting `out-of-order=true` tells Flyway "that's fine, just slot it in wherever it belongs" — useful for teams with lots of parallel migration authors, but it trades away the guarantee that migrations always apply in the same relative order everywhere.

### Placeholders

Versioned scripts are static files, but you'll sometimes need to parameterize something per environment (a schema name, a default value that differs between dev and prod). Flyway supports token substitution:

```sql
-- V5__create_audit_schema.sql
CREATE SCHEMA IF NOT EXISTS ${auditSchema};

CREATE TABLE ${auditSchema}.order_events (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id BIGINT NOT NULL,
    event_type VARCHAR(50) NOT NULL
);
```

```properties
spring.flyway.placeholders.auditSchema=audit
```

Flyway replaces `${auditSchema}` with the configured value before executing the script. This is meant for structural/environment values, not for values that change what the migration _logically does_ — the content of the migration should represent the same schema change everywhere; only superficial details like a schema name should vary.

### Transaction behavior per statement

Each versioned migration runs inside a transaction by default — but this isn't universal across databases, because not every database can run DDL transactionally. PostgreSQL _can_ roll back a `CREATE TABLE` or `ALTER TABLE` if a later statement in the same script fails, so a failed PostgreSQL migration leaves the schema exactly as it was before the attempt. Some other databases (certain MySQL DDL operations, for instance) auto-commit DDL regardless of a surrounding transaction, meaning a failed migration there can leave you in a partially-applied state that you have to clean up manually before retrying. Since you're on PostgreSQL, you get the safer behavior by default — but it's worth knowing this isn't guaranteed everywhere Flyway runs.

### Java-based versioned migrations

SQL files are the common case, but a versioned migration can also be a Java class implementing `JavaMigration` — useful when the change needs logic SQL can't express cleanly, like transforming existing row data with application-level rules before a schema change locks it in:

```java
public class V6__BackfillOrderTotalsInCents implements JavaMigration {

    @Override
    public MigrationVersion getVersion() {
        return MigrationVersion.fromVersion("6");
    }

    @Override
    public void migrate(Context context) throws Exception {
        try (Statement stmt = context.getConnection().createStatement()) {
            stmt.execute("UPDATE orders SET total_cents = ROUND(total_dollars * 100)");
        }
    }
}
```

It still gets a row in `flyway_schema_history` exactly like a SQL file does, and participates in the same ordering and checksum rules — Flyway treats it as just another versioned migration, the source happens to be Java instead of `.sql`.


[[Spring Framework]]
