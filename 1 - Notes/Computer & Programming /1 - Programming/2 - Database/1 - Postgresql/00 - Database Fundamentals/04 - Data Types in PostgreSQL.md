
Data types in PostgreSQL are basically a label you put on a column saying what kind of value is allowed to live there — a number, a chunk of text, a date, a yes/no flag... whatever the data actually is. Every column has one, every function argument has one, every expression you write has one. Get the type right and PostgreSQL stores the value efficiently, checks it for you automatically, and lets you do the right kind of operations on it — you can't accidentally add two text strings together like they're numbers.

PostgreSQL happens to have one of the richer type systems out there. Past the basic numbers-and-text stuff, it ships with built-in types for JSON, arrays, UUIDs, IP addresses, even ranges of values. And it's strict about it — it won't quietly turn `'abc'` into a number just to be helpful. That strictness is annoying for about five minutes and then it's the thing saving you from a bug three months later.

Let's go through what you'll actually use, one group at a time.

## Numeric types

This covers counting, measuring, money — **anything that's a number**.

**Whole numbers:**

|Type|Size|Range (approx.)|
|---|---|---|
|`smallint`|2 bytes|−32,768 to 32,767|
|`integer` (or `int`)|4 bytes|−2.1 billion to 2.1 billion|
|`bigint`|8 bytes|−9.2 quintillion to 9.2 quintillion|

Default to `integer` unless you have a reason not to. Reach for `bigint` once a number could realistically blow past 2 billion — an event log's id, say. Only use `smallint` when you're genuinely sure the value stays small; it's not worth the premature optimization otherwise.

**Auto-increment ids:**

```sql
CREATE TABLE users (
    id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text
);
```

`GENERATED ALWAYS AS IDENTITY` is PostgreSQL counting for you — 1, 2, 3, and so on — so you never insert the id yourself. You might run into `serial` and `bigserial` in older material; same job, but `IDENTITY` is the one you should actually be writing now.

[[00 - Reason to use GENERATED ALWAYS]]

**Exact vs. approximate decimals** — this is the split that actually matters:

|Type|Behavior|Use it for|
|---|---|---|
|`numeric(p, s)` / `decimal`|Exact. No rounding surprises.|Money, prices, anything accounting touches|
|`real`|Approximate, 4 bytes|Scientific data where tiny errors are fine|
|`double precision`|Approximate, 8 bytes|Same idea, more precision|

```sql
price numeric(10, 2)
```

`10` is the precision — total digits allowed, before and after the decimal point combined. `2` is the scale — how many of those digits sit after the point. So this column is happy to hold `12345678.99`.

Here's why the exact/approximate distinction isn't pedantic: `real` and `double precision` store numbers in binary, and some decimal values just can't be represented exactly in binary — you'll see `0.1 + 0.2` come out as `0.30000000000000004` instead of `0.3`. `numeric` doesn't have that problem; you get exactly `0.3`. Never put money in `real` or `double precision` — it will bite you eventually.

## Text types

|Type|What it does|
|---|---|
|`text`|Any length. No limit.|
|`varchar(n)`|Up to `n` characters — longer values get rejected.|
|`char(n)`|Fixed length, pads short values out with spaces.|

In PostgreSQL, `text` and `varchar` perform identically — there's no hidden speed cost to `text`, so the habit of writing `varchar(255)` everywhere is really just a carryover from other databases that don't work that way. Default to `text`. Only bother with `varchar(n)` when you actually want the database enforcing a hard length cap — a 2-letter country code, that kind of thing. Skip `char(n)` pretty much entirely; the space-padding is a confusion generator more than anything useful.

```sql
name         text,
country_code varchar(2)
```

[[01 - Why not to use Char]]
## Boolean

```sql
is_active boolean DEFAULT true
```

A `boolean` holds `true`, `false`, or `NULL` (meaning "unknown"). PostgreSQL is pretty relaxed about what it'll accept on input — `true/false`, `'t'/'f'`, `'yes'/'no'`, `1/0` all work.

## Date and time types

|Type|Stores|Example|
|---|---|---|
|`date`|Just the date|`2026-10-25`|
|`time`|Just the time of day|`14:30:00`|
|`timestamp`|Date + time, no time zone|`2026-10-25 14:30:00`|
|`timestamptz`|Date + time, with time zone|`2026-10-25 14:30:00+00`|
|`interval`|A span of time|`3 days 4 hours`|

Use `timestamptz` for almost everything — here's the actual reason why. It stores the moment in UTC internally and converts it to whatever time zone is asked for when you read it back. A plain `timestamp` has no idea where it came from, so if your app is talking to servers in different time zones, they can end up disagreeing about what the same stored value actually means. `timestamptz` sidesteps that entirely.

```sql
created_at timestamptz DEFAULT now()
```

`DEFAULT now()` fills in the current time automatically if you don't supply one yourself.

`interval` lets you do date math directly:

```sql
SELECT now() + interval '7 days';
```

That gives you back the moment exactly one week from now.

## UUID

A UUID is a 128-bit identifier, and the chances of two of them colliding are so low you can treat it as "guaranteed unique" — even across completely separate databases.

```sql
id uuid DEFAULT gen_random_uuid() PRIMARY KEY
```

`gen_random_uuid()` is built into PostgreSQL 13 and up. Every new row gets something like `3f2b8c1e-9d4a-4c7e-8b21-5a6f7d9e0c12`. It's handy when ids get generated in more than one place at once, or when you'd rather not let people guess at ids just by counting up — `/orders/1`, `/orders/2`, and so on.

## JSON types

PostgreSQL will happily store a JSON document inside an ordinary column.

|Type|Storage|Notes|
|---|---|---|
|`json`|Stores the exact text|Keeps the original spacing and key order; slower to query|
|`jsonb`|Stores a parsed binary form|Faster to query, supports indexes|

Default to `jsonb` basically always.

```sql
CREATE TABLE events (
    id      integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    payload jsonb
);

INSERT INTO events (payload)
VALUES ('{"user": "ana", "tags": ["a", "b"]}');

SELECT payload->>'user' FROM events;
```

`->>` pulls a field out **as text** — that query returns `ana`. `->` pulls a field out **as JSON** instead, if you need to keep working with it as structured data rather than a string.

This is great when your data's shape keeps changing. If the shape is stable, you're usually better off with normal columns — don't reach for JSON just because it's flexible if you don't actually need the flexibility.

## Arrays

Any type becomes an array just by sticking `[]` on it.

```sql
tags text[]
```

```sql
INSERT INTO posts (tags) VALUES (ARRAY['java', 'spring']);
SELECT * FROM posts WHERE 'java' = ANY(tags);
```

`ARRAY[...]` builds the array itself. `ANY(tags)` checks whether a value shows up anywhere inside it.

Arrays are fine for small lists. Once the list starts growing, or you need to query individual items on their own — filter, join, index them — a separate table does that job properly; an array doesn't.

## Enumerated types (`enum`)

An `enum` is a type that only accepts a fixed list of values — nothing else gets through.

```sql
CREATE TYPE order_status AS ENUM ('pending', 'paid', 'shipped');

CREATE TABLE orders (
    id     integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    status order_status DEFAULT 'pending'
);
```

Anything outside that list gets rejected outright. The tradeoff: adding a new value later is easy, but renaming or removing one is awkward — PostgreSQL doesn't make that painless. If the set of allowed values is going to keep changing, a lookup table gives you more room to move.

## Other useful types

|Type|Purpose|Example|
|---|---|---|
|`bytea`|Raw binary data|A small file or a hash|
|`inet` / `cidr`|IP addresses and networks|`192.168.1.10`|
|`macaddr`|MAC addresses|`08:00:2b:01:02:03`|
|`int4range`, `daterange`, …|A range of values|`[2026-01-01, 2026-12-31)`|
|`point`, `polygon`, …|Basic geometry|`(1, 2)`|
|`tsvector`|Full-text search|A searchable document|
|`money`|Currency|Skip it — use `numeric` instead|

## Casting: moving between types

Two ways to convert a value from one type to another:

```sql
SELECT '42'::integer;          -- PostgreSQL shorthand
SELECT CAST('42' AS integer);  -- standard SQL
```

Both hand you back the number `42`. The `::` form is shorter, and it's the one you'll see all over PostgreSQL code in practice.

## NULL

`NULL` isn't really a type of its own, but it touches every type — it means "no value, unknown." Any column can hold it unless you've explicitly told PostgreSQL otherwise with `NOT NULL`. It's a genuinely different thing from `0` or an empty string, and comparisons with it behave specially too — `x = NULL` never evaluates to true, ever, so you have to write `x IS NULL` instead.

## Related: constraints, briefly

A **constraint** is a rule you bolt onto a column — `NOT NULL`, `UNIQUE`, `CHECK (price > 0)`, `PRIMARY KEY`. The type says what _kind_ of value is allowed; the constraint says _which_ of those values are actually allowed. In practice you're almost always using both together.

## Quick reference: what to reach for

|You want to store…|Use|
|---|---|
|A normal id or count|`integer` / `bigint`|
|Money or prices|`numeric(10, 2)`|
|Names, descriptions|`text`|
|True/false flags|`boolean`|
|A moment in time|`timestamptz`|
|A unique id across systems|`uuid`|
|Flexible document data|`jsonb`|
|A short list of values|`text[]`|
|A fixed set of options|`enum`|

## Pulling it all together

```sql
CREATE TABLE products (
    id         integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name       text NOT NULL,
    price      numeric(10, 2) CHECK (price >= 0),
    in_stock   boolean DEFAULT true,
    tags       text[],
    details    jsonb,
    created_at timestamptz DEFAULT now()
);
```

That's `id` auto-generating itself, `name` that can't come in empty, `price` as an exact decimal that can't go negative, `in_stock` defaulting to `true`, `tags` as a short list of labels, `details` for whatever flexible data shows up, and `created_at` stamping itself the moment the row is made.



[[PostgreSQL]]