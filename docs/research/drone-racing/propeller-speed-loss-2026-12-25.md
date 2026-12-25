# Drone propellers lose thrust with speed

2026-12-25, for DR-04 in the [drone plan](../../plans/drone-racing.md). It compares the 5-inch quad's rotor law with published tunnel tests. It describes the quad before the [new rotor law](propeller-advance-trial-2026-12-25.md), which the simulator flies since the same day.

**Result: our quad keeps its full static thrust at any speed. Real propellers do not, so it is about 30 % too fast at full throttle.**

## Thrust against speed

The law `quadratic-static-v1` depends only on rotor speed. The [UIUC propeller data](https://m-selig.ae.illinois.edu/props/volume-2/propDB-volume-2.html) include two 5-inch propellers with a pitch below and above our F5146 (5.1 × 4.6). `J` is speed divided by revolutions per second and diameter.

| Propeller | Static CT | Thrust reaches zero at |
| --- | ---: | ---: |
| DA4052 5 × 3.75, three blades, 7,044 rpm | 0.149 | J 0.735 |
| DA4002 5 × 4.92, two blades, 6,050 rpm | 0.149 | J 1.14 |
| F5146, interpolated by pitch | – | J 1.0 |

Applying that fall to our own motor, battery, drag and mass, at full throttle:

| Law | Thrust/weight, still | at 20 m/s | at 40 m/s | at 60 m/s | Top speed, level | Top climb |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Static, as now | 12.8 | 12.8 | 12.8 | 12.8 | 74.7 m/s (269 km/h) | 72 m/s |
| Fall of the 5 × 3.75 | 12.8 | 12.1 | 9.4 | 6.3 | 55.5 m/s (200 km/h) | 53 m/s |
| Fall of the 5 × 4.92 | 12.8 | 12.0 | 10.6 | 7.4 | 58.0 m/s (209 km/h) | 56 m/s |

Hover and slow flight do not change: up to 20 m/s the loss is 6 %. A pilot would notice it in long straights, climbs and power loops.

**Limits.** This is a calculation outside the app, with the air along the rotor axis. The tests ran at 6,000–7,000 rpm and a racing quad turns above 30,000. DR-01 already found [no public speed test of a racing propeller](DR-01/README.md) at racing speed. The size of the loss is therefore an estimate; that it exists is not.

## Descent

[Veismann and others](https://rotorcraft.arc.nasa.gov/Publications/files/77-2021-0193_Veismann.pdf) flew a multicopter freely in a vertical tunnel. Mean thrust fell by up to 20 % at 6–6.5 m/s of descent, 1.2 times the hover induced velocity, and both thrust and attitude shook much more. For our quad that point is near 7.7 m/s. Our law has no such loss.

## Air from the side

[NASA TM-20210014010](https://ntrs.nasa.gov/citations/20210014010) (Simmons and Hatke 2021) tested a 16 × 8 three-blade propeller with the air at 0 to 180° from its axis. Thrust falls with speed up to about 60°. At 90° and beyond it holds or falls slightly and then rises. The authors suggest tables in the axial and in-plane parts of `J`, which is a good format for DR-04.

## Body drag

[Russell and others 2016](https://rotorcraft.arc.nasa.gov/Publications/files/72-2016-374.pdf) measured four camera quads without propellers, level: 0.18–0.31 ft², or 0.017–0.029 m². Our much smaller racing frame uses 0.012 m². That is plausible; no racing frame was found.

## What to do

DR-04 should add the loss with axial speed first. It has data, the largest effect and no change in hover. The descent loss comes second. Both need their own law name, flights before and after and a pilot's review.

Repeat the table with `python3 research/drone-racing/propeller_speed_loss.py`; `test_propeller_speed_loss.py` checks it.
