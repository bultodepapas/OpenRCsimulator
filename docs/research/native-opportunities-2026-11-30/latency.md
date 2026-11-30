# Immediate response, delayed work and statistics

Investigation at main **`6461011b7dee6e0f3fa19c01600baea4a7f312db`**, 30 November 2026. This evidence extends the [single native-concurrency plan](../../plans/native-concurrency.md); it is not a second roadmap. The useful question is **when a consumer needs a result and who owns its state**. A task can be asynchronous on the main thread, synchronous on a worker, or parallel without shortening the user-visible wait.

The four main commits after the previous `0a5085f` review change Extra EP geometry/skin manifests, bindings, tooling and a crash test. The six Statistics/Home inputs in this experiment are identified by both Git blob and SHA-256. No previous whole-app qualification transfers to the new head. The separate coordinate-correctness, packaged-loading, Timber and M1 tickets remain scoped as before.

## Findings in the current code

1. **Home asks for much more data than it displays.** `_refresh_selection()` first calls `_refresh_statistics_summary()`. That requests the selected aircraft's and all-aircraft lifetime `query()` results, including histories, to display six scalar values and availability. It precedes card text, focus repair, Fly state and the preview request. The existing `summary()` API returns the compact projection. It must be checked on the real eligible/frozen Home route: its live active-time behavior is intentionally fresher than the full-query cache. [Home source][home] · [Service queries][queries].
2. **Collapsed Statistics prepares history anyway.** `configure()` refreshes before the surface is pushed; `_ready()` repeats choices/refresh before scheduling focus. A cache miss copies the visible history in the reducer, deep-copies the service reply, then deep-copies/sorts it in the screen. Expanding a 50-row page retains another copy of the whole history and constructs hidden detail controls for every row. Remove redundant output and construction before trying a new executor. [Entry][entry] · [Screen][screen] · [Rows][rows].
3. **Collection and saving are different operations.** The accepted detector observes every eligible tick and can receive a terminal edge without a new tick. Saving already has one low-priority writer and a deletion/lifecycle fence. Moving the detector is a much larger semantic change than moving a read-only menu projection. [Statistics ownership](latency-statistics-review.md).
4. **Some deferred work already ships.** Home has a bounded resource broker, latest-request replacement, geometry preparation and common-scene loading. Ordinary presentation already follows accepted rendered state; hidden diagnostics avoid normal per-frame formatting. Glow PCM, manual trace chunks and statistics persistence already have workers. Optional telemetry uses an asynchronous, unthreaded HTTP request with one outstanding request and a monotonic timeout. Do not allocate this work again. [Menu ownership](latency-menu-review.md) · [Main presentation][main] · [Glow producer][glow] · [Trace][trace] · [HTTP sender][http].

## Deadline and ownership table

“Immediate” below means preserving the application's latency/ordering contract. It does not mean changing the OS process to a real-time scheduling class. The 240 Hz simulation interval is about 4.167 ms; the separate physics execution acceptance target remains 500 µs, measured as p95 of 120-tick batch averages in the specified regimes. A 60 Hz displayed frame has 16.67 ms, while 120 Hz has 8.33 ms. These are cadence arithmetic, not measured spare CPU budgets. [Architecture and gates][stack].

| Work | When its result is needed | Owner / suitable execution | Replacement or delay rule |
| --- | --- | --- | --- |
| Radio/keyboard sampling, throttle cut, pause and modal ownership | At the defined input/tick boundary or current navigation interaction | Current input/session/main owners | Preserve edges, neutral/rearm and flight holds; never replay a menu command into a later modal. |
| Aircraft laws, contact, failures, accepted state and checkpoint | Within the current atomic tick before dependent publication/next tick | Current simulation owner and its qualified native/reference backend | Keep float64, evaluation order, rollback, backend and exact replay contracts. An arbitrary worker around live callbacks is not a detached solve. |
| Camera, aircraft pose, visible interaction/focus and render submission | Before the relevant displayed frame | Main/engine render owners consume accepted state | Ordinary presentation may use an appropriate latest snapshot, while reset/crash/camera discontinuities retain explicit handling. Never feed displayed state back into physics. |
| Procedural PCM production | Before the audio buffer drains | Existing private glow producer and engine audio path | Current 50 ms queue cap and 256-frame chunk bound are configuration, not observed latency. Preserve physical phase anchors, priming and stop-before-free. Do not place this deadline behind optional history work. |
| Statistical detection and ordered semantic events | Every eligible accepted observation, including same-tick terminal notifications | Current adapter/detector/service owner | A latest-tick map loses real events. Any future offload needs a complete ordered stream and lifecycle acknowledgements; it is not the first experiment. |
| Visible statistics counters | Existing A9 target: within one refresh, ≤100 ms after the event | Small cached projection; main applies labels | Coalesce obsolete display requests only. Event counts/history remain complete. The current HUD already caches and skips unchanged labels. |
| History aggregation, filtering and selected page model | When the user requests the view; A10 first page ≤200 ms, later ≤100 ms on its named target | First avoid full copies; then compare frame staging or one detached task if needed | Key by the full request/screen/publication state; discard stale results and bound one job plus one replacement intent. The empty shell does not satisfy the page target. |
| Statistics commits and flight-log blocks | In the owner's durability/order contract; report pending until acknowledgement | Existing statistics writer; proposed single ordered ORFL writer if an actual blocking span is measured | Never coalesce canonical chunks or claim durable completion early. Full queue, write failure, stop/footer and recovery require explicit outcomes. |
| Network telemetry and update metadata | Policy/expiry/retry deadlines; not the next physics tick | Existing nonblocking request/state machine | Preserve consent/activity capture, generation cancellation, bounded retries and current discard policy. Async I/O does not require a dedicated CPU core. |
| Asset decoding, numerical layout, geometry repair and offline authoring | Before actual first use or the complete authoring batch completes | Existing loaders/private workers; offline generation or processes where justified | Main attaches live resources. Charge validation, decoding, installation, cache miss/fallback and unused speculative work. Bound processes × internal workers and memory. |

[Input owner][input] · [Commit][commit] · [Statistics targets][stats-gates] · [HUD][hud]. Detailed source maps and historical evidence are in the two specialist reviews, with [independent challenges](latency-independent-review.md).

```mermaid
flowchart TD
    I["Input and session boundary"] --> T["Accepted simulation tick"]
    T --> E["Ordered events and required observers"]
    E --> N["Next tick"]
    T --> V["Accepted presentation state"]
    V --> F["Main: camera, controls and frame"]
    E --> L["Statistics ledger owner"]
    L --> Q["Bounded read-only view request"]
    Q --> D["Detached data preparation if needed"]
    D --> G{"Still the requested view?"}
    G -->|yes| U["Main: bounded visible installation"]
    G -->|no| R["Retire obsolete result"]
    L --> W["Single persistence writer"]
    W --> A["Owner: durability acknowledgement"]
```

This is the proposed consumer separation, not a replacement for current signal order or a claim that the menu worker exists. The first candidate uses the current data code inline and avoids materializing unused history.

## Which execution mechanism to try

| Mechanism | Suitable example here | What the experiment must expose |
| --- | --- | --- |
| Small synchronous operation | Input edge, update a counter, commit a completed page | Its actual duration and dependency. Moving tiny work can cost more than doing it. |
| Delayed work on the main thread | Lazy row details or a bounded number of Control installations per frame | Actual longest indivisible operation, draw/focus latency and full completion. `await process_frame` allows a frame boundary; it does not send CPU work to another core. |
| One native-engine task | Pure page projection or expensive geometry fitting from owned values | Snapshot, queue, run, publish, install and cleanup costs; shared-pool contention. Starting a job and immediately waiting retains the caller's dependency. |
| Dedicated bounded worker | Long-lived audio producer; serialized ordered file writer | Deadline, maximum bytes/age, recovery and stop acknowledgement. Blocking I/O should not monopolize all CPU-task workers. |
| Separate native process | Blender generation, independent offline simulation cases, export validation | Warm-process reuse first; startup, copies/IPC, per-process working set, nested threads and complete-batch merge. A statistics panel is not an identified process-isolation use case. |

Godot's active SceneTree is not thread-safe, and direct GPU interactions can synchronize/stall. Resources may be shared even when scenes appear separate. Background resource retrieval can block if requested before loading finishes. Pool jobs must eventually be reaped, even when their UI consumer disappears. Those engine constraints support owned inputs and a main-thread commit, not arbitrary concurrent Control construction. [Scene/resource rules][thread-safe] · [Background loading][background-loading] · [Pool API][pool-doc] · [Coroutine semantics][await].

At the exact pinned engine, `WorkerThreadPool.high_priority` changes ordinary versus limited low-priority queue admission. Pool threads are started with their default OS priority. The flag does not reserve a core or set per-job Apple QoS/Windows background mode. The code even executes normal tasks on the calling thread if a custom/runtime configuration has zero pool threads. This is an implementation condition, not a claim that ordinary one-core hosts have zero workers. [Pinned pool implementation][pool-code].

## Measurement and competing hypotheses

The new component experiment is `experiment/latency-deadlines-2026-11-30` at **`77cddcbd807daab082f1b5b4bc74b81377e28ba9`**, based directly on the inspected main. Only the isolated workflow and research fixture were added; application/assets retain their main identities. [CI run][run] · [Exact protocol and inputs](../../../research/native-concurrency-2026-11-30/latency-probe/README.md).

The experiment compares current A1/A2 against B on 0/100/1,000/10,000 closed flights with ten bounded synthetic metadata dictionaries per flight. Three independent blocks rotate role and size order, for 36 sequential fresh processes. It preserves real validation and typed output equality. It charges B's first and second page validation separately, including immediately expanding History. Home's two-scope miss and cache hit are separate endpoints. The stock oracle runs before timing in every process: service-cache-cold is not cold allocator/CPU cache or fresh installed application.

### Observed component results

Ubuntu 24.04 hosted Linux x86-64, reported Intel Xeon 6975P-C, four eligible virtual logical CPUs, Godot `4.8.beta2.official.cafc17a19`. The namespace-root `cpu.max` was unavailable; do not infer unreported ancestor quotas or physical-core entitlement. All 36 process checks and one import passed. The original workflow is **red** because the frozen reducer expected two fields in an active-cache counterexample while the fixture emitted four. The separate analyzer checks all four; no engine input, output or timing was changed or rerun.

The separate [hosted evidence audit](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46492241785/attempts/1) passed. It runs no engine samples. The independent checker predicted typed ledger/page/complete-overview/Home values before reading results, then matched every receipt. It also rejected coherently falsified outputs that a merely cross-arm comparison accepted. [Original archive and audit](../../../research/native-concurrency-2026-11-30/latency-probe/ci-evidence/README.md) · [Adversarial review](latency-independent-review.md).

Medians below are milliseconds: six A observations and three B observations per size. Paired block differences and all raw rows remain in the retained summary; these are data-path durations, **not menu-open or frame times**.

| Data path | Current A, 1,000 flights | Candidate B, 1,000 | Current A, 10,000 flights | Candidate B, 10,000 |
| --- | ---: | ---: | ---: | ---: |
| Home: two queries, service-cache miss | 191.973 | 165.870 | 1,943.240 | 1,679.436 |
| Home: same queries, cache hit | 13.612 | 0.021 | 156.050 | 0.023 |
| Collapsed Statistics overview | 104.838 | 84.041 | 1,075.796 | 855.465 |
| Overview plus immediate first page | 111.419 | 162.045 | 1,144.632 | 1,631.609 |
| Subsequent page click | 14.547 | 77.630 | 170.615 | 775.253 |
| Overview through two pages | 125.920 | 239.675 | 1,316.293 | 2,406.862 |

**Disposition:** advance the compact Home projection to a real rendered trial. At 10,000 flights its warm data-path reduction is 99.9828–99.9854% in paired blocks, with A/A spread ≤2.510%; the cold reduction is only 13.321–13.988%, and still takes roughly 1.68 seconds on this fixture. A fast cached case does not solve first population.

**Reject the tested lazy-page strategy as a general replacement.** At 10,000 flights the collapsed view saves 20.505–20.785%, but immediate first-page total is 42.075–42.793% worse; two-page total is 82.279–83.069% worse. It also loses immediate-page comparisons at 100 and 1,000 flights in every block. All 10,000-flight A/A spreads are below 2.902%. The empty-ledger sub-millisecond cases are highly variable and establish no benefit.

The adverse outcome has a source explanation: `Schema.validate` walks and serializes every nested metadata tree to enforce its bound; the candidate calls it over the entire ledger for each requested page. Reverse traversal does not make that validation free. A successor should compare a **validated, owned immutable read snapshot** whose lifetime proves safe reuse, then a bounded page index. Charge initial validation/snapshot and invalidate on every relevant mutation, reset, replacement and deletion; do not simply set the reducer's trusted flag on live mutable data. Counts/streaks retain terminal-sequence semantics independently of display ordering.

The 10,000-flight ledger encodes to 17,634,072 bytes and contains 100,000 small synthetic event-detail dictionaries; it is under the experiment's 64 MiB raw-payload ceiling. The store separately caps framed/checksummed snapshots; this fixture did not persist one. Whole-process peak RSS is 821,804–823,732 KiB at that size, including the common full reference oracle and every control. This is a stress-fixture cost, not the actual app's working set or a per-arm memory result. It strongly discourages unmeasured full-ledger cloning for every queued UI request.


The Linux hosted data-only comparison measures no displayed frame, focus, controls, real disk write, admitted flight, GPU, worker scaling or physical-platform gain. Whole-process RSS includes the common full original oracle and controls, so it cannot prove allocation savings for B. Three candidate samples do not justify tail-percentile claims. The real route must add choices refresh, widgets, fading, focus, save/status, current aircraft and actual first draw.

## Promotion order

**First: Home's six numbers.** Compare exact displayed fields on the eligible Home route using the current compact API. Include empty/unavailable, alias, unsupported activity, active-but-held transitions, rapid selection and immediate Fly. Normal startup opens statistics before Home; successful Fly retires Home before attaching the detector; successful End Flight closes the activity before Home, while failed saving retains the held recovery screen. Preserve readonly-versus-unavailable and unsupported-activity precedence. This has the smallest source change and directly precedes visible interaction. Estimated prototype effort: 0.5–1 day plus target capture.

The existing persistence snapshot is a useful ownership pattern, not proof of immutability/validation: it copies mutable root containers but shares published records under replacement discipline. Active metadata is mutable before publication; startup/discard recovery have their own mutation boundaries. A new view token must make those lifetimes explicit and prevent consumers from modifying shared records. [Capture/commit boundaries][snapshot].

**Second: one Statistics preparation and visible content only.** Remove duplicate opening preparation, keep every metadata/management field, build only the requested page and expand detail controls on demand. Compare the same data path with bounded main-thread installation; a trial 2 ms slice is a configurable experiment, not a proven maximum. Preserve expansion IDs across pages and valid keyboard/controller focus after filter/delete. Estimated 1–3 days plus rendered qualification.

**Third: one detached view job only if residual preparation still dominates.** Compare the same value representation inline, staged main, worker plus immediate join, and true overlap. Keep one in-flight job and one replacement intent; snapshot only on admission. Avoid a full ledger copy per navigation event. A revision-only cache key is insufficient: active summaries and durability acknowledgements change without a semantic revision. Install current mutable status from its owner or include its epoch; never publish old content after deletion/unavailability. Estimated 2–4 days beyond the cheap candidate, conditional on evidence.

**Fourth: an ordered ORFL writer if profiling confirms recording hitches.** Current fixed-wing recording serializes, hashes, writes and flushes on the caller every 240 rows/events and on pause/stop. Compare inline current → detached inline packing → one FIFO writer; preserve chunks, hash chain, footer and exact replay/recovered-prefix semantics. Inject a slow/full/failing writer and quit/reset during a partial write. Choose a byte/time cap from the measured rate and declared persistence contract, not a magic queue depth. This is a 3–5 day pilot, not an observed speedup. [ORFL][orfl].

**Conditional bolder test: voluntarily do less background work during flight.** Extend X05 with a fixed 0/1/2 optional-CPU-task budget, then an adaptive trial that pauses admission after measured frame pressure and ages pending user requests. Audio and required durability/lifecycle work cannot be starved by a policy intended for speculative views/prefetch. Compare normal defaults, fixed limits and adaptation on the same workload. A quieter CPU or a quicker click with indefinitely unfinished work fails. Use current prepared-layout/cache experiments before adding speculative neighbors or duplicate jobs.

## Rendered endpoints and platform checks

Record request → first target-visible post-draw, actual focus and first accepted navigation, correct summary, complete usable page/model, first expanded detail, and later close/drain. Ordinary screens start at alpha zero and fade for 140 ms; log positive-alpha and fully legible milestones, with reduced-motion as a control. The first generic `frame_post_draw` can otherwise count a transparent panel. Track frame p50/p95/p99, max and counts over 33/50/100 ms, queue age/bytes, copied bytes, peak/retained memory and canceled work. All flows keep normal audio and the appropriate native platform/display target.

The historical Windows UI-05-R3 comparison already demonstrates why two endpoints matter: original Extra feedback changed from 394.17 to 8.67 ms while the requested preview changed from 394.17 to 427.51 ms. That Godot 4.7.2/1280×720 campaign is not a measurement of current Statistics or this new head. [Original samples and scope][historical-ui].

Use OS placement as baseline. On **macOS**, distinguish user-initiated visible work from utility/background work and inspect actual scheduling/thermal behavior; no hard P/E-core reservation is inferred from QoS. On **Linux**, record eligible affinity, cgroup bandwidth and throttling as well as reported CPU count. On **Windows**, background resource priority is a distinct mechanism from ordinary thread priority, and shared-lock priority inversion remains possible. Do not change shared engine-worker OS priorities for one panel without ownership and evidence. Compare total active workers across engine, audio, loaders and our tasks, including low-core machines and a GPU-limited control. [Apple QoS][apple] · [Linux controller][linux] · [Windows background priority][windows].

Rendered macOS/Linux/Windows evidence and physical input-to-display timing remain separate qualification work. Component results nominate the next small implementation; they do not waive A9/A10, native/replay, audio, scene-lifetime or release gates.

[home]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/ui/home.gd#L1734-L1816
[queries]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/statistics/service.gd#L643-L708
[entry]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/app_root.gd#L4355-L4363
[screen]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/ui/statistics_screen.gd#L68-L97
[rows]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/ui/statistics_screen.gd#L549-L745
[main]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/main.gd#L1528-L1674
[glow]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/audio/glow_audio_pump.gd#L1-L210
[trace]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/sim/trace_chunk_store.gd#L328-L386
[http]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/telemetry/telemetry_sender.gd#L1-L81
[input]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/sim/flight_session.gd#L3213-L3257
[commit]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/sim/simulation.gd#L717-L734
[stack]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/docs/STACK.md
[stats-gates]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/docs/plans/flight-statistics.md#L315-L323
[hud]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/render/overlays/session_statistics.gd#L1-L73
[thread-safe]: https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
[background-loading]: https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html
[pool-doc]: https://docs.godotengine.org/en/stable/classes/class_workerthreadpool.html
[await]: https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html#awaiting-signals-or-coroutines
[pool-code]: https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/object/worker_thread_pool.cpp#L224-L264
[run]: https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46490875662
[orfl]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/sim/flight_log.gd#L284-L375
[historical-ui]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/docs/research/menu-investigations/UI-05-R3/README.md#L16-L38
[apple]: https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/PrioritizeWorkAtTheTaskLevel.html
[linux]: https://docs.kernel.org/admin-guide/cgroup-v2.html#cpu-interface-files
[windows]: https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-setthreadpriority

[snapshot]: https://github.com/bultodepapas/OpenRCsimulator/blob/6461011b7dee6e0f3fa19c01600baea4a7f312db/app/statistics/service.gd#L583-L639
