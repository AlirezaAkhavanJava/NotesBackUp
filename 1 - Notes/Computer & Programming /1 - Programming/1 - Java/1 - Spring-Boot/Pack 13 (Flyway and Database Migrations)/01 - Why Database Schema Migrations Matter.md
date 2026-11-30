
Database schema migrations are how you make changes to your database's structure—tables, columns, constraints, indexes—in a way that's tracked, repeatable, and safe to apply across every environment that uses that database: your laptop, a teammate's laptop, staging, and production. Instead of manually running `ALTER TABLE` statements by hand and hoping everyone did the same thing in the same order, you write each schema change as a versioned script, and a migration tool (Flyway, in your case) applies those scripts in order and remembers which ones have already run.

The core problem this solves is **drift**. Without migrations, here's what tends to happen on a real project:

```sql
-- Dev A runs this locally, forgets to tell anyone
ALTER TABLE orders ADD COLUMN discount_code VARCHAR(20);

-- Dev B's local database never gets this change
-- Production never gets this change either, until someone remembers during deploy
```

Now Dev A's code references `discount_code`, but it doesn't exist on Dev B's machine or in production. The app throws an error like `column "discount_code" does not exist` — not because the Java code is wrong, but because the database the code is running against is a different shape than the one it was written for. Multiply this across months of development with several people touching the schema, and you get environments that have silently diverged, with no record of what changed, when, or why.

### What a migration actually is

A migration is a plain SQL file (or Java class, with Flyway) that describes **one schema change**, given a version number so it runs in a fixed order:

```sql
-- V1__create_orders_table.sql
CREATE TABLE orders (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id BIGINT NOT NULL,
    total_cents INTEGER NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT now()
);
```

```sql
-- V2__add_discount_code_to_orders.sql
ALTER TABLE orders ADD COLUMN discount_code VARCHAR(20);
```

Each file is a permanent, ordered record of a single change. Flyway tracks which versions have run against a given database in a table it manages itself, so when you point Flyway at a fresh database, or at production, it applies exactly the migrations that database is missing — never the ones it already has.

### Why this matters more than it looks like it would

**1. Every environment ends up identical, mechanically, not by memory.** You don't need anyone to remember "oh yeah, also add that column" — the migration file is the single source of truth. Run `V1` through `V2` on any empty database and you get the exact same schema every time.

**2. It's an audit trail.** `git log` on your migrations folder tells you exactly what happened to your schema and when, the same way `git log` on your source code tells you what happened to your application logic. Schema history stops living only in people's memory or in a wiki page that goes stale.

**3. It makes deployment safe and repeatable.** When you deploy new application code that expects a new column, the migration runs as part of (or just before) the deploy, so the schema is guaranteed to be ready before the code that depends on it starts up. No manual "did someone remember to update prod" step.

**4. It supports rollback and review.** Because each change is a discrete, versioned file, you can review a schema change in a pull request exactly like you review code — and if something's wrong, you know precisely which file introduced it.

**5. It removes "works on my machine" for the database layer specifically.** This is the schema equivalent of everyone having the same `pom.xml` — nobody is running against a database that's quietly different from everyone else's.

### The rule that makes it all work

Once a migration has been applied anywhere (especially production), you never edit that file again — you write a new one. Flyway checksums each applied migration; if you go back and change `V2__add_discount_code_to_orders.sql` after it's already run somewhere, Flyway will detect the mismatch and refuse to proceed, because the file on disk no longer matches what it recorded as having been applied. This is intentional: it's the same principle as not rewriting Git history that others have already pulled. If you need to fix a mistake, you write `V3__fix_discount_code_length.sql` that corrects it — the history stays append-only and trustworthy.


[[Spring Framework]]
