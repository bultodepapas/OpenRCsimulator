"""MGS-16 / XPL-09: find parts of a Mega Stick master that touch nothing (floating hardware, gaps).

Run inside the pinned Blender on a host that can hold the master (about 8 GB):

    blender -b --factory-startup --disable-autoexec <master>.blend \\
        --python research/exploration/design_audit.py -- --variant <key> --out <dir> [--repaired]

A visible part whose bounding box, padded by TOUCH_M, meets no other part's box is a candidate; its gap is then
measured exactly as the nearest distance from its vertices to the surfaces of the parts around it. Parts farther
than GAP_M from everything are reported. --repaired applies derive_low.apply_repairs first, to check a repair.
Writes <dir>/design-audit-<variant>.json. The master is never saved.
"""
from __future__ import annotations

import json
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mega-stick"))
import derive_low as D  # noqa: E402

TOUCH_M = 0.001  # boxes padded by 1 mm
GAP_M = 0.0015  # a part more than 1.5 mm from every other part floats
NEIGHBOUR_M = 0.08  # surfaces searched within 80 mm of a candidate
MAX_SAMPLES = 1500  # vertices per candidate used for the exact gap


def arg(name, default=None):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if name not in argv:
        return default
    index = argv.index(name)
    return True if index + 1 >= len(argv) or argv[index + 1].startswith("--") else argv[index + 1]


def world_mesh(obj, depsgraph):
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    verts = np.empty(len(mesh.vertices) * 3, np.float64)
    mesh.vertices.foreach_get("co", verts)
    verts = verts.reshape(-1, 3)
    matrix = np.array(obj.matrix_world)
    verts = verts @ matrix[:3, :3].T + matrix[:3, 3]
    polys = [tuple(p.vertices) for p in mesh.polygons]
    evaluated.to_mesh_clear()
    return verts, polys


def main():
    variant = arg("--variant", "high_wing")
    out = arg("--out")
    spec = D.VARIANTS[variant]
    if D.file_sha256(bpy.data.filepath) != spec["sha256"]:
        raise SystemExit("unpinned master for " + variant)
    os.makedirs(out, exist_ok=True)
    root = bpy.data.objects[D.ROOT_NAME]
    root.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    repairs = D.apply_repairs(spec, interior=True) if arg("--repaired") else []
    scene = bpy.data.scenes["Scene"]
    parts = sorted((o for o in scene.objects if o.type == "MESH" and o.visible_get() and D.ROOT_NAME in D.ancestors(o)),
                   key=lambda o: o.name)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    unit = D.UNIT_M
    lows, highs, geometry = [], [], {}
    for obj in parts:
        verts, polys = world_mesh(obj, depsgraph)
        geometry[obj.name] = (verts, polys)
        if len(verts) == 0:
            lows.append([np.inf] * 3)
            highs.append([-np.inf] * 3)
        else:
            lows.append(verts.min(0))
            highs.append(verts.max(0))
    lows, highs = np.array(lows), np.array(highs)
    pad = TOUCH_M / unit
    findings = []
    trees = {}

    def tree(name):
        if name not in trees:
            verts, polys = geometry[name]
            trees[name] = BVHTree.FromPolygons([Vector(v) for v in verts], polys) if polys else None
        return trees[name]
    for i, obj in enumerate(parts):
        verts, polys = geometry[obj.name]
        if len(verts) == 0:
            continue
        touching = np.all(lows <= highs[i] + pad, axis=1) & np.all(highs >= lows[i] - pad, axis=1)
        touching[i] = False
        if touching.any():
            continue
        reach = NEIGHBOUR_M / unit
        near = np.all(lows <= highs[i] + reach, axis=1) & np.all(highs >= lows[i] - reach, axis=1)
        near[i] = False
        samples = verts if len(verts) <= MAX_SAMPLES else verts[np.linspace(0, len(verts) - 1, MAX_SAMPLES).astype(int)]
        gap, nearest = np.inf, ""
        for j in np.nonzero(near)[0]:
            other = tree(parts[j].name)
            if other is None:
                continue
            for v in samples:
                hit = other.find_nearest(Vector(v), gap)
                if hit[0] is not None and hit[3] < gap:
                    gap, nearest = hit[3], parts[j].name
        gap_m = gap * unit
        if gap_m > GAP_M:
            centre = (lows[i] + highs[i]) / 2
            findings.append({"part": obj.name, "gap_m": None if not np.isfinite(gap_m) else round(float(gap_m), 5),
                             "nearest": nearest, "centre_units": [round(float(c), 3) for c in centre],
                             "parents": D.ancestors(obj)[:3]})
    findings.sort(key=lambda f: (-(f["gap_m"] or 1e9), f["part"]))
    report = {"schema": "openrc-mega-stick-design-audit v1", "variant": variant, "master": spec["file"],
              "repaired": bool(repairs), "repairs": repairs, "parts": len(parts),
              "touch_m": TOUCH_M, "gap_m": GAP_M, "neighbour_m": NEIGHBOUR_M, "floating": findings}
    path = os.path.join(out, "design-audit-%s.json" % variant)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(report, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    print("DESIGN_AUDIT_DONE", variant, len(parts), "parts", len(findings), "floating")


if __name__ == "__main__":
    main()
