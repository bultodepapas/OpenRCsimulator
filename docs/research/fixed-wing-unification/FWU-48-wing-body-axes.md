# FWU-48: roll and yaw of the wing in body axes

2026-12-30. On fifteen airplanes the ailerons pulled the nose out of the turn too hard. Their generators now put the wing's roll and yaw terms in the axes the simulator uses, and count the ailerons' drag once. The flight laws did not change.

No pilot has reviewed the result. Two warbirds have full-size flight data to compare with; the others have none.

## Cause

The simulator has two flight laws. At small angles `Aero._global_loads` reads a table of coefficients. Beyond that, `Aero._local_loads` adds up strips of wing. Three errors sat in the table:

1. **Wrong axes.** Wing theory gives `Cnp`, `Clr` and `Cnda` in stability axes, where x points into the wind. The table applies them in body axes. The large roll damping then leaks into yaw: at 4° of body angle `Cnp` moves by about 0.03, as much as the coefficient itself.
2. **Aileron yaw counted twice.** The rule `Cnda = −0.30 CL Clda` doubled a chart factor that applies once.
3. **Half of `Cnp`.** The rule `−CL/8` holds the tilted lift only. Uneven induced drag gives back more than half of it.

Turning the old numbers without repairing 2 and 3 would overshoot, by about `0.075 CL` in `Cnp`. The three repairs belong together.

## Rule

[wing_axes.py](../../../research/aero/wing_axes.py) works on the lattice that already gives [roll damping](FWU-38-roll-damping.md) and [aileron power](FWU-38-step3-aileron-dihedral.md). It takes the yaw from that lattice, keeps `Clr = CL/4`, and turns everything by the body angle at the reference lift.

[NASA TN D-6800](https://ntrs.nasa.gov/citations/19730002289) (Wolowicz and Yancey, 1972) has charts for the same terms. Lattice first, chart second:

| Aspect ratio | Aileron yaw, `−Cnda/(CL Clda)` | `Cnp/CL` |
| ---: | ---: | ---: |
| 4 | 0.238 / 0.260 | −0.049 / −0.039 |
| 6 | 0.163 / 0.182 | −0.060 / −0.053 |
| 8 | 0.125 / 0.137 | −0.068 / −0.063 |
| 10 | not read | −0.075 / −0.070 |

| Term | Turned? | Reason |
| --- | --- | --- |
| Wing roll damping, `Clr`, `Cnp`, its share of `Cnr` | Yes | The force of a lifting surface turns with the wind. |
| Both ailerons, roll and yaw | Yes | Same surface. They change together with the rates, or the yaw of a steady roll goes wrong. |
| Stabiliser roll damping | Yes, with the wing | It is a lifting surface. The choice moves `Cnp` by about 0.0003 at most. |
| Fin and fuselage | No | They are built from body-axis arms. |
| Dihedral | No | The yaw left over is about 0.0009 on the F4U and 0.0019 on the Turbo Lumber, against a `Cnb` near 0.05. |

## Yaw in a steady roll

`CnRoll = Cnp − Cnda Clp / Clda` is the yaw left when the ailerons balance the roll damping. A pilot sees it as the nose lagging the roll.

| Airplane | Table before | Table now | Strips now |
| --- | ---: | ---: | ---: |
| Extra 300S | −0.0356 | −0.0039 | −0.0049 |
| Extra 300 EP | −0.0553 | −0.0131 | −0.0122 |
| Big Gasser | −0.0542 | −0.0123 | −0.0124 |
| Impulso XL | −0.0435 | −0.0224 | −0.0266 |
| P-51D | −0.0746 | −0.0270 | −0.0273 |
| F4U Corsair | −0.0888 | −0.0399 | −0.0322 |
| Vantage Jet | −0.0337 | +0.0061 | +0.0017 |
| Twin Porter | −0.1353 | −0.0622 | −0.0761 |
| Turbo Lumber | −0.1674 | −0.0828 | −0.0878 |

## Flight, same inputs before and after

Half aileron from the start speed, rudder at trim, half of right minus left. Positive yaw follows the roll. The [probe](../../../research/fixed-wing-unification/fwu48/roll_entry.gd) flies the real session.

| Airplane | Yaw at 0.25 s, °/s | Peak sideslip, ° | Peak roll, °/s | Dutch roll damping | Spiral, s |
| --- | ---: | ---: | ---: | ---: | ---: |
| Extra 300S | 4.7 → 10.2 | 2.9 → 1.8 | 152 → 154 | 0.232 → 0.229 | −10.6 → −14.5 |
| Extra 300 EP | 5.6 → 21.1 | 7.7 → 4.9 | 322 → 332 | 0.283 → 0.277 | −6.4 → −9.2 |
| Big Gasser | 2.0 → 8.1 | 7.5 → 5.0 | 203 → 211 | 0.296 → 0.290 | −9.9 → −14.2 |
| Impulso XL | 9.1 → 12.4 | 8.1 → 7.6 | 397 → 397 | 0.387 → 0.380 | −6.1 → −8.6 |
| P-51D | −3.7 → 0.2 | 10.1 → 8.4 | 48 → 51 | 0.283 → 0.282 | 328 → 29 |
| F4U Corsair | −3.1 → −0.8 | 7.5 → 5.9 | 28 → 30 | 0.206 → 0.205 | 183 → 36 |
| Vantage Jet | 2.9 → 12.1 | 4.5 → 2.7 | 195 → 208 | 0.177 → 0.172 | −24.6 → −47 |
| Twin Porter | −19.3 → −6.0 | 13.3 → 10.9 | 85 → 93 | 0.232 → 0.216 | −5.4 → −7.1 |
| Turbo Lumber | −40.6 → −16.9 | 22.7 → 19.6 | 117 → 127 | 0.210 → 0.189 | −6.8 → −8.6 |

A negative spiral time means the bank slowly grows by itself; a longer one is gentler. All seven divergent spirals got slower and the two stable ones got stronger. No airplane changed from stable to unstable.

Dutch roll damping falls by up to 10 %, on the Turbo Lumber. Its old, too negative `Cnp` damped that motion. No airplane lost roll control: full-stick roll changes by −1 to +10 %.

## Warbirds against full-size flight tests

**F4U Corsair** ([method and data](../f4u-corsair/F4U-22/README.md)). The body's `Cnb` is fitted again, from −0.0225 to −0.0263, to keep the measured rudder per degree of sideslip.

| Per degree of sideslip | Real | Before | Now |
| --- | ---: | ---: | ---: |
| Rudder (fitted) | −0.776 | −0.770 | −0.775 |
| Aileron | 0.996 | 1.125 | 1.121 |

Roll rate over the real one was 0.96, 0.91 and 1.00 at 145, 197 and 253 mph. It is now 0.98, 0.99 and 1.11. The table is made for the lift at about 197 mph, where it now fits best. At 253 mph the wing carries less lift than the table assumes. The old match there came from two errors that cancelled.

**P-51D** ([method and data](../p51-realism/P51-27/README.md)). `Cnb` is solved again for the same 0.55° of rudder per degree of sideslip. Roll at a held speed rises about 5 %, from 0.00263–0.00270 to 0.00276–0.00288 per degree of total aileron. That is just above the later XP-51 ailerons (0.0025–0.0027) and inside the range of the original ones (0.0022–0.0033).

## Airplanes left as they are

- **Ugly Stik family.** Its positive `Cnp` and large `Cnda` were [identified together from flights](FWU-stik-lateral-oracle-study.md) of a similar airplane. Together they give −0.038 in a steady roll, against −0.047 from the strips. Changing one alone would break the accepted Dutch roll.
- **MoonRunner X99.** Its terms were identified from flights in body axes: −0.034 against −0.045.
- **Gliders.** The Minuet's hand-typed constants already agree: −0.068 in both laws. The trainer glider was not measured, because the probe cannot trim it.

## Second round: Mega Sticks done, A-10 and Heron waiting

The six Mega Sticks fly the new terms. Same half-aileron roll and start speed as above:

| Mega Stick | Yaw at 0.25 s, °/s | Peak sideslip, ° | Peak roll, °/s | Dutch roll damping | Spiral, s |
| --- | ---: | ---: | ---: | ---: | ---: |
| High wing | −12.0 → −3.3 | 17.9 → 14.8 | 141 → 142 | 0.213 → 0.202 | −31 → −83 |
| Low wing | −11.5 → −3.0 | 16.7 → 14.0 | 146 → 147 | 0.261 → 0.246 | −7.7 → −9.9 |
| Forward sweep | −12.3 → −3.3 | 15.6 → 13.2 | 149 → 150 | 0.272 → 0.258 | −6.6 → −8.2 |
| Aft sweep | −10.5 → −2.7 | 18.3 → 15.2 | 142 → 143 | 0.243 → 0.228 | −11 → −15 |
| Extended wing | −17.5 → −6.1 | 20.6 → 16.4 | 53 → 54 | 0.240 → 0.229 | −59 → −194 |
| Biplane | −19.7 → −9.6 | 20.0 → 16.8 | 131 → 133 | 0.214 → 0.207 | −310 → 134 |

The yaw of a steady roll is −0.055 on the high wing, against −0.101 before and −0.049 from the strips. All six end within 0.007 of the strips.

**The A-10 generator already calls the tool; its data is not regenerated**, because other work was open on that file. **The Heron copies the Mega Stick's table**, so its three files are also behind. A trial of the A-10 data gave a steady-roll yaw of −0.069 → −0.029 (strips −0.032), peak sideslip 2.8 → 1.9°, roll 70 → 72 °/s, Dutch roll damping 0.152 → 0.150 and spiral −49 → −88 s. The Heron was generated but not flown.

To finish them:

1. Run the [A-10 generator](../../../research/a10-thunderbolt/build_aircraft.py) and the [Heron generator](../../../research/heron-110/build_aircraft.py).
2. Renew the Workshop descriptors, cost hashes and fleet ledger.
3. Delete the A-10 row in [test_rate_regime_consistency.gd](../../../app/tests/test_rate_regime_consistency.gd). The test fails while it remains.
4. Compare the [laws](../../../research/fixed-wing-unification/fwu48/laws.gd), the roll entry and the [flight modes](../../../research/flight-dynamics/stik-lateral-directional/modes_fleet.gd) before and after. The last two do not cover the Heron.

## Still open

- **The strips undercharge uneven lift.** They take induced drag from the whole airplane's polar, not from each strip's own downwash. In stability axes the Mega Stick's aileron yaw is then 0.0018 instead of 0.0066, and `Cnp` is near −0.13 per unit of lift instead of −0.05. The two errors cancel in a steady roll. The repair, `cd = cd_profile + cl αi`, changes the law in GDScript and C++.
- **The strips overstate `Clr` on an untapered wing.** They give `CL/3` instead of `CL/4`: 0.145 against 0.104 on the Twin Porter.
- **The table is fixed at one lift coefficient.** Flying much slower or faster than the reference leaves an error in the yaw terms, as the F4U shows at 253 mph.
