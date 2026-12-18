"""MGS-17: mechanical and assembly audit of a Mega Stick master (runs inside Blender, on a host that can hold it).

    blender -b --factory-startup --disable-autoexec <master>.blend \\
        --python research/exploration/assembly_audit.py -- --variant <key> --out <dir> [--repaired] [--additions] [--frame N]

Complements design_audit.py (parts that touch nothing). With the master's own rigs, this reports:

- interference: a solid part buried in another solid part (more than DEPTH_M deep at INSIDE_SHARE of its sampled
  vertices), films excluded; each vertex is judged inside by the nearest surface's outward normal and confirmed
  by ray parity, so open or flipped meshes do not produce findings on their own;
- linkages: every control driven to both ends of its throw (the master's root properties and the GP123's
  throttle); a moving part that touches another part at rest (gap under TOUCH_M) and is more than SEPARATE_M away
  from it at an end has come apart (a pushrod leaving its horn); a moving part newly buried in a static one at an
  end has hit something (a surface striking structure);
- crank: the same collision check at CRANK_STEPS crank angles for the propeller, spinner and moving engine parts;
- clearance: the propeller tips' lowest point against the ground plane on the main and tail wheels (three-point)
  and with the fuselage datum level;
- dimensions: span, length, wing chord, tailplane span, fin height, propeller diameter and wheel diameters.

Writes <dir>/assembly-audit-<variant>.json. The master is never saved.
"""
from __future__ import annotations

import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "mega-stick"))
import derive_low as D  # noqa: E402
from design_audit import arg, world_mesh  # noqa: E402

DEPTH_M = 0.001
INSIDE_SHARE = 0.25
SAMPLES = 240
TOUCH_M = 0.0005
SEPARATE_M = 0.002
CRANK_STEPS = 8
# The throws tried at each end (degrees at the surface; the manual's high rates reach about 30 to 42 degrees).
CONTROLS = (
    ("ailerons", {"aleron_der_grados": 1.0, "aleron_izq_grados": -1.0}, (-30.0, 30.0)),
    ("elevator", {"elevador_grados": 1.0}, (-42.0, 42.0)),
    ("rudder", {"timon_direccion_grados": 1.0}, (-35.0, 35.0)),
    ("flaps", {"flap_der_grados": 1.0, "flap_izq_grados": 1.0}, (0.0, 40.0)),
)
NESTED = (  # (inner name pattern, outer name pattern): parts that sit inside others by design
    ("Combustible", "Tanque"), ("Combustible", "Manguera"), ("Combustible", "Pescante"), ("Cable", "Manga"),
    ("Cable", "Funda"), ("Varilla", "Guia"), ("Varilla", "Funda"),
)


def settle(scene, holder, **values):
    for key, value in values.items():
        holder[key] = value
    holder.update_tag()
    scene.frame_set(scene.frame_current)
    bpy.context.view_layer.update()


class Shapes:
    """World-space vertices, boxes and BVH trees of the visible parts, rebuilt for parts that moved."""

    def __init__(self, parts, depsgraph):
        self.parts = parts
        self.depsgraph = depsgraph
        self.verts, self.polys, self.lo, self.hi, self.trees = {}, {}, {}, {}, {}
        for obj in parts:
            self.load(obj)

    def load(self, obj):
        verts, polys = world_mesh(obj, self.depsgraph)
        self.verts[obj.name], self.polys[obj.name] = verts, polys
        self.lo[obj.name] = verts.min(0) if len(verts) else np.full(3, np.inf)
        self.hi[obj.name] = verts.max(0) if len(verts) else np.full(3, -np.inf)
        self.trees.pop(obj.name, None)

    def tree(self, name):
        if name not in self.trees:
            polys = self.polys[name]
            self.trees[name] = BVHTree.FromPolygons([Vector(v) for v in self.verts[name]], polys) if polys else None
        return self.trees[name]

    def overlap_boxes(self, a, b, pad=0.0):
        return bool(np.all(self.lo[a] <= self.hi[b] + pad) and np.all(self.hi[a] >= self.lo[b] - pad))

    def gap(self, a, b, limit):
        """Smallest distance from a's sampled vertices to b's surface (limit if none closer)."""
        tree = self.tree(b)
        if tree is None:
            return limit
        best = limit
        for v in sample(self.verts[a]):
            hit = tree.find_nearest(Vector(v), best)
            if hit[0] is not None and hit[3] < best:
                best = hit[3]
        return best

    def buried(self, a, b, depth):
        """Share of a's sampled vertices more than `depth` inside b (nearest-normal test confirmed by ray parity)."""
        tree = self.tree(b)
        if tree is None:
            return 0.0
        points = sample(self.verts[a])
        inside = 0
        for v in points:
            p = Vector(v)
            hit = tree.find_nearest(p)
            if hit[0] is None or hit[3] < depth or (p - hit[0]).dot(hit[1]) >= 0.0:
                continue
            if parity(tree, p):
                inside += 1
        return inside / max(len(points), 1)


def sample(verts):
    if len(verts) <= SAMPLES:
        return verts
    return verts[np.linspace(0, len(verts) - 1, SAMPLES).astype(int)]


def parity(tree, point):
    """Odd number of surface crossings along +X: the point is inside a closed surface."""
    direction = Vector((1.0, 0.0, 0.0))
    origin = point.copy()
    crossings = 0
    for _ in range(64):
        hit = tree.ray_cast(origin, direction)
        if hit[0] is None:
            break
        crossings += 1
        origin = hit[0] + direction * 1e-6
    return crossings % 2 == 1


def is_prop(o):  # the propeller and spinner turn with the prop shaft (derive_low.classify)
    return "V59_EJE_HELICE" in D.ancestors(o)


def is_main_wheel(o):  # the strap gear's wheels, or the low wings' wing-mounted retract wheels
    return any(n.startswith("G08_Eje_giro") for n in D.ancestors(o)) or o.name.startswith(D.R168_WHEEL)


def is_tail_wheel(o):
    return o.name.startswith(D.TAILWHEEL_PARTS) or any(n.startswith("G09_") for n in D.ancestors(o))


def nested(a, b):
    return any(i in a and o in b for i, o in NESTED)


def collisions(shapes, movers, statics, depth):
    """{(mover, static): share} for movers buried in statics (or statics in movers) past `depth`."""
    found = {}
    for a in movers:
        for b in statics:
            if a == b or not shapes.overlap_boxes(a, b) or nested(a, b) or nested(b, a):
                continue
            share = max(shapes.buried(a, b, depth), shapes.buried(b, a, depth))
            if share >= INSIDE_SHARE:
                found[(a, b)] = round(share, 3)
    return found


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
    scene = bpy.data.scenes["Scene"]
    if arg("--frame"):  # e.g. the retracts' stowed pose (frame 100 in the delivery's retract masters)
        scene.frame_set(int(arg("--frame")))
        bpy.context.view_layer.update()
    repairs = D.apply_repairs(spec, interior=True) if arg("--repaired") else []
    if arg("--additions"):  # the exploration pack's generated parts (D-tube sheeting, control-surface trusses)
        import airframe_additions
        for step in (lambda: airframe_additions.d_tube(scene, root, D.UNIT_M), lambda: airframe_additions.control_trusses(D.UNIT_M)):
            try:
                print("AUDIT additions", step()[1])
            except Exception as error:
                print("AUDIT additions failed:", error)
    unit = D.UNIT_M
    parts = sorted((o for o in scene.objects if o.type == "MESH" and o.visible_get() and D.ROOT_NAME in D.ancestors(o)),
                   key=lambda o: o.name)
    solids = [o for o in parts if not (D.is_covering(o) and all(D.is_covering_material(s.material)
                                                                   for s in o.material_slots if s.material))]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    shapes = Shapes(solids, depsgraph)
    names = [o.name for o in solids]
    depth = DEPTH_M / unit
    report = {"schema": "openrc-mega-stick-assembly-audit v1", "variant": variant, "master": spec["file"],
              "repaired": bool(repairs), "parts": len(parts), "solids": len(solids),
              "thresholds_m": {"depth": DEPTH_M, "touch": TOUCH_M, "separate": SEPARATE_M}, "inside_share": INSIDE_SHARE}

    # 1. Interference at rest.
    rest = []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if not shapes.overlap_boxes(a, b) or nested(a, b) or nested(b, a):
                continue
            share_ab, share_ba = shapes.buried(a, b, depth), shapes.buried(b, a, depth)
            if max(share_ab, share_ba) >= INSIDE_SHARE:
                inner, outer, share = (a, b, share_ab) if share_ab >= share_ba else (b, a, share_ba)
                rest.append({"inner": inner, "outer": outer, "share": round(share, 3)})
    report["interference"] = sorted(rest, key=lambda r: -r["share"])
    print("AUDIT interference", len(rest))

    # 2. Linkages and surface strikes at each end of every throw.
    rest_matrix = {o.name: o.matrix_world.copy() for o in solids}
    rest_shapes = {n: (shapes.verts[n], shapes.polys[n], shapes.lo[n], shapes.hi[n]) for n in names}
    touching_rest = {}
    linkage = []
    for control, props, ends in CONTROLS:
        if not all(p in root.keys() for p in props):
            continue
        original = {p: root[p] for p in props}
        for end in ends:
            settle(scene, root, **{p: end * s for p, s in props.items()})
            moved = [o for o in solids if (o.matrix_world.translation - rest_matrix[o.name].translation).length > 1e-7
                     or not o.matrix_world.to_3x3().normalized() == rest_matrix[o.name].to_3x3().normalized()]
            moved_names = {o.name for o in moved}
            for o in moved:
                shapes.load(o)
            statics = [n for n in names if n not in moved_names]
            for m in moved_names:
                # Contacts at rest, measured once per moving part.
                if m not in touching_rest:
                    saved = (shapes.verts[m], shapes.polys[m], shapes.lo[m], shapes.hi[m])
                    shapes.verts[m], shapes.polys[m], shapes.lo[m], shapes.hi[m] = rest_shapes[m]
                    shapes.trees.pop(m, None)
                    touching_rest[m] = [n for n in names if n != m and shapes.overlap_boxes(m, n, TOUCH_M / unit)
                                        and shapes.gap(m, n, 1.0) * unit < TOUCH_M]
                    shapes.verts[m], shapes.polys[m], shapes.lo[m], shapes.hi[m] = saved
                    shapes.trees.pop(m, None)
                for n in touching_rest[m]:
                    if n in moved_names:
                        continue
                    gap = min(shapes.gap(m, n, 1.0), shapes.gap(n, m, 1.0)) * unit
                    if gap > SEPARATE_M:
                        linkage.append({"control": control, "end": end, "kind": "separates", "moving": m, "from": n,
                                        "gap_m": round(gap, 4)})
            for (m, s), share in collisions(shapes, moved_names, statics, depth).items():
                linkage.append({"control": control, "end": end, "kind": "strikes", "moving": m, "static": s, "share": share})
            settle(scene, root, **original)
            for o in moved:
                shapes.verts[o.name], shapes.polys[o.name], shapes.lo[o.name], shapes.hi[o.name] = rest_shapes[o.name]
                shapes.trees.pop(o.name, None)
    # Rest-state strikes are already interference: keep only what a throw adds.
    rest_pairs = {(r["inner"], r["outer"]) for r in rest} | {(r["outer"], r["inner"]) for r in rest}
    report["linkage"] = [f for f in linkage if f["kind"] == "separates" or (f["moving"], f["static"]) not in rest_pairs]
    print("AUDIT linkage", len(report["linkage"]))

    # 3. Crank sweep.
    crank = bpy.data.objects.get("GP123_Ciguenal")
    crank_findings = []
    if crank is not None:
        action = crank.animation_data.action if crank.animation_data else None
        if crank.animation_data:
            crank.animation_data.action = None
        start = crank.rotation_euler[1]
        for k in range(1, CRANK_STEPS):
            crank.rotation_euler[1] = start + 2 * math.pi * k / CRANK_STEPS
            crank.update_tag()
            settle(scene, root)
            moved = [o for o in solids if (o.matrix_world.translation - rest_matrix[o.name].translation).length > 1e-7
                     or not o.matrix_world.to_3x3().normalized() == rest_matrix[o.name].to_3x3().normalized()]
            for o in moved:
                shapes.load(o)
            moved_names = {o.name for o in moved}
            statics = [n for n in names if n not in moved_names]
            for (m, s), share in collisions(shapes, moved_names, statics, depth).items():
                if (m, s) not in rest_pairs:
                    crank_findings.append({"angle_deg": round(360.0 * k / CRANK_STEPS, 1), "moving": m, "static": s,
                                           "share": share})
            for o in moved:
                shapes.verts[o.name], shapes.polys[o.name], shapes.lo[o.name], shapes.hi[o.name] = rest_shapes[o.name]
                shapes.trees.pop(o.name, None)
        crank.rotation_euler[1] = start
        if action is not None:
            crank.animation_data.action = action
        settle(scene, root)
    report["crank"] = crank_findings
    print("AUDIT crank", len(crank_findings))

    # 4. Clearance and 5. dimensions, in metres in the root frame (+X aft, Y span, Z up).
    def box(test):
        chosen = [o.name for o in solids if test(o)]
        if not chosen:
            return None
        lo = np.min([shapes.lo[n] for n in chosen], 0) * unit
        hi = np.max([shapes.hi[n] for n in chosen], 0) * unit
        return lo, hi
    everything = np.min([shapes.lo[n] for n in names], 0) * unit, np.max([shapes.hi[n] for n in names], 0) * unit
    dims = {"span_m": round(float(everything[1][1] - everything[0][1]), 4),
            "length_m": round(float(everything[1][0] - everything[0][0]), 4),
            "height_m": round(float(everything[1][2] - everything[0][2]), 4)}
    for key, test in (("propeller", is_prop), ("main_wheels", is_main_wheel), ("tail_wheel", is_tail_wheel),
                      ("stabilizer", lambda o: "Estabilizador" in o.name), ("fin", lambda o: "Deriva" in o.name)):
        b = box(test)
        if b is not None:
            dims[key] = {"lo_m": [round(float(v), 4) for v in b[0]], "hi_m": [round(float(v), 4) for v in b[1]]}
    report["dimensions"] = dims
    prop = box(is_prop)
    mains = box(is_main_wheel)
    tail = box(is_tail_wheel)
    if prop and mains and tail:
        ground_main, ground_tail = mains[0][2], tail[0][2]
        x_main, x_tail = (mains[0][0] + mains[1][0]) / 2, (tail[0][0] + tail[1][0]) / 2
        x_prop = (prop[0][0] + prop[1][0]) / 2
        slope = (ground_tail - ground_main) / (x_tail - x_main)
        ground_at_prop = ground_main + slope * (x_prop - x_main)
        prop_disc = (prop[1][2] - prop[0][2]) / 2
        hub = (prop[0][2] + prop[1][2]) / 2
        tilt = math.atan(slope)
        report["clearance"] = {
            "three_point_m": round(float(hub - prop_disc - ground_at_prop), 4),
            "level_m": round(float(hub - prop_disc - ground_main), 4),
            "ground_angle_deg": round(math.degrees(tilt), 2),
            "note": "propeller tip below the hub against the line through the main and tail wheel bottoms (three-point) "
                    "and against the main wheels' bottom with the datum level (tail raised)"}
    path = os.path.join(out, "assembly-audit-%s.json" % variant)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(report, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    print("ASSEMBLY_AUDIT_DONE", variant, len(report["interference"]), "interference", len(report["linkage"]),
          "linkage", len(crank_findings), "crank")


if __name__ == "__main__":
    main()
