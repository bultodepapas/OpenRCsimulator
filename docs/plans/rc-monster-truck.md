# RC trucks: physics laboratory and playable vehicles

The club airfield supports four experimental ground vehicles. **Bisonte MT8** is electric, **MONSTER CAR 2** runs on nitro, **Sendero 318** is an electric crawler and [Névé 360 Trail](rc-tracked-groomer.md#rcv-53b-in-openrc) uses two electric tracks. Garage, dirt circuit, lake shore, laboratory, recording, replay, damage and audio are implemented. All mass, tire, suspension and powertrain values are estimates. Physical calibration, hardware and pilot acceptance, the 500 µs tick target and full package qualification remain open.

**Prefix:** RCV, registered in the [ownership index](../TRACKS.md). This plan owns scope, contracts, open work and acceptance for the trucks. Related documents:

| Topic | Home |
| --- | --- |
| Launch, controls, lab, experiments, crawler | [Operating and research guide](../../research/rc-monster-truck/README.md) |
| Optional turf, wheel and belt response, driving checks by model | [Interactive grass at Club](grass-quality.md#cars-and-rotorcraft-at-club) |
| Shared chassis and native integration | [Native dynamics](rc-native-dynamics.md) |
| Tick and frame cost work (RCV-48a…g) | [Performance plan](rc-car-performance.md) |
| Primary sources, manufacturer reference, asset candidates | [Source record](../research/rc-monster-truck/README.md) |
| Accepted ground and truck decisions | [Ground contact](../decisions/ground-contact.md) |

## 1. Scope and open work

The same physical model serves repeatable experiments and enjoyable driving, jumps and recovery. A successful numerical experiment does not establish real-truck accuracy, and an attractive jump does not establish correct mechanics.

The trucks are fictional. The T-Maxx reference that inspired the 1/8-class Bisonte is a **1/10-scale nitro truck**. Never enlarge its dimensions and silently reuse its mass, inertia, gearing or handling. Do not present any truck as an official or calibrated replica. [Manufacturer sources and limits](../research/rc-monster-truck/README.md#manufacturer-reference).

| Milestone | Player experience | Physical claim permitted |
| --- | --- | --- |
| P0 preview | Inspect the truck and suspension | Asset and coordinate contract only |
| P1 first drive | Drive, brake, reverse and steer on rigid surfaces | Verified equations; provisional parameters |
| P2 off-road | Bumps, grass, jumps, landing, rollover and manual recovery | Qualified contact and suspension inside a stated envelope |
| P3 laboratory | Repeatable experiments and A/B comparison | Numerical verification plus listed measurements |
| P4 release | Clear menus, camera, lessons, audio and packages | Target-hardware performance and user acceptance |

P2, P3 and P4 are all required. The first release does not need multiplayer, deformable bodies, tire FEM, granular soil, a CAD editor or full-scale vehicles.

### Open work

| Area | Remaining | Steps |
| --- | --- | --- |
| Contact | Finite terrain tire footprint, swept contact, event convergence, independent impact refinement and 60 s roof/side rest | RCV-10, 13 |
| Mechanics | Complete work accounting; measured suspension and tire response | RCV-04…07, 11, 12 |
| Drivetrain | Explicit differential and shaft topology, axle roll, battery model and split-grip qualification | RCV-08 |
| Input | Real pistol and stick radio profiles; hardware trial; wider failure injection | RCV-09, 19, 20 |
| Water | Measured displacement, drag and soil response; currents, planing and deformable mud | RCV-10, 13, 25 |
| Launch options | Proposed `--mode=drive\|lab` and `--course=<id>` selectors | RCV-16 |
| Driving and lessons | Longer jump qualification, jump curriculum, camera and rollover scenarios, novice and experienced driver tests | RCV-18, 21, 22 |
| Laboratory | Measured presets and a complete automated A/B workflow | RCV-23, 24 |
| Audio | Synchronized recordings, device latency and listening checks | RCV-25 |
| Physical validation | Measurement campaign and held-out comparison | RCV-26, 27 |
| Cost and release | 500 µs tick target, worst ticks, frame pacing, full application export, Linux and macOS packages, clean clone and CI | RCV-28…31 |
| Nitro | Physical calibration and fuel-mass coupling | RCV-32, 35, 36 |
| Airfield circuit | 1080p qualification on integrated and Apple GPUs, aircraft-on-dirt feel, driver review of the raised verges, Windows and macOS extension rebuild | RCV-43, 52 |
| Later | Advanced soil, tire and damage models; then consolidate this plan into the operating guide | RCV-33, 34 |

## 2. Fit with the repository

| Path | Purpose |
| --- | --- |
| [`app/physics/ground_vehicle/`](../../app/physics/ground_vehicle/) | Data validation, loads, suspension, tires, drivetrain, contact and state layout |
| [`app/sim/ground_vehicle/`](../../app/sim/ground_vehicle/) | Session, starts, checkpoints, recording and experiments |
| [`app/vehicles/ground/`](../../app/vehicles/ground/) | Scene, garage, laboratory and visual builders |
| [`app/data/vehicles/ground/`](../../app/data/vehicles/ground/) | Generated truck parameters; edit the generator inputs instead |
| [`app/data/ground_vehicle/`](../../app/data/ground_vehicle/) | Course definitions |
| [`research/rc-monster-truck/`](../../research/rc-monster-truck/) | Generators, native source, experiments and analysis |

Home lists the trucks through the [vehicle roster](../../app/app_state/vehicle_roster.gd) and remembers the selection. `AircraftCatalog` stays limited to aircraft, so adding a truck cannot put it into airplane trim, fleet or golden-flight loops. Coordinate shared shell, input, camera, audio and collision changes with their owners in [TRACKS](../TRACKS.md). `app/main.gd` remains the airplane path unless a shared extraction proves parity.

## 3. Architecture and state contracts

**Decision:** a float64 truck simulation connected to Godot presentation at the same boundary as aircraft. The native C++ path is preferred; the GDScript evaluator remains the reference and fallback.

| Alternative | Why it is not the authority |
| --- | --- |
| Godot [`VehicleBody3D`](https://docs.godotengine.org/en/4.7/classes/class_vehiclebody3d.html), rigid bodies and joints | Documented realism limits. Ray wheels and [engine-body state](https://docs.godotengine.org/en/4.7/tutorials/physics/large_world_coordinates.html) do not meet the float64, replay and checkpoint contracts. Suitable for disposable comparisons. |
| [Jolt vehicles](https://github.com/jrouwe/JoltPhysics/blob/master/Docs/Architecture.md) | Large-world mode does not make all velocities, rotations and calculations double precision. Its licensed contact algorithms are useful references. |
| [Project Chrono](https://api.projectchrono.org/wheeled_tire.html) | Packaging and real-time cost are unqualified, and full-size tire values are not RC measurements. Suitable as a pinned offline reference. |

Revisit the authority only if correctness, cost or contact complexity requires another architecture.

### 3.1 Session contract

- The activity host adapts pause, hold/release, explicit resume, reset, recording and presentation status. Releasing a hold does not resume the run.
- Do not add fake aircraft properties or empty trim and calibration calls to a truck to satisfy aircraft callers.
- Invalid preparation cannot leave a half-started session. A rejected start restores the previous Home state and explains why.

### 3.2 Vehicle data

Truck data is separate from `openrc-aircraft v2`. Every physical quantity carries `{value, unit, kind, source}` with the shared vocabulary: `manual`, `measured`, `derived`, `borrowed`, `estimated`. The [loader](../../app/physics/ground_vehicle/vehicle_data.gd) rejects unknown fields, missing sources, impossible geometry, non-physical inertia and components counted twice.

Identity covers source inputs, generator, normalized model, materials, course and solver. Model and visual asset hashes stay separate, so appearance cannot change inertia. A parameter edit creates a new experiment identity and requires a reset to a valid start.

### 3.3 State, checkpoints and traces

- World coordinates are NED and body coordinates FRD. Wheel order is always FL, FR, RL, RR seen by a driver looking forward.
- Controls and controller state are sampled once per outer tick. Loads are evaluated at every integration stage.
- Contact history, modes and events are replay data. They participate in rollback and checkpoints.
- Camera, particles, wheel phase interpolation and audio never write physical state.
- Checkpoints bind family, model, course, material, solver, experiment and backend. Mismatched, truncated or non-finite data is refused; never reinterpret an old layout by guessing missing state.
- Trace channels state whether they are pre-tick, post-tick or interval-integrated. Record peaks across internal steps so landing peaks are not lost.

The current solver is `openrc-ground-vehicle-dynamics-rk4-v9` ([source](../../app/physics/ground_vehicle/vehicle_dynamics.gd)). Version 9 (RCV-54) adds air drag from an optional drag area, in still air and at the sprung center of gravity. Drag area, water displacement and damage energies are estimates in each vehicle file. Checkpoint and recording formats are v4; checkpoint v3 loads when its other identities match ([session](../../app/sim/ground_vehicle/session.gd)).

## 4. Physical model

### 4.1 Chassis, CG and rollover

Derive mass, CG and inertia from the component inventory. Moving ballast changes CG and inertia together through the parallel-axis theorem.

The truck may lift wheels, pitch, roll and overturn without an angle clamp or stabilizing torque. Distinguish quasi-static support, untripped dynamic rollover, tripped rollover and explicit recovery.

For a symmetric rigid fixture on flat ground, `SSF = track / (2·h_CG)` and tipping occurs at `tan(tilt) = SSF`. Check sliding first. This is an oracle, not a dynamic threshold for a compliant truck ([NHTSA](https://www.nhtsa.gov/sites/nhtsa.gov/files/rolloverresistance.pdf)).

### 4.2 Suspension

The model carries four moving hubs with a configuration-dependent coupled mass matrix. Do not apply a tire force to both the whole vehicle and an unsprung mass, or hide missing inertia and transport terms with damping.

- With motion ratio `r = dx_shock/dx_wheel`, the local wheel rate is `k_wheel = k_shock·r²`. Nonlinear geometry needs the full generalized-force mapping. Sum multiple shocks per wheel.
- Springs, compression and rebound damping, anti-roll bars and progressive stops act through the [shared chassis](rc-native-dynamics.md#shared-car-physics).
- Clamp tensile **ground normal force**; never teleport suspension travel.
- Damper oil grade alone does not supply a damping coefficient.
- Tune ride height with springs, preload and geometry, never by moving the CG for visual stability.

### 4.3 Tires and low speed

- Evaluate patch velocity from body translation, rotation, hub motion and wheel spin in the actual contact frame.
- Use a finite low-speed formulation. A parked truck must hold without jitter, slide under enough load and release when contact is lost.
- Keep combined force inside `(Fx/(μx·Fn))² + (Fy/(μy·Fn))² ≤ 1` for `Fn > 0`. A force bound alone does not prove a stateful tire is passive.
- Tire stiffness, suspension stiffness and surface compliance are separate. So are rolling resistance, sliding friction and grass drag.
- Do not import road-car Pacejka coefficients. A wet-looking shader must not change grip; a selected physical surface may.

### 4.4 Wheel geometry and collisions

One suspension ray misses edges and sidewalls. Use a finite radius and width envelope or deterministic samples. Several samples must not multiply the supported load. Refine contact geometry independently of the time step. [Jolt's cylinder tester](https://jrouwe.github.io/JoltPhysicsDocs/5.6.0/_vehicle_collision_tester_8h_source.html) is a useful reference.

At 20 m/s a truck travels about 83 mm per 240 Hz tick, so tick rate alone cannot prevent tunneling. Use separate chassis proxies for the underside, bumpers, sides and roof.

A wheelie or rollover stays under truck physics and never enters the aircraft wreck path. Damage thresholds are estimates until physical evidence exists.

### 4.5 Drivetrain, steering and air control

- Drive torque passes through the declared motor or engine, ratios, losses and couplings to the wheels. Never apply a target-speed force to the chassis.
- An open differential constrains mean speed and splits torque equally in its ideal limit. A locked coupling constrains relative speed. Locked differentials and axle roll are not modeled today.
- Electric trucks go forward → brake → neutral → reverse. A full-speed brake command never becomes instant reverse. The nitro truck has no reverse.
- Steering uses a servo with rate and angle limits. Any beginner limit is a labelled, recorded assist; hidden speed-dependent steering is not allowed.
- In flight, throttle and brake exchange angular momentum: `H_total = H_chassis + Σ H_wheel/hub + H_shafts`, about one inertial origin over disjoint inventories. Include the hub orbital `r × m·v` term and do not count a reaction torque twice. Wheel torque gives no thrust in free flight.
- Changed gravity is a marked laboratory intervention.

## 5. Terrain, materials and course

Physics and rendering use the same accepted course geometry, with simplification error recorded. Height queries cover single-valued ground; walls and vertical faces need explicit solids. Test seams from both directions and diagonally.

The [club circuit](../decisions/ground-contact.md) is a figure eight on the airfield, and aircraft wheels roll on the same surface. Custom fields do not receive it. The older synthetic `practice.json` course remains a test fixture.

Surface records separate grip, rolling resistance, compliance, roughness and vegetation drag. There is no universal grass coefficient; label provisional values. Lake loads act above the real shared bed. [Water evidence and limits](../research/rc-monster-truck/RCV-water/README.md).

Useful controlled stations: level pad, material strips, isolated and alternating bumps, increasing curb, ramp and landing pad, slope or bank, skidpad or slalom, and an inverted-rest fixture. Size obstacles as fractions of tire radius and suspension travel.

## 6. Numerical qualification and performance

The public clock stays at 240 Hz. Contact changes, full travel, brake lock and reverse engagement are events, so smooth fourth-order convergence does not apply across them.

1. Check analytic rigid-body, tire-sign and suspension fixtures outside `app/`.
2. Estimate the highest sprung, unsprung and contact frequencies for each configuration. Check stability margin, not only finite output.
3. Compare 240, 480, 960 and 1920 Hz references and refine contact geometry separately. Use another integration method where feasible.
4. Add deterministic internal steps when needed. Inputs are sampled once, the tick commits atomically and the step policy belongs to solver identity. Ordinary dry terrain uses one step; wet and fast-touchdown cases can use more.
5. If cost is too high, profile and improve the native path. Do not lower the global rate or soften forces to make a truck cheaper.

A supported model declares its speed, obstacle, spring, tire and mass ranges. An out-of-domain stop is visible, traced and distinct from a crash.

The target is **500 µs per complete 240 Hz physics tick** on the slowest accepted machine, including internal steps and contact queries. It is not met today. Report median, p95, p99, maximum and worst contact ticks separately from rendering cost. The [performance plan](rc-car-performance.md) owns measurements and next steps.

## 7. Menus and input

- Home offers **Drive** instead of aircraft starts. Hide aircraft-only features such as trim, smoke, flaps and Workshop.
- Restart reproduces the accepted setup. **Recover** is explicit, moves the truck to a clear pose, starts a new run segment and marks it assisted. There is no automatic self-righting in the laboratory.
- Saving or discarding a trace must be explicit and failure-visible.
- Switching between vehicle families must not carry throttle, trim, camera, collision world, audio or holds across.
- The launcher accepts exactly one user argument, `--vehicle=<id>`, with `mt8-bisonte`, `monster-car-2` or `sendero-318`. New selectors must reject conflicts and unknown IDs and must not change aircraft preferences.

Arming requires neutral inputs. Focus or device loss releases propulsion and pauses; resuming requires neutral again.

| Device | Contract |
| --- | --- |
| Keyboard | Self-centering steering and release-to-zero drive; not the airplane's held throttle |
| Gamepad | Left stick steers; right trigger drives; left trigger brakes; reverse follows the selected truck |
| Pistol radio (open) | Steering wheel plus centered forward/brake trigger with calibrated neutral and endpoints |
| Stick radio (open) | Explicit centered or one-way throttle profile; never inferred from axis count |

## 8. Camera, presentation and lessons

Chase is the default driving view, with operator, orbit and circuit overview available. Fit the camera to real truck dimensions. Handle reverse, ramps, occlusion and inversion, and check jitter at 30, 60 and 144 FPS. Effects and audio follow accepted telemetry and change no physics. A bumper or FPV view is optional later work.

The jump lesson has five steps: approach and stop in a marked zone; cross one low bump; jump a small ramp at a repeatable speed; compare coast, throttle and brake in flight; land and settle on the wheels. Define landing thresholds per lesson and score from committed events and simulation time.

## 9. Laboratory and physical measurement

A run is identified by model, course, material, gravity, controller, solver, command tape and seed. A/B repeats the same start and tape with one deliberate intervention. When that changes several derived values, such as CG and inertia, show them.

| Experiment | Change | Record |
| --- | --- | --- |
| Balance | Ballast position | Corner loads, CG and static margin |
| Suspension drop | Height, spring, damping, preload | Travel, wheel load and energy |
| Bump sweep | Speed, size and phase | Contact loss, peak travel and acceleration |
| Coast or brake | Surface and brake setup | Speed, distance, slip and energy |
| Tilt | Slope, material and CG | First slip, unload and tip angles |
| Steering circle | Angle, speed, grip and differential | Radius, yaw rate and side load |
| Split surface | Left/right grip and coupling | Wheel spin, torque and yaw |
| Jump | Ramp, speed and airborne command | Takeoff, landing, airtime and momentum |
| Roof slide | Entry state and surface | Contact sequence, energy and pose |

### Measurement campaign (RCV-26, 27)

Use one identified real truck, with its configuration, surface, raw files, hashes, calibration and uncertainty retained. Split calibration and held-out trials before fitting, and freeze tolerances before opening held-out data.

- **Mass:** corner scales, raised-axle or tilt CG height with tire-deflection correction, and pendulum or bifilar inertia.
- **Suspension:** force versus shock and wheel travel, motion ratio, sag and rebound at several speeds.
- **Tires:** loaded radius, vertical force, coast-down, drawbar, braking and constant-radius tests on identified surfaces.
- **Powertrain:** voltage, current, motor and wheel speed, brake modes, ratios and losses.
- **Dynamics:** synchronized high-speed side and front video over surveyed obstacles, plus telemetry where available.

Matching an analytic check or another simulator is not validation of a real truck.

## 10. Acceptance matrix

These are **proposed engineering gates**. Freeze or justify changes before observing acceptance results, and combine relative with absolute tolerances near zero.

| Gate | Requirement |
| --- | --- |
| G-DATA | Reject missing sources or units, unsupported combinations, invalid inertia, duplicate corners, non-finite values and unknown fields. Load, reload and restore are transactional. |
| G-REST | Level loads sum within 0.1% of weight; pitch and roll moments within 0.1% of weight × wheelbase or track. After settling, drift <1 mm and speed <0.1 mm/s over 60 s. Slopes hold or slip correctly. |
| G-SMOOTH | Free fall, wheel acceleration and quarter car match a reference. Expect fourth-order refinement only on smooth segments. |
| G-CONTACT | No tunneling in curb, diagonal, ramp and inverted cases. Penetration <1% of tire radius in ordinary driving and <3% in declared impacts. Bound body-proxy error separately. |
| G-REFINE | 240→1920 Hz and independent contact refinement converge. Landing impulse, peak travel and stopping distance differ by <2% between fine references and against production. Report peak-force nonconvergence. |
| G-ENERGY | No sustained energy gain in passive fixtures. Work balance closes to <0.5% with a declared floor; angular momentum drifts <0.1% without external torque. |
| G-ROLLOVER | Rigid tilt oracle within 0.5°; low-friction cases slide before impossible tipping; roof and side rest stay finite and stable for 60 s. |
| G-DRIVE | Verified torque, speed and power signs in both directions. Braking crosses zero without adding energy. Open, locked and split-grip cases meet their constraints. Steering and air-correction directions are checked independently. |
| G-REPLAY | Restore during braking, wheel lift, flight, contact change and overturned rest. Injected failure rolls back everything. 30/60/144 FPS and audio or overlays on/off preserve results. |
| G-REGRESSION | Aircraft data, golden flights, input, starts, ground handling and captures keep their baselines. Do not re-record goldens for a truck-only change. |
| G-UI | English and Spanish at 1920×1080 first, then 1280×720, with supported scaling. Exercise focus, rejection, future settings, input isolation, device loss, save failure and family round trips with real events. |
| G-ASSET | Correct dimensions, datum, pivots and articulation signs; no hidden mirror or scale; licenses, manifest and loadable exports. |
| G-COST | Complete tick ≤500 µs, with tails, worst events and full-scene pacing on target hardware. |
| G-PHYSICAL | Held-out measurements on identified hardware meet predeclared criteria. Without data this gate stays open. |
| G-PLAY | One novice and one experienced RC driver complete free drive and the jump lesson. Proposed: three controlled landings each within 15 minutes of onboarding. Record recoveries, confusion and camera discomfort. |
| G-PACKAGE | A fresh checkout imports and exports all resources. Windows, Linux and macOS launch paths pass. No `.blend`, local reference or unlicensed source enters the pack. |

Checks must detect deliberate defects in disposable copies: inverted steering, omitted wheel reaction, doubled normal force, friction-limit bypass, corrupted contact memory, missing asset, unrecorded recovery and skipped curb contact.

## 11. Execution order and reviewable steps

Finish contact and suspension qualification before the full jump curriculum, then the laboratory, physical validation and release. Measurements can start early, but fitted values wait for a frozen reduction method. Implementing part of a step does not close its physical, hardware or release gate; section 1 lists what remains.

| Step | Outcome | Evidence |
| --- | --- | --- |
| RCV-00 | Track, source investigation and plan | [Sources](../research/rc-monster-truck/README.md) |
| RCV-01, 02, 03 | Test envelope, authorized MT8 asset and strict generated vehicle data; measured inventory open | [RCV-14a](../research/rc-monster-truck/RCV-14a/README.md) |
| RCV-04, 05, 06, 07 | Suspension benches, supported truck, tires and steering; 31-value coupled chassis state | [04a](../research/rc-monster-truck/RCV-04a/README.md), [04b](../research/rc-monster-truck/RCV-04b/README.md), [handling](../research/rc-monster-truck/RCV-handling/README.md) |
| RCV-08 | Electric drive, braking and reverse; differential and battery model open | [Drive](../research/rc-monster-truck/RCV-drive/README.md) |
| RCV-09 | Transactional session, checkpoints and replay | [Runtime](../research/rc-monster-truck/RCV-runtime/README.md), [audit](../research/rc-monster-truck/RCV-audit/README.md), [later audit](../research/rc-monster-truck/RCV-audit-2026-10-15/README.md) |
| RCV-10, 11, 12, 13 | Wall and hull contact, unsprung motion, air coupling, course and water; finite tire footprint open | [Track](../research/rc-monster-truck/RCV-track/README.md), [water](../research/rc-monster-truck/RCV-water/README.md) |
| RCV-14, 15, 16, 17 | Articulated asset, Home entry, garage, separate scene and direct launch | [RCV-14a](../research/rc-monster-truck/RCV-14a/README.md), [runtime](../research/rc-monster-truck/RCV-runtime/README.md) |
| RCV-18, 19, 20, 21, 22 | Cameras, neutral arming, recovery, free drive and tested tabletop hop; playtests and curriculum open | [Runtime](../research/rc-monster-truck/RCV-runtime/README.md) |
| RCV-23, 24 | Bounded lab edits, overlays, plots, recording and experiment tools | [Guide](../../research/rc-monster-truck/README.md#drive-and-experiment) |
| RCV-25 | Audio, dust, grime, lamps and estimated damage | [Effects](../research/rc-monster-truck/RCV-effects/README.md), [RCV-50](../research/rc-monster-truck/RCV-50/README.md), [RCV-51](../research/rc-monster-truck/RCV-51/README.md) |
| RCV-26, 27 | Physical measurement and held-out validation | Open |
| RCV-28, 29, 30, 31 | Cost, regression, usability and release qualification; partly checked | [Runtime](../research/rc-monster-truck/RCV-runtime/README.md), [performance](../research/rc-monster-truck/RCV-performance/README.md) |
| RCV-32 | Nitro variant, delivered through RCV-35 and 36; physical validation open | See below |
| RCV-33 | Advanced soil, tire and damage models. Damage remains estimated. | [Experimental mud, tire tracks and deformable ground plan](rc-surface-interaction/README.md) |
| RCV-34 | Consolidate this plan into the operating guide | After delivery |
| RCV-35, 36 | MONSTER CAR 2, engine and fuel service, clutch, sound and effects | [35](../research/rc-monster-truck/RCV-35/README.md), [36](../research/rc-monster-truck/RCV-36/README.md) |
| RCV-37, 38, 39 | Nitro presentation cost, vehicle lighting and shared grime materials | [37](../research/rc-monster-truck/RCV-37/README.md), [38](../research/rc-monster-truck/RCV-38/README.md), [39](../research/rc-monster-truck/RCV-39/README.md) |
| RCV-40, 41, 42 | Terrain sampling, identity checks and native road transport made cheaper with exact results | [40](../research/rc-monster-truck/RCV-40/README.md), [41](../research/rc-monster-truck/RCV-41/README.md), [42](../research/rc-monster-truck/RCV-42/README.md) |
| RCV-43 | Circuit shown on the airplane field with its physics | [43](../research/rc-monster-truck/RCV-43/README.md) |
| RCV-44, 45 | Explicit native cost admission and prepared native airfield geometry | [44](../research/rc-monster-truck/RCV-44/README.md), [45](../research/rc-monster-truck/RCV-45/README.md) |
| RCV-46, 47 | Native RK4 and nitro powertrain; frame and road cost | [Native dynamics](rc-native-dynamics.md), [47](../research/rc-monster-truck/RCV-47/README.md) |
| RCV-48 | Cost investigation, shared chassis audit and native dry/wet contact batches; further steps in the performance plan | [48](../research/rc-monster-truck/RCV-48/README.md), [chassis](../research/rc-monster-truck/RCV-48-chassis/README.md), [48b](../research/rc-monster-truck/RCV-48b/README.md), [dry](../research/rc-monster-truck/RCV-48b-dry/README.md), [wet](../research/rc-monster-truck/RCV-48b-wet/README.md) |
| RCV-49 | Suspension linkage, dampers, bars, brakes and powertrain tuning | [49](../research/rc-monster-truck/RCV-49/README.md) |
| RCV-50, 51 | Powertrain voices; wheel, water and collision audio | [50](../research/rc-monster-truck/RCV-50/README.md), [51](../research/rc-monster-truck/RCV-51/README.md) |
| RCV-52 | Natural ground around the airfield circuit: mounds, berm backs, loam and mud finish, trackside plants | [52](../research/rc-monster-truck/RCV-52/README.md) |
| RCV-53 | Névé articulated Blender study and playable twin-track drive | [Design and limits](rc-tracked-groomer.md) |
| RCV-54 | Air drag, water displacement and damage energies per vehicle; Monster Car 2 gearing | [Air](../../app/tests/test_rcv_air_drag.gd), [water](../../app/tests/test_rcv_vehicle_water.gd) and [impact](../../app/tests/test_rcv_impact_scale.gd) tests |

## 12. Decisions

| Decision | Current choice | Revisit when |
| --- | --- | --- |
| D1 physical reference | Fictional trucks; Bisonte is 1/8 class with T-Maxx inspiration | An identified real platform gives better measurement access |
| D2 powerplant | Electric first; nitro is a separate vehicle | Better engine, clutch or gearbox data appears |
| D3 solver | Float64 truck modules, native preferred | Correctness, cost or contact needs another architecture |
| D4 suspension | Reduced kinematics with unsprung dynamics | Measured linkage falls outside the model |
| D5 contact | Finite tire envelope and chassis proxies | RCV-10 selects samples, envelope and sweep |
| D6 catalog | Shared Home roster, separate ground catalog and session | A shared interface genuinely needs to change |
| D7 camera | Chase by default; operator and orbit available | Driver trials show a better choice |
| D8 terrain | Rigid surfaces with explicit relief | Measurements justify calibrated compliance or soil |
| D9 recovery | Explicit, and marks the run | A separately labelled game mode needs assistance |
| D10 assets | Reuse licensed assets and reference code before making equivalents | No candidate fits after review |

Main risks: contact discontinuities and stiff tires at RC scale, incorrect wheel momentum, unknown tire coefficients, visual pivots that disagree with hardpoints, and an estimated truck being presented as validated.

## 13. Letter and delivery contract for the Blender developer

Use this contract for a new or revised truck asset. The original letter was a draft and was never sent. [RCV-14a](../research/rc-monster-truck/RCV-14a/README.md) records the delivered Bisonte asset, its bindings and its follow-ups.

**Brief:** a substantial, readable RC truck with exposed working suspension and a convincing underside. Look first for reusable assets whose licenses permit modification and redistribution; "free" in a search result is not a license. Agree on datum, dimensions, mechanism and powertrain before detailing. The artist owns the visual proposal. Physics owns mass, CG, inertia, forces and contact laws.

### 13.1 Required delivery package

- Reuse audit: candidates, exact URLs, authors, versions, licenses and reasons for the choice.
- Dimension sheet: overall size, wheelbase, tracks, tire radius and width, clearance, rest pose, datum and units.
- Editable `.blend`, textures, Blender version, and export script or settings.
- One GLB per accepted variant or LOD arrangement, with PBR textures and license notices and no absolute paths.
- Binding manifest: hardpoints, pivot axes, rest transforms, motion limits, parts, proxies, anchors, materials and hashes.
- Inspection views, including the underside, full bump, droop and steering, plus Godot screenshots.
- Change record that reproduces the export.

### 13.2 Coordinates and articulation contract

One metre in Blender equals one metre in Godot. The imported model uses +X right, +Y up and −Z forward. Its datum is a stable chassis point, not the changing CG; the renderer applies the CG offset.

```text
vehicle_root
  chassis
  body_shell
  wheel_<corner>_mount                 [FL, FR, RL, RR]
    wheel_<corner>_suspension
      wheel_<corner>_steer
        wheel_<corner>_spin
          wheel_<corner>_mesh
  suspension_links_<corner>_<part>
  shock_<corner>_<index>_body / shock_<corner>_<index>_shaft
  camera_chase_target / camera_front_mount
  audio_motor / audio_contact_<corner>
  proxy_<component>_<index>            [source/debug only; not a second physics system]
```

`mount` holds the fixed rest orientation; driven pivots start at identity. Do not drive Euler angles onto a node that already contains the rest transform. A rear steering pivot does not imply rear steering. Avoid negative-scale parents. Check steering and spin signs in Godot with a marked witness vertex. Links must clear the tire and body through combined full steering and travel, except for documented cosmetic overlap.

### 13.3 Materials, geometry and performance

Use glTF metallic/roughness materials that work in Godot; Blender-only shaders do not survive export. Prefer opaque materials and shared atlases.

Provisional review budgets: LOD0 60k–100k triangles, LOD1 20k–35k, LOD2 5k–10k; 8–12 near material surfaces; 2K textures, with 4K only where inspection shows a need. Revise them with target-GPU evidence. LOD changes must not move wheel centers or detach shocks.

Contact proxies are a small set of named closed shapes, separate from the visual mesh. The GLB must not contain an authoritative rigid body or root motion.

### 13.4 Milestones and acceptance

1. **B1, reuse and dimensions:** legal rights and geometric fit are clear.
2. **B2, articulated draft:** accepted datum, hardpoints and moving parts pass imported witness tests.
3. **B3, visual finish:** materials, underside, shadows, LODs and clearances pass review on the practice terrain.
4. **B4, reproducible handoff:** sources, manifest, licenses, hashes and captures pass a clean-machine import.

Reject unclear rights, missing editable source, unit mismatch, joined wheel and body meshes, baked-only suspension, missing underbody or roof proxies, changed pivot names, hidden texture paths and unsupported mass claims.
