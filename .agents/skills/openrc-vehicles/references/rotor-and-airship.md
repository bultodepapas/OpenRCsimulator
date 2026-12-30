# Helicopters, multirotors and blimps

Each family has one flyable vehicle. A new blimp is mostly data. A new quad is data plus a catalog that holds more than one entry. **A second helicopter needs the loader and session generalized first.** Say so before you promise a date or start modelling.

## Helicopter

Read the [helicopter guide](../../../../docs/HELICOPTER.md#physics-and-state) and the [admission gates](../../../../docs/plans/helicopter.md#delivery-order-and-flight-admission). Do not bypass `release_gate: laboratory_only`.

Generalize first:

- `app/physics/rotorcraft_data.gd` accepts two literal IDs and pins their laws and values. Replace that with capabilities.
- `app/sim/helicopter_flight_session.gd`, `app/helicopter_main.gd` and `app/economy/rotor_incident.gd` hold X-Cell and HX-700 literals.
- Both rotors must have two blades. There is no battery, freewheel or autorotation.

Then: edit `research/helicopter/<id>/derive.py` and run it with `--check`. Add the pad for the aircraft ID in `app/data/fields/default.json`, or the ground start is refused. Solve trim. Run `test_heli_trim`, `test_heli_session`, `test_heli_state_audit`, `test_heli_ground_start`, `test_heli_landing`, `test_heli_visual` and `test_heli_crash_visual`.

Targets: hover CT/σ 0.04–0.09, tip Mach below 0.5. The current figures of merit (0.32 and 0.23) are low, so do not size a battery from hover power.

## Multirotor

Read [open work](../../../../docs/plans/drone-racing.md#open-work), [physics](../../../../docs/plans/drone-racing.md#4-physics-architecture) and the [derivation](../../../../research/drone-racing/openrc-fpv5-x1/README.md).

1. Copy `research/drone-racing/openrc-fpv5-x1/{sources.json,derive.py}`. The loader recomputes mass, CG, inertia, thrust and hover and refuses a mismatch.
2. Generalize `multirotor_catalog.gd` and `multirotor_visual.gd` in `app/vehicles/multirotor/`.
3. GLB nodes: `airframe_root`, `motor_1…4`, `propeller_1…4`, `camera_mount`. Order: rear right, front right, rear left, front left.
4. **Retune the controller.** Gains are in N·m and do not transfer between inertias.
5. Scale crash and turtle constants, which fit a 5-inch quad.
6. Run `test_mr_data`, `test_mr_controlled_plant`, `test_mr_session`, `test_mr_allocator`, `test_mr_turtle`, `test_mr_graded_crashes`, `test_mr_visual`, `test_mr_flight_log`.

Six or eight rotors need a new allocator, state layout, log layout and race model. Hover duty 0.15–0.35 is normal for a sport quad.

## Blimp

For another size, weight or power of the same shape, use the Workshop family. No new vehicle is needed.

Read [configuration to starts](../../../../docs/plans/rc-airship.md#3-configuration) and the [node list](../../../../assets/aircraft/rc-blimp-5m/README.md).

1. Export `geometry.json` and the GLBs. Author `research/rc-airship/design/<id>.json` and run `research/rc-airship/build_data.py`, whose paths are literals for the 5 m blimp.
2. Generalize `app/vehicles/airship/airship_catalog.gd` and the data path, propeller speed and blade count in `airship_scene.gd`.
3. Fix balance before aerodynamics: CG below the center of buoyancy, and 1–5 % heavy.
4. Compare the hull's own destabilizing moment with the fins and the pendulum. Then fly hands-off at 2, 4 and 6 m/s after 2° of sideslip. The heading must settle.
5. Derive fin strength with `research/rc-airship/fin_strength.py`. The stock scale of 1.5 belongs to that hull.
6. Run `test_airship_dynamics`, `_session`, `_assets`, `_presentation`, `_crash` and `_flight_log`.

The topology is fixed: four rotors, three vectors, three fins.

## Shared traps

- **After regenerating a data file, the repair report disappears from the game without a message** until you renew the hashes in `app/data/economy/` ([how](damage-and-costs.md#other-families)).
- New data makes old logs and race times incomparable. Exact replay refuses them.
- Fast rotor spool turns a helicopter on its skids. Keep about 12 s.
- Soft ground friction can form a loop with the controller. Look at consecutive ticks.
- Trace loads belong to the start of the interval. Align them with `loads_t_s`.
- These families run on GDScript, except the X-Cell rotor stage on Linux and Windows.
