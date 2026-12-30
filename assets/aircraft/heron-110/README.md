# Heron 110 · FLP-02 flying blockout

The [Blender generator](generate.py) creates the original [G30 visual](../../../app/assets/aircraft/heron-110/heron_110.glb). The geometry and ivory, teal and orange finish are authored here. No third-party meshes, images or logos are embedded. See the [design references and estimates](../../../docs/research/floatplane-2026-12-29.md#geometry-to-recover) and [project licensing policy](../../../LICENSING.md).

## Rebuild

Run from the repository root with Blender 5.2.2 LTS. The default output replaces the generated GLB. Use `-- --out /path/to/heron.glb --blend /path/to/editable.blend` after the script path for an isolated working copy.

```sh
blender -b -t 1 --factory-startup --python-exit-code 1 --python assets/aircraft/heron-110/generate.py
sha256sum app/assets/aircraft/heron-110/heron_110.glb
```

The generator checks manifold edges, normals, section metadata, dimensions and the reimported mesh set. The FLP-02 GLB has 19 meshes, 2,636 triangles and SHA-256 `bb1e12bb1f9e8f8c18b84e8915fc2d672f011d4c77a08fd10695ebaa4e280931`. The [installation adapter](../../../app/aircraft/heron_110_model.gd) scales the propeller and removes the separate exhaust from the E6S in both the Hangar and flight. After [Godot import](../../../docs/tools/shared.md#engine), run [test_heron_110_model.gd](../../../app/tests/test_heron_110_model.gd) with the [checked runner](../../../docs/tools/shared.md#one-godot-script).

## Stock finishes

Select a Heron in the Hangar and open **Change skin**. The G30, N120 and E6S share the [same finishes](../../../app/data/vehicle_paints.json). Each keeps its own favorite. Choose **Factory** to restore the original covering.

- [Kingfisher 27](kingfisher_27.svg) places the diving kingfisher and race number on opposite wings. Orange recognition bars distinguish the underside.
- [Scarlet Skipper](scarlet_skipper.svg) takes its red covering, ivory panels and flared crosses from the [classic Ugly Stik palette and layout](../ugly-stik-60/appearance.json). The winged anchor, scalloped trim and gold waterlines are specific to the Heron. The crosses sit ahead of the aileron and rudder hinges. Diagonal bands mark the underside.
- [Silver Wake 51](silver_wake_51.svg) adapts the [P-51D metal finish](../p51d-mustang-120/appearance.json) to the Heron. The upper wing carries the star and bars on the left and the number 51 on the right. Look for checked tips above and solid yellow below.

The Blender generator lays out the UVs in the assembled neutral pose before export, including the moving flaps, ailerons and elevator. The unlettered fuselage sides, floats and tail fin share artwork. Solid swatches handle struts and narrow fittings. The glazing and metal keep their original materials.

Each skin uses one [2048 × 1024 color sheet](../../../app/assets/vehicle-paints/heron-110/) with mipmaps across all three quality settings. Silver Wake 51 also uses a 1024 × 512 linear metallic mask. The [rasterizer](build_film.gd) removes the SVG alloy layer and uses the remaining paint coverage to mask the metal. Keep panel seams and rivets in the alloy group and paint above it.

Omit `-- --check` to rebuild all maps after editing a vector master. The Blender command packs the selected sheet and its metallic mask, if present. Use `kingfisher_27.png` or `scarlet_skipper.png` for the other finishes. The shared GLB retains the factory materials.

```sh
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/assets/aircraft/heron-110/build_film.gd" -- --check
blender -b -t 1 --factory-startup --python-exit-code 1 \
  --python assets/aircraft/heron-110/generate.py -- \
  --out tmp/heron_110.glb --blend tmp/silver_wake_51.blend \
  --film app/assets/vehicle-paints/heron-110/silver_wake_51.png
```

## Alignment and motion

The root datum is the centerline wing leading edge. Source points use metres forward, right and down. Blender receives right, forward and up. Its Y-up export gives Godot right, up and aft. The physical CG offset belongs to the flight adapter.

| Landmark | Target |
| --- | --- |
| Wingspan and length | 2.794 m span, 1.924 m spinner to tail, 2.0857 m including float bows |
| Propeller | 457.2 mm diameter with hub 435 mm forward and 130 mm down |
| Twin floats | 600 mm center spacing, 1.524 m length, 10.859 L sealed mesh volume each |
| Step | 119.3 mm aft, 530 mm down, 20 mm rise into the afterbody |

Change float stations in the [shared table](../../../app/aircraft/heron_110_geometry.gd), then regenerate. The Godot test checks overall dimensions within 2 mm, hub and keel points within 1 mm and each enclosed volume within 50 mL. These are geometry checks. The watertight mesh cannot establish the mass, running waterline or stability of a real airplane.

The [pose adapter](../../../app/aircraft/heron_110_model.gd) turns two ailerons, the split elevator, two flaps, the air rudder and two 1:1 water rudders from neutral. The propeller pivots at the shaft. Linkage hardware, physical clearance through the full operating envelope, other power installations, close-up finishes and in-flight visibility remain for [later stages](../../../docs/plans/floatplane.md#flp-06-finish-the-blender-model).
