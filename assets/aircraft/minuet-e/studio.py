"""Non-destructive Cycles studio. Run on the saved Minuet-42.blend."""

import sys
from pathlib import Path

import bpy
from mathutils import Vector

dest, w, samples, *names = sys.argv[sys.argv.index("--") + 1 :]
dest = Path(dest).resolve()
dest.mkdir(exist_ok=True, parents=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = int(samples)
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 5
scene.render.resolution_x = int(w)
scene.render.resolution_y = int(w) * 9 // 16
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 98
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.6
scene.world = bpy.data.worlds.new("Hangar")
scene.world.color = (0.53, 0.61, 0.74)
aircraft = list(scene.objects)
bpy.ops.object.camera_add()
cam = bpy.context.object
scene.camera = cam
cam.data.type = "ORTHO"
cam.data.clip_start = 0.005
bpy.ops.mesh.primitive_plane_add(size=160, location=(0, 0, -0.205))
floor = bpy.context.object
mat = bpy.data.materials.new("Floor")
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (
    0.073,
    0.103,
    0.144,
    1,
)
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.82
floor.data.materials.append(mat)


def area(p, energy, width, hue, depth):
    bpy.ops.object.light_add(type="AREA", location=p)
    o = bpy.context.object
    o.data.energy = energy
    o.data.shape = "RECTANGLE"
    o.data.size = width
    o.data.size_y = depth
    o.data.color = hue
    return o


lights = [
    area((-2.3, 1.5, 3.8), 440, 4.5, (1, 0.91, 0.79), 1.6),
    area((0.8, -4.2, 2.7), 580, 5, (0.78, 0.91, 1), 1.1),
    area((3, 0.72, 2), 225, 1.6, (1, 0.94, 0.84), 3),
]
views = {
    "registration": ((-1, -0.33, 0.2), 48, (0, -1.733, 0.206), 0.68),
    "brake": ((0.54, -1.37, 0.82), 163, (0.41, -0.69, 0.182), 0.625),
    "quarter": ((-1.45, 0.59, 0.67), 1, (0, -0.413, 0.07), 0.578),
    "hub": ((0.83, 1.16, 0.76), 48, (0, -0.053, 0), 0.172),
    "planform": ((0.0, -0.02, 1), 48),
    "horns": ((-1, -0.39, -0.72), 163, (0, -1.633, 0.051), 0.548),
    "rudder": ((1, -0.74, -0.56), 163, (0, -1.72, 0.069), 0.441),
    "skeleton": ((0.72, 1.31, 0.94), 48),
    "radio": ((0.41, -0.62, 1.32), 163, (0, -0.79, 0.034), 0.475),
    "boom": ((1, 0.09, 0.44), 163, (0, -1.264, 0.047), 0.853),
    "gear": ((1, 0.52, -0.78), 48, (0, -0.677, -0.078), 0.275),
    "saddle": ((1, 0.74, 0.82), 48, (0, -0.677, 0.093), 0.74),
    "wingtip": ((0.91, 1.4, 0.89), 48, (2.02, -0.778, 0.21), 0.267),
    "stator": ((0.96, -0.49, 0.47), 48, (0, -0.105, 0), 0.127),
    "open": ((-0.97, -0.31, 0.65), 211, (0, -0.37, 0.111), 0.767),
    "seat": ((0.53, 0.53, 1.95), 211, (0, -0.446, 0.058), 0.334),
    "structure": ((1.3, 1.85, 1.65), 48),
    "truss": ((0.65, 1.42, 0.89), 48, (0.766, -0.69, 0.202), 1.13),
    "servo": ((0.74, 1.2, 0.93), 48, (1.244, -0.724, 0.208), 0.51),
    "skid": ((1, 0.53, -0.63), 1, (0, -0.566, -0.06), 0.68),
    "hero": ((1.35, 2, 1.04), 48),
    "bank": ((-1.3, -2, 1.01), 1),
    "top": ((0, -0.001, 1), 48),
    "front": ((0.02, 1, 0.081), 48),
    "side": ((1, 0.012, 0.07), 1),
    "below": ((-1, 1.6, -1.28), 1),
    "nose": ((0.65, 1.25, 0.61), 48, (0, -0.125, 0.002), 0.534),
    "fold": ((0.81, 0.83, 0.4), 1, (0, -0.12, 0.003), 0.453),
    "engine": ((0.95, 0.63, 0.56), 48, (0, -0.106, 0), 0.296),
    "service": ((-1, 0.42, 0.72), 48, (0, -0.872, 0.012), 2.08),
    "panel": ((0.055, -1, 0.47), 1, (0, -0.347, 0.049), 0.184),
    "cabin": ((-1, -0.68, 0.69), 1, (0, -0.395, 0.049), 0.564),
    "tail": ((1, -0.45, 0.44), 163, (0, -1.655, 0.145), 1.044),
    "approach": ((0.75, -2, 0.94), 163),
    "link": ((1, -0.4, -0.65), 163, (1.25, -0.773, 0.208), 0.289),
}
for name in names:
    angle, frame, *close = views[name]
    scene.frame_set(frame)
    under = angle[2] < 0
    for ob in aircraft:
        if ob.type != "MESH":
            continue
        group = ob.users_collection[0].name[:2]
        ob.hide_render = (
            name in ("service", "engine", "stator") and group == "30"
        ) or (name == "service" and group in ("31", "32", "40", "41", "10", "14", "20"))
        if (
            name in ("structure", "truss", "servo")
            and ob.name.startswith(("Inner_", "Outer_"))
            and (name != "structure" or ob.name.endswith("right"))
        ):
            ob.hide_render = True
        if (
            name == "stator"
            and group in ("61", "62", "63")
            and ob.name != "Motor shaft"
        ):
            ob.hide_render = True
        if name in ("skeleton", "radio", "boom"):
            ob.hide_render = group in ("30", "31") or (
                name != "skeleton" and group in ("10", "11", "14", "40", "41")
            )
            if name == "skeleton" and ob.name.startswith(("Inner_", "Outer_")):
                ob.hide_render = True
        if group == "11" and name not in ("structure", "truss", "servo", "skeleton"):
            ob.hide_render = True
    floor.location.z = 0.43 if under else -0.205
    floor.hide_render = name in ("front", "side")
    for light in lights:
        light.location.z = abs(light.location.z) * (-1 if under else 1)
        light.rotation_euler = (
            (Vector((0, -0.78, 0)) - light.location).to_track_quat("-Z", "Y").to_euler()
        )
    direction = Vector(angle).normalized()
    q = (-direction).to_track_quat("-Z", "Y")
    cam.rotation_euler = q.to_euler()
    if close:
        center = Vector(close[0])
        width = close[1]
    else:
        projected = [
            q.inverted() @ (o.matrix_world @ v.co)
            for o in aircraft
            if o.type == "MESH"
            for v in o.data.vertices
        ]
        lo, hi = [
            Vector([op(p[k] for p in projected) for k in range(3)]) for op in (min, max)
        ]
        center = q @ ((lo + hi) * 0.5)
        width = max(hi.x - lo.x, (hi.y - lo.y) * 16 / 9) * 1.105
    cam.data.ortho_scale = width
    cam.data.type = "PERSP" if name == "panel" else "ORTHO"
    cam.data.lens = 0.133 * cam.data.sensor_width / width if name == "panel" else 50
    # Put the camera inside the canopy to keep the backrest out of the shot.
    cam.location = center + direction * (0.133 if name == "panel" else 6)
    scene.render.filepath = str(dest / (name + ".jpg"))
    bpy.ops.render.render(write_still=True)
