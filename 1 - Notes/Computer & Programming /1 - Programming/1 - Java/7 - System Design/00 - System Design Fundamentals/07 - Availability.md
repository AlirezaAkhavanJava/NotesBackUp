

Availability is the proportion of time a system is capable of responding to requests, measured over some period. It's a narrower claim than "the system works" — availability only asks "is something there to answer," not "is the answer correct." A service that responds instantly to every request with the wrong data is, by this definition, perfectly available and simultaneously unreliable (reliability was the attribute I distinguished from availability back in the first system-design lesson for exactly this reason). Keeping the two separate matters because the engineering techniques that improve one don't automatically improve the other — a redundant server behind a load balancer raises availability but does nothing to catch a bug that returns wrong totals.

Availability is usually expressed as a percentage of uptime over a year or month, written in "nines," because the gap between each nine represents an order-of-magnitude difference in how much downtime is tolerated:

|Availability|Downtime per year|Downtime per month|
|---|---|---|
|99%|~3.65 days|~7.3 hours|
|99.9%|~8.76 hours|~43.8 minutes|
|99.99%|~52.6 minutes|~4.38 minutes|
|99.999%|~5.26 minutes|~26.3 seconds|

Going from 99.9% to 99.99% doesn't mean "a bit more careful engineering" — it means the system can no longer afford to be down for a routine deploy without automated rollback, can't tolerate a single instance crashing without an already-running replacement, and generally requires a different category of infrastructure, not just better code.

## Availability is produced by redundancy, not by writing correct code

This is the core mechanism, and it's the same idea introduced briefly in the first lesson's "load balancer" building block: a single instance of anything is a single point of failure, no matter how well it's written. If there's exactly one server, one database, one network path, then the moment that one thing goes down, availability drops to zero regardless of code quality. Availability is bought by having more than one of the critical things, so that the failure of one doesn't take down the whole system.

```
No redundancy — a single point of failure:
Client → Spring Boot (1 instance) → PostgreSQL (1 instance)
If either box dies, the system is down. 100% of availability risk sits on two machines.

With redundancy:
Client → Load Balancer → Spring Boot (N instances) → PostgreSQL Primary + Replica
If one app instance dies, the load balancer routes around it.
If the primary database dies, a replica can be promoted to take over.
```

Notice this is literally the same diagram built up step by step in the very first lesson of this series — that wasn't only a scalability story. The same load balancer and replica setup that lets the system handle more traffic is also what makes the system available when a piece of it fails. Scalability and availability are solved with overlapping infrastructure, which is part of why they're easy to conflate — but they answer different questions: scalability is "can it handle more," availability is "does it keep answering at all."

## Health checks: how redundancy actually gets used correctly

Having multiple instances only helps availability if something is actively checking which instances are actually healthy and routing around the ones that aren't. This is exactly the readiness/liveness distinction from the production-requirements lesson — availability in production is not just "run three instances," it's "run three instances, and automatically stop sending traffic to any instance that stops answering correctly."

```properties
management.endpoints.web.exposure.include=health
management.endpoint.health.probes.enabled=true
```

A load balancer polling `/actuator/health` can pull a sick instance out of rotation within seconds, before a human notices anything. Without that check, redundancy is theoretical — you have three servers, but if the load balancer keeps sending traffic to the one that's hanging, you haven't actually gained availability from having the other two.

## Failover and the trade-off it carries

When a redundant component takes over for a failed one — a replica promoted to primary, a standby instance taking traffic — that's called failover. Failover is what turns redundancy into actual uptime, but it isn't instantaneous or free, and this connects directly to the consistency-vs-availability trade-off from the last lesson. If a database primary fails and a replica is promoted, any write that hadn't yet replicated to that replica is gone — the system stayed available, but at the cost of losing a small window of the most recent writes. That's the CAP theorem showing up concretely: the decision to fail over and keep answering requests is a decision to prioritize availability over having a perfectly consistent view of the most recent data.

```java
// Favors availability during a primary outage: fails over to a replica
// automatically. The trade-off: any writes not yet replicated are lost,
// and the replica might be a few milliseconds behind.
public Order getOrder(Long id) {
    try {
        return primaryDataSource.findOrderById(id);
    } catch (DataSourceUnavailableException e) {
        return replicaDataSource.findOrderById(id);
    }
}
```

This is the same code shown in the trade-offs lesson, and it's worth noticing it twice: it's both an availability technique and a consistency trade-off at the same time. Most concrete availability mechanisms are like this — they aren't a separate toolbox, they're the redundancy and trade-off ideas from the earlier lessons applied specifically to the question "does the system keep responding."

## What actually brings availability down

It helps to name the specific failure categories redundancy and failover are defending against, since "more servers" doesn't uniformly protect against all of them:

- **Hardware failure** — a disk dies, a machine loses power. Solved by redundant instances across different physical machines.
- **Software crashes** — a memory leak eventually OOMs the JVM, an unhandled exception kills a thread pool. Solved by health checks plus automatic restart (Spring Boot Actuator + something like a process supervisor or container orchestrator restarting a failed instance).
- **Deployment failures** — a bad release itself causes the outage. Solved by the rolling-deployment and rollback practices from the production-requirements lesson — redundancy doesn't help if every instance is running the same broken code.
- **Dependency failures** — a downstream service (payment gateway, email provider) goes down and takes you down with it, if you let it. Solved by the resilience patterns from the production-requirements lesson: timeouts, circuit breakers, graceful degradation.
- **Correlated failures** — all your redundant instances are in the same data center, and the data center loses power. Redundancy only protects you against _independent_ failures; if every replica shares the same failure domain (same rack, same availability zone, same region), you haven't actually bought the protection you think you have. This is why cloud providers sell "multi-AZ" and "multi-region" deployments as a distinct, more expensive tier of availability — they're paying to make failures genuinely independent.

## SLA, SLO, and SLI — how availability targets actually get tracked

These three terms show up constantly around availability specifically, and they're easy to mix up:

- **SLI (Service Level Indicator)** — the actual measured value: "99.95% of requests succeeded this month." This is a number you compute from logs/metrics.
- **SLO (Service Level Objective)** — the internal target you're aiming for: "we want the SLI to stay above 99.9%." This is the non-functional requirement, in the earlier lesson's sense — a threshold with a condition.
- **SLA (Service Level Agreement)** — an external, often contractual promise to a customer, usually with a penalty attached if missed: "99.9% uptime, or you get a service credit." This is where availability stops being a purely engineering concern and becomes a constraint, in the sense of the constraints lesson — a legal/organizational line, not just a goal.

The relationship matters in practice: the SLO should always be stricter than the SLA. If you promise customers 99.9% in a contract, but your internal target is also exactly 99.9%, you have zero margin — any blip breaches the contract. Teams typically set the SLO a notch tighter (say, 99.95% internally) specifically to leave room to notice and respond to degradation before it becomes an SLA violation.

[[System Design]]

