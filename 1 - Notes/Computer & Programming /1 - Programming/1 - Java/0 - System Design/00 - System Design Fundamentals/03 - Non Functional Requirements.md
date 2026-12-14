


A non-functional requirement (NFR) describes _how well_ the system performs rather than _what_ it does. Where a functional requirement says "the system shall let a user place an order," a non-functional requirement says something like "the order-placement endpoint shall respond within 300ms for 95% of requests" or "the system shall remain available 99.9% of the time." The feature itself — placing an order — doesn't change. What the NFR constrains is the _quality_ of that feature: its speed, its resilience to failure, how many people can use it at once, how securely it handles data.

This is the same split I touched on in the system design lesson, when I listed scalability, availability, reliability, consistency, latency/throughput, and maintainability as the "quality attributes" a design serves. Those are exactly non-functional requirements — I was describing the categories; this lesson is about how you actually write, scope, and enforce them as concrete, testable statements, the same way the last lesson turned "functional requirement" into something testable rather than vague.

## Why NFRs need to be just as testable as functional requirements

A common mistake is writing an NFR as a vague aspiration: _"the system should be fast"_ or _"the system should be secure."_ This is exactly the same failure mode as the weak functional requirement example from before (_"the system should handle user registration"_) — it tells a developer nothing they can implement against or verify. "Fast" compared to what, measured how, under what load? "Secure" against what specific threat?

A well-written NFR has a measurable threshold and a condition under which it's measured:

- Weak: _"The API should be fast."_
    
- Strong: _"95% of GET requests to `/api/products` shall complete in under 200ms, measured under a load of 500 concurrent users."_
    
- Weak: _"The system should be available."_
    
- Strong: _"The system shall have 99.9% uptime measured monthly, excluding scheduled maintenance windows announced 48 hours in advance."_
    

The strong versions are things you can actually put a number against after deployment and say "we met it" or "we didn't" — same discipline as acceptance criteria for a functional requirement, just measuring quality instead of behavior.

## The main categories

These aren't a fixed checklist you fill in every time — which NFRs matter depends entirely on the system — but they're the recurring buckets requirements documents group them into:

- **Performance** — latency (time for one request) and throughput (requests handled per unit time). Example: "the search endpoint shall return results within 500ms at the 99th percentile."
- **Scalability** — how the system behaves as load grows, and whether it can grow by adding resources rather than rewriting. Example: "the system shall support horizontal scaling to handle a 10x increase in concurrent users without code changes."
- **Availability** — the proportion of time the system is operational. Expressed in "nines," as covered in the system design lesson. Example: "99.95% uptime annually."
- **Reliability** — correctness under sustained operation, not just uptime. Example: "no more than 1 failed transaction per 100,000 processed, excluding client errors."
- **Security** — constraints on data protection, authentication, and authorization. Example: "all passwords shall be stored using bcrypt with a cost factor of at least 10" — this is an NFR you've already lived with directly in your password-salt and bcrypt-cost learning.
- **Maintainability** — how easily the system can be understood, modified, and extended by someone other than its original author. Harder to express numerically, so it's often expressed as process constraints instead: "all public methods in the service layer shall have Javadoc" or "test coverage shall not fall below 80% for the service layer."
- **Usability** — how easy the system is for its actual users to operate correctly, often measured through task-completion rates or error rates in user testing rather than a single number.
- **Compliance/legal** — constraints imposed from outside the engineering decision entirely: GDPR data-retention limits, PCI-DSS rules for handling card data, accessibility standards like WCAG.
- **Portability/compatibility** — whether the system needs to run across specific environments (browsers, OS versions, database vendors).

Not every project needs an NFR in every category — a small internal tool might have no meaningful availability requirement at all, while a payment system might have availability and security as its two dominant constraints. Figuring out which categories actually matter for a given system is itself part of the requirements work, not something to skip by listing all of them out of habit.

## How an NFR drives architecture and system design decisions

This is the part that connects directly back to the last two lessons: a non-functional requirement is very often the actual _reason_ a particular architectural or system-design choice gets made, not the feature list.

Take the order-processing example from the architecture lesson. The functional requirement was simple: "the system shall accept an order and send a confirmation email." If there's no NFR attached, the simplest implementation is one synchronous call:

```java
@PostMapping("/api/orders")
public ResponseEntity<OrderDto> placeOrder(@RequestBody OrderRequest request) {
    Order order = orderService.createOrder(request);
    emailService.sendConfirmation(order); // blocks the request thread
    return ResponseEntity.ok(OrderMapper.toDto(order));
}
```

Now add an NFR: _"The order-placement endpoint shall respond within 300ms at the 95th percentile, even though the email provider's average response time is 800ms."_ That single number makes the synchronous implementation above impossible to satisfy, no matter how well it's coded — the email call alone blows the budget. The NFR is what forces the architectural change to a message queue, exactly the system-design decision from the earlier lesson:

```java
@PostMapping("/api/orders")
public ResponseEntity<OrderDto> placeOrder(@RequestBody OrderRequest request) {
    Order order = orderService.createOrder(request);
    orderEventPublisher.publish(new OrderPlacedEvent(order.getId())); // returns immediately
    return ResponseEntity.ok(OrderMapper.toDto(order));
}
```

A separate consumer picks up `OrderPlacedEvent` and sends the email on its own time. The functional requirement — "send a confirmation email" — is unchanged. The non-functional requirement — the 300ms latency budget — is what made the asynchronous design mandatory rather than optional. This is the general pattern: functional requirements tell you what to build; non-functional requirements very often tell you _how_ you're allowed to build it.

## NFRs can conflict with each other

Because every system-design decision is a trade-off (covered in the first lesson), NFRs frequently pull against one another, and part of writing them well is being explicit about which one wins when they do:

- **Consistency vs. availability** — this is the CAP theorem trade-off directly: an NFR demanding "always return the latest write" conflicts with an NFR demanding "always respond, even during a network partition." You can't fully satisfy both.
- **Security vs. usability** — requiring multi-factor authentication on every login satisfies a security NFR at the direct cost of a usability NFR about login friction.
- **Performance vs. maintainability** — a hand-tuned, denormalized database schema might hit a latency NFR that a clean, normalized schema can't, at the cost of a maintainability NFR about how easy the schema is to reason about and evolve.

A requirements document that lists "the system shall be highly consistent" and "the system shall be highly available" with no priority between them hasn't actually specified anything — it's left the hardest decision for whoever implements it to guess. Good non-functional requirements don't just state a target; where two targets genuinely compete, they state which one has priority in that part of the system.


[[System Design]]

