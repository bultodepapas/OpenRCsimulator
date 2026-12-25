# Blimp fin strength

2026-12-25, for BL-04 in the [airship plan](../../plans/rc-airship.md). **In the simulator** since 25 December 2026, by the owner's decision, with [less elevator travel](#elevator-travel). No pilot has flown it yet. In the tables, "today" is the blimp before the change.

**Result: raise the fin `lift_slope_scale` from 0.85 to 1.5 (range 1.2 to 1.65) and add a small vortex-lift term of 2.6 (range 1.5 to 3.3).** The earlier guess of 1.4 was close: it keeps 0.65 of the theory, against 0.70 measured. The blimp then flies straight on its own. Before, it fell into an endless turn at 4 and 6 m/s.

With the full elevator travel, full forward stick at 4 m/s ended in a near-vertical dive, about 80° nose-down instead of 43°. The adopted blimp uses 65 % of the travel and gives 45°.

## Where the numbers come from

The [Akron tunnel tests](akron-tunnel-data-2026-12-25.md) measured one airship with two tails, at nine pitch angles and nine elevator angles. The theory for fins on a hull ([NACA Report 1307](https://ntrs.nasa.gov/citations/19930091008)) counts the faster air around the hull and the load that the fins cause on it. Real tails keep only part of it.

| Fin law | Mark I, elevator neutral | Mark I, deflected | Mark II, neutral | Mark II, deflected |
| --- | ---: | ---: | ---: | ---: |
| As strong as today's blimp | 56 % | 54 % | 54 % | 53 % |
| Slope only, best fit | 11 % | 13 % | 7 % | 15 % |
| Slope and vortex, best fit | 4 % | 6 % | 2 % | 5 % |

The figures are the error in the tail's turning moment, as a share of that moment.

- **Slope:** both tails keep 0.70 of the theory in the joint fit. Fitting one tail predicts the other just as well. Today's 0.85 keeps about 0.39.
- **Why a single slope is not enough:** its best fit needs 0.98, which is too strong with the elevator deflected and too weak at 20°. That is the ratio that grew from 1.5 to 2.2 in the earlier note.
- **Vortex term:** short fins shed vortices that add force with the square of the angle. The term is `K · sin a · |sin a| · cos² a`, with `a` the fin's own angle without the flap. K is 3.4 on both tails. It is zero with the wind from the side, where the tests already agree with us.
- **Independent check:** [NACA Report 604](https://ntrs.nasa.gov/citations/19930091679) measured pressures on three fins. From 11.6° to 28.1° the force grew 2.3 to 3.1 times. The new law gives 2.9 and the slope alone 2.35. At 34° the new law is 7 to 23 % too high, because the fins start to stall.
- **Rudder and elevator:** theory gives a deflected flap a smaller hull bonus, but flaps on short fins work better than our formula assumes. The two cancel. Measured flap effect is 0.50 and 0.42 of the fin's own; our formula gives 0.44 and 0.45. No separate factor is needed.

## From the Akron to the blimp

| Step | Effect |
| --- | --- |
| Theory for our three fins, over the game's formula at scale 1 | 2.33 |
| Inverted Y instead of a cross | Already counted by the game; theory adds 4 % |
| Kept in reality, as on the Akron | × 0.70 |
| The force acts ahead of the fin's middle, so its arm is shorter | × 0.93 |
| **`lift_slope_scale`** | **1.5** |
| **`vortex_lift_coefficient`**: 3.4, with a thinner hull at the tail and the same arm | **2.6** |

**Low Reynolds number** changes little that we can show. The hull's boundary layer takes an estimated 14 % of the pressure at our fins, against 12 % on the Akron. Flat plates of aspect ratio 2 to 3 at model Reynolds numbers keep the theoretical slope (Ananda, Sukumar and Selig 2015). A wrinkled envelope, hinge gaps or early flow separation could lower it; that is why the range reaches down to 1.2.

The scale belongs to this blimp's geometry. Do not copy it to another airship: the game measures fin span at the fin's middle, while the theory uses the trailing edge.

## Static turning moment in yaw

| Angle | Today | Slope 1.4 | Slope 1.5 and vortex | Akron, Mark I and II |
| ---: | ---: | ---: | ---: | ---: |
| 3° | 0.046 | 0.032 | 0.028 | 0.050, 0.043 |
| 9° | 0.130 | 0.089 | 0.068 | 0.100, 0.087 |
| 15° | 0.202 | 0.135 | 0.088 | 0.088, 0.070 |
| 20° | 0.250 | 0.164 | 0.090 | 0.043, 0.035 |
| 90° | −0.298 | −0.298 | −0.298 | not compared |

A positive value turns the nose further from the wind. With the vortex term the curve flattens near 18° and then falls, as on the Akron.

## Flights

The game's own session at 240 Hz: real mixer, motors and battery, calm air, 80 g heavy, same inputs. Averages are over the last 10 s of each phase.

| Flight | Today | 1.4 | 1.5 | **1.5 and vortex** |
| --- | ---: | ---: | ---: | ---: |
| Hands off for 60 s after 2° of sideslip, 2 m/s: heading change | 24° | 4° | 3° | **3°** |
| Same, 4 m/s | 256° | 6° | 4° | **4°** |
| Same, 6 m/s | 479° | 6° | 5° | **4°** |
| Nose-up attitude in that flight, 4 m/s | 9.5° | 6.2° | 5.6° | **5.2°** |
| Full yaw stick, 4 m/s: turn rate | 24°/s | 21°/s | 21°/s | **18°/s** |
| Same: radius | 3.6 m | 5.3 m | 5.7 m | **8.3 m** |
| Same: sideslip | 29° | 21° | 20° | **14°** |
| Turn rate 10 s after release | 4.7°/s | 0.5°/s | 0.3°/s | **0.2°/s** |
| Rudder without the stern thruster: radius | 10.6 m | 13.6 m | 14.0 m | **17.2 m** |
| Full back stick, elevator only: attitude | 31° | 35° | 36° | **34°** |
| Full forward stick, elevator only: attitude | −32° | −71° | −77° | **−71°** |
| Full forward stick, with the stern vector: attitude | −43° | −80° | −80° | **−83°** |
| Hover, full yaw stick: turn rate | 36.0°/s | 36.4°/s | 36.4°/s | **35.8°/s** |

- **Straight flight today:** at 4 m/s it settles at 3.2° of sideslip and 4.8°/s; at 6 m/s, at 3.8° and 8.6°/s. At 2 m/s it does not diverge, only drifts.
- **How much is enough:** the endless turn is still there at scale 0.95, weak at 1.0 (1.5°/s at 6 m/s) and gone at 1.1. The whole range of 1.2 to 1.65 flies straight.
- **Turns are wider,** because stronger fins also resist turning. At 2 m/s the stern thruster dominates and the turn barely changes (0.6 m).
- **Ends of the range at 4 m/s, full yaw stick:** radius 6.1 m at 1.2 and 1.5, 9.4 m at 1.65 and 3.3.
- **Forward stick:** half stick at 4 m/s gives −24° instead of −10°; full stick at 2 m/s gives −12° instead of −2°. The elevator is 1.8 times as strong and only the low center of gravity resists it. That height is an estimate. [Less elevator travel](#elevator-travel) tames it.
- **Full back stick with vectored thrust** hardly changes: the thrust brakes the blimp and swings it around with either fin law.

## Elevator travel

`mixer.elevator_on_pitch` is the share of the 20° fin travel that full pitch stick uses. Yaw keeps all of it. A blimp without the field uses the full travel. The adopted value is **0.65**: the pitch attitude at 4 m/s comes back to what pilots know.

| Attitude after 30 s | Before | New fins, full travel | 0.55 | **0.65** | 0.75 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Full forward stick, 4 m/s | −43° | −83° | −36° | **−45°** | −56° |
| Same, elevator only | −32° | −71° | −24° | **−32°** | −41° |
| Half forward stick, 4 m/s | −10° | −24° | – | **−13°** | – |
| Full forward stick, 2 m/s | −2° | −12° | −5° | **−6°** | −7° |
| Full back stick, elevator only, 4 m/s | 31° | 34° | 23° | **25°** | 28° |

- **At 6 m/s, full forward stick held for 30 s still ends in a vertical dive** with any of these values. It did before the change too, at 89° nose-down.
- Nose-up with the elevator alone is 6° less than before. With vectored thrust, which is the normal case, the thrust does that work.

## One value or a law change?

- **Value only, 1.5:** cures the endless turn and keeps every other vehicle's files untouched. Full turns still slip 20°.
- **Value and vortex term (recommended):** matches both Akron tails and gives the wider, flatter turn. It adds an optional field. Without the field, 20,000 random states give the same bytes as before. It edits `app/physics/`, so the shared solver identity changes for every vehicle.

## Checks

During the trial, on Primis, before and after: all ten `test_airship_*` and blimp controller tests pass; `test_airship_dynamics` grows from 50 to 55 checks, and to 57 with the elevator share. After the change only: Workshop UI and drafts, toy parachute, lake session, Home roster, Home, preview costs, ClearView donor and multirotor log tests pass. `test_skin_inventory` fails because the test copy lacks the skin kits; it was not run on the old version.

The [adoption record](../fixed-wing-unification/2026-12-25-study-corrections.md) has the full suite. Not run: a rendered flight, a real transmitter, wind, or a replay of an old player log.

**What changes with it**

- Handling figures in the [BL-12 record](BL-12/README.md), full-throttle attitude and climb, describe the old fins.
- Old blimp flight logs belong to the old data and will not replay exactly. Workshop builds keep their own copy of the blimp, so by reading the code they keep the old fins.
- No golden recording contains the blimp.

## Limits

- One airship, one tunnel, a Reynolds number over ten times ours. No blimp of this size has been measured.
- The Akron's fins are thick and rounded; ours are thin plates.
- Fin positions on the Akron are traced from a drawing.

## Repeat it

- `python3 research/rc-airship/fin_strength.py` prints the theory, fits and transfer; `test_fin_strength.py` checks them. [`akron_tables.py`](../../../research/rc-airship/akron_tables.py) holds the printed tables.
- [`fin_strength_flight.gd`](../../../research/rc-airship/fin_strength_flight.gd) flies one variant per process, about 100 s each. Run it and [`static_stability.gd`](../../../research/rc-airship/static_stability.gd) with the [checked runner](../../tools/shared.md#one-godot-script).
- `python3 research/rc-airship/build_data.py --check` confirms the blimp's data matches its design file.
