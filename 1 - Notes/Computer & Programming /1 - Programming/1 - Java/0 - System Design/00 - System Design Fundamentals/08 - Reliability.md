

Reliability is how well a system keeps doing what it's supposed to do, correctly, even when parts of it fail. It's not "does the system work" — it's "does the system keep working when a disk dies, a network link drops, a dependency times out, or a deploy goes wrong." A reliable system is one where failures are expected, planned for, and handled without the user noticing (or with as little damage as possible when they do notice).

This is different from **availability**, which is a narrower, measurable slice of reliability — the percentage of time the system is actually reachable and responding. A system can be "available" (it responds) but still unreliable (it responds with wrong data, or it's about to fall over under load). Reliability is the broader engineering property; availability is one number you use to track it.

### Why systems become unreliable

Every unreliable system traces back to one of these failure categories:

- **Hardware failures** — disks die, RAM gets corrupted, a whole machine or rack loses power. These are statistically guaranteed at scale: if you have 10,000 disks and each has a 1-in-1000 yearly failure rate, you're replacing ~10 disks a year as a matter of routine, not an emergency.
- **Software failures (bugs)** — a bad deploy, a memory leak, a null pointer under a specific input combination, a deadlock. Unlike hardware failures, these are correlated: the same bug can take down every instance of your service at once, because they're all running the same code.
- **Human errors** — misconfiguration, accidental `DROP TABLE`, deploying the wrong config to prod. Studies of large outages consistently find human error (often during routine operations, not emergencies) as a leading cause.
- **Dependency failures (cascading failures)** — your service is fine, but the payment gateway, the database, or a downstream microservice isn't. Without protection, their slowness becomes your slowness, and their outage becomes yours too.

Design for reliability means assuming each of these _will_ happen, and deciding in advance what the system does when they do.

### Measuring reliability: the vocabulary you'll see everywhere

- **MTBF** (Mean Time Between Failures) — average time a component runs before it fails.
- **MTTR** (Mean Time To Recovery/Repair) — average time to detect and fix a failure once it happens.
- **Availability** is usually expressed as a function of these two: `Availability = MTBF / (MTBF + MTTR)`. This is why reducing MTTR (fast detection + fast rollback) is often cheaper and more effective than chasing a higher MTBF (preventing every possible failure).
- **"The nines"** — availability is commonly expressed as a percentage of uptime per year:
    
    - 99% ("two nines") → ~3.65 days of downtime/year
    - 99.9% ("three nines") → ~8.76 hours/year
    - 99.99% ("four nines") → ~52.6 minutes/year
    - 99.999% ("five nines") → ~5.26 minutes/year
    
    Each additional nine costs disproportionately more engineering effort — this is why teams pick a target deliberately rather than chasing the maximum.
    
- **SLI** (Service Level Indicator) — an actual measured metric, e.g. "percentage of requests served in under 200ms."
- **SLO** (Service Level Objective) — the internal target for that SLI, e.g. "99.9% of requests under 200ms, measured over 30 days."
- **SLA** (Service Level Agreement) — the SLO turned into a contractual promise to customers, usually with a penalty if missed (credits, refunds). SLAs are typically looser than the internal SLO, to leave a safety margin.

### Core technique 1: redundancy and replication

The foundational idea: **no single component should be able to take the whole system down.** This means duplicating the things that can fail.

- **Replicated instances** — run N copies of a stateless service behind a load balancer. If one dies, traffic routes to the others.
- **Replicated data** — a database with a primary and one or more replicas. If the primary fails, a replica can be promoted (failover). Replication can be:
    - _Synchronous_: the primary waits for a replica to confirm the write before acknowledging it. Safer (no data loss on failover) but slower and reduces availability if the replica is slow or down.
    - _Asynchronous_: the primary acknowledges the write immediately and ships it to replicas afterward. Faster, but a primary crash can lose the last few writes.
- **Multi-zone / multi-region deployment** — redundancy isn't just "more servers," it's servers in physically/logically separate failure domains, so a single data center outage or AZ failure doesn't take everything down.

### Core technique 2: detecting failure fast

Redundancy is useless if the system doesn't know a component has failed.

- **Health checks** — a load balancer or orchestrator (e.g. Kubernetes) periodically pings an endpoint (`/healthz`). If it stops responding correctly, that instance is pulled out of rotation automatically.
- **Heartbeats** — nodes in a cluster periodically signal "I'm alive" to each other or to a coordinator; missing heartbeats trigger failover.
- **Timeouts** — every network call (DB query, HTTP call to another service) needs an explicit timeout. Without one, a hung dependency can hang your thread/connection pool indefinitely, which turns one slow dependency into a full outage of your own service (resource exhaustion).

### Core technique 3: handling failure gracefully once it's detected

This is the part most people skip, and it's where most of the interesting design decisions are.

**Retries with backoff.** If a call fails, retrying immediately often just hits the same overloaded dependency again, making things worse. The standard pattern is **exponential backoff with jitter**: wait progressively longer between retries, and add randomness so that many clients retrying at once don't all collide on the same retry schedule (the "thundering herd" problem).

**Circuit breakers.** If a dependency is clearly down, retrying at all is wasteful — it keeps tying up threads and connections. A circuit breaker tracks the failure rate of calls to a dependency and "trips open" after too many failures: further calls fail immediately (or fall back to a default) without even attempting the network call, for a cooldown period. After the cooldown, it lets a few test requests through ("half-open") to see if the dependency has recovered.

Here's what this looks like concretely in Spring Boot with Resilience4j, since you already work in that ecosystem:

```java
@Service
public class PaymentClient {

    private final RestClient restClient;

    @CircuitBreaker(name = "paymentService", fallbackMethod = "fallbackCharge")
    @Retry(name = "paymentService")
    public ChargeResult charge(ChargeRequest request) {
        return restClient.post()
                .uri("/charges")
                .body(request)
                .retrieve()
                .body(ChargeResult.class);
    }

    private ChargeResult fallbackCharge(ChargeRequest request, Throwable t) {
        return ChargeResult.queuedForRetry(request.orderId());
    }
}
```

```properties
resilience4j.circuitbreaker.instances.paymentService.failure-rate-threshold=50
resilience4j.circuitbreaker.instances.paymentService.sliding-window-size=20
resilience4j.circuitbreaker.instances.paymentService.wait-duration-in-open-state=10s
resilience4j.retry.instances.paymentService.max-attempts=3
resilience4j.retry.instances.paymentService.wait-duration=500ms
```

`failure-rate-threshold` is the percentage of failed calls (out of the sliding window) that trips the breaker open. `wait-duration-in-open-state` is the cooldown before it tries half-open again. The `fallbackMethod` is what runs instead of throwing when the breaker is open or retries are exhausted — here, queuing the charge instead of failing the whole checkout.

**Bulkheads.** Named after ship compartments that stop one flooded section from sinking the whole ship. In software, this means isolating resources (thread pools, connection pools) per dependency, so a slow or failing dependency can only exhaust _its own_ pool, not the one your core request path relies on.

**Idempotency.** If a client retries a request (because it timed out, not because it actually failed), the server must be able to handle the same operation arriving twice without double-charging a card or double-creating an order. This is usually done with an idempotency key: the client generates a unique key per logical operation, and the server stores which keys it has already processed, returning the original result for a repeat.

**Graceful degradation.** When a non-critical dependency fails, the system should degrade a feature rather than fail the whole request. If a recommendation service is down, show the product page without recommendations instead of a 500 error.

### A brief note on consistency trade-offs (CAP)

Reliability through replication runs into a fundamental limit, known as the CAP theorem: during a network partition, a distributed system must choose between **Consistency** (every node sees the same data) and **Availability** (every request gets a response). You can't have both during the partition. This is why some systems (e.g. a bank ledger) favor consistency and will reject requests rather than risk serving stale data, while others (e.g. a social media like-counter) favor availability and accept that different users might briefly see slightly different counts.

### Disaster recovery and chaos engineering

Two practices worth knowing the names of, since they come up in any serious reliability discussion:

- **Disaster recovery (DR)** planning defines **RTO** (Recovery Time Objective — how long you're allowed to be down) and **RPO** (Recovery Point Objective — how much data you're allowed to lose), and designs backups/failover procedures to meet them.
- **Chaos engineering** is deliberately injecting failures into a running system (killing instances, adding network latency) to verify your redundancy and failure-handling actually work, instead of discovering they don't during a real outage. Netflix's Chaos Monkey is the well-known example of this practice.


[[System Design]]

