# Ambient balloon over the Club field

**SC-BAL** · Owner: [Scenery and field life](../SCENERY-PLAN.md) · [Track boundaries](../TRACKS.md) · [Roadmap](../../ROADMAP.md)

One full-size hot-air balloon can cross the background of a stock Club airplane flight. The player option is shipped. Automatic successors, wind-layer returns, gusty weather, burner sound and the pilot readability review are still open.

The balloon is scenery. It has no collision, wake, score, target, damage or vehicle authority. It never uses a random stream, a weather buffer or a log field of the flight.

## What exists

| Part | Current behavior | Code |
| --- | --- | --- |
| Player option | **Settings → Graphics → Details → Hot air balloon**: Off, Automatic, Lightweight, Detailed 3D. Automatic is off at Low, Lightweight at Medium, Detailed 3D at High and Extreme | [field_detail_preferences.gd](../../app/render/field_detail_preferences.gd) |
| Admission | Bundled Club field and standard scenery layout, airplane flight on the native backend, with or without the RC car circuit, no Workshop trial or scripted flight, clear obstacle survey | [ambient_sky.gd](../../app/scenery/ambient_sky.gd) · [balloon_route.gd](../../app/scenery/ambient/balloon_route.gd) |
| Weather | Calm, or steady uniform horizontal wind up to 5 m/s. Gusts, turbulence, vertical air and spatial wind are refused | `eligible` in [ambient_balloon.hpp](../../research/native-kernel/src/ambient_balloon.hpp) |
| Route | One pass per start through an ellipse centered 520 m north of the pilot. In calm air the balloon stays aloft in place. After an exit the sky stays clear | [Flight paths and altitude trace](../research/scenery-implementation/SC-BAL-models/README.md#flight-path) |
| Motion | Native heat, buoyancy, slip drag, burner pulses and a damped basket suspension on the accepted 240 Hz clock | [ambient_balloon.hpp](../../research/native-kernel/src/ambient_balloon.hpp) |
| Drawing | One mesh, one opaque material, one draw. No shadow or GI. The lake's planar camera excludes its layer | [balloon.gd](../../app/scenery/ambient/balloon.gd) · [layers.gd](../../app/scenery/ambient/layers.gd) |
| Night burner | Cloth glow and jets follow the native heating pulse. Reduced flashes soften the cloth and hide the jets | [Night evidence](../research/scenery-implementation/SC-BAL-models/README.md#night-burner) |
| Two-slot transfer | A native director reserves, crossfades and retires a successor. Only a fixed-camera test uses it; no flight does | [ambient_balloon_transfer.hpp](../../research/native-kernel/src/ambient_balloon_transfer.hpp) · [fixture](../../app/tests/test_ambient_balloon_transfer.gd) |

Developer arguments: `--ambient-study=balloon` forces the study, `--ambient-skin=0…5` selects a skin, `--ambient-seed=N` repeats a sequence and `--ambient-draws=0…8` sets the draw allowance. The study is refused in release templates. [Study guide](../research/scenery-implementation/SC-SKY-01/README.md#run-a-study)

## Open work

| Step | Remaining |
| --- | --- |
| SC-BAL-00 · Ground truth | Signed exit survey per lens and route, including 21∶9, 32∶9 and moving cameras |
| SC-BAL-01 · One pass | Pilot and FPV footage of a complete solo exit |
| SC-BAL-02 · Continuity | Connect the transfer to a flight. Recheck the solo exit when a transfer fails or the lens changes. Add stock weather, seeds and side views. Keep automatic transfers off if any admitted path fails |
| SC-BAL-03 · Art | Review top, side, underside and banking FPV views at both suspension limits, in sun, backlight, dusk and without a Moon. No loose rigging or throat clipping |
| SC-BAL-04 · Controls and budgets | Paired in-flight frame costs, first-use stalls, and reflection and ray-tracing exclusion under [N5](ambient-night-lighting.md#n5--prove-isolation-in-raster-and-ray-tracing) |
| SC-BAL-05 · Flight review | The readability gate below. Record the approved field, weather, device and tier combinations |
| SC-BAL-06 · Optional returns | Wind-layer returns. Nothing is implemented in the app. 06a observes only, 06b replays the same controller at every poll phase, 06c tests cross-flow, thermals, horizons and deadlines |

Not implemented: gusty or spatial weather, other fields, helicopter, drone or vehicle sessions, balloon state in checkpoints, burner sound, a lake reflection of the balloon and a projected shadow. Each needs its own admission.

## Binding decisions

**Motion**

- Only the air moves the balloon horizontally. No easing, no hidden propulsion and no snap to a new wind.
- Sample the wind at the balloon, never at the aircraft or windsock.
- The camera never steers the route or changes the pass sequence. It can only suppress a view.
- Accept an empty sky when a replacement has no credible entrance.
- Evidence covers only what it tested. A fixed-camera transfer does not qualify another lens, and a uniform-wind pass does not qualify gusts.

**Clearance**

- Keep at least 300 m horizontally from the pilot and stay out of the approach corridor. Survey the swept hull, not its center.
- The hull is an upright cylinder about the volume centroid: radius 8.15 m, top 7.645 m, bottom 13.696 m. Add suspension swing, motion uncertainty and the 12-tick presentation delay.
- Keep 40 m below the lowest part and 20 m between the crown and the weather ceiling. Unknown terrain blocks a route.

**Transfers**

- Admit a pass only with a verified solo departure. A successor is optional.
- Reserve an exact start tick. For exit deadline `D`, transfer length `L`, error allowance `B` and presentation delay `P`, the latest start is `D − L − B − P`.
- A new pass needs at least 90 s of viable flight plus the delay and uncertainty.
- Keep a slot's identity until its delayed picture reaches zero coverage. Never blend across identities.
- The fixture starts its 7,680-tick handoff at tick 110,720 and repeats every 150,720 ticks. Do not reuse these times in other wind.

**Returns (SC-BAL-06)**

- A return needs real opposing wind at reachable heights. The stock shear preset covers 34–50 m, so it cannot provide one.
- For steady winds `u0` and `u1` with `d = u1 − u0`, the smallest average drift is `u0 + clamp(−dot(u0,d)/dot(d,d), 0, 1) d`. Two exactly opposite winds give no sideways control.
- Hold at least 90 s between altitude decisions. Keep the previous departure available. Discard a late forecast; never fall back to it.
- Bound the planner's work per motion step. Wall time must not change the trajectory.

**Model constants**

The code owns the values. The effective mass of 300 kg, drag and added-mass factors of 0.50, 2 MW burner power and 7,000 W/K heat loss are estimates. An alternative fit (6,862 W/K, 2.673 MW) matches one [published simulation](../research/scenery-investigations/SC-BAL-00/SOURCES.md) better, but two fitted slopes validate nothing. Change them only against logged data with known mass, air, burner events and altitude. [Numerical study](../research/scenery-investigations/SC-BAL-00/README.md)

**Art**

- Dimensions follow the [Kubíček BB22Z](https://kubicekballoons.com/en/leisure-balloon-envelope-bb22z/) (2,200 m³, 16.30 m diameter, 16.40 m mouth to crown, 24 gores) and [K13 basket](https://kubicekballoons.com/en/leisure-basket-k13/). Overall height is 21.34 m. Geometry, panel art and materials are original.
- Six skins share one mesh: Boyacá, Sol, Lago, Café, Páramo and Fiesta. A skin never changes the bounds or the motion, and stays fixed during a pass.
- The basket is empty. Edit the [generator](../../tools/scenery/balloon/bake.py) and rebuild; do not edit the meshes.
- Detail follows projected size in internal pixels, not distance. The cuts are 5, 64 and 192 px with 15% hysteresis.
- A later burner sound must use the native pulse, apply one propagation delay and never mask throttle cues.

## Acceptance

- **Readability gate.** Show pilots randomized clip pairs of the OgleStick, Avanti and a dark silhouette crossing each skin, seam and burner pulse. Ask which wing is low. Compare wrong calls and reacquisition time with the same background without the balloon. If a pilot repeatedly loses orientation, change contrast or position and retest. A still image cannot pass.
- **Flight parity.** Aircraft state, events, weather, random streams, collision identity and flight rows must match with the option on and off in the same binary.
- **Lifecycle.** Test start, rejected and accepted restore, paused restore, tick gaps and teardown. A stale result may never update a newer flight. Disabling must stop draws, callbacks and retained resources.
- **Cost.** Proposed targets: at most 1 Far draw in steady flight and 2 during a transfer, ≤4 MiB of extra resident resources, ≤0.05 ms added CPU p95 and ≤0.10 ms GPU p95 in the pilot view. Record single planning and transfer events too, because p99 can miss them. Measure Windows RTX 3090, Linux integrated graphics and M1 at native pixels.
- The joint limits come from the [SC-SKY-00 review](../research/scenery-investigations/SC-SKY-00/README.md). Follow the shared [draw allocation](../SCENERY-PLAN.md#draw-allocation), [time and history](../SCENERY-PLAN.md#time-and-history) and [qualification](../SCENERY-PLAN.md#qualification-tools) rules.

If a gate fails, keep the one-pass option or turn the balloon off. Never lower the simulation rate.

## Delivered steps

| Step | Outcome | Evidence |
| --- | --- | --- |
| SC-BAL-00 | Offline study, [independent review](../research/scenery-investigations/SC-BAL-00/REVIEW.md), stock obstacle survey | [SC-BAL-00](../research/scenery-investigations/SC-BAL-00/README.md) |
| SC-BAL-01 | Native solo pass in player flights | [Flight path](../research/scenery-implementation/SC-BAL-models/README.md#flight-path) |
| SC-BAL-02 | Two-slot fixture at one fixed view and 1.5 m/s wind | [Handoff fixture](../research/scenery-implementation/SC-SKY-01/README.md#balloon-handoff-fixture) |
| SC-BAL-03 | Lightweight and Detailed meshes, six skins, night burner | [Model comparison](../research/scenery-implementation/SC-BAL-models/README.md) |
| SC-BAL-04 | Saved Graphics option, seed and skin arguments, isolated GPU timings | [GPU timings](../research/scenery-implementation/SC-BAL-models/README.md#isolated-gpu-timings-13-december-2026) |

Visual references: [Balloon-Study.html](../../research/scenery/balloon/Balloon-Study.html) (open locally) · [Research sources](../research/scenery-investigations/SC-BAL-00/SOURCES.md) · [FAA balloon handbook, chapter 7](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/Balloon_Flying_Handbook_FAA-H-8083-11B/bfh_chapter_7.pdf) · [Kubíček design sheet](https://kubicekballoons.com/runtime/cache/files/original/g/gds-bb22z-20240422200420.pdf)
