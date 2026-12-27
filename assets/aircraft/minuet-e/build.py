"""Build Minuet 42 in Blender. Input coordinates are right, aft, up in millimetres."""

import json
import sys
from itertools import pairwise
from math import atan2, cos, pi, radians, sin, sqrt
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import tessellate_polygon

HERE = Path(__file__).resolve().parent
OUT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
G = json.loads((HERE / "dimensions.json").read_text())
OUT.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.length_unit = "MILLIMETERS"
scene.render.fps = 30
scene.frame_end = 240
M = {}
groups = {}


def collection(name):
    global group
    if name not in groups:
        groups[name] = bpy.data.collections.new(name)
        scene.collection.children.link(groups[name])
    group = groups[name]


def mat(name, code, rough=0.34, metal=0, coat=0, texture=None):
    def linear(c):
        c = int(c, 16) / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    color = tuple(linear(code[i : i + 2]) for i in (0, 2, 4)) + (1,)
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    tree = m.node_tree
    bs = tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = color
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    bs.inputs["Coat Weight"].default_value = coat
    bs.inputs["Coat Roughness"].default_value = 0.17
    if texture:
        node = tree.nodes.new("ShaderNodeTexImage")
        node.location = (-530, 240)
        node.image = bpy.data.images.load(str(OUT / "maps" / texture))
        node.image.pack()
        tree.links.new(node.outputs["Color"], bs.inputs["Base Color"])
    M[name] = m
    return bs


for name, base, light in [
    ("Port lens", "BC0616", (1, 0.018, 0.008, 1)),
    ("Starboard lens", "03744D", (0.005, 0.93, 0.24, 1)),
]:
    lens = mat(name, base, 0.14, coat=0.58)
    lens.inputs["Emission Color"].default_value = light
    lens.inputs["Emission Strength"].default_value = 0.85


mat("Porcelain", "FFF1CD", 0.28, coat=0.26)
mat("Petrol", "006466", 0.25, coat=0.38)
mat("Midnight", "06303B", 0.29, coat=0.3)
mat("Poppy", "E84319", 0.24, coat=0.38)
mat("Saffron", "F4AC38", 0.3, coat=0.23)
mat("Instrument labels", "FFFFFF", 0.37, texture="Equipment.png")
mat("Spruce", "E0AA68", 0.46, texture="Spruce.jpg")
mat("Walnut", "924827", 0.38)
mat("Birch", "CB8D50", 0.4)
mat("Leather", "934321", 0.5)
mat("Harness", "C95726", 0.56)
mat("Gasket", "131C22", 0.65)
mat("Tyre", "20252A", 0.88)
mat("Titanium", "87919B", 0.32, 0.77)
mat("Bright", "DFE4E1", 0.23, 0.85)
mat("Graphite", "232D32", 0.26, 0.32)
mat("Brass", "DE9F39", 0.29, 0.74)
mat("Copper", "CD5722", 0.26, 0.71)
mat("Blade", "20272D", 0.3, coat=0.45, texture="Twill.png")
mat("Signwriting", "FFF1CD", 0.28, coat=0.25, texture="Fascia.png")
for key, filename in [
    ("Silk", "Gull.jpg"),
    ("Tail silk", "Stabilizer.jpg"),
    ("Rudder silk", "Fin.png"),
    ("Instrument", "Dial.png"),
]:
    mat(key, "FFFFFF", 0.36, coat=0.21, texture=filename)
glass = mat("Glazing", "428394", 0.145, coat=0.38)
glass.inputs["Alpha"].default_value = 0.27
M["Glazing"].surface_render_method = "BLENDED"
M["Glazing"].use_backface_culling = True


def xyz(p):
    return Vector((p[0], -p[1], p[2])) * 0.001


def obj(name, data, parent=None, world=None):
    o = bpy.data.objects.new(name, data)
    o["section_id"] = group.name[:2]
    group.objects.link(o)
    world = world if world is not None else Matrix.Identity(4)
    if parent:
        o.parent = parent
        o.matrix_basis = parent.matrix_world.inverted() @ world
    else:
        o.matrix_basis = world
    return o


def pivot(name, point, parent=None, axis=(1, 0, 0)):
    rot = (
        Vector((1, 0, 0))
        .rotation_difference(xyz(axis).normalized())
        .to_matrix()
        .to_4x4()
    )
    o = obj(name, None, parent, Matrix.Translation(xyz(point)) @ rot)
    o.empty_display_size = 0.018
    o.empty_display_type = "ARROWS"
    bpy.context.view_layer.update()
    return o


collection("00 • Rig")
root = pivot("airplane", (0, 0, 0))
root["design"] = "MINUET 42 • experimental RC motor sailplane"
root["dimensions"] = "4.2 m span / 1.903 m length / original design estimates"
root["instructions"] = (
    "Frames 1 cruise, 48 deploy, 96 stop, 134 folded, 163 approach, 211 open canopy"
)


def drive(o, channel, key, lo, hi, factor=1, offset=0):
    # Local rotations use degrees on the master for convenient inspection.
    if key not in root:
        root[key] = 0.0
        root.id_properties_ui(key).update(min=float(lo), max=float(hi), description=key)
    i = "xyz".index(channel)
    driver = o.driver_add("rotation_euler", i).driver
    var = driver.variables.new()
    var.name = "setting"
    var.targets[0].id = root
    var.targets[0].data_path = '["' + key + '"]'
    driver.expression = f"{offset:.12f}+setting*{radians(factor):.12f}"


def mesh(name, points, faces, material, parent=root, uv=None, smooth=True, closed=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata(points, [], faces)
    if isinstance(material, str):
        data.materials.append(M[material])
    else:
        keys = list(dict.fromkeys(material))
        for key in keys:
            data.materials.append(M[key])
        for face, key in zip(data.polygons, material, strict=True):
            face.material_index = keys.index(key)
    if uv:
        layer = data.uv_layers.new(name="UVMap")
        for loop in data.loops:
            layer.data[loop.index].uv = uv[loop.vertex_index]
    bm = bmesh.new()
    bm.from_mesh(data)
    for f in bm.faces:
        f.smooth = smooth and len(f.verts) <= 4
    if closed:
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if bm.calc_volume(signed=True) < 0:
            bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    for e in bm.edges:
        if e.is_manifold and e.calc_face_angle(0) > radians(46):
            e.smooth = False
    bm.to_mesh(data)
    bm.free()
    data.update()
    return obj(name, data, parent)


def skin(name, rows, color, parent=root, uv=None, wrap=True, cap=True):
    n = len(rows[0])
    faces, mats = [], []
    for i in range(len(rows) - 1):
        for j in range(n if wrap else n - 1):
            k = i * n + j
            m = i * n + (j + 1) % n
            faces.append((k, m, m + n, k + n))
            mats.append(color(i, j) if callable(color) else color)
    if cap:
        start = (len(rows) - 1) * n
        faces.extend((list(range(n)), list(range(start, start + n))))
        mats.extend((mats[0], mats[-1]))
    return mesh(
        name,
        [xyz(p) for row in rows for p in row],
        faces,
        mats,
        parent,
        [pair for row in uv for pair in row] if uv else None,
        closed=wrap and cap,
    )


def rod(name, a, b, radius, color, parent=root, sides=16, r2=None):
    start, end = xyz(a), xyz(b)
    d = end - start
    rot = d.to_track_quat("Z", "Y")
    points = []
    for center, r in [(start, radius), (end, r2 if r2 is not None else radius)]:
        for i in range(sides):
            ang = 2 * pi * i / sides
            points.append(
                center + rot @ Vector((cos(ang) * r, sin(ang) * r, 0)) * 0.001
            )
    faces = [
        (j, (j + 1) % sides, (j + 1) % sides + sides, j + sides) for j in range(sides)
    ]
    faces += [list(range(sides)), list(range(sides, 2 * sides))]
    return mesh(name, points, faces, color, parent)


def tube(name, path, r, color, parent=root, sides=8):
    pts = [Vector(p) for p in path]
    rings = []
    u = None
    for i, p in enumerate(pts):
        axis = (pts[min(len(pts) - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        if u is None:
            u = axis.orthogonal()
        v = axis.cross(u).normalized()
        u = v.cross(axis)
        rings.append(
            [
                p + r * (u * cos(j * 2 * pi / sides) + v * sin(j * 2 * pi / sides))
                for j in range(sides)
            ]
        )
    return skin(name, rings, color, parent)


def box(name, center, dims, color, parent=root, edge=0, tilt=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector([a * b for a, b in zip(v.co, dims)])
    if edge:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=edge,
            segments=3,
            affect="EDGES",
            clamp_overlap=True,
        )
    bm.verts.index_update()
    rot = Matrix.Rotation(tilt, 3, "X")
    result = mesh(
        name,
        [xyz(center) + rot @ xyz(v.co) for v in bm.verts],
        [[v.index for v in f.verts] for f in bm.faces],
        color,
        parent,
        smooth=False,
    )
    bm.free()
    return result


def ellipse(name, center, radii, color, parent=root):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=16, radius=1)
    bm.verts.index_update()
    result = mesh(
        name,
        [xyz(center) + xyz([a * b for a, b in zip(v.co, radii)]) for v in bm.verts],
        [[v.index for v in f.verts] for f in bm.faces],
        color,
        parent,
    )
    bm.free()
    return result


def interp(table, u):
    for a, b in pairwise(table):
        if u <= b[0] + 1e-5:
            t = (u - a[0]) / (b[0] - a[0])
            return [x + t * (y - x) for x, y in zip(a, b)]
    return table[-1]


def section(t, ratio):
    return (
        5
        * ratio
        * (
            0.2969 * sqrt(t)
            - 0.126 * t
            - 0.3516 * t * t
            + 0.2843 * t**3
            - 0.1015 * t**4
        )
    )


def wing_center(x, t):
    _, le, te, base, _ = interp(G["wing"], x)
    camber = t * (1 - t) - 0.77 * 0.23 * min(1, (t / 0.77) ** 3)
    return base + 0.072 * camber * (te - le) + max(0, x - 860) * 0.0007


def rib_blank(x, sign, index, end):
    # Extrude a single connected plywood profile. Triangulate around real lightening
    # holes in the plane of the section, then close every edge including the bores.
    _, le, te, _, thick = interp(G["wing"], x)
    chord = te - le

    def point(t, f):
        return Vector(
            (
                le + t * chord,
                wing_center(x, t) + 0.77 * f * section(t, thick) * chord,
                0,
            )
        )

    steps = [0.019 + (end - 0.019) * (0.5 - 0.5 * cos(pi * i / 20)) for i in range(21)]
    outline = [
        point(t, f) for f in (1, -1) for t in (steps if f == 1 else reversed(steps))
    ]
    paths = [outline]
    for center, radius in (
        (0.145, 0.079),
        (0.443, 0.092),
        (0.641, 0.065),
        (0.793, 0.043),
    ):
        if center + radius > end - 0.015 or x > 1990:
            continue
        paths.append(
            [
                point(center + radius * cos(pi * i / 10), 0.56 * sin(pi * i / 10))
                for i in range(20)
            ]
        )
    # Leave room for cap strip, outer covering and the dihedral slope across the rib.
    half = G["rib_thickness"] / 2
    coords = [p for path in paths for p in path]
    pt = [xyz((sign * (x + dx), p.x, p.y)) for dx in (-half, half) for p in coords]
    uv = [
        (
            (p.x - le) / 415 + 0.005,
            (p.y - wing_center(x, 0.3)) / 230 + 0.2 + 0.56 * ((index * 7) % 11) / 10,
        )
        for _ in range(2)
        for p in coords
    ]
    n = len(coords)
    triangles = tessellate_polygon(paths)
    faces = [tuple(k + offset for k in tri) for offset in (0, n) for tri in triangles]
    start = 0
    for path in paths:
        for j in range(len(path)):
            a = start + j
            b = start + (j + 1) % len(path)
            faces.append((a, b, b + n, a + n))
        start += len(path)
    return pt, faces, uv


def wing_frame():
    # The spar, leading rail and cap strips follow the same loft as the fabric skin.
    for sign, side in [(-1, "left"), (1, "right")]:
        collection("11 • Structure / " + side)
        pitch = G["rib_spacing"]
        xs = [84, *range(120, 2041, pitch)]
        points, faces, uv = [], [], []
        for index, x in enumerate(xs):
            _, le, te, _, _ = interp(G["wing"], x)
            end = (
                0.90 if x <= 840 or x > 1960 else (aileron_axis(x) - 4 - le) / (te - le)
            )
            verts, indices, coords = rib_blank(x, sign, index, end)
            offset = len(points)
            points.extend(verts)
            faces.extend(tuple(i + offset for i in face) for face in indices)
            uv.extend(coords)
        mesh("Plywood ribs " + side, points, faces, "Spruce", uv=uv, smooth=False)
        stations = sorted({*xs, *(x for x, *_ in G["wing"] if 84 < x < 2040)})
        spar = G["spar_chord_fraction"]
        for name, t, width, low, high, finish in [
            ("Leading rail", 0.026, 0.014, -0.52, 0.52, "Birch"),
            ("Shear web", spar, 0.009, -0.76, 0.76, "Birch"),
            ("Upper cap", spar, 0.024, 0.73, 0.86, "Walnut"),
            ("Lower cap", spar, 0.024, -0.86, -0.73, "Walnut"),
            ("Rear stringer", 0.672, 0.013, -0.6, 0.6, "Birch"),
            ("Trailing rail", 0.88, 0.011, -0.45, 0.45, "Walnut"),
        ]:
            rows = []
            for x in stations:
                if name == "Trailing rail" and x > 840:
                    continue
                _, le, te, _, thick = interp(G["wing"], x)
                chord = te - le
                rows.append(
                    [
                        (
                            sign * x,
                            le + u * chord,
                            wing_center(x, u) + f * chord * section(u, thick),
                        )
                        for u, f in (
                            (t - width, low),
                            (t + width, low),
                            (t + width, high),
                            (t - width, high),
                        )
                    ]
                )
            skin(name + " " + side, rows, finish)

        sill = []
        for x in [852, *[x for x in stations if 852 < x < 1960], 1960]:
            _, le, te, _, thick = interp(G["wing"], x)
            s = aileron_axis(x) - 5
            t = (s - le) / (te - le)
            depth = 0.64 * (te - le) * section(t, thick)
            h = wing_center(x, t)
            sill.append(
                [
                    (sign * x, s + ds, h + dz * depth)
                    for ds, dz in ((-2, -1), (2, -1), (2, 1), (-2, 1))
                ]
            )
        skin("Aileron sill " + side, sill, "Walnut")
        # Small ply doublers at the gull break, with bolt heads on the forward face.
        for start, stop in [(635, 705), (705, 730), (730, 765), (765, 825)]:
            rows = []
            for x in (start, stop):
                _, le, te, _, _ = interp(G["wing"], x)
                s = le + spar * (te - le)
                h = wing_center(x, spar)
                rows.append(
                    [
                        (sign * x, s + d, h + z)
                        for d, z in [(-5, -11), (-2, -11), (-2, 11), (-5, 11)]
                    ]
                )
            skin("Gull brace", rows, "Walnut")
        for x in (651, 695, 747, 789, 815):
            _, le, te, _, _ = interp(G["wing"], x)
            s = le + spar * (te - le)
            for delta in (-6, 6):
                h = wing_center(x, spar) + delta
                rod(
                    "Brace bolt",
                    (sign * x, s - 4, h),
                    (sign * x, s - 6, h),
                    2.2,
                    "Brass",
                    sides=6,
                )

        # A low-profile wing servo is mounted between two ribs over the hatch.
        x = 1230
        h = wing_center(x, 0.58)
        box(
            "Wing servo " + side, (sign * x, 733, h), (24, 32, 12), "Graphite", edge=1.7
        )
        box("Mounting lug", (sign * x, 733, h - 3), (31, 35, 2), "Poppy", edge=0.8)
        rod(
            "Servo output",
            (sign * x, 741, h - 5),
            (sign * x, 741, h - 8),
            4.6,
            "Brass",
        )
        for pos in (1210, 1250):
            box(
                "Servo bearer", (sign * pos, 733, h - 4), (10, 41, 8), "Birch", edge=1.1
            )
            for station in (721, 745):
                rod(
                    "Mounting screw",
                    (sign * pos, station, h),
                    (sign * pos, station, h + 1.4),
                    2,
                    "Bright",
                    sides=8,
                )
        for offset, col in ((-2, "Poppy"), (0, "Gasket"), (2, "Saffron")):
            path = []
            for x in stations:
                if x >= 1220:
                    break
                _, le, te, _, _ = interp(G["wing"], x)
                path.append(
                    (sign * x, le + 0.443 * (te - le) + offset, wing_center(x, 0.443))
                )
            path.append((sign * 1230, 719 + offset, h))
            tube("Servo lead", path, 0.85, col, sides=6)


def panel(kind, side, role, limits, axis, moving=False, full=False, parent=root):
    # Hinge lines are straight in model space, including across the tapered outer panels.
    table = G[kind]
    a, b = limits
    pitch = G["rib_spacing"] if kind == "wing" else 46
    stations = {a, b} | {row[0] for row in table if a < row[0] < b}
    for x in range(0, 2200, pitch):
        for dx in (-3, 0, 3, pitch * 0.5):
            if a < x + dx < b:
                stations.add(x + dx)
    faces, coords = [], []
    for u in sorted(stations):
        _, le, te, base, thick = interp(table, u)
        c = te - le
        lo = axis(u) + 1.2 if moving else le
        hi = te if moving or full else axis(u) - 1.2
        count = 10 if moving else 23
        steps = [0.5 - 0.5 * cos(pi * i / count) for i in range(count + 1)]
        ring, uv = [], []
        for f in (1, -1):
            for v in steps if f == 1 else steps[::-1]:
                if not moving and f == -1 and v == 0:
                    continue
                s = lo + (hi - lo) * v
                t = min(1, max(0, (s - le) / c))
                depth = section(t, thick) * c
                if moving:
                    if kind == "fin":
                        depth *= 0.28 + 0.72 * min(1, v * 7.5)
                    else:
                        depth *= 0.67 + 0.33 * min(1, v * 13)
                h = base + f * depth
                if kind == "wing":
                    h = wing_center(u, t) + f * depth
                    h -= (
                        f
                        * 0.40
                        * sin(pi * max(0, t - 0.29) / 0.71)
                        * sin(pi * u / pitch) ** 2
                    )
                    row = (1 if side > 0 else 0) + (2 if f < 0 else 0)
                    uv.append(
                        (0.001 + 0.998 * u / 2100, 1 - (row + 0.004 + 0.992 * t) / 4)
                    )
                elif kind == "tail":
                    uv.append((0.002 + 0.996 * u / 466, 0.997 - 0.994 * t))
                else:
                    uv.append(((s - 1500) / 415, (u - 10) / 360))
                ring.append((h, s, u) if kind == "fin" else (side * u, s, h))
        faces.append(ring)
        coords.append(uv)
    return skin(
        role,
        faces,
        {"wing": "Silk", "tail": "Tail silk", "fin": "Rudder silk"}[kind],
        parent,
        coords,
    )


def aileron_axis(x):
    return G["aileron_axis_aft"] + G["aileron_axis_slope"] * (x - G["aileron_start"])


def flying_surfaces():
    start, stop = G["aileron_start"], G["aileron_end"]

    hinge = aileron_axis

    for sign, side in [(-1, "left"), (1, "right")]:
        collection("10 • Gull wing / " + side)
        panel("wing", sign, "Inner_" + side, (83, start - 0.65), hinge, full=True)
        panel("wing", sign, "Outer_" + side, (start + 0.65, stop - 0.65), hinge)
        panel("wing", sign, "Tip_" + side, (stop + 0.65, 2100), hinge, full=True)
        a = pivot(
            "aileron_" + side + "_hinge",
            (sign * start, hinge(start), 229),
            root,
            (1, sign * 0.04, sign * (-0.0193)),
        )
        panel(
            "wing",
            sign,
            "aileron_" + side,
            (start + 2.8, stop - 2.8),
            hinge,
            True,
            parent=a,
        )
        drive(a, "x", "Ailerons", -18, 18, sign)
        collection("20 • Empennage")
        elevator = lambda x: G["elevator_axis_aft"]
        panel("tail", sign, "Stabilizer_" + side, (0.01, 422), elevator)
        panel("tail", sign, "Ear_" + side, (421.9, 466), elevator, full=True)
        e = pivot("elevator_" + side + "_hinge", (0, elevator(0), 72), root)
        panel("tail", sign, "Elevator_" + side, (28, 419), elevator, True, parent=e)
        drive(e, "x", "Elevator", -17, 17)
    rudder = lambda z: G["rudder_axis_aft"]
    panel("fin", 1, "Keel", (36, 351), rudder)
    panel("fin", 1, "Fin crown", (350.9, 356), rudder, full=True)
    r = pivot("rudder_hinge", (0, rudder(0), 36), root, (0, 0, 1))
    panel("fin", 1, "Rudder", (36, 349), rudder, True, parent=r)
    drive(r, "x", "Rudder", -25, 25)
    for h in (60, 170, 298):
        rod("Rudder knuckle", (0, 1759, h - 9), (0, 1759, h + 9), 3, "Brass")
    for side in (-1, 1):
        for pos in (70, 355):
            rod(
                "Elevator knuckle",
                (side * (pos - 8), 1648, 72),
                (side * (pos + 8), 1648, 72),
                3,
                "Titanium",
            )


def hull_point(row, angle, extra=0):
    s, r, h, depth, top, _ = row
    return (
        (r + extra) * sin(angle),
        s,
        h + ((top if cos(angle) >= 0 else depth) + extra) * cos(angle),
    )


def wheel_part(name, profile, material, wheel):
    # Closed, revolved profiles. The tyre bead and metal rim both have an open centre.
    count = 80
    points = []
    faces = []
    for row, (x, radius) in enumerate(profile):
        for i in range(count):
            angle = 2 * pi * i / count
            points.append(
                xyz(
                    (
                        x,
                        G["main_wheel_aft"] + radius * sin(angle),
                        G["wheel_axle_up"] + radius * cos(angle),
                    )
                )
            )
            a = row * count
            b = ((row + 1) % len(profile)) * count
            j = (i + 1) % count
            faces.append((a + i, a + j, b + j, b + i))
    return mesh(name, points, faces, material, wheel)


def wheel_assembly():
    s, z = G["main_wheel_aft"], G["wheel_axle_up"]
    r = G["main_wheel_diameter"] / 2
    wheel = pivot("wheel_hinge", (0, s, z), root)
    # Moulded grooves interrupt the tread itself, with no extra tubes or end caps.
    half = [
        (15, 27),
        (15.8, 30),
        (16, 37),
        (15.4, 42),
        (13.4, 46),
        (10.5, 49),
        (8.8, 50),
        (8.3, 48.7),
        (7.1, 49.3),
        (6.9, 50.9),
        (4, 51.7),
        (1.1, r),
        (0.65, r - 1.2),
    ]
    wheel_part(
        "Low pressure tyre", [(-x, t) for x, t in half] + half[::-1], "Tyre", wheel
    )
    wheel_part(
        "Wheel rim",
        [
            (-16, 24),
            (-16, 29),
            (-14, 29),
            (-13, 27),
            (13, 27),
            (14, 29),
            (16, 29),
            (16, 24),
            (13, 23),
            (-13, 23),
        ],
        "Bright",
        wheel,
    )
    wheel_part(
        "Hub barrel",
        [(-16, 3.3), (-16, 9), (-11, 11), (11, 11), (16, 9), (16, 3.3)],
        "Titanium",
        wheel,
    )
    rod("Wheel spindle", (-26, s, z), (26, s, z), 3, "Bright")
    for side in (-1, 1):
        for i in range(7):
            angle = 2 * pi * i / 7
            rows = []
            for radius, width, x in [(8.5, 4, 12), (15, 2.5, 10), (24, 3.6, 11)]:
                rows.append(
                    [
                        (
                            side * (x + dx),
                            s + radius * sin(angle) + dw * cos(angle),
                            z + radius * cos(angle) - dw * sin(angle),
                        )
                        for dx, dw in [
                            (-2, -width),
                            (-2, width),
                            (2, width),
                            (2, -width),
                        ]
                    ]
                )
            skin("Rim spoke", rows, "Titanium", wheel)
        wheel_part(
            "Bronze bushing",
            [
                (side * x, radius)
                for x, radius in [(15, 3.2), (15, 7.5), (17.1, 7.5), (17.1, 3.2)]
            ],
            "Brass",
            wheel,
        )
        # Forks taper to the axle below the lip, leaving both cheeks of the tyre clear.
        rows = []
        for h, w, x in [
            (-41, 21, 21),
            (-64, 17, 21),
            (-80, 10, 21),
            (-88, 7, 21),
            (-91, 2, 21),
        ]:
            rows.append(
                [
                    (side * (x + dx), s + dy, h)
                    for dx, dy in [(-3, -w), (-3, w), (3, w), (3, -w)]
                ]
            )
        skin("Fork cheek", rows, "Titanium")
        rod(
            "Thrust ring",
            (side * 23, s, z),
            (side * 25, s, z),
            8.5,
            "Graphite",
            sides=28,
        )
        rod("Axle nut", (side * 24, s, z), (side * 29, s, z), 6.3, "Bright", sides=6)
        rod("Cotter cap", (side * 28, s, z), (side * 30, s, z), 3.3, "Brass")
        # Follow the belly at the edge of the cutout, including its shallow upsweep.
        rail = []
        for d in (-57, -48, -32, -16, 0, 16, 32, 48, 57):
            _, width, datum, depth, _, _ = interp(G["hull"], s + d)
            rail.append(
                (side * width * sin(pi / 12), s + d, datum - depth * cos(pi / 12))
            )
        tube("Wheel arch", rail, 2.5, "Midnight")
        for x, y, h in rail[1::3]:
            rod("Arch rivet", (x, y, h - 1), (x, y, h - 3), 1.8, "Brass", sides=12)
    return wheel


def shell_point(row, j):
    x, s, h = hull_point(row, j * pi / 48)
    # Recess the actual belly. Four longitudinal strips form the jambs and roof.
    if abs(s - G["main_wheel_aft"]) <= 57 and abs(j - 48) <= 3:
        return ((48 - j) * G["wheel_bay_half_width"] / 3, s, G["wheel_bay_top"])
    if row[4] < 0 and min(j, 96 - j) < 24:
        h = max(h, -2.5)
    return (x, s, h)


def saddle(sign):
    # Section-shaped fairing, narrow by the rear window and wrapping the crown aft.
    rows = []
    for s, inner, z, breadth, height in [
        (532, 85.5, 101, 7, 3),
        (549, 85.5, 105, 18, 12),
        (577, 85.5, 106, 24, 19),
        (597, 79, 106, 32, 23),
        (629, 48, 106, 67, 27),
        (687, 39, 105, 74, 28),
        (740, 37, 104, 72, 24),
        (810, 34, 98, 67, 17),
        (864, 29, 94, 61, 10),
        (902, 21, 93, 56, 4),
        (929, 13, 91, 18, 2),
    ]:
        rows.append(
            [
                (
                    sign * (inner + 0.5 * breadth * (1 + cos(i * pi / 16))),
                    s,
                    z + height * sin(i * pi / 16),
                )
                for i in range(32)
            ]
        )
    skin("Root fillet", rows, "Petrol")
    for s, x, z in [(630, 77, 133), (810, 67, 115)]:
        rod(
            "Joiner washer",
            (sign * x, s, z - 2),
            (sign * x, s, z + 0.4),
            6,
            "Brass",
            sides=28,
        )
        rod(
            "Joiner cap",
            (sign * x, s, z),
            (sign * x, s, z + 1.3),
            4.4,
            "Bright",
            sides=24,
        )
        rod(
            "Joiner drive",
            (sign * x, s, z + 1.2),
            (sign * x, s, z + 1.5),
            2.1,
            "Gasket",
            sides=6,
        )


def hull():
    collection("30 • Shell / removable nose")
    stations = sorted(
        G["hull"]
        + [interp(G["hull"], G["main_wheel_aft"] + d) for d in (-60, -57, 57, 60)]
    )
    # A recessed cockpit tub and the exterior share a continuous sheer line.
    angles = [i * pi / 48 for i in range(96)]

    def enamel(i, j):
        a = min(j + 0.5, 95.5 - j)
        s = stations[i][0]
        if a < 24 and 248 <= s < 596:
            return "Gasket"
        if a < 24:
            return "Petrol"
        if a < 25:
            return "Saffron"
        if a < 26:
            return "Poppy"
        if a < 34:
            return "Signwriting" if s >= 219 else "Porcelain"
        if a < 35:
            return "Saffron"
        if a < 38:
            return "Petrol"
        return "Midnight"

    for name, first, last in [
        ("Motor cowling", 0, 4),
        ("Monocoque", 4, len(stations) - 1),
    ]:
        if first:
            collection("31 • Shell / permanent")
        rows = stations[first : last + 1]
        uv = []
        for row in rows:
            fraction = (row[0] - 219) / (1744 - 219)
            uv.append(
                [
                    (
                        (1 - fraction if j < 48 else fraction),
                        1
                        - (
                            (1 if j < 48 else 0)
                            + 0.03
                            + 0.94 * (min(j, 96 - j) - 26) / 8
                        )
                        / 2,
                    )
                    for j in range(96)
                ]
            )
        if name == "Motor cowling":
            outside = [[hull_point(row, t) for t in angles] for row in rows]
            inside = [
                [hull_point(row, t, -1.6) for t in angles] for row in reversed(rows[1:])
            ]
            # Rolled flange around the shaft port. Match the enamel strips on each row.
            lip = [
                [(r * sin(t), s, r * cos(t)) for t in angles]
                for r, s in ((29, 59), (11, 59), (11, 57))
            ]
            contours = outside + inside + lip
            ring = ring_mesh(name, contours, ["Midnight"] * len(contours), root)
            for key in ("Petrol", "Saffron", "Poppy", "Porcelain"):
                ring.data.materials.append(M[key])
            for face in ring.data.polygons:
                i, j = divmod(face.index, len(angles))
                if i < len(rows) - 1:
                    face.material_index = ring.data.materials.find(enamel(i, j))
            continue
        skin(
            name,
            [[shell_point(row, j) for j in range(len(angles))] for row in rows],
            lambda i, j, first=first: enamel(first + i, j),
            uv=uv,
        )
    for s in (80, 218, 609, 920, 1390):
        collection(
            "30 • Shell / removable nose" if s < 219 else "31 • Shell / permanent"
        )
        row = interp(stations, s)
        tube(
            "Circumferential panel joint",
            [hull_point(row, 2 * pi * i / 80, 0.06) for i in range(81)],
            0.65 if s != 218 else 1.2,
            "Brass" if s in (80, 218) else "Midnight",
        )
    for sign in (-1, 1):
        collection("30 • Shell / removable nose")
        for s in (102, 120, 138, 156):
            # Form each aft-facing gill against the actual cross section. The dark
            # throat is inset from the rolled lip. The outer cowl stays continuous.
            rows = []
            for ds, lift, width in [
                (-11, 0.15, 0.36),
                (-8, 1, 0.72),
                (-4, 3, 0.93),
                (0, 4.7, 1),
                (1, 4.8, 1),
                (2, 4.5, 1),
                (1, 3.6, 0.91),
                (-0.9, 3.1, 0.88),
                (0.5, -0.6, 0.83),
            ]:
                row = interp(stations, s + ds)
                pts = []
                for i in range(17):
                    angle = pi * i / 16
                    h = 24 + 10 * width * cos(angle)
                    x = row[1] * sqrt(1 - ((h - row[2]) / row[4]) ** 2)
                    pts.append(
                        (sign * (x + lift * sin(angle) ** 0.62 - 0.22), s + ds, h)
                    )
                rows.append(pts)
            skin(
                "Louvre scoop",
                rows,
                lambda i, j: "Petrol" if i < 3 else "Brass" if i < 6 else "Gasket",
                wrap=False,
                cap=False,
            )
        for s in (89, 202):
            x = interp(stations, s)[1]
            rod(
                "Cowl screw",
                (sign * (x - 2), s, 9),
                (sign * (x + 0.6), s, 9),
                2.4,
                "Bright",
                sides=12,
            )
        collection("31 • Shell / permanent")
        saddle(sign)
        for s in (988, 1012, 1036):
            row = interp(stations, s)
            p = hull_point(row, sign * 1.44, 0.5)
            ellipse("Air outlet", p, (1.2, 6.1, 4), "Gasket")
    collection("32 • Belly wheel and skids")
    wheel_assembly()
    # The thin shoe wraps around the upturned nose of the laminated runner.
    path = [
        (172, -51),
        (180, -59),
        (204, -69),
        (228, -76),
        (264, -84),
        (300, -91),
        (357, -99),
        (424, -106),
        (499, -110),
        (552, -111),
        (571, -110),
        (581, -107),
    ]
    for z, r, m in [
        (3.8, 2.2, "Birch"),
        (1, 0.8, "Walnut"),
        (-1.8, 2.1, "Birch"),
        (-4.6, 0.88, "Titanium"),
    ]:
        rows = []
        for s, h in path:
            width = 12 if 200 < s < 560 else 10 if 175 < s < 575 else 7
            rows.append(
                [
                    (x, s, h + z + k)
                    for x, k in [(-width, -r), (width, -r), (width, r), (-width, r)]
                ]
            )
        skin("Sprung skid", rows, m)
    for s, z in ((259, -83), (385, -102), (546, -111)):
        upper = interp(stations, s)
        top = upper[2] - upper[3]
        bottom = z + 5
        rod("Shock pad", (0, s, bottom), (0, s, top + 3), 9.7, "Gasket", sides=24)
        for j in range(3):
            height = bottom + 1 + j * (top - bottom) / 3
            rod(
                "Damper ring",
                (0, s, height),
                (0, s, height + 1.8),
                10.5,
                "Graphite",
                sides=24,
            )
        box("Skid saddle", (0, s, z + 6), (26, 19, 3), "Brass", edge=1.1)
        for side in (-1, 1):
            rod(
                "Shoe fastener",
                (side * 6, s, z - 3),
                (side * 6, s, z - 6),
                2.1,
                "Bright",
                sides=10,
            )
            rod(
                "Drive recess",
                (side * 6, s, z - 6),
                (side * 6, s, z - 6.3),
                1.1,
                "Gasket",
                sides=6,
            )
    tube(
        "Tail shoe",
        [(0, 1550, 21), (0, 1605, 1), (0, 1690, -10), (0, 1730, -8)],
        5,
        "Gasket",
    )
    tube("Shoe strut", [(0, 1686, 21), (0, 1686, -7)], 4, "Titanium")
    ellipse("Tail bumper", (0, 1702, -10), (9, 26, 5), "Titanium")


def cockpit():
    collection("40 • Canopy")
    canopy = [r for r in G["hull"] if r[-1] > 0]

    def pane(row, t, extra=0):
        s, r, h, _, _, height = row
        return ((r + extra) * sin(t), s, h + (height + extra) * cos(t))

    # The forward glazing opens on a cross pin. The aft glazing stays in the wing saddle.
    canopy_axis = G["canopy_pivot_aft"]
    canopy_up = G["canopy_pivot_up"]
    lid = pivot("canopy_hinge", (0, canopy_axis, canopy_up), root)
    drive(lid, "x", "Canopy", 0, G["canopy_open_degrees"], -1)
    for side in (-1, 1):

        def bearing(a, b, r, c, owner, side=side):
            rod(
                "Canopy pin",
                (side * a, canopy_axis, canopy_up),
                (side * b, canopy_axis, canopy_up),
                r,
                c,
                owner,
            )

        bearing(46, 61, 4.6, "Midnight", root)
        bearing(61, 66, 4.2, "Brass", lid)
        bearing(66, 67, 2.7, "Bright", root)
        bearing(67, 67.4, 1.35, "Gasket", root)
        tube(
            "Fixed cockpit rim",
            [pane(row, side * pi / 2) for row in canopy],
            2.9,
            "Midnight",
        )
        for s in (302, 394, 482):
            x, _, h = pane(interp(canopy, s), side * pi / 2, 1.8)
            rod(
                "Sill fastener",
                (x, s, h),
                (x + side * 2, s, h),
                1.6,
                "Bright",
                sides=10,
            )
        x, _, h = pane(interp(canopy, 447), side * pi / 2, 3.3)
        box("Canopy catch", (x, 447, h - 4), (4, 23, 12), "Brass", edge=1.6)
        rod("Locking pin", (x, 447, h - 4), (x + side * 4.4, 447, h - 4), 2.6, "Bright")

    cut = next(i for i, row in enumerate(canopy) if row[0] == 470)
    for section_rows, parent, name in (
        (canopy[: cut + 1], lid, "Windshield"),
        ([interp(canopy, 477), *canopy[cut + 1 :]], root, "Rear light"),
    ):
        rows = [
            [pane(row, (i - 20) * pi / 40) for i in range(41)] for row in section_rows
        ]
        skin(name, rows[::-1], "Glazing", parent, wrap=False, cap=False)
        for side in (-1, 1):
            rail = [pane(row, side * pi / 2, 1) for row in section_rows]
            tube("Coaming", [(x, s, h + 2) for x, s, h in rail], 2.5, "Petrol", parent)
            tube(
                "Coaming piping",
                [(x + side * 2, s, h + 2) for x, s, h in rail],
                0.9,
                "Brass",
                parent,
            )
        tube(
            "Crown rail",
            [pane(row, 0, 1) for row in section_rows],
            2.4,
            "Petrol",
            parent,
        )
    for s in (248, 322, 470, 477, 596):
        row = interp(canopy, s)
        parent = lid if s <= 470 else root
        points = [pane(row, (i - 20) * pi / 40, 0.9) for i in range(41)]
        tube("Canopy arch", points, 3.4 if s != 322 else 2.6, "Midnight", parent)
        tube(
            "Arch pinstripe",
            [pane(row, (i - 20) * pi / 40, 3.1) for i in range(41)],
            1,
            "Brass",
            parent,
        )
    for angle in (-0.76, -1.27):
        tube(
            "Clear vent rail",
            [pane(interp(canopy, s), angle, 1.2) for s in range(356, 457, 5)],
            1,
            "Bright",
            lid,
        )
    for s in (360, 441):
        for angle in (-0.76, -1.27):
            row = interp(canopy, s)
            rod(
                "Vent stud",
                pane(row, angle, -0.6),
                pane(row, angle, 2.3),
                1.4,
                "Brass",
                lid,
                10,
            )
        tube(
            "Vent frame",
            [pane(interp(canopy, s), -0.76 - i * 0.051, 1.5) for i in range(11)],
            1,
            "Bright",
            lid,
        )
    ellipse("Vent handle", pane(interp(canopy, 435), -1.03, 4), (3, 8, 4), "Brass", lid)
    collection("41 • Cockpit / miniature fittings")
    box("Seat cushion", (0, 453, 4), (105, 109, 20), "Leather", edge=9)
    box("Seat back", (0, 515, 48), (110, 25, 113), "Leather", edge=11, tilt=0.24)
    box("Head rest", (0, 540, 104), (65, 25, 27), "Gasket", edge=10)
    # Padded leather rolls, raised welts and the webbing from seat back to rotary buckle.
    for x in (-42, -14, 14, 42):
        box("Seat roll", (x, 452, 12), (23, 94, 6), "Leather", edge=2.8)
        box("Backrest roll", (x, 504, 50), (23, 7, 100), "Leather", edge=3, tilt=0.24)
    for side in (-1, 1):
        x = side * 28
        path = [
            (side * 5, 440, 23),
            (side * 19, 454, 20),
            (x, 485, 20),
            (x, 490, 23),
            (x, 494, 43),
            (x, 501, 73),
            (x, 507, 98),
            (x, 512, 105),
            (x, 526, 106),
        ]
        strap = []
        for i, (u, s, h) in enumerate(path):
            angle = (
                min(pi / 2, max(0, (i - 2) * 0.73)) if i < 7 else (0.6 if i == 7 else 0)
            )
            strap.append(
                [
                    (u + du, s - d * sin(angle), h + d * cos(angle))
                    for du, d in ((-7, -1), (7, -1), (7, 1), (-7, 1))
                ]
            )
        skin("Woven harness", strap, "Harness")
        for offset in (-5, 5):
            tube(
                "Harness selvedge",
                [
                    (u + offset, s - 1 if i >= 3 else s, h + 1 if i <= 3 else h)
                    for i, (u, s, h) in enumerate(path)
                ],
                0.48,
                "Saffron",
                sides=5,
            )
        box("Strap adjuster", (x, 500, 73), (19, 5, 14), "Bright", edge=2, tilt=0.24)
        box("Harness webbing", (x, 497, 73), (14, 4, 6), "Midnight", edge=1)
        tube(
            "Seat piping",
            [
                (side * 50, 410, 13),
                (side * 50, 477, 13),
                (side * 50, 493, 28),
                (side * 50, 509, 96),
            ],
            1.1,
            "Birch",
        )
        box("Cockpit sill", (side * 60, 426, 38), (12, 155, 13), "Birch", edge=4)
        rod("Switch stalk", (side * 60, 405, 42), (side * 60, 410, 57), 1.2, "Bright")
        ellipse("Switch cap", (side * 60, 410, 57), (2.6, 2.6, 4), "Poppy")
        for s in (374, 441, 473):
            rod(
                "Console fitting",
                (side * 60, s, 44),
                (side * 60, s, 45),
                2.1,
                "Bright",
                sides=10,
            )
        for z in (22, 75):
            x = side * 49
            rod("Panel screw", (x, 344, z), (x, 345.4, z), 1.8, "Bright")
            rod("Screw recess", (x, 345.3, z), (x, 345.6, z), 0.9, "Graphite", sides=6)
    box("Buckle", (0, 441, 24), (21, 15, 5), "Titanium", edge=2)
    rod("Buckle release", (0, 441, 26), (0, 441, 29), 6.3, "Brass", sides=24)
    rod("Release button", (0, 441, 29), (0, 441, 30), 4.4, "Poppy", sides=24)
    box("Stick boot", (0, 372, 1), (19, 24, 11), "Gasket", edge=5)
    for i in range(4):
        rod(
            "Boot pleat",
            (0, 375 + i, 5 + 2 * i),
            (0, 376 + i, 7 + 2 * i),
            8 - i,
            "Graphite",
            sides=24,
        )
    rod("Control column", (0, 373, -1), (0, 396, 45), 3, "Titanium")
    rod("Stick grip", (0, 395, 42), (0, 398, 60), 5.5, "Gasket")
    ellipse("Trigger", (0, 398, 60), (3, 3, 2), "Poppy")
    for side in (-1, 1):
        box("Binnacle bearer", (side * 41, 330, 8), (8, 15, 23), "Birch", edge=1.4)
        for at in (368, 481):
            box(
                "Console bracket", (side * 67, at, 32), (23, 6, 9), "Titanium", edge=1.2
            )
        box("Webbing anchor", (side * 28, 526, 103), (19, 6, 10), "Titanium", edge=2)
    box("Instrument panel", (0, 332, 48), (115, 19, 73), "Birch", edge=8)
    box("Binnacle", (0, 341, 49), (109, 6, 65), "Midnight", edge=2)
    box("Glare hood", (0, 333, 86), (117, 25, 5), "Gasket", edge=2)
    gauges = [(-27, 62, 15), (10, 61, 18), (40, 60, 8), (-16, 32, 9), (21, 31, 8)]
    for n, (x, z, r) in enumerate(gauges):
        rod("Dial bezel", (x, 343, z), (x, 347, z), r + 1.7, "Bright", sides=36)
        rod("Dial seal", (x, 347, z), (x, 348, z), r + 0.5, "Gasket", sides=32)
        circle = [(cos(i * pi / 20), sin(i * pi / 20)) for i in range(40)]
        skin(
            "Gauge",
            [[(x + r * a, s, z + r * b) for a, b in circle] for s in (347.8, 348.3)],
            "Instrument",
            uv=[
                [((n + 0.5 + 0.49 * a) / 5, 0.5 + 0.49 * b) for a, b in circle]
                for _ in range(2)
            ],
        )
    for j in range(4):
        rod(
            "Lamp holder",
            (-46 + 5 * j, 343, 32),
            (-46 + 5 * j, 346.4, 32),
            2.3,
            "Brass",
            sides=14,
        )
        ellipse(
            "Panel lamp",
            (-46 + 5 * j, 347, 32),
            (1.8, 2, 1.8),
            "Saffron" if j == 3 else "Petrol",
        )


def placard(index, center, width, height):
    # Separate UV islands on a common atlas for the pack, receiver and two servos.
    x, s, z = center
    corners = [(-1, -1), (-1, 1), (1, 1), (1, -1)]
    rows = [
        [(x + a * width / 2, s + b * height / 2, z + h) for a, b in corners]
        for h in (-0.38, 0.24)
    ]
    uv = [
        [((1 + 0.98 * a) / 2, 1 - (index + 0.5 + 0.48 * b) / 4) for a, b in corners]
        for _ in rows
    ]
    skin("Equipment plate", rows, "Instrument labels", uv=uv)


def harness_leads(sign):
    # Fan out at the servo connectors. Sleeved three-wire leads link to the receiver.
    for i, col in enumerate(("Gasket", "Poppy", "Saffron")):
        tube(
            "Servo ribbon",
            [
                (sign * (6 + i * 3), 740, 26),
                (sign * (6 + i * 3), 746, 32),
                (sign * (18 + i * 2), 752, 30),
                (sign * (29 + i * 1.9), 758, 17),
                (sign * (28 + i * 1.9), 772, 14),
                (sign * (28 + i * 1.9), 779, 14),
            ],
            0.86,
            col,
            sides=8,
        )
    box("Servo plug", (sign * 30, 778, 14), (10, 7, 7), "Midnight", edge=0.8)
    box("Receiver plug", (sign * 9, 739, 26), (11, 7, 6), "Graphite", edge=0.7)


def services():
    collection("50 • RC installation")
    for sign in (-1, 1):
        tube(
            "Nose longeron",
            [
                (sign * 19, 79, -23),
                (sign * 26, 151, -28),
                (sign * 32, 215, -40),
                (sign * 33, 325, -47),
                (sign * 33, 520, -47),
                (sign * 44, 597, -36),
                (sign * 51, 615, -1),
            ],
            3.7,
            "Birch",
        )
        box("Receiver mount", (sign * 52, 779, 32), (8, 14, 56), "Birch", edge=2)
    box("Battery sled", (0, 396, -43), (72, 208, 6), "Birch", edge=2)
    box("Flight pack", (0, 379, -23), (51, 155, 34), "Graphite", edge=5)
    placard(1, (0, 379, -6), 46, 21)
    for s in (322, 435):
        box("Battery tie", (0, s, -24), (54, 16, 39), "Poppy", edge=3)
    box("Speed controller", (0, 217, -12), (39, 66, 15), "Midnight", edge=3)
    for x in range(-15, 16, 5):
        box("Heatsink", (x, 217, -2), (2, 47, 6), "Titanium", edge=0.75)
    for x, c in [(-10, "Poppy"), (10, "Gasket")]:
        tube(
            "Battery lead",
            [(x, 244, -12), (x + 6, 265, -9), (x + 5, 282, -12), (x, 303, -17)],
            2.6,
            c,
        )
    box("Power connector", (4, 278, -11), (32, 15, 12), "Saffron", edge=2)
    for sign in (-1, 1):
        tube(
            "Signal cable",
            [
                (sign * 6, 220, -16),
                (sign * 31, 285, -45),
                (sign * 33, 419, -51),
                (sign * 42, 597, -16),
                (sign * 42, 680, -3),
                (sign * 16, 731, 21),
            ],
            1.8,
            "Saffron",
        )
    box("Radio shelf", (0, 772, 4), (118, 209, 6), "Birch", edge=3)
    box("Receiver", (0, 710, 19), (37, 57, 22), "Graphite", edge=4)
    placard(0, (0, 705, 30), 32, 17)
    for i in range(6):
        box("Receiver pin", (13 - i * 5.3, 737, 26), (3.6, 10, 5), "Brass", edge=0.6)
    for sign in (-1, 1):
        x = sign * 29
        tube(
            "Diversity aerial",
            [(x / 2, 691, 24), (x, 668, 39), (x * 2, 630, 65)],
            1,
            "Gasket",
        )
        box("Tail servo", (x, 798, 23), (24, 43, 38), "Graphite", edge=3)
        box("Servo tab", (x, 798, 34), (27, 54, 4), "Poppy", edge=1.5)
        rod("Servo boss", (x, 808, 36), (x, 808, 48), 7, "Brass")
        placard(2 if sign < 0 else 3, (x, 792, 42), 20, 9)
        harness_leads(sign)
        tail_drive(sign)


def backbone():
    collection("51 • Fuselage structure")
    stations = G["service_formers"]
    # Open, laminated frames sit just inside the elliptical shell.
    for s in stations:
        row = interp(G["hull"], s)
        width = min(9, row[1] * 0.19)
        contours = []
        for shift, inset in ((-2, 0), (2, 0), (2, width), (-2, width)):
            contour = []
            for i in range(48):
                x, _, z = hull_point(row, pi * i / 24, -1.9 - inset)
                contour.append((x, s + shift, z))
            contours.append(contour)
        ring_mesh("Ply former", contours, ["Walnut", "Spruce", "Birch", "Spruce"])
    # The longerons meet the same points on every former. Interpolate extra
    # stations on the curves to stay inside the fuselage between frames.
    nodes = sorted(
        {*stations, *(s for s, *_ in G["hull"] if stations[0] < s < stations[-1])}
    )
    for side in (-1, 1):
        for t in (1.04, 2.12):
            points = [hull_point(interp(G["hull"], s), side * t, -3.3) for s in nodes]
            tube("Spruce longeron", points, 2.15, "Birch")
        for i, (a, b) in enumerate(pairwise(stations[2:])):
            ua, ub = (1.04, 2.12) if i % 2 else (2.12, 1.04)
            tube(
                "Diagonal brace",
                [
                    hull_point(interp(G["hull"], s), side * t, -4)
                    for s, t in ((a, ua), (b, ub))
                ],
                1.7,
                "Walnut",
            )
        # Through rails carry the equipment pallet directly on the first frames.
        box("Radio bearer", (side * 51, 751, 0), (8, 282, 8), "Walnut", edge=1)
        for s in (686, 836):
            rod(
                "Shelf bolt", (side * 53, s, 5), (side * 53, s, 9), 3, "Brass", sides=12
            )
            rod(
                "Bolt centre",
                (side * 53, s, 8.9),
                (side * 53, s, 9.2),
                1.6,
                "Graphite",
                sides=6,
            )
    # Two independent cable guides on each intermediate frame.
    for s in stations[2:-1]:
        h = interp(G["hull"], s)[2]
        r = interp(G["hull"], s)[1]
        box("Cable bridge", (0, s, h - 1), (2 * r - 9, 6, 6), "Birch", edge=1)


def tail_drive(sign):
    channel = "Rudder" if sign > 0 else "Elevator"
    key = channel.lower()
    x = sign * 29
    servo = pivot(key + "_servo_hinge", (x, 808, 48), root)
    drive(
        servo,
        "z",
        channel,
        -25 if sign > 0 else -17,
        25 if sign > 0 else 17,
        -1.52 * sign,
    )
    box(
        "Servo horn " + key,
        (x - sign * 10, 808, 48),
        (31, 9, 3),
        "Porcelain",
        servo,
        1.3,
    )
    rod("Servo screw", (x, 808, 49), (x, 808, 51), 3.1, "Titanium", servo, 10)
    rod("Servo link pin", (sign * 9, 808, 46), (sign * 9, 808, 54), 2.1, "Brass", servo)
    slider("servo_" + key, (sign * 9, 862, 51), (sign * 9, 808, 52), servo, 1.12)
    guide = (sign * 27, 1519, 44)
    path = [
        (sign * 9, 862, 51),
        (sign * 9, 902, 49),
        (sign * 10, 1175, 45),
        (sign * 11, 1315, 44),
        (sign * 12, 1435, 44),
        (sign * 17, 1475, 44),
        guide,
    ]
    tube("Bowden housing " + key, path, 1.95, "Midnight")
    tube("Fairlead ferrule " + key, path[-2:], 2.8, "Brass")
    ellipse("Tail exit", (sign * 21, 1496, 44), (4, 15, 5), "Petrol")
    ball = G[key + "_ball"]
    bx, bs, bh = ball
    if sign > 0:
        parent = bpy.data.objects["rudder_hinge"]
        rows = [
            [(u, bs + ds, bh + dh) for ds, dh in ((-w, -2), (-w, 2), (w, 2), (w, -2))]
            for u, w in ((2, 11), (16, 9), (32, 5), (36, 2))
        ]
        pin = (0, 0, 4)
    else:
        parent = bpy.data.objects["elevator_left_hinge"]
        rows = [
            [(bx + dx, bs + ds, v) for dx, ds in ((-2, -w), (-2, w), (2, w), (2, -w))]
            for v, w in ((72, 11), (58, 8), (42, 5), (38, 2))
        ]
        pin = (4, 0, 0)
        rod(
            "Elevator torque tube",
            (-36, 1648, 72),
            (36, 1648, 72),
            2.8,
            "Titanium",
            parent,
        )
    skin(channel + " horn", rows, "Midnight", parent)
    rod(
        channel + " clevis pin",
        tuple(b - d for b, d in zip(ball, pin)),
        tuple(b + d for b, d in zip(ball, pin)),
        2.2,
        "Brass",
        parent,
    )
    ellipse(channel + " ball", ball, (3, 3, 3), "Titanium", parent)
    slider(key, guide, ball, parent, 1.27)


def ring_mesh(name, contours, materials, parent=root):
    n = len(contours[0])
    faces = []
    colors = []
    for i in range(len(contours)):
        j = i * n
        k = ((i + 1) % len(contours)) * n
        for a in range(n):
            b = (a + 1) % n
            faces.append((j + a, j + b, k + b, k + a))
            colors.append(materials[i])
    points = [xyz(v) for contour in contours for v in contour]
    uv = (
        [(0.5 + p.x * 4, 0.5 + p.z * 3) for p in points] if "Spruce" in colors else None
    )
    return mesh(name, points, faces, colors, parent, uv=uv)


def annulus(name, front, back, inner, outer, material, parent=root):
    sections = [(front, inner), (front, outer), (back, outer), (back, inner)]
    contours = [
        [(r * cos(i * pi / 24), s, r * sin(i * pi / 24)) for i in range(48)]
        for s, r in sections
    ]
    return ring_mesh(name, contours, [material] * 4, parent)


def drive_unit():
    collection("60 • Outrunner / fixed")
    r = G["motor_diameter"] / 2
    rear = 87 + G["motor_length"]
    annulus("Firewall", 76, 82, 9, 32, "Birch")
    annulus("Carrier", 82, 86, 9, 22, "Titanium")
    annulus("Bearing", 72, 90, 3.15, 9, "Graphite")
    annulus("Stator", 86, 127, 3.18, 11.4, "Titanium")
    annulus("Bearing race", 125, 127.3, 3.15, 6, "Brass")
    for i in range(12):
        a = i * pi / 6

        def pole(s, radius, offset, a=a):
            return (
                radius * cos(a) - offset * sin(a),
                s,
                radius * sin(a) + offset * cos(a),
            )

        skin(
            "Stator tooth",
            [
                [
                    pole(s, radius, edge)
                    for radius, edge in (
                        (11, -1.82),
                        (16.4, -1.82),
                        (16.4, 1.82),
                        (11, 1.82),
                    )
                ]
                for s in (90, 121)
            ],
            "Graphite",
        )
        for turn in range(4):
            rad = 12.0 + turn * 1.07
            tube(
                "Enamel coil",
                [
                    pole(s, rad, t)
                    for s, t in [
                        (89, -2.1),
                        (88, 0),
                        (89, 2.1),
                        (92, 2.8),
                        (118, 2.8),
                        (122, 2.1),
                        (123, 0),
                        (122, -2.1),
                        (118, -2.8),
                        (92, -2.8),
                        (89, -2.1),
                    ]
                ],
                0.49,
                "Copper",
                sides=6,
            )
    for angle in range(4):
        a = angle * pi / 2 + pi / 4
        x, z = 16 * cos(a), 16 * sin(a)
        rod("Motor screw", (x, 73, z), (x, 87, z), 2.3, "Bright", sides=10)
        rod("Socket", (x, 72.7, z), (x, 73.1, z), 1.35, "Gasket", sides=6)
    for i, c in enumerate(("Saffron", "Poppy", "Gasket")):
        x = (i - 1) * 7
        tube(
            "Motor phase",
            [
                (x, 84, -14),
                (x, 88, -23),
                (x, 105, -25),
                (x, 145, -26),
                (x, 167, -20),
                (x, 195, -13),
            ],
            2.1,
            c,
        )
        rod("Bullet connector", (x, 146, -25), (x, 161, -22), 2.9, "Brass")
    collection("61 • Outrunner / rotating")
    prop = pivot("propeller", (0, G["pin_aft"], 0), root)
    drive(prop, "y", "Shaft spin", 0, 720)
    rod("Motor shaft", (0, 20, 0), (0, rear + 3, 0), 3, "Bright", prop, 32)
    for s, rad, c, width in [
        (92, r, "Poppy", 3.03),
        (95, r, "Graphite", 4),
        (118, r, "Graphite", 6.04),
        (124, r, "Poppy", 4.02),
        (128, r, "Titanium", 3),
        (131, 9, "Graphite", 3),
    ]:
        if s in (92, 95, 118, 124):
            # Open centre, with the winding heads visible through the cage.
            annulus("Rotor collar", s, s + width, rad - 2, rad, c, prop)
        else:
            rod("Rotor backplate", (0, s, 0), (0, s + width, 0), rad, c, prop, 48)
    for i in range(14):
        a = i * pi / 7
        rings = []
        for s in (98.96, 118.04):
            rings.append(
                [
                    (rr * cos(a + da), s, rr * sin(a + da))
                    for rr, da in [
                        (16.9, -0.117),
                        (19, -0.117),
                        (19, 0.117),
                        (16.9, 0.117),
                    ]
                ]
            )
        skin("Bell bridge", rings, "Graphite", prop)
        # Bonded magnet strip behind each bridge with a small radial air gap.
        strip = [
            [
                (rad * cos(a + da), s, rad * sin(a + da))
                for rad, da in (
                    (16.78, -0.104),
                    (17.14, -0.104),
                    (17.14, 0.104),
                    (16.78, 0.104),
                )
            ]
            for s in (99, 118)
        ]
        skin("Rotor magnet", strip, "Titanium", prop)
        rod(
            "Rotor bolt",
            (14 * cos(a), 130, 14 * sin(a)),
            (14 * cos(a), 131.5, 14 * sin(a)),
            1.15,
            "Bright",
            prop,
            8,
        )
    collection("62 • Spinner and yoke")
    spinner = [
        (0, 2),
        (1, 6),
        (4, 11),
        (10, 17),
        (19, 22.5),
        (29, 26.6),
        (39, 29),
        (45, 30),
        (48, 30.3),
        (52, 30.7),
        (54, 30.7),
    ]
    skin(
        "Spinner",
        [
            [(rad * cos(i * pi / 36), s, rad * sin(i * pi / 36)) for i in range(72)]
            for s, rad in spinner
        ],
        lambda i, j: "Poppy" if i < 7 else "Saffron" if i == 7 else "Midnight",
        prop,
    )
    rod("Retainer", (0, -0.8, 0), (0, 1, 0), 3, "Titanium", prop, 16)
    rod("Retainer socket", (0, -1, 0), (0, -0.6, 0), 1.8, "Gasket", prop, 6)
    rod("Spinner backplate", (0, 54, 0), (0, 55, 0), 30.5, "Titanium", prop, 64)
    rod("Clamp collet", (0, 32, 0), (0, 68, 0), 6.7, "Graphite", prop, 32)
    pin, station = G["pin_radius"], G["pin_aft"]
    for sign, side in [(-1, "left"), (1, "right")]:
        x = sign * pin
        for f in (-1, 1):
            z = f * (G["blade_root_width"] / 2 + 2.15)
            box(
                "Clevis fork",
                (sign * 29, station, z),
                (19, 13, 3.5),
                "Titanium",
                prop,
                1.4,
            )
            rod(
                "Machined ear",
                (x, station, z - 1.75),
                (x, station, z + 1.75),
                6.5,
                "Titanium",
                prop,
                24,
            )
            rod(
                "Thrust washer",
                (x, station, f * 7.7),
                (x, station, f * 8.5),
                4.6,
                "Brass",
                prop,
                24,
            )
        rod("Hinge pin", (x, station, -10), (x, station, 10), 1.9, "Bright", prop)
        rod("Hinge cap", (x, station, 8), (x, station, 10.6), 3.5, "Bright", prop, 20)
        rod(
            "Hex recess",
            (x, station, 10.6),
            (x, station, 10.8),
            2.15,
            "Graphite",
            prop,
            6,
        )
        rod(
            "Lock nut",
            (x, station, -11.3),
            (x, station, -8.1),
            3.85,
            "Titanium",
            prop,
            6,
        )
        collection("63 • Folding blades")
        blade = pivot("blade_" + side + "_hinge", (x, station, 0), prop)
        drive(blade, "z", "Blade fold", 0, G["fold_degrees"], -sign)
        rod("Root boss", (x, station, -4), (x, station, 4), 6.6, "Blade", blade, 32)
        box(
            "Blade tang", (x + sign * 7, station, 0), (12, 10, 7.5), "Blade", blade, 1.7
        )
        span = G["propeller_radius"] - pin
        rows, uv = [], []
        for dist, c, sweep in [
            (8, 8, 0),
            (13, 10, 0),
            (18, 15, 1),
            (26, 21, 2.6),
            (37, 24, 3.7),
            (51, 25, 4),
            (69, 24.5, 3.2),
            (91, 22.5, 2),
            (114, 19, 1),
            (130, 16.2, 0),
            (135, 15, 0),
            (140, 14, -0.3),
            (149, 12, -0.6),
            (154, 9, -1),
            (span - 2, 6, -1.6),
            (span, 2, -2.2),
        ]:
            angle = min(0.60, atan2(G["pitch_reference"], 2 * pi * (pin + dist)))
            row, coords = [], []
            for face in (1, -1):
                for i in range(17) if face == 1 else range(16, 0, -1):
                    t = 0.5 - 0.5 * cos(pi * i / 16)
                    # Read both inscriptions upright when viewed from the nose.
                    along = (dist - 8) / (span - 8)
                    coords.append((1 - along, t) if sign > 0 else (along, 1 - t))
                    u = (t - 0.5) * c
                    w = c * (face * section(t, 0.116) + 0.075 * t * (1 - t))
                    row.append(
                        (
                            sign * (pin + dist),
                            station + u * sin(angle) - w * cos(angle),
                            sign * (sweep + u * cos(angle) + w * sin(angle)),
                        )
                    )
            rows.append(row)
            uv.append(coords)
        surface = skin(
            "Carbon blade " + side,
            rows,
            lambda i, j: (
                "Poppy" if i in (12, 13, 14) else "Saffron" if i == 10 else "Blade"
            ),
            blade,
            uv,
        )
        # Flip the spanwise back face mapping separately at both UV seams.
        layer = surface.data.uv_layers.active.data
        for face in surface.data.polygons:
            if len(face.vertices) == 4 and any(v % 33 > 16 for v in face.vertices):
                for loop in face.loop_indices:
                    layer[loop].uv.x = 1 - layer[loop].uv.x
        collection("62 • Spinner and yoke")
    return prop


def hardware():
    for sign, side in [(-1, "left"), (1, "right")]:
        collection("14 • Wing fittings / " + side)

        # Top surface, at a physical point on the inner or outer panel.
        def surface(x, s, f=1):
            _, le, te, _, thick = interp(G["wing"], x)
            t = (s - le) / (te - le)
            return wing_center(x, t) + f * section(t, thick) * (te - le)

        # A low teardrop fairing houses the position lamp under a coloured lens.
        station = 774
        tip = 2060
        base = surface(tip, station)
        for scale, height, level, finish in [
            (1, 2, 0, "Midnight"),
            (0.91, 1.4, 1.8, "Bright"),
            (0.81, 4.2, 2.7, "Port lens" if sign < 0 else "Starboard lens"),
        ]:
            rows = []
            for d, w in [
                (-17, 0.10),
                (-16, 0.56),
                (-13, 0.84),
                (-8, 1),
                (-1, 0.93),
                (7, 0.68),
                (18, 0.37),
                (25, 0.08),
            ]:
                rows.append(
                    [
                        (
                            sign * (tip + 8 * scale * w * cos(i * pi / 10)),
                            station + d * scale,
                            base
                            + level
                            + height * w * sin(i * pi / 10)
                            - max(0, d) * 0.054,
                        )
                        for i in range(20)
                    ]
                )
            skin("Position lamp " + side, rows, finish)
        for ds in (-3, 4, 11):
            tube(
                "Lens flute",
                [
                    (
                        sign * (tip + dx),
                        station + ds,
                        base
                        + (
                            4.13 - 0.21 * dx**2
                            if ds == 11
                            else (6.8 if ds < 0 else 5.7) - 0.107 * dx**2
                        ),
                    )
                    for dx in (range(-3, 4) if ds == 11 else range(-4, 5))
                ],
                0.38,
                "Bright",
                sides=5,
            )

        def strip(name, x0, x1, s, w, h, offset, material, parent=root, sign=sign):
            rows = []
            for x in (x0, x1):
                z = surface(x, 694 if name == "Spoiler highlight" else s) + offset
                rows.append(
                    [
                        (sign * x, s + ds, z + dz)
                        for ds, dz in [(-w / 2, 0), (w / 2, 0), (w / 2, h), (-w / 2, h)]
                    ]
                )
            return skin(name, rows, material, parent)

        strip("Spoiler recess", 222, 594, 694, 32, 2, -1, "Midnight")
        brake = pivot(
            "airbrake_" + side + "_hinge",
            (sign * 228, 680, surface(228, 680)),
            root,
            (1, 0, sign * (surface(590, 680) - surface(228, 680)) / 362),
        )
        drive(brake, "x", "Spoilers", 0, 65, -1)
        strip("Spoiler blade", 229, 587, 694, 26, 2, 0.9, "Poppy", brake)
        strip("Spoiler highlight", 231, 585, 704, 3, 0.55, 2.72, "Saffron", brake)
        for x in (245, 389, 570):
            z = surface(x, 694)
            rod(
                "Flush pin",
                (sign * x, 694, z + 1),
                (sign * x, 694, z + 3.4),
                2.0,
                "Bright",
                brake,
                10,
            )
        for x in (910, 1380, 1900):
            s = 770 + (x - 860) * 0.04
            z = 229 - (x - 860) * 0.0193
            rod(
                "Hinge barrel",
                (sign * (x - 9), s - 0.36, z + 0.17),
                (sign * (x + 9), s + 0.36, z - 0.17),
                2.3,
                "Titanium",
            )
        s, x = 744, 1230
        z = surface(x, s, -1)
        box(
            "Servo inspection door",
            (sign * x, s, z - 1),
            (58, 61, 4),
            "Midnight",
            edge=1.7,
        )
        for dx in (-23, 23):
            for ds in (-23, 23):
                rod(
                    "Door fastener",
                    (sign * (x + dx), s + ds, z - 2),
                    (sign * (x + dx), s + ds, z - 4),
                    1.8,
                    "Bright",
                )
        ellipse("Drive shroud", (sign * x, s + 8, z - 4), (10, 23, 9), "Petrol")
        horn = bpy.data.objects["aileron_" + side + "_hinge"]
        box("Control horn", (sign * x, 803, z - 4), (3, 14, 25), "Graphite", horn, 1.4)
        rod(
            "Ball link",
            (sign * x - 3, 803, z - 13),
            (sign * x + 3, 803, z - 13),
            3,
            "Brass",
            horn,
        )
        slider(side, (sign * x, s + 9, z - 11), (sign * x, 803, z - 13), horn, 1.5)


def slider(key, base, tip, parent, radius):
    # The visible rod slides through its guide. Its distal end follows the moving pin.
    socket = pivot("pushrod_socket_" + key, base, root)
    target = pivot("ball_" + key, tip, parent)
    length = (target.matrix_world.translation - socket.matrix_world.translation).length
    x, s, z = base
    rod(
        "Pushrod " + key,
        base,
        (x, s + length * 1000, z),
        radius,
        "Graphite" if key in ("elevator", "rudder") else "Bright",
        socket,
    )
    track = socket.constraints.new("DAMPED_TRACK")
    track.track_axis = "TRACK_NEGATIVE_Y"
    track.target = target
    stretch = socket.driver_add("scale", 1).driver
    var = stretch.variables.new()
    var.type = "LOC_DIFF"
    var.name = "reach"
    var.targets[0].id = target
    anchor = pivot("fairlead_" + key, base, root)
    var.targets[1].id = anchor
    stretch.expression = f"reach/{length:.9f}"


def sequence():
    # A slow mechanical showcase only. The shaft turns only while fully deployed.
    folded = G["fold_degrees"]
    for frame, caption, values in [
        (1, "Soaring", (folded, 0, 0, 0, 0, 0)),
        (16, "Deploy", (folded, 0, 0, 0, 0, 0)),
        (48, "Extended", (0, 0, 0, 0, 0, 0)),
        (92, "Brake shaft", (0, 720, 0, 0, 0, 0)),
        (99, "Stow", (0, 720, 0, 0, 0, 0)),
        (134, "Folded", (folded, 720, 0, 0, 0, 0)),
        (163, "Approach", (folded, 720, 14, -13, 18, 61)),
        (180, "Neutral", (folded, 720, 0, 0, 0, 0)),
    ]:
        scene.timeline_markers.new(caption, frame=frame)
        for key, value in zip(
            ["Blade fold", "Shaft spin", "Ailerons", "Elevator", "Rudder", "Spoilers"],
            values,
        ):
            root[key] = float(value)
            root.keyframe_insert(data_path='["' + key + '"]', frame=frame)
    for frame, angle in [
        (1, 0),
        (180, 0),
        (211, G["canopy_open_degrees"]),
        (219, G["canopy_open_degrees"]),
        (240, 0),
    ]:
        root["Canopy"] = float(angle)
        root.keyframe_insert(data_path='["Canopy"]', frame=frame)
    scene.timeline_markers.new("Cockpit open", frame=211)
    scene.frame_set(48)
    bpy.context.view_layer.update()


flying_surfaces()
wing_frame()
hull()
cockpit()
services()
backbone()
propeller = drive_unit()
hardware()
sequence()
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        space = area.spaces.active
        space.clip_start = 0.001
        space.shading.type = "MATERIAL"
        space.overlay.show_overlays = False
        space.region_3d.view_location = (0, -0.88, 0.09)
        space.region_3d.view_distance = 3.6
        space.region_3d.view_rotation = Vector((-1, -1.75, -1.07)).to_track_quat(
            "-Z", "Y"
        )
bpy.context.view_layer.objects.active = root
root.select_set(True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "Minuet-42.blend"), compress=True)
print("MINUET", len(scene.objects), "objects")
bpy.ops.export_scene.gltf(
    filepath=str(OUT / "Minuet-42.glb"),
    export_format="GLB",
    export_current_frame=True,
    export_yup=True,
    export_animations=False,
    export_extras=True,
    export_cameras=False,
    export_lights=False,
    export_image_format="AUTO",
)
