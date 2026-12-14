

Maintainability is how easily a system can be understood, fixed, and changed over time — by people who didn't necessarily write the original code, possibly years later. This matters more than it sounds: the vast majority of a software system's total cost isn't writing it, it's everything that happens after — fixing bugs, adding features, adapting to new requirements, keeping it running in production. A system that's reliable and scalable but impossible to safely change becomes a liability the moment requirements shift, which they always do. Maintainability is usually broken into three distinct concerns, and it's worth keeping them separate because each is solved differently.

### Operability: making the system easy to run

Operability is about the people who keep the system running day to day — easy to monitor, easy to understand when something's wrong, and easy to deploy without drama.

- **Observability** — you can't fix what you can't see. This means structured logs (not free-text strings you have to grep), metrics (request rate, error rate, latency percentiles — not just averages, since averages hide the slow requests that actually hurt users), and distributed tracing for following a single request across services. In Spring Boot this usually means Actuator plus Micrometer:

```java
@RestController
public class OrderController {

    private static final Logger log = LoggerFactory.getLogger(OrderController.class);

    @PostMapping("/orders")
    public ResponseEntity<Order> createOrder(@RequestBody OrderRequest request) {
        log.info("creating order orderId={} customerId={}", request.id(), request.customerId());
        Order order = orderService.create(request);
        return ResponseEntity.ok(order);
    }
}
```

```properties
management.endpoints.web.exposure.include=health,metrics,prometheus
management.endpoint.health.show-details=always
```

The structured key=value style in the log line (`orderId=... customerId=...`) matters: it's what lets a log aggregator (ELK, Loki) actually filter and search on those fields instead of you regex-ing through plain sentences at 2am.

- **Good defaults and self-healing** — a maintainable system tries to recover from minor issues on its own (this is where the reliability techniques you already learned — retries, circuit breakers, health checks — directly pay off for operability too) rather than needing a human to intervene for every blip.
- **Deployment automation** — manual deployment steps are a direct source of the human-error category of failures you saw in the reliability lesson. CI/CD pipelines that build, test, and deploy automatically remove that risk and make deploys boring and frequent instead of rare and terrifying.
- **Documentation that reflects reality** — runbooks for known failure modes, an up-to-date README, and comments explaining _why_ a non-obvious decision was made (not _what_ the code does — the code already says that).

### Simplicity: managing complexity

As a codebase grows, complexity accumulates — not necessarily through bad code, but through the accumulation of small special cases, tangled dependencies, inconsistent naming, and workarounds for workarounds. This is often called "accidental complexity": complexity that isn't inherent to the problem but exists because of how the system was built. The main tool against it is **good abstraction**: hiding implementation detail behind a clean interface so most of the codebase doesn't need to know or care how that detail works.

```java
// Low abstraction — every caller needs to know about HTTP,
// JSON parsing, retries, and the specific payment provider.
public Order checkout(Cart cart) {
    HttpURLConnection conn = (HttpURLConnection) new URL("https://stripe.com/charges")
            .openConnection();
    conn.setRequestMethod("POST");
    // ... build request body, handle retries, parse JSON response ...
}
```

```java
// Good abstraction — the interface says what, not how.
// Checkout logic doesn't change if you swap payment providers.
public interface PaymentGateway {
    PaymentResult charge(Money amount, PaymentMethod method);
}

public Order checkout(Cart cart, PaymentGateway gateway) {
    PaymentResult result = gateway.charge(cart.total(), cart.paymentMethod());
    return result.isSuccess() ? Order.confirmed(cart) : Order.failed(cart, result.error());
}
```

A `PaymentGateway` interface like this is exactly what makes a system maintainable: the HTTP calls, retry logic, and JSON parsing are isolated in one implementation, and everything else in the codebase works against a simple contract. Good abstractions compound — each one you build reduces the amount of detail the next person has to hold in their head to make a change.

### Evolvability: changing safely

Evolvability is the ability to adapt the system to new or changed requirements without it being risky or expensive. Three practices do most of the work here:

**Automated tests** act as a safety net — they let you change code with confidence that you'd find out immediately if you broke something, instead of finding out from a user in production.

```java
@Test
void checkoutFailsGracefullyWhenPaymentDeclined() {
    PaymentGateway gateway = mock(PaymentGateway.class);
    when(gateway.charge(any(), any())).thenReturn(PaymentResult.declined("insufficient_funds"));

    Order order = checkoutService.checkout(cart, gateway);

    assertThat(order.getStatus()).isEqualTo(OrderStatus.FAILED);
}
```

**Loose coupling and modularity** — components that depend on each other through narrow, stable interfaces (as above) can be changed, replaced, or scaled independently. Tightly coupled code, where changing one class forces you to change five others, is slow and risky to evolve, because every change has unpredictable blast radius.

**Backward-compatible change** — when you need to change a shared contract (an API, a database schema, a message format), do it in a way that doesn't break existing consumers the instant you deploy. This usually means additive changes (new optional fields, new endpoints) rather than breaking ones, or an explicit versioning/migration period where old and new coexist.

### How this connects to what you've already learned

Maintainability isn't separate from reliability and scalability — it's what keeps you able to _actually implement_ them correctly as the system grows. A circuit breaker, a cache layer, a sharding scheme — every technique from the last two lessons adds real complexity to a codebase. If that complexity isn't managed through good abstractions, tests, and observability, the system becomes fragile in a different way: not fragile under load or failure, but fragile under _change_ — every new feature risks breaking something nobody remembers the reason for. These three properties (reliability, scalability, maintainability) are usually taught together for exactly this reason: a system design is only as good as a team's ability to keep operating and evolving it correctly, year after year.

[[System Design]]

