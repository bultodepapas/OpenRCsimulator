"""Build a self-contained Blender scene and export the A-10's neutral GLB."""

from pathlib import Path
import sys
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import kit
import body
import cockpit
import surfaces
import turbines
import gear

out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
for folder in ("source", "export"):
    (out / folder).mkdir(parents=True, exist_ok=True)
scene = kit.setup(out / "textures")
for module in (body, surfaces, turbines, gear, cockpit):
    module.build()
bpy.context.view_layer.update()
bpy.context.preferences.filepaths.save_version = 0
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        view = area.spaces.active
        view.overlay.show_overlays = False
        view.clip_start = 0.001
        view.region_3d.view_distance = 3.75
        view.region_3d.view_location = (0, -0.27, 0.01)
        view.region_3d.view_rotation = Vector((1.3, -1.6, -0.77)).to_track_quat("-Z", "Y")
        view.shading.type = "MATERIAL"
print(
    "A-10",
    len(scene.objects),
    "objects",
    sum(len(o.data.loop_triangles) for o in scene.objects if o.type == "MESH"),
    "triangles",
)
bpy.ops.wm.save_as_mainfile(filepath=str(out / "source/A-10.blend"), compress=True)
bpy.ops.export_scene.gltf(
    filepath=str(out / "export/A-10.glb"),
    export_format="GLB",
    export_yup=True,
    export_extras=True,
    export_animations=False,
    export_apply=True,
    export_tangents=True,
    export_materials="EXPORT",
    export_cameras=False,
    export_lights=False,
    export_image_format="AUTO",
)
