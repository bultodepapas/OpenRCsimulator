# Native C++ shadows for OpenRC Simulator

**VQ-04b-S00–S12 · Experimental renderer · Source reviewed 15 December 2026 at [8846283d0](https://github.com/bultodepapas/OpenRCsimulator/tree/8846283d0f0f072a373dbbd32c00c375ed726400)**

**The standalone lab can fly and draw one Jensen Ugly Stik. Product integration remains open.** The [ONE-4d producer](../../../research/one-engine/stik/README.md) owns the 240 Hz session. The [C++20 viewer](../../../native/README.md) receives accepted poses, shades the aircraft and runway and presents through Vulkan or Metal. The [simulator's Native setting](../shadows.md#current-player-controls) still selects Godot directional shadows. Neither the native physics extension nor the experimental engine RT modes select this viewer.

[Next work](#next-work) · [All 30 work packages](work-packages.md) · [Build and reproduce](../../../native/README.md#build-and-run) · [Acceptance cases Q01–Q45](qualification.md#fixture-register) · [Project priority](../../../ROADMAP.md#graphics-landscape-and-readability)

## What counts as done

- **Lab proof.** A frozen input, expected result and failing control establish one case on the tested build and device. Offline captures belong here.
- **Integrated flight.** After 1a, prove a live session in 5.1. The independent presenter owns the scene and material feed, receiver lighting, color, depth and final output. A shader, extension or texture fed back to Godot cannot close this gate.
- **Production cutover.** Qualify the complete package and fallback per platform in 5–7. Account for every consumer before removing an old producer.

## Delivery order

Packet numbers are local to this plan. The S numbers refer to [VQ-04b](../shadows.md#remaining-work-and-dependencies). The rendering team coordinates the owners in the work packages. A working control establishes only its measured scope. A later experiment can run while an earlier acceptance test remains open.

| Packet · VQ-04b steps | Implemented scope | What prevents closure |
| --- | --- | --- |
| [0 · S00/S11](work-packages.md#reference-and-device-controls) | Frozen shelter tape, ray checks, M01–M17 and fixed-tape pair admission | Matched moving flights with complete device, workload and timing records |
| [1 · S00/S01](work-packages.md#reference-and-device-controls) | Bounded readers, rigid mesh cook, hard shadows, manual PCF, Off and fault tests on diagnostic hosts | Full scene and material intake, device precision, asynchronous diagnostics and recovery |
| [1a · S11 / ONE-4d](implementation.md#admission-of-a-live-producer) | Separate session, neutral Stik, keyboard window, ordered incident records and partial display feedback | Complete live session, final presentation after damage and observed input response |
| [2 · S03/S06/S07](work-packages.md#world-and-actor-depth) | Procedural receiver cuts, cascade fit and sector culling | Installed terrain, pilot views and stable moving splits in flight |
| [3 · S04/S05/S07](stik.md) | Articulation, self-shadow, two-map apron, low-sun runway and isolated gear experiments | Moving actor and world together, critical-part visibility, weak devices and additional aircraft |
| [4 · S06/S08/S09](work-packages.md#field-lighting-and-activity-extensions) | Flat Club turf, two weather samples and lighting controls | Scenery, water, local sources, other families and fleet ownership |
| [5 · S01/S02/S10](work-packages.md#product-integration-measurement-and-rollout) | Relocatable diagnostic, fixed Off mode and limited window recovery | Blocked on 1a for product integration. Settings, activities, recovery and supported packages remain open. |
| [6 · S03/S10/S11](work-packages.md#product-integration-measurement-and-rollout) | Bounded backlog, held-depth reuse and short timing trials | Comparable 2–5 workloads, per-stage cost, memory, sustained flight and pilot review |
| [7 · S11/S12](work-packages.md#product-integration-measurement-and-rollout) | Release criteria defined | No standalone combination qualified for cutover. Require 5–6, upgrade, rollback and consumer inventory. |

## Next work

1. **Session and platform, 1a.1–1a.3 / Q17, Q29.** The [incident recorder, timed stream and pilot window](implementation.md#sealed-events-and-droppable-snapshots) currently require separate runs. First make it possible to trace one command through operation, incident, pose, submission and display in the same session. Test refusal, hold, strike, withdrawal, restore and reset with a blocked reader. Repeat the [physical window trial](../../../native/README.md#restoring-the-metal-window) with the clipping correction and 350 ms pause guard. Missing events, final wreck ownership or unobserved display keep 1a open.
2. **World and aircraft, 2.1–3.2 / Q03–Q06.** Preserve the [combined apron](../../../native/README.md#stik-apron) as the full-draw control. Move the Stik through field fade with independently fitted grids, a second view and a forced failed fit. Require current coverage on roof, slope, aircraft and runway. Prove the enclosing backup or report a downgrade. The [flight runway](../../../native/README.md#runway-projection) is a separate flat-receiver experiment.
3. **QA and performance, 3.2a / Q03, Q19.** Run the [weak-device screen](gpu-routing.md#raster-first-on-weak-devices) before expanding content. Freeze the part IDs and [contact and display limits](qualification.md#contact-and-display-acceptance). Compare both headings, count missing and extra pixels, longest loss and signed gap at each lift. Keep full geometry and change one variable per pair. Repeat after 4.1 and 5.1.

Continue independent lab tests while 1a is open. Complete 1a before expanding to the fleet. Replacing the product renderer requires a separate architecture decision, supported platforms and a package plan. Keep the existing flight package available for rollback. No second solver, second product window, synchronous texture shuttle or hidden engine fallback.

## What the code and measurements show

| Finding | Consequence for the next review |
| --- | --- |
| [Neutral asset](../../../native/README.md#neutral-stik-asset) and [flight reader](../../../native/presentation/stik_stream.cpp) share posed geometry across eye and depth. A strike changes the roster at the same tick. [Terminal holds](../../../native/README.md#runway-view) withdraw the source. | Keep operation and branch identities. A tick alone can select intact blades after a strike. Withdrawal still needs a visible aftermath owner. |
| [Two-map apron](../../../native/README.md#stik-split-control) keeps the actor through fixed fade on a common lattice. [Cascade](../../../native/README.md#cascade-fitting) and [sector](../../../native/README.md#sector-culling) checks run separately. | Combining these test results cannot establish a moving world split. Compare nearest receiver and blocker IDs before filtering or tuning bias. |
| [Nose tire screen](../../../native/README.md#nose-tire-edge-check) found excessive gaps in 77 of 144 hard-map combinations and coverage failures in 120. Counts overlap. CPU refinement matched 1,104 stable leading edges, with unresolved samples in every combination. | A passing test can reproduce a quality failure. The CPU crop and the single-sample GPU runway projection answer different questions. Neither closes Q03. |
| [Low-sun depth correction](../../../native/README.md#low-sun-in-flight) reduced 40 disagreements to one in a specific 1080p RTX 3060 Ti view. It changes interpolation on covered samples. | Retain the coverage checks. Missing texels stayed missing. Measure the added fragment work separately. |
| [Metal keyboard trial](../../../native/README.md#restoring-the-metal-window) reached 274 confirmed frames before clipping ended it. [Four short M1 timing arms](../../../native/README.md#flight-timing) exceeded two 60 Hz refresh intervals at p95. Vulkan records queued presentation without a display timestamp. | Keep verified pixels, submitted frames, actual display and physical input latency separate. No sustained 60 Hz, Retina or pilot claim. |
| [Windows build](../../../native/CMakeLists.txt) uses BCrypt and the [producer](../../../research/one-engine/stik/live.hpp) supports Windows pipes. The [keyboard launcher](../../../native/apps/shadow_lab/pilot.hpp) requires POSIX. The [viewer](../../../native/render/device/flight_pipe.hpp) reads standard input synchronously on Windows. | Inspection suggests a paused producer could block [window events](../../../native/render/device/vk/lab.cpp) while the [reader](../../../native/presentation/stik_stream.cpp) waits for a line. On Windows, pause with the pipe open and test close and resume separately. This risk needs native reproduction. |

## What main already provides

The [application](../../STACK.md) owns flight and graphics settings. For S00/S11 use the [current qualification protocol](../shadows.md#qualification-protocol) alongside the standalone comparison. A lab milestone never blocks a repair in the application.

1. Record actual [Auto, Native, Projected and Off](../../../app/render/shadow_settings.gd) routes with engine RT disabled over Club. Include full-detail Stik approaches both ways, a hold, 5° sun, shelter crossing, wheel contact, zoom, magnifier, unsupported Native and reset. At 20 m the 12° bounded cue can land 134.51 m from the 5° ray footprint. Compare the default for player impact and independent rays for correctness.
2. Separate unmodified engine depth from the visible Projected Sun cue. Compare [projector casters](../../../tools/shadows/README.md#offline-vehicle-caster-cook) on Stik and ION R5 with matching and mismatched parts. Set `OPENRC_AIRCRAFT_SHADOW_PROXY` to `full`, then `cooked`, then unset it. The proxy switch affects projector geometry only. Verify actual [NK-8a](../../../app/tests/test_native_shadow_parts.gd) and [NK-8b](../../../app/tests/test_native_render_terrain.gd) execution. A skipped library gives no native coverage. A correct terrain sample cannot prove a roof hit.
3. Trace the first failing frame from source membership and final vertices through eligibility, map, receiver and linear light. Pin [field, paint and preview identities](work-packages.md#new-presentation-and-scenery-dependencies) and [lamp roles](lighting.md#club-runway-lights). Repeat shared world defects on a second affected vehicle. Compare [engine RT routes](ray-tracing.md#match-the-current-realism-experiment) separately under Q30.
4. Change one attributed cost or visible defect at its owner. Compare [detached CPU helpers](../shadows.md#native-helpers-and-conditional-geometry-work) before submission. Check engine light and material interfaces before an opt-in engine patch with matched templates and an upgrade owner. Retain engine device and viewport ownership, [one writer per source and view](../../../app/tests/test_shadow_ownership.gd), Forward+ and Mobile targets, [Compatibility recovery](../../decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer) and [Apple boundaries](../../decisions/graphics-policy.md#apple-features-follow-verified-engine-boundaries). Inject stale, canceled and unavailable work before handoff. Verify fallback, release after last use and zero disabled work before changing defaults.

## Contracts and evidence

| Need | Authoritative detail |
| --- | --- |
| Live boundary, data and recovery | [Provider and frame contracts](implementation.md) · [Stik geometry and landing](stik.md) · [ONE presentation](../one-engine.md#shared-presentation-and-world) |
| Visibility and lighting | [Projection and bias](math.md) · [Numerical gates A–F](math-gates.md) · [Materials, sky and lights](lighting.md) |
| Quality or device choice | [Quality experiments Q41–Q45](quality-ladder.md) · [GPU selection](gpu-routing.md) · [Optional RT H01–H10](ray-tracing.md#implementation-subphases). Raster can ship independently if qualified. |
| Reproduce a result | [CPU and device commands](../../../native/README.md) · [Independent reference programs and mutations](../../../research/native-shadows/README.md) · [Pair admission](work-packages.md#pair-admission) |
| Original assumptions and counterexamples | [Proposal at 3d94371b6](https://github.com/bultodepapas/OpenRCsimulator/tree/3d94371b6c090b16c80956bc94edd36145656173/docs/plans/native-shadows) · [Source audit](../../research/native-shadows-2026-12-11/README.md) · [Earlier repairs](../../research/native-shadows-2026-12-11/review.md) · [Independent challenge](../../research/native-shadows-2026-12-11/good-enemy.md) · [Field review](../../research/native-shadows-2026-12-11/field-review.md) · [Production survey](../../research/native-shadows-2026-12-11/production-techniques.md) |

Update the affected work package with its code, rejected control, evidence scope and remaining exit. Keep results tied to their original build and rerun affected comparisons when inputs change.
