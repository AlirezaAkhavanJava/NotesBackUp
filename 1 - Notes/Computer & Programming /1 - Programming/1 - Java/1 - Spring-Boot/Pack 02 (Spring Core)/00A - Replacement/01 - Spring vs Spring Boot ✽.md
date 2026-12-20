Spring and Spring Boot aren't the same thing, even though people use the names interchangeably half the time. Spring Boot sits on top of the Spring Framework — the Framework is the foundation, Boot is extra functionality built on that foundation.

## What Spring actually is

Spring (the "Spring Framework") is the core piece — an open-source framework for building Java/JVM apps, especially the enterprise/web kind. Its whole idea is IoC and DI: instead of your code creating and wiring objects itself with `new`, Spring creates and wires them for you. Those managed objects are what Spring calls beans.

On top of that core, Spring ships a pile of modules — Spring MVC for web apps, Spring Data for databases, Spring Security for auth, Spring AOP, transaction management, testing support... the list goes on. But the container and IoC/DI is the thing all of that sits on.

## What Spring Boot actually is

Spring Boot is Spring, but opinionated — it exists to get a production-ready Spring app running fast instead of you wiring everything by hand. What it brings to the table:

- Auto-configuration — it looks at what's on your classpath and configures Spring accordingly, so you're not doing it manually.
- Starter dependencies — `spring-boot-starter-web`, say, pulls in everything a web app needs in one shot.
- An embedded server — Tomcat, Jetty, Undertow, whatever — baked right in, so your app just runs as a normal Java program.
- Barely any XML — it's annotations and Java config, mostly.
- Production tooling — Actuator for health checks and metrics.
- Executable JARs — `java -jar app.jar` and you're done.

A typical Spring Boot app starts here:

```java
@SpringBootApplication
public class MyApp {
    public static void main(String[] args) {
        SpringApplication.run(MyApp.class, args);
    }
}
```

**So, side by side**

||Spring|Spring Boot|
|---|---|---|
|What it is|The core framework + IoC container|Built on top of Spring|
|Main goal|Flexibility, full infrastructure|Speed, convenience, sane defaults|
|Configuration|Mostly manual|Mostly automatic|
|Server|You set one up yourself|Comes embedded|
|Boilerplate|More|Way less|

When people say "Spring Boot is built on top of Spring", that's exactly what they mean — Boot uses Spring as its foundation and just makes working with it faster and less painful.


[[Spring Framework]]