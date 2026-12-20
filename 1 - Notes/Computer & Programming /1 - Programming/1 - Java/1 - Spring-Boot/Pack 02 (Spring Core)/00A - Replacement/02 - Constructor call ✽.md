

In normal Java, you're always the one calling constructors and chaining them together:

```java
public class DatabaseService {
    DatabaseConnection connection = new DatabaseConnection(argument);
    PaymentService service = new PaymentService(connection);
    BankSecurityChecker checker = new BankSecurityChecker(service);
    .....
}
```

And yeah — everything here is tightly coupled. `PaymentService` can't exist without a `DatabaseConnection` you built yourself, `BankSecurityChecker` can't exist without the `PaymentService` you built yourself, and so on down the chain. Polymorphism softens this a little — you could type these as interfaces instead of concrete classes — but somewhere, someone still has to write `new` and pass the right argument in the right order. That someone is always you.

So what if it wasn't? What if some other piece of code looked at `DatabaseService`, figured out "oh, this needs a `DatabaseConnection`, a `PaymentService`, a `BankSecurityChecker`", built all of them in the right order, and just handed you the finished thing?

That's exactly what Spring's container does. Instead of writing the chain yourself, you just declare what each class needs and mark it so Spring knows to manage it:

```java
@Component
public class DatabaseConnection {
    public DatabaseConnection(String argument) { ... }
}

@Component
public class PaymentService {
    public PaymentService(DatabaseConnection connection) { ... }
}

@Component
public class BankSecurityChecker {
    public BankSecurityChecker(PaymentService service) { ... }
}
```

No `new` anywhere. No chain. You just tell each class what it needs through its constructor, and Spring — at startup — scans for these `@Component`-marked classes, figures out the dependency graph (`BankSecurityChecker` needs `PaymentService`, which needs `DatabaseConnection`), and builds the whole thing bottom-up, in the right order, automatically. Then wherever you actually need a `BankSecurityChecker`, you just ask for one instead of constructing it:

```java
@Component
public class SomeController {
    private final BankSecurityChecker checker;

    public SomeController(BankSecurityChecker checker) {
        this.checker = checker;
    }
}
```

Spring sees `SomeController` needs a `BankSecurityChecker`, already has one built (or builds one), and injects it in. You never typed `new BankSecurityChecker(...)` — the "smart one" building it for you is the container.

That's the whole shift this tutorial's been building toward: the chain of `new` calls disappears, and in its place you just declare dependencies and let something else own the job of wiring them up.

If you noticed, we have a chain of classes connected to each other — each class needs a dependency from the one before it, and none of them ever reach for `new` to get it. That's the pattern Spring is built around: you don't write the chain, you just declare the links, and the container assembles the whole thing for you.

[[Spring Framework]]