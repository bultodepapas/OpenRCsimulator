# Toy fireworks

Build the removable display set from the repository root with Blender 5.2.2.

```sh
blender -b -Y --factory-startup --python-exit-code 1 --python tools/toy_fireworks/build.py -- app/assets/toy_fireworks/show.glb
```

The full-size meshes use visual estimates for the [2.778 m Corsair](../../assets/aircraft/f4u-corsair-250/README.md). The bomb is 260 mm long with an 86 mm rounded body. The rocket is 300 mm long with a 46 mm nose section. Both have four swept fins with rounded edges and racing stripes. The mounting radii remain 37 mm and 18 mm respectively. Each centreline sits nominally 32 mm plus its mounting radius below the wing.

The [Blender generator](build.py) draws each grin, eye and cheek mark in `artwork()`. Edit the outlines in nose-to-tail coordinates from 0 to 100. The vertical coordinate wraps around the body. The generator cuts the outlines into both sides of the shell, assigns the top layer's colour at each triangle and restores smooth body normals. The toys, brackets and three rack meshes share one vertex-colour material. After reimport, the generator checks dimensions, face orientation, closed meshes, colours on both sides and contact with the shoes.

The [runtime](../../app/render/toy_fireworks.gd) animates the display at the [seat positions](../../app/app_state/firework_choice.gd). The aircraft delivery stays clean.

## Paints

The [Home picker](../../docs/FIRST-LAUNCH.md#toy-fireworks) uses the same meshes as the mounted and released toys. `show.glb` supplies the original pair and all hardware. Rebuild the other pairs with Blender 5.3 from the repository root.

```sh
for skin in field classic sunset cat fallout nova; do
  blender -b -Y --factory-startup --python-exit-code 1 --python tools/toy_fireworks/build.py -- "app/assets/toy_fireworks/$skin.glb" "$skin" || exit 1
done
```

[Finishes](finishes.py) owns the original artwork, palettes and surface settings. Each file contains only `Bomb` and `Rocket`. The generator reuses the stock profiles, cuts the new artwork into both flanks and checks the colours after export. All quality levels share the same opaque vertex colours without texture maps. Keep the import settings aligned with `show.glb`, including disabled mesh compression and automatic LOD generation. Register the file stem and translated name in [FireworkChoice](../../app/app_state/firework_choice.gd). Run the [fireworks test](../../app/tests/test_toy_fireworks.gd) to check the picker, bounds, mounts, saves and release.

## Mount fit

The [fit table](../../app/app_state/firework_choice.gd) is keyed by the [catalog’s visual families](../../app/app_state/aircraft_catalog.gd). Airplanes with the same geometry can share a fit. Saved loads still belong to the individual vehicle ID. Mounts attach to the model root on rigid wings and to the moving panels on the Corsair. A missing fit disables the option.

Each airplane entry gives the toy scale and three right-wing origins in millimetres, ordered from the bomb to the two rockets. The left wing mirrors X. Measure the fixed underside in the model’s neutral pose, with positive X right, Y up and Z aft. Allow for deployed gear, propeller arcs and the swept area of moving surfaces. Use the lower wing on a biplane and the visible film on Mega Sticks. The full-size shoes reach 73 mm above the bomb origin and 54 mm above the rocket origin. Aim for 4 mm of overlap before scaling. The Corsair retains its individual corrections for the curved panels.

The HX-700 helicopter and RC blimp carry the same shoes on a removable crossbar above the skids or across the gondola. The rack origin is the centreline at the height of the flat mounting pads, in model millimetres. The three positive spans locate the shoes. The runtime reads their actual mesh heights and seats each 2 mm into the bar. The helicopter scales the tapered rail along X to put its nominal 430 mm station at the last loaded shoe. The blimp has a 57 mm drop at the centre to pass below the cabin windows. Its short and long rails share that centre profile. Only the outer sections change when the pilot selects bombs alone. Keep the rail clear of rotors and the toys above the lowest landing contact.

A new visual family needs a measured fit and a [mount test](../../app/tests/test_firework_mounts.gd) that recognises its fixed panels. That test measures the centre and four corners of each shoe against the actual wing, with 0.2–8 mm of visual overlap. It also checks the toy bodies and fins for intersections with the fixed wing, then checks release size and velocity on a scaled model. The default checks all airplane families, the HX-700 and the three distinct blimp meshes. For both rack lengths it checks attachment, shoe seating, body and fin clearance, ground clearance and the blimp window line. Add `--all-paints` to include the other Corsair paint meshes.

```sh
python3 tools/godot/run_checked.py --timeout 130 --require-text 'Firework mounts: 0 failed' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://tests/test_firework_mounts.gd -- --all-paints
```

## Sound

Run `python3 tools/toy_fireworks/sounds.py` from the repository root to rebuild the whistle, rocket whoosh and paper pop in `app/assets/toy_fireworks/`. These original 32 kHz mono WAV files use a fixed noise seed. Godot imports the cues for spatial playback.

## Effects

The flight clock drives two shared quad meshes per quality level. The [exhaust shader](../../app/render/toy_exhaust.gdshader) uses 48 smoke puffs on Standard and 96 on High, plus 12 flame sprites. At terrain, water or scenery contact, emission stops and the last smoke fades for up to 0.48 seconds. The [confetti shader](../../app/render/toy_confetti.gdshader) animates 128 or 256 pieces per impact for 2.8 seconds. The model and rack scales carry through to the released mesh, contact radius, flame and smoke. Each rack slot has a distinct, repeatable pattern. Changing density swaps the shared buffers and preserves the original animation clock. The CPU only tracks the toys and their contacts.
