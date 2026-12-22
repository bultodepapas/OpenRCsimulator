# Anatomy · Interactive aircraft exploration mode

Let the player take an RC aircraft apart, see how every part works and watch it go back together. Steps XPL-00…16. "Anatomy" is a working name. On Home the action is **Explore This Model**.

**Status.** Available for all six Mega Stick variants, with a whole-airframe pack and a GP123 engine pack. It offers an exploded view, a part list, moving mechanisms and an engine lab. Not built: assembly film, controls, fuel, structure, gear and radio labs, games, native batching, and a fallback for other aircraft. Its texts are not translated.

**Success test.** After twenty minutes, a player who has never built a model can explain why a pushrod moves an elevator, why a diaphragm carburettor works inverted and why the clunk matters.

[Pack generators](../../research/exploration/README.md) · [Engine lab record](../research/exploration/engine-lab.md) · [Structure record](../research/exploration/airframe-structure.md) · [Flying aircraft](mega-stick.md)

## What exists

| Area | Now | Owner |
| --- | --- | --- |
| Entry | Home shows the action when the [catalog](../../app/app_state/aircraft_catalog.gd) lists packs for the aircraft. The screen joins the normal screen stack in its own 3D world | [Screen](../../app/explore/explorer_screen.gd) |
| Standalone bench | `"$(app/get-godot.sh)" --path app res://explore/explorer.tscn` | [Bench](../../app/explore/explorer.gd) |
| View | Exploded slider and Disassemble/Assemble, covering solid, see-through or hidden, left-half cutaway, source section cut, color by system, system filters, isolate, ghost, orbit, pan and zoom | [Layout](../../app/explore/explode_layout.gd) · [materials](../../app/explore/explorer_materials.gd) |
| Parts | Grouped, searchable list, hover label, click selection and a card with assembly, material and mass or "not sourced" | [Pack loader](../../app/explore/exploration_pack.gd) |
| Mechanisms | Measured tracks from the masters: crank, throttle, ailerons, elevator, rudder and flaps, plus choke on the engine pack | [Packs](../../app/data/exploration/) |
| Engine lab | Two-stroke cycle, ignition, combustion, exhaust and carburettor with crank stepping. Geometry is measured. Gas, pressure and mixture are illustrative | [Labs](../../app/explore/labs/README.md) |

The airframe packs hold about 1,500 to 3,000 parts and the engine pack 230. A script exports each from a hash-checked Blender source, and nobody edits it by hand.

## Open work

| Step | Remaining |
| --- | --- |
| **XPL-03** | Transmitter and full gamepad navigation. A test that a paused flight's checkpoint and the global `sim_clock` are unchanged |
| **XPL-04b** | Native batch for layout and picking. Build it only if the GDScript reference misses its frame budget. Match the reference within 1e-6 m, answer hover in under 1 ms, and keep the reference as fallback |
| **XPL-08** | Controls lab on the Ugly Stik and Mega Stick, using the [shared solver from MGS-07](mega-stick.md#shared-components). Poses must equal the flight's for the same hinge angles. Today the sliders replay recorded tracks |
| **XPL-09** | Loading per assembly, and named camera bookmarks. Each pack is one GLB and opens on one view |
| **XPL-10** | Assembly film with chapters and camera shots, scrubbing and reduced motion |
| **XPL-11** | Fuel lab on the [liquid component from MGS-09](mega-stick.md#shared-components), with Medium and High liquid. Volume within 1% over a tilt sweep, and the clunk uncovers where the tank table predicts |
| **XPL-12** | Structure, landing-gear and radio labs, one at a time |
| **XPL-13** | Build it, Find the fault, questions and collection |
| **XPL-14** | Coarse fallback for imported aircraft and the procedural Stik: sections, radial explode and hinges, or a named refusal with nothing left behind |
| **XPL-15** | Performance, memory and package qualification with Low, Medium and High settings. The view also redraws while idle |
| **XPL-16** | Exposure decision: translations, limits text, rights and release notes. The entry is already visible for the Mega Stick |

**Fly it** from the mode, and flying a fault found in it, are not built.

## Rules

- **Honest labels.** Mark each effect as simulated or measured, or as illustrative. The model is an interpretive digital aircraft, not a manufacturing drawing. [Author's limits](../research/mega-stick/2026-12-17-delivery.md#limits-stated-by-the-model-author)
- **Never feed the flight.** The mode reads data and may run laws on an isolated bench. It never writes to a session or a global shader parameter.
- **Deterministic.** Every pose depends on the mode's own integer 240 Hz tick and the player's input. No shader reads `TIME`, and playback speed changes the tick rate, not the frame time.
- **Generic.** No aircraft ID, engine type or part name in shared mode code. A pack supplies the labs it needs.
- **Optional.** A disabled effect costs nothing. Graphics settings never change physics.
- **Native where heavy:** part transforms, picking, liquid and gas flow. Each keeps a small GDScript reference.
- **Labs reuse existing laws or stay illustrative.** No new physics is written for this mode alone. The flight combustion laws are mean-value, so in-cycle pressure, gas and flame stay illustrative.
- **Input.** Radio axes never navigate menus. A lab that uses sticks must show a "sticks drive the model" hold, and Esc or Back releases it.

## Pack contract

Format `openrc-exploration v1`, one JSON in `app/data/exploration/` and one GLB per pack. The [loader](../../app/explore/exploration_pack.gd) refuses an invalid pack with a path and message.

| Block | Holds |
| --- | --- |
| Identity | Generator, source file and hash, GLB path and root node, units and axes |
| Parts | Stable ASCII ID, English label, assembly, system, seat, explode offset, material and process as modeled, mass with kind or none |
| Mechanisms | Cyclic or range controls with measured motion samples per part |
| Labs | ID, label, script and measured data |
| Limits | Statements the screen shows |

- Added parts carry `added: true`. `section_only` parts show only in the section cut. `gear_slide` marks the moving gear sleeve.
- Keep each GLB below the [50 MiB limit](../../tools/repo/check_large_files.py). Later blocks for build order, fluids, bookmarks, faults and questions need a schema step.
- [explode_rules.py](../../research/exploration/explode_rules.py) owns the airframe layout, and [glossary.py](../../research/exploration/glossary.py) the English names. The Spanish source text stays in the pack.
- Work on copies of the masters. Reduction follows the [shared export rules](mega-stick.md#geometry-and-materials). One airframe inspection used 7.4 GB of memory, so use a [larger host](../tools/test-hosts.md).

## Planned experience

**Assembly film.** Steps move parts from a staging pose to the seat, then their fasteners. Chapters: wing structure, covering, tail, fuselage, gear, servos and linkages, radio, fuel, engine mount, engine, propeller, wing mounting. Start from the two bench scenes in the delivery.

**Labs.** Each lab frames one system and says what each control changes.

| Lab | The player learns | Basis |
| --- | --- | --- |
| Controls | Servo arm, pushrod, horn and surface; travel, differential and mechanical advantage | Same solver as flight |
| Fuel | Level, slosh, clunk, lines, and starvation when the clunk uncovers | Tank geometry and the flight feed law. Slosh is approximate |
| Structure | Ribs, spars, sheeting, grain and an illustrated load path | Illustrative |
| Landing gear | Wheels and flex, and retraction on low-wing variants | The authored action. The flying aircraft keep fixed gear |
| Radio | Channel routing, ignition battery, switch and CDI | Illustrative |

**Liquid settings.** Low: a level plane from a fill table. Medium: adds a damped tilt and ripple. High: a native height-field with foam, bubbles and a moving clunk line. The component takes its time as an input, so flight and this mode each pass their own clock.

**Games.** None is timed by default. Faults come from the [failure mode](failure-mode.md) list. Rewards never change flight or economy. A later idea is watching the mechanisms move during a recorded landing.

## Budgets (provisional)

Starting targets for XPL-15, at 1920×1080 first. They are not accepted limits.

| Item | Target |
| --- | --- |
| Draw calls at rest | Under 150. [Separate objects, not triangles, set the cost](../research/f4u-corsair/F4U-18/README.md) |
| Drawn separately while moving | Only the moving parts, with instanced fasteners |
| Triangles | High up to 2.5 M airframe and 0.5 M engine. Low under 400 k. Current airframe packs hold about 265 k |
| Texture memory | Under 512 MB High, 128 MB Low |
| Open time | First image under 3 s on the reference desktop |
| Idle cost | No redraw when nothing moves |

## Acceptance

- **Data:** invalid packs are refused, and every part resolves to a node and a card.
- **Motion:** fixed ticks give the same result on every run. The piston track matches the delivered crank action, and linkage closure holds over full travel.
- **Isolation:** opening the mode during a paused flight leaves its checkpoint byte-identical.
- **Interface:** focus return, Esc and Back, gamepad and transmitter rules. Captures at each setting.
- **Performance:** integrated graphics, a mid-range machine, the RTX desktop and native Retina. Each result covers only its configuration.
- Content accuracy needs sourced facts, and comprehension needs people. Report both apart from software checks.

Tests: [packs](../../app/tests/test_exploration_pack.gd) · [engine lab](../../app/tests/test_engine_lab.gd) · [Home and screen](../../app/tests/test_ui_explore_model.gd)

**Risks to watch:** see-through covering over dense structure (sorting and cost), memory on small machines, teaching something wrong, third-party marks ([MGS-D5](mega-stick.md#owner-decisions)) and package growth. The packs now take about 73 MB before packaging.

## Owner decisions

| ID | Decision | State |
| --- | --- | --- |
| XPL-D1 | Mode name | Pending. Recommended: "Anatomy", with "Workshop" kept for the editor |
| XPL-D2 | Entry point | The owner chose Home |
| XPL-D3 | First slice | Engine and carburettor, delivered |
| XPL-D4 | First airframe | High wing, then all six |
| XPL-D5 | Rewards | Pending. Recommended: collection and badges only |
| XPL-D6 | Main package or optional download | Pending the XPL-15 size report |
| XPL-D7 | Real brands and part numbers on cards | Pending rights review. Use generic names until then |

## Delivery sequence

| Step | Delivered |
| --- | --- |
| XPL-01 | Measured and sourced engine facts, with each effect classified. [Record](../research/exploration/engine-lab.md) |
| XPL-02 | Pack format, loader and validation |
| XPL-03 | Isolated stage, tick clock, screen and Home entry |
| XPL-04a | Reference explode layout and picking |
| XPL-05 | Engine pack |
| XPL-06, XPL-07 | Engine, ignition and carburettor lab |
| XPL-09, XPL-09b | Six airframe packs and the rebuilt explode layout |
| MGS-17 | Revision B parts, flexing reeds and corrected swept controls in the packs. [Audit](../research/mega-stick/2026-12-21-mechanical-audit.md) |
