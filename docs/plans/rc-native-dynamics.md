# RCV-46 · Native dynamics for the RC ground vehicles

The [ground vehicle track](rc-monster-truck.md) owns this work. The
[roadmap](../../ROADMAP.md) sets priorities and the
[backend policy](../STACK.md#native-backend-policy) governs promotion.
The [qualification report](../research/rc-monster-truck/RCV-46/README.md)
records the builds, trajectory comparisons and open platform checks.
The [RCV-47 measurements](../research/rc-monster-truck/RCV-47/README.md)
cover the subsequent CPU and graphics work.

## Shared car physics

All four vehicles use one chassis. The current solver is v8. [RCV-49 tuning and measurements](../research/rc-monster-truck/RCV-49/README.md) cover the electric motor, glow engine, steering linkage, suspension and brake bias in solver v7. The [comparison and suspension audit](../research/rc-monster-truck/RCV-48-chassis/README.md) records the behavior change for loaded springs and the limits of the measurements.

| Owner | Shared contract | What varies |
| --- | --- | --- |
| [VehicleData](../../app/physics/ground_vehicle/vehicle_data.gd) | Normalize SI quantities and reject invalid mass, inertia, lengths and forces | Geometry, mass distribution, spring and tire parameters, brake split, steering limits and power source |
| [VehicleDynamics](../../app/physics/ground_vehicle/vehicle_dynamics.gd) | One 31-value state layout, four moving hubs, arm geometry, spring and stop loads, steering, rotor coupling and wheel torque allocation | Drive command or signed torque from a coupled power source |
| [Native kernel](../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp) and script reference | Solve the same 14 generalized accelerations. Each wheel uses compliant contact, combined friction, slip relaxation, rolling resistance and a brake constraint. Apply the same hull and [water](../../app/physics/ground_vehicle/vehicle_environment.gd) laws | Wheel positions, radii, hull probe inventory and the actual surface at each point |
| [GroundVehicleSession](../../app/sim/ground_vehicle/session.gd) | One 240 Hz transaction, spawn selection, damage observer, recording and rollback | Installed state width, powertrain telemetry and service actions |

For compression `x`, suspension telemetry reports `F₀ + kx + cẋ + kbar(x − xopposite)`. The optional axle table selects compression or rebound damping. Each bar stores energy once per axle. Stop loads are separate and can include a progressive elastomer before full travel. The preload contributes `−F₀` to the compression coordinate and `F₀x` to potential energy relative to the authored rest datum. The static initializer balances the spring and compliant stops against one quarter of sprung weight, including when `F₀ = 0`. The travel limit allows at most 5 mm of stop deflection during the loaded terrain fit. An omitted preload stays absent in the normalized model and acts as zero.

The shared adapter adds corner loads to a private copy of any caller forces before combining water loads. This preserves force order and the existing native interface. Electric drive subtracts the normalized wheel speed along the requested direction from voltage duty at each stage. It coasts above that speed and bounds reversing torque by commanded stall torque. [NitroDynamics](../../app/physics/ground_vehicle/nitro_dynamics.gd) computes engine speed, fuel use and signed clutch output once per tick by midpoint integration. The clutch already supplies torque at the operating speed, so the adapter disables electric back EMF for this load. Negative torque back-drives the engine. The chassis holds that torque during RK4. The two proposed engine values are appended only to a successful body result. Endpoint telemetry independently evaluates instantaneous engine rates and includes flywheel energy.

Keep the 31-state electric and 33-state nitro layouts, including the historical electric steering names in recordings. Stock sessions use the installed native integrator when available. With an evaluator-only library, a script reference or wrapped callbacks, Simulation supplies the first stage and observes each trial. A rejected trial cannot publish body motion or fuel use. Use the same backend and implementation identities for checkpoint restore and replay.

## Starting point

Both installations can already select the separate ground GDExtension.
It solves the coupled mass matrix, tire friction, suspension, steering,
wheel drive and hull contact. It can also prepare terrain and track geometry.
The aircraft extension alone supplies none of these calls. A missing or
incompatible ground installation leaves the reference active. An old, internally
consistent receipt can still identify a previous build in a developer checkout.

| Installation | Work remaining at the start of this step |
| --- | --- |
| Bisonte MT8, electric | The session dispatches four script stages per moving substep. Each native evaluation decodes the model and returns a full telemetry dictionary even for integration. |
| MONSTER CAR 2, nitro | Script computes two engine evaluations, adapts clutch torque to the shared body and runs the same body RK4. Its composite backend name alone cannot prove native engine execution. |

[Previous measurements](../research/rc-monster-truck/RCV-45/README.md)
identify road callbacks as a major cost. The complete tick includes terrain,
damage, validation and publication. A faster integrator addresses only part of it.

## Implementation order

1. **RCV-46a · Body.** Add a float64 RK4 entry to the ground extension. Decode
   the model and controls once per integration. Keep stage accelerations and
   rates in C++ and request only road samples on the ordinary dry path. Reuse
   the first derivative when supplied by Simulation. Preserve exact rest,
   stage quaternion handling, substep count, brake allocation and external loads.
   At every stage check for water and nearby walls. Route those stages through
   their existing specialists with the same center sample and native body solve.
2. **RCV-46b · Nitro.** Keep the two engine states separate. Evaluate combustion,
   fuel limits, governor, signed clutch impulse and gearbox losses in C++ at the
   initial point and midpoint. Pass only the 31 body states to RK4. Keep the
   instantaneous telemetry calculation as an independent script witness.
3. **RCV-46c · Selection and failures.** Use the verified library automatically.
   Retain the script specification, explicit reference selection and compatibility
   with earlier evaluator-only builds. Verify completed native calls per vehicle.
   A rejected native operation fails the candidate tick. Never resample controls
   or retry a failed solve on another backend. Simulation still owns the 240 Hz
   transaction. The session owns damage, recording, restore and replay.
4. **RCV-46d · Qualification.** Run the [pinned builder and parity checks](../../research/rc-monster-truck/native/README.md)
   on each target. Verify fresh-process selection and matching source, toolchain
   and library receipts. Require byte agreement with the prior integration
   over the same evaluator, plus independent reference trajectories, free flight,
   refinement, braking, reverse, fuel exhaustion, wet and obstacle cases.
   Require rejection of malformed data and foreign checkpoints, same-build
   replay and rollback. Keep the aircraft goldens unchanged.

## Desktop acceptance

| Target | Required evidence |
| --- | --- |
| Linux and Windows x86_64 | Build with locked GCC and MSVC respectively. Require installed integration checks for both trucks, then the matched two-platform install and exported executable smoke on each OS. |
| Apple Silicon | Build with the pinned editor and Apple Clang profile. Exercise both trucks in a fresh ARM64 process. Qualify a distributable signed app and library together before enabling native in the universal export. The [ad-hoc launch failure](../research/rc-monster-truck/RCV-45/README.md) remains a separate delivery constraint. |
| Other architectures and absent or refused artifacts | Confirm reference selection and replay under the matching identity. Keep unsupported releases on the reference until individually qualified. |

Compare the existing Bisonte straight drive and Nitro mixed-control tapes on the
same quiet machine with the same editor. Record backend and trajectory hashes,
mean, p95, maximum and counts above the 4.167 ms tick interval. Retain the
500 µs whole-tick target. Check rendered pacing at 1080p and native Retina output
on the appropriate hardware separately. If road sampling still dominates,
profile a prepared batch of dry surface channels against complete road samples,
including track edges, lake transitions and obstacle diagnostics. For the nitro
tape, measure the friction residual and cost at the sweep cap before changing
the solver. Check passivity and slip under braking and acceleration. Do not lower
the clock, reduce friction sweeps or quantize terrain to meet a timing target.
Physical calibration and driver acceptance require separate evidence.

## RCV-47 frame time and road cost

1. Compare the force evaluator, RCV-46 and the candidate under the same
   God Test drives. Hold output at 1920×1080 and check the actual library
   and render scale. Use an independent 67% scale run to locate pixel cost.
2. Move dry road composition into the prepared native context. Preserve the
   lake stencil, material order, contact channels, feature IDs, walls and
   reference path. Hoist only values that are invariant over friction sweeps.
3. Share rig interpolation weights and avoid redundant spin transforms.
   Skip texture samples only when their color contribution is zero. Compare
   every fixture pose and matched paused images before accepting these changes.
4. Report FPS, slow frames and whole-tick costs separately. Require exact
   trajectory and session comparisons, an installed native execution check
   on each tested platform and unchanged aircraft goldens. Keep graphics
   presets and simulation frequency fixed in the main comparison.
