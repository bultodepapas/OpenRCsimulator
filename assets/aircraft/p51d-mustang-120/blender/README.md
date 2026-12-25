# P-51D Blender generator (P51-V16)

These scripts build the visible P-51D: fuselage, cowl, radiator housing, canopy, cockpit, pilot, wing with its wheel wells, tail, all control surfaces with their linkage, gear, doors, propeller and fittings. They write one file, `app/assets/aircraft/p51d-mustang-120/p51d_visual.glb`.

They do not set flight behavior. Dimensions, hinge lines and gear pivots come from [geometry.json](../geometry.json), and the scripts only read it. The model's [asset guide](../README.md) owns the rest of the pipeline.

## Build

Use Blender 5.2. It needs no add-ons and no network.

```bash
blender -b --factory-startup --python-exit-code 1 \
  --python assets/aircraft/p51d-mustang-120/blender/build.py -- \
  --out app/assets/aircraft/p51d-mustang-120/p51d_visual.glb
```

- `--blend scene.blend` also saves the scene, so you can inspect it.
- `--only mech,body,cabin,wing,ctrl` builds only the named groups. Use it while editing, never for the shipped file.

The last lines print each object and the total: 122 objects and 222,291 triangles. The build stops if a hinge joint has less than 0.5 mm of clearance in its travel.

After a build, follow [After a change of shape](../README.md#after-a-change-of-shape). The manifests, the skin kit and the parked aircraft all depend on this file.

## Files

| File | Contents |
| --- | --- |
| `build.py` | Command line, list of objects and export |
| `p51lib.py` | Mesh tools, smooth curves (`Fair`), frames, the wing and tail formulas shared with the app, and `face_outside()` |
| `shape.py` | Full-size surfaces of the fuselage, dorsal fairing, fin outline and canopy, with their exact normals |
| `parts_body.py` | Fuselage, cowl, intakes, exhausts, radiator housing, fin, rudder and fillets |
| `parts_cabin.py` | Windscreen, sliding hood, cockpit and pilot |
| `parts_wing.py` | Inner wing, wheel wells, gear doors, guns, lights, pitot and mast |
| `parts_ctrl.py` | Outer wing, flaps, ailerons, tailplane, elevators, trim tabs, hinges, horns and pushrods |
| `parts_mech.py` | Spinner, blades, main gear and tail wheel |
| `audit.py` | Fixed views of a saved scene with stripes, clay or polished metal |

## Frames and units

| Frame | Convention |
| --- | --- |
| App and `Mesh` | Metres at 1/4 scale, +X right, +Y up, −Z nose |
| `shape.py`, `parts_body.py`, `parts_cabin.py` | Full-size metres, same axes; `put()` applies the scale 0.249867 |
| Fuselage stations | z = (station − 72.75) × 0.0254, because the wing's 25 % line is station 99 |
| Height | y = 0 is the fuselage reference line |

`p51lib.emit()` converts to Blender's Z-up axes, and the glTF export converts back.

## Rules for editing

- **Name each object after its node.** [p51d_visual.gd](../../../../app/aircraft/p51d_visual.gd) finds parts by node name. Paints, the crash code and the lights use the same names.
- **Write each part in the frame of its node.** A hinged part therefore turns about the app's own hinge.
- **Name materials after the app's slots.** Blender's colors are previews. The app replaces every slot with a project material and reports an unknown name as an error.
- **Draw the gear doors from the closed skin.** `parts_wing.py` cuts each door out of the wing or belly surface and swings it back with the app's axis and angle. This is why the doors close flush.
- **Keep the surfaces smooth.** `Fair` passes a stiff curve near the drawn points, like a draughtsman's batten, and reports how far it stays from them. Do not add a point only to fix one spot: it brings the ripples back.
- **Give large skins their exact normals.** `shade()` replaces the normals after the cut-outs. Without it, reflections follow the triangles that each cut leaves behind.
- **Check smoothness with stripes.** Build with `--blend scene.blend`, then run `blender -b scene.blend --python audit.py -- out stripes`. The bands must run on across joints without corners. The modes `clay` and `metal` show the form and the finish from the same views.
- **Keep `face_outside()` last.** The game does not draw the back of a face. This step sends rays from every patch and turns the patches that can only be seen from behind. Before it existed, the canopy glass was invisible in the game but looked right in Blender.
- **Keep the fixed fuselage ahead of the rudder hinge.** `verify_p51.gd` checks it.
- **Draw each joint about the game's hinge axis.** `Joint` in `parts_ctrl.py` makes the cove and the nose from one axis. That axis is level in the wing's frame, although the camber line is not. The sections alone do not show sideways motion of a swept hinge, so run `verify_p51_clearance.gd` after a change.
- **Keep the pin nodes.** Empty objects mark the ends of each pushrod and cable. [p51d_linkage.gd](../../../../app/aircraft/p51d_linkage.gd) finds them by name.

## Sources

| Part | Source |
| --- | --- |
| Fuselage sides and tail cone | North American lines plan, digitized; the formula matches the drawn half-widths of the aft fuselage within about 1 mm RMS |
| Cowl, exhaust slot, filter plate and chin intake | North American drawing S100 |
| Spinner outline and blade openings | North American drawing S56 |
| Canopy and spine slot | North American drawings R185 and R166 |
| Wing-root fillet | North American fillet drawings, Q491 and plan view |
| Windscreen panes and base, dorsal fin side | Photographs of restored aircraft |
| Tail wheel arm and casting | North American drawing R24 |
| Stations, gear and fittings | AN 01-60JE-2 and AN 01-60JE-4 manuals |
| Rudder and tab | NACA RM L6J25, figure 5 |
| Fin and dorsal fairing, aileron and elevator tabs, joint between flap and aileron | AN 01-60-3 three-view |
| Tailplane, elevators and their balance | North American drawing 73-21001 |
| Servo covers, horns, pushrods and rudder cables | Manual of the CARF 1:4.3 kit, pages 17 to 22; sizes estimated |
| Blade chord and cuffs, wheel hubs, landing light, rudder balance arm and small details | Photographs of restored aircraft |

The files are kept in the ignored folder `references/p51-mustang/`. Its `index.json` records the source, license and hash of each one.

**License limit.** Some references are copyrighted, and the FlightGear model is GPL. They were only measured. Do not copy meshes, textures or drawings from them into this repository.

Known gaps: no reference gives the blade's thickness, the tail-wheel arm from the front, or the aircraft exactly from above or behind. Those shapes are estimates.

**Trademark limit.** The maker's plate on the blades has no lettering. Keep it that way: the original emblem is a trademark.
