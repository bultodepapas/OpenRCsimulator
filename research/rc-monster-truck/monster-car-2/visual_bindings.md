# Monster Car 2 visual adapter

The runtime model uses the supplied `monster_truck_nitro_1.glb` geometry and the supplied `monster_truck_nitro_1.blend` rig. `visual_bake.py` samples the original Blender drivers into a compact transform table. The adapter attaches the shell fittings separately and preserves both source files.

The source files were supplied with this task. The committed GLB and `datos_simulacion_1.json` copies are byte-identical to those supplied under `assets/source-deliveries/monster-car-2/`; see [SOURCE.txt](../../../assets/vehicles/monster-car-2/SOURCE.txt) for the asset provenance record:

| Asset | SHA-256 |
| --- | --- |
| `monster_truck_nitro_1.glb` | `cd894dd4cc365934626d4b4d45c64a22521d0bc89fb9918b07afe546a7910759` |
| `datos_simulacion_1.json` | `510c3c822d4896174e26de930626b8abd6e3b232fd337c3348d7556fdc769ad0` |

No external model or free-download asset was used. The task supplied no separate redistribution license, so this records provenance rather than asserting public licensing terms.

## Coordinates and fit

The GLB uses +X forward, +Y up, and -Z left. `AuthoredCoordinates` applies a +90° rotation around app +Y and subtracts 0.087 m from source height. The visual root remains at the vehicle datum; the activity supplies its current CG offset to the adapter, so ballast changes move the model and its effects consistently.

The baked GLB wheel-node centers at rest are:

| Corner | App X right (m) | App Y up from datum (m) | App Z aft (m) |
| --- | ---: | ---: | ---: |
| FL | -0.199999988 | -0.000133405 | -0.199999988 |
| FR | +0.199999988 | -0.000133398 | -0.199999988 |
| RL | -0.200000003 | -0.000133405 | +0.200000018 |
| RR | +0.200000003 | -0.000133405 | +0.200000018 |

The supplied physics geometry places the tire centers at X/Z = ±0.2 m and 0.0005 m below the datum. The GLB's authored root translation places its wheel nodes 0.367 mm above that target height; lateral and longitudinal centers agree within 0.0001 mm. Maximum three-dimensional center error is 0.367 mm, inside the 1 mm render-fit tolerance.

## Rig and bindings

The bake covers 209 animated mesh/pivot transforms out of 441 GLB mesh nodes. Suspension travel uses 41 samples from -0.044 to +0.036 m at 0.002 m steps. Front wheel, steering, and linkage transforms use the authored suspension/steering driver results on a 41 × 43 grid. The signed inverse steering table maps the physical positive-right steering state to the supplied positive-left Blender control range. This keeps the physical steering limit inside the authored steering envelope.

Wheel roll uses state angles 25–28 around each authored tire axle. Each dogbone and differential output cup receives that corner's signed roll about its local shaft axis, following the Blender delivery's `Control_Avance` drivers. The baked pose supplies plunge and pin alignment. This animation adds no differential torque law. The authored crank pivot and flywheel meshes use the render-only `visual.engine_phase_rad` supplied by the activity. These phases are applied after suspension and steering transforms.

Both center shafts use the same mean of the four unwrapped wheel angles as the transmission bell. The [owner script](../../../assets/source-deliveries/monster-car-2/monster_truck_nitro.py) supplies the 43/13 final drive and opposite local axis signs. Each pair of cups turns with its shaft. The brake disc rotates around the front shaft pivot with its imported offset, while the caliper stays fixed.

Bindings exposed to shared effects and damage code:

- `Body` is `Carroceria_Casco`. The adapter appends `NitroTrim` to the 66 authored meshes in `body_nodes` for shell visibility and grime.
- `Bumper_F` / `Bumper_R`: the authored `Parachoques_Del.001` / `Parachoques_Tras.001` meshes. Godot imports Blender's `.001` suffix with `_001`; the adapter preserves the source alias.
- `FL_WheelMesh`, `FR_WheelMesh`, `RL_WheelMesh`, `RR_WheelMesh`: the four authored `Llanta_*` tire meshes.
- [Lamp groups](../../../app/vehicles/ground/monster_car_2_lights.gd) use the existing lenses and five-light budget. L switches the headlights, K the auxiliary lamps and N the neon. Braking brightens `Calaveras`.
- Exhaust outlet metadata: authored `Escape_Deflector` geometry.
- `damage_basis`: imported GLB local coordinates to vehicle right/up/aft coordinates.

## Inboard suspension

The [Revo 3.3 rocker guide](https://traxxas.com/media/productattach/C-53097-3/2/53097-3-revo33-owners.pdf#page=38), [rocker close-up](https://www.astramodel.cz/fotogalerie/T/traxxas-5309-nitro-revo/800x600/c04.jpg) and [shock cutaway](https://www.astramodel.cz/fotogalerie/T/traxxas-5309-nitro-revo/800x600/c51.jpg) illustrate the arrangement. Dimensions come from the supplied [nitro rig](../../../assets/source-deliveries/monster-car-2/monster_truck_nitro.py). Each pushrod turns a rocker that compresses a longitudinal shock. The spring seats lie 32 mm from the chassis eye and 28 mm from the rocker eye. At rest their separation is 35.5 mm in front and 33 mm at the rear.

[build_suspension.py](build_suspension.py) generates the [coil and fitting meshes](../../../app/assets/vehicles/monster-car-2/nitro_suspension.glb). The [visual adapter](../../../app/vehicles/ground/monster_car_2_model.gd) reads axial stretch from the original spring track. It uses the rigid pose for the mesh and interpolates the coil spacing between the Blender shapes at 60%, 100% and 140% of resting length. Each cross-section keeps its 2.5 mm diameter. The two axles share the fitting meshes. The preload ring, lower retainer and sleeve ride on the barrel, spring cup and pushrod respectively. These changes affect rendering only.

The [visual test](../../../app/tests/test_rcv_nitro_visual.gd) checks the imported spring vertices against both seats at rest and with opposite wheels at the limits of travel. To check the generated GLB, run the following from the repository root. Omit `--check` to rebuild.

```sh
.tools/blender-5.2.2-linux-x64/blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python research/rc-monster-truck/monster-car-2/build_suspension.py -- --check
```

## Wheel ends and steering

The same suspension generator fits the six spoke inserts, hub trim, beadlock rings and steering sleeves. The [Revo wheel](https://www.astramodel.cz/fotogalerie/T/traxxas-5309-nitro-revo/800x600/c05.jpg) and [carrier detail](https://www.astramodel.cz/fotogalerie/T/traxxas-5608-e-revo-10/800x600/56XX_axlecarriers.jpg) informed the finish. The stock 39.8 mm ring face sat inside the tire at the screw circle. The new section seats at 34 mm on the barrel, follows the bead and puts the face at 43.45 mm. The ring and twelve screw heads use the original wheel tracks and paint names. The two steering sleeves follow their tie rods independently of wheel spin.

Each inner boot mounts on the differential cup. In the cup frame, the shaft direction sets the bend plane. The angle between the two axes drives a 0–24° Blender shape around the dogbone pivot, 3.5 mm behind the mouth. The wide end stays fixed while the narrow seal follows the shaft. The visual test checks the deformed seal centre against the shaft at opposite wheel travel limits, steering lock and different wheel rotations.

The original outer drive cups and shaft lengths remain unchanged. Near full front droop and steering lock, one end of a cross-pin can project past the cup mouth while the other stays inside. A longer lip would also need clearance for the angled shaft at compression. The render adapter does not model contact or torque transfer at that joint.

## Shell fittings and Baja 46

[build_trim.py](build_trim.py) models the projector surrounds, lamp guards, hood vents, clips, wipers and twin fans in shell-local millimetres. The [trim mesh](../../../app/assets/vehicles/monster-car-2/nitro_trim.glb) uses three material surfaces. The fittings stay rigid when the body dents. The fans are static scale details. The trim adds no cooling, mass or collision model.

The [Revo](https://www.astramodel.cz/en/catalog/traxxas/traxxas-nitro-revo-1-8-tqi-s-bluetooth-rtr-p58790.html) and [T-Maxx](https://www.astramodel.cz/en/catalog/traxxas/traxxas-nitro-t-maxx-3-3-1-8-s-bluetooth-rtr-p58047.html) galleries informed the grille, hood and paint layout. The [paint generator](../../../tools/skins/build_vehicle_paints.py) draws original stripes, numbers, lettering, banner and plate on the supplied UV layout. [Baja 46](../../../app/data/vehicle_paints.json) clears the stock emissive and metallic masks so the graphics retain their lacquer finish with the neon on.

From the repository root, check both generated outputs with the pinned tools. Omit `--check` to rebuild.

```sh
.tools/blender-5.2.2-linux-x64/blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python research/rc-monster-truck/monster-car-2/build_trim.py -- --check
.tools/visual-venv/bin/python tools/skins/build_vehicle_paints.py --only baja_46 --check
```

## Rebuild and verification

From the repository root, use Blender 5.2.2 and the supplied source rig:

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe' -b 'assets/source-deliveries/monster-car-2\monster_truck_nitro_1.blend' --python research/rc-monster-truck/monster-car-2/visual_bake.py -- --glb assets/vehicles/monster-car-2/monster_truck_nitro_1.glb --spec assets/vehicles/monster-car-2/datos_simulacion_1.json --out assets/vehicles/monster-car-2/visual_rig
```

The generated `visual_rig.bin` is SHA-256 `4127dc26b64ed2b4ddacd230cc073ec7bab273bb7a624416587264592bfb573d`. Its JSON manifest records the GLB/spec hashes, track layout, rest wheel centers, and authored effect bindings. The runtime copy under `app/assets/vehicles/monster-car-2/` must match the generated files. At runtime the adapter checks the bake binary hash and validates every track's bounds and samples. In a source checkout it also hashes the raw GLB; an exported PCK contains Godot's imported scene instead of those raw GLB bytes, so the GLB source hash is checked during baking/build validation and is not compared against the remapped scene.

From the repository root on the Windows workspace, run the focused check with:

```powershell
& .tools/Godot_v4.7.2-stable_win64_console.exe --headless --path app --script res://tests/test_rcv_nitro_visual.gd
```

On Linux, run it from the `app/` directory with:

```sh
cd app
./.tools/Godot_v4.7.2-stable_linux.x86_64 --headless --path . --script res://tests/test_rcv_nitro_visual.gd
```

It checks binding completeness, the 1 mm rest wheel-center fit, independent wheel and flywheel spin, suspension motion, and physical-limit steering mapping.

Check packaged copies, source hashes, bake integrity, and regenerated manifest provenance with:

```sh
python3 research/rc-monster-truck/monster-car-2/visual_verify.py --regenerated-prefix /path/to/fresh/visual_rig
```
