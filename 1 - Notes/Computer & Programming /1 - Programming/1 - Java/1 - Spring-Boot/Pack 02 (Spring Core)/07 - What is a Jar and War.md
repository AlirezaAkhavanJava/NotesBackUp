A JAR file and a WAR file are both just ZIP archives with a different purpose stamped on them — the extension tells the JVM (or a server) what to do with what's inside. Think of them as two packaging formats for the same basic idea: "bundle up compiled Java code and whatever it needs to run." The difference is _who's expected to run it_ and _what else gets bundled alongside the code_.

## JAR — Java ARchive

A JAR is the default way to package Java classes. Compile your `.java` files into `.class` files, zip them up along with any resources (properties files, images, whatever), and you've got a JAR. That's really it at the core — it's a ZIP with a `.jar` extension and one extra thing: a `META-INF/MANIFEST.MF` file.

The manifest is what makes a JAR more than just "classes in a zip." It's a small text file with key-value pairs, and the one that matters most is `Main-Class`:

```
Manifest-Version: 1.0
Main-Class: com.example.App
```

With that line in place, you can run the jar directly:

```bash
java -jar app.jar
```

...and the JVM knows where to start — it looks up `Main-Class`, finds `App`, and calls its `main` method. Without a `Main-Class` entry, the jar is still perfectly valid — it just can't be executed on its own; it's meant to be used as a _library_, something another project adds to its classpath.

So there are really two flavors in practice:

- **Library jar** — no main class, no entry point, just classes for other code to depend on. This is what you pull in from Maven Central every time you add a dependency — `junit.jar`, `jackson-databind.jar`, and so on.
- **Executable jar** — has a `Main-Class`, can be run with `java -jar`, and is a complete runnable program on its own.

A plain jar built by `javac` + `jar` only contains _your_ classes though — if your app depends on other libraries, those aren't inside it by default. That's why Spring Boot apps use something called a "fat jar" (also called an "uber jar") — a jar that has your code _and_ all its dependencies unpacked and repackaged inside it, so `java -jar myapp.jar` just works without you needing to manage a classpath separately. Spring Boot's Maven/Gradle plugin builds this for you.

## WAR — Web application ARchive

A WAR is also a ZIP, also has a manifest — but it follows a strict, predefined internal layout because it's built to be deployed _into a servlet container_ (Tomcat, Jetty, that kind of thing), not run directly by `java -jar`.

The layout looks like this:

```
myapp.war
├── index.html, *.jsp              ← static/web-facing files, served directly
└── WEB-INF/
    ├── web.xml                    ← deployment descriptor (routes, filters, etc.)
    ├── classes/                   ← your compiled .class files
    └── lib/                       ← dependency jars go here
```

Everything under `WEB-INF/` is invisible to a browser — a request for `/WEB-INF/classes/com/example/App.class` gets blocked by the container. Only what's outside `WEB-INF` (or routed through a servlet) is reachable from the outside.

You don't run a WAR with `java -jar`. You hand it to a servlet container — drop it in Tomcat's `webapps/` folder, or deploy it through a management console — and _the container_ unpacks it, reads `web.xml`, wires up the servlets, and starts serving requests on whatever context path matches the file name (`myapp.war` → `http://host:8080/myapp/`).

## Why this matters for you specifically, coming from Spring Boot

This is where it clicks together with what you already know about Tomcat and deployment. Spring Boot's default setup produces an _executable jar_ with an **embedded** Tomcat inside it — the server itself is just another dependency packed into the fat jar. That's why `java -jar yourapp.jar` starts a web app and it's already listening on a port: there's a whole Tomcat instance living inside that jar, started from your `main` method.

The WAR model is the older, pre-Boot way of doing things: you don't embed a server, you build a WAR and deploy it to a Tomcat (or other container) that's already running separately, managed by the OS as its own long-lived process. Spring Boot _can_ still produce a WAR if you want that — you'd extend `SpringBootServletInitializer` and mark the embedded container dependency as `provided` — but by default, Boot pushes you toward "jar with embedded server" because it's simpler to run, version, and deploy as one self-contained unit. That's also exactly why an executable jar fits so naturally into a systemd service file the way you've set Jenkins up: one binary, one process, `java -jar` as the `ExecStart` command, no external container to install and keep in sync.

One related format worth a quick mention since it sits right next to these two: **EAR** (Enterprise ARchive) — a wrapper one level up that can bundle _multiple_ WARs and JARs together for deployment into a full Java EE application server. You won't run into this much doing Spring Boot work; it belongs to the older Java EE / Jakarta EE application-server world.





[[Spring Framework]]