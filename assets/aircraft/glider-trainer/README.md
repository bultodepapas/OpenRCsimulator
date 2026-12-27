# SG-02B · Engineering glider trainer

This is an internal, unpowered 1.8 m RC trainer. The [source geometry](geometry.json) contains original OpenRC design estimates shared with the [aircraft generator](../../../research/glider-soaring/build_trainer.py). The [Blender builder](build.py) adds the section profiles, pod, boom, canopy, hardware and finish. All geometry, rigging and paint were authored here under the [repository license](../../../LICENSE). The delivered aircraft archive had no matching unpowered trainer. No vendor marks, third-party models, images or fonts are used.

## Visual references

The [MULTIPLEX EasyGlider 4 gallery](https://shop.multiplex-rc.de/en/rr-easyglider-4-made-by-mpx-p7491/) shows the canopy footprint and the wing and tail outlines in photo 04, the servo installations in 02 and the tip curvature in flight in 20. The [assembly illustrations](https://www.multiplex-rc.de/userdata/filegallery/original/4546_13273-bedienungsanleitung-easyglider-4--de-en-fr-it-es.pdf#page=35) and the FMT photo review (July 2017, pp. 42–48) informed the root and control details. These are visual references only. All measurements below are original design estimates. The trainer retains its own solid glider nose, control layout and livery.

Use the geometry sheet for the flight surfaces and contact points. Allow a visual roll-off in the last 40 mm of each wing and 30 mm of each stabilizer half, keeping the leading-edge landmarks. Use a 250 mm canopy with a maximum width of 64 mm and crown 44 mm above datum. Centre the aileron servo covers at 470 mm either side of the centreline. These details do not change aerodynamic stations or mass properties.

## Reproduce and inspect

Use Blender 5.2.6 LTS (Linux build `7ff2de0bb2c1` tested). Start in the repository root. The editable file opens with one `EXPORT_aircraft` collection. Keep it with the working evidence. The Python generator and geometry sheet are the versioned master. Promote the GLB and measured JSON together after review.

```sh
asset=assets/aircraft/glider-trainer
out=$(mktemp -d)
blender -b -t 3 --factory-startup --python-exit-code 1 --python "$asset/build.py" -- "$out"
cmp "$out/trainer.glb" "app/$asset/trainer.glb"
cmp "$out/model-geometry.json" "app/data/aircraft/glider/model-geometry.json"
python3 research/glider-soaring/build_trainer.py --check
.tools/visual-venv/bin/python tools/skins/build_glider_paint.py --check
.tools/visual-venv/bin/python tools/skins/build_glider_collection.py --check
.tools/visual-venv/bin/python tools/skins/audit_stock_paints.py
python3 tools/godot/run_checked.py --timeout 60 --require-text 'GLIDER GLB PASS' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/$asset/check_import.gd"
```

The [verifier](verify.py) imports the export into a fresh scene. It checks rigid transforms, closed outward geometry after welding, connectivity of the fixed assembly, all twelve landmarks, four hinge axes, and seventeen travel samples plus return to neutral. Moving blades have intentional hinge gaps. Both elevator halves are also tested against neutral and both rudder limits at every sample. These samples cannot exclude interference between samples.

The [Godot check](check_import.gd) verifies source and output hashes, then builds two independent instances via the [Home and lesson adapter](../../../app/vehicles/glider/glider_visual.gd). It checks section extras, vertex colour, mesh counts, navigation lamps, hinge offsets and axes, both motion signs and neutral return. Run it from an imported working tree. The Blender authoring files stay outside the game.

## Paint and navigation lights

In Home, select **Soaring Trainer → Change skin**. The same choice carries into all three lessons.

- **Solar 18** is the factory finish in the GLB. The port wing carries a white 18. The starboard wing and fin carry checks. Gold and white bars against navy identify the underside. The builder samples the markings at rest into `COLOR_0` so they follow the moving controls.
- **Classic Red** adapts the OpenRC [Ugly Stik palette](../../../app/aircraft/ugly_stik_appearance.gd) and [cross motif](../../../app/aircraft/livery.svg) to the trainer. Silver panels carry outlined black crosses above the wings and on the fin. Broad black and ivory bars identify the underside. The colour atlas replaces the factory vertex colours on the satin shell. High uses 2048 px artwork and Medium and Low use 1024 px.

- **Red Squadron 24** takes the checkered nose, yellow bands and asymmetric wing markings from the [P-51D Red Tail](../../../app/assets/vehicle-paints/p51d-mustang-120/red_tail.gdshader). Its fictional squadron number, staggered panels, access covers, rivets and unpainted alloy mask fit the glider.
- **Violet Fracture** uses the [Avanti factory Fractura palette](../avanti-s-a200/source/geometry_blender.json) with fractured violet paint, orange tips, a dark number plate and exposed carbon twill.
- **Golden Tide** pairs ivory birds with vermilion disks and overlapping wave fans. The lower badges sit farther outboard to clear the servo covers and horns.
- **Monarch** has amber cells above and turquoise below, with branching veins and ivory spots following the margins.
- **Alpenglow** wraps a sunset and layered mountain panorama around the wings and fin. Striped turquoise panels identify the underside.

The [collection generator](../../../tools/skins/build_glider_collection.py) draws the five latter designs at 4096 px for High. Medium and Low share 2048 px artwork. The generator paints the pod, saddle, runner, wings, stabilizer and fin in their local rest coordinates, including the blades in their parent surface groups. Each finish uses one colour atlas. The smoked canopy and lights stay independent.

High and Medium use 2048 px normal and roughness maps for the alloy and carbon finishes. The other five use the shared 1024 px film maps for rib impressions, overlap and grain. Low uses each finish's mean roughness and keeps the Red Squadron metal mask. After changing the GLB, run both the [film generator](../../../tools/skins/build_glider_paint.py) and collection generator without `--check`, then reimport in Godot. Use `--only golden_tide` on the collection generator to rebuild one design. Keep quality variants together during the [visual review](../../../tools/skins/README.md#independent-glider-review).

The adapter adds three steady lamps on fixed parts. Red marks the port tip, green the starboard tip and white the tail. The [shared lamp shader](../../../app/render/world/aircraft_lights.gd) responds to exposure. Home frames the physical lamps and excludes the glow. These runtime meshes are outside the GLB budget below.

## Model contract and receipt

- The wing root leading edge is the centreline datum. Map metres from aft/right/up to Blender right/negative aft/up. GLB coordinates are right/up/aft with the nose toward −Z. Both render datum offsets are zero. The root `Trainer` has identity transform. The adapter owns the public wrappers.
- [Measured geometry](../../../app/data/aircraft/glider/model-geometry.json) contains the source and output SHA-256 values, parent names, local rest poses, motion signs and geometric travel. Apply local +X rotations from rest. Ailerons use ±16° and the elevator uses ±20°, with negative local rotation for trailing edge up. The rudder uses ±28° and positive rotation for trailing edge right. No gear, rotor, brakes, tow attachment or animated release is installed.
- Span is 1.800 m and length is 1.140 m. The check allows 0.01 mm on the span, endpoints and lowest support plane, and 1.1 mm to the nearest vertex at each landmark. The four runner corners match within 0.001 mm. The largest nearest-vertex deviation is 1 mm at the centre of the nose cap. These are software tolerances on the design, with no physical accuracy claim.
- The wing saddle carries two fasteners. Each underside servo cover and drive shroud stays on the fixed panel. The horn moves with its aileron. A clearance gap separates them throughout the tested sweep. There is no external pushrod animation. The builder checks contact with the carrier or an attached part before combining each detail into the carrier mesh.
- The internal budget is 15,000 triangles and 18 primitives for one mesh tier. For context the existing powered Mega Stick Glider GLB has 92,176 triangles and 18 primitives. The [trainer GLB](../../../app/assets/aircraft/glider-trainer/trainer.glb) has 14,224 triangles, 17 primitives and 635,152 bytes. Blender 5.2.6 produced identical GLB and measurement bytes on two clean runs. Pinned Godot 4.8 beta 2 passed the headless import check.
- The imported GLB was inspected in Home, paused glide, held hand launch and flying in lift at 1920×1080 on Vulkan Forward+ with an RTX 3060 Ti. All three lessons reported native stage loads. Distance visibility, landing, performance, LOD, Workshop and package checks remain subject to the [integration gates](../../../docs/plans/glider-soaring/09-blender-modeling.md).
