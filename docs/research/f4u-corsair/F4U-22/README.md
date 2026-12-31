# F4U-22: roll and sideslip against full-size flight tests

2026-12-24. The Corsair rolled 25–39 % faster than the real F4U-4 at the same aileron angle and leaned too little in a sideslip. The aileron and gull-wing terms now include the extra downwash of an antisymmetric load, and the body terms follow the measured sideslips. Rolls now land within 9 % of flight without being fitted.

This compares an RC model's equations with the full-size airplane at the same lift coefficient. No pilot has reviewed the result, and no 1/4.5-scale flight data exist.

**Changed on 2026-12-30.** [FWU-48](../../fixed-wing-unification/FWU-48-wing-body-axes.md#warbirds-against-full-size-flight-tests) moved the wing's yaw terms to body axes and fitted the body `Cnβ` again (−0.0263). Rolls now land within 2 % at 145 and 197 mph and 11 % fast at 253 mph. The tables below show 2026-12-24.

## Sources

| Source | Used for |
| --- | --- |
| [NACA RM A7C05](https://ntrs.nasa.gov/citations/20050081862) (1947), flying qualities of an F4U-4 | Steady sideslips (fig. 22), rudder-fixed rolls (fig. 26), elevator angles (fig. 10), read from the page images |
| [NACA WR L-440](https://ntrs.nasa.gov/citations/19930093637) (1942), 1/2.75-scale F4U-1 in the 19-foot tunnel | Elevator power (fig. 31) |

The points, signs and reading accuracy are in [flight_data.json](../../../../research/f4u-corsair/F4U-22/flight_data.json). Both files are in the [source manifest](../../flight-dynamics/rc-aero-data-sources.json).

[fly_a7c05.gd](../../../../research/f4u-corsair/F4U-22/fly_a7c05.gd) repeats the flight tests with the aircraft file's own aerodynamic law. It uses the F4U-4's weight, altitude and speed, scaled so that lift coefficient, relative density and Froude number match. It has no propeller loads. The report does not give the CG of the lateral tests; 30 % MAC is assumed.

## Cause

Strip theory multiplies the wing's lift slope by the local incidence. That slope belongs to a symmetric load. When the two halves carry opposite incidence, the wing induces more downwash on itself and the rolling moment is smaller. [FWU-38](../../fixed-wing-unification/FWU-38-step1-f4u-turbo-lumber.md) had already corrected roll damping (factor 0.694) but not aileron power or the dihedral effect of the gull wing. With only the damping reduced, the airplane rolled too fast.

[antisymmetric_loading.py](../../../../research/aero/antisymmetric_loading.py) solves the same lattice for any incidence shape. On this wing it gives 0.677 for the ailerons and 0.661 for the gull dihedral. For a linear incidence it reproduces the FWU-38 factor to six decimals.

## Changes

| Quantity | Before | After | Basis |
| --- | --- | --- | --- |
| Aileron power Clδa, each | 0.0909 | 0.0615 | Lattice, not fitted |
| Wing-body dihedral effect Clβ | −0.102 | −0.062 | Lattice, not fitted |
| Body side force CYβ | −0.193 | −0.370 | Fitted to bank per sideslip, ±11° |
| Body yaw Cnβ | −0.0292 | −0.0225 | Fitted to rudder per sideslip, ±11° |

The two body terms were DATCOM estimates marked as uncalibrated. They include the real airplane's windmilling propeller, which the F4U file does not model as a side force.

## Against flight

| Test | Real F4U-4 | Before | After |
| --- | --- | --- | --- |
| Roll `pb/2V` per degree of total aileron, 145 mph | 0.00200 | 0.00266 | 0.00191 |
| 197 mph | 0.00213 | 0.00267 | 0.00194 |
| 253 mph | 0.00203 | 0.00281 | 0.00202 |
| `pb/2V` at 33.9° total aileron, 145 mph | 0.062 | 0.092 | 0.066 |
| Sideslip ±11°: bank, deg/deg (fitted) | 0.669 | 0.442 | 0.677 |
| Rudder, deg/deg (fitted) | −0.776 | −0.845 | −0.770 |
| Total aileron, deg/deg | 0.996 | 1.225 | 1.125 |
| Sideslip −16.4°: rudder / total aileron / bank, deg | 16.2 / −16.3 / −11.5 | 20.3 / −18.8 / −7.0 | 17.8 / −17.3 / −10.8 |
| Sideslip 15.9°: rudder / total aileron / bank, deg | −13.4 / 13.7 / 11.3 | −19.3 / 18.8 / 6.8 | −16.9 / 17.2 / 10.5 |

Only the rows marked "fitted" set a number. The rolls, the aileron angle and both 16° sideslips are independent.

**Elevator, no change.** Glide elevator angles suggested that the model's elevator was about 27 % weak. [elevator_l440.gd](../../../../research/f4u-corsair/F4U-22/elevator_l440.gd) checks it against the tunnel. At ±10° and ±20° the pitching moment agrees within 8 % at 0° and 4° angle of attack, and within 18 % at 8°. The model does not lose power beyond 20° as the tunnel model does, but its largest throw is 11.2°. The glide data therefore do not justify a stronger elevator.

Complete output: [results.txt](results.txt).

## In the simulator

The [flight-test card v5](../../../../research/flight-test/README.md) flew the old and new files with the same application on the reference backend. 36 of 40 tests are valid, against 35 before.

| Test | Before | After |
| --- | --- | --- |
| Full-aileron roll at start speed, left / right | 86 / 105 °/s | 57 / 80 °/s |
| At 0.8 of maximum speed, left / right | 177 / 169 °/s | 124 / 119 °/s |
| Dutch roll damping ratio at start speed | 0.15 | 0.21 |
| Spiral mode at start speed, time to half | 11 s | 127 s, nearly neutral |
| Same at 1.3 stall speed | halves in 28 s | doubles in 21 s |
| Spin entry | Right only; left is a spiral | Both sides |
| Spin recovery, left / right | 0.83 / 0.81 s | 0.72 / 0.68 s |
| Cross-controlled stall, height lost left / right | 35 / 45 m | 45 / 50 m |

The outside loop and the snap roll now complete. The half-throttle knife edge is no longer valid: it sinks at 0.57–0.65 m/s when the test ends, although it loses less height over 10 s. Landing, take-off and go-around stay valid. The stall turn, inverted hold at start speed and inverted turn failed before and still fail.

At low speed the pilot now has to level the wings, because the airplane slowly steepens a bank by itself. A pilot should judge the slower roll, which follows from the measured `pb/2V`.

## Checks

- 53 affected Godot suites pass, including the aircraft contract, golden flights, crash, Workshop, economy, and the three regime consistency tests with unchanged limits. The strip law rolls 5 % faster than the authored derivatives.
- The generator, economy, Workshop, schema ledger and lattice checks pass. [test_antisymmetric_loading.py](../../../../research/aero/test_antisymmetric_loading.py) checks the new factor against FWU-38 and lifting-line theory.
- The aircraft file changed, so its pins changed in the native macOS domain, the cost profiles, the Workshop descriptor and the economy catalog. The [native renewal](../../fixed-wing-unification/2026-12-24-native-renewal.md) covers the new file on Linux, where the full fleet campaign passed on 25 December. Windows and macOS are not renewed.
- The full application suite was not run.

## Still open

- **Sideslip beyond about 16°.** The real airplane needs more aileron up to 23–24° of sideslip (18–22°). The model needs almost none there, because its dihedral effect fades out between 15° and 25°. Moving that range to 24–34° for this aircraft fixed the steady sideslips, but full left rudder at 23 m/s then ended in a snap roll (−292 °/s against −56 °/s) and full-rudder knife edge no longer held. The same setting also chooses between the attached and the separated-flow law, so it was not adopted. The dihedral fade needs its own range in the shared law; [FWU-40](../../fixed-wing-unification/FWU-40-spanwise-drag.md) owns that area.
- Elevator travel per unit of lift coefficient is 1.7–2.8 times the real value in the glide. Elevator power is right, so the difference is in stability: the file's neutral point is 36.9 % MAC, and the glide data suggest 35.4–35.7 % with the propeller windmilling.
- Power-on sideslips (fig. 22(b)) are digitised but not compared, because the file has no propeller side force.
- **Other aircraft.** The P-51, Extra 300S, Extra 300 EP, Avanti, Twin Porter and Turbo Lumber generators also compute aileron power from strip theory without this factor. On a wing with 2:1 taper the factor is 0.62–0.73. Each needs its own before and after comparison.
