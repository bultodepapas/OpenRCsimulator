# Native concurrency improvement plan

Status: investigation and planning, 29 November 2026. **First shorten the demonstrated user-facing critical path.** Keep one authoritative simulation owner. No production scheduler, physics, renderer or I/O change is adopted by this investigation.

This is the single prioritized plan for macOS, Linux and Windows. The parent [optimization priorities](optimization-priorities.md), [global performance gates](global-performance-visual-quality.md), NK, AFC, UI, AUD and desktop owners retain their contracts. PT-MC identifies the steps below; it does not reopen completed work or replace F0–F6. The [ten ambitious experiment cards](../research/native-concurrency-2026-11-29/experiments.md) remain a conditional portfolio, not ten simultaneous projects.

**This revision changes the order:** Windows Home → Fly and physical M1 steady flight are separate immediate attribution tickets. The first can test repeated native startup work; the second must resolve actual pixels and GPU passes. Neither blocks the other. Existing scenery/collision counters, qualification receipts and sibling concurrency experiments are reused before building another harness or executor. X02's copy candidate remains closed; X09 speculation and X10 hedging remain parked.

Evidence: [investigation](../research/native-concurrency-2026-11-29/README.md), [standard benchmark matrix](../research/native-concurrency-2026-11-29/benchmark-matrix.md), [current-main revalidation and startup diagnostic](../research/native-concurrency-2026-11-29/startup-revalidation.md), [completed X02 screen](../research/native-concurrency-2026-11-29/roi-ci.md), [platform procedures](../research/native-concurrency-2026-11-29/platforms.md), [sources](../research/native-concurrency-2026-11-29/sources.md) and [adversarial review](../research/native-concurrency-2026-11-29/verification.md).

## Baseline and authority

Main is still `259165077f0dce8a392601b1240e541b93119d9d`; the preceding plan is `15aa8b0466b353cce8af74196382857ceb8490a9`. Both heads were rechecked: there is no new main/runtime delta to attribute to this revision. The app/assets trees are `6734d99931ac576dad7f115d4ba026cbcdd17f2c` / `7cf388f18270d9d18f589b165ed1d07fc1c43c5c`. Original native/IPC diagnostics retain their `d57e8b44cd7a8179788e84397de333a93c9ceab6` identity. Engine: Godot 4.8-beta2, `cafc17a192acf67903910a68aeb3c076c0907a4b`.

Continue evidence and this plan on `research/native-concurrency-2026-11-29`. Isolated harnesses stay on `experiment/concurrency-roi-2026-11-29`, whose previous head was `e01fbf7623004029f9d78d79817583d66b8c67ab`. The new Windows startup diagnostic adds no app/assets changes. Its qualification inputs come from the successful exact-main CI run and are revalidated by the unchanged native installer. Source-editor and exported-package paths remain separate.

No current-main whole-application speedup or new physical-platform qualification is established. Historical physical measurements, reanalysis of existing CI, new hosted diagnostics and untested proposals are labelled separately. Main CI includes native correctness evidence on Windows/Linux and a virtual Mac; that is not a physical display/thermal performance campaign. No enrolled physical host is accessible through this session's tools.

## What has the highest expected return

Rank the affected workload, time actually on its critical path, occurrence frequency, confidence in attribution and implementation effort. Do not turn component timing into projected FPS or treat every millisecond within an awaited stage as blocked CPU time.

| Priority / observed problem | First useful work and affected code | Why this earns the next allocation |
| --- | --- | --- |
| **P0-W: Windows Home → Fly.** Historical rendered RTX 3090, Compatibility, normal-audio native Stik entries had 977.8–1,043.6 ms first-entry maximum callbacks in Checking flight and 360.4–374.0 ms repeat-entry maxima in Preparing contacts. | Attribute `app/main.gd` finish setup, field/lake/track, collision build/install, failures/trim/weather, final reset and the later soft-hull policy. Count actual helper replacements and final accepted native ticks. The completed hosted diagnostic nominates first admission (707.755–728.741 ms, fully charged) and warm `set_field` (115.549–117.239 ms). Trace those owners on the real rendered route; first split field table load/validation, wheel/airframe build, registry installation, field copy and nested native refresh. | A concrete interruption with several source-visible native refreshes has more evidence behind it than a new task scheduler. First native admission, recurring preparation, collision caching, frame-pumped trim waits and effects/audio are distinct costs. Historical comparison arms were sequential and did not qualify a speedup. [Loading record][loading] · [startup owner][startup] · [effects][effects]. |
| **P0-M: M1 steady-flight pacing.** Historical Corsair moving circuit: 24.7 ms frame / 24.6 ms GPU; backing 2880×1800 exceeded panel 2560×1600. | Verify physical/output/drawable/internal sizes, active scaling provider and GPU passes on the native M1/Metal circuit. Use a fixed camera only as a separately controlled pixel-load diagnostic. | Dynamic fixed/automatic circuits already agreed within about 1%; repeating that comparison adds little. The old frozen-view scale results used different VSync/profile settings. Resolve pixel load or an actual GPU pass before funding CPU work. [Tour][tour] · [scale command contract][scale-tool]. |
| **P1: One exact field/startup repair selected by nested attribution.** | First investigate `set_field` in `flight_session.gd`, `physics/ground_surfaces.gd` and its nested native preparation. If deterministic field construction dominates, test bounded owner-local reuse keyed to exact field/table content with copy/validation charged. If native preparation dominates, follow that owner. Empty-to-empty private track omission remains a smaller secondary candidate (~37.111 ms observed call), with drawn-track validation and public setters preserved. | `set_field` led warm contact setup in all three CI blocks, about 34.4–34.6% of that measured parent; its inner costs are not yet isolated. Field/lake/track setters request new native preparation at tick zero. This does not prove every preparation is redundant. The later soft-hull change changes the contact policy and must remain represented. Test narrow omission before a transactional batch redesign or background native preparation. [Setters][setters] · [backend refresh][refresh] · [soft contacts][soft]. |
| **P1 alternative: Home scenery/aircraft or Controls hitch.** The shipped warm meadow stage is 31.8–34.6 ms; a larger general-scenery gap remains 86–88 ms and first aircraft build was 937 ms. | Read existing `Scenery.stats.timing_ms`, align work with the actual blocked callback, then isolate the missing owner. Controls must include constructor, tree insertion/ready and first focus/each view; constructor-only timing misses the full cost. | Do not reopen the delivered meadow layout cache or choose its stage just because it has a convenient experiment. Stock CI already exposes scenery unit times and an exact collision cache. Those headless totals cannot attribute a particular physical frame. [Tour][tour] · [scenery counters][scenery] · [revalidation](../research/native-concurrency-2026-11-29/startup-revalidation.md). |
| **Conditional: contact CPU or offline throughput.** | Contact: measure natural hull/support incidence and dominant validation/format/digest work before another ledger candidate. Offline: fresh `--jobs=1` versus warm sequential reuse, then the deployed equal-budget parallel campaign. | X02 copy saving did not pass its screen; prepaid text saving disappeared when preparation was charged. The current flight-test runner already has bounded process parallelism. Use X08 only for a demonstrated short-case startup bottleneck. [X02](../research/native-concurrency-2026-11-29/roi-ci.md) · [process owner][batch]. |

The Windows and M1 rows answer different user problems; the ordering is a scheduling choice, not a claim that all users need Windows first. Start the available affected target. The headless hosted Windows work can select a physical follow-up while the M1 question remains open. Expected benefit is removal of the measured replaceable critical-path contribution; no numerical product benefit is promised before that contribution and its incidence are measured.

## Immediate execution order

1. **Apply the completed Windows result; trace the selected owner physically.** The [successful run](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46333699377) completed nine processes/18 entries with identical typed witnesses and 144 accepted native-integrated ticks, zero faults. Earlier admission moved 692.513–726.689 ms out of setup but stayed charged; no parent saving is demonstrated. Warm `set_field` led all three contact groups at 115.549–117.239 ms. The next Windows discriminator is its actual nested cost on the normal-audio rendered route; M1 pixel/pass attribution proceeds independently. Do not rerun this unchanged hosted fixture.
2. **Choose one small seam from that attribution.** Split the field table read/JSON validation, wheel/airframe builds, support registry installation, deep field copy and native refresh; do not estimate refresh by subtracting another setter's median. Try exact prepared-data reuse only if build work dominates and its invalidation/copy cost still wins. A private redundant empty-track omission is secondary, not the observed warm leader. Cold first admission may warrant a separately charged responsiveness/overlap experiment, preserving all checks; moving it earlier alone has already failed to demonstrate a saving. For M1, pass a verified pixel/GPU problem to the graphics owner.
3. **Prove the complete affected user flow.** Five fresh and five warm loads per variant, normal audio, explicit production-like `--prefetch=scene_trim --prefetch-delay-ms=350 --dwell-ms=0`; a separately declared 5-second dwell may diagnose overlap. First Home must use the branded startup scene. Preserve useful view/control, first accepted input, first uncovered draw, first use, cancellation and clean exit. Prior loading logs had an observer teardown error and failed foreground capture; those gates remain open, not passed by a numeric probe.
4. **Promote only after the owning correctness and improvement gates.** At least 5% complete affected-workload improvement beyond paired variation, or removal of a named reproducible hitch/memory defect; no material input/audio/frame-tail/memory regression. Then expand to the platforms affected by the change. Source-editor admission savings do not automatically apply to exported packages.
5. **Fund concurrency for the remaining measured dependency.** Use bounded data preparation or independent offline work first. A native boundary needs an identified consumer; a new executor needs coarse independent work and a measured advantage over inline/native Godot tasks. Stop once the workload meets budget.

X02 is a completed negative allocation decision: 1.517% three-hull paired saving, below the 5% screen and the 3.993% private A/A p90. Fully charged preparation plus consumption showed −0.129%. All 59 production incident checks and focused exact controls passed after two harness type declarations were corrected. Do not repeat the unchanged fixture or describe its CPU component result as a native-flight result.

## Phases, dependencies and acceptance

Efforts below are estimated engineering person-days for a scoped prototype and evidence, excluding hardware access and unrelated repairs. Later phases are conditional alternatives. The standard [benchmark matrix](../research/native-concurrency-2026-11-29/benchmark-matrix.md) defines the metrics, replication and host controls.

| Phase | Work / code | Synchronization, platforms and risks | Effort / measurable exit |
| --- | --- | --- | --- |
| P0 · PT-MC-00 · attribute | Completed CI first-admission/field nomination → physical nested field/admission trace; M1 pixels/passes independently. Current counters and owner spans first. | Read-only boundary observation; record observer overhead and real backend. Headless Windows has no GPU/display/audio claim; physical M1 needs provider and dimensional proof. | 0.5–1 day per first discriminator. Exit: reproducible limiting path, A/A and one plausible removable owner; otherwise retain baseline. |
| P1 · PT-MC-01 · shorten owner-local work | Attributed field data/preparation, secondary private redundant configuration, scenery/aircraft construction or another proven inline seam. | Keep public setter/admission/refusal, reset transactions, checkpoints, cache keys and live-scene ownership. No new shared state. Native mirrored-source changes require proper rebuilding/qualification. | 0.5–2 days narrow seam; 2–5 if layout work is broader. Exact applicable oracles plus complete-flow/hitch gate, five fresh/five warm W5 and adjacent first-use/teardown checks. |
| P2 · PT-MC-02 · overlap bounded preparation | Only residual loading/I/O/observer work with useful overlap: `home_flight_preparation.gd`, `flight_scene_load.gd`, `launch_trim_job.gd`, trace/statistics and detached valuation. | Owned captured inputs; revision-tagged result publication; bounded requests/results/bytes. Main owns scene/resources. No join on main-dependent loader; cancellation invalidates then reaps. Existing dedicated blocking I/O/audio roles stay distinct from CPU tasks. | 3–7 days per seam. Faster useful control/view with no shifted first-use/shutdown cost; queue age/bytes remain bounded under slow consumers and cancellation. |
| P3 · PT-MC-03 · offline throughput | Actual short campaign in `research/flight-test/run.py`, golden/fleet harnesses and `tools/testqueue/`. Fresh sequential → warm sequential → equal-budget deployed parallel comparator. | Private model/scratch/tape/output per attempt; stable-key result merge. Bound processes × child workers. Include IPC encode/decode, readiness, retry and reap. | 1–2 days census; 4–7 persistence if justified. Exact full-case outputs and faster complete batch at equal aggregate CPU/memory budget; A→B→A/reset isolation. |
| P4 · PT-MC-04 · native tasks | One measured leaf/consumer; original → detached inline → one-worker immediate join → coarse chunks → existing Godot native tasks. | Disjoint outputs and deterministic fold; no live Godot callbacks; aggregate admissions protect culling/audio. Default OS placement first. Reuse sibling controls, do not transplant the toy solver or mailbox. | 5–10 days numerical seam; 10–20 more only if a new executor earns it. Complete-workload win, exact accepted-tick/refusal/replay and improved tails across relevant 1/2/4-worker budgets. |
| P5 · PT-MC-05 · F6 owner migration | Only when existing F1/F2 still leave a named workload below real time: `flight_session.gd`, `simulation.gd`, native callbacks and required observers. | One simulation/checkpoint writer, tick-stamped input cutoff, ordered non-droppable events, immutable publications with reader lifetime proof. Reset generation and shutdown handshake; main retains UI/render. | 15–30 prototype + 10–20 qualification. Motivating complete flight improves; sim/wall 0.99–1.01; input, frame, replay/reset and audio gates. Highest correctness and lifetime risk. |
| PT-MC-06 · qualify selected change | Only the hosts and workloads affected, then all claimed platforms. | Apple QoS/P-E/thermal observation; Linux affinity/cgroup/SMT/NUMA when relevant; Windows actual topology/CPU Sets/groups and foreground scheduling. Default scheduling is the control, not hard pinning. | 2–5 days plus owning soaks. Independent receipts on each claimed platform. Report frame p50/p95/p99/miss bursts, throughput and peak/retained memory; CPU utilization supports attribution only. |

```mermaid
flowchart TD
    A["Windows loading attribution"] --> C["One removable owner-local cost"]
    B["M1 pixels and GPU passes"] --> D["Graphics owner candidate"]
    C --> E["Complete user-flow and correctness gates"]
    D --> E
    E --> F{"Residual CPU dependency?"}
    F -->|Preparation| G["Bounded pipeline"]
    F -->|Independent trials| H["Warm reuse and budgeted processes"]
    F -->|Coarse native work| I["Owned inline boundary then tasks"]
    G --> J["Relevant platform qualification"]
    H --> J
    I --> J
    E -->|Meets budget| J
```

## Ambitious experiments and reuse

The [cards](../research/native-concurrency-2026-11-29/experiments.md) retain hypotheses, controls, costs, correctness oracles and stop criteria. This revision completed a **fully charged startup pre-admission diagnostic**: move the existing first library admission earlier inside the same measured parent, then repeat the identical operation sequence. It moved roughly 0.7 seconds out of the setup child while leaving that work paid in the parent; no complete-interval saving was established. It cannot isolate recurring mirrored-source scans from model packing, or reproduce exported-package admission. No guard is removed.

| Allocation | Experiment / competing control | Reopening condition |
| --- | --- | --- |
| First targeted experiment | Trace `set_field` internals; exact prepared-field reuse only if build/validation is the removable dominant cost | Same field/table bytes and invalidation, no aliasing, copy/validation charged, same final native state/events/tape and refusal/reset behavior; complete rendered-flow/hitch gate. No optimization implemented. |
| Secondary narrow experiment | Private empty-track call omission (~37.111 ms observed warm call), only if the target trace supports useful return | Preserve drawn/invalid-track validation, public setters and cancellation/reset. The call was not the measured warm leader; do not replace the field investigation by convenience. |
| Conditional practical lane | X06 inline bulk/metadata before worker packing; X05 fixed optional-work admission; X08 warm workers | Demonstrated removable meadow work, real overlap with misses, or launch-dominated real campaigns respectively. Equal useful work and eventual drain included. |
| Native opportunity | X01 callback closure, X03 binary64 SIMD, X04 two-root localization | Identified consumer; dominant pure leaf with enough cases; costly natural dual-root searches counted before winner selection. Published winners alone do not establish attempted work. |
| Existing renderer comparator | Existing separate-renderer switch before a custom render executor | Actual uncapped CPU/submission limit. Older RTX 3090 evidence reports 15–33% uncapped throughput, unchanged 120 FPS with VSync and worse Home p99. Current frame-phase splits reject separate-render mode: use compatible timestamps and complete-flow gates. |
| Future handoff controls | Sibling `bedee5a6` bounded SPSC mailbox/event stress and synthetic fleet scheduler | Reuse when P4/P5 earns a production consumer. The toy 4-state/64-work/two-participant row improved median only 1.028× while p95 rose 27.963→82.524 µs. Sanitizer stress had no positive mutant/model check and no actual session lifetime/reset. No production or platform qualification. |
| Named relocation problem | X07 GPU skyline | Current single-outstanding-worker path first; bounded CPU retention/deferred retirement comparison. GPU work may worsen an already GPU-limited case. |
| Parked | X09 exact-tick speculation; X10 delayed duplicates; independent physics clock; new executor | Explicit natural slack/ready-and-exact packet or coarse independently avoidable straggler evidence; F6 gate for a new clock. No automatic architecture project follows this investigation. |

Keep useful negative results. Native tasks, threads and separate processes remain options when their full capture, dispatch, copy, wait, merge and lifetime costs beat the equivalent work. Reuse the sibling [source and limits][sibling] without merging its alternative roadmap or synthetic runtime into main.

[loading]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/plans/loading-screen-responsiveness.md#L17-L43
[startup]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/main.gd#L1014-L1185
[effects]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/main.gd#L1224-L1312
[setters]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L2062-L2143
[refresh]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L793-L844
[soft]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L1416-L1427
[tour]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/research/god-test/2026-11-28-m1-native-tour.md
[scale-tool]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/tools/godtest/PERFORMANCE_TOUR.md#L231-L251
[scenery]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/scenery/scenery.gd#L394-L438
[batch]: https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/research/flight-test/run.py#L109-L155
[sibling]: https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/docs/research/native-kernel/multicore-engineering-part-2-2026-11-29.md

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
