

Every one of these annotations is really just a shortcut for setting a specific field on the `BeanDefinition` object you learned about earlier — instead of calling `.setPrimary(true)` or `.setLazyInit(true)` on a `BeanDefinitionBuilder` yourself, you put an annotation on the class or `@Bean` method, and Spring's component scanning / configuration processing reads it and sets that same field for you. You've already covered `@Scope` and `@DependsOn` in depth, so this covers the rest of that family: `@Lazy`, `@Primary`, `@Role`, `@Order`, `@Qualifier`, and `@Description`.

### `@Primary` — the tie-breaker when there are several candidates

If you have more than one bean of the same type and Spring can't tell which one to inject by type alone, it throws `NoUniqueBeanDefinitionException` — unless one of them is marked primary.

```java
public interface NotificationSender {}

@Component
@Primary
public class EmailSender implements NotificationSender {}

@Component
public class SmsSender implements NotificationSender {}
```

```java
@Autowired
private NotificationSender sender; // gets EmailSender, no qualifier needed
```

This sets the `primary` flag on the `BeanDefinition` — the exact same field your `BeanDefinitionBuilder.setPrimary(true)` call touches when doing it programmatically.

### `@Qualifier` — picking a specific one by name instead

Where `@Primary` picks a default winner, `@Qualifier` lets the injection point itself say which bean it wants, overriding the default:

```java
@Autowired
@Qualifier("smsSender")
private NotificationSender sender; // forces SmsSender even though EmailSender is @Primary
```

You can also put `@Qualifier` on the bean definition itself to give it a custom qualifier name separate from its bean name, then match injection points against that qualifier instead of the class type. This matters once you have several beans of the same type and want to group or select them by something more meaningful than the default bean name.

### `@Lazy` — delay creation until first use

By default, singleton beans are created eagerly, at container startup. `@Lazy` sets `lazyInit` to `true` on the `BeanDefinition`, so the bean isn't instantiated until something actually asks for it:

```java
@Component
@Lazy
public class ExpensiveReportGenerator {
    public ExpensiveReportGenerator() {
        System.out.println("Created!");
    }
}
```

Nothing prints at startup; it prints the first time another bean injects `ExpensiveReportGenerator` and triggers its creation. You can also put `@Lazy` directly on an `@Autowired` injection point instead of the bean class — that injects a proxy that defers the _lookup_ until first method call on it, which is useful for breaking certain circular-dependency situations without redesigning your beans.

### `@Role` — a hint, not a rule

`@Role` marks a bean definition's _role_ as one of three values from the `BeanDefinition` interface: `ROLE_APPLICATION` (the default — a bean the user explicitly defined, the normal case), `ROLE_SUPPORT` (a supporting bean, usually one that infrastructure registers on your behalf as part of a larger configuration), or `ROLE_INFRASTRUCTURE` (purely internal to the framework, of no interest to the application).

```java
@Bean
@Role(BeanDefinition.ROLE_INFRASTRUCTURE)
public SomeInternalHelper internalHelper() {
    return new SomeInternalHelper();
}
```

This doesn't change how the bean is created or injected — it only affects tooling: things like Spring's own documentation generation, IDE bean inspectors, and `ApplicationContext` introspection use the role to decide whether to show a bean to you as something worth paying attention to. You'll rarely set this yourself; it mostly shows up in framework and auto-configuration code.

### `@Order` — controlling iteration order, not creation order

`@Order` is easy to confuse with `@DependsOn`, but it does something different: it doesn't affect _when_ a bean is created, only the order beans come back in when Spring injects a `List<T>` or `T[]` of several beans of the same type, or when `@Ordered`-aware infrastructure (like a chain of `HandlerInterceptor`s or `AOP` advice) needs to decide a sequence.

```java
public interface Validator {}

@Component
@Order(1)
public class SchemaValidator implements Validator {}

@Component
@Order(2)
public class BusinessRuleValidator implements Validator {}
```

```java
@Autowired
private List<Validator> validators; // SchemaValidator first, BusinessRuleValidator second
```

Lower numbers come first. If you've written custom logic that loops over a collection of same-type beans and needs a deterministic sequence (a chain of filters, a pipeline of processors), `@Order` is how you make that sequence explicit instead of relying on whatever order the container happens to discover the beans in.

### `@Description` — metadata for humans and tools

```java
@Bean
@Description("Sends formatted reports to the configured recipients")
public ReportService reportService() {
    return new ReportService("Quarterly Report");
}
```

This sets a plain description string on the `BeanDefinition`. It has zero effect on runtime behavior — it exists purely so tools that inspect your application's beans (actuator endpoints, IDE bean browsers, generated docs) can show something human-readable instead of just a class name.

### Putting them together

These commonly stack on the same bean:

```java
@Component
@Primary
@Lazy
@Order(1)
@Description("Default sender used unless another is qualified explicitly")
public class EmailSender implements NotificationSender {}
```

Each annotation here is independently setting one field — `primary`, `lazyInit`, the order value, the description — on the exact same `BeanDefinition` object that backs this bean. None of them overlap or conflict with each other; they're just different knobs on the same underlying blueprint you already know how to build by hand.


[[Spring Framework]]