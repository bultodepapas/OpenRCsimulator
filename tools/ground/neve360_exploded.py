"""Save a separate, static service view from the assembled Névé 360 scene."""

from pathlib import Path

import bpy
from mathutils import Vector

scene = bpy.context.scene
directory = Path(bpy.data.filepath).parent
assert Path(bpy.data.filepath).name == "Neve360.blend"
scene.frame_set(1)
scene.frame_end = 1
scene.timeline_markers.clear()
root = scene.objects["Neve_360"]
for o in scene.objects:
    o.animation_data_clear()
    if o.type == "MESH" and o.data.shape_keys:
        o.data.shape_keys.animation_data_clear()
    if o.parent != root:
        continue
    section = o.users_collection[0].name[:2]
    if section in ("02", "03"):
        side = -1 if o.location.x < 0 else 1
        o.location.x += side * (0.105 if section == "02" else 0.24)
    elif section == "05":
        o.location.z += 0.18
    elif section == "06":
        o.location.z += 0.13
        o.location.y -= 0.14
    elif section == "07":
        o.location.y += 0.115

cam = scene.camera
target = Vector((0, 0.045, 0.17))
cam.location = (0.73, 1.61, 0.83)
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.ortho_scale = 1.30
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        view = area.spaces.active.region_3d
        view.view_distance = 1.14
        view.view_location = target
        view.view_rotation = cam.rotation_euler.to_quaternion()
scene.render.filepath = "//Exploded.png"
bpy.ops.wm.save_as_mainfile(
    filepath=str(directory / "Neve360-Service.blend"), compress=True
)
scene.cycles.samples = 8
bpy.ops.render.render(write_still=True)
