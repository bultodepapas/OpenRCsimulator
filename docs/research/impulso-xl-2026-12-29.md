# Impulso XL flight and impact checks

Godot 4.8 beta 2 on Linux, 2026-12-29. The [airframe and build guide](../../assets/aircraft/impulso-xl/README.md) identifies sources, geometry, data and controls. The installed aircraft is experimental. All flight results below describe a simulated pilot in calm air. The original Impulso XL has no measured flight traces.

## Selection and physical installation

The Home test selected Impulso XL from the Extra 300 EP with the next-aircraft control, checked the saved choice and started the matching airframe with the finite pack through Fly. The headless test enabled the interactive showcase using the same hook as [test_home_showcase.gd](../../app/tests/test_home_showcase.gd). The [visual test](../../app/tests/test_impulso_xl_visual.gd) checked three contacts on the table, installed scale, propeller clearance, the control linkage sweep and Workshop paint targets. A separate 1920×1080 software OpenGL image used the Home model and table under studio lights. These checks do not measure graphics performance.

The [generator](../../assets/aircraft/impulso-xl/physics/build_aircraft.py) estimates the inertia tensor from the installed equipment and distributed structure, including the battery once. Both energy modes share the same 2.08 kg mass and CG. The taildragger has a 436 mm track, 70 mm main tires and a 30 mm tailwheel. Static leg compression is about 3 mm. The average squared radius of the modeled wood blades and hub was about 0.00786 m², obtained from signed tetrahedra of the two blades and central boss. Rounding to 0.008 m² for 35 g of wood and adding the estimated motor bell and spinner gives 0.00032 kg·m². A uniform bar had overestimated shaft inertia.

The [static motor table](https://precisionaerobatics.com/thrustwp/product/thrust-60-revo-24-poles-motor-with-rotorkool-technology/) reports 5,443 g of thrust at 23.16 V, 45 A and 8,055 rpm for the VOX 16×7. The [physics test](../../app/tests/test_impulso_xl_physics.gd) reproduces this calibration at a fixed bus voltage and 1.225 kg/m³. The separate rested [6S pack](https://www.precisionaerobatics.com/product/pa-v4-lipo-2600mah-6s-22-2v-25-50c/) predicts a static thrust-to-weight ratio of 2.55. The propeller's forward-speed curves, motor equivalent resistance, no-load loss, battery impedance, airflow and cutoff program are estimates. No full-discharge endurance measurement was made.

## Handling and tuning

The initial 45° harrier attempt saturated the elevator near 33°. Estimating elevator effectiveness from the aft chord and effective span slightly reduced stick demand at 30°. The [Big Gasser comparison](big-gasser/2026-12-16-3d-audit.md) motivated testing the intermediate 0.125 local-chord shift of the separated wing force. At otherwise matched settings that change allowed the pilot to hold both target attitudes. The retained swirl estimate was reduced from 0.60 to 0.50 to account for wake interaction with the broad inner wing. The released roll rate changed from near zero to a left torque roll. Neither wake strength nor the separated pitching moment has been measured on this aircraft.

The [standard card](../../research/flight-test/README.md) ran 11 tests in three calls with the stock pack, the reference backend and 42,035 accepted ticks at 240 Hz. All three profiles recorded the same input file SHA-256, `efb1c22057330d46a4ff783290f91ed66e3373c466979868d24b4ffb8722bf52`, and zero step faults. The landing and aerobatic calls used the card's fallback reference speeds. Reproduce the grouping with `--aircraft impulso-xl --battery pack --physics-backend gdscript_reference` and separate empty output directories.

| Tests selected with `--only` | Result |
| --- | --- |
| `trim_sweep,stall_power_off,vmax,roll_rate,aero_sweep,takeoff` | Trim at 14 m/s required 46.8% throttle. The unpowered break came at 6.71 m/s and recovery cost 18.5 m. Maximum level speed reached 27.44 m/s. A full roll at 14 m/s took 0.62 s left and 0.63 s right. The production wing used local flow fully at 20° angle of attack. Takeoff took 5.0 m and 1.87 s. |
| `hover,harrier,vertical_climb,inverted` | Hover held at about 55% throttle with 0.2 m maximum height error. Releasing roll control produced −24°/s. The pilot held 30° and 45° harriers, the latter at 6.16 m/s. The aircraft was still climbing at 16.88 m/s after 25 s vertical. Inverted flight held 16.81 m/s with 0.04 m/s vertical speed. |
| `landing` | The 8.67 m/s approach ended in a 7.88 m/s touchdown at 0.5 m/s sink, 10.8 m past threshold. No bounce occurred. Rollout covered 22 m. |

## Impacts and limits

The [crash checks](../../app/tests/test_impulso_xl_crash.gd) cover normal touchdowns, a banked landing, gear collapse, independent wingtip and spinner strikes, reset, posed breakup and release of individual parts. Repair costs are game estimates. The low-speed tire response initially generated excessive lateral force in a level drop. Compliant tires, adjusted leg travel and the revised inertia removed that failure in the level drop tests.

An additional banked sweep started 38 mm above level wheel contact at 10 m/s forward speed. With a spinning propeller and 10% throttle, both signs of 1° and 5° bank survived 0.8 and 2 m/s sink, and 6 m/s sink registered gear failure. With the shaft already stationary, the two left-wheel-first 6 m/s cases reached the shared electric reverse-breakaway refusal before a crash could be recorded. The solver cannot integrate reverse shaft speed. Similar stopped-shaft refusals occurred in probes of the Extra 300 EP and Turbo Lumber. Raising no-load loss merely to suppress the refusal would distort the motor power balance. The shared safety check remains in force.

## Backend evidence

The [focused C++ comparison](../../assets/aircraft/impulso-xl/physics/check_native.gd) used the ABI 2 research interface with 256 states per supply and weather combination, two 96-tick gust trajectories and four seeded event cases. Calm, gusty and hot/high samples included admitted and refused states. All 8,135 comparisons matched the reference, including rotor stop and restart, battery exhaustion and soft cutoff. The installed editor kernel rejected the changed catalog under its source receipt. Ordinary flight used GDScript. This comparison does not qualify or install a new native package.
