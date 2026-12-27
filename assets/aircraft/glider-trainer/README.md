# SG-02B · Engineering glider trainer

This is an internal, unpowered 1.8 m RC trainer. The [source geometry](geometry.json) contains original OpenRC design estimates shared with the [aircraft generator](../../../research/glider-soaring/build_trainer.py). The [Blender builder](build.py) adds the visual section profiles, pod and boom stations, fixed canopy and finish. All geometry, rigging and paint were authored here under the [repository license](../../../LICENSE). The delivered aircraft archive had no matching unpowered trainer. No vendor marks, third-party models, images or fonts are used.

## Reproduce and inspect

Use Blender 5.2.6 LTS (Linux build `7ff2de0bb2c1` tested). Start in the repository root. The editable file opens with one `EXPORT_aircraft` collection. Keep it with the working evidence. The Python generator and geometry sheet are the versioned master. Promote the GLB and measured JSON together after review.

```sh
asset=assets/aircraft/glider-trainer
out=$(mktemp -d)
blender -b -t 3 --factory-startup --python-exit-code 1 --python "$asset/build.py" -- "$out"
cmp "$out/trainer.glb" "app/$asset/trainer.glb"
cmp "$out/model-geometry.json" "app/data/aircraft/glider/model-geometry.json"
python3 research/glider-soaring/build_trainer.py --check
python3 tools/godot/run_checked.py --timeout 60 --require-text 'GLIDER GLB PASS' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/$asset/check_import.gd"
```

The [verifier](verify.py) imports the export into a fresh scene. It checks rigid transforms, closed outward geometry after welding, connectivity of the fixed assembly, all twelve landmarks, four hinge axes, and seventeen travel samples plus return to neutral. Moving blades have intentional hinge gaps. Both elevator halves are also tested against neutral and both rudder limits at every sample. These samples cannot exclude interference between samples.

The [Godot check](check_import.gd) verifies source and output hashes, then builds two independent instances via the [Home and lesson adapter](../../../app/vehicles/glider/glider_visual.gd). It checks section extras, vertex colour, mesh counts, hinge offsets and axes, both motion signs and neutral return. Run it from an imported working tree. The Blender authoring files stay outside the game.

## Model contract and receipt

- The wing root leading edge is the centreline datum. Map metres from aft/right/up to Blender right/negative aft/up. GLB coordinates are right/up/aft with the nose toward −Z. Both render datum offsets are zero. The root `Trainer` has identity transform. The adapter owns the public wrappers.
- [Measured geometry](../../../app/data/aircraft/glider/model-geometry.json) contains the source and output SHA-256 values, parent names, local rest poses, motion signs and geometric travel. Apply local +X rotations from rest. Ailerons use ±16° and the elevator uses ±20°, with negative local rotation for trailing edge up. The rudder uses ±28° and positive rotation for trailing edge right. No gear, rotor, brakes, tow attachment or animated release is installed.
- Span is 1.800 m and length is 1.140 m. The check allows 0.01 mm on the span, endpoints and lowest support plane, and 1.1 mm to the nearest vertex at each landmark. The four runner corners match within 0.001 mm. The largest nearest-vertex deviation is 1 mm at the centre of the nose cap. These are software tolerances on the design, with no physical accuracy claim.
- The single default finish uses `COLOR_0` on the Satin and Smoked materials, with a shared UV0 atlas and no image textures. Orange tips, a light upper surface and dark underside with white bars aid attitude recognition. The canopy is opaque.
- The internal budget is 15,000 triangles and 18 primitives for one mesh tier. For context the existing powered Mega Stick Glider GLB has 92,176 triangles and 18 primitives. The new [GLB](../../../app/assets/aircraft/glider-trainer/trainer.glb) has 10,336 triangles, 16 primitives and 494,520 bytes. Blender 5.2.6 produced identical GLB and measurement bytes on two clean runs. Pinned Godot 4.8 beta 2 passed the headless import check.
- Home and the lessons share the imported GLB. Performance and LOD evidence, in-flight visibility, landing, Workshop and package checks remain subject to the [integration gates](../../../docs/plans/glider-soaring/09-blender-modeling.md). Blender renders do not establish those results.
