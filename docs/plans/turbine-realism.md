# Fuel-powered RC turbine realism and integration plan

Reviewed against main `5fa466653` on 2026-11-28. **Scope:** current turbine integration and remaining AV-05b, AV-10 and AV-18…30 work for the **2017 non-BL JetCat P100-RX** in Vantage Jet. The [aircraft guide](../AVANTI-S-PLAN.md) owns airframe status; [ROADMAP](../../ROADMAP.md) owns project priority; [turbine qualification](../turbines/qualification.md) owns measurement procedures and acceptance gates.

## 1. Objective and evidence levels

Reproduce response, fuel use, installed forces and aircraft energy for an identified engine/ECU/installation. More delay or more component equations do not establish greater realism. Distinguish:

- **Software verified:** independent equations/oracles, numerical refinement, actual-session lifecycle/replay and measured cost.
- **Evidence constrained, experimental:** sourced endpoints with declared estimates, uncertainty and supported domain.
- **Physically validated:** calibrated installed-engine observations, held-out conditions and matched flight/pilot evidence.

A catalog match, plausible sound or exact replay cannot confer physical validation. Additional engine/aircraft variants are separate work.

## 2. Implemented boundary

| Current behavior | Source and limit |
| --- | --- |
| Stage-coupled RPM | [Turbine law](../../app/physics/turbine.gd) and [session evaluation](../../app/sim/flight_session.gd) evaluate governor, thrust and gyro at stage RPM. The catalog selects RK4; omitted/`sampled` selectors retain the legacy route. |
| Finite main tank | The [liquid adapter](../../app/sim/liquid_fuel_flight.gd) consumes the RPM fuel map, derives stage mass/CG/inertia, locates usable exhaustion and commits its source latch. Fill/reset, residue and checkpoint state exist. |
| Exhaustion cutoff | Combustion thrust and fuel flow stop; RPM follows an estimated continuation of the existing deceleration schedule. This is neither an injected training flameout nor full ECU/thermal shutdown. |
| Endpoint telemetry | `FlightSession.turbine_state()` reports accepted RPM/demand, firing flag, intake velocity, combustion-gated air/fuel flow and gross/net axial thrust. EGT, starter and physical afterrun are absent. |
| Aircraft integration | Retracts, wheels/brakes/steering, runway starts and flight flaps exist under AV-09/F. Their physical identification and landing acceptance remain open. |

The [fuel standard](../FUEL-SYSTEM.md) owns current inventory, datum, fill and depletion contracts. Full ECU startup, core/EGT history, pump/supply battery, cooling/relight, hopper transfer and slosh remain unimplemented.

**Verification is source-bound.** The [October 19 recheck](../research/avanti-realism/README.md#2026-10-19-working-tree-recheck) recorded handling, gear-trace and ground failures. Later [AV-17-R4 evidence](../research/avanti-realism/AV-17-R4/README.md#verification) records 47/47 handling and 48/48 liquid-session checks, including complete traces and exhaustion. Neither receipt establishes today's full suite; do not carry the older failures forward as an undated current verdict or infer that the later run requalified every ground/trace case.

## 3. Source authority

The [AV-18 source register, R1–R13](../research/turbine-realism/AV-18/README.md#manufacturer-register) owns exact publications, dates, endpoints, page references, download hashes and applicability:

- R1 identifies the selected historical P100; R2/R3 constrain ECU permissions and stop/cooling behavior, with unresolved firmware/preset identification.
- R4–R8 compare other revisions/engines. Matching endpoints do not make their response schedules interchangeable; startup and defined thrust-transition durations differ.
- R9–R11 support multi-operating-point identification and instrumentation, not installed-aircraft calibration.
- R12/R13 supply control-volume and fuel bookkeeping principles, not proprietary maps or actual blend measurements.

The register's October baseline is historical. Do not adopt a generic “three-second turbine,” assume every down-step is faster, or infer a P100 relight option from Xicoy documentation.

## 4. Mechanism contracts

The following constraints govern extensions. Only §2 and the implemented subsets in §13 describe current runtime.

### 4.1 Radio demand and response

Trace `raw input → calibration/arming → transmitter shaping → ECU curve → target RPM → actual RPM → thrust`. Arming authorizes commands; it is not ignition. Throttle zero means running idle; STOP needs its own event. Preserve existing calibration/pause semantics and avoid applying expo twice.

Identify the steady ECU curve. A thrust-linear option must invert the accepted map between **idle and full thrust**; a zero-origin cube root need not do so. The current cube-root schedule remains an estimate. Record trim/PWM conventions rather than assuming each experiment's 0% means idle.

Separate transport latency, ECU delay, rotor acceleration and thrust response. Identify low/high-RPM schedules, acceleration/deceleration, joins and saturation; qualitative Fast/Normal/Slow names do not supply seconds. Add second-order dynamics only when held-out residuals justify them.

### 4.2 Rotor and thermal dynamics

The implemented empirical governor is:

```text
dN/dt = clamp((N_target - N) / tau_local, -R_decel(N), +R_accel(N))
```

Future ambient/mode dependence needs identified schedules. A local thrust bandwidth is not a universal RPM pole. Nonsmooth joins/events require explicit refinement rather than an assumed global RK4 order.

A proposed physical spool balance is `J*domega/dt = Q_turbine - Q_compressor - Q_loss + Q_starter`, with `omega=N*2*pi/60`. Its component maps are unavailable for this installation; keep it outside production until identifiability and held-out benefit justify the added uncertainty and cost.

A reduced thermal proposal may use `dT_core/dt=(T_equilibrium-T_core)/tau_core` and a separate `dT_egt_sensor/dt=(T_egt_physical-T_egt_sensor)/tau_sensor`. EGT is not turbine-inlet temperature. Fit heating/cooling independently; starter airflow, wind and ambient conditions matter, and a cooling starter can increase RPM. ECU thresholds/hysteresis/timeouts require a profile: catalog EGT ranges are not shutdown thresholds, and arbitrary heat penalties have no defined cause.

### 4.3 Installed force budget

```text
F_net = mdot_exhaust*V_exit - mdot_air*V_inlet + (p_exit-p_ambient)*A_exit
mdot_exhaust = mdot_air + mdot_fuel
```

Declare any small-fuel/adapted-nozzle approximation; the full catalog fuel/air ratio is about 2.3%. Assess that omission against the error budget. A calibrated surrogate does not establish a general nozzle solution or choking at all RPMs.

Apply exit force and captured-air momentum at their separate datum-relative arms. Intake velocity is local **air-relative** velocity including body rotation. A thrust tube's entrainment belongs to a defined installation control volume; do not count its momentum twice. Keep installation loss separate from airframe drag and compare bare/installed runs before changing the estimated 0.92 factor.

Current `Turbine.mass_flow()` retains the static-flow endpoint at negative axial velocity; positive axial flow adds the ram gain. That bounded surrogate does not validate reverse-flight/crossflow capture or inlet distortion. Test near-zero axial flow, sideslip and application-point kinematics. TAS, IAS, groundspeed and axial intake velocity are distinct. Turbojet integration must not acquire propeller wake/P-factor or a copied propeller reaction law.

### 4.4 Fuel and endurance

The extension balance is `dm/dt=-delivered_flow-leak+transfer`. The current single-store model has neither leak/transfer nor independently simulated pump/valve delivery. Future startup/stabilization can consume liquid; OFF/cooling with a closed valve cannot. Distinguish delivered fuel from combusted energy during flameout. Cutoff cannot erase stored rotor/core energy; trapped delivery needs an explicit line state.

Use kg/s and an identified mixture density, temperature and oil convention (“added to fuel” versus fraction of final mixture; volume versus mass). Current AV-06 fuel-map conversion uses catalog 0.80 kg/L; installed inventory uses the registry blend, not that conversion as measured density. Fuel support and viscosity/start effects require the selected profile; do not infer X52 diesel support from a family manual.

Two endpoints cannot establish a linear fuel/thrust map. Identify intermediate flow gravimetrically; transient enrichment is a separately measured, nonnegative optional term. Integrate a recorded mission with startup, unusable fuel and authored reserve policy. Remaining time must name its assumed future consumption.

The arithmetic `3.2 L / 0.39 L/min = 8.21 min` (half fill: 4.10 min) is only nominal catalog-volume bookkeeping before deductions. It is not installed runtime or demonstrated endurance.

### 4.5 Changing mass, CG, inertia and datum

Use the [shared fixed-reference fuel/mass contract](../FUEL-SYSTEM.md). Stage properties change around the immutable authored datum; filling/depletion never rebase structure or rebalance hardware. Authored liquid centroid/envelope remain estimates, not slosh.

[AV-10b's independent mechanics reference](../../research/avanti-s/av10/README.md) retains fixed-datum/moving-CG equations and outflow assumptions; it is not proof that every proposed flux term is in production. Count departing momentum once: net engine thrust already includes a control-volume balance. Neither an extra rocket term nor isolated `-I_dot*omega` is justified without the complete balance. Require positive tensors, stable geometry, independent full/half/reserve comparisons and measured cost.

### 4.6 Feed and slosh

Main-tank empty need not mean feed-line/UAT empty. A supported extension needs capacities, usable geometry, pickup, connectivity and bubble-buffer state. Pickup follows **effective body-frame acceleration**, not attitude/gravity alone. No automatic 90°-bank flameout, negative-g timer or arbitrary random fault.

Start with measured deterministic supply interruptions. Defer slosh until depletion is qualified; an identified mechanical model must account for changing distribution, forces/moments and energy/passivity. CFD/particle methods remain offline unless cheaper models demonstrably fail.

### 4.7 Atmosphere, gyro and limits

The [environment contract](../WIND-ATMOSPHERE-REFERENCE.md) already supplies optional vertical atmosphere and station-local flow. The turbine currently uses stage density and axial ram corrections. A future corrected map must use inlet **total** conditions:

```text
theta = T_total_inlet/T_reference; delta = p_total_inlet/p_reference
N_corrected = N/sqrt(theta); mdot_corrected = mdot*sqrt(theta)/delta
```

These coordinates organize maps; they do not supply a thrust exponent or justify piston dry-charge scaling. Separate atmospheric effects from ECU compensation. Qualify equal-density/different-pressure-temperature, hot/high and uniform-wind Galilean cases.

Gyro uses `H=sense*J*N*2*pi/60*axis` at stage RPM. Sense/inertia remain estimates. Additional mount torque requires rotor **and gas** angular-momentum flux, stator reaction and a consistent inertia convention. A closed propeller correction is insufficient. AV-26 may retain gyro alone; compare both senses until identified.

Engine RPM/thermal limits, airframe speed/structure and model-domain boundaries remain separate. No drag cap or breakup follows from a manual speed advisory.

## 5. Proposed ECU lifecycle

These are target simulator semantics, not current accepted fields or universal vendor firmware states.

| Mode | Required behavior and transition |
| --- | --- |
| OFF | Valve closed; thermal history retained. START requires valid supply, fuel, temperature and permission. |
| PRECHECK / PREHEAT | Profile-specific sensors, voltage, igniter/starter sequence and bounded timeout. |
| IGNITING | Metered fuel, observed light-off; abort on inconsistent RPM/EGT or timeout. |
| START_ACCEL | ECU owns acceleration, RPM/EGT limits and timeout; no pilot full-power override. |
| STABILIZE | Defined dwell and valid idle handover. |
| RUN_IDLE / RUN | Govern demand within profile limits; distinguish stop, supply fault and combustion loss. |
| LOW_IDLE / AUTO_OFF | Optional supported recovery or controlled stabilization before closure. |
| FUEL_CUT / FLAMEOUT | Distinguish delivery closure from combustion loss; preserve rotor/core energy and restart rules. |
| COOLING | Starter may rotate with valve closed; temperature/RPM/switch guards and supply-loss behavior. |
| FAULT_LOCKOUT | Latched reason; explicit permitted reset/precheck, never cleared by throttle alone. |
| RELIGHT | Optional qualified supply/RPM/EGT window, timeout and cancel; unsupported for this historical P100 until evidenced. |

Normal stop and immediate emergency cut have different paths. A cold starter-spun rotor cannot use the hot RUN thrust map. Residual hot-gas thrust and windmilling equilibrium/drag remain estimated, opt-in extensions.

First deterministic cases are usable-fuel exhaustion, commanded cut, lost combustion, failed ignition and a specified supply interruption. Voltage, overtemperature, overspeed, sensor disagreement and signal loss require profile evidence. Focus loss/pause freezes physics rather than inventing receiver failsafe. Optional training faults serialize cause, onset, duration, seed and restart policy; healthy flights gain no random flameouts. Wear, FOD, bearing seizure, coking and maintenance damage remain research.

## 6. Minimal model and optional modules

Identify the existing maps to inform thermal/history and ECU transitions. Independently qualify the implemented finite-fuel route with tank/flow observations and missions; that branch does not block thermal-kernel work. Extend installation/ambient maps with bounded data. Pump, separate ECU battery, hopper, relight and slosh are independent evidence-gated modules, not prerequisites for a verified minimal slice.

Do not evolve thrust independently while also deriving it from RPM unless the extra state represents an identified residual dynamic. A second-order offline comparator must not silently become conflicting runtime RPM/audio/fuel semantics.

Pump pressure/flow lag, saturation, head/voltage/viscosity need actual pump observations. Reusing electric infrastructure requires separate battery ownership, loads, start/cooling currents and thresholds; a propeller ESC is not a fuel pump. Receiver power-off can leave an independently powered ECU cooling only where the profile supports it.

## 7. Data and state admission

The [aircraft contract](../AIRCRAFT_CONTRACT.md) owns syntax. Current finite selection uses `capabilities.energy: finite_liquid_fuel`, `propulsion.fuel_consumption.law: turbine_map_v1` and a tank ID; `prescribed_fuel` keeps fixed mass. Generate aircraft data from [AV-06 inputs](../../research/avanti-s/av06/inputs.json) through [its derivation](../../research/avanti-s/av06/derive_physics.py), never hand-edit the generated JSON.

Extensions require exact engine/ECU identity, reference conditions/domain, ordered finite maps and interpolation/extrapolation rules, positive lag and bounded schedules, installation arms, fuel provenance and active consumers for every module. Shared schema/loader owners admit fields; unsupported inert fields are rejected.

Mutable state stays outside normalized aircraft definitions. Configure a fixed layout at accepted reset: float64 continuous RPM/thermal/fuel/supply states; explicit-tick input/ECU samples; discrete modes/latches/event order. Define continuous dwell age versus integer ECU tick timers. Serialize mode history, last qualified samples and pending events; different profiles/fills need their appropriate model/checkpoint identities.

## 8. Runtime integration

AV owns turbine kernels/tests, propulsion scenarios and research reducers; schema, session, rigid-body, weather, input, audio, HUD and crash retain their [registered boundaries](../TRACKS.md). Existing continuous/fuel/event seams are reused.

| Boundary | Extension constraint |
| --- | --- |
| Stage evaluation | One pure evaluation shared by derivatives/loads/rotor diagnostics; complete validation, no incomplete persistent cache. `AUX_RPM` is an endpoint mirror, not another rotor. Preserve existing optional wheel layout. |
| Event transaction | Locate the bounded earliest crossing; define deterministic simultaneous safety-cut/timeout/demand order; switch once and integrate the remainder. No negative accepted mass followed by a clamp. Cap iterations and refuse nonprogress. Separate local remainder precision from absolute timestamp rounding. |
| Side effects | No RNG, UI/audio signals, fuel mutation or mode changes inside RK queries. Publish once after the whole tick succeeds. |
| Trim/start | Solve actual propulsion at selected fill/environment. Airborne starts are running/settled; cold starts are explicit scenarios. Failed model/environment changes cannot fall back to stale trim. |
| Checkpoint/reload | Version layouts/identity and restore engine, fuel, weather/RNG, samples and timers. Rejected steps/configurations preserve the complete previous accepted transaction. |
| Observation | Distinguish accepted-endpoint state/engine outputs from previous-stage k1 loads in versioned metadata. |
| Compatibility | Preserve inactive families' complete trajectories and fuel/input semantics; do not alter coupled glow/electric equations incidentally. |

Native integration follows the [backend policy](../STACK.md#native-backend-policy); a requested backend is not proof of qualified coverage.

## 9. Aircraft consequences

For a declared straight-flight diagnostic with aligned thrust, path angle gamma and compatible wind assumptions:

```text
dV_ground_along_path/dt ≈ (T_net-D)/m - g*sin(gamma)
P_excess ≈ (T_net-D)*V_air
```

Wind gradients distinguish airspeed and groundspeed derivatives; climb estimates require quasi-steady conditions and actual force direction. Log force/mass before explaining speed. Level maximum speed is a stable thrust/drag intersection with feasible lift/trim, not exhaust speed or an RPM cap. Jet kinetic power is not shaft or useful aircraft power; static useful translational power is zero.

The [qualification matrix](../turbines/qualification.md#flight-comparisons) covers transitions, go-around, approach/blips, fuel state, mission exhaustion, crossflow and hot/high cases. Existing AV-09/F enables ground scenarios but does not establish physical landing acceptance.

## 10. Presentation and terminal flight

[Flight audio](../AUDIO-PLAN.md) and [audio qualification](audio-realism.md) consume accepted observations. Future mode, delivered-flow, EGT, starter and domain fields need real state first. Whine follows rotor speed; roar follows combustion/flow. Name unmodeled acoustic proxies; never extend delivery to keep sound alive. Heat shimmer/smoke/exhaust visuals cannot add forces or timing.

HUD should distinguish demand/delivery, idle/stopped, usable fuel and actual faults; forecasts disclose consumption assumptions. Keep fit coefficients and solver settings outside ordinary player flows.

Pause/menu/focus freezes physical time; reset restores the selected start, not an unrecorded refill. Crash currently holds the body. A **proposed**, separately clocked terminal engine afterrun would reuse the kernel, cut fuel, serialize/replay and pause with the product. It still needs an ownership decision and proof. Until then, fading a held audio snapshot must not be reported as physical RPM rundown or coupled post-crash body motion.

## 11. Measurement and identification

Use [turbine qualification](../turbines/qualification.md#measurement-campaign) for configuration metrology, bench/installation/flight observations, sampling, calibration, uncertainty and held-out fitting. The operator follows manufacturer procedures; the protocol defines measurements, not operating instructions.

## 12. Acceptance

[Turbine qualification](../turbines/qualification.md#acceptance-gates) is the single owner of transition metrics, investigation grid, proposed numerical/physical tolerances, independent mechanics fixtures and mutation controls. Software, physical, pilot and target-performance verdicts remain separate.

## 13. Incremental implementation sequence

Each slice needs independently attributable evidence; avoid combined turbine/fuel/aero/UI retuning.

| ID | Current status and next proof |
| --- | --- |
| AV-18 / AV-18a | Source review, manual URL/page correction and [response reducer](../../research/avanti-s/av18/response_metrics.py) delivered with 11 analytic checks; no installed-engine calibration. |
| AV-19 | Selector, strict loader/schema, stiffness preflight, state/identity and generated RK4 selection delivered. |
| AV-20 | [Continuous RPM delivered](../research/turbine-realism/AV-20/README.md); original proof used prescribed mass. Later finite-fuel evidence has its own scope. |
| AV-21 | **Pending:** identified steady/response maps, joins, run-separated validation and sensitivity. |
| AV-22 | **Pending:** thermal/history and state-specific cold/hot flow/rundown kernels outside production, including EGT sensor distinction and numerical proof. |
| AV-05b | Finite-source cutoff/rundown exists; source-backed startup, normal stop, thermal/cooling permissions and qualified restart remain **pending**. |
| AV-23 | **Pending optional:** pump and separate supply battery; measured flow/voltage/saturation/start/cooling and energy/rollback proof. |
| AV-10a | Single-store binding, residue, consumption and exhaustion implemented; tank/flow measurements and broader feed/mission qualification remain open. |
| AV-10b | Independent mechanics reference and production fixed datum/stage properties exist; distribution/outflow assumptions need physical comparison. |
| AV-10c | Fill/reset, live mass/CG/inertia, exhaustion/latch and checkpoint integration implemented; complete mission/refinement and physical acceptance remain open. |
| AV-24 | [Zero-axial capture](../research/physics-audit-2026-10-14/remediation/R03/F02-capture-vector.md) and [local-intake kinematics](../research/physics-audit-2026-10-14/remediation/R03/F07-local-intake.md) repaired. Corrected ambient maps, installed-force identification and domain qualification remain open. |
| AV-25 | **Pending optional:** hopper/pickup, deterministic interruptions, conserved transfer and effective-acceleration measurements; slosh only if justified. |
| AV-26 | Stage gyro implemented; identify sense/inertia and justify any extra mounting load with a complete momentum balance. |
| AV-27 | Basic endpoint telemetry/serialization exist; future ECU/thermal consumers and terminal-afterrun ownership/replay remain open. |
| AV-28 | Paired flight-energy/handling and ground scenarios need current-source, matched-command qualification; AV-09/F systems already exist. |
| AV-29 | **Pending:** held-out installation observations, matched flight/pilot acceptance and published uncertainty/domain. |
| AV-30 | New mechanisms need current generator/schema/fleet/full-suite, target cost, fresh-clone/export and default-selection acceptance. Existing receipts do not close that future integration gate. |

**Dependencies:** AV-21 informs AV-22 and AV-05b; existing finite-fuel measurement/mission qualification can proceed independently. Qualified source/fuel behavior supports AV-24/27, then AV-28/29 and integration under AV-30. Ground portions of AV-28 also need AV-09/ground qualification. AV-23/25/26 extensions cannot block a verified minimal slice solely because their optional mechanisms lack data.

## 14. Verification and evidence

Follow [verification scope](../tools/shared.md#verification-scope) and the configured [test pool/checked runner](../tools/shared.md#one-godot-script). Existing affected tests include `test_turbine.gd`, `test_liquid_fuel_session.gd`, `test_avanti_handling.gd` and the relevant gear/trace tests. Source/data checks include:

```sh
python3 research/avanti-s/av06/derive_physics.py --check
python3 -m unittest discover -s research/avanti-s/av18 -p 'test_*.py'
```

Inspect generator freshness before regeneration; preserve platform-float/EOL evidence. Runtime integration requires its affected boundaries and [full/platform workflow](../TOOLS.md); a documentation-only change needs source/link checks, not runtime golden regeneration. No unimplemented command is advertised here.

Keep evidence under `docs/research/turbine-realism/<step>/` and reducers under explicit `research/avanti-s/` steps. Retain source/aircraft hashes, law/presets, commands, ambient/fuel history, actual sample times, calibration/uncertainty, independent reference, complete outputs, verdict and limits. Publications are linked/fingerprinted; raw records need distribution provenance. Never re-record goldens to hide an unexplained change. Reproduce unrelated failures on their frozen baseline and record chosen consequential decisions in [DECISIONS](../DECISIONS.md).

## 15. Completion and exclusions

The minimal realism milestone requires stage-coupled response, causal shutdown/cooling, finite fuel with consistent mass properties, truthful presentation and complete lifecycle proof. It may remain experimental until AV-29 physical acceptance.

Proprietary ECU reconstruction, full liquid CFD, universal stochastic reliability, turbine structural destruction, afterburners, turboprops, vectoring, twins and new catalog variants are separate scopes. Prioritize measurable response, force, fuel and aircraft-energy behavior.
