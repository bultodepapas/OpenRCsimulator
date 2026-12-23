"""TPD-12a: builds every shipped toy-parachute file. Run it in the pinned Blender, see README.md.

blender --background --factory-startup --python-exit-code 1 --python build_toys.py -- --out DIRECTORY [--reuse-cloth]"""
import argparse
import base64
import hashlib
import json
import math
import struct
import sys
import zlib
from pathlib import Path

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import toy_cloth as cloth  # noqa: E402
import toy_models as models  # noqa: E402

BLENDER = "5.3.0"
WIDTH = 512
COLUMNS, RINGS = 32, 12            # drawn fabric grid
FAR_COLUMNS, FAR_RINGS = 8, 3
POSES = ("hanging", "kicking", "sitting", "floating")
FABRIC, FIGURE = 0.0, 2.0          # UV2.y; lines use -1 and +1 for their two sides


def to_game(p):
    """Blender Z up to Godot Y up."""
    p = np.asarray(p)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)


# ---------------------------------------------------------------- cloth texture

def fine_index(ring, column):
    return cloth.index(ring * cloth.FINE_V // RINGS, column * cloth.FINE_U // COLUMNS)


def fabric_texel(ring, column):
    return 0 if ring == 0 else 1 + (ring - 1) * COLUMNS + column % COLUMNS


LINE_TEXEL = 1 + RINGS * COLUMNS


def sphere(count):
    k = np.arange(count) + 0.5
    z, a = 1 - 2 * k / count, math.pi * (1 + 5 ** 0.5) * k
    r = np.sqrt(1 - z * z)
    return np.stack([r * np.cos(a), r * np.sin(a), z], -1)


def shade(points, wanted, normals, surface, rays=72, reach=0.45):
    """Open share of the sky for the outer and inner side of the cloth."""
    polygons = [tuple(f) for f in cloth.faces()]
    solid = [tuple(p) for p in points]
    if surface in ("floor", "edge"):
        n, far = len(solid), 9.0 if surface == "floor" else cloth.EDGE
        solid += [(-9, -9, 0), (far, -9, 0), (far, 9, 0), (-9, 9, 0)]
        polygons.append((n, n + 1, n + 2, n + 3))
    tree = BVHTree.FromPolygons(solid, polygons)
    directions = sphere(rays)
    result = np.empty((len(wanted), 2))
    for row, (i, n) in enumerate(zip(wanted, normals)):
        for side, sign in ((0, 1.0), (1, -1.0)):
            m = n * sign
            near = directions[directions @ m > 0.05]
            origin = points[i] + m * 0.012
            weight = near @ m
            hit = np.array([tree.ray_cast(origin.tolist(), d.tolist(), reach)[0] is not None for d in near])
            result[row, side] = 1 - (weight * hit).sum() / weight.sum()
    return result


def vertex_normals(points):
    result = np.zeros_like(points)
    for f in cloth.faces():
        q = points[list(f)]
        n = np.cross(q[2] - q[0], q[-1] - q[1]) if len(f) == 4 else np.cross(q[1] - q[0], q[2] - q[0])
        result[list(f)] += n
    return result / np.maximum(np.linalg.norm(result, axis=1, keepdims=True), 1e-9)


def cloth_rows(keys):
    wanted = [0] + [fine_index(r, c) for r in range(1, RINGS + 1) for c in range(COLUMNS)]
    position, normal = np.zeros((len(keys), WIDTH, 4)), np.zeros((len(keys), WIDTH, 4))
    for row, (state, _, points, surface) in enumerate(keys):
        directions = vertex_normals(points)[wanted]
        sky = shade(points, wanted, directions, surface)
        n = len(wanted)
        position[row, :n, :3], position[row, :n, 3] = to_game(points[wanted]), sky[:, 0]
        normal[row, :n, :3], normal[row, :n, 3] = to_game(directions), sky[:, 1]
        lines = to_game(cloth.line_points(points, surface))
        position[row, n:n + len(lines), :3] = lines
        position[row, n:n + len(lines), 3] = 1
        normal[row, n:n + len(lines)] = (0, 1, 0, 1)
    return position, normal


def figure_rows():
    position, normal = np.zeros((len(POSES), WIDTH, 4)), np.zeros((len(POSES), WIDTH, 4))
    for row, pose in enumerate(POSES):
        near, risers = models.figure(pose)
        far = models.far_figure(pose)
        at = 0
        for points, directions in ((near.points, models.normals(near.points, near.triangles, near.corners)),
                (far.points, models.normals(far.points, far.triangles, far.corners)), (risers, np.tile((0, 1, 0), (2, 1)))):
            n = len(points)
            position[row, at:at + n, :3], normal[row, at:at + n, :3] = np.array(points), directions
            at += n
        position[row, :at, 3] = normal[row, :at, 3] = 1
    if at > WIDTH:
        raise SystemExit(f"figure needs {at} columns")
    return position, normal, at - 2


# ---------------------------------------------------------------- meshes

class Mesh:
    def __init__(self, name):
        self.name, self.position, self.normal, self.uv, self.uv2, self.colour, self.index = name, [], [], [], [], [], []

    def vertex(self, position, normal, uv, uv2, colour):
        for store, value in zip((self.position, self.normal, self.uv, self.uv2, self.colour), (position, normal, uv, uv2, colour)):
            store.append(tuple(float(v) for v in value))
        return len(self.position) - 1

    def add_part(self, part, texel=None):
        """texel: first texture column of the part, or None for a rigid mesh."""
        directions = models.normals(part.points, part.triangles, part.corners)
        first = len(self.position)
        for point, uv, colour in part.corners:
            self.vertex(part.points[point], directions[point], uv, (0, 0) if texel is None else (texel + point, FIGURE), colour)
        self.index += [first + c for t in part.triangles for c in t]

    def add_fabric(self, row, rings, columns):
        """row: texture row of the shape that the file shows on its own, the open canopy."""
        position, normal = row
        grid = {}
        for r in range(rings + 1):
            for c in range(columns + 1):
                texel = fabric_texel(r * RINGS // rings, c * COLUMNS // columns)
                shift = 0.5 if r == 0 else 0.0
                grid[r, c] = self.vertex(position[texel, :3], normal[texel, :3],
                    ((c + shift) * cloth.GORES / columns, r / rings), (texel, FABRIC), (1, 1, 1, 0))
        for c in range(columns):
            self.index += [grid[0, c], grid[1, c], grid[1, c + 1]]
            for r in range(1, rings):
                self.index += [grid[r, c], grid[r + 1, c], grid[r + 1, c + 1], grid[r, c], grid[r + 1, c + 1], grid[r, c + 1]]

    def add_lines(self, row, nodes=5):
        for line in range(cloth.GORES):
            first = len(self.position)
            for n in range(nodes):
                texel = LINE_TEXEL + line * nodes + n
                for side in (-1, 1):
                    self.vertex(row[0][texel, :3], (0, 1, 0), (line, n / (nodes - 1)), (texel, side), (1, 1, 1, 0))
            for n in range(nodes - 1):
                a = first + 2 * n
                self.index += [a, a + 1, a + 3, a, a + 3, a + 2]


def write_glb(path, meshes):
    """A plain, byte-stable GLB. The general exporter reorders vertices, and their texture column must stay exact."""
    blob, views, accessors, records, nodes = b"", [], [], [], []

    def store(array, kind, component, target):
        nonlocal blob
        data = array.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob += data + b"\0" * (-len(data) % 4)
        accessor = {"bufferView": len(views) - 1, "componentType": component, "count": len(array), "type": kind}
        if kind == "VEC3":
            accessor["min"], accessor["max"] = array.min(0).tolist(), array.max(0).tolist()
        accessors.append(accessor)
        return len(accessors) - 1

    for mesh in meshes:
        attributes = {name: store(np.array(values, "<f4"), kind, 5126, 34962) for name, values, kind in (
            ("POSITION", mesh.position, "VEC3"), ("NORMAL", mesh.normal, "VEC3"), ("TEXCOORD_0", mesh.uv, "VEC2"),
            ("TEXCOORD_1", mesh.uv2, "VEC2"), ("COLOR_0", mesh.colour, "VEC4"))}
        index = store(np.array(mesh.index, "<u2"), "SCALAR", 5123, 34963)
        records.append({"name": mesh.name, "primitives": [{"attributes": attributes, "indices": index}]})
        nodes.append({"name": mesh.name, "mesh": len(records) - 1})
    document = {"asset": {"version": "2.0", "generator": "OpenRC tools/toy_parachute/build_toys.py"}, "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": records, "accessors": accessors,
        "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON")
        + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def write_image(path, array, kind, metadata=None):
    """A Godot Image resource: exact values, no import settings and nothing extra to list in an export."""
    height, width = array.shape[:2]
    lines = ['[gd_resource type="Image" format=4]', "", "[resource]", "data = {",
        f'"data": PackedByteArray("{base64.b64encode(array.tobytes()).decode()}"),', f'"format": "{kind}",',
        f'"height": {height},', '"mipmaps": false,', f'"width": {width}', "}"]
    for name, value in (metadata or {}).items():
        lines.append(f"metadata/{name} = {json.dumps(value)}")
    path.write_bytes(("\n".join(lines) + "\n").encode())


def write_png(path, rgba):
    height, width = rgba.shape[:2]
    rows = b"".join(b"\0" + rgba[y].tobytes() for y in range(height))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


# ---------------------------------------------------------------- Blender objects: masters and the occlusion bake

def blender_object(name, part, location=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    points = np.array(part.points)
    mesh.from_pydata(np.stack([points[:, 0], -points[:, 2], points[:, 1]], -1).tolist(), [],
        [[part.corners[c][0] for c in t] for t in part.triangles])
    uv = mesh.uv_layers.new(name="Atlas")
    flat = [part.corners[c][1] for t in part.triangles for c in t]
    uv.data.foreach_set("uv", np.array([(u, 1 - v) for u, v in flat]).ravel())
    mesh.shade_smooth()
    thing = bpy.data.objects.new(name, mesh)
    thing.location = location
    bpy.context.collection.objects.link(thing)
    return thing


def bake_occlusion(things, size):
    """One Cycles pass per object into a shared image, with fixed samples and seed."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples, scene.cycles.seed = 64, 7
    scene.cycles.use_denoising = False
    scene.world = bpy.data.worlds.new("Bake")
    scene.world.light_settings.distance = 0.045
    scene.render.bake.margin = 6
    image = bpy.data.images.new("Occlusion", size, size, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    material = bpy.data.materials.new("Bake")
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    material.node_tree.nodes.active = node
    for k, thing in enumerate(things):
        thing.data.materials.append(material)
        bpy.ops.object.select_all(action="DESELECT")
        thing.select_set(True)
        bpy.context.view_layer.objects.active = thing
        bpy.ops.object.bake(type="AO", use_clear=k == 0, margin=6)
    values = np.empty(size * size * 4, np.float32)
    image.pixels.foreach_get(values)
    return values.reshape(size, size, 4)[::-1, :, 0].astype(float)


def main():
    arguments = argparse.ArgumentParser()
    arguments.add_argument("--out", type=Path, required=True)
    arguments.add_argument("--reuse-cloth", action="store_true", help="take the raw shapes of the previous run (look development)")
    arguments = arguments.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if bpy.app.version_string != BLENDER:
        raise SystemExit(f"use Blender {BLENDER}: another solver gives other folds")
    out = arguments.out
    out.mkdir(parents=True, exist_ok=True)

    raw = out / "raw_cloth.npz"
    if arguments.reuse_cloth and raw.exists():
        saved = np.load(raw)
        keys = [(str(a), float(b), c, str(d) or None) for a, b, c, d in
            zip(saved["state"], saved["moment"], saved["points"], saved["surface"])]
    else:
        # One tenth of a millimetre on the largest canopy is far below what can be seen, and hides solver noise.
        keys = [(a, b, np.round(c, 4) + 0.0, d) for a, b, c, d in cloth.keys()]
        np.savez(raw, state=[k[0] for k in keys], moment=[k[1] for k in keys], points=[k[2] for k in keys],
            surface=[k[3] or "" for k in keys])
    if len(keys) != 32:
        raise SystemExit("the game expects 32 keys")

    position, normal = cloth_rows(keys)
    figure_position, figure_normal, riser = figure_rows()
    open_row = [i for i, k in enumerate(keys) if k[0] == "air"][-1]
    shown = (position[open_row], normal[open_row])
    states, box = {}, {}
    for row, (state, moment, _, _) in enumerate(keys):
        states.setdefault(state, {"first": row, "moments": []})["moments"].append(round(moment, 4))
        used = position[row, :LINE_TEXEL + 8 * 5, :3]
        low, high = box.get(state, (used[0], used[0]))
        box[state] = (np.minimum(low, used.min(0)), np.maximum(high, used.max(0)))
    for state, (low, high) in box.items():
        states[state]["low"], states[state]["high"] = np.round(low, 4).tolist(), np.round(high, 4).tolist()

    canopy, figure, far = Mesh("Canopy"), Mesh("Figure"), Mesh("Far")
    canopy.add_fabric(shown, RINGS, COLUMNS)
    canopy.add_lines(shown)
    near_part, _ = models.figure("hanging")
    far_part = models.far_figure("hanging")
    figure.add_part(near_part, 0)
    far.add_fabric(shown, FAR_RINGS, FAR_COLUMNS)
    far.add_part(far_part, len(near_part.points))
    pod, rolls = Mesh("Pod"), Mesh("Rolls")
    pod_part, roll_part = models.pod(), models.rolls()
    pod.add_part(pod_part)
    rolls.add_part(roll_part)
    meshes = [pod, rolls, canopy, figure, far]

    layout = {"states": states, "poses": {p: len(keys) + i for i, p in enumerate(POSES)}, "riser": riser, "lines": LINE_TEXEL}
    top = np.vstack([position, figure_position])
    packed = np.clip(np.round((np.vstack([normal, figure_normal]) * (0.5, 0.5, 0.5, 1) + (0.5, 0.5, 0.5, 0)) * 255), 0, 255)
    write_glb(out / "toys.glb", meshes)
    write_image(out / "toy_shapes.tres", top.astype("<f2"), "RGBAHalf", {"layout": layout})
    write_image(out / "toy_normals.tres", packed.astype(np.uint8), "RGBA8")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    pod_object = blender_object("Pod", pod_part)
    figure_object = blender_object("Figure_hanging", near_part, (0.2, 0, 0))
    sky = bake_occlusion([pod_object, figure_object], models.ATLAS)
    # The bake pose holds the hands against the helmet. Other poses spread them, so the mittens keep little of that shade.
    x, y, w, h = models.RECTS["arm"]
    mitten = slice(y + round(h * models.WRIST / 5), y + h), slice(x, x + w)
    sky[mitten] = np.maximum(sky[mitten], 0.8)
    colour = models.paint()
    colour[..., :3] *= (0.42 + 0.58 * np.clip(sky, 0, 1))[..., None]
    # Shutters and plain patches are shared or move, so they keep their own colour.
    clean = models.paint(1)
    for name in ("shutter", "white", "metal"):
        x, y, w, h = models.RECTS[name]
        colour[y:y + h, x:x + w] = clean[y:y + h, x:x + w] if name != "shutter" else models.paint()[y:y + h, x:x + w]
    write_png(out / "toys.png", np.clip(np.round(colour * 255), 0, 255).astype(np.uint8))

    for i, pose in enumerate(POSES[1:]):
        blender_object("Figure_" + pose, models.figure(pose)[0], (0.3 + 0.1 * i, 0, 0))
    blender_object("Figure_far", far_part, (0.7, 0, 0))
    blender_object("Rolls", roll_part, (-0.25, 0, 0))
    for i, (state, moment, points, _) in enumerate(keys):
        mesh = bpy.data.meshes.new(f"Canopy_{i:02d}_{state}")
        mesh.from_pydata(points.tolist(), [], cloth.faces())
        mesh.shade_smooth()
        thing = bpy.data.objects.new(mesh.name, mesh)
        thing.location = (1.6 * (i % 8), 1.5 + 1.8 * (i // 8), 0)
        bpy.context.collection.objects.link(thing)
    bpy.ops.wm.save_as_mainfile(filepath=str(out / "toys.blend"), compress=True)

    def digest(path):
        data = path.read_bytes()
        if path.suffix == ".py":
            data = data.replace(b"\r\n", b"\n")
        return hashlib.sha256(data).hexdigest()

    manifest = {
        "format": "openrc-toy-parachute-models v1", "blender": bpy.app.version_string, "blender_build": bpy.app.build_hash.decode(),
        "licence": "Original OpenRC work. No third-party model, texture or scan.",
        "sources": {p.name: digest(p) for p in sorted(HERE.glob("*.py")) if p.name in ("build_toys.py", "toy_cloth.py", "toy_models.py")},
        "outputs": {n: digest(out / n) for n in ("toys.glb", "toy_shapes.tres", "toy_normals.tres", "toys.png")},
        "triangles": {m.name: len(m.index) // 3 for m in meshes}, "vertices": {m.name: len(m.position) for m in meshes},
        "shapes": {"width": WIDTH, "keys": len(keys), "figure_poses": len(POSES), "figure_columns": riser + 2},
    }
    (out / "manifest.json").write_bytes((json.dumps(manifest, indent=1) + "\n").encode())
    print("BUILT", json.dumps({k: manifest[k] for k in ("triangles", "vertices", "shapes", "outputs")}))
    print("STATES", json.dumps(states))


main()
