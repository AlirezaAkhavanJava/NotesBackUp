
Stateless and stateful are properties of _any_ object in Java, not something special to Spring — but Spring beans make this distinction life-or-death important, because of how Spring manages them. Let's break down what each one actually means, then get into why Spring cares so much, and how to design your own objects so you don't shoot yourself in the foot.

## Stateless vs stateful — the actual difference

An object is **stateless** when it has no instance fields that change over time based on what a caller does. Every method call is self-contained: give it inputs, it gives you outputs, and it doesn't remember anything about the call afterward. Call it a thousand times from a thousand different places, and none of those calls affect each other.

An object is **stateful** when it _does_ hold onto data between method calls — fields that get mutated, and whose values matter for what happens next. The object has a "memory," and that memory can change depending on who called it and when.

Here's the cleanest way to see it in code:

```java
// Stateless — no mutable instance fields
public class PriceCalculator {
    public BigDecimal applyDiscount(BigDecimal price, BigDecimal discountPercent) {
        return price.subtract(price.multiply(discountPercent));
    }
}

// Stateful — mutable instance field that persists across calls
public class ShoppingCart {
    private final List<Item> items = new ArrayList<>();

    public void addItem(Item item) {
        items.add(item);
    }

    public BigDecimal getTotal() {
        return items.stream().map(Item::price).reduce(BigDecimal.ZERO, BigDecimal::add);
    }
}
```

`PriceCalculator` doesn't care who calls it or how many times — it just computes and returns. `ShoppingCart` _is_ its state — the whole point of the object is to remember what's in it.

Notice something important here: having `final` fields doesn't automatically make something stateless. What matters is whether the fields are _mutated after construction_ in a way that depends on the caller. A `final` dependency injected once (like a repository reference) is fine in a stateless object, because it never changes — it's config, not state.

## Why this matters so much in Spring

Here's where it gets interesting. By default, every Spring bean — every `@Service`, `@Component`, `@Repository`, `@Controller` — is a **singleton**. That means Spring creates exactly one instance of that class for the entire application, and every single HTTP request, from every single user, shares that one instance.

Think about what that means for `ShoppingCart` above. If you made it a `@Component`, you'd have ONE cart, shared by every user who hits your app. User A adds a laptop, user B's "cart" now has a laptop in it too. Chaos.

This is exactly why your `@Service` classes are supposed to be stateless — they get shared across every thread handling every request, concurrently. If a stateless service has no mutable fields, there's nothing for two threads to race over, no locking needed, no synchronization headache. Multiple threads can call the same method on the same singleton instance at the exact same time and it's perfectly safe, because there's no shared mutable data to step on.

Flip it around: if you put a mutable instance field on a singleton bean, you've just created a race condition generator. Two requests hitting that field concurrently can corrupt each other's data, or worse — silently produce wrong results that only show up under load, which is the worst kind of bug to track down.

```java
@Service
public class BadCounterService {
    private int requestCount = 0; // DANGER on a singleton

    public int incrementAndGet() {
        return ++requestCount; // not atomic — lost updates under concurrency
    }
}
```

Every user hitting this app shares `requestCount`. Two threads can read the same value, both increment, both write back — and you've lost a count. Under light traffic you'd probably never notice. Under real load, it'll bite you.

## What should be stateless, what should be stateful

**Stateless, almost always:**

- `@Service` classes — business logic, calculations, orchestration
- `@Repository` classes — data access methods (the method itself can be stateless even though it talks to a stateful database — the _object_ holds no per-request data)
- `@Controller` / `@RestController` classes — they should just translate HTTP in, call a service, translate the result back out
- `@Component` utility/helper classes — mappers, validators, formatters

The pattern across all of these: they're _behavior_, not _data_. They're injected once, live for the app's whole lifetime, and every call is independent.

**Stateful, when state genuinely belongs:**

- Anything that models actual per-user or per-session data — a shopping cart, a multi-step form wizard, an in-progress upload
- Caches (though usually you'd reach for something like Caffeine or Redis rather than hand-roll one)
- Objects explicitly meant to track something over time, like a batch job's progress counter

The key insight: state isn't _bad_. Your app needs state somewhere — carts, sessions, in-progress data all have to live in memory at some point. The mistake is putting that state on a **singleton**, where it gets shared by everyone. State needs a scope that matches who it belongs to.

## How to design a system around this

Here's the actual design discipline:

**1. Default every bean to stateless, and justify any exception.** When you write a `@Service`, ask: does this class need to remember anything between calls? If the answer is no — and it almost always should be no — keep every field `final` and assigned once in the constructor (your dependencies), and never mutate instance fields afterward. Local variables inside a method are totally fine, by the way — they live on the thread's stack, one copy per call, so they're never shared:

```java
@Service
public class OrderService {
    private final OrderRepository orderRepository; // final, injected once — fine
    private final PriceCalculator priceCalculator;  // same

    public OrderService(OrderRepository orderRepository, PriceCalculator priceCalculator) {
        this.orderRepository = orderRepository;
        this.priceCalculator = priceCalculator;
    }

    public Order placeOrder(OrderRequest request) {
        BigDecimal total = priceCalculator.applyDiscount(request.price(), request.discount()); // local var — safe
        Order order = new Order(request.customerId(), total);
        return orderRepository.save(order);
    }
}
```

**2. When you genuinely need per-user state, give it the right Spring scope instead of hand-managing it.** Spring has `@SessionScope` and `@RequestScope` beans for exactly this — Spring creates a separate instance per HTTP session or per HTTP request, so the "shared singleton" problem just doesn't apply:

```java
@Component
@SessionScope
public class ShoppingCart {
    private final List<Item> items = new ArrayList<>();

    public void addItem(Item item) {
        items.add(item); // safe — this instance belongs to one user's session only
    }
}
```

Now each user gets their own `ShoppingCart` instance behind the scenes, Spring handles the wiring, and you get to keep writing normal, straightforward mutable code inside it — because its scope already guarantees no sharing.

**3. If state truly must live on a singleton (a cache, a counter, something process-wide), make the mutation itself thread-safe** rather than pretending it isn't shared. Reach for atomics or concurrent collections instead of plain fields:

```java
@Component
public class RequestCounter {
    private final AtomicInteger count = new AtomicInteger(0);

    public int incrementAndGet() {
        return count.incrementAndGet(); // atomic — no lost updates
    }
}
```

This is still a "stateful singleton" in spirit, but it's safe, because `AtomicInteger` guarantees the increment itself can't be interrupted halfway by another thread. You're explicitly taking responsibility for the concurrency instead of hoping it never comes up.

**4. Push state to where it belongs — a database, a cache, the HTTP session, or the client — rather than an app server's memory,** whenever that state needs to survive across requests or be shared across multiple instances of your app (which it will be, the moment you scale beyond one server). In-memory state on a singleton is, at best, a single-instance convenience; it falls apart the second you run two copies of your app behind a load balancer, because user A's request might hit instance 1 and user B's might hit instance 2 — and they won't share memory at all.

So the mental model to walk away with: singleton beans are shared infrastructure — treat them like stateless tools. Anything that's genuinely "data that belongs to someone" needs its own home — a properly scoped bean, a session, or a database row — never a mutable field bolted onto a class that everyone shares.

---


Most of the beans we have are data carriers or, more accurately, service components. They don't store individual data themselves; they receive data, process it, and keep passing it between other components. That's the main reason Singleton works in roughly 95% of cases: most beans are stateless.

Simply put, the variables stored inside an object's fields represent its state. An object is considered stateless when its behavior doesn't depend on retaining mutable, instance-specific data between method calls. It can still have fields, as long as they don't hold changing, request-specific state. For example, a service can have dependencies injected into its fields and still be stateless.

Since these beans don't maintain individual state for each request or user, Spring can safely share a single instance across multiple threads and requests, provided the bean and its dependencies are thread-safe.

``` java
@Service
@RequiredArgsContructor
public class PaymentService {

    private final PaymentRepository paymentRepository;
    private final PaymentGateway paymentGateway;

    public void processPayment(Long orderId) {
        Order order = paymentRepository.findById(orderId)
                .orElseThrow();

        paymentGateway.charge(order.getTotal());
    }
}
```

This service:

- Doesn't store individual customer information in its fields.
    
- Doesn't remember previous payment requests.
    
- Doesn't maintain request-specific state.
    
- Receives data, processes it, and delegates operations to other components.






[[Spring Framework]]