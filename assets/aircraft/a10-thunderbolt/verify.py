"""Inspect the packed master and reimport the exact delivery in a clean scene."""

import hashlib
import json
import struct
import sys
from math import isfinite, radians
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import assembly
from kit import D, SPEC, UNIT

out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
glb = out / "export/A-10.glb"
blend = out / "source/A-10.blend"
allowed = {
    "core",
    "gear",
    "canopy",
    "wing_left",
    "wing_right",
    "horizontal_tail",
    "vertical_tail",
    "engine",
}
controls = {
    kind + "_" + side + "_hinge"
    for kind in ("aileron", "flap_inner", "flap_outer", "elevator", "rudder")
    for side in ("left", "right")
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_nodes(doc):
    nodes = {n["name"]: n for n in doc["nodes"]}
    assert len(nodes) == len(doc["nodes"]) and not doc.get("animations") and not doc.get("cameras")
    assert controls.issubset(nodes)
    assert {
        "A10_RC",
        "TF34_left",
        "TF34_right",
        "Fuselage",
        "Canopy_Plexiglass",
        "Cockpit_ACES_II",
        "wheel_left_spin",
        "wheel_right_spin",
        "wheel_nose_spin",
        "nose_steering",
    }.issubset(nodes)
    for name, node in nodes.items():
        if name != "A10_RC":
            section = node["extras"]["openrc_section"]
            assert section in allowed, name
            for child in node.get("children", []):
                assert doc["nodes"][child]["extras"]["openrc_section"] == section
        assert "matrix" not in node and node.get("scale", [1] * 3) == [1] * 3, name
    mats = {m["name"]: m for m in doc["materials"]}
    assert len(doc["images"]) == 2 and all("bufferView" in i for i in doc["images"])
    assert (
        "normalTexture" in mats["skin"]
        and "baseColorTexture" in mats["skin"]["pbrMetallicRoughness"]
    )
    assert mats["glass"]["alphaMode"] == "BLEND"
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            if doc["materials"][p["material"]]["name"] == "skin":
                assert {"TEXCOORD_0", "TANGENT", "NORMAL"} <= set(p["attributes"]), mesh["name"]
    return nodes


def solids(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bad = sum(not e.is_manifold or not e.is_contiguous for e in bm.edges)
    zero = sum(f.calc_area() < 1e-14 for f in bm.faces)
    # Check winding of every connected shell, including small mirrored fittings.
    volumes = []
    for f in bm.faces:
        if f.tag:
            continue
        stack = [f]
        v = 0
        origin = f.verts[0].co
        while stack:
            face = stack.pop()
            if face.tag:
                continue
            face.tag = True
            points = [p.co - origin for p in face.verts]
            v += sum(points[0].dot(b.cross(c)) for b, c in zip(points[1:], points[2:]))
            stack.extend(q for e in face.edges for q in e.link_faces if not q.tag)
        volumes.append(v / 6)
    bm.free()
    result = dict(
        shells=len(volumes), bad_edges=bad, degenerate=zero, inward=sum(v <= 0 for v in volumes)
    )
    if bad or zero or result["inward"]:
        print("GEOMETRY", o.name, result, flush=True)
    return result


def mounts(objects):
    trees = {}
    for o in objects:
        trees[o.name] = BVHTree.FromPolygons(
            [o.matrix_world @ p.co for p in o.data.vertices],
            [t.vertices[:] for t in o.data.loop_triangles],
            all_triangles=True,
        )
    chain = ["Fuselage"]
    while chain:
        name = chain.pop()
        part = trees.pop(name)
        for other, tree in trees.items():
            if other not in chain and tree.overlap(part):
                chain.append(other)
    return sorted(trees)


def measure(scene):
    bpy.context.view_layer.update()
    counts = {}
    bounds = {}
    for o in scene.objects:
        assert o.matrix_world.to_3x3().determinant() > 0.99999, o.name
        if o.type != "MESH":
            continue
        counts[o.name] = len(o.data.loop_triangles)
        pts = [o.matrix_world @ v.co for v in o.data.vertices]
        assert all(isfinite(x) for p in pts for x in p)
        bounds[o.name] = [[op(p[j] for p in pts) for j in range(3)] for op in (min, max)]
    limits = [
        [op(b[i][j] for b in bounds.values()) for j in range(3)] for i, op in enumerate((min, max))
    ]
    size = [1000 * (b - a) for a, b in zip(*limits)]
    print("DIMENSIONS", size, flush=True)
    for k, axis in enumerate(["span", "length"]):
        assert abs(size[k] - SPEC[axis]["value"]) < D["tolerance_mm"]
    for key in ("Wheel_left", "Wheel_right", "Wheel_nose"):
        assert abs(bounds[key][0][2] - D["ground"] * UNIT) < 0.0001
    return counts, bounds, size


def pose_check(scene):
    contact = {}
    travel = {}
    for name in sorted(controls):
        hinge = scene.objects[name]
        initial = hinge.matrix_basis.copy()
        child = hinge.children[0]
        rest = child.matrix_world.copy()
        marker = min(child.data.vertices, key=lambda v: (rest @ v.co).y).co.copy()
        direction = Vector((1, 0, 0) if name.startswith("rudder_") else (0, 0, -1))
        travel[name] = []
        for angle in (-10, 10, 0):
            hinge.matrix_basis = initial @ Matrix.Rotation(radians(angle), 4, "X")
            bpy.context.view_layer.update()
            delta = max((a - b).length for a, b in zip(rest, child.matrix_world))
            assert (delta < 0.00001) == (angle == 0), name
            change = (child.matrix_world @ marker - rest @ marker).dot(direction) * 1000
            travel[name].append(change)
            assert abs(change) < 0.001 if not angle else change * angle > 10, (name, angle, change)
            clashes = assembly.skin_contacts(child, scene.objects)
            if clashes:
                contact[f"{name} {angle}"] = clashes
    return contact, travel


raw = glb.read_bytes()
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20 : 20 + size])
nodes = check_nodes(doc)
frames = assembly.painted_frames(doc, memoryview(raw)[28 + size :])
bad_frames = [
    name
    for name, r in frames.items()
    if r["collapsed"] or r["reversed_corners"] or max(r["max_dot"], r["max_unit_error"]) > 0.001
]
print("TEXTURE", bad_frames, flush=True)
bpy.ops.wm.open_mainfile(filepath=str(blend))
scene = bpy.context.scene
assert all(i.packed_file for i in bpy.data.images if i.source == "FILE")
counts, bounds, dims = measure(scene)
audit = {o.name: solids(o) for o in scene.objects if o.type == "MESH"}
contacts = assembly.inspect([o for o in scene.objects if o.type == "MESH"])
print("MOUNTS", contacts, flush=True)
master_gear = assembly.gear_clearance(scene)
print("GEAR", master_gear, flush=True)
posed, source_motion = pose_check(scene)
print("POSES", posed, flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(glb))
scene = bpy.context.scene
import_counts, import_bounds, _ = measure(scene)
assert import_counts == counts
for k in bounds:
    assert all(
        (Vector(a) - Vector(b)).length < 0.00001 for a, b in zip(bounds[k], import_bounds[k])
    ), k
unattached = mounts([o for o in scene.objects if o.type == "MESH"])
print("NO CONTACT", unattached, flush=True)
imported_poses, delivery_motion = pose_check(scene)
imported_gear = assembly.gear_clearance(scene)
sections = assembly.cover_sections(scene)
for part, r in sections.items():
    print("SECTION", part, r["min_exposed_mm"], r["min_overlap_mm"], flush=True)
meta = {
    "blender": bpy.app.version_string,
    "hashes": {p.name: digest(p) for p in (blend, glb)},
    "size_mm_right_aft_up": dims,
    "skin": "ghost",
    "triangles": sum(counts.values()),
    "meshes": len(counts),
    "materials": len(doc["materials"]),
    "surfaces": sum(len(m["primitives"]) for m in doc["meshes"]),
    "images": len(doc["images"]),
    "glb_bytes": len(raw),
    "nodes_gltf_m": doc["nodes"],
    "bounds_blender_m": bounds,
    "drawing": D,
}
(out / "metadata.json").write_text(json.dumps(meta, indent=2) + "\n")
(out / "export-map.json").write_text(json.dumps(counts, indent=2) + "\n")
report = {
    "packed_images": True,
    "glb_skin_frames": frames,
    "master_contacts": contacts,
    "control_skin_intersections_master": posed,
    "control_skin_intersections_glb": imported_poses,
    "sill_and_cowl_sections": sections,
    "positive_down_or_right_mm_master": source_motion,
    "positive_down_or_right_mm_imported": delivery_motion,
    "master_topology": audit,
    "master_gear": master_gear,
    "imported_gear": imported_gear,
    "neutral_no_contact": unattached,
    "control_composition_degrees": [-10, 10, 0],
    "reimport_bounds_and_triangles": True,
}
(out / "verification.json").write_text(json.dumps(report, indent=2) + "\n")
assert all(not (r["bad_edges"] or r["inward"] or r["degenerate"]) for r in audit.values())
assert not unattached, unattached
assert not contacts["isolated"], contacts["isolated"]
assert not contacts["folds"], contacts["folds"]
assert all(
    not v["tire_strut_crossings"]
    for report in (master_gear, imported_gear)
    for v in report.values()
), (master_gear, imported_gear)
assert frames and not bad_frames, bad_frames
assert all(min(r["min_overlap_mm"], r["min_exposed_mm"]) > 0 for r in sections.values())
assert not posed and not imported_poses, (posed, imported_poses)
print("VERIFIED", meta["triangles"], "triangles", meta["surfaces"], "surfaces")
