# Big Gasser 123 flight and integration audit

**16 December 2026 · BG-03 to BG-09 · Experimental**

The Big Gasser has enough simulated power for vertical flight. The biggest open question is how much of that power reaches the control surfaces at high incidence. A second issue affected pilots immediately. The default Sport and Normal pair limited elevator to 11° and rudder to 20°, while the prepared 3D tests used up to 35° on both.

**To fly the high-travel setup**, open Pause, expand More options if present, then select **Rates → Full**. Centre the sticks before resuming. Full removes aircraft expo. A gamepad keeps its own conditioning. N or L3 alternates between Normal and the selected high position. The [input setup](../../FIRST-LAUNCH.md) still decides whether the simulator, an assigned switch or the transmitter controls rates. Sport remains the starting profile for ordinary flights. The choice lasts for the session.

## Fleet comparison and priorities

The [implementation plan](../../plans/big-gasser.md#bg-05e--flight-and-integration-audit) separates corrections that can be checked from the equations and artwork from calibration that needs measurements. The [fleet comparison](2026-12-16-3d-audit.md#what-transfers-across-aircraft) gives the underlying loading and travel data.

| Reference | Finding and action |
| --- | --- |
| Jensen Ugly Stik .60 | Retain the control path, trim order and replay checks. The Gasser carries 10.33 kg/m² versus 6.20 on the Stik. Using the trainer’s travel or approach speed would obscure the difference. Check both through the shared rate selector. |
| Electric Extra 300 | Related geometry, identical maximum throws, 4.21 kg/m² and a 140 ms centre-to-stop time versus 100 ms. Both generators had the same moment reference error. Correct both electric supplies and the Gasser, keeping separate mass, speed and torque models. |
| Twin Porter | Reuse its reference-point conversion and retain byte-identical generated files for both supplies. Keep the twin installation and control mixing independent. |
| GP Extra 300S .60 | Keep the signed snap, spin and ground-effect comparisons. A [prior trial with its separated wing shape](2026-12-16-elevator.md#why-change-the-tail) lost all four spin entries with the earlier tail. Test any new polar with the present elevator model. |
| P-51 and F4U | Reuse finite fuel, shaft equilibrium, changing balance and native integration checks. Keep the 28×10 propeller, inertia and slipstream specific to this aerobat. |
| Turbo Lumber | Like its paint builder, fail the construction if a required finish cannot be applied. This prevents a partially assembled Diamond model loading without its display engine. |

## BG-05e · The tail force was shifted twice

At zero incidence and sideslip the tail rate force is set by rotation about the centre of gravity (CG). The moment stored in the data must be about the aerodynamic reference point (ARP). The previous values already described the CG moment. Moving them again in [Aero](../../../app/physics/aero.gd) reduced the damping magnitude.

The [shared generator helper](../../../research/aero/rate_moments.py) uses aft-positive distance `d = xCG − xARP`. It writes `Cmq_ARP = Cmq_CG − CLq d/c` and `Cnr_ARP = Cnr_CG − CYr d/b`. The incidence arms, force derivatives and residual body yaw term stay fixed. This runs during data generation. The existing native and reference evaluators still perform the runtime transfer including live fuel balance.

| Installation | Stored Cmq before → after | Stored Cnr before → after |
| --- | ---: | ---: |
| Big Gasser | −11.59791 → −11.82720 | −0.194540 → −0.197606 |
| Electric Extra | −11.08451 → −11.56246 | −0.187669 → −0.194070 |

[Dimensional check](../../../app/tests/test_tail_rate_moments.gd) at 13 and 22 m/s, 1.225 kg/m³, neutral controls and ±0.1 rad/s pitch or yaw. Compare half the signed load difference with the independently calculated force and its CG moment. The original Gasser and both electric Extra records failed all 12 cases. Both Porter records passed eight. All 20 now pass. These checks cover the stated attached-flow limit. They do not identify separated-flow derivatives or the actual tail lift slope.

The [Lumber](../../../research/timber/tt07/derive_physics.py) and [P-51](../../../research/p51/p51-05/derive_physics.py) generators also warrant a datum review. Their residual terms differ and the P-51 includes a wing contribution to pitch-rate lift. Derive each complete wrench and preserve a baseline for each owner before extending this correction.

## BG-03 and BG-09 · Flight envelope

At full fuel, 12.973 kg and 160.52 mm CG aft of the root leading edge, the static model gives 266.4 N at 6,702 rpm, about 2.09 times weight. The [power check](../../../app/tests/test_big_gasser.gd) samples the installed interpolator at 1,501 advance ratios from 0 to 1.5, with the flow along the shaft. For positive thrust it checks the ideal disk lower bound on shaft power. During braking it bounds recovered power by axial drag times speed. Peak propulsive efficiency is 69.3% at J = 0.388. This checks energy consistency at a fixed RPM. The torque curve, wake distribution and transient RPM response still need matched data. The [manufacturer’s table](https://www.gpengine.world/archive/news/item/GP%20Engine_Instruction%20Manual_updated%202023.6.28.pdf#page=3) supports separate inventory entries for the 2.300 kg engine, 0.202 kg ignition and 0.330 kg mufflers. The installed CG and inertia remain estimates.

| Test | Result after correction | Interpretation |
| --- | --- | --- |
| Trim, stall, speed | Power-off stall 12.70 m/s at 19.9°, level maximum 44.56 m/s | Trim sweep and speeds unchanged at card precision. Indicated stall angle fell 0.1°. |
| Takeoff and landing | 13.3 m ground roll, 17.47 m/s liftoff, 15.50 m/s touchdown at 0.46 m/s sink | One scripted approach. Retest grass, crosswind and low fuel. |
| Full roll at 22 m/s | Right 455.9°/s and 0.96 s, left 460.3°/s and 0.95 s | The [bank passage method](2026-12-16-realism.md#speed-and-bank-passage) gives 0.961 and 0.952 s to upright within 50 ms sampling brackets. Height loss to upright was 3.3 and 3.2 m. |
| Knife edge | Both full-power holds sustained with about 61–62% opposite rudder. Both half-power holds failed. | The full-power ten-second windows including entry lost 15.9–16.0 m. |
| Snap at 20.33 m/s | Right stopped at 258°, left at 416°. Recovery lost 63.6 and 77.9 m. | Both entered stalled rotation. Neither stopped accurately at one turn. Each lost 0.1 m more than before. |
| Hover and torque roll | Prepared balance at 34.9% throttle and 54.4% right aileron. Peak drift 0.38 m after a 4° upset. Free roll −72°/s, brake time 4.59 s, exit climb 9.25 m/s. | The test pilot sees exact state. A prior [10% narrower wake](2026-12-16-powered-3d.md#bg-05c--model-and-uncertainty) changed the right-stop margin from +0.68 to −0.57 N·m. |
| Harrier | The prepared inverted hold at −40° stayed within 6 mm vertically for six seconds. Upright at 12 and 13 m/s the high-angle roots needed 43.4° and 37.8° up. | Entry and wing rock remain open. See the bounded check below. |
| Spins | With 14° elevator and 29° rudder the four signed entries turned 2.84–2.92 times in six seconds. Descent was 22.7–24.8 m/s and recovery cost 153–206 m across two pullouts. | Standard full-control entries spiralled. Compare descent and stop timing before tuning for flatter spins. |

The [high-angle scan](../../../research/big-gasser/check_3d.gd) uses one 45° seed at each of eight speeds. At the two slowest roots the modeled wake misses the horizontal tail. Holding the other root variables fixed and limiting elevator to 35° gives −6.04 and −1.64 N·m, nose down. At 17 m/s the branch trims with 32.4° up and 25.4% modeled tail immersion. The check now reports travel reserve and rejects a missing branch, excessive residual or loss of the 17–18 m/s trims. A different seed or sideslip could yield another solution. No travel increase or automatic assistance was added.

## BG-07 · Contact preparation

The [detail binding](../../../app/render/aircraft_detail.gd) already rejected whole interior meshes. Several assemblies still mixed film, cockpit and ribs. The [contact-mark cache](../../../app/render/crash/airframe_scuffs.gd) now omits known interior spans when building its local triangle search trees. It preserves unfamiliar materials and falls back to the original faces for unsupported layouts. The render meshes, collision contacts, damage and hinge transforms are unchanged.

| Original asset | Triangles in eligible meshes | Triangles submitted to contact trees | Reduction |
| --- | ---: | ---: | ---: |
| Base and six paint variants | 257,854 | 214,395 | 16.9% |
| Hot Rod | 268,902 | 225,226 | 16.2% |
| Delirio | 315,847 | 237,613 | 24.8% |
| Transparent | 300,735 | 238,055 | 20.8% |

Count each visible eligible mesh resource once. All ten finishes passed seven exterior hits and an inverted canopy hit. A [mixed mesh fixture](../../../app/tests/test_airframe_scuff_cache.gd) checks indexed ribs, unindexed panels, unknown materials and invalidation. The filter still obtains the source face buffer. These are preparation counts only. No frame-rate, memory or GPU improvement was measured.

## Reproduction and evidence

Use the [checked runner and host rules](../../tools/shared.md#one-godot-script) with pinned Godot 4.8 beta 2, Linux x86-64 headless, Dummy audio and the fixed 240 Hz step. The baseline is `a2c550b4f`. Aircraft SHA-256 prefixes were `1e0a2be958fa → c06c300335e1` for the Gasser and `83ad2b5c3e68 → e2503860e27f` for the ideal electric Extra.

1. Follow [flight logging](../../FLIGHT-LOGGING.md) on each matching build. Start airborne from stock trim at 22 and 14 m/s respectively. At ticks 0, 60, 120, 180, 240 and 300 add pitch +0.08, pitch −0.08, neutral, yaw +0.10, yaw −0.10 and neutral relative to trim. Stop at tick 360. Four baseline logs and four fresh logs replayed exactly on their recorded backends, all 361 rows complete.
2. Compare each original reference log with just its new aircraft file. Both candidate runs were complete with `solver_changed=false` on solver `9d4d3d0dc07f`. Commands matched throughout. First state differences occurred at tick 1. Maximum absolute pitch/yaw rate changes were 0.00365/0.00245 rad/s and 0.01269/0.01216 rad/s respectively. Final down displacement relative to baseline was +2.55 and +7.54 mm. The subsequent session edit and concurrent fleet changes gave solver identity `913d8a758a01` at `89de17a92`. Fresh native and reference CSV rows matched each other and the corresponding data-only candidate.
3. Run [flight-test v5](../../../research/flight-test/README.md) on the frozen solver with each data revision. Select trim sweep, power-off stall, maximum speed, roll rate, knife edge, snap, spin, inverted spin, inverted flight, held stall, takeoff and landing. All 12 Gasser cards produced valid measurements on both versions. The electric Extra returned 11 valid cards each time. Its separate inverted-spin card failed both times with a rejected nonfinite or malformed joint stage during right recovery and no left recovery. Touchdown sink rose from 0.45 to 0.54 m/s on its landing card. Retain these findings for the electric owner.
4. Run [the installed checks](../../../app/tests/test_big_gasser.gd) and [the 3D scenarios](../../../research/big-gasser/check_3d.gd) once on reference and again with `-- --require-native` after [native qualification](../../../research/native-kernel/README.md#verification-and-local-installation). All 148 mirrored source hashes matched checkout `89de17a92`. All 19 Linux installation gates passed, including mutant rejection. The 11 command and state tape hashes matched over 26,387 native ticks. The aircraft checks passed 605 reference and 661 native assertions. Four existing golden flights passed unchanged.
5. Run the rate, controller, EdgeTX, Pause layout, scuff, vehicle paint, economy, descriptor and native session/replay tests. Synthetic joystick and gamepad samples reached both 35° tail stops through the picker and reversed in 48 ticks. Radio and AUX ownership stayed intact. The [rate log](../../../app/tests/test_rates.gd) records one change while paused and replays the resumed flight exactly.

## What to measure next

1. **Powered authority first.** Obtain static RPM, thrust and torque at matched throttle and propeller conditions. Map axial velocity and swirl across both ailerons and the tail at 0, 3, 6 and 9 m/s. Compare the signed roll moment at both stops and pitch moment with elevator sweeps at 12–17 m/s. Fit one parameter group at a time. Repeat the hover upset and signed spin tests after each change.
2. **Control and ground response.** Measure loaded high-voltage servo transit and reversal times, link clearance, mounted mass, CG and inertia. Compare release timing left and right with a pilot. Check rudder-linked tailwheel centre motion against the fixed contact station, support loads and tire relaxation before changing compliance. The quoted damping ratio uses a mass/3 proxy.
3. **Pilot and platform acceptance.** Record entry and exit from both harriers, snap stop errors and recovery height on calibrated hardware. Measure input latency. Compare the [engine recording](2026-12-16-realism.md#artwork-sound-and-smoke) at pilot distance with the real airframe at matched RPM and load. Check the actual flight mix, show-smoke outlet, transparent surfaces, hinge motion and contact marks at 1080p first. Measure cold preparation time and frame cost separately. Full CI, other platform packages, real hardware and pilot acceptance remain open.
