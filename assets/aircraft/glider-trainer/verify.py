"""Read back the exported artifact in a clean Blender scene and measure its fit."""
from hashlib import sha256
from pathlib import Path
import json
import struct
from math import radians

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree


def world(obj):
    return [obj.matrix_world @ v.co for v in obj.data.vertices]


def tree(obj):
    return BVHTree.FromPolygons(world(obj), [tuple(p.vertices) for p in obj.data.polygons])


def verify(out, geometry, rig):
    path = out/"trainer.glb"
    data = path.read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20+n])
    assert not any(key in gltf for key in ("images", "animations", "cameras", "lights"))
    assert not any(mat.get("doubleSided") for mat in gltf["materials"])
    nodes = {node["name"]: node for node in gltf["nodes"]}
    assert len(nodes) == len(gltf["nodes"]) and "Trainer" in nodes
    assert not set(nodes).intersection(("propeller", "airplane"))
    primitives = [p for m in gltf["meshes"] for p in m["primitives"]]
    assert len(primitives) <= 18
    assert all({"COLOR_0", "TEXCOORD_0", "NORMAL"} <= p["attributes"].keys() for p in primitives)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    objects = bpy.context.scene.objects
    assert set(objects.keys()) == nodes.keys()
    meshes = [obj for obj in objects if obj.type == "MESH"]
    points = []
    triangles = 0
    for obj in objects:
        assert (obj.scale-Vector((1, 1, 1))).length < .00001, obj.name
        if obj.name == "Trainer":
            assert obj.matrix_world == Matrix.Identity(4)
        else:
            assert obj["openrc_section"] in ("core", "wing_left", "wing_right",
                                               "horizontal_tail", "vertical_tail", "canopy")
    for obj in meshes:
        points.extend(world(obj))
        triangles += len(obj.data.polygons)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.000001)
        assert all(e.is_manifold and e.is_contiguous for e in bm.edges), obj.name
        assert bm.calc_volume(signed=True) > 0, obj.name
        bm.free()
    assert triangles <= 15000
    lo = [min(p[i] for p in points) for i in range(3)]
    hi = [max(p[i] for p in points) for i in range(3)]
    assert abs(hi[0]-lo[0]-geometry["wing"]["span"]) < .00001
    assert abs(hi[1]+geometry["nose_x"]) < .00001
    assert abs(lo[1]+geometry["tail"]["le"]+geometry["tail"]["chord"]) < .00001
    assert abs(lo[2]-geometry["supports"]["front_left"][2]) < .00001
    distances = {}
    for name, (a, r, u) in (geometry["hull"] | geometry["supports"]).items():
        d = min((p-Vector((r, -a, u))).length for p in points)
        assert d < .0011, (name, d)
        distances[name] = round(d, 7)
    controls = {}
    for name, (pivot, axis, limit, section) in rig.items():
        obj, node = objects[name], nodes[name]
        assert obj.parent.name == "Trainer" and obj["openrc_section"] == section
        assert all(c["openrc_section"] == section for c in obj.children)
        assert (obj.location-pivot).length < .00001
        assert (obj.matrix_world.col[0].xyz-axis).length < .00001
        x, y, z, w = node.get("rotation", [0, 0, 0, 1])
        basis = Quaternion((w, x, y, z)).to_matrix()
        rudder = name == "rudder_hinge"
        controls[name.removesuffix("_hinge")] = {
            "node": name, "parent": obj.parent.name, "rest_translation": node["translation"],
            "rest_basis": {key: list(col) for key, col in zip("xyz", basis.col)},
            "range_deg": [-limit, limit], "app_sign": 1 if rudder else -1,
            "positive": "trailing edge right" if rudder else "trailing edge up"}
    sweep(objects, meshes, rig)
    source = Path(__file__).resolve().parent
    hashes = {name: sha256((source/name).read_text(encoding="utf-8").encode()).hexdigest()
              for name in ("build.py", "geometry.json", "verify.py")}
    receipt = {"source_sha256": hashes, "sha256": sha256(data).hexdigest(), "blender": bpy.app.version_string,
               "bytes": len(data), "triangles": triangles, "primitives": len(primitives),
               "span_m": round(hi[0]-lo[0], 6), "length_m": round(hi[1]-lo[1], 6),
               "landmark_error_m": distances, "controls": controls}
    (out/"model-geometry.json").write_text(json.dumps(receipt, indent=2)+"\n")
    print("Verified", path, receipt["sha256"])


def sweep(objects, meshes, rig):
    fixed = {o.name: tree(o) for o in meshes if o.parent.name not in rig}
    # The five moving blades have intentional hinge gaps. All fixed parts
    # must be connected through the central shell.
    seen = {"Pod_and_boom"}
    stack = list(seen)
    while stack:
        base = fixed[stack.pop()]
        for name, candidate in fixed.items():
            if name not in seen and base.overlap(candidate):
                seen.add(name)
                stack.append(name)
    assert seen == set(fixed), set(fixed)-seen
    for name in rig:
        hinge = objects[name]
        rest = hinge.matrix_basis.copy()
        for i in [*range(-8, 9), 0]:
            angle = radians(i*rig[name][2]/8)
            hinge.matrix_basis = rest @ Matrix.Rotation(angle, 4, "X")
            bpy.context.view_layer.update()
            for member in hinge.children:
                moving = tree(member)
                for target, static in fixed.items():
                    assert not moving.overlap(static), (member.name, i, target)
                if name == "elevator_hinge":
                    rudder = objects["rudder_hinge"]
                    neutral = rudder.matrix_basis.copy()
                    for turn in (-1, 0, 1):
                        yaw = radians(turn*rig[rudder.name][2])
                        rudder.matrix_basis = neutral @ Matrix.Rotation(yaw, 4, "X")
                        bpy.context.view_layer.update()
                        assert not moving.overlap(tree(objects["Rudder"])), (member.name, i, turn)
                    rudder.matrix_basis = neutral
