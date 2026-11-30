

A trade-off is what happens when improving one quality of a system necessarily costs you some amount of another quality, and no available design lets you have the full amount of both at once. This isn't a sign of bad engineering — it's closer to a law of nature in system design: every component you add, every guarantee you strengthen, buys something at the expense of something else. The discipline isn't "find the design with no trade-offs" — that design generally doesn't exist. The discipline is identifying _which_ trade-off you're making, doing it deliberately instead of by accident, and picking the side that matches what the system actually needs.

This connects directly back to the quality attributes from the very first lesson in this series — scalability, availability, reliability, consistency, latency/throughput, maintainability. Trade-offs are what happens when you try to push two of those attributes at once and discover they pull in opposite directions.

## Why trade-offs exist at all

At the root, almost every system-design trade-off comes from one of a small number of physical or logical limits:

- **You can't have zero latency and perfect consistency across multiple locations** — information takes time to travel, so if two copies of data exist in different places, there's always a window where they disagree, unless you make every reader wait for that window to close (which costs latency).
- **You can't add redundancy without adding coordination cost** — the moment you have two copies of anything (a replica, a cache, a backup), something has to keep them in sync, and that syncing itself costs time, correctness risk, or both.
- **You can't optimize for an unknown future and an immediate deadline at the same time** — building in flexibility for requirements you don't have yet costs development time and complexity you're spending against requirements you do have right now.

Most named trade-offs you'll run into are just specific instances of one of these three.

## Consistency vs. Availability

This is the trade-off you already have the formal name for: the **CAP theorem**, introduced briefly back in the first lesson. Once a network partition happens between two parts of a distributed system, you have to choose: reject or delay requests until the two sides can agree (favoring **Consistency**), or answer anyway with whatever data you currently have, possibly stale (favoring **Availability**). You cannot do both during the partition — that's not a limitation of current technology, it's a provable result about distributed systems.

```java
// Favors Consistency: read goes to the primary, guaranteed latest data,
// but if the primary is partitioned/down, this call fails instead of
// returning a possibly-stale answer.
public Order getOrder(Long id) {
    return primaryDataSource.findOrderById(id); // no replica fallback
}

// Favors Availability: falls back to a replica if the primary is unreachable.
// The data might be a few milliseconds stale due to replication lag,
// but the caller always gets a response.
public Order getOrder(Long id) {
    try {
        return primaryDataSource.findOrderById(id);
    } catch (DataSourceUnavailableException e) {
        return replicaDataSource.findOrderById(id); // might be slightly behind
    }
}
```

Neither version is "correct" in the abstract — it depends entirely on what the system is for. A bank balance check leans toward consistency (showing a stale balance that lets someone overdraw is worse than a brief error). A social media like-count leans toward availability (showing a number that's five seconds stale is harmless; refusing to show the page at all is not).

## Latency vs. Throughput

Also introduced in the first lesson as a pair, this trade-off shows up constantly in practice: reducing the time for _one_ request often increases the total capacity to handle _many_ requests, and the reverse is just as common.

```java
// Low latency per request: each item processed and sent immediately.
public void processOrders(List<Order> orders) {
    for (Order order : orders) {
        paymentGateway.charge(order); // one network call per order
    }
}

// Higher throughput via batching: fewer network round-trips overall,
// but each individual order now waits for the batch to fill up or time out
// before it's actually charged — worse latency for that one order.
public void processOrdersBatched(List<Order> orders) {
    List<List<Order>> batches = partition(orders, 50);
    for (List<Order> batch : batches) {
        paymentGateway.chargeBatch(batch); // one network call per 50 orders
    }
}
```

The batched version does more total work per second (higher throughput) but makes any single order wait longer for its batch to be ready (higher latency for that one item). Whether that's a good trade depends on whether your bottleneck is "too many requests overwhelming the gateway" (batching helps) or "users waiting too long for confirmation" (batching hurts).

## Strong consistency vs. performance (the caching trade-off)

This is the practical, everyday version of the CAP trade-off, and it's the one you'll hit constantly once you're working with Redis. A cache exists specifically to trade consistency for speed: you accept that the cached value might be out of date for some window of time (the TTL) in exchange for not hitting the database on every single read.

```java
@Cacheable(value = "products", key = "#id")
public Product getProduct(Long id) {
    return productRepository.findById(id).orElseThrow();
}
```

The moment this annotation is added, you've made a trade-off explicit: reads are now fast and cheap on the database, but a price update won't be visible to callers until the cache entry expires or is explicitly evicted. That's not a bug to be embarrassed about — it's the entire point of caching. The actual engineering work is choosing a TTL (or an invalidation strategy) that matches how stale the data is allowed to be for this specific use case: a product's description can tolerate a 10-minute-stale cache; its current stock count during a flash sale probably can't.

## Normalization vs. denormalization

A classic trade-off in data modeling that you've already brushed up against in your DDL and entity-design learning. A normalized schema avoids duplicating data — each fact lives in exactly one table — which keeps writes simple and guarantees there's never a disagreement between two copies of the same fact. The cost is that reads which need data from several related facts require joins, which get expensive as tables grow.

```sql
-- Normalized: order_items references products, no duplicated data
CREATE TABLE order_items (
    order_id INT REFERENCES orders(id),
    product_id INT REFERENCES products(id),
    quantity INT
);
-- Reading an order's items with product names requires a JOIN every time
```

```sql
-- Denormalized: product name copied directly onto the order item
CREATE TABLE order_items (
    order_id INT REFERENCES orders(id),
    product_id INT,
    product_name_snapshot VARCHAR(255), -- duplicated, but no JOIN needed to read
    quantity INT
);
-- Fast to read, but if the product's real name changes later,
-- this stored copy does NOT update — which is actually desirable here,
-- since an order should show the name as it was at purchase time
```

Interestingly, this example shows a trade-off that flips depending on intent: the denormalized version isn't a flaw here, because an order _should_ freeze the product name at the time of purchase — a genuinely correct use of denormalization. The same technique used on, say, a user's display name copied onto every comment they've ever made would be a liability, because now an edited username has to be propagated everywhere it was duplicated, or every old comment shows the wrong name.

## Simplicity vs. flexibility

A monolith is simpler to build, test, deploy, and reason about than a set of microservices — one codebase, one deployment, one transaction boundary. Microservices trade that simplicity for independent scalability and deployability (the system-design conclusion from the architecture lesson, where scale requirements pushed toward microservices). The trade-off cuts the other way too: a small team building a system with uncertain, evolving requirements usually loses more from the operational overhead of running five services than it gains from an independent-scaling benefit it doesn't need yet.

```
Monolith:         Client → Spring Boot app (all modules) → PostgreSQL
                  Simple to run, simple to reason about, scales as one unit.

Microservices:    Client → API Gateway → [Order Service, User Service, ...] → separate DBs
                  Each service scales/deploys independently,
                  but now you need service discovery, distributed tracing,
                  inter-service failure handling — all genuine added cost.
```

Choosing microservices before you actually have the scale or team-size problem that justifies them is a trade-off made backwards: you pay the full organizational-constraint cost (more moving parts, more things that can fail independently, more coordination needed between teams) without yet collecting the benefit it was supposed to buy.

## How to actually reason about a trade-off instead of guessing

The pattern across every example above is the same four-step check:

1. **Name both sides explicitly.** "Adding a cache trades consistency for read latency" — not just "let's add a cache," which hides that a cost exists at all.
2. **Ask what the requirement actually demands.** Does _this_ piece of data need to be perfectly fresh (a bank balance), or is some staleness tolerable (a product description)? The non-functional requirements from the earlier lesson are exactly what answers this.
3. **Check it against constraints, not preference.** A regulatory constraint might forbid the "stale is fine" answer outright, regardless of what performance gains it offers — this is where the constraints lesson folds back in: constraints can eliminate one side of a trade-off entirely before you even weigh it.
4. **Make the choice reversible where you can.** A `@Cacheable` annotation is cheap to remove if the TTL turns out wrong. A sharding scheme baked into your primary keys is extremely expensive to undo later. When a trade-off is close, prefer the option that's cheaper to walk back if it turns out to be the wrong call.

A design document that lists requirements and constraints but never states the trade-offs it made to satisfy them is incomplete — it's hiding the actual reasoning behind the architecture, which is exactly the reasoning the next engineer (or future you) will need in order to know whether a given decision is still the right one once the requirements change.


[[System Design]]

