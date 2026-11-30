

Production requirements are the set of things a system needs to have in place _before_ it's allowed to serve real users, on top of just working correctly in development. A feature can satisfy every functional requirement and every non-functional requirement on paper — the login endpoint logs people in, it responds in under 200ms — and still not be production-ready, because nothing tells you when it starts failing at 3am, nobody can roll back a bad deploy, and a single crashed instance takes the whole service down with it. Production requirements are the gap between "this works on my machine (or even in staging)" and "this can be trusted to run unattended, serving strangers, with money or data on the line."

This sits downstream of non-functional requirements rather than replacing them: an NFR like "99.9% uptime" is the _target_. Production requirements are the concrete operational capabilities you have to build so that target is actually achievable and verifiable in the real world — you can't hit an uptime number you have no way of measuring, and you can't recover from a failure you have no way of detecting.

## The categories

These aren't graded by "is the feature present" but by "would this survive an actual incident at 3am with nobody watching."

### Observability — logging, metrics, tracing

You can't fix what you can't see, and in production you generally aren't staring at a terminal when something breaks. Observability means the system tells you what's happening without you asking it to.

- **Logging** — structured, leveled logs (`INFO`, `WARN`, `ERROR`) with enough context to diagnose an issue after the fact, not just "something failed." You already made this decision explicitly for your SpringBootOnly project (Logback over Log4j 2).
- **Metrics** — numeric time-series data: request counts, error rates, latency percentiles, JVM heap usage, connection pool saturation. In a Spring Boot app this is usually Micrometer exposing data to Prometheus or a similar backend.
- **Tracing** — following a single request across multiple services (this is exactly what Zipkin, which you've already learned, gives you in a microservices setup).

```java
@GetMapping("/api/orders/{id}")
public ResponseEntity<OrderDto> getOrder(@PathVariable Long id) {
    log.info("Fetching order id={}", id);
    Order order = orderService.findById(id)
        .orElseThrow(() -> {
            log.warn("Order not found id={}", id);
            return new OrderNotFoundException(id);
        });
    return ResponseEntity.ok(OrderMapper.toDto(order));
}
```

Without this, an error in production is a mystery you reconstruct from guesswork. With it, you can answer "which requests failed, when, and why" directly from data.

### Health checks and readiness

A production system needs to be able to answer the question "am I okay right now?" programmatically, so infrastructure (a load balancer, an orchestrator) can act on the answer without a human involved.

- **Liveness** — is the process even running and not deadlocked?
- **Readiness** — is the process ready to accept traffic (e.g., has it finished connecting to the database)?

Spring Boot Actuator gives you both out of the box:

```properties
management.endpoints.web.exposure.include=health,info,metrics
management.endpoint.health.probes.enabled=true
```

A load balancer polling `/actuator/health/readiness` can automatically stop routing traffic to an instance that's still starting up, or one whose database connection pool has died — without anyone paging an engineer first.

### Alerting

Observability tells you something is wrong _if someone looks_. Alerting closes that gap by pushing the signal to a human (or an automated remediation) the moment a threshold is crossed — error rate above 5%, latency p99 above 1s, disk usage above 90%. The production requirement here isn't just "we have metrics," it's "someone gets notified before the customer does."

### Failure handling and resilience

Things fail in production that never fail in development: a downstream service times out, a database connection pool exhausts, a dependency returns malformed data. Production requirements here specify how the system degrades rather than assuming it never will.

- **Retries with backoff** — for transient failures (a brief network blip), instead of failing immediately.
- **Timeouts** — every external call (HTTP, database, queue) needs a bound, or a single slow dependency can exhaust your entire thread pool.
- **Circuit breakers** — stop calling a dependency that's clearly down, instead of piling up failed requests and making the outage worse.
- **Graceful degradation** — if the recommendation service is down, show the product page without recommendations instead of a 500 error.

```java
@CircuitBreaker(name = "paymentService", fallbackMethod = "paymentFallback")
public PaymentResult charge(Order order) {
    return paymentGateway.charge(order);
}

private PaymentResult paymentFallback(Order order, Throwable t) {
    return PaymentResult.queued(order.getId()); // queue it, don't fail the whole order
}
```

### Configuration and secrets management

A production requirement that trips up a lot of otherwise-correct code: configuration (database URLs, API keys, feature flags) must not be hardcoded or committed to source control, and it must differ per environment (dev/staging/prod) without a code change. This is exactly what your `spring.config.import` setup with external `credentials.properties` and Spring profiles already does — separating config from code is a production requirement, not just a style preference.

### Deployment safety — rollback and zero-downtime deploys

Shipping a bad change is inevitable eventually; the production requirement is that recovering from it is fast and doesn't require the system to go down.

- **Rolling deployments** — replace instances one at a time behind the load balancer, so there's no moment with zero healthy instances.
- **Rollback plan** — a known, tested way to revert to the previous version quickly, not "redeploy an old commit and hope."
- **Database migration safety** — migrations (Flyway, which you've used) need to be backward-compatible with the _previous_ version of the app during a rolling deploy, since old and new code run simultaneously for a window.

### Backup and disaster recovery

Data loss is treated as a "when," not an "if": disks fail, someone runs a bad `DELETE`, a region goes down. Production requirements here specify concrete, tested numbers:

- **RPO (Recovery Point Objective)** — how much data can you afford to lose? ("At most 5 minutes of writes.")
- **RTO (Recovery Time Objective)** — how long can you be down while recovering? ("At most 1 hour.")

A backup that's never been restored isn't a backup — it's an assumption. A real production requirement includes periodically testing the restore, not just scheduling the backup job.

### Security hardening

Beyond the functional security features (auth, password hashing — things you've already built), production hardening covers the operational side: TLS everywhere, secrets rotated on a schedule, dependency vulnerability scanning, rate limiting on public endpoints to blunt abuse, and the principle of least privilege for anything that touches the database or infrastructure (the app's database role shouldn't have `DROP TABLE` rights it never needs, for instance).

### Load and capacity testing

An NFR might say "handle 1,000 requests/second." A production requirement is that you've actually _proven_ it — run a load test (JMeter, Gatling, k6) against a realistic environment before the real traffic arrives, not after. This is also where you discover which of your earlier system-design assumptions (does the connection pool actually have enough connections? does the cache actually get hit at the rate you assumed?) hold up under real numbers instead of estimates.

### Documentation and runbooks

When something breaks at 3am, the engineer on call is often not the person who built the feature. A runbook — "if alert X fires, check Y, and if that doesn't resolve it, do Z" — turns an incident from a from-scratch investigation into a known procedure. This is as much a production requirement as any piece of code: an undocumented system is only operable by the one person who remembers how it works.

## How this differs from an NFR

An NFR states a _target_: "99.9% availability." A production requirement is a _capability needed to meet and verify that target_: health checks so a dead instance gets removed from rotation, alerting so someone knows before the SLA is breached, a rollback procedure so a bad deploy doesn't cause the outage in the first place. You can write a perfectly good NFR and still fail to meet it simply because nothing in the system was built to detect or respond to the failure — that's the specific gap production requirements exist to close.



[[System Design]]

