# FWU-30…39 installed checks and shaft trials

21 December 2026 · [Adoption plan](../../plans/fixed-wing-physics-unification.md#phase-d--adoption) · [Reproduction](../../../research/fixed-wing-unification/README.md#installed-checks-and-shaft-trials-fwu-3039)

## Scope

Frozen Linux x86-64 project on Primis. Source `22d806a40` before the trim retry and `b38d13ba6` after it, using the same aircraft and native library. Headless Godot 4.8.beta2.official.cafc17a19 at 240 Hz. Engine SHA-256 `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`, library `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc`. This is software evidence. Physical calibration, pilot acceptance, full flight cards, release CI and platform qualification remain separate.

The flight-log source identity changed from `63165eb5bcbb2263a6982091b44020c91ca8695e3b20a17e711ee8bc6eccb5f6` to `25d278b4d6ec4d5fe74b915127e677ae09033f85635b2bde661aaea1ff2a662d`. On each matching solver all 25 catalog inputs completed 240 native ticks and exact replay of 241 rows with `solver_changed=false`. The [companion comparison](../ai-companions/AFC-02/rebinds/2026-12-21-ed609671-to-a01f740d.json) gave identical CSV bytes on nine 2,881-row tapes. That comparison uses the companion qualification identity.

## Shaft routes

[Session selection](../../../app/sim/flight_session.gd) on all 26 top-level airplanes and five pack inputs gave 9 coupled liquid shafts, 6 finite glow, 14 electric, one continuous turbine and the basic Stik's lagged RPM. Zero default sampled torque-balance shafts. The Stik reports split but does not solve torque balance. The 26-file key ledger still has 39 waivers and one exclusion. It tracks propulsion routes as descriptive keys.

Retain sampled execution for explicit fixed-fuel shafts, imported data and recorded configurations. The [P-51 fixture](../../../app/tests/test_shaft_coupled.gd) covers split and coupled prescribed fuel, finite fuel refusing split, checkpoint identity and the lagged Stik refusing coupled. The [prescribed-stage oracle](../../../research/native-kernel/prescribed_stage_oracle.gd) compared 26,188/26,188 byte-identical results across six routes and seven weather settings, with 128 states per case and 64-tick tapes. [Native pre-step](../../../research/native-kernel/src/nk_pre_step.hpp) declines the sampled shaft update. The reference pre-step still owns it when the native stage evaluates loads.

## Combustion inflow

[Component check](../../../research/fixed-wing-unification/combustion_hub.gd) on 14 catalog combustion installations. Hold 80% equilibrium RPM at the installed start speed, body lateral and down velocities −1 and +2 m/s, density 1.225 kg/m³. Compare datum with hub velocity formed by adding angular velocity crossed with the fixed FRD hub arm. Use zero rotation and ±2 rad/s on each axis separately. The explicit point control supplies the entire velocity. No force changes at zero rotation.

Ten Ct/Cp installations passed 560 native comparisons of velocity, thrust/torque, loads and explicit datum. The inherited oracle including its own checks reported 805/805. The four annular glow installations use the reference component check and installed native flights. Peak absolute propeller pitch/yaw moment changes in N·m were 0.803/0.753 on P-51 and 0.775/0.810 on F4U. These are sensitivity measurements at fixed speed and RPM.

[Installed flights](../../../research/fixed-wing-unification/shaft_flights.gd) repeated the same commands in calm weather and in a zero-amplitude spatial field. Both start from level trim. At ticks 31–150 add 0.15 pitch and 0.25 yaw in maximum-throw units. Release through tick 240. Spatial weather samples the hub and shares its evaluation with the wake. It also selects spatial aerodynamic continuation, so this comparison covers that whole route.

| Installation | Peak absolute body-rate change, rad/s | Peak RPM change | Peak pitch / yaw moment change, N·m |
| --- | ---: | ---: | ---: |
| Big Gasser, hub on both routes | 1.39e-17 | 0 | 1.33e-15 / 1.78e-15 |
| P-51D | 0.00354 | 0.370 | 0.0774 / 0.0764 |
| F4U | 0.00329 | 0.279 | 0.0318 / 0.0437 |

All six reference/native frame digests agreed and all native logs replayed exactly. The P-51 [steady sideslip solve](../../../research/p51/p51-24/sideslip_probe.gd) gave 0.550° rudder per degree at ±1° and ±2° in a 25.7 m/s glide. Keep D3. Retain ordinary datum calibration on F4U and the Mega Sticks. These pulses establish software response. They cannot establish an improvement in calibration or spin behavior.

## Airframe checks

- **FWU-30/37.** [Body loads](../../../app/tests/test_wing_body_roll.gd) on 20 airplanes recover the attached side-force residual after subtracting the fin, resolve each force arm separately and check the installed blend. Both sideslip signs at six positions through and beyond the fade and two incidences. The pure couples fade while the forces remain active.
- **FWU-31.** The jet polar, flap and ground-height sweep passed 23 checks. The swept tailless ground-effect test passed 52. The flap aerodynamic test passed 28.
- **FWU-32.** [Rates](../../../app/tests/test_rates.gd) passed 333 checks including a synthetic joystick polled through the session, low-throttle arming, asymmetric calibration, pitch inversion, all three servo responses and F4U differential. Seven installation/supply combinations cover Extra EP, Turbo Lumber and Twin Porter on both supplies plus F4U. No physical controller was used.
- **FWU-33.** [Installed tail scan](../../../research/fixed-wing-unification/installed_tail.gd) over 19 conventional tails. Start speed and 1.05 times estimated stall speed, incidence 4/10/16/20/25/30°, stopped and full steady RPM, clean and maximum flap where present. Count each state once per direction if any increment through full travel reverses pitch response. One-degree steps include a final partial step. All up throws passed. Down reversals occurred in 3–4 states per basic or glow Stik, 4 per Mega Stick, 3 on Extra 300S and 2 each on Extra EP and Big Gasser. Retain limits on counts and worst slope. The other six were monotone. P-51 and jet went from 0/48 each at installed camber to 2/48 and 16/48 at the rejected 0.5 setting. These results do not justify transferring a new fraction across installations.
- **FWU-34/35.** Swirl torque and accuracy passed separately. Keep the Twin Porter equivalent-drive waivers, current Stik and Lumber swirl settings and [three Extra fits](FWU-35-extra-post-stall.md). The EP recovery rejection and divergent spiral remain separate issues.
- **FWU-38.** [Strip map](../../../app/tests/test_strip_antisymmetric.gd) passed 140 checks across all 20 wings including symmetric loads and 48 strips per side. Aileron and lateral consistency tests passed with existing bands and exceptions. Five warm data loads per input gave medians from 51.2 to 61.4 ms, Stik 60.6 and P-51 57.5 ms on this guest. These are loader samples only.
- **FWU-39.** [Tail moments](../../../app/tests/test_tail_rate_moments.gd) passed on 19 conventional installations. Check local point velocity, force and moment with signed roll at three sideslips, then assembled attached roll and yaw derivatives with one ARP-to-CG transfer. The earlier axial checks remain. This verifies implementation of the coefficients. The Stik H1 decision and documented regime exceptions remain open.

## Stik trial

The basic Stik and the installed finite-glow 61FX flew first. The scratch candidate adds only `propulsion.engine.shaft` to the basic donor. It uses the [61FX](../../../app/data/glow/os_max_61fx_candidate.json) candidate's full-throttle brake power at 500 RPM intervals from 2,000 to 17,000 RPM and its linear mechanical loss. Set idle indicated power to the donor propeller's static load plus friction at 2,800 RPM and peak power to the maximum before mechanical loss. The adapter interpolates indicated power with throttle. The real part-throttle schedule is unknown. Mass, fixed fuel, propeller tables, inertia, wake, controls and 15 m/s start stay with the basic model.

At 80% throttle and 10 then 20 m/s axial speed, equilibrium RPM stayed 9,479 on the basic Stik, rose from 12,146 to 13,587 on the annular witness and fell from 10,852 to 10,728 on the shaft trial. The donor power coefficient rises with advance ratio up to 0.373. A change in load need not produce the same sign of RPM change on the two propellers.

### Trim recovery

The original level-trim seeds all failed at 15 m/s on both the shaft candidate and stock high-wing Mega Stick. Lower guesses of 0.05 and 0.2 found the same solution. The [solver](../../../app/physics/trim.gd) now tries 0.2 after ordinary shaft level-trim failure, keeping the earlier diagnostic if unsuccessful. No changes to force laws, acceptance tolerances or the tick integrator. The Stik trial converged at 4.26% throttle and 5,176 RPM, the Mega Stick at 3.68% throttle. The [regression](../../../app/tests/test_shaft_equilibrium.gd) failed before the fix and passed after it. The earlier unbalanced shaft still refuses. All four original golden flights passed.

### Recorded commands and decision

The scratch input SHA-256 was `01196151bfb8e47cbf15eef9e9d7a6040df53dbf1c78b4367a4e1509ba74df26`. Across all four installations the two backends agreed on frame digests covering tick zero and every accepted boundary, including inputs, continuous and discrete states, previous body, loads and events. Each accepted native tick advanced the stage and context counters. All 16 native recordings and four additional reference baselines replayed exactly. The separate reference candidate passes used the baseline checkpoint and split integrator. All four were complete with `solver_changed=false`. The coupled trial uses its own trim and different state layout.

Maximum absolute differences from the basic Stik at matching ticks. The sampled columns use reader candidate mode. The coupled columns use the same golden commands from the trial's own trim. The glide provides the stopped-engine control.

| Tape | Ticks | Sampled ΔRPM | Sampled Δheight, m | Coupled ΔRPM | Coupled Δheight, m |
| --- | ---: | ---: | ---: | ---: | ---: |
| Roll | 600 | 3,940 | 0.716 | 3,922 | 0.736 |
| Pull and throttle | 720 | 3,054 | 0.905 | 3,051 | 0.605 |
| Rudder doublet | 720 | 3,257 | 8.743 | 3,247 | 9.173 |
| Glide | 1,200 | 0 | 0 | 0 | 0 |

**Keep the basic Stik on lag as a D1 exception.** The estimated schedule moves the powered maneuvers substantially. Sampled integration lacks coupled spin reaction. [Golden v1](../../../app/tests/golden_flights.gd) refuses coupled shafts. Fresh [Workshop recipes](../../../app/workshop/compiler.gd) at 1.25× scale, weight or power succeed on the donor and refuse on the shaft build. [Saved variants](../../../app/workshop/store.gd) retain their base bytes. The current compiler, store and frozen-trial checks passed. The fresh recipe comparison does not test migration of a saved library. Keep the donor, IDs, selection, goldens and existing saves unchanged. Require a supported coupled regression format, Workshop coverage, a defensible part-throttle fit and the adoption card and cost comparisons before promotion.

### Verification boundary

The 25 short native flight CSVs were identical before and after the trim retry. All 10 edited or new GDScript files passed checked parsing. The standalone companion profile check failed on both source revisions. The [behavior manifest](../../../app/data/ai/companions/behavior-manifest.json) disagrees with `app_root.gd` and `main.gd`. The solver rebind covers neither source. The scoped checks exclude concurrent working-tree edits, including ground-vehicle physics.
