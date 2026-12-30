# A-10 Thunderbolt II

Select **A-10 Thunderbolt II** in Home, after the Vantage Jet. Choose a runway start for the full sequence or an airborne start to try the handling. This experimental aircraft models a large turbine-powered RC replica. All speeds and distances below describe the simulator.

## Flying the model

- Start with **F** once for 20° of flap. Let the engines spool up and apply back pressure progressively. At full fuel the installed static thrust is about 67% of the weight. Expect to build speed on the ground.
- Retract the wheels with **G** after lift-off and use **Shift+F** to take the flaps up. Leave time for the actuators. The gear takes 2.5 s and full flap travel takes 1.8 s.
- On approach, get below the flap advisory speed of 40.2 m/s. Lower the gear and select 20° and then 40° of flap. Establish power before the flare. The full-flap test pilot approached at about 21.5 m/s in still air. Hold **B** for the main-wheel brakes on rollout.
- A long power-off deceleration with flaps up can produce a sharp wing drop. Practice with altitude to spare. In the game the same maneuver lost much less height with flaps down.

## Basis of the installation

The [Skymaster A-10 manual](https://www.skymasterjets.net/A10.pdf#page=1) and [manufacturer's listing](https://www.skymasterjets.net/a10.htm) bound size, dry weight and thrust. The model uses the manual's metric dimensions at 1∶6.25 and the upper end of its dry mass range. The [setup page](https://www.skymasterjets.net/A10.pdf#page=25) specifies an empty-main-tank balance point 150–155 mm behind the root leading edge. The [flight notes](https://www.skymasterjets.net/A10.pdf#page=26) call for half flap at takeoff and power to control the descent. The suggested onset of back pressure at 25 m is separate from the ground roll. The manual's 80–90 mph figure concerns a powered circuit.

| Quantity | Installed value | Basis |
| --- | --- | --- |
| Span, overall length | 2.784 m, 2.552 m | R3 exterior scaled to the kit |
| Wing area, including center section | 1.1713 m² | Integration of the R3 planform |
| Empty mains, half and full | 21.500, 24.741 and 27.981 kg | Component inventory and fuel registry |
| CG aft of wing root leading edge | 152.50, 150.86 and 149.60 mm | Same three loads, with estimated tank locations |
| Fuel | 2 × 4 L with 40 mL combined unusable | [Builder report](https://www.rcuniverse.com/forum/rc-jets-120/10316140-skymaster-1-6-a10-build-33.html), estimated residue |
| Turbines | 2 × 100 N nominal, 184 N installed at rest | [JetCat catalogue](https://www.jetcat.de/jetcat/Kataloge/170601%20JetCat%20ENGINES%202017.pdf#page=4), 0.92 installation factor borrowed from the Vantage |
| Idle, rated speed per shaft | 44,000 and 154,000 rpm | P100-RX map, also consistent with [JetCat's BL variant](https://www.jetcat.de/en/productdetails/produkte/jetcat/produkte/RC%20ENGINES/Engines/p100_rx-bl) |
| Rated fuel flow | 0.0104 kg/s combined | Two 0.312 kg/min maps |

The [generator](build_aircraft.py) uses the [fleet contract](../../docs/AIRCRAFT_CONTRACT.md). It derives a separate mass distribution, inertia tensor, wing and control derivatives, twin-fin resultant, tail arms, hull probes and gear installation. Wing loading is about 239 g/dm² at full fuel. The component allocation, virtual nose ballast, inertias, aerodynamic coefficients, stall behavior, tire forces and brake torques remain estimates. The [exterior and rig](../../assets/aircraft/a10-thunderbolt/README.md) share their wheel paths and outlet centers with the physical data.

The drawn wing is flat to 0.44 m from the center, then rises 5.66° per side. Its dihedral effect counts only the outer panels, with the fleet's antisymmetric factor, the low-wing body interference and the lift term: `wing_body_cl_beta` is −0.058 per radian.

**Gear-up landing.** The stowed main tires stay half exposed, 30 mm below the sponsons. Each has a hull point that is billed to its leg, so the airplane lands on them. They slide with the airframe's friction. The real wheels can roll, which the model leaves out, so its slide is shorter than a rolling one. The [belly landing test](../../app/tests/test_belly_landing.gd) flies this airplane and the other three with retracts.

The [shared turbine law](../../app/physics/turbine.gd) uses the Vantage Jet's P100-RX governor and flow curves. Two engine masses sit in separate pods. Equal commands, inflow, shaft speeds and fuel delivery allow one centerline resultant with summed thrust, fuel flow, intake mass flow and rotor inertia. The inlet and exit retain their different arms relative to the CG. The source, sound and fuel reserve are common. Individual throttle channels, asymmetric flameout, separate fuel starvation, split speed brakes and the increase in area of a sliding Fowler flap are outside this installation.

[Builders describe angled pipes](https://www.rcuniverse.com/forum/rc-jets-120/10316140-skymaster-1-6-a10-build-3.html) and [raising the exit to reduce nose-down pitch under power](https://www.rcuniverse.com/forum/rc-jets-120/10316140-skymaster-1-6-a10-build-25.html). A [separate pilot](https://www.rcuniverse.com/forum/rc-jets-120/10316140-skymaster-1-6-a10-build-23.html) reported little trim change. The 5° upward jet discharge is an installation estimate. It leaves a small nose-down moment at full power, about 6.1 N·m at the reference CG. The external TF34 fairings retain their original slope.

## Simulator observations on 2026-12-29

Godot 4.8 beta 2, reference physics, 240 Hz, default field, calm air. Standalone takeoff trials used the same automatic pilot and full tanks. The control case changed only the thrust angle to follow the decorative nacelles. The pilot seeks an 8° rotation attitude within 1.5 s, allowing a 1° shortfall.

| Discharge and flaps | Ground roll | Lift-off speed | Rotation window |
| --- | ---: | ---: | --- |
| 2.75° down, flaps up | 84.9 m | 28.30 m/s | Missed, 3.1° |
| 5° up, flaps up | 73.4 m | 26.64 m/s | Missed, 6.7° |
| 5° up, 20° takeoff flap | 53.2 m | 23.09 m/s | Passed |

All three runs became airborne. The no-flap pilot missed the timing criterion. The [flight card](../flight-test/README.md) starts with a reference stall speed, then uses the measured value for later tests when a stall test runs first. That ordering also affects the trim carried into a runway run. With a preceding power-off stall the 20° run lifted off in 51.0 m. Compare like-for-like test lists.

- Power-off stall breaks occurred at 17.95, 16.92 and 16.52 m/s for 0°, 20° and 40° respectively. Clean recovery lost 55.6 m with a pronounced wing drop. Full flap recovery lost 13.6 m.
- With 40° and gear down the landing test recorded 19.96 m/s at contact, a 0.52 m/s sink rate and no bounce. The unbraked rollout of 121.5 m shows why the wheel brakes matter.
- From the 33 m/s trim, 10–90% of the commanded rise in shaft speed took 1.15 s. The measured 90–10% decay took 1.60 s. A separate full-throttle step from runway idle gave 65,640 rpm at one second.

These are simulated responses. Neither pilot acceptance nor flight measurements from an instrumented model are available.

## Reproduce

Run from the repository root after [importing the project](../../AGENTS.md). For the visual build follow the [R3 runtime instructions](../../assets/aircraft/a10-thunderbolt/README.md#build-the-flight-asset). Changes to the aircraft file also require the inventory, economy, Workshop and fleet identities to be checked.

```sh
python3 research/a10-thunderbolt/build_aircraft.py --check
python3 research/a10-thunderbolt/test_aircraft.py
python3 research/aircraft-standardization/build_models.py --check
python3 research/aircraft-standardization/build_customization.py --check
python3 research/aircraft-editor/build_descriptors.py --check
python3 research/fixed-wing-unification/fleet_ledger.py --check
python3 research/flight-test/run.py --aircraft a10-thunderbolt --physics-backend gdscript_reference --only takeoff --flaps 0.5 --out tmp/a10-departure
python3 research/flight-test/run.py --aircraft a10-thunderbolt --physics-backend gdscript_reference --only stall_power_off,landing --flaps 1 --out tmp/a10-arrival
```

Use the [checked runner](../../docs/tools/shared.md#one-godot-script) for [the installed session](../../app/tests/test_a10_flight.gd) and [the visual checks](../../app/tests/test_a10_visual.gd). The latter checks three material tiers, moving controls, wheel paths, lights, engine displays and wreck sections.
