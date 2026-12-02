


When you log into any serious app, the system needs more than _username_ and _password_ sitting in a table. Spring Security has its own contract for what counts as "a user" — the `UserDetails` interface — and a production-grade entity is designed around satisfying that contract safely, without leaking security concerns into your domain model. The entity holds the data; something else (usually a thin adapter class) translates that data into the shape Spring Security expects. Getting this separation right from day one is what saves you from a messy rewrite later when you add roles, account locking, or a second authentication method.

## Where to start: entity or configuration?


![[flow.png]]


Neither one in isolation — you start from **the contract**, and that determines both. Spring Security's `AuthenticationProvider` asks a `UserDetailsService` for a `UserDetails` object. That single method call is the center of gravity for the whole design: it tells you exactly what fields your entity _must_ be able to produce. So the real starting point is:

1. Decide what `UserDetails` needs → design the **Entity**
2. Build the **Repository** to fetch it
3. Build the **UserDetailsService** that turns an Entity into a `UserDetails`
4. Register the **PasswordEncoder** bean
5. Wire the **AuthenticationProvider**
6. Write the **SecurityFilterChain** / `AuthenticationManager`
7. Expose **Controllers + DTOs** for register/login

This is a dependency chain, not a preference — step 6 cannot exist without step 3, step 3 cannot exist without step 1. Coding it in this order means every class you write only depends on things that already exist, so you're never stubbing things out or guessing.

## Step 1 — The required fields

A production auth entity needs more than `username` + `password`. Here's the standard field set and why each one earns its place:

|Field|Why production apps need it|
|---|---|
|`id`|Primary key. UUID is the common production choice (no sequential-guessing, merges safely across services).|
|`username` or `email`|The login identifier. Must be unique, indexed.|
|`password`|Always the **hash**, never plaintext. Stored as a `String`.|
|`enabled`|Lets you deactivate an account without deleting it (e.g. after email verification fails, or admin ban).|
|`accountNonExpired`|Supports time-limited accounts (trial accounts, temporary access).|
|`accountNonLocked`|Supports lockout after failed login attempts (brute-force protection).|
|`credentialsNonExpired`|Supports forced password rotation policies.|
|`authorities` / `roles`|What the user is allowed to do.|
|`createdAt` / `updatedAt`|Auditing — not security-critical, but expected in any production table.|

The four boolean flags look redundant at first, but each maps to a _different_ real-world reason a login should fail, and `UserDetails` asks for all four separately so your `AuthenticationProvider` can give a precise error (locked vs expired vs disabled) instead of one generic "bad credentials."

## Step 1 — The Entity

```java
@Entity
@Table(name = "app_user")
@Getter
@Setter
@NoArgsConstructor
public class User {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(nullable = false, unique = true)
    private String email;

    @Column(nullable = false)
    private String password;

    @Column(nullable = false)
    private boolean enabled = true;

    @Column(nullable = false)
    private boolean accountNonExpired = true;

    @Column(nullable = false)
    private boolean accountNonLocked = true;

    @Column(nullable = false)
    private boolean credentialsNonExpired = true;

    @ElementCollection(fetch = FetchType.EAGER)
    @CollectionTable(name = "user_roles", joinColumns = @JoinColumn(name = "user_id"))
    @Column(name = "role")
    private Set<String> roles = new HashSet<>();

    @CreationTimestamp
    private Instant createdAt;

    @UpdateTimestamp
    private Instant updatedAt;
}
```

Notice this class implements nothing from Spring Security — no `UserDetails`, no `GrantedAuthority`. That's deliberate. This entity is pure domain data: it should be just as valid in a system that has nothing to do with Spring Security. The translation happens next.

## Step 2 — Why not implement `UserDetails` directly on the entity

You _can_ make `User implements UserDetails` — plenty of tutorials do. In production it's usually avoided for one reason: your entity would be forced to expose methods like `getAuthorities()` returning `Collection<? extends GrantedAuthority>`, which means your persistence layer now has a hard dependency on `spring-security-core`. If you ever swap frameworks, add a second user type, or expose this entity through JPA relationships elsewhere, security-specific noise comes along for the ride. The standard production pattern is a small adapter instead:

```java
public class UserPrincipal implements UserDetails {

    private final User user;

    public UserPrincipal(User user) {
        this.user = user;
    }

    @Override
    public Collection<? extends GrantedAuthority> getAuthorities() {
        return user.getRoles().stream()
                .map(SimpleGrantedAuthority::new)
                .collect(Collectors.toSet());
    }

    @Override
    public String getPassword() { return user.getPassword(); }

    @Override
    public String getUsername() { return user.getEmail(); }

    @Override
    public boolean isAccountNonExpired() { return user.isAccountNonExpired(); }

    @Override
    public boolean isAccountNonLocked() { return user.isAccountNonLocked(); }

    @Override
    public boolean isCredentialsNonExpired() { return user.isCredentialsNonExpired(); }

    @Override
    public boolean isEnabled() { return user.isEnabled(); }
}
```

`GrantedAuthority` is the interface Spring Security uses to represent one permission; `SimpleGrantedAuthority` is its plain string-backed implementation — that's the one new piece here, everything else is just satisfying the `UserDetails` contract you already know.

## Step 3 — Repository + UserDetailsService

```java
public interface UserRepository extends JpaRepository<User, UUID> {
    Optional<User> findByEmail(String email);
}
```

```java
@Service
@RequiredArgsConstructor
public class AppUserDetailsService implements UserDetailsService {

    private final UserRepository userRepository;

    @Override
    public UserDetails loadUserByUsername(String email) throws UsernameNotFoundException {
        User user = userRepository.findByEmail(email)
                .orElseThrow(() -> new UsernameNotFoundException("No user with email: " + email));
        return new UserPrincipal(user);
    }
}
```

This is the exact bridge: the repository speaks in `User` (your entity), the service hands back `UserDetails` (Spring Security's contract), using the adapter to cross that boundary.

## Step 4 — PasswordEncoder and AuthenticationProvider

```java
@Configuration
public class SecurityBeansConfig {

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }

    @Bean
    public DaoAuthenticationProvider authenticationProvider(
            AppUserDetailsService userDetailsService,
            PasswordEncoder passwordEncoder) {
        DaoAuthenticationProvider provider = new DaoAuthenticationProvider();
        provider.setUserDetailsService(userDetailsService);
        provider.setPasswordEncoder(passwordEncoder);
        return provider;
    }
}
```

`DaoAuthenticationProvider` is the built-in `AuthenticationProvider` whose entire job is to call your `UserDetailsService`, then compare the submitted password against the stored hash using the `PasswordEncoder` — it's the piece that actually consumes everything you built in steps 1–3.

## Step 5 — Wiring it into the filter chain

```java
@Configuration
@EnableWebSecurity
@RequiredArgsConstructor
public class SecurityConfig {

    private final DaoAuthenticationProvider authenticationProvider;

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        http
            .authenticationProvider(authenticationProvider)
            .authorizeHttpRequests(auth -> auth
                .requestMatchers("/auth/register", "/auth/login").permitAll()
                .anyRequest().authenticated()
            )
            .csrf(AbstractHttpConfigurer::disable);
        return http.build();
    }

    @Bean
    public AuthenticationManager authenticationManager(AuthenticationConfiguration config) throws Exception {
        return config.getAuthenticationManager();
    }
}
```

At this point every bean from step 1 through step 5 exists and is wired together. Only now does it make sense to write a register/login controller and its request DTOs — writing them earlier would mean coding against pieces that don't exist yet.

## Why this order is "the" standard, not just "a" convention

If you tried to write the `SecurityFilterChain` first, you'd have nothing to pass as an `AuthenticationProvider`. If you tried to write the `UserDetailsService` first, you wouldn't know what fields to pull off the entity. Production codebases converge on entity → repository → service → provider → filter chain not because of a style guide, but because each layer is literally unbuildable without the one before it. Once you internalize that dependency direction, "where do I start" stops being a question you need to ask for any new security feature — you just follow the chain from data outward.



[[Spring Security]]