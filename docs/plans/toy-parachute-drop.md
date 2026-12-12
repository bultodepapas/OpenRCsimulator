# Universal toy parachute drop — implementation and qualification plan

**Status:** proposed; planning only, 2026-12-12. No runtime implementation or qualification is claimed.
**Base:** main at [21457b0754e059bc97b0b4c630202715439fbedf](https://github.com/bultodepapas/OpenRCsimulator/commit/21457b0754e059bc97b0b4c630202715439fbedf).
**Branch:** `feature/toy-parachute-drop`.
**Provisional work IDs:** TPD-01…08; coordinate with [track ownership](../TRACKS.md) before allocating a permanent track. [ROADMAP](../../ROADMAP.md) owns project priority; this document does not change it.

## 1. Product goal and scope

Make ordinary RC free flight more playful: fit a removable, visible belly-mounted toy-parachute capsule to any fixed-wing airplane, then release one to four independently descending, colorful toy parachutes. Each should inherit the actual motion of the airplane, unfold, inflate, sway, drift in the shared weather, respond to altitude and thermals, touch the actual field, collapse and remain visible where it lands. The pilot keeps flying the airplane normally. This is a recreational simulator feature, not an aircraft emergency recovery system, a targeting mode, or a real-world hardware design.

The default for every existing build is **off**, with no additional per-tick work or aircraft changes. Scope includes stock, scaled Workshop variants and compatible Creator/imported fixed-wing models, not just a hand-picked list. Helicopters, drones, airships, AI companions and multiplayer are extension points, not first-release promises. No compulsory changes to existing airframe meshes. No artificial size fidelity requirement: favor attractive, readable toy-scale visuals and a convincing physical response. No full cloth, CFD, soft-body or general-purpose rigid-body simulation in the initial release.

## 2. User experience and feature contract

Optional autonomous night lighting, per-toy LED presets, canopy uplight and cosmetic sparkles are specified in [section 12](#12-night-flight-autonomous-toy-lighting-and-optional-show-effects-tpd-n). All are presentation-only and off by default; the original free-flight contract is unchanged.

In the existing Workshop (the user's Workbench), add a localized **Accessories → Toy parachutes** page or panel, using the established page layout in [workshop.gd](../../app/ui/workshop.gd). Show an orbitable live preview of the pod and selected canopy colors, remaining configuration and mount position. Do not add a global settings toggle that silently changes every aircraft.

| Setting | Proposed initial behavior |
|---|---|
| Enable capsule | Off for existing/default aircraft; explicit per-build opt-in |
| Capacity | Integer 1–4, default 3 when enabled |
| Size | Small / Medium / Large; nominal diameters 0.35 / 0.55 / 0.80 m, art/physics defaults subject to visual and flight tests |
| Per-chute color | Independent primary and optional alternate panel color; bright palette + custom picker; no texture imports needed |
| Pattern | Solid or alternating panels; optional rainbow preset if cheap |
| Release mode | One per press (default), or release all remaining sequentially |
| Capsule finish | Neutral white/gray, optional color; cosmetic only |
| Mount | Automatic by default; bounded fore/aft and vertical adjustment with preview and clearance warnings |
| Test preview | Open/close door and unfold a sample canopy using the isolated Workshop clock; never spawn into a live flight |

Provide a bindable **Release toy parachute** action in the existing controls system, with keyboard, gamepad and USB RC transmitter/AUX support. Pick a nonconflicting default keyboard binding only after checking the entire registry. Radio/AUX is an edge-triggered action, not a continuously asserted axis: use existing calibrated control mechanisms and hysteresis. Held switches, device reconnect, pause/resume, menu focus and stale events must not deploy unexpectedly. No automatic assignment that steals flaps, gear, smoke, rates or radio-menu controls. HUD shows remaining/initial count only when enabled, feedback on empty capsule and an optional accessibility-friendly action prompt. No launch from Workshop preview.

Free-flight only for first release: no scoring, crosshair, target prediction, aiming aid, waypoint or scripted drop mission. Release while airborne; reject on runway/grounded, paused, reset-in-progress or crashed aircraft. A low-altitude drop in flight may land before full inflation; do not teleport the object to an artificial minimum altitude. On a successful restart/new flight reload the configured count; clear old toys at successful session teardown or restart, not a failed reload. Landed toys persist for the current session, including when out of view.

## 3. Verified architecture and integration boundaries

The source at the base identifies Godot 4.8-beta2, custom float64 240 Hz simulation, model-specific laws, GDScript reference and ABI 2 C++ GDExtension with screened platform/domain admission. See [architecture](../STACK.md), [native policy](../decisions/native-execution.md), [native roadmap](native-kernel-roadmap.md), [simulation](../../app/sim/simulation.gd), [vehicle model](../../app/sim/vehicle_model.gd) and [flight session](../../app/sim/flight_session.gd). The kernel steps one installed VehicleModel, owns atomic tick publication/checkpoint/rollback; it must not become a general scene object manager. The proposed toy manager is a separate session-owned subsystem using the same accepted clock and immutable environment snapshot. Determine the actual final session acceptance boundary before wiring a tick observer; a raw stepped signal is not sufficient proof of final acceptance. No airframe-specific branches inside Simulation.

Existing seams inspected:

- Workshop UI currently exposes appearance, setup, lighting, smoke, audio and compare. [Descriptor](../../app/workshop/descriptor.gd) is a strict v3 descriptor with legacy v1/v2 support. [Presentation](../../app/workshop/presentation.gd) is a strict v4 data-only profile with separate binding identity. [Store](../../app/workshop/store.gd), [bundle](../../app/workshop/bundle.gd), [trial](../../app/workshop/trial.gd), [launch](../../app/workshop/launch.gd) and compiler own the saved build and validated launch payload. Extend their owning contracts, not arbitrary dictionaries bypassing validation.
- [Controller actions](../../app/input/controller_actions.gd) centralize optional actions, capabilities, AUX IDs, conflict detection and bindings; [main flight shell](../../app/main.gd) routes actions. Add a capability generated from the admitted accessory configuration, not an airframe name.
- [Environment](../../app/sim/environment.gd) already exposes `wind_world(position_ned, time_s)`, `air_world(position_ned)`, terrain/ground/water and gravity. [Spatial wind](../../app/physics/wind_spatial_field.gd) already composes thermal fields; [thermal law](../../app/physics/wind_thermal_field.gd) owns thermals. Reuse them with the same accepted weather identity, coordinate convention and time. Do not add a second random wind generator or count turbulence twice.
- [Mass inventory](../../app/physics/mass_inventory.gd) provides mass/CG/inertia relative to a fixed body datum. [Aircraft contract](../AIRCRAFT_CONTRACT.md) governs physical quantities and installation bindings. [Native weather](../../app/sim/native/native_weather.gd) prepares and guards the native weather identity; [native build guide](../../research/native-kernel/README.md) governs source/package admission.
- Rendering is downstream of detached state; [render rules](../../app/render/AGENTS.md) forbid shader TIME and require accepted simulation clocks. Use the existing frame conversion and aircraft presentation ownership. No Godot single-precision math in physics/sim. [Flight logging](../FLIGHT-LOGGING.md) owns replay policy.

Proposed module boundaries (names are new candidates, not claims of existing files):

| Layer | Proposed owner/interface |
|---|---|
| Configuration | Workshop accessory recipe validator/normalizer; immutable launch config and mount resolver |
| Physics reference | `app/physics/toy_parachute.gd`, pure float64 law and deterministic state transitions |
| Runtime | `app/sim/toy_parachute_runtime.gd`, bounded session-owned slots, events, snapshots and reset |
| Native | existing native-kernel research/build tree, independent toy batch law and GDScript adapter under `app/sim/native/`; no new third-party runtime |
| Rendering | `app/render/toy_parachutes/` proposed shared pod, hatch, canopy, lines and landed mesh presenter |
| Tests | existing `app/tests/` and native qualification harness; focused fixtures and reproducible rendered captures |

## 4. Universal mounting and persistence

Resolve the mount once when preparing the selected build. Prefer an optional validated aircraft-local accessory anchor defined by the model owner. Otherwise derive a stable belly position from the registered aircraft geometry/bounds, with longitudinal placement near the datum/CG and conservative clearance from wheels, retract sweep, propeller or rotor envelope, control surfaces, existing equipment, and ground. Do not use a mesh name or per-frame expensive bounds search. Account for Workshop scale, imported axes/unit conversion, and model transform. A pusher/flying wing needs the same resolver, not the same hard-coded offset. Preview communicates warnings and allows bounded adjustment. If no valid location exists, preserve ordinary flight and explicitly refuse accessory installation; never place a pod intersecting a propeller or use an invisible incorrect transform. Support imported models without authored anchors through the fallback resolver and a manual safe adjustment; test coverage, not unconditional geometry claims, establishes universality.

Make a single lightweight, procedurally generated rounded capsule and hinged door, shared across aircraft. Scale its visible dimensions conservatively with the installation and toy count without changing stock assets. Folded toys can be represented by compact colored bundles in the open capsule. Hinge animation is tick-driven; attach the pod to the aircraft presentation transform, publish a detached world-space spawn pose on release. Use one retained pod asset and materials, not copied meshes per model.

Design a versioned, strict data-only accessory recipe with enabled flag, count, per-slot diameter preset, primary/secondary color, pattern, release mode, validated mount selection/offset and capsule finish. Example fields are proposals; split physical config (capacity, size, resolved mount, physical law version) from cosmetic config (colors, patterns, finish). Persist both in the Workshop build and bundle with correct identity and migrations; older variants and bundles load disabled and preserve their legacy hashes where required. Resolve geometry from trusted registered data; no arbitrary paths, scripts or external assets. Validate count, exact keys, finite numbers, bounds, palette formats, stable slot IDs and incompatible selections. Save/load/import/export/recovery/duplicate/preview/trial must preserve config. The action binding belongs to controller profiles, not individual aircraft bundles. No live editing of physical accessory config in an admitted flight.

## 5. Free-flight physics: native-first, reduced-order

### 5.1 State and release lifecycle

Separate pod controller from toy state:

`CLOSED -> OPENING -> OPEN -> RELEASING -> CLOSING -> CLOSED/EMPTY`

Each independent toy:

`STOWED -> FREE_FALL -> INFLATING -> DESCENDING -> TOUCHDOWN -> COLLAPSING -> LANDED`

Water may enter a distinct floating/settled cosmetic state. Fault/invalid samples do not fabricate a landing. Use stable IDs and tick-indexed state transitions. Provisional door travel 0.15–0.25 s, packed delay 0.10–0.25 s, inflation 0.45–0.9 s; tune from rendered free-flight tests. Batch release staggers objects over successive accepted ticks (proposed 0.2–0.35 s intervals); no instantaneous four-object overlap. Do not make the timing a real-world equipment calibration.

A spawn inherits the accepted aircraft position, body attitude, translational velocity and angular motion at the mount: v_spawn = v_datum + omega_world cross r_world. Resolve body FRD to world NED in float64; transform only at the presentation boundary. Use a tiny bounded cosmetic separation from the capsule, deterministic and not propelled. After detachment, each toy is a world entity, not a child of the airplane. No subsequent velocity copying from the airplane. On a rejected tick, inventory, release queue, toy state, RNG and event IDs must remain unchanged.

### 5.2 Aerodynamics and atmospheric coupling

Use an effective canopy-plus-toy mass, projected canopy area and direction-opposing quadratic drag, in SI:

    u = v_world - wind_world(p, t)
    A = pi * diameter_m^2 / 4
    CdA = CdA_packed + smoothstep(inflation) * (Cd_open * A - CdA_packed)
    F_drag = -0.5 * rho(p) * CdA * norm(u) * u
    a = g_NED + F_drag / mass
    v_terminal = sqrt(2 * mass * g / (rho * Cd_open * A))

Gravity is positive down in NED. Use local wind and density per object, not pilot-position wind or rendering wind; query the existing environment at accepted times, including thermals and the provider's existing turbulence. Updrafts comparable to terminal descent speed slow descent or lift the toy naturally. Density altitude changes settling speed. Wind shear, gusts and downdrafts affect each object at its own world position. Do not force a fixed vertical descent rate or add a direct horizontal wind displacement on top of drag. Visual rain/night/clouds follow the scene; only validated physical providers influence motion. No invented rain-force, wake or convective law. If wind/wake is later extended, the existing weather owner supplies it once.

Illustrative game tuning only: m = 0.075 kg, Cd_open = 1.2, rho = 1.225 kg/m³ yields still-air terminal speeds of about 3.22 / 2.05 / 1.41 m/s for Small / Medium / Large respectively. These are derived targets, not measurements. The effective toy mass, area, drag coefficient and packed area require tuning against gameplay and any available toy observations. Keep preset physics consistent with visible size; colors have no physical effect.

Use a stable, deterministic integration scheme at accepted tick boundaries. First reference candidate: gravity split with analytic frozen-air drag update u_new = u / (1 + k * norm(u) * dt), k = rho * CdA / (2*m), plus centered position integration, or the repository's existing integrator with a bounded substep policy. Select through analytic/step-convergence comparisons, including high relative speed, abrupt gust, zero speed and inflation. No frame-delta integration, no arbitrary hard velocity clipping masking instability. Use float64, strict operation order and identical reference/native math. The aircraft remains at 240 Hz; the initial toy law also follows accepted 240 Hz ticks. A cheaper divided-rate toy integrator is optional only if deterministic, visually equivalent and justified by profiles. Use an explicit accepted clock and no wall time.

Canopy orientation follows relative airflow through a damped response; a bounded angular pendulum surrogate produces realistic payload swing and gust response with no dozens of rope constraints. Model two small angular degrees of freedom or an equivalent damped orientation, seeded once per object. Render radial canopy breathing, panel flutter, asymmetric inflation and suspension line tension from the accepted state. No full deformable cloth solver or extra Jolt bodies. State-dependent deformation is presentation only and cannot change authoritative acceleration.

### 5.3 Aircraft physical coupling decision

The user prioritizes lightweight, universal fun. Start with explicitly disclosed **non-intrusive accessory mass** in the first playable milestone: no change to the carrier's aerodynamic coefficients, trim, CG or inertia; the toy's own mass governs its descent. This approximation keeps disabled behavior identical and avoids silently excluding native configurations. Document it in UI/help as cosmetic carried load; never claim conservation across the carrier boundary in this mode.

A later optional realistic carried-load mode may use the existing mass inventory/fixed datum and accepted event model to update mass, CG and inertia as toys detach, with no spurious impulse. It requires model, native admission, trim, collision and golden-flight qualification across powertrain families before activation. Do not add a partial mass-only correction to existing aircraft code. This is an explicit proposed staging decision for maintainer review, not an implicit permanent restriction.

### 5.4 Contact and persistence

Use authoritative environment terrain/ground queries and water geometry, not rendered mesh heights. Perform a swept segment crossing for the lowest payload point and bracket first contact; account for uneven slopes and the lake surface. Integrate contact remainder only under an explicit policy. Let the lightweight toy stop/slide briefly according to validated surface data, collapse canopy over a short tick-driven interval, then retain a deterministic landed pose. Where supported by the authoritative collision world, optionally qualify sweeps against trees/roofs after the terrain MVP; otherwise clearly document that obstacles are not solid for toys. Never make toys damaging collision bodies or include them in aircraft accident/economy calculations. No generic collision-layer interactions with the player or companions.

Water gets a separate resting/floating visual at the actual surface (simple fixed or damped pose); no claim of hydrodynamics. Landed canopy may gently ripple cosmetically under accepted local wind but the landed position remains stable; ground drag/re-entrainment is deferred. On reset, accepted field switch, or session disposal, clean every slot and presenter. Far objects are culled from rendering, not deleted from authoritative state. Bounded capacity: at most four active/landed toys per normal flight; no in-air infinite reload.

### 5.5 Numerical and transaction refinement

The existing provisional S/M/L parameters in section 5.2 remain the sole initial tuning seed. At the same mass, larger area lowers terminal speed. Do not add a second preset table until calibration evidence warrants a change. In NED, if vertical wind is -3 m/s and a fully inflated toy settles at +2.05 m/s relative to air, its ideal steady world vertical speed is approximately -0.95 m/s (upward). This is a synthetic software fixture illustrating thermals, not real-world drop prediction.

For candidate split integration, the exact drag-only update with frozen air and constant k is u_next = u/(1+k*|u|*dt). Test gravity half-step, drag step, gravity half-step and centered position integration against high-resolution RK4 or another independent reference; identify error when wind/density/CdA vary. Handle zero relative speed without division by zero. Use accepted tick indices to split phase boundaries and contact; avoid unbounded substeps and hard speed caps that mask instability. Compare 240 Hz, finer reference subdivisions and (only as a later experiment) integer-divisor toy update rates. Require numerical evidence before choosing an integrator. Render framerate never influences results.

The native batch interface should take frozen profile constants, previous accepted slot states, accepted tick/time, prepared release events, and valid environment samples (or a qualified native environment adapter). Output candidate slot states, stable ordered events and status. It must not publish, allocate Godot nodes or mutate session state. Avoid repeated per-slot language callbacks; when stage-position sampling requires additional queries, explicitly measure or qualify a native provider adapter. Keep the reference path capable of testing the exact same fixture and update semantics. Pure simulation owns authoritative state; renderer owns only presentation. A fault before combined commit must leave both aircraft/session and toys at last accepted state; investigate kernel and session commit order at TPD-01a before promising atomicity. If safe joint commit is unavailable, extend the session transaction under review before activation.

Weather domain: WindSpatialField can refuse positions outside its configured spatial/time envelope; never substitute zero wind. An escaped toy must produce an explicit domain terminal event, retain its last finite accepted snapshot and follow a bounded fade/retirement policy. Malformed provider results inside the admitted domain are faults, not ordinary escape. Airborne toy may climb when thermals exceed its settling velocity. Visual rain and lighting are not physical wind. No duplicate noise, artificial drift or terrain-dependent thermal model invented by the accessory.

Ground contact should bracket the first support crossing of a simple payload proxy within the accepted step and use the existing authoritative support query, including actual local slope and water classification. Compare analytic plane fixture and uneven terrain; keep contact policy bounded. Test low-height packed contact before canopy opens. Obstacles and mutual toy collision are deferred unless a separately qualified authoritative query is available. Ground wind re-entrainment is out of scope.

## 6. Native implementation and graphics performance

Prefer the existing C++ GDExtension build and qualification pipeline. Do not fork the engine, introduce a parallel scheduler, or port UI to C++. Keep the pure GDScript float64 reference as specification and fallback in accordance with [native execution](../decisions/native-execution.md). Use contiguous preallocated POD/SoA or compact fixed array for the maximum four slots; no per-object Node or Variant dictionaries in the native hot loop. Prepare immutable constants at installation; submit one bounded batched update for all active slots per accepted tick, including sampled weather/terrain, spawn events and tick ID. Profile environment sampling and boundary costs first: reuse or extend the existing native weather adapter where parity is proven; reference sample batching is acceptable initially, not repeated C++ to GDScript callbacks per object. Return detached fixed-size state/events, not mutable live references. Avoid heap allocations, scene calls, logging or thread creation in steady ticks; no work when disabled or all toys settled. Keep native version/domain separate from aircraft ABI unless a reviewed extension is required.

Reference/native parity includes exact state and event sequences on admitted platform/toolchain pairs. Keep FP flags and engine math consistent; do not loosen existing native parity rules. Report actual aircraft and toy backend identities, call counts and refusal reasons. Missing/unqualified toy extension uses its visible reference fallback without silently relabeling or switching the aircraft solver. Handle actual runtime faults through a validated transaction; no mid-flight silent solver change if exact replay would be broken.

Rendering: one shared indexed low-poly dome with radial panels, a compact payload toy, pooled line geometry (e.g. 8 strands), per-instance colors and deformation parameters. Near LOD ~16–24 radial segments, medium ~8–12, far simplified silhouette/billboard where justified; no shadow casting in far LOD; measure thresholds with ground-pilot cameras. Use one or a few shared materials, opaque/double-sided where necessary, no expensive transparent cloth or full-screen effects. Vertex deformation uses accepted sim_clock and per-instance phase (Workshop preview has its own clock); never shader TIME. Use interpolated snapshots and avoid per-frame mesh generation. Pool the pod and four toy presenters. MultiMesh/RenderingServer batching is optional if measured to reduce overhead; four toys alone may not justify the added complexity. Test Compatibility, Forward+ and Mobile/Metal.

Proposed performance gates, not measured claims:
- Off: no allocation, environment sample, draw call or hot-loop work attributable to toys beyond one cheap disabled guard; unchanged legacy aircraft trajectory and comparable A/B timing.
- Four airborne toys: target incremental native physics p95 <= 25 microseconds per accepted tick including crossings/environment, no steady allocations; reference fallback target <= 100 microseconds. Separate terrain/event outliers; do not relax the repository 500 microsecond aircraft/session target or substitute a kernel-only benchmark for live evidence.
- At 1080p, target added p95 CPU render/frame preparation <= 0.2 ms and GPU <= 0.5 ms for four visible toys, including shadows where enabled. Use paired identical scenes, graphics settings and camera tapes, at least the repository-required A/B blocks for claimed improvements. Measure Windows/Linux x86_64, physical Apple Silicon and a weak GPU/Compatibility route where admitted. Report baseline, variance, p50/p95/p99, spikes, allocation count, draw calls, backend and actual resolution. Budget failure triggers investigation and LOD/bridge optimization, not weaker physics by default.
- Landed idle toys do not query weather/terrain each tick; visible cosmetic flutter can use already available render parameters. Pause freezes world and door/canopy animation.

## 7. Recording, deterministic lifecycle and compatibility

Add accessory config and law/backend identity to the appropriate checkpoint/recording schema through the owners. Record accepted release input edges, stable event IDs, count/queue, door phase/timer, each toy's position/velocity/inflation/pendulum/state/landing pose, seed and any other authoritative state. No GPU/render state in the physical digest. Old logs replay without toys; new exact replay requires matching physical law, seed, environment and relevant native identity. Candidate replay must identify differences instead of claiming exactness. Snapshot colors separately so replay reproduces appearance. Rejected tick/reload must not duplicate events; restore paused without inventing a stepped sample. Verify recording and memory limits remain bounded. Main flight does not depend on successful toy rendering. Invalid config produces a clear admission error, preserving the accepted flight.

## 8. Work packages and gates

Night lighting adds 22 detailed subphases under the original eight parent gates; see [TPD-N execution and dependencies](#129-detailed-phases-and-subphases). Core night lighting and optional show effects have separate release gates.

| ID | Deliverable | Acceptance gate |
|---|---|---|
| TPD-01 | Audit contracts and define accessory recipe, placement, physical/cosmetic boundaries | All fixed-wing stock/variant/import routes enumerated; owner approvals; no runtime changes yet |
| TPD-02 | Workshop panel, preview pod and save/load/bundle/trial migrations | Legacy builds unchanged, 1–4 colors/sizes round-trip, validated mount fallback and clearance |
| TPD-03 | Reference law + transactional release input, toy slots and event lifecycle | Analytic descent, wind/thermal fixtures, tick failure and restore tests; 1–4 toys release correctly |
| TPD-04 | Native C++ batch, platform guards, parity and visible fallback | Reference/native receipts, no heap churn, no aircraft solver regressions, explicit backend telemetry |
| TPD-05 | Shared capsule/door, unfolding, canopy, lines and payload presentation | Attractive captures, no clipping, correct color/size, interpolation, paused clock, all renderers |
| TPD-06 | Terrain/water landing, persistence, reset/reload and recording | Slope/lake tests, long session bounded memory, deterministic replay/checkpoint, no dangling nodes |
| TPD-07 | Integrated fleet/host qualification and player feedback | Test matrix below, performance budget, control conflict checks, no disabled regression |
| TPD-08 | Documentation, accessibility/i18n, release decision and optional follow-up mass mode | Player guide/controls, actual qualification receipts and known limits; no release claim before gates |

Native and reference work can proceed in parallel after the immutable contract is fixed. Render work consumes synthetic snapshots without changing the physics. Integrate only through the owning adapters; small reviewable commits per gate. Do not implement optional mass coupling, obstacle contact or other vehicle families before the core experience is accepted.

### 8.1 Detailed implementation work breakdown (32 independently reviewable subphases)

Retain the original TPD-01…08 identifiers as the parent gates. The sequence below is the implementation dependency graph; Workshop and rendering can proceed against frozen synthetic contracts in parallel with physics, not before those contracts exist.

| Subphase | Engineering task and artifact | Gate |
| --- | --- | --- |
| TPD-01a | Pin branch head, inspect scoped instructions, map actual session final acceptance, native registration, input and replay owners | source map with actual file names and call order |
| TPD-01b | Inventory fixed-wing catalog, imported axes/scaling and airframe mounting geometry | compatibility/clearance matrix and representative Ugly Stik fixture |
| TPD-01c | Freeze optional recipe, physical/cosmetic hashes, state/event IDs, SI units, migration and downgrade | reviewed schema and invalid-input fixtures |
| TPD-01d | Capture disabled reference/native baseline, current replay and known independent solo/companion issues; define measurement protocol | saved baseline identity and review; no feature yet |
| TPD-01e | Independent adversarial review of clocks, transaction rollback, mount safety, native admission and scope | risks resolved or tracked with blocking criteria |
| TPD-02a | Normalize accessory recipe and extend descriptor/compiler through current owning contracts | old omitted/off inputs retain existing identities |
| TPD-02b | Mount resolver with authored anchor, geometric fallback, bounded manual adjustment and ground/propeller/gear clearance | stock and imported placement fixtures |
| TPD-02c | Workshop count, per-slot color/size, pattern, release mode, neutral orbit preview | localized controls and accessible keyboard/focus |
| TPD-02d | Save, Undo/Redo, recovery, bundle, copy, Test fly and version pins | round-trip and malformed input rejection |
| TPD-03a | Pure GDScript float64 reference law, zero-drag and still-air analytic tests | convergence report and bounded domain |
| TPD-03b | Release kinematics from accepted aircraft datum/attitude/angular rate; tick-indexed packed and inflated phases | inherited motion and deterministic event ordering |
| TPD-03c | Shared wind/density sampling, thermal/return-flow and spatial-domain fixtures | no duplicated turbulence or calm fallback |
| TPD-03d | Session staging/commit, command queue and stable generation+slot IDs | no duplicate events under injected fault/rollback |
| TPD-03e | Keyboard, USB radio and gamepad edge semantics, AUX conflict validation and remaining-count HUD | pause/reconnect/held input/empty tests |
| TPD-04a | Native pure batch with four fixed slots, preallocated buffers, explicit backend ID | no per-toy boundary crossings or steady allocation |
| TPD-04b | Strict floating-point order and reference/native fixtures, including environment sampling | existing parity policy, no relaxed comparisons |
| TPD-04c | Admission/build manifests, runtime guards, explicit reference fallback at launch | source and package paths distinguished; counters prove actual native calls |
| TPD-04d | Profile baseline and candidate, weather sampling/bridge/solver breakdown | measured p95/p99 and optimization priorities |
| TPD-05a | Original shared capsule, hinge and packed color hints | pod scale and placement review |
| TPD-05b | Shared dome mesh, radial color panels, toy figure and pooled lines | attractive near/far silhouettes |
| TPD-05c | Tick-driven extension, inflation, damped swing and wind-reactive deformation | no screen-dependent motion or physical shader feedback |
| TPD-05d | Interpolated snapshots, LOD/shadow policy and renderer matrix | no interpolation streaks or graphics-induced trajectory changes |
| TPD-06a | Swept support contact, local terrain and slope, low-drop and water behavior | no tunneling; actual ground, not visual height |
| TPD-06b | Collapse/settle and persistent landed pose, explicit domain failure | bounded idle cost and valid terminal state |
| TPD-06c | Checkpoint/ORFL versioned state and release event tape, restore and fault injection | exact matching-backend enabled replay; old disabled logs unchanged |
| TPD-06d | Pause, restart, failed reload, field change, teardown and long-session stress | no leaks, stale objects or dangling signals |
| TPD-07a | Catalog-wide fixed-wing stock and Creator/imported compatibility | all admitted catalog routes have receipts or explicit blockers |
| TPD-07b | Integrate smoke, failures and supported controls; test coexistence with companion configurations or explicitly refuse unsupported combination | ordinary solo/companion regressions isolated |
| TPD-07c | Real hardware matched flights, render cost, native/reference, weak GPU and Retina/Metal | performance gates in section 6 and existing whole-session target |
| TPD-07d | Package/CI checks, physical radio and independent pilot/visual review | distinct software, performance and subjective evidence |
| TPD-08a | User guide, controls, i18n, limitations and release notes | off-by-default experimental gate and clear upgrade/downgrade story |
| TPD-08b | Independent release review, rollback rehearsal and optional future research decision | no runtime promotion until mandatory receipts complete |

Dependencies: 01a–e precede runtime; 02a and 03a can begin after 01c; 03a–c precede 04a–c; 03d precedes 03e and 06c. 05a–d may use synthetic accepted snapshots once configuration/pose contracts freeze. 06 follows core laws and session staging. 07 requires integrated 02–06; 08 follows 07. Do not conflate successful rendering with native or physical qualification.

## 9. Test and evidence matrix

- **Numerics:** still-air terminal speeds within 1% of analytic target after convergence; changing size/density changes terminal speed in the expected direction; uniform wind approaches expected horizontal drift; rising thermal weaker/equal/stronger than descent gives sinking/near hover/climb; spatially separated toys receive different local winds. Include zero relative velocity, rapid inflation, steep/high-speed aircraft motion, malformed samples and deterministic tick subdivision. Compare integrator convergence and native bytes rather than just visually judging falling speed.
- **Installation:** enumerate current aircraft catalog and test all stock fixed-wing models; representative Ugly Stik glow/electric, Timber, aerobat, P-51, Corsair, Vantage Jet, MoonRunner pusher, Twin Porter; scaled Workshop and imported Creator variant, including missing anchor/invalid bounds. Confirm gear/propeller/ground clearance and preview-to-flight mount identity. No hard-coded per-aircraft logic in shared simulation.
- **Lifecycle:** 1–4 toys, individual/batch/empty presses, holding radio switches, stale input on pause or reconnect, release during roll, low-altitude incomplete inflation, separate trajectories, slopes/water, landing and 20-minute persistence, reload failure, reset, crash, switching fields, repeated flights. Check no duplications, leaks, ghost objects or aircraft economy side effects.
- **Persistence and replay:** old bundle/checkpoint/recording, new recipe round-trip and malformed payload rejection, mid-opening and mid-inflation restore, same seed/event tape repeat, native/reference policy and missing native package, presentation replay and stable event order.
- **Regression:** focused existing controller, Workshop, wind, thermal, session, checkpoint, golden flight and native gates. Apply numerical change checks from [physics tools](../tools/physics.md), [shared test execution](../tools/shared.md) and [test queue](../../tools/testqueue/README.md); preserve host admission and checked diagnostics. Do not re-record golden flights just to hide a regression. Reuse GOD TEST/native benchmarks for paired runs.
- **Visual:** fixed captures of pod closed/open, four differently colored canopies inflating and drifting, windy thermal flight, near-ground collapse, final landed toys, dark/rainy scene if supported. Ground-pilot/chase/FPV views, 720p/1080p, renderer variants; no always-visible debug overlays. Retain source identity and capture receipts.

### 9.1 Quantitative acceptance refinement and reproducible evidence

All targets below are proposed engineering gates, not measured results. Existing section 6 performance gates remain authoritative for this plan and may be changed only with baseline evidence.

| Test | Required result/evidence |
| --- | --- |
| Analytic still air | Relative terminal speed error <= 1% after convergence for all three initial sizes. Zero-drag ballistic reference and zero-relative-speed finite test. Drag-only subflow never reverses relative velocity. |
| Refinement | dt, dt/2, dt/4 convergence versus independent high-resolution trajectory. Provisional smooth-fixture target <= 0.10 m position difference after 30 s; report event/ground crossing error separately. Characterize gust and inflation transitions. |
| Weather | Constant crosswind convergence, mirrored winds, distinct world-position samples; updraft weaker/equal/stronger than settling speed; balanced thermal return flow, explicit out-of-domain and malformed samples. |
| Tick determinism | Same accepted input tape at 30/60/120/144 render FPS gives identical toy event order and physical state on matching backend; changing color, graphics or camera leaves dynamics unchanged. |
| Contact | Flat/slope/high ground, terrain seam, lake edge, high relative velocity and low packed release; provisional penetration tolerance <= 2 cm for simple support proxy, refine with existing contact conventions. |
| Transaction | Inject faults at validation, native update, release scheduling, before publication, restore and reload; no partial inventory consumption, event duplication or stale generation. |
| Native | Prove selected backend with counters; strict existing parity policy; missing extension does not switch an admitted aircraft backend mid-flight. |
| Memory | No steady native heap allocations, max four slots, repeated resets and 20-minute landed idle; no per-frame mesh construction or per-landed-object weather queries. |
| Timing | Existing section 6 goals: incremental p95 <=25 us native, <=100 us reference, 500 us overall where applicable; disabled overhead near noise. Separate bridge, weather, law, contact and render costs. |
| Render | Existing section 6 goals: added p95 CPU <=0.2 ms and GPU <=0.5 ms. Same renderer/field/camera/graphics and backend in matched A/B; no invented FPS claims. |
| Packaging | Actual Windows/Linux x86_64 and applicable macOS ARM64 source/package routes, generic macOS reference, Compatibility/OpenGL, Mobile/Metal and Forward+ where available. 1080p first, native Retina per repository rules. |

Measure at least five matched runs per representative real-flight A/B configuration when feasible and consistent with the owning campaign rules; disclose warmup, run count, variance, actual resolution, backend, seeds, aircraft, input tape, field, p50/p95/p99, allocation counts, RAM/VRAM and known baseline failures. Use existing tool/test pool and host admission. Keep evidence compact, link exact commit and reproduce steps. Automated correctness, native qualification, physical toy calibration and pilot visual feedback are distinct claims. No release gate is passed solely by the plan.

### 9.2 Risk register and change control

| Risk | Mitigation / release blocker |
| --- | --- |
| Invalid mount on pusher, low wing or custom import | Shared geometry resolver plus manual bounded fallback; explicit refusal rather than clipping. |
| Weather or native admission mismatch | Use exact environment identities and actual backend counters; explicit terminal/fault state, no silent fallback. |
| Aircraft/session half-commit | Review true session acceptance boundary; fault-injection tests mandatory. |
| Input collision | Existing optional action/AUX validation; no default radio binding stealing flight controls. |
| Cloth/renderer expense | Shared procedural canopy and visual pendulum; no full cloth authority or graphics-dependent physics. |
| Replay/schema drift | Preserve legacy hashes/tapes when absent; version enabled config/state; explicit incompatible-format rejection. |
| Persistent objects leak | Fixed four slots, generation IDs, deterministic disposal and dormant landed state. |
| Physical realism overclaim | Explicit cosmetic carried-load approximation; no CFD, toy coefficient measurements or actual benchmarks claimed. |

Rollback: gate off by default, keep older data readable, document downgrade limits for enabled format, revert small feature commits independently. Do not touch unrelated main or change release priority without maintainer review.

## 10. Research basis and alternatives

- [NASA Glenn — drag equation](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/drag-equation/) and [terminal velocity](https://www.grc.nasa.gov/www/k-12/VirtualAero/BottleRocket/airplane/termv.html): quadratic aerodynamic drag and equilibrium; no toy-specific measured coefficients assumed.
- [NASA — Application of System Identification to Parachute Modeling](https://ntrs.nasa.gov/citations/20190032136): geometric estimates are a starting point and need experimental validation; informs the tuning/evidence split.
- [NASA — inflation/descent simulation research](https://www.nasa.gov/directorates/stmd/space-tech-research-grants/advancing-the-state-of-the-art-in-the-simulation-of-parachute-inflation-and-descent-dynamics-multiscale-modelingperformance-acceleration-and-validation/): canopy inflation, pendular motion and fluid/structure coupling inspire a lightweight surrogate, not a claim of equivalent fidelity.
- [Godot — godot-cpp](https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/about_godot_cpp.html) and [MultiMesh optimization](https://docs.godotengine.org/en/4.7/tutorials/performance/using_multimesh.html): native batching and instancing options; confirm API against OpenRC's pinned engine and bindings before implementation.

Rejected for MVP: full cloth solver (cost, nondeterminism and collision complexity); particle-only falling sprites (no independent persistent physical state); per-aircraft baked capsule meshes (maintenance and imported-model exclusion); separate wind system (inconsistent thermals/weather); new generic rigid-body world (duplicates the accepted custom simulation). Adopt bounded deterministic toys plus procedural visual deformation. All art is original procedural geometry unless a future asset is explicitly licensed and documented.

### 10.1 Second-pass research: 14 independent investigations, 2026-12-12

The following public references were inspected as documentation, source excerpts or literature records. Findings are design inputs, not executed benchmarks or measured toy coefficients. Upstream branch links are mutable; pin exact commits and check licenses before any reuse. Implement independently; no external code or assets imported.

| ID | Source | Finding → OpenRC decision |
| --- | --- | --- |
| R01 | [NASA Glenn: flight equations with drag](https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/flight-equations-with-drag/) | Quadratic resistance and terminal equilibrium provide analytic fixtures; use air-relative velocity and density. |
| R02 | [NASA Glenn: velocity during recovery](https://www.grc.nasa.gov/www/k-12/VirtualAero/BottleRocket/airplane/rktvrecv.html) | Reference area controls settling speed; preserve physical diameter and mass as explicit parameters. |
| R03 | [RocketPy Parachute API](https://docs.rocketpy.org/en/latest/reference/classes/Parachute.html) | Explicit CdS, lag and shape-dependent drag; separate packed/line-extension/inflation phases and tune toy CdA independently of rocket-scale defaults. |
| R04 | [RocketPy flight.py](https://github.com/RocketPy-Team/RocketPy/blob/master/rocketpy/simulation/flight.py) | Trigger processing and delayed inflation are discrete flight phases. Adopt event sequencing, not adaptive stepping or rocket-specific laws. |
| R05 | [OpenRocket recovery documentation source](https://github.com/openrocket/openrocket/blob/unstable/docs/source/user_guide/advanced_rocket_design.rst) | Ideal drag differs from real canopy behavior; require calibration and avoid universal Cd claims. |
| R06 | [JSBSim FGWinds.cpp](https://github.com/JSBSim-Team/jsbsim/blob/master/src/models/atmosphere/FGWinds.cpp) | Exposes total wind NED and an independent weather seed. Use existing immutable OpenRC weather and accepted clock, not per-toy weather randomness. |
| R07 | [ArduPilot SITL SIM_Aircraft.cpp](https://github.com/ArduPilot/ardupilot/blob/master/libraries/SITL/SIM_Aircraft.cpp) | Accessory updates are separated from aircraft simulation; inspected parachute section contains an aerodynamic drag TODO. Inspiration for lifecycle only, not a validated drag model. |
| R08 | [Macklin, Müller, Chentanez: XPBD (2016)](https://doi.org/10.1145/2994258.2994272) | Compliant constraints address timestep/iteration-dependent stiffness. Candidate for optional detailed suspension only after simple visual pendulum is evaluated. |
| R09 | [Godot fixed-tick interpolation](https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/physics_interpolation_introduction.html) | Decouple fixed physics from variable render rate; initialize/reset interpolation on spawn and restart. |
| R10 | [Godot MultiMesh optimization](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) | C++ can submit linear instance buffers in one call. Measure ordinary shared meshes first because four toys may not justify batching complexity. |
| R11 | [Godot godot-cpp](https://docs.godotengine.org/en/latest/tutorials/scripting/cpp/about_godot_cpp.html) | Official native binding approach; reuse pinned OpenRC GDExtension ABI and toolchain, not latest external binaries. |
| R12 | [Glenn Fiedler: Fix Your Timestep](https://new.gafferongames.com/post/fix_your_timestep/) | Bound timestep and catch-up workload; never feed render delta into authoritative law or change parent 240 Hz clock. |
| R13 | [FAA Glider Flying Handbook](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook) | Soaring-weather reference index, including thermals; informs scenarios, not a calibrated thermal law. Reuse OpenRC's existing circulation. |
| R14 | [Unity parachute simulation demo](https://github.com/N3VERS4YDIE/parachute-simulation) | Visible release and descent provide interaction inspiration. Reject its empirical drift shortcut: integrate local air velocity instead. |

Additional alternatives screened: [Godot Jolt](https://github.com/godot-jolt/godot-jolt) (native rigid bodies, but not an appropriate second authoritative physics world); [Müller's cloth tutorial](https://matthias-research.github.io/pages/tenMinutePhysics/14-cloth.html) (potential optional visual exploration). Neither becomes a dependency.

Internal source review confirmed the current main architecture, Workshop compiler and controller actions, plus actual world-position weather APIs in app/sim/environment.gd. WindSpatialField is immutable with explicit out-of-domain failure, WindThermalField uses a balanced axisymmetric streamfunction and a resolved cell agenda, not a CFD or live forecast model. Environment adds owner turbulence once. Do not bypass these semantics. Baseline architecture notes a 500 microsecond whole-physics acceptance target, screened native source paths and generic macOS reference export; qualify actual backends rather than inferring them from requested settings.

## 11. Definition of done and open decisions

Done means a pilot can enable the accessory on every qualified fixed-wing route, choose 1–4 individual colors and sizes, save the build, assign controls, release toys in free flight, observe convincing wind/thermal-driven descent and durable landings, restart without residue, and reproduce the behavior in a recording; disabled builds and ordinary airplane flight remain unchanged. Native execution must be real and qualified where advertised, with an explicit reference fallback elsewhere. Evidence must establish compatibility, appearance and performance separately.

Owner decisions proposed here: default count 3; three nominal toy sizes; optional alternating panels; single/all release modes; initial non-intrusive carried mass; fixed-wing-first scope; bounded four-toy session; provisional performance targets. Exact defaults, safe mount geometry, specific keyboard mapping, final native integration boundary and whether to implement realistic carried load are to be reviewed at TPD-01. No local Godot build, physical pilot test, native benchmark or full source-tree audit was executed for this planning document; architecture references were inspected remotely and implementation seams must be verified against the then-current source before coding.

## 12. Night flight, autonomous toy lighting and optional show effects (TPD-N)

Status: proposed extension of the existing TPD plan, 2026-12-12. No code, assets, benchmarks or rendered qualification added. TPD-N identifiers are provisional subphases of TPD-02/05/06/07/08; no change to project priority. First playable night release includes the marker, double LED and upward canopy lamp; decorative sparkles are opt-in after core illumination qualification. The toy remains a recreational object, never a targeting or aircraft recovery aid.

### 12.1 Product experience and feature catalog

At dusk or night, dropping four toys should reveal four independently identifiable moving lights, with their own colored canopies, rather than four invisible figures. Each toy carries its own miniature decorative battery/LED assembly (visual only). The capsule may also carry a small door/status indicator. When a toy separates, its lights move with the toy and continue to operate independently of the aircraft's light switch, even after touchdown. No actual battery, heat, combustion or pyrotechnic simulation.

| Preset (proposed catalog v1) | Hardware / pattern | Stage behavior |
| --- | --- | --- |
| Dark / None (default) | No optional lighting hardware | Original daytime/night silhouette, no cost |
| Firefly | One payload lens, selectable color, gentle pulse | Starts at release; soft steady marker after landing |
| Twin LED | Two small payload LEDs, matching or contrasting colors, steady or slow alternating pattern | Both independently identifiable; steady on ground |
| Lantern / Canopy Glow | One small upward-facing warm-white or RGB lamp illuminates the underside; optional dim payload marker | Starts after line extension; illumination ramps with inflation; reduces or extinguishes upward lamp when collapsed |
| Star Canopy | Three or four low-power emissive points distributed on the canopy rim; no direct light per point | Rim positions follow deformation; fade into a subtle ground marker at collapse |
| Aurora | Upward canopy lamp plus slow color breathing/wave in two or three selected colors | Smooth palette transition, no sudden full-screen flash |
| Festival | Firefly or Twin LED plus a tiny cosmetic sparkle on inflation, optionally one brief trailing sparkle cue | No continuous sparks, no flame/smoke/damage; requires show effects enabled and scene grant |
| Custom | Bounded combination of the above supported hardware and pattern choices | Same strict limits; no arbitrary shader, scripts, sequence payload or imported lights |

First implementation defaults: one toy LED with an art-directed warm or bright selectable color, 1.2 s period and gentle pulse envelope; proposed two-LED alternating pattern uses a longer 2.4 s cycle with opposite phases; real spot only on Lantern/Aurora or explicit upward-lamp option. Preset default for existing and new builds remains None, even when the parachute accessory is enabled. Default powered policy for a selected lit preset is AUTO. These values are game tuning, not hardware photometry or validated visibility claims.

More ideas, gated behind measured value: a small glowing pod window when loaded, soft door-ready indicator during opening, a two-tone canopy edge, subdued touchdown twinkle, soft lantern glow through fabric. Do not add an arbitrary searchlight, projected target, fireworks explosion, dynamic fire, flame, volumetric beam, global exposure override, persistent sparks or an emitter on every suspension line. Never change toy position in order to make it easier to see.

### 12.2 Verified OpenRC lighting architecture — reuse matrix

Inspected existing code and the current guide on the branch, not merely proposed file names. The existing aircraft implementation is a strong source of shared primitives but not a generic detached-object rig.

| Existing owner / source | Observed contract | Required reuse / restriction |
| --- | --- | --- |
| [Aircraft lighting guide](../AIRCRAFT-LIGHTING.md) and [night qualification](night-flight-lighting.md) | Removable physical LED kit, Classic RC/Night Radian/Neon/Festival, local exposure, world grants, isolated preview, reduced flashes | Follow the same user conventions and visual vocabulary; do not duplicate a second lighting settings page. |
| [LightingProfile](../../app/render/lighting/lighting_profile.gd) | Strict aircraft v1/v2, preset rev 2, up to 32 zones, two enabled effects, fixed aircraft semantic zones and wingtip anchors | Reuse pure field validators/pattern schema only through a reviewed common helper; do not pass invented toy zone IDs into the aircraft-only validator or modify old preset bytes. |
| [LightingPatterns](../../app/render/lighting/lighting_patterns.gd) | steady/breath/pulse/chase/wave/rainbow/segments/sequence; 240 Hz clock; resolve/sample/uniforms and sRGB handling | Reuse pattern evaluation and color conversion with toy-local accepted phase. Initial toy subset steady/breath/pulse/slow alternating, no full aircraft timeline editor. |
| [LightingPolicy](../../app/render/lighting/lighting_policy.gd) | Global low/standard/high, show_vfx, reduced_flashes; effects_allowed and density; reduced flashes maps animated patterns to steady | Consume existing preferences for every toy, including isolated preview. Extend only shared helper if justified. Never bypass accessibility with raw shader pulse. |
| [RGB lamp shader](../../app/render/lighting/rgb_lamp.gdshader) | exposure-aware radiance, min_px, display_cap, local_clock, flash, billboard or oriented VFX | Reuse existing lens/halo appearance and cap conventions. Physical aperture and halo are distinct. Never rely on bloom alone for visibility. |
| [AircraftLightState](../../app/render/world/aircraft_light_state.gd) | auto/all/nav/off; evening at 17:30 civil simulator time, otherwise adapter solar gain; no wall clock | Use shared world automatic-light input, not carrier's selected active_mode or gain after manual override. No new time-of-day law. |
| [AircraftLightingRig3D](../../app/render/lighting/aircraft_lighting_rig_3d.gd) | NightKit bindings, per-aircraft lamp names, gear gates, mode and accepted clock, material write budgets | Do not instantiate this whole rig for each toy. Create a small dedicated presenter using common primitives; no fake aircraft mesh or wingtip names. |
| [LightingVfx](../../app/render/lighting/lighting_vfx.gd) | Two effects, spark/burst/trail; 32 spark capacity per pool, world-space residuals, near/far LOD and magnifier, existing cue/maneuver triggers; requires kit ancestor for births | Extract/reuse generic bounded spark pool and billboard helpers under their owner if necessary; do not fabricate a wingtip, maneuver telemetry or kit. Toy triggers are accepted release/inflation/landing observations. |
| [LightingSceneBudget](../../app/render/lighting/lighting_scene_budget.gd) | One coordinator per World3D; register_owner/submit/apply_scene_budget/unregister; low=0, standard=2, high=4 spill and VFX; one independent strobe grant except low; fitted standard supplemental slot; stable priority/distance/ID, decreases before increases | One toy-subsystem budget owner per flight, not four independent allocators. Non-fitted request limits apply; use only spare grants after aircraft. No separate budget or fitted supplement. No toy real strobe request in v1. |
| [Field lights](../../app/render/world/field_lights.gd) and [raster receiver plan](raster-local-lighting.md) | Native positional light, existing exposure cap, Compatibility field/aircraft spot reservation and receiver fixtures | Upward beam must actually light canopy when granted; test interaction with field and carrier. Never increase global per-mesh limits to mask budget bugs. |
| [Workshop lighting editor](../../app/ui/workshop_lighting.gd), [editor state](../../app/workshop/lighting_editor_state.gd), [sequence edits](../../app/workshop/lighting_sequence.gd) | Existing widgets, validation, pending values and isolated 240 Hz preview | Reuse common palette/control widgets and apply/cancel/undo lifecycle; toy settings belong inside Accessories, not a duplicate aircraft lighting editor. |
| [Presentation envelope](../../app/workshop/presentation.gd) | strict v4 identity and bindings, 64 KiB/8192 node total limits, presentation source paths and accepted tick schedule | Version/pin only as required; older absent lighting remains unchanged; toy appearance must not change physical fingerprints. |
| [Render rules](../../app/render/AGENTS.md) | simulation clock or isolated Workshop clock; no shader TIME; detached rendering | No new real-time timers, GPU-derived physics or shared preview/flight phase. |
| [Display preferences](../../app/app_state/display_preferences.gd) | Existing persisted lighting quality, show effects and reduce flashes | Use existing settings persistence, Keep/Revert semantics and default values. No second preference that conflicts with aircraft global policy. |

Important upstream detail: the current lighting profile and VFX implementation are tied to aircraft semantic anchors, gear and maneuver telemetry. Blindly reusing AircraftLightingRig3D or LightingVfx.configure() on a toy is not an acceptable design. Audit the smallest common extraction, preserve existing shader/source companion identities, run existing FW-RGB regression tests and regenerate only affected source bindings through their owner if needed. Do not silently invalidate saved aircraft appearance.

### 12.3 Workshop specification and persistence

Within Accessories > Toy parachutes, show a collapsed Night lighting section and per-slot editing. A simple Apply to all operation copies lighting settings only, as a single undoable edit; preserve individual canopy colors. Provide preset selector, primary/secondary light colors (opaque sRGB hex and picker), brightness Low/Medium/High (bounded normalized art control), power mode, optional canopy uplight, and optional release sparkle. Reveal advanced choices only when applicable. Lighting controls are disabled when the accessory or toy slot is disabled; never discard the user's saved selection on toggle. Each slot preview includes its actual fabric color, upward light direction and collapsed state. Day / Dusk / Night preview, pause/restart demonstration, and reduced-flashes/show-effects state follow existing isolated Workshop preview conventions. Preview never launches a real toy, affects a live flight, or acquires live World3D grants.

Proposed strict, optional presentation record, not an implemented schema:

    toy_lighting:
      format: openrc-toy-lighting
      version: 1
      preset_revision: 1
      slots:
        - slot_id: 0
          preset: lantern
          power: auto
          primary: "#FFE0AE"
          secondary: "#64BFFF"
          brightness: medium
          pattern: breath
          uplight: true
          sparkle: none
          landed: steady

The above is conceptual pseudodata. Resolve preset values into immutable per-slot config and record revision; exact keys, compatible combinations and maximum bounds are part of TPD-N01. Maximum four records; two payload lenses plus four rim emitters per toy at most, one optional projected lamp per toy candidate, one cosmetic effect anchor per toy candidate, at most two colors per initial pattern. Reject unknown keys, invalid color formats, duplicate/missing slot IDs, unsupported enum values, nonfinite/out-of-range inputs, oversize records and incompatible hardware/pattern combinations. No arbitrary real-light energy/range input, arbitrary scripts, external texture paths, user-authored shaders or unlimited sequences. Provisional nested toy lighting envelope <=4 KiB, <=256 data nodes, in addition to existing total presentation limits; verify with maximal existing build. Store a canonical absent/off representation so legacy omitted values retain hashes and enabled toy lighting changes appearance identity only. Keep physical toy size/count/mount identity as before. Test saved variants, bundle import/export, copy review, duplicate, undo/redo, invalid pending entries, draft recovery, test fly and restart with pinned resolved profiles. Downgrade and stale preset/source behavior must be explicit. Do not require a custom aircraft lighting companion merely to attach the independent shared toy asset; if a source pin is needed, define an accessory-owned dependency/version rather than pretending an imported mesh has existing lighting zones.

### 12.4 Autonomy, activation, clock and lifecycle

Default power choices for a fitted toy: AUTO (same world darkness input as aircraft automatic policy), ALWAYS AFTER RELEASE, OFF. AUTO follows simulator dusk/night and transitions across midnight/daybreak; no use of device time. Carrier's manual L/NAV/OFF mode is independent. While stowed, toy lights are off to avoid glowing through the capsule; optional separately configured pod indicator is presentation-only. No default extra radio channel. Accessibility and global quality controls always override optional effects; no binding that changes physics.

| Accepted toy phase | Light and VFX policy |
| --- | --- |
| STOWED | No active light, grant, effect or autonomous timer |
| Door opening / released packed | Marker turns on according to power policy; no sparks inside capsule; no canopy projection before fabric exists |
| INFLATING | Ramp canopy uplight with accepted inflation progress, smooth phase continuity; optional one sparkle cue at a defined accepted transition |
| DESCENDING / climbing in thermal | Independent per-toy deterministic patterns and stable colors; no aircraft gear/throttle/roll coupling |
| TOUCHDOWN / COLLAPSING | Stop births; allow short already accepted world-space residuals to expire; fade canopy projection, keep low steady marker |
| LANDED | Optional steady locator by default for lit presets; no new weather/physics or VFX queries; marker persists until restart, exit or chosen visual power expiry |
| Fault, domain termination, disposal | No new births; release grants immediately; apply existing accepted retirement policy and clean world-space resources |

Use age_ticks = accepted_tick - release_tick and stable slot-derived phase. A global scene mode change updates displayed presentation only. Render interpolation can interpolate pose but may not invent new effect events. Snapshot observer receives accepted generation, slot, release tick, phase transition tick/event ID, inflation, world pose, optional detached visual velocity and profile identity. Cue identity is (flight generation, slot ID, accepted phase event ID, cue kind); duplicate observation must not re-emit. At pause, freeze flash/breath, residual particle age and preview clock separately. On rewind/restore, reset transients and reconstruct marker/canopy phase from accepted tick and pinned config; do not replay elapsed one-shot cues or claim exact spark pixel replay if not reconstructable. A failed reload preserves old presenter and grants; successful reset/disposal releases them, disconnects signals, clears old generation and rebuilds only for admitted new state. If aircraft crashes after release, detached toy markers remain according to the accepted toy lifetime; suppress new decorative births on crash/fault according to existing global safety policy. No actual battery depletion, mass or aerodynamic effect. Optional aesthetic battery duration (e.g. unlimited session, short fade) is deferred unless requested; no separate solver state.

### 12.5 Physical-looking LEDs and optical transport

Use shared passive lens/socket geometry and a projection-aware emissive halo: the unpowered hardware remains visible on the toy by daylight. Two payload LEDs may mount on opposite shoulders or a small battery pack; canopy rim markers are shared emissive points tied to normalized radial coordinates and inflation deformation. No individually instantiated OmniLight3D for each rim LED.

The upward lamp is a small native Godot SpotLight3D oriented from payload toward the currently displayed canopy underside, accounting for swing, deployment and collapsed pose. Derive normalized direction at the presentation boundary, guard zero-length or invalid geometry and hide direct projection until target exists. For v1, choose art-directed bounded range from canopy/line length and cone covering the fabric without painting large parts of the field. Provisional optics for fixtures: 0.35–1.5 m maximum range, 30–55 degree cone half angle, no shadows, low display-capped energy; refine against actual size presets and renderer readback. These are visual tuning bounds, not measured lumen/candela output. Preserve existing exposure and tone mapping; no auto-exposure reset. Light color matches selected emitter, with sRGB handling from shared patterns. Separate physical-looking lens, exposure-capped halo, actual receiver illumination and optional localized emissive fabric fallback.

When a real-light grant is denied, preserve a clearly visible marker and approximate localized canopy glow using per-instance material/vertex parameters, respecting canopy color, inflation, direction and global policy. This is explicitly a visual fallback, not real illumination; avoid double-counting the material contribution when direct light is granted. The shader may affect only its own canopy and never the carrier or other scene receivers in fallback. When granted, verify with bloom disabled that underside receiver pixels change with light color and orientation. Upper canopy should not become a uniformly luminous opaque disc. A small ground glow may be optional only with a grant; default landed steady marker needs no real light. No shadow map, volumetric light shaft, screen-space flare or additional postprocessing pass.

Distance readability: reuse the current RGB lamp's capped screen-space visibility and existing projection/LOD concepts. Test ground-pilot view, chase, FPV and same-world active pilot magnifier; preview uses its own camera. Do not turn all four sources into large identical circles or defeat occlusion by drawing through terrain. Far toys may retain a small color-distinguishable marker while canopy mesh/effects simplify. Camera and LOD changes must never influence physical flight or release events.

### 12.6 Sparkles and optional trails — bounded cosmetic effects

Use the Festival/Fireworks precedent and existing spark/burst/ribbon pool implementation as inspiration. Candidate shared extraction: generic presentation-side world-space effect pool taking stable emitter identity, accepted cue, detached position/velocity, color, lifetime, projection and grant. Keep aircraft-specific maneuver detection, kit ancestor tests and semantic anchor mapping in aircraft adapter. Do not fake throttle or roll to trigger toy sparks. Keep particles purely decorative emissive quads, no true combustion, temperature, fire spread, collision or physical light per particle. No external particle dependency.

First optional effect: brief star-like cluster of at most 6–8 tiny sparks per inflation cue, one cue per toy, lifetime ~0.25–0.6 s, gentle fade, seeded appearance; a soft intermittent short ribbon or touchdown twinkle is a subsequent experiment, not core. Sparkles inherit a cosmetic sample of detached toy motion and optional already-available local wind, but never cause new authoritative weather samples or forces. No per-frame RNG; stable event seed plus particle index. World-space residuals detach from moving toy, age with accepted display time, and stop births while invisible or grant denied. Retain existing semantics that elapsed spark cues are not replayed when effects are reenabled or grants regained. If render missed a cue, bound age and never catch up with a burst storm. No fireworks explosion, continuous fire, audio detonation or particle lights. Existing aircraft show effects and reduced flashes suppress toy sparkles immediately, even when selected in a saved profile.

### 12.7 Native-first performance, shared world grants and accessibility

The proposed [adaptive scene lighting budget](adaptive-lighting-budget.md) is the canonical follow-up for scene-wide allocation. During migration retain the existing bounded spare-grant adapter below. After LB-08c is admitted, register toy locator as importance class 2, canopy uplight as class 3, rim accents as class 4 and optional sparks as class 5; raster/RT grants, accessibility and existing power policy remain separate. Do not require the new allocator to deliver the base toy feature, or treat the earlier toy-specific caps as permanent global rules.


Use native Godot meshes/materials/Light3D and RenderingServer/MultiMesh where measured. Lighting is presentation-only and should not enter C++ physics kernel or its 240 Hz hot loop. Reference/native physics remains identical with lighting on/off. Prefer data-only fixed arrays, shared meshes and bounded per-instance uniforms; no custom C++ lighting backend until profiling proves a need. No GPU compute or extra thread merely to animate four toys. Cache resolved pattern uniforms, update only changed values, skip hidden/off/settled unused emitters; avoid per-frame dictionary rebuilding and duplicating materials unnecessarily. Use main-thread scene publication, as required by render rules.

Budget proposal:

| Quality | Visible lens/halo | Projected lamp candidates (toy subsystem, granted only) | Sparkle |
| --- | --- | --- | --- |
| Low | Steady or globally allowed slow pattern, inexpensive lens/halo and localized fallback | 0 | 0 |
| Standard | Same marker and canopy material fallback | Request <=1 shared spare steady slot | At most 1 spare effect anchor, half density |
| High | Same marker, finer close-range canopy | Request <=2 shared spare steady slots | At most 2 spare effect anchors, full proposed density |

These requests are additional consumers of the **existing** LightingSceneBudget, not extra world grants. One flight-scoped owner with stable ID and proposed priority < active aircraft (existing player priority 100); use an explicitly reviewed lower priority than protected aircraft owners, including companions where appropriate. Internally select nearest eligible candidates using stable slot ID tie-break and hysteresis; coordinator publishes decreases before increases. Request no fitted supplement and no real strobe grant. If allocator cannot express the needed priority without regressions, retain shader-only toys until an additive owner policy is reviewed. Never override aircraft navigation/landing/field protection, per-mesh limits, global quality or existing scene cap. No competing preview grant in live world. Release denied/offscreen/disposed grants promptly, and validate stale owner pruning and generation IDs.

Provisional maximum four toys × two body + four rim lenses = 24 cheap emission points; no more than two granted real lights or two active granted toy effect anchors even on High, 16 toy sparks born across those two anchors per cue window (within existing world limits); refine after profiling. No separate GPU pool for denied or idle anchors; use existing bounded world-space CPU record patterns if extracted. Do not grow active workload for LANDED toys beyond simple markers. Provisional incremental lighting-only p95 stretch budget <=0.05 ms CPU frame preparation, <=0.20 ms GPU at 1080p for four lit toys; measure as subset of original whole toy feature budget (<=0.2 ms CPU, <=0.5 ms GPU), not an extra allowance. Zero toy-specific physics tick cost beyond already-required accepted state/event publication; no lighting work when absent/off except an inexpensive guard. Measure actual CPU/GPU/allocations/grants and fallback before claiming performance.

Accessibility: existing Reduce aircraft flashes maps toy patterns to steady base colors and suppresses all toy sparks, pulse, reactive brightness and alternating transitions. No hidden bypass in shader flash uniforms. Default patterns are smooth, slow and low contrast; avoid simultaneous synchronized bright transitions across all four toys and carrier. Adopt conservative nominal cadence <=1 pulse/s per marker, slow alternating and breath patterns; count combined bright area/flash transitions from the whole rendered frame including carrier, close camera and magnifier, not per LED alone. W3C SC 2.3.1 is a useful conservative reference (not a claim of game WCAG certification); if combined flashes cannot be verified within thresholds, use steady fallback and/or further reduce contrast/cadence. No fullscreen flash, saturated red high contrast strobe, or high-frequency override. Reduced flashes and show effects changes apply synchronously in live and preview worlds, and reenabling never catches up past spark cues.

### 12.8 Additional external research and resulting decisions

New sources inspected alongside the internal code review; external docs must be checked against the exact pinned Godot 4.8-beta2 build when implementing.

| ID | Source | Design consequence |
| --- | --- | --- |
| N-R01 | [Godot 4.8 SpotLight3D](https://docs.godotengine.org/en/4.8/classes/class_spotlight3d.html) | A directional cone suits payload-to-canopy illumination; Compatibility has per-mesh spot limits. Use existing reservation and grants. |
| N-R02 | [Godot OmniLight3D](https://docs.godotengine.org/en/stable/classes/class_omnilight3d.html) | Positional lights affect overlapping receiver bounds on Mobile/Compatibility, and per-mesh light counts are limited. Avoid one omni per LED; explicitly test canopy receiver bounds. |
| N-R03 | [Godot 3D lights and shadows](https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html) | Different renderer lighting paths and shadow costs; use native shadowless limited direct lights with material fallback, not new global settings. |
| N-R04 | [Godot environment and post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html) | Exposure/tonemap/glow determine appearance. Retain existing local exposure and ensure readable marker without bloom. |
| N-R05 | [Godot 3D particle properties](https://docs.godotengine.org/en/stable/tutorials/3d/particles/properties.html) | Lifetime, fixed FPS and visibility bounds affect cost/culling. Prefer existing deterministic pool over independent unbounded particle clocks. |
| N-R06 | [Godot GPUParticles3D](https://docs.godotengine.org/en/stable/classes/class_gpuparticles3d.html) | Native GPU particles are available but require qualified clock/visibility semantics; no new GPU particle system by default. |
| N-R07 | [Godot 3D particle systems](https://docs.godotengine.org/en/stable/tutorials/3d/particles/index.html) | CPU/GPU emitter alternatives exist; four bounded tiny effects favor measured reuse, not a speculative solver or particle backend. |
| N-R08 | [W3C Understanding SC 2.3.1 Three Flashes or Below Threshold](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold) | Adopt conservative flash policies and combined-view verification; existing reduce-flashes switch remains authoritative. |

### 12.9 Detailed phases and subphases

These are added work packages under the original TPD phases, not a separate implementation branch or alternate canonical plan.

| ID | Task / deliverable | Exit gate |
| --- | --- | --- |
| TPD-N01a | Trace real lighting profile, shader, VFX, grant, exposure, preview and identity owners at current base; inspect nested rules | exact integration map; no code yet |
| TPD-N01b | Define preset catalog, hardware/behavior compatibility, strict schema and absent/off identity | reviewed fixtures for all presets and 4-slot maximum |
| TPD-N01c | Specify independent power and accepted-phase event contract; review accessibility and aircraft priority | state table, fault/replay and grant design approved |
| TPD-N02a | Extend accessory presentation persistence and dependency pin, no physical schema changes | legacy identity and disabled hashes preserved |
| TPD-N02b | Workshop simple controls, per-slot color/brightness/power, apply-all, pending invalid values | save, undo, copy, recovery and import tests |
| TPD-N02c | Day/dusk/night preview, isolated clock, packed/inflated/collapsed examples | no live state or world grant contamination |
| TPD-N03a | Shared passive lens/socket and marker halo using existing shader/pattern conventions | visible hardware OFF, stable color and correct exposure |
| TPD-N03b | One/two LED and rim marker geometry, shared mesh, deterministic phase | four different colors, no carrier attachment after release |
| TPD-N03c | Native upward spotlight plus per-instance canopy fallback and receiver oracle | real underside illumination when granted, correct axis/color and no double-counting |
| TPD-N03d | AUTO/ALWAYS/OFF, day/night clock and landing behavior | pause/restore/restart/aircraft switch independence |
| TPD-N04a | Shared world budget adapter with low priority, stable candidate order, quality policies | no aircraft grant regression, no cap overshoot |
| TPD-N04b | Culling, projection-aware halo, main camera/magnifier and LOD | readable night pilot view, no physics change |
| TPD-N04c | Caching, per-instance uniforms, resource pooling and no disabled work | paired cost and allocation receipt |
| TPD-N05a | Extract generic sparkle pool only where existing owner boundaries require it; maintain aircraft behavior | current FW-RGB tests pass and source identity impacts recorded |
| TPD-N05b | Implement opt-in accepted inflation sparkle, stable seed/event dedup and world residuals | one bounded cue per toy, no retrigger after grant/setting change |
| TPD-N05c | Integrate Reduce flashes and show effects, including shader uniform override | immediate steady markers, zero new effects, no hidden bypass |
| TPD-N06a | Record/freeze visual config, release epoch and cue identity; restore/replay policy | exact physical replay unchanged, presentation phase reconstructs |
| TPD-N06b | Fault/reload/reset/teardown, settled markers and stale owner cleanup | no leaks, stale lights, signals or world particles |
| TPD-N07a | Receiver fixture, near/far readability, dusk/daybreak, carrier and field contention | deterministic grants, optics and visual evidence across renderers |
| TPD-N07b | Real hardware day/night A/B, four Lantern/Festival mixed and maximum load | measured subset and overall budgets, report variance and fallbacks |
| TPD-N07c | Accessibility combined-frame review, keyboard/gamepad preview, localization and pilot feedback | no unverified high-contrast flashing; steady fallback where needed |
| TPD-N08a | Update owning user guide, profile/limitations, release notes and rollback review | feature opt-in, core night release and optional Festival separately admitted |

Dependencies: N01 before N02/N03; N02 after TPD-02 recipe freeze; N03 after TPD-05 accepted snapshots and canopy attachment geometry; N04 after N03 core marker/optics; N05 after N04 grants and current FW-RGB regression baseline; N06 after TPD-06 recording/lifecycle; N07 after integrated N02–06, and N08 after TPD-07 and N07 evidence. N05 is optional release scope: core Marker/Twin/Lantern need not wait for decorative effects if the feature flag is off and no unsupported preset is advertised. N08 cannot mark the base TPD release qualified on lighting evidence alone.

### 12.10 Acceptance tests, evidence and adversarial review

| Fixture / campaign | Required observation |
| --- | --- |
| Recipe and identity | None/absent keeps old appearance and physical hashes; color, lighting preset or quality never changes trajectory/event tape. Four per-slot profiles round-trip; invalid keys/hex/count/preset refused; apply-all is one undo operation. |
| Day/night transition | Fixed dusk, moonlit night, midnight, dawn, moving world clock, no civil clock and manual carrier OFF/ALL; toy AUTO uses shared auto input; ALWAYS and OFF respected. |
| Release event | 1–4 markers activate on correct accepted slot tick, body/rim mounts follow separate falling toys, no light left attached to plane, canopy ramp follows inflation; no emissions before allowed state. |
| Optical receiver | OFF, halo-only, real-light-only and fallback captures at same pose/exposure with bloom disabled; compare unclipped linear RGB on underside target, color channel dominance on gray, reversed axis and out-of-cone controls. Follow existing raster receiver fixture's noise/attenuation method; validate art-directed aperture/energy separately from photometry. |
| Collapsed toy | After touchdown no orphan upward beam or floating LED, steady marker remains with landed pose, no recurring weather/physics/effect births. |
| Shared budgets | Active aircraft ALL/NAV, fitted supplemental slot, field lights, companions if supported, four toys, multiple cameras, low/standard/high transitions; toy grants never displace protected sources; no oversubscription or stale grant. |
| Effects | Grant denial/reenabling, offscreen, dropped frames, skipped cue, pause, rewind, restore, crash, domain exit, failed reload; no duplicate or backlog burst; reduced flashes/show effects suppress immediately. |
| Accessibility | Combined bright transitions and screen area across four toys + aircraft, close camera, magnifier and exposure extremes; steady safe fallback if thresholds not qualified. |
| Renderer | Compatibility/OpenGL with bloom disabled, Mobile/Metal, Forward+ where admitted; 1080p first and native Retina per repo rules; no visibility dependent on HDR glow. |
| Performance | 0/1/4 toy markers, 4 lit+landed, 4 uplight candidates, competing aircraft grants, High Festival, low-end quality; paired day/night and off/on at same scene/time/camera/physics; distinguish CPU render, GPU, shader writes, draw calls, allocation, grants and physical tick costs. |
| Lifetime | Repeated Workshop preview edits, return to flight, resets, new fields and failed launches; no leaked World3D owner, Light3D, material, pool, signal or particle residual. |

Reuse existing tests where applicable: [lighting profile](../../app/tests/test_lighting_profile.gd), [hidden lamps](../../app/tests/test_lighting_hidden_lamps.gd), [fleet attachment](../../app/tests/test_lighting_fleet_attachment.gd), [spill receivers](../../app/tests/test_lighting_spill_receivers.gd), [field lighting](../../app/tests/test_landscape_lighting.gd). Proposed dedicated fixture names: test_toy_lighting_profile.gd, test_toy_lighting_clock.gd, test_toy_lighting_budget.gd, test_toy_lighting_receivers.gd, test_toy_lighting_lifecycle.gd. Confirm naming, runner, scoped rules and test ownership before creating. Do not claim these new tests already exist.

Retain compact evidence with exact commit, engine/backend/renderer, field, civil/solar inputs, exposure, camera, resolution, quality, grant receipt and slot profiles. Separate visual appearance, real receiver illumination, accessibility, software correctness and real-device performance. Independent review should specifically attack shared shader regressions, source-pin compatibility, dual-world preview leakage, budget priority, effect cue duplication, aircraft manual switch coupling and hidden flashes. No rendered evidence collected in this planning pass.

### 12.11 Release decisions, limits and first implementation action

Night feature defaults remain opt-in; existing aircraft lights and their saved profiles stay unchanged. First release includes one LED, two LEDs and upward lantern/canopy illumination with visible fallback; rim/Aurora are scalable visual enhancements after core markers; Festival is separately gated. Use steady markers if flash safety cannot be demonstrated. Do not market illumination as measured real-world photometry, a physical battery model, or all-renderer compatibility until qualified. No new simulation forces, native physics ABI changes, weather queries, global shader time, engine fork or extra C++ backend for lights. Start with N01a alongside TPD-01a, freeze the common configuration and observer contract, then implement N02/N03 in small commits. All choices here are proposed for review; real hardware benchmarks and actual source modifications are later implementation work.

