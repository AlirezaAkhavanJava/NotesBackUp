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

## Configuration Metadata

As the preceding diagram shows, the Spring IoC container consumes a form of configuration metadata. This configuration metadata represents how you, as an application developer, tell the Spring container to instantiate, configure, and assemble the components in your application.

Configuration metadata is the set of instructions that tells Spring how to create and manage beans. It describes which classes should become beans, what dependencies they need, and how those dependencies should be connected. This metadata can be provided through **annotations** (such as `@Component` and `@Configuration`), **Java-based configuration** (using `@Bean` methods), or **XML configuration**. Spring reads this metadata and uses it to build and manage the application context.

Spring configuration consists of at least one and typically more than one bean definition that the container must manage. Java configuration typically uses `@Bean`-annotated methods within a `@Configuration` class, each corresponding to one bean definition.

These bean definitions correspond to the actual objects that make up your application. Typically, you define service layer objects, persistence layer objects such as repositories or data access objects (DAOs), presentation objects such as Web controllers, infrastructure objects such as a JPA `EntityManagerFactory`, JMS queues, and so forth. Typically, one does not configure fine-grained domain objects in the container, because it is usually the responsibility of repositories and business logic to create and load domain objects.

## BeanFactory and ApplicationContext

The `BeanFactory` is the core interface of Spring's IoC container, responsible for creating, configuring, and managing beans. It uses configuration metadata to understand which beans to create, what dependencies they need, and how to connect them. The `ApplicationContext` extends the `BeanFactory` interface, providing all its bean-management capabilities along with additional features such as event publishing, internationalization, and integration with other Spring functionalities. In practice, developers usually work with `ApplicationContext` rather than `BeanFactory` directly.

[[Spring Framework]]