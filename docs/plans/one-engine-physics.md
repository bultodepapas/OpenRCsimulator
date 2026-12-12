# ONE · Shared physics for aircraft and ground vehicles

**Proposed engineering plan · 11 December 2026** · [Master sequence](one-engine.md#steps) · [Experiments](../research/one-engine-physics-2026-12-11.md) · [Powertrain](one-engine-propulsion.md) · [Qualification](one-engine-qualification.md)

**Build one owner for each physical calculation that has the same meaning across installations.** A tire improvement should reach both an airplane and a truck through the same evaluator and the same regression suite. A change to local airflow should reach a wing station, a helicopter hub, a drone propeller and a blimp fin through the same sampling contract. Every participating component declares its geometry, material, coefficients and state. Family code assembles those components and supplies any equations specific to the installation.

**First native physics work.** Establish the source identities of both builds. Reuse the prepared airfield geometry, then extract a surface query with matching behavior on airplane and truck. Investigate wheel/body coupling in parallel. A one-wheel fixture showed a 1.5 W difference and the truck factorization balanced that reduced system. The four-wheel combined-slip fixture also separates the two tire responses. Share contact geometry and work checks first. Changing either production response requires a versioned law and the handling tests below. [Wheel experiment](../research/one-engine-physics-2026-12-11.md#the-wheel-and-body-must-exchange-momentum) · [Four-wheel comparison](../research/one-engine-boundaries-2026-12-11.md#four-loaded-wheels)

## Delivery order

These are proposed extensions to the existing ONE steps. The [adopted runtime decision](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters) preserves existing physics during migration. A new equation or a changed physical domain requires a separate decision and validation by its physics owner. They can proceed alongside player-facing work. Review each substep separately. ONE-1e depends on ONE-0d, ONE-2d extends the validated descriptor in ONE-2a and ONE-7e/f also require the relevant ONE-7a bindings before production use. GP, RCV, HELI, DR, BL, SF and NK retain their [existing responsibilities](../TRACKS.md). The source links below are the starting points for the implementation PRs.

| Packet | Work in order | Required evidence and decision |
| --- | --- | --- |
| **ONE-0d · SF, GP, RCV, NK** | **a.** Capture force, moment, location, work and refusal witnesses from actual installations. **b.** Extend source fingerprints before extracting helpers. **c.** Run the two deliberate failures in the [native probe](../research/one-engine-physics-2026-12-11.md#reproduce). | The shared dependency edit invalidates both consumers. A missing library, unexecuted route or false green from two zero forces fails the check. Start now. |
| **ONE-1e · GP, RCV** | **a.** Consolidate surface selection. **b.** Reuse the track composition and normal helper. **c.** Convert the second caller and remove the duplicate loops. | Exercise airplane wheels and truck airfield course on one point set. Require identical original outputs including edges and invalid cases. This is the first physics port after its 0d witnesses. [Loader isolation](one-engine.md#one-1f--isolate-loaders-and-world-setup) can proceed alongside it. |
| **ONE-2d · SF, AS** | **a.** Resolve typed station, material and joint bindings alongside the descriptor. **b.** Validate axes, datum, units, versions and state ownership. **c.** Generate the reverse index from law to installations, tests and actual routes. | Two differently named installations with the same component get the same implementation. An unrecognized required law, duplicate torque or incompatible geometry fails preparation. |
| **ONE-7e · NK, SF** | **a.** Lift compatible point and wrench operations. **b.** Bind airplane gear and helicopter fuselage drag. **c.** Port the matched lake geometry routines behind their existing adapters. | After 0d, 2d and 7a, compare each binding against its own old arithmetic, including operation order and signed zero. The 250-case drag probe found roundoff differences between families. Extract the matching operations first if one formula changes either baseline. Require actual calls on both native routes. Ground header reuse can be tested with separate builds. Ground package cutover still requires ONE-7c. |
| **ONE-7f · SF, GP, RCV** | **a.** Share contact rows and work checks. **b.** Prove the reduced mass solve against both existing implementations. **c.** Qualify the normal response and shared traction subproblems. | Require fixed-wing and truck integration witnesses. Keep the stock path until the coupled law passes the [wheel gates](#wheels-and-contact). Run the 0d lab work immediately. |
| **ONE-8e · Environment and vehicle owners** | **a.** Bind world queries for the admitted domains. **b.** Expose one source of wind observations. **c.** Test the new lake boundary, local rotor flow and explicit terrain profiles independently. | After 2d, move unchanged paths first. Independently approve each changed physical law, altitude range and weather capability. Physical activation requires a replay identity. |
| **ONE-8f · Vehicle and powertrain owners** | **a.** After 2d, bind common air loads, rotating systems and work observations. **b.** Move proven shared laws into both production consumers once their 7e or 7f and 8e dependencies pass. **c.** Run changed-model trials separately. | Show one change propagated to the declared adopters and an unaffected control. Keep proposed truck air drag, new rotor maps and variable blimp atmosphere individually gated. |
| **ONE-9d · QA, DT, owners** | **a.** Audit all dispatch sites and receipts. **b.** Remove replaced copies, stale flags and per-model repairs. **c.** Repeat on the integrated build. | Each extracted calculation has one reference owner and at most one qualified native implementation per arithmetic contract. Every remaining difference has a test and owner. Experimental models can remain unshipped. |

The [family migration order](one-engine.md#dependency-and-adoption-order) applies to the session shell. For physics, pair the two most revealing consumers first. Start airplane and truck contact together, and airplane and helicopter drag together. Bring the quad and airship into the regression set immediately. Ship each proven pair independently. Never make a whole-family rewrite a prerequisite for correcting a shared law.

## Architecture and force ownership

Keep one [Simulation](../../app/sim/simulation.gd), one installed [VehicleModel](../../app/sim/vehicle_model.gd) and the existing 240 Hz commit boundary. The proposed layer is a set of pure calculations selected once at preparation. Keep it inside those callbacks. The following diagram describes dependencies within the candidate calculation. The existing integrator may evaluate it repeatedly.

```mermaid
flowchart TD
    Bind["Prepared geometry and laws"] --> Station["Station pose and motion"]
    State["Candidate state and time"] --> Station
    State --> Mass["Mass and joint properties"]
    Station --> Query["World query by purpose"]
    Station --> Relative["Relative velocity"]
    Query --> Relative
    Relative --> Laws["Air, propulsion and contact laws"]
    Mass --> Solve["Coupled force or impulse solve"]
    Laws --> Solve
    Solve --> Check["Residuals and domain checks"]
    Check --> Owner["Existing integration and commit owner"]
    Owner --> Facts["Accepted forces, work and events"]
```

A coupled law can request mobility and fresh loads inside its bounded solve. The graph shows mathematical dependencies. It does not authorize another integration pass or advancing a controller on every stage.

### Prepare once

Extend the current prepared installation. Use fixed-size float64 storage and deterministic offsets. Descriptive names in this table are proposals.

| Binding | What must be established at preparation |
| --- | --- |
| Physical station | Stable component and station IDs, frame, datum, position in metres, axis and sign, fixed or moving attachment, local coordinate indices, radius or effective areas, medium, owner of position and velocity. Convert authored aft/right/up offsets once where required. Validate unit axes and finite dimensions. |
| Law and domain | Law ID, numerical revision, input and output units, pressure or density source, state layout, calibration source and range, failure behavior, arithmetic order, declared native support and reference fallback. Unknown data cannot name methods or load code. |
| Force destination | External force at point, free couple, internal torque, generalized force or time-integrated impulse. Include whether gravity, buoyancy, rotor exchange and carrier work are already in the owning equations. Reject duplicate ownership and mismatched rows. |
| Evidence | Bind source, generated inputs, field, layout, dependency closure, backend, checkpoint and law revision. Record affected installations, representative tests and one neighboring law that must remain unaffected. Separate stable component IDs from array order. |

Keep one reviewed reference function per law and one native function when qualified. Reuse [existing math](../../app/physics/math3d.gd), [generalized coordinates](../../app/physics/generalized_coordinates.gd) and [native ordered scalar operations](../../research/native-kernel/src/nk_math.hpp). Generate binding tables, offsets and test cases from the installation metadata. Keep the expected numerical answers independent of that generator. Header-only math can be inlined. Avoid service lookup, virtual dispatch per wheel, text keys, heap allocation and engine calls in the inner loops.

**Before moving code**, extend [both source manifests](../research/one-engine-physics-2026-12-11.md#source-identity-hazard). Include normalized repository-relative paths and file bytes in stable order, native includes, reference dependencies, compiler policy and generated bindings. Check compiled dependencies against the manifest. Keep source and remapped export identities distinct. Change one shared header, one reference helper and one unrelated fixture separately. Check each receipt against its declared scope. An unrelated fixture should retain its physical output, even when a broad source key must change. Preserve old reader semantics under their original schema.

**Maintain two views of impact.** The law-to-installation map predicts which stations and physical outputs can change. The evidence map predicts which replay, companion, airfield, source and packaged identities must be regenerated or rechecked. [An edit to the truck session changes both broad keys](../research/one-engine-boundaries-2026-12-11.md#which-edits-change-evidence). Keep the scopes explicit. Audit actual dependencies of the engine build, the airfield artifact producer and the verifier separately. Re-run source mutations on the combined commit. A small static import graph gives no exemption from replay checks.

### One calculation at each physical point

Use world north/east/down (NED), body forward/right/down (FRD), SI and the existing body-to-world quaternion convention. Let R map body to world. For a point P moving relative to datum O with arm r, all terms on the right of the velocity equation are in body axes.

```math
x_P=x_O+Rr,\quad
v_P=v_O+\omega\times r+\dot r,\quad
u_P=v_P-R^TW(x_P,t)-w_{\mathrm{local}}.
```

Here `W` is the ambient medium velocity and `w_local` is a separately owned local wake. Contact uses velocity relative to its support. Include spin in the material-point velocity for a rolling tire. A closest point moving along a shape is a geometric query and can have a different derivative. Use the material-point velocity for friction. A moving joint can contribute both a generalized rate and a prescribed bias.

Distinguish datum-relative flow, local ambient correction `Rᵀ(W_O−W_P)` and complete point flow at the type boundary. A complete result already includes rotation and any declared wake. Reject duplicate terms. The [aircraft station code](../../app/physics/wind_aircraft_flow.gd) and [native propulsion paths](../../research/native-kernel/src/nk_prop.hpp) already expose these differences. Keep raw stage quaternion arithmetic where required. Some geometry adapters explicitly normalize a copy while preserving the ODE state.

For point force F and free couple C, accumulate `M_O = r × F + C`. At the live center of mass G use `M_G = M_O − r_OG × F` exactly once. For a moving mount, verify `F·v_P = F·v_O + (r × F)·ω + F·ṙ`. Book any free-couple power at its own angular rate. Two equal and opposite forces can have nonzero total moment. Preserve separate [turbine intake and nozzle](../../app/physics/turbine.gd) stations.

| Existing path | Integration constraint |
| --- | --- |
| [Rigid body](../../app/physics/rigid_body.gd) and [finite fuel](../../app/physics/fixed_datum_body.gd) | The rigid derivative adds gravity. The finite-fuel owner derives mass, CG and inertia together and keeps co-moving efflux. Avoid a second gravity load, datum transfer or artificial spin-up from an added inertia derivative. |
| [Truck session](../../app/sim/ground_vehicle/session.gd) and [dynamics](../../app/physics/ground_vehicle/vehicle_dynamics.gd) | The 31-value base state has 14 generalized rates. A chassis wrench enters the first six force entries. A moving hub also needs travel and spin work. The session's six zero load slots are placeholders. Use force telemetry. The nitro tick policy integrates its own composite. |
| [Airship](../../app/physics/airship/airship_dynamics.gd) | Retain the fixed datum, weight, buoyancy center and full added-fluid inertia. Momentum transport already produces the ideal Munk moment. Adding an aircraft body correction again would duplicate it. |
| [Crash effective mass](../../app/physics/effective_mass.gd) and [scenery](../../app/sim/scenery_collision.gd) | Reuse one coherent mass snapshot at the event state. For an unconstrained rigid contact cross-check effective mass against `1/(J M⁻¹ Jᵀ)`. For articulated bodies use the active system's constrained response. Keep witness geometry, impact classification and physical impulse as separate decisions. |

## Wheels and contact

### Share the surface first

1. Move the first-inclusive rectangle scan from [ground contact](../../app/physics/ground_contact.gd), [rotating wheels](../../app/physics/ground_wheels.gd) and [support queries](../../app/physics/ground_support.gd) into [terrain](../../app/physics/ground_terrain.gd). Return the existing stride-six offset. Keep each adapter's empty-table handling, row conversion and validity checks. The [truck course](../../app/physics/ground_vehicle/airfield_course.gd) already calls the first helper. The [native wheel lookup](../../research/native-kernel/src/nk_wheels.hpp) also serves legacy gear and helicopter skids.
2. Replace the course's repeated addition of height and two slopes with [track composition](../../app/physics/ground_vehicle/airfield_track.gd) where evaluation order matches. Reuse the terrain normal `(−h_N,−h_E,−1)/norm` for upward height h. Retain coverage, validity, road ID, signed shoreline distance and the previous arithmetic on the empty route. Test overlaps, shared corners, the adjacent floating-point values on each side, fallback, partial dirt coverage, slopes and bank edges.
3. Move the compatible parts of [aircraft](../../research/native-kernel/src/nk_terrain.hpp) and [truck](../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp) polygon distance, smooth bed interpolation and bank composition behind one prepared geometry operation. Preserve the extra truck shoreline output and bounding-box exits. Compare exactly at vertices, zero-length edges, stencil margins and deep water. Keep prepared arrays out of engine dictionaries during evaluation.
4. Separate surface geometry from tire and material interaction. Today rolling factors can also choose relief amplitude. Migrate through `sample_profiled` and an explicit authored profile as a versioned change. Vary tire rolling resistance at fixed profile and require unchanged terrain height and normal. Preserve the airplane's radius-dependent excess resistance, the truck's pavement scaling and wet blend, and the tire/material pair in advanced GP. A material ID alone cannot determine grip.

**Existing C++ route for ONE-1e, ONE-1f and ONE-7e.** The truck session calls `SimEnvironment.course_road(course_copy, true)`. On an airfield this prepares a detached terrain and track sampler. The public `AirfieldCourse.sample` reads the caller's current course on each query. Keep both contracts when moving the factory. Use the existing [C++ geometry](../../research/rc-monster-truck/native/src/airfield_geometry.hpp) and [installed geometry parity harness](../../research/rc-monster-truck/native/geometry_parity.gd) before adding another traversal. Compare overlap edges, signed zero, dry ground, track and lake composition across the reference and prepared routes. Mutate the caller's packed data after preparation. The live query must see the edit and the prepared query must retain its original geometry. Exercise missing methods, malformed native output and checkpoint reconstruction. Count nonzero native geometry calls on an admitted installation. The truck still obtains its material row from `GroundContact.surface_at` after that geometry call. ONE-1e can therefore remove duplicate script lookups while its C++ coverage remains limited to geometry. For native material lookup in ONE-7e, return the row offset from the prepared truck context, bind the matching [aircraft wheel lookup](../../research/native-kernel/src/nk_wheels.hpp) in both builds and count actual row lookups in each. Validate offsets and the reference fallback on overlap boundaries before retiring either implementation.

### Share the contact row and power

[Stock fixed-wing](../../app/sim/flight_session.gd) still routes to point loads or rotating wheels. Its rolling state is rim speed in m/s. The [advanced GP route](../../app/physics/aircraft_ground_dynamics.gd) solves a zero-width ring, samples material at the footpoint and rejects moving hubs. The truck uses a sphere-like support offset along the normal at the sampled hub, with unsprung motion and relative spin in rad/s. The geometry adapters must return the actual arm. Adding a wheel radius twice corrupts both torque and work.

Use the compatible parts of [GP point tangents](../../app/physics/aircraft_ground_impulse.gd) and [truck contact rows](../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp). For unit tangent d, contact arm r, hub-to-patch vector ρ, axle a and hub derivative r′, construct the row below in one frame. Omit inactive columns. Additional moving carrier terms belong in the matching columns or prescribed bias b.

```math
J_d=[d^T,\;(r\times d)^T,\;d\cdot r',\;a\cdot(\rho\times d)],\quad
s_d=J_d v+b,\quad Q=J_d^T F_d.
```

Verify `Q·v + F_d b = F_d s_d`. Include relative support motion in b. Account for work supplied by a moving support or prescribed steering separately. Convert radius times relative angular speed only at the rim-state boundary. Keep the original scalar triple-product order per backend until a new revision is admitted. For a level, forward-facing wheel, stock and truck use right-positive lateral speed, GP uses left-positive. Reverse both scalar force and velocity on a basis flip, including diagnostics. Power and reconstructed vectors must stay invariant.

| Fixture | Expected result |
| --- | --- |
| Matched 0.05 m radius, 3 m/s forward, leftward axle | 60 rad/s rolls without longitudinal slip. At 20 rad/s, −4 N gives +0.2 N·m and −8 W. Repeat in reverse, with steering rate and moving support. |
| Cambered wheel, hub 0.05 m high, radius 0.05 m, axle (0,−0.8,0.6) | Ring gap +0.01 m and spherical gap zero. Retain distinct shape laws and test material choice across a seam. |
| Linear response k = 1000 N/m, damping 10 N·s/m, compression 0.01 m, no stop or ramp | Closing at 0.2 m/s gives 12 N, 0.05 J stored and 0.4 W loss. Rebounding at −2 m/s clips to zero load with 20 W loss. Separation has zero load. |
| Free wheel plus pitch torque, then isolated airborne brake | Match the [carrier fixture](../research/one-engine-physics-2026-12-11.md#the-wheel-and-body-must-exchange-momentum). A −0.4 N·m internal brake at 15 rad/s gives −6 W and zero total angular momentum change without ground grip. |

### Share the solve where the equations match

1. **Coupling.** The current [rotor](../../app/physics/rotor_coupling.gd) and [truck](../../app/physics/ground_vehicle/vehicle_dynamics.gd) reference paths already call `factor_body_local` with different body dimensions. Keep that common reference. Start from [wheel coupling](../../app/physics/wheel_coupling.gd), [rotor coupling](../../app/physics/rotor_coupling.gd) and the truck's partitioned solve. For body block B, coupling C and positive diagonal local block D, factor `B − C D⁻¹ Cᵀ` once per unchanged stage and active set. Solve and back-substitute local rates. Retain specialized small solves when faster or needed for exactness. Reject ill-conditioning, singular inertia and off-diagonal local coupling on this path. Use a validated general factorization for supported dense systems. Never pad production to 14 just because the probe did.
2. **Normal response.** Reuse the [normal compliance](../../app/physics/normal_compliance.gd) elastic potential and clipped damping work where the constitutive law matches. Keep geometric gap rate and unit-normal speed distinct on slopes. Pair force with the derivative of its own gap. Preserve separate truck tire and suspension travel, bump stops, gear damping onset and scrape geometry. Avoid two springs acting on the same displacement unless explicitly modeled.
3. **Tangential response.** Share row assembly, mobility application `W = J M⁻¹ Jᵀ`, tire and material selection, limits and residual diagnostics. The truck solves for stage forces with a relaxation time, a mobility-weighted friction disk and a passivity half-plane. [GP traction](../../app/physics/ground_traction.gd) solves impulses over accepted pieces. Preserve the independent outer algorithms until an experiment demonstrates equivalence or qualifies a new one. Replacing an anisotropic projection with radial clipping changes the answer.
4. **Dimensional gate.** For μ = 0.5, 10 N load and 2 ms, a 5 N cap corresponds to 0.01 N·s. [Apply elapsed time once](../../app/physics/aircraft_ground_traction.gd). Two 1 ms intervals at that load give the same total capacity. Check passive memoryless force by total relative power. For a frozen, unbiased impulse solve check `pᵀv_contact + ½pᵀWp` against actual kinetic-energy change. Add prescribed work, stored energy and external sources when present. A rejected trial contributes zero accepted work.
5. **Trial for one shared tire law.** Build a versioned tire/material response on the common row and normal load. Start with a non-driven fixed-axis wheel, then add rolling resistance, combined slip, brake, powered axle, steering and suspension individually. Compare the two existing algorithms against a refined reference in the same reduced system. Examine stopping distance, spin-up after touchdown, drift at rest, work, sensitivity to step size and convergence failures. If both meet the physical and timing gates, prefer the cheaper qualified algorithm for that domain. Carry the accepted law ID to both installations. Keep distinct integrators where the evidence requires them.

**Who else benefits?** [Helicopter skids](../../app/physics/rotorcraft/skid_contact.gd) can share point kinematics and support normals. Their eight bristle coordinates store energy, so test `F·v + dU/dt ≤ 0` in the passive isolated case. [Quad feet and hull](../../app/physics/multirotor/controlled_plant.gd) keep creep regulation. [Blimp gear](../../app/physics/airship/airship_dynamics.gd) has directional point friction without a spin state. Preserve separate hull and propeller contact witnesses. The [nitro truck](../../app/physics/ground_vehicle/nitro_dynamics.gd) already uses the same vehicle dynamics with drivetrain torque inputs. Extend that pattern to new installations.

**Gate on combined slip.** The [four-wheel native comparison](../research/one-engine-boundaries-2026-12-11.md#four-loaded-wheels) gave zero tangential power on both pure rolls. At 2 m/s longitudinal slip and 0.2 m/s lateral speed, the four contact patches dissipated 6.93 W and 9.59 W. A universal tire response would change at least one baseline. First share kinematics, force projection, passive-work diagnostics and independent tests. Preserve the versioned response selected by each installation. For a common response trial, sweep slip in both directions, vary normal load and stiffness, add lateral motion before saturation, then add steering and braking. Compare individual forces and yaw as well as total work. A zero net wrench can conceal opposing contact errors.

### Actuator laws and steering

**ONE-2d and ONE-7f.** Bind input source, sampling phase, target mapping, axis sign, travel, rate, optional acceleration, state and domain at preparation. Share reusable scalar arithmetic where the same law is already active. Keep controller updates and integrated derivatives at their existing times.

| Route | Reuse now | Preserve or qualify separately |
| --- | --- | --- |
| Airplane [commands](../../app/input/commands.gd) | The scalar rate limiter already delegates to [ControlActuators](../../app/physics/control_actuators.gd). Reuse the existing function and tests. | Keep the zero-rate hold, signed throws, trim, failures and sampled order. |
| [Helicopter electronics](../../app/physics/rotorcraft/electronics.gd) | Share axis, bound, saturation and refusal reporting. Compare the [native mixer](../../research/native-kernel/src/nk_helicopter_controls.hpp). | The active path clamps mixed targets before linkage. Routing it through a separate dynamic swash servo would introduce state and lag. |
| [Quad](../../app/physics/multirotor/controlled_plant.gd) and [blimp](../../app/physics/airship/airship_dynamics.gd) | Reuse channel descriptions, timestamping, saturation diagnostics and sign tests. | Keep sampled feedback and held quad control distinct from continuous, rate-limited first-order vector and fin lag. |
| [GP steering](../../app/physics/aircraft_ground_stage.gd) and [truck](../../app/physics/ground_vehicle/vehicle_dynamics.gd) | Compare the second-order response and propagate angle, angular rate and acceleration through the existing hub kinematics. | A matching natural frequency alone does not establish equivalence. Preserve the signed linkage, target source, domain guard, substep budget and original arithmetic order. |

The truck uses `θ″ = ω²(target − θ) − 2ζωθ′`. The prescribed-angle law matches algebraically only at `ζ = 1` and `ω = 1/τ` with equal targets. [MT8](../../app/data/vehicles/ground/mt8_bisonte.json) and [Monster Car 2](../../app/data/vehicles/ground/monster_car_2.json) specify `ζ = 0.9` and `ω = 18 rad/s`. At zero angle error and +1 rad/s, the [native test](../../research/one-engine/contact_probe.cpp) yields −32.4 versus −36 rad/s². Test both signs, a reversal at full travel and an unaffordable substep request. A single parameterized implementation must preserve each route's exact arithmetic, accepted states and refusals before it replaces either path.

## Wind, air and water

**A shared field has several physical outputs.** Use one immutable field revision and clock per installation. Extend [the environment](../../app/sim/environment.gd) and the existing [weather qualification plan](../WIND-ATMOSPHERE-ROADMAP.md). A query declares the position, stage time, medium and physical purpose. Return only requested channels with validity, units and source. Keep an out-of-domain refusal distinct from calm weather.

| Purpose | Required answer | Regression |
| --- | --- | --- |
| Solid support | Terrain or bed height, slopes, unit normal, track coverage, material and surface motion | Moving the bed in deep water changes solid support. Dry terrain and vehicle-free rendering remain independent of tire coefficients under the explicit profile. |
| Water contact | Water coverage, instantaneous surface and matching kinematics where phase is modeled. Preserve declared mean water for the existing truck wet law. | Changing wave phase affects an admitted moving-surface impact. It leaves the mean level and bed unchanged. Exercise entry, exit and shore fade. |
| Aerodynamic boundary | A named dry, mean-water or spatially averaged surface sampled at the proper station, with explicit distance definition | Compare two lakes of different depth with identical surface and air. Bed depth alone must not move a surface-based rotor clearance. Keep legacy dry-only and bed-based inputs reproducible. |
| Atmospheric state | Wind vector, density and other required air properties from a common physical location and epoch. Keep altitude above datum distinct from clearance. | At a fixed altitude, moving only the bed must not change atmospheric density. Raising the whole datum and all coordinates consistently preserves relative geometry. |
| Cues and instruments | An accepted read-only query at the mast, camera, vehicle or specified cloud altitude | Changing display settings, polling order or render frequency leaves accepted physics and random state unchanged. |

**First field problem to resolve.** At the [club lake](../research/one-engine-physics-2026-12-11.md#lake-boundary), one test point 0.1342 m above water is outside the flat wind domain. Reproduce the admitted session routes separately before changing them. Compare dry, shore, water center and bank transects with the same horizontal field and recorded station positions. Log the requested purpose, chosen surface, wind-domain status and first affected force. Test a mean-water baseline against a footprint-averaged boundary for disk and wing. Require sensible continuity, no unintended force jump and a supported near-surface flow model. Merely subtracting the bed from the flat-site profile would create a different, unqualified field. No render mesh may drive physics.

**Preserve the weather process.** Sample deterministic fields at the candidate time and actual point. Reuse checkpointed stochastic endpoints and the current interpolation contract. Never advance random state per station or on a retry. The two middle RK stages can share time and differ in state. Cache only against identical stage, position, purpose, field revision, epoch, branch and committed turbulence window. After a retry, shortened piece or restore, evaluate again from the owning simulation's current endpoints. Invalidate on new environment or changed geometry. A request for additional diagnostics must never change flight.

| Family today | First migration and changed-model gate |
| --- | --- |
| [Fixed wing](../../app/sim/flight_session.gd) already has stage weather, spatial stations and checkpointed turbulence endpoints. | Use as a reference for station validation. Require uniform-flow reduction within the same point-kinematics law, shear moments, altitude sweep, gust edges and exact continuation on the same mode. Preserve legacy datum-flow routes. A rotating off-datum station can differ from datum flow even in uniform wind. |
| [Helicopter](../../app/sim/helicopter_flight_session.gd) admits uniform gusts and rejects spatial wind, OU turbulence and vertical columns. | Move the existing domain first. Then qualify distinct main and tail samples, disk variation, wake interaction and valid density updates. Keep current refusals until supported. |
| [Quad](../../app/sim/multirotor/session.gd) admits steady wind through 8 m/s. [Powered plant](../../app/physics/multirotor/controlled_plant.gd) uses density for body drag and dimensional rotor constants. | With body rates zero and `W_N = 2 + 0.5 E`, hubs at E = −0.2 and +0.2 m receive 1.9 and 2.1 m/s. Mirror the gradient and check the input difference changes sign. Require a validated load model before demanding a specific torque. |
| [Airship](../../app/sim/airship/session.gd) captures steady wind and a release atmosphere. | Preserve release ballast. Changing density in flight requires validated displacement, buoyancy, added-mass and factor updates, including momentum terms appropriate to the new assumptions. Repeating release weigh-off in flight would erase the effect. |
| [Ground](../../app/physics/ground_vehicle/airfield_course.gd) shares the bed and field. The current environmental load models water. | Bind common terrain now. Dry aerodynamic drag requires an authored chassis or component, measured area and pressure-center evidence. Test zero-area reduction, headwind, tailwind and lateral response. Separate rolling loss from air resistance with multi-speed, bidirectional coastdowns. |

**Visible follow-up.** The [spatial wind configuration](../../app/physics/wind_config.gd) requires a zero legacy speed. [Sky mean wind](../../app/environment/sky_appearance_config.gd) reads that speed and [cloud transport](../../app/render/weather/cloud_transport.gd) can therefore show stationary clouds in follow-wind mode. Route it to an explicit background observation at a supported height. Retain manual aloft, still and legacy modes. Test it independently of flight physics.

## Aerodynamics and rotating components

### Group laws by the velocity they use

Share frame conversion, local point flow, pressure, force transfer, table evaluation and work checks. Preserve the calibrated speed definition for each coefficient. The [native comparison](../research/one-engine-physics-2026-12-11.md#drag-and-relative-flow) supports the first extraction and gives the control cases.

| Calculation | First users | Preserve |
| --- | --- | --- |
| Full-speed drag `F_i = −½ρ A_i u_i ‖u‖` with effective areas including drag coefficient | [Gear](../../research/native-kernel/src/nk_retractable.hpp), [helicopter fuselage](../../research/native-kernel/src/nk_helicopter_aero.hpp), then blimp gondola | Gear extension and stowed early exit, anisotropy, wake subtraction, individual arms and multiplication order. |
| Component drag `F_i = −½ρ A_i u_i abs(u_i)` | [Quad body](../../app/physics/multirotor/airframe.gd) | Keep the diagonal-flow difference. Transfer a new model here only after validating its data. |
| Projected crossflow | [Airplane body side term](../../research/native-kernel/src/nk_aero.hpp) and airship strips | Share the projected-speed operation for compatible components. Keep the remaining longitudinal coefficients, strip positions, quadrature order and added-mass terms. |
| Lift and profile drag | Wing, fins and tails | Airplane section lift and drag use chord/normal flow. Airship fins retain full-speed profile drag. Helicopter fin forces have calibrated caps. Require zero-speed, spanwise, reverse-flow, stall and cap-boundary tests. |

The [existing polar](../../app/physics/wing_polar.gd) is a finite-wing reference expressed in geometric incidence. Using its lift curve directly on rotor elements could count induced effects twice. Share interpolation only where extrapolation and signs match. For blade work require section geometry, Reynolds range, coefficient source and a documented inflow closure. Keep density, dynamic pressure and profile ownership explicit. A coefficient fitted against full speed cannot silently migrate to projected speed.

### Rotate, drive and exchange power

Connect these changes to [powertrain ownership](one-engine-propulsion.md#component-migration-matrix). Each installation supplies a signed axis, position, inertia partition, relative speed coordinate and torque convention. A rotating assembly returns thrust, resisting torque, force locations, wake contribution and valid operating domain. For an ideal shared shaft with fixed positive ratios use the sum of squared-ratio inertias and the signed, ratio-weighted momentum vectors. A slipping clutch or freewheel needs separate state. Reuse [helicopter gearing](../../app/physics/rotorcraft/geared_coupling.gd) and [rotor coupling](../../app/physics/rotor_coupling.gd) where their limiting equations agree.

The [three-way C++ experiment](../research/one-engine-physics-2026-12-11.md#one-rotating-coordinate-across-three-implementations) found agreement in 144 free cases and a deliberate divergence at standstill. Extract the free response first. Keep stops, breakaway, clutch slip and commanded reverse as explicit constraints. A negative free demand at zero speed is insufficient to decide whether the shaft may turn backward.

- Keep thrust-arm moment, external aerodynamic torque and internal drive or brake exchange distinct. Account for every reaction once. Verify zero external torque conserves total angular momentum and an isolated brake removes the correct mechanical energy. Compare a single free rotor, rigid gear pair and opposed rotating pair before combining a shaft with landing wheels.
- Keep the [table propeller](../../research/native-kernel/src/nk_prop.hpp) cutoff below 1 RPM, [glow blade model](../../research/native-kernel/src/nk_glow_propeller.hpp) stopped drag and windmilling, [helicopter](../../research/native-kernel/src/nk_helicopter_main_rotor.hpp) inflow and flapping memory, playable quad reverse and damaged-rotor behavior, and signed airship thrust limits. Share the projection and transport around each law. Preserve controller sampling, motor bus coupling and actuator saturation.
- For a candidate quad law with fixed dimensionless coefficients, geometry and RPM, a density ratio of 0.8 predicts a thrust and torque ratio of 0.8. Constant-thrust RPM scales by `1/√0.8 ≈ 1.118` before electrical limits. These are similarity checks for a proposed model. Reconcile bench data, battery voltage, inflow and temperature before changing dimensional constants.
- For an isolated ideal hovering disk in still air, use `v_i = √(T/(2ρA))` and `P_i = T v_i` as a scale check. Segregate descent, reverse operation, interacting disks, ground effect and empirical wake losses. Prepare explicit wake source and receiver pairs. Reject an unowned feedback loop. Preserve the qualified lag or bounded coupled solve for each real feedback loop.

## Cost, observability and retirement

Bind one contiguous station array, work buffers and active row capacity per instance. Group compatible operations at preparation while retaining the approved accumulation order. Reuse immutable geometry, factorization only while its inputs remain identical, and a batched world sample when it preserves every query's arithmetic and refusal. Keep a fast uniform-field path and unchanged no-contact, dry and stowed paths. Avoid one engine crossing per surface, wheel or rotor.

Keep input, controller sampling, candidate weather, force assembly, coupled solve, event localization and acceptance on the deterministic dependency path. Keep the [sample phase and session outcome](one-engine-observations.md#observations-need-their-own-clocks) with every accepted channel. Time alone cannot identify a trial state. Discard partial buffers after any refusal. Defer formatting, file compression, statistics reduction and visual interpolation using bounded detached accepted samples. Overflow in optional diagnostics must remain visible and must not perturb the solver. Required replay or race evidence follows the existing failure contract.

For each adopted law record station count, actual reference/native evaluations, world queries, factor builds and reuses, iterations, rejected pieces, first mismatch and allocations after warmup. Measure whole ticks and frames separately. At 240 Hz, 4.167 ms is the simulation interval for everything due, never a per-module allowance. Compare paired warmed runs with the [existing performance gates](one-engine-qualification.md#campaign-and-platform-checks). Run a quiet airborne pass, landing rollout, all-wheel braking on a seam, truck suspension on a jump, helicopter hover and quad race. Reject repeated regressions outside measured noise. No speedup is established by the source probe.

Use the [change propagation tests](one-engine-qualification.md#physics-change-propagation) to retire each old route. A change is complete when a developer can edit one law per supported backend, derive the affected roster, run one shared suite and explain every changed and unchanged consumer. A future model with existing physics contributes geometry, coefficients, evidence and bindings. A new physical mechanism contributes a narrowly scoped law, its domain and tests.
