# FWU-38 step 3: aileron and dihedral on six more aircraft

2026-12-25. Six aircraft rolled 1.3 to 1.4 times too fast for the same aileron. Their aileron power, and their dihedral effect where they have dihedral, now use the same lattice as their roll damping. The Corsair ([F4U-22](../f4u-corsair/F4U-22/README.md)) and the P-51D ([P51-27](../p51-realism/P51-27/README.md)) already had this repair.

The method agrees better with a flight-tested aerobatic RC airplane than the old one did. None of these six models has flight data of its own, and no pilot has reviewed the result.

## Cause

[Step 1](FWU-38-roll-damping.md) lowered roll damping, because strip theory ignores the downwash that opposite loads on the two halves induce. An aileron and the dihedral in a sideslip load the wing the same way, but both terms still came from strip theory. The airplane kept its old roll moment with less damping against it.

[antisymmetric_loading.py](../../../research/aero/antisymmetric_loading.py) gives the missing factor for each wing:

| Aircraft | Aileron | Dihedral |
| --- | ---: | ---: |
| Extra 300S | 0.729 | none |
| Extra 300 EP, Big Gasser | 0.725 | none |
| Twin Porter | 0.708 | none |
| Turbo Lumber | 0.763 | 0.742 |
| Avanti S | 0.760 | 0.759 |

Adverse yaw from the ailerons scales with their lift, so it falls by the same factor.

## Against a flight-tested RC airplane

The University of Kansas flew aileron steps with a one-third-scale 75 cc Yak-54 (2.41 m, 12.8 kg) and recorded aileron, roll rate and bank ([Leong 2008](https://kuscholarworks.ku.edu/entities/publication/b0f2f081-04f2-49f7-8714-987158fcfe4f)). [Jager 2008](https://kuscholarworks.ku.edu/entities/publication/6c9fedba-924c-4150-bc41-79a47b6d34da) gives its measured geometry.

Leong replayed the recorded aileron through a handbook model, which banked 1.39 times as far as the airplane. That model has the error described above. With derivatives from a vortex lattice, the replay followed the flight closely.

[yak54_roll_check.py](../../../research/aero/yak54_roll_check.py) puts the Yak-54 wing through our own methods. The figure is roll `pb/2V` per radian of aileron; the flight gives 0.66 (0.63 to 0.70 over the three steps).

| Method | Value | Over flight |
| --- | ---: | ---: |
| Strip aileron, lattice damping (before) | 1.11 | 1.68 |
| Lattice for both (now) | 0.82 | 1.24 |

Both rows include the 0.8 flap effectiveness that the Extra 300S uses. The fleet's own aerobatic airplanes, whose ailerons span less of the wing, give:

| Aircraft | Before | Now |
| --- | ---: | ---: |
| Extra 300 EP, Big Gasser | 0.91 | 0.66 |
| Extra 300S | 0.81 | 0.59 |

Read this comparison with care:

- **Speed is not stated for the steps.** The flight value assumes the 36 m/s trim speed of the handbook model. Turn rate and bank in the second step suggest 28 to 38 m/s. A slower flight would raise the flight value and shrink the remaining excess.
- **The published lattice match is partly luck.** Its input file describes a wing about 2.76 m across, not the measured 2.41 m. Our check uses the measured wing.
- **It tests the method, not the six airplanes.** Their wings and ailerons differ from the Yak-54's.
- **The remaining 1.24 was not tuned away.** It is within what speed and flap effectiveness can explain.

## In the simulator

Each aircraft flew the 40-test [flight card](../../../research/flight-test/README.md) before and after, on the GDScript reference model. Peak roll rate with full aileron, in degrees per second, left and right averaged:

| Aircraft | At 0.8 of top speed | At cruise | At 1.3 of stall speed |
| --- | ---: | ---: | ---: |
| Extra 300S | 605 → 424 | 430 → 317 | 348 → 282 |
| Extra 300 EP | 1,270 → 944 | 849 → 636 | 725 → 555 |
| Big Gasser | 781 → 573 | 509 → 378 | 426 → 328 |
| Twin Porter | 425 → 280 | 309 → 230 | 299 → 228 |
| Turbo Lumber | 583 → 408 | 340 → 288 | 337 → 286 |
| Avanti S | 1,100 → 848 | 528 → 401 | 458 → 347 |

The number of valid tests, before and after, is 40 and 40 for the Extra 300S, 38 and 38 for the Extra 300 EP and Big Gasser, 38 and 37 for the Twin Porter, 37 and 37 for the Turbo Lumber, and 38 and 39 for the Avanti S.

Changes beyond roll rate:

- **Extra 300 EP, snap roll.** It now leaves the snap after about 100° of roll instead of 246° to 313°. It could not finish one before either. Improved the same day by the [post-stall change](../extra-300-electric/2026-12-25-post-stall.md): at full stick it now reaches 240° right and 321° left.
- **Twin Porter, inverted.** The card pilot no longer settles inverted at 0.6 of top speed. The slower half roll leaves the nose higher, and the pilot's pitch corrections then grow. At 0.8 of top speed the hold is unchanged.
- **Twin Porter, aileron rates.** Normal rate copies the Turbo Lumber's manual low-rate roll. That now needs all the Porter's aileron travel, so its normal and full aileron rates are the same.
- **Twin Porter, held stall.** Bank reaches 85° instead of 53°, because the ailerons have less power to hold the wings level.
- **Avanti S.** Its left inverted spin becomes a spiral, and the power-on stall now mushes instead of dropping a wing. It loses 86 m instead of 45 m.
- **Turbo Lumber.** The right snap roll stops 16° short instead of 133°.

## Limits

- The 0.8 flap effectiveness, which all six aircraft use, is an estimate. No aileron of this fleet has been measured.
- The Linux native library was rebuilt for this data in the [25 December renewal](2026-12-24-native-renewal.md) and passed the full fleet campaign. The Windows and macOS libraries still need it. Until then these aircraft fly on the GDScript reference there.
