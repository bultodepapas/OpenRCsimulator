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

   The generator refuses a service that costs more than the new part.
8. **Test:** `test_economy_catalog`, `test_cost_profiles`, `test_crash_cost_fleet`, `test_crash_cost_common_coverage`, `test_landing_costs`, `test_crash_sections`, `test_crash_locality`, `test_crash_masses`. Several hold a fleet count or list.
9. **Try four landings.** `test_landing_costs` flies them for the MoonRunner only. Add your belly lander there.

   | Case | Expected |
   | --- | --- |
   | Normal landing | $0 |
   | Belly landing, gear up | Small bill, flight can continue |
   | One wingtip touches | That wing only |
   | Nose first | Large bill, flight ends |

   A belly lander's normal landing is on its belly, so that one must be about free.

**Any later change to the aircraft or pack file** makes these hashes stale. Repeat steps 5 to 7.

## Rules for zones and prices

- Bill the part a pilot would point at. The generator checks that a component exists. `test_landing_costs` checks that wingtip and tail points bill the wing and the tail.
- `service_minor` is never above the replacement price. Do not copy it from another airplane.
- Keep one component per side. A group of two that needs one replacement makes the total unknown.
- Electronics, battery and tanks have no zone on purpose.
- Prices are integer US cents, reviewed after 90 days. Mark each as exact, proxy or estimated, with link and date where there is an offer. Labor is $45/h plus 5 minutes, and the default bill excludes it.

| Zone | Free below | Replace at |
| --- | --- | --- |
| Hull depth | 3 mm | 25 mm, or a hit that ends the flight |
| Belly of a belly lander | 8 mm | 25 mm |
| Gear compression | 0.8 | 1.0 |
| Parts behind a propeller strike | 12 m/s and 6,000 rpm | 45 m/s or 20,000 rpm. Use 10,000 rpm for a large slow propeller |
| Engine or turbine | 1–6 m/s | 18–40 m/s |

Use the same depth limits for every size of airplane. The hull spring is normalized by mass, so depth measures vertical speed: about 7.6 mm for each m/s at any weight. The speed that breaks similar structures of one material does not grow with size either. The free depth stays at 3 mm or more, because a resting airplane sinks 2.7 mm.

Only an airplane with its own `crash_depth` gets other limits: `build_profiles.py` multiplies them by that depth over the shared 0.08 m. For the MoonRunner (0.12 m) the belly is free to 12 mm and is replaced at 37.5 mm.

A folding propeller may add a follow-up row for itself. Below its two free limits a strike costs nothing; above them the propeller is replaced.

## Other families

| Family | Handling damage | Breakup | Bill |
| --- | --- | --- | --- |
| Cars, tracks | `vehicle_damage.gd` cuts drive, and steering on tracks. Energies fit the MT8 | Dents only | From the damage values, [below](#cars-tracks-and-boats) |
| Boats | `impact.gd`: hull, propeller and rudder | None | From the damage values, [below](#cars-tracks-and-boats) |
| Quad | Rotor health scales thrust | Blades and chips | Small preview |
| Blimp, gliders | Contact ends the flight | Skin deforms, gliders break | Inspection note without a price |
| Helicopter | Contact ends the flight | Own wreck | Own card with a blade allowance |
| Heron | Contact ends the flight | None | Same report as the airplanes, [below](#floatplanes) |

Quad, blimp, glider and helicopter bills pin the hash of the vehicle file in `app/data/economy/specialty-aircraft.json` or `xcell-research.json`. `flight_incident.gd` and `rotor_incident.gd` pin the hash of those two files. Renew the first, then the second. **If either is stale the bill disappears and the game says nothing.** Run `test_flight_incident` for the quad and blimp and `test_rotor_incident` for the helicopter. The gliders have no such test.

### Cars, tracks and boats

These keep a damage value from 0 to 1 for each area. Their bill is a function of those values and nothing else, so it cannot charge twice and needs no file hash.

- **Prices and limits:** `app/data/economy/vehicle-costs.json`, edited by hand. Every part lists the damage areas that belong to it, the damage at which it is serviced and at which it is replaced, and both prices. Every area needs at least one part.
- **Bill:** `app/economy/health_incident.gd` makes the same report an airplane gets. `app/ui/vehicle_bill.gd` shows it on the same card: a notice while moving, the full card after two seconds at rest or when a boat run ends, and the previous bill behind a button after a repair. It ignores replays and scripted runs, and `--accident-report=off` removes it.
- **New part name:** add it to `COMPONENT_LABELS` in `app/ui/accident_report.gd` and to all eight `.po` files.
- **Check:** `python3 research/crash-economics/test_vehicle_costs.py`, `test_vehicle_bill`, `test_ui_language`. A new vehicle without prices fails the first.

### Floatplanes

A floatplane uses the airplane dossier, profile and report. Follow [the airplane steps](#repair-costs-for-an-airplane) with these differences:

- `build_runtime.py` finds every file in `app/data/floatplanes/`. Add the same id and path to `FLOATPLANES` in `app/economy/routes.gd`, because these airplanes are outside the aircraft catalog.
- The profile needs `float_left`, `float_right` and a zone for `probe_belly`. The float keel points exist only in the running session, so `routes.gd` makes their zones: each bills the float on its side, with the belly limits.
- A landing that is too hard for the floats is a structural hit and bills one float. Any other part in the water asks for an inspection and shows no price for it.
- `heron_bill.gd` connects the report to the activity. It has no Pause menu, so "More options" becomes "Return to Home".
- **Check:** `test_heron_bill`.

## When you test

- Step the session, not only the simulation: `session._physics_process(session.sim.dt())`, then `session.sim.step()`. Otherwise crash checks do not run.
- Reports are off in scripted, capture and trace runs. "No report" proves nothing there.
- An airborne start keeps retractable gear stowed.
