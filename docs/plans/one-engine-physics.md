# ONE · Shared physics for aircraft and ground vehicles

**Active plan. ONE-7e-a is delivered; the rest is open or partly started.** [Step status](one-engine.md#steps) · [Experiments](../research/one-engine-physics-2026-12-11.md) · [Powertrain](one-engine-propulsion.md) · [Acceptance](one-engine-qualification.md#physics-change-propagation)

Goal: one owner for each physical calculation that means the same thing across vehicles. A wheel-kinematics fix should reach an airplane and a truck through the same evaluator and test suite. Each component declares its geometry, material, coefficients and state; the family assembles components and adds its own equations.

Migration preserves existing physics. A new equation or a changed domain needs a separate decision by its physics owner, a versioned law and a [replay identity](one-engine-qualification.md#physics-change-propagation).

## Delivery order

Pair the two most revealing consumers first: airplane and truck for contact, airplane and helicopter for drag. Quad and airship join the regression set at once. Ship each proven pair independently; correcting a shared law never waits for a whole-family rewrite. GP, RCV, HELI, DR, BL, SF and NK keep their [responsibilities](../TRACKS.md).

| Packet | Work in order | Required evidence |
| --- | --- | --- |
| **ONE-0d** · SF, GP, RCV, NK | **a.** Capture force, moment, location, work and refusal witnesses from real installations. **b.** Extend source fingerprints before extracting helpers. **c.** Keep the two deliberate failures of the [native probe](../research/one-engine-physics-2026-12-11.md#reproduce) running. | A shared dependency edit invalidates both consumers. A missing library, an unexecuted route or two zero forces that agree must fail the check. |
| **ONE-1e** · GP, RCV · after 0d | **a.** Consolidate surface selection. **b.** Reuse the track composition and normal helper. **c.** Convert the second caller and remove the duplicate loops. | Airplane wheels and the truck airfield on one point set, with identical outputs including edges and invalid cases. |
| **ONE-2d** · SF, AS · extends 2a | **a.** Resolve typed station, material and joint bindings. **b.** Validate axes, datum, units, versions and state ownership. **c.** Generate the reverse index from law to installations, tests and actual routes. | Two differently named installations with the same component get the same implementation. An unknown required law, duplicate torque or incompatible geometry fails preparation. |
| **ONE-7e** · NK, SF | **a.** Share the ordered squared speed between native gear and fuselage (delivered). **b.** Extract further force or moment operations only where each caller's bytes match its own old arithmetic, including signed zero. **c.** Port the matched lake geometry routines behind their existing adapters. | Real calls on both native routes. A private inline extraction needs only its 0d witnesses; changing dispatch or admitting a route also needs ONE-2a and ONE-7a. Ground headers can be tested in separate builds; the package change needs ONE-7c. |
| **ONE-7f** · SF, GP, RCV | **a.** Share contact rows and work checks. **b.** Prove the reduced mass solve against both implementations. **c.** Qualify the normal response and shared traction subproblems. | Fixed-wing and truck integration witnesses. Keep the stock path until the coupled law passes the [wheel gates](#wheels-and-contact). |
| **ONE-8e** · environment and vehicle owners · after 2d | **a.** Bind world queries for the admitted domains. **b.** Expose one source of wind observations. **c.** Test the new lake boundary, local rotor flow and explicit terrain profiles independently. | Move unchanged paths first. Approve each changed law, altitude range and weather capability separately. |
| **ONE-8f** · vehicle and powertrain owners · after 2d | **a.** Bind common air loads, rotating systems and work observations. **b.** Move proven laws into both production consumers once their 7e or 7f and 8e dependencies pass. **c.** Run changed-model trials separately. | One change reaches its declared adopters and leaves a control unaffected. Truck air drag, new rotor maps and variable blimp atmosphere are gated one by one. |
| **ONE-9d** · QA, DT, owners | **a.** Audit dispatch sites and receipts. **b.** Remove replaced copies, stale flags and per-model repairs. **c.** Repeat on the integrated build. | One reference owner and at most one qualified native implementation per arithmetic contract. Every remaining difference has a test and an owner. |

## Architecture and force ownership

The shared layer is a set of pure calculations selected once at preparation and called inside the existing VehicleModel callbacks. It adds no integration pass and does not advance a controller on every stage. A coupled law may request mobility and fresh loads inside its bounded solve.

### Prepare once

Use fixed-size float64 storage and deterministic offsets.

| Binding | Established at preparation |
| --- | --- |
| Physical station | Stable component and station IDs, frame, datum, position in metres, axis and sign, fixed or moving attachment, local coordinate indices, radius or effective areas, medium, and owner of position and velocity. Convert authored aft/right/up offsets once. Validate unit axes and finite dimensions. |
| Law and domain | Law ID, numerical revision, units, pressure or density source, state layout, calibration source and range, failure behavior, arithmetic order, native support and reference fallback. Data cannot name methods or load code. |
| Force destination | External force at a point, free couple, internal torque, generalized force or time-integrated impulse, and whether gravity, buoyancy, rotor exchange and carrier work are already in the owning equations. Reject duplicate ownership and mismatched rows. |
| Evidence | Source, generated inputs, field, layout, dependency closure, backend, checkpoint and law revision; affected installations, representative tests and one neighboring law that must not change. |

Keep one reviewed reference function per law and one native function when qualified. Reuse [math3d.gd](../../app/physics/math3d.gd), [generalized coordinates](../../app/physics/generalized_coordinates.gd) and [ordered native scalars](../../research/native-kernel/src/nk_math.hpp). Expected test numbers stay independent of any binding generator. Inner loops avoid text keys, heap allocation and engine calls.

**Source identity comes first.** Before moving code across source trees, extend [both manifests](../research/one-engine-physics-2026-12-11.md#source-identity-hazard) as described in [native delivery](one-engine-propulsion.md#native-delivery-by-family). Keep source and remapped export identities distinct. Change one shared header, one reference helper and one unrelated fixture separately, and check each receipt against its scope.

**Keep two impact maps.** The law map predicts which stations and outputs can change. The evidence map predicts which replay, companion, airfield, source and package identities must be regenerated; [a truck session edit changes both broad keys](../research/one-engine-boundaries-2026-12-11.md#which-edits-change-evidence). A small import graph is no exemption from replay checks.

### One calculation at each physical point

Use world north/east/down, body forward/right/down, SI and the existing body-to-world quaternion. R maps body to world. For a point P relative to datum O with arm r, the velocity terms on the right are in body axes.

```math
x_P=x_O+Rr,\quad
v_P=v_O+\omega\times r+\dot r,\quad
u_P=v_P-R^TW(x_P,t)-w_{\mathrm{local}}.
```

`W` is the ambient medium velocity and `w_local` a separately owned local wake. Contact uses velocity relative to its support, and friction uses the material-point velocity including spin, not the motion of the closest point. A moving joint can add both a generalized rate and a prescribed bias.

Distinguish at the type boundary datum-relative flow, the local ambient correction `Rᵀ(W_O−W_P)` and complete point flow, which already includes rotation and any declared wake. The [aircraft station code](../../app/physics/wind_aircraft_flow.gd) and [native propulsion paths](../../research/native-kernel/src/nk_prop.hpp) differ here. Keep raw stage quaternion arithmetic where required; some geometry adapters normalize a copy.

For point force F and free couple C, accumulate `M_O = r × F + C`. At the live center of mass G use `M_G = M_O − r_OG × F` exactly once. For a moving mount verify `F·v_P = F·v_O + (r × F)·ω + F·ṙ`. Book free-couple power at its own angular rate. Keep separate [turbine intake and nozzle](../../app/physics/turbine.gd) stations.

| Existing path | Integration constraint |
| --- | --- |
| [Rigid body](../../app/physics/rigid_body.gd), [finite fuel](../../app/physics/fixed_datum_body.gd) | The rigid derivative adds gravity. The fuel owner derives mass, CG and inertia together and keeps co-moving efflux. Avoid a second gravity load, datum transfer or spin-up from an added inertia derivative. |
| [Truck session](../../app/sim/ground_vehicle/session.gd), [dynamics](../../app/physics/ground_vehicle/vehicle_dynamics.gd) | The 31-value base state has 14 generalized rates. A chassis wrench enters the first six force entries; a moving hub also needs travel and spin work. The session's six zero load slots are placeholders, so use force telemetry. The nitro tick policy integrates its own composite. |
| [Airship](../../app/physics/airship/airship_dynamics.gd) | Keep the fixed datum, weight, buoyancy center and full added-fluid inertia. Momentum transport already produces the ideal Munk moment; an aircraft body correction would duplicate it. |
| [Crash effective mass](../../app/physics/effective_mass.gd), [scenery](../../app/sim/scenery_collision.gd) | Use one coherent mass snapshot at the event state. For an unconstrained rigid contact cross-check against `1/(J M⁻¹ Jᵀ)`; for articulated bodies use the active system's constrained response. Witness geometry, impact classification and impulse are separate decisions. |

## Wheels and contact

### Share the surface first

The first-inclusive rectangle scan has five copies: [ground contact](../../app/physics/ground_contact.gd), [rotating wheels](../../app/physics/ground_wheels.gd), [support queries](../../app/physics/ground_support.gd), the [native wheel lookup](../../research/native-kernel/src/nk_wheels.hpp) (also used by legacy gear and helicopter skids) and the [ground native library](../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp).

1. Move the three script scans into [terrain](../../app/physics/ground_terrain.gd) and return the existing stride-six offset. Each adapter keeps its empty-table handling, row conversion and validity checks. The [truck course](../../app/physics/ground_vehicle/airfield_course.gd) already calls the contact version.
2. Replace the course's repeated sum of height and two slopes with [track composition](../../app/physics/ground_vehicle/airfield_track.gd) where evaluation order matches. Reuse the terrain normal `(−h_N,−h_E,−1)/norm` for upward height h. Keep coverage, validity, road ID, signed shoreline distance and the arithmetic of the empty route. Test overlaps, shared corners, adjacent floating-point values on each side, fallback, partial dirt coverage, slopes and bank edges.
3. Put the compatible parts of the [aircraft](../../research/native-kernel/src/nk_terrain.hpp) and [truck](../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp) polygon distance, bed interpolation and bank composition behind one prepared geometry operation. Keep the truck's shoreline output and bounding-box exits. Compare exactly at vertices, zero-length edges, stencil margins and deep water.
4. Separate surface geometry from tire and material interaction. Rolling factors can currently also choose relief amplitude. Migrate through `sample_profiled` and an authored profile as a versioned change: varying tire rolling resistance at a fixed profile must leave height and normal unchanged. Keep the airplane's radius-dependent excess resistance, the truck's pavement scaling and wet blend, and the tire/material pair in advanced GP. A material ID alone cannot determine grip.

**Existing C++ route.** The truck session calls `SimEnvironment.course_road(course_copy, true)`, which prepares a detached sampler. On that route the prepared [native context](../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp) returns geometry and the material row together; the script lookup serves only the reference and fallback path. The public `AirfieldCourse.sample` still reads the caller's current course on each query, and both contracts must survive ONE-1f. Reuse the [C++ geometry](../../research/rc-monster-truck/native/src/airfield_geometry.hpp) and its [parity harness](../../research/rc-monster-truck/native/geometry_parity.gd) before adding a traversal.

For native lookup in ONE-7e, share one row function between that context and the aircraft wheel lookup, and count actual lookups in each build. Compare overlap edges, signed zero, dry ground, track and lake on reference and prepared routes. Mutate the caller's packed data after preparation: the live query sees the edit and the prepared one does not. Exercise missing methods, malformed native output, checkpoint reconstruction and row offsets before retiring either implementation.

### Share the contact row and power

[Stock fixed-wing](../../app/sim/flight_session.gd) uses point loads or rotating wheels whose state is rim speed in m/s. The [advanced GP route](../../app/physics/aircraft_ground_dynamics.gd) solves a zero-width ring, samples material at the footpoint and rejects moving hubs. The truck uses a sphere-like support offset along the normal at the hub, with unsprung motion and relative spin in rad/s. Each geometry adapter returns the actual arm; adding a wheel radius twice corrupts torque and work.

Start from [GP point tangents](../../app/physics/aircraft_ground_impulse.gd) and [truck contact rows](../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp). For unit tangent d, contact arm r, hub-to-patch vector ρ, axle a and hub derivative r′, build the row in one frame and omit inactive columns. Other moving-carrier terms go in their columns or in the prescribed bias b.

```math
J_d=[d^T,\;(r\times d)^T,\;d\cdot r',\;a\cdot(\rho\times d)],\quad
s_d=J_d v+b,\quad Q=J_d^T F_d.
```

Verify `Q·v + F_d b = F_d s_d`, with relative support motion in b. Account separately for work from a moving support or prescribed steering. Convert radius times relative angular speed only at the rim-state boundary. Keep each backend's scalar triple-product order until a new revision is admitted. For a level, forward-facing wheel, stock and truck use right-positive lateral speed and GP uses left-positive: a basis flip reverses both scalar force and velocity, including diagnostics, and leaves power and reconstructed vectors unchanged.

| Fixture | Expected result |
| --- | --- |
| Matched 0.05 m radius, 3 m/s forward, leftward axle | 60 rad/s rolls without longitudinal slip. At 20 rad/s, −4 N gives +0.2 N·m and −8 W. Repeat in reverse, with steering rate and moving support. |
| Cambered wheel, hub 0.05 m high, radius 0.05 m, axle (0,−0.8,0.6) | Ring gap +0.01 m and spherical gap zero. Keep the two shape laws and test material choice across a seam. |
| Linear response k = 1000 N/m, damping 10 N·s/m, compression 0.01 m, no stop or ramp | Closing at 0.2 m/s gives 12 N, 0.05 J stored and 0.4 W loss. Rebounding at −2 m/s clips to zero load with 20 W loss. Separation has zero load. |
| Free wheel plus pitch torque, then an isolated airborne brake | Match the [carrier fixture](../research/one-engine-physics-2026-12-11.md#the-wheel-and-body-must-exchange-momentum). A −0.4 N·m internal brake at 15 rad/s gives −6 W and no change in total angular momentum. |

### Share the solve where the equations match

1. **Coupling.** [Rotor](../../app/physics/rotor_coupling.gd), [truck](../../app/physics/ground_vehicle/vehicle_dynamics.gd) and [GP impulse](../../app/physics/aircraft_ground_impulse.gd) reference paths already share `factor_body_local`. Production aircraft do not use [wheel coupling](../../app/physics/wheel_coupling.gd) yet; only its tests do. For body block B, coupling C and positive diagonal local block D, factor `B − C D⁻¹ Cᵀ` once per unchanged stage and active set, then back-substitute local rates. Keep specialized small solves where faster or needed for exactness, and never pad production to 14. Reject ill-conditioning, singular inertia and off-diagonal local coupling on this path.
2. **Normal response.** Reuse the elastic potential and clipped damping work of [normal compliance](../../app/physics/normal_compliance.gd) where the law matches. Geometric gap rate and unit-normal speed differ on slopes; pair each force with the derivative of its own gap. Keep separate truck tire and suspension travel, bump stops, gear damping onset and scrape geometry. Two springs on one displacement must be an explicit model.
3. **Tangential response.** Share row assembly, mobility `W = J M⁻¹ Jᵀ`, tire and material selection, limits and residual diagnostics. The truck solves stage forces with a relaxation time, a mobility-weighted friction disk and a passivity half-plane; [GP traction](../../app/physics/ground_traction.gd) solves impulses over accepted pieces. Keep both outer algorithms until an experiment shows equivalence or qualifies a new one. Radial clipping is not an anisotropic projection.
4. **Dimensional gate.** For μ = 0.5, 10 N load and 2 ms, a 5 N cap is 0.01 N·s. [Apply elapsed time once](../../app/physics/aircraft_ground_traction.gd): two 1 ms intervals give the same total capacity. Check passive memoryless force by total relative power. For a frozen, unbiased impulse solve check `pᵀv_contact + ½pᵀWp` against the actual kinetic-energy change, adding prescribed work, stored energy and external sources. A rejected trial contributes zero accepted work.
5. **Shared tire-law trial.** Build a versioned tire/material response on the common row and normal load. Start with a non-driven fixed-axis wheel, then add rolling resistance, combined slip, brake, powered axle, steering and suspension one at a time. Compare both algorithms with a refined reference in the same reduced system: stopping distance, touchdown spin-up, drift at rest, work, step-size sensitivity and convergence failures. If both meet the physical and timing gates, prefer the cheaper one for that domain and carry its law ID to both installations.

**Combined-slip gate.** In the [four-wheel native comparison](../research/one-engine-boundaries-2026-12-11.md#four-loaded-wheels) both tire laws gave zero tangential power in pure rolling. At 2 m/s longitudinal slip and 0.2 m/s lateral speed the four patches dissipated 6.93 W and 9.59 W, so one universal response would change at least one baseline. Share kinematics, force projection, passive-work diagnostics and tests first. For a common-response trial, sweep slip in both directions, vary normal load and stiffness, add lateral motion before saturation, then steering and braking. Compare individual forces and yaw as well as total work, because a zero net wrench can hide opposing errors.

**Other contact users.** [Helicopter skids](../../app/physics/rotorcraft/skid_contact.gd) can share point kinematics and support normals; their eight bristle coordinates store energy, so test `F·v + dU/dt ≤ 0` in the passive isolated case. [Quad feet and hull](../../app/physics/multirotor/controlled_plant.gd) keep creep regulation. Blimp gear has directional point friction without spin. Hull and propeller contact witnesses stay separate. The [nitro truck](../../app/physics/ground_vehicle/nitro_dynamics.gd) already reuses the vehicle dynamics with drivetrain torque inputs; extend that pattern to new installations.

### Actuator laws and steering

**ONE-2d and ONE-7f.** Bind input source, sampling phase, target mapping, axis sign, travel, rate, optional acceleration, state and domain at preparation. Controller updates and integrated derivatives keep their existing times.

| Route | Reuse now | Preserve or qualify separately |
| --- | --- | --- |
| Airplane [commands](../../app/input/commands.gd) | The scalar rate limiter in [ControlActuators](../../app/physics/control_actuators.gd) | Zero-rate hold, signed throws, trim, failures and sampled order |
| [Helicopter electronics](../../app/physics/rotorcraft/electronics.gd) | Axis, bound, saturation and refusal reporting; compare the [native mixer](../../research/native-kernel/src/nk_helicopter_controls.hpp) | Mixed targets are clamped before linkage. A dynamic swash servo would add state and lag. |
| [Quad](../../app/physics/multirotor/controlled_plant.gd), [blimp](../../app/physics/airship/airship_dynamics.gd) | Channel descriptions, timestamps, saturation diagnostics and sign tests | Sampled feedback and held quad control are distinct from continuous, rate-limited first-order vector and fin lag. |
| [GP steering](../../app/physics/aircraft_ground_stage.gd), [truck](../../app/physics/ground_vehicle/vehicle_dynamics.gd) | Angle, rate and acceleration through the existing hub kinematics | Signed linkage, target source, domain guard, substep budget and arithmetic order |

The truck uses `θ″ = ω²(target − θ) − 2ζωθ′`. The prescribed-angle law matches it only at `ζ = 1` and `ω = 1/τ` with equal targets. The [ground vehicles](../../app/data/vehicles/ground/mt8_bisonte.json) declare ω = 18 rad/s with ζ = 0.9 for MT8 and Monster Car 2 and 0.95 for the [Sendero 318](../../app/data/vehicles/ground/sendero_318.json). The [Névé 360](../../app/data/vehicles/ground/neve_360.json) uses 24 rad/s and ζ = 1.0 for its track mixer. At zero angle error and +1 rad/s, the [native test](../../research/one-engine/contact_probe.cpp) yields −32.4 rad/s² at ζ = 0.9 and −36 at ζ = 1. Test both signs, a reversal at full travel and an unaffordable substep request.

## Wind, air and water

Use one immutable field revision and clock per installation, extending [the environment](../../app/sim/environment.gd) and the [weather plan](rc-airfield-wind.md). A query declares position, stage time, medium and purpose, and returns only the requested channels with validity, units and source. An out-of-domain refusal is not calm weather.

| Purpose | Required answer | Regression |
| --- | --- | --- |
| Solid support | Terrain or bed height, slopes, unit normal, track coverage, material and surface motion | Moving the bed in deep water changes solid support. |
| Water contact | Coverage, instantaneous surface and matching kinematics where phase is modeled; declared mean water for the existing truck wet law | Changing wave phase affects an admitted moving-surface impact and leaves mean level and bed unchanged. Exercise entry, exit and shore fade. |
| Aerodynamic boundary | A named dry, mean-water or spatially averaged surface at the proper station, with an explicit distance definition | Two lakes with different depth, identical surface and air: bed depth must not move a surface-based rotor clearance. Legacy dry-only and bed-based inputs stay reproducible. |
| Atmospheric state | Wind vector, density and other air properties from one location and epoch; altitude above datum is distinct from clearance | Moving only the bed leaves density unchanged. Raising the datum and all coordinates preserves relative geometry. |
| Cues and instruments | An accepted read-only query at the mast, camera, vehicle or cloud altitude | Display settings, polling order and render frequency leave accepted physics and random state unchanged. |

**First field problem.** At the [club lake](../research/one-engine-physics-2026-12-11.md#lake-boundary), a test point 0.1342 m above water is outside the flat wind domain. Reproduce the admitted routes before changing them. Compare dry, shore, water-center and bank transects with the same horizontal field; log purpose, chosen surface, domain status and first affected force. Test a mean-water baseline against a footprint-averaged boundary for disk and wing. Require continuity, no unintended force jump and a supported near-surface flow model. Subtracting the bed from the flat-site profile would create a different, unqualified field. No render mesh may drive physics.

**Preserve the weather process.** Sample deterministic fields at the candidate time and point. Reuse checkpointed stochastic endpoints and the current interpolation; never advance random state per station or on a retry. The two middle RK stages can share time and differ in state, so cache only for identical stage, position, purpose, field revision, epoch, branch and turbulence window. After a retry, shortened piece or restore, evaluate again from the current endpoints.

| Family now | First migration and changed-model gate |
| --- | --- |
| [Fixed wing](../../app/sim/flight_session.gd): stage weather, spatial stations and checkpointed turbulence endpoints | Reference for station validation. Require uniform-flow reduction within the same kinematics law, shear moments, altitude sweep, gust edges and exact continuation. Keep legacy datum-flow routes; a rotating off-datum station can differ from datum flow even in uniform wind. |
| [Helicopter](../../app/sim/helicopter_flight_session.gd): uniform gusts; refuses spatial wind, turbulence and vertical columns | Move the existing domain first. Then qualify separate main and tail samples, disk variation, wake interaction and density updates. |
| [Quad](../../app/sim/multirotor/session.gd): steady wind through 8 m/s. The [plant](../../app/physics/multirotor/controlled_plant.gd) uses density for body drag and dimensional rotor constants. | With body rates zero and `W_N = 2 + 0.5 E`, hubs at E = −0.2 and +0.2 m receive 1.9 and 2.1 m/s; mirroring the gradient flips the difference. Require a validated load model before demanding a specific torque. |
| [Airship](../../app/sim/airship/session.gd): steady wind and a release atmosphere | Preserve release ballast. Changing density in flight needs validated displacement, buoyancy, added-mass and momentum updates; repeating weigh-off in flight would erase the effect. |
| [Ground](../../app/physics/ground_vehicle/airfield_course.gd): shares bed and field; its environmental load models water, and the solver has still-air drag at the CG from an estimated area | Bind common terrain now. Wind on the car needs a measured area and pressure center. Test zero-area reduction, headwind, tailwind and lateral response, and separate rolling loss with multi-speed, bidirectional coastdowns. |

[Follow wind](sky-clouds-weather.md#cloud-transport-and-restore) uses the spatial reference profile for visual cloud drift. Verify the deck and its shade separately from flight physics, with Still and manual aloft controls.

## Aerodynamics and rotating components

### Group laws by the velocity they use

**ONE-7e / HELI-06d.** The airplane tail plane, helicopter tail rotor and standalone quad rotor use [velocity_at_point](../../app/physics/math3d.gd) for `v + (ω × r)`. The [native helper](../../research/native-kernel/src/nk_math.hpp) serves the airplane and helicopter. The quad's controlled plant keeps its scalar loop and evaluation order. Wake, rotor projection and local force laws stay with each vehicle. [Tail flow checks](../research/helicopter/HELI-06d/README.md).

**ONE-7e-a (delivered).** [Gear](../../research/native-kernel/src/nk_retractable.hpp) and [helicopter airframe](../../research/native-kernel/src/nk_helicopter_aero.hpp) call [squared_speed](../../research/native-kernel/src/nk_math.hpp), which evaluates `(ux*ux + uy*uy) + uz*uz` after each caller assembles local velocity. Each caller keeps its velocity assembly, finite checks, square root and multiplication order. The [cross-family regression](../../research/one-engine/physics_probe.cpp) compares every component with its original float64 bytes.

That order matters. With density 1.225 kg/m³, X area 0.1 m², local velocity (3, 4, 0) m/s, full gear extension, zero rates and zero wake, gear gives `-0x1.d666666666667p-1` N and fuselage gives `-0x1.d666666666668p-1` N. The stock X-Cell fuselage arm is zero, so use an off-axis fixture for moments and isolate fuselage loads from fin loads. The [250-case experiment](../research/one-engine-physics-2026-12-11.md#drag-and-relative-flow) compares forces within tolerance only.

| Calculation | First users | Preserve |
| --- | --- | --- |
| Full-speed drag `F_i = −½ρ A_i u_i ‖u‖`, effective areas including the drag coefficient | Gear, helicopter fuselage, then blimp gondola | Gear extension and stowed early exit, anisotropy, wake subtraction, individual arms and multiplication order |
| Component drag `F_i = −½ρ A_i u_i abs(u_i)` | [Quad body](../../app/physics/multirotor/airframe.gd) | The diagonal-flow difference. Changing model here needs validated data. |
| Projected crossflow | [Airplane body side term](../../research/native-kernel/src/nk_aero.hpp) and airship strips | Share only the projected-speed operation. Keep longitudinal coefficients, strip positions, quadrature order and added-mass terms. |
| Lift and profile drag | Wing, fins and tails | Airplane sections use chord/normal flow, airship fins full-speed profile drag, and helicopter fins calibrated caps. Test zero speed, spanwise and reverse flow, stall and cap boundaries. |

The [existing polar](../../app/physics/wing_polar.gd) is a finite-wing reference in geometric incidence; its lift curve on rotor elements could count induced effects twice. Blade work needs section geometry, Reynolds range, coefficient source and a documented inflow closure. A coefficient fitted against full speed cannot move to projected speed.

### Rotate, drive and exchange power

Each installation supplies a signed axis, position, inertia partition, relative speed coordinate and torque convention. A rotating assembly returns thrust, resisting torque, force locations, wake contribution and valid domain. An ideal shared shaft with fixed positive ratios uses the sum of squared-ratio inertias and signed, ratio-weighted momentum vectors. A slipping clutch or freewheel needs its own state. Reuse [helicopter gearing](../../app/physics/rotorcraft/geared_coupling.gd) and [rotor coupling](../../app/physics/rotor_coupling.gd) where their limiting equations agree.

The [three-way C++ experiment](../research/one-engine-physics-2026-12-11.md#one-rotating-coordinate-across-three-implementations) agreed in 144 free cases and diverged deliberately at standstill. Extract the free response first and keep stops, breakaway, clutch slip and commanded reverse as explicit constraints: negative free demand at zero speed does not decide whether the shaft may reverse.

- Keep thrust-arm moment, external aerodynamic torque and internal drive or brake exchange distinct, and account for every reaction once. Zero external torque conserves total angular momentum; an isolated brake removes the correct mechanical energy. Compare a free rotor, a rigid gear pair and an opposed pair before combining a shaft with landing wheels.
- Share projection and transport around each law, not the law. Keep the [table propeller](../../research/native-kernel/src/nk_prop.hpp) cutoff below 1 RPM, [glow blade](../../research/native-kernel/src/nk_glow_propeller.hpp) stopped drag and windmilling, [helicopter](../../research/native-kernel/src/nk_helicopter_main_rotor.hpp) inflow and flapping memory, quad reverse and damaged-rotor behavior, and signed airship thrust limits.
- Similarity check for a candidate quad law: at fixed RPM a density ratio of 0.8 gives a thrust and torque ratio of 0.8, and constant-thrust RPM scales by `1/√0.8 ≈ 1.118` before electrical limits. Reconcile bench data, battery voltage, inflow and temperature before changing dimensional constants.
- For an ideal hovering disk in still air use `v_i = √(T/(2ρA))` and `P_i = T v_i` as a scale check. Treat descent, reverse operation, interacting disks, ground effect and empirical wake losses separately. Prepare explicit wake source and receiver pairs, reject an unowned feedback loop, and keep the qualified lag or bounded solve of each real one.

## Cost, observability and retirement

- **Storage.** Keep the approved accumulation order. Reuse a factorization only while its inputs are identical, and a batched world sample only when it preserves each query's arithmetic and refusal. Keep the uniform-field, no-contact, dry and stowed fast paths.
- **Observation.** Keep the [sample phase and session outcome](one-engine-observations.md#observations-need-their-own-clocks) with every accepted channel. Overflow in optional diagnostics stays visible and cannot perturb the solver.
- **Measurement.** For each adopted law record station count, reference and native evaluations, world queries, factor builds and reuses, iterations, rejected pieces, first mismatch and allocations after warmup. Measure whole ticks and frames separately: 4.167 ms at 240 Hz covers everything due, not one module. Compare paired warmed runs under the [performance gate](one-engine-qualification.md#campaign-and-platform-checks) in a quiet airborne pass, landing rollout, all-wheel braking on a seam, truck jump, helicopter hover and quad race. The source probes establish no speedup.
- **Retirement (ONE-9d).** The [fixed-wing retirement list](fixed-wing-physics-unification.md#fixed-wing-retirement-list-for-one-9d) separates duplicated calculations from active compatibility routes. A change is complete when a developer can edit one law per backend, derive the affected roster, run one [shared suite](one-engine-qualification.md#physics-change-propagation) and explain every changed and unchanged consumer.
