The `org.springframework.context.ApplicationContext` interface represents the Spring IoC container and is responsible for instantiating, configuring, and assembling the beans. 

The container gets its instructions on the components to instantiate, configure, and assemble **by reading configuration metadata**. The configuration metadata can be represented as annotated component classes, configuration classes with factory methods, or external XML files or Groovy scripts. With either format, you may compose your application and the rich interdependencies between those components.

> The container knows which components to create, configure, and connect by reading configuration metadata.


Several implementations of the `ApplicationContext` interface are available in Spring. In standalone applications, it is common to use `AnnotationConfigApplicationContext` for Java-based configuration or `ClassPathXmlApplicationContext` for XML-based configuration.

Spring Boot provides specialized implementations for web applications and automatically selects the appropriate one based on the application type.

### **Common implementations**

|Framework|Implementation|Usage|
|---|---|---|
|Spring|`AnnotationConfigApplicationContext`|Standalone applications|
|Spring|`ClassPathXmlApplicationContext`|XML-based configuration|
|Spring Boot|`AnnotationConfigServletWebServerApplicationContext`|Servlet-based web applications|
|Spring Boot|`AnnotationConfigReactiveWebServerApplicationContext`|Reactive web applications|

**In practice:** Most Spring Boot developers don't create an `ApplicationContext` manually. Spring Boot creates and configures it through `SpringApplication.run()`.


## 1. Spring Framework — AnnotationConfigApplicationContext

**AppConfig.java**

```java
@Configuration
@ComponentScan("com.example")
public class AppConfig {
}
```

**NotificationService.java**

```java
@Component
public class NotificationService {

    public void send() {
        System.out.println("Notification sent!");
    }
}
```

**Main.java**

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

Here, we manually create the `ApplicationContext`. Spring scans for components, creates their beans, and manages their dependencies.

## 2. Spring Boot — SpringApplication.run()

**NotificationService.java**

```java
@Service
public class NotificationService {

    public void send() {
        System.out.println("Notification sent!");
    }
}
```

**Application.java**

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

Here, `SpringApplication.run()` creates and configures the appropriate `ApplicationContext` automatically.

### **Key difference**

|Spring Framework|Spring Boot|
|---|---|
|We create the context manually.|Spring Boot creates the context for us.|
|We configure the context ourselves.|Auto-configuration handles much of the setup.|
|We control context initialization.|`SpringApplication.run()` manages initialization.|

---

The following diagram shows a high-level view of how Spring works. Your application classes are combined with configuration metadata so that, after the `ApplicationContext` is created and initialized, you have a fully configured and executable system or application.

![[0c1fa158-d965-44cd-9a98-4f9fd0cf9bc8.png]]

>  **A Spring IoC container uses bean metadata, represented by** `BeanDefinition`**, to understand how to create, configure, and manage bean instances.**
## Configuration Metadata

As the preceding diagram shows, the Spring IoC container consumes a form of configuration metadata. This configuration metadata represents how you, as an application developer, tell the Spring container to instantiate, configure, and assemble the components in your application.

Configuration metadata is the set of instructions that tells Spring how to create and manage beans. It describes which classes should become beans, what dependencies they need, and how those dependencies should be connected. This metadata can be provided through **annotations** (such as `@Component` and `@Configuration`), **Java-based configuration** (using `@Bean` methods), or **XML configuration**. Spring reads this metadata and uses it to build and manage the application context.

Spring configuration consists of at least one and typically more than one bean definition that the container must manage. Java configuration typically uses `@Bean`-annotated methods within a `@Configuration` class, each corresponding to one bean definition.

These bean definitions correspond to the actual objects that make up your application. Typically, you define service layer objects, persistence layer objects such as repositories or data access objects (DAOs), presentation objects such as Web controllers, infrastructure objects such as a JPA `EntityManagerFactory`, JMS queues, and so forth. Typically, one does not configure fine-grained domain objects in the container, because it is usually the responsibility of repositories and business logic to create and load domain objects.

## BeanFactory and ApplicationContext

The `BeanFactory` is the core interface of Spring's IoC container, responsible for creating, configuring, and managing beans. It uses configuration metadata to understand which beans to create, what dependencies they need, and how to connect them. The `ApplicationContext` extends the `BeanFactory` interface, providing all its bean-management capabilities along with additional features such as event publishing, internationalization, and integration with other Spring functionalities. In practice, developers usually work with `ApplicationContext` rather than `BeanFactory` directly.


The Spring Container is the core component of the Spring Framework responsible for creating, configuring, managing, and maintaining the objects (called Beans) used by your application. Instead of manually creating objects with `new`, you tell Spring which objects your application needs, and the container takes responsibility for their creation and management. It also handles Dependency Injection (DI), meaning it provides each object with the other objects it depends on.

Think of the Spring Container as an object manager: you provide configuration (such as `@Component`, `@Configuration`, and `@Bean`), Spring reads that configuration, creates BeanDefinitions describing how beans should be created, and uses those definitions to instantiate and manage the actual beans. The main container interfaces are `BeanFactory` (the fundamental container) and `ApplicationContext` (a more feature-rich container built on top of it).


## Application Context

Think of your Spring application as a big workshop full of tools (objects) that need to work together — a `UserService` needs a `UserRepository`, which needs a `DataSource`, and so on. Someone has to:

1. **Build** all these tools in the right order
2. **Hand each tool the other tools it depends on** (wiring)
3. **Keep track of them** so anyone who needs a tool later can just ask for it

That "someone" is the **ApplicationContext**. It's Spring's container — the thing that creates your objects, wires their dependencies together, manages their lifecycle, and hands them out on request. You almost never build objects with `new SomeService()` in a Spring app; instead you let the context do it, and you just ask for what you need.

This is the practical face of **Inversion of Control (IoC)**: instead of your code controlling object creation, you hand that control over to the container — hence "inversion."

## Formal picture

`ApplicationContext` is an interface (in `org.springframework.context`). At startup, Spring:

1. Scans for **bean definitions** — recipes describing what objects to create and how (via `@Component`, `@Service`, `@Repository`, `@Configuration` + `@Bean` methods, or XML in older apps)
2. Instantiates those beans
3. Performs **dependency injection** — if Bean A needs Bean B, the context passes B into A (constructor, setter, or field injection)
4. Manages their **scope and lifecycle** (singleton by default — one shared instance per context)
5. Keeps the whole graph of beans in memory, ready to serve

```java
ApplicationContext context = SpringApplication.run(MyApp.class, args);
UserService service = context.getBean(UserService.class);
```

In a Spring Boot app, you rarely touch `ApplicationContext` directly like this — `SpringApplication.run()` creates it for you behind the scenes, and you get beans injected automatically via `@Autowired` or constructor injection instead of pulling them out manually.

`ApplicationContext` extends a simpler interface, **`BeanFactory`**, which is the most basic container (lazy, bare-bones bean lookup). `ApplicationContext` builds on top of it and adds:

- Automatic bean creation at startup (not lazy by default)
- Internationalization (message sources)
- Event publishing (`ApplicationEvent` / `@EventListener`)
- Easy access to environment properties
- AOP integration support

So: `BeanFactory` = the engine. `ApplicationContext` = the engine plus everything a real application needs around it. In practice you always use `ApplicationContext` (or its Boot-specific subtype, `ConfigurableApplicationContext`).

## Nuances and gotchas

- **Bean scope matters.** Default is `singleton` — the context creates one instance and reuses it everywhere. If you want a new instance per injection, you need `@Scope("prototype")`. This trips people up when they assume every injected object is "fresh."
- **Circular dependencies** (A needs B, B needs A) can break constructor injection — Spring can't resolve who to build first. Field/setter injection can work around it, but it's usually a sign of bad design.
- **The context is a graph, not a flat list.** Beans can depend on beans that depend on beans. Spring resolves the whole dependency graph at startup, which is why a single typo in a `@Qualifier` or missing bean can cause the _entire app_ to fail to start, not just the broken part.
- **`getBean()` manually is usually a smell.** Reaching into the context yourself (service locator pattern) defeats the purpose of DI. Prefer constructor injection — let Spring push dependencies to you.
- **Child contexts exist.** Spring MVC's `DispatcherServlet` can have its own child `ApplicationContext` (web-layer beans) nested under a parent (shared/business-layer beans) — mostly historical in older XML-based apps, less common in pure Spring Boot.




[[Spring Framework]]