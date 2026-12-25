# Airship tunnel data: the Akron

2026-12-25, for BL-04 in the [airship plan](../../plans/rc-airship.md). The NACA tested a 6 m model of the airship Akron three times. This page compares the 5 m blimp with those tests. Nothing in the simulator has changed.

**Result: the blimp's hull is right, and its fins push about half as hard as they should.**

## Sources

| Report | Test |
| --- | --- |
| [NACA 432](https://ntrs.nasa.gov/citations/19930091505), Freeman 1932 | Lift, drag and pitching moment at −3 to 20°, bare hull and two tails |
| [NACA 566](https://ntrs.nasa.gov/citations/19930091641), Silverstein and Gulick 1936 | Forces near the ground, wind from 0 to 180° |
| [NACA 604](https://ntrs.nasa.gov/citations/19930091679), McHugh 1937 | Pressures on fins of different proportions, 12 to 34° |

The model is 5.98 m long with a fineness ratio of 5.9; ours is 5.1. Its Reynolds number is more than ten times ours. Coefficients use volume^(2/3) for forces and volume for moments. Moments are about the center of buoyancy, and a positive one turns the nose further from the wind.

## Hull alone

| Angle | Akron moment | Ours |
| ---: | ---: | ---: |
| 3° | 0.078 | 0.068 |
| 6° | 0.150 | 0.135 |
| 9° | 0.212 | 0.201 |
| 12° | 0.260 | 0.263 |
| 15° | 0.307 | 0.323 |
| 20° | 0.377 | 0.413 |

- **Turning moment:** within 13 % from 3 to 20°.
- **Side force:** ours is higher, about 0.09 against 0.054 at 9° and 0.27 against 0.18 at 20° (lift). The Akron is slimmer and at a higher Reynolds number, so this alone does not justify a change.
- **Wind from the side:** the Akron with fins gives 1.5 to 1.7 at 90°, read from a figure and close to the ground. Ours gives 1.72.
- **Drag at zero angle:** 0.019 for the bare Akron and 0.024 with fins. Ours uses 0.028, which is plausible at a lower Reynolds number.

## Fins

| Angle | Akron with Mark I fins | Akron with Mark II fins | Ours, yaw |
| ---: | ---: | ---: | ---: |
| 3° | 0.050 | 0.043 | 0.046 |
| 6° | 0.082 | 0.073 | 0.089 |
| 9° | 0.100 | 0.087 | 0.130 |
| 12° | 0.105 | 0.084 | 0.168 |
| 15° | 0.088 | 0.070 | 0.202 |
| 20° | 0.043 | 0.035 | 0.250 |

Both airships are unstable at small angles, which is normal. The Akron's moment peaks near 12° and then falls. Ours keeps growing to about 30°, so the blimp swings further before it settles.

Our fins have 23 % less area for the hull's size, but that is not the main cause. Our fin law applied to the Akron's own Mark I fins gives this:

| Angle | Measured fin coefficient | Our law | Ratio |
| ---: | ---: | ---: | ---: |
| 3° | 0.08 | 0.05 | 1.5 |
| 9° | 0.33 | 0.18 | 1.9 |
| 15° | 0.65 | 0.32 | 2.0 |
| 20° | 0.98 | 0.44 | 2.2 |

**Likely cause:** the law treats each fin as a plate on a flat wall and then takes 15 % off. On a hull, the air speeds up around the body and the fins also load the hull next to them. Slender-body theory puts that gain at (1 + r/s)², where r is the hull radius and s the fin-tip radius: 2.1 to 3.2 for the Akron, and about 2.0 for our blimp, before losses.

## What to do

**Done the same day:** the [fin strength study](fin-strength-trial-2026-12-25.md) derives 1.5 and a vortex term. The simulator flies them. The proposal below is history.

Raise the blimp's fin `lift_slope_scale`, now an estimate of 0.85, toward 1.4. That trial value cuts the yaw moment by a third: 0.089 instead of 0.130 at 9°, and 0.164 instead of 0.250 at 20°. The value is a judgment between our 0.85 and the measured gain, because three things differ from the Akron: three fins in an inverted Y, thin flat fins, and a far lower Reynolds number.

It changes how the blimp flies, so it needs flights before and after, the airship tests and the owner's opinion. The same scale also strengthens the rudder and elevator. The Akron supports that too: its elevator turns the hull 1.6 to 1.8 times as hard as our law predicts.

## Repeat it

- `python3 research/rc-airship/akron_tail.py` compares the fins; `test_akron_tail.py` checks the tables.
- [`static_stability.gd`](../../../research/rc-airship/static_stability.gd) prints the blimp's forces and moments, including the trial. Run it with the [checked runner](../../tools/shared.md#one-godot-script).

The fin arm of the Akron is scaled from a drawing, ±4 %.
