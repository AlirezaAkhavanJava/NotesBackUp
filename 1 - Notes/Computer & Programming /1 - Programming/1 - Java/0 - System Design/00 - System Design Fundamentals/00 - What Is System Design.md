![[System Design.png]]

System design is the discipline of deciding how the different pieces of a software system — servers, databases, caches, queues, networks — fit together so that the whole thing meets a goal: handling a certain amount of traffic, staying available when parts fail, keeping data correct, and staying maintainable as it grows. It sits one level above writing code. Where a class diagram or a REST controller answers "how do I implement this one feature," system design answers "how do I structure this entire service so it still works at 10x the users, survives a server dying at 3am, and doesn't become unmaintainable in two years."

It's not one technique — it's a set of trade-offs you learn to reason about, because almost nothing in system design is free. Every decision (add a cache, add a replica, split a database) buys you something and costs you something else. Good system design is being explicit about which trade-off you're making and why, rather than copying a popular architecture without understanding what it assumes.

## High-level design vs. low-level design

People usually split "system design" into two zoom levels:

- **High-Level Design (HLD):** the boxes-and-arrows view — which services exist, how they talk to each other, what database each uses, where the cache sits, how a request flows end to end. This is what most "system design interview" questions are actually testing.
- **Low-Level Design (LLD):** zooming into one box — the actual classes, interfaces, and method signatures inside a single service. This is closer to what you already do when you design a JPA entity or a Spring service layer.

Most of what people mean by "system design" as a standalone topic is HLD. LLD is closer to OOP design, which you've already been building up through your Java learning.

## The quality attributes you're actually designing for

Every system design decision is in service of one or more of these. You can't maximize all of them at once — that's the core tension of the whole field.

- **Scalability** — can the system handle more load (more users, more data, more requests) by adding resources, without a full rewrite? Usually split into:
    - _Vertical scaling_: bigger machine (more CPU/RAM on one PostgreSQL server).
    - _Horizontal scaling_: more machines (running 5 instances of a Spring Boot app behind a load balancer instead of 1).
- **Availability** — what fraction of the time the system is up and responding. Usually expressed as "nines" (99.9%, 99.99%...). Achieved mainly through redundancy: if one instance of your Spring Boot app crashes, another one is already running and takes the traffic.
- **Reliability** — does the system do the correct thing consistently, not just respond at all? A service that's "up" but returning wrong data is available but not reliable.
- **Consistency** — when data changes, do all parts of the system see the same value, and when? This becomes a real design decision once you have more than one copy of data (e.g., a PostgreSQL primary plus read replicas, or a Redis cache next to the database).
- **Latency vs. throughput** — latency is how long one request takes; throughput is how many requests the system handles per second. You can often trade one for the other (batching requests improves throughput but adds latency to each individual request).
- **Maintainability** — can engineers who aren't you understand, extend, and fix this system later? Often sacrificed first under deadline pressure, and the thing that bites hardest later.

## The building blocks

These are the pieces you combine when actually drawing a design. You already know several of them from your own stack:

- **Load balancer** — sits in front of multiple instances of a service and spreads incoming requests across them. This is what makes horizontal scaling of a Spring Boot app possible: run 3 instances, put a load balancer (e.g., Nginx, which you've already set up) in front, and it routes traffic to whichever instance is healthy and least busy.
- **Cache** — a fast, usually in-memory store (Redis, which you're learning next) that sits between the app and the database to avoid repeating expensive queries. The design question is always: what do you cache, for how long (TTL), and how do you keep it from serving stale data (cache invalidation).
- **Database scaling techniques:**
    - _Replication_ — copies of the same database (e.g., PostgreSQL primary-replica setup) so reads can be spread across replicas while writes go to the primary.
    - _Sharding_ — splitting one logical database into multiple physical databases by some key (e.g., users A–M on shard 1, N–Z on shard 2), so no single machine has to hold all the data.
    - _Indexing_ — you already know this from PostgreSQL DDL; it's a system-design-level decision too, because a missing index on a hot query path can be the actual bottleneck, not the architecture.
- **Message queue** — (Kafka, RabbitMQ, etc.) lets one part of the system hand off work to another part asynchronously instead of waiting for it. Example: a Spring Boot controller accepts an order, pushes a message onto a queue, and returns immediately — a separate consumer processes the order (charges payment, sends email) without the user waiting for all of that.
- **CDN (Content Delivery Network)** — caches static assets (images, JS, CSS) at servers geographically close to users, so they don't all hit your origin server.
- **API Gateway** — a single entry point in front of multiple backend services, handling routing, auth, and rate limiting in one place instead of in every service.

## How a system design is actually built up

A typical approach, whether in an interview or in real engineering work, follows roughly this order:

1. **Clarify requirements.** Functional (what must the system do?) and non-functional (how many users, how much data, what latency is acceptable, how critical is availability?). Non-functional requirements are what actually drive the architecture — "500 users" and "500 million users" lead to completely different designs for the same feature.
2. **Estimate scale.** Rough back-of-envelope math: requests per second, storage growth per year, read/write ratio. This tells you whether you even need a cache, a replica, or sharding — many systems never need the heavy machinery.
3. **Draw the high-level design.** Client → API layer → service logic → database, adding components (cache, queue, load balancer) only where the requirements from step 1–2 justify them.
4. **Deep-dive specific pieces.** Pick the hardest part (often: how is data modeled, how do writes stay consistent, how does the system handle a traffic spike) and design that in more detail.
5. **Discuss trade-offs and failure modes.** What happens if the cache goes down? If a database replica lags? This is where you show you understand the costs of the choices from step 3, not just the benefits.

## A concrete walkthrough

Say you have a Spring Boot REST API backed by PostgreSQL, and it starts slowing down under load. The system-design reasoning looks like this:

```
Client → Spring Boot (1 instance) → PostgreSQL
```

First question: where's the bottleneck? If it's the app server running out of capacity, you horizontally scale:

```
Client → Load Balancer → Spring Boot (N instances) → PostgreSQL
```

If it's the database being hammered by reads, you add a cache in front of the hot reads:

```
Client → Load Balancer → Spring Boot (N instances) → Redis (cache) → PostgreSQL (on cache miss)
```

If it's PostgreSQL itself maxing out on connections or read throughput even with a cache, you add read replicas:

```
                                      ┌→ PostgreSQL Replica (reads)
Client → LB → Spring Boot (N) → Redis┤
                                      └→ PostgreSQL Primary (writes)
```

Each arrow added here is a trade-off, not a free upgrade: the cache introduces staleness risk, the replicas introduce replication lag (a write might not be visible on a replica for a few milliseconds), and every added component is one more thing that can fail and one more thing to operate.

## A related concept, briefly

**The CAP theorem** often comes up right alongside system design: in a distributed system, when a network partition happens (two parts of your system can't talk to each other), you have to choose between **Consistency** (every read gets the latest write) and **Availability** (every request gets _a_ response, even if it might be stale) — you can't have perfect versions of both at that moment. This is the formal reason "consistency" above is something you design _for_ rather than something you always get automatically once you have more than one copy of your data.


[[System Design]]

