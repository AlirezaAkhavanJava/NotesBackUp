

The `Configuration` class from `org.hibernate.cfg` is Hibernate's native bootstrap object. Before Hibernate can talk to a database, it needs to know the connection details, the SQL dialect, the schema behavior, and which classes are entities. `Configuration` collects all of that information, validates it, and produces a `SessionFactory`, the heavyweight object that creates sessions for your work. In this lesson you'll learn each part of `Configuration`, the three ways to feed it settings, and how to build a working setup in the `orm-lesson` project from the previous lesson.

## Part 1: Where Configuration Fits

You met `persistence.xml` and `EntityManagerFactory` in the last lesson. That path follows the JPA standard. Hibernate also has its own native API, and `Configuration` belongs to it. The two paths lead to the same result, but they use different vocabulary:

|Concept|JPA standard|Hibernate native|
|---|---|---|
|Settings file|`META-INF/persistence.xml`|`hibernate.cfg.xml` (or `hibernate.properties`)|
|Bootstrap object|`Persistence.createEntityManagerFactory(...)`|`new Configuration()...buildSessionFactory()`|
|Factory|`EntityManagerFactory`|`SessionFactory`|
|Working object|`EntityManager`|`Session`|
|Transaction|`EntityTransaction`|`Transaction`|

In Hibernate 6, `Session` implements `EntityManager`, and `SessionFactory` implements `EntityManagerFactory`, so the two worlds overlap heavily. Native `Configuration` is still common in older codebases, in tutorials, and in projects that want explicit control over bootstrapping. Learning it also helps you understand what happens under the hood of any Hibernate setup.

## Part 2: The Big Picture of Bootstrapping

Creating a `SessionFactory` involves four stages. Here they are as a flow:

```
Settings sources  →  Configuration  →  StandardServiceRegistry  →  SessionFactory
(xml, properties,      (collects and     (creates the connection      (ready to open
 code)                  validates)        pool, dialect, services)     Sessions)
```

Each stage has a job. **Settings sources** are where you write the database URL, credentials, and other options. **`Configuration`** gathers those settings and records the entity mappings. **`StandardServiceRegistry`** takes the settings and builds the services Hibernate needs, such as the JDBC connection provider, the dialect, and the statistics collector. The **`SessionFactory`** uses the registry and the mappings to build everything needed to create sessions. You'll write code for the first two stages, and Hibernate handles the rest.

## Part 3: A Tour of the Configuration Methods

Here are the methods you'll use most often. Learn what each one does before you see them in code.

|Method|What it does|
|---|---|
|`new Configuration()`|Creates an empty configuration. It also loads `hibernate.properties` from the classpath if that file exists.|
|`configure()`|Loads `hibernate.cfg.xml` from the root of the classpath.|
|`configure(String path)`|Loads an XML file from a custom path on the classpath.|
|`addAnnotatedClass(Class<?>)`|Registers an entity class programmatically.|
|`addPackage(String)`|Scans a package for mapping metadata (less common).|
|`setProperty(String, String)`|Sets one configuration property in code.|
|`getProperty(String)`|Reads a property back, useful for debugging.|
|`getProperties()`|Returns all properties as a `Properties` object.|
|`buildSessionFactory()`|Creates the `SessionFactory` using an internally built registry.|
|`buildSessionFactory(ServiceRegistry)`|Creates the `SessionFactory` using a registry you built and control.|

Notice that most methods return the `Configuration` object itself. That's why you can chain calls, as you'll see shortly. This style is called a fluent interface.

## Part 4: Three Ways to Supply Settings

Hibernate accepts settings from three places. Each has strengths, and you can mix them.

### Option A: hibernate.cfg.xml (the classic approach)

This is the most common approach for learning. It keeps configuration separate from code, and it lists the entity mappings in one place. Create `src/main/resources/hibernate.cfg.xml`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE hibernate-configuration PUBLIC
        "-//Hibernate/Hibernate Configuration DTD 3.0//EN"
        "https://hibernate.org/dtd/hibernate-configuration-3.0.dtd">

<hibernate-configuration>
    <session-factory>

        <!-- JDBC connection settings -->
        <property name="hibernate.connection.driver_class">org.h2.Driver</property>
        <property name="hibernate.connection.url">jdbc:h2:mem:configdb</property>
        <property name="hibernate.connection.username">sa</property>
        <property name="hibernate.connection.password"></property>

        <!-- SQL dialect: the flavor of SQL Hibernate writes -->
        <property name="hibernate.dialect">org.hibernate.dialect.H2Dialect</property>

        <!-- Schema behavior: create tables at startup, drop them at shutdown -->
        <property name="hibernate.hbm2ddl.auto">create-drop</property>

        <!-- Logging: print SQL and format it across lines -->
        <property name="hibernate.show_sql">true</property>
        <property name="hibernate.format_sql">true</property>

        <!-- Entity classes to register -->
        <mapping class="com.example.orm.Student"/>

    </session-factory>
</hibernate-configuration>
```

Let's go through the pieces. The `<!DOCTYPE>` line tells the XML parser which schema to validate against. Hibernate ships this DTD inside its jar, so the parser doesn't need internet access. A misspelled DOCTYPE is one of the most common causes of startup errors.

The `<hibernate-configuration>` and `<session-factory>` elements are required wrappers. Everything inside `session-factory` describes one `SessionFactory`. Each `<property>` has a `name` and a value. The names here use Hibernate's native prefix `hibernate.connection.*`. These are equivalent to the JPA names from the last lesson, such as `jakarta.persistence.jdbc.url`, and Hibernate accepts both.

`hibernate.connection.driver_class` names the JDBC driver. Without it, Hibernate can't open a connection. `hibernate.connection.url` is the database location; `jdbc:h2:mem:configdb` is an in-memory H2 database named `configdb`. The username and password are the login. H2's default is `sa` with an empty password.

`hibernate.dialect` selects the SQL dialect, `hibernate.hbm2ddl.auto` controls schema creation, and the two `show_sql` settings turn on logging, exactly as in the previous lesson. The `<mapping class>` element registers `Student` as an entity. This is the XML equivalent of calling `addAnnotatedClass`.

### Option B: Programmatic settings in code

You can also set everything in Java. This is useful when settings come from environment variables or from a runtime decision. The equivalent code looks like this:

```java
Configuration cfg = new Configuration();
cfg.setProperty("hibernate.connection.driver_class", "org.h2.Driver");
cfg.setProperty("hibernate.connection.url", "jdbc:h2:mem:configdb");
cfg.setProperty("hibernate.connection.username", "sa");
cfg.setProperty("hibernate.connection.password", "");
cfg.setProperty("hibernate.dialect", "org.hibernate.dialect.H2Dialect");
cfg.setProperty("hibernate.hbm2ddl.auto", "create-drop");
cfg.setProperty("hibernate.show_sql", "true");
cfg.addAnnotatedClass(Student.class);
```

This code produces the same settings as the XML file. Each `setProperty` call stores one key-value pair. `addAnnotatedClass(Student.class)` registers the entity, and the class reference is checked by the compiler, so a typo in the class name becomes a compile error rather than a runtime surprise. The trade-off is that changing a setting now requires recompiling, which is why many teams prefer XML or properties files for connection details.

### Option C: hibernate.properties

A third option is a plain properties file named `hibernate.properties` in `src/main/resources`. Hibernate loads it automatically when you create a `Configuration`, so you don't need to call `configure()`:

```properties
hibernate.connection.driver_class=org.h2.Driver
hibernate.connection.url=jdbc:h2:mem:configdb
hibernate.connection.username=sa
hibernate.connection.password=
hibernate.dialect=org.hibernate.dialect.H2Dialect
hibernate.hbm2ddl.auto=create-drop
hibernate.show_sql=true
```

This file contains only settings, with no entity mappings. Each line is a `key=value` pair, and lines beginning with `#` are comments. Because it's loaded automatically, it's convenient for simple projects. Entities must still be registered in code or in XML.

**Precedence:** When the same key appears in several places, the value set later usually wins. In practice, `hibernate.properties` is read first, then `configure()` reads the XML, and then any `setProperty` calls override both. Avoid relying on this in production. Use one clear source for each setting, and check the result with `getProperty`.

## Part 5: Building the Project

You'll reuse the `orm-lesson` project from the previous lesson. It already has `hibernate-core` and `h2` in `pom.xml`, and the `Student` entity in `com.example.orm`. Keep those files.

Create the XML file from Option A in `src/main/resources/hibernate.cfg.xml`. Because the mapping is in the XML, don't also call `addAnnotatedClass` in the same setup, or Hibernate may register `Student` twice.

Now create `src/main/java/com/example/orm/ConfigDemo.java`:

```java
package com.example.orm;

import org.hibernate.Session;
import org.hibernate.SessionFactory;
import org.hibernate.Transaction;
import org.hibernate.cfg.Configuration;
import org.hibernate.boot.registry.StandardServiceRegistryBuilder;
import org.hibernate.service.ServiceRegistry;

import java.util.List;

public class ConfigDemo {

    public static void main(String[] args) {

        // STEP 1: Create the Configuration and load hibernate.cfg.xml from the classpath.
        Configuration cfg = new Configuration().configure();

        // Inspect what was loaded. This is a handy debugging technique.
        System.out.println("URL:     " + cfg.getProperty("hibernate.connection.url"));
        System.out.println("Dialect: " + cfg.getProperty("hibernate.dialect"));

        // STEP 2: Build a registry from the settings. The registry creates
        // the services Hibernate needs (connection provider, dialect, and so on).
        ServiceRegistry registry = new StandardServiceRegistryBuilder()
                .applySettings(cfg.getProperties())
                .build();

        SessionFactory sessionFactory = null;
        try {
            // STEP 3: Build the SessionFactory. This is expensive, so do it once.
            sessionFactory = cfg.buildSessionFactory(registry);

            // STEP 4: Use the factory to write and read data.
            saveStudent(sessionFactory, "Alireza", "alireza@example.com");
            saveStudent(sessionFactory, "Sara", "sara@example.com");

            System.out.println("\n--- All students ---");
            List<Student> all = listStudents(sessionFactory);
            all.forEach(System.out::println);

        } finally {
            // STEP 5: Clean up in reverse order. Close the factory, then destroy the registry.
            if (sessionFactory != null) {
                sessionFactory.close();
            }
            StandardServiceRegistryBuilder.destroy(registry);
        }
    }

    static void saveStudent(SessionFactory sf, String name, String email) {
        // A Session is a lightweight unit of work, similar to an EntityManager.
        try (Session session = sf.openSession()) {
            Transaction tx = session.beginTransaction();
            session.persist(new Student(name, email));
            tx.commit();
        }
    }

    static List<Student> listStudents(SessionFactory sf) {
        try (Session session = sf.openSession()) {
            return session.createQuery("from Student", Student.class).getResultList();
        }
    }
}
```

The `main` method follows five steps, each with a reason.

**Step 1** creates the `Configuration` and calls `configure()`. That method searches the classpath for `hibernate.cfg.xml` and reads every setting and mapping in it. Printing two values with `getProperty` confirms the file was found and parsed. If it wasn't found, Hibernate throws an error at this point, which is the earliest and most useful place to catch the problem.

**Step 2** builds a `StandardServiceRegistry`. The `applySettings` method takes the `Properties` from the configuration. The registry is where Hibernate creates the connection provider, the dialect instance, and the other services. Notice that the registry is a separate object you must clean up later. This is the main difference from the simpler `buildSessionFactory()` call with no arguments, which creates and manages a registry for you.

**Step 3** calls `cfg.buildSessionFactory(registry)`. This is the moment when Hibernate reads all your entity mappings, validates them, prepares the SQL for each entity, and creates the schema, because of `create-drop`. The `SessionFactory` is thread-safe and expensive, so you create it once and share it.

**Step 4** does the actual work. `openSession()` creates a `Session`, which is a short-lived unit of work. `beginTransaction()` returns a `Transaction`, and `commit()` makes the change permanent. `session.persist` schedules an INSERT, just like the JPA version from the previous lesson. `createQuery("from Student", Student.class)` uses HQL, Hibernate's query language. It works like JPQL, but the `from` shorthand is a Hibernate convenience. The `try (Session session = ...)` syntax is try-with-resources, which closes the session automatically even if an exception occurs.

**Step 5** cleans up. The `finally` block closes the factory first, because the factory depends on the registry. Then `StandardServiceRegistryBuilder.destroy(registry)` releases the registry's resources, such as the connection pool. Skipping this step can leave resources open, which causes warnings at shutdown.

### Running it

Open `pom.xml` and change the `mainClass` in the `exec-maven-plugin` configuration to `com.example.orm.ConfigDemo`. Because the pom hard-codes this value, changing it on the command line with `-D` won't override it. Then run from the `orm-lesson` folder:

```bash
mvn compile exec:java
```

Before running, you can confirm that Maven copied the XML file to the place Hibernate looks:

```bash
ls target/classes/hibernate.cfg.xml
```

If that prints the path, the file is on the classpath. The output looks roughly like this, with Hibernate's logging around it:

```
URL:     jdbc:h2:mem:configdb
Dialect: org.hibernate.dialect.H2Dialect
Hibernate:
    create table Student (...)
Hibernate:
    insert into Student (email,name) values (?,?)
Hibernate:
    insert into Student (email,name) values (?,?)

--- All students ---
Hibernate:
    select s1_0.id,s1_0.email,s1_0.name from Student s1_0
Student[id=1, name=Alireza, email=alireza@example.com]
Student[id=2, name=Sara, email=sara@example.com]
```

The table name may appear as `Student` or `students`, depending on whether `@Table` is in your entity. Your `Student` class uses `@Table(name = "students")`, so the output will show `students`. The exact formatting also varies by Hibernate version.

## Part 6: The Common Pattern for Real Projects

In a larger application, you don't want to rebuild the factory in every class. The standard pattern is a small utility class that creates the `SessionFactory` once and gives it to the rest of the code. Here is `HibernateUtil.java`:

```java
package com.example.orm;

import org.hibernate.SessionFactory;
import org.hibernate.cfg.Configuration;

public final class HibernateUtil {

    // Created once, when the class is first loaded.
    private static final SessionFactory SESSION_FACTORY = buildSessionFactory();

    private HibernateUtil() {}   // a utility class should never be instantiated

    private static SessionFactory buildSessionFactory() {
        try {
            return new Configuration()
                    .configure()                    // reads hibernate.cfg.xml
                    .buildSessionFactory();
        } catch (Throwable ex) {
            System.err.println("SessionFactory creation failed: " + ex);
            throw new ExceptionInInitializerError(ex);
        }
    }

    public static SessionFactory getSessionFactory() {
        return SESSION_FACTORY;
    }

    public static void shutdown() {
        SESSION_FACTORY.close();
    }
}
```

The `private static final` field means the factory is built exactly once, and `final` prevents reassignment. The private constructor stops anyone from creating an instance of this utility class. The `try`/`catch` prints a clear message and rethrows as `ExceptionInInitializerError`, which is the standard Java signal that a static initializer failed. `getSessionFactory()` gives other classes access, and `shutdown()` closes it at application exit.

This version uses the simpler `buildSessionFactory()` with no registry argument. That's acceptable for most learning projects, since Hibernate manages the registry internally. The explicit-registry version in `ConfigDemo` is worth knowing because it gives you control when you need to customize services.

## Part 7: Under the Hood

Several things happen when `buildSessionFactory` runs, and knowing them helps you debug problems.

Hibernate first reads the properties and assembles a `Properties` object. It then creates the `StandardServiceRegistry`, which selects a dialect, sets up JDBC connection handling, and configures the logging and statistics services. Next, it scans each registered entity and builds metadata: table names, column names, types, primary keys, and relationships. Finally, it prepares the SQL statements it will need and, if `hbm2ddl.auto` is set, runs the schema tool.

The result is a `SessionFactory` that holds all this metadata and can create sessions quickly. That's why building the factory is slow and opening sessions is fast. It's also why a misconfigured entity usually fails at startup rather than during a later query, which is a helpful property.

## Part 8: Troubleshooting

Most `Configuration` problems fall into a few categories. This table lists the symptoms, causes, and fixes.

|Symptom|Likely cause|Fix|
|---|---|---|
|`HibernateException: /hibernate.cfg.xml not found`|The file isn't on the classpath|Place it in `src/main/resources`, then check `target/classes`|
|`Unable to load class org.h2.Driver`|H2 dependency missing or wrong scope|Check `pom.xml` for the `h2` dependency|
|`UnknownEntityException` or "Unknown entity"|The entity isn't registered|Add `<mapping class="..."/>` or call `addAnnotatedClass`|
|Entity registered twice or duplicate errors|Both XML mapping and `addAnnotatedClass` used|Keep only one registration method|
|`SAXParseException` on startup|Malformed XML or wrong DOCTYPE|Compare the header with the example, check every tag is closed|
|Tables not created|`hbm2ddl.auto` missing or set to `none`|Set it to `create-drop` for learning|
|Warnings about unclosed resources|`destroy(registry)` or `close()` skipped|Use the `finally` block shown in `ConfigDemo`|

## Part 9: Exercises

Try these on your own, in order.

1. Change `hibernate.show_sql` to `false` and rerun. Notice the SQL disappears, and the program output remains.
2. Move the connection URL into `hibernate.properties` and remove it from the XML. Confirm the program still works and that `getProperty` still prints the URL.
3. Replace the XML mapping with `cfg.addAnnotatedClass(Student.class)` in `ConfigDemo`, and remove the `<mapping>` line from the XML. Confirm the output is identical.
4. Change the database to a file-based H2 database by using `jdbc:h2:file:./data/configdb`. Run the program twice. Because `create-drop` drops tables at shutdown, the data is still removed, which teaches you why `create-drop` is only for experiments.

## Recap

The `Configuration` class is Hibernate's native bootstrap object. You use it to collect settings from `hibernate.cfg.xml`, `hibernate.properties`, or code, register entity classes, and then build a `SessionFactory`. The factory is expensive, so you create it once and share it. Sessions and transactions are cheap, so you open one per unit of work. The `StandardServiceRegistry` holds the services that do the real work, and you must destroy it when you finish.

The three settings sources are interchangeable, and the choice is about where the configuration should live. XML keeps mappings and settings visible in one place, properties files are simple for flat settings, and code gives you flexibility at the cost of recompiling. Whichever you choose, check your settings with `getProperty`, confirm the file is on the classpath, and register every entity exactly once.


[[Hibernate & JDBC]]