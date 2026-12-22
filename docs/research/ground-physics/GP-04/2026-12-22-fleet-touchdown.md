# GP-04 / BG-09 · Fleet touchdown, runway roll and crash

Measured 2026-12-22 on Primis (i5-9500T, Linux x86-64) and, for the runway follow-up, DEVIL (Windows x86-64). Both used Godot 4.8.beta2.official.cafc17a19 headless. Numerical evidence only. The stock contact laws and vehicle data are unchanged.

## Landing loads

Start at rest in the solved support pose. Lift the lowest tire clear by 0.10 or 0.30 m and step for up to 0.5 s with zero pilot input. Aircraft use flight sessions with the default field, aerodynamics and propulsion. Cars use the unpowered chassis, hubs and suspension on flat asphalt. An inverted car starts with the same gap under its lowest hull sphere.

The tables show **0.30 m at 240 Hz** without an added roll offset. Peak load divides the largest sampled sum of wheel normal forces by initial weight. Rebound is the largest upward speed of the body origin in world coordinates. Travel is the largest compression divided by that wheel’s limit. Each maximum can occur at a different tick. These are accepted endpoint samples. They cannot resolve substep peaks, exact impact times or structural damage.

| Aircraft | Mass (kg) | Peak load / weight | Travel used | Rebound (m/s) |
| --- | ---: | ---: | ---: | ---: |
| Ugly Stik 60 | 2.879 | 5.40 | 70.9% | 0.76 |
| Big Gasser 123, full | 12.973 | 17.61 | 54.9% | 1.07 |
| Big Gasser 123, half | 12.637 | 17.71 | 52.7% | 1.06 |
| F4U Corsair | 21.874 | 5.02 | 94.5% | 1.05 |
| P-51D Mustang | 21.874 | 4.95 | 82.6% | 1.02 |

The [Gasser main gear](../../../../app/data/aircraft/big_gasser_123.json) has estimated stiffness of 41.86 kN/m per side and 40 mm travel. The [Ugly Stik](../../../../app/data/aircraft/jensen_ugly_stik_60.json) uses 0.56 kN/m and 120 mm. Per kilogram, each Gasser main is about 16.6 times stiffer. Halving fuel changed peak load relative to weight by under 1%. Measure loaded deflection, travel at the stops and rebound on the Gasser before changing the shared contact law.

The [wheel law](../../../../app/physics/ground_wheels.gd) adds spring and velocity-dependent damping forces and clamps the result at zero. At the full Gasser’s peak, the loaded springs supplied 1,663 of 2,241 N (tick 63). The rest came from damping. At 960 Hz the peak was 2,266 N at tick 250, with 1,459 N from springs. The force pulse is short enough that the split changes appreciably even where the total agrees. The Corsair’s most compressed wheel also changed from tail to left main under refinement. Its small remaining travel motivated a banked check.

### Corsair travel margin

The default runway pose starts at −0.109° roll. Add a body-axis roll before setting the 0.30 m gap. At each of 240, 480 and 960 Hz, −2° **added** roll caused a left main travel failure, while +2° added roll used about 98% of right main travel and survived. Both ±5° offsets reached the low main’s limit.

Controlling the **absolute** starting angle changed the result. Both −2° and +2° survived at every rate. At 240 Hz they used 99.86% and 98.36% of their respective 100 mm limits. The −2° offset case (−2.109° actual) exceeded travel by just 0.059 mm at the detected tick. The two mains have symmetric authored positions, stiffness, damping and limits. The starting attitude matters at this margin. These runs leave the residual left/right difference unresolved and cannot establish a physical failure threshold.

| Car | Mass (kg) | Peak tire load / weight | Upright rebound (m/s) | Inverted rebound (m/s) |
| --- | ---: | ---: | ---: | ---: |
| MT8 Bisonte | 5.520 | 7.56 | 0.53 | 1.10 |
| Monster Car 2 | 7.026 | 7.96 | 0.70 | 0.84 |
| Sendero 318 | 2.440 | 10.42 | 1.16 | 0.46 |

Only Monster Car 2 reached the chassis upright, with tire contact at tick 57 and hull contact at 71. This order persisted at both finer rates. All inverted cases loaded the hull alone. The Sendero rebounded more on its tires than on its roof. Both trucks showed the opposite ordering. A single bounce coefficient would hide that difference.

Airborne center-of-mass displacement including moving hubs agreed with free fall to within 1.63 × 10⁻¹⁰ m. Every car lost mechanical energy overall. One inverted Sendero drop from 0.10 m gained 3.13 × 10⁻⁷ J or less in a single 240 Hz step. This disappeared at 480 and 960 Hz. Separately, the [Bisonte wall check](../../../../app/tests/test_rcv_obstacle_contacts.gd) at 10 m/s reached 3,100 and 3,037 N at 240 and 480 Hz without exceeding the initial 315.286 J.

## Runway and crash sequences

The [nine open-loop rolls](2026-12-22-roll.csv) held full throttle, zero yaw and roll and a constant raw pitch command for up to 2,000 ticks at 240 Hz. Lift means the first of 120 consecutive ticks with all wheels clear. Speed is body velocity magnitude and distance is horizontal displacement at that first tick. These are stress tests without pilot correction.

- With neutral pitch the Gasser lifted at tick 690 (25.01 m/s, 27.36 m). At +0.25 it lifted at 504 (15.96 m/s, 11.26 m). Holding that command led to a later terminal impact at the lower propeller probe at tick 1,577. A terminal crash freezes the state before the separate propeller cut.
- With −1.0 the Gasser struck at 5,203 rpm on tick 292. The lower propeller hull probe registered on that tick, the right wingtip on 392. The engine stopped and the flight continued. The [geometry generator](../../../../research/big-gasser/build_aircraft.py) places probes on the propeller disc. This overlap cannot establish blade phase or validate blade loads.
- The FS64V never achieved sustained clearance at neutral pitch. It struck on tick 1,428 and reached the nose travel limit at 1,471. At +0.25 it lifted at 763 and remained clear. The 61FX cleared at neutral pitch on 1,056. At +0.25 it lifted on 695, touched down on 1,885, struck on 1,886 and exceeded nose travel on 1,887. Both glow Stiks have the same spring, damper and travel values. Gear tuning alone cannot explain their different rolls.

The [six Mega Stick variants](../../../../app/tests/test_mega_stick_variants_ground.gd) with rudder correction on the reference path cleared in 1.33–1.44 s, with at most 2.37° heading deviation. Their throttle chops passed. The [Turbo Lumber test](../../../../app/tests/test_timber_ground.gd) reported a 0.014 m/s difference between 240 and 480 Hz takeoff speeds.

The [liquid and glow test](../../../../app/tests/test_native_liquid_terminal.gd) compares nonempty checkpoints each tick with the native terminal shortcut enabled and disabled. All 15 pairs matched. Across 20,000 seeded input pairs, invalid samplers were excluded and all 14,400 native no-event answers agreed with the reference. Separate banked poses exercise shallow entry, release and continued clearance at fixed center height.

For the hard landing, raise the start by 1.2 m and set the **body** down velocity to 7 m/s with idle command. The initial world sink rate depends on attitude. The Gasser and Corsair reached left main gear limits at ticks 41 and 42, the 61FX reached nose travel at 43 and the FS64V reached left main travel at 44. The Mustang triggered hull point 14 at tick 43. A quiet hull check leaves gear limits active.

## Windows runway clearance

**Timing correction.** In the original Primis roll CSV, `strike_pitch_deg` and `strike_wheel_depths_m` describe the tick **after** the reported strike. Use the [Windows measurements](2026-12-22-roll-windows.csv) for those columns. The [runway fixture](../../../../research/ground-physics/fleet_roll.gd) now reads the accepted pose after the session guard and before the simulation child advances. It checks the tick, point, positive depth, shaft speed and engine cut. The 61FX at +0.25 had 68.7 mm of nose compression at the strike. The old 130.1 mm sample already included the gear failure.

| Aircraft | Pitch input | Lift tick | Minimum disc clearance (mm) | Minimum nose probe clearance (mm) | Peak wheel compression (mm) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik 60 | 0 | 898 | 63.7 | 177.4 | 27.3 |
| FS64V | 0 | — | −0.9 | 141.1 | 64.6 |
| 61FX | 0 | 1,056 | 43.6 | 161.0 | 42.1 |
| Big Gasser | 0 | 690 | 107.9 | 281.1 | 1.8 |
| Big Gasser | +0.25 | 504 | 148.8 | 296.6 | 1.6 |
| Big Gasser | −1 | — | −1.3 | 222.7 | 2.2 |

Clearance, compression and `wheel_normal_ns` run from rest through the first sample of sustained lift or the first continuing-flight strike, whichever comes first. The last quantity integrates summed wheel normal loads by the trapezoidal rule at 240 Hz. It includes static support and omits RK substage variations. Disc clearance samples the rotating envelope at each endpoint. The flat-datum nose sample uses the Gasser belly cowl probe or the two Stik nose bottom corners and engine front bottom. Wheels use local terrain. Neither probe coverage nor positive samples guarantee clearance between ticks.

At −1 the Gasser struck at −12.13° pitch with 1.24 and 2.17 mm of main compression and the tailwheel clear. At +0.25 the post-lift crash on tick 1,577 recorded powered disc contact with the hull impact. The engine remained in its frozen state. The [crash card](../../../../app/render/crash/cause.gd) distinguishes that observation from an earlier strike that stopped the engine.

**Geometry cross-check.** The [Gasser installation](../../../../app/data/aircraft/big_gasser_123.json) puts the hub 391.75 mm ahead of the mains and 439.97 mm above their unloaded bottoms. The radius is 355.60 mm. For zero bank on flat ground the clearance in mm is `391.75 sin(θ) + 84.37 cos(θ) − d`, with pitch θ positive nose-up and mean main compression d in mm. The unloaded threshold is −12.15°. At the observed 1.70 mm compression it shifts to −11.91°. At the sampled strike attitude this simple model gives 1.56 mm overlap against 1.34 mm measured in the simulation. The estimate omits bank and wheel terrain variation. It checks the sign and scale of the collision geometry without calibrating the springs.

## Reproduction and limits

Use the [checked runner](../../../tools/shared.md#one-godot-script) with the pinned engine and imported app. Give the two research scripts absolute paths. Retain the completion markers and reject engine errors, skips and fallback.

- [Aircraft drops](../../../../research/ground-physics/fleet_touchdown.gd) emitted [64 rows](2026-12-22-aircraft.csv). At 240 Hz all 16 native trajectories matched their reference hashes over sampled body state, continuous state, auxiliary state, modes and contact events. Each native tick required a kernel answer. A nonempty `limit` names the failed gear and ends the trace there. The `absolute` flag distinguishes fixed roll targets from offsets.
- [Car drops](../../../../app/tests/test_rcv_drop.gd) with `-- --require-native --refine` and separately `-- --reference` emitted [48 rows](2026-12-22-cars.csv). At 240 Hz event ticks agreed. Reported scalar differences were below 10⁻¹², including small Sendero roundoff. The native test checks the body step counter.
- [Runway rolls](../../../../research/ground-physics/fleet_roll.gd) use the same field, lake, raw commands and start procedure as the liquid test. Keep each `ROLL` JSON record and require `Fleet roll: 0 failures`. A tick of −1 means the event was absent during observation. At the 2,000-tick limit the last continuing-flight strike guard inspected tick 1,999. The clearance sampler can include tick 2,000.

Each 240 and 480 Hz result is compared to 960 Hz. First loaded samples and gear failure ticks must agree within one coarser tick. Among completed half-second runs, observed maximum differences were 1.93% for wheel load, 0.41 percentage points for aircraft travel, 0.036 m/s for rebound and 3.03 mm for body height at 0.5 s. Regression bounds of 3%, one percentage point, 0.05 m/s and 5 mm were chosen after measurement. Refinement checks sensitivity to sampling and integration. It supplies neither a continuous solution nor physical calibration.

The Primis aircraft snapshot used `98c3abfda` with ground helpers from `e6a3694e6` to match all 160 mirrored inputs of the qualified Linux kernel. The car snapshot used `98c3abfda`. Repeating the 36 native car drops with the concurrent ground changes gave identical reported rows. Linux binary SHA-256 values were `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc` for aircraft and `241d58d6efacd53dd443446a7278628b4d8dbffd297557f13f492983afe3aecf` for cars.

The Windows runway snapshot used `a438862dc` with the updated fixtures and native DLL SHA-256 `2e2c4a750de7736738547f15cc95e19d732bc5fe49e64178cee5cf67f3a1724b`. All 160 mirrored sources matched the receipt. All 22,619 ticks in 12 rolls had native answers. The nine common cases agreed on lift, recontact, strike and stop ticks. This comparison does not establish cross-platform byte equivalence, pilot handling or real-world gear strength.

On DEVIL the liquid and glow test passed 69 checks with no skips. All 16 pairs matched at every checkpoint, including the new Gasser held pull-up. The 14,400 native no-event answers in the seeded cases all agreed with the reference.
