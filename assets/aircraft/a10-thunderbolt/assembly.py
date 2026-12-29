"""Find per-shell mount chains in the editable Blender scene, including hardware."""

from collections import defaultdict
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def shells(obj):
    me = obj.data
    points = [obj.matrix_world @ v.co for v in me.vertices]
    links = defaultdict(list)
    for edge in me.edges:
        a, b = edge.vertices
        links[a].append(b)
        links[b].append(a)
    ids = {}
    for start in range(len(points)):
        if start in ids:
            continue
        pending = [start]
        while pending:
            k = pending.pop()
            if k not in ids:
                ids[k] = start
                pending.extend(links[k])
    faces = defaultdict(list)
    for t in me.loop_triangles:
        faces[ids[t.vertices[0]]].append(t.vertices[:])
    for start, tris in faces.items():
        vs = sorted({v for tri in tris for v in tri})
        coords = [points[v] for v in vs]
        indices = {j: i for i, j in enumerate(vs)}
        bvh = BVHTree.FromPolygons(
            coords, [[indices[k] for k in tri] for tri in tris], all_triangles=True
        )
        lo, hi = (Vector([op(p[k] for p in coords) for k in range(3)]) for op in (min, max))
        label = obj.name + "." + str(start)
        # Contact between fasteners and their supports is expected. Within
        # a single shell, crossing non-neighbour triangles indicate a fold.
        crossings = [
            (i, j) for i, j in bvh.overlap(bvh) if i < j and not set(tris[i]).intersection(tris[j])
        ]
        if crossings:
            print(
                "FOLD",
                label,
                len(crossings),
                list((min(tris[a]), min(tris[b])) for a, b in crossings[:2]),
                flush=True,
            )
        yield label, lo, hi, bvh, len(crossings)


def inspect(objects):
    parts = sorted((part for obj in objects for part in shells(obj)), key=lambda part: part[1].x)
    connected = defaultdict(set)
    for i, (name, lo, hi, tree, points) in enumerate(parts):
        for label, a, b, other, _ in parts[i + 1 :]:
            if a.x > hi.x:
                break
            if b.y < lo.y or a.y > hi.y or a.z > hi.z or b.z < lo.z:
                continue
            if tree.overlap(other):
                connected[label].add(name)
                connected[name].add(label)

    def visit(start):
        pending = [start]
        seen = set()
        while pending:
            key = pending.pop()
            if key in seen:
                continue
            seen.add(key)
            pending.extend(connected[key] - seen)
        return seen

    attached = visit("Fuselage.0")
    islands = []
    for name, lo, hi, tree, points in parts:
        if name in attached:
            continue
        group = visit(name)
        attached.update(group)
        c = (lo + hi) * 0.5
        islands.append(
            dict(
                first=name,
                count=len(group),
                center_mm=[round(1000 * k, 2) for k in c],
                extent_mm=[round(1000 * k, 2) for k in hi - lo],
            )
        )
    return dict(shells=len(parts), isolated=islands, folds={p[0]: p[4] for p in parts if p[4]})


def painted_frames(doc, data):
    """Read the exported GLB attributes directly, before reimport can rebuild them."""
    import numpy as np

    def attribute(index):
        a = doc["accessors"][index]
        v = doc["bufferViews"][a["bufferView"]]
        dtype = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]])
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.ndarray(
            (a["count"], width),
            dtype,
            data,
            v.get("byteOffset", 0) + a.get("byteOffset", 0),
            strides=(v.get("byteStride", width * dtype.itemsize), dtype.itemsize),
        )

    result = {}
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            indices = attribute(p["indices"]).reshape(-1, 3)
            attrs = p["attributes"]
            pa, pb, pc = attribute(attrs["POSITION"]).astype(float)[indices.T]
            face_normal = np.cross(pb - pa, pc - pa)
            corner_normal = attribute(attrs["NORMAL"])[indices]
            assert ((corner_normal * face_normal[:, None, :]).sum(axis=2) > 0).all(), mesh["name"]
            if doc["materials"][p["material"]]["name"] != "skin":
                continue
            attrs = p["attributes"]
            uv, n, t = [
                attribute(attrs[k]).astype(float) for k in ("TEXCOORD_0", "NORMAL", "TANGENT")
            ]
            assert all(np.isfinite(a).all() for a in (uv, n, t))
            assert uv.min() >= 0 and uv.max() <= 1 and (abs(t[:, 3]) == 1).all()
            nt = abs((n * t[:, :3]).sum(axis=1))
            error = max(abs(np.linalg.norm(a, axis=1) - 1).max() for a in (n, t[:, :3]))
            a, b, c = uv[attribute(p["indices"]).reshape(-1, 3).T]
            area = abs((b - a)[:, 0] * (c - a)[:, 1] - (b - a)[:, 1] * (c - a)[:, 0])
            transform = np.stack((b - a, c - a), axis=1)
            winding = np.sign(np.linalg.det(transform))[:, None] * t[indices, 3]
            lengths = np.linalg.norm(face_normal, axis=1)
            shape = np.linalg.solve(transform, np.stack((pb - pa, pc - pa), axis=1))
            first, last = np.linalg.svd(shape, compute_uv=False).T
            stretch = first / last
            result[mesh["name"]] = dict(
                reversed_corners=int((winding != -1).sum()),
                max_stretch=float(stretch.max()),
                pct_area_stretch_over_3=float(100 * lengths[stretch > 3].sum() / lengths.sum()),
                triangles=len(area),
                collapsed=int((area < 1e-10).sum()),
                max_dot=float(nt.max()),
                max_unit_error=float(error),
            )
    return result


def skin_contacts(moving, others):
    """Compare painted shells. Metal hinge pins intentionally meet both sides."""

    def tree(obj):
        indices = {i for i, m in enumerate(obj.data.materials) if m.name == "skin"}
        tris = [t.vertices[:] for t in obj.data.loop_triangles if t.material_index in indices]
        if tris:
            return BVHTree.FromPolygons(
                [obj.matrix_world @ v.co for v in obj.data.vertices], tris, all_triangles=True
            )

    active = tree(moving)
    return [
        o.name
        for o in others
        if o != moving and o.type == "MESH" and (static := tree(o)) and static.overlap(active)
    ]


def cover_sections(scene):
    """Measure exposed height and buried foot at the sill and both cowl strips."""
    from body import hood_rings
    from kit import D, world

    def surface(name, material):
        obj = scene.objects[name]
        tris = [
            t.vertices[:]
            for t in obj.data.loop_triangles
            if obj.data.materials[t.material_index].name == material
        ]
        return BVHTree.FromPolygons(
            [obj.matrix_world @ v.co for v in obj.data.vertices], tris, all_triangles=True
        )

    def height(tree, x, s, sign=1):
        p = tree.ray_cast(world((x, s, 200 * sign)), Vector((0, 0, -sign)))[0]
        assert p is not None, (x, s)
        return p.z * 1000

    def sample(cover, base, points):
        values = []
        for x, s in points:
            z = height(base, x, s)
            values.append([s, height(cover, x, s) - z, z - height(cover, x, s, -1)])
        return dict(
            min_exposed_mm=min(v[1] for v in values),
            min_overlap_mm=min(v[2] for v in values),
            station_exposure_overlap_mm=values,
        )

    result = {}
    rings = hood_rings()
    hull = surface("Fuselage", "skin")
    rails = surface("Canopy_Fairing", "dark")

    def width(s):
        for a, b in zip(rings, rings[1:]):
            if a[0] <= s <= b[0]:
                return a[1] + (b[1] - a[1]) * (s - a[0]) / (b[0] - a[0])
        raise ValueError(s)

    for side, (x, s, h) in zip(("left", "right"), D["fan_centers"]):
        name = "TF34_" + side
        result[name] = sample(
            surface(name, "dark"),
            surface(name, "skin"),
            [(x + 0.002, s + u) for u in [49.01, *range(50, 161, 2), 160.99]],
        )
        sign = 1 if x > 0 else -1
        result["sill_" + side] = sample(
            rails, hull, [(sign * width(st), st) for st in [*range(270, 313, 2), 295, 312.99]]
        )
    return result


def gear_clearance(scene):
    """Measure the actual oleo centres from the red collars, independently of part names."""
    from kit import D, UNIT
    from mathutils import Matrix
    from math import radians

    def selected(obj, material=None):
        me = obj.data
        tris = [
            t.vertices[:]
            for t in me.loop_triangles
            if material is None or me.materials[t.material_index].name == material
        ]
        coords = [obj.matrix_world @ v.co for v in me.vertices]
        return coords, tris

    def tree(part):
        return BVHTree.FromPolygons(*part, all_triangles=True)

    leg = scene.objects["Undercarriage"]
    rest = [tree(selected(scene.objects[name])) for name in ("Undercarriage", "Nose_fork")]
    pts, triangles = selected(leg, "red")
    results = {}
    for index, (side, sign) in enumerate((("left", -1), ("right", 1), ("nose", 0))):
        wheel = scene.objects["Wheel_" + side]
        rubber, faces = selected(wheel, "rubber")
        pivot = wheel.parent.matrix_world
        local = [pivot.inverted() @ p for p in rubber]
        spin = {}
        for angle in range(0, 360, 45):
            pose = pivot @ Matrix.Rotation(radians(angle), 4, "X")
            tire = tree(([pose @ p for p in local], faces))
            spin[angle] = sum(len(tr.overlap(tire)) for tr in rest)
        result = {"tire_strut_crossings": max(spin.values()), "spin_degrees_crossings": spin}
        if sign:
            p = [
                pts[i] / UNIT
                for t in triangles
                for i in t
                if pts[i].x * sign > 0 and abs(pts[i].x) > 0.25
            ]
            mid = [(min(v[j] for v in p) + max(v[j] for v in p)) / 2 for j in range(2)]
            assert (
                abs(sign * mid[0] - D["leg_offset"]) < 0.001
                and abs(D["wing_le"] - mid[1] - D["wheels"][index][1]) < 0.001
            ), mid
            result.update(
                strut_x_mm=mid[0] * UNIT * 1000,
                axle_offset_inboard_mm=(abs(D["wheels"][index][0]) - abs(mid[0])) * UNIT * 1000,
            )
        results[side] = result
    return results
