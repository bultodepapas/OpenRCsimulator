# A-10 Thunderbolt II · RC flight model and R3 exterior

The stock [A-10](../../../app/data/aircraft/a10_thunderbolt.json) uses the R3 exterior at the full 2.784 m RC span. [Physical installation and control limits](../../../research/a10-thunderbolt/build_aircraft.py) and [visual bindings](model-bindings.json) share the wing root datum. The R3 master remains parked and unchanged.

## Build the flight asset

Run [build_runtime.py](build_runtime.py) with the Python bundled in Blender 5.2.2 LTS on a [build host](../../../docs/tools/test-hosts.md). The script uses NumPy and OpenImageIO. Set `BLENDER_PYTHON` to that interpreter and `OUT` to the unpacked R3 delivery or the [generated delivery](#generate-a-new-delivery) below. From this directory, run

```sh
"$BLENDER_PYTHON" build_runtime.py --source "$OUT/export/A-10.glb"
"$BLENDER_PYTHON" build_runtime.py --source "$OUT/export/A-10.glb" --check
```

To reproduce the R3 input directly from the checkout, set `OUT` to an empty scratch directory. Copy the two original high-resolution maps from the runtime package and run the master builder first.

```sh
mkdir -p "$OUT/textures"
MAPS=../../../app/assets/aircraft/a10-thunderbolt
cp "$MAPS/paint.png" "$MAPS/normal.png" "$OUT/textures/"
blender -b --factory-startup --python-exit-code 1 -P build.py -- "$OUT"
```

The input must match the R3 export hash recorded in [geometry.json](geometry.json). The generator writes the [runtime scene and maps](../../../app/assets/aircraft/a10-thunderbolt/), the geometry record and its [GDScript copy](../../../app/aircraft/a10_geometry.gd). Keep the import sidecars. They enable Godot's screen-space mesh LODs, shadow meshes, mipmaps and texture compression. Import with the pinned engine, refresh [model and Workshop bindings](../../../docs/aircraft/model-packages.md#regenerate-and-verify) and run [the presentation test](../../../app/tests/test_a10_visual.gd) with the [checked runner](../../../docs/tools/shared.md#one-godot-script).

The [player paint kit](../../../tools/skins/README.md#generate) and the [parked Club model](../../../tools/scenery/parked/README.md) are built from this GLB. Rebuild both after changing it.

The packer retains the R3 triangles and painted UVs. Rigid parts sharing the same motion and crash section share a mesh where practical. A small color and metallic-roughness palette combines constant finishes. Glass, cockpit displays and switchable lenses keep their own surfaces. The [instance adapter](../../../app/aircraft/a10_visual.gd) installs one shared Ghost material per aircraft. High uses the original 4096 px maps. Medium uses a 2048 px atlas and a 1024 px normal map. Low uses the 1024 px atlas alone. Home and flight load the selected maps through the same tier lookup.

The two display fans follow the common spool state and the accepted simulation clock. Their apparent rotation is slowed for legibility. They have no thrust or shaft model of their own. Both exhausts start at the R3 hot pipe rims. The internal RC pipes have an estimated 5° upward discharge angle. The [shared installation data](runtime_gear.py) supplies the same angle to the physical generator. The decorative TF34 nacelles retain their R3 shape and slope. The ten R3 control hinges retain their neutral local axes. The two rudders and two elevators move in pairs, and each wing has two flap panels. The landing light rides the nose strut.

[Gear paths](runtime_gear.py) drive both the contact samples and the visual retracts. The runtime asset starts stowed. The mains fold forward with part of each tire exposed. The offset nose gear folds forward past horizontal. Strut compression, nose steering and wheel spin are separate transforms. Door timing and pivot locations are visual estimates. R3 models shallow well liners over closed skins, so the animation hides parts inside those shells during the stroke. It cannot establish internal mechanical clearance.

## Static R3 delivery

Open `source/A-10.blend` in Blender 5.2 LTS and use Material Preview. The two maps are packed. The delivery also contains a standalone `A-10.html` viewer with twelve camera presets, `export/A-10.glb` for import and 38 studio views at 1920 × 1080. The `audits/` folder contains the three English reviews of R2, the briefs, three follow-up notes on the R3 candidate, the R3 response to each finding and a slider comparison of 13 angles. The two checker views and two steering studies are diagnostic renders. Open `Inspection.html` in the unpacked delivery to browse every view. The source scripts are under `source/scripts`.

The original `a10-thunderbolt` delivery is a visual study with a closed canopy, parked undercarriage, empty racks and a static twin-turbine installation. It includes cockpit details visible through the glazing. It omits hidden structure, fuel and radio equipment, duct internals behind the display fans and any flight model. The runtime generator adds the flight rig separately.

## References and scale

The [Skymaster ARF Plus Pro manual](https://www.skymasterjets.net/A10.pdf) gives the nominal scale as 1/6.25. We used the cover's metric values, **2,784 mm span and 2,552 mm length**, because the inch figures on that page do not convert exactly. The overall length includes the decorative muzzle and the tail light. The dimensional check allows 1 mm on each overall extent. Local shapes and the deployed height are visual estimates.

The [Skymaster gallery](https://www.skymasterjets.net/a10.htm) shows moulded panels, gear, cockpit, dummy fans and different paint options. [Sal Provenzano's walkaround](https://www.primeportal.net/hangar/sal_provenzano/a-10a/) covers the full-size aircraft. [The Ejection Site](https://www.ejectionsite.com/a10seat.htm) informed the scale seat. [Three-view drawing](https://commons.wikimedia.org/wiki/File:Fairchild_Republic_A-10_Thunderbolt_II_3-view.svg) on Wikimedia Commons informed the station layout and silhouette. The [photo index](references.csv) records the gallery images used for inspection. No source photographs or existing meshes are embedded. A search of [CARF](https://carf-models.com/en/) did not establish a specific A-10 product.

The two grey tones, shark mouth, checker caps, unit markings, serial and crew stencil form an original composite RC finish called `ghost`. They do not establish the identity of a particular airframe. The model is unsuitable as a fabrication drawing or engineering reference.

## Generate a new delivery

Use Python 3.12 with Pillow 11.3.0, NumPy 1.26.4 and DejaVu Sans Bold for the artwork. Blender 5.2.2 LTS supplies its own Python and glTF add-on. Run from this directory, or from `source/scripts` in the delivery. Set `OUT` to a fresh scratch directory on a suitable Blender host.

```sh
OUT="$(mktemp -d)"
python3 paint.py "$OUT"
blender -b --factory-startup --python-exit-code 1 -P build.py -- "$OUT"
blender -b --factory-startup --python-exit-code 1 -P verify.py -- "$OUT"
blender -b --factory-startup --python-exit-code 1 -P hardware.py -- "$OUT"
blender -b --factory-startup --python-exit-code 1 -P studio.py -- "$OUT" 1920 5 legs racks bow hero cockpit nose nose_wheel well gear fan underside aft quarter exhaust tailcap
blender -b --factory-startup --python-exit-code 1 -P studio.py -- "$OUT" 1920 4 front back top bottom port starboard canopy_right seat tail tip root opposite tip_grid hinge_grid fork_left fork_right tip_below cowl chin spine under_tail aftbay strut
```

`paint.py` supersamples the artwork at three times the target width and height. It filters the result to a 4096 × 4096 sRGB base color map and a linear tangent-space normal map. Both use UV0 on `skin`. The fuselage sides and wing panels have separate charts. Fin charts map the same artwork by face direction. The nacelles, sponsons and stabilizers reuse symmetrical areas. Keep directional lettering off mirrored charts. The other materials use Principled constants for paint, glass, tire rubber, metal, cockpit fabrics, lights and instruments. The headbox placard, dial faces, switch legends and polar end charts have independent UV islands. Cut faces, cowl returns and cockpit walls use solid finishes. The two grid views override the paint in memory to check mapping. Port and starboard lenses follow their wings. The lamp on the front strut follows the deployed gear. Light states are static.

## Static master coordinates and motion

[dimensions.json](dimensions.json) records the exterior controls. Drawing coordinates are right, aft from the muzzle and up, with a unit of 2,552 / 1,078 mm. The origin D0 of the scene lies on the centreline at station 455 and height zero, on the nominal wing leading-edge datum. Blender uses right +X, nose +Y and up +Z. The GLB uses right +X, up +Y and nose −Z in metres. The root `A10_RC` has identity transform. There is no propeller.

Each wing has an aileron and two flap hinges. The two elevators and two rudders have separate hinges. Rotate about local +X after the rest basis. Positive wing and elevator rotation moves the trailing edge down. Positive rudder rotation moves it to the pilot's right. The aileron halves represent closed speed brakes and follow the same control. The three wheel spin pivots and the front steering pivot are separate. Steering uses local X aligned with up. Oleos, doors, fan faces and the canopy are fixed. There are no retract samples, opening sequence or animation tracks. Contact coordinates and wheel radii are listed in the drawing data.

## Inspection

`verify.py` and `assembly.py` check the master for closed, consistently wound components, positive signed volume, packed textures and contact paths from individual shells to the fuselage. On the exported GLB they check UV determinants and tangent frames on every normal-mapped primitive. They import the GLB into an empty scene, compare object bounds and triangle counts and measure skin coverage under the canopy sills and nacelle strips. They track a trailing-edge point per control at −10°, +10° and neutral in both scenes. The crossing test compares surfaces carrying the skin material at those poses. Hinge pins and solid hardware have intentional contact. These checks do not certify complete mechanical clearance, full travel or airworthiness.

The verifier also identifies non-neighbouring triangle crossings within each shell, checks every exported face against its corner normals, evaluates UV orientation relative to the tangent handedness and reports stretch per painted primitive. A wheel test compares the rubber against the fixed gear and steering fork at eight spin angles. `hardware.py` measures the imported GLB independently. It checks the steering socket and canopy end caps for coplanar overlaps, traces rays to bow fasteners, measures hinge-pin centres and records cross sections in `hardware.json`. Those local section measurements use the drawing frame and the gear and stud checks use millimetres.

The revised model has 175,198 triangles, 32 mesh nodes, 165 material surfaces, 24 materials and two images. No hardware budget or accepted predecessor was supplied. Keep the generated counts as a baseline for close inspection and recheck before fleet integration. `metadata.json` records hashes, transforms, section tags and bounds. `export-map.json` lists every exported mesh by triangle count. `verification.json` holds the structural checks. The studio reads the GLB back for each render session. Studio lights, floor and cameras stay outside the delivered scene.

The separate Godot inspection used the project's pinned Godot 4.8 beta 2 build `cafc17a19`, Compatibility, llvmpipe, 1920 × 1080. The importer retained the material maps, glass transparency, ten control nodes, section tags, span and length. The evidence includes seven static views and nine frames from a 33-position camera and light sweep with sky reflections. The import and inspection ran in an isolated project under the checked runner. Four Wayland desktop protocol warnings concerned decoration, window icons, activation and pacing. This inspection gives no target hardware performance or in-flight evidence.
