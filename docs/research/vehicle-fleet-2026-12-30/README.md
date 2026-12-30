# Vehicle fleet audit, 30 December 2026

A review of every vehicle in the game: 22 airplanes, three of them hidden, a glider, a floatplane in three versions, a helicopter, a quad, a blimp, four ground vehicles and three boats. It covered physics, looks, damage, costs, registration and documentation. Its purpose was to write the [openrc-vehicles skill](../../../.agents/skills/openrc-vehicles/SKILL.md). [Fleet tables](fleet-tables.md) hold the measured numbers.

**Nothing in the code or data was changed.** The defects below are reports for their owners. Documentation errors were corrected in place.

The review started at commit `d989a2a1d`. The gate results were repeated at `59505e3ef`. Another session was editing the Impulso XL, so its unfinished files were not judged.

How to read the evidence column:

- **Ran**: a command or a short headless probe showed it.
- **Read**: the code and data show it. Nobody has seen it happen.
- **Suspected**: likely, and still needs a check.

## Decisions for the owner

1. **Reference Ugly Stik.** Its data no longer matches its own rule. Regenerate it, which changes how it flies and its golden flights, or keep it on purpose and write that down ([1](#flight-and-physics)).
2. **MoonRunner landing bill.** Every normal belly landing costs about $67. Should it be free ([13](#damage-and-costs))?
3. **Repair costs for cars, boats and the Heron.** They have none, and no document says whether that is intended ([15](#damage-and-costs)).

## Flight and physics

| # | What happens | Evidence | Where, and a possible fix |
| ---: | --- | --- | --- |
| 1 | **The reference Stik is stale.** A blade correction in `da777c943` renewed two glow Stiks and not this one. At high speed its propeller side force is 0.0237 where the rule gives 0.0147. Whoever runs its generator without `--check` changes the airplane by surprise | Ran | `research/glow-engines/stik_witness.py --check` fails. Owner decision |
| 2 | **The A-10 cannot land gear-up.** Even the gentlest belly landing ends the flight with an $880 bill. The F4U, P-51 and Vantage Jet slide to a stop | Ran | Stowed tires hang 3 cm below the hull points. Add hull points there in `research/a10-thunderbolt/build_aircraft.py`. Then review stowed wheels in `retractable_gear.gd`, which is shared |
| 3 | **Both gliders lose about half their aileron power** when flight passes from the coefficient table to the wing strips: slow turns, flare, large bank | Ran | The gain is typed by hand in `research/glider-soaring/soaring_aero.py:87`. Use `derive_effectiveness` |
| 4 | **The A-10 rolls too much from sideslip**, by 1.5 to 1.7 times | Read, with arithmetic | `research/a10-thunderbolt/build_aircraft.py:260` ignores taper, the flat center section and the factor used by the other airplanes |
| 5 | **Two Mega Sticks have the wrong aileron travel**: 16.9° on the aft-swept wing and 58.5° on the forward-swept one. Both should be near 37° | Ran | Known as MGS-06. The cause is new: `research/mega-stick/build_visual.py:186` measures the chord from an unswept hinge |
| 6 | **The Heron describes two airplanes.** Pitch stiffness almost doubles in the flare, and Sport ailerons are softer than Normal at the center | Ran | It kept Mega Stick coefficients. Planned as FLP-03c. The size of the error is new |
| 7 | **The Sendero floats and stops driving in the lake.** The Névé loses most of its grip there | Ran | Water volume is fixed for the MT8 in `vehicle_environment.gd:8`. Move it to the vehicle data |
| 8 | **Monster Car 2 reaches 131 km/h in 14 s and is still accelerating.** No car has air drag | Ran | Add an optional drag area to the shared law |
| 9 | **Slow cars never get hurt.** The Sendero's fastest hit is 3 % of the damage scale | Read, with arithmetic | Energies fit the MT8 in `vehicle_damage.gd:12` |
| 10 | **Boats plane slightly bow-down.** Real ones run bow-up. The Heron's floats use the same law | Ran | Known and uncalibrated (RCB-03). Do not copy as validated |
| 11 | **Yaw from rolling uses the wrong axes.** Generators write `Cnp` and `Clr` for one axis system and `aero.gd:266` applies them in another. Airplanes yaw too little when a roll starts | Ran. Effect on flight not measured | One shared rotation, with a flight card before and after. It explains several exceptions in `test_rate_regime_consistency` |
| 12 | Wing strips give much less adverse yaw from ailerons than the generators | Suspected | Compare `Cnda` in the regime tests first |

Smaller: the box for "struck the driver" has one size for every car, and it reads a mass and an ID that do not exist (`ground_scene.gd:1167`).

## Damage and costs

| # | What happens | Evidence | Where, and a possible fix |
| ---: | --- | --- | --- |
| 13 | **The MoonRunner pays about $67 for each normal landing**: body, motor, mount and propeller | Ran | Limits in its cost profile. Owner decision |
| 14 | **A light touch on the spinner costs $22.99 and destroying it costs $10**, on the Ugly Stik, the other four Stiks and the Extra 300S. Ten more rows charge more for service than for a new part | Ran | Cap the service price in `cost-profiles.json`, and make the generator refuse it |
| 15 | **Cars, boats and the Heron have no repair cost** | Read | Owner decision |
| 16 | **The F4U bills the fuselage for tail and cowl hits**: $500 for a $241 fin, $900 for a $262 cowl | Read | Eight zones in `cost-profiles.json` |
| 17 | The Extra 300S receiver battery costs $69.99, like its receiver. It looks copied | Read | Same file |
| 18 | Damage depth limits are the same for 0.8 kg and 25 kg. Five Mega Sticks with different wings and gear cost exactly the same | Suspected | Review when prices are next updated |

## Looks and sound

| # | What happens | Evidence | Where, and a possible fix |
| ---: | --- | --- | --- |
| 19 | **Three airplanes draw the propeller turning backwards**: the Ugly Stik, the electric Stik and the P-51. It shows at start, idle and stop. Physics is right | Ran | `app/render/airplane.gd:189` reverses only engines with a `glow` block. The P-51 blades are also mirrored, so fix both together |
| 20 | **The tail-wheel wire and fork spin with the wheel** on all six Mega Sticks | Read, in the model files | `research/mega-stick/derive_low.py:146` |
| 21 | The blimp's side propellers look the same-handed, and the physics treats them as opposite | Read | Decide which is right. Changing only the sign makes the blades push backwards |
| 22 | The blimp can say "+12 g light" | Read | `airship_scene.gd:1085` |

## Registration, translation and tools

| # | What happens | Evidence | Where, and a possible fix |
| ---: | --- | --- | --- |
| 23 | **39 of 76 vehicle texts are in English in all eight languages.** The Heron scene translates nothing | Ran | `app/i18n/*.po`, `app/vehicles/floatplane/heron.gd`. No test checks it |
| 24 | **Two checks are red.** The mass and balance report lacks the A-10 and Impulso XL. The paint-kit test demands kits that another test excuses | Ran | Repaired the same day on the `release/v0.9.0` branch, not yet on `main`. One shared exemption list would stop the second from coming back |
| 25 | **God Test does not know the A-10**, the glider or the Heron. Its fleet run skips them | Ran | `tools/godtest/catalog.py` |
| 26 | **Stale AI-pilot pins only warn in the early check**, then fail much later, as in the v0.9.0 run | Ran for the mismatch, read for the effect | An old fingerprint in `tools/ci/source_guards.py:29` |
| 27 | **Glider flights are missing from telemetry and debug tools** | Read | They look for `session`, and `glider_scene.gd` calls it `flight` |
| 28 | **The A-10 is missing from the native build's file list**, so changing its data does not invalidate the C++ receipt | Read | `research/native-kernel/build.py` |
| 29 | **No automatic check runs these generators**: A-10, Impulso XL, Mega Stick, Heron, gliders, blimp, quad, Sendero and the reference Stik. That is why number 1 went unnoticed | Read | `tools/ci/check-sources.sh` |
| 30 | The ledger and the mass report do not look in `app/data/floatplanes/` | Read | Scan both folders. A manual ledger run on the Heron found no gaps |
| 31 | `--vehicle=heron-…` keeps the system language, unlike the other routes. The error for an unknown vehicle lists only cars | Read | `app/app_root.gd` |
| 32 | A second blade-count table says the Mega Stick has two blades. Nothing uses it | Read | `powertrain_audio.gd:40` |
| 33 | No README beside the Big Gasser and Extra 300 EP assets. No licence row for Big Gasser, A-10 and Impulso XL. No recorded reason for the missing toy-parachute seat on the last two | Read | The owner must supply the licence terms |

[`vehicle_status.py`](../../../.agents/skills/openrc-vehicles/scripts/vehicle_status.py) `--all` lists the registration gaps at any time. On this date 18 of 33 vehicles had at least one, and most were translations.

## Comments to correct with the next physics change

These comments are wrong and harmless. Editing them changes a pinned hash, so they wait for a change that renews it anyway.

| File | Says | True |
| --- | --- | --- |
| `app/physics/ground_vehicle/vehicle_damage.gd:3` | For the MT8 | All ground vehicles, with energies chosen for the MT8 |
| `app/physics/multirotor/controlled_plant.gd:25` | No inflow or descent | Both act since 25 December |
| `app/physics/multirotor_data.gd:36` | Names the first controller | The running law is `FC.LAW` |
| `app/sim/native/helicopter_stage_adapter.gd:1`, `research/native-kernel/src/nk_helicopter_stage.hpp:1` | Research only | Used by ordinary flights on Linux and Windows |

## Documentation corrected

The fixes are in the guides themselves. The most useful ones: the [aircraft contract](../../AIRCRAFT_CONTRACT.md) said to register an airplane once, and about fifteen places need it. The [architecture](../../STACK.md) and [tracks](../../TRACKS.md) did not mention the floatplane, the gliders, the Névé or the A-10. The regeneration order was split over several pages and left out the mass report.

## Checked, with no defect found

- The ledger, schema, parameter register, model, customization, overlay and Workshop generators pass `--check`.
- Aileron, elevator and rudder move the right way on all 22 airplanes. Drawn wheels, propeller hubs and spans match the physics.
- Base and battery-pack files differ only where they should.
- Car steering, reverse and brakes. Boat energy and damage after retrieval. Hull water density.
- Helicopter, quad and blimp physics, safety cuts and checkpoints, by reading.
- Double charging, bills after a reset and cost checkpoints, by reading.
- 21 stock paint families: no missing file or repeated ID.

## Not checked

- Nothing was seen on a screen or heard. Nobody flew a vehicle by hand.
- No full suite, native build, package, Windows, macOS or real radio.
- No market prices or licence terms were researched.
- Whether each hull point lies on the visible skin.
- Whether the live telemetry receiver already accepts the newest vehicles.
