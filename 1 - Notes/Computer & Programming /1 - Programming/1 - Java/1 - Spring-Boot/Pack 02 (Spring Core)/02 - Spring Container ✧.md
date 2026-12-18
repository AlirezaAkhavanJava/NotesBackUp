

 `ApplicationContext` interface (`org.springframework.context.ApplicationContext`) is what represents Spring's IoC container. It's the thing responsible for instantiating, configuring, and assembling your beans.

But the container doesn't just guess what to build — it reads configuration metadata to know what to do. Spring gives you three ways to define that metadata: annotations on your component classes, `@Configuration` classes with `@Bean` factory methods, or old-school XML/Groovy files. Doesn't matter which one you pick — they all tell Spring the same three things: which objects (beans) to create, how to create them, and how they depend on each other.

> The container knows which components to create, configure, and connect by reading configuration metadata.

**Which `ApplicationContext` you actually get**

Spring ships several implementations of `ApplicationContext`, and which one you use depends on what you're building:

|Framework|Implementation|Usage|
|---|---|---|
|Spring|`AnnotationConfigApplicationContext`|Standalone applications|
|Spring|`ClassPathXmlApplicationContext`|XML-based configuration|
|Spring Boot|`AnnotationConfigServletWebServerApplicationContext`|Servlet-based web applications|
|Spring Boot|`AnnotationConfigReactiveWebServerApplicationContext`|Reactive web applications|

In practice, you'll rarely touch any of this directly in a Boot app — `SpringApplication.run()` picks the right one for you and wires it up behind the scenes.

**Side by side: building the context yourself vs letting Boot do it**

Here's plain Spring, where you're the one standing up the context:

```java
@Configuration
@ComponentScan("com.example")
public class AppConfig {
}
```

```java
@Component
public class NotificationService {

    public void send() {
        System.out.println("Notification sent!");
    }
}
```

```java
public class Main {

    public static void main(String[] args) {

        ApplicationContext context =
                new AnnotationConfigApplicationContext(AppConfig.class);

        NotificationService service =
                context.getBean(NotificationService.class);

        service.send();
    }
}
```

You're manually creating the `ApplicationContext` here — Spring still does the scanning, bean creation, and dependency wiring, but you're the one kicking it all off.

Now here's Spring Boot doing the same job:

```java
@Service
public class NotificationService {

    public void send() {
        System.out.println("Notification sent!");
    }
}
```

```java
@SpringBootApplication
public class Application {

    public static void main(String[] args) {

        ApplicationContext context =
                SpringApplication.run(Application.class, args);

        NotificationService service =
                context.getBean(NotificationService.class);

        service.send();
    }
}
```

`SpringApplication.run()` creates and configures the right `ApplicationContext` for you — no manual setup needed.

|Spring Framework|Spring Boot|
|---|---|
|We create the context manually.|Spring Boot creates the context for us.|
|We configure the context ourselves.|Auto-configuration handles much of the setup.|
|We control context initialization.|`SpringApplication.run()` manages initialization.|

---

Here's the high-level picture: your application classes plus configuration metadata go in, and once the `ApplicationContext` is created and initialized, what comes out the other side is a fully wired, executable system.

![[0c1fa158-d965-44cd-9a98-4f9fd0cf9bc8.png]]

> A Spring IoC container uses bean metadata, represented by `BeanDefinition`, to understand how to create, configure, and manage bean instances.

**Configuration metadata**

So what is this metadata actually telling Spring? It's the instructions for how to create and manage beans — which classes become beans, what each one depends on, and how those dependencies connect. You can hand Spring this metadata through annotations (`@Component`, `@Configuration`), Java config (`@Bean` methods), or XML. However it gets there, Spring reads it and uses it to build and manage the whole application context.

Every Spring app needs at least one bean definition, usually a lot more — in Java config that's typically one `@Bean`-annotated method per bean definition, inside a `@Configuration` class. These bean definitions map onto the actual objects your app is made of: service layer objects, persistence layer objects (repositories, DAOs), presentation objects (web controllers), infrastructure objects (a JPA `EntityManagerFactory`, JMS queues, whatever). What you generally don't do is register your fine-grained domain objects as beans — building and loading those is the job of your repositories and business logic, not the container's.

**`BeanFactory` vs `ApplicationContext`**

`BeanFactory` is the core interface underneath Spring's IoC container — it's the one actually responsible for creating, configuring, and managing beans, using configuration metadata to work out what to build and how to wire it.

`ApplicationContext` extends `BeanFactory` and adds extra functionality on top — event publishing, internationalization, integration with other Spring features. In practice, you'll almost always reach for `ApplicationContext` rather than touching `BeanFactory` directly.

**The Spring Container, concretely**

The Spring Container is the piece of the framework that creates, configures, manages, and keeps track of your beans. Instead of writing `new` yourself, you tell Spring what your app needs — through `@Component`, `@Configuration`, `@Bean` — and the container takes it from there: it reads that configuration, builds `BeanDefinition`s describing how each bean should be constructed, and then uses those definitions to actually instantiate and manage the real objects. It also handles DI on top of that — handing each bean the other beans it depends on.

The main interfaces doing this work are `BeanFactory` (the base container) and `ApplicationContext` (the richer one built on top of it, and the one you'll actually use).

**`ApplicationContext` itself**

Picture a real app: a `UserService` needs a `UserRepository`, which needs a `DataSource`, and so on down the chain. Somebody has to build all of these in the right order, hand each one the dependencies it needs, and keep track of all of them so anything that needs one later can just ask. That somebody is the `ApplicationContext` — it's the concrete container doing the building, wiring, lifecycle management, and handing-out of beans. You almost never write `new SomeService()` in a Spring app — you let the context build it, and you just ask for what you need when you need it.

This is IoC in its most concrete form: control over creating objects isn't yours anymore, it belongs to the container — that's the "inversion."

**Gotchas worth knowing now, before they bite you**

- Bean scope matters. Default is `singleton` — one instance, created once, reused everywhere it's injected. Want a fresh instance per injection? You need `@Scope("prototype")` explicitly. People assume every bean is "fresh" by default and get burned by this.
- Circular dependencies (A needs B, B needs A) can break constructor injection outright — Spring literally can't figure out which one to build first. Field or setter injection can dodge the problem, but if you're hitting this, it's usually a sign your design needs rethinking, not a sign you need a workaround.
- The context isn't a flat list — it's a graph. Beans depend on beans that depend on beans, and Spring resolves that whole graph at startup. That's exactly why one typo'd `@Qualifier` or one missing bean can take down your _entire_ app at boot, not just the piece that's actually broken.
- Calling `getBean()` manually, yourself, is usually a smell — that's the service locator pattern sneaking back in, and it defeats the point of DI in the first place. Stick to constructor injection and let Spring push dependencies to you instead of you reaching into the context for them.
- Child contexts exist too — Spring MVC's `DispatcherServlet` can run its own child `ApplicationContext` (web-layer beans) nested under a parent context (shared/business-layer beans). Mostly a holdover from older XML-based apps; you won't run into it much in a pure Spring Boot setup.

[[Spring Framework]]