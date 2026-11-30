


A functional requirement is a statement of something the system must _do_ — a specific behavior, feature, or capability that's directly observable by whoever uses it. "A user can reset their password." "The system sends an email receipt after a successful order." "An admin can deactivate another user's account." Each of these describes an action and an outcome: given some input or trigger, the system produces some specific, checkable result. If you can write a test that passes or fails based on whether the system does this thing, it's almost certainly a functional requirement.

This is different from describing _how well_ the system does something — that's the job of non-functional requirements (I touched on these briefly in the system design lesson: latency, availability, scalability). Functional requirements answer "what can the system do"; non-functional requirements answer "how good is it at doing that." A login feature existing is functional. Logging in taking under 200ms is non-functional. Both matter, but they're written, tested, and prioritized completely differently — which is exactly why they're kept as separate categories instead of one big requirements list.

## Where functional requirements come from

They're derived from use cases — the concrete things an actual user (or another system) needs to accomplish. A use case like "a customer buys a product" breaks down into several functional requirements:

- The system shall allow a customer to add a product to a cart.
- The system shall calculate the total price including tax.
- The system shall accept a payment method and process the charge.
- The system shall send an order confirmation email upon successful payment.
- The system shall reject the order if the product is out of stock.

Notice each one starts with "the system shall" — this is the standard phrasing convention in requirements documents (IEEE and most industry templates use it). It forces you to state an actor, an action, and an outcome in one sentence, instead of writing vague prose that's hard to verify later.

## The anatomy of a well-written functional requirement

A requirement that's actually useful — testable, unambiguous, implementable without guessing — tends to have these parts, even if they're not always labeled explicitly:

- **Actor** — who or what triggers this (a user, an admin, a scheduled job, another service).
- **Trigger/condition** — what has to be true or happen first (user is logged in, cart is non-empty, it's the first of the month).
- **Action** — what the system does.
- **Outcome** — the observable result, including what happens on failure.

A weak version: _"The system should handle user registration."_ This tells a developer almost nothing — what fields are required, what happens if the email is already taken, is a confirmation email sent?

A strong version: _"Given a unique email and a password meeting the complexity policy, the system shall create a new user account with status `UNVERIFIED` and send a verification email. If the email already exists, the system shall reject the request with a `409 Conflict` and no account is created."_

The second version is something you could directly turn into a test case and something two different developers would implement identically. That gap — vague feature description versus testable requirement — is the entire reason requirements engineering exists as a discipline.

## How this maps onto what you already build

You've spent a lot of time designing REST APIs, entities, and controllers — functional requirements are the layer _above_ that work, the thing your Spring Boot code is actually satisfying. Each REST endpoint you write is usually the direct implementation of one or more functional requirements:

```java
// Functional requirement: "The system shall allow an authenticated user
// to retrieve their own order history, sorted by most recent first."
@GetMapping("/api/orders/me")
public ResponseEntity<List<OrderDto>> getMyOrders(Authentication authentication) {
    String username = authentication.getName();
    List<OrderDto> orders = orderService.findOrdersForUser(username);
    return ResponseEntity.ok(orders);
}
```

The requirement existed before the code — it's the reason this endpoint has exactly this behavior (authenticated, scoped to the current user, sorted a specific way) rather than some other reasonable-looking behavior (e.g., returning all orders, or unsorted). When a requirement is well written, reading it should tell you almost exactly what the method signature and response need to look like, before you write a single line.

## Functional requirements vs. acceptance criteria

These get confused because they look similar, so it's worth being precise: a functional requirement describes _what the feature is_ at the system level ("users can filter the product list by category"). Acceptance criteria are the specific, often Given/When/Then conditions used to verify _one particular implementation_ of that requirement is correct — they live closer to QA and sprint tickets than to the overall requirements document.

```
Requirement: The system shall allow filtering the product list by category.

Acceptance criteria:
  Given a product list with items in categories "Electronics" and "Books"
  When the user filters by "Electronics"
  Then only items in the "Electronics" category are returned
  And the response is empty (not an error) if no items match
```

The requirement is the "what," stated once, at a higher level. Acceptance criteria are the detailed, testable conditions derived from it — there's usually more than one acceptance criterion per requirement, since a single requirement can have several edge cases worth specifying (empty results, invalid category name, case sensitivity, and so on).


[[System Design]]

