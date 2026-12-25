# Wings past the stall, up to 90°

2026-12-25. Two wind tunnels measured whole wings through 90° near the Reynolds number of the models. Both show **more force than our flat-plate law**, most of all between 25° and 50°. One of them also measured biplanes. The [Big Gasser](../big-gasser/2026-12-25-post-stall-trial.md) flies the measured wing since 2026-12-25; every other airplane is as described here.

[post_stall_wings.py](../../../research/aero/post_stall_wings.py) holds the transcribed tables and prints this comparison.

## Sources

- [NACA Report 317](https://ntrs.nasa.gov/citations/19930091387) (Knight, Wenzinger 1929): Clark Y wings of aspect ratio 6, biplanes with several gaps and staggers, and flat plates. Re 151,000–153,000.
- [TU Delft open data](https://doi.org/10.4121/16620226) (Ma, Smeur, de Croon 2021, CC0): one MH32 wing, 1 m by 0.225 m, at every angle from −180° to 180°, with five flap settings and with the propeller at 0, 50 and 70 % throttle. The table uses 13.5 m/s, about Re 200,000.

## One wing

Resultant of lift and drag, as a coefficient:

| Angle | Our law | Clark Y | Flat plate | TU Delft |
| ---: | ---: | ---: | ---: | ---: |
| 30° | 0.62 | 1.03 | 1.06 | 1.00 |
| 45° | 0.87 | 1.12 | 1.17 | 1.22 |
| 60° | 1.07 | 1.25 | 1.29 | 1.36 |
| 75° | 1.19 | 1.33 | 1.38 | 1.46 |
| 90° | 1.23 | 1.36 | 1.40 | 1.50 |

- **At 30° the law gives about 60 % of the measured force.** It gives lift 0.52, against 0.83 to 0.92 measured, and drag 0.33, against 0.54 to 0.55.
- **At 90° it is 10 to 18 % low.** `CD90` is about 1.2 on the whole fleet; these wings give 1.36 to 1.49.
- **The direction is right.** The force stays perpendicular to the chord within 6°, as the law assumes.
- **Who uses this law:** every airplane except the Extra 300S and the Avanti, which have a tabulated polar.

This extends the known FASER result, which stops near 30°, to deep stalls, harriers and flat descents. **Do not raise the law on its own.** The [spin study](spin-post-stall-2026-10-19/README.md#4-reading-and-next-steps) found that holding this lift in the present strip law stops the Stik from spinning. The data belong to [D8b-R2d](../../plans/ugly-stik-pullup.md), as the static target from 30° to 90°.

## Two wings

Our Mega Stick biplane has its wings 0.96 chord apart, with the upper one 27 % of the chord forward. Report 317 tested 1.0 and 25 %.

- **Lift slope: agrees.** The biplane has 0.843 of the single wing's slope; ours has 0.848 of the high wing's. Tunnel-wall effects could lower the measured ratio to about 0.83.
- **Maximum lift: agrees.** 1.16 against 1.17 for the single wing. Ours uses 1.1 for both.
- **Above 60° the lower wing shelters the upper one, and ours does not model it.**

| Angle | One wing | Biplane, 25 % stagger | Ratio | Ratio without stagger |
| ---: | ---: | ---: | ---: | ---: |
| 45° | 1.12 | 1.12 | 1.00 | 0.88 |
| 60° | 1.25 | 1.13 | 0.90 | 0.70 |
| 75° | 1.33 | 0.90 | 0.68 | 0.49 |
| 90° | 1.36 | 0.68 | 0.50 | 0.49 |

Both columns use the total wing area. A flat descent of the biplane should therefore meet about half the drag that its area suggests. This belongs to the two-wing model in [MGS-16](../../plans/mega-stick.md).

## Limits

- Wings alone, in steady flow. A fuselage, a tail and rotation change the result.
- Report 317 corrected only the flat plates for blockage. Its Clark Y and biplane values are as measured; for this wing size the correction reaches 6 % at 90°.
- Two TU Delft runs of the same wing differ by up to 0.18 in lift coefficient below the stall and by 0.06 or less from 25° to 90°. Do not take the lift slope from it.
- The TU Delft powered runs include thrust, which was not measured separately.
