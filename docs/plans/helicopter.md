# Helicopter plan (HELI)

**Next: make the articulated electric HX-700 flyable.** The X-Cell research trainer stays available as the regression control. The [helicopter guide](../HELICOPTER.md) describes what exists today: controls, current physics, recording, the inspector and the laboratory stands. The [roadmap](../../ROADMAP.md) owns project priority.

Two tracks start now. Close the known ground-yaw and low-speed gaps in the laws that own them. In parallel, choose one real HX installation and measure the path from stick to blade and from battery to shaft. Extra gain, faster servo animation or a catalog entry cannot show how the aircraft responds.

**Sections:** [gates and order](#delivery-order-and-flight-admission) · [low speed and wake](#low-speed-wake-and-descent) · [rotor fidelity](#rotor-fidelity) · [wind](#wind-atmosphere-and-ground-effect) · [powertrain](#electric-drive-and-autorotation) · [actuators](#achieved-actuators-and-articulated-hx-700) · [radio and control](#radio-programming-and-flight-control) · [ground start](#ground-start-and-landing) · [impacts](#impacts) · [recording](#recording-and-replay) · [performance](#performance) · [presentation](#presentation-and-sound) · [HX data](#hx-700-data-contract) · [reuse](#what-to-share-across-vehicles) · [acceptance](#acceptance) · [step register](#verification-and-work-register)

<a id="14-ground-start-and-aerobatic-3d-execution-plan"></a>

## Delivery order and flight admission

The [rotorcraft reader](../../app/physics/rotorcraft_data.gd) names six blockers. HX-700 flight needs all of them. Until each has its own proof, the profile stays laboratory-only.

| Required capability | Evidence that opens the gate |
| --- | --- |
| `identified_fbl_rotor_dynamics` | The bare head, damping and cross-axis response are identified separately from the flybarless (FBL) controller, sensors and delays. Held-out frequency responses are predicted in both directions at more than one head speed. |
| `achieved_servo_states` | Four measured actuators drive one mechanical solution. Loaded steps, mixed-axis saturation, tracking, release and restored pose reproduce. Physics and display agree on achieved pitch. |
| `freewheel_and_power_off_energy` | Identified drive and rotor groups, one-way transmission and tail topology. Pack, shaft and body work reconcile through spool, overrun, engagement, autorotation and flare. |
| `signed_inversion_envelope` | Valid ranges for RPM, pitch, advance ratio, descent, flap, density and rates. Both signs, vertical crossings, reversals and out-of-domain behavior are checked on independent data. |
| `ground_start_lifecycle` | HX center of gravity (CG) and skids, pad clearance, rest, pickup, abort, liftoff, landing, stop, restart, radio recovery and repeatable checkpoints across admitted weather. |
| `HX700_flight_response_validation` | A named matching aircraft and control setup, measurement uncertainty, independent flight records and acceptance bands set in advance. Agreement with the trainer or an inspector pose does not count. |

### Work packages in dependency order

| Order and owner | Deliverable and stop condition |
| --- | --- |
| 1 · HELI-20-H01, H02, HELI-09e, M5, NK | Pin reference and native X-Cell controls, accepted traces and rejected trials. Characterize powered yaw against restraint first, then the low-RPM domain and wake seams. Allow only proven combinations or explain the refusal. Record the cost baseline before changing arithmetic. |
| 2 · HELI-02/03/10–12/35/36a–b, AS | Freeze **one** parts list, mass frame, gearing, blade and radio setup. Generate a versioned laboratory configuration. Measure component stands and reserve independent validation runs. Can start with package 1. |
| 3 · HELI-13a/15a–c/17a, D6, SF | Prove four achieved actuators and the linkage against the rig. Add sampled FBL, channel ownership, switch recovery, state and tape in separate changes. Actuators must not advance on rejected ticks. |
| 4 · HELI-07a–b/08/17b, EL, BAT | Prove electrical, governor and one-way transmission stands separately. Then couple them to achieved loads, signed momentum, stop and power events. Reject missing equipment and incompatible topology. |
| 5 · HELI-04-R2/R3, 05b, 06d, 18/22/24/36c | Combine packages 3–4 with qualified low-speed and signed aerodynamics. Solve trim, sensitivities and modes. Clear upright and inverted flight cards in the lab with an envelope report. |
| 6 · HELI-19a/20a–e/21a/33a, GP, CR | Demonstrate the full HX pad and airborne lifecycle, failure rollback and collision envelope. Ground fixtures can come before maneuver qualification. |
| 7 · HELI-25c/26a/27–31/34/35/36d, AS, UI, NK | Qualify the articulated flight display, performance, pilot and independent response evidence. Then review the gate change and a separate catalog entry through Home, direct launch, restore and packages. Optional effects can follow. |

Each package records source identity, cases, negative controls, residuals or traces, cost change and remaining limits. A failed HX experiment must leave the trainer selectable. For a deliberate shared fix, keep the original baseline, explain the change, version incompatible state, recheck every affected aircraft and protect airplane golden flights.

## Low-speed, wake and descent

The [guide](../HELICOPTER.md#low-speed-and-wake-boundaries) explains the startup blend and the ground-start refusal that now protects it. The refusal limits the exposure. It does not qualify the aerodynamics.

| Open issue | Experiment and acceptance |
| --- | --- |
| **HELI-20-H02 / A20.** The stopped disc gives zero rotor force, and the startup estimate fades into a law that crossflow can make invalid. | Sweep Ω both ways around both endpoints and the pole, including adjacent representable values, no wind, crosswind, signed collective, body rates and residual wake. Record each member's validity and weight, T, Q, flap derivatives, energy, tail cap and accepted or refused tick. Reject unsupported combinations until a supported overlap exists. |
| **HELI-04-R1/R3.** The C = 0.75 jump remains in the baseline law. The M = 0.95 test used instability 1, which no current profile uses. | Locate state-dependent crossings in both directions and during thrust reversal. Compare with the [prescribed-event oracle](../research/helicopter/HELI-04-R1/README.md), whose largest seam errors at 240 Hz were 0.01155635 m/s unsplit, 0.00105767 with known splits and 0.00037627 with local refinement. Keep the 0.001 m/s gate and bound simultaneous events. |
| **WNEW-03.** [Finite wake coverage](../research/helicopter/HELI-06d/README.md) removes the measured load jump at w = vi. | Check the estimated reach and immersion against measured tail, fin and stabilizer responses. Include low through-flow and oblique entry and exit. |
| **WNEW-04.** [Wind-axis projection](../research/helicopter/HELI-06d/README.md) removes the pitch-rate discontinuity of the flap state in pure sideflow. | Check lateral flap sign and gain on independent flight data. Extend the [crossing tests](../../app/tests/test_heli_flow_crossings.gd) to measured cyclic and RPM sweeps. |

**Why H02 matters.** The [recorded 15 m/s mean plus 8 m/s gust](../research/helicopter/HELI-20/README.md#a20-rotor-runtime-reporting-2026-11-08) flew 740 accepted ticks before refusal. The failed trial was at 16.722899 rad/s and rollback restored 16.651486. A 15 m/s mean with a 3 m/s gust failed instead on tail trim, because the trainer pivoted on its skids. Diagnostics need the trial's actual hub velocity.

**Approach.** Build dimensional section loads at low tip speed from a rotating and parked stand, including wind torque, signed pitch and reverse flow. Define physical validity margins for both laws and blend only where *both* are valid. Otherwise stay on one qualified law or refuse with a reason. Never evaluate an invalid law and multiply it by zero. Check continuity of force, torque, derivatives and work along the trajectory. Keep the pole guard, actual wind and rollback. Expose failed-trial diagnostics on the native route.

**Descent.** The scalar wake lag is a simulator extension. Test powered recirculating descent, loss of authority at low RPM and a rotor driven by upward flow as separate cases. A windmill branch alone does not prove autorotation, and full-scale observations give no RC sink-speed threshold or reason to add random shake.

## Rotor fidelity

Choose the next extension by the response error it explains, the data it needs and its measured cost.

1. **Identify first.** Measure drag, inertia, stiffness, inflow time and tail authority at matched conditions. Use the [small-scale hover cautions](https://ntrs.nasa.gov/citations/19900011009) and the [RC validation library](../research/flight-dynamics/rc-validation-library-2026-10-18/helicopters/README.md).
2. **Collective steps or skewed-flow moments still wrong?** Compare scalar lag with uniform plus two first-harmonic inflow states ([Peters and Haquang](https://ntrs.nasa.gov/citations/19890032254)). Test hover symmetry, overshoot, skew limit, signed thrust and convergence. A moving wake needs its own descent treatment.
3. **High advance ratio or power reversals dominate?** Evaluate fixed radial/azimuth quadrature with measured section polars, twist, cutout and finite blades. Resolve reverse flow and compare with an independent offline reference. Dynamic stall, lag hinges or elastic modes need matched hysteresis or vibration data.
4. **Explicit blades alias.** One blade sample per 240 Hz tick cannot represent the HX second harmonic or either tail fundamental. Use mean, harmonic or converged quadrature in real time. [NASA HVAB](https://rotorcraft.arc.nasa.gov/HVAB/) data checks methods on a different rotor.
5. **HELI-06d, tail.** The [pitch-rate sweep](../research/helicopter/HELI-06d/README.md) checks the restored −h·q term in forward velocity at the tail. Test pitch saturation, thrust limit and falling RPM separately. A [2026 rotor–tail study](https://www.sciopen.com/article/10.7527/S1000-6893.2026.33384) describes a delayed reduced-order wake model. Compare a bounded version with the present instantaneous estimate, including restore and out-of-range refusal.

The mean-disc model omits local stall, compressibility, reversed sections, coning, elastic modes and blade-vortex loads. Its thrust cap and constant drag cannot identify them. Check `F·vrelative ≤ 0` for passive airframe terms, and do not apply blockage or wake losses twice.

### Independent rotor power check

[Harris, NASA/CR-20205001147, Appendix A](https://ntrs.nasa.gov/api/citations/20205001147/downloads/Harris%20CR-20205001147_Final_7_1_2020.pdf) tabulates Knight and Hefner hover data. At solidity 0.04244, tip speed 251.3 ft/s and tip Reynolds number 267,825, fit `CP = CP0 + k CT^(3/2)/√2` from two points: CP0 = 0.0000540 at zero pitch and k = 1.415663 at 6° (CT 0.002210, CP 0.0001580). With no further fitting:

| Pitch | Measured CT | Measured CP | Computed CP | Error |
| --- | ---: | ---: | ---: | ---: |
| 2° | 0.000437 | 0.0000625 | 0.00006314 | +1.03% |
| 4° | 0.001240 | 0.0000955 | 0.00009771 | +2.31% |
| 8° | 0.003250 | 0.0002470 | 0.00023947 | −3.05% |
| 10° | 0.004235 | 0.0003455 | 0.00032988 | −4.52% |
| 12° | 0.004950 | 0.0004390 | 0.00040262 | −8.29% |

This tests a power-curve shape, not OpenRC performance or pitch-to-thrust, and k does not transfer to either aircraft. For HELI-03/05b, test pitch → thrust and torque with consistent inflow, hold out whole RPM and collective sweeps, and vary Reynolds number, tip Mach, planform and root losses. The source is [ambiguous about root cutout](../../external%20Audits/helicopter-improvement-lab-rotor-servo-freewheel-3e652a8.md) (0.150R or 0.167R).

## Wind, atmosphere and ground effect

Today the session accepts [uniform, steady and gusting wind only](../WIND-ATMOSPHERE-REFERENCE.md#helicopter-multirotor-airship-and-ground-vehicles). Proposed for M5 and HELI-06d:

1. **Uniform flow first.** A common shift of wind and aircraft must change nothing. Check equal relative flow at different headings, quartering wind, tailwind, vertical gust, crosswind pirouette and gust timing during startup or hold. Tail response depends on wind relative to the boom and wake; avoid fixed yaw kicks by compass sector. The [FAA handbook](https://www.faa.gov/sites/faa.gov/files/regulations_policies/handbooks_manuals/aviation/helicopter_flying_handbook/helicopter_flying_handbook.pdf) gives mechanisms, not RC thresholds.
2. **Then spatial fields.** Adapt the [fixed-wing point sampler](../../app/physics/wind_aircraft_flow.gd) and [environment](../../app/sim/environment.gd). Query each station at its own position and exact stage time. Hold one field realization through retries. Store seed, epoch, turbulence endpoints and interpolation policy. Require continuity across cells, gust edges and restores, and use local density everywhere.
3. **Disc sampling.** Test a cheap sampler (center weight ¼, six points of ⅛ at √(2/3)R, from [A23](../../external%20Audits/CONSOLIDATED-AUDITS.md)) against analytic fields and a converged disc integral. Compare local **loads**, because averaged velocity loses variance and moment arms. Rotate the stencil to detect bias.
4. **Ground effect.** The [level-flight wake estimate](../research/helicopter/HELI-20/landing-2026-12-27.md#ground-effect) now attenuates the correction during translation. Both aircraft sit on the lower clamp of h/R (about 0.445 and 0.428 at rest), so near-pad feel cannot be identified from the formula. Check slopes, partial support over an edge, inverted negative thrust, crosswind wake displacement and tail immersion. [T-REX 450 L hover PIV](https://www.mdpi.com/2073-8994/12/2/196) supports flow checks. Flight over water needs its own evidence.

Verify Home filtering and direct launch separately, including a refused hot/high trim, and record the field actually flown.

## Electric drive and autorotation

Today one governed torque source drives one geared shaft. [HELI-07](../research/helicopter/HELI-07/README.md) records 167.729 rad/s, 1,338.8 W and 0.962 N·m at a solved trainer hover, with 1.780 N·m of main-shaft reserve. That is modeled authority. [HELI-08](../research/helicopter/HELI-08/README.md) covers the coupling:

```text
b = Σ Ij nj aj          Ieq = Σ Ij nj²          h = Ω b
Ieq Ω̇ + bᵀ ω̇ = η n Qsource − Qloss − Qmain − ntail Qtail
effective shaft inertia = Ieq − bᵀ J⁻¹ b
```

Body moments already include the aerodynamic couples, so do not add an engine reaction again. The rotor cannot yet turn faster than its motor.

### Electrical and governor stands (HELI-07a)

| Module | First implementation and visible failure |
| --- | --- |
| Pack and bus · BAT-08/12/26 | Reuse the [pack model](../../app/physics/battery/pack_ecm.gd): `Vbus = OCV(SOC,T) − Ibus R0 − ΣVp − Ibus Rwire`, `dVp/dt = (Ibus Rp − Vp)/(Rp Cp)`, `dSOC/dt = −Ibus/(3600 CapacityAh)`. Solve one consistent current for every load at each stage. Keep weak-cell, heat and polarization state. A receiver pack is separate. |
| Motor · EL | Start from [electric_motor.gd](../../app/physics/electric_motor.gd): `I = max(0,(d Vbus − rpm/Kv)/R)`, `Kt = 60/(2πKv)`, `Q = Kt(I − I0)`; ideal bus draw is dI. Keep battery current, winding current, mechanical speed and electrical RPM distinct. Add limits and derating only with evidence. |
| ESC | Model endpoint calibration, spool, duty and rate bounds, current against time, low-voltage cutoff, loss of commutation and heat per identified device. Reuse the [supervisor](../../app/physics/battery/esc_supervisor.gd). Electrical active freewheeling is not a mechanical one-way bearing. No regeneration without a supported controller and sink. |
| Receiver/BEC | Sum servos, FBL, receiver and accessories on the regulated rail. Include droop, brownout threshold **and duration**, and reboot only when observed. Separate receiver outage, traction cutoff and RF loss. |
| Governor | One authority per bank: external FBL, ESC, or explicitly ungoverned throttle. Ramp the target. Use measured speed error, bounded integral, optional collective/cyclic feed-forward and rate limits. Change bank without a jump. Detect stale RPM, overspeed and exhausted duty. |

References: [Hobbywing Platinum 180A HV V5](https://www.hobbywing.com/en/uploads/file/20240426/f2e8dad2a4854c8d5fead05690184769.pdf) and [Rotorflight governor](https://doc.rotorflight.org/2.4/configurator/tabs/governor/). Expose their behaviors only on compatible installations. Vendor knob values are not SI gains.

**HX sizing.** [HELI-25b](../research/helicopter/HELI-25b/README.md) declares 12S, 44.4 V, 530 rpm/V and 3.5 kW. No pack, BEC, ESC, winding model or temperature data is installed.

- 2,100 head rpm needs **20,236 motor rpm** and gives **10,338 tail rpm**. Back EMF alone needs about 38.18 V, 86.0% of nominal. Below that voltage the ideal motor cannot supply positive current.
- If 3.5 kW is mechanical power, the ideal current is at least 78.8 A. The provisional 0.92 gearbox would deliver 14.64 N·m before losses. No duration or capacity follows.
- [Scorpion's 535 Kv HK5-4525](https://www.scorpionsystem.com/catalog/helicopter/HK5_series/HK5_45/HK5_4525_535_6x36/) (532 g, 115 A continuous, 230 A for two seconds) is a comparison only. Nothing shows it is installed.

**Identification order.** Pack voltage against charge and temperature, pulse resistance and relaxation. Then motor Kv, no-load loss, winding resistance and torque-current response, separate from ESC and wiring losses. Then transmission efficiency, inertia and drag from torque steps and coast-down. One RPM decay gives only a loss-to-inertia ratio. Reserve different packs, temperatures and collective sequences for validation.

### Two speeds and one-way coupling (HELI-07b/17b)

Declare which shafts stay geared when the motor stops. A tail on the main side keeps authority in autorotation; a source-side or independent tail does not share that energy path. With both speeds referred to the rotor (Ωs = Ωmotor/n):

```text
gap = Ωr − Ωs ≥ 0       transmitted torque C ≥ 0       gap C = 0
Is Ω̇s = Qs − C          Ir Ω̇r = C − Qload        (fixed-body bench)
Cwhen_locked = (Ir Qs + Is Qload)/(Is + Ir)
```

Qload is **positive when resisting**, `Qs = n Qmotor` before losses, and source inertia reflects by n². Release when the locked solution needs negative C. When the source catches the rotor, locate equality and solve again. In flight, use one coupled mass matrix with a momentum column per speed. In the two-inertia fixture an inelastic catch loses `½ Is Ir/(Is+Ir) (Ωs − Ωr)²`; an exact zero-slip catch loses nothing. The [external freewheel experiment](../../external%20Audits/helicopter-improvement-lab-rotor-servo-freewheel-3e652a8.md) uses the opposite load sign.

**Acceptance.** Prove complementarity, no reverse drive, matched power across ratios, nonnegative losses and correct reactions through catch, liftoff, throttle reduction, overrun, restart, stop and chatter edges. Test invalid initial states and coincident cutoff and stop events.

**Power-off flight.** Reconcile potential, translational, coupled rotational, elastic and electrical energy with aerodynamic work and dissipation, per control volume. Track RPM, sink, glide, flare energy and yaw control to touchdown. Hold never forces a speed, sink rate or instant recovery. [Stanford's RC autorotation study](https://ai.stanford.edu/~pabbeel/pubs/AbbeelCoatesHunterNg_aaoarch_iser2008.pdf) is a method precedent on a different aircraft.

<a id="811-articulated-hx-700-delivery-integration"></a>

## Achieved actuators and articulated HX-700

The [stands](../HELICOPTER.md#hx-700-laboratory-stands) prove the timing law and rig geometry with synthetic rates. The live controller still uses instantaneous servo positions: the [swash kernel](../../app/physics/rotorcraft/swash.gd) maps `c+l` to the front servo and `c−l/2 ± √3 r/2` to the rear ones, and [electronics](../../app/physics/rotorcraft/electronics.gd) clips and decodes that mix at once. Clipping couples the axes: c = 0.9, l = 0.4 requests [1.3, 0.7, 0.7], and clipping leaves collective 0.8 and longitudinal 0.2. Three filtered pilot axes therefore cannot replace three loaded servos.

1. **Data per actuator.** Neutral pulse, travel, direction, protocol, arm length, lever ratios, limits, rate, delay, torque-speed curve, voltage and load. Swash and tail hardware are separate. Use the [Savox plan](savox-servos.md) for evidence and the [servo plan](servo-dynamics.md) for the loaded law. No-load speed and stall torque do not give a loaded response.
2. **Signals.** Keep requested, mixed, limited and achieved values separate for three swash outputs and the tail. Feed saturation back to the controller.
3. **Time.** Use continuous stage states or exact evaluation under a held target. Never run four full servo updates in one RK4 tick. Add hinge load, inertia, backlash, friction and rail draw where a test needs them, using the linkage Jacobian. Check near-singular travel, asymmetric reversal and jams.
4. **Geometry.** Compute swash position from horns and rods, then grip pitch against shaft phase: `θ(ψ) = θ0 + θ1c cos ψ + θ1s sin ψ + residual`. Map it to the rotor law after a signed cyclic sweep. The tail chain is separate. Start all outputs at rest or solved trim and restore every delay and rate state.

**Rig transfer.** Keep the [HELI-25](../research/helicopter/HELI-25/README.md) source, the [HELI-25b](../research/helicopter/HELI-25b/README.md) revision (26 inspected poses), the [HELI-25c](../research/helicopter/HELI-25c/README.md) neutral export (108 nodes, 78 meshes, nine link pairs) and the [HELI-26a](../research/helicopter/HELI-26a/README.md) motion (31 driven frames, four horns) distinct. The IlGoblin manual is a class reference only. Check the [asset register](../../ASSET-LICENSES.md) and [source manifest](../../assets/aircraft/hx-700/source-manifest.json) before distribution.

- **Axes.** The source uses nose/left/up. Convert to structural aft/right/up with [−x,−y,z] and to body forward/right/down with [x,−y,−z] after locating the CG. Keep `airplane`, `propeller` and hinge names. Record local rest transforms: a world point cannot serve as a local pivot.
- **Motion.** Mast and gearbox stay fixed. The outer swash tilts and translates, the inner ring spins, grips feather once, the tail slider translates and its yoke spins. Disc tilt differs from blade feather and coning. Resolve the source's 53.13° virtual phase against the physical mixer before adding any compensation.
- **Limits disagree.** The laboratory profile allows ±0.24 rad collective (about ±13.75°) and 0.05 rad cyclic (about 2.86°). The inspector allows ±13° and a 10° ring. Decide whether each number means horn, blade, harmonic or virtual command before binding. Do not hide it by clipping the visual.
- **Checks.** Sweep signed collective, cyclic ring, tail, mixed limits, gear phase, link adjustment and full turns. Preserve the rig's known sensitivities: about −0.07° cyclic-induced mean shift, 2.12° tracking difference for +1 mm on a head link and −4.50° neutral tail shift for +1.5 mm on the tail rod. Keep the [2 µm closure test](../../assets/aircraft/hx-700/articulated/README.md) and the last valid pose on failure. Measure play and backlash separately.
- **Elastic bench.** Its [skid and canopy modes](../research/helicopter/HELI-26a/elasticity.md) must not add stored energy or stiffness to flight a second time.

<a id="phase-3-controls-and-electronics"></a>

## Radio programming and flight control

Today's four-stick route stays the default (HELI D6). Extending it needs explicit input, recorder and model contracts.

### Profile editor and setup exercise

1. **Signal source.** Keyboard, rate gamepad, calibrated USB joystick, receiver bridge or later a virtual transmitter. Show raw endpoints, center, reversal, stick mode and resolution. Accept Modes 1–4 by function. Verify every sign through the whole chain.
2. **One owner per transformation.** Basic uses simulator curves and rates. A transmitter-shaped path bypasses only the curves the radio supplies and keeps FBL stabilization. Direct-servo input must declare servo order, pulse scale and gyro owner. Refuse double swash mixing, double governor, conflicting rates and missing safety channels. Never infer shaping from a vendor ID.
3. **Map by function.** The [radio monitor](../HELICOPTER.md#eight-channel-radio-monitor-heli-15c) order is one example. Rescue, cut, gain and trainer takeover need more inputs or local actions. Never drop or invent an arm or hold channel. Capture all commands in one versioned frame.
4. **Banks.** Normal, Idle 1 and Idle 2 are user names with separate FBL and governor profiles. A bank is not arming. Validate finite, ordered curves, bounds and zero-pitch pickup, and preview both sides of a switch.
5. **Motor-inhibited monitor.** Plot raw → calibrated → shaped → channel → sample age → setpoint → correction → limited position → achieved angle → blade pitch. Save a versioned local draft with diff and revert. Never write to the connected transmitter.
6. **Recovery.** Reuse [JETI maintained AUX semantics](jeti-support.md) with hysteresis and a fresh baseline. Require deliberate arm and pickup after reconnect or profile change. A held switch must not cycle modes every tick or count as two confirmations. Cancel stale requests on pause, loss or changed input.

The [EdgeTX display plan](radio-display-edgetx.md) covers a paused fixed-wing fixture. Add a helicopter lesson only after board, model and channel evidence.

### Controller and signal timing

- Timestamp receiver, sensor, controller and servo frames separately. Commit new memories once per accepted tick. Keep the trainer's continuous heading law unchanged.
- Compare rate PID with derivative on filtered measurement, setpoint feed-forward, acceleration limits, cyclic phasing and gain scheduling by rotor speed. Tail feed-forward needs an identified map. Do not use gains to hide wrong inertia or linkage signs.
- Model gyro bias, noise, delay, clipping and vibration only from documented spectra. [Fast RPM](https://doc.rotorflight.org/stable/setup/rpm-measurement/) can use a sensor or bidirectional DShot; slow ESC telemetry suits display. [RPM notches](https://doc.rotorflight.org/stable/setup/rpm-filters/) add delay. A 240 Hz controller cannot claim kilohertz firmware fidelity.
- Represent delay with timestamps and bounded queues in checkpoints. Interpolated render frames cannot supply missing measurements.

| Optional mode | Command, limit and test |
| --- | --- |
| Mechanical flybar or gyro, direct cyclic | Pilot commands blade cyclic. Compare rate damping with heading hold, trim drift and pirouette stops. Keep flybar dynamics distinct from an electronic law. |
| Rate / acro / 3D | Center commands zero rate without leveling. Test vertical crossings, inverted hover, quaternion sign and continuous pirouettes. |
| Angle / trainer / horizon | Bounded tilt or blended leveling. Declare inverted policy, integrator transfer and authority. Test diagonal input and transitions under load. |
| Rescue | Leveling, leveling with collective, or altitude-triggered recovery. Specify attitude choice near 180°, limits, minimum rotor energy, timeout and stick handback. Cut and hold take precedence. |
| Onboard navigation | Deferred until an estimator, sensor faults and actuator limits are supported. |

**Proposed failure precedence.** Host disconnect, focus loss or an invalid device pauses and blocks arming. Terminal impact stops flight. While running, disarm, cut or invalid power beats any drive request, then hold, then governed commands. Rescue uses only the authority available. Bank changes cannot release a latch. Test cut plus bailout, rescue plus hold, invalid switch groups, changes while paused and device replacement with sticks high.

An optional **virtual receiver** can model sampling, quantization, latency, jitter, bursts and stale channels. Direct USB has no RF hop, so do not add latency twice to a measured bridge. Distinguish held positions, lost-link flag, BEC reset, gyro fault, servo jam and device removal ([Rotorflight failsafe](https://doc.rotorflight.org/2.4/configurator/tabs/failsafe/), [failure framework](failure-mode.md)).

Show head speed, pitch, voltage, current, temperatures, governor margin, link quality and saturation **only when modeled**. Separate simulator truth, noisy estimates, stale data and replay.

**System references, reviewed 16 December 2026.** They inform design and do not identify HX hardware.

| System | Useful point |
| --- | --- |
| EdgeTX [USB](https://manual.edgetx.org/color-radios/model-settings/model-setup/usb-joystick), [curves](https://manual.edgetx.org/color-radios/model-settings/curves), [CCPM](https://manual.edgetx.org/v2.8/b-and-w-radios/model-select/heli-setup) | USB can expose mixed channels and switches. For FBL, send separate unmixed functions. |
| [ExpressLRS switch modes](https://www.expresslrs.org/software/switch-config/) | Channel packing changes resolution and age. Full modes at 100 or 333 Hz are useful resampling cases. |
| Rotorflight [2.3 / firmware 4.6.0](https://github.com/rotorflight/rotorflight-firmware/releases/tag/release%2F4.6.0), [2.4 radio](https://doc.rotorflight.org/2.4/radio/), [adjustments](https://doc.rotorflight.org/2.4/configurator/tabs/adjustments/), [modes](https://doc.rotorflight.org/stable/configurator/tabs/modes/) | Polar rate shaping, battery profiles, charge estimates, separate collective and throttle. Keep 2.3 and 2.4 facts apart. |
| [Rotorflight setup](https://rotorflight.github.io/rotorflight-lua-edgetx-suite/pages/helicopter_setup/), [ArduPilot swash](https://ardupilot.org/copter/docs/traditional-helicopter-swashplate-setup.html) | Orientation, servo order, travel, phasing, ring and tail type are separate settings. The FBL unit usually owns the mix. |
| [Spektrum FC6250HX](https://www.spektrumrc.com/on/demandware.static/-/Sites-horizon-master/default/dw0d534149/Manuals/SPMFC6250HX-Manual-EN.pdf), [BEASTX banks](https://wiki.beastx.com/index.php?title=Manuals%3ABXFbl%3ABankSwitch%2Fen) | Show conflicts when one input has two functions. Show rate, governor and stabilization banks separately. |
| [Spirit JETI](https://manual.spirit-system.com/index.php/Jeti_Integration), [automatic rescue](https://manual.spirit-system.com/index.php/Rescue_%28Automatic%29/en) | Separate configuration from flight authority. A rescue switch cannot guarantee recovery. |

## Ground start and landing

<a id="pad-placement-and-support"></a>

### Pad placement and support (§14.2–§14.3)

The [ground-start solver](../../app/physics/rotorcraft/ground_start.gd) and [support record](../research/helicopter/HELI-20/ground-support.json) implement this section for the trainer. The 6 × 6 m Club pad is 6 m from the pilot and 3 m south of the near runway edge. The runway spans N 9–21 and E −50 to +50 m. Preserve the N = 4.5 m barrier opening, airplane starts and parked fleet. The rotor and skid reach is 1.04351 m plus a 0.75 m margin, inside an authored 1.25 m envelope. Effective friction is an estimated 0.35.

- **Clearance.** Check the whole sweep, with heading, tilt and takeoff path, against pilot, barrier, people, parked models, lamps, vegetation, slopes and water. Support and display share one terrain and material footprint, with no hidden plane or silent airborne fallback. Other pads need their own layout.
- **Support.** Solve height, roll and pitch from actual CG, skid points and normals with nonnegative reactions. Level equal load gives `δ = mg/(4k)`: 2.010 mm for the X-Cell and 1.821 mm for the provisional HX. Check all six residuals.
- **Arrivals.** [HELI-20 drop comparisons](../research/helicopter/HELI-20/landing-2026-12-27.md) cover sub-tick phase, inclined and powered approaches, and refinement. Measure force versus deflection and rebound on the actual gear before claiming calibrated landing limits.
- **Friction.** Direction-independent, no adhesion on release, and `Ft·vt + dUbristle/dt ≤ 0`. Test wet and dry, breakaway, side drift, one-skid lift, slopes, tip-over and material seams before claiming support beyond the qualified pad.
- **Targets.** Force residual below 10⁻⁴ mg, moment below 10⁻⁴ mgR, under 1 mm CG drift and 0.1° attitude drift after 60 s of calm rest. Check dynamic rollover about a stuck skid. Ground resonance needs blade lead-lag and gear data.

### Remaining qualification (HELI-20-H01, 20a–e)

- **Constrained yaw.** The trainer's [heading rule](../HELICOPTER.md#lifecycle-and-constrained-yaw) removes the reversed target after supported manual yaw. Still test release at several RPMs, partial support, pivoting, airborne yaw and immediate landing. Record commanded and achieved yaw, integral, tail pitch and the first free yaw acceleration. Reject a delayed opposite kick, hidden upright restraint or an unexplained loss of takeoff direction.
- **Cycles.** Run at least ten consecutive ground → spool → lift → hover → land → hold → stop cycles **per admitted condition** without reloading. Keep the [recorded trainer gates](../research/helicopter/HELI-20/README.md#repeated-ground-flights): peak altitude 0.9–1.5 m, radius under 2.5 m, hover error under 0.15 m, touchdown under 0.35 m/s. Add weather extremes, abort, cut, failed arm, dropped radio, pause, restore in every state, crash and restart. The 30/30 result is a scripted trainer run.
- **Refuse** unauthorized drive, unexpected liftoff, numerical restart and ambiguous pickup. Negative collective must stay available with the motor running.

## Impacts

[Current limits](../HELICOPTER.md#impacts-and-wreckage) come from the [detector](../../app/physics/rotorcraft/impact_detector.gd), [rotor terrain check](../../app/physics/rotorcraft/rotor_disc_terrain.gd) and [HELI-33](../research/helicopter/HELI-33/README.md). Keep testing just below, at and above 20 rad/s on **each** rotor, slow-main/fast-tail cases and 40 mm of skid travel.

1. **Thin obstacles and slow rotors.** Integrate a phase interval from accepted shaft history, and sweep blade spans with chord, thickness and flap bounds. Compare with dense independent geometry for both spins, near misses, tail-first hits and moving obstacles. Distinguish proven clearance from an unresolved search.
2. **Contact response.** Compute velocity from translation, rotation and shaft motion at the contact. Compare impulse, work, sliding and rebound per material pair. Keep stable part IDs and refuse ambiguity across solid, scenery and water.
3. **Damage.** Skid yield, bent spindle, gear or link jam, imbalance, and blade or tail loss need evidence. A damaged aircraft that keeps flying must change loads, mass and control through a verified law. Until then keep terminal behavior. Link [damage dossiers](../aircraft/damage-cost-dossiers.md) and [repair estimates](crash-damage-economics.md) by component ID only.
4. **Calibration.** Separate skid compression tests from whole-body impacts, as in [NASA's Wasp skid study](https://ntrs.nasa.gov/citations/20070031763). Its loads are not RC limits.

## Recording and replay

**HELI-17a with ONE-3d (proposed).** Add a helicopter command tape using the [packet framing](../../app/sim/orfl_packet.gd) and the [quad log](../../app/sim/multirotor/flight_log.gd) pattern. Store checkpoint, installation and law hashes, world, engine, actual backend, clock and ordered commands with switch positions, confirmations, holds, faults and seeds. Verify accepted bytes, event order and final tick on the matching backend. Refuse incompatible or incomplete files and keep historical fixtures. A changed law on the same tape is an open-loop comparison; retest device conditioning and pilot adaptation live. Exercise disk-full, interrupted finalization, retry and discard.

## Performance

**Gate P is open.** The [95th percentile of 120-tick batch means](../research/simulation-state/Gate-P/README.md) must be ≤500 µs for each aircraft and regime ([roadmap](../../ROADMAP.md#phase-h--state-contract-and-measured-headroom), [native criteria](native-kernel-roadmap.md#targets-and-stop-rule)). Include airborne, powered ground, sustained contact, active wake and electrical events. Earlier HELI targets were medians of ≤150 µs for four rotor-load evaluations and ≤400 µs near the pad. Project settings cap catch-up at 12 steps; keep the clock and cap.

These results have different scopes. Do not add them or treat them as current:

| Evidence | Result |
| --- | --- |
| [HELI-09](../research/helicopter/HELI-09/README.md), compact aerodynamic evaluation, Ryzen 5900X | 131.089 → 88.7605 µs. The historical target near 37 µs stayed open. |
| [HELI-20](../research/helicopter/HELI-20/README.md#performance), October Windows reference session | p50/p95 µs: stopped 2,022/2,553, spooling 2,063/2,904, governed 2,024/2,841, airborne 1,201/1,596. Governed maximum 13,515. A [stage experiment](../research/helicopter/HELI-20/optimization/README.md) kept bytes but timing was inconsistent. |
| [HELI-33 detector](../research/helicopter/HELI-33/checks/performance/RESULTS.md), single run | Field ground p50/p95 1,918/2,460 → 897/991 µs. Empty airborne regressed 134/194 → 313/350. |
| [NK-13](../research/native-kernel/NK-13/README.md#the-helicopter) diagnostic | Per airborne tick: four stage calls, 64 allocations in stages and 97 in `set_heli_tick_context`. |
| [M1 tour](../research/god-test/2026-12-12-m1-vehicle-loading.md), single pairs | Loading 4.26 → 2.71 s. Motion FPS 44.6 → 41.4 and 1% low 38.5 → 24.5, uncontrolled. |

In order:

1. **Measure the actual route.** Record requested and installed evaluator, fallback reason, call counts, binary, data and hardware.
2. **ONE-7b.** The [adapter](../../app/sim/native/helicopter_stage_adapter.gd) copies trim into every tick's context. Prepare installation, trim and terrain once per accepted generation and pass only bounded dynamic values. Test reset, changed trim or weather, refusal and restore. Aim for zero steady allocations. [Owner](one-engine-propulsion.md)
3. **Profile the stage boundary** with the [NK-10 ledger](../../research/native-kernel/ledger/README.md): crossings, dictionaries, copies, validation, inflow roots, tail trim, contact and events. Never reuse loads from an earlier stage.
4. **Collision and observers.** Early exits need a conservative clearance proof. Compare trace, HUD and writer costs on and off. Do not lower controller or collision rate to hide spikes.
5. **A wider native call** only after attribution, with identical events, state, water, error and rollback behavior and the full [native gates](../../research/native-kernel/README.md#normal-flight-backend-selection).

**Protocol.** Use the [host policy](../tools/test-hosts.md), [common workloads](global-performance-visual-quality.md#baseline-protocol) and [helicopter-hover campaign](one-engine-qualification.md#campaign-and-platform-checks). Alternate A/B order on one quiet target and keep an unaffected control. Measure stopped, spool, governed, liftoff, low and clear hover, forward flight, reversals, descent seams, coast, scenery, near water, impact, reset and recorder finalization. Include ten-minute hover, pirouette and supported power-off runs to catch drift, latches and memory growth. Aim for p95 frame time ≤16.67 ms on a declared 60 fps workload.

## Presentation and sound

The [flight visual](../../app/render/rotor/heli_rotor_visual.gd), [blur profile](../../app/render/rotor/heli_rotor_blur.gd), night kit, [FPV mount](universal-fpv.md) and two-layer [audio](../AUDIO-PLAN.md) exist. Graphics choices must leave simulation bytes unchanged. Proposals:

- **HELI-25c/26a, articulated visual.** Keep the 675,534-triangle master and the 345,236-triangle, 208-surface inspection export separate. Bake procedural materials, strip study controllers, merge static surfaces and hide small parts by distance. Keep every moving frame and damage group. Check transforms, materials, rights, draw calls, memory and load spikes in a fresh package.
- **HELI-26, blur.** At 1,800 rpm a two-blade rotor turns 180° per 60 Hz frame and can look stationary. Integrate blade occupancy over exposure, near `N c(r)/(2πr)`. Test a 20°–90° crossfade, stopped blades, edge-on views, sorting and a faint shadow at 0/300/600/900/1,200/1,595/1,800/2,100 rpm and 30/60/144 fps.
- **HELI-27/28/32, wash.** Drive a visual field from thrust, hub, disc normal, density, height and wind, using the [HELI-01 wall-jet estimates](../research/helicopter/HELI-01/README.md) (peak near 1.75R, about 1.8vh, fading by three diameters). Test h/D = 0.3, 1, 2, skew and reversal. Dust only on loose ground. Spray and brownout physics are deferred. Exhaust needs a combustion installation.
- **Effect budget.** Full detail under 30 m, half to 80 m, minimal beyond, as provisional tiers. Stay within 2,000 particles, six emitters, 12 extra draws and 1.5 ms p95 at 720p; measure 1080p separately. [Smoke](../SMOKE-PLAN.md)
- **HELI-29/30, sound and cues.** Derive blade-pass sound from actual phase and load, and separate motor, gear, freewheel, servo and skid sounds. A blade-slap cue needs acoustic evidence. Optional warnings: RPM, governor, contact, envelope, hold, sustained tail limit (provisional 0.3 s) and low-crossflow descent, without implying a validated hazard. Review English and Spanish on the ground, hovering and inverted, day and night, at 5–50 m.

## HX-700 data contract

The [X-Cell](../../research/helicopter/xcell/derive.py) and [HX](../../research/helicopter/hx700/derive.py) generators own these values. X-Cell data describe an **instrumented** aircraft; the [estimate table](../research/helicopter/HELI-16/README.md) marks surrogate terms. HX values are declarations or estimates. Generated files: [trainer](../../app/data/aircraft/xcell_60_research.json), [candidate](../../app/data/aircraft/hx700_electric_3d_experimental.json), [schema](../../app/data/schema/openrc-rotorcraft-v2.schema.json).

| Quantity | X-Cell .60 SE surrogate | HX-700 laboratory |
| --- | ---: | ---: |
| Mass, kg / locked inertia, kg·m² | 8.2 / 0.18, 0.34, 0.28 | 5.2 / 0.095, 0.24, 0.27 |
| Two main blades, radius / chord, m | 0.775 / 0.058 | 0.700 / 0.056 |
| Two tail blades, radius / chord, m | 0.130 / 0.029 | 0.105 / 0.025 |
| Main hub above CG / tail aft, m | 0.235 / 0.910 | 0.190 / 0.920 |
| Lift slope per rad / section drag / thrust cap | 5.5 / 0.024 / 0.0055 | 5.7 / 0.014 / 0.008 |
| Effective flap parameter / cyclic gain / hub spring, N·m/rad | 0.8 / 4.2 / 54 | 2.8 / 4.5 / 85 |
| Nominal main speed, rad/s / rpm | 167 / 1,595 | 219.91 / 2,100 |
| Source and tail speeds over main speed | 8.3 / 4.66 | 9.636364 / 4.923077 |
| Source torque, N·m / power, W / gear efficiency | 1.2 / 1,800 / 0.90 | 1.652 / 3,500 / 0.92 |
| Skid stiffness per point, N/m / damping, N·s/m | 10,000 / 190 | 7,000 / 155 |

Derived at ρ = 1.225 kg/m³ and g = 9.80665 m/s²:

| Computation | X-Cell | HX-700 |
| --- | ---: | ---: |
| Disc area, m² / loading, N/m² | 1.887 / 42.62 | 1.539 / 33.13 |
| Ideal hover vh, m/s / induced power, W | 4.17 / 335 | 3.68 / 188 |
| Tip speed, m/s / crossflow at μ = 0.15, m/s | 129.43 / 19.41 | 153.94 / 23.09 |
| Main / tail blade-pass frequency, Hz | 53.16 / 247.72 | 70 / 344.62 |
| Main rotation per 240 Hz tick | 39.87° | 52.50° |
| Effective flap lag, ms | 119.8 | 26.0 |
| Reflected inertia, kg·m² / stored energy, J | 0.0798 / 1,113 | 0.08736 / 2,112 |
| Energy released by a 10% RPM drop, J | 211 | 401 |

The lighter HX has lower disc loading but stores more rotor energy, so blade mass, the coupled tail and the clutch decide collective response and flare. Verify blade mass before trusting the difference. The short HX flap lag comes from an estimated parameter and does not predict feel.

Rules for new data, on top of the [rotorcraft v2 contract](../AIRCRAFT_CONTRACT.md#experimental-rotorcraft-boundary):

1. **Mass.** Fix the physical datum and CG with the battery installed. Sum parts with parallel-axis shifts. Check closure, positive principal moments and triangle inequalities. Split locked inertia and relative shaft momentum once. Recalculate after moving a pack or changing blades.
2. **Installation.** Tie component IDs to coordinates, signed axes, tooth counts, belt paths, pole pairs and voltage ranges. Check ratio loops, directions and clearances. Blade length or a "700" label does not fix the rotor radius.
3. **Validation.** Compile immutable contexts outside the hot loop. Reject nonfinite values, unknown laws, conflicting governors, impossible pitch/servo combinations and missing capabilities. In Workshop, preview differences and sources before one atomic accept.
4. **Evidence.** Keep part and revision, instrument, uncertainty, conditions, rights, transformations and held-out run IDs. Extend reader, schema, generator, consumers, native eligibility and rejection tests together.
5. **Scope.** First support the two-blade, variable-pitch, geared-tail layout. Belt or torque-tube compliance, other heads, motor tails, direct drive, multiblade, flybar and glow each need their own mixer, load, inertia and contact models. Coaxial, tandem, intermeshing and compound layouts need separate wake studies.

## What to share across vehicles

All families run one [simulation kernel](../STACK.md#boundaries-and-data-flow). Apply the [ONE decision test](one-engine.md#decision): share a component only when inputs, units, timing, state ownership, failure behavior and physical meaning match. Exercise a second real installation and keep a negative control. Implementation order is in [propulsion](one-engine-propulsion.md) and [physics](one-engine-physics.md).

| Existing capability | Reuse | Boundary |
| --- | --- | --- |
| Fixed-wing [motor](../../app/physics/electric_motor.gd), [supply](../../app/physics/electric_supply.gd) and [pack](../../app/physics/battery/pack_ecm.gd) | Motor, pack, charge and supervision math; cyclic and BEC loads on one bus. | [Electric](../ELECTRIC-PROPULSION-PLAN.md) and [battery](battery-realism.md) plans own changes. Compare an electric airplane and keep the glow Stik. BAT-08, BAT-12 and BAT-26 are proposals. |
| Fixed-wing [actuators](../../app/physics/control_actuators.gd) and [interval flight](../../app/sim/servo_interval_flight.gd) | Slew and lag math, event timing, units and failure reports. Coordinate D6-SRV-14. | The interval path has a fixed-wing domain and supplies no loaded swash. |
| [Wind sampling](../../app/physics/wind_aircraft_flow.gd), [failures](failure-mode.md), [Workshop](../AIRCRAFT-WORKSHOP.md) | Field identity, station transforms, scenario lifecycle, editing and rollback. | Ground effect, prop wash, skids and engine eligibility differ. Keep the [ClearView donor test](../../app/tests/test_creator_clearview_heli.gd). |
| ION R5 [controller](../../app/physics/multirotor/flight_controller.gd) and [plant](../../app/physics/multirotor/controlled_plant.gd) | Frame scheduling, arming protocol, filters, feed-forward, saturation feedback and replay tests. | Swash allocation, sensors, gains and rotor mapping stay separate. Quad loads lack helicopter inflow. |
| Quad [bus](../../app/physics/multirotor/electric_bus.gd) | Active-set, charge, event-latch and health tests. | Common solver only after N = 1 equivalence. Limited charge acceptance is a proxy, not proof of regeneration. |
| Bisonte MT8 [chassis](../../app/physics/ground_vehicle/vehicle_dynamics.gd) and [damage observer](../../app/physics/ground_vehicle/vehicle_damage.gd) | Terrain lookup, contact energy accounting and before/after views. | Tire, wheel and suspension laws stay in the truck. Its observer does not change loads. |
| MONSTER CAR 2 [nitro](../../app/physics/ground_vehicle/nitro_dynamics.gd) | Signed torque, inertia and engagement tests. | A centrifugal clutch can back-drive and cannot model a one-way freewheel. |
| [Sessions and recording](one-engine-observations.md), [controllers](controller-support.md), [FPV](universal-fpv.md), [audio](../AUDIO-PLAN.md) | Retry and discard, pause reasons, detached transport, camera mounts. | Pickup, cut, phase, coast, water refusal and trace meaning stay helicopter-specific. |

New supported production laws prefer native C++ with a GDScript reference. Avoid a second vehicle loop, a helicopter-only battery fork or one controller with hidden family branches.

## Acceptance

| Claim | Criterion |
| --- | --- |
| Equations match the specification | Run the [independent component references](../../research/helicopter/reference/). Finish HELI-03 with a separate coupled trim, linearization and scripted response. Target 10⁻⁶ relative agreement for smooth five-second runs of the same law and for eigenvalues, with SI floors near zero. |
| Numerically resolved | Compare 240/480/960 Hz with the same physical commands and wind. Proposed five-second limits: ≤1 cm, ≤0.1° quaternion angle, ≤1% of declared rate range, ≤0.5% head speed. Investigate nonconvergence even inside a limit. |
| Events and conservation | Compare crossing bracket, order, state, impulses and energy residual. Keep the 10⁻³ m/s inflow tolerance. The [stop adapter](../../app/physics/rotorcraft/simulation_step_adapter.gd) is bounded at 256 substeps and four events. Test grazing and simultaneous events and refusal when work runs out. |
| Repeatable software | Same accepted state, phase, events and recordings at 30/60/144 fps. Restore around every transition. Inject faults after each stage. A refused tick leaks no command, state, row, power, random sample or phase. Compare native and reference as the [backend policy](../STACK.md#native-backend-policy) requires. |
| X-Cell paper agreement · HELI-24 | Hover torque ±15%, digitized heave, roll and pitch peak rates ±20%, event timing ±0.05 s, bare-spring roll and pitch modes ±15% of 20.1/14.6 rad/s where that linearization applies. Not for the HX. |
| Physical evidence · HELI-35 | Set uncertainty and response bands per maneuver before fitting. Compare held-out bias, timing, power and frequency response. No matching independent HX flight data exists yet. |
| Player and platform | Pilot tasks, physical radios per OS, rendered views, input latency, target performance and packages each need their own evidence. |

### Identification and trim

A pilot feels the whole loop, so measure stick mapping, transport, controller, servo, rotor, camera and audio delay separately. A softer center can hide excess roll gain.

- **Record** configuration, blades, CG, inertia, firmware, settings, battery state and time bases. Log raw and conditioned input, servo and blade position, head and tail RPM, voltage, current, attitude, rates, acceleration, velocity, wind and contact. Use [measurement reducers](../TOOLS.md#aircraft-measurement-reducers) for compatible quantities.
- **Fit in stages:** geometry, supply and actuators, rotor and airframe, then controller and filters. Use steps, sweeps, doublets and independent multisines. Check coherence, residuals and parameter correlation. Report what cannot be identified.
- **Hold out whole runs** by pack, session, speed, wind and maneuver. Never split adjacent samples at random.
- **Trim.** Extend the [solver](../../app/physics/rotorcraft/trim.gd) to achieved positions, governor balance, two shaft speeds and tail. Continue upright, inverted and forward solutions from nearby converged states over the supported part of 0–20 m/s. Do not accept a root the controller cannot consume; the [trim contract](../../app/tests/test_heli_trim_contract.gd) refuses body-rate trim today.
- **Linearize** with three attitude errors that keep the quaternion norm. Compare step sizes, modes and frequency response, and keep plant and sampled closed-loop poles apart.
- **Feel metrics:** bandwidth and delay for small inputs, peak rate per attitude change for moderate steps, and limits for large ones. Include cross-axis response ([DLR study](https://elib.dlr.de/127444/1/SCITECH_2019_Fragniere.pdf)).

Method references, not HX calibration: [Walker and Tischler](https://gcp-web.sjsu.edu/researchfoundation/docs/VFS_2021_Walker.pdf), [Yamaha R-50](https://www.ri.cmu.edu/pub_files/pub2/mettler_bernard_2000_1/mettler_bernard_2000_1.pdf), [Gavrilets thesis](https://dspace.mit.edu/entities/publication/6b7e9bf7-613c-4bc7-a1c5-251d2dd5716e).

### Maneuver and feel matrix

Use matched starts, both directions, several head speeds, loads and winds inside the declared envelope. These are lab cards until the aircraft has flight admission. No scripted force, corrective pose or hidden altitude hold.

| Exercise | What the pilot should notice | Evidence |
| --- | --- | --- |
| Spool, hover, climb, descent, landing | Pickup, drift, trim lean, ground cushion | RPM, lateral correction, height error, power, reactions, bounce. Compare rising and falling height to isolate wake lag. |
| Collective steps and reversals | Punch, heave delay, bog, yaw kick | Acceleration, thrust, RPM low point, recovery, current, tail reserve. Compare fixed RPM, governor and weak pack. |
| Cyclic doublets, diagonals, stops | Center response, braking, overshoot, coupling | Delay, 10–90% rise, settling, cross-axis gain, clipping, ring. Repeat at high and low collective. |
| Pirouettes, translating turns, stops | Tail hold and asymmetric authority | Heading drift, rate error, stop overshoot, tail limits, RPM. Sweep relative wind. |
| Forward, lateral and backward circuits | Translational lift, flap-back, weathercocking, power minimum | Airspeed against groundspeed, power curve, fin moment. Mirror with wind reversed. |
| Low-crossflow and slanted descent, escape | Loss of lift against ordinary descent | Signed vi, thrust, normalized descent, load, recovery. Separate vortex-ring branches from cutoff and low RPM. |
| Inverted hover, flips, rolls, loops | Smooth vertical passage, no leveling in rate mode | Quaternion sign, rate continuity, signed wake and ground effect, energy. |
| Tic-tocs, funnels, hurricanes, pirouetting flips | Reversal timing, loss of margin | Admit after simpler cases. Reject apparent success outside the envelope. |
| Autorotation, flare, bailout, side drift, one-skid landing | Rotor energy, tail retention, pivot | Signed work, clutch transitions, sink, flare path, skid impulse, rollover. |

**Gate HELI-P (open).** After software and equipment admission, the owner and preferably an experienced helicopter pilot use a real radio. Tasks: 60 s hover in a 2 m box, pirouettes, forward circuit, stop and, when supported, an autorotation landing. Record assistance, camera, visibility at 5–50 m, realism and per-axis ratings from −2 (weak or slow) to +2 (strong or fast) against a named real setup. Randomize A/B runs and assess beginners and aerobatic pilots separately. A training score cannot close a physical gate.

**Practice options (proposed).** Orientation boxes, circles, landing markers, wind ladder, constrained yaw and energy lessons with recorded consistency. Keep instructor takeover, slow review and reset explicit. Time scaling keeps 240 Hz per simulated second.

## Verification and work register

HELI owns rotorcraft physics, data reader, family session, recorder, model bindings, evidence and the inflow law. SF owns the simulation transaction, D6 the input boundary, AS the aircraft contract, GP/CR ground and damage. Coordinate Home, catalog, UI, rendering, audio and package changes with [their owners](../TRACKS.md). H01–H07 in the helicopter audit and H15 in the simulation-state work are separate numbering.

<a id="148-implementation-status--2026-10-14"></a>
<a id="existing-evidence-and-work-still-owed"></a>

### Existing evidence and work still owed (§14.8)

| Steps | Existing evidence | Outstanding |
| --- | --- | --- |
| HELI-00–03a | [Survey and bibliography](../research/helicopter/HELI-01/README.md), [flight references](../../research/helicopter/flight_reference/README.md), [RC sources](../research/flight-dynamics/rc-validation-library-2026-10-18/helicopters/README.md), [steady oracle](../research/helicopter/HELI-04/README.md). D1–D5 keep separate rotorcraft, instrumented X-Cell, effective flybar and v2 data. | HELI-02 primary thesis, manual, identified response, servo, governor, cyclic and inflow checks; disputed signs; independent HELI-03. |
| HELI-04/R1–R3, 05/a–b, 06/a–d | [Transient oracle](../research/helicopter/HELI-04-R1/README.md), [main rotor](../research/helicopter/HELI-05/README.md), [tail](../research/helicopter/HELI-06/README.md), [airframe and wake](../research/helicopter/HELI-06b/README.md) and [directional flap and wake crossings](../research/helicopter/HELI-06d/README.md). | Measured wake coverage, wind and signed envelope, calibrated head and torque, tail interference. |
| HELI-07/a–b, 08, 09/a–e | [Drive](../research/helicopter/HELI-07/README.md), [geared coupling](../research/helicopter/HELI-08/README.md), [prepared stages](../research/helicopter/HELI-09/README.md). | Identified electrical drive, two-speed freewheel, signed power-off work, complete cost. |
| HELI-10–12, 36a–b | [Data boundary](../AIRCRAFT_CONTRACT.md#experimental-rotorcraft-boundary), generated profiles, guarded lab reader. | Physical inventory, component compatibility, conditional capabilities, authoring. Keep wrong-unit, identity, changed-source and catalog-bypass refusals. |
| HELI-13/a, 14, 15/a–c | [Pure swash](../research/helicopter/HELI-13/README.md), four [laboratory stands](../HELICOPTER.md#hx-700-laboratory-stands), [consent](../research/helicopter/HELI-20/README.md#current-mode-change-consent-heli-20-h04-2026-11-07). D6–D8 keep four sticks, labeled assistance and HELI ownership. | Loaded actuator and rig qualification, calibrated FBL, live bank and receiver extension, persisted controller state, real devices, powered yaw. |
| HELI-16/R1, 17/a–b, 18 | [Session and hover](../research/helicopter/HELI-16/README.md), [ground and 3D audit](../research/helicopter/HELI-16/ground-3d-audit-2026-10-14.md), [recording](../HELICOPTER.md#data-recording-and-replay). | Layouts, controller time and tape together. Keep stopped-phase restart, atomic refusal, HX trim refusal and achieved-state trim. |
| HELI-19/a, 20/a–e | [Ground trainer, lifecycle, repeated flights and repairs](../research/helicopter/HELI-20/README.md). D10 keeps the midpoint pad as the Club default and hover as explicit practice. | Constrained-heading validation, low-speed support, weather extremes, slopes, physical radio, HX cycles. |
| HELI-21/a, 33/a | [Terrain, disc and crash records](../research/helicopter/HELI-33/README.md#a15-h03h05-terrain-and-disc-checks--2026-11-08), [terrain decision](../decisions/ground-contact.md#helicopter-terrain-follows-the-accepted-scene-context). | Phase windows, sampled contacts, impact accuracy, physical severity. No water landing. |
| HELI-22–24, 23a | [Integrated measurements](../research/helicopter/HELI-20/README.md#performance), [native diagnostic](../research/native-kernel/NK-13/README.md#the-helicopter). | Linearization, source holdouts, endurance, current profiling, release configuration. |
| HELI-25/a–c, 26/a | D9 keeps the supplied [original](../research/helicopter/HELI-25/README.md), [revision](../research/helicopter/HELI-25b/README.md), [neutral export](../research/helicopter/HELI-25c/README.md), [motion](../research/helicopter/HELI-26a/README.md) and [elastic bench](../research/helicopter/HELI-26a/elasticity.md). | Articulated flight, achieved pose, materials, redistribution rights, display budget, phase and blur. Keep independent construction and motion oracles. |
| HELI-27–32, 30a/31a | Trainer catalog, HUD, start, surrogate audio, [HELI-30-NIGHT](../research/helicopter/HELI-30-NIGHT/README.md). | Wash, effects, load-aware audio, supported exhaust, HX prompts, camera, night, pilot and package review. |
| HELI-34–36d | HX laboratory identity and signed controller fixtures. | Independent measurements, signed maneuver campaign, six flight gates, pilot acceptance, publication review. |

### Regression routes

Start with [verification scope](../tools/shared.md#verification-scope), [numerical checks](../tools/physics.md#numerical-change-checks) and [ONE propagation tests](one-engine-qualification.md). Check source freshness with `python3 research/helicopter/xcell/derive.py --check` and `python3 research/helicopter/hx700/derive.py --check`. Use the [articulated pipeline](../../assets/aircraft/hx-700/articulated/README.md#reproduce) for assets. Results go with the [HELI evidence](../research/README.md#helicopter-and-shared-rotor-foundations).

| Change | Starting points in [app/tests](../../app/tests/) |
| --- | --- |
| Aerodynamics and domain | `test_heli_inflow`, `_dynamic_inflow`, `_main_rotor_stage`, `_tail_rotor`, `_airframe`, `_rotor_domain`, `_rotor_refusal` |
| Torque, events and supply | `test_heli_drive`, `_coupling`, `_startup_kernel`; `test_battery_pack_ecm`, `test_battery_esc_supervisor`, `test_mr_electric_bus`, `test_rcv_nitro_session`. Add clutch and bus fixtures first. |
| Controller and mechanism | `test_heli_swash`, `_servo_interval`, `_hx700_linkage`, `_sampled_fbl`, `_radio_monitor`, `_electronics`, `_3d_controller`, `_mechanism`, `_inspection_controller`, `_control_actions`, `_mode_confirmation`, `_restore_radio`; `test_mr_controlled_plant` |
| Ground, weather and crash | `test_heli_ground_heading`, `_ground_session`, `_skid_bristles`, `_weather_admission`, `_impact_detector`, `_crash_relaunch`; `test_helicopter_lake_context`, `test_rcv_vehicle_dynamics`; [cycle harness](../../research/helicopter/ground_start/cycles.gd) |
| State, performance and presentation | `test_heli_trim_contract`, `_state_audit`, `_render_audit`, `_night_rotor`; `test_rotorcraft_trace_chunks`, `test_native_helicopter_route`, `test_native_helicopter_session`, `bench_heli_performance`, `test_helicopter_fpv` |

### Audit disposition

- [A15](../../external%20Audits/helicopter-controls-contact-trim-audit-3e652a8.md) supplied H01–H07. Keep the H03/H05 terrain and disc repairs, H04 consent, H06 accepted collective and H07 trim refusal. H01 now covers supported manual turns and H02 screens ground starts. Physical yaw authority, moving crossflow and low-speed aerodynamics stay open.
- [A19](../../external%20Audits/helicopter-rotor-actuator-drivetrain-research-plan-d0b672b.md) and [A20](../../external%20Audits/helicopter-improvement-lab-rotor-servo-freewheel-3e652a8.md) inform the rotor, servo, identification and freewheel work. Reproduce A20's experiment package before relying on its other numbers.
- The [cross-audit list](../../external%20Audits/CONSOLIDATED-AUDITS.md) holds wake, wind, reset and timing issues.
- Older statements about an unsupported native lake, airborne-only start, phase reset on restore, a v4 checkpoint or Euler-only 3D control describe earlier snapshots.
- Check terms before redistributing source material, code, firmware, measurements, recordings or textures.
