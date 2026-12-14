

A system constraint is a boundary condition imposed on the solution that you don't get to choose or negotiate away — it's a given, not a goal. Where a functional requirement says what the system must do, and a non-functional requirement says how well it must do it, a constraint says "here is a fixed fact you must design _within_, whether you like it or not." "The system must run on PostgreSQL because that's what the company already licenses." "The budget allows for one server, not ten." "The team has three Java developers and no one who knows Go." "The system must be deployed on-premises because of a client contract, not in the cloud." None of these are things engineering gets to optimize — they're the walls of the room you're designing inside.

The distinction matters because constraints change _which_ solutions are even available to you, before you've evaluated any of them on their merits. A non-functional requirement like "the system shall support 10,000 concurrent users" is something you solve _for_ — you pick an architecture that achieves it. A constraint like "must run on a single $50/month VPS" doesn't ask you to achieve something; it removes entire categories of solution (horizontal scaling, a managed Kubernetes cluster, a distributed database) from consideration regardless of how well they'd satisfy the other requirements. You don't get partial credit for a brilliant design that violates a constraint — it's simply not a valid answer.

## The main categories

### Technical constraints

Fixed facts about the technology you must build with or around. "Must integrate with a legacy SOAP API that can't be changed." "Must run on JDK 25 because that's the organization's approved LTS version." "Must use PostgreSQL, not a document database, because that's the existing operational expertise." These aren't recommendations — they're facts of the environment you have no authority to change, even if a different tool would technically be a better fit.

### Resource constraints

Limits on time, money, people, or hardware. "Three developers, four months." "One production server, no budget for a cluster." "No dedicated DevOps engineer, so the deployment process has to be simple enough for a backend developer to run alone." A design that assumes infinite engineering time or infinite infrastructure budget isn't a real design — it's a wish list. Resource constraints are what force trade-offs to actually get made instead of deferred.

### Regulatory and legal constraints

Rules imposed from outside the organization entirely, with no room for engineering judgment. GDPR dictating where EU user data can physically be stored. HIPAA dictating how health records must be encrypted and audited. PCI-DSS dictating that raw card numbers can never touch your own database. These overlap with the "compliance" category of non-functional requirements I mentioned earlier, but the distinction is sharper here: an NFR is a target you're trying to hit; a regulatory constraint is a line you are not permitted to cross, with real legal consequences if you do.

### Organizational constraints

Facts about how the business operates that engineering has to accommodate. "Must integrate with the existing CRM because sales refuses to change tools." "Deploys can only happen on weekends because of a change-freeze policy." "Must support the existing single-sign-on provider." These are often the most frustrating category precisely because they're not technical at all — the "right" engineering answer might be obvious, but the organization isn't going to change around it.

### Environmental constraints

Facts about where and how the system runs that are outside your control. "Must work on mobile networks with high latency and frequent disconnection." "Must run on devices with 1GB of RAM." "Must function with intermittent internet access." These constrain not just architecture but implementation details — retry logic, offline-first data sync, payload size — in ways a purely functional spec would never surface.

## How a constraint differs from a requirement — the test that actually separates them

The cleanest way to tell them apart: a requirement is something you _design toward_; a constraint is something you _design within_. If you could theoretically meet the goal several different ways and you're choosing the best one, you're working with a requirement. If there's exactly one allowed answer regardless of whether it's the best engineering choice, you're working with a constraint.

Take "the database must be PostgreSQL." If that statement exists because the team evaluated several databases and PostgreSQL best satisfies the non-functional requirements (consistency guarantees, SQL expressiveness, existing team skill) — that's actually a _decision_, downstream of requirements, not a constraint. But if that same statement exists because "we already have an enterprise PostgreSQL license and switching isn't on the table" — now it's a constraint, because no amount of design cleverness makes MongoDB a valid answer, even if MongoDB would technically fit the data model better.

```java
// A requirement-driven decision: chosen because it best satisfies the NFRs
// (strong consistency for financial transactions, SQL joins across orders/users).
// Could have gone a different way if the NFRs were different.
@Entity
public class Order { /* ...mapped to PostgreSQL via Spring Data JPA... */ }

// A constraint: this interface exists ONLY because a legacy billing system
// outside your control speaks SOAP/XML and cannot be changed. No design
// quality improves this — it's a fixed integration point you must honor.
public interface LegacyBillingSoapClient {
    BillingResponse submitInvoice(BillingRequest request); // XML over SOAP, non-negotiable
}
```

The practical consequence of this distinction: when you're gathering requirements for a system, you should be asking two separate questions, not one. "What must this system accomplish, and how well?" gets you functional and non-functional requirements. "What am I not allowed to change, no matter what the ideal answer would be?" gets you constraints. Skipping the second question is how a well-designed system on paper turns out to be undeployable in the actual environment it has to run in.

## Constraints shape the solution space before any design work starts

This is the most important practical effect, and it connects directly to the system-design process from the first lesson. Step 1 there was "clarify requirements" — in practice, that step has to surface constraints too, because they prune the list of viable architectures _before_ you get to step 3 ("draw the high-level design"). If you don't know the organizational constraint "we have one developer and no ops team" until after you've designed a five-service microservices architecture with a message queue and three databases, you haven't actually designed anything usable — you've designed something that will be thrown out the moment it meets reality. Surfacing constraints early is what keeps the rest of the design process from being wasted effort.

## A related concept, briefly

**Assumptions** are easy to confuse with constraints but are the opposite kind of statement: a constraint is a fact you've confirmed and must honor; an assumption is a belief you haven't confirmed yet and are proceeding on anyway ("we're assuming peak load won't exceed 1,000 users," "we're assuming the client will provide the SSL certificate"). Good requirements documents list assumptions explicitly and separately from constraints, precisely because an unvalidated assumption is a hidden risk — if it turns out to be wrong, the design built on it may need to change, whereas a true constraint, by definition, won't.


[[System Design]]

