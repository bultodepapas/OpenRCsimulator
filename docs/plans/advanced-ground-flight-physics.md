# Advanced ground, takeoff, landing and damage physics masterplan

**Goal.** Aircraft should taxi, unload, lift off, touch down, bounce, scrape and break because forces, moments and energy say so. A gentle gear-up landing counts as an accident and the flight can continue. No takeoff score, airspeed threshold, animation or sound cue may switch a force on or off.

**Status.** Implementation in progress. Stock aircraft still fly the existing ground law with compliant bounce. The coupled wheel/body, round-wheel, compliance, traction and attached-damage modules are tested foundations with no stock flight caller. Accepted flight and accident events, reset publication and several audio slices are live. No RC measurement calibrates springs, tires or strength.

**Owners.** GP owns contact mechanics, SF kernel contracts, AS authoring schemas, CR physical damage, AUD audio, UI-FS statistics, AE Workshop. Steps GP-08…23 extend the delivered GP-00…07.

**Guides for current behavior:** [stack](../STACK.md#boundaries-and-data-flow) · [aircraft contract](../AIRCRAFT_CONTRACT.md) · [ground evidence](../research/ground-physics/README.md) · [crash guide](../CRASH-DAMAGE-PLAN.md) · [audio](../AUDIO-PLAN.md) · [statistics](../FLIGHT-STATISTICS.md) · [flight logging](../FLIGHT-LOGGING.md). Section numbers are stable because research records cite them.

## 1. Where the work stands

### 1.1 Next work

1. Resolve moving axle, steering and retract geometry with its inertia and actuator work (GP-09, GP-13).
2. Admit powered startup and source events in the GP-12 step. The [shaft-capacity record](../research/ground-physics/GP-12/evidence/shaft-capacity/README.md) explains the current refusal: the half-budget reservation cannot recover unused pre-kick capacity, so a new recovery law needs its own qualification.
3. Extend the synthetic drops to powered aircraft and real field geometry, then bind session state, damage and replay identity.
4. Measure static sag, drops and rollout, and the complete tick cost (GP-22), before any stock rollout (GP-23).

The [native implementation map](../research/native-kernel/2026-12-17-physics-implementation-map.md) counts about 7,000 lines of ground-stage code without a flight caller. Follow the [backend policy](../STACK.md#native-backend-policy) when choosing how to promote it.

### 1.2 Step status

| Step | Delivered | Still open |
| --- | --- | --- |
| **GP-08** freeze evidence and contracts | GP-08a: [frozen air/ground baseline](../research/ground-physics/GP-08/evidence/README.md) and [candidate replay](../research/ground-physics/GP-08/evidence/candidate/README.md), four Stik/P-51 cases | Full scenario and fleet inventory; target-host budgets |
| **GP-09** coupled wheel/body | GP-09a fixed-axis reference; GP-09b/c prescribed carriers and one common wheel/shaft system, finite holds, mass-metric projection ([record](../research/ground-physics/GP-09/README.md)) | Moving hubs, steering and retract axes; stock inertia ownership; session migration |
| **GP-10** one geometry/material query | GP-10a typed support query, GP-10b lake-bank normal, GP-10c round-wheel envelope ([record](../research/ground-physics/GP-10/README.md)) | Whole-hull relief migration, live explicit profiles, finite tire width, lake providers |
| **GP-11** suspension and bounce | GP-11a exact spring/stop potential, one-sided damping, bounded integration admission ([record](../research/ground-physics/GP-11/README.md)) | Complete aircraft admission and measured coefficients |
| **GP-12** traction, brakes, steering | [Contact composition](../research/ground-physics/GP-12/README.md); slices in [1.3](#13-gp-12-slices) | Powered startup, finite-battery stepping, moving mechanisms, differential brakes, real field geometry, session activation, speed |
| **GP-13** retract mechanisms | None. The shared extension timer, visual pose and gear drag predate this plan | Entire step |
| **GP-14** accepted events and accidents | GP-14a…i: survivable gear-up accidents, shared event vocabulary, optional intended hull support, and one accepted transaction for reset, start/reload, restore, refused field, weather and shaft selection ([record](../research/ground-physics/GP-14/README.md)) | Full observation envelope, general accident archive, taxi-incident grouping, live changed-field recording identity, stock MoonRunner belly authoring and lake scope |
| **GP-15** aero coupling | None beyond existing ground effect, wash and gear drag | Entire step |
| **GP-16 / GP-17** structure and gear failure | GP-16a/b, GP-17a/b persistent fixed-hub attached failure with weaker compliance; GP-16c accepted component events ([record](../research/ground-physics/GP-16/README.md), [events](../research/ground-physics/GP-14/evidence/component-failure-events/README.md)) | Peak-load timing inside a tick, bending/shear/mount loads, rolled continuation, moving collapse, scraping wear, prop damage, calibrated strength, stock activation |
| **GP-18** detachable components | None | Entire step |
| **GP-19** ground audio | GP-19a…g: accepted mechanism, contact and dry hull-scrape cues, material routing, bounded cost, native captures ([record](../research/ground-physics/GP-19/README.md)) | Slip/work, suspension and damage layers, lake contact, helicopter materials, listening, fleet coverage, combined budget |
| **GP-20** authoring and Workshop | GP-20a strict optional `ground` module; GP-20b steering resource bindings ([record](../research/ground-physics/GP-11/README.md)) | Workshop editing, no-gear/skid/propulsion-absent routes, fleet migration |
| **GP-21** measured refinements | None; optional | Caster/shimmy, unsprung mass, soil |
| **GP-22** qualification | None | Entire step |
| **GP-23** rollout | None | Entire step |

### 1.3 GP-12 slices

| Slice | Result and limit |
| --- | --- |
| GP-12a, GP-12b/c | One shaft/wheel stage with a bounded friction-impulse solve ([traction](../research/ground-physics/GP-12/evidence/traction-acceleration/README.md)), prescribed steering, fixed-voltage motor startup/cutoff, and a proof contract for [near-rest solves](../research/ground-physics/GP-12/evidence/rest-resolution/README.md) |
| [Numerical foundation](../research/ground-physics/GP-12/evidence/numerical-foundation/README.md) | A 10 s three-wheel rest completes. Strict defaults keep their bytes |
| [Local normal envelope](../research/ground-physics/GP-12/evidence/local-envelope/README.md), [unloaded normal loss](../research/ground-physics/GP-12/evidence/unloaded-potential/README.md), [unresolved-direction fallback](../research/ground-physics/GP-12/evidence/unresolved-descent/README.md) | Fewer pieces at rest and complete gentle drops. Before first use, bind the chosen fallback version into solver, start and checkpoint identity |
| [Integrated capacity](../research/ground-physics/GP-12/evidence/integrated-capacity/README.md) | Gentle and hard synthetic 180-tick drops pass unchanged accuracy and work gates. Scope: fixed hubs and axes, static plane, no source |
| [Shaft capacity](../research/ground-physics/GP-12/evidence/shaft-capacity/README.md) | Motor-off capture and checkpoint continuation pass; powered startup refuses |
| [Finite-source evaluation](../research/ground-physics/GP-12/evidence/finite-source-evaluation/README.md) | Battery and ESC rates reuse the common stage; the step still refuses this source |
| [Mass-proof reuse](../research/ground-physics/GP-12/evidence/mass-prefix-reuse/README.md), [stage-factor reuse](../research/ground-physics/GP-12/evidence/stage-factor-reuse/README.md) | Same outputs, less work. A resting tick still took about **0.7 s**, so this route is far from real time |
| [Fixed-gear brake input](../research/ground-physics/GP-12/evidence/fixed-brake-input/README.md), [recorded input roles](../research/ground-physics/GP-12/evidence/input-role-replay/README.md) | Shared brake channel for explicit hardware; replay checks channel roles. Stock authoring and Workshop controls remain |

### 1.4 Later contact research

The crash plan's [recoverable-contact contract](crash-realism.md#qualify-a-recoverable-contact), [engineering investigations](crash-realism.md#twenty-engineering-investigations) and [game studies](crash-realism.md#twenty-simulator-and-game-studies) add test cases to these steps. They create no second damage or event owner. The [contact review](../research/crash-damage-investigations/CR-AUD-2026-11-17/nonfatal-contact-review-2026-11-19.md) holds the 300 km/h near-miss evidence.

- GP-08/10/14 own admission, contact witness, time and lifecycle. Prioritize component/patch/episode identity, point-relative motion and the time left in the tick after a hit.
- GP-16/17 own accepted work and component response, GP-18 the instant of physical detachment, GP-19 feedback, GP-22 cost. GP-21 patch refinement does not gate basic contact fixes.
- Keep the fast-rotor whole-disc terrain query. Qualify blade phase, slow or coasting rotors and wet entry/exit separately.
- Visual dents, endpoint friction power, smoke and delayed breakup are not evidence of damage and cannot change its timing.

## 2. Limits of the stock path

The kernel is float64, 240 Hz, RK4, with coupled rim speeds, spring/damper support, slip and grip limits, static anchors, micro-relief, linked steering, soft hull contact and prop strikes. Keep it. These are the gaps this plan closes:

| Area | Current limit | Seam |
| --- | --- | --- |
| Gear stiffness | Partly chosen for an old numerical envelope. [GP-06](../research/ground-physics/GP-06/README.md) reads 17.5–34.5 mm of simulator sag, which is not measured aircraft sag | [ground_contact.gd](../../app/physics/ground_contact.gd) |
| Wheel shape | Contact is the level-attitude bottom point; pitch, bank, camber and retraction move the real one | [ground_wheels.gd](../../app/physics/ground_wheels.gd), [wheel_geometry.gd](../../app/physics/wheel_geometry.gd) |
| Wheel spin energy | Rim and body equations are not fully coupled ([4.4](#44-wheel-rotation-inertia-and-generalized-energy)). Force slope is a numerical relaxation, not a tire law | `GroundWheels.evaluate` |
| Terrain and material | Stock relief is chosen from rolling-factor values, including the reserved rotorpad 0.5. Hull and prop see a flat field outside a lake while wheels see relief | [ground_terrain.gd](../../app/physics/ground_terrain.gd), [ground_surfaces.gd](../../app/physics/ground_surfaces.gd), [hull_contact.gd](../../app/physics/hull_contact.gd) |
| Brakes | Act only in loaded contact; one shared channel | session `set_wheel_brake` |
| Steering | Follows the rudder servo. No tiller, caster trail, aligning moment or shimmy | [control_surfaces.gd](../../app/physics/control_surfaces.gd) |
| Retracts | One fraction for all legs; wheels support only at full extension. The weight-on-wheels inhibit is a simulator rule, not modeled hardware | [retractable_gear.gd](../../app/physics/retractable_gear.gd) |
| Failure | Gear overtravel and severe hull hits end the flight. There is no flyable component damage; breakup and prices are presentation and economics | session `_crash`, [mass_inventory.gd](../../app/physics/mass_inventory.gd) |
| Prop strike | 300 rpm trigger and a disc estimate; no blade phase, shaft or mount failure | session `_check_prop_strike` |

**Fleet work.** Enumerate `AircraftCatalog.airplane_flyable_entries()` rather than a fixed list, and regenerate data through each owning generator. Points to preserve or resolve:

- **Ugly Stiks (tricycle).** Keep the GP-06b datum and GP-07 hull probes. Replace the generator's 0.8 stiffness/damping scaling only with gear evidence.
- **Extra 300S (taildragger).** Test wheel pants, tailwheel angle, tail raising, tip scrape and fuel-dependent CG.
- **P-51D, F4U (retractable taildraggers).** Check round-wheel contact, main-gear load and one-leg cases. Keep the P-51 rest-angle discrepancy as a regression. The F4U nose-over difference between manual and simulator is an open validation case, not a reason for a pitch correction.
- **Vantage Jet (retractable tricycle).** Has gear and brakes but no prop strike; keep intake and undercarriage contacts distinct.
- **Turbo Lumber Evolution (fixed taildragger).** Large wheels, soft field, nose-over margin and pack mass.
- **MoonRunner X99 (no wheels).** Its [rest geometry](../research/ground-physics/GP-14/evidence/x8-rest-geometry/README.md) touches engine and elevon in a stable pose. Resolve support roles and clearance before granting belly-landing credit.
- Later catalog additions and Workshop or battery variants need the same review.

## 3. Evidence and measurements

The [source ledger](../research/ground-physics/GP-08/sources.md) holds the primary sources and what each supports. Use full-scale handbooks and certification drops for mechanisms and test methods, not RC coefficients. JSBSim and Chrono are precedents; check licenses before reusing code, and do not copy automotive tire data.

### 3.2 What must be measured

| Dataset | Capture |
| --- | --- |
| Static support | Per-wheel scale loads, CG, fuel, pressure/material, loaded and unloaded axle position; repeat with known ballast. Fit load against deflection with uncertainty |
| Drops | Low-energy drops of a gear rig or aircraft: speed, stroke, rebound, attitude. Fit compression and rebound damping with tire compliance. 240 fps gives 4.17 ms frames, so peak load needs faster instruments |
| Coast and pull | Known mass, radius, surface, slope and wind at several loads and speeds. Separate breakaway, rolling and sliding |
| Traction | Lateral and braked-wheel pull at measured N. If the airframe tips first, the test only bounds grip |
| Ground transitions | Synchronized controls, RPM, video and airspeed: unloading, nose/tail motion, spin-up and bounce |
| Strength | Load against deflection or manufacturer limits for legs, doors, joints, foam/wood sections, prop and shaft. Unknown stays unknown; do not break an aircraft just to fill a table |

Record configuration, environment, method, sample rate, uncertainty and exclusions. Fit and validate on different runs.

### 3.3 RC scale

Mass, inertia, wheel size, Reynolds number and terrain-to-wheel ratio do not scale together. Compare contact with `roughness/R`, `stroke/R`, wheel load and `I_w/(mR²)`. A Workshop scale is a declared simulator transform, not a prediction of the real scaled product.

Nose and tail loads follow forces and moments: elevator with its actual dynamic pressure, wash, thrust line, CG, braking and wind. Down elevator can load a nosewheel, but not at zero tail dynamic pressure. Expose the forces and reproduce test cases; do not force an expected attitude or turn a tendency into universal pilot advice.

## 4. Mathematical physics model

### 4.1 Reference frames and one force ledger

FRD body, NED world, `R_BN` body to world, fixed datum `O`, live CG offset `c`, contact arm `r_i` from O:

```text
p_i,N = p_O,N + R_BN r_i
v_i,N = R_BN [v_O,B + ω × r_i]
M_i,O = r_i × F_i,B
M_total,CM = M_total,O - c × F_total,B
```

Transfer the moment to the CG once, in the owning mass adapter, then pass `moment_cm` to `FixedDatumBody.derivative`. Contact velocities use O arms; mobility uses the live CG. A moving axle adds its relative velocity and a spinning wheel adds `σ_i a_i × ρ_i`. Fuel leaves co-moving, so do not add an `-I_dot ω` torque or a fuel thrust.

| Quantity | Owner | Do not add |
| --- | --- | --- |
| Gravity, commit, faults | Shared kernel | A second weight force |
| Aero, propulsion, wash | Existing assemblies | Speed scaling from ground, retract or tire code |
| Wheel normal, tangent and rolling loads | One selected ground law | A second law or native Godot collision impulses |
| Brake and steer reaction | Coupled wheel dynamics | The old additive spin correction |
| Belly, tip and skid load | HullContact or one authored skid support | The same feature in two supports |
| Obstacle and water impulse | Existing collision arbitration | A compliant load for the same normal impulse |
| Damage loss and topology | Damage transaction | Changes from severity, debris or price |
| Scores, sound, effects | Read-only observers | Forces, or damage inferred from loudness |

### 4.2 Normal support, weight distribution and continuous release

For height `h(N,E)` up, the outward normal is `n = (-h_N, -h_E, -1)/sqrt(1 + h_N² + h_E²)`. With compression `x` and closing rate `x_dot`:

```text
N = max(0, F_el(x) + c(x, x_dot) x_dot)   for x > 0, else 0
P_diss = (N - F_el) x_dot ≥ 0             (equals c x_dot² only when not clipped)
```

[NormalCompliance](../../app/physics/normal_compliance.gd) implements this with separate compression and rebound damping, an onset ramp and exact potential; the [GP-11 record](../research/ground-physics/GP-11/README.md#effective-suspension-law) holds the equations. The ground never pulls the wheel. Force direction, gap rate and potential must use the same geometry. The stock approximation misses a term, `x_dot = -n·v - x L_dot/L` with `L = sqrt(1 + |∇h|²)`, so it is qualified only for small relief and penetration, not general hills.

`N ≈ W - L` is a check for the quasi-static total only. Never divide it evenly between wheels: individual loads also satisfy pitch and roll balance. For two flat-ground supports, `N_front + N_rear = mg` and `x_front N_front + x_rear N_rear = 0` about the CG give an independent oracle.

Aerodynamics and propulsion stay active at every stage. Lift normally unloads the wheels, though tail force or rotation can briefly raise one load. Rolling and traction vanish with load; wheel spin, shaft and wash stay continuous. Touchdown uses the contact point's velocity, including body rates. Predict first touch from swept geometry rather than waiting for a deep penetration.

### 4.3 Suspension travel, bounce and bottoming

Bounce is a required result. Keep its causes apart:

| Mechanism | Correct response |
| --- | --- |
| Elastic rebound | Return stored energy less damper loss; never zero vertical speed at touchdown |
| Aerodynamic balloon | Pitch-up can turn forward speed into climb without power. Log total `F·v` apart from its vertical part |
| Roughness hop | Follow the actual height profile; no random kicks |
| Bottom stop | A progressive stop with its own energy, then an overload check; do not lengthen travel to pass a test |
| Yield or collapse | Commit per-leg damage and changed geometry, then let belly support take over |

- Initial support is one effective leg-plus-tire spring: `1/k_eff = 1/k_leg + 1/k_tire`. It does not represent an unsprung mode. Add a two-stage or unsprung model only when measurements need it.
- For an oblique massless strut, `N(n·a_s) = F_strut`. Reject a near-zero projection.
- Keep strut stroke, tire deflection, stop deflection and numerical overlap separate. Reaching the stroke limit does not prove fracture.
- `exp(-πζ/sqrt(1-ζ²))` is an oracle for an isolated linear mode, not an aircraft bounce coefficient.
- More mass on the same gear changes sag, frequency, load sharing and impact energy. A larger aircraft with suitable gear need not break first, so there is no global mass or sink-rate limit.

### 4.4 Wheel rotation, inertia and generalized energy

State `u_i = R_i σ_i` (m/s) is rim speed relative to the carrier. With wheel inertia inside `I_locked` exactly once:

```text
T = ½ m |v_CM|² + ½ ωᵀ I_locked ω + Σ [(J_i/R_i) u_i (a_i·ω) + ½ (J_i/R_i²) u_i²]
M_ωω = I_locked;  M_ωui = (J_i/R_i) a_i;  M_uiui = J_i/R_i²

I_locked α + Σ (J_i/R_i) a_i u_dot_i = M_external,CM - ω × h_B
(J_i/R_i) a_i·α + (J_i/R_i²) u_dot_i = (τ_external,axle_i - τ_brake_i)/R_i
```

`M` and `I_locked - Σ J_i a_i a_iᵀ` must be positive definite. A brake enters only the wheel row; its body reaction comes out of the solve, so it also works in the air. For any camber, use the full contact Jacobian. [WheelCoupling](../../app/physics/wheel_coupling.gd) and [RotorCoupling](../../app/physics/rotor_coupling.gd) implement the fixed-hub and prescribed-carrier cases.

`GeneralizedCoordinates.factor_body_local` assumes a diagonal local block. Coupled caster, steering or suspension coordinates need the full Cholesky path with symmetry and finiteness checks. Reject an unsupported coupling; do not drop it.

**Moving hubs and axles (open).** Substituting `a_i(t)` in the formula above is wrong. Build each component from `v_j = J_vj z + v_prescribed,j` and `ω_j = J_ωj z + ω_prescribed,j`, with mass `m_j J_vjᵀJ_vj + J_ωjᵀ I_j J_ωj`, and derive bias and actuator-work terms from the same expression. Replace the matching locked inventory once. A negligible-mechanism-inertia approximation must be declared, bounded and tested.

**Counterexample.** With `a=-y`, `I_yy=1 kg·m²`, `J=0.1`, `R=0.2 m`, `q=1 rad/s`, `u=3 m/s` and a pure moment `M_y=-1 N·m`, the stock equations give an energy rate of +0.5 W for −1 W applied: a +1.5 W error. The coupled answer is `α_y = -1/0.9`, `u_dot = 0.2 α_y` and −1 W. A realizable instant uses `r=(0,0,z)` and `v_CM,x = 3 - qz`. [GP-09a](../research/ground-physics/GP-09/README.md) reproduces it against the source. It is a synthetic check, not a measured aircraft defect.

### 4.5 Traction, static friction, rolling loss and brakes

Slip ratio and angle are telemetry above a declared low speed; the force law uses slip velocity `w` so it stays defined at rest:

```text
κ = (Rσ - v_long)/max(|v_long|, |Rσ|, v_reg);   α = atan2(v_lat, max(|v_long|, v_reg))
(F_t/(μ_x N))² + (F_l/(μ_y N))² ≤ 1             (a circle when isotropic)
```

Braking and cornering share this limit; two independent limits overstate grip by up to `sqrt(2)`. The selected solve covers all tire and brake rows together:

```text
W = J M⁻¹ Jᵀ;  c_free = J M⁻¹(Q_free - b) + J_dot z + geometry_bias
minimize ½ λᵀWλ + λᵀ(c_free + w/τ_relax) within every traction cone and brake bound
```

Sliding reactions satisfy `λ_i·w_i ≤ 0` and brake power is nonpositive. A static reaction at zero slip does no work. Iterate in stable contact-ID order; put sweep caps, tolerances and any regularization in the law identity, and check residuals rather than update size. Clamping an unconstrained anisotropic result is not the constrained answer. On failure, reject the candidate; never switch laws mid-impact.

Rolling loss in the refined law is a couple of `C_rr N R` opposing absolute wheel rotation. Do not add a `C_rr N` force as well. Bearing drag, vegetation drag and traction stay separate. The GP-12 law uses one Coulomb ellipse for static and kinetic friction; distinct coefficients need data.

Brake hardware is none, shared or independent, in N·m, and does not depend on retractability. A finite static torque can hold a stopped wheel; a locked wheel skids. Never drive aircraft speed toward a brake target.

### 4.6 Stability, impulses and conservation gates

`m_eff,n⁻¹ = 1/m + (r_CM×n)ᵀ I_CM⁻¹ (r_CM×n)`. In general use `W = J M⁻¹Jᵀ`, whose off-diagonal terms couple contacts. Bound all spring, damper, friction and brake modes together. Start with `ω_max dt_sub ≤ 0.25` and `λ_max dt_sub ≤ 0.5` as proposed guards, well inside RK4's 2.785 and 2.828 stability limits, and confirm by refinement.

Choose substeps before contact from reach, speeds and terrain bounds. The kernel allows 16; stock GP qualification covers 8. Beyond a qualified bound, report a numerical fault and keep the last accepted state. Do not soften springs, skip contacts or record a crash.

Impulse impacts are an alternative only if measured stiffness, cost or error fails GP-22. They need a coupled unilateral solve and must not stack restitution on a rebounding spring.

## 5. Ground contact and terrain

### 5.1 Shared surface query

`openrc-ground-support v1` ([ground_support.gd](../../app/physics/ground_support.gd), [contract](../research/ground-physics/GP-10/README.md#gp-10a-query-contract)) returns height, normal, vertical gap, velocity, material and geometry identity. Remaining contract:

- Wheels, hull, prop, doors, ground effect, audio and effects should use one query and one environment identity. "No surface", "invalid" and "unsupported geometry" are different answers.
- Keep usage (`runway`) separate from material (`maintained_turf`, `asphalt`). The default runway is turf. An empty test table keeps its dry-pavement meaning.
- Helicopters, trucks, checkpoints, shaders and tests read the six-value surface row. Version it with an adapter; do not append a value. New profiles take relief from an explicit field, never from the rolling factor.

### 5.2 Material behavior and profile fields

| Surface | Model | Limit |
| --- | --- | --- |
| Asphalt, concrete | Low relief and rolling loss, high body abrasion | Separate IDs even if provisional values match |
| Runway turf, mown and long grass | Vegetation drag, wheel trapping, more noise | Keep grip, drag and roughness independent |
| Firm dirt, gravel | Texture-dependent grip and drag on a rigid profile | Loose particles and sinkage need another law; weather visuals do not create mud |
| Damaged hard surface | Potholes and edges as geometry fine enough for R and speed | No random force spikes |
| Soft soil, sand, mud | Optional pressure–sinkage law with terrain state and energy | Numerical overlap is not sinkage |

A `GroundSurfaceProfile` carries ID/version, material and tire classes, μ_s, μ_k and optional directional ratios, rolling law, vegetation term, roughness geometry/seed, hull material pair, audio/effect tags and provenance. Contact stiffness appears only when soil compliance is modeled. Existing values stay labeled borrowed or estimated.

Height depends only on position and environment identity, so every RK stage and render quality sees the same ground. Filter what a wheel footprint cannot resolve.

### 5.3 Round wheels and hull agreement

For axle `a`, hub `p_h` and normal `n`: `b = n - a(a·n)`, `ρ = -R b/|b|`, `p_contact = p_h + ρ`, then resample the slope in a bounded solve. Near `|b| = 0` use a declared width or sidewall shape, or refuse. Author hubs, axes, width and radius; derive contact points, and convert old bottom-point data with a reviewed inverse transform.

Loads, travel, rendered compression, prop clearance, swept queries and damage share this geometry. Compare mesh and support at several attitudes and gear positions. Adding hull probes must not add stiffness, friction or strength.

## 6. Landing gear configurations

### 6.1 Reusable mechanical configurations

| Arrangement | Must show |
| --- | --- |
| Tricycle | Nose share, load transfer, unloading at rotation, steering that fades with load, tip and nose-over limits |
| Taildragger | Tail raise removes rear steering; ground loop from geometry, tire force and inertia; three-point and wheel landings differ |
| Retractable | Per-leg paths and locks, partial or unequal extension, door and belly contact, incremental drag |
| Intended belly or skid | Authored support IDs, materials and attitude range. A normal belly landing can succeed; tip and prop damage stay distinct |
| Glider, hand launch, flying wing | Explicit absent gear or propulsion, no fake wheel masses, elevon topology, launch and classifier support |
| Other layouts | Explicit count, roles and support sets, with their own equilibrium proof instead of the three-wheel minimum. Floats are a separate capability |

### 6.2 Steering and shimmy

Steering reads the actual servo output through a declared linkage. Authority comes from load, tire force and contact direction. A speed-dependent limiter is allowed only as a named transmitter assist or measured servo behavior. Input roles are `steering`, `brake_left`, `brake_right` and `brake_common`; a channel without hardware does nothing. Keep arming, failsafe and focus-release behavior.

Shimmy needs the optional GP-21 caster model, `I_δ δ_ddot = M_trail + M_align + M_link - c_δ δ_dot - M_friction`. Until then report it as unsupported; do not animate it as a force.

### 6.3 Retract state and moving contact

Each leg has a command, extension `q∈[0,1]`, rate, locks and optional jam, bend or failure with its cause. Doors have their own schedule. Path geometry gives position, orientation and derivatives at stage time; the visual hinge follows it. A partial leg can strike, fold or carry a bounded load according to its geometry and lock strength. End stops and locks emit one event with an energy receipt and never teleport through the ground.

Record the pilot's request and the actuator state separately, so a blocked request is not blamed later. Model a squat switch only where the aircraft has one. Failure practice uses the existing failure track.

## 7. Aerodynamic coupling

- **Speeds.** Aerodynamics uses air-relative velocity, wheels use ground-relative velocity. No drag or acceleration multipliers.
- **Ground effect.** Reuse `GroundEffect.factors`. Add local wing clearance only through the shared terrain sampler. Far from the ground the result must reach its accepted limit; close to it, stay inside a bounded domain. Aircraft without evidence keep it off.
- **Tail wash.** `Slipstream.stage_loads` adds washed-minus-free tail load, but ground effect does not reach that increment's baseline consistently. Use one stage-local tail-flow context in both evaluations, then subtract once.
- **Wash module.** Add it only with installation evidence. No wash at zero speed means no elevator force.
- **Gear drag.** Exposed `C_D A` is authored data: P-51 0.022 m², F4U 0.0176 m², Vantage Jet 0.020 m². Keep these endpoints and the linear law during the first mechanism migration. Later laws may use extension, door angle and flow direction, with no negative drag work.
- **No double counting.** Add only exposure beyond the clean baseline, and record whether `CD0` already contains fixed gear or exposed wheels.
- **Trim.** The current airborne trim is a clean reference. Let the same solver accept frozen gear, flap, door and damage states, and check clean/down/partial/asymmetric cases at full and reserve fuel.

## 8. Damage and crash architecture

### 8.1 Three independent decisions

Every accepted incident reports separately:

1. **Classification:** touchdown, scrape, gear-up accident, component damage, crash. It feeds the logbook.
2. **Physical state:** bent, jammed, broken, lost or unknown.
3. **Continuation:** keep flying, slide on, move to a qualified wreck body, or contain a numerical fault.

Do not call `FlightSession._crash()` just to count an accident. It stays the terminal adapter until physical outcomes replace its callers. Gear position alone never makes an impact terminal.

### 8.2 Component structure and failure model

The proposed `app/damage/` boundary (CR) reuses existing physical IDs, inventory, contact events, `ImpactSnapshot` and failure patterns. It is a bounded state table per component, not one hit-point number: `intact`, `yielded`, `jammed`, `fractured_attached`, `detached`, `unknown_assessment`.

| Component | Key distinction |
| --- | --- |
| Leg, mount, wheel | Each fails separately; a bent leg changes contact position and capacity |
| Belly, skid | Intended support differs from an accident; skin strength is not fuselage strength |
| Wing, tail, control surface | A scrape may be cosmetic; a hinge or spar loss changes the bound surface |
| Gear door | Losing a door does not remove the leg |
| Prop, motor, mount | Blade, shaft and mount failures need their own evidence and dynamics |
| Antennas, pods, ornaments | Small losses leave the aircraft whole. No attachment data, no invented damage |

Explicit bindings link each mode to contact geometry, actuators, aero strips, propulsion and mass items.

### 8.3 Collision energy, overload and abrasion

The normal scale is `E_n = ½ m_eff,n v_n²` for one approaching point, plus shaft energy only through the actual exchange. Never charge a contact the aircraft's whole `½mV²`. Fix the boundary, then integrate accepted channel work:

```text
E_mech = T_body_and_rotors + U_elastic_and_stops + U_anchor + U_gravity
W_damper = ∫(N - F_el) x_dot dt;  W_slide = ∫max(0, -F_t·v_slip) dt;  W_brake = ∫max(0, τ_brake σ) dt
E_dissipated = E_mech,before + W_boundary - E_mech,after       (+E_in - E_out when mass crosses)
```

Gravity appears either as potential or as work, not both. Channel losses must match the residual. Contacts in one event share one budget, and a scrape adds only its new work. Current `ImpactBudget` and `ComponentResolver` estimate costs; they are not measured solver work.

Component strength follows an authored envelope such as `η = (N/N_lim)^pN + (|V|/V_lim)^pV + (|M|/M_lim)^pM`. `η > 1` leaves the envelope; it is not automatically fracture. Brittle joints may break at peak load, wire legs follow plastic work. Abrasion can use sliding work per area for a material pair. Do not derive strength from `CRASH_DEPTH_M`, presentation severity or price.

There is no universal joule, sink-rate or mass threshold. Every threshold carries units, provenance and a test. Missing strength means `inspection_required/unknown` and the last qualified law. Accident classification does not wait for it.

### 8.4 Collapse, detachment and continued motion

On a leg failure, swap in the declared bent leg and let the next coupled solve transfer load to belly, door or tip. Do not zero speed, reposition the aircraft or drop all gear. Released spring energy goes to recorded loss.

For detachment:

1. Fix the exact inventory partition and attachment geometry when the profile is accepted.
2. At the event, `v_i,N = v_O,N + R_BN(ω × c_i)`. Release impulses conserve linear and angular momentum and satisfy `ΔT ≤ U_released + W_actuator - W_fracture - W_other`. No unbudgeted kicks.
3. Recompute retained mass, CG and full inertia. Each fuel, battery or rotor item belongs to one body.
4. Change only the bound terms. Prefer fixed slots with active masks. A layout change needs a generic atomic model transaction. When slots run out, report an unsupported outcome; do not lose mass.
5. Publish IDs and state to presentation. Decorative debris cannot push the authoritative aircraft.

A destroyed airframe moves once to a qualified wreck representation, or stops with an explicit unsupported outcome. Repair and restart are explicit actions; a failed reset keeps the previous state.

Failure at a tick boundary carries up to one tick of uncertainty. The [GP-16 record](../research/ground-physics/GP-16/README.md#required-adapter-work) shows an endpoint check missing a 31.6 N peak against a 20 N limit, so stock use needs located failure or qualified substep evidence.

### 8.5 Shared accepted event model

The pure [statistics detector](../../app/statistics/detector.gd) is the single classifier of flights and incidents. `FlightSession` publishes accepted physical facts. [flight_event.gd](../../app/statistics/flight_event.gd) implements the vocabulary below; technical routes use the same detector without saving totals. The kernel owns no scoring rules.

A fuller physical observation envelope remains open:

```text
format, rules_version, law_identity, activity_id, generation_id, flight_id?, contact_episode_id?,
accident_id?, event_id, type, accepted_tick, substep_fraction?, sequence, aircraft_id,
configuration_hash, field_hash, contact_ids[], component_ids[], material_id?, evidence_coverage,
measurements{units in field names}, severity_status, terminal, continuation,
cause{classification, evidence_ids[], uncertainty}
```

IDs come from generation, accepted tick, order and stable entities, never wall time. Rejected ticks publish nothing. Buffers are bounded and report overflow. A missing crossing time stays missing.

| Event | Meaning |
| --- | --- |
| `TAKEOFF` | Confirmed departure from real support; an airborne spawn is an air start |
| `TOUCHDOWN` | First real contact after flight, intended or not. Spawn and reset emit none |
| `BOUNCE` | One per completed hop inside an unresolved landing |
| `LANDING_SUCCESS` | Clean full stop or confirmed touch-and-go, once. Unknown coverage cannot earn it |
| `TOUCH_AND_GO` | Clean support, then confirmed climb; a subtype of success |
| `GEAR_UP_CONTACT` | Ground contact outside the normal support of an aircraft that needs its gear down, even if deliberate or harmless. Authored wheel-less support is exempt |
| `CRASH` | One per `accident_id`. Survivable accidents have `terminal=false`; later escalation updates the same accident |
| `COMPONENT_DAMAGE` | Accepted change of a component; ongoing scrape work revises it |
| `GEAR_FAILURE` | Accepted lock, jam, yield, collapse or fracture change |
| `GROUND_STOP` | Supported rest under explicit thresholds; may be damaged or inverted |

Scraping, recontact and more damage in one episode share an accident ID. A later accident after confirmed flight gets a new ID. **M7 counts at most one accident per activity generation.** A per-accident total would be a new, versioned metric.

### 8.6 Landing criteria and statistics compatibility

Thresholds live in [rules.gd](../../app/statistics/rules.gd): 0.5 s clean support; full stop after 2 s at ≤0.5 m/s and ≤0.10 rad/s; 2 s airborne to rearm; 1 s above `max(0.25 m, 0.1 span)` for takeoff. They classify and never drive forces. Review the ±15° roll, ±20° resting pitch and ≤1 rad/s envelope per configuration, and replace the bare compression test with load and geometry evidence when the new law arrives.

One wheel is enough for touchdown. Bounces reset the support timer but keep the episode. An accident disqualifies its episode only; earlier touch-and-goes keep their credit. A damaged stop closes as `damaged_stop`, a terminal escalation as `crashed`, without a second M7. Old terminal-only records are not recounted.

Player totals exclude Workshop trials, automation, debug control, replay and AI companions. Pause, Home, failed reload, restore and scene changes create no landing. Statistics are written outside the tick.

### 8.7 Gear-up cause without false certainty

Store leg fractions, locks, command history, inhibit state and fault receipts. Classify as `pilot_command_observed`, `mechanical_failure_confirmed`, `incomplete_extension_observed`, `mixed_evidence` or `unknown`. A final up command does not prove intent, and a belly mark does not prove pilot error.

## 9. Audio architecture

### 9.1 Current path

Accepted-tick capture, material routing and dry hull scraping are implemented with the existing assets and players ([GP-19](../research/ground-physics/GP-19/README.md), [mechanical audio](../servo-retract-audio-implementation.md)). Contact capture still re-evaluates the stock forces read-only; the advanced solver needs a receipt adapter. A chosen pneumatic sound says nothing about installed hardware.

### 9.2 Signal-to-layer contract

| Layer | Driver and rule |
| --- | --- |
| Rolling | Load, rim speed, material, roughness. Silent when airborne; rough grass is not gravel |
| Touchdown, spin-up | Impact energy, spin mismatch and slip work. One shot per onset; foam on turf need not chirp |
| Suspension, stop | Compression rate and stop transition. Rattle only with declared looseness |
| Skid, brake | Slip power. A brake without slip need not squeal |
| Nose/tailwheel | Real strut response; no shimmy sound without that model |
| Scrape | Incremental sliding work and material pair. Foam does not sound like metal |
| Breakage | One shot per component transition ID |
| Gear motors, doors, locks | Actual actuator motion, jam and lock edge, not the pilot's command |
| Prop strike | One event drives shutdown and strike sound together |

### 9.3 Mix and bounded work

These are proposed starting values, to be tuned by listening:

- Gain may follow `sqrt(max(P_loss,0)/P_ref)`. Ground-sound pitch follows wheel or actuator rate, never airspeed.
- Material crossfades 80–150 ms, attack 20–50 ms, release 100–250 ms.
- 32 players for ground and mechanism audio together: 16 continuous, 8 transient, 4 mechanism, 4 crossfade. This reallocates today's pools; the 8-player crash pool stays separate.
- At most 256 queued cues, 64 drained per update, 250 ms lateness for texture cues. With propagation delay, lateness starts at the due time. Dropping a sound never drops physical evidence.
- A missing clip falls back to a compatible family or silence and reports once. Prefer licensed recordings to synthesis.

Rest is silent. Pause, reset, camera cuts and aircraft changes do not replay old events. Audio quality settings leave physics and accident counts unchanged.

## 10. System architecture

### 10.1 Data flow and file ownership

```mermaid
flowchart LR
  A[Aircraft and field data] --> C[FlightSession / VehicleModel]
  I[Accepted input and failures] --> C
  C --> K[Simulation tick]
  K --> S[Joint RK stage: aero, propulsion, ground, mechanisms]
  S --> M[Coupled body/wheel solve]
  M --> K
  K --> D[Commit: state, contact, damage]
  D --> O[Classification] --> T[Statistics, economics, recorder]
  D --> P[Render, audio, debug]
```

| Boundary | Extension | Restriction |
| --- | --- | --- |
| `ground_wheels.gd`, `ground_contact.gd` | Coupled wrench, shared geometry, passive traction | GP; the old law stays selectable |
| `generalized_coordinates.gd` | Shared constrained-force primitive | SF, with truck parity tests |
| `flight_session.gd` | Assembly, state layout, snapshots, damage transitions | No per-aircraft physics branches |
| `vehicle_model.gd`, `simulation.gd` | Coupled `body_derivative`; generic transactions if needed | SF; keep other vehicle contracts, no gameplay enums |
| `ground_surfaces.gd`, `ground_terrain.gd`, `environment.gd` | Typed query and adapters | GP with field, wind, helicopter and truck owners |
| `retractable_gear.gd` and mechanism bindings | Per-leg state and stage geometry | Presentation follows accepted pose |
| Hull, scenery and lake collision | Shared geometry and one arbitration owner | Keep stable IDs and damage masks |
| `aircraft_contact_contract.gd`, `aircraft_contact_events.gd` | Versioned support roles and observations | Unknown is not zero |
| `workshop/` compiler, descriptors, trial store | Capability-gated recipes | No scripts in aircraft packages |

### 10.2 Godot alternatives

Native bodies and `VehicleBody3D` are rejected: they are float32, own their state, and break replay. `custom_integrator=true` does not disable collision response. `RayCast3D` and `ShapeCast3D` cache one physics-frame result and cannot serve four stage queries. A direct-space query may back a later geometry adapter if the scalar inventory cannot represent some scenery; mind its main-thread rules, initial-overlap behavior and float32 result. Keep the aircraft out of native response layers. Pinned references are in the [source ledger](../research/ground-physics/GP-08/sources.md).

### 10.3 Stage and tick transaction

```text
stage(body, continuous, time, frozen_context):                 # pure
    mass, mechanism pose, aero, propulsion, contacts at this state
    assemble M and bias; require finite SPD
    add each normal load once; prepare tire, rolling and brake rows (brakes also in the air)
    solve bounded reactions; check grip, passivity, residual, iterations
    return derivatives, loads and bounded diagnostics

tick:
    sample inputs, failures and actuators once
    choose substeps from reach, rates and engine bounds
    integrate all states together; arbitrate swept impacts once
    accumulate impulse, work and peaks from the accepted path only
    propose component transitions; validate mass, topology, momentum and work
    commit everything together, then publish; or roll back and publish only the fault
```

Stages have no events, RNG, sound, files or damage writes. Four RK evaluations are not four impacts. Classification follows [8.5](#85-shared-accepted-event-model).

### 10.5 Debug and telemetry

Extend the debug bridge and overlays with contact points, normals, force vectors, material IDs, slip, rim speed, stroke margin, brake torque, component state, energy residual, iterations and substeps. Enabling them must not change state or events. Keep arrays, histories and vectors opt-in. Version trace layouts and `.orfl` identity together, and compare candidates by accepted tick, not render time.

## 11. Aircraft / Workshop contract

### 11.1 Where profiles live

Keep `openrc-aircraft v2` as the envelope and add versioned modules. Unknown modules fail visibly. Godot `Resource` wrappers may help the editor but are not a second authority.

| Concept | Home |
| --- | --- |
| Ground profile | Optional [ground module](../../app/physics/aircraft_ground_profile.gd): law, support roles, geometry envelope and references |
| Landing gear | Versioned `landing_gear`: topology, stable IDs, axes, paths, locks, compliance, actuator limits |
| Wheels | Proposed `openrc-wheel-profiles v2`, bound by contact ID; keep the v1 reader and names |
| Surfaces | Proposed `openrc-surfaces v2`; the field owns placement, the aircraft owns tires |
| Damage | CR-owned structural module bound to inventory |
| Ground audio | AUD profile with no physical coefficients |

### 11.2 Parameter contract

Quantities use `{value, unit, kind, source}` in SI.

| Group | Units | Checks |
| --- | --- | --- |
| Hubs, features | m, authored `[aft, right, up]`, converted once to FRD | Finite, unique, bound to the model manifest |
| Axes | Unit vectors | Orthogonal, with sign fixtures for left, right and reverse |
| Wheel | Radius, width (m); inertia (kg·m²) | Positive; owned once by inventory. No width means the thin-wheel limit |
| Suspension | N/m, N·s/m, m | Monotone potential, nonnegative loss, finite travel, no dependence on dt |
| Tire, rolling | μ, `C_rr` or N·m, force slope N/(m/s) | Nonnegative loss in both directions; radius not applied twice |
| Brake | N·m limit, response, mapping | Absent means zero |
| Steering, caster | rad/rad, rad, rad/s; optional trail, inertia, stiffness, damping | Fixed, linked, free and locked are distinct |
| Retract, door | q, rates, path, lock capacity | Partial geometry still collides |
| Exposure | C_D A (m²) or coefficient with S; force point | No double counting |
| Damage | N, N·m, Pa, J, J/m² | Evidence per mode and valid geometry/mass after failure |
| Limits | Contacts, iterations, substeps | Reject above the qualified cap; never drop contacts |

Launch validation covers support, equilibrium, prop/door/belly clearance, inertia, brake and steering roles, mechanism paths, materials and rate limits. Skid and no-gear laws replace the three-wheel rule explicitly.

### 11.3 Compatibility and migration

1. Freeze stock bytes, registry, solver identities and baseline tapes. Old logs keep their exact law or are unavailable; never reinterpret rim-state bytes.
2. Register the law through the schema generators, with AS.
3. Build an adapter from current gear and wheel data with no numerical change. Stable IDs become the key; wheel names stay.
4. Migrate one tricycle, one taildragger, one retractable tricycle and one retractable taildragger, then the whole catalog.
5. Any law, geometry or threshold change gets a new identity.
6. Exactly one law writes contact loads. Missing required data blocks launch with a clear message.

### 11.4 Workshop and reload

Offer validated presets first and numeric fields with provenance second. Compile a detached candidate, recompute mass and arms, run start checks, then allow a trial. `_inherit_wheel_model` already scales wheels; independent edits must not be scaled again. Do not infer strength or radius from node names. Saved builds are immutable revisions.

Physical changes need a new trial or a transactional restart with a new generation. A failed reload changes nothing. Never swap springs, inertia or damage profiles mid-contact. Presentation changes can rebind without touching physical hashes.

## 12. Phased implementation roadmap

### 12.1 Order

```mermaid
flowchart LR
  G08[GP-08 Baseline] --> G09[GP-09 Wheels]
  G08 --> G10[GP-10 Geometry]
  G08 --> G14[GP-14 Events]
  G09 --> G11[GP-11 Suspension]
  G10 --> G11
  G09 --> G12[GP-12 Traction]
  G10 --> G12
  G09 --> G13[GP-13 Mechanisms]
  G10 --> G13
  G11 --> G15[GP-15 Aero]
  G13 --> G15
  G11 --> G16[GP-16 Structure]
  G14 --> G16
  G13 --> G17[GP-17 Failure]
  G16 --> G17 --> G18[GP-18 Detachment]
  G10 --> G19[GP-19 Audio]
  G14 --> G19
  G12 --> G20[GP-20 Authoring]
  G13 --> G20
  G16 --> G20
  G12 --> G21[GP-21 Optional]
  G15 --> G22[GP-22 Qualification]
  G18 --> G22
  G19 --> G22
  G20 --> G22 --> G23[GP-23 Rollout]
```

Complete GP-10 round contact and GP-09 moving-axis, inventory and shaft work before moving stock aircraft to GP-11/12. Accident classification and audio can proceed before calibrated strength exists. GP-21 joins GP-22 only if enabled. Keep each change small, versioned and backed by a dated record.

### 12.2 P0 — core correctness and lifecycle

| Step | Remaining change | Gate |
| --- | --- | --- |
| GP-08 | Full scenario/fleet inventory, callback order, state layouts, counts and host budgets | Isolated snapshot, exact replay where supported, known failures listed |
| GP-09 | Moving-axis and hub mass, bias and actuator work; stock inertia partition; replay identity | Independent energy/momentum oracle with body rates, airborne brake, reverse spin, rollback, no double torque, old logs handled |
| GP-10 | Move hull, prop, wheels and audio to typed samples | Slope and curvature derivatives, virtual work, per-wheel edges, hull/prop agreement, legacy parity |
| GP-14 | Richer observations, archive, technical-route adapters | All ten event types; bounce and touch-and-go limits; 100 scrape ticks give one incident; escalation adds no M7; failed reset changes nothing |

**Exit:** one force path, unchanged airborne behavior outside a justified correction, and survivable accidents never routed through `_crash` just to be counted.

### 12.3 P1 — realistic support and flight transitions

**Found defect: runway start idle stage (GP-09/10 support solver).** `--start=runway` could refuse with `idle support pose unresolved: bounded line search found no feasible descent step`, for example the Stik in a 2 m/s wind. A capacity-cap retry (2026-12-17) and a friction-sharing fallback (2026-12-18) now run only after the original solve refuses. The earlier starts keep their results, and the Stik family's crosswind and 2 m/s cases start and stay parked. Still refused: sharing above 90 % of a contact's capacity, holds weaker than the idle pull, and gear below the solver's 0.1 m length floor. The Mega Stick forward sweep refuses in the two densest-air presets listed in [fleet.gd](../../research/native-kernel/fleet.gd). [Diagnosis, bound and remaining design](../research/fixed-wing-unification/FWU-runway-idle-stage.md).

| Step | Change | Gate |
| --- | --- | --- |
| GP-11 | Fit sag, then compression and rebound; bind stops, travel and yield separately | Static split, independent drop oscillator, phase/refinement sweep, energy ledger, mass/CG sweeps with uncertainty |
| GP-12 | Round contact, rolling/bearing/traction split, stopped wheel, airborne and independent brakes, real linkage | Cone, passivity and KKT checks; coast, hold, reverse and combined braking; no hardware means zero; steering needs load; tricycle transfer and taildragger yaw moments |
| GP-13 | Per-leg actuator, lock and path; doors; intermediate contact | Reversal, asymmetry and jam; full geometry sweeps; same endpoint drag; accounted actuator work; exact restore |
| GP-15 | Gear/flap state in trim, door and partial drag, local clearance, consistent tail flow ([section 7](#7-aerodynamic-coupling)) | Drag and trim signs, asymmetric yaw, crosswind, continuous loads through rotation, bounce and go-around; disabled modules unchanged |

**Exit:** a tricycle and a taildragger taxi, unload, lift off, land, bounce and settle by force balance. A hard drop may reach the stop without being called a fracture.

### 12.4 P2 — meaningful damage, complete feedback and authoring

| Step | Change | Gate |
| --- | --- | --- |
| GP-16 | Component IDs, local load and work channels, material evidence, located peaks | Shared budget ≤ accepted work, probe-count invariance, no damage from rejected stages, unknown strength never breaks |
| GP-17 | Bending, broken lock and leg response; belly, tip and door contact; prop, shaft and stopped/coasting blade cover | Gentle gear-up survives with one crash; weak gear collapses and strong gear survives the same bounded case; mass acts through loads; explicit continuation limit |
| GP-18 | Start with a wheel, door or accessory, then control and wing parts | Conserved momentum and energy budget, deterministic order, no repeated detach, bounded debris |
| GP-19 | Solver receipts, slip, suspension and damage layers, fleet and native coverage | Between-frame events kept, silence at rest, bounded pools, [13.5](#135-audio-visual-and-human-acceptance) |
| GP-20 | Capability-gated presets, skid/no-gear/no-propulsion routes | Fleet and variants compile in one pipeline, bad candidates reject atomically, fresh clone and export work |

**Exit:** damage changes physics and stays controllable where plausible. Contact, accident, audio and economics share the same evidence.

### 12.5 P3 — advanced realism and release qualification

| Step | Change | Gate |
| --- | --- | --- |
| GP-21 | Caster trail, unsprung modes, finite patch, grass ploughing or soil, each optional | Independent measurements, passive energy, bounded state, benefit within budget |
| GP-22 | Section 13 on a frozen snapshot | Every scenario run, uncertainty recorded, target hardware within budget |
| GP-23 | One tricycle and one taildragger, then retract and no-gear routes; retire duplicate paths after data and logs migrate | Fresh clone, export, upgrade and restore pass; supported and experimental modes documented |

If hardware data stays unavailable, ship a labeled estimate after numerical acceptance. If the solver is too slow, cut allocations and repeated queries and factor once per stage; do not disable forces by speed.

## 13. Verification plan

### 13.1 Evidence classes

Label each result as analytic check, numerical convergence, calibration, held-out physical validation, workflow or target-host performance. Reproducing the current code does not prove its physics. Freeze a snapshot for each campaign, follow the [flight-log workflow](../FLIGHT-LOGGING.md) and the [physics tools](../tools/physics.md), and assert the scenario names and counts that ran.

### 13.2 Quantitative numerical gates

Proposed tolerances, to be frozen with fixture scales before use. Normalize by a declared scale with a nonzero floor.

| Check | Criterion |
| --- | --- |
| Units, signs, virtual work | Residual ≤`1e-10`; exact zero for disabled modules, absent hardware and traction at N=0; both directions |
| Coupled matrix | Independent dense assembly ≤`1e-10`; reject nonfinite, nonsymmetric, non-SPD or unsupported couplings |
| Dissipation | Power ≤`1e-10` of scale with only dissipative elements active; friction inside its bound |
| Conservation | Energy and momentum ≤`1e-6` over 10 s; report maximum drift |
| Static support | Force ≤`1e-6 mg`, moment ≤`1e-6 mg·wheelbase`, no negative reactions. Existing Stik gates stay: ≤`1e-3 N/N·m`, <`1e-4` speed/rate after 6 s, <`1e-6 J` energy gain per tick |
| Refinement | 240/480/960 Hz at touch phases 0, ¼, ½, ¾: peak load, stroke, rebound and stop within 2 %, finer pair 1 %. Floors 0.1 mm, 1 mm, 0.01 m/s. Same failure class outside threshold uncertainty |
| Whole flight | Keep the landing bands (0.25 m, 0.05 m/s, 0.5 m, 0.5 s, 5 mm) and takeoff bands (0.5 %, 3 %, 0.2 %). Do not widen them automatically |
| Transaction and replay | Byte-exact where promised; a rejected tick restores every state and counter and publishes nothing |
| Physical realism | Uncertainty and tolerance declared first; at least one held-out load, drop, speed and surface per mechanism |

Report iteration or substep saturation as a failure.

### 13.3 Scenario matrix

| Scenario | Decisive checks | Existing tests to extend |
| --- | --- | --- |
| Geometry and materials | Slopes, curvature, camber, one wheel across an edge, hull/prop/wheel at one point | `test_ground_physics`, `test_ground_surfaces`, `test_ground_terrain`, `test_gear_visual_contacts` |
| Wheel dynamics | [4.4](#44-wheel-rotation-inertia-and-generalized-energy) fixture, free spin, airborne brake, moving axle, live fuel | `test_wheel_session`, `test_sf_generalized_coordinates` |
| Taxi, coast, hold | 2/5/10 m/s both ways, slope, zero grip, no brake, differential brake | `test_ground_stiction`, `test_controller_ground` |
| Tricycle, taildragger | Load transfer, steering loss, ground loop, nose-over, prop clearance | `test_takeoff_roll`, `test_p51_ground`, `test_timber_ground` |
| Lift transfer and landings | Rejected takeoff, go-around, sink/pitch/roll/spin/mass sweeps, bounce | `test_landing_maneuver`, `test_landing_variations`, `test_ground_contact`, `test_sf_contact_substeps` |
| Retracts | Partial positions, reversal, one jammed leg, asymmetric drag | `test_retractable_gear`, `test_p51_retracts` |
| Belly, skid, no gear | Gear-up slide and reflight; intended belly landing; glider | Hull and session tests |
| Prop, tip, accessories | Spinning, coasting and stopped prop; scrapes; attachments | `test_airframe_contacts`, `test_soft_contacts` |
| Collapse, detachment | Leg then belly, simultaneous failures, full debris slots | New CR fixtures |
| Arbitration | Terrain with scenery, lake edge, several probes on one obstacle | `test_lake_ground_contact` |
| Events, lifecycle | Spawn, balloon, second incident, reload or focus loss mid-contact, faults at every stage | Detector, reset and store tests |
| Workshop, other vehicles | Scale extremes, missing data, old recipes; helicopter, truck and quad unchanged | Workshop and SF suites |

`test_ground_stage_queries` is a parity oracle for the old law and lacks Extra and F4U. Extend it for refactors; do not overwrite it to pass a new model.

### 13.4 Bounce and heavy-aircraft campaign

Record touch, peak, release, apex and recontact times; point speeds; per-leg loads; stroke, permanent set and every work channel. Keep peaks across substeps.

1. **Isolated rebound:** no aero, varied damping and drop phase, compared with an independent solution.
2. **Aerodynamic bounce:** aero off, power off, powered, from the same start.
3. **Same gear, more mass:** in the linear mode sag grows with m, and frequency and damping ratio fall as `1/sqrt(m)`. Coupled peak loads need not be monotonic.
4. **Heavier aircraft, better gear:** scaling k and c with mass keeps simple-mode behavior; strength and travel still need evidence.
5. **Asymmetric landing:** find the first overloaded leg from its own load history, at full and reserve fuel and high CG.
6. **Bottoming to collapse:** below stop, stop, yield and failure as separate cases, then belly support in one episode with no freeze or repositioning.
7. **Failure timing:** sweep around thresholds at every rate and inject a rollback at the failure.

Prefer static and nondestructive tests. Validated bounce does not validate fracture.

### 13.5 Audio, visual and human acceptance

- Audio: render rates 30/60/144 Hz, a 600 ms stall, pause and step; 100 load/reset/switch cycles, a 125 s capture and a 10 min soak. No growth, repeats or stale sounds. Physical events survive dropped audio.
- Native output on each release platform, Windows WASAPI first: true peak ≤−1 dBTP, no clipping or underrun. Check licenses, fallback and export, and listen to real references.
- At 1080p, review crosswind taxi, rotation, derotation, tail raising, both taildragger landings, rebound, grass edge, collapse and gear-up rollout. Compare drawn and physical contact. Record pilot, aircraft and disagreements; preference cannot override conservation.

### 13.6 Performance and quality settings

Targets: whole tick 500 µs, with historical goals of 75 µs for contact and 150 µs for added ground work inside it. [GP-05](../research/ground-physics/GP-05/README.md) missed some of these on older software. Proposed per-tick limits, to agree on the target host: median ≤500 µs, p95 ≤750 µs, p99 ≤1000 µs. Report individual ticks beside the [Gate P](../../ROADMAP.md#execution-order-and-release-gates) batch metric.

Proposed 1080p frame limits: p95 ≤18 ms, p99 ≤25 ms, simulation/wall time 0.99–1.01. Investigate repeated frames over 50 ms and any unexplained hitch over 100 ms. Run three alternating pairs, 10 s warm-up and 60 s measured, on an idle host. Audio observer: p95 ≤0.25 ms, p99 ≤0.5 ms.

Quality settings may cut voices, debris lifetime, effects and debug detail, or select another qualified law before a session. They cannot drop contacts, change coefficients with frame rate or remove mass. Set contact, feature, body, iteration and substep caps from measured stock maxima in GP-08/22.

## 14. Decisions, risks and open questions

### 14.1 Selected decisions

| Decision | Reason | Revisit when |
| --- | --- | --- |
| Custom float64 kernel, no native Godot body | One authority, exact replay | A separately authorized kernel migration |
| Continuous compliance, constrained tangent forces | Springs produce bounce with existing callbacks | GP-22 fails with measured hardware |
| Relative-spin coupled inertia | The additive correction creates energy | Independent oracle disagrees |
| Point contact → round → finite width | Stepwise and versioned | Measured patch behavior needs it |
| Accepted work decides damage | Severity, sound and price are not physics | Measured component data |
| `CRASH` per accident, M7 once per generation | Keeps the existing statistic's meaning | Product asks for a separate total |
| No bounce suppression, no fixed restitution | Bounce follows from forces | Refinement shows a numerical bounce |
| Hardware-specific failure | Mass alone is not a fracture switch | New strength data |
| Per-leg mechanics with a common command | Support cannot depend on `q=1` | Evidence justifies a simpler linked gear |
| v2 quantities stay authoritative | One contract for loader and editor | AS contract evolution |
| Reuse audio pools | Bounded and tested | Native measurements |
| Unknown strength stays unknown | Avoids invented thresholds | Sourced estimate with uncertainty |

### 14.2 Main risks

| Risk | Control |
| --- | --- |
| Wrong inertia, moment transfer or moving-axis work (energy creation) | Independent energy and SPD checks; GP-09/13 |
| Two owners for one load or drag | Force ledger, exclusive laws, clean baseline; GP-09/10/15 |
| Side effects in stages, partial rollback | Pure stages, one transaction; GP-08/14/16 |
| Stiffness beyond the integrator | Coupled rate guards, swept reach, explicit refusal; GP-11/22 |
| Probe count changes strength; gap and normal disagree | Shared geometry and patch budget; GP-10/16 |
| Reference tests hide a wrong new law | Independent oracles and declared identity; GP-08/09 |
| Detachment corrupts mass or resources | Prevalidated partitions; GP-18 |
| Reload changes stored energy or wipes damage | New trial and identity pins; GP-20 |
| Other tracks change shared files | Re-read current source and owners before each step |

### 14.3 Open questions

1. **Physical data (aircraft, GP):** real tires, deflection, damping, travel and leg strength per aircraft.
2. **Inertia partition (AS, GP):** does each generated tensor include axial wheel inertia, and which mass owns it? Bound the estimate if the source cannot tell.
3. **Moving mechanisms (GP, SF):** prescribed motion with work accounting, or a bounded inertia approximation.
4. **Failure timing and topology (CR, SF):** fixed slots with masks first; located fracture if tick-boundary uncertainty fails refinement.
5. **Host and caps (performance):** supported hardware, settings and maximum contacts and bodies.
6. **Shared services (UI-FS, AUD):** reconcile current modules before further GP-14/19 edits.
