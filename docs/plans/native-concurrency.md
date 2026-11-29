# Native concurrency improvement plan

Status: investigation and planning, 29 November 2026. The current decision is to shorten the measured limiting path, with one small candidate at a time. No production scheduler, physics, renderer or I/O change is adopted by this investigation.

This is the single prioritized plan for macOS, Linux and Windows. The parent [optimization priorities](optimization-priorities.md), [global performance gates](global-performance-visual-quality.md), NK, AFC, UI, AUD and desktop owners retain their contracts. PT-MC identifies the steps below; it does not reopen completed work or replace F0–F6. The [ten experiment cards](../research/native-concurrency-2026-11-29/experiments.md) remain a portfolio from which evidence selects work.

**Decision:** keep the single authoritative simulation owner. First repeat one representative failure on its target and identify whether its critical path is GPU, loading, contact bookkeeping, offline throughput or another CPU dependency. Remove demonstrably unnecessary work before adding tasks. Start a native boundary or executor project only when a measured consumer needs it. X09 speculation and X10 hedging are parked outside the active implementation queue; each retains a specific condition for reopening a bounded study.

Evidence: [investigation](../research/native-concurrency-2026-11-29/README.md), [standard benchmark matrix](../research/native-concurrency-2026-11-29/benchmark-matrix.md), [CI component screen](../research/native-concurrency-2026-11-29/roi-ci.md), [platform procedures](../research/native-concurrency-2026-11-29/platforms.md), [primary sources](../research/native-concurrency-2026-11-29/sources.md) and [adversarial review](../research/native-concurrency-2026-11-29/verification.md).

## Baseline and authority

The current source review pins main `259165077f0dce8a392601b1240e541b93119d9d` and preceding plan publication `06729ae688ae79c3bd4dfe5efff587ab1194f545`. Main's four commits after `9b6f436d6d725513e27f94d2494082436d16ed0a` change tests, CI and documentation, with no runtime delta in the reviewed paths. Original diagnostics keep their `d57e8b44cd7a8179788e84397de333a93c9ceab6` source identity. The engine is Godot 4.8-beta2, `cafc17a192acf67903910a68aeb3c076c0907a4b`.

Continue the plan and evidence on `research/native-concurrency-2026-11-29`. The isolated `experiment/concurrency-roi-2026-11-29` branch starts from current main and contains the scoped workflow and component harness. It does not change `app/` or `assets/`. The harness generates a disposable two-line candidate and records its exact source hash and diff. Experiment code stays separate from this research publication and from main.

No new whole-application speedup, native flight improvement or macOS/Windows performance qualification has been established. The earlier local asset/import failures remain historical limitations; the new hosted CI route has a complete checkout and its own receipts. A green existing main CI run is correctness/smoke evidence, not a representative performance campaign.

## What has the highest expected return

Rank work by affected user workload, time actually on its critical path, frequency, confidence in attribution and implementation cost. Do not turn historical component medians into projected FPS. Keep historical measurements and present hypotheses distinct.

| Observed problem / present evidence | First useful action and code | Why this precedes a larger experiment |
| --- | --- | --- |
| **Displayed flight performance.** Historical M1 circuit frame medians were 18.2–24.7 ms, with GPU 17.9–24.6 ms. A separate frozen-view scale control measured GPU 15.0 / 19.9 / 28.5 ms at 0.5 / 0.667 / 1.0 scale. | Repeat one circuit and a fixed-view diagnostic with verified output, drawable and internal dimensions; use `tools/godtest/` and `app/render/frame_phases.gd`. A reproduced pixel-sensitive problem goes to the existing GPU/visual-quality owner. Repeat Windows long `between` stalls on an idle desktop before assigning cause. | CPU parallelism has no established claim on that limiting GPU work. Resolution reduction is a quality-changing diagnostic, not an accepted optimization. The old Windows 227–356 ms stalls came from a shared desktop. [Historical source and conditions][tour]. |
| **Loading and return-to-Home stalls.** The shipped meadow layout cache reduced the warm labelled stage from 193–196 to 31.8–34.6 ms. General field scenery then contained the larger 86–88 ms warm gap. Cold first Home also paid a 215 ms meadow step and a 937 ms aircraft step. | Use the existing rendered `research/performance/loading_probe.gd`, including zero Home dwell. Split `scenery.gd` stages, `field.gd` near-grass/meadow calls, meadow planning, resource installation and first draw. Compare the competing spans and choose the largest plausible removable critical-path cost per engineering day, or the cheapest exact repair of the named hitch. | The field's `Near grass` stage contains two builders; its total is not meadow attribution. If meadow installation offers that return, first omit only metadata proven discarded with its temporary root, then compare inline bulk buffers, before worker packing or compiled records. Preserve culling bounds, wind, layout and damage behavior. [Loading record][tour] · [combined stage][field] · [temporary ownership][meadow] · [metadata][vegetation]. |
| **Persistent hull contact CPU work.** The historical Windows native Corsair record reports touching/other tick medians of 669/268 µs and inclusive ledger observation of 300/13 µs. These are regime-specific observations. | X02 screened the actual per-component action-copy seam in `app/economy/incident.gd`; it did not clear the threshold and is closed for the next allocation. If contact remains important, measure natural event incidence and validation/format/digest spans on a matched real native workload. Airborne, ordinary support and empty batches remain controls. | The screened change copied only when the exceptional `scope_clear` branch modified an action. Its small measured effect did not earn promotion or justify a native serializer/background ledger. Existing support holding/templates, profile lookup and async valuation/archive are already baseline work. [Historical receipt][contact-record] · [copy seam][incident] · [screen and result](../research/native-concurrency-2026-11-29/roi-ci.md). |
| **Offline campaign time.** The existing flight-test runner already launches bounded aircraft processes. No current corpus-level launch bottleneck has been demonstrated. | For an actually slow campaign, measure launch/preparation/restore/useful work; compare explicitly selected fresh `--jobs=1` with one warm sequential worker before 2/4 workers. Also retain the current default parallel campaign as the final equal-budget comparator. Keep the same CPU/memory budget and case outputs. | X08 persistence can help short cases without a new solver architecture. Long cases may amortize launch already. X03 SIMD waits for a dominant pure leaf and enough simultaneous independent cases. [Existing process owner][batch]. |

The numbers above retain their original hardware/source identities. They are reasons to choose a discriminating measurement, not current-main savings. On a new run, sum replaceable work that is actually on the affected critical path; do not add phase percentiles or subtract unrelated medians. Record how often the expensive regime occurs. A faster ledger can matter during contact without improving an airborne GPU-limited circuit.

## Immediate execution order

1. **Make one bottleneck reproducible.** The first physical target is the historical native Corsair circuit on an enrolled M1/Metal host, with verified physical/output/drawable/internal dimensions, frame phases and a separate fixed-view scale control. Spend an estimated half to one engineering day on that case, its source/backend manifest, actual path counters and A/A controls. If that host is unavailable, use the affected available target and retain the M1 question as open; the hosted X02 screen has completed independently. Extend to another host only to resolve a concrete applicability question. The full W0–W7 matrix is a coverage map, not a prerequisite to every small learning experiment.
2. **Apply the completed X02 screen: keep the current copy behavior.** The corrected Ubuntu job passed all 59 production incident checks and the focused exact status/checkpoint/report controls. The three-hull copy candidate showed 1.517% median paired saving, below the 5% allocation threshold and the 3.993% private A/A p90. It does not advance. Precomputed validation/text inputs shortened the consumer by 62.563%, but the fully charged preparation/consumption arm showed −0.129% saving. That is attribution, not a shipping optimization. See the [complete record](../research/native-concurrency-2026-11-29/roi-ci.md), including the first harness parse failure. Twelve dependent blocks on one hosted VM do not qualify a target flight.
3. **Select one small production candidate from the actual failure.** For a GPU-limited circuit, hand the reproduced evidence to that owner. For loading, choose the greatest plausible removable critical-path cost per effort, with the competing larger stalls visible. For contact CPU work, the copy candidate is closed for the next allocation. If the real regime remains important, separately attribute validation, size formatting and digest cost; another measured dominant subspan may earn a different exact control. Prefer a narrow inline change with the original ownership and exact output contract.
4. **Re-measure the complete affected workload.** Require the parent's improvement or named-hitch criterion plus adjacent correctness, input, audio, frame-tail and memory gates. Stop a candidate that fails its discriminator. Expand supported platforms and sustained runs only after it earns that work.
5. **Add concurrency only for a demonstrated residual dependency.** Bounded pipelines, independent offline trials and coarse native tasks are separate branches of the plan. X01 extraction is funded by a measured consumer; X04 begins with natural simultaneous-root incidence. Neither is an automatic companion project to a small practical fix.

## Priority and dependency graph

Efforts are engineering person-day estimates for a scoped prototype and evidence, excluding hardware access, unrelated repairs and release qualification. Later rows are conditional alternatives. Promotion requires at least 5% complete affected-workload improvement beyond paired variation, or removal of a named reproducible hitch/memory defect, with owning gates intact. A component's 5% screening threshold is not that promotion gate.

| Step | Work and affected code | Ownership / platform adaptation | Effort, risk and exit |
| --- | --- | --- | --- |
| P0 · PT-MC-00 · targeted attribution | One failed circuit, load or contact case; `tools/godtest/`, frame phases, loading/session harnesses and actual backend/observer counters. Add only spans needed to distinguish hypotheses. | Low-overhead tick/frame/job IDs; separate intrusive traces. Existing physical-host admission. Record unavailable GPU/presentation/scheduler evidence explicitly. | 0.5–1 day first discriminator; 3–5 days only for justified host expansion. Risk: instrumentation or absent path creates the result. Exit: repeatable initiating bottleneck, A/A baseline and one selected seam. |
| P1 · PT-MC-01 · shorten existing work | Attributed scenery/aircraft construction and owner-local accepted-data reuse; another ledger seam only after real contact attribution. The tested copy candidate did not earn further work. Use the actual profile owner; do not reopen already shipped NK/caching work. | Preserve FP order, ledger admission/digest/cadence, invalidation and scene ownership. Empty events still advance cursor and can release held state; no blind empty-batch return. | 0.5–2 days narrow seam plus evidence; 2–5 days if output/layout work is broader. Risk: aliasing or hidden discarded-data consumer. Exit: exact applicable oracles and complete-workload/hitch gate. |
| P2 · PT-MC-02 · bounded background pipeline | Only when residual loading/I/O/observer work warrants overlap: `home_flight_preparation.gd`, `flight_scene_load.gd`, `launch_trim_job.gd`, trace/statistics owners, incident detached valuation. | Bound requests/results/bytes; captured revision gates publication. Main owns live scene/resources. Preserve existing dedicated blocking loader/audio/trace roles. Required records cannot coalesce arbitrarily. | 3–7 days per seam. Risk: main-dependent waits, stale results, shifted first-use/shutdown cost. Exit: five fresh and five warm relevant loads or required recorder campaign; faster useful view/control, bounded bytes and no deferred regression. |
| P3 · PT-MC-03 · offline throughput | Real fixed campaign; current fresh processes versus warm sequential reuse before more workers. `research/flight-test/run.py`, supported golden/fleet harnesses and `tools/testqueue/`. | Private session/model/scratch/tape/output per case and per attempt; one stable-key result merge. Cap processes × child workers across the host. | 1–2 days launch census; 4–7 days persistent engine worker if justified. Risk: reset leaks, retries, IPC and multiplied pools. Exit: exact deterministic records and faster complete batch at equal total budget, including first job and final reap. |
| P4 · PT-MC-04 · measured native tasks | X01 only for a measured consumer; compare original, detached inline, one-worker join, fixed chunks and existing native Godot tasks before another executor. | Owned input/scratch, disjoint output, deterministic merge; bounded aggregate admissions because culling shares the pool. Non-pool owner reaps. No live Godot callback on the worker. | 5–10 days one numerical seam; 10–20 more for policy closure or an alternative executor only if needed. Risk: no overlap, tiny tasks, FP drift, false sharing or render starvation. Exit: complete-workload benefit and per-tick/refusal/restore correctness; no tail/input/audio regression. |
| P5 · PT-MC-05 · conditional F6 migration | Only if F1/F2 still leave a named PRIMIS-class workload below real time: `flight_session.gd`, `simulation.gd`, native callbacks and required observers. | Accepted-tick command cutoff, one checkpoint/restore writer, ordered non-droppable events, bounded immutable publications and proven reader lifetime. Main keeps active scene/UI/render ownership. | 15–30 days prototype plus 10–20 qualification. Highest risk: reentry, rollback, input age, shutdown and event loss. Exit: motivating complete flight improves, sim/wall 0.99–1.01, current frame and replay/reset/input/audio gates. |
| PT-MC-06 · platform qualification | Apply to the selected change; existing default scheduling is the control. Extend only relevant lanes, then all platforms claimed for promotion. | Apple QoS/thermal/P-E observation; Linux effective affinity/cgroup/SMT; Windows actual CPU topology/sets/groups and foreground scheduling. Avoid universal core counts or hard pinning. | 2–5 days per selected change plus owning soaks. Risk: hardware-specific regressions. Exit: independent receipts on claimed platforms; untested platforms remain unqualified. Stop adding machinery once the workload meets budget. |

```mermaid
flowchart TD
    A["One reproduced critical path"] --> B{"Limiting work"}
    B -->|GPU| C["Existing graphics owner"]
    B -->|Loading or contact| D["Remove attributed work inline"]
    B -->|Offline campaign| E["Warm reuse before more processes"]
    B -->|Coarse independent CPU| F["Prove owned inline boundary"]
    D --> G{"Residual overlap opportunity?"}
    G -->|Yes| H["Bounded pipeline or native tasks"]
    F --> H
    C --> I["Complete workload and platform gates"]
    D --> I
    E --> I
    H --> I
```

## Ambitious experimental lane

The [cards](../research/native-concurrency-2026-11-29/experiments.md) retain the user's ambitious hypotheses and their disproof criteria. The current X02 work is a component screen and tiny inline-copy candidate; the proposed compiled native ledger is still unimplemented. None of the ten architectural proposals has qualified for production.

| Allocation | Experiments | Condition for the next investment |
| --- | --- | --- |
| Completed screen → next discriminator | X02 copy candidate does not advance; proceed to the named target critical-path/load measurement | The prepaid text saving disappears when preparation is charged. A different exact ledger candidate needs fresh attribution; no automatic native port. |
| Conditional practical work | X06 if a measured meadow contribution or named hitch offers useful return; X05 only if real optional work overlaps misses; X08 for a measured short offline campaign | Begin with discarded-metadata/inline bulk, fixed admission, or warm sequential controls respectively. Equal useful work and eventual drain remain part of timing. |
| Measured native opportunity | X01 callback closure, X03 binary64 SIMD, X04 two-root localization | X01 needs an identified consumer; X03 needs a dominant pure leaf and sufficient cases; X04 needs costly natural dual-root segments counted before earliest/tie selection. Published winners do not reveal attempted searches. |
| Named relocation problem | X07 GPU skyline | Current skyline already has one outstanding worker. Measure source/lifetime cost and bounded CPU retention/deferred retirement first; adding GPU work can worsen a GPU-limited flight. |
| Parked | X09 exact one-tick speculation; X10 delayed duplicates | Reopen X09 census/shadow only after a separately justified X01 route and input/slack traces show a material best-case opportunity; actual ready-and-exact packets at the cutoff gate consumption later. X10 needs a real coarse-job straggler with independently avoidable delay at equal total capacity. No current workload establishes these opportunities. |

These choices preserve exploratory scope while reducing implementation risk. A useful negative result is a deliverable. Native threads/tasks/processes remain available where their full ownership, dispatch, copy, waiting, merge and lifetime cost beats the equivalent inline path. No experiment is promoted on CPU utilization alone.

[tour]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/research/god-test/2026-11-28-m1-native-tour.md
[field]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/render/field.gd#L340-L355
[meadow]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/scenery/runway_meadow.gd#L248-L326
[vegetation]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/scenery/imported_vegetation.gd#L221-L297
[contact-record]: https://github.com/bultodepapas/OpenRCsimulator/commit/9b6f436d6d725513e27f94d2494082436d16ed0a
[incident]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/economy/incident.gd#L889-L915
[batch]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/research/flight-test/run.py#L109-L155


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

For changes to numerical execution or scheduling, test each same-platform/build candidate against its serial admitted baseline at every accepted tick: all required state words, auxiliary/continuous/mode values, input assignment, loads, time, event order, refusal reason and unchanged pre-state. Restore and replay from intermediate checkpoints, then compare future trajectories. Where the changed contract applies, include signed zero, invalid inputs, simultaneous events, zero/maximum work, randomized completion order, 1/2/4 workers, cancellation, pause/reset/rewind, scene replacement, faults and extension shutdown. Inline ledger changes use their status/event/checkpoint/report oracles; visual loading changes use layout/resource/first-draw and lifetime oracles. Do not impose unrelated numerical or worker tests on those narrower changes. Existing cross-platform/backend contracts retain their declared exactness or tolerance; do not invent universal cross-OS bit identity.

A deterministic tree reduction is not necessarily bit-identical to the existing serial floating-point fold. Keep original operations and parenthesization, including multiple contributions inside one station. Validate worker FP rounding and FPCR/MXCSR controls on the actual native platform; preserve the strict compiler options, scalar operand order and platform math implementations. A separate sanitizer build helps find native races but its timings cannot qualify performance, and clean sanitizer output is not a proof of engine ownership.

Companions are not already native independent workers. The inspected companion setup retains the reference backend; player native counters do not prove companion native execution. Fleet commands use a frozen read frame, then ordered player/companion advances and publication with reentrant removal/failure handling. A speculative companion DAG must preserve per-slot transactions and external-packet rollback; a global atomic fleet commit changes current semantics. Current endpoint wash publication is an observer cache, not evidence of aerodynamic independence between arbitrary future interacting aircraft.

## Scheduler choice and stop rules

Use the existing Godot native task ABI for the first measured detached CPU seam. The pinned pool is a shared ready-list/group-index executor, not a per-worker deque work stealer. Its culling clients compete for the same capacity. Default group sizes, priority flags and scene-tree process groups do not create asynchronous simulation/render ownership.

If a large irregular native-only DAG remains scheduler-bound, benchmark an established native executor such as enkiTS, Taskflow or oneTBB against the same work, memory, caller participation and total CPU budget. Require enough independent work and a measured win to justify its lifetime, build and oversubscription costs. No custom lock-free deque is proposed in this phase.

Do not choose blanket core affinity, real-time priority, busy spinning, global thread-count changes, per-tick process IPC, or a renderer thread-model toggle from CPU utilization alone. Do not optimize GPU-bound frames by assuming spare CPU work is on the limiting path.

With measured parallelizable critical-path fraction f and ideal speedup s, the optimistic whole-workload bound is 1 / ((1-f) + f/s), before overhead. For illustration only, f=0.25 and s=2 give an ideal 1.1429× throughput bound (14.3% more work per second, or 12.5% less time). Neither value was measured for OpenRC here. Use actual critical-path overlap and tail costs, not a sum of independent stage quantiles, to rank candidates.
