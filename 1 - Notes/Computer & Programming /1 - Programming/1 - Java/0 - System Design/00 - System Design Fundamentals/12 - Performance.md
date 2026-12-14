

Performance is how quickly and efficiently a system does its work, for a given amount of load. It's easy to confuse this with scalability, so it's worth drawing the line clearly: scalability is about what happens as load _grows_ — can you add resources to keep up. Performance is about how good the system is _right now_, at the load it's already handling — is a single request fast, and is the hardware being used efficiently to serve it. A system can be perfectly scalable (throw more servers at it, it keeps up) while still being slow per-request because of bad algorithms or wasteful I/O; scaling out just hides a performance problem behind more hardware, it doesn't fix it.

### The two numbers that actually matter: latency and throughput

- **Latency** is how long a single operation takes, from request to response. Measured in time (ms, μs).
- **Throughput** is how many operations the system completes per unit of time. Measured in a rate (requests/sec, rows/sec).

These two aren't the same thing and don't always move together. A batch job that processes a million records in an hour has excellent throughput but each individual record might take a while to show up in results — bad latency for that one record. A system handling one request at a time with no queuing has great latency per request but terrible throughput. Which one matters depends entirely on what you're building: a user-facing API cares about latency (nobody wants to wait); a nightly ETL pipeline cares about throughput (nobody's watching a single row).

### Why you measure percentiles, not averages

If you only look at average latency, you can be badly misled. Say 95 requests take 10ms and 5 requests take 2000ms — the average is about 110ms, which makes the system look fine, but it hides the fact that 1 in 20 users is waiting two full seconds. This is why performance is reported in **percentiles**:

- **p50 (median)** — half of requests are faster than this.
- **p95** — 95% of requests are faster than this; the slowest 5% are worse.
- **p99 / p99.9** — the tail. This is where the truly bad experiences live, and it matters more than it sounds like it should: if a user's page load depends on 20 backend calls, and each one has a 1% chance of hitting the slow p99 tail, there's roughly an 18% chance _that page_ hits at least one slow call. Tail latency compounds across a request's dependencies, which is why high-traffic systems obsess over p99, not the average.

### Little's Law: connecting latency, throughput, and concurrency

There's a deceptively simple formula from queueing theory that's extremely useful for sizing things like thread pools and connection pools:

**L = λ × W**

Where `L` is the average number of requests in the system at once (concurrency), `λ` (lambda) is the arrival rate (throughput), and `W` is the average time each request spends in the system (latency).

Concretely: if your service handles 200 requests/sec (`λ = 200`) and each request takes 50ms on average (`W = 0.05s`), then at any given moment you have `L = 200 × 0.05 = 10` requests in flight simultaneously. This tells you directly how big your thread pool or connection pool needs to be to avoid queuing — if your pool has fewer than 10 usable threads/connections, requests start backing up and latency climbs, which (by the same formula, now working against you) makes `L` climb further. This is exactly the formula behind sizing decisions for things like HikariCP's pool size or a thread pool executor's core size.

### Find out where the time actually goes before optimizing anything

The single most common mistake in performance work is guessing at the bottleneck instead of measuring it. "This feels slow, let me optimize this loop" is usually wrong — the actual cost is almost always somewhere less obvious (a blocking network call, an unindexed query, excessive object allocation). The correct order of operations is: **profile first, then optimize the thing the profiler actually points at.** A Java profiler (async-profiler, JFR/Java Flight Recorder, or even a simple `@Timed` metric around suspicious code) will show you real numbers instead of intuition.

Broadly, slow code falls into one of two categories, and the fix is different for each:

- **CPU-bound** — the processor is genuinely busy computing (serialization, hashing, image processing, complex business logic). Fix: better algorithms, parallelism across cores.
- **I/O-bound** — the thread is mostly _waiting_ (on a database, a network call, a disk read), not computing. Fix: reduce the number of I/O round trips, or stop blocking a thread while waiting (this is exactly what non-blocking I/O and virtual threads solve, which you've already covered in your concurrency lessons).

### Algorithmic complexity still matters at scale

A performance problem that doesn't show up with 100 rows of test data can become catastrophic with 10 million rows in production, because the _shape_ of the cost curve matters more than the constant factor once data grows large enough:

```java
// O(n²): for each product, scan the whole discount list again.
// Fine at 50 products. Falls over at 50,000.
for (Product product : products) {
    for (Discount discount : discounts) {
        if (discount.appliesTo(product)) {
            product.applyDiscount(discount);
        }
    }
}
```

```java
// O(n): build a lookup once, then it's a single map access per product.
Map<Long, List<Discount>> discountsByProductId = discounts.stream()
        .collect(Collectors.groupingBy(Discount::productId));

for (Product product : products) {
    discountsByProductId.getOrDefault(product.getId(), List.of())
            .forEach(product::applyDiscount);
}
```

This is often the single highest-leverage performance fix available: no infrastructure change, no new hardware, just a better data structure.

### The N+1 query problem

This is specifically worth knowing because it's one of the most common real-world performance bugs in exactly the stack you work in — Spring Data JPA. It happens when fetching a list of entities triggers one query for the list, then an _additional_ query for each entity's related data:

```java
// 1 query to get all orders, then N more queries —
// one per order — to lazily load each order's customer.
List<Order> orders = orderRepository.findAll();
for (Order order : orders) {
    System.out.println(order.getCustomer().getName()); // triggers a query, per order
}
```

```java
// 1 query total: the JOIN FETCH tells Hibernate to pull
// customers in the same query instead of lazily, one at a time.
@Query("SELECT o FROM Order o JOIN FETCH o.customer")
List<Order> findAllWithCustomer();
```

With 1,000 orders, the first version issues 1,001 round trips to the database; the second issues 1. Each round trip carries real network latency, so this single pattern is responsible for a huge share of "why is this endpoint slow" bugs in JPA-based apps — worth specifically checking for whenever a list endpoint feels slower than it should.

### Reducing round trips in general

The N+1 problem is really a specific case of a broader principle: every network round trip costs latency, so **batching** multiple operations into fewer round trips is almost always a win. This shows up everywhere — sending one bulk insert instead of 500 individual inserts, fetching a batch of cache keys in one Redis `MGET` instead of 500 separate `GET`s, or combining several small HTTP calls to a dependency into one combined call if the API supports it. The cost of a round trip (network latency) is usually far larger than the cost of the actual work once you're there, which is exactly why reducing round-trip _count_ tends to matter more than shaving the final processing.

### A JVM-specific note: GC pauses and tail latency

You already know how the JVM heap and garbage collector work from your JVM memory lesson — the piece worth connecting here is specifically how it shows up in performance numbers: a GC pause (even a short one) is exactly the kind of thing that creates the tail-latency spikes a p99 chart reveals, because that pause affects whatever thread happens to be running a request at that moment, even if the "average" case never touches the garbage collector at all. This is one of the reasons production tuning looks at GC pause times (not just throughput or heap usage) as its own performance metric.

[[System Design]]

