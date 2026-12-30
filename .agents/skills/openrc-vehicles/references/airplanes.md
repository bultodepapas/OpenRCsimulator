# Airplanes and gliders

An airplane that uses laws the simulator already has is data, a model and registration. The [aircraft contract](../../../../docs/AIRCRAFT_CONTRACT.md) owns units, signs and fields. Read its sections "Add an aircraft using supported laws", "Fixed-wing fleet baseline" and "Coordinates, signs and units" before you write numbers. Floatplanes start here too, then continue in [boats and floatplanes](boats-and-floatplanes.md#floatplane).

## Copy the nearest generator

Aircraft JSON is generated. Pick the closest case, copy its generator and replace the inputs.

| Case | Generator to copy | Watch for |
| --- | --- | --- |
| Electric tractor, sport or 3D | `assets/aircraft/impulso-xl/physics/build_aircraft.py` | Best current example. Writes the base file and the finite-battery file |
| Turbine, flaps, retracts | `research/a10-thunderbolt/build_aircraft.py` | Dihedral only outboard of a flat center section, and stowed tires that take a belly landing |
| Gasoline with shaft and fuel use | `research/big-gasser/build_aircraft.py` | Also the fullest hover and post-stall set |
| Glow | `research/glow-engines/build_installations.py` | Stik family only. For another airframe take formulas from `research/extra-300/ex05/derive_physics.py` |
| Tailless pusher, elevons, hand launch | `research/skywalker-x8/X8-06/derive_physics.py` | The only tailless example |
| Twin propeller | `research/guaro3d-twin-porter/build_aircraft.py` | Both drives act as one on the centerline |
| Shape variants of one airframe | `research/mega-stick/build_aircraft.py` | The Heron reads its drag and stall values, so regenerate the Heron after it |
| Glider | `research/glider-soaring/build_minuet.py` | Its roll terms (`Clp`, `Clda`) are typed by hand. Derive yours |

Older generators (`ex05`, `p51-05`, `av06`, `F4U-07`) are good sources of formulas and poor models of structure.

## Two aerodynamic laws, one airplane

Attached flight uses the coefficient table (`Cma`, `Clda`…). Past about 5–8° of local angle, in sideslip and at high rates, six wing strips and the tail surfaces take over. **Most data errors are disagreements between the two**: the airplane feels right in cruise and changes character in the flare. Derive both from the same geometry.

## Steps

1. **Geometry.** Measure span, planform, tail areas, hinge lines, wheels and propeller from the visual master, in metres from the wing leading edge (`x` aft, `y` right, `z` up). Integrate the planform. Measure hinge chords perpendicular to the real hinge line.
2. **Mass inventory.** One item per part with mass, position and size. Total mass, CG and inertia come from it. Count the battery or fuel once. Label balancing mass as virtual.
3. **Stable IDs.** Set `physical_identity_version: 1` and give every item, gear contact, hull point and control surface a lower-case ID. Name a hull point on each extremity: wingtips, stabilizer tips, fin top, tail, belly, spinner. Damage and costs use these names.
4. **Aerodynamics.** Use the shared functions in `research/aero/`. Never type a number they can derive:
   - `derive_effectiveness` for `wing_aileron_effectiveness`
   - `antisymmetric_factor` on aileron power **and** on the dihedral part of `wing_body_cl_beta`, with taper and any flat center section ([rule](../../../../docs/research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md))
   - `surface_roll_damping` with `refer_to_wing` for `Clp`, `rate_moments_at_arp` for `Cmq` and `Cnr`
   - `induced_yaw`, `wing_rates` and `aileron_moments` from `wing_axes.py` for `Clr`, `Cnp`, `Cnda` and the wing's part of `Clp` and `Cnr`
   - a ground-effect fit for this planform, and downwash from this tail
5. **Propulsion.** Thrust and power tables for the exact propeller, then thrust angles, normal force, P-factor, slipstream and rotating inertia. Electric adds `stopped_drag` and a finite pack. Combustion adds a tank and fuel flow. A twin jet or twin propeller is one combined installation today, so single-engine failure is not available.
6. **Gear.** Contacts in the aircraft file. Wheel properties in `app/data/ground/<stem>/wheel_profiles.json`, registered in `app/physics/wheel_profiles.gd`. An unregistered airplane silently gets non-rotating wheels. A fully stowed wheel is airframe and carries nothing. If a tire stays below the skin, add a hull point at its stowed bottom and bill it to the leg.
7. **Controls.** Full throws in degrees from the true hinge chord, `rates.normal` for a first flight, servo time from the servo's data sheet at the installed voltage. Add `rates.sport.aileron_expo` only when full travel is far above Normal, and compute it for this airplane's own Normal rate.
8. **Generate and check.** Run the generator, then the same command with `--check`. Add that `--check` to `tools/ci/check-sources.sh`. Then renew the ledger:

   ```sh
   python3 research/fixed-wing-unification/fleet_ledger.py --write-profile research/fixed-wing-unification/fleet_profile.json
   python3 research/fixed-wing-unification/fleet_ledger.py --check    # 0 open gaps
   ```
9. **Prove the two laws agree.** Run these with the [checked runner](../../../../docs/tools/shared.md#one-godot-script), after the catalog entry exists: `test_aileron_regimes`, `test_regime_consistency`, `test_lateral_regime_consistency`, `test_rate_regime_consistency`, `test_tail_rate_moments`, `test_wing_body_roll`, `test_gear_reserve_energy`. They read the airplane catalog, so **gliders and floatplanes are not covered**. Compare those by hand.
10. **Fly the card** on a [suitable host](../../../../docs/tools/test-hosts.md): `trim_sweep,stall_power_off,vmax,roll_rate`, then `takeoff,landing`, and `hover,harrier,inverted` for 3D ([commands](../../../../docs/tools/physics.md#flight-test-battery)). Explain every number outside the bands below.
11. **Tests.** Copy the Impulso XL set: `test_<stem>_physics`, `_visual`, `_crash`. Gas: `test_big_gasser`. Turbine or retracts: `test_a10_flight`. Tailless: `test_moonrunner_x99`. Glider: `test_glider_aircraft_data`, `_flight`, `_home`, `_crash`.

Continue with [looks and sound](looks-and-sound.md), [damage and costs](damage-and-costs.md) and [registration](registration.md).

## Mechanisms to include

| Installation | Include |
| --- | --- |
| Every airplane | Induced flow, stall, fin, ground effect, body side force, crossflow, wing-body roll, Normal rates. The ledger enforces these |
| Conventional tail | Downwash with lag, `elevator_camber_fraction` |
| Propeller | Thrust angles, normal force, P-factor, slipstream, shaft speed that responds to load |
| Electric | `stopped_drag`, finite pack through `battery_data` |
| Combustion | Fuel use that moves mass, CG and inertia |
| 3D tractor | `hover_h_force`, `slipstream.wing_stations`, separated-force offset |
| Working flaps | The `flaps` block. Otherwise declare `not_simulated` and keep the meshes neutral |

Do not adopt laws the [unification plan](../../../../docs/plans/fixed-wing-physics-unification.md#phase-e--canonical-laws-when-an-adopter-needs-them) still holds in Phase E: strip drag loads, one wake per disc, windmilling inflow, moving gear mass, slats. A biplane flies as one equivalent wing.

Two gear styles exist. Say which one you chose. Soft: about 21 mm sag, 100–120 mm travel, damping ratio 0.30 (warbirds, jets, bush planes). Stiff: 1–3 mm sag, 20–45 mm travel (aerobats on carbon or aluminum legs).

## Numbers that should make you stop

These bands come from the fleet as of [30 December 2026](../../../../docs/research/vehicle-fleet-2026-12-30/fleet-tables.md#airplanes). Outside them, find the cause before you fly.

| Quantity | Usual | Look twice |
| --- | --- | --- |
| Start speed ÷ stall speed | 1.4–2.2 | below 1.4 |
| Static margin, % MAC | 3–20, gliders 31–36 | below 3 or above 25 |
| CG, % MAC | 21–40 | outside |
| Horizontal / vertical tail volume | 0.34–0.67 / 0.030–0.084 | below 0.30 / 0.03 |
| Radii of gyration 2k/b, 2k/L, yaw | 0.23–0.31, 0.36–0.60, 0.46–0.62 | outside: a mass is in the wrong place |
| `CLa`, `Clp` per rad | 3.6–5.5, −0.32 to −0.64 | outside |
| `CD0`, best L/D | 0.021–0.050, 7–11, gliders 16–21 | outside |
| `CL_max` without flaps | 0.85–1.24 | above 1.3 needs a measurement |
| Roll at Normal rate | 80–220°/s | below 60, except gliders and warbirds |
| Propeller tip Mach | 0.30–0.73 | above 0.75 |
| Propeller clearance, level | above 57 mm | below 20 mm |

## Traps

- **Borrowed coefficients carry the donor's geometry.** Changing the tail and keeping `Cma` splits the two laws. Pitch stiffness then doubles in the flare.
- **Changing a shared blade, pack or donor file** makes every generator that reads it stale. Run all their `--check` commands.
- **`research/glow-engines/stik_witness.py` without `--check` rewrites the reference Ugly Stik** and moves its golden flights. That is an owner decision.
- **Textbook `Cnp`, `Clr` and `Cnda` use stability axes.** The coefficient table applies them in body axes. Let `wing_rates` and `aileron_moments` convert the wing's share and add the fin afterwards ([rule](../../../../docs/research/fixed-wing-unification/FWU-48-wing-body-axes.md)). Do not type `CL/8` or a factor of 0.30.
- **Line endings are part of the hash.** Let the generator write, and list its outputs in `.gitattributes`.
- **A tuning change needs the same test list before and after.** The order of tests changes the trim used later.
- Extra gliders are not a data drop-in: the roster, Home and the scene accept one glider ID.
