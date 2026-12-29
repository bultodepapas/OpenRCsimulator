"""Light the reimported GLB in a temporary scene. No stage goes into the asset."""

from pathlib import Path
import sys
import bpy
from mathutils import Vector, Matrix
from math import radians

folder, width, samples, *names = sys.argv[sys.argv.index("--") + 1 :]
dest = Path(folder).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(dest / "export/A-10.glb"))
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = int(samples)
scene.cycles.use_denoising = True
scene.render.use_persistent_data = True
scene.cycles.max_bounces = 4
scene.render.resolution_x = int(width)
scene.render.resolution_y = int(width) * 9 // 16
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.94
scene.world = bpy.data.worlds.new("Soft fill")
scene.world.color = (0.43, 0.51, 0.66)
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.39, 0.51, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.72
# Camera distance is set by the horizontal picture width and the lens.
aircraft = [o for o in scene.objects if o.type == "MESH"]
bpy.ops.object.camera_add()
cam = bpy.context.object
scene.camera = cam
cam.data.clip_start = 0.004
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.31255))
floor = bpy.context.object
mat = bpy.data.materials.new("Studio")
bs = mat.node_tree.nodes.get("Principled BSDF")
bs.inputs["Base Color"].default_value = (0.047, 0.066, 0.097, 1)
bs.inputs["Roughness"].default_value = 0.61
floor.data.materials.append(mat)


def area(p, energy, w, h, color):
    bpy.ops.object.light_add(type="AREA", location=p)
    o = bpy.context.object
    o.data.energy = energy
    o.data.shape = "RECTANGLE"
    o.data.size = w
    o.data.size_y = h
    o.data.color = color
    o.rotation_euler = (Vector((0, -0.1, 0.04)) - o.location).to_track_quat("-Z", "Y").to_euler()
    return o


area((-2.4, 1.8, 3.6), 510, 3.4, 1.6, (1, 0.91, 0.78))
area((1.2, -3.1, 2.5), 720, 4.5, 0.8, (0.75, 0.88, 1))
area((2.7, 1.7, 1.5), 220, 2, 2, (0.91, 0.96, 1))
area((-0.2, 0.5, 5), 140, 3, 0.22, (1, 1, 1))
# A low softbox preserves underside contrast in the wheel and rack studies.
area((-0.15, 0.6, -2.5), 160, 3, 1.3, (0.90, 0.93, 1))
low_left = area((-2.4, 0.14, 0.18), 66, 2, 0.68, (0.87, 0.91, 1))
views = {
    "fork_left": ((-0.9, 0.61, -0.06), (0.052, 0.594, -0.182), 0.398),
    "fork_right": ((0.88, 0.84, -0.14), (0.052, 0.594, -0.182), 0.398),
    "tip_below": ((0.47, -0.6, -0.83), (1.32, -0.278, 0.039), 0.71),
    "cowl": ((-0.91, 0.32, 0.04), (-0.35, -0.57, 0.153), 0.551),
    "chin": ((0.52, 1, -0.1), (0.016, 0.76, 0.025), 0.602),
    "tailcap": ((0.26, -1, -0.055), (0, -1.415, 0.065), 0.481),
    "legs": ((0, 1, -0.08), (0, -0.212, -0.177), 1.218),
    "strut": ((0.95, -0.27, -0.12), (0.425, -0.196, -0.174), 0.59),
    "bow": ((-0.15, 0.96, 0.48), (0, 0.738, 0.174), 0.698),
    "under_tail": ((0.54, -1, -0.45), (0.11, -1.08, 0.057), 1.482),
    "aftbay": ((-0.38, -0.81, -0.68), (-0.45, -0.115, -0.149), 0.611),
    "spine": ((-0.77, 0.35, 0.85), (0, -0.144, 0.154), 1.046),
    "step": ((-0.5, 1, 0.42), (-0.68, -0.17, 0.101), 1.25),
    "tip_grid": ((0.68, 0.6, 0.74), (1.158, -0.255, 0.093), 0.89),
    "hinge_grid": ((-0.91, -0.32, 0.35), (-0.44, -1.297, 0.16), 1.12),
    "canopy_right": ((0.88, -0.67, 0.52), (0, 0.532, 0.177), 0.691),
    "seat": ((0.43, -0.8, 0.78), (0, 0.529, 0.185), 0.428),
    "well": ((0.65, 0.32, -1), (0.38, -0.145, -0.093), 0.72),
    "racks": ((1, 0.29, -0.32), (0.68, -0.133, -0.094), 1.08),
    "nose_wheel": ((-0.55, 1, -0.21), (0.024, 0.606, -0.174), 0.618),
    "tail": ((-0.76, -0.46, 0.19), (-0.29, -1.249, 0.17), 1.23),
    "tip": ((0.74, 0.8, 0.48), (1.185, -0.218, 0.084), 0.858),
    "root": ((-0.98, 0.23, 0.34), (-0.261, -0.331, 0.126), 0.927),
    "opposite": ((1.1, 0.69, 0.23), (0, 0.639, 0.084), 0.973),
    "hero": ((-1.38, 1.82, 0.82),),
    "quarter": ((1.54, 1.06, 0.58),),
    "aft": ((1.35, -1.53, 0.74),),
    "underside": ((-0.58, 1, -0.85),),
    "port": ((-1, 0, 0),),
    "starboard": ((1, 0, 0),),
    "front": ((0, 1, 0),),
    "back": ((0, -1, 0),),
    "top": ((0, -0.001, 1),),
    "bottom": ((0, -0.00001, -1),),
    "nose": ((-0.94, 0.75, 0.38), (0, 0.714, 0.016), 1.22),
    "cockpit": ((-0.86, -0.62, 0.63), (0, 0.567, 0.195), 0.66),
    "fan": ((-0.29, 1, 0.33), (-0.104, -0.584, 0.135), 1.04),
    "exhaust": ((-1, -1, 0.5), (0, -0.92, 0.175), 1.25),
    "gear": ((-1, 0.4, 0.06), (-0.4, -0.165, -0.14), 0.79),
    "detail": ((-0.76, 0.72, 0.255), (0, 0.782, 0.063), 1.057),
    "face": ((-0.26, 1, 0.19), (0, 0.43, 0.04), 1.43),
}
points = [o.matrix_world @ v.co for o in aircraft for v in o.data.vertices]
(dest / "previews").mkdir(exist_ok=True)
steer = scene.objects["nose_steering"]
basis = steer.matrix_basis.copy()
for name in names:
    angle = {"fork_left": -15, "fork_right": 15}.get(name, 0)
    low_left.data.energy = {-15: 148, 15: 9}.get(angle, 66)
    steer.matrix_basis = basis @ Matrix.Rotation(radians(angle), 4, "X")
    bpy.context.view_layer.update()
    d, *details = views[name]
    v = Vector(d).normalized()
    rot = (-v).to_track_quat("-Z", "Y")
    if name in ("top", "bottom"):
        from mathutils import Quaternion

        rot = Quaternion((1, 0, 0, 0)) if name == "top" else Quaternion((0, 0, 1, 0))
    cam.rotation_euler = rot.to_euler()
    floor.hide_render = v.z < 0.01 or name == "top"
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 1.4 if v.z < -0.1 else 0.72
    if details:
        focus, span = details
        focus = Vector(focus)
    else:
        local = [rot.inverted() @ p for p in points]
        lo = Vector([min(p[k] for p in local) for k in range(3)])
        hi = Vector([max(p[k] for p in local) for k in range(3)])
        focus = rot @ ((lo + hi) * 0.5)
        span = max(hi.x - lo.x, (hi.y - lo.y) * 16 / 9) * 1.14
    cam.data.type = (
        "ORTHO" if name in ("top", "bottom", "front", "back", "port", "starboard") else "PERSP"
    )
    cam.data.lens = 90 if details else 76
    if not details and cam.data.type == "PERSP":
        # Fit the nearest tip as well as the far one using the actual perspective divide.
        depth = span * cam.data.lens / 36
        mid = rot.inverted() @ focus
        for _ in range(3):
            screen = [(p - mid) * (depth / (depth - p.z + mid.z)) for p in local]
            lo, hi = [
                Vector([op(p[k] for p in screen) for k in range(2)] + [0]) for op in (min, max)
            ]
            mid += (lo + hi) * 0.5
            span = max(hi.x - lo.x, (hi.y - lo.y) * 16 / 9) * 1.13
            depth = span * cam.data.lens / 36
        focus = rot @ mid
    cam.data.ortho_scale = span
    cam.location = focus + v * span * cam.data.lens / 36
    if name.endswith("_grid"):
        # A diagnostic material override, restricted to this render in memory.
        skin = bpy.data.materials["skin"]
        graph = skin.node_tree
        socket = graph.nodes.get("Principled BSDF").inputs["Base Color"]
        paint = socket.links[0].from_socket
        checks = graph.nodes.new("ShaderNodeTexChecker")
        uv = graph.nodes.new("ShaderNodeTexCoord")
        checks.inputs["Scale"].default_value = 140
        graph.links.new(uv.outputs["UV"], checks.inputs["Vector"])
        graph.links.new(checks.outputs["Color"], socket)
    scene.render.filepath = str(dest / "previews" / (name + ".png"))
    bpy.ops.render.render(write_still=True)
    if name.endswith("_grid"):
        graph.links.new(paint, socket)
        graph.nodes.remove(checks)
        graph.nodes.remove(uv)
