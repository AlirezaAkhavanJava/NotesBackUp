
**`user/Permission.java`**

```java
package com.example.security.user;

/**
 * The atomic unit of access control. A Role is just a named bundle of these.
 * Endpoints check for a Permission, never for a Role name directly — that's
 * what lets you add or change roles later without touching controllers.
 */
public enum Permission {
    CONTENT_READ,
    CONTENT_WRITE,
    CONTENT_DELETE,
    BILLING_READ,
    BILLING_WRITE,
    USER_MANAGE,
    ADMIN_SYSTEM
}
```

**`user/Role.java`**

```java
package com.example.security.user;

import java.util.Set;

import static com.example.security.user.Permission.*;

/**
 * Each constant owns a fixed Set<Permission>. Spring Security authorities
 * are just strings, so getAuthorities() on User expands a Role into two
 * kinds of strings: "ROLE_<name>" (for hasRole checks, coarse) and the
 * permission names themselves (for hasAuthority checks, fine-grained). Most
 * production rules end up on the permission form — it's the one that
 * survives adding a new role later.
 */
public enum Role {

    USER(Set.of(
            CONTENT_READ
    )),

    CONTENT_EDITOR(Set.of(
            CONTENT_READ,
            CONTENT_WRITE
    )),

    BILLING_ADMIN(Set.of(
            CONTENT_READ,
            BILLING_READ,
            BILLING_WRITE
    )),

    SUPER_ADMIN(Set.of(
            CONTENT_READ,
            CONTENT_WRITE,
            CONTENT_DELETE,
            BILLING_READ,
            BILLING_WRITE,
            USER_MANAGE,
            ADMIN_SYSTEM
    ));

    private final Set<Permission> permissions;

    Role(Set<Permission> permissions) {
        this.permissions = permissions;
    }

    public Set<Permission> getPermissions() {
        return permissions;
    }
}
```

**`user/User.java`**

```java
package com.example.security.user;

import jakarta.persistence.*;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.userdetails.UserDetails;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.stream.Stream;

/**
 * The principal. Implementing UserDetails directly (instead of wrapping a
 * separate "AppUser" inside an adapter) keeps one source of truth — at the
 * cost of mixing persistence concerns with security concerns on one class.
 * That trade-off is standard and fine for most apps; split them only if
 * this entity starts doing two unrelated jobs badly.
 *
 * accountLocked / credentialsExpired / enabled are real mutable columns —
 * not hardcoded true — because production auth needs to be able to lock an
 * account after failed attempts, force a password reset, or disable a user
 * without deleting their row.
 */
@Entity
@Table(name = "app_user", indexes = @Index(name = "idx_user_email", columnList = "email", unique = true))
public class User implements UserDetails {

    @Id
    @GeneratedValue
    private UUID id;

    @Column(nullable = false, unique = true, length = 254)
    private String email;

    @Column(nullable = false)
    private String passwordHash;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Role role;

    @Column(nullable = false)
    private boolean enabled = true;

    @Column(nullable = false)
    private boolean accountLocked = false;

    @Column(nullable = false)
    private boolean credentialsExpired = false;

    @Column(nullable = false, updatable = false)
    private Instant createdAt = Instant.now();

    protected User() {
        // required by Hibernate
    }

    public User(String email, String passwordHash, Role role) {
        this.email = email;
        this.passwordHash = passwordHash;
        this.role = role;
    }

    @Override
    public List<GrantedAuthority> getAuthorities() {
        return Stream.concat(
                        Stream.of(new SimpleGrantedAuthority("ROLE_" + role.name())),
                        role.getPermissions().stream()
                                .map(p -> new SimpleGrantedAuthority(p.name()))
                )
                .toList();
    }

    @Override
    public String getPassword() {
        return passwordHash;
    }

    @Override
    public String getUsername() {
        return email;
    }

    @Override
    public boolean isAccountNonExpired() {
        return true;
    }

    @Override
    public boolean isAccountNonLocked() {
        return !accountLocked;
    }

    @Override
    public boolean isCredentialsNonExpired() {
        return !credentialsExpired;
    }

    @Override
    public boolean isEnabled() {
        return enabled;
    }

    public UUID getId() {
        return id;
    }

    public Role getRole() {
        return role;
    }

    public void setPasswordHash(String passwordHash) {
        this.passwordHash = passwordHash;
    }

    public void setAccountLocked(boolean accountLocked) {
        this.accountLocked = accountLocked;
    }

    public void setEnabled(boolean enabled) {
        this.enabled = enabled;
    }
}
```

**`user/UserRepository.java`**

```java
package com.example.security.user;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;
import java.util.UUID;

public interface UserRepository extends JpaRepository<User, UUID> {
    Optional<User> findByEmail(String email);
    boolean existsByEmail(String email);
}
```

**`user/CustomUserDetailsService.java`**

```java
package com.example.security.user;

import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Service;

/**
 * This is the one method DaoAuthenticationProvider calls during a login
 * attempt. It must throw UsernameNotFoundException — never return null —
 * or Spring Security's "user doesn't exist" and "wrong password" paths stop
 * being indistinguishable to an attacker, which is the whole point of
 * returning the same generic error for both.
 */
@Service
public class CustomUserDetailsService implements UserDetailsService {

    private final UserRepository userRepository;

    public CustomUserDetailsService(UserRepository userRepository) {
        this.userRepository = userRepository;
    }

    @Override
    public UserDetails loadUserByUsername(String email) throws UsernameNotFoundException {
        return userRepository.findByEmail(email)
                .orElseThrow(() -> new UsernameNotFoundException("No user with email " + email));
    }
}
```

**`security/jwt/JwtService.java`**

```java
package com.example.security.security.jwt;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.util.Date;
import java.util.List;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Only this class ever touches the signing key or builds/parses a token.
 * Everything else in the app (the filter, the controller) just calls these
 * methods — that's what makes it possible to swap HS256 for RS256 later
 * without touching any caller.
 *
 * Two token types, two lifetimes: the access token is short-lived (minutes)
 * and goes on every request; the refresh token is long-lived (days) and is
 * only ever exchanged for a new access token — it's never accepted by
 * ordinary API endpoints. That split is what limits the damage of a stolen
 * access token to a short window.
 */
@Service
public class JwtService {

    private final SecretKey signingKey;
    private final long accessTokenExpirationMs;
    private final long refreshTokenExpirationMs;

    public JwtService(
            @Value("${security.jwt.secret}") String base64Secret,
            @Value("${security.jwt.access-token-expiration-ms}") long accessTokenExpirationMs,
            @Value("${security.jwt.refresh-token-expiration-ms}") long refreshTokenExpirationMs
    ) {
        this.signingKey = Keys.hmacShaKeyFor(java.util.Base64.getDecoder().decode(base64Secret));
        this.accessTokenExpirationMs = accessTokenExpirationMs;
        this.refreshTokenExpirationMs = refreshTokenExpirationMs;
    }

    public String generateAccessToken(UserDetails user) {
        List<String> authorities = user.getAuthorities().stream()
                .map(Object::toString)
                .collect(Collectors.toList());

        return Jwts.builder()
                .subject(user.getUsername())
                .claim("authorities", authorities)
                .claim("type", "access")
                .issuedAt(new Date())
                .expiration(new Date(System.currentTimeMillis() + accessTokenExpirationMs))
                .signWith(signingKey)
                .compact();
    }

    /** Refresh tokens carry no authorities — they only prove "this subject may ask for a new access token". */
    public String generateRefreshToken(UserDetails user) {
        return Jwts.builder()
                .subject(user.getUsername())
                .claim("type", "refresh")
                .issuedAt(new Date())
                .expiration(new Date(System.currentTimeMillis() + refreshTokenExpirationMs))
                .signWith(signingKey)
                .compact();
    }

    public String extractUsername(String token) {
        return extractClaim(token, Claims::getSubject);
    }

    public String extractTokenType(String token) {
        return extractClaim(token, claims -> claims.get("type", String.class));
    }

    public boolean isTokenValid(String token, UserDetails user) {
        String username = extractUsername(token);
        return username.equals(user.getUsername()) && !isExpired(token);
    }

    private boolean isExpired(String token) {
        return extractClaim(token, Claims::getExpiration).before(new Date());
    }

    private <T> T extractClaim(String token, Function<Claims, T> resolver) {
        Claims claims = Jwts.parser()
                .verifyWith(signingKey)
                .build()
                .parseSignedClaims(token)
                .getPayload();
        return resolver.apply(claims);
    }
}
```

**`security/jwt/JwtAuthenticationFilter.java`**

```java
package com.example.security.security.jwt;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.lang.NonNull;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.web.authentication.WebAuthenticationDetailsSource;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * Runs once per request, before Spring Security's own
 * UsernamePasswordAuthenticationFilter. Its only job: if a valid access
 * token is present, populate the SecurityContext so everything downstream
 * sees an authenticated user. If there's no token, or it's bad, this filter
 * does nothing and lets the request continue unauthenticated — it's
 * SecurityConfig's authorizeHttpRequests rules that decide whether an
 * unauthenticated request is allowed to reach that endpoint, not this filter.
 */
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    private final JwtService jwtService;
    private final UserDetailsService userDetailsService;

    public JwtAuthenticationFilter(JwtService jwtService, UserDetailsService userDetailsService) {
        this.jwtService = jwtService;
        this.userDetailsService = userDetailsService;
    }

    @Override
    protected void doFilterInternal(
            @NonNull HttpServletRequest request,
            @NonNull HttpServletResponse response,
            @NonNull FilterChain filterChain
    ) throws ServletException, IOException {

        String header = request.getHeader("Authorization");
        if (header == null || !header.startsWith("Bearer ")) {
            filterChain.doFilter(request, response);
            return;
        }

        String token = header.substring(7);

        try {
            String username = jwtService.extractUsername(token);
            boolean notAlreadyAuthenticated = SecurityContextHolder.getContext().getAuthentication() == null;

            if (username != null && notAlreadyAuthenticated) {
                UserDetails user = userDetailsService.loadUserByUsername(username);

                // Reject refresh tokens here — only an access token may authenticate a normal request.
                if (!"access".equals(jwtService.extractTokenType(token)) || !jwtService.isTokenValid(token, user)) {
                    filterChain.doFilter(request, response);
                    return;
                }

                var authToken = new UsernamePasswordAuthenticationToken(user, null, user.getAuthorities());
                authToken.setDetails(new WebAuthenticationDetailsSource().buildDetails(request));
                SecurityContextHolder.getContext().setAuthentication(authToken);
            }
        } catch (Exception malformedOrExpired) {
            // Swallow and continue unauthenticated — never leak why the token failed via this filter.
            SecurityContextHolder.clearContext();
        }

        filterChain.doFilter(request, response);
    }
}
```

**`security/jwt/RefreshToken.java`**

```java
package com.example.security.security.jwt;

import jakarta.persistence.*;

import java.time.Instant;
import java.util.UUID;

/**
 * A pure JWT refresh token can't be revoked — if it's leaked, it's valid
 * until it expires, full stop. Storing a server-side record alongside it
 * (keyed by a random opaque id, not the JWT itself) gives you a revoke
 * button: logout, "log out other devices", or a detected breach can all
 * just delete or flag rows here, and the filter/refresh endpoint checks
 * this table before trusting the token's own signature and expiry.
 */
@Entity
@Table(name = "refresh_token")
public class RefreshToken {

    @Id
    @GeneratedValue
    private UUID id;

    @Column(nullable = false, unique = true)
    private String tokenHash; // store a hash, never the raw token

    @Column(nullable = false)
    private UUID userId;

    @Column(nullable = false)
    private Instant expiresAt;

    @Column(nullable = false)
    private boolean revoked = false;

    protected RefreshToken() {
    }

    public RefreshToken(String tokenHash, UUID userId, Instant expiresAt) {
        this.tokenHash = tokenHash;
        this.userId = userId;
        this.expiresAt = expiresAt;
    }

    public UUID getId() {
        return id;
    }

    public String getTokenHash() {
        return tokenHash;
    }

    public UUID getUserId() {
        return userId;
    }

    public Instant getExpiresAt() {
        return expiresAt;
    }

    public boolean isRevoked() {
        return revoked;
    }

    public void revoke() {
        this.revoked = true;
    }
}
```

**`security/jwt/RefreshTokenRepository.java`**

```java
package com.example.security.security.jwt;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;
import java.util.UUID;

public interface RefreshTokenRepository extends JpaRepository<RefreshToken, UUID> {
    Optional<RefreshToken> findByTokenHash(String tokenHash);
}
```

**`security/jwt/RefreshTokenService.java`**

```java
package com.example.security.security.jwt;

import org.springframework.stereotype.Service;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;

/**
 * Hashes the raw JWT with SHA-256 before storing it, the same reason you
 * hash a password: if the refresh_token table ever leaks, the rows alone
 * shouldn't be usable as working tokens. Lookup just re-hashes the incoming
 * token and compares.
 */
@Service
public class RefreshTokenService {

    private final RefreshTokenRepository refreshTokenRepository;

    public RefreshTokenService(RefreshTokenRepository refreshTokenRepository) {
        this.refreshTokenRepository = refreshTokenRepository;
    }

    public void store(String rawRefreshToken, UUID userId, Instant expiresAt) {
        refreshTokenRepository.save(new RefreshToken(hash(rawRefreshToken), userId, expiresAt));
    }

    public boolean isActive(String rawRefreshToken) {
        return refreshTokenRepository.findByTokenHash(hash(rawRefreshToken))
                .map(t -> !t.isRevoked() && t.getExpiresAt().isAfter(Instant.now()))
                .orElse(false);
    }

    public void revoke(String rawRefreshToken) {
        refreshTokenRepository.findByTokenHash(hash(rawRefreshToken))
                .ifPresent(RefreshToken::revoke);
    }

    private String hash(String raw) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return Base64.getEncoder().encodeToString(digest.digest(raw.getBytes()));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e); // SHA-256 is always available on the JVM
        }
    }
}
```

**`config/SecurityConfig.java`**

```java
package com.example.security.config;

import com.example.security.security.jwt.JwtAuthenticationFilter;
import com.example.security.security.jwt.JwtService;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.config.annotation.authentication.configuration.AuthenticationConfiguration;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AuthorizeHttpRequestsConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.crypto.argon2.Argon2PasswordEncoder;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.DelegatingPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.CorsConfigurationSource;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;

import java.util.List;

import static com.example.security.user.Permission.*;

/**
 * This is the one place that assembles everything else: the filter chain
 * order, the authorization rules, CORS, session policy and the password
 * encoder all live here. Every other security class (JwtService, the
 * filter, the UserDetailsService) is deliberately dumb and only does one
 * job — this class is where their relationships are decided.
 */
@Configuration
@EnableWebSecurity
public class SecurityConfig {

    @Value("${security.cors.allowed-origins}")
    private List<String> allowedOrigins;

    @Bean
    public SecurityFilterChain securityFilterChain(
            HttpSecurity http,
            JwtAuthenticationFilter jwtAuthenticationFilter
    ) throws Exception {
        http
                // Stateless JWT means no session to forge a CSRF attack against — safe to disable.
                .csrf(csrf -> csrf.disable())
                .cors(cors -> cors.configurationSource(corsConfigurationSource()))
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(this::configureAuthorization)
                // Insert before Spring's own filter so the SecurityContext is already
                // populated by the time anything else looks at it.
                .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter.class)
                .exceptionHandling(ex -> ex
                        // 401 for "no/invalid credentials", 403 for "valid credentials, wrong permission" —
                        // conflating the two tells an attacker whether the resource exists at all.
                        .authenticationEntryPoint((req, res, e) -> res.sendError(401, "Unauthorized"))
                        .accessDeniedHandler((req, res, e) -> res.sendError(403, "Forbidden"))
                );

        return http.build();
    }

    private void configureAuthorization(
            AuthorizeHttpRequestsConfigurer<HttpSecurity>.AuthorizationManagerRequestMatcherRegistry registry
    ) {
        registry
                .requestMatchers("/api/auth/**").permitAll()
                .requestMatchers("/actuator/health").permitAll()
                .requestMatchers("/api/admin/**").hasAuthority(ADMIN_SYSTEM.name())
                .requestMatchers("/api/billing/**").hasAnyAuthority(BILLING_READ.name(), BILLING_WRITE.name())
                .requestMatchers("/api/content/write/**").hasAuthority(CONTENT_WRITE.name())
                .anyRequest().authenticated();
    }

    /**
     * DelegatingPasswordEncoder prefixes the stored hash with "{argon2}" or
     * "{bcrypt}" so the app can upgrade its default algorithm later without
     * invalidating every existing password — old hashes keep verifying
     * against whichever encoder matches their prefix. New passwords always
     * go through today's default below.
     */
    @Bean
    public PasswordEncoder passwordEncoder() {
        String defaultEncoderId = "argon2";
        var encoders = java.util.Map.<String, PasswordEncoder>of(
                "argon2", Argon2PasswordEncoder.defaultsForSpringSecurity_v5_8(),
                "bcrypt", new BCryptPasswordEncoder(12)
        );
        return new DelegatingPasswordEncoder(defaultEncoderId, encoders);
    }

    /**
     * AuthenticationConfiguration already builds a ProviderManager wired to
     * a DaoAuthenticationProvider, using whatever UserDetailsService and
     * PasswordEncoder beans exist in the context — that's why those two
     * beans above are enough; nothing needs to be wired by hand here.
     */
    @Bean
    public AuthenticationManager authenticationManager(AuthenticationConfiguration config) throws Exception {
        return config.getAuthenticationManager();
    }

    @Bean
    public JwtAuthenticationFilter jwtAuthenticationFilter(
            JwtService jwtService,
            UserDetailsService userDetailsService
    ) {
        return new JwtAuthenticationFilter(jwtService, userDetailsService);
    }

    /**
     * Never use "*" with allowCredentials(true) — browsers reject it, and
     * if they didn't, it would mean any site on the internet could make
     * authenticated requests on a logged-in user's behalf. List real origins.
     */
    @Bean
    public CorsConfigurationSource corsConfigurationSource() {
        CorsConfiguration config = new CorsConfiguration();
        config.setAllowedOrigins(allowedOrigins);
        config.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        config.setAllowedHeaders(List.of("Authorization", "Content-Type"));
        config.setAllowCredentials(true);
        config.setMaxAge(3600L);

        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", config);
        return source;
    }
}
```

**`auth/dto/RegisterRequest.java`**

```java
package com.example.security.auth.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record RegisterRequest(

        @NotBlank(message = "Email is required")
        @Email(message = "Email must be a valid address")
        @Size(max = 254, message = "Email must be at most 254 characters")
        String email,

        @NotBlank(message = "Password is required")
        @Size(min = 12, max = 128, message = "Password must be between 12 and 128 characters")
        @Pattern(
                regexp = "^(?=.*[a-z])(?=.*[A-Z])(?=.*\\d)(?=.*[^a-zA-Z\\d]).+$",
                message = "Password must include an uppercase letter, a lowercase letter, a digit, and a symbol"
        )
        String password
) {
}
```

**`auth/dto/LoginRequest.java`**

```java
package com.example.security.auth.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;

public record LoginRequest(

        @NotBlank(message = "Email is required")
        @Email(message = "Email must be a valid address")
        String email,

        @NotBlank(message = "Password is required")
        String password
) {
}
```

**`auth/dto/TokenResponse.java`**

```java
package com.example.security.auth.dto;

/** Never include the refresh token here if this response could end up in a browser
 *  localStorage accessible to XSS — prefer an HttpOnly cookie for it in a real frontend. */
public record TokenResponse(String accessToken, String refreshToken, long expiresInSeconds) {
}
```

**`auth/dto/RefreshRequest.java`**

```java
package com.example.security.auth.dto;

import jakarta.validation.constraints.NotBlank;

public record RefreshRequest(@NotBlank String refreshToken) {
}
```

**`auth/AuthController.java`**

```java
package com.example.security.auth;

import com.example.security.auth.dto.*;
import com.example.security.security.jwt.JwtService;
import com.example.security.security.jwt.RefreshTokenService;
import com.example.security.user.Role;
import com.example.security.user.User;
import com.example.security.user.UserRepository;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

/**
 * Deliberately thin — it validates the request shape (via @Valid on the
 * DTOs), delegates the actual auth decision to AuthenticationManager, and
 * turns the result into tokens. No password comparison, no token building
 * happens in this class.
 */
@RestController
@RequestMapping("/api/auth")
public class AuthController {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final AuthenticationManager authenticationManager;
    private final JwtService jwtService;
    private final RefreshTokenService refreshTokenService;

    public AuthController(
            UserRepository userRepository,
            PasswordEncoder passwordEncoder,
            AuthenticationManager authenticationManager,
            JwtService jwtService,
            RefreshTokenService refreshTokenService
    ) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.authenticationManager = authenticationManager;
        this.jwtService = jwtService;
        this.refreshTokenService = refreshTokenService;
    }

    @PostMapping("/register")
    public ResponseEntity<Void> register(@Valid @RequestBody RegisterRequest request) {
        if (userRepository.existsByEmail(request.email())) {
            // 409, not a specific "email taken" message — don't help an attacker enumerate accounts.
            return ResponseEntity.status(HttpStatus.CONFLICT).build();
        }

        User user = new User(request.email(), passwordEncoder.encode(request.password()), Role.USER);
        userRepository.save(user);
        return ResponseEntity.status(HttpStatus.CREATED).build();
    }

    @PostMapping("/login")
    public ResponseEntity<TokenResponse> login(@Valid @RequestBody LoginRequest request) {
        try {
            // This one call does the password check (via PasswordEncoder) and the
            // enabled/locked/expired checks (via UserDetails) — nothing above
            // this controller needs to re-implement any of that.
            authenticationManager.authenticate(
                    new UsernamePasswordAuthenticationToken(request.email(), request.password())
            );
        } catch (BadCredentialsException e) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).build();
        }

        User user = userRepository.findByEmail(request.email()).orElseThrow();
        return ResponseEntity.ok(issueTokens(user));
    }

    @PostMapping("/refresh")
    public ResponseEntity<TokenResponse> refresh(@Valid @RequestBody RefreshRequest request) {
        String refreshToken = request.refreshToken();

        if (!"refresh".equals(jwtService.extractTokenType(refreshToken))
                || !refreshTokenService.isActive(refreshToken)) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).build();
        }

        String email = jwtService.extractUsername(refreshToken);
        User user = userRepository.findByEmail(email).orElseThrow();

        // Rotate: the old refresh token is burned the moment it's used once.
        // A reused "old" token after this point is a strong signal of theft.
        refreshTokenService.revoke(refreshToken);
        return ResponseEntity.ok(issueTokens(user));
    }

    @PostMapping("/logout")
    public ResponseEntity<Void> logout(@Valid @RequestBody RefreshRequest request) {
        refreshTokenService.revoke(request.refreshToken());
        return ResponseEntity.noContent().build();
    }

    private TokenResponse issueTokens(User user) {
        String accessToken = jwtService.generateAccessToken(user);
        String refreshToken = jwtService.generateRefreshToken(user);
        refreshTokenService.store(refreshToken, user.getId(), Instant.now().plus(7, ChronoUnit.DAYS));
        return new TokenResponse(accessToken, refreshToken, 900);
    }
}
```

**`exception/ApiExceptionHandler.java`**

```java
package com.example.security.exception;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.util.HashMap;
import java.util.Map;

@RestControllerAdvice
public class ApiExceptionHandler {

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ProblemDetail handleValidation(MethodArgumentNotValidException ex) {
        ProblemDetail problem = ProblemDetail.forStatus(HttpStatus.BAD_REQUEST);
        problem.setTitle("Validation failed");

        Map<String, String> fieldErrors = new HashMap<>();
        ex.getBindingResult().getFieldErrors()
                .forEach(error -> fieldErrors.put(error.getField(), error.getDefaultMessage()));
        problem.setProperty("errors", fieldErrors);

        return problem;
    }

    @ExceptionHandler(BadCredentialsException.class)
    public ProblemDetail handleBadCredentials(BadCredentialsException ex) {
        ProblemDetail problem = ProblemDetail.forStatus(HttpStatus.UNAUTHORIZED);
        problem.setTitle("Invalid credentials");
        // Deliberately no detail beyond the title — don't reveal whether it was the email or password.
        return problem;
    }

    @ExceptionHandler(AccessDeniedException.class)
    public ProblemDetail handleAccessDenied(AccessDeniedException ex) {
        ProblemDetail problem = ProblemDetail.forStatus(HttpStatus.FORBIDDEN);
        problem.setTitle("Access denied");
        return problem;
    }

    @ExceptionHandler(Exception.class)
    public ProblemDetail handleUnexpected(Exception ex) {
        ProblemDetail problem = ProblemDetail.forStatus(HttpStatus.INTERNAL_SERVER_ERROR);
        problem.setTitle("Unexpected error");
        // Log ex with full detail server-side; never put ex.getMessage() in the response body.
        return problem;
    }
}
```

**`application.properties`**

```properties
# --- JWT ---
# Generate with: openssl rand -base64 64
security.jwt.secret=${JWT_SECRET}
security.jwt.access-token-expiration-ms=900000
# 15 minutes. Keep access tokens short — they can't be revoked, only outlived.
security.jwt.refresh-token-expiration-ms=604800000
# 7 days. These ARE revocable, via RefreshTokenService + refresh_token table.

# --- CORS ---
security.cors.allowed-origins=https://app.example.com,https://admin.example.com
```

**Maven dependencies** (beyond `spring-boot-starter-security`, `spring-boot-starter-data-jpa`, `spring-boot-starter-validation`):

```xml
<dependency>
    <groupId>io.jsonwebtoken</groupId>
    <artifactId>jjwt-api</artifactId>
    <version>0.12.6</version>
</dependency>
<dependency>
    <groupId>io.jsonwebtoken</groupId>
    <artifactId>jjwt-impl</artifactId>
    <version>0.12.6</version>
    <scope>runtime</scope>
</dependency>
<dependency>
    <groupId>io.jsonwebtoken</groupId>
    <artifactId>jjwt-jackson</artifactId>
    <version>0.12.6</version>
    <scope>runtime</scope>
</dependency>
```



[[Spring Security]]