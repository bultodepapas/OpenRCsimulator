# Native concurrency improvement plan

Status: investigation and planning, updated 30 November 2026 after current-main, runtime, Blender and adversarial review. **Correct the demonstrated coordinate defect, qualify materials when integrating the new Extra EP, and shorten an attributed complete user-facing path.** Keep one authoritative simulation owner. No production scheduler, physics, renderer, asset or I/O change is adopted by this investigation.

This is the single prioritized plan for macOS, Linux and Windows. The parent [optimization priorities](optimization-priorities.md), [global performance gates](global-performance-visual-quality.md), NK, AFC, UI, AUD, scenery, TT-21, human-asset and desktop owners retain their contracts. PT-MC identifies the phases below; it does not reopen completed work or replace F0–F6. The [fifteen experiment cards](../research/native-concurrency-2026-11-29/experiments.md) are conditional alternatives. X02 and the first X11 candidate have completed negative adoption decisions; the remaining ambitious designs are not production commitments.

**This revision changes the allocation.** Pinned CI confirms a custom-field coordinate mismatch and opaque runtime properties on the new Extra EP glass resources. A simple tree-block experiment improves stock `SceneryLoader.load_from` medians by 53.48–54.19%, but is 24.33–30.16% slower after shuffling the identical trees: reject it as a general replacement. The old ~80 ms loose-file scan is source-editor work and is absent from Windows/Linux `template_release`. Do not prioritize packaged-player coalescing on that evidence. Trace the actual packaged collision/loading parent; then compare bounded order-independent search and offline Timber repair templates. A cheap MPFB review-output experiment and conditional cold-Home layout experiment follow. Physical M1 pixel/GPU attribution remains an independent immediate hardware ticket.

Evidence: [latest measured findings and source map](../research/native-opportunities-2026-11-30/README.md), [original investigation](../research/native-concurrency-2026-11-29/README.md), [standard benchmark matrix](../research/native-concurrency-2026-11-29/benchmark-matrix.md), [startup diagnostic](../research/native-concurrency-2026-11-29/startup-revalidation.md), [source-editor field attribution](../research/native-concurrency-2026-11-29/field-attribution.md), [X02 screen](../research/native-concurrency-2026-11-29/roi-ci.md), [platform procedures](../research/native-concurrency-2026-11-29/platforms.md), [primary sources](../research/native-concurrency-2026-11-29/sources.md) and [latest independent review](../research/native-opportunities-2026-11-30/independent-review.md).

## Baseline and authority

Inspected main is `d2203ae6201db9bfaed8649d77181bb6d54869f0`, two commits and 20 changed paths beyond prior `259165077f0dce8a392601b1240e541b93119d9d`. New work is the root Extra EP delivery, release records and minor tools/documentation; runtime changes only `app/project.godot`'s version. App/assets trees are `2094b1b095318a655315f7f50b429300d31d23d2` / `7cf388f18270d9d18f589b165ed1d07fc1c43c5c`. Original native/IPC diagnostics retain their `d57e8b44cd7a8179788e84397de333a93c9ceab6` identity. Engine: Godot 4.8-beta2, `cafc17a192acf67903910a68aeb3c076c0907a4b`.

Continue the plan/evidence on `research/native-concurrency-2026-11-29`, publication parent `a8419553dd775ad85599db27e119168ee5a6ac35`. Preserve all older receipts. Existing startup/field experiments remain on `experiment/concurrency-roi-2026-11-29` at `40758c760bf5c861e9a5d47d42ac56b65739b105`. New bounded probes are isolated on `experiment/native-opportunities-2026-11-30` at `07dd54ff30661c23be2143609eeb2b51409053ee`; [run 46465818450](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46465818450) passed its first attempt. Its Linux component, custom-field and material observations use minimal explicit fixtures; they do not import or qualify the whole app. The original artifact, exact sources and independent checkers are [retained here](../../research/native-concurrency-2026-11-30/README.md).

No current-main whole-application speedup or new physical-platform qualification is established. Historical physical measurements, reanalysis of existing CI, new hosted component measurements, static source/GLB counts and unrun proposals are labelled separately. A successful probe does not qualify the separate release workflow: the same-source tag import timed out while main's release-build job succeeded. No causal asset is established. Source-editor, packaged, runtime GLTFDocument and editor-import routes remain separate.

## What has the highest expected return

Rank the affected workload, correctness consequence, time actually on its critical path, occurrence frequency, confidence and effort. Component milliseconds are not projected FPS; historical hardware results are hypotheses for the next target, not current-main package measurements.

| Priority / observed problem | First useful work and affected code | Expected return and boundary |
| --- | --- | --- |
| **P0 correctness: custom-field coordinates** | `app/scenery/scenery_loader.gd` compares raw pilot-relative tree points with world placements. A valid off-origin fixture accepts a bale whose collision proxy coincides with a tree and refuses a clear placement 10 m away. Settle/fix the coordinate contract through the scenery owner; compare actual `collision_world.gd` proxies. | A demonstrated correctness defect with a narrow seam. Positive/negative origins in both axes, zero-origin equality and first-refusal order are mandatory. Separate this semantic patch from X11; no measured product speed benefit. |
| **P0 for EP integration: glass and binding admission** | The exact authored canopy/instrument materials emit alpha-one, transparency-disabled, refraction-disabled resources in pinned runtime GLTFDocument; matched BLEND control works. Define the derived glass treatment and EP-specific datum, axes, hinges, rest transforms and section/gear binding. | Prevent invalid asset admission before geometry work. This 1.03 m electric source is not the current Great Planes .60 glow catalog model. Resource properties are measured; cockpit pixels, editor import and complete aircraft remain untested. |
| **P1 runtime: packaged collision/loading parent, then X11** | Observe `app/scenery/collision_setup.gd`, `collision_world.gd`, `scenery_loader.gd`, `main.gd` and `flight_session.gd` through actual public acquire/install and first use. Old source-editor warm build/install occupies 122.589–138.540 ms, 40.73–45.00% of its contact parent. | Plausible complete-path opportunity with preserved raw rows. New stock tree component is promising but its shuffled regression rejects that implementation. After the coordinate fix, test a bounded grid or charged quality/fallback decision only if the real parent merits it. Never remove session/camera copy isolation for a microbenchmark win. |
| **P1 asset loading: X12 offline Timber repair templates** | `app/aircraft/timber_visual_details.gd`, `app/render/airplane.gd`, TT-21. Reuse current exact-key material-free templates and per-instance instantiation; serialize/validate them outside gameplay and load on fresh build. | Historical complete cache-cold repair medians 395.532/463.616 ms versus warm 11.672/13.640 ms nominate substantial cold work. The eight-entry LRU and bulk repair already ship. New verified persistence is unrun; charge every hash/read/decode/fallback/first-use cost. |
| **P2 inexpensive authoring: X13 MPFB review-output fast path** | `tools/scenery/population/generate_people.py` exports glTF before PNG review render and `.blend` save; `rebuild_people.sh` consumes shipping closures and atlases. Compare two-pilot full vs fast runs, other nine closures fixed, all 11 GLBs and two atlases exact. | May avoid optional build work without concurrency or game changes. Author comments estimating minutes are not measured stages. Requires pinned Blender 5.2.2/MPFB 2.0.18 and provisioned inputs. Later parallelism needs isolated same-outfit outputs and one merge owner. |
| **P2 conditional cold Home: X15 prepared light layout** | `app/ui/home_scene.gd`, `app/render/world/aircraft_lights.gd`: reuse the compact output from live `prepare_layout(root)` / detached `layout_from_geometry` and retain live `attach` ownership. Measure first actual Corsair preview and night-kit fit before sidecar work. | Historical 937 ms first-aircraft and a separate ~450 ms fitting breakdown are different scopes. The warm shelf/selection improvements already ship. Exact neutral pose, anchor/crash host and stale-input fallback gate any cold benefit. |
| **P2 new-asset experiment: X14 fixed EP geometry** | After P0 asset admission, unchanged round-trip control vs derived `Film_Fuselaje`, then possibly `Capota`; preserve all pivots/morphs/materials/UVs. | Those two fixed meshes account for 31.35% of exterior source triangles. The pinned editor importer enables LOD/shadow generation for eligible meshes; the EP import and selected levels are unmeasured. source counts alone do not imply FPS or memory benefit. Stop when current LODs already meet the endpoint. |
| **Independent P0-M hardware ticket: M1 pixels/GPU** | Historical Corsair moving circuit 24.7 ms frame / 24.6 ms GPU, backing 2880×1800 vs panel 2560×1600. Verify actual physical/output/drawable/internal sizes, provider and GPU passes on M1/Metal. | Investigate the demonstrated graphics question on the available affected host. The old fixed/automatic circuits agreed within about 1%; do not repeat them as a new discriminator. [Tour][tour] · [scale controls][scale-tool]. |
| **Conditional source-editor ticket: final guarded field prepare** | The earlier three refreshes total 87.175–89.826 ms; source scans 78.298–80.787 ms. `native_stage.gd` bypasses those scans for Windows/Linux `template_release`; `NativePackage.identity` caches inspection and duplicates its result. | Reopen only for a real affected source-editor route or separate measured package owner. Three calls do not establish two-thirds savings. Preserve public setters, Main.session/FPV observers, native qualification and Mac live guards. [Scoped evidence](../research/native-concurrency-2026-11-29/field-attribution.md). |

Windows loading, Timber cold construction and M1 graphics answer different user problems; start the available affected target. EP admission gates only integration/optimization of that new aircraft and does not block current-stock runtime or M1 work. The first two rows are corrective/admission work, not latency estimates. All remaining benefit estimates are bounded by the replaceable contribution to the measured complete parent and its frequency. No percentage product benefit is promised.

## Immediate execution order

1. **Close the demonstrated coordinate defect; qualify materials when integrating EP.** Implement the scenery coordinate correction separately from its search optimization. For Extra, preserve the authored source and qualify a derived material/binding path with actual pixels. Neither requires a new scheduler. This investigation supplies reproductions and specifications; production changes remain a subsequent implementation phase.
2. **Use one real packaged loading discriminator and the available physical M1 ticket.** Windows/Linux exported builds do not perform the old loose-file scans. Measure the actual cold/hit collision acquire/install and complete rendered ready/first-contact/camera path before selecting its candidate. Use normal audio, `--prefetch=scene_trim --prefetch-delay-ms=350 --dwell-ms=0`; separately declare any 5-second dwell. First Home uses branded startup. No unchanged headless baseline rerun is needed. M1 dimensions/GPU attribution proceeds independently.
3. **Pilot the largest credible removable work.** X12 serializes current Timber templates and tests a fresh-process complete model build. X11 gets an order-independent/bounded alternative only after the corrected coordinate oracle and package attribution. Do not tune the failed chunks on the same data and relabel it general validation. Keep stock, shuffled, dense, sparse, small and pathological inputs. Current bounds pass stock and fail the adverse case; the rejection is final for that version.
4. **Run the cheap authoring discriminator when its environment is available.** X13 removes only optional post-export review work in a disposable arm, preserves the opt-in full authoring route and checks final shipping bytes. Warm batching and process sharding follow only if a residual startup/throughput owner remains. X15 and X14 follow their stated attribution/admission prerequisites, not convenience.
5. **Promote through the owning correctness and improvement gates.** Runtime-loading candidates require five fresh and five warm W5 loads per variant, useful control/view, first accepted input, first uncovered draw, first use, cancellation and clean exit. Their improvement gate is at least 5% of the complete affected workload beyond paired variation, or removal of a named reproducible hitch/memory defect, with no material frame/input/audio/memory regression. X13 instead measures the complete authoring batch and exact shipping bytes; the coordinate fix is judged by its semantic/proxy contract independently of latency. Asset admission uses binding/material/pixel gates before a performance claim. Expand to every platform claimed. Prior observer-teardown and foreground-capture gaps remain open until actually checked.
6. **Fund concurrency only for the residual measured dependency.** Use bounded preparation or independent offline trials first. A native boundary needs an identified consumer; a new executor needs coarse independent work and a measured advantage over inline/existing native Godot tasks. Stop when the workload meets its budget. X09/X10 remain parked.

The independent checker must accompany the original CI reducer: the latter accepted four of eight deliberately corrupted evidence copies, whereas the independent semantic/provenance checker rejected all eight and accepted the original. This does not invalidate the verified stock/shuffled result; it prevents a green summary from substituting for raw evidence. X02 also stays closed: its 1.517% three-hull paired saving missed the 5% screen and 3.993% A/A p90; fully charged preparation/consumption was −0.129%.

## Phases, dependencies and acceptance

Efforts are estimated engineering person-days for a scoped discriminator/prototype and evidence, excluding hardware/authoring provisioning and unrelated repairs. Later phases are conditional alternatives. The [matrix](../research/native-concurrency-2026-11-29/benchmark-matrix.md) defines platform lanes, repeated measurements and required receipts.

| Phase | Work / code | Ownership, synchronization and platform risk | Effort / measurable exit |
| --- | --- | --- | --- |
| P0 · PT-MC-00 · correct and attribute | Scenery coordinate owner; Extra material/binding admission; actual package collision/loading trace; independent M1 pixels/passes. | No shared-state redesign. Original numerical flight ownership remains intact. Runtime glTF resources and actual rendered/imported asset are different gates. Source-editor scans are not release-package costs. | 0.5–1 day coordinate fix/cases; 1–3 days material/binding first discriminator; 0.5–1 day each attribution. Exit: known coordinate agreement, correct admitted visual route, or named limiting parent with A/A. |
| P1 · PT-MC-01 · remove repeated work | X12 current Timber templates; X11 bounded spatial search after corrected semantics; X13 optional review outputs; X15 light layout; X14 fixed derived geometry after admission. | Call-local tree storage; immutable keyed sidecars with owner validation and private per-instance resources; existing live scene owner attaches nodes. Blender uses private outputs and single merge. No new worker required. Endianness/engine/resource identity and fallback invalidate incompatible sidecars. | X12 2–4 days; X11 1–3; X13 0.5–1 provisioned; X15 2–4 after attribution; X14 1–3 after admission. Exact applicable outputs, no stale/alias acceptance, complete-parent gate and worst-input controls. |
| P2 · PT-MC-02 · overlap bounded preparation | Only residual useful overlap: `home_flight_preparation.gd`, `flight_scene_load.gd`, `launch_trim_job.gd`, trace/statistics and detached valuation. | Owned captured inputs, revision-tagged publication, bounded requests/results/bytes. Main owns scene/resources. Never join a loader that needs main to complete. Invalidate, then reap canceled work. Dedicated blocking I/O/audio roles remain distinct from CPU tasks. | 3–7 days per seam. Faster useful view/control with no shifted first-use/shutdown cost; bounded queue age/bytes under slow consumers and cancellation. |
| P3 · PT-MC-03 · offline throughput | Actual flight-test campaign or Blender authoring: fresh sequential → warm sequential → equal-budget parallel comparator. | Private model/scratch/tape/output per attempt; stable-key merge by one owner. Bound processes × child workers. Charge IPC, readiness, failure/retry and reap. Blender same-outfit textures cannot share mutable staging directories. | 1–2 days census; 4–7 persistence if justified. Exact complete outputs and faster whole batch at equal CPU/memory budget; A→B→A/reset isolation. |
| P4 · PT-MC-04 · native tasks | One measured leaf/consumer; original → detached inline → one-worker immediate join → coarse chunks → existing Godot tasks. | Disjoint outputs and deterministic fold; no live Godot callbacks; aggregate admission protects renderer/culling/audio. OS scheduling is baseline. Do not transplant toy solver/mailbox or assume visible logical CPUs are physical entitlement. | 5–10 days numeric seam; 10–20 more only if a new executor earns it. Complete-workload win, exact accepted-tick/refusal/replay and improved tails across relevant 1/2/4-worker budgets. |
| P5 · PT-MC-05 · F6 owner migration | Only if existing F1/F2 leave a named workload below real time: flight session, simulation, native callbacks and required observers. | Single simulation/checkpoint writer, tick-stamped input cutoff, ordered non-droppable events, immutable publication with reader-lifetime proof. Reset generation and shutdown handshake. Main retains UI/render. | 15–30 prototype + 10–20 qualification. Motivating flight improves, sim/wall 0.99–1.01, input/frame/replay/reset/audio gates. Highest lifetime/correctness risk. |
| PT-MC-06 · qualify selected change | Affected hosts/workloads, then every claimed platform. | Apple QoS/P-E/thermal observation; Linux cgroup/affinity/SMT/NUMA as relevant; Windows CPU Sets/groups and foreground topology. Default placement first. Full rendered import/pixel checks for assets; pinned authoring host for Blender. | 2–5 days plus owning soaks. Independent receipts; frame p50/p95/p99/miss bursts, throughput, peak/retained memory. CPU utilization supports attribution only. |

```mermaid
flowchart TD
    A["Coordinate contract"] --> B["Bounded tree search"]
    C["Packaged loading trace"] --> B
    M["Fresh-process Timber model baseline"] --> D["Offline Timber templates"]
    E["Extra material and binding admission"] --> F["Derived fixed geometry"]
    G["Pinned Blender stage timing"] --> H["Skip optional review outputs"]
    H --> I["Residual batch or process experiment"]
    B --> J["Complete workload and adversarial gates"]
    D --> J
    F --> J
    I --> J
    K["M1 dimensions and GPU passes"] --> J
    J --> L["Applicable platform qualification"]
```

## Ambitious experiments and reuse

Each [card](../research/native-concurrency-2026-11-29/experiments.md) defines a hypothesis, control, charged boundary, correctness oracle and stop rule. X11's frozen protocol and first measured result stay unchanged; a grid/fallback successor is a new experiment. X12–X15 exploit current representations or discard optional authoring work before adding threads. They remain unrun designs. The earlier startup pre-admission experiment moved approximately 0.7 seconds into an earlier child while leaving it paid in the parent; it established no complete-interval saving. Do not relabel displacement as overlap or improvement.

| Allocation | Experiment / cheaper rival | Reopening or advance condition |
| --- | --- | --- |
| First correctness/admission work | Custom-field frame; new EP material/binding | Exact geometry agreement and actual admitted pixels; no perf/semantic confounding |
| Next targeted runtime candidates | X12 persistent current Timber templates; X11 bounded order-independent search after actual parent trace | Complete first-model/loading gain, original semantics after separate fix, all adverse inputs and stale/alias controls |
| Cheap authoring discriminator | X13 omit optional post-export PNG/.blend review work | Identical 11 shipping GLBs + two atlases, faster complete batch beyond A/A; full review route retained |
| Conditional visual/layout work | X15 first cold light layout; X14 fixed EP geometry | Attributed cold fit or admitted asset with actual LOD/resource/pixel opportunity |
| Closed for current fixture | X02 copy; prepared-field data/registry/deep-copy cache; unconditional X11 source-order chunks | X02 misses its screen, table/build/registry is 0.576–0.612 ms, source-order chunks regress shuffled trees. A materially different workload requires new evidence. |
| Source-editor only, conditional | One final fully guarded field prepare | Demonstrated affected source-editor interruption plus an unobservable admitted boundary; full public setter/refusal/fallback/reset/Mac policy and rebuilt native qualification |
| Existing practical native lane | X06 inline bulk/metadata; X05 fewer optional jobs; X08 warm workers | Measured meadow work, real overlap with misses, or launch-dominated actual campaign respectively |
| Native opportunity | X01 callback closure, X03 binary64 SIMD, X04 two-root localization | Identified consumer, dominant independent leaf or naturally costly attempted dual roots before winner selection |
| Renderer experiment | X07 CPU lifetime/cache control before GPU horizon | Named relocation hitch, correct exposure/handoff and GPU capacity, complete readback/retirement cost |
| Parked | X09 exact one-tick speculation; X10 delayed duplicate | Sealed route plus actual ready-and-exact opportunity, or measured avoidable coarse-job stragglers at equal budget |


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
