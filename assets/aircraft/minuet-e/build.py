"""Build Minuet 42 in Blender. Input coordinates are right, aft, up in millimetres."""

import json
import sys
from itertools import pairwise
from math import atan2, cos, pi, radians, sin, sqrt
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
OUT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
G = json.loads((HERE / "dimensions.json").read_text())
OUT.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"
scene.unit_settings.length_unit = "MILLIMETERS"
scene.render.fps = 30
scene.frame_end = 180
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


mat("Porcelain", "FFF1CD", 0.28, coat=0.26)
mat("Petrol", "006466", 0.25, coat=0.38)
mat("Midnight", "06303B", 0.29, coat=0.3)
mat("Poppy", "E84319", 0.24, coat=0.38)
mat("Saffron", "F4AC38", 0.3, coat=0.23)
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
root["instructions"] = "Frames 1 cruise, 48 deploy, 96 stop, 134 folded, 163 approach"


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


def panel(kind, side, role, limits, axis, moving=False, full=False, parent=root):
    # Hinge lines are straight in model space, including across the tapered outer panels.
    table = G[kind]
    a, b = limits
    pitch = 60 if kind == "wing" else 46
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
                    h += 4 * 0.018 * t * (1 - t) * c
                    # Smoothly remove the camber at the bearing line.
                    h -= 4 * 0.018 * 0.77 * 0.23 * c * min(1, (t / 0.77) ** 3)
                    h -= (
                        f
                        * 0.40
                        * sin(pi * max(0, t - 0.29) / 0.71)
                        * sin(pi * u / pitch) ** 2
                    )
                    h += (u - 860) * 0.0007 if u > 860 else 0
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


def flying_surfaces():
    start, stop = G["aileron_start"], G["aileron_end"]

    def hinge(x):
        return G["aileron_axis_aft"] + G["aileron_axis_slope"] * (x - start)

    for sign, side in [(-1, "left"), (1, "right")]:
        collection("10 • Gull wing / " + side)
        panel("wing", sign, "Inner_" + side, (48, start - 0.65), hinge, full=True)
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
        panel("tail", sign, "Ear_" + side, (422.7, 466), elevator, full=True)
        e = pivot("elevator_" + side + "_hinge", (0, elevator(0), 72), root)
        panel("tail", sign, "Elevator_" + side, (28, 419), elevator, True, parent=e)
        drive(e, "x", "Elevator", -17, 17)
    rudder = lambda z: G["rudder_axis_aft"]
    panel("fin", 1, "Keel", (36, 351), rudder)
    panel("fin", 1, "Fin crown", (351.3, 356), rudder, full=True)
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


def hull():
    collection("30 • Shell / removable nose")
    stations = G["hull"]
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
        skin(
            name,
            [[hull_point(row, t) for t in angles] for row in rows],
            lambda i, j, first=first: enamel(first + i, j),
            uv=uv,
        )
    for s in (80, 218, 609, 920, 1390):
        row = interp(stations, s)
        tube(
            "Circumferential panel joint",
            [hull_point(row, 2 * pi * i / 80, 0.06) for i in range(81)],
            0.65 if s != 218 else 1.2,
            "Brass" if s in (80, 218) else "Midnight",
        )
    for sign in (-1, 1):
        collection("30 • Shell / removable nose")
        for s in (98, 114, 130, 146):
            x = interp(stations, s)[1]
            # Louvres sit above the folding blades.
            p = (sign * (x - 4.4), s, 21)
            ellipse("Cooling inlet", p, (3.3, 4.5, 9.5), "Gasket")
            ellipse(
                "Louvre lip", (p[0] + sign * 0.5, s + 2, 21), (3.2, 2.2, 9.6), "Brass"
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
        # Broad faired saddles tie the dihedral roots into the upper deck.
        ellipse("Root fillet", (sign * 57, 703, 93), (45, 181, 36), "Petrol")
        ellipse("Shoulder", (sign * 52, 584, 95), (35, 68, 30), "Petrol")
        for s in (603, 813):
            rod("Joiner cap", (sign * 72, s, 111), (sign * 72, s, 122), 5.7, "Brass")
            rod(
                "Joiner drive",
                (sign * 72, s, 121),
                (sign * 72, s, 122.4),
                2.6,
                "Gasket",
                sides=6,
            )
        for s in (988, 1012, 1036):
            row = interp(stations, s)
            p = hull_point(row, sign * 1.44, 0.5)
            ellipse("Air outlet", p, (1.2, 6.1, 4), "Gasket")
    collection("32 • Belly wheel and skids")
    y = G["main_wheel_aft"]
    box("Wheel well", (0, y, -79), (51, 123, 23), "Gasket", edge=10)
    wheel = pivot("wheel_hinge", (0, y, -81), root)
    rings = []
    for x, r in [
        (-16, 27),
        (-16, 41),
        (-13, 47),
        (-7, 51),
        (0, 52),
        (7, 51),
        (13, 47),
        (16, 41),
        (16, 27),
    ]:
        rings.append(
            [
                (x, y + r * sin(i * pi / 32), -81 + r * cos(i * pi / 32))
                for i in range(64)
            ]
        )
    skin("Low pressure tyre", rings, "Tyre", wheel)
    for x in (-8, 0, 8):
        tube(
            "Tread groove",
            [
                (x, y + 51.36 * sin(i * pi / 42), -81 + 51.36 * cos(i * pi / 42))
                for i in range(85)
            ],
            0.75,
            "Gasket",
            wheel,
        )
    for sign in (-1, 1):

        def axle(x1, x2, r, m, sign=sign):
            rod("Axle", (sign * x1, y, -81), (sign * x2, y, -81), r, m, wheel, sides=32)

        axle(15, 17, 29, "Bright")
        axle(17, 18, 24, "Titanium")
        axle(18, 20, 11, "Brass")
        for i in range(6):
            s = y + 17 * sin(i * pi / 3)
            z = -81 + 17 * cos(i * pi / 3)
            rod(
                "Wheel vent",
                (sign * 17, s, z),
                (sign * 18.6, s, z),
                4.6,
                "Midnight",
                wheel,
            )
        box("Fork cheek", (sign * 22, y, -77), (6, 48, 49), "Titanium", edge=2.5)
        rod("Axle nut", (sign * 24, y, -81), (sign * 29, y, -81), 8, "Bright", sides=6)
    for s, h in [(250, -70), (390, -91), (552, -101)]:
        box("Skid mount", (0, s, h), (22, 30, 22), "Gasket", edge=3)
    path = [(0, 172, -51), (0, 228, -75), (0, 300, -91), (0, 424, -106), (0, 575, -111)]
    for z, r, m in [(0, 6, "Birch"), (-5, 3, "Titanium")]:
        skin(
            "Sprung skid",
            [
                [(x, s, h + z + k) for x, k in [(-12, -r), (12, -r), (12, r), (-12, r)]]
                for _, s, h in path
            ],
            m,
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

    rows = [[pane(row, (i - 20) * pi / 40) for i in range(41)] for row in canopy]
    # Outward faces on a single curved glazing sheet.
    skin("Windshield", rows[::-1], "Glazing", wrap=False, cap=False)
    for side in (-1, 1):
        tube(
            "Coaming", [pane(row, side * pi / 2, 1) for row in canopy], 4.1, "Midnight"
        )
        tube(
            "Coaming piping",
            [pane(row, side * pi / 2, 4.4) for row in canopy],
            1.5,
            "Birch",
        )
        for row in canopy[1::2]:
            x, s, h = pane(row, side * pi / 2, 4)
            rod("Latch stud", (x, s, h), (x + side * 2, s, h), 1.85, "Bright", sides=10)
    for s in (248, 322, 516, 596):
        row = interp(canopy, s)
        points = [pane(row, (i - 20) * pi / 40, 0.9) for i in range(41)]
        tube("Canopy arch", points, 4 if s in (248, 596) else 2.6, "Midnight")
        tube(
            "Arch pinstripe",
            [pane(row, (i - 20) * pi / 40, 3.1) for i in range(41)],
            1,
            "Brass",
        )
    tube("Crown rail", [pane(row, 0, 1) for row in canopy], 2.4, "Petrol")
    # Port sliding vent with two rails and a thumb knob.
    for angle in (-0.76, -1.27):
        tube(
            "Clear vent rail",
            [pane(interp(canopy, s), angle, 1.2) for s in range(375, 491, 5)],
            1,
            "Bright",
        )
    for s in (377, 468):
        tube(
            "Vent frame",
            [pane(interp(canopy, s), -0.76 - i * 0.051, 1.5) for i in range(11)],
            1,
            "Bright",
        )
    ellipse("Vent handle", pane(interp(canopy, 461), -1.03, 4), (3, 8, 4), "Brass")
    collection("41 • Cockpit / miniature fittings")
    box("Seat cushion", (0, 453, 4), (105, 109, 20), "Leather", edge=9)
    box("Seat back", (0, 515, 48), (110, 25, 113), "Leather", edge=11, tilt=0.24)
    box("Head rest", (0, 540, 104), (65, 25, 27), "Gasket", edge=10)
    for side in (-1, 1):
        x = side * 26
        box("Shoulder strap", (x, 501, 56), (15, 4, 94), "Harness", edge=1.8, tilt=0.24)
        box("Harness adjuster", (x, 500, 73), (19, 5, 14), "Bright", edge=2, tilt=0.24)
        box("Harness webbing", (x, 496, 73), (14, 4, 6), "Midnight", edge=1)
        tube(
            "Lap strap", [(x, 486, 23), (x, 460, 21), (side * 4, 442, 20)], 5, "Harness"
        )
        box("Cockpit sill", (side * 60, 426, 38), (12, 155, 13), "Birch", edge=4)
        rod("Switch stalk", (side * 60, 405, 42), (side * 60, 410, 57), 1.2, "Bright")
        ellipse("Switch cap", (side * 60, 410, 57), (2.6, 2.6, 4), "Poppy")
    for i in range(4):
        box(
            "Backrest stitch",
            (-39 + 26 * i, 495, 44),
            (1.3, 3, 76),
            "Birch",
            edge=0.55,
            tilt=0.24,
        )
    box("Buckle", (0, 441, 24), (17, 14, 6), "Bright", edge=2)
    rod("Control column", (0, 373, -8), (0, 396, 45), 3, "Titanium")
    rod("Stick grip", (0, 395, 42), (0, 398, 60), 5.5, "Gasket")
    ellipse("Trigger", (0, 398, 60), (3, 3, 2), "Poppy")
    box("Instrument panel", (0, 332, 48), (115, 19, 73), "Birch", edge=8)
    box("Binnacle", (0, 341, 49), (109, 6, 65), "Midnight", edge=2)
    box("Glare hood", (0, 333, 86), (117, 25, 5), "Gasket", edge=2)
    gauges = [(-27, 62, 15), (10, 61, 18), (40, 60, 8), (-16, 32, 9), (21, 31, 8)]
    for n, (x, z, r) in enumerate(gauges):
        rod("Dial bezel", (x, 343, z), (x, 347, z), r + 1.7, "Bright", sides=36)
        rod("Dial seal", (x, 347, z), (x, 348, z), r + 0.5, "Gasket", sides=32)
        circle = [(cos(i * pi / 20), sin(i * pi / 20)) for i in range(40)]
        mesh(
            "Gauge",
            [xyz((x + r * a, 348.2, z + r * b)) for a, b in circle],
            [list(range(40))],
            "Instrument",
            uv=[((n + 0.5 + 0.49 * a) / 5, 0.5 + 0.49 * b) for a, b in circle],
            closed=False,
        )
    for j in range(4):
        ellipse(
            "Panel lamp",
            (-46 + 5 * j, 347, 32),
            (1.8, 2, 1.8),
            "Saffron" if j == 3 else "Petrol",
        )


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
            ],
            3.7,
            "Birch",
        )
        box("Receiver mount", (sign * 52, 779, 32), (8, 14, 56), "Birch", edge=2)
    box("Battery sled", (0, 387, -43), (80, 242, 6), "Birch", edge=2)
    box("Flight pack", (0, 379, -23), (51, 155, 34), "Graphite", edge=5)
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
        box("Servo horn", (x - sign * 10, 808, 48), (31, 9, 3), "Porcelain", edge=1.3)
        tube(
            "Bowden housing",
            [
                (sign * 9, 808, 51),
                (sign * 10, 860, 50),
                (sign * 12, 1270, 42),
                (sign * 10, 1512, 44),
            ],
            1.8,
            "Bright",
        )


def drive_unit():
    collection("60 • Outrunner / fixed")
    r = G["motor_diameter"] / 2
    rear = 87 + G["motor_length"]
    rod("Firewall", (0, 76, 0), (0, 82, 0), 32, "Birch", sides=56)
    rod("Carrier", (0, 82, 0), (0, 86, 0), 22, "Titanium", sides=48)
    rod("Bearing", (0, 72, 0), (0, 90, 0), 9, "Graphite", sides=36)
    rod("Stator", (0, 86, 0), (0, 128, 0), 12, "Titanium", sides=32)
    for i in range(12):
        a = i * pi / 6

        def pole(s, radius, offset, a=a):
            return (
                radius * cos(a) - offset * sin(a),
                s,
                radius * sin(a) + offset * cos(a),
            )

        rod("Stator tooth", pole(90, 13, 0), pole(123, 13, 0), 3.6, "Graphite", sides=8)
        for turn in range(4):
            rad = 12.1 + turn * 1.15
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
                0.62,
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
        (92, r, "Poppy", 3),
        (95, r, "Graphite", 4),
        (118, r, "Graphite", 6),
        (124, r, "Poppy", 4),
        (128, r, "Titanium", 3),
        (131, 9, "Graphite", 3),
    ]:
        if s in (92, 95, 118, 124):
            # Open centre, with the winding heads visible through the cage.
            rings = []
            for y, rr in [
                (s, rad - 2),
                (s, rad),
                (s + width, rad),
                (s + width, rad - 2),
            ]:
                rings.append(
                    [
                        (rr * cos(i * pi / 24), y, rr * sin(i * pi / 24))
                        for i in range(48)
                    ]
                )
            skin("Rotor collar", rings, c, prop, cap=False)
        else:
            rod("Rotor backplate", (0, s, 0), (0, s + width, 0), rad, c, prop, 48)
    for i in range(14):
        a = i * pi / 7
        rings = []
        for s in (98, 119):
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
            _, le, te, base, thick = interp(G["wing"], x)
            t = (s - le) / (te - le)
            h = (
                base
                + f * section(t, thick) * (te - le)
                + 0.072
                * (t * (1 - t) - 0.77 * 0.23 * min(1, (t / 0.77) ** 3))
                * (te - le)
            )
            return h + max(0, x - 860) * 0.0007

        def strip(name, x0, x1, s, w, h, offset, material, parent=root, sign=sign):
            rows = []
            for x in (x0, x1):
                z = surface(x, s) + offset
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
        strip("Spoiler highlight", 231, 585, 704, 3, 0.4, 3, "Saffron", brake)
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
        s, x = 744, 1250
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
        # The shaft slides in the fairing. Direct the exposed end at the moving ball.
        socket = pivot("pushrod_socket_" + side, (sign * x, s + 9, z - 11), root)
        target = pivot("ball_" + side, (sign * x, 803, z - 13), horn)
        length = (
            target.matrix_world.translation - socket.matrix_world.translation
        ).length
        rod(
            "Pushrod",
            (sign * x, s + 9, z - 11),
            (sign * x, s + 9 + length * 1000, z - 11),
            1.5,
            "Bright",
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
        anchor = pivot("fairlead_" + side, (sign * x, s + 9, z - 11), root)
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
    scene.frame_set(48)
    bpy.context.view_layer.update()


flying_surfaces()
hull()
cockpit()
services()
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
    export_yup=True,
    export_animations=False,
    export_extras=True,
    export_cameras=False,
    export_lights=False,
    export_image_format="AUTO",
)
