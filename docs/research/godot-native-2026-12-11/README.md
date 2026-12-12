# What still crosses the Godot boundary

**[Start with the 12 December review and reproducible tests](review.md) · [Current developer plan](../../plans/godot-native-boundaries.md) · [Windows failure](windows.md) · [C++ implementation limits](auxiliary-contract.md)**

The current plan incorporates 102 further main commits through `e6e15d37`. Start Windows ground parity, player hitch reproduction and independent correctness tests in parallel. No new performance batch has cleared admission. The dated experiments below describe the earlier baseline.

**OpenRC Simulator · Original C++ migration audit · 11 December 2026**

**Verify runtime thread identity and correct FPV optics and task cleanup independently.** In the camera test, the default FPV view created 12 skylines in 60 updates. Declaring the same camera a lens eliminated all 12. In fixed-wing flight, a native integration step still called the script that builds auxiliary outputs. The existing ledger missed that script on a Corsair even though its time totals balanced. Both findings have [small reproductions](measurements.md). Neither establishes the cost of an entire rendered frame.

**Separate numerical issue.** Across 89 fleet scenarios and 140,831 paired attempts there were zero snapshot mismatches. The [55AX rotor-stop case](rotor-stop.md) still failed in both drivers and the full script reference. The traced reference search exhausted representable time values at a friction discontinuity. A [21-margin sweep](math-review.md) found four refusals under the stock law with modified starting fuel. Treat this as a correctness problem before using fuel depletion for performance comparisons.

**First C++ candidates to price** — isolate liquid auxiliary work on Corsair trim and separate pack supervision from projection on electric Stik trim. The [revised cost screen](boundary-review.md) demotes Avanti and Corsair runway as standalone ports. They would need to recover roughly 9/10 of all measured callback time. Keep the stock Stik as a control because both of its runs had zero measured callback time. For FPV, evaluate a typed comparison of an entire sampled context. The simplest script-only shortcut already failed a paired timing test. Keep the 240 Hz simulation, rejection checks and replay contract intact.

[Implementation order and acceptance criteria](../../plans/godot-native-boundaries.md) · [Experiments and commands](measurements.md) · [Physics](physics.md) · [Rendering](render.md) · [Observers and services](services.md)

## What changed after independent review

The [milestones](../../plans/godot-native-boundaries.md#review-milestones) separate measurement trust, numerical qualification and export readiness. All three can advance in parallel. This branch changes documentation and research tools only.

| Earlier assumption | Test or source that changed the decision | Action |
| --- | --- | --- |
| The project setting identifies the active rendering thread | [Headless CLI override](engine-review.md#reproduced-override-mismatch) changed caller identity while two OpenRC decisions stayed fixed | Record the effective model before using phase splits. Distinguish two possible queue waits from three reads |
| A correct lens flag resolves skyline work | [Interrupted worker and two retained sources](engine-review.md#skyline-lifetime-across-lens-and-eye-switches) on the test field. All mesh references expired on release | Separate optics, task retirement and bounded source ownership. Price backend readbacks separately |
| Matching driver output can stand in for successful flight | [Four modified-fuel cases refused and 12 trial perturbations completed](math-review.md). Healthy digests also changed. [Two solvers](tie.md) agree on the local width of tied events | Require trajectory completion and independent numerical review. Keep diagnostic perturbations out of production |
| A saved pass or a Rule 4 detection establishes a gain | [Rebuilt 24 rows and challenged the reducer](evidence.md). A negative effect was detectable, and incomplete synthetic records also passed individual checks | Verify captures, schedule, sign, refusal counts and reach before promotion |
| Frequently serialized values must dominate CPU time | [138,224 calls and 7,824,504 output bytes](boundary-review.md) across 482 ticks, with just 3/12 favorable blocks on the repeated script switch | Price the entire context and dispatch before writing a replacement |
| Native qualification implies an export is available | [Release import](import.md) timed out at 600 s. Locally the clean and warm imports finished in 343.354 and 6.624 s | Profile repeated Corsair paint imports. Restore clean release evidence independently of runtime FPS |

## Decisions for the next changes

| Order | Evidence and exposure | Smallest useful change | What would change the decision |
| --- | --- | --- | --- |
| 0 · Attribution | **Reproduced.** On Corsair runway none of 14 named callback buckets ran, yet the native timer recorded 10.60 µs/tick in callbacks. The [expanded map](measurements.md#where-the-callback-time-goes) identified two nested functions. The displayed step average also omits post-commit work. | Fix the map and time the entire accepted tick through synchronous observers. Check measurement overhead and count refusals. | A failed identity check, ambiguous clocks or intrusive timing invalidates the ranking. |
| 1A · Camera | **Reproduced.** [FPV tests](measurements.md#camera-and-skyline) isolate camera motion, optics and field presence. Very low cameras can miss pre-captured geometry. | Assign optics at creation and camera changes. Reap obsolete work and check bounded source lifetime. Check the car separately. Capture real Club frame times, job cancellations and visual differences. | The visual contract is independently testable. Do not claim a performance win until measured with geometry. |
| 1B · Live fixed-wing observers | **Source path.** [Two consumers](services.md) can copy the same contacts on empty ticks. Empty input can reach validation, JSON work and sorting. Home and direct flight activate different systems. | Retain incident recording. Price an empty-tick path and a read-only statistics projection before changing the ABI. | Preserve pending support, incident order, signal timing, old snapshots and refusal behavior. |
| 2 · Fixed wing | **Timed.** In the seven native pairs, callbacks averaged 0–17.67 µs/tick with timers on. The guard ran once per tick, even on the zero-callback aircraft. | Price shared endpoint work, auxiliary projection and immutable configuration separately. Fold qualified work into an existing call. | A measured gross cost can be too small to recover once the native replacement and admission checks are included. |
| 3A · FPV | **Counted.** [280 or 376 serializations](measurements.md#fpv-guard-cost) in a single accepted fixture tick. Only 2 of 12 paired blocks favored the generic switch. | Reject that switch. Measure the whole guard before designing a typed comparison. | Never suppress validation or RK refinement to obtain a favorable timing. |
| 3B · Ground | [Earlier stage counts](physics.md#3-ground-vehicles-still-cross-both-ways-during-every-stage) predate [RCV-45](../rc-monster-truck/RCV-45/README.md). Prepared native geometry has landed. | Reproduce the [Windows failure](windows.md), then isolate derivative-only walls, body decode and steering. | Require installed service, damage recovery, replay and full session timing. |
| 4 · Rendering and services | **Source and earlier hardware evidence.** [Viewport timing, masks, sky and foliage](render.md), [Nitro audio, controller checks, saves, telemetry and loading](services.md) run at different cadences. | Start same-host render controls alongside phase 1. Split pixel time from submission and waits. Attribute rare stalls to named events. | Reprioritize a reproduced device or loading stall immediately. Do not migrate a shader-bound pass to the CPU. |
| 5 · Host independence | **Design proposal.** Godot still owns input, scene lifetime, resources, rendering, UI and delivery. The qualified native stage and a portable standalone simulator are different milestones. | Keep numerical code isolated. Replay complete boundary inputs and regenerate them independently before a renderer study. | Require matching state and error semantics, target-host return and a support plan across platforms. |

## How much of the problem can C++ address?

The [pristine application rows](native.csv) separate kernel method self time, specifically timed engine reads, callbacks and the remainder. **Kernel self accounted for 23.63–36.53%** of measured session-plus-simulation time. The integrator alone accounted for 8.60–22.44% and is included in that number. The remaining 54.84–73.24% after all three measured categories includes dispatch, guards outside the timers, script, argument conversion, session work, other engine operations and host scheduling. Labeling that remainder “Godot overhead” would misdirect the migration. Kernel self can also include Godot API calls.

For an exclusive share `f` and speedup `r`, the serial upper estimate is `1 / (1 − f + f/r)`. Holding the other costs fixed, even removing the entire measured kernel self time would give **1.31–1.58× for the detached tick**. This says nothing directly about FPS. In the largest callback row, removing all 17.673 µs with a free replacement would save 4.24 ms per simulated second, or about 0.071 ms per average 60 Hz iteration at real time. That is 0.42% of a 16.67 ms budget. An optimization that improves a component could easily disappear in the frame distribution.

There is a second reason to separate these decisions. The [earlier Primis tour](../god-test/2026-12-11-head-vs-baseline.md#classic-sky-game-default) at `d75432669` reported the following classic-sky medians on UHD 630. The [per-case data](../god-test/2026-12-11-evidence/primis-classic-d75432669.json) give the full physics phase directly under `physics_ms` for `runway_circuit`. These are distinct observations from the Linux experiments here.

| Aircraft | Frame interval, ms | Render phase, ms | Physics phase, ms per iteration |
| --- | ---: | ---: | ---: |
| Stik | 20.616 | 14.319 | 2.583 |
| Avanti | 22.076 | 15.694 | 3.074 |
| Corsair | 22.412 | 15.634 | 3.231 |

There were five ticks per median iteration. [The render phase](../../../app/render/frame_phases.gd#L17-L24) includes CPU recording, submission, acquisition, presentation and waits. It cannot distinguish pure GPU time. The medians need not occur in the same iteration. Both that study's Primis and capped RTX 3060 Ti runs were unqualified. For low-end frame rate, the next informative measurement is a matched-view resolution and pass sweep with device timestamps and measured observer overhead. Repeat on the 3090 and Apple Silicon before choosing platform defaults.

## Review coverage and boundaries

The [source inventory](../../../research/performance/godot-native-2026-12-11/inventory.py) scanned 2,421 tracked source files at [f30afb01](https://github.com/bultodepapas/OpenRCsimulator/commit/f30afb01e1d8b9ca6489c72a24f3ecba19cfa4ee), out of 54,068 tracked paths. Three specialist reviews followed physics, rendering and services through their callers. A separate review challenged the counts, test controls and low-camera assumptions. The scan covered the following files. Manual review focused on reachable paths and their tests.

| Scope | Files | Lines |
| --- | ---: | ---: |
| App scripts outside tests, including tools | 886 | 391,385 |
| App shader and other selected source | 113 | 9,353 |
| App tests | 1,345 | 330,743 |
| Aircraft native source | 75 | 27,439 |
| Ground native source | 2 | 1,781 |

The app scan found 73 frame and 9 physics hooks, 1,715 deep-duplicate matches, 287 Variant serializations, 25 image/data reads, 72 mesh array accesses, 24 blocking worker calls and 906 shader writes. These are lexical matches. Setup, tooling and dormant paths contribute. A single hot call can outweigh hundreds of cold ones. The scan excludes the frozen prototype, imported assets, engine internals and unrelated research pipelines. It cannot establish every function's CPU cost or cover all aircraft, hardware and game states.

The prior review followed [54cab7a4](https://github.com/bultodepapas/OpenRCsimulator/commit/54cab7a4a09c31fd324dba1319e0da0c432448b9). The two intervening commits add RT work and UIDs, paint assets, tests and related documentation/tooling. Recounting gave 2,423 selected files. The measured simulation, camera, glare, ledger and native-kernel sources were unchanged. Results retain the original measurement revision. This branch supplies evidence, isolated probes and an ordered proposal. It leaves the game, canonical ledger and shipping configuration unchanged.
