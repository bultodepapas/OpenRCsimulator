# P51-27: roll rate against XP-51 and P-51H flight tests

2026-12-25. The P-51D rolled about 30 % faster than the real airplanes at the same aileron angle. Its aileron and dihedral terms now include the extra downwash of an antisymmetric load, as [F4U-22](../../f4u-corsair/F4U-22/README.md) did for the Corsair. Rolls now agree with flight without being fitted.

This compares an RC model's equations with full-size airplanes, without units and at similar lift coefficients. No pilot has reviewed the result, and no quarter-scale flight data exist.

**Changed on 2026-12-30.** [FWU-48](../../fixed-wing-unification/FWU-48-wing-body-axes.md#warbirds-against-full-size-flight-tests) moved the wing's yaw terms to body axes and solved `Cnβ` again for the same rudder. Rolls are about 5 % faster. The tables below show 2026-12-25.

## Sources

| Source | Used for |
| --- | --- |
| [NACA WR L-636](https://ntrs.nasa.gov/citations/19930092942) (June 1942), XP-51 | Rudder-fixed rolls with the original and with bevelled ailerons (figs. 3 and 4) |
| [NACA WR L-597](https://ntrs.nasa.gov/citations/19930092573) (November 1942), XP-51 | The same bevelled ailerons up to 492 mph: one slope at every speed |
| [NACA RM SL7L11](https://ntrs.nasa.gov/citations/20050028482) (1947), P-51H | Rudder-fixed rolls (fig. 28) and power-off steady sideslips (fig. 17) |
| [NACA RM L6J25](https://ntrs.nasa.gov/citations/20050019329), P-51D | Rudder per sideslip, already used by [P51-25](../P51-25/README.md) |

Values were read by eye from the page images, to about ±5 %. The files are in the [source manifest](../../flight-dynamics/rc-aero-data-sources.json).

## Cause

[P51-25](../P51-25/README.md) found the roll rate correct. [FWU-38](../../fixed-wing-unification/FWU-38-step1-extra-p51-jet.md) then lowered roll damping, because strip theory ignores the downwash that opposite loads on the two halves induce. The same strip theory still set aileron power and the dihedral effect, so the airplane rolled too fast.

[antisymmetric_loading.py](../../../../research/aero/antisymmetric_loading.py) gives the missing factor from the lattice that already sets the damping: 0.734 for the ailerons and 0.749 for the dihedral.

## Against flight

| Quantity | Real | Before | After |
| --- | --- | --- | --- |
| Roll `pb/2V` per degree of total aileron | XP-51 original 0.0022–0.0033, bevelled 0.0025–0.0027; P-51H 0.0023–0.0026 | 0.0034–0.0038 | 0.0026–0.0027 |
| Aileron per degree of sideslip, one side, power off | P-51H 0.37–0.40; XP-51 0.20–0.24 with power | 0.33 | 0.32 |
| Rudder per degree of sideslip, power off (fitted) | P-51D 0.55 | 0.55 | 0.55 |

The two corrections belong together. With the aileron alone, the airplane would need 0.46° of aileron per degree of sideslip in a glide, more than any of the real ones.

The body yaw term is solved again for the same 0.55° of rudder, so it moves from −0.0829 to −0.0852. Side force is unchanged.

Complete output: [results.txt](results.txt). The probes are in [p51-25](../../../../research/p51/p51-25/README.md) and [p51-24](../../../../research/p51/p51-24/README.md).

## In the simulator

The [flight-test card v5](../../../../research/flight-test/README.md) flew the old and new files with the same application on the reference backend.

| Test | Before | After |
| --- | --- | --- |
| Full-aileron roll at start speed, left / right | 159 / 165 °/s | 129 / 134 °/s |
| Full-aileron roll at 0.8 Vmax, left / right | 246 / 241 °/s | 183 / 179 °/s |
| Time for 360° at 0.8 Vmax, left | 1.68 s | 2.26 s |
| Bank 2.75 s after a rudder step, left / right | −92° / 71° | −66° / 48° |
| Spiral at start speed, time to half | 20 s | 227 s, almost neutral |
| Spiral at 1.3 Vs | halves in 50 s | doubles in 30 s |
| Dutch roll damping ratio at start speed | 0.266 | 0.283 |
| Power-off stall, bank in the first second / height lost | 78° / 47 m | 95° / 55 m |
| Stall held with neutral controls | Wing drop | Spin entry; recovers in 3.1 s |
| Left snap roll, peak roll rate / stop error | 298 °/s / −89° | 111 °/s / +54° |

Loop, knife edge, turns, takeoff, landing and go-around change little. Two results need care:

- **Stalls are less forgiving.** There is less dihedral effect to stop a wing drop, and less aileron to pick it up. The spin still recovers.
- **One stall case is no longer comparable.** In the 45° right turn the scripted pilot now overbanks by 14° on entry, pulls to hold height and stalls early at 1.65 Vs. This comes from its fixed gains, not from the airplane's law.

## Limits

- The airplanes compared are an XP-51 and a P-51H. No roll measurement of a P-51D was found.
- The wing section slope is the model's own low-Reynolds value (0.86 of 2π). It almost cancels in `pb/2V`.
- The Linux native library was [rebuilt for this data](../../fixed-wing-unification/2026-12-24-native-renewal.md) and passed the full fleet campaign. The Windows and macOS libraries still need it.
- Bank per degree of sideslip in the two reports disagrees by about half, so it was not used to change side force.
