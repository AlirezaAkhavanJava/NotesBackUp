
Relational and non-relational databases solve the same basic problem — storing data so you can get it back later — but they go about it in almost opposite ways. One forces your data into a strict shape before it'll take it. The other shrugs and says "sure, whatever format you've got." Neither one is "better" — they're built for different jobs, and knowing which is which is going to save you from picking the wrong tool later.

## SQL databases

SQL (relational) databases store data in tables — rows and columns, like a spreadsheet, except every row has to follow the same structure. You define that structure — the schema — up front: this column is a number, that one's text, this one can't be empty. Once it's set, every row plays by those rules. That rigidity sounds annoying until you realize it's exactly what gives you guarantees: no row sneaks in with a missing field or the wrong data type. You query this data with SQL (Structured Query Language), which reads almost like English once you get used to it.

You already know PostgreSQL and SQLite, so you've got a head start here. For reference, here's who else is in this space:

- **MySQL** — open-source, extremely common for web apps, fast and simple to get running.
- **PostgreSQL** — open-source too, but goes further: handles complex queries, JSON columns, and lets you extend it with custom types and functions.
- **Oracle Database** — the enterprise heavyweight. Expensive, but built for massive scale.
- **Microsoft SQL Server** — Microsoft's RDBMS, common wherever a company is already deep in the Windows/Microsoft ecosystem.
- **SQLite** — no server, just a file. Perfect for embedded use, mobile apps, small tools — you're already using this one.

Here's a basic query:

```sql
SELECT name, age
FROM users
WHERE age > 25
ORDER BY name;
```

`SELECT` says which columns you want back, `FROM` says which table, `WHERE` filters the rows, and `ORDER BY` sorts the result. So this pulls every user older than 25, but only their name and age — not the whole row — sorted alphabetically.

## NoSQL databases

NoSQL is the "everything else" category — it covers any database that _doesn't_ force your data into fixed tables with a rigid schema. Instead of rows and columns, you might store a blob of JSON, a key pointing to a value, a wide column family, or a graph of connected nodes. No schema means no gatekeeping — you can throw in a new field on one record without updating the other million records that don't have it. That flexibility is the whole point: NoSQL databases are built for data that doesn't sit still in shape, and for scaling out across many machines instead of beefing up one machine.

The main players:

- **MongoDB** — stores documents (basically JSON, technically BSON under the hood). Good fit when your data is naturally nested or hierarchical.
- **Cassandra** — column-family store built for huge datasets spread across many servers with no single point of failure.
- **Redis** — key-value store that lives in memory, so it's fast — used for caching, session storage, real-time stuff.
- **CouchDB** — document store like MongoDB, but leans hard into replication and working offline.
- **DynamoDB** — AWS's managed NoSQL offering, built for low-latency reads and writes at scale without you managing any servers.

Here's the same query as before, but in MongoDB:

```javascript
db.users.find({ age: { $gt: 25 } }, { name: 1, age: 1 }).sort({ name: 1 });
```

`find()` takes two things here: a filter (`age` greater than 25 — `$gt` means "greater than") and a projection (only return `name` and `age`, the `1` just means "include this field"). Then `.sort({ name: 1 })` orders by name ascending. Same result as the SQL version — it just reads differently because there's no table and no columns, just documents with keys.

## What actually separates them

- **Schema** — SQL locks the shape in ahead of time. NoSQL doesn't — every document or row can look different.
- **Data model** — SQL is tables, period. NoSQL is documents, key-value pairs, columns, or graphs, depending on which database you pick.
- **Scaling** — SQL databases traditionally scale _up_ (bigger server, more RAM, more CPU). NoSQL databases scale _out_ (more servers, data spread across them).
- **Where each shines** — reach for SQL when your data is structured and consistent and you need to run complex queries across related tables. Reach for NoSQL when your data's shape varies, or you're dealing with a volume that needs to be spread across a cluster rather than crammed onto one machine.

One thing worth sitting with: this isn't really a binary choice you make once per project. Plenty of real systems use both — Postgres for the structured core of the app, Redis sitting in front of it for caching. The question isn't "which one is better" — it's "what shape is this particular piece of data, and how do I need to query it."


[[PostgreSQL]]
[[MongoDB]]