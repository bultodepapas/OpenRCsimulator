# First Stik flight and landing

**VQ-04b-S04/S05/S07/S11 · 1a, 3.1–3.2a, 5.1** · [Order of work](work-packages.md) · [Review and calculations](../../research/native-shadows-2026-12-11/landing-review.md)

Prove a low pass and a loaded landing in both directions. The pilot needs to distinguish real wheel clearance from a missing shadow. Use the [work register](work-packages.md#world-and-actor-depth) for implementation status.

| Evidence available | What the comparison isolates | Limit |
| --- | --- | --- |
| [Neutral asset](../../../native/README.md#neutral-stik-asset), [stock comparison](../../../native/README.md#ugly-stik-comparison) and [landing endpoints](../../../native/README.md#landing-endpoints) | Full opaque geometry, hinge axes, linkages, gear and steering against authored poses and accepted 240 Hz samples | The offline tape cannot establish live session or display order. |
| [Runway view](../../../native/README.md#runway-view), [crosswind finals](../../../research/one-engine/stik/README.md#club-crosswind-finals) and [keyboard window](../../../native/README.md#keyboard-flight-window) | Reciprocal wheel events, [local weather](../../../native/README.md#club-weather-receipts) and [scripted Metal recovery](../../../native/README.md#pilot-timeline) | The [Club surface](../../../native/README.md#club-ground-registration) is flat. The [physical trial](../../../native/README.md#restoring-the-metal-window) ended early. |
| [Self-shadow](../../../native/README.md#stik-self-shadow), [independent grids](../../../native/README.md#independent-apron-grids) and [pilot lens cuts](../../../native/README.md#pilot-lens-cuts) | Reciprocal blocking through a field cutoff, forced fit failure, orthographic and perspective views | Synthetic receivers and selected ranges. Repeat with installed geometry and continuous camera motion. |
| [Gear phases](../../../native/README.md#stik-phase-search), [tire edges](../../../native/README.md#nose-tire-edge-check) and [matched rays](../../../native/README.md#matching-ground-rays-before-resolve) | Static lifts, [six moving contributions](../../../native/README.md#moving-gear-contributions) and two depth grids at the same fine sample positions | Matched rays cover west 2162–2164 near main gear contact. The nose wheel is still airborne. |

Keep the [simulator gear checks](../../../app/tests/test_gear_flex.gd) independent of the [standalone producer](implementation.md#admission-of-a-live-producer).

## Build the comparison

| Review | Input and owner | Evidence required before proceeding |
| --- | --- | --- |
| 0.1 · QA | Freeze one manifest of the [authored geometry](../../../assets/aircraft/ugly-stik-60/geometry.json), visual generator revision, neutral mesh, contact-to-part mapping, material masks, view, lens, primary direction, exposure and sample positions. | Hashes and installed contact order, distinct left/right IDs, axle center, clamp, sleeve, isolated wire and spring markers. Preserve an unmodified full-detail draw. A physical contact label alone cannot locate a rendered vertex. |
| 1a · Session | Reuse the [calm Club tape](../../../research/one-engine/stik/README.md#calm-club-launch) for loaded departure and return. Supply the accepted operation, tick endpoints, interpolation, installed backend, command and weather identities, current ownership and final camera. | Run a rejected step, held redraw and same-tick restore. The native session alone must produce the live data. The comparison build can record reference observations separately. |
| 3.1 · Presentation | Check the position streams below against the installed model. Replay unloaded, loaded, steering, release, hard impact and reassignment to wreck with fixed root tests first. | Identical effective positions in color and full-detail depth. Reject missed or repeated flex, incorrect side selection and stale bounds. No contact or visual adjustment feeds back into the 240 Hz solver. |
| 3.2–3.2a · Rendering | Draw the full split representation. Precompute the joint phase cases and run the [critical-part test](qualification.md#contact-and-display-acceptance). | Reproduce a missing wire with its sleeve intact. Measure first on the weakest named device. A failed part stays unqualified. Keep the complete current raster control available through the fade. |
| 5.1 · Platform and QA | Run real input, presentation and independent pilot trials. Reopen every failed case before promoting its profile. | Deliver synchronized wheel, shadow and display records in both directions. Keep recontacts, go-arounds and failed starts. No live completion credit for headless physics or a taped image. |

## Tail and strut checks

**3.1 · Rudder → elevator.** The [paired test](../../../native/README.md#rudder-and-elevator) isolates the moving skin under both lights and rejects stale depth. Keep the fin, linkage, ambient term and camera unchanged. The [flight comparison](../../../native/README.md#rudder-shadow-in-flight) repeats the omission at each wheel’s first compression and through held yaw and reset. Score [isolated light changes and triangle identity](../../../native/README.md#isolated-rays-and-triangle-attribution) separately. Repeat the [receiver identity check](qualification.md#receiver-identity) on accepted flight poses with the final camera and materials. Inspect wing-joint marks separately before changing bias.

**Known failure.** On Primis at 1080p, west tick 100 and its hold after partial reversal gave 7/8 dark-to-lit changes at 1024² and 8/8 at 2048². Only 6/8 and 5/8 respectively met the strict interior test. The [regression](../../../native/tests/shadows/tail_flight.py) requires those counts. Neither grid qualifies. Full reversal supplied no isolated rays. For each miss distinguish a triangle edge, a competing blocker and a missed depth sample before adjusting the map.

**3.2a · Nose strut.** The [seven-pose replay](../../../native/README.md#circuit-strut-visibility) explains the [five east-light failures](../../research/native-shadows-2026-12-16/README.md#captures-and-missing-evidence) at sampled positions. The alternate light exposes all five and hides the last endpoint. Preserve the failures. Extend the [moving controls](../../../native/README.md#moving-gear-contributions) to taxi and lift. Inspect the [partial-pixel losses](../../../native/README.md#runway-area-at-first-compression) on touchdown with matched receiver samples. The [side camera](../../../native/README.md#visible-wheel-separation) isolates each tire at first compression. Keep the [east-light pilot view](../../../native/README.md#changing-sun-azimuth) as a sleeve control. Change azimuth on the side camera for the right wheel before interpreting its gap. Keep zero-area controls unqualified. Use [six-part phase sweeps](../../../native/README.md#stik-phase-search) when a ray reaches the strut between taps. The main tires survive all sampled shifts but lose area on the coarse grid. Trace submission and bias when an expected map hit is missing on device.

**Next Q03 comparison.** Use the [same receiver](qualification.md#receiver-identity) and sample positions before averaging. Anchor both approaches at [first positive wheel travel](../../../research/one-engine/stik/README.md#club-crosswind-finals). Include the neighbouring ticks and keep the continuous sequence for streaks.

| Direction | First main contact | Second main contact | Nose |
| --- | --- | --- | --- |
| West | Right 2163 | Left 2166 | 2211 |
| East | Left 2160 | Right 2163 | 2209 |

The [ray test](../../../native/tests/shadows/station_rays.py) enforces coverage only on the three tyres. Find visible samples for the wire, left sleeve and nose hub as well. Record primitive, barycentrics, missed and extra area, signed gap and longest consecutive miss for each part through taxi, lift and landing. Keep occluded cases as controls. Apply the [per-part limits](qualification.md#contact-and-display-acceptance) at the specified scale. Magnify features below four reference pixels and leave unresolved cases open.

## Publish final geometry

The [wheel owner](../../../app/render/ground_gear.gd) applies steering before mapping world-up compression through the inverse parent basis. The [flex owner](../../../app/aircraft/ugly_stik_gear_flex.gd) runs after wheel placement. A held Stik root, a matching animation tick or a fresh rigid transform alone says nothing about final vertex positions.

1. **Cook once.** Preserve [relative blend order](../../../app/aircraft/ugly_stik_equipment.gd), rigid hardware masks, vertex ordering, indices, steering frame and authored length units. The two main straps share six signed translation channels. The nose wire has three plus an aft bow. Keep spring scale and slider displacement as separate transforms. Pin the rest mesh and channel basis together. Reject missing or reordered channels before any upload.
2. **Finalize once.** Obtain displayed compression with the same interpolation as color. A held endpoint uses fraction one. Apply steering, wheel placement, spring and flex, damage ownership and final pose before sealing the [position stream](implementation.md#in-memory-contract). Transform world-up displacement exactly once. A component's signed weight equals its local displacement divided by 0.1 m. Never normalize these weights to sum to one. A stream in final-position mode bypasses the morph calculation.
3. **Reuse where measured.** Start with a reference CPU evaluation of changed vertices only. For raster compare a shared vertex function against one materialized stream reused by color and depth. Ten binary32 weights take 40 B before alignment, transforms and metadata. A packed XYZ stream costs 12 B per vertex before padding. Weigh upload volume against repeated vertex work across views, cascades and local lights. Retain one strategy per qualified profile. Keep the stream lease alive through its last read.
4. **Bound first.** The [flight bounds](../../../native/README.md#per-surface-bounds) cover the two sampled poses. For each channel precompute per-axis minimum and maximum displacement on the installed primitive. For weight q add the smaller and larger of `q min` and `q max` to the corresponding rest bounds. Round outward including evaluation error. Transform all corners or use absolute basis extents. Enclose old and new geometry for invalidation. For motion between samples include interior extrema or use a certified full envelope. Test negative weights, flip winding, cap crossing, reset and a dirty region entirely outside the new bounds.
5. **Shade consistently.** Use deformed triangle edges to derive a geometric normal for offset and [per-direction sidedness](lighting.md#geometric-horizon). Reject invalid or degenerate derivatives. Authored shading normals may remain unchanged as in the existing blend, so do not use those to certify bias safety. An incompatible geometry generation cancels the affected RT domain under [H05c](ray-tracing.md#flexible-geometry-at-h05).

Run [stik.cpp](../../../research/native-shadows/stik.cpp). At one-sided +20 mm main compression, the opposite leg remains fixed, and clamp, midpoint and sleeve move 0, 6.25 and 20 mm. The nose test uses 0/42/43/44/60/0 mm. Inspect steering under bank, bow onset, cap, excess slider travel and release. Repeat with the real installed vertices and compare their visible depth and silhouette. The analytic markers are controls, not proof of actual geometry.

### From impact to moving wreck groups

The [first transfer](../../../native/README.md#first-impact-transfer) covers one stationary pose. Use the broken Club and intact rigid dives as controls for 1a.2. The [asset manifest](../../../native/assets/stik.json) lists 137 distinct path and surface pairs across 90 paths. A path alone can alias several surfaces. The two incident bits identify blade survival and airframe ownership. They cannot identify independent bodies.

The [classified packet](../../../research/one-engine/stik/README.md#classified-impact-packet) and [first crossing variant](../../../research/one-engine/stik/README.md#displayed-impact-packet) each use at most 510 of the 512 atomic bytes. Both supply the detected endpoint, class, contact, mass and normal energy before surface transfer. The second also records the displayed root. Neither carries fuel history. Preserve atomic publication and bind any additional data to the same accepted operation and epoch. A missing record must not pair a new pose with the previous crash.

The [prepared installation](../../../native/README.md#wreck-groups) matched triangle ownership, carried parts, replacements and fracture faces in twelve isolated cases. Four more matched initial placement on flat ground. The [connected trial](../../../native/README.md#classified-wreck-transfer) matched the class, initial releases, triangle counts and bounds in seven constant-mass cases. Three schedules matched at all 43 samples at 120 Hz. The [launch control](../../../native/README.md#launch-state) matches mass, centres, velocities, spin, collision bounds, scatter shares and energy spent before rebound. Keep the [zero-scatter conservation and sliding impact checks](../../../native/tests/shadows/stik_wreck.cpp) alongside the stock comparison. The observer advances release time with no intervening physics step. Recheck both comparisons after any installation change.

| Next 1a.2 check | Required result |
| --- | --- |
| Displayed first frame | Keep the [first contact check](#first-contact-pose). Compare moving parts, final eye and light positions in the complete [director](../../../app/render/crash/director.gd) frame. Check last displayed flight and first wreck vertices in one world frame. Separate root motion and ground correction from articulation. |
| Impact inputs | Preserve rigid point velocity, the gear-limit CG proxy and the C2 minimum for terminal soft hull rules. Compare [severity](../../../app/render/crash/severity.gd) with changing mass and multiple surfaces. Verify the director’s sampled mass and energy through [CR-AUD-07–09](../../../app/tests/test_crash_wreck.gd). Sample terrain for the initial correction. |
| Motion after release | Keep the tick 801 C4 control. Only the engine starts detached. Preserve the first delayed release at 25 ms and all 17 groups by 350 ms. Resolve the [measured divergence](#motion-control-for-1a2) before qualifying translation, rotation or terrain contact. Preserve single application of impulses and the old and new bounds of each moving caster. |
| Lost frame and recovery | The [live moving test](../../../native/README.md#live-moving-recovery) confirmed [seven Metal presentations](work-packages.md#regression-coverage-for-03). The [reader and completion checks](../../../native/README.md#live-moving-recovery) reject earlier inputs and injected stale receipts. Compare the final displayed pixels with the reference. Exercise outstanding device work across reset before allowing concurrent frames. Require a complete current roster with each surface once, including its owner, transform, bounds and caster eligibility. No repeat release on redraw. Join [Q17](qualification.md#fixture-register) and [Q29](qualification.md#integration-cases-for-the-current-source) in the same flight. |

Preserve activation order separately from delivery. [Wreck._process](../../../app/render/crash/wreck.gd) visits due groups in installation order on each visual update. A missed draw must not combine earlier updates into one new release batch. The [roll control](../../../native/README.md#wreck-groups) shows why it matters for a child inheriting its parent's lift.

#### First contact pose

15 December 2026 · 1a.2 · [Test procedure](../../../research/one-engine/stik/README.md#compare-launch-and-motion). [Main](../../../app/main.gd) selects the first available hull crossing before the crash director starts the wreck. The fraction measures time within the last 240 Hz step. It differs from the engine’s render interpolation clock. A gear limit has no hull crossing. The [native option](../../../native/README.md#first-crossing) applies the estimated pose to geometry and keeps the detected attitude for velocities.

On Debian 13 x86-64 with GCC 14.2 and Godot 4.8 beta 2 the [observer](../../../research/one-engine/stik/compare_impact.gd) compared both poses and the crossing fraction against the stock snapshot. The first distance below is the change in CG position before floor correction. The last two columns compare moving body origins with the stock wreck when **both** start at the displayed pose.

| Profile · tick · pitch command | Fraction | CG displacement (mm) | Moving samples | Mean error (mm) | Peak error (mm) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rigid · 801 · −0.29 | 0.183783 | 91.42 | 672 | 174.80 | 1,832.02 |
| Soft · 801 · −0.29 | 0.193348 | 85.86 | 672 | 84.91 | 732.12 |
| Club east · 281 · −0.8 | 0.463261 | 33.41 | 83 | 1.56 | 10.65 |
| Club west · 419 · −0.29 | 0.330319 | 41.42 | 43 | 1.56 | 4.51 |
| Club east gear · 838 · −0.09 | 1 (fallback) | 0 | 43 | 2.59 | 4.20 |

**Placement before motion.** With the release clock running and the physics solver held, 1,471 visible owner records across 173 samples matched the [launch checks](../../../research/one-engine/stik/README.md#compare-launch-and-motion). The maximum error in a visible bound was 0.240 µm rounded up. The four east and runway cases ran through 350 ms. The west comparison covered the first pose only. With dynamics enabled, all five cases matched the release masks at all 43 ages. The trajectories still diverged.

**Visibility.** Under Xvfb at 1920×1080 on the RTX 3060 Ti, the 45° east launch check failed on the initial west aircraft, before impact. A separate CPU raster of the strut alone covered 192 texels. The complete reference placed role 0 closer at all 192 and the device depths matched within 0.00025. At 5° north the west impact exposed 177 strut texels with zero missing depths. Conversely, both tick 801 impacts failed at 5° north. All 143 isolated strut texels lay behind role 0 in each case. Keep the visibility failures.

**Next motion check.** Gear group 7 reached both C4 position peaks at frame 42. At release (frame 10) the origin errors were 18.2 and 17.9 mm. At frame 11, rigid partner masks matched on both ticks (9217 then 9216) yet the speed error reached 5.02 m/s. One frame later the second tick retained group 10 in C++ only and the speed error reached 10.92 m/s. Compare contact points, normal and friction impulses on groups 7, 10 and 13 from the same starting pose. Matching overlap masks alone cannot close this case.

**Prepared articulation.** The stock Stik collects no live pose sources. After preparation, the observer changed the propeller phase, elevator, steering and left wheel. Their initial wreck orientations matched the prepared copy, including an immediately reparented propeller. The broken Club cases kept the stubs. This reproduces a visible discontinuity in the [prepared twin](../../../app/render/crash/wreck.gd).

**Live articulation.** The standalone [articulated transfer](../../../native/README.md#articulated-transfer) freezes the detected surface angles, steering and suspension with wheel angles through contact and the last flying propeller angle. The prepared option remains the stock control. In a common model frame, intact and broken rosters preserved every original triangle corner at 0, 80 and 350 ms with a fixed nonneutral pose. The three moving fracture strips followed their hinges. This isolates reparenting. Actual successive frames also include flight motion, changes in compression and launch lift.

**First-frame clearance · 16 December 2026.** The [five cases](../../../native/README.md#articulated-transfer) retain the same displayed pose, launch lift and active collision support between prepared and articulated meshes. These two Club launches have no detached groups yet. The collision box ends 15 mm above a flat plane in both. Values below are millimetres. Negative Y is below the plane.

| Profile · tick | Launch lift | Lowest prepared Y | Lowest articulated Y before → after lift | Lowest articulated role | Nose Y extended → compressed after lift |
| --- | ---: | ---: | ---: | --- | ---: |
| West · 419 | 255.03 | 130.74 | −6.31 → 248.72 | 0 (unclassified geometry) | 130.75 → 267.05 |
| East · 838 | 206.06 | 87.85 | −7.57 → 198.49 | 2 (right main wheel) | 87.92 → 208.22 |

The prepared minimum is the nose wheel in both cases. Changing only nose compression moves that wheel 136.30 and 120.30 mm respectively. The whole-pose change also switches the lowest part. [Launch placement](../../../native/presentation/stik_launch.cpp) lifts the prepared box before releasing groups. The visible geometry receives the same lift even when its lowest point barely crosses the plane. This gap exists before shadow sampling.

**Club contact terrain · 16 December 2026 · [`6f7046c2b`](https://github.com/bultodepapas/OpenRCsimulator/commit/6f7046c2b8179a46d0bc64475b617a6301ce5b55).** A separate CPU observer on Uranio (Debian 13, GCC 14.2) sampled the [installed surface table](../../../research/one-engine/stik/final.inc). Use the first impact from each Club [case](../../../native/tests/shadows/crossing.py) twice, prepared and articulated. In the east-facing coordinate convention, recover CG-relative metres from the [submitted mesh](../../../native/presentation/stik_stream.cpp). For each indexed corner subtract [terrain height](../../../research/native-kernel/src/nk_terrain.hpp) at `(viewNorth − Z, viewEast + X)` from runway-relative Y. Minimize that difference separately over all 528,006 corners and over each wheel's 4,728 corners. Subtract the common lift for the pre-correction values. No group has detached here.

| First articulated pose | Left / right / nose before lift (mm) | Overall minimum before → after lift (mm) | Closest role |
| --- | ---: | ---: | --- |
| East · 281 | 377.09 / 384.36 / 53.53 | +2.12 → 135.89 | 0 |
| West · 419 | 47.54 / 55.71 / 14.28 | −4.70 → 250.33 | 0 |
| East · 838 | −0.59 / −0.60 / −0.92 | −0.92 → 205.14 | 3 (nose wheel) |

At tick 838 the closest role changes from the right main on the plane to the nose on the relief. Sampling terrain only under the lowest flat vertex misses this. All reported extrema lie in rough grass. A separate three-wave evaluation checked height at each extremum within 0.1 nm. Two runs produced identical samples (`floor-samples.txt` SHA-256 `ea63ade27ee061871c1889f3db0b5a8e8bcbb4067f2a6b50a25546710bf2c00c`).

#### Posed mesh clearance

16 December 2026 · 1a.2. [Mesh floor](../../../native/README.md#posed-mesh-floor) replaces the box floor test for both placement and movement in an opt-in diagnostic. These are the same first articulated poses with two support policies. All distances are vertical and in millimetres. The last two columns evaluate the submitted geometry against Club contact relief after launch.

| Profile · tick | Box lift | Mesh lift | Minimum gap with box lift | Minimum gap with mesh lift |
| --- | ---: | ---: | ---: | ---: |
| East · 281 | 133.76 | 0.64 | 135.89 | 2.76 |
| West · 419 | 255.03 | 6.31 | 250.33 | 1.61 |
| East · 838 | 206.06 | 7.57 | 205.14 | 6.65 |

**Surface check.** On Uranio, check the interior of all 176,002 submitted triangles per pose, including 1,576 per wheel. Each lies entirely in the rough region. For [the three waves](../../../research/native-kernel/src/nk_terrain.hpp) the sum of amplitude times squared spatial frequency bounds the height Hessian norm by 0.597 m⁻¹. Use 0.8 m⁻¹. For maximum horizontal edge length `d` metres the minimum vertex gap minus `0.4 d²` bounds the triangle gap from below by linear interpolation. Subdivide at edge midpoints until this lower bound is within 1 µm of the best sampled gap or higher. Repeat for each wheel separately. The interior check found no smaller gap than the vertices at this tolerance. Two runs gave identical results (`sample.txt` SHA-256 `615130083e524fa20641b5362a8c956a449b1317ece807f09a833e4bc229f61d`).

**Motion.** All five [flight cases](../../../native/tests/shadows/articulated.py) start within 2 µm of the flat plane. No submitted owner crossed it by more than 2 µm over 43 ages through 350 ms. The release roster, masses, centres, collision boxes and allocated energy matched the prepared support control at each age. The effect of different impulses on trajectory accuracy remains open.

**Short CPU comparison.** Uranio, GCC 14.2 Release, [mesh floor input digest](work-packages.md#regression-coverage-for-03). Time `FlightInput::next` on the 47 records from [each scripted case](../../../native/tests/shadows/articulated.py). Use a fresh reader per arm. Warm up both options once, repeat box/box, then alternate box/mesh and mesh/box twice each. Subtract box time from mesh time within pairs and take the median. Motion uses the median per arm across visual frames 1–42. Restore rebuilds frame 42 after the held pose. Values in ms exclude the producer, rendering and display.

| Profile | Support construction | Impact A/A | Extra at impact | Extra per moving pose | Extra on restore |
| --- | --- | ---: | ---: | ---: | ---: |
| Rigid · 801 | Second mesh | −0.018 | 35.848 | 0.537 | 51.694 |
| Rigid · 801 | Shared mesh | +0.003 | 2.579 | 0.474 | 14.585 |
| East · 838 | Second mesh | +0.035 | 35.419 | 0.025 | 36.159 |
| East · 838 | Shared mesh | −0.041 | 2.427 | 0.038 | 3.753 |

Building the [tree](../../../native/presentation/stik_floor.cpp) during mesh emission removed about 93% of the extra impact time in both trials. The optimized reader still took 33.29 ms to restore the rigid case and 10.98 ms for east. The small east motion change is inconclusive. One original pair changed sign. Profile restore and memory before considering a default change. These short trials do not measure sustained frame delivery.

Result SHA-256 for the second mesh was `3f6709e8f4c7a1c36003851123287970dc4254d84ae003253d5f6bbd3cc3b621` and for shared emission `6a7322a35636e21db04381d492a198007fa69d6965984d1dcbbeb1060b89211c`. The latter used the optimized runtime before the final test-only extension to all release prefixes.

**Limits.** The viewer still draws a flat runway. Compare the actual tire patch, rendered field triangles and contact terrain in flight. For the two C4 cases the starting pose can change release order and contact partners. Keep the following detected control separate from these results.

#### Motion control for 1a.2

**Still open.** The following results use `--breakup` at the detected endpoint. On Debian 13 x86-64 (GCC 14.2, Godot 4.8 beta 2, 15 December 2026) the [moving observer](../../../research/one-engine/stik/README.md#classified-impact-packet) sampled 43 ages through 350 ms at 120 Hz. Each visible group at each age contributes one sample. Compare the same three impacts before and after the [contact solver change](../../../native/README.md#motion-after-impact). The [prior run and isolation trials](https://github.com/bultodepapas/OpenRCsimulator/blob/a0a94f5139756b28e96dbc8e5b850f742d647015/docs/plans/native-shadows/stik.md#motion-control-for-1a2) include the collision-layer control, visible floor penetration and rejected face and sweep variants.

| Impact | Samples | Mean origin error before → after (mm) | Peak (mm) | Core at 350 ms (mm) | Mean rotation error before → after | Peak rotation error |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Rigid C4, tick 801 | 680 | 217.1 → 162.2 | 1,412.8 | 76.9 | 38.88° → 30.38° | 177.6° |
| Soft C4, tick 801 | 677 | 119.4 → 68.4 | 291.2 | 80.1 | 20.82° → 19.47° | 178.4° |
| Club east C3, tick 281 | 83 | 1.73 → 1.75 | 11.8 | 11.6 | 0.71° → 0.70° | 6.2° |

The [stationary launch checks](../../../research/one-engine/stik/README.md#classified-impact-packet) isolate release from motion. With motion enabled the active groups, masses, centres, local collision boxes and energy shares still matched at the observer tolerances. Count each body active before a tick once. Godot reports solver contacts and C++ counts overlaps during any substep. A different report can indicate a timing difference, even without a physical impulse.

| Impact | Different partner sets before → after / body ticks | Peak velocity error (m/s) | Peak spin error (rad/s) | Ground masks, Godot / C++ |
| --- | ---: | ---: | ---: | ---: |
| Rigid | 414 → 474 / 1,324 | 10.87 | 239.60 | 24 / 24 |
| Soft | 321 → 178 / 1,318 | 2.09 | 52.56 | 16 / 16 |
| Club east | 7 → 7 / 162 | 1.22 | 11.87 | 9 / 9 |

The rigid peak spin error increased from 235.36 to 239.60 rad/s. The Club mean position error increased by 0.022 mm. The [CPU regression](../../../native/tests/shadows/aftermath.py) allows 2° at two diagnostic ages and requires the observed C4 ground rosters at 350 ms. These are local regression limits. Full trajectory and displayed shadow acceptance remain separate.

- **Rigid gear#2 (9), frame 4.** Rotation error fell from 21.40° to 0.48° and position error from 102.7 to 88.0 mm. The propeller still touched down at frame 41 in C++ and 42 in Godot. Omitting only the swept gear/propeller projection on tick 7 of the earlier solver reduced gear error to 29.5 mm but lost that ground hit. Keep the third-box and visible-floor controls.
- **Soft left wing (1), frame 8.** Rotation error fell from 7.02° to 0.90° and position error from 62.2 to 17.2 mm. The two extra wing ground hits disappeared. The rudder (14) now has the largest translation error at frame 42 and the elevator (13) the largest rotation error at frame 41.
- **Next rigid checks.** Both wings differed in partner sets on 67 ticks each. At frame 42 C++ still reports mutual overlap. Godot reports only the left wing touching the core. Separate overlap correction from physical closing speed without postponing a real swept strike. Trace gear (7) through frames 9–12 and its position peak at frame 42. Check the rotation peak on gear#2 (9) at frame 27. Compare impulses and contact points at equal starting poses.

**Moving shadow checks.** Generate the [three sample streams](../../../research/one-engine/stik/README.md#classified-impact-packet). Run `flight` without `--present` for checked east light or `flight-north` for north. To isolate a late age, generate two `V` slots per frame and retain only the initial aircraft and the chosen `sN` packet. Preserve the [part and self-shadow limits](../../../native/render/device/stik_check.cpp).

15 December 2026 · [Contact solver revision](work-packages.md#regression-coverage-for-03). The RTX 3060 Ti under 1920×1080 Xvfb and the M1 at 2560×1600 offscreen gave the following results. Each ran 15 additional sequences totalling 270 submissions with the same inputs as 1920×1080 lavapipe. Fourteen sequences passed. A hidden strut failed the required depth check at soft s90. Separate trials below cover the alternate views and Club.

| Sparse input | Result |
| --- | --- |
| Rigid C4, s29 and s33 | Both directions passed at both ages. |
| Club C3, s2 and s43 | At 45° neither direction exposes the nose strut at s2. At s43 only north passes. At 5° both directions passed at both ages. |
| Soft C4, s27, s29 and s90 | Both 45° views passed through s29. At s90 north passed and east lost the strut. Both 5° views passed at all three ages. |

Each full run includes launch and 43 ages starting at impact. Off passed in both directions on both devices with launch, impact and frames 2, 29, 42 and 960 for each stream.

| Light | Rigid and soft C4 | Club C3 |
| --- | --- | --- |
| 45° east | Both devices passed. | Strut occluded at s2. |
| 45° north | No strut witness at impact. | No strut witness at impact. |
| 5° east | Metal passed at both sizes. Vulkan passed on the RTX 3060 Ti and lavapipe. | All four configurations passed. |
| 5° north | No strut witness at impact. | Both devices passed. |

**Soft s90.** In a separate CPU raster of role 5 alone, 45° east exposed 27 texels. Role 0 was closer at all 27 in the full reference. Both Vulkan depth maps matched those nearer depths within 0.00025. At 5° east all 19 visible strut texels met the depth limit on all three configurations. On each, the [checked and direct images](../../../native/tests/shadows/aftermath.py) matched at launch, s27, s29 and s90 under 45° north and both 5° views. Keep the east failure separate from the [earlier pose](https://github.com/bultodepapas/OpenRCsimulator/blob/a0a94f5139756b28e96dbc8e5b850f742d647015/docs/plans/native-shadows/stik.md#motion-control-for-1a2).

**Club strut visibility.** On the M1 at Club s2, rasterizing only role 5 in the 45° CPU light view exposed 184 nose strut texels east and 260 north. Role 0 was closer at every one in the complete reference. The device test also uses `flight-low-north` on the same motion. Before and after engine release (s2 and s43), all 192 and 173 strut texels respectively met the depth limit. The checked and direct images agreed on Xvfb and offscreen Metal.

**Depth precision.** At soft s27 east on the M1, [ordinary depth](https://github.com/bultodepapas/OpenRCsimulator/commit/36436e6f29fc0445ae27cc15ae68395482c32737) produced 25 extra and 25 missing shadows at 2560×1600. These 50 differences shared ten shadow texels, seven caster triangles and nine receiver triangles. Evaluating each caster plane at the covered sample reduced the count to two extra and two missing among 32,873, below the unchanged limit of 37. Disagreement against sampled GPU depth went from three to four. At 1920×1080 Metal dropped from 20 differences to zero. Vulkan had four out of 17,786 against a limit of 22. The extra fragment cost remains unmeasured.

**Camera depth at 5° east.** At 1920×1080 the [previous reference](https://github.com/bultodepapas/OpenRCsimulator/commit/f08a8af0c38a3413c1af64b3ed49205d8f598f7e) differed from lavapipe at 180 rigid and 211 soft impact pixels. Only one per case had the wrong role. Applying projected depth on the M1 instead increased differences from 1 and 13 to 183 and 204. The [independent control](../../../native/README.md#flight-camera-depth) now selects the camera convention once, without consulting any aircraft pixels.

15 December 2026 · Three `flight-low` streams of 44 submissions each per configuration. Each pair gives rigid then soft `snapped_eye` mismatches. The limit remains 150 per image. Club peaks were 2, 2, 3 and 6 in table order. Xvfb and offscreen tests exclude physical display timing.

| Configuration | Measured plane | At impact | Peak over each stream |
| --- | --- | ---: | ---: |
| Vulkan lavapipe, Xvfb 1920×1080 | Projected | 1 / 1 | 2 / 2 |
| Vulkan RTX 3060 Ti, Xvfb 1920×1080 | Snapped | 1 / 1 | 14 / 24 |
| Metal M1, offscreen 1920×1080 | Snapped | 1 / 13 | 14 / 18 |
| Metal M1, offscreen 2560×1600 | Snapped | 3 / 0 | 22 / 41 |

## Keep three evidence streams separate

- **Repeatable physical reference.** Use the [landing driver](../../../app/tests/landing_test_driver.gd) and [card](../../../app/tests/crosswind_landing_card.gd) as comparison sources. Record event ordinal, installed wheel ID, before/after ticks, signed clearance and [endpoint compression](../../../app/tests/crosswind_wheel_metrics.gd). Preserve every downward crossing, including multiple wheels on one tick. The card's regular 0.1 s samples are 24 ticks apart. They cannot timestamp first touch. A contact crossing is bracketed by the two endpoints. Keep the previous tick's loads separate from any endpoint recomputation.
- **Deterministic rendering.** At each displayed sample join accepted operation, exact interpolation, pose and vertex revisions, view and display sequence. Use that displayed geometry for the ray reference. Compare the same receiver at both shadow settings. Preserve event-to-first-visible-response latency separately. A frame interpolated before compression can legitimately show clearance after a newly accepted physical crossing.
- **Manual flight.** The incumbent [approach option](../../../app/main.gd) accepts `--approach=east` or `--approach=west` for the default manual Stik on the default runway. Use [the practice deck](../../../research/rc-airfield-wind/pilot_deck.py) for control recordings with the weather digest. Scripted, capture, trace and visual-pose combinations are rejected. Keep manual observations and input response independent from the rendering tape. An ORFL recording alone does not specify the displayed flex, camera or lighting.

## Weather and holds

Use calm and the [traveling crosswind](../../../app/data/scenarios/traveling_crosswind_final_v1.json) on reciprocal finals. The [start](../../../app/scenarios/runway_approach.gd) uses 12 m/s airspeed, 6 m height and 94 m before the threshold. Let the session install reset-time wind once. Do not use a constant 12 m/s ground path to label live frames. Check refused trim, a blocked course and radio hold. Recheck actual backend admission and solver identity per arm.

1. Carry field version, digest, accepted weather epoch, sample location, accepted time, displayed deformation phase and bound revision. A single aircraft-position [wind observation](../../../app/sim/flight_session.gd) cannot certify a windsock or every tree. Use the same accepted local sample for each object's color, bounds and shadow. Start with direct per-object observations on a few controls. Test cell reuse only against measured displacement error. No new random draw or per-tap weather solver.
2. In the [v3 band](../../../research/native-kernel/src/nk_spatial_weather.hpp) fixture, subtract the matched background. At epoch time zero, 6 m height, east offsets −100, −50, 0, 50, 100 m give northward increments 0, −0.84375, −2, −0.84375, 0 m/s. At ten seconds shift all sample sites +10 m east and expect the same differences. Include a stationary mast and a moving actor simultaneously. Reject applying one vector globally, adding drift twice or moving the phase while user-held.
3. Reuse [held linkage and root](../../../app/main.gd) separately from camera, light and weather validity. Change spring state, paint coverage, sky and magnifier one at a time with a fixed root. The first exposed frame must reflect each change. Verify zero repeated geometry preparation for a fully unchanged hold and fresh data on resume. Keep [current menu evidence](../menu-performance.md) under its original workload.
