

Most Spring Security tutorials stop at `User implements UserDetails` with a hardcoded list of `SimpleGrantedAuthority`. That works for a demo, but it causes real problems in production: your JPA entity ends up polluted with Spring Security methods it has no business knowing about (`isAccountNonExpired()`, `getAuthorities()`...), your roles are loose strings scattered across the codebase with typos waiting to happen, and there's no clean way to say "ADMIN can do everything USER can do, plus more" without duplicating permission lists everywhere.

The production design separates three concerns that beginners tend to merge into one class: **what permissions exist** (an enum), **what roles are** (a bundle of those permissions, also an enum), **what a user is** (a plain JPA entity with zero Spring Security imports), and **how Spring Security sees that user** (a thin adapter class). Let's build it piece by piece, bottom-up.

### 1. `Permission` — the smallest unit of access

A permission is one specific thing someone is allowed to do. Model it as an enum with a string value, because that string is what ends up inside the `GrantedAuthority` and what you'll check in `@PreAuthorize`:

```java
public enum Permission {
    USER_READ("user:read"),
    USER_WRITE("user:write"),
    ADMIN_READ("admin:read"),
    ADMIN_WRITE("admin:write");

    private final String value;

    Permission(String value) {
        this.value = value;
    }

    public String getValue() {
        return value;
    }
}
```

The colon-separated string (`"user:read"`) is just a convention — it reads well in logs and in `@PreAuthorize("hasAuthority('user:write')")`, and it's instantly recognizable as a permission rather than a role.

### 2. `Role` — a named bundle of permissions

This is the part you specifically asked about. A role doesn't carry its own logic — it just maps to a fixed `Set<Permission>`. Each enum constant hands that set to the constructor:

```java
public enum Role {
    USER(Set.of(
        Permission.USER_READ,
        Permission.USER_WRITE
    )),
    ADMIN(Set.of(
        Permission.USER_READ,
        Permission.USER_WRITE,
        Permission.ADMIN_READ,
        Permission.ADMIN_WRITE
    ));

    private final Set<Permission> permissions;

    Role(Set<Permission> permissions) {
        this.permissions = permissions;
    }

    public Set<Permission> getPermissions() {
        return permissions;
    }

    public Set<SimpleGrantedAuthority> getAuthorities() {
        Set<SimpleGrantedAuthority> authorities = permissions.stream()
                .map(permission -> new SimpleGrantedAuthority(permission.getValue()))
                .collect(Collectors.toSet());

        authorities.add(new SimpleGrantedAuthority("ROLE_" + this.name()));

        return authorities;
    }
}
```

`getAuthorities()` is the method that actually produces what Spring Security understands: a collection of `GrantedAuthority`. Notice it adds **two kinds** of authority — the individual permission strings (`"user:read"`, `"admin:write"`) _and_ a `"ROLE_ADMIN"` style authority. That second one exists purely because Spring Security's `hasRole("ADMIN")` is sugar for `hasAuthority("ROLE_ADMIN")` — it automatically prepends `ROLE_` and checks for that exact authority string. If you don't add it, `hasRole()` checks will silently fail even though the user clearly has the role. `hasAuthority("admin:write")` checks the permission strings directly, with no prefix magic. Production code almost always uses `hasAuthority` for fine-grained checks (does this user have this specific permission) and reserves `hasRole` for coarse checks at the controller/method level.

### 3. `UserEntity` — pure persistence, no Spring Security

This is the key discipline: your entity should look like it was written by someone who's never heard of Spring Security. It persists data; it doesn't implement framework interfaces.

```java
@Entity
@Table(name = "app_user")
public class UserEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true)
    private String username;

    @Column(nullable = false)
    private String password;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Role role;

    private boolean enabled = true;
    private boolean accountNonLocked = true;
    private boolean accountNonExpired = true;
    private boolean credentialsNonExpired = true;

    protected UserEntity() {}

    public UserEntity(String username, String password, Role role) {
        this.username = username;
        this.password = password;
        this.role = role;
    }

    // getters and setters only where you actually need them —
    // e.g. no setter for id, keep the boolean flags settable
    // since an admin action (ban, lock) will flip them
}
```

`@Enumerated(EnumType.STRING)` is non-negotiable here — it stores `"ADMIN"` in the database instead of an ordinal number, so reordering your enum constants later doesn't silently corrupt every row. The four booleans exist as plain entity state because they're business facts about the account (is it locked, expired, disabled) — they just happen to also be exactly what `UserDetails` asks for later.

If your app needs a user to hold **more than one** role at once, swap the single `Role role` field for:

```java
@ElementCollection(fetch = FetchType.EAGER)
@CollectionTable(name = "user_roles", joinColumns = @JoinColumn(name = "user_id"))
@Enumerated(EnumType.STRING)
@Column(name = "role")
private Set<Role> roles = new HashSet<>();
```

Everything below still works — you'd just stream over `roles` instead of a single `role` when building authorities.

### 4. `UserPrincipal` — the adapter, not the entity itself

This is the piece most tutorials skip, and it's the one that keeps your entity clean. Instead of `UserEntity implements UserDetails`, you write a small wrapper that Spring Security talks to, and that wrapper delegates every call back to the entity:

```java
public class UserPrincipal implements UserDetails {

    private final UserEntity user;

    public UserPrincipal(UserEntity user) {
        this.user = user;
    }

    public UserEntity getUser() {
        return user;
    }

    @Override
    public Collection<? extends GrantedAuthority> getAuthorities() {
        return user.getRole().getAuthorities();
    }

    @Override
    public String getPassword() {
        return user.getPassword();
    }

    @Override
    public String getUsername() {
        return user.getUsername();
    }

    @Override
    public boolean isAccountNonExpired() {
        return user.isAccountNonExpired();
    }

    @Override
    public boolean isAccountNonLocked() {
        return user.isAccountNonLocked();
    }

    @Override
    public boolean isCredentialsNonExpired() {
        return user.isCredentialsNonExpired();
    }

    @Override
    public boolean isEnabled() {
        return user.isEnabled();
    }
}
```

`getUser()` is the one method that isn't part of the `UserDetails` contract — it's your own escape hatch. Anywhere in your controllers or services where you've pulled the current principal out of `SecurityContext` and need the actual database id (to save an order against that user, say), you cast to `UserPrincipal` and call `getUser().getId()`. Without this, you'd be stuck re-querying the database by username just to get an id you already had.

### 5. Wiring it into `UserDetailsService`

```java
@Service
@RequiredArgsConstructor
public class CustomUserDetailsService implements UserDetailsService {

    private final UserRepository userRepository;

    @Override
    public UserDetails loadUserByUsername(String username) throws UsernameNotFoundException {
        UserEntity user = userRepository.findByUsername(username)
                .orElseThrow(() -> new UsernameNotFoundException("User not found: " + username));

        return new UserPrincipal(user);
    }
}
```

This is the only place in the whole design where `UserEntity` and `UserDetails` meet — everywhere else they stay strangers. If tomorrow you rip out Spring Security entirely, `UserEntity`, `Role`, and `Permission` don't need to change at all; only this service and `UserPrincipal` would go.

### Why this shape holds up in production

Put together, the dependency direction is one-way: `UserPrincipal` depends on `UserEntity`, which depends on `Role`, which depends on `Permission`. Nothing points backward. That means you can unit-test `Role.getAuthorities()` with a plain `assertEquals` and no Spring context at all, you can add a brand-new permission without touching the entity or the database schema, and you can promote a user from `USER` to `ADMIN` with a single `UPDATE app_user SET role = 'ADMIN'` — every permission check across the app updates automatically because they all read from the enum, not from a stored list of strings per user.




[[Spring Security]]