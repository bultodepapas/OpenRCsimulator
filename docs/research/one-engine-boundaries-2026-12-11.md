# ONE · Dependency, identity and tick experiments

**11 December 2026 · Source and isolated native tests.** Reviewed [c7606dd4](https://github.com/bultodepapas/OpenRCsimulator/commit/c7606dd4d7ad5fdfa4a2fe5344f21ada07c7a74d). Its production files match [main at 54cab7a4](https://github.com/bultodepapas/OpenRCsimulator/commit/54cab7a4a09c31fd324dba1319e0da0c432448b9). The [implementation sequence](../plans/one-engine.md#steps) owns the decisions. See [session acceptance](../plans/one-engine-observations.md) for the runtime tests still required.

## Two dependencies worth removing

[The source probe](../../research/one-engine/source_impact.py) examined 880 GDScript files under `app` excluding `app/tests` and `app/tools`. From each of the five session scripts it followed literal `preload("res://…gd")` edges, counting each reachable script once including the root. No reachable target was unresolved in this snapshot. The probe then changed two sets of edges in memory.

| Session root | Current | Two proposed edits together | Fewer reachable scripts |
| --- | --- | --- | --- |
| Airplane | 217 | 213 | 4 |
| Helicopter | 219 | 215 | 4 |
| Blimp | 100 | 54 | 46 |
| Quad | 119 | 76 | 43 |
| Truck | 73 | 35 | 38 |

These counts overlap. They measure static coupling from specific entry points. Scene loading, runtime `load` calls, other entry points, global classes, computed paths, editor dependencies and callbacks are outside this scan. The tokenizer covers simple single and double quoted literals, with comments masked. It is a review aid. Measure actual resource loads, first launch, repeated switching, memory and frame time separately before making performance claims.

1. **Road construction.** All flying sessions reach [the environment](../../app/sim/environment.gd) and through its `course_road` factory reach [the airfield course](../../app/physics/ground_vehicle/airfield_course.gd) and [truck dynamics](../../app/physics/ground_vehicle/vehicle_dynamics.gd). Both production callers are in the [truck session](../../app/sim/ground_vehicle/session.gd) at preparation and reconstruction. That file already preloads both course providers. The model moves the factory there, retaining the providers and removing both environment imports. The road callable, course snapshot, overlays and world identity stay in the environment. Keep the course's own dynamics dependency for native lake sampling, limits and artifact evidence.
2. **Quantity validation.** [Ground surfaces](../../app/physics/ground_surfaces.gd) imports the entire [aircraft loader](../../app/physics/aircraft_data.gd) for three uses of `_q`. The model substitutes one new dependency-free GDScript reader imported by both files. The helicopter still reaches aircraft data via [commands](../../app/input/commands.gd) and its default throw lookup. Preserve that behavior. A change to dependency direction must retain all validation errors and bounds.

The two edits are independent. Keep a per-edit diff of shortest chains, review new targets and rerun on the combined tree. The modeled counts are an estimate for this exact graph, never a CI budget.

## Which edits change evidence

A source dependency, an executed calculation and a signed-off qualification have different scopes. [FlightLog](../../app/sim/flight_log.gd) hashes sorted resource paths and raw source bytes from physics, sim, failures, commands and spec in its source path. [Companion qualification](../../app/ai/companions/profile_loader.gd) uses those three directories, validates UTF-8 and normalizes line endings. The probe models Git bytes, independently reads the producer and verifier lists in `airfield_course.gd` and reads `REFERENCE_SOURCES` from [the native build](../../research/native-kernel/build.py). The two airfield lists agree on nine paths.

| File under `app/` changed alone | Raw log digest changes | Companion digest changes | Listed in airfield / native reference |
| --- | --- | --- | --- |
| `sim/ground_vehicle/session.gd` | Yes | Yes | No / no |
| `input/commands.gd` | Yes | No | No / no |
| `scenery/collision_world.gd` | No | No | No / no |
| `physics/generalized_coordinates.gd` | Yes | Yes | No / no |
| `physics/control_actuators.gd` | Yes | Yes | No / no |
| `physics/ground_terrain.gd` | Yes | Yes | Yes / yes |
| `physics/integrator.gd` | Yes | Yes | No / yes |
| `physics/ground_vehicle/vehicle_dynamics.gd` | Yes | Yes | Yes / no |

Each mutation appends only a comment in memory. The last column reports membership in two specific lists, independent of other identity fields. Values on the baseline were

```text
207 files  FlightLog model   9e859e2c945d30e62fa865cb61b9d27acfcf22464545e9f8314680a76cf7ecc3
205 files  Companion model   62834355e61006941b316de5ab15b4baf163c379e7acbf5a08a96ab440051573
```

The second value matches the [pinned Stik profile](../../app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json). A truck-session comment changes both broad keys even though only one session root reaches that file. A change to collision geometry needs its own [world identity](../../app/scenery/collision_world.gd). The raw solver key alone cannot describe a field. A live source checkout may use different line endings. Also check the [export plugin](../../app/addons/native_kernel/export_plugin.gd) and packaged identity on the actual build.

The opposite risk is a missing dependency. The truck and [rotor coupling](../../app/physics/rotor_coupling.gd) directly use [generalized coordinates](../../app/physics/generalized_coordinates.gd). Its absence from both selected lists warrants an executed-path test. The truck session also binds integration, wet artifacts, backend, engine, damage, timestep and substeps. A list omission alone cannot prove that an incompatible replay passes. Compare each producer, validator, installed identity and replay verdict independently.

**Implication for ONE-0d.** Narrow the work list using measured adopters. Keep every existing mandatory broad identity check. Model the expected changes to each key before refactoring. Maintain one ordered input list for both airfield functions and add an independent mutation oracle that cannot inherit the same omission. Qualify any schema expansion separately. Preserve historical verdicts and re-run affected profiles and native oracles on the integrated revision. Use [the rebind tool](../../tools/companions/rebind.py) in report mode first. A hash rewrite cannot establish qualification.

## Duplicates and counterexamples

The source probe compares selected top-level functions, including signature, indentation and internal comments, ignoring trailing blank lines. Equal text is a candidate for review. Check dependencies, failure behavior and call sites before moving it.

| Files | Match in this revision | Decision |
| --- | --- | --- |
| [Blimp](../../app/sim/airship/session.gd) and [quad](../../app/sim/multirotor/session.gd) | `_install_lake`, 15 lines | Share the normalization and detached installation. Leave launch rules and hull handling with each owner. |
| Same sessions | `_clearance`, 14 vs 21 lines | Extract box and vertical capsule arithmetic. Keep the explicit oriented branch used by FPV foliage. |
| [Two-stroke](../../app/physics/glow/two_stroke.gd) and [four-stroke](../../app/physics/glow/four_stroke.gd) | `_read_number` 25, `_sample` 10, `_finite_outputs` 25, `_empty_result` 24 | Share the validated primitives below both evaluators. Keep the engine laws separate. |
| Same glow files | `_read_table`, 41 vs 39 lines | Two-stroke explicitly guards the query locally. Prove caller preconditions or retain wrappers. |
| [Blimp log](../../app/sim/airship/flight_log.gd) and [quad log](../../app/sim/multirotor/flight_log.gd) | `_write_packet`, 18 lines | Confirms ONE-1b. Include the airplane writer and streamed blocks in the port. |

## Four loaded wheels

[The contact probe](../../research/one-engine/contact_probe.cpp) extends the [single-wheel experiment](one-engine-physics-2026-12-11.md#slip-torque-and-work) to four loaded contacts. It calls [`nk::wheels_evaluate`](../../research/native-kernel/src/nk_wheels.hpp) and the full [native truck `evaluate`](../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp) at a frozen state. Both have 3 m/s forward speed, zero body rates, level ground, wheel radius 0.05 m, wheel inertia 0.00003 kg·m², 0.03 s relaxation, friction coefficient 1, stiffness 1,000 N/m, compression 0.01 m and 10 N normal load per wheel. There is no rolling resistance, drive, braking or anchor. Truck suspension travel, travel rate and gravity are zero. Imposed compression supplies the loads on a free chassis away from vertical equilibrium.

The table sums `Fx (3 − 0.05ω) + Fy vy` over all contacts, in watts. It measures dissipation from tangential slip at this instant. The two models share inputs at the patch. The truck includes coupled chassis and wheel dynamics. The airplane evaluator applies its stock tire law. The difference includes both the response law and the coupled solve. This experiment cannot apportion the difference between them or establish which better matches real tires.

| Relative spin (rad/s) | Side speed (m/s) | Airplane (W) | Truck (W), fixed sweeps |
| --- | --- | --- | --- |
| 60 | 0 | 0 | 0 |
| 20 | 0 | −6.400000 | −6.333645 |
| 100 | 0 | −6.400000 | −6.333645 |
| 20 | 0.2 | −6.933333 | −9.590305 |
| 20 | 3 | −125.997451 | −125.448437 |

The nonzero pure-slip cases agree to about 1% in total dissipated power. Adding only 0.2 m/s lateral speed gives a 2.657 W difference, about 38% of the airplane magnitude. Every contact met its friction bound and dissipated or did zero tangential work. Comparing each truck tire force vector under adaptive and fixed 128-sweep evaluation gave a maximum observed difference of 1.73 × 10⁻⁸ N or less in these five cases. Adaptive used 1–8 sweeps. These are measured values. The executable checks nonzero dissipation under slip, the analytic airplane cases, a combined-slip gap above 2 W and an adaptive difference at most 10⁻⁶ N. It does not lock every digit of the table. Force agreement here gives no timing or convergence guarantee away from this fixture.

A second test holds steering target and angle at zero with rate +1 rad/s and natural frequency 18 rad/s. Native truck acceleration is −32.4 rad/s² with damping ratio 0.9 and −36 rad/s² at 1. The latter matches the analytic critical law at `τ = 1/18 s`. This test runs the truck evaluator for both ratios. The aircraft side of the **steering** comparison is analytic. Preserve the damping parameter and test nonzero steering rates before replacing a servo law.

**Decision.** A straight roll or a passive-force check alone will miss a handling change. [ONE-7f](../plans/one-engine-physics.md#share-the-solve-where-the-equations-match) should share force geometry and work checks first. Keep both response laws during that extraction. A proposed common tire law needs combined-slip calibration at moderate speeds alongside the high-slip and zero-slip cases.

## Tick experiment

[The C++ probe](../../research/one-engine/observation_probe.cpp) calls `tick_rb_derivative` and `tick_rk4_substeps` in [the real native header](../../research/native-kernel/src/nk_tick.hpp). Start at rest, mass 1 kg, no gravity, fixed orientation, `h = 1/240 s` and `F(t) = 2 + 240t` N along the first axis. The analytic impulse is `2.5h` N·s and position is `(1 + 1/6)h²` m. Numerical checks use an absolute tolerance of `1e-14` for this fixture. GCC 14.2 on Linux x86-64 produced

```text
pieces=1, evaluations=4, delta_v=0.0104167 m/s, left-sample impulse error=-20%
pieces=2, evaluations=8, delta_v=0.0104167 m/s, left-sample impulse error=-20%
aborted on evaluation 6, partial speed=0.0046875 m/s
tick 6 transition=0.024999999999999998, publication=0.025000000000000001 s
```

- Evaluation counts include the initial derivative supplied by the caller. The initial 2 N times `h` would underestimate impulse by 20%. The integrator matches the analytic result. This example tests the interpretation of a reading.
- RK4 stages two and three share time and differ in velocity. With two pieces, the first piece's fourth stage and the next first stage share time and differ in position. A time-only cache would conflate distinct states.
- Refusing the sixth evaluation yields `Abort` while the output buffer still contains a plausible first-piece result. Discard all candidate output on refusal. A future implementation may clear scratch storage. Adjust this characterization if it changes, retaining the no-publication assertion in the session tests.
- `5h + h` and `6h` are adjacent representable doubles. Integer ticks identify publications. Keep integration arithmetic and precise local event offsets intact.

Both C++ probes also passed with AddressSanitizer and UndefinedBehaviorSanitizer on this host, with leak detection disabled. The tick probe exercises a numerical helper. It does not launch the simulator, exercise production backend selection, prove session rollback or measure FPS.

## Reproduce

Run from the repository root on the plan branch with the reviewed commit available. The native probes compile the checked-out headers. Use the plan revision for the recorded results. Use Python 3.11+ and a C++17 compiler.

```sh
python3 -B -m unittest discover -s research/one-engine
python3 -B research/one-engine/source_impact.py --rev c7606dd4
python3 -B research/one-engine/source_impact.py --graph-only app/physics/ground_vehicle/vehicle_dynamics.gd
build_dir=$(mktemp -d)
g++ -std=c++17 -O2 -Wall -Wextra -Werror -ffp-contract=off -fno-fast-math \
    research/one-engine/observation_probe.cpp -o "$build_dir/observe"
"$build_dir/observe"
g++ -std=c++17 -O2 -Wall -Wextra -Werror -ffp-contract=off -fno-fast-math \
    research/one-engine/contact_probe.cpp -o "$build_dir/contact"
"$build_dir/contact"
```

The baseline experiment expects the named functions, lists and imports at that revision. Once those change, run `--graph-only --rev <candidate>` on each commit and diff the sorted reachable sets. Update the reviewed roots when a session moves. Investigate unresolved edges and verify dynamic paths separately. The Python tests include false edges in comments, cycles, missing roots, empty and invalid normalized sources, line endings, manifest drift and retention of the truck providers.
