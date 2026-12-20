Postgres isn't just "SQL with extra steps" — it's one database engine that genuinely behaves like several specialized ones stacked together, and you've basically already met the parts that make that true (data types, DDL, the local setup). What's actually worth sitting with is _why_ it holds together instead of falling apart under that much responsibility, and the SQL muscle underneath that you haven't touched yet. So let's skip the stuff you already know and go straight for the foundation and the sharper blades.

## Why it doesn't fall apart: ACID

A transaction is a batch of statements that either all land or none do. That guarantee has an acronym because each letter is actually a separate promise, and they're easy to mix up:

- **Atomicity** — all or nothing. Half a bank transfer never happens.
- **Consistency** — your constraints never get violated, even mid-crash.
- **Isolation** — two transactions running at the same time don't see each other's half-finished mess.
- **Durability** — once it says committed, a power outage can't undo it.

```sql
BEGIN;
UPDATE accounts SET balance = balance - 100 WHERE id = 1;
UPDATE accounts SET balance = balance + 100 WHERE id = 2;
COMMIT;
```

You already know `BEGIN`/`COMMIT`/`ROLLBACK` from TCL. What's new here is just naming _what guarantee each part of ACID is buying you_ — isolation in particular, because that's the one that gets interesting.

![[ACID in PostgreSQL Comic Infographic.png]]

## How isolation actually works: MVCC

Here's the obvious-but-wrong way to do isolation: lock the row while someone reads it, so nobody else can touch it. That works, but it means readers block writers and writers block readers — brutal under load.

Postgres does something smarter, called **MVCC** (Multi-Version Concurrency Control). Instead of locking, it keeps multiple versions of a row around. When you read, you get a consistent snapshot as of when your transaction started. When someone else writes, they create a _new_ version instead of overwriting yours mid-read. Nobody blocks anybody over this.

The catch: those old row versions don't vanish on their own. A background process called `VACUUM` cleans them up later. If you ever hear someone complain about "table bloat" in Postgres, this is almost always why.

## The other rare perk: transactional DDL

You've already done `CREATE TABLE`, `ALTER TABLE`, `DROP` — but here's the part most databases _don't_ give you: in Postgres, those are transactional too.

```sql
BEGIN;
ALTER TABLE accounts ADD COLUMN risk_score int;
-- something goes wrong in a later migration step
ROLLBACK;
```

That `ROLLBACK` undoes the column addition completely, like it never happened. In a lot of other databases, DDL commits immediately no matter what — so a migration that dies halfway leaves your schema in a half-changed state you have to manually untangle. Flyway (which you've already met) leans on this: a failed migration in Postgres doesn't corrupt your schema, it just rolls back clean.

## Indexes you haven't met yet

You've created indexes already, but probably all B-tree (the default) — good for `=`, `<`, `>`, `ORDER BY`. Postgres ships several other index types, each built for a job B-tree is bad at:

- **GIN** — for things made of many parts: JSONB keys, arrays, full-text search. Good for "does this contain X."
- **GiST** — shapes, ranges, nearest-neighbor, fuzzy matching.
- **SP-GiST** — unevenly distributed data, like IP ranges or phone prefixes.
- **BRIN** — enormous tables where the data is naturally ordered (logs by timestamp) — tiny index, huge table.

```sql
CREATE INDEX idx_specs ON products USING GIN (specs);
```

That's the index type you'd actually use on a `jsonb` column — plain B-tree can't efficiently search _inside_ a JSON blob, GIN can.

Two other tricks worth having:

```sql
CREATE INDEX idx_active_users ON users (email) WHERE active = true;
CREATE INDEX idx_lower_email ON users (lower(email));
```

The first only indexes active users — smaller, faster, if most of your rows are inactive. The second indexes a _computed_ value, so `WHERE lower(email) = 'a@b.com'` can actually use it. A plain index on `email` wouldn't help there at all, because the stored value and the lowercased value aren't the same string.

## SQL you haven't used yet: CTEs and window functions

These are the two features that make people stop writing nested subqueries.

A **CTE** (Common Table Expression) lets you name a subquery so the final query reads top-to-bottom instead of inside-out:

```sql
WITH big_orders AS (
  SELECT customer_id, SUM(total) AS spent
  FROM orders
  GROUP BY customer_id
)
SELECT c.name, b.spent
FROM big_orders b
JOIN customers c ON c.id = b.customer_id
WHERE b.spent > 1000;
```

`big_orders` isn't a real table — it only exists for the duration of this query. You compute it once, then join to it like it was one.

A **window function** does something a plain `GROUP BY` can't: it calculates across a group of rows _without collapsing them into one row per group_.

```sql
SELECT name, department, salary,
       RANK() OVER (PARTITION BY department ORDER BY salary DESC) AS dept_rank
FROM employees;
```

`PARTITION BY department` splits the rows into per-department buckets. Within each bucket, `ORDER BY salary DESC` sorts highest-paid first, and `RANK()` numbers them. Every single employee row survives — you just get a rank column riding along. A `GROUP BY` version of this would've smashed everyone in a department down into one aggregated row; this doesn't.

## Code that lives inside the database

You can write functions that run inside Postgres itself, in SQL or in Postgres's own procedural language, PL/pgSQL:

```sql
CREATE FUNCTION add_tax(price numeric) RETURNS numeric AS $$
  SELECT price * 1.2;
$$ LANGUAGE sql;
```

The `$$ ... $$` is just a quoting style for the function body — lets you avoid escaping nightmares when the body itself contains quotes. `LANGUAGE sql` says this body is plain SQL; swap it for `plpgsql` and you get branching, loops, and variables inside the function, like a tiny procedural language bolted onto SQL.

Whether you'd actually _want_ logic living in the database instead of your Spring Boot service layer is a real design debate — but knowing it's possible matters, because triggers (code that fires automatically on insert/update/delete) lean on exactly this.

## Extensions: the actual Swiss Army knife mechanism

Everything above is built in. Extensions are how you bolt on capability Postgres doesn't ship with by default — and the install is one line:

```sql
CREATE EXTENSION pgvector;
```

- **PostGIS** — full geographic database: distances, shapes, routes.
- **pgvector** — vector storage and similarity search, the thing powering a lot of AI "search by meaning" features.
- **pg_trgm** — typo-tolerant fuzzy text matching.
- **pgcrypto** — encryption and hashing functions, callable from SQL.
- **postgres_fdw** — query a _different_ Postgres database as if its tables were local.

The reason this feels less like a bolt-on and more like a real part of the database: extensions use the same transactions, same indexes, same SQL syntax as everything else. PostGIS geometry columns get indexed with GiST, same as any other GiST use case — nothing about it is a separate system living beside Postgres.

## Scale and safety, briefly

A handful of things worth knowing exist, even without going deep on any of them yet:

- **Partitioning** — split one huge table into smaller physical pieces (say, by month), while your queries still treat it as one table.
- **Replication** — live copies of your database on other servers, for failover or spreading out read traffic.
- **Row-Level Security** — rules baked into the database that decide which _rows_ a given user is even allowed to see, enforced below your application code.
- **LISTEN/NOTIFY** — a built-in way for Postgres to push a message to your app the instant something changes, no polling.
- **Generated columns** — a column whose value is computed from other columns automatically, stored or virtual.

## Postgres vs. the SQLite you already know

||SQLite|PostgreSQL|
|---|---|---|
|What it is|A library linked into your app, one file|A server, many clients connect to it|
|Concurrent writers|Very limited|Many, because of MVCC|
|Extensibility|Minimal|Extensions, roles, replication, the works|
|Fits best|Embedded, local, tests, small apps|Anything production, multi-user, growing|

Neither one is the "better" database in the abstract — it's just that SQLite is scoped to be small and embedded, and Postgres is scoped to not need a second system bolted beside it.

## Where it actually costs you

It's not free lunch everywhere — running Postgres means running a server, tuning memory, and almost always sitting a connection pool like HikariCP in front of it (which you've already covered) because raw connections are expensive to open and close constantly. And for genuinely extreme workloads — massive-scale search, massive-scale time-series — a dedicated specialist system can still beat it. For the overwhelming majority of apps though, that tradeoff isn't close: one database with transactions, indexes, and extensions, instead of five systems that all have to agree with each other.


[[PostgreSQL]]