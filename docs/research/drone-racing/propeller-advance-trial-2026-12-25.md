# Trial: drone thrust that falls with speed

2026-12-25, DR-04, branch `trial/drone`. It tries changes 1 and 4 of the [waiting list](../flight-dynamics/rc-studies-2026-12-25.md#changes-waiting-to-be-applied) in a copy. The evidence for the problem is in [Drone propellers lose thrust with speed](propeller-speed-loss-2026-12-25.md).

**Result: hover does not change, full throttle becomes about 58 km/h slower and fast cruise uses about two thirds more current.** The simulator keeps its old law until the owner accepts this and a pilot has flown it.

## The law

`quadratic-advance-v1` multiplies the old static thrust and torque by functions of the air speed at each rotor hub. Both functions are exactly 1 in still air, so hover, the motor bench rows and the static maximum stay as they were. The code is in [rotor.gd](../../../app/physics/multirotor/rotor.gd). The old law `quadratic-static-v1` still loads and gives the same numbers.

`x` is the air speed along the thrust axis and `y` the speed across the disc, both over the speed at which thrust reaches zero.

| Case | Thrust over static | Torque over static |
| --- | --- | --- |
| Climbing or moving forward along the axis | `1 − a·x − (1 − a)·x² + c·y²` | `1 + p·x + q·x²` |
| Descending into its own air | up to 10 % less near the hover inflow speed (about 6.4 m/s here), then more | 1 |

Air faster than the tests covered counts as the test limit. Moving air never drives a motor.

## Fit to measurements

`python3 research/drone-racing/propeller_advance.py` repeats the fits.

| Propeller | Source | Zero thrust at J | Thrust error, rms | Torque error, rms |
| --- | --- | ---: | ---: | ---: |
| 16 × 8, three blades, air from 0 to 90° (243 points) | [NASA TM-20210014010](https://ntrs.nasa.gov/citations/20210014010) | 0.72 | 1.7 % | 3.5 % |
| Same, descending, 95 to 180° (132 points) | same | – | 4.4 % | – |
| 5 × 3.75, three blades | [UIUC volume 2](https://m-selig.ae.illinois.edu/props/volume-2/propDB-volume-2.html) | 0.73 | 1.8 % | 1.5 % |
| 5 × 4.92, two blades | same | 1.14 | 0.9 % | 1.3 % |
| **F5146 of our quad** | interpolated by pitch | **1.00** | not tested | not tested |

The NASA points were read from the vector markers of figures 44 and 47; [the CSV](../../../research/drone-racing/nasa-tm-20210014010-points.csv) keeps them.

The descent loss is small on purpose. [Shetty and Selig 2011](https://m-selig.web.engr.illinois.edu/pubs/ShettySelig-2011-AIAA-2011-1254-LRN-VSR-Props.pdf) found a clear dip for a 10 × 5 propeller and very little change for a 10 × 10. Our propeller has nearly the pitch ratio of the second one.

## Flights before and after

Same automatic pilot, full pack, still air: `research/drone-racing/advance_flights.gd`. The range uses the two UIUC propellers instead of the interpolation.

| Flight | Old law | New law | Range |
| --- | ---: | ---: | ---: |
| Hover throttle | 13.9 % | 13.9 % | same |
| Best level speed | 73.7 m/s (265 km/h) | 57.4 m/s (207 km/h) | 176–218 km/h |
| Best climb at full throttle | 70.6 m/s | 54.5 m/s | 46–58 m/s |
| Height gained in 5 s at full throttle | 319 m | 249 m | 210–262 m |
| Current at 10 m/s | 3.3 A | 3.4 A | 3.4–3.5 A |
| Current at 20 m/s | 4.5 A | 6.0 A | 5.6–8.0 A |
| Current at 30 m/s | 9.5 A | 15.9 A | 14.2–23.8 A |
| Full roll stick at 30 m/s, time to 90 % of the rate | 71 ms | 75 ms | – |
| Height to stop a descent of 8 m/s at 40 % throttle | 1.28 m | 1.32 m | 1.27–1.42 m |

A rotor that rises on one side of a roll now loses thrust and the other gains it, so the air resists rolling. At hover this damping is small (0.0001 N·m·s/rad); climbing at 15 m/s it is 20 times larger. The flight controller hides most of it.

## Limits

- No tunnel test of an F5146, or of any propeller at racing rotor speed, was found. The size of the loss is an estimate; its shape is measured.
- `c` and the descent loss come from a much larger propeller.
- The random shaking of thrust in a descent, up to ±30 % in Shetty and Selig, is not modelled. Neither is the pull across the disc, which keeps its old value.
- Flights are simulator results, not tests of a real quad.

## Checks

All 28 `test_mr_*` and `test_dr_*` suites pass with the new data (19 on the development VM, the rest on Primis with the full art). `test_mr_rotor_advance.gd` compares the law with 36 of the NASA points. With the old data file, the new code repeats every automatic flight above digit for digit.

## Before it goes into the simulator

1. Owner's decision and a pilot's flight.
2. The data file changes, so its hash changes with it. Recordings made with the old file must be checked, and race records compare differently from then on.
3. `propeller_speed_loss.py` must read the old law's data or be marked as history.
