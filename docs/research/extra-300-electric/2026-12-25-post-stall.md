# Extra 300 EP past the stall

2026-12-25. The Extra 300 EP could not finish a snap roll and took 8 s to recover from a stall held with full elevator. Past the stall, its wing force now acts farther aft, as measured wings of its size show. It then finishes most snap rolls and recovers from the held stall in under 3 s. Normal flight does not change.

This is one estimated constant with no flight data of this airplane behind it, and no pilot has flown it yet.

## Change

`aero.surfaces.wing_separated_force_offset` is 0.25, the same law and value as the [Extra 300S](../extra-300-realism/EX-14/README.md). As the wing separates, its force moves aft, up to a quarter chord when the flow meets the wing at 90°. That is the mid chord, where a plate across the flow carries its force. The value was not tuned to the results below.

## Evidence at this airplane's size

The EP flies near its stall at a Reynolds number of 100,000 to 170,000. [FWU-35](../fixed-wing-unification/FWU-35-extra-post-stall.md) kept the old behavior because the NASA model behind the Extra 300S was measured at 360,000. Two studies now cover the lower range:

| Source | Wing | What it shows |
| --- | --- | --- |
| [Ananda, Sukumar and Selig 2015](https://m-selig.web.engr.illinois.edu/pubs/AnandaSukumarSelig-2015-AeroSciTech-LowReWings.pdf), Fig. 7 | Flat plate, aspect ratio 4, taper 0.5, Re 80,000–120,000 | At the stall the pitching moment about the quarter chord jumps to about −0.07 and stays there to 30° |
| [Martinez-Aranda and others](https://riuma.uma.es/bitstreams/3007c79a-979a-4202-b9ef-a3b3ee773d92/download), Fig. 5 | NACA 0012, aspect ratio 2, Re up to 133,000 | The wing keeps about 0.9 of its peak lift to 30° |

The EP's wing has aspect ratio 5.6 and taper 0.53. Read from the first figure, the force sits this far behind the quarter chord:

| Angle of attack | Measured | Law at 0.25 |
| ---: | ---: | ---: |
| 20° | 0.095 chord | 0.056 chord |
| 30° | 0.088 chord | 0.083 chord |

So the law is right at 30° and still low near the stall. A flat plate stalls earlier than the EP's 13 % section, so this supports the size of the effect, not its exact start.

## Elevator travel decides the snap

The EP's full elevator is 35°, the mechanical stop of the model. It asks for about twice the angle of attack that the Extra 300S reaches at its stop. The airplane pitched to 55° in 0.4 s, lost a third of its speed and stopped rolling. A real airplane can bury a snap the same way.

Snap roll angle when autorotation ended or the pilot stopped it, right / left. The pilot stops it near 320°, to finish at 360°:

| Elevator | Before | Now |
| ---: | --- | --- |
| 17° | 318° / 318° | 317° / 317° |
| 24° | 64° / 336° | 328° / 332° |
| 29° | 242° / 336° | 285° / 320° |
| 35° | 92° / 112° | 240° / 321° |

About two thirds of the stick gives a clean snap on both sides. At full stick the right snap still stops short.

## Spin

The University of Illinois spun a 35 % Extra 260 with two elevator settings, idle and no aileron ([Ragheb and Selig 2013](../flight-dynamics/rc-aero-data-sources.md)). With 14° it turned at 235 °/s in roll and 150 °/s in yaw. With 46° it slowed to 135 and 119 °/s. A smaller airplane turns faster, so compare the trend and the spin parameter Ωb/2V (0.20 measured at 14°).

Total rotation, right / left:

| Elevator | Before | Now |
| ---: | --- | --- |
| 17° | 365 / 368 °/s | 383 / 385 °/s |
| 24° | 389 / 391 °/s | 202 / 211 °/s |
| 29° | 453 / 95 °/s | 170 / 243 °/s |
| 35° | 56 / 79 °/s | 56 / 63 °/s |

At 17° Ωb/2V is 0.21 and the nose sits 55° down, against 0.20 and 56° measured. The rotation now falls as elevator increases, as it did in flight, instead of jumping. At full elevator the EP still makes a slow spiral, where the real airplane kept spinning. It also sinks at 16 m/s, against about 9 m/s once the measurement is scaled to its wing loading.

## Full flight card

[Card v5](../../../research/flight-test/README.md), same application, old and new data. Both runs have 38 valid tests of 40. The two that fail, inverted spin and full-rudder knife edge, failed before.

| Test | Before | Now |
| --- | --- | --- |
| Held stall, neutral controls: time and height to recover | 8.4 s, 190 m | 2.7 s, 46 m |
| Held stall, wings kept level | 8.0 s, 170 m | 3.4 s, 54 m |
| Highest angle of attack in a full pull at start speed | 60° | 52° |
| Power-off stall: speed, height lost | 8.08 m/s, 48 m | 8.08 m/s, 49 m |
| Power-on stall: height lost | 59 m | 70 m |

Speeds, climb, glide, rolls, turns, loops, takeoff and landing stay within 5 %. In a full-rudder knife edge the nose rides 7° to 12° higher.

## Not adopted: the FASER lift table

The Extra 300S also has a [lift table](../extra-300-realism/EX-14/README.md#ex-14h--post-stall-wing-polar) fitted to a NASA model. Its static lift is closer to both studies above: the EP's current law keeps only 57 % of its peak lift at 25°. It was flown with and without the offset:

- At full elevator, table plus offset gives a real spin (Ωb/2V 0.15).
- At 17° and 24° the spin disappears (Ωb/2V 0.07 to 0.08), where the real airplane spun best.
- At full elevator the snap still stops at about 90°.

This is the trade-off already found on the [Stik](../flight-robustness/D8b-R2/analog/README.md). Keeping both the measured lift and the spin needs separated flow that lags the motion, step D8b-R2d-v3.

## Reproduce

```bash
python3 research/extra-300-electric/build_aircraft.py --check
python3 research/flight-test/run.py --out tmp/ep --aircraft extra-300-electric
```

For the elevator sweep, change `controls.max_throw.elevator` in a copy of the aircraft file and pass it with `--data`. [fit_wing_polar.gd](../../../research/extra-300/ex14/fit_wing_polar.gd) fits the lift table to another aircraft with its `--data` and `--out` options.

## Open

- The [Linux native library](../fixed-wing-unification/2026-12-24-native-renewal.md) covers this data and passed the fleet campaign. The Windows and macOS libraries still need renewal.
- Full-elevator spin, right snap at full stick and inverted-spin recovery.
- The EP offers full travel or a normal rate of 28 %. A middle rate for aerobatics, near two thirds, would suit it; that is an owner decision.
