

Scalability is a system's ability to handle a growing amount of work by adding resources, without a redesign. A scalable system at 100 users and the same system at 1,000,000 users should be _the same architecture_, just with more capacity thrown at it — not a system you have to rebuild every time traffic grows. This is distinct from reliability, which you just went through: reliability is about staying correct when things fail, scalability is about staying fast and functional as load grows. They overlap in practice (redundant instances help with both) but they're solving different problems — a system can be perfectly reliable at low traffic and completely fall over the moment it scales, if it was never designed to scale.

### Vertical vs. horizontal scaling

There are two fundamentally different ways to add capacity:

- **Vertical scaling (scale up)** — give the existing machine more CPU, RAM, or faster disks. Simple, requires no code changes, but has a hard ceiling (you can only buy so big a machine), creates a single point of failure, and usually requires downtime to resize.
- **Horizontal scaling (scale out)** — add more machines running the same code, and distribute load across them. No hard ceiling in principle, and it naturally gives you redundancy too (if one instance dies, the others keep serving). The cost is complexity: now you need a way to distribute requests across instances, and your application has to behave correctly when there's more than one copy of it running.

Horizontal scaling is the default assumption in modern system design, because vertical scaling alone doesn't get you very far once traffic is real.

### The precondition for horizontal scaling: statelessness

If a client's session data (cart contents, login state, upload-in-progress) is stored in the memory of one specific instance, that client _must_ always hit that same instance, which defeats the point of having many instances — and if that instance dies, the data is just gone. This is why horizontally scalable services are designed to be **stateless**: each instance holds no client-specific data between requests. Anything that needs to persist moves out of the application process and into something shared:

```java
// Stateful — breaks under horizontal scaling.
// This map only exists on ONE instance's JVM.
@Component
public class CartService {
    private final Map<String, Cart> sessionCarts = new ConcurrentHashMap<>();

    public void addItem(String sessionId, Item item) {
        sessionCarts.computeIfAbsent(sessionId, k -> new Cart()).add(item);
    }
}
```

```java
// Stateless — any instance can serve any request, because
// the cart lives in Redis, not in this process's memory.
@Component
public class CartService {
    private final RedisTemplate<String, Cart> redisTemplate;

    public void addItem(String sessionId, Item item) {
        Cart cart = redisTemplate.opsForValue().get(sessionId);
        if (cart == null) cart = new Cart();
        cart.add(item);
        redisTemplate.opsForValue().set(sessionId, cart);
    }
}
```

Once instances are stateless, you can freely add or remove them, and a load balancer can send any request to any instance.

### Distributing load: load balancing

A load balancer sits in front of your instances and decides which one handles each incoming request. Common strategies:

- **Round robin** — requests go to instances in rotation. Simple, works well when all requests cost roughly the same.
- **Least connections** — send the request to whichever instance currently has the fewest active connections. Better when request cost varies a lot.
- **Consistent hashing** — requests from the same client (or for the same resource key) always land on the same instance, useful when you have per-instance caching you want to keep warm.

The load balancer also doubles as your failure-detection point: combined with the health checks from the reliability lesson, it's how dead instances get pulled out of rotation automatically.

### The real bottleneck: the database

Scaling stateless application servers horizontally is relatively easy — the hard part is almost always the database, because a database is where state has to live somewhere. Three main techniques, usually combined:

**Read replicas.** Most applications are read-heavy. Replicate the database to one or more read-only replicas, and send all `SELECT` queries there while writes still go to the primary. This multiplies your read capacity without touching write capacity. The trade-off is replication lag: a replica might be milliseconds to seconds behind the primary, so a client that writes and immediately reads can see stale data unless you specifically route that read back to the primary.

**Caching.** Put a fast in-memory store (Redis, since that's what you're already using) in front of the database for data that's read far more often than it changes. This is usually the single highest-leverage scalability technique, because it removes load from the database entirely rather than just redistributing it.

```java
@Cacheable(value = "products", key = "#id")
public Product getProduct(Long id) {
    return productRepository.findById(id)
            .orElseThrow(() -> new ProductNotFoundException(id));
}

@CacheEvict(value = "products", key = "#product.id")
public void updateProduct(Product product) {
    productRepository.save(product);
}
```

`@Cacheable` checks the cache first and only calls the method (hitting the DB) on a miss, storing the result afterward. `@CacheEvict` removes the stale entry when the underlying data changes, so the next read is forced back to the database. Spring Boot wires this to Redis automatically once you add `spring-boot-starter-data-redis` and a `CacheManager` bean.

**Sharding (horizontal partitioning).** When even replicas and caching aren't enough — usually because a single primary can't handle the _write_ volume, or the dataset no longer fits on one machine — you split the data itself across multiple databases, each holding a subset (a "shard"). A common approach is to shard by a key, e.g. `user_id % number_of_shards`, so a given user's data always lives on the same shard. Sharding is powerful but expensive in complexity: cross-shard joins and transactions become hard or impossible, and resharding (changing the number of shards later) is a genuinely difficult migration. It's usually the last technique reached for, not the first.

### Decoupling work: asynchronous processing

Not every piece of work needs to happen inside the request-response cycle. If a user uploads a video, the upload can succeed immediately while transcoding happens afterward in the background. The standard pattern is a **message queue** (e.g. RabbitMQ, Kafka, AWS SQS): the request handler publishes a message and returns right away; a separate pool of worker processes consumes messages and does the slow work, independently scaled from the web tier.

```java
@PostMapping("/videos")
public ResponseEntity<VideoUploadResponse> upload(@RequestBody VideoUploadRequest request) {
    Video video = videoService.saveMetadata(request);
    rabbitTemplate.convertAndSend("video.transcode.queue", new TranscodeJob(video.getId()));
    return ResponseEntity.accepted().body(new VideoUploadResponse(video.getId(), "PROCESSING"));
}
```

This matters for scalability because it decouples two workloads with very different resource profiles (lightweight API requests vs. CPU-heavy transcoding) so each can be scaled independently, and it smooths out traffic spikes — the queue absorbs a burst of uploads instead of the transcoding servers getting instantly overwhelmed.

### Offloading static content: CDNs

A Content Delivery Network caches static assets (images, JS, CSS, video) on servers geographically close to each user, so those requests never reach your origin servers at all. This is often the cheapest scalability win available, because it removes a large share of total traffic from your infrastructure before it even arrives.

### Putting it together

A typical scaling path for a growing app looks like: start with vertical scaling and a single database (simplest, fine for low traffic) → make the app stateless and add horizontal scaling with a load balancer → add a cache in front of the database → add read replicas for read-heavy load → add a CDN for static assets → reach for sharding only once write volume or data size genuinely forces it. Each step adds real operational complexity, so the right amount of scalability is "enough for where the system actually is," not "as much as theoretically possible."


[[System Design]]

