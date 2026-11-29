# Native concurrency improvement plan

Status: investigation and planning, 29 November 2026. No production scheduler, physics, renderer or I/O implementation changes are included.

This is the single prioritized concurrency plan for macOS, Linux and Windows. The parent [optimization priorities](optimization-priorities.md), [global performance gates](global-performance-visual-quality.md), NK, AFC, UI, AUD and desktop owners retain their contracts. PT-MC identifies this investigation's steps; it does not reopen completed optimizations or replace F0–F6.

**Decision:** retain the single authoritative simulation owner. First establish current complete-workload critical paths and backend coverage. Remove attributed work and reuse accepted data before adding scheduling. Trial coarse independent native jobs or offline processes only where the measured work amortizes dispatch, copies and joins. A dedicated simulation thread remains conditional on the existing F6 gate.

Evidence and reproducibility: [investigation](../research/native-concurrency-2026-11-29/README.md), [standard benchmark matrix](../research/native-concurrency-2026-11-29/benchmark-matrix.md), [platform procedures](../research/native-concurrency-2026-11-29/platforms.md), [primary sources](../research/native-concurrency-2026-11-29/sources.md), [adversarial review](../research/native-concurrency-2026-11-29/verification.md), [diagnostic artifacts](../../research/native-concurrency-2026-11-29/README.md).

## Baseline and authority

Repository: bultodepapas/OpenRCsimulator. Inspected main: `d57e8b44cd7a8179788e84397de333a93c9ceab6`. Working branch: `research/native-concurrency-2026-11-29`, created from that exact commit through GitHub. Publication includes the later documentation-only main commit `9b6f436d6d725513e27f94d2494082436d16ed0a`; the inspected runtime is unchanged. Its new touching-tick profile and pending Mac endpoint-wash parity are incorporated in the evidence ledger. Engine: Godot 4.8-beta2, `cafc17a192acf67903910a68aeb3c076c0907a4b`. The [evidence ledger](../research/native-concurrency-2026-11-29/README.md#historical-evidence-revalidated) distinguishes earlier source snapshots from current source observations.

No new whole-application or native-platform speedup has been established. Current measurements are isolated diagnostics; full-session preflight was blocked by missing assets, and macOS/Windows target hardware was unavailable. Accordingly all implementation choices below have explicit measurement gates.

## Priority and dependency graph

Effort estimates are engineering person-days for a scoped prototype and its evidence, excluding hardware acquisition, unrelated repairs and full release qualification. They are planning estimates, not measured delivery times. Later steps are alternatives selected by evidence, not a mandate to implement every row. Every selected implementation must satisfy the parent adoption rule: at least 5% complete affected-workload improvement beyond paired variation, or removal of a named reproducible hitch/memory defect, with correctness and adjacent latency/memory gates intact.

| Priority / step | Concrete work and affected code | Synchronization / platform adaptations | Effort estimate; risks | Expected benefit and measurable exit |
| --- | --- | --- | --- | --- |
| P0 · PT-MC-00 · evidence baseline | Pin complete assets, engine/native receipts and current source; run F0 plus actual backend counters for pilot and every companion. Reuse `tools/godtest/`, `app/render/frame_phases.gd`, `research/performance/session_baseline.py`, debug capture and platform traces. Attribute input/session, native accepted ticks, callbacks, post-commit observers, render acquire/submit, GPU, I/O and runnable delay. | Low-overhead timestamped spans with epoch/tick/frame/job IDs; separate intrusive trace passes. Respect existing headless/foreground pool admission and owning hardware protocols. Record missing observability as null. | 3–5 days across enrolled hosts; variable access time. Risk: observer-manufactured hitches, wrong backend, stale GPU samples, heterogeneous host conditions. | A reproducible initiating bottleneck for each failed target, complete manifests and repeated A/A controls. At least three matched screening pairs per relevant cell; decision-quality replication and stricter existing gates as in the matrix. No worker implementation selected until this passes. |
| P1 · PT-MC-01 · shorten the current path | Reproduce the newly documented touching-tick incident-ledger cost in `app/economy/incident.gd` first where that regime matters; changing per-hull reporting cadence requires its owning semantic decision. Revalidate outstanding F1/F5/NK work on the exact source: accepted-snapshot reuse, unchanged presentation work, repeated native calculations or scratch allocation. Candidate homes: `app/main.gd`, `app/scenery/runway_meadow.gd`, `app/render/sun/skyline.gd`, `app/physics/`, `research/native-kernel/src/nk_aero.hpp`, `nk_kernel.cpp`, `nk_tick.hpp`. Use the actual owning file found by profiling. | Preserve existing callback/event order, exact FP operation sequence and cache invalidation. Reuse only owner-local storage with reset/refusal/rollback checks. No shared mutable kernel instance. | 2–5 days per attributed seam. Risk: stale reuse, hidden writers, invalid inputs or reduced work counted twice from prior NK repairs. | At least 5% complete affected-workload improvement beyond paired variation, or removal of a named reproducible hitch/memory defect, with exact required oracles. Benefit is bounded by the measured removed work; no projected FPS percentage. |
| P2 · PT-MC-02 · bounded background pipeline | Where load/observer work is still critical, prototype one detached consumer or producer with existing owners: `app/ui/home_flight_preparation.gd`, `flight_scene_load.gd`, `home_preview_resources.gd`, `app/sim/launch_trim_job.gd`, `trace_chunk_store.gd`, `app/statistics/writer.gd`, `app/economy/incident.gd`. First measure copying, serialization, waiting, writes and main-thread attachment separately. | Existing Godot pool for coarse CPU work; preserve dedicated blocking scene load, trace owner and audio pump where their contracts require it. Bound requests, results and bytes. Scene generation plus captured input revision gates publication. Required events and recorder rows retain ordering; only explicitly replaceable visual products may coalesce. | 3–7 days per seam. Risks: nested pool waits, stale scene results, priority inversion, writer ordering, shifted first-use cost and shutdown stalls. | Faster first usable view/input or reduced demonstrated frame hitch without transferring delay to the deferred tab, first impact, audio, save or teardown. Five fresh-process and five warm loads; forced slow consumer, fault and exit tests; bounded peak/retained memory. Current existing worker behavior is the control. |
| P3 · PT-MC-03 · independent batch throughput | Trial independent offline flight/replay/validation cases using `app/tests/golden_flights.gd`, `research/native-kernel/fleet.gd` where supported and `tools/testqueue/`. Separate process instances are the initial candidate for harnesses with engine-owned objects; truly detached native cases may share a bounded task executor. | Each trial owns model/session, scratch, RNG/input tape, temporary output and identity. Stable result merge by case key. Cap total processes × workers and memory across the physical host, including Godot/render/audio threads. Reuse processes only with explicit reset/readiness/failure isolation. | 3–5 days prototype. Risks: startup/serialization dominates, multiplied engine pools, shared output collision, host quota throttling and RSS double counting. | Same full outputs/events per case; increased complete-batch throughput at equal CPU/memory budget beyond variation, with launch, IPC, decode, validation and teardown included. No pilot-flight FPS claim. Compare 1/2/4 processes and inline/1/2/4 task workers as capacity permits. |
| P4 · PT-MC-04 · measured native DAG | If PT-MC-00 finds sufficiently coarse independent leaves, compare the current route, an equivalent detached inline implementation, one-worker offload, fixed contiguous chunks and Godot native group tasks before a new executor. Candidates include detached skyline computation in `app/render/sun/skyline.gd`, or audited per-evaluation native leaves. Companion work in `app/ai/companions/` requires its own backend and AFC transaction review first. | Specify positive `tasks_needed=min(chunks, available_app_slots)` only when both are positive; keep zero-slot/empty work inline or defer it. Cap admissions across all outstanding app groups. Workers write disjoint result slots and own scratch. Release dependencies after completion; one non-pool owner reaps every task. Preserve the original arithmetic/event merge, including individual additions. Cap app admissions because render culling shares this pool. | 5–10 days for one seam; 10–20 more only if an alternative executor is justified. Risks: too-small tasks, tail regressions, saturated nested joins, FP association changes, false sharing and render starvation. | Same complete workload and core budget; p95/p99, deadline misses, input age and audio remain within gate. Reject median-only wins that worsen interactive tails. Demonstrate critical-path overlap after enqueue/copy/join/merge, plus exact per-tick validation and schedule perturbation. |
| P5 · PT-MC-05 · conditional F6 owner migration | Only if F1/F2 still leave a named PRIMIS-class workload below real time, prepare an owner-reviewed prototype around `app/sim/flight_session.gd`, `simulation.gd`, input/session observers and native callbacks. Current `integrate_tick` still calls live Godot/GDScript objects; it is not a detached worker entry point. | Define command cutoffs by accepted tick, single-writer checkpoint/restore, ordered non-droppable event/record transport, bounded immutable publication and reader lifetime. Main owns active scene/UI/render changes. Complete contract below must precede moving execution. | 15–30 days prototype plus 10–20 for adversarial/platform qualification. Highest risk: timing-sensitive inputs, reentry, rollback, publications, deadlocks and added input latency. | Net complete-flight benefit on the motivating host, sim/wall 0.99–1.01 and current frame gates, unchanged replay/events/reset/rewind/fault behavior, bounded snapshot age and no input/audio regression. Reject if graphics/presentation or dispatch remains dominant. |
| Cross-cutting · PT-MC-06 · platform budget and promotion | Apply during each chosen step, after measuring default scheduling: worker cap, chunking and urgency. No universal all-core setting. Use native release and actual render route on each supported OS. | macOS QoS/thermal/P-E observations without hard core pinning; Linux effective TID affinity, cgroup entitlement and SMT; Windows topology/CPU Sets/processor groups and foreground QoS. NUMA/affinity trials only on an observed relevant bottleneck. | 2–5 days per chosen change, plus existing soak gates. Risks: starvation, power/thermal regressions, unsupported counters and fixing one host at another's expense. | Relevant macOS/Linux/Windows coverage, current package/admission receipts, run-level evidence and independent verifier disposition. Untested platforms remain explicitly unqualified. Stop if the workload meets budget and additional machinery has no measured value. |

```mermaid
flowchart TD
    A["PT-MC-00: current critical paths"] --> B["PT-MC-01: remove attributed work"]
    B --> C{"Residual bottleneck"}
    C -->|Loading or I/O| D["PT-MC-02: bounded pipeline"]
    C -->|Offline throughput| E["PT-MC-03: independent trials"]
    C -->|Coarse independent CPU leaves| F["PT-MC-04: native tasks"]
    C -->|F6 condition satisfied| G["PT-MC-05: single simulation owner"]
    D --> H["PT-MC-06: platform and adversarial gates"]
    E --> H
    F --> H
    G --> H
```

## Execution and synchronization contracts

### The current authoritative chain

At the inspected source, inputs/session preparation precede a serial tick transaction. Each RK stage depends on the previous stage's trial state; later ticks depend on accepted endpoints. Native integration is optional by admitted path. Post-filters, projection, transitions and event validation precede a common commit; synchronous consumers and presentation have additional ordering requirements.

```mermaid
flowchart TD
    I["Input and session preparation at tick N"] --> P["Pre-step and model policy"]
    P --> K1["RK stage 1"]
    K1 --> K2["RK stage 2"]
    K2 --> K3["RK stage 3"]
    K3 --> K4["RK stage 4"]
    K4 --> V{"Endpoint valid?"}
    V -->|Accept| C["Commit state and ordered events at N+1"]
    V -->|Refuse| R["Restore or fault using existing policy"]
    C --> S["Synchronous required observers"]
    S --> T["Next tick"]
    C --> D["Detached accepted snapshot if a new consumer is proven"]
    D --> W["Private worker result"]
    W --> M["Owner validates epoch and publishes"]
```

This is a dependency illustration, not a complete replacement for event location, adaptive substeps, reset guards or the actual native/script callbacks. The current signal emission order remains authoritative. A task graph cannot remove mathematical or transactional edges.

### Worker inputs, publication and lifetime

A work envelope carries session/selection epoch, accepted tick or request revision, stable task ID, layout/backend identity and bounded owned input. A shallow copy of a Dictionary containing mutable objects is insufficient. A const context is insufficient when it includes mutable scratch.

Use a short mutex-protected queue and a condition variable/semaphore predicate as the initial native design. Construct and publish data under a defined happens-before relationship. C++ release/acquire publishes preceding writes only when paired correctly; it does not stop the producer reusing storage while a reader is using it. For snapshots, either transfer immutable ownership or prove reader pinning and reclamation before a ring slot is overwritten. Two or three buffers alone are not a lifetime proof. A reset or restore increments publication epoch even when tick number repeats.

Do not hold publication/store locks during joins, file writes, resource loads, callbacks or other work that may wait on the owner. Never let all workers synchronously wait for children admitted to the same saturated pool. Scene load can wait for a main-thread deferred action: main must continue pumping and must not join its live loader. Cancellation stops admission and invalidates publication, but every in-flight task still needs completion/reaping before freeing objects or unloading the extension.

For required inputs/events/trace rows, preserve order, acknowledgement and explicit backpressure or failure semantics. Latest-only UI snapshots may replace obsolete pending values only under the consumer's contract. Record queue age, full/retry/coalesce counts and total held bytes. Separate scarce foreground capacity from speculative work without allowing permanent background starvation.

### Determinism and companion gates

Test each same-platform/build candidate against its serial admitted baseline at every accepted tick: all required state words, auxiliary/continuous/mode values, input assignment, loads, time, event order, refusal reason and unchanged pre-state. Restore and replay from intermediate checkpoints, then compare future trajectories. Include signed zero, invalid inputs, simultaneous events, zero/maximum work, randomized completion order, 1/2/4 workers, cancellation, pause/reset/rewind, scene replacement, faults and extension shutdown. Existing cross-platform/backend contracts retain their declared exactness or tolerance; do not invent universal cross-OS bit identity.

A deterministic tree reduction is not necessarily bit-identical to the existing serial floating-point fold. Keep original operations and parenthesization, including multiple contributions inside one station. Validate worker FP rounding and FPCR/MXCSR controls on the actual native platform; preserve the strict compiler options, scalar operand order and platform math implementations. A separate sanitizer build helps find native races but its timings cannot qualify performance, and clean sanitizer output is not a proof of engine ownership.

Companions are not already native independent workers. The inspected companion setup retains the reference backend; player native counters do not prove companion native execution. Fleet commands use a frozen read frame, then ordered player/companion advances and publication with reentrant removal/failure handling. A speculative companion DAG must preserve per-slot transactions and external-packet rollback; a global atomic fleet commit changes current semantics. Current endpoint wash publication is an observer cache, not evidence of aerodynamic independence between arbitrary future interacting aircraft.

## Scheduler choice and stop rules

Use the existing Godot native task ABI for the first measured detached CPU seam. The pinned pool is a shared ready-list/group-index executor, not a per-worker deque work stealer. Its culling clients compete for the same capacity. Default group sizes, priority flags and scene-tree process groups do not create asynchronous simulation/render ownership.

If a large irregular native-only DAG remains scheduler-bound, benchmark an established native executor such as enkiTS, Taskflow or oneTBB against the same work, memory, caller participation and total CPU budget. Require enough independent work and a measured win to justify its lifetime, build and oversubscription costs. No custom lock-free deque is proposed in this phase.

Do not choose blanket core affinity, real-time priority, busy spinning, global thread-count changes, per-tick process IPC, or a renderer thread-model toggle from CPU utilization alone. Do not optimize GPU-bound frames by assuming spare CPU work is on the limiting path.

With measured parallelizable critical-path fraction f and ideal speedup s, the optimistic whole-workload bound is 1 / ((1-f) + f/s), before overhead. For illustration only, f=0.25 and s=2 give an ideal 1.1429× throughput bound (14.3% more work per second, or 12.5% less time). Neither value was measured for OpenRC here. Use actual critical-path overlap and tail costs, not a sum of independent stage quantiles, to rank candidates.
