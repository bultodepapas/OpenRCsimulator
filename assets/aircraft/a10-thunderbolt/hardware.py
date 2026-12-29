"""Run Blender in background with -P hardware.py -- DELIVERY. Inspect the GLB only."""

import hashlib
import json
import sys
from math import radians, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def triangles(obj):
    """Transformed, indexed triangles in Blender right/nose/up millimetres."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    points = np.array([tuple(v.co) for v in mesh.vertices])
    transform = np.array(obj.matrix_world)
    points = (points @ transform[:3, :3].T + transform[:3, 3]) * 1000
    faces = np.array([tuple(t.vertices) for t in mesh.loop_triangles])
    materials = np.array([mesh.materials[t.material_index].name for t in mesh.loop_triangles])
    return points[faces], materials


def components(faces):
    # The importer can split vertices on normal and material boundaries.
    # Weld exactly identical positions, never across objects.
    labels = {}
    links = {}
    for i, tri in enumerate(faces):
        for v in tri:
            links.setdefault(tuple(v), []).append(i)
    for start in range(len(faces)):
        if start in labels:
            continue
        stack = [start]
        group = []
        while stack:
            i = stack.pop()
            if i in labels:
                continue
            labels[i] = start
            group.append(i)
            for v in faces[i]:
                stack.extend(links.pop(tuple(v), []))
        yield faces[group]


def clip_area(a, b, normal):
    """Sutherland-Hodgman intersection projected onto the dominant plane."""
    axis = int(np.argmax(abs(normal)))
    subject = list(np.delete(a, axis, axis=1))
    clip = np.delete(b, axis, axis=1)

    def cross(x, y):
        return x[0] * y[1] - x[1] * y[0]

    if cross(clip[1] - clip[0], clip[2] - clip[0]) < 0:
        clip = clip[::-1]
    for j, end in enumerate(clip):
        start = clip[j - 1]
        out = []
        for i, q in enumerate(subject):
            p = subject[i - 1]
            u, v = cross(end - start, p - start), cross(end - start, q - start)
            if (u < 0) != (v < 0):
                out.append(p + (q - p) * (u / (u - v)))
            if v >= 0:
                out.append(q)
        subject = out
    return abs(sum(cross(subject[i - 1], q) for i, q in enumerate(subject))) / (
        2 * abs(normal[axis])
    )


def planar_check(obj, arch_ends=False):
    faces, mats = triangles(obj)
    if arch_ends:
        # The seal and arch ends lie on transverse X planes at the
        # forward and aft feet. Isolate those planar end triangles.
        on_end = (np.ptp(faces[:, :, 0], axis=1) < 0.0001) & np.isin(mats, ["dark", "black"])
        faces, mats = faces[on_end], mats[on_end]
    normals = np.cross(faces[:, 1] - faces[:, 0], faces[:, 2] - faces[:, 0])
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    low, high = faces.min(axis=1), faces.max(axis=1)
    hits = []
    count = 0
    # Test every pair, including shells joined by a coincident vertex.
    for i, n in enumerate(normals):
        ok = (normals @ n) > 1 - 1e-7
        ok[: i + 1] = False
        ok &= np.all((low <= high[i] + 0.001) & (high >= low[i] - 0.001), axis=1)
        for j in np.flatnonzero(ok):
            if np.max(abs((faces[j] - faces[i, 0]) @ n)) > 0.001:
                continue
            count += 1
            area = clip_area(faces[i], faces[j], n)
            if area > 0.001:
                hits.append(
                    dict(
                        triangles=[i, int(j)],
                        materials=[str(mats[i]), str(mats[j])],
                        area_mm2=area,
                        normal=n.tolist(),
                    )
                )
    return dict(
        triangles=len(faces),
        coplanar_pairs=count,
        significant_pairs=hits,
        plane_tolerance_mm=0.001,
        pair_area_floor_mm2=0.001,
        overlap_mm2=sum(h["area_mm2"] for h in hits),
        ok=bool(len(faces) and count and not hits),
    )


def tree(faces):
    points = faces.reshape(-1, 3)
    indices = np.arange(len(points)).reshape(-1, 3)
    return BVHTree.FromPolygons(points.tolist(), indices.tolist(), all_triangles=True)


def bow_check(frame, hull):
    faces, mats = triangles(frame)
    support = tree(faces[mats == "dark"])
    blockers = tree(np.concatenate((faces[mats != "alloy"], triangles(hull)[0])))
    records = []
    for ball in components(faces[mats == "alloy"]):
        vertices = np.unique(ball.reshape(-1, 3), axis=0)
        center = vertices.mean(axis=0)
        # The transverse hoop heads are larger than the divider and
        # sill studs. This also selects the older 8-segment R2 heads.
        if not (600 < center[1] < 700 and np.ptp(vertices, axis=0).min() > 2.30):
            continue
        exposed = []
        for v in vertices:
            p = Vector(v.tolist())
            d = Vector((v - center).tolist()).normalized()
            # A ray from outside must reach the head before any opaque
            # hoop, seal, rail or hull. Transparent glazing is excluded.
            _, _, index, distance = blockers.ray_cast(p + d * 3000, -d)
            if index is None or distance > 3000.001:
                exposed.append(blockers.find_nearest(p)[3])
        records.append(
            dict(
                center_mm=center.tolist(),
                samples=len(vertices),
                visible_samples=len(exposed),
                max_exposure_mm=max(exposed, default=0.0),
                seated=bool(support.overlap(tree(ball))),
            )
        )
    records.sort(key=lambda item: item["center_mm"][0])
    minimum = min((r["max_exposure_mm"] for r in records), default=0.0)
    return dict(
        heads=records,
        head_count=len(records),
        min_visible_cap_mm=minimum,
        ok=bool(len(records) == 15 and all(r["seated"] for r in records) and minimum > 0.001),
    )


def wing_check(objects):
    groups = {}
    for kind in ("aileron", "flap_inner", "flap_outer"):
        for side in ("left", "right"):
            key = f"{kind}_{side}_hinge"
            hinge = objects[key]
            leaf = objects[f"{kind.title()}_{side}"]
            basis = np.asarray(hinge.matrix_world)
            origin = basis[:3, 3] * 1000
            axis = basis[:3, 0] / np.linalg.norm(basis[:3, 0])
            faces, mats = triangles(leaf)
            pins = []
            for rod in components(faces[mats == "steel"]):
                # Split the two end rings on the span axis. Ailerons also
                # contain two thinner aft rods joining the closed leaves.
                v = np.unique(rod.reshape(-1, 3), axis=0)
                positive = (v - v.mean(axis=0)) @ axis > 0
                caps = (v[positive], v[~positive])
                centers = np.array([cap.mean(axis=0) for cap in caps])
                radius = np.mean(
                    [np.linalg.norm(cap - c, axis=1).mean() for cap, c in zip(caps, centers)]
                )
                if radius < 3.7:
                    continue
                offsets = np.linalg.norm(np.cross(centers - origin, axis), axis=1)
                # Exact chord swept by each end centre about local X at ±10°.
                pins.append(
                    dict(
                        radius_mm=float(radius),
                        cap_centers_mm=centers.tolist(),
                        axis_offsets_mm=offsets.tolist(),
                        displacement_at_10_deg_mm=(2 * offsets * sin(radians(5))).tolist(),
                    )
                )
            groups[key] = dict(parent_matches=leaf.parent == hinge, pins=pins)
    worst = max(
        (max(pin["axis_offsets_mm"]) for g in groups.values() for pin in g["pins"]), default=0
    )
    return dict(
        hinges=groups,
        max_axis_error_mm=worst,
        tolerance_mm=0.01,
        ok=bool(
            all(g["parent_matches"] and len(g["pins"]) == 2 for g in groups.values())
            and worst < 0.01
        ),
    )


def contour_checks(objects):
    """Measure transverse cuts on the imported surfaces in the drawing frame."""
    unit = 2552 / 1078

    def draw(name, mat=None):
        tris, m = triangles(objects[name])
        if mat is not None:
            tris = tris[m == mat]
        return tris * [1 / unit, -1 / unit, 1 / unit] + [0, 455, 0]

    def cut(tris, axis, station):
        # Linear interpolation along both edges crossing the requested plane.
        a = tris.reshape(-1, 3)
        b = np.roll(tris, 1, axis=1).reshape(-1, 3)
        crosses = (a[:, axis] <= station) != (b[:, axis] <= station)
        a, b = a[crosses], b[crosses]
        t = (station - a[:, axis]) / (b[:, axis] - a[:, axis])
        return a + (b - a) * t[:, None]

    def limits(values):
        return [round(float(f(values)), 4) for f in (min, max)]

    def contour(side):
        sign = 1 if side == "right" else -1
        skin = draw("Wing_" + side, "skin")
        wing = {s: limits(cut(skin, 0, s * sign)[:, 2]) for s in [400, 480, 550, 560, 587.95]}
        body = draw("Fuselage", "skin")
        elevator = draw("Elevator_" + side, "skin")
        clearance = {}
        for st in (1021, 1058):
            inner = min(abs(cut(elevator, 1, st)[:, 0]))
            outer = max(abs(cut(body, 1, st)[:, 0]))
            clearance[st] = round(float(inner - outer), 4)
        engine = draw("TF34_" + side, "skin")
        # Select the exposed perimeter by mesh boundary, independent
        # of the tilt of the lip or the slope of the outer cowling.
        edges = np.concatenate([engine[:, [i, (i + 1) % 3]] for i in range(3)])
        points, indices = np.unique(edges.reshape(-1, 3), axis=0, return_inverse=True)
        pairs, count = np.unique(
            np.sort(indices.reshape(-1, 2), axis=1), axis=0, return_counts=True
        )
        boundary = points[np.unique(pairs[count == 1])]
        aft = boundary[boundary[:, 1] > 800]
        lip = [float(aft[i, 1]) for i in (np.argmax(aft[:, 2]), np.argmin(aft[:, 2]))]
        # Isolate the leading shelf and the lower saddle by their endpoints.
        shelf = max(components(draw("TF34_" + side, "dark")), key=lambda a: np.ptp(a[:, :, 1]))
        saddle = next(
            c
            for c in components(draw("Wing_" + side))
            if abs(c[:, :, 1].min() - 489) < 0.01 and abs(c[:, :, 1].max() - 690) < 0.01
        )
        joins = {}
        for s in (575, 610, 635, 655):
            cs = cut(saddle, 1, s)
            outer = max(abs(cut(body, 1, s)[:, 0]))
            record = dict(
                saddle_z=limits(cs[:, 2]),
                hull_overlap_x=round(float(outer - min(abs(cs[:, 0]))), 4),
            )
            if s > 590:
                # The shelf is a closed shell. Test for a direct contact with
                # the saddle in the cut, independently of the common hull.
                strips = cut(shelf, 1, s)
                record["shelf_z"] = limits(strips[:, 2])

                def intersects(pairs, others):
                    def orient(a, b, c):
                        u, v = b - a, c - a
                        return u[..., 0] * v[..., 2] - u[..., 2] * v[..., 0]

                    a, b = pairs.reshape(-1, 2, 3).transpose(1, 0, 2)
                    u, v = others.reshape(-1, 2, 3).transpose(1, 0, 2)
                    a, b = a[:, None, :], b[:, None, :]
                    return bool(
                        (
                            (orient(a, b, u) * orient(a, b, v) < 0)
                            & (orient(u, v, a) * orient(u, v, b) < 0)
                        ).any()
                    )

                record["shelf_meets_saddle"] = intersects(cs, strips)
            joins[s] = record
        return dict(
            wing_skin_z=wing, elevator_gap_x=clearance, outer_lip_s_top_bottom=lip, shoulder=joins
        )

    hood = draw("Canopy_Plexiglass")
    glass = {s: round(float(max(cut(hood, 1, s)[:, 2])), 4) for s in (176, 220, 272, 295)}
    # Count the first material hit by a bundle of rays fired down each
    # cheek aperture. Leave the rolled liner itself outside the sample.
    nose, labels = triangles(objects["Nose_and_antennas"])
    tree_nose = tree(nose * [1 / unit, -1 / unit, 1 / unit] + [0, 455, 0])

    def throat(port):
        counts = {}
        d = Vector((0, 1, 0) if port else (-5, 21, 0)).normalized()
        axis = Vector((d[1], -d[0], 0))
        center = Vector((-49.4, 298.8, 15.6) if port else (51, 299, 14))
        for i in range(-12, 13):
            for j in range(-12, 13):
                a, b = i / 12, j / 12
                n = 4 if port else 2
                if a**n + b**n > 1:
                    continue
                p = (
                    center
                    + axis * a * (2.26 if port else 4.35)
                    + Vector((0, 0, b * (2.98 if port else 4.35)))
                )
                _, _, idx, _ = tree_nose.ray_cast(p - d * 2, d, 8)
                mat = str(labels[idx]) if idx is not None else "miss"
                counts[mat] = counts.get(mat, 0) + 1
        return counts

    return dict(
        drawing_unit_mm=unit,
        glass_crown=glass,
        left=contour("left"),
        right=contour("right"),
        port_throat=throat(True),
        starboard_throat=throat(False),
    )


def main():
    out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    glb = out / "export/A-10.glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    bpy.context.view_layer.update()
    objects = bpy.context.scene.objects
    fork = planar_check(objects["Nose_fork"])
    ends = planar_check(objects["Canopy_Fairing"], True)
    print("ARCH", ends["triangles"], ends["overlap_mm2"], flush=True)
    bow = bow_check(objects["Canopy_Fairing"], objects["Fuselage"])
    wing = wing_check(objects)
    report = dict(
        glb_sha256=hashlib.sha256(glb.read_bytes()).hexdigest(),
        axes="Blender right, nose, up in mm",
        contour_samples=contour_checks(objects),
        T02=fork,
        canopy_end_caps=ends,
        T06=bow,
        T07=wing,
        ok=ends["ok"] and fork["ok"] and bow["ok"] and wing["ok"],
    )
    (out / "hardware.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
    print(
        "T02 fork overlap mm²",
        fork["overlap_mm2"],
        "pairs",
        len(fork["significant_pairs"]),
        flush=True,
    )
    print(
        "T06 bow heads",
        bow["head_count"],
        "minimum visible cap mm",
        bow["min_visible_cap_mm"],
        "seated",
        sum(h["seated"] for h in bow["heads"]),
        flush=True,
    )
    print(
        "T07 wing pin maximum offset mm",
        wing["max_axis_error_mm"],
        "pins",
        sum(len(g["pins"]) for g in wing["hinges"].values()),
        flush=True,
    )
    if not report["ok"]:
        raise RuntimeError("Hardware check failed, see hardware.json")


if __name__ == "__main__":
    main()
