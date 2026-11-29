# Multicore engineering research — 2026-11-29

Status: research proposal and isolated C++17 synthetic scheduling experiment. No production code, engine pin, solver laws, graphics defaults or admission gates changed. F6 (simulation-thread experiment), AFC-27 (companion planning), F0/F2 (frame attribution), NK, VQ and DT retain their existing ownership. This is a candidate for review, not a new approved track or qualification.

## Current OpenRC evidence and priority

Read [native roadmap](../../plans/native-kernel-roadmap.md), [optimization priorities](../../plans/optimization-priorities.md#frame-stalls-and-sustained-fps), [November 28 tour](../god-test/2026-11-28-m1-native-tour.md), [render-thread A/B](../visual-quality-implementation/VQ-07/graphics-ladder-2026-11-19/README.md#6-experiments) and [companion plan](../../plans/ai-flight-companions.md). The November 19 rendering experiment is particularly valuable: 294.6→341.4 FPS and 292.2→334.9 at 4K, 310.7→412.2 at 1080p windowed, but 120 Hz VSync unchanged, Home slightly worse, and no input-latency qualification. Current Godot separate renderer is not a production default. [auto_calibration.gd](../../../app/render/auto_calibration.gd) explicitly records a per-frame synchronous timing-read regression from about 320 to 19–73 FPS and throttles those reads to 50 ms in that mode. Repeat on the current source with no synchronous read in the critical path, matched resolution, frame queue depth, actual present timings and resize/particles/shutdown/recovery tests. Never infer GPU or displayed frame times from callback intervals.

The live native Windows tour measured 0.35–0.42 ms per physics tick; experimental M1 native source 0.53–0.66 ms with observers. M1 and PRIMIS flight GPU limited in the cited tests, Windows RTX 3090 CPU-limited in the earlier measured regime. Current package qualification differs from source. A separate simulation thread is chiefly a frame-pacing/input-timing and multi-aircraft scalability proposal, not a universal FPS fix.

[simulation.gd](../../../app/sim/simulation.gd) owns accepted state, checkpoints, rollback and ordered signals; [flight_session.gd](../../../app/sim/flight_session.gd) samples input and guards before the Simulation child, and commits contacts, failures and crash events before external observers. [main.gd](../../../app/main.gd) reads live session and sim state for interpolation, controls, smoke, lighting and audio. [nk_kernel.cpp](../../../research/native-kernel/src/nk_kernel.cpp) integrates eligible ticks but calls Godot Object/Callable and has mutable per-instance scratch. [nk_tick.hpp](../../../research/native-kernel/src/nk_tick.hpp) preserves RK4 operation order. [nk_math.hpp](../../../research/native-kernel/src/nk_math.hpp) deliberately enforces left-first scalar arithmetic via SSE2 or Apple ARM64 scalar assembly. No blanket fast-math, FP contraction, SIMD substitution, cross-architecture parity claim or removal of the GDScript specification is allowed.

[companion manager](../../../app/ai/companions/manager.gd) snapshots fleet at N, plans every agent before advancing any, then advances ready agents sequentially and publishes player-owned world damage afterward. [agent](../../../app/ai/companions/agent.gd) computes commands at every fourth tick or initially, calls session.prepare_external_tick and step_external_tick; these are active session methods, not safe worker jobs. This gives a natural deterministic barrier but does not make existing Nodes worker-safe.

## Quantitative model

* Physics deadline D = 1000/240 = 4.167 ms per accepted step. Use service-time and release-to-publication p50/p95/p99/p99.9, missed deadlines, input sample age and queue depth, not just mean duration. Wall time stays separate from simulation time. No skipped accepted ticks or reduced tick rate.
* Work/span model: W = sum of task durations; L = longest dependent path. T(P) >= max(W/P,L); the ideal work-stealing bound W/P + O(L) assumes a suitable computation, not a desktop real-time guarantee.
* Amdahl fixed-size model S(P) = 1/((1-f)+f/P). Add measured scheduling/synchronization H(P), cache contention and imbalance. A fleet example: 4 independent 0.4 ms steps = 1.6 ms serial; four equal workers plus 0.1–0.4 ms overhead = 0.5–0.8 ms only under those assumptions, not OpenRC evidence. Shared-world commits and observer costs are excluded.
* Single-vehicle main-thread budget: 240 × 0.35–0.42 ms = 84–101 ms/s on the measured Windows workload; recovering 60–80% would release 50–81 ms/s (5–8% of one main-thread second). At 60 FPS that is about 0.84–1.34 ms/frame; not an FPS multiplier. For a truly CPU-throughput-bound pipeline with no other limit and unchanged workload the illustrative speedup is roughly 1/(1-0.05) to 1/(1-0.08), or 5–9%; no gain guaranteed. GPU-bound mean FPS might not change.
* Roofline bound for kernels outside caches: P <= min(P_peak, bandwidth × arithmetic intensity); measure cache misses, cache-to-cache transfers, bytes copied and actual instructions. Independent double-precision SIMD lanes nominally 2 on SSE2/NEON, 4 on AVX2, 8 on AVX-512; not speedups. No packed replacement of nk::R without operation/NaN/FP environment parity; try presentation and independent offline samples first.
* Fixed-order reductions: parallel workers write stable indexed outputs. Reduce in original reference order, never completion order; even a reproducible but differently rounded sum is not the current reference. Event commit uses the existing semantic ordering/tie rules, not timestamps alone. Set/verify per-thread FP state, including MXCSR/FPCR, on each target.

## Isolated scheduling experiment

[Source](../../../research/native-kernel/multicore/fleet_jobs.cpp). It is a synthetic four-component nonlinear ODE integrated with RK4, not an aircraft, not nk_tick.hpp, not a Godot simulation, and not a real-time scheduler. It tests a persistent sleep/wake pool with static equal ranges, caller participation, disjoint 64-byte-aligned states and a per-batch completion barrier. No new dependency. The input starts deterministic; 24 warmup and 120 measured ticks per role, five alternating serial/parallel pairs per cell, 1/4/16/32 independent states, 1/16/64 derivative work repetitions, two/four participants including caller. All 120 paired final-state comparisons were byte-identical for the four doubles per state; this is same-binary synthetic parity only, not per-tick/event/replay or race-freedom proof. No clock pacing, input, scenery, graphics or energy measurement. No sanitizer campaign executed.

Local container host: AMD EPYC 9V74 (5 visible CPUs, cgroup CPU quota 4), GCC 14.2.0 Debian; build `g++ -std=c++17 -O3 -fno-fast-math -ffp-contract=off -pthread -Wall -Wextra -Werror fleet_jobs.cpp -o fleet_jobs`; run `./fleet_jobs > results.csv`. Source SHA-256 b172d909daa6fd5f832ef97fc7dc917b0f7ff51d849bf07b6d6e04f7a6d9f058. Git blob 8922420dcfbe515698adf0b45920239d8dc0bc5e. No target-host evidence. Container quota and scheduling noise matter.

Selected results: median of five run p50s and p95s, microseconds; speedup is median of paired p50 ratios. No independent confidence interval.

| States | Work | Participants | Serial p50 | Parallel p50 | Serial p95 | Parallel p95 | Speedup |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 2 | 0.100 | 12.929 | 0.110 | 16.304 | 0.008 |
| 4 | 64 | 2 | 27.482 | 26.730 | 27.963 | 82.524 | 1.028 |
| 16 | 64 | 2 | 109.835 | 68.623 | 124.087 | 140.972 | 1.601 |
| 32 | 64 | 2 | 219.751 | 125.468 | 260.431 | 189.826 | 1.759 |
| 4 | 64 | 4 | 27.481 | 33.420 | 27.541 | 46.850 | 0.822 |
| 16 | 64 | 4 | 109.845 | 54.081 | 130.166 | 83.946 | 2.031 |
| 32 | 64 | 4 | 219.730 | 84.587 | 249.084 | 109.734 | 2.598 |

The most useful conclusion: small jobs lose and median gains can hide worse tails. Estimate the break-even using measured H and useful work, not the number of logical CPUs. Current probe always wakes all participants, even for one state; that is an intentional unfavorable control, not a production policy. Improve the next harness with per-tick digest, deliberate event ordering, dynamic work imbalance, repeated cold/warm cases, queued work and synthetic main-thread stalls. A source-header materialization attempt was unavailable, so this experiment uses an explicitly synthetic ODE rather than claiming the actual kernel ran.

## Candidate implementation sequence (review before production changes)

| Candidate | Work and ownership | Acceptance / stop |
|---|---|---|
| F0/F2 | Add optional coarse C++ trace scopes and per-thread CPU/activity counters to GOD TEST. Record wake latency, wait time, commit time, async GPU timestamps, input-to-accepted-tick, accepted-tick-to-present, queue length, thermals and energy when available. Prefer existing instruments first; Tracy as opt-in research only. | Matched 5 paired runs per cell, 3 long soaks for promoted target; instrumentation overhead control. |
| VQ/GDU | Requalify separate render-thread experiment with async timing mailbox, no readback/getter sync per frame, lifecycle, resize, smoke, renderer fallback. | No extra frame of latency without explicit review; p95/p99, actual presents, device reset and package parity; no default until qualified. |
| AFC-27a | Extract detached AI command planning with per-agent private persistent state; copy read-only fleet observation once, compute indexed outputs on a bounded pool, commit in current slot order. No scene objects/active sessions in jobs; compare serial vs parallel commands. | 0/1/3/7/15/31 AI research cases, admission and pilot parity; reject small workloads or tails that worsen. Actual supported count is whatever existing fleet gates qualify. |
| AFC-27b/NK | Detach independent per-aircraft stage/integration data: one prepared immutable model/weather/world snapshot and exclusive scratch/state per vehicle. Begin offscreen with no shared interactions, then existing common-tick barrier and world-damage ordering. The main thread commits candidates exactly as today; a worker failure refuses before commit. | Actual native header/solver tests, exact per-tick/event/input logs at 1/2/4/8 workers; no concurrent active Nodes or shared kernel instance. |
| F6-a | Split accepted simulation snapshot from live Node readers: coherent previous/current pair, generation/tick/config/backend IDs, accepted input/time, pose/aux/continuous/loads, contacts, failure and pause metadata. Keep Simulation's authoritative commit on existing thread at this stage. UI commands and observers use explicit handoff. | No reads of mutable state during worker execution; bit-identical replay, checkpoints, faults, reset/restart/rewind/aircraft and weather changes. |
| F6-b | Optional dedicated 240 Hz worker research only after ownership review. Absolute monotonic deadlines; sleeping wait; no real-time OS priority, busy spin, per-frame thread creation, or unbounded catch-up. Command queue timestamped at input boundary, replay consumes exact per-tick input tape. Quiesce/acknowledge before reset or destruction, increment generation; no stale publication. Main-thread input sampling must be treated separately: stalled UI may leave held inputs, and independent radio polling requires platform-qualified implementation. | Follow F6 gate; independent clock changes live sampling policy and must be accepted, not silently promoted. Test 20/50/100 ms injected render stalls, real-radio disconnect/focus/failsafe and no loss of exact deterministic input tape; compare event ordering and state. |
| SM/VQ | Prepare smoke emitter/wind/sky/vegetation numeric buffers and visibility over immutable snapshots, batch uploads on owning thread, GPU-only cosmetic work where useful. Reuse existing MultiMesh/batching and NK-8c; do not re-implement. | Profile CPU vs GPU and disabled effects; no changes to visual schedules or flight physics; captures/readability review. |
| NK SIMD | Inspect compiler remarks and cache counters. Start with nonauthoritative transform/terrain batches or offline independent aircraft/stations. Compare scalar/SSE2/AVX2/NEON with feature dispatch, no machine-specific global flags. Only if full math oracle accepts can it accelerate authoritative physics. | Exact ordered reduction/FP controls, old hardware fallback, actual whole-workload A/B. |

### Snapshot and queue design

Do not implement a naïve atomic pointer flip into a buffer that the producer can overwrite while the consumer reads it. Prototype a preallocated latest-value handoff with explicit slot ownership (e.g. a short mutex-protected copy first, or a reviewed SPSC triple buffer with safe reclamation). Separate continuous pose snapshots, where an old visual value may be superseded, from authoritative ordered commands/events/recording, where dropping is forbidden. Bound each queue; on overflow, visible pause/fault/refusal at a defined boundary rather than silent loss or unbounded memory. Present both interpolation endpoints from one generation and a coherent simulation clock, not Godot's interpolation fraction once an independent clock is selected. Do not wait for workers from the ordinary render callback unless its dependency requires an accepted barrier. Use one shared compute budget, not a full worker pool for every subsystem. Work stealing is optional only if static partition/load imbalance is measured.

### Hardware research matrix

| Target | Initial experimental budget (not product setting) | Priorities |
|---|---|---|
| Older dual/quad-core x86-64 | Serial plus 1 worker; compare 2 participants, leave headroom where practical | SSE2 baseline; no AVX2 requirement for new probe; no oversubscription; GPU fallback; latency and memory. Existing support boundary remains authoritative. |
| PRIMIS/Intel UHD 630, and i5-10500 Linux/Windows | Compare serial/2/3/4 workers under actual CPU allocation (not host nominal count); AVX2 if admitted | GPU and shared memory first; measure catch-up/real-time, memory pressure. PRIMIS fleet plan names different physical host; use the actual logged CPU identity per run. |
| Ryzen 5900X / RTX 3090 | 1/2/4/6/8 participants, compare physical-core vs SMT use, avoid default affinity | Render pipeline overlap and p99; test cross-CCD effects and cache-to-cache before binding. Balanced power plan baseline. |
| Modern Intel hybrid CPU | Reserve critical-thread service; normal worker priority, low background QoS; compare small P-core budget vs OS default | Enumerate topology and let OS schedule; avoid hard pinning. E-cores for background where measurements justify; do not block physics behind long background jobs. |
| Apple M1/M-series | Compare serial/2/3/4 workers, QoS hints, native ARM64 NEON candidates | GPU-bound and shared power/bandwidth; sleep workers, no busy waits, monitor sustained thermals and memory. No FPS or battery promise. |
| Modern AMD Zen / X3D, many-core workstations | Sweep 2/4/8+ only when fleet work exists; dynamic batching | Cache topology, SMT, power, weak scaling; compare actual p95/p99 and joules where instrumented. |

Suggested diagnostics: Tracy CPU zones/locks/context switches; Windows ETW/WPA and PresentMon; Linux perf stat/record/c2c; Apple Instruments Time Profiler/System Trace/Metal; Clang TSan on separately instrumented research kernels with positive race control. Do not measure performance with sanitizer builds. Verify native math on actual target toolchains; never promote on container evidence. Retain source/config/backend/tick and renderer identity, repeat order, percentile method and raw evidence location under existing conventions.

## External research register (30 distinct sources, reviewed 2026-11-29)

Papers and technical proceedings:
1. Amdahl (1967), [Validity of the single processor approach](https://doi.org/10.1145/1465482.1465560) — fixed-size scaling limit.
2. Gustafson (1988), [Reevaluating Amdahl's law](https://doi.org/10.1145/42411.42415) — scaled workload/fleet.
3. Blumofe & Leiserson (1999), [Scheduling multithreaded computations by work stealing](https://doi.org/10.1145/324133.324234) — work/span bound and task dependency.
4. Williams, Waterman & Patterson (2009), [Roofline](https://doi.org/10.1145/1498765.1498785) — arithmetic intensity/bandwidth.
5. Drepper (2007), [What every programmer should know about memory](https://gwern.net/doc/cs/hardware/2007-drepper.pdf) — cache locality, historical technical monograph.
6. Huang et al. (2022), [Taskflow, IEEE TPDS](https://doi.org/10.1109/TPDS.2021.3104255) — task-graph scheduler; candidate reference not dependency.
7. [oneTBB task scheduler](https://uxlfoundation.github.io/oneTBB/main/specification/source/task_scheduler.html) — persistent task workers; avoid long blocking tasks.
8. Collange et al. (2015), [Numerical reproducibility for parallel reduction](https://doi.org/10.1016/j.parco.2015.09.001) — reproducible reduction vs original operation order.
9. Lions et al. (2001), [Parareal](https://doi.org/10.1016/S0764-4442(00)01793-6) — parallel in time; offline research only, not a drop-in RK4 replacement.
10. Chase & Lev (2005), [Dynamic circular work-stealing deque](https://doi.org/10.1145/1073970.1073974) — scheduler design reference.
11. [Jolt Physics architecture](https://github.com/jrouwe/JoltPhysics/blob/master/Docs/Architecture.md) — deterministic job dependencies, sorted event results.
12. [PhysX 5.7 threading](https://nvidia-omniverse.github.io/PhysX/physx/5.7.0/docs/Threading.html) — job latency and contention.
13. Catto (2024), [Box2D determinism](https://box2d.org/posts/2024/08/determinism/) — stable results/events independent of worker completion order; distinguish rollback.
14. Gyrling (2015), [Parallelizing Naughty Dog engine using fibers](https://www.gdcvault.com/play/1022186/Parallelizing-the-Naughty-Dog-Engine) — GDC production case; no fiber dependency initially.
15. Machado et al. (2026), [Evaluation of thread scalability and compiler optimization in Unity Jobs](https://doi.org/10.1109/ACCESS.2026.3651527) — batch-size/thread-count effects and small-workload losses, not OpenRC speedup.
16. Regragui et al. (2022), [SimSGamE](https://doi.org/10.21105/joss.04592) — reproducible game scheduling simulator.
17. Pinciroli et al. (2012), [ARGoS modular parallel robot simulator](https://doi.org/10.1007/s11721-012-0072-5) — multiple independent physics partitions.
18. [JSBSim reference manual](https://jsbsim-team.github.io/jsbsim-reference-manual/preface/) — independent 6DoF model and visuals; not proof of its threading.
19. [Godot thread-safe APIs](https://docs.godotengine.org/en/latest/tutorials/performance/thread_safe_apis.html) — active scene tree restrictions; [pool API](https://docs.godotengine.org/en/stable/classes/class_workerthreadpool.html) — grain size and cleanup.
20. [Khronos Vulkan threaded recording sample](https://github.com/KhronosGroup/Vulkan-Samples/blob/main/samples/performance/command_buffer_usage/README.adoc) — host-side scaling only; Godot renderer owner.
21. Pharr & Mark (2012), [ISPC SPMD compiler](https://ispc.github.io/papers/ispc_inpar_2012.pdf) — SIMD across independent lanes.
22. [LLVM vectorizers](https://llvm.org/docs/Vectorizers.html) — optimization remarks; reduction reassociation hazard.
23. [Google Highway](https://github.com/google/highway) — portable SIMD runtime feature dispatch; evaluate only when justified.
24. [Intel hybrid game developer guide](https://www.intel.com/content/www/us/en/developer/articles/guide/12th-gen-intel-core-processor-gamedev-guide.html) — topology, task priority, overthreading.
25. [AMD Ryzen performance guide](https://gpuopen.com/learn/ryzen-performance/) — cache, SMT, pool scaling.
26. [Apple Silicon tuning](https://developer.apple.com/documentation/apple-silicon/tuning-your-code-s-performance-for-apple-silicon/) — QoS, dynamic distribution, avoid spinning.
27. [Boost.Lockfree](https://www.boost.org/doc/libs/develop/doc/html/lockfree.html) — bounded SPSC queues/value ownership; not a mandate to add Boost.
28. [Linux false sharing](https://www.kernel.org/doc/html/next/kernel-hacking/false-sharing.html) — perf c2c for measured interference.
29. [Tracy profiler](https://github.com/egorodet/Tracy) — CPU/GPU timeline instrumentation.
30. [Clang ThreadSanitizer](https://clang.llvm.org/docs/ThreadSanitizer.html) — race detection; incomplete coverage of uninstrumented engine.

Supplementary community evidence, not benchmark qualification: [Godot C# multithreading experiment](https://www.reddit.com/r/godot/comments/1sz7ike/c_multithreading_experiment/) (arrays + main-thread MultiMesh); [data-oriented GDExtension experiment](https://www.reddit.com/r/godot/comments/1v0qs26/50_000_units_with_collision_100_000_units_without/) (SoA and custom solver); [counterexample where threading slowed node updates](https://www.reddit.com/r/godot/comments/1gjarih); [job dependency discussion](https://www.reddit.com/r/gameenginedevs/comments/1qmzr2k/how_do_multithreaded_game_engines_synchronize/). Current upstream [separate rendering proposal](https://github.com/godotengine/godot-proposals/issues/14578) is a proposal, not a shipped stability guarantee. Source dates differ because foundational papers remain relevant; current engine and hardware documentation must be rechecked against OpenRC's pinned build.

## Explicit non-goals

No full engine rewrite, new physics model, approximate aero, new flight integrator, global fast-math, reduced control rate, broad scene-tree threading, mandatory third-party library, universal AVX-512, unconditional per-aircraft threads, dropped events, changed log/replay identity or production default. No claim that extra cores, a different renderer, or a synthetic 2.6× job speedup translates directly to FPS. Review and measure one candidate at a time.
