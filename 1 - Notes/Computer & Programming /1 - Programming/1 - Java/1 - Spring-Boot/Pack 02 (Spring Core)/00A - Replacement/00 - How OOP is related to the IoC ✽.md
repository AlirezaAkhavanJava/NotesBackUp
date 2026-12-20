

Java is primarily object-oriented. Objects wrap up three things: state (fields), behavior (methods), and identity — each object is its own thing, separate from every other instance. Almost everything you touch in Java is an object. The exceptions are primitives (`int`, `boolean`, `double`...), static members, and a few language-level constructs that just don't fit the object model.

Normally your code decides when to build something and how to wire it together:

```java
UserRepository repository = new UserRepository();
UserService service = new UserService(repository);
```

IoC flips that around. You don't call `new` anymore — you ask a container for what you need, and it hands it to you. That's the "inversion" in Inversion of Control: control over creating objects moves out of your code and into the container.

> You simply say i need this object and container hand it to you.

The thing that actually makes this happen is Dependency Injection (DI). A dependency is just an object your class needs to do its job — `UserService` needs a `UserRepository`. Injection means the container pushes that dependency in for you instead of your class going out and grabbing it itself:

```java
@Component
public class UserService {

    private final UserRepository repository;

    public UserService(UserRepository repository) {
        this.repository = repository;
    }
}
```

`UserService` never writes `new UserRepository()` anywhere — it just says "give me a `UserRepository`" through its constructor, and whoever's holding it figures out how to satisfy that.

So why go through all this? A few reasons:

1. We get loose coupling — `UserService` depends on the type `UserRepository`, not one specific implementation of it. Real one, fake one, in-memory one, doesn't matter, as long as it fulfills that type.
2. Control flips to whoever's assembling the objects — instead of your code deciding when things get built and wired together, that job belongs to the framework now. You just say what you want, it does the rest.
3. And testing, this is where it actually pays off, so look for yourself:

```java
public class UserService {
    private final UserRepository repository = 
	    new UserRepository(); // hardcoded
    ...
}

@Test
void testFindUser() {
    UserService service = new UserService();
    assertTrue(service.findUser("alice").isPresent());
}
```

Looks fine until you realize `UserRepository` here is real — it opens an actual database connection. So now this "test" needs a live database up, with the right rows already sitting in it, or it just fails. Not because your logic's wrong — because the environment isn't there.

Now the other version:

```java
@Test
void testFindUser() {
    UserRepository fakeRepository = new FakeUserRepository();
    UserService service = new UserService(fakeRepository);
    assertTrue(service.findUser("alice").isPresent());
}
```

No container, no database, nothing — `FakeUserRepository` is just something simple holding a `Map` in memory, returning whatever you feed it. Runs instantly, same result every time, and the only way it fails is if your actual logic is broken.

That's the gap `new` leaves you stuck in — hardcode the dependency inside the class and you've locked every test of that class to a real repository too, no way around it except editing the source itself.




[[Spring Framework]]