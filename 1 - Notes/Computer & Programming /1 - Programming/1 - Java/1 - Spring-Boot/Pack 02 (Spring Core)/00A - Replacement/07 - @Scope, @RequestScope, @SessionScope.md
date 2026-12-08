


A scope answers one question: how long does a bean live, and who shares it? By default Spring builds one shared object — **singleton**. The other scopes exist for when a bean needs to hold data tied to something shorter-lived, like one request or one user.

### Singleton: the default, and its trap

```java
@Service
public class PriceService {
    private int counter = 0;
    public int next() { return ++counter; }
}
```

Every injection point gets the **same object**. Fine for stateless logic; a bug the moment you store per-user state in a field — user A's call bumps the counter user B sees next.

### `@Scope`: the general switch

|Scope|Lifetime|Needs a web app?|
|---|---|---|
|`singleton` (default)|One object per container|No|
|`prototype`|New object every request for it|No|
|`request`|One object per HTTP request|Yes|
|`session`|One object per HTTP session|Yes|
|`application`|One object per `ServletContext`|Yes|
|`websocket`|One object per WebSocket session|Yes|

```java
@Component
@Scope(ConfigurableBeanFactory.SCOPE_PROTOTYPE)
public class ShoppingTask {}
```

Works on `@Bean` methods too:

```java
@Bean
@Scope("prototype")
public ReportBuilder reportBuilder() { return new ReportBuilder(); }
```

```java
ShoppingTask a = ctx.getBean(ShoppingTask.class);
ShoppingTask b = ctx.getBean(ShoppingTask.class);
a == b; // false — a new instance each time
```

Catch: Spring never manages prototype destruction. `@PreDestroy` won't fire — clean up any held resources yourself.

### `@RequestScope` / `@SessionScope`: shortcuts for the web scopes

```java
@Component
@RequestScope
public class RequestContext {
    private final String requestId = UUID.randomUUID().toString();
    public String getRequestId() { return requestId; }
}
```

```java
@Component
@SessionScope
public class ShoppingCart {
    private final List<String> items = new ArrayList<>();
    public void add(String item) { items.add(item); }
}
```

One `RequestContext` per request, thrown away when the response is sent. One `ShoppingCart` per user session, shared across all that user's requests until the session expires.

||`@RequestScope`|`@SessionScope`|
|---|---|---|
|Created|start of each request|first use in a session|
|Destroyed|end of request|session end/timeout|
|Typical use|request ID, per-request context|cart, wizard state|

Warning for clustered deployments: session beans live in the HTTP session, so they need `implements Serializable` and a shared/replicated session store.

### The part that actually needs explaining: scoped proxies

A singleton controller can't hold a direct reference to a request-scoped bean — the controller is built once, the bean is rebuilt every request. Spring bridges this with a **proxy**: the controller holds one permanent stand-in object, and each method call on it is forwarded to whichever real instance belongs to the current request.

```java
@Scope(value = "request", proxyMode = ScopedProxyMode.TARGET_CLASS)
```

`@RequestScope` and `@SessionScope` set this `proxyMode` for you automatically — that's really their only advantage over writing `@Scope("request")` by hand. Skip the proxy and you'll hit `"Scope 'request' is not active for the current thread"` at startup, because Spring tries to inject a request-scoped bean before any request exists.

An alternative that sidesteps proxies entirely: inject `ObjectProvider<RequestContext>` and call `.getObject()` only when you actually need it.


[[Spring Framework]]