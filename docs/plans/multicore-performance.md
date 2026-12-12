# Multicore performance in OpenRC Simulator

**Start with two player actions: keeping a flight on time and reaching the first accepted flight input from Home.** At the same source revision and pinned engine version, trace an admitted native fixed-wing flight on PRIMIS and on the Windows workstation. Establish which thread the player is waiting for. The first rendering experiment is to overlap render submission with main-thread work on the next frame on a demonstrably CPU-limited route. The first loading experiment is to shorten the longest indivisible stage in a packaged Home → Fly. The first physics-related experiment is independent companion command planning, conditional on a measured cost at an admitted count. Each can succeed independently. Moving the 240 Hz clock is the last, separately gated option. [Project priorities](../../ROADMAP.md#performance-and-desktop-delivery) · [Full-workload acceptance](global-performance-visual-quality.md)

This is an implementation plan against local `main` at `af09869ff` with Godot 4.8-beta2, reviewed on 12 December 2026. The phase numbers sequence experiments. F0–F6, UI-34c / DT-11a, VQ, AFC and NK retain their existing owners and acceptance gates. The measurements below belong to their cited builds. Performance on this revision still needs measurement.

## What transfers from the external research

The primary branch, credited in Git to Giuseppe Rojas, is `research/advanced-multicore-performance-2026-11-29` at `bedee5a6b`. It includes the earlier `research/multicore-engineering-2026-11-29` at `ec4121705` and adds a second study and executable snapshot experiment. The complementary `research/native-concurrency-2026-11-29` at `b37d8114e` followed real OpenRC paths and recorded where proposed optimizations lost. The December review on main documents subsequent implementations. Read the first two studies for the scheduling and ownership designs and the third for the measured controls. [Part I and fleet experiment][part1] · [Part II and evidence register][part2] · [Native concurrency plan and experiments][nc] · [December reconciliation](../research/optimization-roi-review-2026-12-04.md)

| Finding from the research | Decision for this repository |
| --- | --- |
| The synthetic RK4 comparison used a persistent pool on an x86-64 container with a four-CPU quota. Four heavy states on two participants took 27.48 → 26.73 µs at p50 but 27.96 → 82.52 µs at p95. At 32 heavy states, four participants reduced p50 from 219.73 to 84.59 µs. | Keep the serial arm and measure the crossover in the actual workload. One aircraft has dependent RK stages. Independent aircraft, scenarios or visual batches can supply enough work to amortize dispatch. Use a rendered fleet trial to qualify FPS and population. [Fleet results][fleet] |
| A second probe ran the real native helicopter inflow header on synthetic inputs. At 64 rows, inline p50 was 20.45 µs vs 36.51 µs with two workers. At 512 rows, four workers in chunks of eight reduced p50 from 162.71 to 92.84 µs. Eight workers with the same chunks had a 489.56 µs p99 in 200 samples. | Charge packing, queue delay, validation and commit to the comparison. Increase workers only while the deadline tail improves. The samples describe this header and host only. [Header probe and controls][header] |
| A standalone single-producer/single-consumer mailbox carried supersedable visual states alongside a bounded FIFO. Optimized, ASan/UBSan and TSan builds each delivered one million ordered synthetic events and the final snapshot. | Reuse the distinction between a picture and an obligation. Use a short locked copy as the first implementation. Real input, reset, consumer destruction, crash-event visibility and in-flight saturation remain integration tests. [Handoff source and results][handoff] |
| A source-order tree search cut stock loader medians by 53–54% and lost 24–30% when the same trees were shuffled. A three-hull copy change saved 1.52% against 3.99% baseline-to-baseline (A/A) variation at p90. Including preparation made the text variant 0.13% slower. | Reject those implementations. Keep adverse input permutations, A/A controls and the enclosing player action in every comparison. The source-editor scan of roughly 80 ms was bypassed by Windows/Linux release templates in the measured revision. Trace the package itself. [Scenery experiment][scenery] · [Copy experiment][copy] · [Field attribution][field] |
| The compact Home read reduced a cached 10,000-flight data query from 156.050 to 0.023 ms in hosted tests. Revalidating the ledger on each page made time through the first page about 42% worse. | Home already uses `summary()` for pilot and aircraft. Statistics already guards its initial refresh and defers sorting. A December trial shifted the stall to first expansion. Any further work must improve opening **and** use of history at the required scale, preserving unavailable, active-flight and deletion states. [Branch measurements][latency] · [Home caller](../../app/ui/home.gd) · [Current Statistics results](../FLIGHT-STATISTICS.md) · [December trial](../research/menu-investigations/2026-12-12-menu-performance/README.md) |
| A historical Windows RTX 3090 trial of a separate render thread gained 33% uncapped in one windowed 1080p flight, and 15–16% in two 4K cases. The 120 Hz capped case stayed at 120 FPS. Home p99 rose from 18.7 to 27.6 ms. A subsequent soak found a finalization error and two leaked objects on every Separate exit. | Repeat the CPU-limited flight, GPU-limited Home and clean-exit controls on the actual pin. `auto_calibration.gd` already throttles synchronous timing reads in Separate mode. Establish input latency, pacing and package shutdown before proposing any default. [Flight and Home pairs](../research/visual-quality-implementation/VQ-07/graphics-ladder-2026-11-19/README.md#6-experiments) · [Soak and timing repair](../research/visual-quality-implementation/VQ-07/ladder-analysis-2026-11-19/README.md) |

## Phase 0 · Find the missed deadline (F0/F1/F2, VQ-01c)

### 0.1 Reproduce real workloads

Freeze commit, dirty-input identity, pinned Godot build, native binary and *observed* backend, renderer/driver, physical CPU and allowed CPU set/quota, power policy and background processes. Match field, sky, aircraft, tape or actions, camera, quality, audio, cap, VSync and cache state. Start with the Stik, Avanti and Corsair performance tour. Add rolling and hull contact to the airborne circuit, and a separate real-radio case for input. Compare cold Home → immediate Fly with Home → five-second dwell → Fly and a warm return. Keep normal sound processing active. The December 11 PRIMIS screen found a gain on Classic sky and little change on clear sky. Its single runs and unavailable GPU utilization leave qualification open. [Tour and host admission](../../tools/godtest/PERFORMANCE_TOUR.md) · [PRIMIS A/B](../research/god-test/2026-12-11-primis-tour-ab.md) · [Home/Fly probe](../../research/performance/loading_probe.gd)

### 0.2 Locate the wait

Reuse frame phases, complete-session timing and GOD TEST before adding probes. Correlate frame ID, accepted tick and wall time with input sampling, simulation self time, synchronous observers, main/render CPU submission, GPU service when available, and waits between iterations.

The Home/Fly probe now records the installed session backend per cycle. Enable `--trace-sound` and `--observe-collision-cache` for attribution, then repeat without them for timing. Two headless staged Home → Fly → Home cycles exercise the observations. Packaged first-draw and first-input timing still need a rendered run. [Probe procedure and field definitions](../../research/performance/README.md#homefly-loading-and-lake-geometry)

For jobs record enqueue, actual start, completion, install, bytes and queue high-water mark. For audio record skips and queue depth. For loading record first visible feedback, first usable controls, first uncovered draw, first accepted input and return. Measure observer off/on. A slow frame followed by extra catch-up ticks makes the first slow frame the place to investigate. Bracket splits in `frame_phases.gd` are invalid in Separate mode. Use an OS trace with presentation timestamps there and label unavailable channels. [Frame brackets](../../app/render/frame_phases.gd) · [Session timing](../../research/performance/README.md) · [Stutter diagnostics](stutter-diagnostics.md)

### 0.3 Select one change

Start with A/A repeatability, then the same-host alternating A/B and B/A protocol. Use at least five pairs for a multicore promotion, at least 10 s warmup and 60 s of steady flight per arm. Keep five fresh-process pairs and five warm repetitions for loading. Compare per-run p50/p95/p99, deadline misses and consecutive missed frames, 1% lows, sim/wall, CPU per wall second, memory and audio skips. Report p99.9 only with sufficient samples.

Use run pairs as independent observations. Advance a change when it improves the affected **complete workload by ≥5% beyond paired variation**, or removes a named reproducible hitch or memory defect. For a 60 Hz flight the project targets loop p95 ≤18 ms, p99 ≤25 ms and unpaused sim/wall 0.99–1.01. The 4.167 ms tick period and Gate P's 500 µs p95 of 120-tick batch averages answer different questions. Keep individual worst ticks. [Measurement and budgets](global-performance-visual-quality.md) · [Gate P method](../research/simulation-state/Gate-P/README.md)

## Phase 1 · Recover main-thread time from loading and background work (UI-34c / DT-11a, F5)

### 1.1 Work on the package's longest stage

Profile Checking flight on first entry, Preparing contacts on repeats, then crash-director setup inside Preparing sound. Time cold/hit collision acquire, installation into the session and first use separately. Split queue wait from execution, attach, first draw and a possible join when Home leaves. Existing owners already overlap selected preview resources, a dedicated ordinary scene load and a private trim solve. Reuse their validated outputs and invalidation rules. Compare removing duplicate work, a staged main-thread build and one detached preparation job on the *same* route.

Helicopter, ground and multirotor launches from Home already stage field construction. Use the existing cancel-at-Field-trees fixture as a control when changing shared loading code. Keep the quad’s camera-local trees and the focus/hold state of a partially built activity. On the fixed-wing route, measure time *inside* the existing checkpoints before adding a worker. [Activity routing](../../app/app_root.gd) · [Staged field builder](../../app/render/field.gd)

The current targets are usable Home within 5 s cold or 3 s warm and interactive Fly within 2 s. Check cancel → retry, change aircraft or field mid-load, focus loss, quit while busy, and 20 transitions for retained objects and bytes. [Loading contract](home-to-flight-loading.md) · [Current scene loader](../../app/ui/flight_scene_load.gd) · [Home preparation](../../app/ui/home_flight_preparation.gd) · [Menu performance](menu-performance.md)

### 1.2 Establish where each tree is before optimizing scenery

Implemented in `a0dce9bb7`. Scenery placements are world coordinates and field trees are pilot-relative. The validator now subtracts the pilot origin before computing clearance. The regression compares placements with the installed trunk at zero, positive, negative and far fractional offsets and checks one millimetre either side of the clearance boundary. The stock collision-world byte digest and first-refusal order are preserved. [Scenery regression](../../app/tests/test_scenery_loader.gd) · [Cache and world identity check](../../app/tests/test_collision_world_cache.gd)

Then, only if collision setup dominates the package trace, compare the existing scan with a bounded spatial index on stock, shuffled, dense, sparse and small fields. Include build, lookup, memory and fallback.

For a model-build bottleneck, a separate candidate is to precompute Timber's existing material-free repair templates with content/transform/LOD keys, a stale-data fallback and per-instance materials. Time a fresh-process model build through its first correct draw. [Validator](../../app/scenery/scenery_loader.gd) · [Collision owner](../../app/scenery/collision_world.gd) · [Coordinate fixture and adverse inputs][scenery] · [Timber template owner](../../app/aircraft/timber_visual_details.gd)

### 1.3 Limit competition between background jobs

Instrument existing skyline, ambience, preview, trim, valuation/archive, statistics and trace workers before adding another pool. If their runnable intervals overlap a missed deadline, compare the present policy with zero, one and two *optional CPU jobs* at a time. Bound pending jobs and bytes. Coalesce preview requests to the latest selection, poll completion across frames, validate the generation on install and reclaim every completed or abandoned job. Leave required audio refill, durability and active user requests able to progress. Never block the UI on a worker that needs the main loop.

Keep Godot's pool for coarse detached computation, dedicated threads for a justified blocking or deadline-specific owner, and scene-tree/GPU resource installation on its existing owner. Every pool task needs a terminal wait by its lifetime owner. Revert a cap that moves the stall to first use, starves audio, or makes shutdown unbounded. [Skyline](../../app/render/sun/skyline.gd) · [Glow audio pump](../../app/audio/glow_audio_pump.gd) · [Incident jobs](../../app/economy/incident.gd) · [Pinned pool API][pool] · [Godot thread-safe APIs][threadsafe]

### 1.4 Use the current recording path as the control

The fixed-wing ORFL writer already spreads row encoding and hashing across the block. On the development VM, a block tick fell from 3.3–4.0 ms to 0.34–0.49 ms and the buffered flush cost under 10 µs. Time recording on/off on the affected storage, including event bursts, pause and stop. Only a residual attributed write hitch warrants a single ordered writer. Bound queued bytes, preserve accepted rows, hash chain, packet order, footer, error reporting and recoverable prefix. Acknowledge a clean stop only after the footer write and OS-buffered flush succeed. Preserve the existing recovery and write-failure reporting. The trace and Statistics writers already have their own lifetimes. [ORFL implementation](../../app/sim/flight_log.gd) · [Durability and measured costs](../FLIGHT-LOGGING.md#durability-cost-and-limits) · [Trace writer](../../app/sim/trace_chunk_store.gd)

## Phase 2 · Overlap rendering where submission limits the frame (VQ / GDU, F2/F3)

### 2.1 Requalify Safe vs Separate

Start on the Windows CPU-limited flight identified in Phase 0. Use two otherwise identical builds/settings, the intended cap and an uncapped control, then GPU-limited Home. Inventory synchronous `RenderingServer` getters in calibration, diagnostics and the measurement tool. Prefer delayed, frame-tagged timing samples with bounded outstanding IDs if a remaining getter serializes the pipeline. Distinguish a missing or late sample from zero. Repeat with diagnostics off.

GOD TEST now accepts explicit `--render-thread safe` and `--render-thread separate`. The calibration and frame-phase observer check the running rendering server from the main thread. Both experimental arms suppress synchronous viewport timing in the driver and bridge and omit first-flight automatic calibration. The report checks actual mode and zero viewport polls. A Linux software-rendered Home/Fly attempt before that suppression recorded 764 viewport CPU reads and 764 GPU reads from the driver plus 145 GPU reads from the bridge that Godot flagged for synchronization. That process exited before its final report. Use the controlled arms for the hardware comparison and measure ordinary first-flight calibration separately. [Comparison protocol](../../tools/godtest/PERFORMANCE_TOUR.md) · [Pinned engine implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.h)

Check input-to-present on the same physical radio and display alongside throughput. Keep separate results for recording, first-use shader compilation, restart, resizing, alt-tab, particles/impact, repeated Home and clean shutdown with pipeline-cache persistence. Retain the existing thread model whenever a target loses responsiveness or reproducibly fails teardown. [Calibration](../../app/render/auto_calibration.gd) · [Thread-model evidence](../research/visual-quality-implementation/VQ-07/ladder-analysis-2026-11-19/README.md) · [Physical latency procedure](../../research/radio-latency/README.md)

### 2.2 Split only a measured CPU preparation stage

One stock field walk now queries uniforms once per distinct shader. On the development VM, ten alternating pairs reduced median haze-material collection time from 13.27 to 6.19 ms in Safe and from 25.00 to 8.94 ms in Separate. The five material identities and their order matched on every walk. Measure the whole packaged transition before attributing a loading or FPS gain to this change. [Field experiment and physical render-thread checks](../research/god-test/2026-12-12-multicore-render-thread.md)

The stock Ugly Stik now loads its film normal map from a generated resource. This removes a synchronous 1024 × 1024 preparation job from the first model build. On Megatron the median paired model-build saving was 10.47% in Safe and 18.56% in Separate across five fresh-process pairs per mode. All pixels and mip levels matched the source recipe. Use the packaged Home-to-Fly route to measure how much of this saving reaches the player. [Paired samples and asset identity](../research/god-test/2026-12-12-multicore-render-thread.md#first-use-ugly-stik-covering)

For example, capture camera and field revisions on the main thread, compute one skyline/visibility or instance-buffer batch into private contiguous storage, then submit to the existing renderer after checking the revision. Compare existing batching, less work, and parallel preparation with copy/upload time included. The skyline already performs worker arithmetic. Reuse existing spatial sectors and MultiMeshes. Keep physics independent of visibility, draw order and worker count.

For cold scenery preparation, compare one bulk buffer or an offline build with extra workers. The December runway-meadow change already prunes work at Low and Balanced. For a first-Home aircraft lighting stall, time the actual preview fit before trialling a generated layout with exact model, pose and lighting identity. Later selection already has a geometry worker. Preserve live anchors, skins, crash attachments and moving views. [Meadow measurement](../research/visual-quality-implementation/grass-quality/evidence/2026-12-12-runway-meadow.json) · [Preview geometry](../../app/ui/home_preview_geometry.gd) · [Light layout owner](../../app/render/world/aircraft_lights.gd)

For first-use stalls warm the actual renderer, viewport format, MSAA and effect behind loading feedback. A GPU-limited UHD 630 or Retina case goes to the graphics owner for pass attribution, with the same pixels and moving-aircraft visibility. [1080p graphics work](../../GRAPHICS-PERFORMANCE-1080P.md) · [Graphics experiments](../tools/graphics.md#native-performance-experiments) · [Apple qualification](apple-silicon-performance.md)

## Phase 3 · Use spare cores for independent aircraft work (AFC-24/25/27, NK)

### 3.1 Measure the cost of each admitted companion

Run zero, one, two and three companions in the supported Club/Stik circuit. Verify admission, actual active counts, player and per-agent backend, then measure observation, planning, advance, world publication and presentation separately. Planning runs on the first command and every fourth tick. Each agent currently creates a separate session with the reference default. The player can have a different backend. Compare paired whole-frame and fleet-tick tails on planning and held-command ticks. AFC targets p95 ≤2 ms and p99 ≤3 ms for the complete fleet tick on the named host. Exercise all-visible and offscreen, avoidance, crash and removal. Earlier Windows measurements at 720p on Godot 4.7.2 missed frame budgets at two and three in one workload. Repeat on the pinned engine at the display target.

If solver advance dominates, price an admitted **serial** native companion evaluator and its qualification cost before detaching integration. [Companion architecture](../COMPANION-ARCHITECTURE.md) · [Agent setup](../../app/ai/companions/agent.gd) · [Historical count screen](../research/ai-companions/AFC-00-R4/README.md) · [AFC gates](ai-flight-companions.md)

### 3.2 Pilot detached command planning

The manager takes observations at player tick N before the step. Only after the player accepts that step does it plan every ready agent, then advance them and distribute player-owned scenery damage. Extract just the expensive part of `pilot.command` into a function of tick N, the common traffic snapshot, the agent's observation, its private pilot memory and immutable configuration for that slot. Bind the configuration to the admitted sources, field, trim, roster and seed so the circuit geometry, target speed and hold deadlines match the serial controller. Invalidate it when the generation changes. Return proposed commands **and next pilot memory** per slot. Keep session calls, refusals and ordered installation on the owner.

Compare original, detached inline, one dispatched job, then a bounded group with static ranges and disjoint outputs. Charge the slowest worker, copying and the required barrier. Test shuffled completion, stalled workers, a rejected player step, agent removal during callbacks and a changed generation. Require identical commands, pilot memory, per-tick states, refusals, world events and replayable per-aircraft logs across worker counts. Compare fleet decisions directly alongside the fixed-roster capture. Preserve the Off path and renew affected source-bound profiles with evidence. [Manager](../../app/ai/companions/manager.gd) · [Pilot](../../app/ai/companions/pilot.gd) · [Admitted behavior and recording](../AI-FLIGHT-COMPANIONS.md)

### 3.3 Scale only a useful batch

For a measured independent native workload, share read-only prepared model/world inputs by identity. Give each vehicle its own float64 state, RNG and preallocated scratch. Inventory every callback and mutable cache before invoking C++ on a worker. `NkKernel` can call back into Godot. Extract and compare an inline value-in/value-out slice first. Try fixed ranges with one, two and four participants within the host budget, then larger counts only in a research harness. A first-order bound is `ceil(jobs / participants) × cost per equal job + dispatch + barrier + serial commit`. Measure imbalance and memory traffic. For a native batch, apply NK's admission threshold of about 10 µs per tick, 40 µs per 60 Hz frame, or one attributable frame cost of at least 2 ms. Try work stealing only if static imbalance dominates.

For SIMD, try independent homogeneous cases with indexed outputs and the original arithmetic/reduction order, strict FP settings, scalar fallback and a per-target oracle. [Native admission](native-kernel-roadmap.md#admission-rule) · [Kernel bridge](../../research/native-kernel/src/nk_kernel.cpp) · [Numerical checks](../tools/physics.md#numerical-change-checks)

For offline flight tests, the current runner already launches fresh aircraft processes in parallel. Compare fresh serial, the existing fresh parallel runner, warm serial and warm parallel. Match CPU and memory budgets and enforce private checkpoints, per-case output equality and a deterministic merge. Measure completed equivalent cases per wall hour, including startup, IPC, reset, retries and memory. The branch's Linux pipe test reached a 2.38 ms worst round trip for 64 KiB each way, before simulator serialization or useful work. Batch complete cases when comparing a process boundary. [Flight-test runner](../../research/flight-test/run.py) · [Transport probe][ipc] · [Branch experiment cards][cards]

## Phase 4 · Consider a separate simulation clock only at the F6 gate

### 4.1 Prove the need

Reopen F6 only if measured F1/F2 repairs leave a PRIMIS-class host below real time and a trace shows that moving simulation work can recover the missed deadline. Obtain owner review of input cutoff, commit, publication, fault and pause semantics before a prototype. The current `Simulation` advances one installed model at 240 Hz with a maximum of 12 catch-up steps per rendered frame. It alone owns commit, checkpoints and rollback. Successive steps and RK4 stages depend on earlier results. Godot process thread groups still follow frame scheduling. [Roadmap gate](../../ROADMAP.md#performance-and-desktop-delivery) · [Simulation transaction](../../app/sim/simulation.gd) · [Session and input owner](../../app/sim/flight_session.gd)

### 4.2 Prove the handoff under the existing clock

Publish one detached pair of previous/current *accepted* states, tick/time, generation, input sequence and backend/config identity. Render may supersede an old pair. Commands, events and recorder rows require ordered lossless delivery. Reserve space for mandatory publications before accepting a tick, or pause/refuse at the last accepted boundary when a bounded queue is full. A visible endpoint must respect its required event publications. Start with a bounded mutex-protected copy. A lock-free alternative must justify its cost and prove slot lifetime, including a slow consumer.

Exercise full/empty/wrap, reset/restore mid-read, fault, cancel, pause and shutdown. Quiesce and acknowledge the old generation before reuse or destruction. Require a failing race or protocol mutation as a test control, a bounded memory-model check for a new atomic protocol and sanitizer coverage on the relevant architectures. [Standalone prototype][handoff] · [Backend and rollback policy](../STACK.md#native-backend-policy)

### 4.3 Prototype the clock in isolation

One owner sleeps to absolute monotonic deadlines derived from an epoch and integer tick number. Define bounded catch-up and a visible overrun/refusal policy. Maintain the accepted step length. Define exactly which timestamped input the next tick consumes when rendering stalls, the radio disconnects or focus is lost. If input polling remains on the UI thread, measure how long a held sample ages during a stall. Independent radio polling would need its own device qualification. Interpolate the coherent pair against the simulation clock.

Inject 20, 50 and 100 ms render stalls. Compare input age, release-to-commit tails, sim/wall and output latency with the original driver. Verify actual radio, failsafe, restore, event ordering, fault rollback, strict native/reference parity and complete exact replay on each matching recorded backend. On rejection, verify the last accepted state and tick are intact and only the specified fault notifications fire. Keep the original driver selectable until the complete motivating product route passes. [Input qualification](controller-support.md) · [Flight-log identity and replay](../FLIGHT-LOGGING.md) · [Backend qualification](../../research/native-kernel/README.md)

## Phase 5 · Qualify and decide per target

| Target | Comparison and decision |
| --- | --- |
| PRIMIS Linux / UHD 630 and a constrained CPU | Baseline serial and one helper first. Record container quota, throttling, actual GPU contention, CPU runnable delay and memory bandwidth where available. Exercise standard 1080p, ordinary Classic sky, fixed scale and Automatic separately. Keep 720p as the final standard-display check. A lack of GPU evidence limits attribution. [PRIMIS route](../tools/primis-testlab.md) |
| Windows workstation / discrete GPU | Compare a small fixed worker budget with the OS default at 1080p, then above 1080p. Use ETW/WPA for ready/wait time and an appropriate presentation trace. Record cap, SMT/cache domains, driver, power, memory and optical radio latency. Exercise installed/exported binaries and real exit/relaunch. [Desktop gates](../DESKTOP-DELIVERY-PLAN.md) |
| Apple Silicon / Retina | Run natively on ARM64 at the actual display's native output. Record drawable and internal 3D pixels, MetalFX mode, P/E cores, thermal state, memory pressure and audio. Compare worker budgets under sustained load. Keep renderer, backend and package identity explicit. [Apple campaign](apple-silicon-performance.md) |

### 5.1 Select a policy

Compare budgets across small and large eligible workloads under normal OS placement. Count engine rendering/culling, audio and mandatory I/O when evaluating headroom. Sleeping workers, static ranges and serial fallback are the starting points. Hold off on affinity, real-time priority, a new job framework and per-subsystem pools. Measure a specific placement or QoS problem before introducing an OS-specific policy. Use background-task priority only for work that may actually wait. [Pinned engine culling path][cull] · [Platform experiments][platforms]

### 5.2 Promote or retire each patch

Start with the tests that can falsify each handoff. Extend the existing fixture when a new failure mode appears.

| Candidate | First regression check |
| --- | --- |
| Loading or scenery | Cancel while preparation is in flight, retry with a changed selection, and confirm a warm collision cache still returns independent proxies. Add the off-origin cases to the loader fixture. [Cancel/retry](../../app/tests/test_flight_loading_cancel_wait.gd) · [Collision cache](../../app/tests/test_collision_world_cache.gd) · [Scenery loader](../../app/tests/test_scenery_loader.gd) |
| Recording | For identical accepted rows and events, compare the full and partial block payloads byte for byte. On clean stop, validate each file’s own hash chain and footer and compare deterministic counts and checkpoint fields. Creation time and observer timings vary across runs. Check the last complete prefix after truncation. [Streamed blocks](../../app/tests/test_flight_log_streamed_blocks.gd) · [ORFL checks](../../app/tests/test_flight_log.gd) |
| Render threading | Check calibration cadence and explicitly invalid frame splits under Separate, then reproduce the fault on a real renderer and verify clean relaunch. [Calibration](../../app/tests/test_auto_calibration.gd) · [Frame phases](../../app/tests/test_frame_phases.gd) |
| Fleet planning | Exercise a refused external tick, removal during publication and reuse after restart with the same seed. Inspect the source-bound qualification before promoting the profile. [External rejection](../../app/tests/test_companions_external_rejection.gd) · [Lifecycle](../../app/tests/test_companions_lifecycle.gd) · [Seed and timing checks](../../app/tests/test_companions_seeds_timing.gd) |

Archive the A/A and paired results, raw trace reference, identities, estimator, worst run, correctness receipts, limitations and rollback switch. Repeat representative runs without profiling and include a sustained soak for heat, memory, audio and input. For affected shared paths run the checked consumer tests, numerical/replay gates and required CI, then verify the exact package on each claimed OS and display. Keep each accepted change independently reversible. If lower worker count or serial meets the deadline more reliably, select it for that workload. [Verification scope](../tools/shared.md#verification-scope) · [Desktop release gates](../../ROADMAP.md#performance-and-desktop-delivery)

## When to revisit the remaining research

A custom C++ scheduler, parallel root searches, speculative next ticks, racing duplicate jobs and GPU flight solving have no measured production consumer here. Reopen respectively for measured scheduler overhead, naturally dominant independent root searches, a sealed native input/read set with usable slack, uncorrelated coarse-job stragglers, or an offline batch large enough to pay transfers. Likewise, benchmark compiler-guided layout, new allocators, GPU visibility and offline asset-build sharding only after a profile identifies instruction stalls, allocation contention, submission cost or authoring time.

For Extra EP, keep the integrated bindings, glass handling and full-detail model. A further LOD needs attributed cost and moving-view acceptance. The Blender proposal to skip optional people-review renders belongs to build throughput. Compare identical shipping meshes and atlases before parallelizing the export. [Advanced experiment register][part2] · [Application experiments and stop rules][cards]

[part1]: https://github.com/bultodepapas/OpenRCsimulator/blob/ec41217051c5f566bd2e94ebea46a9cdbe645261/docs/research/native-kernel/multicore-engineering-2026-11-29.md
[part2]: https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/docs/research/native-kernel/multicore-engineering-part-2-2026-11-29.md
[fleet]: https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/research/native-kernel/multicore/fleet_jobs_results.csv
[nc]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/plans/native-concurrency.md
[header]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-concurrency-2026-11-29/README.md
[ipc]: https://github.com/bultodepapas/OpenRCsimulator/tree/b37d8114e623647b60600b143664d0633d041f2e/research/native-concurrency-2026-11-29/ipc-probe
[handoff]: https://github.com/bultodepapas/OpenRCsimulator/tree/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/research/native-kernel/multicore
[scenery]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-opportunities-2026-11-30/README.md
[copy]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-concurrency-2026-11-29/roi-ci.md
[field]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-concurrency-2026-11-29/field-attribution.md
[latency]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-opportunities-2026-11-30/latency.md
[cards]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-concurrency-2026-11-29/experiments.md
[platforms]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-concurrency-2026-11-29/platforms.md
[pool]: https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/WorkerThreadPool.xml
[cull]: https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp#L3066-L3077
[threadsafe]: https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
