Bean scope is just the rule Spring uses to answer one question: **when something asks the container for a bean, does it get the exact same object back every time, or a fresh one?** That's it — that's the whole concept. It's part of core Spring, not a Boot feature, so it behaves identically whether you're running Boot or plain Spring.

Most of your beans never think about this. They just sit there as singletons and get shared everywhere. You only start caring about scope the moment a bean needs to hold data tied to _one_ request, _one_ user session, or _one_ connection — because sharing that kind of data would be a disaster.

```java
@Component
public class EmailService { }   // no scope written = singleton, always
```

## Singleton — the default, and 95% of what you'll write

One instance, created once, handed out to everyone who asks:

```java
@Service
public class UserService { }
```

```java
UserService a = context.getBean(UserService.class);
UserService b = context.getBean(UserService.class);
a == b; // true — same object, every time
```

`@Scope("singleton")` exists but you'll basically never type it — it's already the default. Services, repositories, controllers: all singleton, all the time, because there's no reason to pay for a new object every call when one shared instance does the job.

Here's the part that actually matters though, and it's where people get burned: singleton means shared across _every user and every thread_ hitting your app at once. So the bean has to be stateless — or immutable — or you've built yourself a bug:

```java
@Service
public class CounterService {
    private int count;                  // shared mutable state — this is broken
    public void increase() { count++; }
}
```

A hundred users calling `increase()` at the same time are all hammering the _same_ `count` field. Fix it by keeping data in method parameters and return values instead of in the object's fields:

```java
@Service
public class CounterService {
    public int next(int value) { return value + 1; }
}
```

No shared state, no problem — this version can't corrupt anything no matter how many threads hit it.

And don't confuse "singleton" with "single-threaded." Singleton just means one _object_. A hundred users can absolutely be inside the same `PaymentService` instance's methods at the same moment, on a hundred different threads — Spring doesn't lock anything for you. That's exactly why statelessness matters so much here.

## Prototype

The opposite extreme: a brand-new object on _every single request_ for the bean, whether that's `getBean()` or an injection point.

```java
@Component
@Scope("prototype")
public class ReportGenerator { }
```

```java
ReportGenerator a = context.getBean(ReportGenerator.class);
ReportGenerator b = context.getBean(ReportGenerator.class);
a == b; // false
```

Use it for something with temporary state that genuinely can't be shared between callers.

Two gotchas, and they'll bite you if nobody tells you about them:

- Spring creates the prototype and then walks away — it never calls `@PreDestroy` on it. Cleanup is entirely your job.
- Inject a prototype straight into a singleton's field, and you only get _one_ prototype instance ever — created once at startup and reused forever, which defeats the whole point. If you need a genuinely fresh one each time, inject `ObjectProvider<ReportGenerator>` and call `.getObject()` whenever you need a new instance — that's what actually gives you one-per-call behavior.

## Request, session, application, websocket — all web-only

These four only exist because a web app has natural boundaries — a request, a session, the whole running app, a socket connection — and sometimes you want exactly one bean per boundary.

**Request** — one instance per HTTP request, gone when the request ends:

```java
@Component
@RequestScope
public class RequestContext {
    private final String requestId = UUID.randomUUID().toString();
    public String getRequestId() { return requestId; }
}
```

**Session** — one instance per user session, surviving across however many requests that browser makes:

```java
@Component
@SessionScope
public class ShoppingCart {
    private final List<String> items = new ArrayList<>();
    public void add(String item) { items.add(item); }
}
```

User A's cart and user B's cart are two completely separate objects. If you ever run more than one server, make this `Serializable` — session data might need to move between servers.

**Application** — one instance per `ServletContext`, which in a normal single-context app is basically indistinguishable from a singleton. **Websocket** — one instance per socket session, and it only works once you've actually got WebSocket support configured:

```java
@Component
@ApplicationScope
public class AppSettings { }

@Component
@Scope("websocket")
public class ChatSession { }
```

## Why these four need a proxy to work at all

Here's a real contradiction worth sitting with for a second: a controller is a singleton — built once, at startup, forever. A request-scoped bean gets rebuilt constantly, once per request. So how does something built _once_ ever hold a reference to something that doesn't exist yet when the app starts, and keeps getting replaced?

It can't — not directly. Spring's workaround is a proxy: a stand-in object that the controller actually holds onto. Every time you call a method on it, the proxy figures out which request is currently running, finds _that_ request's real `RequestContext`, and forwards the call there.

```
Controller (singleton) ──holds──> proxy ──finds──> real RequestContext (this request)
```

`@RequestScope` and `@SessionScope` wire this proxy up for you automatically — that's the entire reason those annotations exist instead of you just writing `@Scope("request")`. Try the bare `@Scope("request")` with no `proxyMode` and inject it into a singleton, and you'll get smacked with "Scope 'request' is not active for the current thread" the instant the app tries to resolve it.

And one more trap: these scopes only mean anything _inside_ an actual web request. Try touching one from a scheduled job, a background thread, or a plain unit test, and there's no request to find at all — you'll get `No thread-bound request found`.

## The practical takeaway

```
Controller, Service, Repository, Component, Configuration  →  singleton, always
```

`prototype`, `request`, `session`, `websocket` only show up when a bean genuinely needs to carry data tied to one specific request, user, or connection. Everything else — and that's almost everything — singleton's the right call, and you don't even have to write it down.


[[Spring Framework]]