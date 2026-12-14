

Fault tolerance is the specific property of a system that lets it keep delivering correct service even while one or more of its components are actually broken. It's worth being precise about this, because "fault tolerance" gets used loosely to mean "reliability" in general — but it's really one particular strategy within reliability: instead of trying to prevent every fault (impossible) or just detecting and alerting on them (not enough on its own), a fault-tolerant system is built so that a fault, when it happens, doesn't turn into a failure the outside world can see. You already have the practical toolkit for this from the reliability lesson — redundancy, circuit breakers, retries, bulkheads. This lesson goes one level deeper: the formal model of how a fault actually becomes a failure, and the redundancy _strategies_ (not just "have more than one copy") that engineers use to stop that chain partway through.

### The fault → error → failure chain

This is the standard way the field thinks about what's actually happening when something "breaks":

- A **fault** is the root cause — a bug in the code, a bit flip in RAM caused by cosmic radiation, a disk sector going bad, a network cable degrading.
- A fault becomes an **error** when it actually corrupts some piece of the system's internal state — a wrong value in memory, a corrupted message in transit.
- An error becomes a **failure** only when that bad internal state actually causes the system's externally visible behavior to deviate from what it's supposed to do — the user gets a wrong answer, or no answer at all.

The entire point of fault tolerance is to break this chain _before_ it reaches "failure." A fault that never corrupts state produces no error. An error that gets detected and corrected before it affects output produces no failure. This is why, for example, a single bit-flip in ECC (error-correcting) RAM doesn't crash your server: the fault happened, but the hardware corrects the error before it can propagate into an observable failure.

### Classifying faults by how they behave over time

- **Transient faults** — happen once and go away on their own (a brief network blip, a cosmic-ray bit flip). These are exactly what retries are good at handling, since the same operation tried again often just succeeds.
- **Intermittent faults** — occur periodically, often due to a marginal/unstable condition (a loose cable, a race condition under specific timing). These are notoriously the hardest to debug because they're hard to reproduce on demand.
- **Permanent faults** — don't go away until something is physically fixed or replaced (a dead disk, a crashed process that won't restart on its own). No amount of retrying helps here; you need redundancy or repair.

### Classifying faults by how they fail (failure models)

This matters because the redundancy strategy you need depends heavily on _how_ a component is allowed to misbehave:

- **Crash failure** — the component just stops. Easiest to handle: detect it's gone (health checks), route around it.
- **Omission failure** — the component sometimes fails to respond (drops a message, misses a request) but otherwise behaves correctly when it does respond.
- **Timing failure** — the component responds correctly, but too slowly (misses a deadline). This is why timeouts have to be a deliberate design decision rather than an afterthought — a response that's merely late can be just as damaging as one that's wrong.
- **Byzantine failure** — the worst case: the component can respond with arbitrary, even maliciously incorrect, output, and may tell different parts of the system different things. This is the model used for systems that must tolerate not just crashes but actively corrupted or adversarial nodes (blockchain consensus is the most famous real-world case).

Most everyday backend engineering assumes crash and omission failures and designs for those (this is called the "fail-stop" assumption). Byzantine fault tolerance is a much stronger, much more expensive guarantee, only reached for when you genuinely can't trust that a failed node fails cleanly.

### Redundancy strategies that actually tolerate faults

Having "more than one copy" isn't itself fault tolerance — _what you do with the extra copies_ is what matters:

**Hardware/instance redundancy with voting (N-modular redundancy).** Instead of just failing over to a backup when the primary dies, run N copies of a component _simultaneously_, and compare their outputs — if a majority agree, that's the accepted answer; a minority outlier gets ignored. This tolerates not just crashes but a component producing a _wrong_ answer while still appearing alive, which simple failover can't catch. Triple modular redundancy (3 copies, majority vote) is the classic example, used heavily in aerospace and other safety-critical systems.

**Software redundancy.** The same idea applied to logic instead of hardware: **N-version programming** has multiple independently-written implementations of the same specification run in parallel and vote on the result, on the theory that independent teams are unlikely to make the exact same bug. **Recovery blocks** are a cheaper variant: run a primary implementation, check its result against an acceptance test, and fall back to an alternate implementation only if the primary's result fails that test.

**Time redundancy.** Retry the same operation again later instead of running multiple copies at once — this is what you already know as retry-with-backoff from the reliability lesson. It's "redundancy" in the sense that you're spending extra time instead of extra hardware, and it only helps against transient faults, not permanent ones.

### Checkpointing and rollback recovery

For long-running computations, you don't want a single fault to destroy hours of work. **Checkpointing** periodically saves the process's state to durable storage; if a fault causes a crash, the process restarts from the last checkpoint instead of from zero.

```java
@Scheduled(fixedRate = 60_000)
public void checkpoint() {
    BatchState state = new BatchState(processedCount, lastProcessedId, startTime);
    checkpointRepository.save(state);
}

public void resumeFromCheckpoint() {
    BatchState state = checkpointRepository.findLatest()
            .orElse(BatchState.fresh());
    processFrom(state.lastProcessedId());
}
```

This pattern underlies things like Flyway migration tracking (which migration ran last) and Kafka consumer offsets (which message was last processed) — both are checkpoints that let a restarted process resume instead of redoing or losing work.

### Fault tolerance in distributed systems: consensus

Once state is replicated across multiple nodes, a new question appears: when nodes disagree (because one was slow, partitioned, or crashed mid-write), how do the rest agree on a single truth without a human stepping in? This is what **consensus algorithms** (Raft, Paxos) solve. At a high level, Raft works by electing a single leader among the replicas (via a randomized-timeout vote, so a failed leader is detected and replaced automatically); all writes go through the leader, which only confirms a write once a majority of replicas have durably stored it. If the leader crashes, the remaining nodes elect a new one and continue — the system tolerates up to `(N-1)/2` node failures (out of N) without losing data or availability. This is the mechanism underneath tools like etcd, Kubernetes' control plane, and CockroachDB, and it's the formal answer to "how does a distributed system keep working correctly when some of its nodes fail at an arbitrary moment."

### A different philosophy: "let it crash"

Not every fault needs to be anticipated and defended against individually. The Erlang/OTP approach — widely credited with producing extremely fault-tolerant telecom systems — takes the opposite stance: don't try to handle every possible error inside a process; let the process crash, and have a **supervisor** detect the crash and restart it in a known-good state. The insight is that defensive code trying to handle every conceivable error condition is itself a major source of bugs, while a clean restart from a known-good state is simple and reliable. Spring doesn't have this as a first-class concept, but the same shape shows up in container orchestration:

```yaml
# Kubernetes: no application-level error handling needed here —
# the platform is the "supervisor." If the process dies for any
# reason, it gets restarted from a clean state automatically.
livenessProbe:
  httpGet:
    path: /actuator/health/liveness
    port: 8080
  periodSeconds: 10
restartPolicy: Always
```

This complements, rather than replaces, everything else in this lesson: a supervisor handles the crash-failure case cheaply and simply, while N-modular redundancy and consensus exist for the cases — wrong answers, Byzantine behavior, distributed state — that a simple restart can't fix.


[[System Design]]

