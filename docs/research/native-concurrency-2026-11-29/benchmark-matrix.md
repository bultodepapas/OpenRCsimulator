# Standard benchmark matrix

Owner: PT-MC-00, supporting the [single phased plan](../../plans/native-concurrency.md). Baseline source: `d57e8b44cd7a8179788e84397de333a93c9ceab6`. Protocol defined 29 November 2026. This is an executable campaign specification, not a table of passed platforms. Existing owning tracks retain stricter requirements.

## Host and build lanes

Every case identifies actual hardware, OS, executable and backend. A hostname is not a processor identity. Current historical documents disagree on the PRIMIS CPU SKU; resolve it from the next host receipt before comparing machines.

| Lane | Minimum representative target | Graphics and build control | Current investigation status |
| --- | --- | --- | --- |
| H-M1 | Physical Apple M1 Air/8 GB, or the existing enrolled M1 | Native arm64 source development and signed-package lanes separately, Mobile/Metal. Bundle identity, package marker, OS/hardware guards, selection and the observed backend determine native/reference admission. Physical panel native output; record logical, backing/drawable, physical output and internal 3D sizes. | Historical November 28 recordings reviewed; no new target run. |
| H-MAC-H | A newer Apple Silicon machine with different P/E mix and thermal envelope | Same renderer/quality and actual native policy; AC/DC and sustained thermal states are separate cells. | Untested. Required before broad heterogeneous-core policy claims. |
| H-MAC-I | Supported Intel Mac/reference route | Actual supported renderer/backend; do not assume an arm64 native library works here. | Untested compatibility/regression lane if shared scheduling changes affect it. |
| H-LNX-L | Enrolled UHD 630 low-end Linux target | Record container/native host, actual GPU passthrough, X11/Wayland/Xwayland and output. Start at 1920×1080 in the supported Automatic/Compatibility configuration; isolated Forward+ is separate. | Historical container data reviewed; no new target run. Virtual output does not qualify physical scanout. |
| H-LNX-D | Physical Linux desktop with discrete GPU and known SMT topology | Native release and source/debug lanes separate; 1080p first, actual High/Forward+ where selected. | Untested. |
| H-WIN-D | Existing physical Windows reference desktop | Foreground native x86_64, 1080p, actual High/Forward+/driver selection and native package admission. Record HAGS, VRR and refresh. | Historical data reviewed; no new target run. |
| H-WIN-H | Windows hybrid laptop with known P/E cores and SMT | AC foreground initially; battery, unfocused and minimized cases separate. | Untested. Required before CPU Set/QoS policy claims. |
| H-DIAG | This x86_64 Linux research VM | Standalone native component/pipe diagnostics, GCC 14.2, no Godot/render/audio path. Logical affinity eligibility only; topology and effective quota unknown. | Diagnostic measurements only. Does not substitute for H-LNX-L/D or a package gate. |

Do not require the full Cartesian product before screening. Run W0–W2 and relevant lifecycle/correctness controls on the three primary OS targets first. Expand a promising candidate to its worst regime, H-MAC-H/H-WIN-H, low-core/SMT conditions and the remaining supported routes before promotion. NUMA and >64-logical-CPU machines are special lanes only when the change touches topology or affinity. Their absence must not become a silent claim of coverage.

## Workloads

| ID | Workload and controlled inputs | Timing/replication | Required result and caveat |
| --- | --- | --- | --- |
| W0 | Identity and capture preflight: exact source/tree/dirty manifest, complete assets, engine/native binary and receipt hashes, actual backend/counters for each session, renderer/device, display and power. A/A unchanged workload; capture on/off and trace on/off separately. | One functional smoke before timed runs, then at least three independent A/A pairs for the selected measurement. | Reject unexpected fallback/backend mismatch in a native-designated lane; intentional admitted reference controls remain valid. Reject missing assets, wrong dimensions, lost/truncated streams or unsupported assumed counters. A functional smoke is not a performance screen. |
| W1 | Existing complete V1 performance tour: Stik `jensen-das-ugly-stik-60`, Avanti `sebart-avanti-s-a200-p100rx`, Corsair `f4u-corsair-250`; Club Field, fixed graphics, medium detail, declared day/calm inputs and tour seed 20261110. Startup, selection, Fly, circuit, pause, Settings, Controls, lighting Apply, Home, shutdown. | Existing three repeats = nine owned app launches; extract phase-specific steady windows. At least 10 s warmup + 60 s measured per arm for a steady A/B. Three matched pairs screen; five independent matched pairs default for an adoption decision when feasible and informative. | Full phase receipts, selected native proof, process and presented timing separately. Existing V1 is an airborne circuit, not V2 takeoff/landing/crash or real radio latency. Never remove failed phases to pass. |
| W2 | Production detached session CPU callbacks: Stik, P-51 and electric Timber supported cases; trim and maneuver, supported idle-runway contact, lake trajectory. Explicit reference/native, production/reference trim, ideal/finite supply and observer flags. | Standard 2,400 warmup + 14,400 measured ticks, three alternating pairs initially. These are 10 + 60 simulated seconds, uncapped. Fixed accepted workload; independent process repetitions. | Accepted counts, callback partition, total loop wall/CPU and typed fingerprints. Per-tick clocks exclude some observation cost charged to loop wall. Fingerprints do not replace complete event/checkpoint correctness. Headless throughput is not FPS. |
| W3 | Native policy/regime coverage: wind/wake, transported wake, ground/contact substeps, glow fuel/events, finite electric pack/drive events, invalid/refused states and rollback. Rotorcraft/multirotor/airship/ground routes use their existing supported harnesses and actual backend admission. | Existing NK/physics gates plus targeted schedule variations; performance sample length matches W2 where the harness supports it. | Integrated native ticks, native stage with script integration, reference and refused/fallback are distinct paths. No forced native labels for unsupported routes. Software equivalence is not physical validation. |
| W4 | Companions 0/1/2/3: current per-slot backend, clear-traffic control and actual encounter scoring, formation/world sync, reset/removal/fault and retained recordings. Same player tape and stable entity/seed order. | AFC minimum: three 120 s foreground runs after 30 s warmup, plus 20-minute soak. Separate fixed-population scaling from growing population. | Per-session tick/state/events, observation/pilot/advance/publication costs, input age, frame tails and sim/wall. Player native counters do not prove companion native integration. |
| W5 | Startup → first input, immediate Fly, Home return, first visit to each menu/tab, first impact/camera cut, field/aircraft/livery changes. Record cache preparation and actual resource/pipeline work. | Five fresh-process and five warm repetitions per variant. Include immediate Fly and a separately declared dwell; cold process, cold imports and cold driver cache are different regimes. | Time to useful view/control, first-use and teardown hitches, peak/retained memory. Do not hide prewarm cost in menu dwell or purge unrelated user caches. |
| W6 | Sustained mixed flight: real audio, recording/logging/statistics, supported companions, rapid selections, forced slow I/O/consumer, save/retry/cancel/reset/rewind/shutdown. | Existing AFC soak; Apple sustained qualification uses its owning three 30-minute runs per arm. Compare first/last windows. Short pilot before committing to long campaigns. | Audio continuity, oldest queue age, bounded bytes, complete event/trace order, stale publications, thermal state, memory creep and post-teardown retained memory. No timeout-based correctness success. |
| W7 | Fixed batch of independent trials/replays/import tasks; private state and outputs. Inline/same-process native tasks vs native helper processes where appropriate. | 1/2/4 processes and worker sweep within one total CPU/memory budget. Include startup, readiness, payload creation, transport, decode, useful work, validation and reap. | Complete-batch wall throughput, per-job latency, aggregate parent+child CPU, private/shared memory, failures/retries and stable merged outputs. No live-flight performance inference. |
| D1/D2 | Retained inflow component scheduling and framed pipe echo diagnostics. Synthetic inputs/payloads, original source pin, exact status/word/byte comparisons. | Protocol and raw arrays in [research artifacts](../../../research/native-concurrency-2026-11-29/README.md). | Observed diagnostic dispatch and transport costs for experiment design only. These are not representative flight distributions or target platform qualification. |

## Core, worker and task-granularity controls

For a fixed workload compare owner-inline, one queued worker, two, four and eight workers when eligibility allows, then the independently measured physical-core budget. Treat SMT-inclusive and heterogeneous mixes as separate conditions. One queued worker isolates offload overhead; it is not the zero-overhead serial baseline. Count the joining owner's useful work, application active admissions, actual Godot pool, renderer, audio and helper processes separately.

A **worker-count sweep is not a core-count sweep**. For a true fixed-core scaling experiment use a recorded, permitted OS CPU eligibility restriction on the target host, keeping topology/SMT class explicit. This is an experimental control, not a production affinity recommendation. macOS may not provide an equivalent hard placement control; record observed residency and label worker scaling instead of claiming core scaling. Never call this VM's nine visible logical IDs nine physical or dedicated cores.

Compare static contiguous chunks, dynamic coarse claims and, only if justified, a native work-stealing executor. Start with broad sample sizes around the measured useful-work/dispatch crossover; no portable minimum-microsecond rule is established here. Include uniform and skewed batches, idle wakeup, mixed render/audio load, and saturated low-core conditions. Preserve exact total work and caller participation.

Task duration alone is insufficient. Record enqueue-to-start, compute, snapshot copy, result publication, owner wait, merge, task allocation and lifecycle costs. Measure jobs that produce no work, serial offload, cancellation and slow readers. An executor's default hardware-concurrency count ignores process multiplication and hidden cgroup budgets.

## Metrics and receipt schema

| Group | Required fields |
| --- | --- |
| Identity | Run/pair/arm/order, commit/tree/dirty source, assets/tape/scene hashes, engine/executable/native/compiler/FP/build identity, actual backend and counters per session, renderer/device/driver, OS/build, CPU topology/eligibility, observed workers/processes, power/thermal/cache state, audio mode, output/internal/drawable sizes, refresh/VSync/cap and focus. Missing fields are null with reason. |
| Physics | Requested/attempted/accepted ticks; accepted simulation seconds = ticks/240; simulation/wall; total callback and physics/session/post-commit costs; backlog and clipped/deferred time when directly available; full correctness state/event records in a separate validation arm. Do not infer engine-dropped time from an unlabeled residual. |
| Frame and presentation | Per-run p50/p95/p99/max process intervals and, independently, actual displayed intervals. Tick/frame/job IDs; valid GPU timestamp source/frame/age. Count intervals over 16.667/33.333/50/100 ms, worst consecutive burst and total excess over budget. 1% low = reciprocal of the mean duration of the slowest 1% of frames, with units and population. |
| Scheduling | Running/blocked/ready time, queue dwell, wakeup delay, wait/hold durations, context switches, migrations, useful worker participation, starvation age and cancellation/drain time. CPU utilization is supporting evidence. |
| Resources | Aggregate process plus children user/system CPU, core-seconds per simulated second or completed trial, RSS/commit/private footprint/PSS as supported, high-water input/output/scratch bytes, allocation traffic separately from retained memory, I/O bytes/flush time, GPU memory/unified memory scope, thermal state and measured energy if available. Do not sum shared RSS as unique memory. |
| Integrity | Original logs/checked reports, exact command line, raw stream with complete trailer, clock anchors and uncertainty, unsupported/lost events, source and artifact hashes, failure reason, checker version and independent disposition. |

For scaling report speedup T1/Tn and efficiency speedup/n with **n defined as useful compute participants under the declared budget**. Show aggregate CPU cost as well as elapsed time. A larger thread count or higher utilization is not an improvement by itself. Never sum p95s of phases or add overlapping CPU/GPU times.

## Statistical and adoption rules

Run alone on a reserved physical host where the campaign requires it. Use balanced A/B and B/A order or the existing runner's alternation. Hold power, thermal preparation, refresh, driver/cache state and scene/tape fixed. Keep failed cases and outliers. Retain each run's distributions and paired differences; estimate uncertainty from independent runs, not millions of correlated frames pooled as independent observations.

Three pairs are an initial screen. Use five or more independent pairs when a small claimed benefit needs resolution; long owning-track gates may use fewer much longer pairs with every pair shown. Do not fabricate a precise confidence interval from three runs or claim stable p99 from 200 samples. If A/A variation covers the proposed effect, collect the specific additional evidence needed or retain the baseline.

Adoption follows the parent plan: at least 5% improvement in the affected **complete** workload beyond paired variation, or removal of a named reproducible hitch/memory defect. Require correctness, no material frame/input/audio/memory regression and appropriate platform gates. Current process-loop targets are p95 ≤18 ms, p99 ≤25 ms and sim/wall 0.99–1.01; 60 Hz displayed intervals have a distinct 16.667 ms budget. Gate P's 500 µs target has its own named host/regime conditions. A 240 Hz tick advances 4.167 ms of simulation time, which is a third distinct quantity.

## Reusing existing commands

These are standalone examples only; on an enrolled host use its existing managed admission, which owns checkout, executable, output and exclusivity. Do not manufacture enrollment or disable admission guards.

```sh
python3 tools/godtest/godtest.py performance-tour --dry-run --repeats 3 \
  --resolution 1920x1080 --scene-detail medium

python3 tools/godtest/godtest.py performance-tour --repeats 3 \
  --resolution 1920x1080 --scene-detail medium \
  --godot /absolute/path/to/pinned/Godot --out tmp/concurrency-tour-baseline

python3 research/performance/session_baseline.py \
  --godot /absolute/path/to/pinned/Godot --out tmp/concurrency-native-aa \
  --physics-backend native --compare-identical --case trim --repeats 3

python3 tools/godtest/frame_phases.py /absolute/path/to/case --phase runway_circuit
```

The named complete V1 tour requires native execution. Use a separately named supported workflow for intentional reference controls; do not relabel a tour fallback. Its circuit can qualify after ten simulated seconds, so a normal tour does not guarantee a 60 wall-second steady sample. Obtain a separate supported sustained tape/phase for the 10 s warmup + 60 s comparison when needed; never concatenate menu/transition phases to manufacture that window.

The tour is a source/debug route. A release claim requires the supported exported executable and its own diagnostic/receipt path. The session tool defaults to reference unless explicitly selected, and its verified isolated-project option is not permission to remove assets or rewrite physics. See [performance tour](../../../tools/godtest/PERFORMANCE_TOUR.md), [performance harnesses](../../../research/performance/README.md) and [platform procedures](platforms.md).
