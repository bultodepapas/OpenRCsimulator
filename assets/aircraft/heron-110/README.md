# Heron 110 · FLP-02 flying blockout

The [Blender generator](generate.py) creates the original [G30 visual](../../../app/assets/aircraft/heron-110/heron_110.glb). The geometry and ivory, teal and orange finish are authored here. No third-party meshes, images or logos are embedded. See the [design references and estimates](../../../docs/research/floatplane-2026-12-29.md#geometry-to-recover) and [project licensing policy](../../../LICENSING.md).

## Rebuild

Run from the repository root with Blender 5.2.2 LTS. The default output replaces the generated GLB. Use `-- --out /path/to/heron.glb --blend /path/to/editable.blend` after the script path for an isolated working copy.

```sh
blender -b -t 1 --factory-startup --python-exit-code 1 --python assets/aircraft/heron-110/generate.py
sha256sum app/assets/aircraft/heron-110/heron_110.glb
```

The generator checks manifold edges, normals, section metadata, dimensions and the reimported mesh set. The FLP-02 GLB has 18 meshes, 2,636 triangles and SHA-256 `7746c89405decfc382fe65bc8378bb6b13de083359bc5d15571edddc061504de`. After [Godot import](../../../docs/tools/shared.md#engine), run [test_heron_110_model.gd](../../../app/tests/test_heron_110_model.gd) with the [checked runner](../../../docs/tools/shared.md#one-godot-script).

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
