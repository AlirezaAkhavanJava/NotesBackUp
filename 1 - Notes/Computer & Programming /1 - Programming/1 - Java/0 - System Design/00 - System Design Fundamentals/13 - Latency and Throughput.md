

You already have the definitions of these two from the performance lesson — what's worth going deeper on now is how they actually interact, because they aren't independent knobs. Pushing on one often pulls the other in the opposite direction, and the lever that connects them is concurrency: how many operations the system is handling at once.

### The utilization curve: why latency explodes as you approach capacity

This follows directly from Little's Law. Picture a single-server queue — one worker, requests arriving and waiting their turn. As the arrival rate approaches the server's maximum processing rate (utilization approaches 100%), the average wait time doesn't rise gently — it rises steeply, heading toward infinity as utilization nears full capacity. This is the core result from queueing theory (formally, for a simple M/M/1 queue, expected wait time is proportional to `ρ / (1 − ρ)` where `ρ` is utilization): at 50% utilization, queueing delay is small; at 90%, it's already large; at 99%, it dominates everything.

This is why a server at "90% CPU" isn't twice as bad as one at 45% — it's often an order of magnitude worse in terms of latency, because requests are now spending most of their time waiting in a queue rather than being processed. It's also why capacity planning targets headroom (running at 50-70% utilization under normal load) rather than running hot right up to the edge: the last bit of throughput you'd squeeze out by running closer to 100% costs a disproportionate amount of latency.

### The direct trade-off: batching helps throughput, hurts latency

Many of the techniques that improve throughput do so specifically by _delaying_ individual requests to process them together, which directly costs latency for each one:

```java
// Low latency per message, but throughput suffers:
// a network round trip for every single message.
public void sendEvent(Event event) {
    kafkaTemplate.send("events", event);
}
```

```java
// Higher throughput — fewer round trips overall — but now
// each message waits up to `lingerMs` before it's actually sent.
// That wait is latency you're deliberately trading for throughput.
properties.put(ProducerConfig.LINGER_MS_CONFIG, 20);
properties.put(ProducerConfig.BATCH_SIZE_CONFIG, 16384);
```

`linger.ms` is a direct, explicit dial on exactly this trade-off: it tells the producer to wait up to 20ms collecting more messages into a batch before sending, buying throughput at the cost of making every individual message up to 20ms slower. The same shape shows up anywhere batching appears — a database bulk-insert job, a write-behind cache, a nightly aggregation pipeline — batching always means "wait a bit longer per item, in exchange for doing more items per round trip."

This means the two aren't both maximized by the same design: a system tuned purely for lowest possible latency processes each request immediately and alone; a system tuned purely for highest possible throughput batches aggressively and accepts individual delay. Most real systems pick a deliberate point between these, and that point should be a conscious decision driven by what the workload actually needs — not an accident of default configuration.

### Techniques specifically for reducing latency: do work in parallel, not in sequence

When several independent pieces of work are needed to answer one request, running them sequentially adds their latencies together; running them concurrently only costs the slowest one. This pattern — called **scatter-gather** (or fan-out/fan-in) — is one of the highest-leverage latency techniques available when a request genuinely depends on multiple independent calls:

```java
// Sequential: total latency = sum of all three calls.
Inventory inventory = inventoryClient.check(productId);     // 80ms
Pricing pricing = pricingClient.getPrice(productId);         // 60ms
Reviews reviews = reviewClient.getReviews(productId);        // 100ms
// total ≈ 240ms
```

```java
// Parallel fan-out: total latency ≈ the slowest call, not the sum.
CompletableFuture<Inventory> inventoryFuture =
        CompletableFuture.supplyAsync(() -> inventoryClient.check(productId));
CompletableFuture<Pricing> pricingFuture =
        CompletableFuture.supplyAsync(() -> pricingClient.getPrice(productId));
CompletableFuture<Reviews> reviewsFuture =
        CompletableFuture.supplyAsync(() -> reviewClient.getReviews(productId));

CompletableFuture.allOf(inventoryFuture, pricingFuture, reviewsFuture).join();
// total ≈ 100ms — bounded by the slowest call, not their sum
```

This only helps when the calls are genuinely independent (none needs another's result) — if `pricingClient` needed the inventory result first, they'd have to stay sequential regardless.

### The reverse technique for throughput: parallelism across requests, not within one

Scatter-gather parallelizes the _parts of a single request_. A different and equally important technique parallelizes _across many separate requests_ — simply handling more of them concurrently, which is what thread pools, connection pools, and virtual threads (from your concurrency lessons) all exist to enable. Throughput, by Little's Law, is bounded by how much concurrency the system can sustain divided by how long each request takes — so increasing safe concurrency is a direct throughput lever, right up until you hit the utilization wall described above, at which point adding more concurrency stops helping and starts actively hurting latency instead.

### Putting the two levers together

There's a genuine ceiling here worth naming: you cannot improve both latency and throughput indefinitely with the same resources — at some point, more throughput requires more concurrency, and more concurrency past a certain utilization makes latency worse. The way past that ceiling isn't a clever trick with the existing resources, it's adding more capacity (horizontal scaling, from your scalability lesson) so the system operates further from its utilization wall in the first place. This is the real, concrete reason scalability and performance are taught as related but separate concerns: performance techniques get you to the edge of what your current capacity allows; scalability is what moves that edge further out.


[[System Design]]

