"""Audit a reopened Aria .blend with check(output_json_path).

Bounds, origins and volumes use the evaluated world geometry in millimetres.
Coordinates follow the generator's X right, station aft, Z up convention.
"""

import json
import re
from collections import Counter
from pathlib import Path
from time import perf_counter

import bmesh
import bpy
import numpy as np
from mathutils.bvhtree import BVHTree


def _studio(collection):
    prefix = re.match(r"\d+", collection.name)
    return prefix is not None and int(prefix.group()) >= 90


def _bounds(points):
    lo, hi = points.min(axis=0), points.max(axis=0)
    return {k: xyz.round(5).tolist() for k, xyz in
            (("min", lo), ("max", hi), ("size", hi - lo))}


def _inspect(obj):
    """Inspect modifier results without modifying the original or the evaluated mesh."""
    data = obj.data
    transform = obj.matrix_world
    determinant = transform.to_3x3().determinant()
    issues = {}
    if determinant < 0:
        issues["mirrored"] = True
    if determinant == 0:
        issues["singular_transform"] = True

    bm = bmesh.new(use_operators=False)
    try:
        bm.from_mesh(data)
        nonmanifold = sum(not e.is_manifold for e in bm.edges)
        inconsistent = sum(e.is_manifold and not e.is_contiguous for e in bm.edges)
        volume = bm.calc_volume(signed=True)*determinant*1e9 if not nonmanifold else None
    finally:
        bm.free()
    if nonmanifold:
        issues["nonmanifold_edges"] = nonmanifold
    if inconsistent:
        issues["inconsistent_winding_edges"] = inconsistent
    if volume is not None and volume <= 0:
        issues["nonpositive_volume_mm3"] = volume

    coords = np.empty(len(data.vertices)*3, dtype=np.float32)
    data.vertices.foreach_get("co", coords)
    matrix = np.asarray(transform, dtype=np.float64)
    points = (coords.reshape(-1, 3) @ matrix[:3, :3].T + matrix[:3, 3]) * [1000, -1000, 1000]
    data.calc_loop_triangles()
    indices = np.empty(len(data.loop_triangles)*3, dtype=np.int32)
    data.loop_triangles.foreach_get("vertices", indices)
    tris = indices.reshape(-1, 3)
    result = {"vertices": len(points), "triangles": len(tris), "signed_volume_mm3": volume}
    if not len(tris):
        issues["empty_mesh"] = True
        return result, issues, None
    result["bounds_mm"] = _bounds(points)
    a, b, c = points[tris].transpose(1, 0, 2)
    areas = np.linalg.norm(np.cross(b-a, c-a), axis=1)*.5
    bad = np.flatnonzero(areas <= 1e-9)
    if len(bad):
        issues["degenerate_triangles"] = len(bad)
        issues["first_degenerate_mm"] = a[bad[0]].round(5).tolist()
    tree = BVHTree.FromPolygons(points.tolist(), tris.tolist(), all_triangles=True)
    return result, issues, (points.min(axis=0), points.max(axis=0), tree)


def _assemblies(parts):
    """Sweep AABBs along X. Only test surface overlap between unjoined parts.

    A separate component can be an intentional moving part or a fully enclosed
    piece, so retain the names and bounds for visual review.
    """
    parent = {name: name for name in parts}

    def root(name):
        while parent[name] != name:
            parent[name] = parent[parent[name]]
            name = parent[name]
        return name

    active = []
    for name in sorted(parts, key=lambda key: parts[key][0][0]):
        lo, hi, tree = parts[name]
        active = [other for other in active if parts[other][1][0] >= lo[0]]
        for other in active:
            a, b, candidate = parts[other]
            if hi[1] < a[1] or lo[1] > b[1] or hi[2] < a[2] or lo[2] > b[2]:
                continue
            left, right = root(name), root(other)
            if left != right and tree.overlap(candidate):
                parent[left] = right
        active.append(name)

    groups = {}
    for name in parts:
        groups.setdefault(root(name), []).append(name)
    components = []
    for names in sorted(groups.values(), key=len, reverse=True):
        corners = np.array([corner for name in names for corner in parts[name][:2]])
        components.append({"meshes": len(names), "bounds_mm": _bounds(corners), "names": names})
    return components


def check(path):
    start = perf_counter()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    meshes, pivots, parts, findings = {}, {}, {}, {}
    materials, collections = Counter(), Counter()
    for source in sorted(bpy.context.scene.objects, key=lambda obj: obj.name):
        if source.type not in {"MESH", "EMPTY"} or any(map(_studio, source.users_collection)):
            continue
        obj = source.evaluated_get(depsgraph)
        name = source.name
        if source.type == "EMPTY":
            x, y, z = obj.matrix_world.translation
            pivots[name] = [round(v*1000, 5) for v in (x, -y, z)]
            continue
        collections.update(c.name for c in source.users_collection)
        materials.update(m.name for m in obj.data.materials if m)
        meshes[name], issues, part = _inspect(obj)
        if issues:
            findings[name] = issues
        if part is not None:
            parts[name] = part

    components = _assemblies(parts)
    corners = np.array([p for part in parts.values() for p in part[:2]])
    triangles = sum(m["triangles"] for m in meshes.values())
    totals = {"meshes": len(meshes), "vertices": sum(m["vertices"] for m in meshes.values()),
              "triangles": triangles, "materials": len(materials), "collections": len(collections),
              "pivots": len(pivots), "contact_components": len(components),
              "meshes_with_findings": len(findings)}
    report = {
        "source": bpy.data.filepath, "axes": ["X right", "station aft", "Z up"],
        "totals": totals, "bounds_mm": _bounds(corners) if parts else None,
        "pivots_mm": pivots, "meshes_by_collection": collections, "material_slots": materials,
        "findings": findings, "degenerate_area_limit_mm2": 1e-9,
        "surface_contact_components_largest_first": components,
        "meshes": meshes, "elapsed_s": round(perf_counter()-start, 3),
    }
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Aria audit in {report['elapsed_s']} s | {len(meshes)} meshes | {triangles} triangles | "
          f"{len(findings)} meshes flagged | {len(components)} contact components | {path}")
    return report
