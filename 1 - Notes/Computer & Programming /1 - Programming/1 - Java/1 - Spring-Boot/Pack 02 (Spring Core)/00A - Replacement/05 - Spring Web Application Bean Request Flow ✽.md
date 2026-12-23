Imagine ten users accessing your website simultaneously. Five of them decide to make a payment.

Your backend has a singleton `PaymentService` bean, meaning Spring maintains only one instance of this object.

Now, all five users need to use the same `PaymentService` instance simultaneously.

How can one object handle five or more requests at the same time? Does each request have to wait until the previous payment is processed, or can multiple requests execute using the same instance concurrently?

If Spring creates only one instance, how does it handle multiple users without creating a separate `PaymentService` for each one? Should we consider using a different bean scope?

---

 Spring doesn't spin up a new object per request just because a singleton is involved — it really is one object, shared by every thread that needs it. So the real question becomes: how does one Java object survive five threads calling methods on it simultaneously, without one request having to wait in line for the last one to finish?

## Each request gets its own thread, not its own object

When Tomcat (or whatever servlet container you're running) receives an HTTP request, it hands that request off to a thread from its worker thread pool. Five simultaneous requests means five separate threads running at the same time. All five of those threads call methods on the exact same `PaymentService` object — but they're not waiting on each other to do it:

```java
@Service
public class PaymentService {
    public void processPayment(PaymentRequest request) {
        // ...
    }
}
```

Thread A calls `processPayment()`, thread B calls `processPayment()` a millisecond later, thread C too — all on the _same_ `PaymentService` instance, all running concurrently. There's no built-in queueing, no "wait your turn" unless you explicitly add one yourself (a lock, a semaphore, something synchronized). By default, Spring does nothing to serialize access to a singleton bean.

## So why doesn't this break?

Because `processPayment()` doesn't have anywhere to break — if the method only touches its own local variables and parameters, those live on each thread's own stack, not on the shared object. Local variables inside a method are never shared between threads, even when the method itself is.

```java
public void processPayment(PaymentRequest request) {
    BigDecimal amount = request.getAmount();   // local to this thread's call
    PaymentResult result = charge(amount);      // local to this thread's call
    save(result);
}
```

`amount` and `result` here exist fresh for every call, on every thread's own stack. Thread A's `amount` and thread C's `amount` are two completely separate variables that just happen to have the same name in the source code. They never collide.

## Where it actually breaks: instance fields

The danger isn't the singleton itself — it's a singleton holding mutable state in a field:

```java
@Service
public class PaymentService {
    private BigDecimal lastAmount;   // shared across every thread — bug waiting to happen

    public void processPayment(PaymentRequest request) {
        lastAmount = request.getAmount();
        // thread B could overwrite lastAmount before thread A finishes using it
        charge(lastAmount);
    }
}
```

`lastAmount` lives on the object, and the object is shared — so now thread A and thread B really are touching the same variable, and whoever writes last wins, race condition included. This is the actual rule singletons live by: **a singleton must be stateless, or its state must be properly synchronized.** No field, no shared mutable data, and five threads running through the same method concurrently is perfectly safe.

## So — do you need a different scope here?

No. Switching `PaymentService` to `prototype` wouldn't fix anything, because the problem was never "one object can't be called from five threads" — it already can be. Prototype scope would just mean Spring hands out five separate objects instead of one, which is wasteful when the bean has no state to protect in the first place. The fix isn't scope, it's keeping the bean stateless:

```java
@Service
public class PaymentService {
    public PaymentResult processPayment(PaymentRequest request) {
        BigDecimal amount = request.getAmount();
        return charge(amount);
    }
}
```

Everything the method needs flows in through parameters and out through the return value — nothing persists on the object between calls. Five threads, five concurrent calls, zero shared state, zero conflict.

## When you'd actually need something else

If `PaymentService` genuinely needed to remember something _across_ calls — not a race condition but a deliberate design — that's when scope or synchronization choices matter:

- Data specific to the current HTTP request → `@RequestScope`, not a mutable field on a singleton.
- Data that must be shared and updated safely across threads → something like `AtomicInteger` or `ConcurrentHashMap` instead of a plain field, with the singleton scope kept as-is.
- A genuinely exclusive resource (can only process one payment at a time, system-wide) → explicit synchronization (`synchronized`, a lock, a queue) — but that's a deliberate bottleneck you're choosing, not something Spring forces on you.

For a typical `PaymentService`, though, none of that applies — it just shouldn't be holding request-specific data in a field at all, and once it isn't, one singleton serving five, fifty, or five thousand concurrent requests is exactly how it's supposed to work.


[[Spring Framework]]