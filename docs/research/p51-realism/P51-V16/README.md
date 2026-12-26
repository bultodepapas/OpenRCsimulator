# P51-V16: Blender-built P-51D

2026-12-25 · Revision 4, frame time measured 2026-12-26 · **Status: implemented and verified in software. Pilot review is open.**

- The visible P-51D now comes from a [Blender generator](../../../../assets/aircraft/p51d-mustang-120/blender/README.md) based on factory drawings, manuals and photographs.
- Flight behavior is unchanged: `geometry.json`, the aircraft data, the hinges and the gear pivots were not edited.
- Revision 2 compared the model with factory drawings and walkaround photographs part by part, and corrected the nose, propeller, landing gear and tail.
- Revision 3 smoothed the whole skin and rebuilt the canopy, windscreen, wing-root fillet and dorsal fin.
- Revision 4 rebuilt the wing, tailplane and all control surfaces with their hinges and linkage, and gave the aircraft six finishes.
- The parked P-51D and the downloadable skin kit were rebuilt from the new shape.
- A shared defect in the parked fleet was found and fixed in the code. The Turbo Lumber still needs its parked shell rebuilt.

Prefix: P51-V16. [P-51 guide](../../../P51-PLAN.md) · [Previous visual step](../P51-V15/README.md)

## What changed on the aircraft

![Before on the left, after on the right: whole aircraft, nose, canopy and landing gear](before-after.jpg)

| Area | Now |
| --- | --- |
| Fuselage and cowl | Sections fitted to the North American lines, with chin intake, exhaust slots and wing-root fillets |
| Radiator housing | Open mouth with a gutter under the wing, oil-cooler splitter and exit doors |
| Canopy | Bubble hood with a visible reflection, framed windscreen and rails |
| Cockpit | Instrument panel, gunsight, seat armor and pilot |
| Landing gear | Shaped tires, hubs, fork and links; wheel wells with walls and ribs |
| Gear doors | Cut from the closed skin, so they close flush |
| Propeller | Cuffed blades with yellow tips, stencils and maker's plates, set into the spinner |

The drawn radiator housing is about 8 mm shallower than the stations in `geometry.json`, because the factory lines differ from the three-view. The check in `verify_p51.gd` now allows 10 mm.

## Revision 2: comparison with drawings and photographs

The side view of the model was laid over drawing S100 (cowl) at the same scale. The cowl outline already matched; the parts below did not.

| Part | Difference found | Source | Now |
| --- | --- | --- | --- |
| Spinner | Too round, with a step at the cowl | S56 | Drawn meridian, shell joint, nose plug and gap to the cowl |
| Blades | Too narrow at the root and tip | Photographs | Nearly constant chord, cuff cut parallel to the spinner |
| Exhausts | Slot too tall, stacks about 1.5 times too thick | S100 | Slot along the thrust line, recessed fairing, slimmer stacks |
| Chin intake | Lip level with the cowl front | S100 | Lip 1.95 in further aft, dark duct |
| Filter plate | About half the drawn size, not tilted | S100 | 14 × 6.4 in, tilted down to the rear |
| Red nose band | Reached the exhaust slot | S100 | Ends at the first cowl joint |
| Cowl joints | Few lines, no fasteners | S100, photographs | Traced joints with rows of slotted Dzus fasteners |
| Tail wheel | Fork on both sides, vertical leg | R24, photographs | One arm on the left, 36 degrees aft |
| Main wheels | Small round holes | Photographs | Ten large openings outside, ten small ones and the brake housing inside |
| Landing light | Fixed to the left leg | Photographs | Swings down from the rear edge of the left strut slot, after the legs |
| Rudder | No balance arm or tab outline | Photographs | Balance arm set into the fin; tab gaps and actuator rod |
| Hood | No visible edge at the rear | R185, photographs | Dark gap around the skirt |

The maker's plate on the blades has no lettering, because the Hamilton Standard emblem is a trademark. The tail axle stays at the position in `geometry.json`, which matches the static height on R24. Photographs of lightly loaded aircraft show more of the leg.

## Revision 3: smooth surfaces and canopy

The model was rendered in Blender with a striped surrounding. The stripes bend or break wherever a surface is not smooth, so they show faults that a normal picture hides. The same views were compared with factory drawings and photographs.

![Striped reflections before Revision 3 on the left, after on the right](reflections.jpg)

| Part | Fault found | Source | Now |
| --- | --- | --- | --- |
| Fuselage skin | Ripples under the windscreen and a step at the radiator housing | Lines plan | One smooth surface through all drawn sections. It stays within 1.0 mm RMS and 5.7 mm at most, full size |
| Reflections | Followed the triangles left by the cut-outs | Blender audit | Each corner carries the exact direction of the smooth surface |
| Hood | Too narrow at the rear: 9.2 in half-width where the drawing gives 11.0 in | R185 | Drawn widths, and a metal collar behind the glass |
| Windscreen | Flat side panes and a separate base | Photographs | Round-cornered side panes, slimmer posts and one curved base in the anti-glare paint |
| Glass | Dull tint without edge reflections | Photographs | Clear, with a sky reflection that grows toward the edges |
| Hood slot | Missing | R166 | Slot in the spine behind the hood |
| Wing-root fillet | Too short and too narrow | North American fillet drawings | 0.11 m wide at the front, 0.26 m at the trailing edge, with a point about 0.5 m behind it |
| Dorsal fin | Ended in a step of 20 mm (full size) against the fin | Photographs | Eases onto the fin without a step |

The windscreen base now belongs to the `anti_glare` node, so a livery colors it together with the nose. For that reason the bare-metal paint slot no longer lists the windscreen frame.

The rudder clears the fuselage by 0.8 mm at 45 degrees, but the clearance check first reported a contact. Its single test ray had slipped past the open edge of the rudder cut. [extra_clearance.gd](../../../../app/aircraft/extra_clearance.gd) now asks three directions before it calls a point buried.

Two small faults remain. The crease where the wing meets the belly shows slightly on the inner gear doors, and a hairline is visible at the front of the radiator housing.

## Revision 4: control surfaces and linkage

The flaps, ailerons, elevators and rudder were simple wedges with open, brightly lit slots. The outer wing and the tailplane were still built in code. The generator now draws all of them.

![Flaps, ailerons, elevator and rudder deflected, before on the left, after on the right](control-surfaces.jpg)

| Part | Now | Source |
| --- | --- | --- |
| Hinge joints | A round nose turns inside a cove with a gap of about 1 mm. Seals close the view through the wing | Manuals, photographs |
| Flaps | Meet the ailerons at span 0.821 m, as drawn. The bare wing strip between them is gone | AN 01-60-3 |
| Ailerons | Trim tab let into the trailing edge | AN 01-60-3, AN 01-60JE-2 |
| Tailplane and elevators | New outline, balance in a cut-out of the fixed surface, trim tabs | Drawing 73-21001 |
| Rudder | Fabric over ribs, balance arm, trim tab with its slot | NACA RM L6J25, photographs |
| Linkage | Servo covers, horns, pushrods and rudder cables. They follow each surface | Manual of the CARF 1:4.3 kit, pages 17 to 22; sizes estimated |

[p51d_linkage.gd](../../../../app/aircraft/p51d_linkage.gd) poses each pushrod, servo arm and cable from the angle of its hinge. The rods keep their length, and no simulation value is written.

The clearance check found that the lowered flap touched the wing at both ends. There were two causes. The game turns the flap about a level axis, but the generator had drawn the joint about a slightly inclined one. The hinge also sweeps forward, so a lowered flap slides sideways by up to 2 mm. The joint and the ends of the flap now allow for both.

## Revision 4: finishes

The two old finishes were rendered from 18 directions and compared with the best skins in the game, factory instructions and photographs. These were the main faults:

| Fault | Now |
| --- | --- |
| Factory was plain metal in invented red and yellow, without markings | The delivered aircraft 44-13256 from the pilot's manual: stars, serial, stencils, silver-painted wing |
| The metal was one flat tone | Each plate has its own tone and polish, with relief at joints and rivets |
| Radiolink's logo and stripes were cut at joints | All parts are painted in one frame, so artwork crosses hinges, fillets and doors |
| Trim tabs, rudder, spinner and tips were flat blocks of color or bare gray | They use the same skin and take part in every livery |
| The top and the belly looked alike in the air | Yellow Nose, Sunburst Racer and Radiolink are different above and below. On the other three only the stars differ |
| High, Medium and Low were identical | Low drops rivets, relief, stains and small stencils. Large markings stay |

![Factory, Yellow Nose and Red Tail above; Iwo Jima, Sunburst Racer and Radiolink Red Arc below](finishes.jpg)

| Finish | Basis |
| --- | --- |
| Factory | 44-13256, photograph in the pilot's manual AN 01-60JE-1 |
| Yellow Nose | 44-13926, 375th Fighter Squadron, July 1944, U.S. Air Force photograph. The colors come from secondary sources |
| Red Tail | In the manner of the 332nd Fighter Group. The number and serial are invented |
| Iwo Jima | In the manner of the 45th Fighter Squadron. The number and serial are invented |
| Sunburst Racer | Original design |
| Radiolink Red Arc | Rebuilt with the same ID. It has one logo on each flank and on each wing face, with smooth edges |

The old rules painted whole nodes in one color. They were removed, so a livery is now a single shader. The [skin toolkit](../../../../tools/skins/README.md#p-51d-finishes) explains how to add one.

## Files that depend on the shape

| Output | Result |
| --- | --- |
| `p51d_visual.glb` | 122 objects, 222,291 triangles |
| Complete flown aircraft | 222,290 triangles, up from 52,325 before V16 and 203,014 in Revision 3. The Ugly Stik has 176,364 |
| Parked P-51D | Low 2,794, Medium 13,997 and High 34,077 triangles; the metal finish has 40,013 in 12 surfaces, up from 7 |
| Whole parked fleet | 39,039 of 40,000 (Low), 297,805 of 300,000 (Medium), 582,888 of 620,000 (High) |
| Skin kit ZIP | 4.61 MB, up from 1.35 MB before V16 |

The collision boxes of the parked aircraft are inputs to replays, so they were kept as they were.

## Defects found on the way

- **Faces turned inward.** The canopy glass and several frames showed only their backs, which the game does not draw. The generator now checks every patch from outside.
- **Parts lost in the parked fleet.** `SurfaceTool.append_from()` drops a surface without indices when it follows one that has them. [fleet.gd](../../../../app/scenery/fleet.gd) now adds indices first. Before the fix the P-51 lost 5,874 triangles, the Turbo Lumber 12,879 and the Extra 300S 32. No aircraft in the fleet loses any now.
- **Liveries in the parked fleet.** Merged meshes lost the place that the new skins need. [fleet.gd](../../../../app/scenery/fleet.gd) now carries it.
- **Player sheets.** The first version of the new shader failed to compile when a player's sheet was transparent, because a comment quoted text that the paint adapter replaces. `verify_p51.gd` now guards that text.
- **Low-detail P-51 without its shape.** The triangle budget went to seals and small frames. The reducer can now drop parts that cover few pixels, and it keeps everything that touches the ground.

## Verification

Godot 4.8-beta2 on Linux, Revision 4. The tests ran in an isolated copy of the project. After the change was applied, a short set was repeated in the main checkout.

| Check | Result |
| --- | --- |
| `verify_p51.gd` | 247 of 247 |
| `verify_p51_clearance.gd` (hinges, gear and doors in motion) | 72 of 72 |
| `test_club_pits.gd` (parked fleet and its triangle limits) | Pass |
| `test_skin_fleet.gd` | 1,074 of 1,074 |
| `test_vehicle_paint.gd` | 2,775 of 2,775 |
| `test_aircraft_customization.gd` | 264 of 264 |
| 165 tests that touch the P-51, paints or the parked fleet | 164 pass; `test_shaft_publication` fails 1 of its 154 checks ("fixture manifest or source identity differs"), and fails the same way without this revision |
| All six finishes in Vulkan Forward+ and in OpenGL, High and Low, in software | No shader errors, same colors |
| All six finishes at 40 m | Direction and attitude can be read |

`verify_p51.gd` had 251 checks before V16. Checks that read the old code-built shapes now measure the drawn meshes. Three expectations changed with the design: the elevator balance follows drawing 73-21001, the flap's hinge line is compared instead of its nose, and the fuselage may be 60 % metallic instead of 70 %.

Not checked: Windows, macOS, and the owner's opinion of the look.

## Frame time

Uranio, RTX 3060 Ti, 1920×1080, Scene detail High, 2× MSAA, live flight from the chase view, warm runs with nothing else on the machine. Temperature was not recorded.

| Renderer and model | FPS | Median ms | p95 ms | Draw calls |
| --- | ---: | ---: | ---: | ---: |
| Forward+, before V16 | 93 | 11.5 | 13.2 | 951 |
| Forward+, V16 | 83 | 12.0 | 16.1 | 1,361 |
| Forward+, V16 without shadows from its small flush parts | 91 | 11.7 | 12.8 | 976 |
| Compatibility, before V16 | 66 | | | 807 |
| Compatibility, V16 | 59 to 64 | | | 1,115 |

The extra cost was the shadow passes, which repeat every separate part. [aircraft_detail.gd](../../../../app/render/aircraft_detail.gd) now switches off the shadows of the P-51's flush parts, such as fittings, exhaust stubs and fillets, when a flight starts. Home keeps them. `test_aircraft_detail.gd` checks that the fuselage, wings, tail, pilot and canopy frame still cast. Merging the small parts into larger meshes saved draw calls but no time, so they stay separate.

The third row used the same list of parts through a test switch. The final code has not been timed again, because the host went offline.

The P-51 still needs about 4 ms more per frame than the Ugly Stik (146 FPS) and the jet (138 to 141 FPS). That gap existed before V16 and is not drawing or the physics backend, which is native. Its cause is open.

## Open

- The Medium parked fleet has 2,195 triangles left. The next larger parked aircraft needs a smaller P-51D or a new limit.
- Rebuild the parked shells of the Turbo Lumber and the Extra 300S with the fixed code.
- `bake_parked_aircraft.gd --check` already failed for all six aircraft before this step, because their recorded source hashes were old. The P-51 passes now; the other five still need a fresh bake.
- Find the 4 ms per frame that the P-51 spends outside drawing and physics.
- Three sources need the owner: the Aviation CAD TechNotes ordinates (by e-mail), two Sketchfab models (login) and the ordinates thread on ww2aircraft.net.
