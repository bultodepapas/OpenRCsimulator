# Boats and floatplanes

Both use the same hull law, `Boat.hull_loads`, on the Club lake: water at 998 kg/m³ and calm for the Heron, with optional waves for boats. **The planing coefficients are not calibrated.** Lift follows the angle at which water meets the bottom, so each cell needs the rise of its bottom per metre forward as its sixth value. Current hulls run 1.4–2.1° bow-up. Real ones run 2–6°. Reuse the law, and do not present its running trim as validated.

## Boat

Read the first half of the [boat plan](../../../../docs/plans/rc-speedboat.md#implementation-boundary), the [check commands](../../../../research/rc-speedboat/README.md) and the [mesh generators](../../../../tools/boat/README.md).

A new hull needs code as well as data. `Session.prepare` knows two models: Sprint and Manta.

1. **Design constants** in `app/data/boats/<name>.gd`: stations, masses, drive and supply. Follow the Sprint's rows with unit, kind and source. The Manta's plain numbers carry no provenance.
2. **Model script** in `app/physics/boat/`. `manta.gd` is the template. Reuse `Boat.hull_loads`, `Boat._trim`, `Boat.water_plane` and `Impact`. Give it its own `state_layout_identity` and `law` string, because course times are keyed by them.
3. **Impact shape**: features, capsules, radius and depths. Without it the Sprint's size is used.
4. **Branches** in `app/sim/boat/session.gd`, `app/vehicles/boat/boat_scene.gd`, `visual.gd` and `app/audio/boat_audio.gd`.
5. **GLB and stand** from `tools/boat/`. There is no `--check`: compare the reimport and run `test_boat_home`.
6. **Tests:** `test_boat_dynamics`, `test_boat_activity`, `test_boat_audio`, `test_boat_home`, plus `test_manta_drive` and `test_manta_activity` as models for yours.
7. **Register** as an [activity](registration.md#activities), including `BOAT_IDS`.

Check: `test_boat_dynamics` runs every boat at full throttle for bow-up trim, porpoising, turning and slowing down. Add yours. Displaced volume × 998 equals the mass at rest. The propeller stays wet at full speed. Energy runs out. Impact raises drag and cuts thrust and steering. Retrieval keeps the damage and repair clears it.

The C++ hull runs only from source checkouts with matching hashes. Packaged games use GDScript. Change both together.

## Floatplane

Build the airplane first with [the airplane steps](airplanes.md), with its gear removed and `capabilities.gear = locked_up`. The Heron 110 is the only example. Read [how to fly the prototype](../../../../docs/plans/floatplane.md#fly-the-prototype) and the [prototype checks](../../../../docs/research/floatplane-2026-12-29.md).

A second floatplane needs the session generalized first. `app/sim/floatplane_session.gd` preloads the Heron's float table and accepts three literal variants. Pass the geometry in. Do not copy the session.

Keep one float table for Blender and physics, as `app/aircraft/heron_110_geometry.gd` does. Then derive these again. **The first two fail without an error: the floats get no water force.**

| Constant | Where |
| --- | --- |
| `RADIUS` 1.24 m, a sphere that holds every float and blade point | `app/physics/twin_floats.gd` |
| Dry-test box 0.85 × 0.36 × 0.45 m | same |
| Water rudder size and place, start waterline guess | same |
| Float air drag height and areas | `app/sim/floatplane_session.gd` |
| Start point and heading on the lake | same |

Targets: float volume at least 2 × displaced volume. Step 5–15 mm behind the CG. Deck above water at rest. Propeller clear of the water at level trim and nose-down.

Tests: `test_heron_110_model`, `test_heron_water`, `test_heron_contacts`, `test_heron_scene`, `test_heron_activity`, `test_heron_bill`.

Files in `app/data/floatplanes/` are in the fleet ledger and the mass report. The regime tests fly them through the list in `app/tests/regime_aircraft.gd`. They are outside Workshop and the flight card. **A fleet-wide law change does not reach them by itself.** Regenerate the data and run both checks.

Not available yet: wind, waves, retrieval, native airframe stage. God Test only taxis (`heron-taxi`): no takeoff or landing.
