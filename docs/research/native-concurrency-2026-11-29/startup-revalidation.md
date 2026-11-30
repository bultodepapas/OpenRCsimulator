# Current-main revalidation and Windows startup attribution

Reviewed 29 November 2026. This is an evidence record supporting the [single phased plan](../../plans/native-concurrency.md), not a second roadmap. Main is unchanged at `259165077f0dce8a392601b1240e541b93119d9d`; the preceding plan is `15aa8b0466b353cce8af74196382857ceb8490a9`. Three GPT-6.2 Astra agents with max reasoning separately covered code/priorities, CI design and skeptical verification. The lead owns publication and execution.

## What was revalidated

The exact-main app and assets trees remain `6734d99931ac576dad7f115d4ba026cbcdd17f2c` and `7cf388f18270d9d18f589b165ed1d07fc1c43c5c`. Godot is the pinned official 4.8-beta2, engine commit `cafc17a192acf67903910a68aeb3c076c0907a4b`. No new runtime regression or product improvement is inferred from a repeated source review.

There are four evidence classes here:

| Class | What it supports | Limit |
| --- | --- | --- |
| Historical rendered physical Windows/M1 observations | Selecting an affected user flow and plausible limiting owner | Different profiles/source dates and sequential arms cannot be pooled into a fresh speedup |
| Reanalysis of existing exact-main CI | Identifying already-recorded setup costs, counters, caching and qualification coverage | No new benchmark execution; one setup observation per case/backend |
| New hosted Windows numeric diagnostic | Attributing source-editor startup boundaries with charged controls and exact state witnesses | No rendered Home/Fly overlap, normal audio, physical display or exported-package claim |
| Proposed private-route omission / later concurrency | An explicit next hypothesis, controlled by the plan | Unimplemented; no savings promised |

## Historical user-visible evidence

The [normal-audio Windows loading record](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/plans/loading-screen-responsiveness.md#L17-L43) used an RTX 3090, Compatibility/OpenGL, stock-runway Stik/Club/evening, private profiles and a confirmed native backend. Reference first Fly took 4.278 s with a largest Checking flight callback of 1,043.6 ms; repeat Fly took 2.722/2.680 s with Preparing contacts maxima 374.0/371.5 ms. The recorded candidate first Fly was 4.050 s/977.8 ms and repeat Fly 2.483/2.503 s with 360.4/361.2 ms contacts maxima. These sequential arms locate work, not a qualified treatment effect. Flight audio itself was about 49.5–51.6 ms. Both logs had a frame-observer teardown error and the requested foreground capture failed: clean exit and actual displayed cadence remain open.

The [M1 moving Corsair circuit](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/research/god-test/2026-11-28-m1-native-tour.md#L48-L125) recorded 24.7 ms frame / 24.6 ms GPU. The 2880×1800 backing exceeded the 2560×1600 panel. Dynamic fixed/automatic circuits were already within about 1%; the next question is actual pixels/provider or GPU pass, not another undifferentiated threading trial. The separate frozen-view GPU measurements 15.0/19.9/28.5 ms at scales 0.5/0.667/1.0 used a saved MetalFX Spatial/MSAA4x/VSync-on profile, whereas the moving circuit used 100% scale/VSync off. Keep these experiments separate.

## Reanalysis of existing exact-main CI

The prior successful [run 46246716129](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716129) already contains useful attribution. Downloaded archive digests were checked against GitHub. Selected raw members and checked logs are retained in [main-revalidation](../../../research/native-concurrency-2026-11-29/main-revalidation/provenance.json), with a [reducer](../../../research/native-concurrency-2026-11-29/main-revalidation/reduce.py) and [derived summary](../../../research/native-concurrency-2026-11-29/main-revalidation/reduction.json).

| Existing Linux source-editor case | Aircraft setup ms | Collision build ms | Environment and reset ms |
| --- | ---: | ---: | ---: |
| Runway / native | 713.353 | 210.732 | 143.124 |
| Runway / reference | 22.907 | 207.768 | 53.683 |
| Trim / native | 858.102 | 208.481 | 110.875 |
| Trim / reference | 177.454 | 203.176 | 26.068 |

These are the existing `setup_usec` fields, with microseconds converted to milliseconds, in artifact `15305292047` (424,831 bytes; SHA-256 `73373e7505a1316df21f842d203b92e359aa4e19695737c387514f78c5b2f189`). They are detached synchronous fresh-process sessions, one pair per case, 24 warmup/240 sampled ticks. Each pair has one matching aggregate typed fingerprint over 265 boundaries, not 265 separately retained hashes. The native rows have 264 context and 1,056 stage calls, **no integrated-tick counter**, and no accident ledger. The descriptive native/reference setup gaps 690.446/680.648 ms motivate first-admission attribution; they are not removable-cost or speedup estimates. Native selection introduces different work.

Units artifact `15305416802` (247,013 bytes; SHA-256 `b6f36997e939b2095858e4edbfc23b6554b97a1e179756573254c7f896445435`) provides two further controls:

- Existing collision-world cache: 30 checks, zero failures; 132.149 ms cold and 40.390 ms hit in one observation pair. The entry was 5,122,600 of 8,388,608 budgeted bytes. This exact bounded cache already exists; worker callers bypass it. A cache hit is not free, and this does not attribute Windows Preparing contacts.
- Existing scenery build: first high-quality synchronous headless build 565.943 ms, aggregate instances 135.155 ms and fleet 95.189 ms; woodland edges 41.273 ms, population 36.240 ms, vegetation 25.380 ms. Later complete builds varied substantially. The test disables audio/birds and follows an off-quality prelude. Instance/fleet counters aggregate multiple units and mesh counters can be inclusive. These are useful owner clues, not attribution of the historical M1 86–88 ms blocked frame.

The owning [NK-8c record](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/research/native-kernel/NK-8c/README.md#L92-L101) already documents Linux qualification, 19 gates and a rejected native mutant; older roadmap language implying that work is absent is stale. That documented WSL binary and the exact-main CI binary have different identities and are not pooled. The [virtual Mac CI job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716129/job/141298301550) supplies native lifecycle/domain/replay software coverage, not a Retina frame or thermal measurement. Its [isolated native domain-guard test](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/research/native-kernel/test_macos_domain_guard.gd#L140-L170) measures packed native leaves, not the script `_start_bytes` guard. No source guard bypass follows from these receipts.

## Source corrections and existing controls

| Finding at exact main | Consequence for the next experiment |
| --- | --- |
| [`main.gd` Checking flight](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/main.gd#L1014-L1043) finishes a staged trim worker, validates, publishes and initially resets. | Separate frame-pumped wait from blocking work. A detached immediate finish does not reproduce production overlap with scene construction. |
| [Field/lake/track setters](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L2062-L2143) call [`_refresh_stage_backend`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L793-L844) at tick zero. | Count real helper replacements. Empty-to-empty RC track is a possible narrow private-route candidate, not permission to coalesce all public invalidation. |
| Windows collision installation does not itself take the automatic-Mac native refresh path. Weather can temporarily select reference because reset is pending. | Do not count every setter as a completed native prepare or a legitimate temporary reference state as unexpected fallback. |
| [`soft_hull_contacts`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L1416-L1427) is assigned later under [Preparing effects](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/main.gd#L1288-L1312). Its Windows setter refreshes even for an unchanged value. | Charge the setter after final reset and verify the actual helper that runs the input tape. The ordinary false→true change is a real contact-policy change. |
| First source-editor [`_load_library`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/native_stage.gd#L996-L1035) verifies editor, descriptor, DLL and mirrored inputs; preparation also scans mirrored sources. | Pre-admission can separate the first group as an owner, but outer timers cannot distinguish recurring source verification from native model packing. Release admission uses different package checks. |
| [`loading_probe.gd`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/research/performance/loading_probe.gd#L28-L100) defaults prefetch off and starts AppRoot directly. [`app_root.gd`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/app_root.gd) production defaults are scene_trim / 350 ms; first Home needs the branded callback. | Explicit `--prefetch=scene_trim --prefetch-delay-ms=350 --dwell-ms=0` for Fly/return. Use `ui/startup.tscn` for actual first Home. Keep an independently named settled-dwell control. |
| [Scenery already publishes `stats.timing_ms`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/scenery/scenery.gd#L394-L438). | Collect existing owner costs before adding a general profiler. Align with the actual offending callback. |
| [Tour `--render-scale`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/tools/godtest/PERFORMANCE_TOUR.md#L231-L251) selects/verifies bilinear. | Do not call a bilinear diagnostic MetalFX Spatial. Actual provider, physical/output/drawable/internal pixels and saved settings are per-arm evidence. |

## New bounded Windows diagnostic

The five-file [experiment commit c7f553d](https://github.com/bultodepapas/OpenRCsimulator/commit/c7f553d230a6870220c7592e009f07e40feb0be1) contains only a scoped workflow and research harness. It runs on Windows 2025, one job, 35-minute ceiling, read-only contents/actions permissions, complete pinned import and checked-runner diagnostics. The push paths exclude the previous ledger experiment. No production script is subclassed or edited.

The archived qualified Windows input ([retained original ZIP](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/qualified-input.zip)) is main artifact `15304254530`, ZIP SHA-256 `7930b3f26aed62f9807ddf4509723c6542df0b3414322fe28e6b00df197a773b`. Its DLL SHA-256 is `e5ddb4416bf299990b243bfc607777fe9f60cdae7ced3d2ecca53e2669d04b33`; direct editor SHA-256 is `9d735a72c1a06bf42379829257b0bf966a6cf0ea507c6d8efa051bcfc8faccf2`. The unchanged installer checks current source, compiler/lock/binary identity, all 19 oracle gates and caught mutation evidence, then must reproduce the original installation receipt. Expiry or mismatch causes refusal; no admission shortcut is allowed.

Three balanced blocks rotate `timed`, inner-timers-off `plain` and fully charged `admit` arms through nine fresh processes. Each creates cold-process then warm-process numeric sessions, for 18 entries. All use stock Stik, Club, normalized lake, empty automatic RC track, default disabled failures/trim practice, gentle weather and an eight-tick idle-runway input tape. Cold means fresh process caches after import and prior CI checks, not cold filesystem/driver caches. Input data loading and private Node construction are outside the stated numeric startup parent.

The measured parent covers begin/finish staged setup, field/lake/track, collision construction/install, failures/trim/weather, committed runway reset and the later soft-hull setter. `admit` calls actual process-cached library admission before those operations **inside that parent**. Moving cost out of a child interval earns no speedup. The plain arm still samples backend status/helper ownership; it controls incremental timer overhead, not all observation overhead. Exact predeclared signal floors and paired tolerances are in the [harness README](https://github.com/bultodepapas/OpenRCsimulator/blob/c7f553d230a6870220c7592e009f07e40feb0be1/research/native-concurrency-2026-11-29/startup-probe/README.md#verification-and-decision).

Correctness must precede interpretation: a reset generation increment with converged/error-free/no-fallback outcome; expected helper transition roster; exact qualified final owner; nonempty full typed checkpoints/contact/inputs from tick zero through eight; identical built/installed/cross-process world bytes; every accepted input; actual bound native stage/context and integrate-tick answers/faults; cold miss/warm hit within cache budget; and object/trim-worker teardown. A rejected reset can preserve an earlier good state, so merely checking tick zero would be insufficient.

### Execution and result

The first and only attempt, [run 46333699377](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46333699377), [job 141569079674](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46333699377/job/141569079674), **passed**: full project import, unchanged installer/reproduced qualification, actual Windows full-project script parse, existing native-session check, all nine processes and strict reduction. Artifact `15339098695` is 598,447 bytes / 59 members, SHA-256 `2e1977d15fc38416291d96d5988a1efaf1c6c71b2140903c9935c887f3281dc3`. It is retained intact in [attempt-01.zip](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/attempt-01.zip); see [execution metadata](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/execution.json), [all member hashes](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/archive-members.json), [frozen sources](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/source.zip), [raw entries and reduction](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/attempt-01/reduction.json) and [independent audit](../../../research/native-concurrency-2026-11-29/startup-ci-evidence/independent-review.json).

The runner identifies Windows Server 2025 build 26100, image `win25-vs2026` / `20261123.321.1`, AMD64 Family 25 Model 1, four visible logical CPUs. Dedicated physical-core entitlement, CPU residency, GPU/display, process RSS/peak memory and normal-audio performance were not measured. These observations establish none of those properties.

**First admission is a large source-editor owner, but earlier admission is not an optimization result.** All three blocks passed the preregistered A/A, ownership-displacement and fully charged-total screens:

| Block | First admission in `admit`, ms | Setup interval displaced, ms | Timed complete numeric parent, ms | Admit complete numeric parent, ms |
| --- | ---: | ---: | ---: | ---: |
| 1 | 728.741 | 726.689 | 2,291.764 | 2,304.430 |
| 2 | 707.755 | 692.513 | 2,274.151 | 2,269.712 |
| 3 | 713.876 | 706.949 | 2,274.540 | 2,294.942 |

The already-admitted warm calls took 21, 9 and 8 microseconds. The precharged cold parent differences were +12.666 / −4.439 / +20.402 ms. The setup child became shorter because first admission moved earlier inside the same parent. This supports tracing the first-admission group on the physical source-editor route; it neither identifies hashing versus loading inside that group nor demonstrates a total-time improvement.

**Warm `set_field` is the next contact owner to investigate.** It led in all three blocks: 115.885 / 117.239 / 115.549 ms, against enclosing contact groups 337.294 / 339.143 / 334.814 ms (about 34.4–34.6% within each matched entry). The timed complete numeric startup parent medians were 2,274.540 ms cold-process and 567.933 ms warm-process. Those are not Home → Fly or displayed-freeze times.

| Nonoverlapping operation / owning stage | Warm median of three timed entries, ms | What the observation does and does not identify |
| --- | ---: | --- |
| `set_field` / contacts | 115.885 | Largest contact call. Split table read/JSON validation, wheel/airframe construction, registry install, deep field copy and native refresh before selecting a repair. |
| Collision-world construction / contacts | 96.263 | A verified cache **hit**, still with acquisition/validation/decode/copy work. Do not propose the existing cache as missing. |
| Collision installation / contacts | 41.810 | Owner-local installation, not a Windows native reprepare in this sequence. |
| `set_lake_context` / contacts | 42.245 | A native helper replacement occurs, but its whole call includes other work. |
| `set_rc_track` / contacts | 37.111 | Empty-to-empty source-visible reprepare; secondary narrow hypothesis, not the observed leader. |
| Final committed runway reset / start | 109.374 | Outside the contact subgroup; preserve converged start and refusal behavior. |
| Soft-hull policy setter / effects | 47.221 | Another native helper replacement after reset; changes the contact policy and remains charged. |

Do not add these medians to reconstruct a parent, subtract another setter from `set_field` to estimate refresh, or treat the 116 ms as wholly removable. The enclosing timers and per-block raw rows are authoritative. The first field decomposition should trace actual children of that call. [`GroundSurfaces`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/physics/ground_surfaces.gd#L24-L140) currently reads/parses/validates the table and builds wheel/airframe representations; the measured parent also includes other work. Bounded reuse keyed to exact validated field/table content is only a conditional follow-up if those builders dominate and charging validation/copy still wins.

**Correctness and independent review passed for this fixture.** The 18 entries contain 144 accepted input ticks, exactly 144 actual bound native integrate calls/answers, zero faults, 144 context calls and 576 stage calls. All 18 typed boundary payloads are byte-identical, 30,788 bytes each, SHA-256 `19e39810d6ac0fbbd53cf64d3301caf83553d6256914acd17084e09e75143dde`. The reviewer independently decoded the pinned Variant format for the recorded checkpoints/contact/inputs, verified nine tick-zero-through-eight boundaries and previous-body continuity; this is not an independent numerical implementation. The world witness is 4,987,844 bytes, 6,139 proxies / 1,078 bins, SHA-256 `ca6a0af1dc1603e0e99c46e1dd3dd12c1f9e079c63dfca2a4c97cfbae18a0e77`.

Every reset advanced generation 1→2 with a successful converged runway outcome, no fallback/error. Each process recorded the expected cold collision miss then warm hit, no bypass, an entry of 5,117,404 bytes within the 8,388,608-byte budget. All session/simulation/helper objects were destroyed and trim workers drained. These bounded cache figures are not a measurement of total process memory. All 12 checked log/report pairs passed. The reviewer verified upstream qualification members, source checkout rules, frozen harnesses, every raw receipt and the independent arithmetic; the lead separately reran only reduction, reproducing the archived result exactly.

**Disposition:** advance a physical trace of first source-editor admission and warm field installation. Rank nested `set_field` attribution ahead of the convenient empty-track omission. Retain baseline runtime behavior. No new benchmark is needed to repeat the same hosted fixture; no product optimization, FPS gain, package-startup gain or platform-wide concurrency policy is qualified.


## Consolidated sibling research

The unmerged branch `research/advanced-multicore-performance-2026-11-29` at `bedee5a6b8af4d3981599fde52866c1a4ccc4eb2` is six research-only commits ahead and four main commits behind their common base. [Source and research](https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/docs/research/native-kernel/multicore-engineering-part-2-2026-11-29.md) add useful controls; they do not replace this plan.

The synthetic [four-state RK4 scheduling code/results](https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/research/native-kernel/multicore/fleet_jobs_results.csv) show why median alone is insufficient: four synthetic states, 64 units of derivative work, two compute participants yielded 1.028× paired median while p95 rose 27.963→82.524 µs. A larger 32-state/four-participant cell showed 2.598× median. This toy has no real aircraft, event/reset/session semantics; it compares endpoints and keeps summary rows, not per-tick raw arrays. Do not project those factors onto supported companion counts or flight FPS.

The [SPSC handoff source](https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/research/native-kernel/multicore/snapshot_handoff.cpp) separates a latest visual mailbox from ordered required events. Five rounds × 200,000 ordered events passed under each optimized, ASan+UBSan and TSan build. The producer retries/yields on a full queue to make the stress fixture progress. It has no positive sanitizer mutant, GenMC run, real external-reader lifetime, reset/rewind or handoff latency measurement. Reuse its ideas if a measured P4/P5 consumer appears; begin with a short-lock ownership baseline, bounded backpressure and actual lifetime controls rather than adopting the lock-free example wholesale.

An existing [RTX 3090 separate-renderer experiment](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/docs/research/visual-quality-implementation/VQ-07/graphics-ladder-2026-11-19/README.md#L274-L294) already reported 15–33% uncapped throughput, unchanged 120 FPS with VSync and Home p99 worsening 18.7→27.6 ms. It is a conditional comparator for a demonstrated submission bottleneck, not a default switch. The current frame-phase implementation rejects that mode's split; compatible timing must replace that particular measurement before interpreting it.

## Decision constraints

The next implementation is contingent on nested field attribution and real-route confirmation. The smaller private empty-track omission is attractive only if it removes meaningful demonstrated work without changing final native policy, drawn-track validation, public setters, reset/refusal/cancellation or first-tick state/events. Full transaction batching, guard caches and background preparation require broader invalidation/ownership evidence and proper qualification. Windows source-editor cost is not Mac package cost.

The completed X02 copy candidate remains closed at 1.517% saving, below its threshold and A/A variation; the prepaid diagnostic's 62.563% consumer gain became −0.129% when fully charged. Neither the new startup probe nor the sibling toy supplies the missing justification for a new work-stealing executor, global affinity policy, simulation-owner migration or speculative duplicate ticks. Platforms and user flows not measured remain open in the [matrix](benchmark-matrix.md).
