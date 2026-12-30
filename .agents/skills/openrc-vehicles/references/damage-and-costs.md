# Damage and repair costs

Three layers, and none of them sets another's result:

1. **Physics** decides whether the flight ends.
2. **Breakup** decides what comes off the model.
3. **Costs** decide what the bill says.

Read the [dossier rules](../../../../docs/aircraft/damage-cost-dossiers.md) and [severity and breakup](../../../../docs/plans/crash-realism.md). Copy the Impulso XL or A-10 entries. Skip the long economics plan and the dated crash investigations unless you change the engine.

## Airplane

1. **Hull points** in the generator: both wingtips, both stabilizer tips, fin top, tail, belly, spinner. `crash_hull_ids` choose the part that is billed. `crash_hull_components` choose the part that breaks, from the closed list `HULL_COMPONENTS` in `app/physics/aircraft_data.gd`.
2. **Stowed wheels** are airframe: only the hull points decide a belly landing. `test_belly_landing` fails if a stowed tire hangs below them. Give that tire its own point, as on the A-10.
3. **Foam or belly landers** need `crash_tolerance`. Without it, a normal belly landing counts as a crash.
4. **Sections.** Tag every mesh and moving pivot in the GLB with `openrc_section`: `core`, `wing_left`, `wing_right`, `wing_center`, `horizontal_tail`, `vertical_tail`, `engine`, `propeller`, `gear` or `canopy`. Set `bindings.crash.provider` to `gltf_extras`.
5. **Parts list** in `research/crash-economics/aircraft-costing.json`. Every item of the mass inventory appears exactly once. Pin the hash of the aircraft file.
6. **Damage and prices** in `research/crash-economics/cost-profiles.json`: components, one zone for each hull point, wheel and propeller, labor minutes for every component, `construction_class` and `source_hashes` for the aircraft and its battery pack.
7. **Generate and check:**

   ```sh
   python3 research/crash-economics/build_catalog.py
   python3 research/crash-economics/build_runtime.py
   python3 research/crash-economics/build_catalog.py --check
   python3 research/crash-economics/build_runtime.py --check
   python3 research/crash-economics/audit_game_costs.py
   ```

   The audit lists services that cost more than a new part. It does not fail. Your vehicle should add none.
8. **Test:** `test_economy_catalog`, `test_cost_profiles`, `test_crash_cost_fleet`, `test_crash_cost_common_coverage`, `test_crash_sections`, `test_crash_locality`, `test_crash_masses`. Several hold a fleet count or list.
9. **Try four landings.** No fleet test does this yet.

   | Case | Expected |
   | --- | --- |
   | Normal landing | $0 |
   | Belly landing, gear up | Small bill, flight can continue |
   | One wingtip touches | That wing only |
   | Nose first | Large bill, flight ends |

   A belly lander's normal landing is on its belly, so that one must be about free.

**Any later change to the aircraft or pack file** makes these hashes stale. Repeat steps 5 to 7.

## Rules for zones and prices

- Bill the part a pilot would point at. The generator checks that a component exists. It cannot tell that a fin was charged to the fuselage.
- `service_minor` is never above the replacement price. Do not copy it from another airplane.
- Keep one component per side. A group of two that needs one replacement makes the total unknown.
- Electronics, battery and tanks have no zone on purpose.
- Prices are integer US cents, reviewed after 90 days. Mark each as exact, proxy or estimated, with link and date where there is an offer. Labor is $45/h plus 5 minutes, and the default bill excludes it.

| Zone | Free below | Replace at |
| --- | --- | --- |
| Hull depth | 3 mm | 25 mm, or a hit that ends the flight |
| Gear compression | 0.8 | 1.0 |
| Parts behind a propeller strike | 12 m/s and 6,000 rpm | 45 m/s or 20,000 rpm. Use 10,000 rpm for a large slow propeller |
| Engine or turbine | 1–6 m/s | 18–40 m/s |

These defaults do not scale with weight. Review them below 1 kg and above 10 kg.

## Other families

| Family | Handling damage | Breakup | Bill |
| --- | --- | --- | --- |
| Cars, tracks | `vehicle_damage.gd` cuts drive, and steering on tracks. Energies fit the MT8 | Dents only | None |
| Boats | `impact.gd`: hull, propeller and rudder | None | None. Percentages only |
| Quad | Rotor health scales thrust | Blades and chips | Small preview |
| Blimp, gliders | Contact ends the flight | Skin deforms, gliders break | Inspection note without a price |
| Helicopter | Contact ends the flight | Own wreck | Own card with a blade allowance |
| Heron | Contact ends the flight | None | None |

Quad, blimp, glider and helicopter bills pin the hash of the vehicle file in `app/data/economy/specialty-aircraft.json` or `xcell-research.json`. `flight_incident.gd` and `rotor_incident.gd` pin the hash of those two files. Renew the first, then the second. **If either is stale the bill disappears and the game says nothing.** Run `test_flight_incident` for the quad and blimp and `test_rotor_incident` for the helicopter. The gliders have no such test.

Whether cars, boats and floatplanes should have a repair cost is an open owner decision. Do not invent one inside another task.

## When you test

- Step the session, not only the simulation: `session._physics_process(session.sim.dt())`, then `session.sim.step()`. Otherwise crash checks do not run.
- Reports are off in scripted, capture and trace runs. "No report" proves nothing there.
- An airborne start keeps retractable gear stowed.
