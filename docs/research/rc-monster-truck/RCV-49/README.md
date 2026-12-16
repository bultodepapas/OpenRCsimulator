# RCV-49 · RC truck tuning, 16 December 2026

The [shared chassis](../../../plans/rc-native-dynamics.md#shared-car-physics) now uses the installed linkage, dampers, bars and stops in both evaluators. Bisonte gets useful low-speed throttle travel. MONSTER CAR 2 picks up revs sooner and brakes straighter. All results below are simulations. No matching instrumented vehicle, dyno sheet or driver assessment was available.

## Matched drives

Ángela, Apple M1, Godot 4.8 beta 2, native ground extension, headless. Each row starts from rest on a level road with friction 0.85 and rolling multiplier 1. Hold the requested throttle for five seconds. Values are body-forward m/s at 240 Hz. The five-second sample is taken while Nitro is still accelerating. [Paired results](comparison.json) include all 48 runs, session costs and build identities.

| Truck | Command | Earlier 1 s | Revised 1 s | Earlier 5 s | Revised 5 s |
| --- | ---: | ---: | ---: | ---: | ---: |
| Bisonte | 10% | 2.689 | 1.027 | 8.260 | 1.091 |
| Bisonte | 25% | 5.152 | 2.702 | 11.187 | 2.891 |
| Bisonte | 50% | 6.896 | 5.266 | 11.764 | 5.891 |
| Bisonte | 100% | 7.493 | 7.493 | 11.891 | 11.891 |
| Nitro | 10% | ≈0 | ≈0 | ≈0 | ≈0 |
| Nitro | 25% | ≈0 | 0.111 | 0.823 | 0.690 |
| Nitro | 50% | 0.374 | 0.979 | 4.492 | 5.267 |
| Nitro | 100% | 1.892 | 2.622 | 13.169 | 14.629 |

Branch from each endpoint into full braking or one second coasting with 45% steering. Across all eight revised drives, 240 versus 960 Hz differed by at most 0.0027 m/s at five seconds, 5 mm in northward stopping displacement and 2.2 mm in eastward turning displacement. These are numerical comparisons on one surface.

## Braking and load transfer

The earlier full-throttle Nitro run entered braking at 13.17 m/s. Even with straight steering it slid 0.96 m sideways and peaked at 3.94 rad/s of yaw. Forward speed alone falsely indicated a stop during the spin. Use the norm of all three body velocity components below 0.1 m/s. The following comparison isolates brake bias by starting each run from **the same revised state** at 14.63 m/s, preserving 4.8 N·m total capacity.

| Front brake share | North displacement (m) | Absolute lateral drift (m) | Peak absolute yaw (rad/s) |
| ---: | ---: | ---: | ---: |
| 50% | 16.246 | 1.235 | 4.244 |
| 60% | 15.983 | 1.074 | 3.393 |
| 65% | 15.579 | 1.210 | 2.736 |
| 70% | 15.373 | 1.402 | 1.438 |
| 72% | 14.939 | 0.148 | 0.113 |
| **75%** | **15.139** | **0.065** | **0.105** |
| 80% | 16.039 | 0.028 | 0.054 |
| 85% | 17.244 | 0.005 | 0.023 |

The design's 50.6% static front load, 109.6 mm CG height and 400 mm wheelbase give a simple braking estimate of 50.6% + (0.85 × 0.9) × 109.6/400 ≈ 71.6%. Rear unloading explains why an equal torque demand can saturate the rear tires first. The selected 75% leaves a margin near that transition. Adding ±0.1 rad/s initial yaw kept drift below 0.075 m. At the same entry state, 240/480/960/1920 Hz stopping displacements were 15.13867/15.13864/15.13849/15.13846 m. Bisonte retains its [previously tested split](../RCV-handling/README.md). Loose surfaces and split grip still need separate tuning evidence.

## Shared suspension and steering

The [delivered mechanical estimates](../../../../assets/vehicles/monster-car-2/datos_simulacion_1.json) and [generator](../../../../research/rc-monster-truck/monster-car-2/build_vehicle_data.py) supply these optional capabilities. None depends on engine type.

- Compression-positive wheel travel selects damping by axle and direction. Multiplying shaft damping by the squared 0.273 motion ratio gives front 12.10/19.02 and rear 11.85/18.62 N·s/m. Both directions dissipate energy. The scalar mean remains a fallback. [Associated Electrics](https://img2.associatedelectrics.com/pdf/cars_and_trucks/shared/Tapered-and-Flat-Piston-DifferencesV3.pdf) describes how piston geometry affects damping direction. The coefficients here come from the supplied design.
- Each anti-roll bar acts on left minus right travel with equal opposing forces. At 0.4 m track, rates of 101.3 and 79.5 N/m give 16.21 and 12.72 N·m/rad. Equal heave adds zero bar force. Energy is half the rate times squared travel difference, once per axle.
- The elastomer starts at 28 mm. The final 8 mm of wheel travel produces 2.36 mm shaft crush. Use the average motion ratio 0.295 over that interval. For crush x in mm, shaft force is 12x + 4x³ N. Multiply by 0.295 for wheel force, about 23.86 N at full bump. Integrated work is 0.001(6x² + x⁴) J. Hold this force beyond full travel and add separate hard-stop compliance. Static support solves the same monotone law. The lab spring scale also scales the elastomer, leaving the separate bars unchanged.
- The mean front angle drives the visible linkage. The inner/outer half-difference grows with squared mean angle to 2.502° at lock. The two contact directions reach 26.965° and 21.961°, matching lock and staying within 0.072° of each of the 15 source rows. The same derivatives drive angular velocity and acceleration. Parallel steering remains the fallback.
- In a level 60 mm drop, peak wheel compression at 240 versus 1920 Hz was 24.31/24.30 mm for Bisonte and 21.75/21.48 mm for Nitro. This drop stays below the progressive stop. Double gravity tests exercise its static support and a split-bump test checks work at 32 mm. At double gravity, half spring scale and 1.5 kg ballast, Nitro rebounds through the elastomer at 0.25 s and settles within 0.1 mm of loaded travel at 0.5 s. The test now checks both phases, all four final travels and vertical speed.

## Motors and common aircraft principles

**Electric.** The old torque multiplier let almost any throttle approach the same unloaded speed. Apply the fixed-voltage, zero-idle-current reduction of the [aircraft motor](../../../../app/physics/electric_motor.gd) and [voltage and back-EMF equations](https://docs.simplefoc.com/voltage_torque_mode). In the requested direction, wheel torque magnitude scales with max(0, duty − max(0, aligned speed)/120). The original stall torque and reverse factor still apply. Coast above the commanded speed. Limit counter-torque to commanded stall torque during reversal. No regeneration, battery sag or explicit differential is implied. The signed clutch load bypasses this electrical law entirely.

**Glow.** The [HPI F4.6](https://www.hpiracing.com/en/kit/107014) uses a slide carburetor and lists 2.9 hp at 32,000 rpm. The [O.S. MAX-28XZ](https://www.os-engines.co.jp/english/line_up/engine/car/catalog/12830.html) lists 3.26 hp at the same speed. The estimated engine produces about 1.86 kW there after drag. These products establish scale and leave the actual torque curve uncertain. Keep the existing estimate. The old 38,000 rpm clamp discarded about 748 W at full throttle. The curve now extends to its existing 40,000 rpm endpoint, with a free-running equilibrium around 39,745 rpm. External back-driving can still reach the cap.

A straight slide across a round bore uncovers a circular segment. Half the [aircraft carburetor lens](../../../../app/physics/glow/carburetor.gd) gives that segment up to mid-travel. Mirror the remaining area above halfway. This maps quarter travel to 19.55% incremental area. Both engine evaluators receive the same area. Telemetry retains accepted transmitter travel. The [HPI manual](https://www.hpiracing.com/assets/documents/instruction_manuals/vol_2_111598_nitro_star_f4.6_v2_engine_with_pullstart_160123.pdf) describes a mechanical idle opening. We approximate restricted idle flow by constant idle power above idle and preserve the recovery torque below it. A stalled or empty engine still cannot fire. The aircraft's tuned barrel, breathing, mixture, cooling and propeller loads do not identify these car parameters. At steady idle the estimated consumption is only 0.278 g/min. Treat endurance as unvalidated.

**Inertia and weight.** A 39 mm × 8 mm aluminum cylinder at 2,700 kg/m³ and 80% fill gives about 20.6 g and 3.9 × 10⁻⁶ kg·m² for the modeled flywheel. The installed 15 × 10⁻⁶ includes an assumed 11 × 10⁻⁶ for crank, clutch shoes and equivalent reciprocating mass. The previous 100 × 10⁻⁶ stored 561 J at 32,000 rpm. The revision stores 84 J. Sweeping 7, 10, 15, 20, 30 and 100 × 10⁻⁶ at 120–960 Hz exposed a 120 Hz engine speed error above 1,300 rpm for the lightest case. At 240 Hz, the selected estimate crosses clutch engagement in 37.5 ms versus 237.5 ms at the previous inertia. These calculations constrain plausible response. Other inertia values remain plausible.

Total modeled masses remain 5.52 kg and 7.026 kg. The [ARRMA KRATON](https://www.arrma-rc.com/en/product/arrma-1-8-kraton-6s-4x4-rtr-brushless-speed-truck/ARA8608V5.html) and [HPI Savage XL catalogue](https://www.hpiracing.com/assets/documents/catalogues/92003.pdf#page=24) use different equipment and battery or fuel conventions. Substituting their weights would discard the installed dimensions and mass inventory. The supplied tank's 118.1 g may include contents, so the 100 g fuel state still does not shift CG. The initial static fit still assumes equal sprung corner loads and retains the averaged main spring rate. Weigh individual corners, measure shock force and linkage travel, log throttle/RPM and coast-down, then measure braking and turning on several surfaces before claiming hardware accuracy.

## Cost and release boundaries

On Ángela M1 the [Bisonte straight drive](../../../../research/rc-monster-truck/performance-r2/bench_active_session.gd) and [Nitro track sequence](../../../../research/rc-monster-truck/monster-car-2/rcv37/bench_session.gd) ran with AC power, editor headless, native selected, recording and rendering off. Alternate old and new, three runs each, 60 warm-up ticks. Values are medians of run means and run p95s in microseconds. Each version follows its own trajectory under the same command sequence.

| Session | Measured ticks per run | Earlier mean / p95 | Revised mean / p95 | Earlier → revised friction cap hits |
| --- | ---: | ---: | ---: | ---: |
| Bisonte | 480 | 388 / 452 | 418 / 624 | 0 → 5 |
| Nitro | 960 | 685 / 1,088 | 711 / 1,066 | 754 → 815 |

Mean CPU time rose by about 30 and 25 µs per tick. Both means remain below the 4,167 µs tick interval. More measured ticks reach the 128-sweep limit. A cap hit alone does not measure residual force error. Preserve solver tolerance and prioritize the [friction residual investigation](../../../plans/rc-car-performance.md#rcv-48c--address-sustained-friction-cost-and-convergence). No rendered FPS or GPU result follows from this run.

Adding the carburetor to Nitro's source identity exposed a two-slot digest cache cycling over three files. The first candidate averaged 606 µs per explicit identity query. Keeping room for all four session artifacts reduced that to 159 µs, compared with 110 µs before adding the dependency. The byte comparison still reads each file. Individual entries remain limited to 256 KiB and total retained payload stays within 512 KiB. The [identity harness](../../../../research/rc-monster-truck/monster-car-2/rcv41/bench_identity.gd) passed 27 artifact comparisons and 82 validation cases on Ángela. Trajectory hashes matched across the cache adjustment for each truck. Nitro exact replay and checkpoint restoration passed on all three final runs.

## Reproduction and scope

Compare the RCV-48 chassis in `d9b65c5e6` with this implementation. Use the [native build guide](../../../../research/rc-monster-truck/native/README.md) and [checked runner](../../../tools/shared.md#one-godot-script) for each project. Keep the [tuning script](../../../../research/rc-monster-truck/rcv49/bench_tuning.gd) external to both projects and pass one of these options after `--`.

| Argument | Output |
| --- | --- |
| `--output=/absolute/fresh.json` | 24 acceleration, total-speed stop and turning cases for each build |
| `--split` | Eight brake biases times three yaw perturbations |
| `--ride` | Drop and identical-state brake refinement through 1,920 Hz |
| `--rotor` | Six inertia estimates at four step sizes |

Both Linux x86-64 (Uranio, GCC 13.3) and macOS ARM64 (Ángela, Apple Clang 2100.3.34.2) built solver v7 with native source SHA-256 `02256129b04c122288424be88ba91d4940caab5a85bb3b42a39a1e525668f130`. Both passed 17,453 native parity checks, 34,299 geometry comparisons, 190 installed integration checks, 72 body checks, 28 electric checks, 81 Nitro dynamics checks and 41 Nitro session checks. The body and engine laws changed deliberately. Rebuild the ground extension for each platform. The Nitro composite now binds the shared carburetor and midpoint v3. Earlier solver identities are refused.

Ángela also exercised the glow carburetor, handling, passivity, replay, service, road batching, walls, damage and visual bindings. Six isolated, eight scenery and two extended lake sessions restored same-build checkpoints. Four aircraft golden flights replayed within tolerance on Linux. No aircraft code or golden data changed. Windows, release packaging, full CI, rendered frame pacing and real transmitter acceptance remain open.
