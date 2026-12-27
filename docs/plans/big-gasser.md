# Big Gasser · Experimental 104-inch Extra 300

One original 3D aerobat built around the owner's Extra 300 v19 artwork and a GP123-class gasoline twin turning a 28×10 two-blade propeller. It is a fictional installation with its own mass, controls, propeller tables, sound and smoke. It is not a manufacturer replica, and no GP123 performance is claimed. Track: AS-VF / BG-00…15.

**Status.** Flyable as **Big Gasser 123**, marked experimental in the [catalog](../../app/app_state/aircraft_catalog.gd). It holds a hover, arrests a torque roll in still air, flies knife edge at full power and spins in scripted tests. Real powered moments, loaded servo response, mass and inertia, sound, device performance and pilot acceptance are unmeasured.

**Pilot goal.** Draw a straight fast line with small corrections, stop a roll on heading, feel the airframe carry through a throttle chop, and catch the tail below stall with a burst of power. A hover must demand active corrections. A free torque roll, a held hover and a vertical exit must feel different. Every effect must come from a control, force, moment or sensory cue.

**To fly it in 3D** choose **Pause → Rates → Full**. Normal and Sport limit elevator to 11° and rudder to 20°. [Rates and expo](../FIRST-LAUNCH.md) · [Flight instructions](../research/big-gasser/2026-12-16-realism.md)

```sh
tools/godtest/godtest run big-gasser-pass --headless
```

## Current aircraft

The [generated data](../../app/data/aircraft/big_gasser_123.json) and its [builder](../../research/big-gasser/build_aircraft.py) own every number. Nearly all quantities there are class estimates.

| Area | Installed now | Evidence |
| --- | --- | --- |
| Airframe | Donor geometry scaled uniformly by 2.6416/1.029. Span 2.6416 m, area 1.2556 m², 12.97 kg with 0.90 L of premix, CG 160.5 mm aft of the root leading edge | [Delivery and datum](../research/big-gasser/2026-12-16-delivery.md#datum-and-articulation) |
| Wing mass | Exposed panels follow the taper. A central 1.18 m carbon joiner and sleeve account for an estimated 381 g of the two panels' 2.42 kg. Full-tank roll inertia is 1.651 kg·m² | [BG-02 mass model and BG-09 flight comparison](../research/big-gasser/2026-12-27-wing-inertia.md) |
| Power | Axial shaft, finite gasoline, BSFC consumption, estimated power curve and Ct/Cp tables. Static model 266.4 N at 6,702 rpm | [Flight envelope](../research/big-gasser/2026-12-16-flight-audit.md#bg-03-and-bg-09--flight-envelope) |
| Propeller side loads | Velocity at the hub plus an in-plane drag estimate (`hover_h_force`) blended into the forward table | [Hub flow](../research/big-gasser/2026-12-16-hub-sources.md) |
| Wing and tail in the wake | Low-speed wing increment over the real aileron span, and tail wash | [Powered wing](../research/big-gasser/2026-12-16-powered-3d.md) |
| Stall | Split elevator camber (0.5), separated-force offset (0.125 chord) and a ground-effect fit for this planform | [Elevator](../research/big-gasser/2026-12-16-elevator.md) · [3D audit](../research/big-gasser/2026-12-16-3d-audit.md) |
| Controls | 35° stops on all three axes. Normal gives 20° of aileron. Sport gives 35° with 54.3% aileron expo. One shared 0.100 s centre-to-stop time | [Control trials](../research/big-gasser/2026-12-27-3d-controls.md) |
| Looks | Base, Hot Rod, Delirio and Transparent models plus six paints for Base. Unverified servo arms and linkages are hidden, and resized electric blades stand in for the propeller | [Artwork](../research/big-gasser/2026-12-16-realism.md#artwork-sound-and-smoke) |
| Sound and smoke | Shared gasoline recording with a load blend, high-torque servo voice, faint natural exhaust and pilot-operated white smoke from one provisional outlet | [Smoke guide](../SMOKE.md) |

## BG-05e · Flight and integration audit

The [audit](../research/big-gasser/2026-12-16-flight-audit.md) corrected the pitch and yaw damping reference point, added the explicit rate choice in Pause, reduced contact preparation and added a propeller power-budget check.

The [post-stall work](../research/big-gasser/2026-12-25-post-stall-trial.md), [wing inertia trials](../research/big-gasser/2026-12-27-wing-inertia.md) and [aileron trials](../research/big-gasser/2026-12-27-3d-controls.md) supersede the audit's original slow-flight and snap results. The current model still has these limits.

- **Upright harrier.** The scripted pilot barely meets the 30° case's sink limit and runs out of elevator in the 45° case. Measure tail flow and pitch moment through 25–45° before changing trim or travel.
- **Roll arrest is fragile.** A 10% narrower wake changes the right-stop margin at zero speed from +0.87 to −0.47 N·m in the refined calculation.
- **Knife edge** holds at full power only. Both half-power holds fail.
- **Snaps** stop 9° short to the left with 134° of heading change. The right snap overshoots by 10°. Check both exits with a pilot.
- **Spins** enter and recover in both directions, upright and inverted, on the standard card. The older reduced-throw inverted entries fail. The entry, developed motion and recovery still need comparison with a similar gasoline model.
- **Landing gear** is stiff: about 16.6 times the Ugly Stik per kilogram. [Contact measurements](../research/ground-physics/GP-04/2026-12-22-fleet-touchdown.md)
- **Not modeled:** signed or reverse propeller inflow (negative axial advance is clamped to zero and a stopped propeller gives no load), wake delay to the wing, fuselage scrubbing, wing-wake feedback into tail downwash, loaded servos, carburettor delay, smoke-fluid mass.

## Open work

| Step | Remaining |
| --- | --- |
| **BG-02** | Weigh the real groups, level-balance the airplane and measure inertia. Sweep dry mass ±5%, CG at 27/30/33% MAC, and roll and pitch inertia ±20% separately by moving real inventory items |
| **BG-02c** | Braking, crosswind, rough grass, one-wheel touchdown, flare, go-around and reserve drop. Log swept-disk and cowl clearance. Ideal static tip clearance is about 84 mm, and 5° nose-down costs about 34 mm. Fix a strike through gear or propeller choice, never by falsifying contact geometry |
| **BG-03** | Matched GP123 and 28×10 torque, thrust and throttle steps. Qualify right thrust separately from wake delay (FWU-43) and signed inflow (FWU-44). [Physics plan](fixed-wing-physics-unification.md) |
| **BG-04** | [Loaded servo travel and higher throws](#bg-04--control-response-and-servo-dynamics) |
| **BG-05c** | [Measured wake across the ailerons and tail](#05c--determine-whether-the-pilot-can-arrest-a-torque-roll) |
| **BG-07** | Articulated linkages, a real gasoline propeller and exhaust, tail relief under combined deflection, distance detail and frame cost on target devices |
| **BG-08** | Permission-cleared GP123 recordings with the same propeller and mufflers, synchronized tachometer and microphone position. Verify the outlet on every finish. Two plumes need two verified outlets |
| **BG-09** | [Flight cards](#09b--fly-the-cards-in-order), harrier entry, wing rock, snap stops, input latency and pilot sessions |
| **BG-10** | Other platform packages, real hardware and the final decision to drop or keep the experimental label |
| **BG-14** | [Flight past the stall](../research/big-gasser/2026-12-25-post-stall-trial.md): in the simulator since 2026-12-25. A pilot still has to fly spin, snap roll and harrier |

**Most useful evidence first:** a matched GP123/28×10 torque and throttle-step series; dry and wet mass and inertia; loaded surface motion on the chosen linkage; synchronized airspeed, stick and body rates from a comparable 104-inch aircraft. More flyby footage cannot separate these.

## BG-01 · Reference aircraft

These set the size class. The quoted weights do not state fuel or equipment consistently. Never average their CG figures: Extreme Flight measures from the root leading edge and Hangar 9 from the tip.

| Reference | Span / length | Area / weight | Use |
| --- | --- | --- | --- |
| [Extreme Flight 104 Extra NG](https://extremeflightrc.com/cdn/shop/files/DATASHEET_104_Extra_NG_3cb0eca5-c117-4b60-9b65-5979bd3358b4.pdf?v=7463632038284693398) | 104 / 101.5 in | 1,900 in² / 27–29 lb | GP123 option, 3° right thrust, servo layout, travel and expo |
| [Skywing 104 Extra NG](https://www.skywing-rc.com/product_72034.html) | 104 / 102.6 in | 1,920.5 in² / 28.22 lb | GP123 with 28×10 |
| [Hangar 9 35% Extra 300](https://www.horizonhobby.com/on/demandware.static/Sites-horizon-us-Site/Sites-horizon-master/default/Manuals/HAN1055-Manual.pdf#page=37) | 105 / 98 in | 2,003 in² / 27–30 lb | Independent throws: ±40° / ±50° / ±45° |
| [Pilot-RC Extra 330LX](https://pilot-rc.com/extra-330lx-103/) | 103 / 101 in | 2,156 in² / 27.8 lb | Lower-loading case |

The scaled fuselage is about 0.36 m shorter than Extreme Flight's. Keep the silhouette and derive tail arms from it. Do not add an invisible stretch.

**Evidence rules.** Record units, origin, frame, aircraft, test state and uncertainty per quantity, and whether it was used for fitting or held out. A catalog speed describes a shaft. A video without synchronized controls and airspeed only guides maneuver choice. Vary one physical cause at a time. Keep `extra-300-electric` and `gp-extra-300s-60` independent.

## BG-03 · Engine and propeller evidence

| Source | Use |
| --- | --- |
| [GP specifications](https://www.gpengine.world/product/17/25) and [June 2023 manual](https://www.gpengine.world/archive/news/item/GP%20Engine_Instruction%20Manual_updated%202023.6.28.pdf#page=3) | 123 cc twin, 2,300 g net with ignition and mufflers listed separately, catalog 12 hp, at most 7,300 rpm on the ground |
| [Falcon field observations](https://aerobatx.co.uk/shop/index.php?post_id=2&route=extension%2Fd_blog_module%2Fpost) | GP123 with 28×10 at 6,950 rpm at 3,300 ft and 6,700 at 5,000 ft. Atmosphere is incomplete |
| [DA-120 test](https://rcflyernews.com/wp-content/uploads/2012/01/DA120_Engine_Test.pdf#page=5) and [tester's record](https://www.youtube.com/watch?v=-T0ZzQ9g2Is) | About 245 N at 6,800 rpm on another 28×10. A different engine, for scale only |
| [Zanzottera and Mejzlik 28×10 tables](https://www.zanzotteraengines.com/wp-content/uploads/2025/08/0127_Zanzottera-motor-101HS_Mejzlik-28x10-2B-EVO-rev02.pdf#page=2) | Simulated advancing performance, to challenge the table shape |

- Use `J = V_axial/(nD)`, `T = Ct ρ n² D⁴`, `P = Cp ρ n³ D⁵`, `Q = P/(2πn)` with n in rev/s. One static thrust point cannot identify both curves.
- Pitch speed (29.42 m/s at 6,950 rpm) neither caps airspeed nor predicts the level pass. Solve thrust, trim, drag and unloading together.
- Hub velocity already contains `ω × r` when air is sampled at the hub. Never add rotation twice.
- Add a throttle actuator through the shared model only if a measured delay remains after propeller inertia and torque match. Never hide it in pitch smoothing, audio lag or a second RPM constant. Do not force hover at half stick.

## BG-04 · Control response and servo dynamics

**Travel.** The [BG-04 trials](../research/big-gasser/2026-12-27-3d-controls.md) raised ailerons from 30° to 35° with an estimated linkage change. [Blender](../../research/big-gasser/check_clearance.py) found no aileron contact through 38° on any finish. The first sampled rudder and elevator contact occurred at 36° of rudder, so keep 35° tail stops. The mesh must follow the solver. The [validator](../../app/physics/aircraft_data.gd) caps throws at 60°.

The Extra NG's 38° up / 37° down ailerons, 50° elevator and 45° rudder require different hardware. Before another change check clearance, loaded authority and both snap exits. Recompute precision fractions and compare centre slopes as well as endpoints with `u = travel × ((1−e)x + e x³)`.

**Servos.** The inventory uses [SB-2290SG](https://www.teamsavox.com/product/sb-2290sg/) (0.13 s/60°, 5.39 N·m at 7.4 V) on the surfaces and [SB-2262SG](https://www.teamsavox.com/product/sb-2262sg/) on the throttle. The shared 0.100 s full-throw time comes from about 46° of unloaded shaft travel. Compare 0.080, 0.125 and 0.160 s. Reduced travel must not slow the shaft.

**Next, with [D6-SAV](savox-servos.md) and [D6-SRV](servo-dynamics.md):**

1. Compute hinge load as `H = ½ ρ V_local² S_f c_f C_h` with the same local flow as the aerodynamics. Replace the wetted-area proxy with projected areas and measured coefficients.
2. Transfer torque by `|T_servo| = |H dδ/dθ|/η`. Check paired alignment, sharing, stiffness and one weak servo. Do not assume doubled torque or apply hinge torque twice to the airframe.
3. Measure shaft and surface angle, supply voltage, current and torque through steps, strokes, reversals and holds. [KST's X20 data](https://www.kstsz.com/kstsz_Product_2063920722.html) lists 0.13 s unloaded and 0.22 s rated.
4. Add per-axis dynamics through the shared law only if the common slew misses repeatable data. Split elevators need a new surface contract.

Until loaded data exist, label results **common-slew**. A precision pass cannot qualify loaded full-rate reversals.

## BG-05 · Predict airspeed and low-speed control authority

- Do not tune to a headline top speed, another model's roll rate or a full-scale Extra. No matched GP123 airspeed or roll trace was found.
- Fit attached trim and low-angle derivatives first, then separate airframe drag from propeller braking with glide or deceleration data.
- Compare signed incidence, sideslip, rates and deflections, including ±90° and near-zero speed. [Dantsker and Selig](https://m-selig.ae.illinois.edu/pubs/DantskerSelig-2015-AIAA-2015-2568-HighAngleFlight.pdf#page=9) measured hysteresis on a 2.6 m Sukhoi. Use their method, not their oscillation frequency.
- Add dynamic separation or side-force laws only after a repeatable residual and an independent holdout.

### 05c · Determine whether the pilot can arrest a torque roll

In still air the scripted pilot can hold, release and arrest it. The real wake width is unknown and decides the result, so this stays open. The [slipstream law](../../app/physics/slipstream.gd) and [sensitivity cases](../research/big-gasser/2026-12-16-powered-3d.md#bg-05c--model-and-uncertainty) bracket it.

1. Measure axial and swirl velocity across both aileron hinges and the tail at 0, 3, 6 and 9 m/s, with thrust and rpm at matched throttle.
2. At fixed attitude, air velocity and zero rates, sweep power and ±5/15/30° aileron. Take `[Mx(+δ)−Mx(−δ)]/2` separately from the neutral moment. Repeat for elevator and rudder with crossflow and descent.
3. Solve thrust, pitch, yaw and roll together and report the remaining travel both ways. Measure the tail response before adding wing-induced downwash.
4. Report separately whether the airplane can hover with a free torque roll, arrest it, reverse it and climb away.

If a hover needs saturated controls or unsupported physics, keep the limitation. Do not mask it with expo or wider ailerons in data only. Sources: [Deters, Ananda and Selig](https://commons.erau.edu/publication/957/) · [Ol et al., Edge 540](https://www.researchgate.net/publication/268468073_Wind_Tunnel_Evaluation_of_Powered_Static_Aerodynamics_of_an_Aerobatic_UAV) · [Selig 2014](https://m-selig.ae.illinois.edu/pubs/Selig-2014-JofAC-FlightSim-FINAL.pdf)

## Contracts

- Extend a shared law only for a demonstrated gap, then check another aircraft: Stik as flight reference, electric Extra for articulation, P-51 and Corsair for gasoline. No per-aircraft kernel branch, simulator or render-derived state.
- A new physical capability extends the registry, schemas, validator, compiler, state and reset, native admission, checkpoint and replay together. Native and reference states match exactly, and a fallback run is not native evidence. [Backend policy](../STACK.md#native-backend-policy)
- No attitude assist, hover stabilization or speed-dependent input scaling.
- All finishes share datum, hinges and landmarks, and give identical physics for the same control tape. A missing Diamond engine must fail the build.
- Smoke starts off, re-arms only after OFF, needs a running engine and never consumes gasoline. Audio pulses run at audio rate, because the blade tone exceeds the 120 Hz limit of the simulation clock.

## BG-09 · Qualify the flight feel

Start in still air on a level runway with full fuel, no assistance and a fixed camera. Repeat at half and near-residual fuel, on grass, then with crosswind and seeded gusts. Record engine, aircraft and solver identity, actual backend, atmosphere, trim, input device, rate owner, display cadence and latency. Use the [flight-test battery](../../research/flight-test/README.md) first.

### 09b · Fly the cards in order

| Card | Action | Look for |
| --- | --- | --- |
| BG-FT1 · Power and runway | Idle, 10→40, 40→70, 70→100 and 100→30% steps, taxi, takeoff, go-around | Command → RPM → thrust → speed delay, yaw correction, clearance. A strong top end cannot excuse a dead midrange |
| BG-FT2 · Speed and energy | Trim at three speeds, reciprocal full-power passes, chop, power-off glide, downlines | True airspeed, time 18→24 and 24→30 m/s and back to 18, sink, idle drag, unloading |
| BG-FT3 · Precision | Signed 5/10/25% doublets at 18 and 24 m/s and one higher speed, 0.25 s each way | Centre slope, latency, cross-axis response, damping. Compare equal stick and equal deflection |
| BG-FT4 · Roll and stop | 25/50/100% rolls both ways, release at 90° and 360°, reverse, Normal and high rates | Entry acceleration, plateau, time to angle, overshoot, heading and height loss |
| BG-FT5 · Pitch and yaw | Short steps, loops, inverted lines, knife edge, stall turns | Response, radius, inverted trim, rudder demand. Do not mix away real coupling |
| BG-FT6 · Stall and snap | Slow and fast entries, upright and inverted, both directions | Break speed, wing drop, residual turns, recovery loss. Reject spin lock or scripted rotation |
| BG-FT7 · Harrier | 25/40/55° incidence where reachable, upright, inverted and rolling | Sink, elevator reserve, wing rock, correction cadence. Keep failed holds |
| BG-FT8 · Hover and torque roll | 5 s in a one-span box, release and oppose roll, ±5% throttle pulses, vertical exit | Roll tendency and margin, drift, arrest time, first 2 s of climb |
| BG-FT9 · Landing and perception | Approach, flare, bounce, abort, then passes with smoke and audio toggled | Float, touchdown speed, sink recovery, attitude readability. Physics must match in every presentation |

Bound each card by time, input, envelope and height. A timeout, crash or failed trim is a result. Use quaternions and body rates near vertical.

**Diagnose before tuning.**

| Symptom | Check first | Avoid |
| --- | --- | --- |
| Late surface | Channel owner, frame phase, slew, load, supply | More aerodynamic effect |
| Slow roll entry, good plateau | Roll inertia, transient lift | More throw |
| Too fast or long coast | Roll damping, speed, neutral return | A scripted rate cap |
| Strong climb, wrong level speed | Advancing Ct/Cp, in-flight rpm, trim, drag | Tuning static thrust twice |
| No tail catch | Throttle transient, tail velocity, tail stall | A global pitch multiplier |
| Torque roll not arrested | BG-05c moments | Hidden stabilization |
| Good traces, feels small or late | Eye distance, FOV, frame pacing, latency, sound | Retuning inertia |

### Acceptance

- Hold out flights before fitting: reversals, another speed and fuel state, opposite rolls, hover and aerobatic sequences. Use at least three repeats per condition.
- Proposed engineering limits, pending instrument accuracy: 5% on steady rpm and level airspeed, 10% on static thrust, rate plateaus and maneuver times, 20 ms on servo t90. If uncertainty is larger than the limit, the result is inconclusive. Surrogate aircraft cannot pass a GP123-specific gate.
- Randomized A/B sessions with at least two experienced giant-scale 3D pilots if available, including a hidden repeat of the baseline. Proposed pass: 4/5 on speed, response, servo feel and 3D control from both, with no unresolved loss of control.
- Replay cannot test a changed transmitter curve or pilot adaptation. Never replace a golden to hide an unexplained difference. [Logging and replay](../FLIGHT-LOGGING.md)

**Rollback.** Hide the catalog entry if it cannot load, misstates high-rate travel or has an unresolved control failure. Keep old recordings and saves by identity.

## Delivered steps

| Step | Result |
| --- | --- |
| BG-00 | [Sources, permission and Blender measurements](../research/big-gasser/2026-12-16-delivery.md) for four variants |
| BG-01, BG-02a/b | Scaled geometry, component inventory and moving fuel balance in the generated data |
| BG-02b/c | [Contact and runway samples](../research/ground-physics/GP-04/2026-12-22-fleet-touchdown.md#windows-runway-clearance), straight rolls and a forced nose-over |
| BG-03 | Finite gasoline shaft, propeller tables, hub flow and power-budget check |
| BG-04 | Precision and Sport curves, explicit Full rates and accepted servo travel |
| BG-05a…e | Speed envelope, ground effect, powered wing, split elevator and damping repair. [Decisions](../decisions/flight-models.md) |
| BG-06 | [First engineering flight](../research/big-gasser/2026-12-16-flight.md), native and reference match, exact replay |
| BG-07 | Four model finishes, paints and [reduced contact preparation](../research/big-gasser/2026-12-16-flight-audit.md#bg-07--contact-preparation) |
| BG-08 | Load-sensitive recorded engine, servo voice and throttle-linked show smoke |
| BG-10 | Experimental Home entry and [God Test](../research/big-gasser/2026-12-16-realism.md#fly-the-candidate) |
| BG-15 | [Audit and rework of the ten finishes](../research/big-gasser/BG-15/README.md). Player review and capture on a real GPU remain open |

Tests: [installation](../../app/tests/test_big_gasser.gd) · [3D scenarios](../../research/big-gasser/check_3d.gd) · [rate moments](../../app/tests/test_tail_rate_moments.gd). [Research register](../research/big-gasser/2026-12-16-evidence.md) holds the remaining sources.
