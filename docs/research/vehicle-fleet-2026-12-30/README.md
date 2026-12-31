# Vehicle fleet audit, 30 December 2026

A review of every vehicle in the game: 22 airplanes, three of them hidden, a glider, a floatplane in three versions, a helicopter, a quad, a blimp, four ground vehicles and three boats. It covered physics, looks, damage, costs, registration and documentation. Its first product was the [openrc-vehicles skill](../../../.agents/skills/openrc-vehicles/SKILL.md). [Fleet tables](fleet-tables.md) hold the numbers measured before the repairs.

It found 33 defects. The owner then asked for all of them to be repaired and left the decisions to the lead agent. This page lists what was wrong and what was done. The review started at commit `d989a2a1d`; the repairs start at `0a60e14e0`.

**Tests show that the repairs do what they say. They do not show that a vehicle feels right.** Nobody has flown, driven, seen or heard the result yet. See [what is still open](#still-open).

## Decisions taken

| Decision | Why |
| --- | --- |
| The reference Ugly Stik was regenerated and three golden flights were recorded again. They moved by at most 0.15 m and 0.08 m/s | Its data no longer matched its own rule, and any run of its generator would have changed it by surprise |
| A normal belly landing of the MoonRunner is free | It is how that airplane lands |
| Cars, tracked vehicles, boats and the Heron have repair bills | Players already see damage there |
| A fully stowed wheel is part of the airframe, for every airplane | The A-10 crashed on its own hidden tires |
| Damage depth limits are the same for every size of airplane | Contact depth measures vertical speed at any weight, so equal limits already mean equal impact speed |
| Every car has its own water volume, drag area and impact energies. The solver is v9 | They all used the MT8's. Older car recordings and checkpoints are refused |
| Boats lift according to the angle at which water meets the bottom | They ran bow-down. Saved course times start again |

## Flight and physics

| # | What was wrong | What was done |
| ---: | --- | --- |
| 1 | The reference Stik was stale: propeller side force 0.0237 where the rule gives 0.0147 | Regenerated. Its check now runs in CI |
| 2 | The A-10 could not land gear-up: the gentlest try ended the flight with an $880 bill | Stowed wheels are airframe in both flight backends, and the A-10 has hull points under its half-exposed tires. At 1 m/s of sink it slides to a stop for $0. All four retractable airplanes still break at 4 m/s |
| 3 | Both gliders lost about half their aileron power in slow turns and the flare | The gain is derived from each wing: 0.241 and 0.251 |
| 4 | The A-10 rolled too much from sideslip | Dihedral effect from −0.0735 to −0.0579, with taper and the flat center section |
| 5 | Two Mega Sticks had the wrong aileron travel: 16.9° aft-swept and 58.5° forward-swept | Chords are measured across the real hinge line: 38.0° and 37.6° |
| 6 | The Heron flew with Mega Stick coefficients | Its own wing and tail terms, and a new Sport curve. Drag, stall limits and wash factors are still the Mega Stick's |
| 7 | The Sendero floated in the lake, and the Névé lost its grip | Water volume per vehicle. Both drive on the lake bed. The MT8 is unchanged |
| 8 | Monster Car 2 passed 131 km/h and kept accelerating | Air drag for every car. It tops at about 68 km/h on grass and 76 km/h on hard ground |
| 9 | Slow cars never got hurt | Impact energies per vehicle. The MT8 is unchanged |
| 10 | Boats planed bow-down | They run 1.4° to 2.1° bow-up. Real ones run 2° to 6°, and the law is still uncalibrated |
| 11 | Yaw from rolling used the wrong axes, so the ailerons pulled the nose out of the turn too hard | One shared rule turns the wing's terms into body axes, on 20 airplanes, gliders and floatplanes. With half aileron, peak sideslip falls from 7.7° to 4.9° on the Extra 300 EP and from 22.7° to 19.6° on the Turbo Lumber ([FWU-48](../fixed-wing-unification/FWU-48-wing-body-axes.md)). The Stik family and the MoonRunner keep the values measured in flight |
| 12 | Wing strips gave less adverse yaw from ailerons than the generators | The generators counted the ailerons' drag twice. Fixed with number 11. The strips still charge too little drag for uneven lift, see [below](#still-open) |

Also repaired:

- The driver-strike box uses each car's real outline and mass.
- **Stopped propeller.** A hard touchdown on one wheel or one float with the engine stopped could make the simulation stop. The shaft law refused to answer when the airframe turned the propeller backwards. It now holds the propeller still in electric, gasoline and glow aircraft, in both flight backends. A normal flight is bit-identical.
- **Runway start refused.** In a 5 m/s crosswind the 2 kg Impulso XL cannot stand still at idle, and the start is refused. That is the physics. The player used to read the solver's own words and now reads plain ones.

## Damage and costs

| # | What was wrong | What was done |
| ---: | --- | --- |
| 13 | The MoonRunner paid about $67 for each normal landing | $0. A hard one, at 2.2 m/s of sink, costs $6 |
| 14 | A light touch could cost more than a new part | Service prices are capped, and the generator refuses one above the new part |
| 15 | Cars, boats and the Heron had no repair cost | They have one, with the same report card as the airplanes. A total loss runs from $107 for the Sprint to $506 for the MT8 |
| 16 | The F4U billed its fuselage for tail and cowl hits | Each hit bills its own part |
| 17 | The Extra 300S receiver battery cost the same as its receiver | $25, an estimate |
| 18 | Five Mega Sticks with different wings and gear cost the same | Each has its own wing and gear prices. Depth limits did not need to change with size |

Most new prices are estimates, and each one says so in its source file.

## Looks and sound

| # | What was wrong | What was done |
| ---: | --- | --- |
| 19 | Three airplanes drew the propeller turning backwards | The direction comes from the model and the physics together, checked on 20 airplanes. The Twin Porter's right propeller and the Heron's flat blades were wrong too, and are repaired. The P-51 and Twin Porter parked in the Club were baked again with the new blades |
| 20 | The tail-wheel wire spun with the wheel on six Mega Sticks | Only the wheel turns |
| 21 | The blimp's side propellers looked same-handed and the physics treated them as opposite | One direction in both |
| 22 | The blimp could say "+12 g light" | Fixed |

## Registration, translation and tools

| # | What was wrong | What was done |
| ---: | --- | --- |
| 23 | 39 of 76 vehicle texts were in English in all languages | Translated into the eight languages. `test_vehicle_text` checks 277 texts |
| 24 | The mass report and the paint-kit test were red | Repaired in v0.9.0. One shared list now holds the airplanes without a paint kit |
| 25 | God Test did not know the A-10, the glider or the Heron | Added |
| 26 | Stale AI-pilot pins only gave a warning | The early check fails again |
| 27 | Glider flights were missing from telemetry and debug tools | Counted and visible |
| 28 | The A-10 was missing from the native build's file list | Added, with a check that fails for the next one |
| 29 | No automatic check ran fourteen vehicle generators | They run in CI |
| 30 | The ledger and mass report ignored the floatplanes | Both read them |
| 31 | `--vehicle=heron-…` kept the system language, and the error for an unknown vehicle listed only cars | Both fixed |
| 32 | A second blade-count table was wrong | Removed |
| 33 | Missing README files, licence rows and toy-parachute seats | Added. Four licence rows still need the owner |

[`vehicle_status.py`](../../../.agents/skills/openrc-vehicles/scripts/vehicle_status.py) `--all` lists registration gaps at any time. Before the repairs 18 of 33 vehicles had one. Now none does.

Four wrong comments were corrected with this change: two about the quad's rotor law and controller, and two that called the helicopter's native stage experimental.

## Still open

- **Licence terms.** The owner must confirm those of the A-10, Impulso XL, Extra 300 EP and Big Gasser models.
- **People.** Nobody has flown, driven or listened to the repaired vehicles, and no native speaker has read the translations.
- **Picture.** The P-51 and Twin Porter propellers and the bill cards in English, Spanish and Japanese were checked in pictures drawn with software OpenGL. The other propellers, the tail wheels and the bow-up boats were only checked by tests. Nobody has seen any of it on a real display.
- **Clearance.** Nobody checked whether the ailerons of the swept Mega Sticks touch the wing at 38°.
- **Platforms.** The app tests ran only on Linux, without a display. The native kernel checks passed on Linux, Windows and macOS ARM64 in [hosted run 52759104284](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/52759104284), at `6722d780a`. On macOS, only the Ugly Stik and the Big Gasser were started as a player would start them. The accepted files of the other airplanes there were renewed by hash only. On Windows, the [P-51 and Ugly Stik flight records](../release-readiness/PT1-CI-00/publication-fwu-2026-12-30-vehicle-audit.md) were also compared. No player computer has run the repaired vehicles.
- **Estimates.** Drag areas, impact energies and most new prices have no measurement behind them. The planing law has none either.
- **Uneven lift.** The wing strips take induced drag from the whole airplane instead of from each strip. Two errors cancel in a steady roll. The repair changes the flight law of the whole fleet, so it is [its own step](../fixed-wing-unification/FWU-48-wing-body-axes.md#still-open).
- **Minuet.** At 10 m/s its bank used to level out slowly and now doubles in 8.7 s. The new values follow from its wing, and the soaring checks pass. A pilot should judge it.
- **The Heron** still borrows its drag, stall limits and wash factors from the Mega Stick ([plan](../../plans/floatplane.md)).

## Checked in the audit, with no defect found

- The ledger, schema, parameter register, model, customization, overlay and Workshop generators passed `--check`.
- Aileron, elevator and rudder move the right way on all 22 airplanes. Drawn wheels, propeller hubs and spans match the physics.
- Base and battery-pack files differ only where they should.
- Car steering, reverse and brakes. Boat energy and damage after retrieval. Hull water density.
- Helicopter, quad and blimp physics, safety cuts and checkpoints, by reading.
- Double charging, bills after a reset and cost checkpoints, by reading.
- 21 stock paint families: no missing file or repeated ID.
