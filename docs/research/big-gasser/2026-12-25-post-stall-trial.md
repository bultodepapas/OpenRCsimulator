# Big Gasser 123 · Flight past the stall, trial

25 December 2026 · BG-14 · [Plan](../../plans/big-gasser.md) · Trial copy `trial/gasser`. **Not in the simulator** until the owner accepts it.

**With full controls, today's Gasser does not spin: it goes into a spiral dive. The trial spins both ways, upright and inverted, and recovers in a quarter turn.** Snap rolls stop near level and the 30° harrier holds. Top speed, roll rate, pitch feel and knife edge change by less than 2 %.

## What was missing

At the attitude and rates measured in the spins of a real 35 % Extra 260 ([Ragheb and Selig 2013](https://m-selig.ae.illinois.edu/pubs/RaghebSelig-2013-AIAA-2013-2806-StallSpin.pdf#page=13)), today's wing carried 0.6 of the weight, roll was slightly over-damped and the nose-down moment was about two thirds of what a steady spin needs. Four parts repair it:

| Part | Value | Measured on | What it does |
| --- | --- | --- | --- |
| `wing_polar`, with stall progression | [Table](../../../research/big-gasser/measured_polar.gd) | Whole wing to 90°, NACA Report 317 table IV | About 1.6 times the force at 30° |
| `wing_separated_cl_beta` | −0.19 /rad | NASA FASER (Ultra Stick 120), Owens and others, AIAA 2006-3306 fig. 2b | A stalled wing rolls away from sideslip about four times harder |
| `separated_rotation_cm` | −1.5 | FASER rotary balance, Denham and Owens 2016 fig. 25 | Rotation pushes the nose down, with the square of the rate |
| `wing_separated_aileron` | 0.28 | Wing with flap to 80°, [TU Delft data](https://doi.org/10.4121/16620226) | Stalled ailerons keep part of their roll. Today almost nothing is left at 45° |

The last three are new, optional and general. They act only on the separated share of the wing. A file without them gives the same loads bit for bit, and so does attached flow. [Definitions](../../AIRCRAFT_CONTRACT.md) · [Test](../../../app/tests/test_separated_wing.gd)

Aileron roll kept, against the attached value:

| Angle of attack | Today | Trial | TU Delft |
| ---: | ---: | ---: | ---: |
| 20° | 0.32 | 0.44 | 0.48–0.63 |
| 30° | 0.38 | 0.45 | 0.47–0.54 |
| 45° | 0.05 | 0.37 | 0.33–0.42 |
| 60° | 0.18 | 0.26 | 0.20–0.27 |

"Today" here is the trial wing table without the aileron term.

## Before and after

[Flight card](../../../research/flight-test/README.md), same tests and pilot, GDScript reference. Every flight was valid.

| Test | Today | Trial |
| --- | --- | --- |
| Spin, right / left | Spiral, 0.33 / 0.38 turns in 6 s | **Spin, 2.3 / 1.9 turns**; stops in 0.26 turn |
| Inverted spin | Spiral, 0.5 turns | **Spin, 2.25 turns**; stops in 0.1 turn |
| Snap roll, stop error right / left | −107° / +20° | **+24° / +5°** |
| Snap roll, peak rate | 170 / 165 °/s | 239 / 182 °/s |
| Harrier at 30° | Not held, 6° of rock | **Held**, 1.7° of rock, elevator 0.88 |
| Harrier at 45° | Rolls off, 64° of rock | No roll-off; full elevator holds less than 45° |
| Hover, aileron against torque | 0.97 | 0.76 |
| Stall, power off | 12.7 m/s, wing drops 29° | 12.3 m/s, wing drops 8° |
| Stall held 5 s, controls neutral | Banks 23°, loses 47 m | Banks 5°, loses 30 m |
| Full-stick roll rate, top speed, knife edge | — | Same within 2 % |

**The card overstates height lost in stall recovery.** It reports 80 → 133 m after the held stall and 22–30 → 108–114 m after the crossed stall. In the logs the wing lets go at once in both versions. The test pilot's angle-of-attack integrator then holds about 0.5° instead of 4° for two seconds, in a full-throttle dive. With an integrator that works only near its target, the same flights lose **66 → 48 m** and **10–14 → 11–12 m**. The power-off stall also drops from 34 m to 12 m on today's data. This affects every airplane on the card and needs its own card revision.

## Against the measured spins

Engine idling, spins to the right, means over 4 s. The study is scaled to this wing loading and span. [Tool](../../../research/big-gasser/spin_matrix.gd)

| Controls | | Roll °/s | Yaw °/s | Pitch | Sink m/s |
| --- | --- | ---: | ---: | ---: | ---: |
| Rudder 29°, ailerons neutral | **Measured**, elevator 14° | 213 | 141 | −57° | 14.1 |
| | Today, elevator 30° | 1 | 2 | −22° | 16.2 |
| | Trial, elevator 30° | 229 | 138 | −58° | 17.4 |
| | Trial, elevator 14° | 154 | 58 | −68° | 23.7 |
| Rudder 40°, elevator 46° | **Measured** | 142 | 112 | −51° | 13.7 |
| | Today | 15 | 33 | −7° | 13.6 |
| | Trial | 114 | 141 | −39° | 12.9 |
| Ailerons with the spin | **Measured**, elevator 14° | 333 | 94 | −59° | 22.3 |
| | Trial, elevator 30° | 199 | 178 | −47° | 13.6 |

- **Elevator angles do not transfer.** The study airplane balances at 35 % of the chord and ours at 30 %, so ours needs more elevator for the same angle of attack. Rows with 14° and 30° compare the spin, not the control.
- **Ailerons with the spin are still wrong.** The real airplane rolled faster and fell faster. The trial flattens.
- **Ailerons against the spin** stop it in both directions. The real airplane always left the right spin that way, but flattened to the left.

## Limits

- **The values are borrowed.** FASER is a high-wing trainer type, the Delft wing is a small test wing and NACA 317 used a Clark Y. No Gasser data exists past the stall.
- **Wing rock may now be too small.** Real large aerobats rock in a harrier; the 45° case shows 0.3°.
- **Cutting the engine in a spin can end the flight.** It happened in 2 of 12 spins, as the propeller coasted to a stop at about 2.4 rpm. The next integration stage puts its speed just below zero, and gasoline shafts have no rule for that instant (`_coupled_rpm` in [flight_session.gd](../../../app/sim/flight_session.gd)); electric shafts do. The gap is in shared engine code and older than this trial. **Repair it, in both kernels, before the change ships.**
- **Native C++ does not have the three terms.** The trial flies the GDScript reference.
- **No pilot has flown it.**

Seen on the way and not changed: static thrust is about 12 % above published DA-120 figures. A panel study of a [similar Yak-54](../flight-dynamics/rc-studies-2026-12-25.md#whole-airplanes) suggests that our pitch and yaw stability may be high.

## Checks

On the final data, GDScript reference: separated wing (15), aero continuity (64), spatial continuation (91), spatial wind (267), wing polar (126) and session (8), wing-body roll (40), body side force (64), hover admission (23), aero (23), tail rate moments, creator compiler (196), Big Gasser (605), aircraft contract (7,775), catalog (175), modes (42), fuel contract (44) and the four golden flights pass. `test_workshop_descriptor` and `test_crash_cost_common_coverage` fail only because they pin the old aircraft file by hash. The full suite, native parity and the 3D scenarios have not run.

## If accepted

1. Repair the gasoline propeller's last instant before it stops.
2. Port the three terms to the native kernel and prove parity.
3. Renew the file pins, references and native library, then run the full suite.
4. Ask a pilot to fly spin, snap roll and harrier.
5. Try the same parts on the Stik and the Extras. "More force past the stall" alone stopped the Stik from spinning; here it needed the sideslip and rotation terms.
