# First Stik flight and landing

**VQ-04b-S04/S05/S07/S11 · 1a, 3.1–3.2a, 5.1** · [Order of work](work-packages.md) · [Review and calculations](../../research/native-shadows-2026-12-11/landing-review.md)

Prove a low pass and a loaded landing in both directions. The pilot needs to distinguish real wheel clearance from a missing shadow. Use the [work register](work-packages.md#world-and-actor-depth) for implementation status.

| Evidence available | What the comparison isolates | Limit |
| --- | --- | --- |
| [Neutral asset](../../../native/README.md#neutral-stik-asset), [stock comparison](../../../native/README.md#ugly-stik-comparison) and [landing endpoints](../../../native/README.md#landing-endpoints) | Full opaque geometry, hinge axes, linkages, gear and steering against authored poses and accepted 240 Hz samples | The offline tape cannot establish live session or display order. |
| [Runway view](../../../native/README.md#runway-view), [crosswind finals](../../../research/one-engine/stik/README.md#club-crosswind-finals) and [keyboard window](../../../native/README.md#keyboard-flight-window) | Strike, withdrawal, restore, reciprocal wheel events and [local weather](../../../native/README.md#club-weather-receipts) | The [Club surface](../../../native/README.md#club-ground-registration) is flat. The [physical trial](../../../native/README.md#restoring-the-metal-window) ended early. |
| [Self-shadow](../../../native/README.md#stik-self-shadow), [apron](../../../native/README.md#stik-apron) and [split control](../../../native/README.md#stik-split-control) | Reciprocal blocking on the aircraft and fixed scenery at known fades | The maps share a grid. No moving boundary or independent fit. |
| [Gear phases](../../../native/README.md#stik-phase-search), [ground contribution](../../../native/README.md#stik-ground-contributions) and [tire edges](../../../native/README.md#nose-tire-edge-check) | Sampling loss, competing blockers and signed edge displacement at four static lifts | [CPU refinement](../../../native/README.md#bounded-gear-refinement) and [GPU runway projection](../../../native/README.md#runway-projection) use different sample patterns. Moving contact remains open. |

Keep the [simulator gear checks](../../../app/tests/test_gear_flex.gd) independent of the [standalone producer](implementation.md#admission-of-a-live-producer).

## Build the comparison

| Review | Input and owner | Evidence required before proceeding |
| --- | --- | --- |
| 0.1 · QA | Freeze one manifest of the [authored geometry](../../../assets/aircraft/ugly-stik-60/geometry.json), visual generator revision, neutral mesh, contact-to-part mapping, material masks, view, lens, primary direction, exposure and sample positions. | Hashes and installed contact order, distinct left/right IDs, axle center, clamp, sleeve, isolated wire and spring markers. Preserve an unmodified full-detail draw. A physical contact label alone cannot locate a rendered vertex. |
| 1a · Session | Supply the accepted operation, tick endpoints, interpolation, installed backend, command and weather identities, current ownership and final camera. | Run a rejected step, held redraw and same-tick restore. The native session alone must produce the live data. The comparison build can record reference observations separately. |
| 3.1 · Presentation | Check the position streams below against the installed model. Replay unloaded, loaded, steering, release, hard impact and reassignment to wreck with fixed root tests first. | Identical effective positions in color and full-detail depth. Reject missed or repeated flex, incorrect side selection and stale bounds. No contact or visual adjustment feeds back into the 240 Hz solver. |
| 3.2–3.2a · Rendering | Draw the full split representation. Precompute the joint phase cases and run the [critical-part test](qualification.md#contact-and-display-acceptance). | Reproduce a missing wire with its sleeve intact. Measure first on the weakest named device. A failed part stays unqualified. Keep the complete current raster control available through the fade. |
| 5.1 · Platform and QA | Run real input, presentation and independent pilot trials. Reopen every failed case before promoting its profile. | Deliver synchronized wheel, shadow and display records in both directions. Keep recontacts, go-arounds and failed starts. No live completion credit for headless physics or a taped image. |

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

The [classified packet](../../../research/one-engine/stik/README.md#classified-impact-packet) uses up to 510 of the 512 atomic bytes. It supplies the detected endpoint, class, contact, mass and normal energy before surface transfer. The displayed root and fuel history remain separate. Preserve atomic publication and bind any additional data to the same accepted operation and epoch. A missing record must not pair a new pose with the previous crash.

The [prepared installation](../../../native/README.md#wreck-groups) matched triangle ownership, carried parts, replacements and fracture faces in twelve isolated cases. Four more matched initial placement on flat ground. The [connected trial](../../../native/README.md#classified-wreck-transfer) matched the class, initial releases, triangle counts and bounds in seven constant-mass cases. Three schedules matched at all 43 samples at 120 Hz. The [launch control](../../../native/README.md#launch-state) matches mass, centres, velocities, spin, collision bounds, scatter shares and energy spent before rebound. Keep the [zero-scatter conservation and sliding impact checks](../../../native/tests/shadows/stik_wreck.cpp) alongside the stock comparison. The observer advances release time with no intervening physics step. Recheck both comparisons after any installation change.

| Next 1a.2 check | Required result |
| --- | --- |
| Displayed first frame | At a nontrivial interpolation fraction, compare the [director](../../../app/render/crash/director.gd) root, moving parts, eye and light positions separately from the detected state. Resolve the [prepared twin](../../../app/render/crash/wreck.gd) propeller discontinuity. Preserve stubs without releasing blades twice. |
| Impact inputs | Preserve rigid point velocity, the gear-limit CG proxy and the C2 minimum for terminal soft hull rules. Compare [severity](../../../app/render/crash/severity.gd) with changing mass and multiple surfaces. Verify the director’s sampled mass and energy through [CR-AUD-07–09](../../../app/tests/test_crash_wreck.gd). Sample terrain for the initial correction. |
| Motion after release | Keep the tick 801 C4 control. Only the engine starts detached. Preserve the first delayed release at 25 ms and all 17 groups by 350 ms. Resolve the [measured divergence](#motion-control-for-1a2) before qualifying translation, rotation or terrain contact. Preserve single application of impulses and the old and new bounds of each moving caster. |
| Lost frame and recovery | Carry the [moving restore checks](../../../native/tests/shadows/aftermath.py) through to displayed frames. Deliver a stale GPU completion after reset. Require a complete current roster with each surface once, including its owner, transform, bounds and caster eligibility. No repeat release on redraw. Join [Q17](qualification.md#fixture-register) and [Q29](qualification.md#integration-cases-for-the-current-source) in the same flight. |

Preserve activation order separately from delivery. [Wreck._process](../../../app/render/crash/wreck.gd) visits due groups in installation order on each visual update. A missed draw must not combine earlier updates into one new release batch. The [roll control](../../../native/README.md#wreck-groups) shows why it matters for a child inheriting its parent's lift.

#### Motion control for 1a.2

In a separate Godot 4.8 beta 2 headless trial on Debian (15 December 2026), the engine and core already reported mutual contact on the first physics frame of the rigid dive. At 350 ms the core origins differed by 1.01 m with mutual collision disabled. Ground contact alone misses a material part of this case.

Historical isolation control with the tick 801 pair and a disposable observer. It waited for 84 physics frames after launch at `--fixed-fps 240`, manually advancing releases every second frame. Repeat the layer change separately from the stock comparison.

| Collision control | Final core origin in the initial horizontal CG frame (m) | Scatter spent (J) |
| --- | --- | ---: |
| Stock debris layer | (−0.218, 1.160, 2.029) | 115.797 |
| Move only the ground to layer bit 18. Set all body masks to `1 << 18` at start and after each release update. | (−0.145, 0.768, 1.098) | 113.295 |

The [moving observer](../../../research/one-engine/stik/README.md#classified-impact-packet) now starts both clocks at a physics boundary. It compares 43 ages from impact through 350 ms. The [standalone viewer](../../../native/README.md#motion-after-impact) uses the core's current pose and velocity at each separation. The [launch control](work-packages.md#regression-coverage-for-03) holds bodies stationary between releases.

15 December 2026 · Debian 13 x86-64, GCC 14.2 and Godot 4.8 beta 2. Each visible body at each age contributes one sample. Distances compare body origins in metres. Compare with the [translation-only run](https://github.com/bultodepapas/OpenRCsimulator/blob/c08858ae7203e337904aa66f47fadd5291f65767/docs/plans/native-shadows/stik.md#motion-control-for-1a2). The last column gives cumulative ground contact bitsets in Godot and C++ respectively.

| Impact | Samples | Previous mean | Current mean | Maximum | Core at 350 ms | Max rotation difference | Ground masks |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Rigid C4, tick 801 | 680 | 0.325 | 0.217 | 1.461 | 0.084 | 179.2° | 24 / 24 |
| Soft C4, tick 801 | 677 | 0.160 | 0.119 | 0.512 | 0.139 | 178.3° | 16 / 22 |
| Club east C3, tick 281 | 83 | 0.0047 | 0.0017 | 0.0118 | 0.0116 | 6.3° | 9 / 9 |

Both implementations reported the same active groups, mass distribution, local collision boxes and allocated energy within the [observer tolerances](../../../research/one-engine/stik/README.md#classified-impact-packet). The same bodies reported debris contact. In the soft case C++ also reported ground hits on groups 1 and 2. The mean improved on all three cases, but the Club peak and final core differences grew slightly.

**First contact.** In the rigid dive the stock report filled all four contact slots with the core. Increasing capacity exposed a fifth contact on the engine, a corner 26 mm below the plane on the second physics tick. The [coupled correction](../../../native/README.md#motion-after-impact) accounts for the available ground clearance. At frame one the engine's rotation error fell from 22.9° to 2.3°. Its position error grew from 18 to 24 mm. Keep first contact and post-release trajectories separate. The Club free-flight control still rejects gravity applied before drag.

**Floor support.** A trial with only the body box supporting carried pieces allowed visible vertices up to 173 mm below the plane in the rigid dive and 168 mm in the soft one. All pieces had cleared the plane by the last frame. The [recovery test](../../../native/tests/shadows/aftermath.py) now checks intermediate frames 76 and 124. With separate support at the visible offset, the three streams had no visible corner below ground across all 961 samples each. The soft case's mean origin error rose from 104 to 119 mm with this correction.

The [CPU controls](../../../native/tests/shadows/stik_wreck.cpp) cover rotation without kinetic spin, centred impact, a stack against the plane, a third box struck by displacement alone and a child touching down before its collider. The moving observer rejected a changed centre, local collision bound, cleared contact bit and the older expanded child box.

**Contact partners and velocity.** The [tick comparison](../../../research/one-engine/stik/README.md#classified-impact-packet) counts each body active before a tick once. A pair can therefore affect two counts. Godot reports solver contacts and C++ includes swept contacts. A timing difference alone can change the count. The delayed-release spin cap passed a 40 rad/s control and left all original probe fields unchanged in these three runs.

| Impact | Different partner sets / body ticks | Peak velocity difference (m/s) | Peak spin difference (rad/s) |
| --- | ---: | ---: | ---: |
| Rigid | 414 / 1,324 | 11.01 | 235.36 |
| Soft | 321 / 1,318 | 2.60 | 94.98 |
| Club east | 7 / 162 | 1.22 | 11.87 |

- **Rigid gear#2 (9).** The origin difference grew from 11.2 mm at release (frame 3) to 102.7 mm at frame 4. Both sides reported the core. Godot also reported wheel#2 (17) then the propeller (4) on successive ticks. C++ detected both overlaps on both ticks. Velocity differed by only 0.069 m/s at frame 4.
- **Soft left wing (1).** The difference at release (frame 5) was 6.7 mm and 0.0012 m/s. One frame later velocity differed by 1.33 m/s and spin by 5.74 rad/s. The origin difference reached 62.2 mm at frame 8. Both reported the core and right wing on all six ticks. Compare contact points, inertia and impulses from equal starting states at frame 5.

**Rigid isolation at [`264039790`](https://github.com/bultodepapas/OpenRCsimulator/commit/2640397905d29b26cd8e7df6bb131e4cdc121e5c).** On disposable copies, compare the change in orientation across each physics step. Gear#2 turned 2.33° in C++ and 2.41° in Godot on tick 7, then 21.68° and 0.44° on tick 8. Omitting only the gear/core overlap correction on tick 8 reduced the native turn to 0.33°. The edge axis won over the face by 0.078 mm at 128 mm penetration. Neither trial below qualified a replacement.

| Change to [the solver](../../../native/presentation/stik_motion.cpp) | Result over the same 43 ages |
| --- | --- |
| Prefer the face if an edge reduces penetration by at most 1%. | Gear rotation difference at frame 4 fell from 21.40° to 0.48°. Peak origin error grew to 1.496 m rigid and 0.729 m soft. |
| Defer a new swept pair sharing an existing neighbour until the next tick. | Rigid mean fell to 0.187 m. Propeller ground contact disappeared through 350 ms. Godot recorded it in frame 42 and the original C++ solver in frame 41. |

Next isolate how the swept gear/propeller correction on tick 7 changes the next gear/core contact. Preserve the third-box catch and propeller ground contact. Retain the position peaks at frame 42 on rigid group 7 and soft group 1. Recheck the earlier rotation peaks on rigid group 16 (frame 19) and soft group 13 (frame 28).

**Moving shadow checks.** Generate the [three sample streams](../../../research/one-engine/stik/README.md#classified-impact-packet). Run `flight` without `--present` for checked east light or `flight-north` for north. To isolate a late age, generate two `V` slots per frame and retain only the initial aircraft and the chosen `sN` packet. Preserve the [part and self-shadow limits](../../../native/render/device/stik_check.cpp).

| Sparse input | 1920×1080 Vulkan lavapipe and 2560×1600 M1 Metal offscreen |
| --- | --- |
| Rigid C4, s29 and s33 | Both directions passed at both ages. |
| Club C3, s2 and s43 | At 45° neither direction exposes the nose strut at s2. At s43 only north passes. At 5° both directions passed at both ages. |
| Soft C4, s27, s29 and s90 | Both directions passed at all three ages after [plane depth correction](../../../native/README.md#low-sun-in-flight). |

Each full run includes launch and 43 ages starting at impact. Off passed in both directions on both devices with launch, impact and frames 2, 29, 42 and 960 for each stream.

| Light | Rigid and soft C4 | Club C3 |
| --- | --- | --- |
| 45° east | Both devices passed. | Strut occluded at s2. |
| 45° north | No strut witness at impact. | No strut witness at impact. |
| 5° east | Metal passed at both sizes. Vulkan passed on the RTX 3060 Ti and lavapipe. | All four configurations passed. |
| 5° north | No strut witness at impact. | Both devices passed. |

**Strut visibility.** On the M1 at Club s2, rasterizing only role 5 in the 45° CPU light view exposed 184 nose strut texels east and 260 north. Role 0 was closer at every one in the complete reference. The [device test](../../../native/tests/shadows/aftermath.py) also uses `flight-low-north` on the same motion. Before and after engine release (s2 and s43), all 192 and 173 strut texels respectively met the depth limit. The checked and direct images agreed on Xvfb and offscreen Metal.

**Depth precision.** At soft s27 east on the M1, [ordinary depth](https://github.com/bultodepapas/OpenRCsimulator/commit/36436e6f29fc0445ae27cc15ae68395482c32737) produced 25 extra and 25 missing shadows at 2560×1600. These 50 differences shared ten shadow texels, seven caster triangles and nine receiver triangles. Evaluating each caster plane at the covered sample reduced the count to two extra and two missing among 32,873, below the unchanged limit of 37. Disagreement against sampled GPU depth went from three to four. At 1920×1080 Metal dropped from 20 differences to zero. Vulkan had four out of 17,786 against a limit of 22. The extra fragment cost remains unmeasured.

**Camera depth at 5° east.** At 1920×1080 the [previous reference](https://github.com/bultodepapas/OpenRCsimulator/commit/f08a8af0c38a3413c1af64b3ed49205d8f598f7e) differed from lavapipe at 180 rigid and 211 soft impact pixels. Only one per case had the wrong role. Applying projected depth on the M1 instead increased differences from 1 and 13 to 183 and 204. The [independent control](../../../native/README.md#flight-camera-depth) now selects the camera convention once, without consulting any aircraft pixels.

15 December 2026 · Three `flight-low` streams of 44 submissions each per configuration. Each pair below gives rigid then soft mismatches. The limit remains 150 per image. All Club frames stayed at or below three. Xvfb and offscreen tests exclude physical display timing.

| Configuration | Measured plane | At impact | Peak over each stream |
| --- | --- | ---: | ---: |
| Vulkan lavapipe, Xvfb 1920×1080 | Projected | 1 / 1 | 2 / 2 |
| Vulkan RTX 3060 Ti, Xvfb 1920×1080 | Snapped | 1 / 1 | 36 / 24 |
| Metal M1, offscreen 1920×1080 | Snapped | 1 / 13 | 21 / 24 |
| Metal M1, offscreen 2560×1600 | Snapped | 3 / 0 | 27 / 23 |

## Keep three evidence streams separate

- **Repeatable physical reference.** Use the [landing driver](../../../app/tests/landing_test_driver.gd) and [card](../../../app/tests/crosswind_landing_card.gd) as comparison sources. Record event ordinal, installed wheel ID, before/after ticks, signed clearance and [endpoint compression](../../../app/tests/crosswind_wheel_metrics.gd). Preserve every downward crossing, including multiple wheels on one tick. The card's regular 0.1 s samples are 24 ticks apart. They cannot timestamp first touch. A contact crossing is bracketed by the two endpoints. Keep the previous tick's loads separate from any endpoint recomputation.
- **Deterministic rendering.** At each displayed sample join accepted operation, exact interpolation, pose and vertex revisions, view and display sequence. Use that displayed geometry for the ray reference. Compare the same receiver at both shadow settings. Preserve event-to-first-visible-response latency separately. A frame interpolated before compression can legitimately show clearance after a newly accepted physical crossing.
- **Manual flight.** The incumbent [approach option](../../../app/main.gd) accepts `--approach=east` or `--approach=west` for the default manual Stik on the default runway. Use [the practice deck](../../../research/rc-airfield-wind/pilot_deck.py) for control recordings with the weather digest. Scripted, capture, trace and visual-pose combinations are rejected. Keep manual observations and input response independent from the rendering tape. An ORFL recording alone does not specify the displayed flex, camera or lighting.

## Weather and holds

Use calm and the [traveling crosswind](../../../app/data/scenarios/traveling_crosswind_final_v1.json) on reciprocal finals. The [start](../../../app/scenarios/runway_approach.gd) uses 12 m/s airspeed, 6 m height and 94 m before the threshold. Let the session install reset-time wind once. Do not use a constant 12 m/s ground path to label live frames. Check refused trim, a blocked course and radio hold. Recheck actual backend admission and solver identity per arm.

1. Carry field version, digest, accepted weather epoch, sample location, accepted time, displayed deformation phase and bound revision. A single aircraft-position [wind observation](../../../app/sim/flight_session.gd) cannot certify a windsock or every tree. Use the same accepted local sample for each object's color, bounds and shadow. Start with direct per-object observations on a few controls. Test cell reuse only against measured displacement error. No new random draw or per-tap weather solver.
2. In the [v3 band](../../../research/native-kernel/src/nk_spatial_weather.hpp) fixture, subtract the matched background. At epoch time zero, 6 m height, east offsets −100, −50, 0, 50, 100 m give northward increments 0, −0.84375, −2, −0.84375, 0 m/s. At ten seconds shift all sample sites +10 m east and expect the same differences. Include a stationary mast and a moving actor simultaneously. Reject applying one vector globally, adding drift twice or moving the phase while user-held.
3. Reuse [held linkage and root](../../../app/main.gd) separately from camera, light and weather validity. Change spring state, paint coverage, sky and magnifier one at a time with a fixed root. The first exposed frame must reflect each change. Verify zero repeated geometry preparation for a fully unchanged hold and fresh data on resume. Keep [current menu evidence](../menu-performance.md) under its original workload.
