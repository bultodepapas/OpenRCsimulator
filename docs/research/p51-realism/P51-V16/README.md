# P51-V16: Blender-built P-51D

2026-12-25 · Revision 3 · **Status: implemented and verified in software. Pilot review and real-GPU frame time are open.**

- The visible P-51D now comes from a [Blender generator](../../../../assets/aircraft/p51d-mustang-120/blender/README.md) based on factory drawings, manuals and photographs.
- Flight behavior is unchanged: `geometry.json`, the aircraft data, the hinges and the gear pivots were not edited.
- Revision 2 compared the model with factory drawings and walkaround photographs part by part, and corrected the nose, propeller, landing gear and tail.
- Revision 3 smoothed the whole skin and rebuilt the canopy, windscreen, wing-root fillet and dorsal fin.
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

## Files that depend on the shape

| Output | Result |
| --- | --- |
| `p51d_visual.glb` | 89 objects, 195,015 triangles |
| Complete flown aircraft | 203,014 triangles, up from 52,325. The Ugly Stik has 176,364 and the Avanti 146,652 |
| Parked P-51D | Low 2,800, Medium 13,996 and High 31,210 triangles; High metal finish 36,557 |
| Whole parked fleet | 39,045 of 40,000 (Low), 290,893 of 300,000 (Medium), 579,432 of 620,000 (High) |
| Skin kit ZIP | 4.08 MB, up from 1.35 MB |

The collision boxes of the parked aircraft are inputs to replays, so they were kept as they were.

## Defects found on the way

- **Faces turned inward.** The canopy glass and several frames showed only their backs, which the game does not draw. The generator now checks every patch from outside.
- **Parts lost in the parked fleet.** `SurfaceTool.append_from()` drops a surface without indices when it follows one that has them. [fleet.gd](../../../../app/scenery/fleet.gd) now adds indices first. Before the fix the P-51 lost 5,874 triangles, the Turbo Lumber 12,879 and the Extra 300S 32. No aircraft in the fleet loses any now.
- **Low-detail P-51 without its shape.** The triangle budget went to seals and small frames. The reducer can now drop parts that cover few pixels, and it keeps everything that touches the ground.

## Verification

Godot 4.8-beta2 on Linux. The 48 tests ran in an isolated copy of the project. After the change was applied, a short set was repeated in the main checkout.

| Check | Result |
| --- | --- |
| `verify_p51.gd` | 220 of 220 |
| `verify_p51_clearance.gd` (hinges, gear and doors in motion) | 72 of 72 |
| `test_club_pits.gd` (parked fleet and its triangle limits) | Pass |
| `test_skin_fleet.gd` | 1,054 of 1,054 |
| `test_vehicle_paint.gd` | 2,758 of 2,758 |
| All 48 tests that load the P-51 | Pass |
| Rendered in OpenGL and in Vulkan Forward+, both in software | No shader errors |

`verify_p51.gd` had 251 checks before. The checks that read the old cylinders and wheel spokes were replaced by checks on the new shapes, such as "the stowed door is flush with the wing".

Not checked: frame time on a real GPU, Windows, macOS, and the owner's opinion of the look.

## Open

- Rebuild the parked shells of the Turbo Lumber and the Extra 300S with the fixed code.
- `bake_parked_aircraft.gd --check` already failed for all six aircraft before this step, because their recorded source hashes were old. The P-51 passes now; the other five still need a fresh bake.
- Three sources need the owner: the Aviation CAD TechNotes ordinates (by e-mail), two Sketchfab models (login) and the ordinates thread on ww2aircraft.net.
