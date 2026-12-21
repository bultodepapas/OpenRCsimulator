# FWU-35 · Post-stall wing fits on the Extra family

21 December 2026 · [Phase D](../../plans/fixed-wing-physics-unification.md#phase-d--adoption) · [Reproduce](../../../research/fixed-wing-unification/README.md#extra-post-stall-comparison-fwu-35) · [Matrix](FWU-35-matrix.csv)

**Keep each installation's current fit.** With the current split-camber tail, the same wing change has opposite effects on upright rotation in the 300S and EP. None of the tested settings resolves the divergent spiral. No new aircraft data, equations or goldens were adopted.

The [Gasser generator](../../../research/big-gasser/build_aircraft.py) now discards a donor wing table and rebuilds its own offset in the original key order. Previously an EP table could silently reach a much larger wing. The [regression](../../../research/big-gasser/test_build_aircraft.py) inserts the 300S table, progression and offset into a disposable EP donor and compares the serialized Gasser aero block. The [Twin Porter](../../../research/guaro3d-twin-porter/build_aircraft.py) already discards that table and replaces the surfaces. Generator checks preserved the Gasser, EP and Porter inputs including both electric supply modes.

## What changed in the trials

At fixed tail, controls and installation, cross three wing treatments with aft displacement of the separated force by 0, 0.125 and 0.25 local chord. The stock controls use their original files.

- **Blend** uses the analytic stall law. The Gasser uses 0.125 and both EP supplies use zero.
- **Uniform** uses a table without spanwise progression. **Graded** applies full progression to the same table. The 300S uses graded and 0.25.
- Use the 300S table as installed. For the Gasser and EP, rebuild the [EX-14h recipe](../../../research/extra-300/ex14/fit_wing_polar.gd) on the installed attached slope, intercept and drag endpoints. This transfers knot angles, lift retention, separation fractions, drag schedule and a synthetic negative branch. Compare blend to uniform for the whole table and uniform to graded for progression alone.

An initial whole-file JSON rewrite moved an aerodynamic reference coordinate by a rounding unit. Discard those results. The final probe replaces only the aero object and checks the serialized parsed data outside the two experimental fields. It also checks both existing 300S table branches byte for byte when retained.

The [FASER analog](../flight-robustness/D8b-R2/analog/README.md) measured a different high-wing airframe near Re 360,000. Its forced roll response includes a sideslip-rate term. The matrix reports a static 25 m/s bench estimate of peak lift coefficient over 8–18°, lift at 25° and roll damping at 15° using [the same definitions](../../../research/flight-robustness/d8b-r2/analog/make_v2.gd). The model has no Reynolds-dependent fit. Using S/b and assumed kinematic viscosity 1.5 × 10⁻⁵ m²/s, the [stock slowest trim through start](FWU-01-linux-inputs.csv) spans roughly 238–433 thousand on the 300S, 418–697 thousand on the Gasser and 112–173 thousand on the EP. A low-Re EP fit still needs its own evidence.

## How to read the matrix

The [v5 pilots](../../../research/flight-test/flight_test.gd) fly independent trims and feedback histories. Turns integrate absolute earth-vertical rotation over six seconds of commanded entry. Right and left refer to rudder input, including [inverted attempts](../../../research/flight-test/card_stalls.gd). A peak stall angle and a later high rotation rate can satisfy the card at different times. A pullout after a spiral can also satisfy its recovery flag.

The [reducer](../../../research/fixed-wing-unification/extra_post_stall.py) preserves the card flags and applies three additional screens to the 20 Hz samples.

1. In **each** of the last two seconds of held input, require signed mean rotation above 120°/s in magnitude with consistent direction across windows. At least 18 of 20 samples per window must simultaneously exceed that rate in that direction and pass the relevant signed stall-start angle.
2. For **arrest**, require the card's climb criterion, no floor stop and six final samples after release spanning 0.25 s inside the two stall angles, under 45° bank and below 0.5 rad/s in both roll rate and earth-vertical rotation.
3. **Pullout** additionally requires total body rate below 0.5 rad/s over those samples. This stricter screen can miss a controlled climb while the pilot is still pitching up. A rejected step leaves both fields blank and records the accepted tick count and reason. Interpret recovery only for a sustained entry.

These are sampled diagnostics. They cannot establish long-term stability, a sustained spin equilibrium or neutral-stick recovery. The [35% Extra 260 measurements](FWU-45-spin-and-tail-wake-study.md#1-measured-spins-question-1) give 279–286°/s and 14.8–15.9 m/s sink on three left spins. Its mass, rates and recovery procedure differ.

## Results under the current tail law

The attached trim prediction held at the card's reporting precision. At start speed, angle of attack, pitch command and throttle agreed within every installation across all nine trials. The two EP supplies require different throttle (0.484 ideal, 0.434 pack).

| Installation | CL at 25°, blend → graded | Clp at 15°, blend / uniform / graded | Power-off stall range, m/s | Start spiral doubling, s | Bank at 10 / 30 s, degrees |
| --- | --- | --- | --- | --- | --- |
| 300S | 0.567 → 0.928 | +0.742 / +0.001 / −0.034 | 11.04–11.15 | 7.3 | 32.4 / 49.4 |
| Gasser | 0.586 → 0.953 | +0.827 / −0.040 / −0.075 | 12.50–12.72 | 6.9 | 33.2 / 46.3 |
| EP, both supplies | 0.586 → 0.953 | +0.827 / −0.040 / −0.075 | 8.05–8.12 | 4.4 | 42.9–43.0 / 43.2 |

Progression increases the modeled roll damping near stall. At fixed wing treatment, moving the force changed neither bench quantity to the precision shown. The linear spiral remained divergent for every Extra. In the [hands-off test](../../../research/flight-test/flight_test.gd) after small elevator and aileron pulses, none reached the altitude floor in 30 s. The Stik control banked 7.5° at 10 s and 6.9° at 30 s. The finite disturbance response and the linear eigenvalue describe different experiments.

- **300S.** At 0.25 chord the analytic wing produced 3.53 / 3.19 upright turns (right / left). The uniform table reduced that to 0.54 / 0.83 and the stock graded table gave 0.63 / 0.86. Halving the offset on the graded wing gave 0.95 / 1.74. Neither the number of turns alone nor the card's entry flag establishes a sustained spin.
- **Gasser.** At 0.125 chord the stock wing gave 0.33 / 0.38 upright turns. The uniform and graded tables gave 0.70 / 0.73 and 0.71 / 0.75. All nine settings missed the card's spin criterion in all four directions. The [earlier Gasser trial](../big-gasser/2026-12-16-elevator.md#why-change-the-tail) used the previous tail and a mirrored table. Its large drop in turns cannot be attributed to this wing change under the current tail.
- **EP.** At zero offset the ideal supply gave 0.92 / 0.88 upright turns on the stock blend and 1.54 / 1.56 on the graded table. At 0.25 chord the same comparison gave 0.84 / 0.72 and 1.97 / 2.22. Using the 300S offset as a remedy for the EP would confound table and moment changes.

## Entry and recovery

Across the nine wing/offset combinations, each orientation gives 18 attempts per installation. The two EP supplies gave the same counts. The last two columns require a sustained entry first.

| Installation | Orientation | Card spin | Sustained | Then arrested | Then settled in pullout |
| --- | --- | ---: | ---: | ---: | ---: |
| 300S | Upright | 9 | 8 | 8 | 0 |
| 300S | Inverted | 18 | 18 | 0 | 0 |
| Gasser | Each | 0 | 0 | 0 | 0 |
| EP, per supply | Upright | 10 | 4 | 4 | 0 |
| EP, per supply | Inverted | 5 | 3 | 0 | 0 |

The 300S pilot reported a climb on every inverted attempt. On stock left entry the sampled body yaw rate still went from −2.52 to +3.24 rad/s across the final quarter-second. On upright attempts the pilot was often still pitching up at the end. The Gasser passed the stricter pullout check after all 36 spirals. None of those tests demonstrates recovery from sustained rotation.

On stock EP the two-second mean Re estimates span 124–166 thousand upright and 118–161 thousand inverted. The four upright entries per supply meeting the sustained criterion all used the 0.25 offset and a table. The 300S stock wing gave no sustained upright entries at that same offset. This is insufficient evidence for transferring a fit.

The negative control is an unchanged Stik, flown once in each direction and orientation. Its upright mean rotation was +166 / −163°/s, but only 12 and 7 samples respectively met both thresholds in the first window. Both inverted attempts passed the hold and arrest screens. The stricter criteria can exclude unsteady spins. No change to the Stik follows from this screen.

## Inverted EP recovery

Of 36 inverted EP attempts, 28 reached the 40 s limit without the card's recovery condition and eight had a rejected step. Per supply these were both stock directions, blend at 0.25 right after tick 1901, and uniform at 0.25 left after tick 1895. All completed the six-second hold. The torque diagnosis below applies to the stock ideal supply.

The stock EP's right and left attempts reach the release, then stop after accepted ticks **2019** and **2109**. In a separate disposable ideal-supply reference copy, print the rotor speed, stage time, drive, required torque and friction just before the [electric reverse breakaway refusal](../../../app/sim/flight_session.gd) in `_coupled_response`. At 8.4125 and 8.78958 s respectively, RPM and drive torque were zero. Holding the rotor stationary relative to the airframe required 0.006949 and 0.006966 N·m against 0.006875 N·m of available friction.

The first rejection is at the current state and the second at an RK trial. The generic joint-stage error combines several causes. Here the [C++ coupling](../../../research/native-kernel/src/nk_electric_coupling.hpp) and reference explicitly refuse forced reverse shaft motion. The [electric session test](../../../app/tests/test_electric_session.gd) independently checks the friction boundary. Preserve the refusal until a signed shaft law is qualified. There is no evidence tying this result to the earlier upright left-spin problem.

## Verification

Linux x86-64, headless, calm air, 240 Hz. Frozen flight sources from `cad6ac5b8`, [FWU-12 native installation](FWU-12-loader.md#linux-checks), official Godot 4.8 beta 2. The following SHA-256 identifiers apply to the uninstrumented flights.

| Input | SHA-256 |
| --- | --- |
| Engine | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Solver source | `31717d31d1f4c33fc4772b8d82ee553418cb5bb6182e61bccbba2771e070bcca` |
| Native library | `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc` |
| Flight probe | `beffa2902a729c23438b6f9e8e0af21c8a3c9bedc0605b3cd1906a0fef300b6f` |

The checked runner collected 37 native cards including the Stik control. Every accepted tick in the seven flown tests per card had native execution, totaling 1,037,645 accepted ticks and 4,153,330 stage calls. The five stock controls and graded Gasser at 0.125 chord also ran on the reference path. The ordered body-state hashes, entry ticks, accepted lengths, floor flags and rejection reasons matched on all 42 paired flights. The static sweeps use the reference bench. The electric session suite passed 98 checks.

[Replay results](FWU-35-replay.csv) cover both upright directions on all five controls. Twenty complete exact replays on their recorded backends verified 43,534 rows. Sixteen reference candidate runs matched the reference tapes' ticks, times and commands using [the flight-log comparator](../../../tools/flight_log/flight_log.py). Each uses the stock initial state and one changed input. The 300S varies progression or offset. Gasser and EP vary table or offset. The first measured state difference was at tick 1 for table or progression and ticks 66–87 for offset. The comparison reports body-rate RMSE pooled across the three components in rad/s over the full tape. All reports had unchanged solver identity. Candidate replay says nothing about closed-loop pilot adaptation.

This is a Linux sensitivity study. It does not qualify a new fit, measure performance, establish physical fidelity or replace pilot review.
