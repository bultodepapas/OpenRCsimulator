# Native C++ shadows for OpenRC Simulator

**VQ-04b-S00–S12 · Experimental standalone renderer · Status checked 15 December 2026 against source at [7b6dad8f6](https://github.com/bultodepapas/OpenRCsimulator/tree/7b6dad8f609df8c2c3eb4f1ae0d7de4b4a0e0fd3)**

**The standalone lab can fly and draw one Jensen Ugly Stik. Product integration has not started.** The [ONE-4d producer](../../../research/one-engine/stik/README.md) owns the 240 Hz session in a separate process. The [C++20 viewer](../../../native/README.md) receives accepted poses, shades the aircraft and a flat runway with hard or manual 2×2 PCF shadows and presents through Vulkan or Metal. The [simulator's Native setting](../shadows.md#current-player-controls) still selects Godot directional shadows, and neither the native physics extension nor the engine RT modes select this viewer. Replacing the product renderer needs a separate architecture decision, which does not exist.

[Status](#where-the-work-stands) · [Next work](#next-work) · [All 31 work packages](work-packages.md) · [Build and reproduce](../../../native/README.md#build-and-run) · [Acceptance cases Q01–Q45](qualification.md) · [Project priority](../../../ROADMAP.md#graphics-landscape-and-readability)

## What counts as done

- **Lab proof.** A frozen input, expected result and failing control establish one case on the tested build and device. Offline captures belong here.
- **Integrated flight.** After 1a, prove a live session in 5.1. The independent presenter owns the scene and material feed, receiver lighting, color, depth and final output. A shader, extension or texture fed back to Godot cannot close this gate.
- **Production cutover.** Qualify the complete package and fallback per platform in 5–7. Account for every consumer before removing an old producer.

## Where the work stands

The [register](work-packages.md) has 31 rows: 5 **Lab**, 11 **Partial**, 13 **Open** and 2 **Conditional**. Every Open row except the relocatable 5.1 diagnostic has no implementation in `native/`. Device results, pass counts and timings exist only as dated receipts in the [lab guide](../../../native/README.md); nothing in CI reruns them. The rendering team coordinates the owners named in each row. A later experiment can run while an earlier acceptance test remains open.

| Packet · VQ-04b steps | Code in the repository | What prevents closure |
| --- | --- | --- |
| [0 · S00/S11](work-packages.md#reference-and-device-controls) | Analytic shelter tape and independent ray oracle, M01–M17 vectors, 11 [reference programs](../../../research/native-shadows/README.md), fixed-tape pair statistics | Device identity and live-event joins for pair admission. No CI or Windows build (0.3). |
| [1 · S00/S01](work-packages.md#reference-and-device-controls) | Bounded tape reader and writer, rigid opaque mesh cook, hard depth, manual PCF, Off and fault injection on Vulkan and Metal | Material and deformation recipes in the cook, device precision, asynchronous diagnostics and recovery |
| [1a · S11 / ONE-4d](implementation.md#admission-of-a-live-producer) | Separate producer, neutral Stik asset, keyboard window (POSIX), ordered incident recorder, partial Metal display feedback | One session that joins input, operation, incident, pose, submission and display; final wreck ownership; Windows input |
| [2 · S03/S06/S07](work-packages.md#world-and-actor-depth) | Procedural receiver cuts, CPU cascade fit up to four layers (two on devices, orthographic), sector culling | Perspective pilot views, installed terrain and stable moving splits |
| [3 · S04/S05/S07](stik.md) | Stik articulation, flex, bounds, self-shadow, two-map apron split at fixed fade, phase and contact screens | Moving actor and world together, critical-part visibility, weak devices. No second aircraft (3.3). |
| [4 · S06/S08/S09](work-packages.md#field-lighting-and-activity-extensions) | Flat Club turf, two weather samples, geometric-horizon control | Scenery, water, foliage, clouds, local lights, other families and fleet. Not started beyond these lab controls. |
| [5 · S01/S02/S10](work-packages.md#product-integration-measurement-and-rollout) | Relocatable diagnostic, launch-time Off mode, limited Metal window recovery | Blocked on 1a. No settings import, simulator connection or supported package. |
| [6 · S03/S10/S11](work-packages.md#product-integration-measurement-and-rollout) | POSIX command backlog, held-depth reuse under fixed inputs, short timing trials | Comparable workloads, per-stage cost, memory, sustained flight and pilot review |
| [7 · S11/S12](work-packages.md#product-integration-measurement-and-rollout) | Release criteria only | No combination qualified for cutover. Not started. |

**Checked in this review.** On the Linux development VM with GCC 13.3, all 11 reference programs built with `-Werror` and passed. The lab's `shadow_cascades`, `shadow_sectors`, `gear_limits`, `shadow_handoff` and `display_order` tests passed when compiled directly, and the producer built with `-Werror` and answered its line protocol. The CMake suite, the OpenSSL-dependent tests and every device suite did not run: the VM had no CMake, no OpenSSL headers and a full disk. These checks show the CPU sources build and pass on one host; they add no device, timing or pilot evidence.

### What is sound

- The lab builds without Godot, an extension or engine assets, and it never feeds the 240 Hz solver. The product renderer is untouched.
- Results rest on independent oracles, deliberate failing controls and [mutations](../../../research/native-shadows/README.md). Device suites fail on skips, wrong diagnostics and reported validation hazards.
- Negative results are kept. The nose-tire screen, for example, records the hard-map failures rather than tuning them away.

### What needs correction

1. **No regression protection.** No workflow builds `native/` or runs its tests, so every "Lab" status depends on manual runs at older revisions. Step [0.3](work-packages.md#reference-and-device-controls) adds CI.
2. **Windows is unproven.** The Windows RTX 3090 host carries the dedicated flight comparisons in [optional ray tracing](ray-tracing.md), but no Windows build of this lab is recorded. The CMake files only select BCrypt there. [The viewer](../../../native/render/device/flight_pipe.hpp) reads its pipe through blocking `std::cin` outside POSIX, and [the keyboard launcher](../../../native/apps/shadow_lab/pilot.hpp) refuses non-POSIX hosts. A paused producer can therefore block the window's event pump.
3. **1a cannot close as built.** [The producer](../../../research/one-engine/stik/stream.cpp) accepts `--incidents` only with `--view` or `--live-view`, so incidents, timed stream and pilot window cannot be correlated in one session. That single trace is the 1a exit.
4. **Test hygiene.** `gear_limits`, `stik_bounds`, `flight_input`, `shadow_handoff`, `shadow_cascades` and `shadow_sectors` build without the strict floating-point flags that their libraries use. Metal validation is enforced by the [result checker](../../../native/render/device/check_run.cmake); Vulkan validation depends on the caller exporting layers. Pilot and window-pair tests are silently not registered when `xdotool` or `xvfb-run` is missing. The CPU tests also read `research/` and `tools/` files, so `native/` is not self-contained.
5. **Specification is far ahead of code.** Packets 4–7, H01–H10 and most of Q06–Q45 describe a production renderer that has no code and no adoption decision. Keep that detail as deferred design. Do not add production-renderer specification until 1a closes and an owner decides whether the standalone renderer should replace the product path. Lab work on packets 2–3 continues meanwhile.
6. **Shared step numbers.** This plan reuses the product plan's VQ-04b S numbers, and its packet numbers are local. Name the packet as well as the S step in commits, for example `VQ-04b-S11 (native 1a)`.

## Next work

0. **CI and Windows, 0.3.** Run the CPU suite in Linux CI, build the CPU targets on Windows and repair the test hygiene above. This is cheap and protects every later step.
1. **Session and platform, 1a.1–1a.3 / Q17, Q29.** Make one session trace a command through operation, incident, pose, submission and display. Test refusal, hold, strike, withdrawal, restore and reset with a blocked reader. Replace the blocking Windows reader and reproduce it on Windows. Repeat the [physical window trial](../../../native/README.md#restoring-the-metal-window) with the clipping correction and 350 ms pause guard. Missing events, final wreck ownership or unobserved display keep 1a open.
2. **World and aircraft, 2.1–3.2 / Q03–Q06.** Preserve the [combined apron](../../../native/README.md#stik-apron) as the full-draw control. Move the Stik through field fade with independently fitted grids, a second view and a forced failed fit. Require current coverage on roof, slope, aircraft and runway. Prove the enclosing backup or report a downgrade. The [flight runway](../../../native/README.md#runway-projection) is a separate flat-receiver experiment.
3. **QA and performance, 3.2a / Q03, Q19.** Run the [weak-device screen](gpu-routing.md#raster-first-on-weak-devices) before expanding content. Freeze the part IDs and [contact and display limits](qualification.md#contact-and-display-acceptance). Compare both headings, count missing and extra pixels, longest loss and signed gap at each lift. Keep full geometry and change one variable per pair. Repeat after 4.1 and 5.1.

Continue independent lab tests while 1a is open. Complete 1a before expanding to the fleet. Keep the existing flight package available for rollback. No second solver, second product window, synchronous texture shuttle or hidden engine fallback. A lab milestone never blocks a repair in the application; use the [incumbent comparison](qualification.md#compare-with-the-current-simulator) for S00/S11 work on main.

## What the measurements show

| Finding | Consequence for the next review |
| --- | --- |
| [Neutral asset](../../../native/README.md#neutral-stik-asset) and [flight reader](../../../native/presentation/stik_stream.cpp) share posed geometry across eye and depth. A strike changes the roster at the same tick. [Terminal holds](../../../native/README.md#runway-view) withdraw the source. | Keep operation and branch identities. A tick alone can select intact blades after a strike. Withdrawal still needs a visible aftermath owner. |
| [Two-map apron](../../../native/README.md#stik-split-control) keeps the actor through fixed fade on a common lattice. [Cascade](../../../native/README.md#cascade-fitting) and [sector](../../../native/README.md#sector-culling) checks run separately. | Combining these results cannot establish a moving world split. Compare nearest receiver and blocker IDs before filtering or tuning bias. |
| [Nose tire screen](../../../native/README.md#nose-tire-edge-check) found excessive gaps in 77 of 144 hard-map combinations and coverage failures in 120. Counts overlap. CPU refinement matched 1,104 stable leading edges, with unresolved samples in every combination. | A passing test can reproduce a quality failure. The CPU crop and the single-sample GPU runway projection answer different questions. Neither closes Q03. |
| [Low-sun depth correction](../../../native/README.md#low-sun-in-flight) reduced 40 disagreements to one in a specific 1080p RTX 3060 Ti view. It changes interpolation on covered samples. | Retain the coverage checks. Missing texels stayed missing. Measure the added fragment work separately. |
| [Metal keyboard trial](../../../native/README.md#restoring-the-metal-window) reached 274 confirmed frames before clipping ended it. [Four short M1 timing arms](../../../native/README.md#flight-timing) exceeded two 60 Hz refresh intervals at p95. Vulkan records queued presentation without a display timestamp. | Keep verified pixels, submitted frames, actual display and physical input latency separate. No sustained 60 Hz, Retina or pilot claim. |

Pass counts in the lab guide are snapshots at their dated revisions. Quote the dated receipt, never a single current total.

## Documents

| Document | Owns |
| --- | --- |
| [Work packages](work-packages.md) | Step register 0–7 with status and exits, analytic scene, geometry admission, frame publication, pair admission, production constraints |
| [Implementation](implementation.md) | Live producer and ONE boundary, event journal, in-memory frame contract, frame stages, Vulkan/Metal resource rules, shaders, invalidation, settings and fallback routing |
| [Math](math.md) | Coordinates, fit, caster admission, actor inset through world fade, filtering, bias and the numerical gates A–F |
| [Lighting](lighting.md) | Direct-light equation, geometric horizon, content contract, rotor exposure, clouds and water, local lights, Club runway lamps |
| [Stik flight](stik.md) | First landing comparison, final gear geometry, evidence streams, weather and holds |
| [Qualification](qualification.md) | Allocation budgets, comparison design, incumbent comparison, contact and display limits, Q01–Q45, metrics and release trace |
| [GPU routing](gpu-routing.md) | Device admission, weak-device raster screen, work counting, constant-comparison skips, RT preferences and promotion gates |
| [Optional ray tracing](ray-tracing.md) | Raster and RT ownership, coverage handoff, C++ boundaries and H01–H10. Raster can ship without RT once qualified. |

**Code and evidence.** The [lab guide](../../../native/README.md) owns build commands and dated device results. [Reference programs](../../../research/native-shadows/README.md) own the independent C++ checks and mutations. The [ONE-4d producer](../../../research/one-engine/stik/README.md) owns its protocol. The [11 December audit](../../research/native-shadows-2026-12-11/README.md) keeps the source survey, derivations M01–M17 ([math review](../../research/native-shadows-2026-12-11/math-review.md)), internal traces I01–I12, external sources, landing and field reviews, the [independent challenge](../../research/native-shadows-2026-12-11/good-enemy.md) and engine RT measurements, each tied to its recorded revision. The [original proposal at 3d94371b6](https://github.com/bultodepapas/OpenRCsimulator/tree/3d94371b6c090b16c80956bc94edd36145656173/docs/plans/native-shadows) and the [pre-consolidation plan at 7b6dad8f6](https://github.com/bultodepapas/OpenRCsimulator/tree/7b6dad8f609df8c2c3eb4f1ae0d7de4b4a0e0fd3/docs/plans/native-shadows) keep earlier wording.

Update the affected work package with its code, rejected control, evidence scope and remaining exit. Keep results tied to their original build and rerun affected comparisons when inputs change.
