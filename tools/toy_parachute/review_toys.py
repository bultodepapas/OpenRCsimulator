"""Review sheets from the built masters. blender --background toys.blend --python review_toys.py -- --out DIRECTORY"""
import argparse
import math
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import toy_cloth as cloth  # noqa: E402
import toy_models as models  # noqa: E402

PRIMARY, SECONDARY = (0.915, 0.100, 0.065), (1.0, 0.871, 0.604)


def material(name, colour=None, image=None, tint=None):
    m = bpy.data.materials.new(name)
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Roughness"].default_value = 0.65
    if image is None:
        shader.inputs["Base Color"].default_value = (*colour, 1)
        return m
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    mask = nodes.new("ShaderNodeAttribute")
    mask.attribute_name = "Tint"
    multiply = nodes.new("ShaderNodeMix")
    multiply.data_type, multiply.blend_type = "RGBA", "MULTIPLY"
    multiply.inputs["Factor"].default_value = 1
    links.new(texture.outputs["Color"], multiply.inputs["A"])
    links.new(mask.outputs["Color"], multiply.inputs["B"])
    links.new(multiply.outputs["Result"], shader.inputs["Base Color"])
    return m


def tint(thing, part):
    layer = thing.data.color_attributes.new("Tint", "FLOAT_COLOR", "CORNER")
    values = []
    for t in part.triangles:
        for c in t:
            r, g, b, _ = part.corners[c][2]
            values.append((*(PRIMARY if r == 1 and g == 0 and b == 0 else SECONDARY if g == 1 else (1, 1, 1)), 1))
    layer.data.foreach_set("color", np.array(values, float).ravel())


def shot(path, target, distance, azimuth, elevation, size, lens=50):
    scene = bpy.context.scene
    camera = scene.camera
    a, e = math.radians(azimuth), math.radians(elevation)
    offset = np.array((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * distance
    camera.location = np.array(target) + offset
    camera.rotation_euler = (math.pi / 2 - e, 0, a)
    camera.data.lens = lens
    camera.data.clip_start = 0.005
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args(sys.argv[sys.argv.index("--") + 1:])
    folder = Path(bpy.data.filepath).parent
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    try:
        preferences = bpy.context.preferences.addons["cycles"].preferences
        preferences.compute_device_type = "OPTIX"
        preferences.get_devices()
        for d in preferences.devices:
            d.use = d.type == "OPTIX"
        scene.cycles.device = "GPU"
    except (KeyError, TypeError):
        scene.cycles.device = "CPU"
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.6, 0.85, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    bpy.ops.object.light_add(type="SUN", rotation=(0.75, 0.25, 0.6))
    bpy.context.object.data.energy = 3.2
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object

    picture = bpy.data.images.load(str(folder / "toys.png"))
    picture.alpha_mode = "CHANNEL_PACKED"
    atlas = material("Atlas", image=picture)
    grass = material("Grass", (0.10, 0.17, 0.05))
    parts = {"Pod": models.pod(), "Rolls": models.rolls(), "Figure_far": models.far_figure("hanging")}
    parts |= {"Figure_" + k: models.figure(k)[0] for k in ("hanging", "kicking", "sitting", "floating")}
    for name, part in parts.items():
        thing = bpy.data.objects[name]
        thing.data.materials.clear()
        # The game's shader draws the cloth of the rolls. Here they are plain.
        thing.data.materials.append(material("Roll", PRIMARY) if name == "Rolls" else atlas)
        tint(thing, part)
    red, cream, line = material("Red", PRIMARY), material("Cream", SECONDARY), material("Line", (0.8, 0.8, 0.75))
    shapes = sorted((o for o in bpy.data.objects if o.name.startswith("Canopy_")), key=lambda o: o.name)
    for thing in shapes:
        thing.data.materials.append(red)
        thing.data.materials.append(cream)
        for k, face in enumerate(thing.data.polygons):
            face.material_index = (k % cloth.FINE_U) // (cloth.FINE_U // cloth.GORES) % 2
        points = np.empty(3 * len(thing.data.vertices))
        thing.data.vertices.foreach_get("co", points)
        state = thing.name[10:]
        nodes = cloth.line_points(points.reshape(-1, 3), {"grass": "floor", "water": "floor", "edge": "edge", "wall": "wall", "air": "air"}.get(state))
        curve = bpy.data.curves.new("Lines", "CURVE")
        curve.dimensions, curve.bevel_depth = "3D", 0.0025
        for i in range(cloth.GORES):
            spline = curve.splines.new("POLY")
            spline.points.add(4)
            for q, n in zip(spline.points, nodes[i * 5:i * 5 + 5]):
                q.co = (*n, 1)
        rope = bpy.data.objects.new("Lines", curve)
        rope.location = thing.location
        curve.materials.append(line)
        bpy.context.collection.objects.link(rope)
        far = cloth.EDGE if state == "edge" else 0.79
        if state in ("grass", "water", "edge"):
            x, y, _ = thing.location
            mesh = bpy.data.meshes.new("Ground")
            mesh.from_pydata([(x - 0.7, y - 0.8, -0.003), (x + far + (0.41 if far > 0.5 else 0), y - 0.8, -0.003),
                (x + far + (0.41 if far > 0.5 else 0), y + 0.8, -0.003), (x - 0.7, y + 0.8, -0.003)], [], [(0, 1, 2, 3)])
            mesh.materials.append(grass)
            bpy.context.collection.objects.link(bpy.data.objects.new("Ground", mesh))
    a.out.mkdir(parents=True, exist_ok=True)
    shot(a.out / "pod_below.png", (0, 0, 0), 0.42, 35, -28, (1100, 700))
    shot(a.out / "pod_above.png", (0, 0, 0), 0.42, 215, 25, (1100, 700))
    shot(a.out / "figures.png", (0.33, 0, -0.005), 0.75, 180, 8, (1500, 420), 62)
    shot(a.out / "figures_side.png", (0.2, 0, 0), 0.24, 215, 12, (700, 700))
    shot(a.out / "figures_sit.png", (0.4, 0, -0.012), 0.24, 215, 20, (700, 700))
    shot(a.out / "figures_float.png", (0.5, 0, -0.03), 0.24, 215, 30, (700, 700))
    shot(a.out / "rolls.png", (-0.25, 0, 0), 0.3, 40, 20, (600, 500))
    for part, middle in (("a", 2.4), ("b", 8.4 + 0.7)):
        for row in range(2):
            y = 1.5 + 1.8 * (row * 2) + 0.9
            shot(a.out / f"cloth_{part}{row}.png", (middle, y, 0.45), 10.5, 0, 24, (1500, 900), 55)


main()
