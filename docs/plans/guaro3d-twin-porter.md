# Guaro3d Twin Porter

An experimental flyable 1.60 m RC adaptation of Luis Fernando Corado Granadillo's fictional PC-6 Twin Porter model. Track: AS-VF / GTP-01…14. [Source and credit](../../assets/aircraft/guaro3d-twin-porter/README.md) · [Generators](../../research/guaro3d-twin-porter/README.md)

**Status.** Flyable from Home with a finite 4S pack or an ideal bus, and marked experimental. It flies as **one equivalent centerline drive**: no independent engines, engine-out, propeller wakes on the wing or tail, or separate propeller strikes. Mass, aerodynamics and powertrain are estimates. Physical validation, pilot acceptance and hardware performance are open.

## Current aircraft

The [ideal](../../app/data/aircraft/guaro3d_twin_porter.json) and [pack](../../app/data/aircraft/battery/guaro3d_twin_porter_pack.json) records, written by [build_aircraft.py](../../research/guaro3d-twin-porter/build_aircraft.py), own every number.

| Area | Now |
| --- | --- |
| Source | A print-oriented mesh with 40 groups and unknown units. It gives no airfoil, propulsion, mass, balance or flight data. [Manifest](../../assets/aircraft/guaro3d-twin-porter/source-manifest.json) · [Permission](../../ASSET-LICENSES.md#aircraft-and-vehicle-resources) |
| Airframe | 1.60 m span, 0.31944 m² projected wing area, 2.0448 kg. The battery sits under the wing leading edge so a full-power run does not nose over. [Ground balance](../../research/guaro3d-twin-porter/README.md#ground-balance--4-december-2026) |
| Aerodynamics | Attached law plus wing strips, tail and body laws, ground effect and Normal rates. No slipstream block, tabulated polar or simulated flaps |
| Drive | Two identical motors as one: same Kv, half the resistance, double no-load current, rotating inertia, Ct and Cp. One pack feeds the combined load. [Decision](../decisions/flight-models.md#admit-the-twin-porter-with-an-explicit-equal-drive-approximation) |
| Model | Clipped outboard ailerons, fixed inboard panels, a tail tire separate from its fork, and two visible propellers that follow the common shaft |
| Products | Workshop, starter skin kit, telemetry ID, audio and cost records. Landing statistics are unreviewed, and Natural Random does not include it |

The equal-drive form holds only at equal duty, rpm and axial inflow inside the donor propeller table. The propeller is an enlarged [UIUC DA4052 9×6.75](https://m-selig.ae.illinois.edu/props/volume-2/data/da4052_9x6.75_3b_1084ga_5041.txt), and the motor class comes from a [BA-2814-600 sample](https://innov8tivedesigns.com/pub/propcharts/BA2814-600-Specs.htm). Neither identifies real hardware. ESC current limits and motor heating are not modeled.

**Predictions, not measurements.** Ideal-bus stall is 9.33 m/s, level maximum 26.8 m/s, liftoff 15.08 m/s after 10.9 m, and touchdown sink 0.59 m/s. [GTP-08/09 record](../research/guaro3d-twin-porter/GTP-08-09-2026-12-10.md) These flights predate the December [fleet physics changes](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md), so repeat the card before using them as a baseline.

## Open work

| Rank | Step | Output and stop condition |
| --- | --- | --- |
| 1 | **GTP-08** · baseline and diagnosis | A current baseline with complete replay and three testable handling hypotheses. Stop if source or backend identity is uncertain |
| 2 | **GTP-09** · airframe and equal-power calibration | One parameter family at a time. Without measurements, publish an estimated envelope |
| 3 | **GTP-11a** · two wakes from the common drive | Only if GTP-08 shows a material wake gap and it costs less than GTP-10. Equal power and inflow only |
| 4 | **GTP-10** · two physical propulsors | Independent shafts on one pack. Stop if atomic rollback or native parity cannot be kept |
| 5 | **GTP-11b** · wakes driven by each branch | Needs GTP-10. Never use a centerline wake as a shortcut |
| 6 | **GTP-12** · flaps, and further ground-effect evidence | Separate candidates. Defer flaps if the source hinges cannot be established |
| 7 | **GTP-13** · taildragger contact | After thrust and balance change |
| 8 | **GTP-14** · integrated qualification | Keep `EXPERIMENTAL` while any required gate is open |

Also open: a dangling `RefCounted` warning at shutdown, a one-level pixel difference in repeated blur captures, inspection of full control travel at 1920×1080, an exported-package run and landing-statistics review. The spiral mode doubles its bank in about 3.7 s. The [fixed-wing plan](fixed-wing-physics-unification.md) tracks that, the dihedral estimate and the 14 m/s cross terms.

### GTP-08 · Baseline and fault isolation

1. Record data hashes, engine and the actual backend. Keep one `.orfl` with takeoff, power change, slow flight and landing, and replay it exactly. [Log workflow](../FLIGHT-LOGGING.md)
2. Run the [flight cards](../../research/flight-test/README.md) for trim, both stalls, throttle and power steps, maximum speed, roll, rudder, modes, takeoff, landing, go-around and dead stick. Keep ideal and pack results separate.
3. At the decisive ticks record `q`, α, β, separation, tail flow, wheel loads, duty, V, I, rpm, thrust, `J` and table coverage. Many throttle-response samples already lie above the donor's last measured `J`.
4. Test the three published [hypotheses](../research/guaro3d-twin-porter/GTP-08-09-2026-12-10.md#flight-evidence-and-limits): late liftoff (balance and wheel lever, or elevator), fast roll of about 281°/s (aileron, inertia or strips) and power-on stall close to power-off (missing wakes).

### GTP-09 · Calibrate mass, aerodynamics and equal power

- **With a real flying build:** weigh it and its parts; measure pack-dependent balance, geometry, throws, servo time, motor axes and inertia through the [measurement reducers](../TOOLS.md#aircraft-measurement-reducers). Bench each motor, ESC and propeller for V, I, rpm, thrust, power and limits. Fit stall, glide, trim, modes and roll as separate constraints, and hold out one real flight.
- **Without one:** use geometry, published RC analogues and sensitivity sweeps to state an estimated envelope. Do not fit another airplane's residuals.
- Change one family in the generator and regenerate both variants. Never patch generated JSON, tune every derivative together, copy full-scale `CL_max` or hide a defect with expo.

### GTP-10 — Genuine independent twin propulsion

Add a versioned repeated-electric installation with left and right hub poses, axes, rotation signs, propeller maps, motor and ESC settings, and separate shaft states.

```text
J_i = V_axial,i/(n_i D_i)      T_i = ρ n_i² D_i⁴ C_T,i(J_i,Re_i)      P_i = ρ n_i³ D_i⁵ C_P,i(J_i,Re_i)
M_prop,external = Σ[(r_i-r_CG) × (T_i a_i) + M_prop-aero,i]
H_total = I_locked ω + Σ I_rotor,i Ω_i a_i
I_locked ω_dot = M_external - ω × H_total - Σ I_rotor,i Ω_dot_i a_i
N_asym ≈ (T_R-T_L) y_engine
```

- `n_i` is rev/s and `V_axial,i` is local air-relative flow at each hub, including body rotation.
- Solve both branch demands against one finite battery, then loads, rotor momentum and shaft acceleration together. Count each rotor's inertia once, and never add internal motor torque as an external couple. Check whether [rotor_coupling.gd](../../app/physics/rotor_coupling.gd) can own this.
- Keep the one-vehicle tick, checkpoints and rollback. Version the layout, hashes and commands. Leave the single-installation record and its recordings unchanged. Qualify reference and native stages under the [backend policy](../STACK.md#native-backend-policy).
- Rendering, audio, telemetry and damage read accepted per-branch state.

**Check before tuning.** Equal thrust at parallel mirrored hubs gives no thrust-arm yaw. The result reduces to the old aggregate only with parallel axes and equal inflow; the drawn hubs are canted in opposite directions. Swapped commands mirror the added yaw at a fixed state, but the whole airplane mirrors only if rotation signs mirror too. Branch currents sum at the same bus voltage. An engine cut does not overwrite the other shaft. A stopped or windmilling propeller has correct drag. Cutoff, one-branch faults, rejected ticks and restore keep energy and state. Add [numerical checks](../tools/physics.md#numerical-change-checks).

Only then add differential thrust or engine failure, with defined recording, arming and recovery. A small twin may be unable to climb on one motor. Do not invent a VMC or enlarge the rudder to force a recovery. In a rough estimate, one propeller makes about 4.0 N·m of yaw at stall speed against 0.75 N·m from full rudder.

### GTP-11 · Two local propeller wakes

- **GTP-11a** splits the aggregate thrust and torque equally between the two hubs. Bound or refuse sideslip, yaw and crosswind. It needs its own wing and tail law, parity and replay identity, and must not silently change the common-drive record.
- **GTP-11b** drives each wake from its own branch. Model contraction, cant, decay and partial coverage. Sample every strip and the tail at its own position, and combine overlap without counting flow twice.
- Check mirror symmetry, no wake at zero rotor loading, half and full power, engine cut, yaw, crosswind, windmilling and negative thrust. The outboard discs overlap the outer tail in projection, so measure tail interception.
- Sources: [NASA powered wing](https://ntrs.nasa.gov/citations/19940025432) for the mechanism, and [UIUC low-Re computation](https://m-selig.ae.illinois.edu/pubs/ChadhaPomeroySelig-2016-AIAA-Paper-2016-3132-LiftingSurfaces-in-PropSlipstreams.pdf), which is not measured wake data.

### GTP-12 · High lift and ground effect

The inboard panels are fixed. First show that their geometry supports real hinges. Then author flap geometry, actuator state, input and visuals together under the [flap contract](../AIRCRAFT_CONTRACT.md#controls-and-flaps), with ΔCL, ΔCD, ΔCm and stall changes at RC Reynolds numbers. Zero deflection must reproduce the clean case, and an asymmetric flap needs a modeled state or a refusal. Evaluate ground effect separately on flare, sink and rotation.

### GTP-13 · Taildragger and ground contact

Measure wheel load share, tire radius, friction, steering, compression and both propeller clearances. Compare gradual and step throttle, neutral and held elevator, crosswind, aborted takeoff, touchdown and rough ground. Separate propeller strikes need the GTP-10 rotor lifecycle. Avoiding a strike does not prove a believable rotation.

### GTP-14 · Acceptance

| Claim | Evidence on the same candidate |
| --- | --- |
| Software | Generator and loader checks, focused law checks, fault and rollback, current native/reference parity, exact replay and CI |
| Handling | Matched flight cards per version. Same-tape comparison only where the state layout is compatible |
| Physical | Identified build with measured inputs and held-out flights. Set error bands from instrument and flight scatter before comparing. Otherwise call it an estimated design |
| Pilot | At least three experienced fixed-wing RC pilots, each flying both versions twice in counterbalanced order with the same radio, rates, field and weather. Score takeoff, power change, coordination, slow flight, stall, approach and landing |
| Product | Native selection, exported package, real devices, both rotors, hinges and audio at a verified resolution, and session cost against the [roadmap gates](../../ROADMAP.md) |

## References and transfer limits

| Reference | Use |
| --- | --- |
| [Guaro3d concept](https://cults3d.com/en/3d-model/game/twin-porter-aircraft-concept-guaro3d) | The modeled shape. Its full-scale subject is unverified |
| [Pilatus chronicle](https://www.pilatus-aircraft.com/assets/media/10-History/Pilatus_Chronik_2023-EN.pdf#page=9) ([German](https://www.pilatus-aircraft.com/assets/media/10-History/Pilatus_Chronik_2023-DE.pdf#page=9)) | Pilatus flew a real PC-8D Twin Porter, HB-KOA, on 15 November 1967, without series production. The best lineage clue. This model does not claim to reproduce it |
| [PC-6/B2-H4](https://www.pilatus-aircraft.com/assets/files/Model-Building-Plans/PC-6-Model-Building-Plan.pdf#page=2) · [Twin Otter 400](https://www.vikingair.com/sites/default/files/Viking-Twin-Otter-Series-400-Technical-Specifications-R-01-2018.pdf#page=2) · [Do 28 A-1](https://www.sust.admin.ch/inhalte/AV-berichte/48.pdf#page=4) | Full-scale mechanisms. No coefficient transfers |
| [E-flite Twin Otter 1.4 m](https://assets.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/dw5169d4cd/Manuals/EFL32050_EFL32075_MANUAL_EN.pdf#page=3) | RC size, preflight checks and gentle throttle and rotation advice. Its nosewheel, counter-rotation and stabilization prevent copying balance or throws |
| [UIUC low-Re airfoils](https://m-selig.ae.illinois.edu/pubs/McGranahanSelig-2003-AIAA-2003-4067-LRN-Airfoils.pdf#page=2) · [UIUC section data](https://m-selig.ae.illinois.edu/uiuc_lsat.html) · [UIUC propellers](https://m-selig.ae.illinois.edu/props/propDB.html) | Chord Reynolds number is about 124,000–357,000, so full-scale polars do not apply |
| [FAA multiengine handbook](https://www.faa.gov/sites/faa.gov/files/regulations_policies/handbooks_manuals/aviation/airplane_handbook/14_afh_ch13.pdf) · [AC 23-8C](https://www.faa.gov/documentlibrary/media/advisory_circular/ac_23-8c.pdf#page=84) | Engine-out test concepts |
| [FAI F4 judging guide](https://www.fai.org/sites/default/files/2026-06/SC4_volume_CIAM_F4_Scale_2026.pdf#page=92) | Prompts for pilot review of the whole flight, not a score |

## Delivered steps

| Step | Result |
| --- | --- |
| GTP-01 | Source, hash and permission record |
| GTP-02 | Estimated RC installation, [planform reducer](../../research/guaro3d-twin-porter/measure_planform.py) and inventory |
| GTP-03 | Equal-drive approximation |
| GTP-04 | Articulated model and product integration |
| GTP-05 | [Physics, model, launch and native checks](../../research/guaro3d-twin-porter/validation.json), and [corrected belly probes](../../research/guaro3d-twin-porter/README.md#reference-flight-checks--30-november-2026) |
| GTP-06 | [Presentation efficiency](../../research/guaro3d-twin-porter/README.md#presentation-efficiency--30-november-2026) |
| GTP-07 | [Battery and ground balance](../../research/guaro3d-twin-porter/README.md#ground-balance--4-december-2026) |
| GTP-08/09, first slice | [Rate-moment reference repair](../research/guaro3d-twin-porter/GTP-08-09-2026-12-10.md) |
| FWU-31…34, 38, 39 | [Ground effect, Normal rates](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md), [tail camber](../research/fixed-wing-unification/FWU-33-twin-porter.md) and [cross terms](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md) |
