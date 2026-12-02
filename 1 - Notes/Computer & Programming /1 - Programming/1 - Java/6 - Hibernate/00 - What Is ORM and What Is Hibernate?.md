


Object-Relational Mapping (ORM) is a technique that lets you work with database records as Java objects, so you rarely write SQL by hand. Hibernate is the most widely used ORM framework for Java. It translates your objects into database tables and your method calls into SQL, and it translates the results back into objects. In Spring Boot, Hibernate works behind the scenes through Spring Data JPA, which is why you'll often use it without seeing it. This lesson explains the problem ORM solves, how Hibernate solves it, and how to build a small working example on your Debian 13 machine.

### The Problem ORM Solves

Java programs think in objects, while relational databases think in tables, rows, and columns. These two models don't fit together naturally, and the gap between them is called the **object-relational impedance mismatch**.

To see the problem, consider saving a student using plain JDBC, Java's low-level database API:

```java
String sql = "INSERT INTO students (name, email) VALUES (?, ?)";
try (Connection conn = DriverManager.getConnection(url, user, password);
     PreparedStatement ps = conn.prepareStatement(sql)) {
    ps.setString(1, student.getName());
    ps.setString(2, student.getEmail());
    ps.executeUpdate();
}
```

This code works, but it has several drawbacks. You write SQL strings by hand, which are easy to misspell and hard to refactor. You copy the same mapping logic for every table. Reading rows back means manually converting each column into a field. And if you rename a column, nothing warns you at compile time.

With an ORM, the same operation becomes:

```java
studentRepository.save(student);
```

The ORM takes care of generating the SQL, binding the values, and managing the connection.

### What ORM Is

ORM is a concept, a strategy for connecting object-oriented code to relational databases. An ORM framework does four main jobs:

1. **Mapping:** It links a Java class to a table, and its fields to columns.
2. **SQL generation:** It writes the INSERT, SELECT, UPDATE, and DELETE statements for you.
3. **Result conversion:** It turns rows returned from the database into Java objects.
4. **State tracking:** It remembers which objects changed and writes only those changes back to the database.

### What Hibernate Is

Hibernate is an open-source ORM framework originally created in 2001. It is the most popular implementation of the **Jakarta Persistence API (JPA)**, which is the standard specification for ORM in Java. This distinction matters:

- **JPA** is a set of interfaces and annotations, such as `@Entity` and `@Id`. It defines the rules.
- **Hibernate** is an implementation that follows those rules and adds its own extra features.

Because of this, you write code using JPA annotations and interfaces, and Hibernate does the actual work. Other JPA implementations exist, such as EclipseLink, but Hibernate is the default in Spring Boot.

### Step 1: Creating the Project

You can create a project at [start.spring.io](https://start.spring.io/) with Maven, Java 21, and the dependencies **Spring Data JPA** and **H2 Database**. Or you can add them manually to `pom.xml`:

```xml
<dependencies>
    <!-- Spring Data JPA: brings in Spring Data, JPA, and Hibernate -->
    <dependency>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-data-jpa</artifactId>
    </dependency>

    <!-- H2: a small in-memory database, ideal for learning -->
    <dependency>
        <groupId>com.h2database</groupId>
        <artifactId>h2</artifactId>
        <scope>runtime</scope>
    </dependency>
</dependencies>
```

Here is what each dependency does. `spring-boot-starter-data-jpa` is a "starter," a bundle of related libraries. It includes Hibernate (the JPA provider), Spring Data JPA (which generates repository implementations), and the connection pooling needed to talk to the database. `h2` provides a database that runs inside your Java process, so you don't need to install PostgreSQL or MySQL to practice. The `runtime` scope means the code needs H2 when the program runs, but your Java code doesn't import it directly, so it isn't needed at compile time.

### Step 2: Configuring the Database Connection

Open `src/main/resources/application.properties`:

```properties
# Where the database lives and how to log in
spring.datasource.url=jdbc:h2:mem:learningdb
spring.datasource.username=sa
spring.datasource.password=

# Which dialect of SQL Hibernate should generate
spring.jpa.database-platform=org.hibernate.dialect.H2Dialect

# What to do with the tables at startup and shutdown
spring.jpa.hibernate.ddl-auto=create-drop

# Print the SQL that Hibernate generates to the console
spring.jpa.show-sql=true
```

Each line has a specific purpose. `spring.datasource.url` tells Hibernate where the database is. The `jdbc:h2:mem:` prefix means an in-memory database called `learningdb`, which disappears when the program stops. `username` and `password` are the login credentials; H2's default user is `sa` with an empty password. `database-platform` tells Hibernate which SQL dialect to use. Different databases have small differences in syntax, and a dialect handles those differences. `ddl-auto=create-drop` tells Hibernate to create tables from your classes when the application starts and drop them when it stops. This is ideal for learning and testing, but never use it in production. `show-sql=true` prints each SQL statement to the console, which helps you see exactly what the ORM is doing.

### Step 3: Creating an Entity

An **entity** is a Java class that Hibernate maps to a database table. Create a file called `Student.java`:

```java
package com.example.demo;

import jakarta.persistence.*;

@Entity
@Table(name = "students")
public class Student {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, length = 100)
    private String name;

    @Column(unique = true)
    private String email;

    // JPA requires a no-argument constructor so it can create objects
    protected Student() {}

    public Student(String name, String email) {
        this.name = name;
        this.email = email;
    }

    public Long getId()    { return id; }
    public String getName() { return name; }
    public String getEmail() { return email; }

    @Override
    public String toString() {
        return "Student[id=" + id + ", name=" + name + ", email=" + email + "]";
    }
}
```

Let's go through each annotation and why it exists.

`@Entity` marks the class as something Hibernate should manage. Without it, Hibernate ignores the class completely.

`@Table(name = "students")` sets the table name. Without it, Hibernate would use the class name, `Student`. Setting it explicitly is good practice because it makes the database schema clear and independent of your class names.

`@Id` marks the field that serves as the primary key, the unique identifier for each row. Every entity needs exactly one.

`@GeneratedValue(strategy = GenerationType.IDENTITY)` tells the database to generate the ID automatically, typically through an auto-increment column. `IDENTITY` is the strategy that works well with H2 and PostgreSQL. You never set the ID yourself; the database assigns it when you save.

`@Column(nullable = false, length = 100)` customizes the column. `nullable = false` creates a `NOT NULL` constraint, so the database rejects a student without a name. `length = 100` creates a `VARCHAR(100)` column.

`@Column(unique = true)` on `email` creates a unique constraint, so two students can't share an email address. The database enforces this rule, not just your Java code.

`protected Student() {}` is a no-argument constructor. JPA needs it because Hibernate creates objects internally when it loads rows from the database. It's `protected` so that other code is discouraged from using it, while Hibernate can still reach it.

The fields `name` and `email` have no annotations beyond `@Column`. Hibernate maps them to columns with matching names by default.

When Hibernate starts, it reads this class and creates a table roughly equivalent to:

```sql
CREATE TABLE students (
    id    BIGINT AUTO_INCREMENT PRIMARY KEY,
    name  VARCHAR(100) NOT NULL,
    email VARCHAR(255) UNIQUE
);
```

You never wrote that SQL. Hibernate generated it from your annotations.

### Step 4: Creating a Repository

A **repository** is the interface you use to perform database operations. Spring Data JPA can generate the implementation for you. Create `StudentRepository.java`:

```java
package com.example.demo;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface StudentRepository extends JpaRepository<Student, Long> {

    List<Student> findByNameContainingIgnoreCase(String name);
}
```

`JpaRepository<Student, Long>` says this repository manages `Student` entities, whose primary key is of type `Long`. By extending this interface, you automatically receive methods such as `save()`, `findById()`, `findAll()`, `deleteById()`, and `count()`, with no implementation code.

The method `findByNameContainingIgnoreCase` is a **derived query**. Spring reads the method name and builds the query for you. Breaking the name down: `findBy` means SELECT, `Name` refers to the `name` field, `Containing` means LIKE `%value%`, and `IgnoreCase` makes the match case-insensitive. Spring generates roughly this SQL:

```sql
SELECT * FROM students WHERE LOWER(name) LIKE LOWER('%ali%')
```

### Step 5: Using It in the Application

Now replace the contents of `DemoApplication.java` with a version that saves and reads data:

```java
package com.example.demo;

import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;

import java.util.List;

@SpringBootApplication
public class DemoApplication {

    public static void main(String[] args) {
        SpringApplication.run(DemoApplication.class, args);
    }

    @Bean
    CommandLineRunner demo(StudentRepository repository) {
        return args -> {
            // Save two students. Hibernate generates INSERT statements.
            repository.save(new Student("Alireza", "alireza@example.com"));
            repository.save(new Student("Sara", "sara@example.com"));

            // Read all students. Hibernate generates a SELECT statement.
            System.out.println("All students:");
            repository.findAll().forEach(System.out::println);

            // Use the derived query we defined.
            List<Student> matches = repository.findByNameContainingIgnoreCase("ali");
            System.out.println("Names containing 'ali': " + matches);
        };
    }
}
```

`@SpringBootApplication` marks the main class and enables auto-configuration, which is how Spring detects Hibernate and H2 on the classpath and sets them up. `CommandLineRunner` is a functional interface that runs code once after the application starts. We use it here as a simple way to test without building a web interface. The `demo` method is a `@Bean`, so Spring creates it and injects the `StudentRepository` automatically through its parameter. This is dependency injection, which you'll use constantly in Spring Boot. Inside the lambda, `repository.save()` writes a new row, `findAll()` reads all rows, and `findByNameContainingIgnoreCase()` runs the derived query.

### Step 6: Running It and Reading the Output

Build and run from the project folder on your Debian 13 system:

```bash
./mvnw spring-boot:run
```

The `./mvnw` script is the Maven Wrapper, which downloads the correct Maven version automatically. You'll see console output similar to this:

```
Hibernate: create table students (id bigint generated by default as identity, email varchar(255), name varchar(100) not null, primary key (id))
Hibernate: alter table students add constraint UK_... unique (email)
Hibernate: insert into students (email,name) values (?,?)
Hibernate: insert into students (email,name) values (?,?)
Hibernate: select s1_0.id,s1_0.email,s1_0.name from students s1_0
All students:
Student[id=1, name=Alireza, email=alireza@example.com]
Student[id=2, name=Sara, email=sara@example.com]
Hibernate: select s1_0.id,s1_0.email,s1_0.name from students s1_0 where lower(s1_0.name) like ? escape '\' 
Names containing 'ali': [Student[id=1, name=Alireza, email=alireza@example.com]]
```

Notice that you never wrote any of those SQL statements. The lines beginning with `Hibernate:` come from `show-sql=true`, and they show what the ORM generated from your code. The first lines create the table. The two `insert` lines come from your two `save()` calls. The `select` lines come from `findAll()` and the derived query.

### Step 7: Core Hibernate Concepts

Several ideas inside Hibernate explain why it behaves the way it does.

**The Session (EntityManager in JPA)** is Hibernate's main working object. It represents one conversation with the database. Every time you load or save an entity, the session is involved.

**The persistence context** is a cache inside the session. Each entity is tracked as one of several states: _transient_ (new and not saved), _managed_ (loaded and tracked by Hibernate), _detached_ (was managed but is no longer tracked), or _removed_ (scheduled for deletion). Understanding these states helps explain surprising behavior, such as why changing an object doesn't always update the database.

**Dirty checking** is the process where Hibernate compares managed entities against their original values when a transaction ends. If you change a field, Hibernate detects the change and writes an UPDATE automatically. This means you can often update data just by calling a setter inside a transaction, with no explicit save call.

**Transactions** group several operations into one unit that either fully succeeds or fully fails. Spring Boot's `@Transactional` annotation handles this for you. Here's an example you can add to a service class later:

```java
@Transactional
public void transferName(Long id, String newName) {
    Student s = repository.findById(id).orElseThrow();
    s.setName(newName); // No save() needed: dirty checking detects this change
}
```

The `@Transactional` annotation starts a transaction before the method runs and commits it when the method finishes. If an exception is thrown, the transaction rolls back and no partial changes are saved. The method uses `findById`, which returns an `Optional`, and `orElseThrow()`, which throws an exception if no record exists. Because the method is inside a transaction, the change to `name` is written at the end, automatically.

**Lazy versus eager loading** controls when related data is fetched. If a `Student` had a list of `Course` objects, Hibernate could load the courses immediately (eager) or only when your code first accesses them (lazy). Lazy loading is the default for collections because it avoids loading unnecessary data, but it can cause a `LazyInitializationException` if you access the data after the session has closed. Knowing this now will save you time later.

### Using Hibernate Without Spring

To understand Hibernate on its own, it helps to see the native API. This snippet uses the `EntityManager` from JPA, which Hibernate implements:

```java
EntityManagerFactory emf = Persistence.createEntityManagerFactory("learning-unit");
EntityManager em = emf.createEntityManager();

em.getTransaction().begin();
em.persist(new Student("Omar", "omar@example.com"));
em.getTransaction().commit();

em.close();
emf.close();
```

`Persistence.createEntityManagerFactory` reads a configuration named `learning-unit` from `META-INF/persistence.xml` and builds a factory, an expensive object you create once per application. `createEntityManager` creates a session for one unit of work. The transaction methods `begin` and `commit` wrap the changes, and `persist` tells Hibernate to manage the new object and eventually insert it. Finally, closing the manager and factory releases the resources. Spring Boot hides all of this setup, which is why it's worth knowing once what it's doing for you.

### Advantages and Trade-offs

ORM is powerful, but it's not a perfect solution. Its main advantages are reduced boilerplate code, database independence (switching from H2 to PostgreSQL usually means changing a dialect and a URL), type safety, and automatic change tracking. Its trade-offs include a learning curve, because the behavior of the session and lazy loading can surprise beginners. Generated SQL can also be inefficient if you aren't careful, a problem known as the N+1 query problem. Finally, complex reporting queries are sometimes clearer and faster when written directly in SQL, and Hibernate supports this through native queries.

### Recap

ORM bridges the gap between object-oriented Java code and relational databases, so you can work with objects instead of hand-written SQL. Hibernate is the most popular ORM framework in Java, and it implements the JPA standard. In a Spring Boot project, you define entities with annotations like `@Entity`, `@Id`, and `@Column`, you define repositories by extending `JpaRepository`, and you configure the connection in `application.properties`. Hibernate then creates the tables, generates the SQL, and converts results back into objects. Concepts like the session, the persistence context, dirty checking, and transactions explain most of its behavior, and they're worth understanding as you continue learning.

As a next step, try adding a `Course` entity with a `@ManyToOne` relationship to `Student`, and watch how the generated SQL changes in the console.




[[Hibernate & JDBC]]