# 5-inch FPV racing drone: simulation integration plan

**Revised:** 2026-10-21; **status and remediation updated 2026-11-16.** **Status:** an EXPERIMENTAL software slice of M1–M3 is implemented: closed-loop free flight in the app and a local three-lap gate race, on estimated data. [§15](#15-implementation-status-2026-11-11) owns delivered step status and supersedes the historical "open" markers in §10; [§16](#16-audit-remediation-programme-2026-11-16) owns current repair priorities and acceptance. Implemented does not mean audit findings are closed. Physical, pilot, target-host and CI gates remain open. The [FPV handoff pack](../../FPV/00_START_HERE.md) (2026-11-11) holds the detailed contracts this implementation followed.

**Owner / IDs:** drone track, DR-00…41, under main-line acceptance; existing IDs are retained. **Evidence:** [2026-10-21 investigation](../research/drone-racing/DR-01/refresh-2026-10-21.md), [original source survey](../research/drone-racing/DR-01/README.md), [implemented foundation](../research/drone-racing/DR-04a/README.md). The original survey remains dated research, not the current implementation specification.

[FPV forest flight and contact](#22-fpv-forest-flight-and-contact) covers DR-24 forest contact in Club Field free flight and local racing.

[AIRMODE comparison and proposal](drone-airmode.md) connects rate-profile setup, the F50 thrust check, flight analysis and sector practice to the existing DR steps.

## 1. Outcome and delivery boundaries

Add one identified **5-inch-class, fixed-pitch electric quad-X racer**: select it on Home, start disarmed on a qualified pad, arm at low throttle, fly Acro through an onboard FPV camera, land/disarm and reset. Include optional Angle training, radio/gamepad input, adjustable rates/camera tilt, four visible rotors and flight logging. Add gate racing after free flight works.

| Milestone | Deliverable | Release gate |
| --- | --- | --- |
| M1 — headless flight | Strict data, sampled controller, dedicated session, arm/disarm from a test action tape and exact replay on the simple plant | Laboratory only; DR-02/03, 06/07, 09a, 10/11/13, 16/17; device bindings follow in DR-14 |
| M2 — experimental FPV free flight | Race configuration, shared pack/bus and motor response, pad/contact/crash lifecycle, downloaded visual, FPV, input/settings, minimal OSD/audio | DR-05, 08/09/12, 14/15, 18…22, 29…31, 35, 36a/37; software/usability gates in §11 |
| M3 — local gate racing | One track, swept gate checks, timer, invalid laps, deterministic results and pad respawn | DR-23…26, 32, 36b; M2 gates remain passing |
| M4 — fidelity qualification | Advanced rotor laws, held-out data comparison and measured selected-build response | DR-04, 38…40; promote only supported regimes |

M2 is **EXPERIMENTAL**, with explicit aerodynamic limits. Racing geometry does not establish accurate high-speed handling. M4 can run alongside product work, but M1–M3 grant no claim of validated propwash, VRS, exact Betaflight behavior or physical realism. Data from another quad does not validate this build.

Deferred: multiplayer, online rankings, GPS rescue/autopilots, whoops, 7-inch vehicles, track editor, structural damage, thermal fidelity and RF/video simulation. Horizon mode, ghosts, extra tracks, night effects and elaborate particles are not first-flight dependencies.

## 2. Repository baseline and ownership

Inspected at `22396c6e` on 2026-10-21. The checked native Godot runner reproduced **15 checks, 0 failed** for the existing multirotor test. This establishes those software checks only.

| Existing seam | Reuse / required change |
| --- | --- |
| [VehicleModel](../../app/sim/vehicle_model.gd), [Simulation](../../app/sim/simulation.gd) | Shared float64 kernel, 240 Hz outer ticks, joint RK4 stages, state transactions/checkpoints. No drone-specific kernel branch. |
| [Plant](../../app/physics/multirotor/plant.gd), [rotor](../../app/physics/multirotor/rotor.gd), [powertrain](../../app/physics/multirotor/powertrain.gd), [airframe](../../app/physics/multirotor/airframe.gd) | Four quadratic rotors, first-order speeds, drag, rotor momentum and raw duty inputs exist. No controller, disarm state or battery. Keep this law as a reference. |
| [Kernel test](../../app/tests/test_dr_multirotor_kernel.gd) | Hover, signs, inertial yaw, drag passivity, wind and replay checks exist; add independent conservation, configuration and failed-tick tests. |
| [Helicopter session](../../app/sim/helicopter_flight_session.gd), [activity](../../app/helicopter_main.gd) | Precedent for a specialized session installing a model. Reuse contracts/helpers; do not copy the whole activity or branch fixed-wing FlightSession. |
| [Electric motor](../../app/physics/electric_motor.gd), [supply](../../app/physics/electric_supply.gd), [battery plan](battery-realism.md) | Reuse supported equations through a four-load adapter with one bus and one pack state; coordinate EL/BAT. |
| [Shared inflow](../../app/physics/rotorcraft/inflow.gd) | HELI owns the law. DR needs a qualified small-prop consumer; helicopter source agreement is not racing-propwash validation. |
| [Input](../../app/input/rc_input.gd), [commands](../../app/input/commands.gd) | Reuse device ownership/calibration/holds. Add drone action semantics; airplane servo shaping is not a rate controller. |
| [Catalog](../../app/app_state/aircraft_catalog.gd), [shell](../../app/app_root.gd), [landscapes](../../app/landscapes/catalog.gd) | Explicit multirotor route, capability-based availability and selected field geometry. Do not classify the quad as a helicopter. |
| [Camera rig](../../app/render/camera/camera_rig.gd) / [CAM plan](camera-views.md) | At this baseline, pilot/chase/orbit/close-up existed and FPV was planned. The quad now has its own FPV camera/OSD; [Universal FPV](universal-fpv.md) owns current stock mounts across families. |
| [Flight logging](../FLIGHT-LOGGING.md) | `.orfl` currently serves fixed-wing sessions. A multirotor adapter/envelope is a DR-17 gate, not an existing capability. |

DR owns `app/physics/multirotor/`, proposed `app/physics/multirotor_data.gd`, `app/sim/multirotor_flight_session.gd`, `app/multirotor_main.gd`, multirotor schema/generated data, its model adapter/assets, `app/sim/race/`, track data/visuals, focused drone/race tests, `research/drone-racing/` and evidence. Retain existing `test_dr_*` names; use established `test_mr_*`/`test_race_*` patterns for their steps.

SF/main physics owns contracts/kernel review; EL/BAT owns energy; HELI owns inflow; AS owns shared authoring helpers; GP/CR owns contact/crash; UI/input owns catalog/profiles/actions; CAM/HUD/AUD owns presentation; LU/SC owns field collision. Check [ownership](../TRACKS.md) and `git status` before editing. Serialize shared-file integration and preserve airplane, helicopter and truck regression gates.

## 3. Reference build, assets and provenance

Keep three identities separate:

1. **Laboratory fixture:** `Plant.research_quad()` remains a software fixture, never a catalog aircraft. Its 152 mm motor diagonal implies adjacent spacing `152 / sqrt(2) = 107.48 mm`, below a 127 mm prop diameter. It mixes borrowed/estimated values and cannot become a physical 5-inch configuration unchanged.
2. **Research comparison:** reproduce one exact NeuroBEM/Agilicious configuration. Reconcile differing masses, motor fits and frames; do not combine parameter rows from different aircraft into a supposedly identified quad.
3. **Product build:** proposed ID `openrc-fpv5`, named **FPV 5-inch · Experimental** until the assembly is fixed. Use a downloaded racing frame, 5.0-inch props (127 mm; any 5.1-inch variant is explicitly 129.54 mm), matched motor/prop/voltage data and inventory-derived CG/inertia. A 6S/2207-class candidate is a planning direction, not an accepted configuration. Record all-up mass including battery; do not tune toward a guessed thrust-to-weight ratio.

**Reuse before authoring.** First candidate: [OpenRacer frame/canopy CAD](https://github.com/OpenRacer/OpenRacer), whose repository identifies a 5-inch configuration and GPL-3.0 license. Audit selected files and license obligations, pin a commit, retain source/attribution and make a reproducible CAD-to-GLB adapter. This is a frame asset, not a complete measured drone. A complete CC BY-SA visual and CC BY component alternatives are in the [asset shortlist](../research/drone-racing/DR-01/refresh-2026-10-21.md#asset-and-data-intake). Verify actual archives and constituent licenses before bundling. Do not create a procedural replacement for a suitable free download; missing parts remain an intake task.

[Five33 LightSwitch V2](https://flyfive33.com/pages/lightswitch-v2) is an official 5-inch racing-frame reference, not permission to redistribute its design. [T-Motor F60 PRO V](https://store.tmotor.com/product/f60prov-fpv-motor.html) supplies a 1750 KV/6S candidate with named-prop static bench data; those results do not establish torque, transient response or forward-flight behavior. Select compatible parts together in DR-02, rather than mixing convenient test rows.

Each asset/data manifest records URL, author, date, immutable version/SHA-256, license, modifications, units/axes and redistribution decision. Import checks hub positions, prop/prop and prop/frame clearance, camera mount and scale. Geometry does not establish material mass or inertia. Preserve existing aircraft node names; give the new adapter four stable rotor IDs rather than a fake one-prop alias that hides multiplicity.

## 4. Physics architecture

### 4.1 Fidelity ladder

| Level | Model | Evidence / limits |
| --- | --- | --- |
| Existing laboratory law | Quadratic thrust/torque, linear rotor drag, quadratic body drag, first-order motors | Known-answer reference; constant coefficients omit axial inflow and interactions. |
| Experimental product law | Sourced configuration, four-motor pack coupling, qualified motor response and sampled controller on the transparent load baseline | M2 software gates; estimates visible. No descent/propwash or racing-envelope validation claim. |
| Advanced law | Prop-specific blade loads, in-plane force/hub moment and qualified HELI inflow/ground effect | Separate law identity, domain, refinement and held-out benefit before activation. |
| Selected-build validation | Bench characterization and independent flight observations | Physical acceptance only for supported hardware, environment and maneuvers. |

Thrust alone cannot identify shaft torque, blade drag, radial geometry or unsteady wake. UIUC measured small-prop data does not cover every racing-RPM configuration. Faessler's identified drag is a whole-vehicle 6-inch prior, not measured per-rotor coefficients for this build. See [source corrections](../research/drone-racing/DR-01/refresh-2026-10-21.md#physics-and-controller-evidence).

### 4.2 Frames and rotor signs

Use NED world / FRD body and float64 scalars or `PackedFloat64Array`. Rendering converts at `render/frames.gd`. Store rotor speed in **rad/s**, as the current plant does; convert to RPM only for telemetry. Define `a = (0,0,-1)` as thrust axis, `s_i = +1` as CCW viewed from above, and hub `r_i` from the CG. Convert asset coordinates once at import.

Pin current quad-X numbering: 1 rear-right, 2 front-right, 3 rear-left, 4 front-left; spin is explicit data. More right-pair thrust rolls left; more front-pair thrust pitches nose-up; accelerating the CCW pair gives positive FRD yaw. Test individual motors and each admitted spin arrangement.

### 4.3 Aerodynamic loads

Every RK stage uses that stage's body, rotor speeds and environment:

```text
v_rel,i = v_body - R_world_to_body * wind_at_hub + omega_body × r_i
F_i     = T_i * a + H_i
tau_i   = r_i × F_i - s_i * Q_i * a + hub_moment_i
F_body,k = -0.5 * rho * CdA_k * v_rel,k * abs(v_rel,k)
```

Use the existing environment contract; uniform wind support does not imply resolved spatial gusts. Avoid double-counting body/rotor drag. Check passive drag work and Galilean/frame covariance.

HELI inflow is a later qualified consumer, not a first-flight blocker. Its isolated mean-inflow/VRS law cannot alone reproduce turbulent multicopter propwash oscillations. Qualify descent, oblique flow, stop, terrain orientation and clearance, including the documented C/M branch seams. Choose steady/dynamic inflow by model/data and timestep evidence; no guessed smoothing, noise shake or second ground-effect multiplier. Rotor/frame wake interaction remains a gap unless separately identified.

### 4.4 Four motors and one battery

All motors share **one stage-local bus voltage** and **one** pack's charge/energy state. Never solve four independent full packs. Keep motor, ESC and pack losses distinct and test power/energy closure.

DR-05 selects one coherent motor law: back-EMF/resistance/torque/inertia with load torque, or an empirical command/voltage-to-speed map and spin-up/down response with explicit energy-accounting limits. M2 may use public static-map fits and explicitly borrowed/estimated transient, torque and pack parameters, with uncertainty/sensitivity checks and energy closure. Missing selected-build measurements remain DR-40 gates, not hidden requirements for experimental flight. Do not stack an arbitrary first-order lag onto an already identified electromechanical response. The laboratory gains are not transferable: tune/qualify M2 control only after the product powertrain and pack are fixed.

Active braking, reverse rotation, bidirectional DShot telemetry and regeneration are different features. Do not assume braking returns current to the pack or DShot equals bridge duty. Start with supported motoring and a declared braking policy; enable signed pack current only with evidence, charging/overvoltage bounds and energy tests. This replaces the old mandatory `synchronous` ESC assumption.

Disarm means zero drive independently of armed idle; residual RPM decays under the chosen law. Current `Powertrain.duty()` always clamps to idle and is insufficient. Handle pack depletion and four rotor stops atomically, including simultaneous events. Post-step negative-speed clamping cannot repair invalid RK stages.

### 4.5 Mass, equilibrium and ground support

Derive mass, CG and positive-definite inertia from a sourced inventory, with an explicit motor-bell/prop inertia convention. Electric discharge changes energy, not modeled vehicle mass. Solve hover force/moment balance with individual arms/loads; the symmetric quadratic formula is only a known-answer case.

Start disarmed on a qualified flat pad with solved support equilibrium. Reuse isotropic contact kernels with GP/HELI where suitable. Test static support, friction, tip-over, touchdown, armed idle without unwanted lift-off and low-SOC takeoff. Sloped-pad starts are a later capability.

### 4.6 Rotor momentum and body coupling

For locked-rotor inertia `I_locked` and relative rotor momentum `h = sum(s_i J_i Ω_i a)`:

```text
I_locked * alpha = tau_external - omega_body × (I_locked * omega_body + h) - h_dot_relative
J_i * Ω_dot_i    = Q_motor_i - Q_aero_i - s_i * J_i * dot(alpha, a)
```

External torque includes prop aerodynamic reaction and thrust-arm moments. Motor torque is internal: do not add it again as an external torque. Solve relative shaft/body acceleration together; count `-h_dot_relative` exactly once across rotor evaluator and rigid-body kernel. Check steady yaw, zero-load angular-momentum conservation, motor work and nonzero body acceleration independently. The current inertial-yaw sign check is not a conservation proof.

### 4.7 Controller and timestep

Use simulator-owned Acro rate PID, explicit feed-forward/filter choices, anti-windup and bounded allocation with airmode. Angle is a bounded attitude-to-rate outer loop. Acro center sticks request zero angular rate, not level attitude. Airmode preserves low-throttle correction, subject to idle/output/voltage authority. [Betaflight mode semantics](https://betaflight.com/docs/wiki/guides/current/Modes).

Start at **240 Hz**. Import versioned Actual/Betaflight rate curves and explicitly supported throttle-curve fields. Reject unsupported curve types; report ignored PID/filter/motor-setting lines. Match full curves, not only endpoints. Do not silently import motor limits or claim Betaflight equivalence. Firmware code is GPL; independently implement documented behavior/math, or review applicable obligations before reuse. Any external firmware/SITL comparator is separately licensed and pinned.

A 240 Hz controller cannot represent filters above 120 Hz; a one-tick delay is not an equivalent filter. Use valid discrete filters, declare delay and test anti-windup/saturation recovery. Pin gains, sample rate, filter coefficients, scheduling and curve version into identity.

Separate (1) plant h/h2/h4 refinement with controller samples held at the same physical times, and (2) controller sample-rate/phase comparison against a higher-rate reference with a refined plant. Existing `substeps` refine the plant only. Repeated control on stale feedback is not a high-rate closed loop. If 240 Hz fails DR-21, stop promotion and qualify a generic sampled-event design with SF; do not change the global tick or run control in render callbacks.

## 5. Data contract

Create sibling `openrc-multirotor v1`, sharing v2 quantity/provenance rules, not airplane wing/tail/trim requirements. Blocks: identity/capabilities, inventory/balance, four hubs/axes/spins/props, rotor law/domain, motor/ESC, one battery, controller/rates, supports/hull, camera and starts. Physical quantities carry `{value, unit, kind, source}` with measured/borrowed/derived/estimated distinctions.

Reject unknown keys, nonfinite/wrong-unit values, missing/repeated motors, invalid axes/spins, nonpositive inertia, overlapping coplanar props, prop/frame intersections, inconsistent CG/inertia, unreachable hover, invalid idle/output bounds, controller timing or operation outside the declared model domain. Estimates can be explicitly accepted; missing data cannot become silent defaults.

Generate schema/data from source tables via `research/drone-racing/<build>/derive.py --check`; never hand-edit generated JSON. Pin exact source bytes, normalized law/config, geometry and control profile. `openrc-rates v1` is separate from powertrain configuration; track schema/rule identity is separate again.

## 6. Session integration and transactions

```text
Home / direct route -> validated drone + field + rates -> MultirotorFlightSession
  -> sampled pilot actions / controller -> VehicleModel -> existing Simulation
  -> accepted telemetry/events -> recorder, FPV, audio, OSD, optional race director
```

Add a dedicated session/activity. Any kernel extension must be generic, opt-in and preserve existing callback behavior exactly.

**Resolve control feedback before DR-07.** `pre_tick(aux, inputs, dt)` has no body-rate argument; `Plant.duties` lives outside kernel rollback. Preferred design: an opt-in body-aware sampled callback reads a detached accepted start-of-tick state and returns persistent controller memory/outputs into checkpointed arrays. Current `stage(body, continuous, t)` also receives no aux snapshot: DR-16a must define a generic opt-in stage signature/context carrying the candidate sampled snapshot, with legacy dispatch unchanged. Stages must receive that output without hidden mutable authority. Specify feedback, stage access and rollback together. A session-owned transaction is acceptable only if it proves the same atomicity. Never mutate PID state in RK evaluation.

| State class | Contents |
| --- | --- |
| Body | Existing 13 float64 values |
| Continuous | Four rotor speeds; accepted battery states; contact/inflow state only when selected laws require it |
| Sampled | Controller integrals/filters/previous samples, motor commands, declared input-delay/scheduler state |
| Discrete | Arm/mode/failsafe/crash, source and event lifecycle |
| Session envelope | Vehicle/rates/law/backend/environment/field identities, tick policy, pending actions and kernel checkpoint |
| Race envelope | Track/rule identity, previous crossing state, start clock, next gate/laps/penalties and staging RNG if present |

Validate the full restore envelope before replacement. Failed tick/reload/restore must preserve controller state, cached commands, environment RNG, recorder cursor and race state. Inject failure after sampling, in k2/k4, at events and restore. Holds freeze controller/pack/race clocks and delay history.

SF-04b: a `step_policy` owns the whole tick and cannot also request kernel contact substeps; the generic locator can evaluate beyond zero. DR-09/16 must choose one compatible policy for contact stiffness, four rotor stops and pack depletion, including coincident events. Reuse current protocols before extending them.

DR-17 adds a versioned multirotor session adapter to the bounded, read-only recording/replay workflow. Until then `.orfl` commands do not support this vehicle. Record the sampled **pilot command tape**, switch events, FC/filter state, requested/achieved motor commands, RPM, voltage/current/SOC and full identities. Exact replay restores the full state and reruns the FC. A controller candidate must also rerun its FC from pilot commands; replaying baseline motor duties would bypass the change. Preserve a complete baseline, verify exact replay, then compare one candidate on the same physical tick/input tape. Inspect `complete` and `solver_changed`; retain CSV/markers/reports with the owning evidence and use existing free plotting tools.

## 7. Input and lifecycle

Map calibrated roll/pitch/yaw/throttle once; bypass airplane throws and duplicate expo. Radio throttle is absolute 0…1. Centered gamepad/keyboard throttle uses an explicit policy visible in setup and frozen through holds. Reuse current input ownership, profiles, actions/AUX and calibration infrastructure.

Arming requires valid input, low throttle and a new explicit request. Test high arm switch at launch, bounce, mode transitions, focus/device loss, reconnect, pause/resume and reset. Airmode never overrides disarm. Normal device loss follows established hold/rearm semantics; simulated failsafe-drop is a deliberate exercise, not a hidden crash policy. Audit key/action conflicts. Radio defaults to Acro; offer visible Angle training for gamepad/keyboard without claiming keyboard Acro is impossible.

## 8. Racing after free flight

Start with one data-defined course on a qualified field: pads, ordered gates, poses/dimensions, solid proxies, start/finish and versioned rules. Reuse suitable licensed gate assets. Initial simulator rules: staged ground start, forward gate sequence, missed-gate retry, three laps, invalid current lap after respawn and pad reset. Do not claim FAI/MultiGP compliance without a pinned edition and complete rule tests.

Time comes from simulation, never rendering/wall time. Sweep the scoring aperture between accepted states; sort multiple crossings in one tick. Test wrong direction, tangent/coplanar starts, edge/frame contact, high speed and deterministic crash/crossing ties. Keep scoring geometry distinct from solid gate/prop collision. Linear interpolation is exact only for the straight segment; bound curved-path error against refined trajectories. Rotated/dive gates require compatible collision geometry, not heading-only proxies.

Race state advances only after accepted physics and has a matching checkpoint/event envelope; no snapshot may expose different physics/race ticks. Persist results atomically with vehicle/rates/track/rule identities and validity flags. Automation uses scratch storage. Ghosts remain observational and deferred.

## 9. FPV and presentation

FPV defaults only for the new drone activity. CAM owns the onboard mount/view: same interpolated pose as the mesh, full body roll, adjustable uptilt and no hidden auto-level. Proposed preferences: 40° tilt, adjustable 0…60°; horizontal FOV 120°; 16:9/4:3. These are product defaults, not measured camera calibration.

With `Camera3D.KEEP_HEIGHT`, `vfov = 2 atan(tan(hfov/2) / aspect)`. Verify projection at both aspects. Use one interpolation owner, reset history on respawn and measure any added camera lag. Check near props/ground/gates and far-field depth precision. [Godot 4.7 Camera3D](https://docs.godotengine.org/en/4.7/classes/class_camera3d.html).

Additional RC/video latency defaults off. A future measured-delay option must separate transport, controller/motor and glass-to-glass delay instead of summing overlapping figures. OSD/blur/audio/effects read accepted/interpolated telemetry only; discs follow achieved RPM/spin, not duties. Preserve existing stopped-prop visuals and reuse HELI/VQ patterns where compatible.

Minimal OSD: arm/mode, timer, profile, throttle, pack voltage/current/charge where modeled and experimental status; add lap/next gate in M3. Do not fabricate battery readings for the ideal-energy laboratory law. Reuse licensed audio/current AUD mixing before creating assets. Pilot/chase inspection remains available. Distortion, video noise, dust, grass wash and night lighting cannot delay M2.

## 10. Steps and dependency order

Each row is a reviewable change or splits into named suffixes without renumbering established IDs. **Open** means proposed. Proof belongs beside each step's evidence.

### Foundations and configuration

| ID | Work | Proof / status |
| --- | --- | --- |
| DR-00 | Registration and scope | Done historically; 5-inch plan refreshed here. |
| DR-01 | Sources and implementation audit | Original survey plus [dated refresh](../research/drone-racing/DR-01/refresh-2026-10-21.md). |
| DR-02 | Lock assemblies, assets, versions/licenses and measurement gaps | Source matrix, geometry/clearance audit; open. |
| DR-03 | Independent reference harness; reuse existing free tools/data | Units, known answers, conservation and sampled-control reference; open. |
| DR-04a…06a | Existing quadratic plant / first-order motors / drag | Delivered; 15 checks rerun. Laboratory only. |
| DR-04 | Advanced prop/HELI inflow consumer | Flow domain/seams, refinement and held-out benefit; M4, open. |
| DR-05 | Four-motor bus, pack, ESC and motor response | Public-source map residuals, estimated-parameter sensitivity, power/energy closure and depletion/stops/braking; selected-build measurements remain DR-40; open. |
| DR-06 | Coupled rotor/body momentum audit | Conservation, shaft work, steady/dynamic yaw; open beyond 06a. |
| DR-07 | Acro/Angle controller, mixer, anti-windup/lifecycle | Independent reference, signs, saturation; open after 16a. |
| DR-08 | Versioned rates importer | Full curve vectors, malformed/unsupported input and ignored-field report; open. |
| DR-09 | 09a simple-plant refinement/cost; 09b energy/contact/event policy | Fixed-sample h/h2/h4, coincident events, bounded work and timing; open. |
| DR-10 | Sibling schema, loader, immutable preparation | Malformed/unit/nonfinite/geometry/inertia rejection; open. |
| DR-11 | Exact research profile generator | Same-aircraft provenance and reproducible `--check`; open. |
| DR-12 | Race assembly generator | Five-inch clearance, matched motor/prop/voltage and explicit estimates; open. |
| DR-13 | Authoring/generator documentation | AS review; fixed-wing behavior preserved; open. |

### Session and first playable activity

| ID | Work | Proof / status |
| --- | --- | --- |
| DR-14 | Input/actions, arm/mode, throttle and holds | Device/focus/reconnect tests; existing input behavior unchanged; open. |
| DR-15 | Rates selection/identity | Correct sampled curves, no double shaping, persistence; open. |
| DR-16 | 16a transactional feedback/stage-access design; 16b session/activity | Generic contract/fault proof and fleet preservation; open. |
| DR-17 | Full checkpoint and recording/replay adapter | Complete exact replay, atomic rejection and controller-aware candidate workflow; open before tuning. |
| DR-18 | Pad/hover equilibrium and startup | Solved support, unreachable-hover refusal, idle/disarm/takeoff; open. |
| DR-19 | Leg/hull contact and swept rotor-envelope strikes | Terrain/post/edge/tunneling; stopped props retain appropriate physical hull; open. |
| DR-20 | Crash motor cut, held aftermath and pad reset | Explicit rearm, reset state and log closure; open. |
| DR-21 | Product controller qualification after DR-05/12 | Axis step/doublet, saturation/low-voltage recovery, sample-rate/phase checks; open. |
| DR-22 | Endurance/cost | Ten-minute runs, 30 pad cycles, no silent backlog/fault/energy gain; p50/p95; open. |
| DR-29 | Downloaded asset and deterministic adapter; optional PREVIEW | Licenses, source/GLB hashes, hubs/camera/scale; open. |
| DR-30 | Four-rotor presentation | Achieved RPM/spin, start/stop captures, airplane regressions; open. |
| DR-31 | CAM FPV view/mount and minimal OSD | Projection/roll/tilt/reset at 30/60/144 fps; replay unchanged; open. |
| DR-35 | HUD/help/localization and basic audio integration | en/es 720p/1080p, truthful telemetry, licensed sound; open. |
| DR-36 | 36a EXPERIMENTAL free flight; 36b race entry | Home/direct launch, vehicle switch, malformed data refusal, fresh-package smoke; open. |
| DR-37 | Crash labels/presentation and restart UX | Cause/rearm clarity. Race flow done in software (2026-11-12): contextual start hints, reason-specific refusals, one-key retry (G/R); elaborate wrecks deferred. |

### Racing and validation

| ID | Work | Proof / status |
| --- | --- | --- |
| DR-23 | Track format/loader and one course | Invalid geometry, terrain/obstacle conflicts and rule tests; open. |
| DR-24 | Scenery proxies and world identity | Hull/prop sweep and track-mismatch restore rejection; open. |
| DR-25 | Gate director/timing/checkpoint | Known times, curved-path refinement, multi-crossing/tie cases and exact lap replay; open. |
| DR-26 | Results/race route/finish summary | Atomic persistence, validity rules, isolated automation; open. |
| DR-27 | Local ghost | Observational identity proof; deferred. |
| DR-28 | Additional tracks / published rule formats | Pinned layouts/editions and clearance checks; deferred. |
| DR-32 | Licensed track visuals | FPV readability, proxy alignment and cost; M3 open. |
| DR-33 | Rich four-motor audio | Licensed intake, RPM/load response and listening comparison; deferred beyond basic M2 sound. |
| DR-34 | Wash/grass/particles | Zero-load/observational guards; deferred. |
| DR-38 | Held-out model/data comparison | Exact configuration, frames, splits, regime residuals; M4 open. |
| DR-39 | Experienced FPV pilot review | Rates/hardware recorded, baseline/candidate maneuver card; open. |
| DR-26a | Local race records and medals | Record book per course identity, geometry-derived medal targets, results card; software repairs and pilot review open. Historical alias: DR-40 (records). |
| DR-40 | Selected-build physical validation | Mass/CG/inertia, thrust/torque/RPM/current, steps, Blackbox and independent motion with uncertainty; open. |
| DR-41 | Capability expansion | Separate revision after evidence; deferred. |

**Critical path:** DR-02/03 + 16a → 10/11/13 + 06/07/09a → 16b/17 (M1) → 05/09b/12/14/15/18…22 + 29…31/35/37 → 36a (M2) → 23…26/32 → 36b (M3). Run asset/data intake alongside isolated reference work; serialize shared contracts/session/input. DR-04/38 is a separate fidelity branch. No reliable calendar estimate precedes source/asset intake and the transaction-seam design.

## 11. Acceptance and evidence

| Gate | Required proof |
| --- | --- |
| Physics software | Independent dimensional/sign/momentum/work checks, hover, passive drag, one-pack energy and valid state domains. Absolute plus relative tolerances/scales fixed before results. h/h2/h4 over hover, punch/chop, flip, descent and contacts; do not demand smooth fourth-order convergence across discontinuities. |
| Controller | Proposed engineering screen against pinned higher-rate reference: rise-time error ≤15%, settling-time error ≤20%, overshoot difference ≤5 percentage points of commanded step. Fix step size/window/settling band and non-settling failure policy before running. Include saturation and low voltage; no growing sustained oscillation. This is not hardware validation. |
| Transaction/replay | Same-build/platform complete exact baseline replay; restore mid-maneuver/pause/stop/depletion; malformed/mismatched rejection and injected rollback failures; identical physics at 30/60/144 fps. Check cross-platform identity rather than assuming it. |
| Existing vehicles | Relevant SF/input/catalog/checkpoint/contact/camera and fleet golden/trace checks; unchanged airplane/helicopter/truck trajectories. No golden rerecording for documentation/routing. Full `app/test.sh` and required CI before feature merge; [TOOLS](../TOOLS.md) owns commands. |
| Performance | Named target host/engine/source; complete tick p50/p95/worst including contact/events. Proposed DR gate: ≤500 µs p95 whole tick at 240 Hz; ≤16.67 ms p95 rendered frame at 1080p on that host. State any difference from main-line Gate P; another vehicle's timing is not proof. |
| Product/visual | Native captures and interaction: FPV tilt/roll/FOV, fast roll, near clipping/gates, four props, OSD, hold/rearm, Home vehicle/field switching and imported assets in fresh exports. Still images cannot prove handling or latency. |
| Race | Exact lap list/validity on replay; ≤0.1 ms synthetic straight-crossing error, separately bounded curved-path error; no missed/double crossing at tested maximum speed; deterministic reset/crash ties/results. |
| Model/data | Freeze fit/held-out split before tuning. Reconstruct loads with correct mass/inertia/filtering/frames; compare baseline/candidate on the same samples/metrics. Published RMSE is context, not a transferable threshold. Report missing descent/high-speed coverage. |
| Physical/pilot | DR-40 qualifies the selected assembly within uncertainty/envelope. Motor commands are not measured RPM/torque unless calibrated telemetry is present. Pilot feel/lap times supplement measurements. |

For tuning, follow [FLIGHT-LOGGING](../FLIGHT-LOGGING.md) after DR-17 qualifies the adapter: immutable baseline, exact replay, one candidate using the same pilot-command tape, identities, markers, CSV and reports. A changed-solver candidate or recovered prefix cannot establish exact equivalence. Candidate testing of a closed-loop controller must retain feedback, not replay baseline actuator output open loop.

## 12. Planning decisions and unresolved inputs

| Existing ID | Updated disposition |
| --- | --- |
| D1 | Owner requested the 5-inch integration plan; shared-kernel vehicle scope is established. Runtime work remains pending. |
| D2 | Research comparison separate; product uses a sourced race assembly, not the lab fixture. |
| D3 | Simulator-owned 240 Hz controller initially; qualify before promotion, no firmware-equivalence claim. |
| D4 | Simple local rules first; published race compliance deferred. |
| D5 | Sibling strict multirotor format/shared quantity helpers. |
| D6 | Four logical channels and explicit arm/mode; Acro plus Angle training. |
| D7 | FPV default for this activity; pilot/chase available; listener policy with AUD/CAM. |
| D8 | Evidence selects motor/ESC/braking law; no assumed regeneration. |
| D9 | Data tracks; no editor. |
| D10 | Licensed download first; reproducible import adapter. |
| D11 | Rate-curve import; no silent PID/filter/powertrain import. |
| D12 | Night effects deferred. |
| D13 | Qualified HELI inflow consumer later; not a simple-model first-flight dependency. |
| D14 | Added latency off by default; measured presentation option later. |

DR-02 needs the exact assembly, downloadable parts, motor/prop/pack coverage and license audit. DR-16a needs a reviewed generic transaction design. Selected-build physical validation needs hardware/measurements and stays open if unavailable. The owner's quad, firmware dump, radio and goggles would improve DR-12/39/40 but do not block this plan or its initial engineering work.

## 13. Principal risks

| Risk | Containment / stop condition |
| --- | --- |
| Hidden controller state breaks replay | Resolve feedback/rollback first; injected faults before integration. |
| Fixture mistaken for real hardware | Separate identities and reject prop overlap/mixed-source claims. |
| Rotor coupling/braking creates energy | Momentum/work and one-bus accounting before product use. |
| 240 Hz misses control/contact dynamics | Separate plant/control refinement; qualify generic policy/scheduler if needed. |
| Complex inflow lacks predictive benefit | Separate law and held-out benefit before activation. |
| Download mistaken for permission/completeness | Per-file provenance/license/geometry checks; no unlicensed bundled fallback. |
| Breadth delays requested FPV quad | Independently deliver M2; race/polish/physical promotion retain separate gates. |

## 14. First implementation task

The original DR-02 + DR-16a foundation sequence has delivered the software slice recorded in §15. The current first implementation task is **DR-14 controller authority**, beginning with A01's managed profile refusal and A02's binding ownership, followed by A03's pause contract. Use [§16](#16-audit-remediation-programme-2026-11-16) for current dependencies and desired-behavior tests; do not restart the already delivered renderer, kernel or activity work.

## 15. Implementation status (2026-11-11)

Software evidence, test names and limits: [M0–M3 slice](../research/drone-racing/M1-M3-2026-11-11/README.md). Decisions: [kernel protocol](../DECISIONS.md#closed-loop-control-samples-the-accepted-frame-through-an-opt-in-protocol), [quad law](../DECISIONS.md#the-first-quad-law-is-transparent-and-its-continuations-are-declared), [race state](../DECISIONS.md#race-state-commits-with-the-physics-tick).

Independent implementation audit: [2026-11-16 findings and reproducible evidence](../research/drone-racing/audit-2026-11-16/README.md), pinned to `cfb5acd5`: 18 initial findings plus A19 from the follow-up, for 19 prioritized findings across controller authority, lifecycle, physics boundaries, race validity, persistence and presentation. The 25 selected existing suites pass 1,120 checks; targeted diagnostic probes expose additional gaps. Audit evidence does not close native-controller, performance or physical-validation gates.

| IDs | State | Note |
| --- | --- | --- |
| DR-03, 16a | Done in software | Reference oracles reproduced; opt-in `framed-sampled-v1` kernel protocol with legacy parity evidence. |
| DR-06, 07, 08, 09a | Done in software | Coupled shaft/body solve, Acro/Angle controller with bounded allocation and feed-forward, Actual and Betaflight rate curves (4.5.2 pin), 240 Hz qualified against 960/1920 Hz. |
| DR-10, 11, 12, 13 | Done for one build | Strict `openrc-multirotor v1` loader and generator; one product candidate `openrc-fpv5-f50-2150-f5146-6s-x1`, every value manufacturer-reported, derived, borrowed or estimated. No research-aircraft reproduction (DR-11 exact profile) yet. |
| DR-05, 09b, 18, 19, 20 | Done with declared simplifications | Four motors on one bus (one-quadrant and damped variants), pad contact with substeps, endpoint-resolution crash, strike, obstacle and depletion events. Located sub-tick cut and rotor-stop events are open. |
| DR-14, 15 | Partly done | Pre-expo input adapter, arm and mode actions, throttle policies and limit. Real radio and gamepad acceptance, the recovery proposal flow and a rates/settings UI are open. |
| DR-16b, 17 | Done in software | Dedicated session; full-envelope checkpoint; `.orfl` recording with exact and candidate replay from the pilot tape, also for race sessions. |
| DR-21, 22 | Partly done | Step-response tune by software sweep; whole-step cost measured on one PC (above the 500 µs p95 budget); the pad cost cut from 3.7 to 1.27 ms resting or at armed idle, and the armed-idle yaw-loop flip removed (R1/R2, 2026-11-12). Endurance runs and target-host qualification are open. |
| DR-29, 30, 31, 35, 36a, 37 | Software complete; native visual review | Owner-supplied [ION R5](../../research/drone-racing/DR-29/ION_R5.md) is the default visual (2026-11-14): complete frame, achieved-RPM rotor assemblies and onboard lens mount; Home, FPV and chase reviewed natively at 1920×1080, with 115 focused checks passing. Existing OSD, Home/direct routes, crash and restart flow retained. No 4:3 mode; native pacing, latency and physical qualification remain open. The earlier OpenRacer intake remains a separate asset. |
| DR-31b | Done in software | Betaflight/INAV-style OSD (`osd_model.gd`, `osd_painter.gd`): heading tape, scrolling speed/height sidebars with vario, camera-referenced pitch ladder, pack gauge with charge, home arrow and distance (home = arm point), attitude, motor outputs, stick overlay, blinking pack warnings and post-flight statistics. Layouts Off/Race/Freestyle/Full (O or pause menu) and metric/imperial units, saved only on the interactive route. Readability reviewed in 1080p captures only; no pilot review. |
| DR-31c | Done in software | Firmware conventions from Betaflight 2026.6.2 and INAV 9.1.0 sources ([research](../../research/drone-racing/DR-31c/README.md)): one-slot priority warnings with 2 Hz blink and HD severity colours, ACRO/ANGL, timer/altitude/G alarms, G-force, ON timer, remaining time, live efficiency, motor RPM, up/down reference, craft name, next-gate marker and edge arrow, Betaflight-style statistics. A pause-menu OSD settings panel adds a Custom layout with one check per element, HD/analog (white, 12 Hz) style and four crosshairs. The edge arrow is unverified in a capture. |
| DR-23, 24, 25, 26, 32, 36b | Done in software | Upright-gate courses on the default field, atomic race state, chord-path gate scoring, results outbox and files, G starts or cancels. DR-32 (2026-11-12): league-style panel gates whose drawn panels are their collision boxes (0.18 m striped panels, 0.40 m top banner with the gate number, LED aperture edge, feet; built like league gates: a woven sleeve between a white PVC tube and an LED diffuser tube with single LEDs up close, corner connectors, eyelets, stitched seams, rimmed number plates, foot tubes with sandbags, fine detail faded by pixel footprint), next gate lime with chasing LEDs, a chevron, a light and a dotted path to it, the one after amber, gates flash white when scored, a start light bar on the checkered start/finish gate, red exit faces as a wrong-way cue, neon halos exposure-compensated for night, and a painted start pad ([course visual](../../app/vehicles/multirotor/race_course_visual.gd)). RC-TRACK (2026-11-12): both courses moved off the runway to a drone area north-east of the car circuit with their own pad; with the RC car circuit shown, the quad flies over its relief and dressing (replays exactly). Readability reviewed in 1080p day and night captures only; no pilot review. |
| DR-04, 38, 39, 40 | Open | Advanced rotor law, held-out comparison, pilot review, selected-build measurement. |
| DR-28 | Partly done | Second course, the Tower sprint (7 gates, 116.6 m gate to gate: low 5 x 1.3 m hurdle, a 4.6 m tower gate, high and low passes); T or the pause menu's Course button cycles the courses of the field on the pad. Published rule formats, dive/tilted gates, flags and a menu course picker are open. |
| DR-27, 33, 34, 41 | Deferred | Ghosts, rich audio, effects, capability expansion. |

The local records/medals implementation is now tracked as **DR-26a**, with its historical **DR-40 (records)** references retained in dated evidence and existing comments. **DR-40** in current planning means selected-build physical validation. This resolves ownership without rewriting historical work.

Next: the repair sequence below, required CI, a native 1080p session with a real radio/gamepad (DR-14 acceptance, frame pacing, latency), the kernel guard share of the tick, and DR-40 selected-build measurements. Earlier timing figures remain dated evidence rather than a measurement of this audit environment.

## 16. Audit remediation programme (2026-11-16)

**Status (2026-11-17): all 19 findings implemented with software evidence ([§16.5](#165-repair-status-2026-11-17)); native controller, OS replacement, performance and physical gates remain open.** The audit branch itself landed no production repairs. The [baseline audit](../research/drone-racing/audit-2026-11-16/README.md) records 18 initial findings plus A19 from the follow-up (19 total); the [follow-up investigation](../research/drone-racing/audit-2026-11-16/follow-up.md) supplies stronger scene/session witnesses, negative search results, alternatives and pinned engine-source analysis. Those documents own dated evidence; this section is the authoritative remaining-work plan. Implementation must reference the owning DR step and applicable A finding, with proof in its commit.

The compared main head is `6dfe1b9179af408f6b765b91ca164e626570db9f`; relevant FPV/input/session/race source is unchanged from `cfb5acd5`. Recheck drift before implementation. Preserve baseline recordings and configuration identities before intentional physics changes. Documentation and observation probes do not promote M2/M3 qualification.

### 16.1 Decisions and rejected shortcuts

| Area | Selected planning direction | Alternative and tradeoff |
| --- | --- | --- |
| Managed profile refusal | Fix the quad boundary first: unresolved selected device remains connected but unready; only an explicit service-resolved default is usable. Reuse the airship refusal pattern. | A typed shared resolution API offers better diagnostics but needs all consumers and transactional rollback reviewed; it is not required for the initial fix. No silent keyboard/default substitution. |
| Binding ownership | Resolve configured AUX, actually active actions and inherited LB/RB/Start shortcuts together; derive help from the effective result. Preserve separate flight/UI roles. | Migrating all quad shortcuts into shared semantic actions is a larger follow-up. Counting inactive fixed-wing LB throttle-cut as quad ownership would break the default arm control. |
| Pause | Implement an explicit ordinary-hold continuity contract for an unchanged verified source/mapping/arm intent, with atomic pause entry and a recheck before the first resumed tick. Any observed OFF or continuity loss enters disclosed recovery. | A disclosed pad restart is acceptable temporary containment but does not close ordinary powered resume. Waiting for fresh AUX while paused deadlocks; retaining stale ON indefinitely can hide an actual OFF. A new pilot-frame validity field requires a versioned protocol change. |
| Results | Stable publication ID and canonical payload outside pure physics; retry and graceful-exit/restore guards; authoritative attempt files and an idempotent recoverable book projection. | A durable queue follows only with an explicit verified acknowledgement boundary, startup recovery and rewind policy. It cannot persist an unavailable first write; graceful-exit safety must not be labeled process-crash durability. |
| Mutable saves | Reuse validated previous-copy or alternating-generation recovery, with readback, ownership and failure seams. Preserve unknown/future versions. | Native atomic replacement may be preferable once qualified per OS. Removing the application's unlink alone leaves the pinned Windows engine's own delete-before-move failure window. `flush` is not a power-loss guarantee. |
| Pack energy | First qualify the existing one-quadrant non-regenerative candidate, refusing unsupported signed laws on every admitted path and checking charge bounds. Regenerate source-owned data. | Coasting weakens early chop control in an existing synthetic test. If it fails the declared maneuver gate, implement coherent dissipative braking or bounded regeneration; neither a charge clamp nor clipped pack current repairs the energy law. |
| Hover admission | Solve loaded shared-pack equilibrium with duty, shaft-speed, voltage and residual checks; retain independent power bounds as negative oracles. | An OCV-only or maximum-power-only guard cannot prove actuator feasibility. A frozen-SOC operating point does not prove sustained or real-FC hover; charge still decreases under load. |
| Contact and scoring | Bounded full-terrain disc intersection; separately adopt a versioned conservative rule suppressing crossings in a tick with unresolved physical terminal time. | A plane formula is an exact fixture, not a curved-terrain certificate. A certified event locator can later reduce false-invalid finishes; endpoint timestamps cannot do so. |

These are implementation choices, not claims that the patches exist. Record final architectural decisions in DECISIONS when the reviewed implementation settles their exact contracts. Do not silently alter historical local-practice scoring, document semantics or checkpoint compatibility.

### 16.2 Reviewable work packets and dependencies

| Order / owner | Findings and concrete work | Required closure evidence |
| --- | --- | --- |
| 1 — DR-14 | **A01, A02, A18, A19:** preserve managed refusal; enforce one effective binding owner, including switch-group members and Start; reconcile connection-generation evidence before flight; render current help/availability. | Real-scene unsupported/corrupt/ambiguous store cases fail closed; healthy explicit defaults still fly; default LB/RB work; cross-assigned AUX never acquires a second authority; selected/foreign and held/released controls behave correctly; duplicate arrival/removal never silently disarms an uninterrupted pad or leaves a stale verifier. True replacement/reconnect cannot retain old authority. Update fixtures that previously depended on empty managed profiles becoming defaults. |
| 2 — DR-14/16/17 | **A03:** ordinary-hold epoch versus recovery. Track device identity/connection evidence, mapping and valid arm intent; do not queue edges during a hold. | The real activity retains powered continuity only in its qualified unchanged-source case. OFF, OFF→ON, held controls, focus loss, disconnect, generation/profile changes and invalid samples cannot reuse stale authority or synthesize OFF evidence. First accepted tick, motor state, tape and menu agree. |
| 3 — DR-16/14 | **A04, A05:** shared controller and selected UI-device initialization for Home and direct entry; honor live role changes. Depends on packet 1's refusal policy. | Same V2 mapping, inversion, limits and AUX on both routes; explicit keyboard and unconfigured radio remain meaningful; selected UI role opens/navigates/accepts/backs out of menus, with no foreign flight authority. Native visible UI acceptance follows synthetic checks. |
| 4 — DR-26/26a/17 | **A11, A12:** stable publication UUID, immutable payload, no-clobber ownership, explicit retry and all graceful-departure/restore guards. Specify replay and live-branch publication semantics before schema edits. | Eight failed writes recover without another race; retries keep ID/payload and do not double-fold the book; two sessions/processes, repeated wall time and collision never overwrite another payload; ID-generation failure retains the terminal payload until it acquires one stable ID; Home/quit/reconfiguration/restore cannot silently lose the last pending copy. Offer stay/retry/informed discard with a pending count; cancellation preserves all records and only explicit discard permits loss. Deterministic verification replay does not publish. |
| 5 — DR-26a/26 | **A13, A16:** recoverable replacement, closed bounded book validation, legacy preservation/migration and idempotent projection reconciliation. Coordinate with packet 4's result schema. | Fault injection at stage/readback/publish/book/acknowledgement/rollback boundaries retains a valid accepted state; result-saved/book-failed and interrupted acknowledgement reconcile once. Empty/partial/future/malformed books never reach unsafe field access or get overwritten silently. Qualify native OS semantics separately. |
| 6 — DR-10/16/17 | **A09:** reusable normalized physical invariants for raw/prepared/candidate admission; recompute or validate consumed derived values. | Negative drag and invalid mass/inertia/rotor/pack/contact/command data reject transactionally; valid stock and lab fixtures remain supported. Raw-only provenance stays strict. Candidate refusal preserves frame, tape, recorder, environment and identity. |
| 7 — DR-18/05/21 | **A08:** loaded hover feasibility; **A06:** coherent pack/ESC candidate and charge-domain enforcement. Depends on packet 6's common admission boundary. | Independent impossibility and duty-limit fixtures, zero resistance, discriminant boundaries, chosen voltage branch, low/full SOC and actual bus residuals. Full/near-full chop, mixed motor flows, energy closure and refinement; full baseline exact replay then candidate FC/maneuver comparison. No physical ESC claim from software alone. |
| 8 — DR-19/24/09b | **A07:** full-disc endpoint geometry and valid conservative bounds for composed terrain; review unsafe early-outs and memo approximation. | Analytic plane oracle, tilted discs, interior crest, shipped RC ramps/shoulders, custom narrow ramps, memo boundaries, stopped props/hull, grazing/clear/penetrating states and bounded-budget refusal. Observed hit, proven clearance and unresolved state remain distinct. Endpoint repair does not claim swept impact time. |
| 9 — DR-25/23/24/20/26 | **A10, A14, A15:** conservative same-tick scoring; capture original reset tick/reason; hash resolved collision geometry and version rules/course identity. Can proceed alongside physics after publication/identity policy is fixed. | Composed RK4/session/wrapper test for earlier/tied/later or unresolved crash and depletion; unaffected clean race/replay; nonzero reset tick and failed-reset no-publication; real admitted terrain change separates identities. Preserve old records as historical instead of silently re-ranking them. |
| 10 — DR-31/37 | **A17:** visible OSD-save failure and honest saved/current state, reusing the chosen replacement policy. Integrate A18 help with packet 1 rather than duplicating binding logic. | Failed save remains visible/retryable; successful reload agrees with settings; effective shortcut/AUX help matches runtime. Targeted OSD/activity tests and native 1080p readability. |

Packets 1–3 are the first control-authority integration sequence. The persistence and physics streams can then proceed independently, with serialized edits to shared session, identity and scene contracts. Do not combine every finding into one production patch. Scope the durable queue as a follow-on to packets 4–5 if process-loss recovery is required; closing the minimum graceful-recovery defect must explicitly state its narrower guarantee.

### 16.3 Contracts that must be settled before implementation

**Publication versus rewind.** A pending external result must have an owner outside arbitrary physics rewind. An interim implementation may refuse restores that would lose or ambiguously revive pending output. A stronger design separates the publication queue from the versioned simulation envelope. Do not union old dictionaries blindly, regenerate IDs on retry, or evict a deduplication ledger while still promising permanent exactly-once projection. Preserve a legacy aggregate baseline and bound any reconstruction scan/index; old files do not necessarily contain all medal/attempt-count facts needed for perfect migration. Specify concurrent writer, stale-lock and conflict recovery.

**Terrain authority.** The current contact law linearizes samples in 0.1 mm cells. Its small microrelief error estimate is not a bound for every admitted custom RC ramp, whose widths can approach zero. Choose exact collision geometry, a certified bound for the approximation, or explicit refusal of unsupported terrain. Existing rotorcraft disc search and RC upper-bound helpers are reuse candidates, not drop-in proof that the composed quad surface is covered.

**Model and record identity.** Intentional pack/contact/scoring changes need explicit model/session/collision/rules versions and old-record handling. A flight log's solver hash alone does not reject a session checkpoint whose own identity still matches. Keep file-byte provenance, normalized candidate identity, exact replay and changed-solver/candidate comparison distinct. Never rewrite a baseline golden merely to hide a behavioral change.

**Evidence strength.** Current stronger A03 uses the real scene with a synthetic radio and research air start; A07 is a constructed endpoint on the shipped ramp; A10 is a real wrapped tick from an initialized final-lap checkpoint. Fifteen normal pad-start trials show regeneration but no over-capacity. Keep those limits in repair reports. Generation/ambiguity changes need both positive continuity controls and genuine replacement/reconnect recovery; equal numeric device IDs do not alone prove equal authority.

### 16.4 Verification and completion gates

For each packet, first turn its baseline observation into a desired-behavior regression that fails before the fix. Parse changed GDScript and run affected existing suites through the checked runner; retain complete outcomes and exact identities, excluding workspace metadata from publication. Use the repository test pool when configured. Broaden tests only for affected shared consumers or a required gate.

- **Controls/routes:** controller service/profile/AUX/setup, quad input/activity and affected fixed-wing/heli/airship consumers; explicit keyboard and default-pad positive controls; physical radio/gamepad follow-up.
- **Persistence/race:** race session/director/model/records and activity, isolated storage fault seams, concurrency, migration and checkpoint/replay cases; native Linux/macOS/Windows for platform promises.
- **Physics:** data, electric bus, controlled plant, session/flight log and applicable rotor-disc/RC-track suites; independent analytic/energy oracles and a preserved complete baseline before any candidate comparison.
- **Product gates:** required repository CI, native **1920×1080 first**, actual selected controllers, frame pacing and input latency, DR-22 endurance and pad cycles. Higher resolution follows 1080p; 720p is fallback evidence.
- **Physical gate:** DR-40 selected-build mass/CG/inertia, thrust/torque/RPM/current, ESC/braking and pack response, independent held-out motion and uncertainty. Estimated coefficients and passing software checks do not close it.

Track each finding as **open → implemented with software evidence → applicable native/hardware acceptance complete**, linking the repair commit and retained evidence. Do not mark all 19 closed because diagnostic probes pass, or describe the baseline 1,120 checks as tests of an unimplemented repair.

### 16.5 Repair status (2026-11-17)

Every finding below is **implemented with software evidence**, on branch `fix/fpv-drone-racing-audit-2026-11-16` from `main` `f0ed7dec`. The production FPV source was unchanged from `cfb5acd5` at that point. Each new desired-behaviour suite inverts the audit's diagnostic observation. Inspection shows every one fails on the baseline; none was run there.

The suites passed with zero script errors under pinned Godot 4.8-beta2 on Windows: 38 multirotor, race and quad-controller suites plus `test_ui_language`. An independent adversarial review found two low-severity defects, both fixed with regressions: a stale integrate flag after the A19 resync, and an A01 refusal message shown for uncalibrated radios without a retry. The runs were direct headless runs: the checked runner refuses this workspace's `app/.godot` junction. Required CI is still needed. [DECISIONS](../DECISIONS.md#fpv-audit-repairs-fix-the-quads-control-energy-scoring-and-result-contracts) records the contracts.

| Findings | Repair | Desired-behaviour evidence | Still open |
| --- | --- | --- | --- |
| A01, A02, A18, A19 | Refusal stays unready; one authority per LB/RB/Pause button; generated help; connection-generation re-resolution behind the menu | `test_mr_controller_authority` (46) | Real radio and gamepad session, native hotplug |
| A03 | Ordinary-hold arm-switch continuity; disclosed disarming resume | `test_mr_controller_authority` | Physical radio switch behaviour |
| A04, A05 | Direct route owns the managed `ControllerService` and UI device; AppRoot unchanged (pinned) | `test_mr_controller_authority` | Native visible menu navigation |
| A06 | Charge-acceptance-bounded regeneration (bus law v2) | `test_mr_pack_charge` (9) | ESC braking and LiPo acceptance under DR-40 |
| A07 | Local-plane worst rim direction plus rim ring witnesses | `test_mr_rotor_strike_slope` (29) | Proven clearance on curved custom terrain |
| A08, A09 | Loaded shared-pack hover solve; shared physical invariants for prepared models | `test_mr_admission` (28) | Sustained and real-FC hover |
| A10, A15 | `terminal_policy` voids same-tick crossings; identity hashes resolved solids | `test_mr_race_integrity` (32), `test_race_director` | Event locator (false-invalid reduction) |
| A11–A14, A16 | Publication id with no-clobber writes; `.prev` book recovery; strict entries; retry and informed discard; pad-reset context | `test_mr_race_integrity` | Crash-durable queue; native Windows/macOS rename |
| A17 | In-session change kept and reported; the next change retries | `test_mr_race_integrity` | 1080p readability |

Deliberate consequences:
- Course identities change (A10/A15). Older record-book entries remain history and are not re-ranked.
- The `app/physics` and `app/sim` edits change the solver identity, so recorded `.orfl` tapes replay as solver-changed.
- After committing, the owner reruns `tools/companions/rebind.py`. The retained tapes are fixed-wing, so their CSVs are expected to be byte-identical.

## 17. Pilot feedback (2026-11-17): preconfigured controls and graded crashes

**Owner request after flying the repaired build:** connected controllers should arrive with arm, flight mode and a restart control already assigned (EdgeTX radio, Xbox and PlayStation pads), and crashes should not all end the flight: like a real quad, the outcome should depend on how hard and where it hits. Evidence for both designs comes from two research reviews on 2026-11-17. The [EdgeTX USB joystick manual](https://manual.edgetx.org/color-radios/model-settings/model-setup/usb-joystick), [ExpressLRS switch configuration](https://expresslrs.org/software/switch-config/), the [Betaflight arming guide](https://www.betaflight.com/docs/wiki/guides/current/Arming-Sequence-And-Safety) and the SDL3 gamepad drivers back the controls. The crash numbers are estimates: no source gives fly-on/walk-of-shame thresholds. Betaflight's `crash_recovery` defaults to OFF (no disarm on impact), and simulators commonly pair an optional prop-damage setting with a quick reset.

### 17.1 DR-14d: preconfigured controls

| Source | Arm | Flight mode | Restart on the pad | Notes |
| --- | --- | --- | --- | --- |
| EdgeTX/OpenTX radio (USB `1209:4F54` or an EdgeTX-family name) | CH5 = axis 4. Only the high end arms (OFF 0, ON +1), so a 3-position switch's middle never arms. | CH6 = axis 5: low Angle, middle and high Acro. | CH9 = joystick button 1 (SDL button 0). Assign a momentary switch (SH/SF) to CH9 in the radio's mixer. | AETR on axes 0–3 as before, and calibration is still required. CH7/CH8 are unused, because Windows DirectInput can swap them. |
| SDL standard gamepad (Xbox, PlayStation) | LB toggle (existing) | RB toggle (existing) | View/Back (Xbox) or Create/Share (PlayStation): the existing `restart_flight` default, now dispatched by the quad. | Start pauses, as before. |
| Keyboard | E | M | R | Unchanged |

- Controls offers the EdgeTX preset for every radio, and it is the starting draft for a recognized EdgeTX radio.
- Saved profiles are never rewritten.
- The quad routes `restart_flight` through the profile's effective binding. It acts only on an OFF-to-ON edge after fresh OFF evidence, never through a button an AUX channel owns.
- The help names the restart control.
- The arm switch keeps the existing fresh OFF→ON at low-throttle rule.

### 17.2 DR-19c: graded crashes

A declared, deterministic gameplay law (`multirotor-graded-impact-v3` since §20) replaces "every contact ends the flight". The pause menu chooses **Crashes: graded** (default) or **every crash ends the flight** (the previous rule, kept for practice). The choice applies on the next pad restart.

- Each rotor's prop health h ∈ [0, 1] is checkpointed state (electrical law, layout v2). Thrust, aerodynamic torque and rotor drag scale with h. h = 1 is bit-identical to the undamaged law.
- Severity is the closing speed along the contact normal, at the contact point.

| Contact | Below the damage threshold | Damage band | Terminal |
| --- | --- | --- | --- |
| Feet or hull on terrain | ≤ `crash_speed` (5 m/s): no event | Up to 3 × `crash_speed` (15 m/s): hard landing; the two spinning props nearest the impact are chipped | Above 15 m/s: "Hard impact" |
| Spinning prop disc on terrain (above `rotor_strike_speed`, so armed idle on the pad is safe) | — | Wear each tick in contact, proportional to shaft speed (one tick at hover speed costs 20 %); below 30 % health the prop breaks (h = 0) | Never by itself: a quad that cannot fly falls and the pilot restarts |
| Prop disc (thin disc) touching an obstacle | — | Wear as above, plus a break above 6 m/s closing speed; bounce with restitution 0.2 | Never by itself |
| Frame (box, §19.4) on an obstacle | — | Bounce at the touching face or edge: foliage restitution 0.35, a parked airframe 0.25, others 0.2. The two nearest spinning props are chipped | Foliage and people at 12 m/s and above, a parked foam airframe at 11, frangible stakes, lamps, bales and gate fabric at 10, buildings, trunks and benches at 8: "Obstacle strike" |

- Non-terminal impacts raise `impact` and `prop_damage` events.
- The OSD shows damaged and broken props. A quad lying upside down shows how to restart it from every source.
- Race attempts continue through non-terminal impacts. A terminal impact keeps the A10 same-tick rule.
- **Strict mode** reproduces the previous terminal law exactly (existing tests).
- **Not claimed:** measured damage thresholds, motor or arm damage, or ESC desync. Turtle mode: §19.1. Calibrate later against owner flight logs ([flight logging](../FLIGHT-LOGGING.md)).

### 17.3 Verification

**Status (2026-11-17): implemented with software evidence.** `test_mr_graded_crashes` (24 checks) and `test_mr_controls_presets` (22 checks) are new. 77 multirotor, race, controller and Controls-setup suites, plus `test_ui_language`, pass with zero script errors: pinned Godot 4.8-beta2 on Windows, direct headless runs.

An adversarial review found five defects, all fixed with regressions:
- a restart control could fire while a menu or dialog owned the input;
- a resting frame contact could chip props every tick;
- a midpoint contact took precedence over the endpoint;
- a driven broken prop could outrun the shaft-speed domain;
- a radio button was named like a gamepad face button.

A broken prop keeps 30 % of its aerodynamic load. Still open: physical-radio and pad sessions, and a owner flight log to tune the estimated thresholds.

New desired-behaviour suites (each fails on the previous behaviour):
- **Controls:**
  - The EdgeTX preset validates, a middle switch position does not arm, and a calibrated draft keeps its calibration.
  - The quad restarts on an EdgeTX CH9 button and on a pad's Back, only after fresh OFF, and never through a button an AUX channel owns.
  - The help names the restart control.
- **Graded crashes:**
  - Landing taps and armed idle on the pad cause no damage.
  - A hard landing chips props and the flight continues; an extreme impact is terminal.
  - Prop wear grows with contact time and breaks the prop.
  - Obstacle bounce dissipates energy and pushes the quad out of the obstacle, prop clips are not terminal, and a frame hit above the threshold is terminal.
  - The damage is replayed exactly, and strict mode keeps the old outcomes.

Affected suites: multirotor plant/session/activity/OSD/flight log and race suites, controller setup/profile/actions, and `test_ui_language`.

## 18. Crash audit and second iteration (2026-11-17)

**Owner request:** keep improving crashes: physics, broken props, sound and the crash experience. The audit flew the graded law in headless scenarios (drops of 0.5–11 m, tilted and inverted drops, a 10 m/s skid, a 15 m/s dive, a broken and a damaged prop in powered flight) and inventoried reusable presentation code.

### 18.1 Findings

| ID | Finding | Evidence | Disposition |
| --- | --- | --- | --- |
| C1 | Hard touchdowns sank into the stiff pad springs, up to 28 mm at 12.5 m/s. At high approach speed some RK4 stages overshot deep into the springs, injecting up to 136 rad/s of pitch in one tick with no contact at either endpoint. | Drop probe and tick trace | Fixed: a touchdown above 3 m/s is one impulse at the contact patch (restitution about 0.15) with lift-out. Fast approaches take pieces of at most 4 mm (graded law only). Sink is now 0.3–3 mm. |
| C2 | Tumbles after flat drops were partly real: the drag of the still-spinning props tilts a disarmed falling quad about 24°, and the shipped CG sits 0.6 mm ahead of the feet's centre. | Tick trace, geometry | Kept as physics. The regression requires no flip on a level 10 m/s landing. |
| C3 | A spinning prop touching the ground only wore. It never braked or kicked the airframe, so the characteristic prop-strike flip was missing. | Law review | Fixed. A strike halves the shaft speed and applies the ground's reaction on the blade (I_r·Δω/r, against the tip motion, at the hub). Mirror strikes of counter-rotating props cancel. No energy is gained. |
| C4 | Grinding props reported damage every tick: a flood of messages (and, once added, sounds). | Skid and dive probes | Fixed in presentation. Messages, sounds and effects come once per prop and damage step; touches are paced at 0.12 s and impact messages at 1.2 s. |
| C5 | No crash sound, dust, chips, debris or camera jolt for the quad. A broken prop still rendered and spun. | Presentation inventory | Fixed by reusing the project's crash kit (synthetic MIT sounds in `render/crash/crash_audio.gd`; dust, chips, marks and debris in `render/crash/effects.gd`), allocated at the first event. Broken blades leave the model (`render/crash/prop_break.gd`, blur kept hidden). Damaged discs wobble. The motor loop gains a detuned rattle with prop damage. Impacts jolt the camera briefly. |
| C6 | Upside down after a crash, the only way back is a restart (no turtle mode). | Probe | Fixed in §19.1: turtle mode. |
| C7 | All thresholds are estimates. | Research (§17) | Open: tune against owner flight logs ([flight logging](../FLIGHT-LOGGING.md)). |

### 18.2 Verification

- **New and updated suites, all passing on pinned Godot 4.8-beta2 (Windows, direct headless runs):**
  - `test_mr_graded_crashes`, 28 checks: flat touchdown, the strike brake and kick, mirror cancellation, and a driven prop grinding to break.
  - `test_mr_crash_presentation`, 12 checks: pacing, broken blades leaving and returning, the wobble, the camera jolt fading, and lazy allocation.
- **Affected suites:** multirotor activity, visual, camera, plant, session, flight log, race and controls.
- **Unchanged:** strict-law frames, and normal flight and gentle landings, because the new behaviour runs only for graded contacts above the thresholds.
- **Not established:** audible quality of the synthetic crash sounds on a quad, native 1080p effect cost, and measured crash physics.

## 19. Turtle mode, thresholds, sound mix and collision review (2026-11-17)

**Owner request:** finish turtle mode, the thresholds and the sound; review the collision volumes of the quad, the trees and the club-house objects near the courses.

### 19.1 DR-19e: turtle mode (crash flip)

- **Request:** F on the keyboard, Y on a gamepad (never a button an AUX channel or Pause owns), toggled at any time. It engages only on an arming edge: a request made while armed (a crashed quad usually still is) waits, and the pilot's Acro/Angle mode keeps flying until the disarm. The arm cycle that engaged it consumes it (the next arm flies); a pad restart or source change clears it. Only the damped bridge can drive a motor backwards; on any other powertrain turtle mode commands nothing.
- **Law** (`openrc-fc-acro-angle-turtle-v2`): no PID or allocation runs. The motors on the side opposite the stick spin in reverse, so the quad flips toward the stick. The command is −0.4 × √(stick beyond the 0.15 deadband), faded to 35 % as the body's up axis nears vertical. The motors stop past vertical, and for good once the quad is upright (up > 0.8, a latch until the disarm), so a fast roll flip does not cartwheel on.
- **Plant:** the electrical law admits a negative duty in turtle mode only. A prop driven backwards keeps 35 % of its thrust and drag torque (declared estimate).
- **HUD:** mode label TRTL; the help line and the upside-down hint name the turtle control.
- **Evidence:** `test_mr_turtle` (35 checks). Full roll, full pitch, diagonal and half stick flip an inverted quad upright in 0.28–0.68 s with no damage or crash, and the motors stop with the stick still held. Halfway over, the quad stands on its stick-side edge (measured from the hub heights, not the controller's formula). A request in flight is ignored by the controller, the deadband spins nothing, and the input keeps a request made while armed until the next arming edge.
- **Known behaviour:** turtle armed in the air reverses the motors as on a real flight controller; armed upright (up > 0.8) it latches done and the motors stay stopped until the disarm.

### 19.2 Thresholds

- **Kept:** hard impact at 3 × `crash_speed` (15 m/s, an 11 m free fall), hard landing above 5 m/s, prop break above 6 m/s, wear 20 % per tick at hover speed. These are plausible for a 5-inch quad and not yet measured.
- **Changed:** frame terminal speeds now cover every scenery response class (table in §17.2). Before, stakes, bales and foam parked airplanes ended the flight at the 8 m/s of a building. A parked airframe bounces with its own shared restitution (0.25).
- **Noted:** people are classed `soft_foliage_impulse` by the scenery inventory, so a frame hit survives up to 12 m/s. Confirm as a design choice with the scenery owner.

### 19.3 Sound mix

Levels measured from the source WAVs (max 50 ms RMS), FPV listener (Godot's inverse-distance gain is capped at +3 dB near the listener):

| Sound | Before | After |
| --- | --- | --- |
| Motor loop at hover | −21.5 dBFS (reference) | unchanged |
| Touch at 3 / 6 / 12 m/s | 19 / 9 / 2 dB under the motors | 10 / 5 / 2 dB under (strength (v/12)^0.6) |
| Prop chip | 12 dB under | 8 dB under |
| Rattle, one chipped (85 %) / one broken prop | 18 / 2 dB under | 12 / 4 dB under, never above (0.5·√missing, at most 0.8) |

The crash voices used the airplane kit's 20 m unit size against the motor loop's 2 m, so from a ground view 20 m away crashes were about 20 dB louder relative to the motors than in FPV. The quad's crash voices, motor loop and rattle now share one distance law (`QuadCrashFx.VOICE_UNIT_SIZE_M`). Evidence: `test_mr_crash_presentation` (15 checks). Not established: listening tests on speakers and headphones.

### 19.4 Collision review

Both courses sit at N35–56, E35–85 from the pilot. The nearest trees are about 70 m away and the club-house group (pavilion, pit shelters, cars, benches) is 55–90 m south, so no tree or club-house proxy is on a race line. The review measured every proxy within 80 m and the scenery prefabs against their visual meshes.

| Item | Finding | Disposition |
| --- | --- | --- |
| Quad frame | v1 tested a CG sphere through the hubs: 7.7 cm of invisible cushion above and below the 4.9 cm body. | Fixed (`multirotor-graded-impact-v2`): a box across the hubs (x, y) from the hull's top point to the feet (z). The contact lands on the touching face or edge, so an edge hit spins the quad. |
| Spinning props | v1 tested spheres of the prop radius: 6.5 cm above and below each disc. | Fixed: thin discs (3 mm half thickness). Exact against walls, roofs and ground; for bars and poles thinner than the quad, never wider than v1. |
| Pit-shelter roof | A flat slab at 3.15–3.29 m under a roof sloping from 3.47 m to 2.86 m: the back half was fly-through and the front eave sank in. All 18 posts collided to 3.35 m, so the back row's colliders rose 0.55 m through the roof. | Fixed: six stepped strips follow the sheet and the structure under it; front and back posts stop at their visual heights (3.30 m and 2.80 m). |
| Round bales | A sphere for a cylinder lying on its side: the end faces were fly-through. | Fixed: a core box of the inscribed square section, inside the bale, now covers them to within 0.18 m of the rim. |
| Windsock mast (3.6 m), pilot station | No proxy: the field declares both flight cues `collides: false` (L10a). | Not changed: owner decision for the field track, because airplane sessions share these proxies. |
| Pit tables and chairs, flagpole base, flower clumps | Small or low uncovered items. | Not changed: deliberate open design; low severity. |
| Quad hubs, prop radius, feet, rest height | Match the ion_r5 model within 1 mm. | Verified. |
| Gates, pavilion, club sign, shed, cars, benches, tables | Proxies within 0.1 m of the visuals. | Verified. |
| Bushes, shade trees, saplings, people | Proxies come from source bounds; the rendered MultiMesh bounds were not measured. | Not established; none is near a course. |

Evidence: `test_mr_graded_crashes` (36 checks: roof clearance, a frame contact below a roof, an edge hit spinning the quad, every class threshold, broken props no longer striking obstacles); scenery collision and companion airspace suites.

`app/scenery/collision_world.gd` is a source in the AI companions' behavior manifest. The pit-shelter and bale proxies lie off every companion circuit, so the manifest entry and the Stik profile's manifest hash were renewed, as the EdgeTX change did for `main.gd`. The companion airspace (48 checks), manager (53) and session (65) suites pass with the renewed pin. This is not a full behaviour requalification run (see [companion rebinds](../research/ai-companions/AFC-02/README.md)). The solver pin was re-bound with `tools/companions/rebind.py`: all nine companion tapes replay identically (receipt `2026-11-17-ea70a38e-to-5511bbbc.json`). The review fixes in §19.5 change `app/physics` again, so the re-bind must run once more after they are committed.

### 19.5 Adversarial review

An independent review of turtle mode and the v2 shapes found no energy gain, NaN path or nondeterminism in normal use. Fixed with regressions:
- A turtle request made while still armed after a crash was consumed by the next disarm, and it froze the Acro/Angle toggle in flight. It now waits for the next arming edge.
- Negative duty was admitted for any powertrain in turtle mode; now only for the damped bridge.
- A broken prop still struck obstacles and bounced the quad every tick at a wall.
- A non-finite contact depth could pass the contact guard.

Accepted limits: only the nearest obstacle is tested at the box centre (as in v1); a prop disc has no midpoint check, so at about 10 m/s of axial travel it can skip a bar thinner than 4 cm; the terminal speed uses the edge-blended contact point; quad and airplane terminal speeds per class are separate tables by design.

## 20. Grazes and material (DR-19f, 2026-11-17)

**Owner request:** keep improving crashes: grazes, not everything gets damaged, more realism, grazes at high speed, damaged props.

### 20.1 Audit of v2

| ID | Finding | Evidence |
| --- | --- | --- |
| G1 | Obstacle contacts had no friction: the shared response is a normal impulse only, so a graze along a wall kept all its tangential speed and gave no drag or spin. | `SceneryCollision.apply_response` |
| G2 | Every frame contact above 0.5 m/s chipped the two nearest props, even a battery or belly scrape. | `_chip_nearest` |
| G3 | Prop wear ignored the surface and the bite: a tip brushing leaves cost the same 20 % per tick as a full bite into concrete. | `_wear` |
| G4 | A prop clipping an obstacle neither braked nor kicked the quad, unlike a ground strike. | `_graded_prop_obstacles` |
| G5 | No event for a sliding contact: grazes and skids were silent. | Event list |
| G6 | In a session (Acro, throttle 0.5, 1 s), a 1 m/s graze along a wall at 8–25 m/s destroyed all four props, and leaves were as hard on them as concrete. | Graze probe, v2 |

### 20.2 Law v3 (`multirotor-graded-impact-v3`)

- **Friction:** a Coulomb impulse follows the normal impulse of a frame-obstacle bounce (μ: leaves 0.3, gate fabric and foam airframes 0.4, others 0.5) and of a touchdown (the data's `contacts.friction`). It is at most μ × the normal impulse, at most what stops the sliding and at most what keeps the contact separating, so it only removes energy; an off-centre graze yaws the quad.
- **Local chips:** a frame hit chips only the spinning props whose disc reaches the contact (hub within prop radius + 2 cm), and only above 3 m/s along the normal; a ground touchdown from `crash_speed`.
- **Material and bite:** wear per tick = 0.2 × ω/ω_hover × material × bite. Material: leaves 0.15, gate fabric 0.4, terrain and foam airframes 0.5, stakes, lamps and bales 0.6, hard 1. Bite: depth / 15 mm, at least 0.25. A prop breaks on an obstacle above 6 / √material m/s (leaves 15.5, hard 6).
- **Obstacle prop strikes** brake the shaft and kick the airframe like ground strikes, scaled by the bite.
- **Scrapes:** a pressed (approaching) frame-obstacle contact sliding above 2 m/s raises a `scrape` event on its bounce tick; a ground skid above 2 m/s reports once per 0.1 s of simulation time, bounding the event and flight-log volume. The presentation plays a paced scrape grain (strength √(v/15), one per 0.15 s), throws dust on the ground and buzzes the camera lightly; no message.

### 20.3 Evidence

| Graze (Acro, throttle 0.5, 1 s) | v2 prop health | v3 prop health |
| --- | --- | --- |
| Hard wall, 8 m/s along, 1 m/s in | 0, 0, 0, 0 | 0.61, 0.65, 0.62, 0.85 |
| Hard wall, 25 m/s along, 1 m/s in | 0, 0, 0, 0 | 0.67, 0.59, 0.61, 0.85 |
| Leaves, 15 m/s along, 1 m/s in | 0, 0, 0, 0 | 0.93, 0.79, 0.61, 0.85 |
| Hard wall, 12 m/s along, 7 m/s in | 0, 0, 0, 0.85 | 0, 0, 0.48, 1.0 |

- `test_mr_graded_crashes` (50 checks) adds closed-form graze checks: survival, drag within μ × the normal impulse, yaw, energy loss, one scrape and no chip; a battery hit on a roof chips nothing; a nose hit chips the front props only; leaves against a hard wall for wear and breaks; an obstacle prop strike brakes and kicks; a ground skid scrapes; a skid-landing loses speed to friction.
- `test_mr_crash_presentation` (16 checks) adds scrape pacing and strength.
- **Not established:** measured friction and damage data, and listening tests.
- **Review:** an independent review found no blocking defect. Fixed with regressions: friction off the CG could shorten a rebound into a closing contact; a receding overlap raised a scrape without friction; a sustained skid raised one event per tick. Accepted: a prop can be struck by an obstacle and the ground in the same tick, and a prop that breaks still kicks (as on the ground).
- **Flight logs:** `multirotor-graded-impact-v3` is part of the model identity, so graded logs recorded under v2 no longer replay as exact (identity mismatch, by design). No golden flight uses the graded law.
- **Known limit:** the airframe has no rotational aerodynamic damping. With both props on one side broken and throttle held, the quad rolls up without bound (v2 and v3 alike); the pilot disarms.

## 21. Full audit (2026-11-17)

**Owner request:** an exhaustive audit for bugs, gaps, improvements and optimizations. Three independent read-only reviews covered physics and the flight controller, session, race and input, and the presentation layer. The lead verified each claim in code or with a probe before acting.

### 21.1 Measured performance

Headless tick cost at 240 Hz on the development PC, with the real field's collision world (6,139 proxies):

| Case | Before | After |
| --- | --- | --- |
| Open-air flight, graded or strict | about 1.0 ms per tick | unchanged |
| Ground skid at 8 m/s (4 contact pieces) | about 2.4 ms per tick | unchanged |
| 12 m/s dive into the ground, worst tick | 11.0 ms | 4.6 ms |
| 12 m/s dive, first 40 ticks | 110 ms | 67 ms |
| 6 m/s dive, worst tick | 4.9 ms | 2.9 ms |

Obstacle queries cost 1.7–7.7 µs each, and the default field has no index-wide proxies. The fine graded pieces now run only on the tick in which a foot or hull point can reach the ground, not on every tick below 0.25 m.

### 21.2 Fixed with regressions

| Area | Defect | Fix |
| --- | --- | --- |
| Race | A gate clipped while flying through it never scored: every crossing on a graded impact tick was unresolved. | Path policy `openrc-chord-path-v2`: the integrator chord is judged and the accepted endpoint must be past the plane. Records under v1 stay historical. `test_race_director` |
| Physics | Fine contact pieces ran up to 0.3 m above the ground: an 11 ms tick at impact. | Refine only when a contact can begin this tick (§21.1). |
| Session | A collision world installed after prepare kept the old class query (terminal speeds, friction, materials). | Both queries are rebuilt. `test_mr_graded_crashes` |
| Scene | Race results were written, verified and renamed inside the finishing physics tick. | The handler runs deferred. |
| Audio | The damaged-prop rattle kept playing while paused, crashed or in the restart menu. | It stops with the motors. `test_mr_crash_presentation` |
| Visual | A broken prop hid its whole motor bell. | Only the ION R5 blades break. `test_mr_crash_presentation` |
| Camera | The pilot's ground view shook with the quad's impacts. | Shake applies to FPV and chase only. `test_mr_crash_presentation` |
| HUD | The crash cause was shown in English in every language; the last flight's statistics stayed after a pad restart. | Translated causes (8 catalogs); statistics dismissed on restart. |
| HUD cost | The control names were rebuilt every frame. | Refreshed 4 times a second and on a source change. |
| Race HUD | A crossing of the next gate that the director could not resolve (oblique, under 1 m/s through the plane, or bounced back) scored nothing, silently. | "Gate not counted: fly straight through it", once per crossing (8 catalogs). `test_mr_crash_presentation` |
| Input | A refused arm (high throttle, an arm block) used up the turtle request. | The activity reports the controller's motor state after each tick; only an arm cycle the controller accepted consumes the request. `test_mr_turtle` |
| Input | After the flight pad was unplugged, a second connected controller was not adopted (the direct route did adopt it). | Another connected controller takes over with ControllerService's priority (a saved profile, then a radio, then a known gamepad). A keyboard the pilot chose, also during the activity, stays chosen; the lost pad returning finds the role taken. `test_mr_activity` |
| Presentation | The crash kit was built on the first touch: about 20 ms (10 ms particles, 10 ms voices), a visible hitch. | Built while loading; disabled parts stay unallocated. `test_mr_crash_presentation` |
| Presentation | On rolling terrain every earlier scuff mark jumped to the latest touch's height, and an emitter still running (blade chips, dust) was lifted again by every later event. | Marks are lowered by the frame's lift; only the emitters an event places are lifted. `test_mr_crash_presentation` |

### 21.3 Checked and kept

- **Reverse-spinning props are exempt from the strike laws.** Counting them made the per-tick strike brake stall every crash flip on grass (`test_mr_turtle` failed). This is now a documented simplification at `REVERSE_PROP_EFFICIENCY`.
- **A 160 V bus readout after a throttle chop on a full pack** was not reproduced. The pack has already discharged by the time of the chop; the peak was 25.7 V on 6S.
- **Event identity:** `crash_model` is in the flight-log header and the impact law is in the model identity.
- **Gate bounce-back** cannot double count.
- **`restore_checkpoint` replaces the result outbox.** A restore is a full rewind: `test_race_session` relies on it. The scene saves each result as it arrives, so the outbox is normally empty, and a record that is re-added after it was saved is saved again with no effect (same publication id, same bytes).
- **`prepare` in mid-attempt leaves no aborted record.** The scene aborts the attempt before it prepares.
- **The pilot tape** restarts at every reset, prepare and restore, and is bounded at 30 minutes.
- **`RcInput.poll` reads 128 buttons.** Measured at 17 µs per tick, about 0.4 % of one core at 240 Hz. Radios expose 32 or more buttons, so the scan stays.
- **Every gate is tested on every racing tick.** The cost is a few dot products per gate on a course of a few gates.
- **Statistics and the G-meter sample the latest accepted tick once per rendered frame.** Telemetry is evaluated once per tick, and sampling every tick would quadruple it at 60 fps for marginally higher peaks.
- **Help panel at 1080p (keyboard source):** it fits in all 9 languages. German reaches lowest, 1017 of 1080 px.

### 21.4 Open (not fixed)

- **Physics:**
  - A touching point closing fast (a belly skid into a bank) is not judged as an impact.
  - There is no rotational aerodynamic damping.
  - Ground lookups per stage (up to 10) and the per-call terrain memo miss are the next CPU targets; any change there alters results bit for bit and needs a re-record.
- **Presentation:**
  - The quad activity builds its world without the display preferences (`World.build` gets no graphics options): quality presets reach neither the field nor the gate shadows and halos. This is a cross-track integration with the graphics settings owners.
  - The help panel is measured only with the keyboard source.

## 22. FPV forest flight and contact

The Club Field inventory has 480 near-ring and 1,200 far-ring trees. The former FPV law treated the enclosing crown as an obstacle. In some trees the hard trunk ended at 34% of the visual height. The frame and props could cross thin objects between collision samples. Outside the pilot-facing sector the racer could also reach a tree that still looked like a flat card.

| Step | Implementation and verification |
| --- | --- |
| DR-24-R1/R2 · Geometry | The quad prepares wood and leaves from the same placement, heading, grounded height and source model as each close tree. Five stock species share baked 24³ leaf-area grids. Trunks taper, and up to six major woody limbs follow the bark mesh. Hedges and bushes use permeable density envelopes. Run `python tools/trees/fpv_profiles.py --check` to compare the shipped data with the source meshes and leaf textures. The tree test exercises all 1,680 treeline placements and checks bark and adjacent air against independent source samples. [Profile generator](../../tools/trees/fpv_profiles.py) · [FPV projection](../../app/scenery/fpv_forest.gd) · [Profile tests](../../app/tests/test_fpv_tree_profiles.gd) |
| DR-24-R3 · Solid contact | Each 240 Hz tick sweeps the oriented frame and eligible prop discs through translation and rotation against nearby wood, gate frames and scenery. The earliest solid contact supplies the witness and outward normal. The disc rim refinement has less than 0.8 mm spatial uncertainty for the stock five-inch prop. Tests cover thin obstacles, rotating near misses, a prop-only strike and deterministic ordering. [Frame sweep](../../app/sim/multirotor/frame_obstacle_contact.gd) · [Prop sweep](../../app/sim/multirotor/swept_prop_contact.gd) · [Contact tests](../../app/tests/test_mr_frame_obstacle_contact.gd) |
| DR-24-R4 · Leaves | Both crash modes sample density at the four rotor hubs. Ground-relative point velocity sets a dissipative force and an off-centre brush can turn the quad. Exposure is integrated only up to the first accepted scenery contact. The coefficient is an estimate. Tests exercise coasting, asymmetric drag, an overlapping stem and crown, a clear opening, checkpoint continuation, and leaves beyond a solid. [Contact law](../../app/physics/multirotor/controlled_plant.gd) · [Flight tests](../../app/tests/test_mr_forest.gd) |
| DR-24-R5 · FPV view | Detailed instanced trees follow the moving camera across both rings. Entry distance is 18–40 m by quality with an 8 m exit margin. Distant trees use batched cards. Each promoted tree suppresses its card. The render test inspects that handoff from the front and rear portions of the field and checks for residual card pixels on a GPU. [Camera-local trees](../../app/render/fpv_field_trees.gd) · [Rendering test](../../app/tests/test_fpv_field_trees.gd) |
| DR-24-R6 · Race integration | The session shares its prepared solid index between course setup and flight. Each race result carries a comparison key for the resolved course, effective obstacle inventory and impact law. Older records keep their original keys. A paused active race rejects a world replacement. [Session](../../app/sim/multirotor/session.gd) · [Course preparation](../../app/sim/race/track.gd) · [Race records](../../app/vehicles/multirotor/race_records.gd) |

Across the stock 1,680 treeline placements the five profiles produce 37,522 wood segments. Reconstructing the 4 m index from the field coordinates and the stock racer's 0.168 m bounding radius gives 23 candidate segments at the median tree-centre cell, 28 at p95 and 41 at the maximum. These figures cover treeline wood before height and shape filtering. They measure spatial pruning only.

The FPV projection reuses each placement's bearing for its stem sections, branch endpoints and crown centre. The stock field has 60,310 such points and needs 1,680 sine/cosine pairs. The frame and four eligible props share one conservative solid rejection per accepted path. Foliage still receives its own exposure check.

The [contact regression](../../app/tests/test_mr_frame_obstacle_contact.gd) compares accepted state and events with the rejection enabled and disabled. On clear paths with four spinning props it removes five shape sweeps. The [CPU benchmark](../../app/tests/bench_mr_forest.gd) times the same two paths in alternating order over Club Field, above a grove and approaching a trunk. It reports median and p95 of 40 eight-call batch averages.

With Godot 4.8 beta 2 (cafc17a19) on Windows and a Ryzen 9 5900X, the final scenery callback at 40 m/s took 9.00 µs p95 over open ground and 17.25 µs above the grove. Disabling the shared rejection in the same run gave 70.00 and 106.75 µs. On a level approach to the trunk, p95 fell from 47.018 ms before the wood-contact change to 0.538 ms with the new sweep. With pitch changing from 20° to 21° during the tick, the previous rim subdivision took 61.591 ms p95 and the new sweep took 1.251 ms. The timings cover the GDScript scenery callback only.

A translating prop whose spin axis is parallel to a stem uses the exact circle intersection when the entire blade stays alongside its straight shaft. For a tilted or rotating blade, the closest shaft point and its projection onto the finite prop disc supply a contact witness. A separating plane bounds the time that can pass before the two shapes meet. Initial overlaps and unresolved grazes use the subdivided rim sweep. These paths refine the contact time within the previous rim approximation. Strict impact v3 and graded impact v5 give the revised law distinct flight and race record identities.

Close-tree buffers are sized at field preparation. The outer visibility square fits inside a two-by-two block of cells whose width slightly exceeds its diameter. The maximum population of any such block bounds the slots needed by each species, including in a dense custom field. Summed once per stock species, the capacities are 140, 188, 210 and 256 slots from low through extreme, down from 1,680 at every level. Each mesh part has its own buffer. [FPV tree renderer](../../app/render/fpv_field_trees.gd)

On 23 November 2026 the tree transition test passed on Windows with an RTX 3090 and OpenGL at 1920×1080. In its 192×192 silhouette probe the close tree covered 1,435 pixels. Hiding that mesh at the same camera position left zero tree pixels. Moving outside the close range drew 1,538 pixels from the distant card.

The final Linux headless checks passed for swept geometry (79 checks), forest flight, graded crashes (56), flight logs (31), race replay (8) and fast-path equivalence (17). In both crash modes the coasting fixture began at 22 m/s, crossed a 6 m crown and was still flying at 13.434 m/s after one second. The separate Linux OpenGL run timed out before the GPU lane identified a device.

### Remaining acceptance

- Measure whole-tick p50/p95/p99 and render-frame p95 on named hardware at 1920×1080, in open air, a dense crown and a cold grove. The targets are 500 µs p95 per physics tick and 16.67 ms p95 per rendered frame. The current FPV model runs in GDScript. Construction reuses species density data, and pad restarts with the same world and aircraft reach reuse the 4 m collision indices.
- Have an Acro pilot fly a held-out slalom both ways and distinguish clean passage, leaves, a prop clip and a trunk strike. Tune the leaf resistance against that evidence. Small decorative plants and fine twigs remain below the current geometric detail.
- The contact law resolves the first solid scenery hit in a tick. Integrating the fraction left after a rebound and ordering it against terrain, water and gate scoring remain separate work. Blade-specific leaf wear, animated brush feedback and rustle also remain open. [Numerical checks](../tools/physics.md#numerical-change-checks)
