# RC glow engine realism: two-stroke and four-stroke

**Status:** experimental two-stroke (2T) and four-stroke (4T) installations are implemented, playable and software-tested. Calibration is inferred from manufacturer data. Matched measurements, pilot acceptance, mounted vibration, execution on a Mac and the 500 µs tick target remain open.

**Prefix:** NITRO, under ROADMAP M4. This plan owns open work, contracts and acceptance. Related documents:

| Topic | Home |
| --- | --- |
| Current configuration, law identity, controls | [Glow engine guide](../GLOW-ENGINES.md) |
| Installed-flight evidence | [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| Shared shaft and propeller balance | [Propulsion core](../PROPULSION-CORE-PLAN.md) |
| Audio | [Audio realism plan](audio-realism.md), [glow audio evidence](../research/glow-engines/NITRO-audio/README.md) |
| Initial manufacturer sources | [NITRO-00](../research/glow-engines/NITRO-00/README.md) |

## Open work

| Work | Steps |
| --- | --- |
| Pilot review of the [weaker 55AX and 61FX Stiks](../research/glow-engines/glow-stik-thrust-trial-2026-12-25.md), in the simulator since 2026-12-25, and the same trial for the FS-64V Stik, whose thrust is probably too high too | NITRO-2T, NITRO-61FX, NITRO-4T |
| Matched torque, flow, thermal and throttle-step data for each family, then calibration against it | NITRO-2T-01, 2T-03, 4T-01, 4T-03 |
| Held-out bench and flight runs, plus experienced-pilot evaluation | NITRO-2T-04, 4T-04, NITRO-03 |
| Mounted vibration and measured mechanical amplitudes | NITRO-2T-02c, 4T-02c |
| Production shaft ripple: the offline pressure oracle exists, but work closures differ and pressure data is absent | NITRO-02c |
| Measured carburettor curves below 40 % stick ([a 65AX test](../research/glow-engines/published-bench-tests.md#throttle-stick) supports the law above that), in-flight idle rpm and the propeller's windmilling speed | NITRO-06 |
| Glassock fuel-flow discrepancy (25–35%) | NITRO-06, fuel owner |
| Measured tank pressure and spray-bar position | NITRO-05 |
| Matched 61FX data. Decide whether the Stik adopts the cambered propeller section after flight cards, a dive check and a tachometer reading ([comparison](../research/fixed-wing-unification/FWU-36-powered-response.md#glow-throttle-closure-and-the-61fx-propeller)) | NITRO-61FX |
| Tick cost: two old [pending patches](../../research/glow-engines/perf/README.md) must be rebased on the current native path. Endpoint firing-only evaluation also needs an owner decision | NITRO-04 |
| Full event and load timing on an isolated host, macOS execution, complete regression and release qualification | NITRO-03, 04 |

Data acquisition can proceed alongside software work. Keep an unavailable measurement visible as an open gate.

## Scope and binding decisions

- **Both families are mandatory.** Each needs its own research, calibration and validation. Lowering a 2T rpm limit or changing its sound does not make a 4T.
- **Baselines:** O.S. MAX-55AX (2T) and O.S. FS-64V (4T), each with an identified silencer, fuel and at least two suitable propellers. Saito FA-82B, YS FZ115S, YS DZ170 and ENYA SS35EX TN broaden the research but do not inherit a calibration. If matched data cannot be obtained, replace the engine within its family with documented evidence; never drop that family's gate.
- **Estimates are allowed for candidates,** with provenance and uncertainty. They do not satisfy physical acceptance.
- **Rich 2T "four-stroking" stays `glow_2t`.** Missed fires lower the audible cadence but do not add valves or a 720° cycle. A true `glow_4t` keeps its cycle when it misfires.
- **Do not infer glow fuel or a two-stroke cycle from the old `glow_prop` name.** It also covers the P-51 gasoline installation. Preserve legacy, electric and turbine routes and checkpoint identities.
- **No assumed ranking.** Do not encode universal torque, efficiency, temperature or fuel-flow differences between families.
- **Outside the first delivery:** wear, maintenance, CFD, elastic mounts, multi-engine aircraft and fuel slosh.

Source and tests live in [`app/physics/glow/`](../../app/physics/glow/), `app/tests/test_glow_*.gd` and [`research/glow-engines/`](../../research/glow-engines/). Regenerate aircraft data through its generator. Coordinate shared propulsion, simulation, schema, audio and catalog changes with their owners.

Glow installations can admit propeller normal force, P-factor moment and a quasi-static slipstream. Smooth or transported wakes are still refused ([installation contract](../../app/physics/glow/installation.gd)).

## Research and modeling coverage

These ten areas apply to **both** family dossiers, profiles and validation reports. Magnitudes must come from engine-specific evidence.

| Area | Two-stroke | Four-stroke | Required evidence |
| --- | --- | --- | --- |
| Torque and power | Ports, scavenging, crankcase charge and exhaust | Valve timing, volumetric efficiency, pumping and valve-train losses | Torque and power versus rpm; separate peaks and uncertainty |
| Throttle response | Fuel transport, rich clearing and lean hesitation | Intake transport, mixture lag and cycle spacing | Command, barrel and rpm steps in both directions |
| Combustion dynamics | One opportunity per revolution; missed fires | One opportunity per two revolutions; cam and valve phase | Cycle work, cadence, losses and variability |
| Propeller compatibility | Approved sizes, load and inertia | Independent sizes and rpm limits | Two identified props; coefficient coverage |
| Fuel consumption | Burned fuel plus scavenging loss | 720° delivery; YS feed systems distinct | Flow, composition, density and endurance |
| Idle and stalling | Plug heat, mixture window, rich clearing | Longer firing interval, pumping and valves | Warm idle envelope and shutdown boundaries |
| Temperature and cooling | Evaporation, friction, exhaust and airflow | Independent heat partition and cooling | Sensor location, warm-up, cool-down and airflow |
| Sound and vibration | Exhaust order 1 and missed-fire subharmonics | Exhaust order 0.5 plus valve orders | Tach-synchronized audio and vibration with mount context |
| Aircraft dynamics | Acceleration, takeoff, climb and cruise | Same maneuvers with its own mass and props | Thrust, reactions and independent flight data |
| Configuration | Model, ports, feed, plug and fuel | Model, valves, feed or boost, plug and fuel | Versioned profile, units, sources and domain |

Dossiers: [NITRO-2T](../research/glow-engines/NITRO-2T/README.md), [NITRO-4T](../research/glow-engines/NITRO-4T/README.md).

## Evidence and calibration protocol

Identify the exact engine revision, displacement, exhaust, plug, fuel by volume, oil, propeller, rotating inertia, tank and feed geometry, atmosphere and run-in condition. Preserve source hashes and page references. Resolve conflicting manuals; do not average them.

Manufacturer rpm ranges and rated power constrain a profile. They are not a torque curve or an installed prediction. Record whether power is PS or hp, and derive torque only at a stated point with `Q = P/Ω`. Thrust and rpm alone cannot identify shaft power.

**Minimum acquisition for each family**

1. Shaft torque at eight or more stabilized speeds, from low speed through high-speed falloff, plus throttle and mixture sweeps. Record thrust separately. Do not extrapolate to idle or rest.
2. Two documented propellers, five steady throttle positions and repeated idle→mid, mid→WOT, WOT→mid and WOT→idle steps. Measure the servo separately. Reuse [VAL-7b](../research/validation/VAL-7b/README.md) for diagnostics; the engine need not follow a first-order lag.
3. Weighed or calibrated fuel flow at idle, cruise and high load, with density, duration, mixture transitions, exhaustion and usable tank volume.
4. Head and case temperature, ambient temperature and cooling airflow during warm-up, steady load, reduced cooling and cool-down.
5. Tach-synchronized exhaust audio and vibration at idle, mid, WOT, transitions, rich running and shutdown. Separate propeller noise and mount resonance, and keep recording rights.

Retain raw data, calibration, repeated runs, sensor lag, exclusions and covariance. Hold out whole runs and at least one propeller combination **before** fitting. Fit the families independently, and constrain loss, inertia and propeller values so a flexible torque fit cannot hide a wrong model.

## Physical contracts

### Shaft, propeller and aircraft coupling

For constant rotating inertia `I_s`, body shaft axis `a`, relative shaft speed `Ω` and body rate `ω_b`:

```text
I_s (Ω_dot + a · ω_b_dot) = Q_combustion - Q_mechanical - Q_pumping - Q_prop
n = RPM / 60;  Ω = 2π n;  J = V_axial / (n D)
T = Ct(J, Re, ...) ρ n² D⁴
P_prop = Cp(J, Re, ...) ρ n³ D⁵
Q_prop = P_prop / Ω = Cp(J, Re, ...) ρ n² D⁵ / (2π)   [rotating domain]
P_brake = (Q_combustion - Q_mechanical - Q_pumping) Ω
```

- Measured **brake torque** already includes losses. Do not subtract friction or pumping again.
- Throttle does not prescribe shaft rpm. Acceleration follows net torque and real inertia, not a family lag.
- All loads use the same integration-stage state. Count shaft acceleration and torque reaction once.
- Do not add a family-specific thrust or climb multiplier.
- A recommended propeller size is not proof of coefficient coverage. Report unsupported rpm, J, Re and Mach queries.
- Handle stopped, windmilling and zero-speed cases without dividing by zero. Reverse rotation is refused.

### Two combustion families and time scales

For `r` crank revolutions per cycle, `f_opportunity = RPM/(60r)` per cylinder and mean indicated torque is `W_cycle/(2πr)`. Use `r = 1` for 2T and `r = 2` for 4T. The families keep separate charge, pumping, loss and stability laws; shared interpolation is fine. YS boost or pump injection needs its own law.

A 2T firing frequency can exceed the 240 Hz physics Nyquist limit. Feed the body tick-integrated work and resolved low-frequency modulation; never sample crank pulses once per tick. Runtime is a mean-cycle model, checked against the [360°/720° oracle](../research/glow-engines/NITRO-02/cycle-oracle.md). Document any unresolved shaft ripple.

### Throttle, mixture, fuel and lifecycle

- The carburettor barrel restricts flow through an isentropic nozzle and can choke. Fuel feed responds to apparent gravity, tank level and driving pressure.
- A healthy tuned engine must not receive invented hesitation. Any random cycle variation uses checkpointed streams advanced only by accepted events.
- Keep engine mode separate from shaft motion. Starvation, mixture misfire, low heat, low rpm and overheating are distinct shutdown causes.
- No fuel or ignition means no positive combustion torque. Throttle cut differs from idle, and opening the throttle cannot restart a stopped engine.
- Unburned and burned fuel both leave the tank. Do not infer flow from brake power with constant efficiency. Find exhaustion without negative fuel.
- Mass, CG, inertia, force arms and momentum change consistently as fuel leaves. Legacy prescribed-fuel aircraft remain distinct from finite-fuel ones.

### Heat

```text
C_head T_head_dot = heat_to_head + friction_share - cooling - conduction
cooling = h(local_airflow, installation) A (T_head - T_ambient)
```

Account separately for chemical energy, evaporation, shaft work, exhaust, storage and cooling. Dry oxygen drives naturally aspirated combustion while moist density loads the propeller. Label estimated failure temperatures; never use a hidden stall timer.

### Profiles, state and presentation

Each profile identifies the family, engine revision, geometry, maps and loss meaning, charge and fuel system, thermal values, rotating parts, supported propellers and audio orders. Physical quantities carry `{value, unit, kind, source}`. Missing mandatory data blocks flight; there is no generic combustion fallback. Loaded profiles are immutable.

Checkpoints restore profile identity, shaft, phase, fuel, mixture, temperature, mode, failure cause and random state atomically. Telemetry reuses stage results.

Audio follows successful fires: single-cylinder 2T is `RPM/60`, 4T is `RPM/120`, and blade pass is `blades × RPM/60`. The 4T also needs its own exhaust and valve character. Audio, smoke and vibration consume physics and cannot change it.

## Milestones and proof register

"Software verified" does not mean physically validated. The families are calibrated and accepted separately.

| Step | Outcome | Evidence |
| --- | --- | --- |
| NITRO-00 | Initial sources, gaps and conflicts | [NITRO-00](../research/glow-engines/NITRO-00/README.md) |
| NITRO-01, 01a | Closed aircraft extension, generator, state and trace; standalone profile foundation | [NITRO-01](../research/glow-engines/NITRO-01/README.md), [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| NITRO-02a | Coupled shaft and propeller; stopped and windmilling events | [NITRO-02](../research/glow-engines/NITRO-02/README.md), [propeller modules](../research/glow-engines/NITRO-02/propeller-modules-analysis.md) |
| NITRO-02b | Finite tank with variable mass, CG and inertia | [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| NITRO-02c | Mixture and heat accounting, cycle events; ripple open | [Cycle oracle](../research/glow-engines/NITRO-02/cycle-oracle.md) |
| NITRO-2T-01 | MAX-55AX dossier; matched acquisition open | [NITRO-2T](../research/glow-engines/NITRO-2T/README.md) |
| NITRO-2T-02a, 2T-02b, 2T-02c | Ported model, lifecycle, generated Stik, two props and audio; mounted vibration open | [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| NITRO-2T-03 | Candidate calibration: rated power and a conditional APC 12×7 static fit, transferred to 13×6 | [NITRO-2T](../research/glow-engines/NITRO-2T/README.md) |
| NITRO-2T-04 | Numerical validation; physical and pilot gates open | [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| NITRO-4T-01 | FS-64V dossier; matched acquisition open | [NITRO-4T](../research/glow-engines/NITRO-4T/README.md) |
| NITRO-4T-02a, 4T-02b, 4T-02c | 720° mean cycle, lifecycle, generated Stik, two props and audio; mounted vibration open | [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| NITRO-4T-03 | Candidate calibration: independent rated-power anchor and inferred maps | [NITRO-4T](../research/glow-engines/NITRO-4T/README.md) |
| NITRO-4T-04 | Numerical validation; physical and pilot gates open | [NITRO-02](../research/glow-engines/NITRO-02/README.md) |
| NITRO-03 | Both installations playable from start to cut. 48-trial pilot protocol prepared but not performed; Mac execution open | [Pilot protocol](../research/glow-engines/NITRO-02/README.md#nitro-03-pilot-review-protocol) |
| NITRO-04 | Fleet, performance and release qualification open; cruise-trim preparation delivered | [Cruise trim](../research/glow-engines/NITRO-02/README.md#cruise-trim-preparation-nitro-04-2026-10-26), [cost history](../../research/glow-engines/perf/README.md) |
| NITRO-05 | Fuel feed from tank level, acceleration and pressure; inputs estimated | [Source](../../app/physics/glow/fuel_feed.gd), [test](../../app/tests/test_glow_fuel_feed.gd) |
| NITRO-06 | Throttle as a flow restriction; installation format v2 | [NITRO-06](../research/glow-engines/NITRO-06/README.md) |
| NITRO-06-R1, 06-R2 | Faster iterative root solve and repeated-root reuse; superseded by R3 | [R1](../research/glow-engines/NITRO-06-R1/README.md), [R2](../research/glow-engines/NITRO-06-R2/README.md) |
| NITRO-06-R3 | Owner-approved closed-form root; settles the R1 tolerance question | [R3](../research/glow-engines/NITRO-06-R3/README.md) |
| NITRO-61FX | MAX-61FX installation for the Stik; R1 extends dive support and R2 adds the muffler-installed variant used by the Extra | [Dossier](../research/glow-engines/NITRO-61FX/README.md) |

## Separate validation scenarios

Name the engine, fuel, plug, exhaust, propeller and atmosphere for every run. Calibration and validation runs must differ. Numerical fault cases do not require running real hardware beyond its limits.

| Scenario | Two-stroke | Four-stroke |
| --- | --- | --- |
| NITRO-2T-V01 / NITRO-4T-V01 | Torque sweep and two loaded-prop equilibria match held-out data | Independent sweep and equilibria; verify 720° work |
| NITRO-2T-V02 / NITRO-4T-V02 | Warm idle, repeated idle↔WOT and advancing-prop unloading | Same commands with its own response and pumping |
| NITRO-2T-V03 / NITRO-4T-V03 | Rich four-stroking and mixture failures; one opportunity per revolution | Healthy and misfiring 4T; one per two revolutions. Phase and cadence tests separate both from rich 2T |
| NITRO-2T-V04 / NITRO-4T-V04 | Flow sweeps and endurance; scavenged fuel depletes the tank | Independent flow; no half-flow assumption. Saito data never substitutes for FS-64V |
| NITRO-2T-V05 / NITRO-4T-V05 | Warm-up, reduced cooling and recovery | Independent thermal behavior |
| NITRO-2T-V06 / NITRO-4T-V06 | Cut, starvation, exhaustion, stopped prop and windmilling; no phantom restart | Same with 4T compression and cycle history; inertia does not vanish at shutdown |
| NITRO-2T-V07 / NITRO-4T-V07 | Ground acceleration, takeoff, climb, cruise, punches and engine-out glide | Same maneuvers with its own prop, mass, CG and inertia |
| NITRO-2T-V08 / NITRO-4T-V08 | Native sound and vibration orders, including irregular firing | Distinct exhaust and valve signature; blinded listening |

Compare both the **actual installed builds** and a labelled synthetic fixture with equal airframe, mass and atmosphere. The fixture isolates propulsion; it does not imply that the engines weigh the same. Changing only the audio must leave every flight state byte-identical.

## Acceptance criteria and completion gates

### Software and numerical acceptance, applied independently to 2T and 4T

- **Equilibrium:** torque residual `≤ 1e-10 · max(1, |Q_engine|, |Q_prop|)` N·m at supported smooth points. Reject unbracketed or unstable starts and report multiple roots.
- **Propeller power:** for positive thrust and nonnegative axial inflow, shaft power exceeds `T (V + sqrt(V² + 2T/(ρA))) / 2`. Screen estimated propellers with a 5% margin and reject impossible loads at runtime. This is a physical lower bound, not proof of map accuracy.
- **Refinement:** 240 Hz results stay within 0.1% mean rpm, 0.5% shaft work and fuel, and 0.5 K of a converged reference. Events are bracketed within one tick. Tighten a limit that exceeds one tenth of its physical budget.
- **Conservation:** angular momentum, work, energy and fuel fixtures have relative residual `≤ 1e-8` with declared scales.
- **State:** reset, pause, restore, reload and failed-step rollback are deterministic. Audio toggles and 30/60/144 FPS preserve physics. Mismatched profiles are refused visibly.
- **Audio:** shaft, firing and blade orders are within 1% at constant rpm, without clipping, dropouts or combustion pulses after cut beyond acoustic decay.
- **Fault checks:** disposable copies detect double-counted torque or losses, missing 720° phase, rpm/rps errors, skipped fuel, wrong family and aliasing.

### Physical acceptance, two separate reports

These are **proposed budgets**, not achieved results. Freeze the envelope, repeat count, uncertainty and tolerances before fitting.

| Metric | Target on held-out runs |
| --- | --- |
| Stable loaded operation | Rpm within 3%; torque, power and thrust within 10%; idle assessed separately. Torque and power are one measurement, not two confirmations. |
| Throttle dynamics | Rise and fall within 15% or 0.05 s, whichever is larger; normalized rpm RMSE ≤5%; measured hesitation, overshoot and shutdown reproduced |
| Fuel | Mean flow and usable-tank endurance within 10%; correct depletion |
| Temperature | Steady sensor temperature within 10 K; warm-up and cool-down time within 15%; failure boundary inside its repeatability interval |
| Flight | Takeoff distance, climb, cruise speed and longitudinal acceleration within 10% on identified installations; engine-out included |
| Sound and vibration | Correct orders; bands, modulation and amplitudes within predeclared source tolerances |

Expanded measurement uncertainty should be at most one third of the acceptance budget. Report every held-out point, failure and extrapolation. Widen a tolerance only through an owner-reviewed evidence decision made before retuning. Missing observations leave the corresponding gate open.

At least one named, experienced pilot familiar with each real baseline evaluates idle transitions, takeoff, climb, cruise, loading, engine-out, sound and endurance. Combine labelled real-reference comparison with blinded, randomized simulator A/B trials, and keep muted handling separate from audio-on trials. Accept a family when no material unexplained discrepancy remains. Do not force a preference between families.

### Release gate

Both families need a playable calibrated installation, profile provenance, supported-propeller coverage, full lifecycle behavior and separate passing physical and pilot reports. Software success or convincing sound cannot close NITRO-2T-04 or NITRO-4T-04.

Measure idle or misfire, high load, advancing propeller, finite fuel, thermal and event-heavy cases on the accepted target machine. Meet the 500 µs physics tick with p50, p95 and event tails; report audio cost separately. Preserve legacy goldens unless an intentional physical change is explained and validated. Consolidate this plan into the glow guide only after both families and the release gates are complete.
