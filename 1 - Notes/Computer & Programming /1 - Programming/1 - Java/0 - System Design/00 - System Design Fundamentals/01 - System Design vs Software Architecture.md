
![[SystemVsArch.png]]



**Software architecture** is the answer to: _"How is this one system structured internally and externally, and why?"_ It's about the major structural decisions for a given application — how it's divided into layers or modules, how those parts talk to each other, which architectural pattern it follows (layered, hexagonal, event-driven, microservices vs. monolith), and which technologies it's built on. These are decisions that are expensive to reverse once the system exists, which is exactly why they get a dedicated name and a dedicated amount of upfront thought.

**System design** is the broader answer to: _"How do I take a set of requirements and arrive at a working system that meets them — including how it behaves at scale, under failure, and over time?"_ It includes architecture as one of its outputs, but it also covers things architecture by itself doesn't: capacity estimation, choosing where caches and load balancers go, how data is replicated or sharded, how multiple services (each with their own architecture) are composed together. Architecture asks "how is _this_ built," system design asks "what does the _whole_ solution look like, and will it hold up."

## What falls under "architecture"

These are decisions about a single application's shape:

- **Architectural style** — monolith vs. microservices, layered (controller → service → repository, which you already do in Spring Boot) vs. hexagonal/ports-and-adapters vs. event-driven.
- **Internal structure** — how packages/modules are organized, what depends on what, where business logic lives versus where I/O happens.
- **Communication style within the system** — synchronous calls (REST, method calls) vs. asynchronous (events, queues) between its own components.
- **Technology choices tied to structure** — Spring MVC vs. WebFlux, relational vs. document database for a given bounded context.

If you changed one of these a year into a project, it would mean touching a large fraction of the codebase. That's the test for "this is architecture": is it a decision the whole system is built _on top of_, not just _using_.

## What falls under "system design"

This is the layer that sits above and around architecture — everything I walked through in the last lesson:

- Non-functional requirements and scale estimates (how many users, how much data, what latency is acceptable).
- Infrastructure placed _around_ the application(s) — load balancers, caches, CDNs, message queues, API gateways.
- Data distribution strategies — replication, sharding — which can span multiple databases and even multiple architectures.
- How multiple independently-architected services fit together into one product.

Notice that several of these (load balancer, cache, replica) don't change a single line of your Spring Boot app's internal structure. You can add a Redis cache in front of an already-finished, already-architected service without touching its architecture at all. That's the clearest sign the two concepts are distinct: you can change the system design without changing the architecture, and vice versa.

## Architecture is one output of system design, not a synonym for it

If you think of system design as the full process — clarify requirements, estimate scale, draw the high-level design, deep-dive the hard parts, discuss trade-offs — then "decide the architecture of each service" is just one step inside that process, usually part of the high-level design step. System design is the umbrella; architecture is one of the things produced underneath it.

That also means architecture decisions get revisited _because of_ system design conclusions, not the other way around. If your capacity estimate says you'll have 50 million users, that system-design conclusion might push you to pick microservices instead of a monolith architecture, specifically because independent services are what let you scale and deploy pieces separately. The scale requirement (system design) drove the structural choice (architecture) — not the reverse.

## A concrete example: same system, two different kinds of decisions

Take a Spring Boot order-processing service.

**Architecture decision:** you choose to structure it as a hexagonal architecture — the order-processing logic sits in the center as a `OrderService` with no dependency on frameworks, and a `PaymentGatewayPort` interface is implemented by an adapter class that calls Stripe. This is about _how the code inside this one service is organized_ so the business logic doesn't depend on Stripe directly.

```java
public interface PaymentGatewayPort {
    PaymentResult charge(Order order);
}

public class StripePaymentAdapter implements PaymentGatewayPort {
    // calls the Stripe SDK here
}

public class OrderService {
    private final PaymentGatewayPort paymentGateway; // depends on the interface, not Stripe
}
```

**System design decision, same system:** separately, you decide that placing an order shouldn't make the customer wait for the payment charge and confirmation email to finish — so you put a message queue between "order accepted" and "order processed," and run multiple instances of the whole service behind a load balancer because checkout traffic spikes during sales.

```
Client → Load Balancer → OrderService (N instances) → Message Queue → Payment/Email Consumer
```

Nothing about the hexagonal structure inside `OrderService` had to change to add the load balancer or the queue. One decision is about the shape of the code; the other is about the shape of the infrastructure and request flow around it. That separation is the entire distinction.

## Why the terms get blurred in practice

In job titles and interviews, "system design interview" very often _includes_ architecture questions ("would you make this a monolith or microservices?"), and "software architect" roles often _do_ make system-design-level calls about infrastructure. The overlap is real — in a small team, the same person usually makes both kinds of decisions, often in the same conversation. But the useful distinction to keep in your head is the test from above: **if the decision is about the internal shape of one application and would require rewriting a lot of it to reverse, that's architecture. If it's about scale, infrastructure, or how pieces are composed and could change without touching the application's internals, that's system design.**


[[System Design]]

