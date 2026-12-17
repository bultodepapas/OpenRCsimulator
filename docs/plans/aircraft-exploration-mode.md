# Anatomy · Interactive aircraft exploration mode

**OpenRC Simulator · XPL-00…16 · 17 December 2026 · Status: in progress (XPL-02, 03, 04a, 05 to 07 and 09 implemented; progress notes below)**

Let the player take an RC aircraft apart, see how every part works and watch it assemble itself. The first aircraft is Mega Stick, built from the owner's Ultra Stick delivery, with its GP123 twin and Walbro WJ-71 carburettor. The mode is generic: any aircraft with an exploration pack can use it, and every imported aircraft gets a coarse fallback.

"Anatomy" is a working name. The Workshop already names the aircraft editor and Hangar names the catalog page, so this mode needs its own name ([XPL-D1](#owner-decisions)).

**Progress (17 December 2026).** The first slice exists as a standalone bench: the `openrc-exploration v1` loader and validator (XPL-02), the GDScript reference explode layout (XPL-04a) and the GP123 + WJ-71 engine pack with 211 parts, measured explode offsets and source metadata (XPL-05). Open it with `"$(app/get-godot.sh)" --path app res://explore/explorer.tscn`. Hangar entry (XPL-03) waits for the Mega Stick catalog exposure, because the screen stack lives in a companion-pinned file. [Generators](../../research/exploration/README.md) · [checks](../../app/tests/test_exploration_pack.gd).

**Progress (17 December 2026, later).** The owner asked for the entry on Home instead of the Hangar: when the selected aircraft lists exploration packs, **Explore This Model** appears in Home's paint row (XPL-03). The screen runs in its own 3D world on the integer 240 Hz tick clock; Home's 3D scene stops rendering while it is open. It offers source tabs (the whole airframe, the GP123 engine), exploded view with Disassemble/Assemble play, covering Solid/See-through/Hidden, a left-half cutaway, colour by system, system filters, assembly isolation, a searchable part list grouped by assembly, click and double-click picking, and a part card with the source metadata. The whole-airframe pack (XPL-09) holds 1,449 parts of the high-wing master in eight systems with English labels. Open: debug-bridge commands, gamepad and transmitter navigation, per-assembly streaming, bookmarks, the native batch (XPL-04b), the labs (XPL-06 onward) and translations of the screen's texts; the part card shows the source's Spanish material and process metadata as recorded.

**Progress (17 December 2026, evening).** The packs now carry the source files' own rigs as measured `mechanisms` (XPL-06/07/08 groundwork): the GP123's crank over a full turn (pistons, rods, propeller train, and the spark at its driver-set crank angle), the WJ-71 throttle (shaft 8° to 90°) and choke, and on the airframe the throttle servo and pushrod, ailerons, elevator, rudder with the tailwheel, and flaps through their servo arms and linkages. The explorer replays them on its tick clock: **Engine running** with a slowed-down speed, and sliders for throttle, choke and each control. The engine file's section cut opens the carburettor, cylinders and crankcase. A ghost mode makes everything but the selection translucent. Part names follow English word order with station indices and measured sides, and material, process and standard texts are in English with the Spanish source kept; [glossary.py](../../research/exploration/glossary.py) owns the rules. Transforms are applied once per frame; mechanism changes touch only the parts they move. Not exported: the file's fuel-metering demonstration, whose shape-key drivers are constant.

**Progress (17 December 2026, night).** Realism pass on the airframe: woods by species (balsa, lite-ply, spruce spar caps, hardwood) with procedural triplanar grain, covering films in their own colours with a see-through film shader, hardware by finish ([explorer_materials.gd](../../app/explore/explorer_materials.gd)); laser-cut plates kept flat by a planar merge before decimation; firewall triangle stock added from stick-kit practice; a role-based explode layout (films lift off along their thickness, control surfaces slide aft off their hinges, wing and tail structure fans out in height). A design audit ([design_audit.py](../../research/exploration/design_audit.py)) found and the shared repairs fix floating parts on all six masters and the biplane's copied low-wing hardware. A lab hook lets packs add interactive modules; the engine lab (two-stroke cycle, CDI ignition, combustion, exhaust, carburettor) is built on it ([record](../research/exploration/engine-lab.md)).

**Progress (17 December 2026, late).** The engine pack adds the passages its file leaves out as marked *(added)* parts: four transfer passages, the impulse line to the carburettor's pump, and the muffler's inlet, baffle and outlet pipes, each checked clear of every part at 36 crank angles; gas follows them. Parts flagged `section_only` show only with the section cut. The airframe was read against the RHB Ultra Stick plan it is drawn from ([structural comparison](../research/exploration/airframe-structure.md)): the master leaves the wing's D-tube open, so the pack adds leading-edge sheeting lofted through the measured rib profiles, trims the cap strips under it and lays the covering on it. Cap strips, spars, tip-bay pieces, servo, radio and covering parts got correct English names.

**Progress (17 December 2026, night).** The explode layout is rebuilt (XPL-09b). Small parts now travel with the part they touch, and the fuselage opens as a shell with its equipment lifted out. 26 wing and tailplane parts that the Low-tier section rule had left in the fuselage now join their own assembly. The rules live in [explode_rules.py](../../research/exploration/explode_rules.py), shared by the exporter and by [relayout_pack.py](../../research/exploration/relayout_pack.py), which re-lays an existing pack from its GLB without the master.

The explorer also changed:

- **Backdrop and lighting:** a studio gradient backdrop with sky ambient light and a rim light, so dark parts (tyres, servo cases, carbon) read.
- **Framing:** "Frame all" fits the box's projected corners into the area left of the panel.
- **Opening view:** a pack may name the angle the explorer opens on (`view`). The engine opens from ahead on its cylinders and carburettor, instead of from behind its firewall.
- **Part card:** the pack's limits fold to their first statement behind a "More about this model…" link.
- **Speed:** nodes are found in one walk at load. The explode pass reads arrays in part order: 5.8 → 2.7 ms for the 1,457-part airframe on the development VM. A moving spark updates only effect visibility instead of the whole view: a running engine drops from 130 to 40 ms of work per second.

[Model review and measurements](../research/mega-stick/2026-12-17-delivery.md) · [Flyable aircraft plan](mega-stick.md) · [Roadmap](../../ROADMAP.md) · [Track owners](../TRACKS.md) · [Blender tooling](../../tools/blender/README.md)

## Player outcome

A player opens Mega Stick from the Hangar and presses **Explore**. The aircraft sits on a bench in a quiet studio. They can:

1. Orbit, zoom and click any of about 2,000 parts to learn its name, material and job.
2. Pull one slider and watch the aircraft separate into assemblies, then into parts, and back.
3. Play the build as a film: structure, covering, hardware, servos, radio, fuel system, engine, propeller.
4. Open a lab and operate one system: move the sticks and follow the force from servo to surface; turn the crankshaft and see intake, compression, spark and exhaust; turn the carburettor needles and see the mixture change; tilt the aircraft and watch fuel move in the tank.
5. Play: assemble it themselves, find a fault, answer a question, collect every part.
6. Press **Fly it** and fly the same aircraft, in the state they left it.

The measure of success is that a player who has never built a model can explain, after twenty minutes, why a pushrod moves an elevator, why a diaphragm carburettor works inverted and why the clunk matters.

## Principles

- **Honest labels.** Each animated effect is marked **Simulated** (driven by the same law the flight uses) or **Illustrative** (a teaching animation). Gas colours, flame fronts and load-path overlays are illustrative. The model's author states that it is an interpretive digital model, not a manufacturing drawing ([review](../research/mega-stick/2026-12-17-delivery.md#limits-stated-by-the-model-author)); the mode repeats that where it matters.
- **Never feed the flight.** The mode reads data and may run physics laws on an isolated bench. It never writes into a flight session, and rendering values never return to simulation ([rendering rules](../../app/render/AGENTS.md)).
- **Deterministic.** Every pose is a function of the isolated 240 Hz preview tick and player input. No shader reads `TIME`. Automated checks can scrub any animation to a tick and compare.
- **Optional and scalable.** Every effect has a preset and an independent control. A disabled effect allocates nothing. Graphics settings never change physics.
- **Generic first.** Data drives the mode. No part name, engine type or aircraft ID appears in mode code.
- **Native where it is heavy.** Batch part transforms, picking, liquid and gas-flow solvers go in C++ through GDExtension, each beside a small GDScript reference that defines the result and stays for verification, as the simulation does. GDScript keeps screens, orchestration, data loading and labs' wiring; that is the stated exception ([native policy](../../AGENTS.md#native-development)).

## What the delivery already provides

The measured facts are in the [review](../research/mega-stick/2026-12-17-delivery.md). The ones that shape this plan:

| Asset in the master | Use here |
| --- | --- |
| GP123 + WJ-71 standalone file: 231 objects, complete internals (pistons, rings, rods with needle bearings, crankshaft, three ball bearings with balls and cages, reed valve with petals, spark plugs with spark meshes, ignition magnet and sensor, CDI module; carburettor pump and metering diaphragms, metering lever, inlet needle, spring, screen, H and L needle tips, main jet insert, throttle and choke plates) | Engine and carburettor labs without new modelling of the main parts |
| `explosion` vector on 96 engine parts and a `despiece` (explode) control | Authored explode directions for the engine |
| `corte` (cut) control with two cutter objects | Cutaway views; bake the cut as geometry |
| `CiguenalAction`, a 48-frame crank revolution, and 386 native drivers | Reference kinematics to verify the runtime solver against |
| Per-part `material`, `proceso`, `densidad_g_cm3`, `masa_g` on 178 engine parts | Part cards. The author marks them inherited and unverified, so cards show them as "as modelled" |
| Airframe: about 2,000 visible parts with wood structure, film as separate meshes, eight servos, linkages, harness, receiver, switch, ignition battery | Exploded view, assembly film, structure and radio labs |
| Fuel system: tank shell, stopper, three brass tubes, clunk line with weighted clunk, filter, feed, fill and vent lines; static liquid meshes at 50 % and liquid columns in the lines | Fuel lab geometry. The liquid needs a runtime solver |
| The two assembly-bench scenes, "Banco de montaje" (750 objects) and "Unión tubular" (162 objects), with actions | Ready-made wing-mount and tube-joiner assembly sequences |
| 50 named inspection cameras | Bookmarks and lab starting views |
| Root controls (`modo_inspeccion`, `retirar_tapa`, `V29_interior_tanque`, `V33_estado_ala`, surface angles) | Reference states for film off, hatch off, tank shell off and control poses |
| Low-wing variants: electric retracts with lead screws, doors and a `0 down / 100 up` action | Landing-gear lab |

Missing and to be authored: explode vectors and build order for the airframe, gas volumes for the engine flow, a flame-front mesh, carburettor passage volumes, an inner tank volume, and English part names (the master is in Spanish).

## Experience design

### Entry and exit

- **Hangar → aircraft detail → Explore.** The button appears only when the aircraft has a pack or qualifies for the fallback. This is the per-aircraft surface ([Home showcase inspection views](home-showcase.md)).
- Optional Home rail entry after the mode proves itself ([XPL-D2](#owner-decisions)).
- The screen is a `CanvasLayer` pushed through the [screen stack](../../app/ui/screen_stack.gd) like `open_workshop`. Esc/Back closes the top layer only. Focus returns to the caller.
- **Fly it** closes the mode and starts the normal flight route for the same catalog ID. Nothing from the mode is passed to the flight except, later, a named setup the flight already accepts.

### Stage

An isolated `SubViewport` with its own `World3D`, bench, backdrop and lights, following [workshop_preview.gd](../../app/ui/workshop_preview.gd): own stage, orbit camera, isolated 240 Hz preview clock, `UPDATE_ONCE` while idle and `UPDATE_ALWAYS` only while something moves. The world, weather and flight scene are not loaded. The Workshop preview advances a seconds playhead and floors it to ticks; this mode needs a stricter integer tick accumulator, which is new code.

### Free exploration

- Orbit, pan, zoom, focus on selection, bookmarks. Mouse and keyboard, gamepad through `ui_*` actions, touchpad gestures.
- Hover highlights a part; click selects it. The card shows name, assembly, system, material class, mass with its source or "not sourced", function in one sentence and "see it work" when a lab uses it.
- Isolate, hide, show all, ghost the covering, ghost everything but one system.
- Parts tree and search: a bill of materials grouped by assembly and by system. Selecting a row focuses the part.
- Section plane: one draggable clip plane with capped cross-sections where caps were baked.

### Exploded view

- One master slider from assembled (0) to fully exploded (1).
- Two levels: assemblies separate first (0 to 0.5), then parts inside each assembly (0.5 to 1). Fasteners travel along their own axis.
- Per-assembly sliders for the wing, tail, fuselage, gear, radio, fuel system and engine.
- Layout modes: authored vectors, radial from the assembly centre and along one axis (classic exploded drawing).
- Leader lines connect each part to its seat while exploded.

### Assembly film

- A timeline of build steps. Each step moves a group of parts from a staging pose to the seat, then fasteners follow.
- Chapters: wing structure, wing covering, tail, fuselage structure, covering, landing gear, servos and linkages, radio and wiring, fuel system, engine mount, engine, propeller and spinner, wing mounting.
- Play, pause, step, scrub, speed, loop. The camera follows authored shots and can be released at any time.
- Reverse play is disassembly. Idle attract mode plays the film slowly.
- Reduced-motion setting replaces flights with cross-fades ([menu rules](menu-redesign.md)).

### Labs

Each lab frames one system, hides the rest and exposes a few controls. Each control states what it changes.

| Lab | The player does | The player sees | Class |
| --- | --- | --- | --- |
| **Controls** | Moves sticks, or drags a surface | Servo arm, pushrod, clevis, horn and surface move together; travel in degrees and millimetres; differential and mechanical advantage; neutral ghost. The throttle servo moves the carburettor lever | Simulated geometry: the same closure solver as flight visuals |
| **Engine** | Turns the crank by hand or sets a slow speed | Two-stroke cycle in a cutaway: reed valve opens, crankcase fills, transfer, compression, spark, power, exhaust. Piston position, port timing bars and a pressure-volume sketch | Kinematics simulated from measured geometry; gas, flame and pressure illustrative |
| **Ignition** | Flips the ignition switch, turns the crank | Magnet passes the sensor, CDI fires, spark at the plug; timing marker in crank degrees | Sequence illustrative unless a sourced timing is recorded |
| **Carburettor** | Opens the throttle, turns H and L needles, pulls the choke | Crankcase pulse moves the pump diaphragm; fuel passes the inlet needle when the metering diaphragm lifts the lever; fuel leaves the jets into the venturi. A mixture readout shows lean, good or rich and the engine's response | Mixture response simulated when the installed law exposes it; diaphragm motion illustrative |
| **Fuel system** | Tilts and rolls the aircraft, fills, drains, pinches a line | Liquid settles and sloshes; the clunk follows the fuel; lines fill; the engine starves when the clunk uncovers | Level and volume simulated from tank geometry; slosh approximate; starvation uses the flight feed law where present |
| **Structure** | Peels the covering, selects wood types | Ribs, spars, formers, sheeting, joiner tube and bolts; grain direction and material; an illustrative load-path overlay | Illustrative |
| **Landing gear** | Rolls the aircraft; cycles retracts on low-wing variants | Wheel, axle, strap flex; retract lead screw, lock, door sequence | Fixed-gear flex simulated if the flight model has it; retract sequence from the authored action |
| **Radio** | Moves one stick | The channel lights from receiver port to servo along the harness; ignition battery, switch and CDI feed shown separately | Illustrative routing from the master's logical ports |

The transmitter rule stays intact: radio axes never navigate menus ([menu redesign](menu-redesign.md)). A lab that listens to sticks shows a visible "sticks drive the model" hold, and Esc/Back releases it.

### Game layer

All optional, none timed by default.

- **Build it.** The mode offers the next three candidate parts; the player picks and places. Snap tolerance and hints scale with difficulty. A full build of one assembly is a level.
- **Find the fault.** One fault is hidden: a disconnected clevis, a reversed servo, a pinched vent, an uncovered clunk, a loose prop bolt, a closed needle. The player inspects, tests in a lab and fixes it. Faults come from the same list the [failure mode](failure-mode.md) uses, so a fault found here can be flown there.
- **Quick questions.** One question per lab, answered by operating the lab, not by reading.
- **Collection.** Parts discovered, labs completed and builds finished, stored per aircraft. No rewards that affect flight or economy ([XPL-D5](#owner-decisions)).
- **Replay inside.** Later: load a recorded flight and watch the mechanisms move during the player's own landing ([flight logs](../FLIGHT-LOGGING.md)). It replays post-conditioning commands only and states so.

## Data: the exploration pack

One generated file per visual family, `app/data/exploration/<family>.json`, format `openrc-exploration v1`, with a schema under `app/data/schema/` and a validator test. It is generated from the Blender master by a script and never edited by hand.

| Block | Content |
| --- | --- |
| `identity` | Family, source file hashes, generator version, model-manifest hash it matches |
| `parts` | Stable ASCII ID, label key, parent assembly, system, material class, mass `{value, unit, kind, source}` or null, GLB file and node, instance group, seat transform |
| `assemblies` | Tree, explode level, explode vector or rule, staging pose |
| `build` | Ordered steps: member parts, fasteners, tool, camera shot, chapter |
| `mechanisms` | Typed bindings for labs: slider-crank (crank node, pins, rod, piston, stroke, rod length), four-bar linkage (servo pivot, arm, rod ends, horn, hinge), diaphragm, reed, needle, wheel, retract |
| `fluids` | Tank inner volume reference, fill-to-height table per tilt, pickup point, line paths and diameters |
| `labs` | Which labs apply, start camera, visible systems, controls, fidelity class per effect |
| `bookmarks` | Named cameras from the master |
| `faults`, `questions` | IDs, affected parts, test and fix |
| `limits` | Statements shown in the UI: scale basis, interpretive geometry, unverified masses |

Label text lives in the translation tables, keyed from the pack. English is the source language. The Spanish names in the master seed a Spanish table for review.

**Geometry.** Separate GLBs per assembly, each under the repository's [50 MiB limit](../../tools/repo/check_large_files.py), loaded on demand: `explore/<family>/<assembly>.glb`. Part pivots, names and `openrc_section` tags match the flight asset where the part exists in both. Repeated fasteners are stored once and placed from pack transforms as instances.

**Fallback for other aircraft.** An imported aircraft without a pack gets an automatic coarse pack built at load from its model manifest: one part per mesh node, assemblies from `openrc_section`, radial explode, hinges as the only mechanisms and no labs. The procedural Ugly Stick exposes its existing node groups (`maintenance_installation`, `external_linkages`, `fuel_tank`) the same way. This makes the Stik the second installation that proves the shared code.

## Runtime architecture

```text
app/explore/                       screens, orchestration, data (GDScript)
  exploration_screen.gd            CanvasLayer pushed on the screen stack
  exploration_stage.gd             SubViewport, own World3D, bench, camera rig, isolated tick clock
  exploration_pack.gd              loader and validator for openrc-exploration v1
  part_cards.gd, parts_tree.gd     UI
  assembly_timeline.gd             steps -> target poses per tick
  labs/<lab>.gd                    one file per lab; binds pack mechanisms to solvers
  progress.gd                      user:// progress, per aircraft
app/render/explore/                shaders and render helpers (no TIME; isolated clock uniform)
  highlight, ghost, section caps, leader lines, liquid surface, flow ribbons
app/native/<new module>            heavy, render-side only, beside kernel, shadow_core and ground_vehicle
  explode layout and batch transforms, picking, liquid solver, flow advection
```

**Clock.** The stage owns an integer tick at 240 Hz. Animations are pure functions of tick and inputs. Playback speed scales tick advance, never frame time. Stage shaders receive time through per-instance or per-material uniforms set from that tick. They never read the global `sim_clock`, which belongs to the flight ([shader_clock.gd](../../app/render/shader_clock.gd)), and the stage never writes a global shader parameter.

**Transforms.** Up to about 2,000 nodes move during explode and assembly. A GDScript reference computes all target transforms from pack data and one slider or tick. The native batch produces the same transforms, checked against the reference, and writes instance transforms directly. It is adopted when the reference misses the frame budget in measurement. Parts at rest are merged static batches per assembly; a part becomes an individual instance only while it moves or is selected.

**Picking.** A native BVH over part bounds, then triangles, answers hover at interactive rates without a physics world.

**Shared mechanism solver.** The Ugly Stick already solves a crank-and-rod linkage per surface in [ugly_stik_controls.gd](../../app/aircraft/ugly_stik_controls.gd). The flight plan lifts it into a shared, data-driven component and owns that work, including the pose-snapshot test of today's consumers ([MGS-07](mega-stick.md#delivery-sequence)). This mode consumes the result and adds no second solver.

**Engine kinematics.** Crank angle comes from the stage clock and the chosen speed. Piston position is the exact slider-crank solution from measured stroke and rod length. Port timing comes from measured port heights. Reed petals and diaphragms use shape keys or bend deformation driven by the illustrative pressure sign. The delivered crank action is the reference for a regression test.

**Bench physics.** Where a real law exists, a lab runs it in an isolated evaluator with its own state: the carburettor law ([carburetor.gd](../../app/physics/glow/carburetor.gd)), fuel feed ([fuel_feed.gd](../../app/physics/glow/fuel_feed.gd)) and liquid inventory ([liquid_fuel.gd](../../app/physics/liquid_fuel.gd)). These modules are static functions without a session, so a bench evaluator is feasible. Simulation types stay float64 on that side and convert once at the render boundary. The combustion laws are mean-value: they carry mixture and accumulated crank revolutions, not in-cycle pressure. Piston, port and reed positions are therefore geometry from the crank angle, and in-cycle gas, pressure and flame are Illustrative unless a new law is funded elsewhere. Which needle and mixture inputs the gasoline installation really exposes is settled in XPL-01, which gates XPL-06 and XPL-07.

**Liquid.** Three tiers sharing one data contract:

| Tier | Method | Cost |
| --- | --- | --- |
| Low | Flat level plane clipped by the tank interior. Plane height comes from the precomputed fill-to-height table for the current gravity direction, so volume is conserved | One clipped mesh, one shader |
| Medium | Low plus a damped two-axis slosh of the plane normal and a surface ripple from acceleration | A few floats per tick |
| High | Height-field shallow-water solve in tank space (native), foam and bubbles, moving clunk line | Small grid, native |

The line columns advance by flow rate along their paths. The HUD's [fuel_liquid.gdshader](../../app/render/overlays/fuel_liquid.gdshader) already encodes tilt, wave, foam and bubble parameters without `TIME`; reuse its ideas and parameter names, but not its global clock: the component takes its time as a parameter so the flight passes the sim clock and the stage passes its own tick. The flight plan owns the component ([MGS-09](mega-stick.md#delivery-sequence)); this mode adds the Medium and High tiers and the lab.

**Gas flow.** Illustrative ribbons or particles advected along authored paths through intake, crankcase, transfer ports, cylinder and exhaust, coloured by state. Off on the lowest preset, where arrows replace them.

**Presets.**

| Setting | Low | Medium | High |
| --- | --- | --- | --- |
| Geometry | Merged assemblies, reduced parts, fasteners omitted below a size | Full parts, instanced fasteners | Full parts, engine micro-detail |
| Covering | Opaque toggle or dithered | Blended with depth pre-pass | Blended, refraction off unless ray tracing is on |
| Highlight | Colour tint | Outline | Outline and ghosting |
| Liquid | Low | Medium | High |
| Gas flow | Arrows | Ribbons | Particles |
| Loading | One assembly at a time | Visible assemblies | All |

Initial settings come from the existing hardware recommendation. Saved overrides are preserved.

## Blender work

All work runs on copies. The delivered files are immutable ([Blender rules](../../.agents/skills/openrc-blender/SKILL.md)). One evaluated inspection of a single airframe file peaked at 7.4 GB of memory, on a development VM with 9 GB; heavy steps need a larger host ([hosts](../tools/test-hosts.md)).

1. **Part identity.** Give every exported part a stable ASCII ID, assembly, system and section. Remove history, tool, studio and non-render collections from the export set (the master keeps about 30 archive and tooling collections).
2. **Explode data.** Keep the engine's authored vectors. Author assembly-level vectors for the airframe; generate part-level vectors from seat normals and fastener axes, then review by eye.
3. **Build order.** Record step, chapter and fasteners as custom properties. Start from the two bench scenes and their actions.
4. **Cutaways.** Bake the engine and carburettor cuts with capped faces as separate meshes. Do not ship booleans.
5. **Mechanism landmarks.** Empties at crank axis, pins, rod ends, piston pin, port edges, diaphragm centres, needle seats, servo pivots, horn points, hinge lines, wheel axles, retract pivots.
6. **Fluid volumes.** Closed inner tank volume, line centre paths with diameters, crankcase, transfer and cylinder volumes for the flow paths.
7. **New small parts.** Flame front, spark, fuel droplets, flow arrows, leader-line anchors.
8. **Reduction per tier.** Planar decimation of flat wood, bevel and thread detail baked to normal maps, instanced fasteners. The same rules as the [flight asset](mega-stick.md#geometry-and-materials).
9. **Materials.** Bake the procedural materials to a small atlas set shared with the flight asset.
10. **Export and verify.** One command per family writes all GLBs and the pack. A verifier checks names, pivots, counts, instance transforms and pack references and fails on a missing node.

## Delivery sequence

| Step | Output | Exit |
| --- | --- | --- |
| XPL-00 | This plan, owner decisions recorded | Name, entry point, first slice and scope agreed |
| XPL-01 | Research record: engine and carburettor facts with sources (bore, stroke, rod length, port and ignition timing, WJ-71 circuit), which sim laws expose mixture, crank phase and feed state, and what stays illustrative | Each lab effect classified Simulated or Illustrative with a source. **Gate for XPL-06, XPL-07 and XPL-11** |
| XPL-02 | `openrc-exploration v1` schema, loader, validator test, hand-written miniature pack for a test cube assembly | Invalid packs are refused with a path and message |
| XPL-03 | Stage and screen: isolated viewport, integer tick clock, camera, screen-stack entry from the Hangar, debug-bridge commands | A paused flight's checkpoint and the global `sim_clock` are identical before and after opening and closing; no global shader parameter is written; focus and input rules pass on mouse, gamepad and transmitter |
| XPL-04a | GDScript reference: explode layout and picking over part bounds | Same transforms for the same tick on every run; measured cost at 2,000 parts on the low-end host recorded |
| XPL-04b | Native batch for layout and picking in a new module under `app/native/`, built and packaged with the existing native toolchain on Linux, Windows and macOS | Transforms equal to the reference within 1e-6 m; hover answer under 1 ms and no dropped frame at 2,000 parts on the low-end host; fallback to the reference exercised |
| XPL-05 | **First slice: the engine.** GP123 pack and GLBs from the standalone file; free exploration, exploded view, part cards | Every pack part resolves to a node and a card; the exploded and assembled captures at 1080p match their references on the reference hosts; frame cost recorded per preset |
| XPL-06 | Engine and ignition labs | Piston position matches the delivered crank action within tolerance at every sampled angle; cycle phases labelled |
| XPL-07 | Carburettor lab | Controls move the correct parts; mixture readout follows the classification from XPL-01 |
| XPL-08 | Controls lab on the Ugly Stick and Mega Stick, consuming the solver from MGS-07 | Lab poses equal the flight presenter's poses for the same hinge angles on both aircraft |
| XPL-09 | Airframe pack: parts, assemblies, explode data, bookmarks; per-assembly streaming | Whole aircraft explodes and reassembles on all presets |
| XPL-10 | Assembly film with chapters and camera shots | Scrub to any tick gives the same image; reduced-motion path works |
| XPL-11 | Fuel lab on the liquid component from MGS-09; Medium and High liquid tiers | Volume conserved within 1 % over a tilt sweep; clunk uncovers at the attitude the tank table predicts |
| XPL-12 | Structure, landing-gear and radio labs, one reviewable change each | Per lab: every control reaches its end states through the debug bridge and the end-state captures match their references |
| XPL-13 | Game layer: Build it, Find the fault, questions, collection | Progress survives restart; faults map to failure-mode IDs |
| XPL-14 | Fallback pack for imported aircraft and the procedural Stik | A test opens every catalog airplane: each either shows at least its sections exploded or returns a named refusal with no partial stage left behind |
| XPL-15 | Performance and memory qualification per preset and host; package size report | Budgets below met or revised with evidence |
| XPL-16 | Decision to expose: labels, limits text, translations, release notes | Owner acceptance |

Each row lands as its own reviewable change; the labs and game modes in XPL-12 and XPL-13 land one at a time.

XPL-05 to XPL-07 form the recommended vertical slice. The engine file is complete, small (231 objects, 0.92 M triangles before reduction) and already carries explode vectors, cut controls and a crank action, so it proves the stage, pack, native module and two labs before the 2,000-part airframe is prepared.

## Budgets (provisional)

These are starting targets with their reasons. They are not accepted limits until XPL-15 measures them on real hardware at 1920×1080 first.

| Item | Target | Reason |
| --- | --- | --- |
| Draw calls at rest | Under 150 | The Corsair study measured 15 to 22 ms per frame for 5,616 separate objects and about 1 ms after merging into 97 meshes; draw calls, not triangles, set the cost ([F4U-18](../research/f4u-corsair/F4U-18/README.md)) |
| Individually drawn parts while moving | Only the moving set; instanced fasteners | Same |
| Triangles, High | Up to 2.5 M airframe, 0.5 M engine | Master is 4.7 to 5.5 M visible; about 1.2 M of that is covering film tessellation and most small parts carry bevel and thread detail that bakes to normal maps |
| Triangles, Low | Under 400 k | Comparable to the heaviest flight assets in the fleet |
| Texture memory | Under 512 MB High, under 128 MB Low | The master packs 219 MB of images at irregular sizes; atlases and compression replace them |
| Open time | Under 3 s to first image on the reference desktop; assemblies stream after | The mode must feel instant from the Hangar |
| Idle cost | Zero redraws when nothing moves | `UPDATE_ONCE` pattern |

## Verification

- **Data.** Schema test, pack-to-GLB reference test, identity hash against the model manifest.
- **Determinism.** Explode layout, assembly timeline and each lab's kinematics checked at fixed ticks in headless tests through the [test pool](../../tools/testqueue/README.md#mcp-checked-batches).
- **Mechanisms.** Closure error over full travel; slider-crank against the delivered action; volume conservation of the liquid plane.
- **Isolation.** A test opens the mode during a paused flight and proves the flight checkpoint is byte-identical afterwards.
- **UI.** Screen-stack membership, focus return, Esc/Back, gamepad and transmitter rules through the [debug bridge](../../.agents/skills/openrc-debug/SKILL.md).
- **Rendering.** Captures at 1920×1080 on each preset; then higher resolutions; 1280×720 last. No shader reads `TIME` (existing guard).
- **Performance.** Frame cost, draw calls, memory and VRAM per preset on the low-end integrated-GPU host, the mid-range host, the RTX desktop and Apple Silicon at native Retina pixels. Each result qualifies only its configuration.
- **Claims.** Software checks, content accuracy and player comprehension are separate. Content accuracy needs the sourced facts from XPL-01; comprehension needs people.

## Risks

| Risk | Mitigation |
| --- | --- |
| Content effort: 2,000 parts need IDs, names, order and vectors | Generate from collections and custom properties, review by assembly; ship the engine slice first |
| Transparent covering over dense structure sorts badly and is expensive | Dithered covering on Low; depth pre-pass on Medium and High; a covering-off toggle always available |
| Memory on low-end machines | Streaming per assembly; Low preset merges and omits small fasteners |
| Teaching something wrong | Fidelity classes, sourced facts in XPL-01, limits text in the pack |
| Third-party names and marks in the model (engine, carburettor, servo and kit brands, some skins) | Rights review before exposure; generic labels until cleared ([MGS-D5](mega-stick.md#owner-decisions)) |
| Package size | Report pack and GLB bytes per aircraft; exploration assets can ship as an optional download if the installer budget needs it |
| Scope creep into a second simulator | Labs reuse existing laws or stay illustrative; no new physics is written for the mode alone |

## Owner decisions

| ID | Decision | Recommendation |
| --- | --- | --- |
| XPL-D1 | Mode name | "Anatomy" in English; keep "Workshop" for the editor |
| XPL-D2 | Entry point | Hangar aircraft detail first; Home rail later |
| XPL-D3 | First slice | The engine and carburettor (XPL-05 to XPL-07). A smaller alternative is an engine and controls inspector inside the existing Workshop viewport with the authored explode vectors and the crank action baked to tracks; it costs less but does not build the pack, stage and streaming the airframe needs |
| XPL-D4 | Which variant carries the airframe pack first | The same variant the flight plan ships first |
| XPL-D5 | Rewards | Collection and badges only; nothing that changes flight or economy |
| XPL-D6 | Ship inside the main package or as an optional download | Decide from the XPL-15 size report |
| XPL-D7 | Use real brand and part numbers on cards | Only after rights review; otherwise generic names |
