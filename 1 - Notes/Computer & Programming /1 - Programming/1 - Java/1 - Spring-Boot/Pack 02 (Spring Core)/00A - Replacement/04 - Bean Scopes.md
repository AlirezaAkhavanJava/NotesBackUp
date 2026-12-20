A **bean scope** is the rule that decides **how many instances of a bean exist and how long each one sticks around.** Put simply, it answers: when [^1]someone asks for this bean, do they get the same object back, or a brand new one?

Scopes are part of the core Spring Framework, so they work exactly the same in Spring Boot — nothing Boot-specific here. Most of your classes will just use the default scope, and you only reach for something else when a bean needs to hold data tied to one request, one user, or one connection.

```java
@Component
public class EmailService { }   // scope not written, so it is singleton
```

## The six scopes at a glance

|Scope|Instances|Lives until|Typical use|Web only?|
|---|---|---|---|---|
|`singleton` (default)|1 per container|The container closes|Services, repositories, controllers|No|
|`prototype`|New one on every request for the bean|You drop it (Spring does not destroy it)|Short-lived, stateful helper objects|No|
|`request`|1 per HTTP request|The request ends|Request ID, tenant, timing data|Yes|
|`session`|1 per HTTP session|The session ends or times out|Shopping cart, user preferences|Yes|
|`application`|1 per `ServletContext`|The web app stops|Global web-level data|Yes|
|`websocket`|1 per WebSocket session|The socket closes|Real-time chat state|Yes|

## 1. Singleton — the one you'll use most

One instance gets created, and everyone shares it:

```java
@Service
public class UserService { }
```

```java
UserService a = context.getBean(UserService.class);
UserService b = context.getBean(UserService.class);
System.out.println(a == b); // true
```

`@Scope("singleton")` is optional — it's already the default. Services and repositories almost always want exactly one shared object, so this fits them perfectly.

Here's the rule to actually remember: a singleton is shared across every user and every thread hitting your app, so it needs to be `stateless` (or immutable). Get this wrong and you've got a bug waiting to happen:

```java
@Service
public class CounterService {
    private int count;                  // shared by every user, so this is a bug
    public void increase() { count++; }
}
```

The safer version keeps the data moving through method arguments and return values instead of living on the object itself:

```java
@Service
public class CounterService {
    public int next(int value) { return value + 1; }
}
```

## Tips : 

 Singleton does NOT mean only one user can use the object at a time.
 
Imagine 100 users sending payment requests simultaneously:

- All requests can use the same `PaymentService` instance.
    
- Multiple threads can execute its methods concurrently.
    
- Spring does not automatically make the bean thread-safe.

This is why singleton services should generally be stateless: avoid storing user-specific or request-specific data in mutable instance fields.

## 2. Prototype

Spring builds a brand new object every single time the bean gets requested — whether that's through `getBean()` or an injection point:

```java
@Component
@Scope("prototype")
public class ReportGenerator { }
```

```java
ReportGenerator a = context.getBean(ReportGenerator.class);
ReportGenerator b = context.getBean(ReportGenerator.class);
System.out.println(a == b); // false
```

Reach for this when you've got an object with temporary state that should never be shared between callers.

Two catches worth knowing before you get bitten by them:

- Spring creates a prototype bean and then just... forgets about it. `@PreDestroy` never gets called, so any cleanup is on you.
- Inject a prototype into a singleton, and the singleton only gets one prototype instance, handed to it once at startup — not a fresh one each time, which is probably what you wanted. To actually get a new one whenever you need it, inject `ObjectProvider<ReportGenerator>` instead and call `.getObject()` on demand.

## 3. Request scope (web)

One bean per HTTP request. Every class touching it during that request sees the exact same object, and the next request just gets a fresh one:

```java
@Component
@RequestScope
public class RequestContext {
    private final String requestId = UUID.randomUUID().toString();
    public String getRequestId() { return requestId; }
}
```

`@RequestScope` is just a shortcut for `@Scope(value = "request", proxyMode = ScopedProxyMode.TARGET_CLASS)`. Either one works, but the shortcut's shorter and already bakes in the proxy — more on that below.

## 4. Session scope (web)

One bean per user session, so it survives across however many requests that same browser sends:

```java
@Component
@SessionScope
public class ShoppingCart {
    private final List<String> items = new ArrayList<>();
    public void add(String item) { items.add(item); }
}
```

User A and user B each get their own, completely separate `ShoppingCart`. Since session data lives in the HTTP session, make the bean `Serializable` if you're running more than one server.

## 5. Application and WebSocket scope (web)

```java
@Component
@ApplicationScope
public class AppSettings { }
```

`@ApplicationScope` gets you one bean per web application. It basically behaves like a singleton, except it's tied to the Servlet Context (a web concept) instead of the Spring container itself. In a normal single-context app, you won't notice the difference at all.

```java
@Component
@Scope("websocket")
public class ChatSession { }
```

`websocket` gives you one bean per WebSocket session — and it only works once WebSocket support is actually configured.

## Why request and session beans need a proxy

Here's the puzzle: a controller is a singleton, created once at startup. But a request-scoped bean gets created fresh per request. So how does a controller — built once — ever hold onto something that gets rebuilt constantly?

Spring's answer is a proxy — basically a stand-in object. Every time you call a method on it, the proxy looks up the real bean for whichever request or session is currently active, and forwards your call there:

```
Controller (singleton) ──holds──> proxy ──finds──> real RequestContext (this request)
```

`@RequestScope` and `@SessionScope` set all of this up for you automatically. Use plain `@Scope("request")` without a `proxyMode`, though, and you'll hit an error like "Scope 'request' is not active for the current thread" the moment you try injecting it into a singleton.

One more thing — web scopes only work inside an actual web request. Try using one from a background thread, a scheduled job, or a plain unit test, and there's no request to find, so you'll get `No thread-bound request found`.

## What you'll actually use in real projects

```
Controller, Service, Repository, Component, Configuration  ->  singleton
```

`request`, `session`, `prototype`, `websocket` — these only come up when a bean genuinely needs to hold data tied to one specific request, user, or connection. Everything else, singleton's your default and that's fine.

[[Spring Framework]]

[^1]: *means another part of your application requesting a bean from the Spring IoC Container.
