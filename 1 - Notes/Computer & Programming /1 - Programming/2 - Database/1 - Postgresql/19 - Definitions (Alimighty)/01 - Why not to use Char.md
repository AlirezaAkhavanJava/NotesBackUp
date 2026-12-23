The main reason is that `CHAR(n)` **wastes space and introduces unnecessary behavior for most real-world applications.** In PostgreSQL, `VARCHAR(n)` or `TEXT` is generally preferable.

Let's understand why.

## **1. The difference**

PostgreSQL provides three character types:

|Type|Behavior|
|---|---|
|`CHAR(n)`|Fixed-length, blank-padded|
|`VARCHAR(n)`|Variable-length, maximum character limit|
|`TEXT`|Variable-length, no declared limit|

Consider:

```sql
CREATE TABLE users (
    a CHAR(10),
    b VARCHAR(10),
    c TEXT
);
```

Insert the same value into all three:

```sql
INSERT INTO users VALUES (
    'Alireza',
    'Alireza',
    'Alireza'
);
```

Conceptually:

```sql
CHAR(10)     → "Alireza   "
VARCHAR(10)  → "Alireza"
TEXT         → "Alireza"
```

`CHAR(10)` pads shorter values with spaces.

## **2. Why is that undesirable?**

**Reason 1: Unnecessary padding**

Suppose you store 10 million usernames, each averaging 7 characters.

With `CHAR(100)`:

- Every value is padded to 100 characters.
    
- You introduce unnecessary storage overhead.
    

With `VARCHAR(100)`:

- PostgreSQL stores the actual variable-length value.
    
- You don't pay for the unused maximum length.
    

**Reason 2: Strange comparison behavior**

PostgreSQL ignores trailing spaces when comparing `CHAR` values.

```sql
SELECT 'abc'::CHAR(5) = 'abc  '::CHAR(5);
```

Result:

```sql
true
```

This can produce surprising behavior when you're expecting exact string comparisons.

**Reason 3: No meaningful performance advantage**

`CHAR(n)` is not inherently faster than `VARCHAR(n)` in PostgreSQL.

In fact, PostgreSQL's documentation explicitly notes that `CHAR(n)` generally has no performance advantage and is often slower due to additional storage and processing costs.

Source: [PostgreSQL — Character Types](https://www.postgresql.org/docs/current/datatype-character.html?utm_source=chatgpt.com).

## **3. What should you use instead?**

For a production Spring Boot application:

|Field|PostgreSQL type|
|---|---|
|Email|`VARCHAR(255)`|
|Username|`VARCHAR(50)`|
|Password hash|`VARCHAR(255)`|
|First name|`VARCHAR(100)`|
|Description|`TEXT`|
|Product title|`VARCHAR(255)`|
|Country code|`CHAR(2)` (reasonable exception)|
|UUID|`UUID`|

## **4. My recommendation**

Use this mental model:

- `VARCHAR(n)`: When you want a maximum length enforced by the database.
    
- `TEXT`: When you want variable-length text without a declared maximum.
    
- `CHAR(n)`: Only when fixed-width, blank-padded semantics are actually desired.
    

One important PostgreSQL detail: `VARCHAR(n)` and `TEXT` have essentially identical storage and performance characteristics. Choosing `VARCHAR(255)` instead of `TEXT` is primarily about enforcing a data constraint, not saving storage.

**Bottom line:** Don't use `CHAR(n)` just because you know a field's maximum length. A maximum length and a fixed storage length are two different things.



[[PostgreSQL]]