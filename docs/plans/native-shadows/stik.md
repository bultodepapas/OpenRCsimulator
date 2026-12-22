# Stik flight and landing in the lab

**VQ-04b-S04/S05/S07/S11 · 1a, 3.1–3.2a, 5.1.** The reference aircraft of the [standalone lab](README.md). Status rows are in the [register](work-packages.md#world-and-actor-depth).

**Goal.** Prove a low pass and a loaded landing in both directions. A pilot must be able to tell real wheel clearance from a missing shadow.

**Open defects.** [Partial rudder reversal](#tail-and-strut-checks) loses strict self-shadow rays. The nose strut and nose tire lose or gain shadow near contact. [Wreck paths](#motion-control-for-1a2) differ from Godot. The box floor test [lifts a wreck](#posed-mesh-clearance) by up to 255 mm.

The full dated measurements, hashes and per-device tables are in the [earlier version](https://github.com/bultodepapas/OpenRCsimulator/blob/19a6452b2/docs/plans/native-shadows/stik.md) and [native/README.md](../../../native/README.md).

## What the lab covers

| Evidence | What it isolates | Limit |
| --- | --- | --- |
| [Neutral asset](../../../native/README.md#neutral-stik-asset), [stock comparison](../../../native/README.md#ugly-stik-comparison), [landing endpoints](../../../native/README.md#landing-endpoints) | Opaque geometry, hinges, gear and steering against authored poses and 240 Hz samples | An offline tape proves no live order. |
| [Runway view](../../../native/README.md#runway-view), [crosswind finals](../../../research/one-engine/stik/README.md#club-crosswind-finals), [keyboard window](../../../native/README.md#keyboard-flight-window) | Wheel events both ways, [weather](../../../native/README.md#club-weather-receipts), [scripted Metal recovery](../../../native/README.md#pilot-timeline) | The [Club surface](../../../native/README.md#club-ground-registration) is flat. The [physical trial](../../../native/README.md#restoring-the-metal-window) ended early. |
| [Self-shadow](../../../native/README.md#stik-self-shadow), [independent grids](../../../native/README.md#independent-apron-grids), [lens cuts](../../../native/README.md#pilot-lens-cuts) | Blocking both ways through a field cutoff, forced fit failure, two projections | Synthetic receivers and chosen ranges. |
| [Gear phases](../../../native/README.md#stik-phase-search), [tire edges](../../../native/README.md#nose-tire-edge-check), [matched rays](../../../native/README.md#matching-ground-rays-before-resolve) | Static lifts, [six moving parts](../../../native/README.md#moving-gear-contributions), two grids at the same fine samples | Matched rays cover west 2162–2164 only. The nose is still airborne. |

Keep the game's [gear checks](../../../app/tests/test_gear_flex.gd) independent of the [lab producer](implementation.md#admission-of-a-live-producer).

## Build the comparison

| Review | Input | Evidence before proceeding |
| --- | --- | --- |
| 0.1 · QA | One frozen manifest of [authored geometry](../../../assets/aircraft/ugly-stik-60/geometry.json), generator, mesh, contact-to-part map, materials, view, lens, light and samples | Hashes, contact order, left/right IDs, axle, clamp, sleeve, isolated wire and spring markers. A contact label does not locate a rendered vertex. |
| 1a · Session | The [calm Club tape](../../../research/one-engine/stik/README.md#calm-club-launch) with operation, endpoints, interpolation, backend, commands, weather, ownership and camera | A rejected step, held redraw and same-tick restore. The native session alone produces the live data. |
| 3.1 · Presentation | The [streams below](#publish-final-geometry): unloaded, loaded, steering, release, hard impact, transfer to wreck. Fixed root first. | Identical positions in color and depth. Reject missed or doubled flex, wrong side and stale bounds. Nothing feeds back into the solver. |
| 3.2–3.2a · Rendering | The full split representation, joint phases and the [critical-part test](qualification.md#contact-and-display-acceptance) | Reproduce a missing wire with its sleeve intact. Weakest named device first. Keep full raster through the fade. |
| 5.1 · Platform, QA | Real input, presentation and pilot trials | Synchronized wheel, shadow and display records both ways, including bounces, go-arounds and failed starts. |

## Tail and strut checks

**3.1 · Rudder → elevator.** The [paired test](../../../native/README.md#rudder-and-elevator) isolates the moving skin and rejects stale depth. The [flight comparison](../../../native/README.md#rudder-shadow-in-flight) repeats it at each wheel's first compression, in held yaw and after reset. Next, repeat the [receiver identity check](qualification.md#receiver-identity) on accepted poses with the final camera and materials. Score [light changes and triangle identity](../../../native/README.md#isolated-rays-and-triangle-attribution) separately, and inspect the wing-joint marks before changing bias.

**Known failure.** On Primis at 1080p, west tick 100 and its hold after partial reversal gave 7/8 dark-to-lit changes at 1024² and 8/8 at 2048². Only 6/8 and 5/8 met the strict interior test. The [regression](../../../native/tests/shadows/tail_flight.py) expects these counts. **Neither grid qualifies.** For each miss separate a triangle edge, a competing blocker and a missed depth sample first.

**3.2a · Nose strut.** The [seven-pose replay](../../../native/README.md#circuit-strut-visibility) explains the [five east-light failures](../../research/native-shadows-2026-12-16/README.md#captures-and-missing-evidence): another part hides the strut. The alternate light shows all five and hides the last endpoint. Keep both results. Then:

- Extend the [moving controls](../../../native/README.md#moving-gear-contributions) to taxi and lift. Inspect [partial-pixel losses](../../../native/README.md#runway-area-at-first-compression) on touchdown with matched samples.
- Use the [side camera](../../../native/README.md#visible-wheel-separation) for each tire and the [east-light view](../../../native/README.md#changing-sun-azimuth) as a sleeve control. Change azimuth before judging the right wheel's gap.
- Zero-area controls stay unqualified. The main tires survive all sampled shifts but lose area on the coarse grid.
- Use [phase sweeps](../../../native/README.md#stik-phase-search) when a ray reaches the strut between taps. Trace submission and bias when an expected hit is missing on the device.

**Next Q03 comparison.** Same [receiver](qualification.md#receiver-identity) and samples before averaging. Anchor at [first positive wheel travel](../../../research/one-engine/stik/README.md#club-crosswind-finals), with the neighboring ticks and the continuous sequence for streaks.

| Direction | First main | Second main | Nose |
| --- | --- | --- | --- |
| West | Right 2163 | Left 2166 | 2211 |
| East | Left 2160 | Right 2163 | 2209 |

The [ray test](../../../native/tests/shadows/station_rays.py) enforces coverage on the three tires only. Add wire, left sleeve and nose hub. Record primitive, barycentrics, missed and extra area, signed gap and longest miss per part. Apply the [per-part limits](qualification.md#contact-and-display-acceptance). Magnify features below four reference pixels.

## Publish final geometry

In the game the [wheel owner](../../../app/render/ground_gear.gd) applies steering before mapping compression through the inverse parent basis, and the [flex owner](../../../app/aircraft/ugly_stik_gear_flex.gd) runs after it. A held root, a matching tick or a fresh rigid transform says nothing about final vertices.

1. **Cook once.** Keep [blend order](../../../app/aircraft/ugly_stik_equipment.gd), rigid masks, vertex order, indices, steering frame and units. The two main straps share six signed channels. The nose wire has three plus an aft bow. Spring scale and slider travel are separate transforms. Pin rest mesh and channel basis together. Reject missing or reordered channels.
2. **Finalize once.** Use the same interpolation as color, with fraction one for a held endpoint. Apply steering, wheel placement, spring, flex, damage and pose before sealing the [position stream](implementation.md#in-memory-contract). Transform world-up displacement exactly once. A signed weight is local displacement divided by 0.1 m. Never normalize weights to one. A final-position stream skips the morph.
3. **Reuse where measured.** Start with a CPU evaluation of changed vertices. Then compare a shared vertex function with one stream reused by color and depth. Ten binary32 weights are 40 B. Packed XYZ is 12 B per vertex. Keep one strategy per qualified profile.
4. **Bound first.** The [flight bounds](../../../native/README.md#per-surface-bounds) cover two sampled poses. Per channel precompute displacement extrema per axis. For weight q add the smaller and larger of `q min` and `q max` to the rest bounds. Round outward. Enclose old and new geometry, and interior extrema between samples. Test negative weights, flipped winding, cap crossing, reset and a dirty region outside the new bounds.
5. **Shade consistently.** Derive the geometric normal from deformed edges for offset and [sidedness](lighting.md#geometric-horizon). Authored shading normals may stay and cannot certify bias. A stale geometry generation cancels the RT domain under [H05c](gpu-routing.md#flexible-geometry-at-h05).

Run [stik.cpp](../../../research/native-shadows/stik.cpp). At one-sided +20 mm main compression the other leg stays fixed, and clamp, midpoint and sleeve move 0, 6.25 and 20 mm. The nose test uses 0/42/43/44/60/0 mm. Inspect steering under bank, bow onset, cap, excess travel and release, then repeat with installed vertices.

### From impact to moving wreck groups

The [asset manifest](../../../native/assets/stik.json) lists 137 path and surface pairs on 90 paths, so a path alone can alias several surfaces. The two incident bits give blade survival and airframe ownership. They do not identify bodies. The [classified packet](../../../research/one-engine/stik/README.md#classified-impact-packet) and [first-crossing variant](../../../research/one-engine/stik/README.md#displayed-impact-packet) use at most 510 of 512 atomic bytes. A missing record must never pair a new pose with an older crash.

**In place.** [Prepared groups](../../../native/README.md#wreck-groups) match Godot in ownership, parts and fracture faces. The [connected trial](../../../native/README.md#classified-wreck-transfer) matches class, first releases, triangle counts and bounds in seven constant-mass cases. The [launch control](../../../native/README.md#launch-state) matches mass, centers, velocities, spin, boxes and energy. Keep the [conservation checks](../../../native/tests/shadows/stik_wreck.cpp) and rerun both after any installation change.

| Next 1a.2 check | Required result |
| --- | --- |
| First displayed frame | Keep the [first-contact check](#first-contact-pose). Compare moving parts, eye and lights in the full [director](../../../app/render/crash/director.gd) frame. Separate root motion and ground correction from articulation. |
| Impact inputs | Keep rigid point velocity, the gear-limit CG proxy and the C2 minimum. Compare [severity](../../../app/render/crash/severity.gd) with changing mass and several surfaces. Verify mass and energy through [CR-AUD-07–09](../../../app/tests/test_crash_wreck.gd). |
| Motion after release | In the tick 801 C4 only the engine starts detached, the first delayed release is at 25 ms and all 17 groups are free by 350 ms. Resolve the [divergence](#motion-control-for-1a2) first. Apply impulses once and keep old and new bounds. |
| Lost frame and recovery | The [live moving test](../../../native/README.md#live-moving-recovery) confirmed seven Metal presentations and rejects stale receipts. Compare final pixels with the reference. Test device work outstanding across reset before allowing concurrent frames. Require each surface once. Join [Q17](qualification.md#fixture-register) and [Q29](qualification.md#integration-cases-for-the-current-source) in one flight. |

The game's [`Wreck._process`](../../../app/render/crash/wreck.gd) visits due groups in installation order at each visual update. A missed draw must not merge earlier updates into one batch. The [roll control](../../../native/README.md#wreck-groups) shows why.

#### First contact pose

[Procedure](../../../research/one-engine/stik/README.md#compare-launch-and-motion). The game's [main](../../../app/main.gd) picks the first hull crossing before the crash director starts. The fraction is time inside the last 240 Hz step. A gear limit has no hull crossing. The [native option](../../../native/README.md#first-crossing) uses the estimated pose for geometry and the detected attitude for velocity.

Origin errors with **both** systems starting at the displayed pose:

| Case · tick · pitch | Fraction | CG shift (mm) | Samples | Mean error (mm) | Peak (mm) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rigid · 801 · −0.29 | 0.183783 | 91.42 | 672 | 174.80 | 1,832.02 |
| Soft · 801 · −0.29 | 0.193348 | 85.86 | 672 | 84.91 | 732.12 |
| Club east · 281 · −0.8 | 0.463261 | 33.41 | 83 | 1.56 | 10.65 |
| Club west · 419 · −0.29 | 0.330319 | 41.42 | 43 | 1.56 | 4.51 |
| Club east gear · 838 · −0.09 | 1 (fallback) | 0 | 43 | 2.59 | 4.20 |

- **Placement matches, motion does not.** With the solver held, visible bounds agree within 0.240 µm. With it running, release masks agree at all 43 ages and paths diverge.
- **Next motion check.** Gear group 7 holds both C4 position peaks at frame 42. At release (frame 10) the errors were 18.2 and 17.9 mm. At frame 11 partner masks match, yet speed error reaches 5.02 m/s, then 10.92 m/s one frame later. Compare contact points, normal and friction impulses on groups 7, 10 and 13 from one starting pose. Equal overlap masks cannot close this.
- **Visibility failures to keep.** At 45° east the first west aircraft hides the strut (192 texels). At 5° north both tick 801 impacts hide it (143 texels). At 5° north the west impact shows 177 texels with no missing depth.
- **Articulation.** The stock Stik collects no live pose, so its [prepared twin](../../../app/render/crash/wreck.gd) shows a visible jump at impact. The lab's [articulated transfer](../../../native/README.md#articulated-transfer) keeps surface angles, steering, suspension and blade angle. The prepared option stays as the stock control.

#### Posed mesh clearance

The default box floor test lifts the visible wreck far above the ground. The opt-in [mesh floor](../../../native/README.md#posed-mesh-floor) uses the real geometry for placement and motion. Vertical distances in mm for the first articulated pose, with the gap measured to Club relief:

| Case · tick | Box lift | Mesh lift | Gap, box | Gap, mesh |
| --- | ---: | ---: | ---: | ---: |
| East · 281 | 133.76 | 0.64 | 135.89 | 2.76 |
| West · 419 | 255.03 | 6.31 | 250.33 | 1.61 |
| East · 838 | 206.06 | 7.57 | 205.14 | 6.65 |

This gap exists before any shadow sampling. At tick 838 the closest part is the right main on a plane but the nose on relief, so sampling terrain only under the lowest vertex is wrong. In all five [cases](../../../native/tests/shadows/articulated.py) no part crossed the plane by more than 2 µm through 350 ms.

**Cost.** Sharing the mesh emission cut the extra impact time from about 35 ms to about 2.5 ms on Uranio's CPU. Restore still took 33.29 ms for the rigid case and 10.98 ms for east. Profile restore and memory before making it the default.

**Limits.** The viewer draws a flat runway. Compare the tire patch, rendered field triangles and contact terrain in flight.

#### Motion control for 1a.2

**Open.** Lab against Godot at the detected endpoint (`--breakup`), 43 ages through 350 ms, after the [contact solver change](../../../native/README.md#motion-after-impact):

| Impact | Samples | Mean origin error (mm) | Peak (mm) | Core at 350 ms (mm) | Mean rotation error | Peak |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Rigid C4, tick 801 | 680 | 162.2 | 1,412.8 | 76.9 | 30.38° | 177.6° |
| Soft C4, tick 801 | 677 | 68.4 | 291.2 | 80.1 | 19.47° | 178.4° |
| Club east C3, tick 281 | 83 | 1.75 | 11.8 | 11.6 | 0.70° | 6.2° |

| Impact | Different partner sets / body ticks | Peak velocity error (m/s) | Peak spin error (rad/s) | Ground masks, Godot / C++ |
| --- | ---: | ---: | ---: | ---: |
| Rigid | 474 / 1,324 | 10.87 | 239.60 | 24 / 24 |
| Soft | 178 / 1,318 | 2.09 | 52.56 | 16 / 16 |
| Club east | 7 / 162 | 1.22 | 11.87 | 9 / 9 |

Groups, masses, centers, boxes and energy match. Godot reports solver contacts, C++ counts overlaps in any substep, so a different report can be timing only. The [CPU regression](../../../native/tests/shadows/aftermath.py) allows 2° at two ages and requires the C4 ground rosters at 350 ms. That is a local limit, not acceptance.

- **Rigid.** Both wings differ in partner sets on 67 ticks each. At frame 42 C++ still reports mutual overlap while Godot has only the left wing on the core. Separate overlap correction from closing speed without delaying a real strike. Trace gear 7 through frames 9–12 and 42, and gear#2 (9) at frame 27. The propeller lands at frame 41 in C++ and 42 in Godot. Keep the third-box and visible-floor controls.
- **Soft.** The rudder (14) has the largest position error at frame 42 and the elevator (13) the largest rotation at frame 41.

**Moving shadow checks.** Use the [sample streams](../../../research/one-engine/stik/README.md#classified-impact-packet) with `flight` (east light) or `flight-north`, without `--present`. Fourteen of fifteen sparse sequences passed on Vulkan and Metal. **Soft s90 at 45° east fails** because another part hides the strut. North and both 5° views pass. At Club s2 neither 45° light sees the strut. At impact no 45° north view sees it either, nor does 5° north on the C4 cases. Use `flight-low` and `flight-low-north` for the 5° views. Keep the [part and self-shadow limits](../../../native/render/device/stik_check.cpp).

- **Caster depth.** Evaluating each caster plane at the covered sample cut soft s27 differences on the M1 from 50 to 4 of 32,873 (limit 37). The extra fragment cost is unmeasured.
- **Camera depth.** Vulkan lavapipe matches a projected plane, the RTX 3060 Ti and M1 a snapped one. The [independent control](../../../native/README.md#flight-camera-depth) selects the convention once without looking at aircraft pixels. The limit is 150 mismatches per image. The worst seen was 41.

## Keep three evidence streams separate

- **Physical reference.** The [landing driver](../../../app/tests/landing_test_driver.gd) and [card](../../../app/tests/crosswind_landing_card.gd). Record event, wheel ID, ticks before and after, signed clearance and [compression](../../../app/tests/crosswind_wheel_metrics.gd). Keep every downward crossing. The card's 0.1 s samples are 24 ticks apart and cannot time first touch.
- **Deterministic rendering.** Per displayed sample join operation, interpolation, pose and vertex revisions, view and display sequence. Use that geometry for the ray reference. A frame interpolated before compression can rightly show clearance after the physical crossing.
- **Manual flight.** The game accepts `--approach=east|west` for the default manual Stik on the default runway, and refuses it with scripted, capture, trace or visual-pose runs. Use the [practice deck](../../../research/rc-airfield-wind/pilot_deck.py) with the weather digest. An ORFL file does not record displayed flex, camera or light.

## Weather and holds

Use calm and the [traveling crosswind](../../../app/data/scenarios/traveling_crosswind_final_v1.json) on both finals. The [start](../../../app/scenarios/runway_approach.gd) is 12 m/s airspeed, 6 m high, 94 m before the threshold. The session installs wind once at reset. Check refused trim, a blocked course and radio hold.

1. Carry field version, digest, weather epoch, sample location, accepted time, displayed phase and bound revision. One aircraft [wind observation](../../../app/sim/flight_session.gd) cannot certify a windsock or tree. Use one accepted local sample for each object's color, bounds and shadow. No new random draw or weather solver.
2. In the [v3 band](../../../research/native-kernel/src/nk_spatial_weather.hpp) subtract the background. At time zero, 6 m high and east offsets −100, −50, 0, 50, 100 m, northward increments are 0, −0.84375, −2, −0.84375, 0 m/s. At ten seconds move the sites +10 m east and expect the same. Include a fixed mast and a moving actor. Reject one global vector, double drift or a phase that moves while held.
3. Reuse the held [linkage and root](../../../app/main.gd) apart from camera, light and weather. Change spring state, paint coverage, sky and magnifier one at a time. The first exposed frame shows each change. An unchanged hold prepares no geometry. [Menu evidence](../menu-performance.md) stays under its own workload.
