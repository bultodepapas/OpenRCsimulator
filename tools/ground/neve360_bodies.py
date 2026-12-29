"""Build interchangeable Névé shells on the articulated R4 master, in Blender.

Usage: blender -b Neve360.blend --python-exit-code 1 -P neve360_bodies.py -- apex_86 OUT [preview|render]
Coordinates are R4 millimetres, +Y toward the front. Editable parts stay in
the .blend. The game receives only the removable assembly at its stock datum.
"""

import json
from math import cos, pi, radians, sin
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import export_neve360 as game

X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
FRONT, BACK = (pi / 2, 0, pi), (pi / 2, 0, 0)
scene = bpy.context.scene
materials = bpy.data.materials
black, gray, steel, silver, ivory, glass, lamp, orange, marker = (
    materials[k]
    for k in (
        "EPDM",
        "Graphite",
        "Gunmetal",
        "Machined alloy",
        "Porcelain",
        "Smoked glazing",
        "Running lights",
        "Anodized amber",
        "Beacon",
    )
)
parts = []
finishes = {}


def enamel(name, color, metal=0.24, roughness=0.24, slot=None):
    mat = materials.new(name)
    mat.use_backface_culling = True
    rgb = tuple((int(color[i : i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1,)
    mat.diffuse_color = rgb
    bsdf = mat.node_tree.nodes["Principled BSDF"].inputs
    bsdf["Base Color"].default_value = rgb
    bsdf["Metallic"].default_value = metal
    bsdf["Roughness"].default_value = roughness
    if slot:
        mat["neve_finish"] = slot
        finishes[slot] = mat
    return mat


def section(name):
    global collection, mount
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    mount = bpy.data.objects.new(name.split(" | ")[-1], None)
    mount.empty_display_size = 0.008
    mount.parent = frame
    collection.objects.link(mount)


def attach(name, data, m, p):
    data.materials.append(m)
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.parent = mount
    obj.location = V(p) * 0.001
    parts.append(obj)
    return obj


def loft(name, rings, m, bevel=0, hollow=False):
    # Open-bottom shells follow the outside upwards, then the inner wall
    # downwards. Close the lip and the two roof faces separately.
    pts = [V(p) for ring in rings for p in ring]
    center = sum(pts, V()) / len(pts)
    n = len(rings[0])
    assert all(len(r) == n for r in rings)
    last = len(pts) - n
    cap = len(pts) // 2 if hollow else len(pts)
    faces = [
        tuple(range(cap - n, cap)),
        tuple(range(cap, cap + n) if hollow else range(n)),
    ]
    for j in range(0, last, n):
        if hollow and j + n == cap:
            continue
        for i in range(n):
            a, b = j + i, j + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    if hollow:
        for i in range(n):
            k = (i + 1) % n
            faces.append((i, k, last + k, last + i))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(p - center) * 0.001 for p in pts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel * 0.001,
            segments=3,
            affect="EDGES",
            clamp_overlap=True,
        )
    assert all(e.is_manifold for e in bm.edges), name
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.set_sharp_from_angle(angle=radians(42))
    return attach(name, mesh, m, center)


def shell(name, levels, m, bevel=0.7, thickness=0, steps=1):
    """Each station defines height, half width, rear, front and corner radius."""

    def ring(z, x, a, b, r):
        pts = []
        for j, (u, v) in enumerate(
            ((x - r, b - r), (-x + r, b - r), (-x + r, a + r), (x - r, a + r))
        ):
            for i in range(steps + 1):
                theta = (j + i / steps) * pi / 2
                pts.append((u + r * cos(theta), v + r * sin(theta), z))
        return pts

    rings = [ring(*s) for s in levels]
    if thickness:
        for i, (z, x, a, b, r) in enumerate(reversed(levels)):
            t = thickness
            rings.append(ring(z if i else z - t, x - t, a + t, b - t, r - t))
    return loft(name, rings, m, bevel, bool(thickness))


def slab(name, pts, normal, m, bevel=0.25):
    v = V(normal) * 0.5
    return loft(name, [[V(p) + s * v for p in pts] for s in (-1, 1)], m, bevel)


def box(name, p, size, m, bevel=0.6):
    x, y, z = (a / 2 for a in size)
    return slab(
        name,
        [V(p) + V((u, v, 0)) for u, v in ((-x, -y), (x, -y), (x, y), (-x, y))],
        (0, 0, 2 * z),
        m,
        bevel,
    )


def side(name, s, x, profile, m, thickness=1, bevel=0.24):
    return slab(name, [(s * x, y, z) for y, z in profile], (thickness, 0, 0), m, bevel)


def disk(name, p, r, h, m, axis=Z, n=24):
    p = V(p)
    q = V(Z).rotation_difference(V(axis).normalized())
    return loft(
        name,
        [
            [
                p + q @ V((r * cos(i * 2 * pi / n), r * sin(i * 2 * pi / n), w))
                for i in range(n)
            ]
            for w in (-h / 2, h / 2)
        ],
        m,
    )


def rod(name, a, b, r, m, n=12):
    a, b = V(a), V(b)
    return disk(name, (a + b) / 2, r, (b - a).length, m, b - a, n)


def text(body, p, size, m, rot=BACK, italic=0):
    data = bpy.data.curves.new(body, "FONT")
    data.align_x = data.align_y = "CENTER"
    data.body = body
    data.size = size * 0.001
    data.shear = italic
    data.resolution_u = 4
    data.extrude = 0.000075
    attach(body, data, m, p).rotation_euler = rot


def flank(body, s, x, y, z, size, m, italic=0):
    text(body, (s * x, y, z), size, m, (pi / 2, 0, s * pi / 2), italic)


def saddles(width):
    # Four front catches share the original sill and seat. Rear pins engage
    # the service skirt. All ten fasteners come away with the new shell.
    for s in (-1, 1):
        box("Battery skirt", (s * 74, -93, 105), (3, 124, 15), gray, 1)
        for y in (-145, -105, -38, 9, 128):
            box(
                "Mount bridge",
                (s * (width + 73) / 2, y, 109.5),
                (width - 73, 10, 3.6),
                steel,
            )
            if y >= 0:
                box(
                    "Catch shoe",
                    (s * 74, y, 107.9 if y == 128 else 108.5),
                    (5, 10, 3 if y == 128 else 2),
                    black,
                )
            disk(
                "Captive pin", (s * 77, y, 106 if y < 0 else 109), 1.45, 4, silver, X, 6
            )
            disk("Panel lock", (s * (width + 1), y, 111), 2.35, 2, black, X)
            disk("Quarter turn", (s * (width + 2), y, 111), 1.55, 1, silver, X, 6)


def trail():
    """Keep R4 hardpoints, light groups and rear bumper separate."""
    global frame
    frame = bpy.data.objects.new("Body_lift_off", None)
    scene.collection.objects.link(frame)
    frame.parent = bpy.data.objects["Neve_360"]
    frame.empty_display_size = 0.012
    for group in list(scene.collection.children):
        if group.name[:2] not in ("05", "06"):
            continue
        for obj in list(group.objects):
            if obj.name.startswith(game.REAR):
                continue
            if obj.type == "EMPTY":
                obj.parent = frame
            elif obj.type in ("MESH", "FONT", "CURVE"):
                parts.append(obj)
                # The inspection model embeds the ends of these fittings in
                # their seats. Trim them to the mating planes for lift-off.
                if obj.name == "Engine skirt":
                    for vertex in obj.data.vertices:
                        if vertex.co.z < 0.11:
                            vertex.co.z += 0.00255
                elif obj.name.startswith("Cab catch"):
                    obj.location.z = 0.11305
                elif obj.name.startswith("Hatch riser"):
                    obj.scale.z = 26.45 / 28
                    obj.location.z = 0.109775
                elif obj.name.startswith("Service skirt"):
                    obj.location.z = 0.10955
                elif obj.name == "Radiator":
                    obj.location.z = 0.12405
    section("05 | Alpine team • roof and load bed")
    # Service markings and pressed roof stiffeners flank the beacon.
    red = materials["Vermilion enamel"]
    for s in (-1, 1):
        for x in (42, 51):
            box("Pressed roof bead", (s * x, 71, 215), (3, 85, 2), ivory, 0.95)
        box("Roof team flash", (s * 29, 57, 215.22), (5, 129, 0.46), red, 0.15)
        box("Roof keyline", (s * 24, 57, 215.23), (1.5, 129, 0.46), gray, 0.13)
        for y in (-133, -113):
            box("Bed tie-down", (s * 42, y, 129), (19, 5, 3), black, 1)
            rod("Bed loop", (s * 42 - 6, y, 130), (s * 42 + 6, y, 130), 1.25, silver)
        for y in (-129, -111, -93):
            box("Reflector", (s * 77, y, 117), (1.1, 12, 3), orange, 0.38)
    disk("Roof roundel", (0, 68, 215.35), 21, 0.65, gray, Z, 48)
    text("36", (0, 68, 215.9), 32, ivory, (0, 0, pi), 0.15)
    text("A L P I N E", (0, 22, 215.2), 9, gray, (0, 0, pi))
    text("F I E L D    K I T", (0, -65, 151.65), 9, ivory, (0, 0, 0))
    bpy.context.view_layer.update()


def apex():
    section("05 | Apex 86 • ground effect")
    aqua = enamel("Lagoon blue", "00bfae", 0.31, 0.21, "Coach")
    ink = enamel("Midnight petrol", "102636", 0.35, 0.29)
    flame = enamel("Signal coral", "ff4219", 0.14)
    shell(
        "Sprint monocoque",
        [
            (108, 101, -162, 170, 17),
            (113, 110, -165, 176, 21),
            (134, 110, -165, 176, 21),
            (140, 104, -159, 170, 20),
        ],
        aqua,
        0.8,
        2.4,
    )
    box("Carbon splitter", (0, 172, 111), (180, 12, 4), gray, 1.8)
    saddles(110)
    # Continuous canopy and a narrow roof. The leading edge slopes down
    # over the radio tray, the trailing edge blends into the engine cover.
    shell(
        "Glass channel", [(139, 88, -100, 145, 26), (144, 87, -96, 140, 26)], ink, 1.3
    )
    shell(
        "Jet canopy",
        [(143, 86, -96, 139, 26), (178, 66, -50, 61, 17), (184, 62, -38, 45, 14)],
        glass,
        2.2,
    )
    shell("Roof blade", [(182, 63, -42, 50, 16), (187, 59, -35, 42, 14)], aqua, 1.8)
    for x, w, m in ((-27, 20, ivory), (-14, 3, flame)):
        box("Roof stripe", (x, 3, 187.25), (w, 71, 0.52), m, 0.15)
        box("Nose stripe", (x, 157, 140.28), (w, 26, 0.6), m, 0.16)
        box("Fascia stripe", (x, 176.2, 124), (w, 0.5, 20), m, 0.12)
        l, r = x - w / 2, x + w / 2
        slab(
            "Stripe wrap",
            [(l, 176.2, 134), (r, 176.2, 134), (r, 170.2, 140), (l, 170.2, 140)],
            (0, 0.42, 0.42),
            m,
            0.1,
        )
    text("86", (17, 3, 187.2), 46, ink, (0, 0, pi), 0.18)
    for s in (-1, 1):
        rod("A pillar", (60 * s, 139.6, 143), (48 * s, 45, 184), 2.15, aqua)
        rod("Canopy lock", (85 * s, -28, 144), (62 * s, -23, 184), 3, ink)
        rod("Rear quarter", (86 * s, -71, 143), (62 * s, -25, 184), 2.8, aqua)
        rod("Wind splitter", (86 * s, -65, 144), (86 * s, 110, 144), 1.8, ink)
        # Side strakes carry the number roundel and the deep cooling gills.
        side(
            "Competition flash",
            s,
            110.35,
            [(-142, 115), (24, 115), (47, 134), (-142, 134)],
            ink,
        )
        for j, m in enumerate((flame, ivory)):
            y = -72 + j * 13
            side(
                "Speed stripe",
                s,
                111.1,
                [(y, 115), (y + 8, 115), (y + 26, 134), (y + 18, 134)],
                m,
            )
        for j in range(6):
            box(
                "Intake vane", (s * 112, -133 + j * 10, 124), (3, 4, 14), steel, 0.7
            ).rotation_euler.x = -0.37
        flank("A P E X", s, 111.2, -9, 124, 13, ivory, 0.23)
        side(
            "Number field",
            s,
            110.6,
            [(44, 114), (89, 114), (102, 134), (57, 134)],
            ivory,
        )
        flank("86", s, 111.3, 73, 124, 26, ink, s * 0.20)
        box("Splitter return", (s * 110, -1, 109), (6, 272, 3), flame, 1)
        for j in range(4):
            box(
                "Shoulder exhaust",
                (s * 93, -67 + j * 12, 140.6),
                (14, 7, 1.8),
                ink,
                0.75,
            )
        box("Lamp nacelle", (s * 66, 176, 124), (45, 5, 17), ink, 2.35)
        for z, w in ((127, 38), (121, 27)):
            box("LED blade", (s * 67, 178.7, z), (w, 1.6, 2.7), lamp, 0.65)
        box("Turn repeater", (s * 88, 178, 124), (3, 2, 11), marker)
        rod("Mirror stalk", (s * 80, 75, 151), (s * 104, 69, 156), 1.6, ink)
        box("Aero mirror", (s * 106, 68, 157), (18, 8, 9), flame, 3)
        box("Rearview", (s * 106, 63.9, 157), (13, 1, 5), steel)
    box("Chin slot", (0, 176.6, 117), (85, 3, 8), black, 1.4)
    for x in range(-36, 37, 6):
        box("Inlet fin", (x, 178, 117), (1, 1, 6), steel, 0.25)
    for s in (-1, 1):
        # Recessed pins and flag squares use geometry so the race markings
        # remain legible even without detail maps.
        for y in (6, 96):
            disk("Hood pin ring", (s * 94, y, 140.2), 4.4, 1, ink)
            disk("Pin fastener", (s * 94, y, 141), 2.2, 1, silver, Z, 6)
        for row in range(2):
            for j in range(5):
                box(
                    "Chequer",
                    (s * 110.55, 110 + 5.5 * j, 121 + 5.5 * row),
                    (1, 5.5, 5.5),
                    ink if (row + j) % 2 else ivory,
                    0.1,
                )
    text("A P E X", (8, 176.13, 128), 9, ink, FRONT, 0.18)
    section("06 | Apex 86 • aero pack")
    box("Engine cover", (0, -129, 140), (144, 56, 3), ink, 1.45)
    for y in range(-150, -102, 8):
        box("Extractor", (0, y, 143), (105, 6, 3), gray, 1).rotation_euler.x = -0.32
    for s in (-1, 1):
        side(
            "Wing pedestal",
            s,
            67,
            [(-142, 141), (-125, 141), (-142, 168), (-154, 168)],
            ink,
            5,
            0.9,
        )
        side(
            "Wing fence",
            s,
            105,
            [(-168, 157), (-139, 163), (-129, 176), (-170, 176)],
            flame,
            3,
            0.8,
        )
        flank("86", s, 106.65, -151, 170, 11, ivory, 0.2)
        box("Rear mesh", (s * 65, -165, 126), (42, 3, 11), ink)
        for j in range(5):
            box("Outlet", (s * (50 + j * 7), -167, 126), (2, 2, 8), steel)
    box("Inverted wing", (0, -149, 168), (209, 35, 5), gray, 2).rotation_euler.x = -0.12
    box("Gurney", (0, -166, 172), (209, 2, 5), aqua)
    text("A P E X   /   8 6", (0, -165.3, 126), 11, ink)


def paramo():
    section("05 | Páramo • alpine coach")
    saffron = enamel("Highland ochre", "f69916", 0.14, 0.29, "Coach")
    brick = enamel("Burnt sienna", "af381e")
    pine = enamel("Forest enamel", "1c5051")
    sage = enamel("Waxed canvas", "758057", 0.04, 0.75)
    shell(
        "Pressed coach panels",
        [
            (108, 90, -161, 168, 17),
            (116, 96, -164, 171, 20),
            (157, 96, -164, 171, 20),
            (161, 95, -163, 170, 20),
        ],
        saffron,
        1,
        2.7,
        5,
    )
    saddles(96)
    shell(
        "Belt moulding",
        [(158, 97, -165, 172, 22), (162, 97, -165, 172, 22)],
        ivory,
        1,
        0,
        5,
    )
    shell(
        "Window surrounds",
        [(161, 95, -163, 170, 20), (214, 95, -163, 170, 20)],
        ivory,
        1.3,
        0,
        6,
    )
    shell(
        "Gutter", [(213, 98, -166, 173, 23), (217, 98, -166, 173, 23)], pine, 0.9, 0, 6
    )
    shell(
        "Raised camper roof",
        [
            (216, 99, -167, 175, 24),
            (221, 98, -166, 174, 23),
            (227, 90, -158, 166, 18),
            (229, 77, -144, 150, 14),
        ],
        ivory,
        1.7,
        0,
        6,
    )
    for s in (-1, 1):
        # Seal and reveal have separate radii. The centre post carries the wipers.
        box("Split seal", (37 * s, 169.9, 187.5), (71, 5, 46), black, 2.4)
        box("Split windscreen", (37 * s, 171.5, 187.5), (67, 4, 42), glass, 1.9)
        rod("Wiper", (58 * s, 175, 165), (32 * s, 175, 183), 1, steel)
        rod("Blade", (13 * s, 175.5, 179), (51 * s, 175.5, 187), 1.4, black)
        disk("Wiper boss", (58 * s, 173, 165), 2.1, 5, silver, Y)
        for y, w in ((97, 92), (2, 83), (-93, 88)):
            box("Window rubber", (s * 95, y, 187.5), (5, w, 45), black, 2.4)
            box("Tinted pane", (s * 96, y, 187.5), (4.8, w - 4, 41), glass, 2.3)
            if y != -93:
                box(
                    "Sliding pane post", (s * 98.5, y + 18, 187.5), (1.5, 2, 42), silver
                )
            else:
                for z in (180, 191, 202):
                    box("Jalousie", (s * 99, y, z), (2, w - 6, 1.5), steel, 0.7)
        box("Rear seal", (s * 36, -163, 188), (67, 5, 43), black, 2.4)
        box("Tailgate light", (s * 36, -164.5, 188), (63, 4, 39), glass, 1.9)
        # Restored chrome and twin round headlamps with recessed lenses.
        for r, h, y, m in (
            (15, 5, 171, black),
            (13.7, 4, 174, silver),
            (11.6, 3, 176, steel),
            (10, 2, 178, lamp),
        ):
            disk("Touring headlamp", (s * 57, y, 134), r, h, m, Y, 40)
        box("Amber repeater surround", (s * 58, 171.6, 153), (20, 4, 6), silver, 1.8)
        box("Amber repeater", (s * 58, 174, 153), (17, 2, 4), marker, 0.95)
        rod("Mirror outrigger", (s * 94, 142, 164), (s * 114, 143, 178), 1.6, steel)
        box("Wing mirror", (s * 114, 143, 182), (13, 6, 23), pine, 2.8)
        box("Mirror glass", (s * 114, 139.8, 182), (10, 1, 19), silver, 0.49)
        for y in (47, -46):
            box("Door shut", (s * 96.15, y, 136), (0.6, 1.25, 42), brick, 0.2)
            box("Handle pad", (s * 96.6, y + 12, 149), (2, 16, 5), black)
            box("Handle", (s * 98, y + 12, 150), (3, 14, 2.5), silver)
        box("Polished threshold", (s * 96, 1, 115), (3, 282, 3), silver)
        for z, h, m in ((121, 6, brick), (126, 3, ivory), (129, 2, pine)):
            box("Trail band", (s * 96.55, 1, z), (1, 282, h), m, 0.28)
        # A three-peak emblem with snow caps and a sunset.
        disk("Alpine badge", (s * 97, 96, 140), 17, 2, pine, X, 48)
        disk("Sun", (s * 98.3, 101, 146), 4, 0.9, saffron, X)
        for y, h in ((88, 9), (95, 16), (103, 11)):
            side(
                "Alpine ridge",
                s,
                98.9,
                [(y - 8, 134), (y, 134 + h), (y + 8, 134)],
                ivory,
                0.5,
                0.09,
            )
        flank("P Á R A M O", s, 96.15, 4, 143, 9, pine)
        for z in (134, 151):
            box("Cab hinge", (s * 97, 138, z), (3, 9, 5), pine, 1)
            disk("Hinge pin", (s * 99, 139, z), 1.4, 7, silver)
        for y in (-70, 127):
            disk("Rubber plug", (s * 96.5, y, 115), 2.2, 2, black, X)
        for j in range(8):
            box(
                "Rear air scoop", (s * 96.6, -132 + j * 7, 145), (3, 4, 17), pine, 1
            ).rotation_euler.x = -0.22
    box("Intake surround", (0, 172, 132), (75, 5, 29), ivory, 2.4)
    box("Radiator recess", (0, 174, 132), (71, 4, 25), black, 1.8)
    for z in range(123, 144, 5):
        box("Chrome blade", (0, 176, z), (68, 2, 2.5), silver, 0.85)
    disk("Horn ring", (0, 177, 133), 10, 4, silver, Y, 32)
    disk("Roundel", (0, 179, 133), 8, 3, pine, Y, 32)
    text("P", (0, 180.65, 133), 14, ivory, FRONT, 0.12)
    text("P Á R A M O", (0, 171.25, 152), 9, pine, FRONT)
    box("Step", (0, -165, 116), (142, 6, 5), silver, 2)
    box("Rear plate", (0, -164.8, 144), (59, 3, 16), pine, 1.4)
    text("T 4   •   3 6 0", (0, -166.5, 144), 9, ivory)
    section("06 | Páramo • field kit")
    # Basket feet sit on the roof shoulders. Uprights locate the crossbars.
    for s in (-1, 1):
        for y in (-119, -30, 52):
            box("Rack foot", (s * 72, y, 231), (11, 14, 7), black, 1.5)
            rod("Rack upright", (s * 72, y, 231), (s * 72, y, 251), 1.8, pine)
        for z in (235, 250):
            rod("Basket rail", (s * 72, -124, z), (s * 72, 57, z), 2, pine)
        for y in (-124, 57):
            rod("Corner stay", (s * 72, y, 235), (s * 72, y, 250), 2, pine)
        box("Spotlight foot", (s * 47, 138, 230), (14, 14, 8), pine, 1.4)
        disk("Spotlight bucket", (s * 47, 138, 242), 11, 13, pine, Y)
        disk("Spotlight bezel", (s * 47, 145, 242), 10, 3, silver, Y)
        disk("Spotlight lens", (s * 47, 147, 242), 8, 2, lamp, Y)
        for k in (-4, 0, 4):
            box("Stone guard", (s * 47 + k, 148.4, 242), (1.3, 1.3, 16), pine, 0.5)
    for y in (-124, 57):
        rod("End rail", (-72, y, 250), (72, y, 250), 2, pine)
    for y in range(-119, 57, 19):
        box("Basket slat", (0, y, 235), (144, 10, 3), pine)
    for x, w, m in ((-32, 58, brick), (32, 59, pine)):
        box("Travel trunk", (x, 3, 251), (w, 94, 29), m, 4)
        box("Seal", (x, 3, 261), (w + 0.6, 94.5, 2), black)
        for dx in (-16, 0, 16):
            box("Pressed channel", (x + dx, 3, 265), (5, 83, 3), m, 1.4)
        for y in (-26, 32):
            box("Tie down", (x, y, 267), (w + 1, 5, 2), black)
            for s in (-1, 1):
                box("Tie down", (x + s * w / 2, y, 252), (2, 5, 31), black)
                box("Cam buckle", (x + s * (w / 2 + 1), y, 258), (2, 7, 5), silver)
    for y in (-103, -67):
        disk("Canvas roll", (0, y, 253), 17, 126, sage, X, 32)
        for s in (-1, 1):
            disk("Webbing", (s * 40, y, 253), 17.6, 7, brick, X)
            disk("Roll end", (s * 63, y, 253), 12, 2, pine, X)
            disk("Rolled canvas", (s * 64, y, 253), 8, 2, sage, X)
    for x in (42, 67):
        rod("Rear ladder", (x, -177, 114), (x, -177, 226), 1.6, pine)
        for z in (118, 215):
            rod("Stand-off", (x, -177, z), (x, -163, z), 1.6, pine)
    for z in range(121, 226, 16):
        rod("Ladder tread", (42, -177, z), (67, -177, z), 1.6, silver)
    box("Water carrier", (-51, -171, 140), (30, 16, 39), brick, 3)
    box("Water cradle", (-51, -172, 123), (34, 20, 5), pine)
    for s in (-1, 1):
        rod("Can rib", (-51 + s * 11, -179, 154), (-51 - s * 11, -179, 127), 1.6, brick)
    disk("Filler neck", (-58, -172, 161), 4, 5, black)


def selene():
    section("05 | Selene • survey module")
    ceramic = enamel("Polar ceramic", "e7edf3", 0.19, 0.31, "Coach")
    # GroundDamageView identifies rigid glazing by the exported material name.
    gold = enamel("Gold visor", "ce740e", 0.84, 0.135, "Solar_Glass")
    red = enamel("Rescue orange", "fb4917", 0.17)
    ink = enamel("Carbon composite", "1c2732", 0.38, 0.35)
    teal = enamel("Instrument blue", "16c6dc", 0.34)
    shell(
        "Keel fairing",
        [
            (108, 92, -162, 168, 18),
            (115, 99, -164, 174, 22),
            (134, 99, -164, 174, 22),
            (140, 92, -158, 168, 20),
        ],
        ink,
        0.8,
        2.5,
    )
    saddles(99)
    shell(
        "Crew capsule",
        [
            (138, 94, -31, 166, 25),
            (160, 101, -33, 177, 32),
            (197, 101, -33, 177, 32),
            (219, 79, -21, 155, 22),
        ],
        ceramic,
        2.1,
        2.5,
    )
    shell(
        "Face seal",
        [
            (154, 98, 60, 175, 30),
            (166, 104, 57, 181, 34),
            (194, 104, 57, 181, 34),
            (214, 84, 69, 161, 24),
        ],
        ink,
        1.6,
    )
    shell(
        "Solar shield",
        [
            (162, 103.7, 68, 181, 31),
            (169, 106, 65, 185, 33),
            (193, 106, 65, 185, 33),
            (209, 92, 74, 170, 25),
        ],
        gold,
        2,
    )
    shell(
        "Visor crown",
        [(209, 90, 45, 171, 25), (219, 81, 44, 160, 21), (224, 69, 46, 145, 16)],
        ceramic,
        1.6,
    )
    # A contrasting seal sits behind the visor and meets the radial locks.
    for s in (-1, 1):
        side(
            "Ear plate",
            s,
            102,
            [
                (-2, 164),
                (13, 150),
                (52, 150),
                (73, 167),
                (73, 193),
                (52, 206),
                (8, 196),
            ],
            ink,
            5,
            1.9,
        )
        for x, r, m in (
            (105, 25, steel),
            (108, 23, ceramic),
            (111, 19, ink),
            (113, 16, red),
            (115, 13, black),
            (116, 10, steel),
            (117, 7, glass),
        ):
            disk("Radial coupling", (s * x, 32, 179), r, 3, m, X, 32)
        for j in range(8):
            angle = j * pi / 4
            disk(
                "Seal stud",
                (s * 110, 32 + 21 * cos(angle), 179 + 21 * sin(angle)),
                1.2,
                2,
                ink,
                X,
                6,
            )
        side(
            "Cheek shield",
            s,
            102,
            [(72, 126), (144, 126), (144, 150), (132, 161), (86, 161), (72, 151)],
            ceramic,
            8,
            2.1,
        )
        flank("S  /  0 3", s, 106.2, 109, 145, 14, ink)
        box("Cheek marker", (s * 106, 109, 132), (1.2, 64, 4), red)
        for j in range(4):
            box("Hinge protection", (s * 101, -16 + 9 * j, 126), (8, 4, 19), steel, 1)
        # Headlamp masks are connected by a solid protective rail below the visor.
        box("Lamp pod", (s * 48, 176, 145), (45, 13, 17), ink, 3.5)
        for i in range(5):
            box("Light cell", (s * (32 + i * 8), 183, 145), (6.7, 2.4, 7), lamp, 1)
        box("Azimuth marker", (s * 69, 182, 145), (3, 3, 11), teal)
        box("Tether lock", (s * 82, 169, 126), (13, 12, 16), red, 2)
        box("Handle keeper", (s * 82, 175, 126), (7, 2, 6), black)
        box("Safety stripe", (s * 53, 108, 224.1), (12, 60, 1), red)
    box("Instrument rail", (0, 175, 126), (138, 7, 12), ceramic, 2.5)
    box("Camera block", (0, 176, 145), (42, 13, 18), steel, 3)
    for x in (-11, 11):
        disk("Navcam", (x, 183, 145), 7, 5, black, Y)
        disk("Navcam lens", (x, 186, 145), 5, 2, glass, Y)
        disk("Navcam glint", (x + 1, 187.2, 146), 1, 1, teal, Y)
    for s in (-1, 1):
        # A three-bar survey mark and exposed service locks on the roof.
        for j in range(3):
            box(
                "Survey bars",
                (s * (27 + 5 * j), 109, 224.25),
                (3, 15 + j * 4, 0.6),
                ink,
                0.15,
            )
        for y in (56, 135):
            disk("Roof insert", (s * 42, y, 224), 3.1, 1.1, steel)
            disk("Access screw", (s * 42, y, 224.6), 1.8, 1, black, Z, 6)
    text("S E L E N E", (0, 178.65, 126), 10, ink, FRONT)
    # Scanning head on the roof centreline.
    for z, r, h, m in (
        (225, 23, 5, ink),
        (229, 18, 5, steel),
        (234, 16, 6, glass),
        (237, 16, 1.5, teal),
        (240, 17, 5, ceramic),
    ):
        disk("Survey scanner", (0, 83, z), r, h, m, Z, 36)
    section("06 | Selene • observatory")
    shell("Isolation bellows", [(138, 70, -68, 1, 14), (188, 68, -68, 1, 14)], ink, 2.5)

    # Transverse octagonal pressure vessel and two externally clamped rings.
    def barrel(name, a, b, w, m):
        profile = [
            (-w + 15, 139),
            (w - 15, 139),
            (w, 154),
            (w, 192),
            (w - 17, 209),
            (-w + 17, 209),
            (-w, 192),
            (-w, 154),
        ]
        loft(name, [[(x, y, z) for x, z in profile] for y in (a, b)], m, 1.8)

    barrel("Science lab", -156, -47, 84, ceramic)
    for y in (-143, -64):
        barrel("Clamp pad", y - 8, y + 8, 89, ink)
        box("Clamp crown", (0, y, 211), (144, 15, 6), steel, 2)
        for s in (-1, 1):
            box("Locking dog", (s * 89, y, 175), (9, 13, 40), red, 1.8)
            for z in (159, 191):
                disk("Bolt", (s * 94, y, z), 2, 2, ink, X, 6)
    for s in (-1, 1):
        box("Radiator back", (s * 97, -102, 159), (11, 88, 48), ink, 3)
        for j in range(11):
            box("Radiator blade", (s * 104, -137 + 7 * j, 159), (5, 3, 40), steel, 0.9)
        for z in (136, 182):
            box("Core strap", (s * 104, -102, z), (6, 88, 6), ceramic, 1.2)
        box("Radiator stencil", (s * 99, -103, 123), (2, 78, 12), ceramic)
        flank("S E L E N E", s, 100.25, -103, 123, 10, ink)
        for y in (-126, -80):
            box("Core mount", (s * 89, y, 156), (14, 7, 12), steel, 2)
        for x in (47, 61):
            box("Top fin", (s * x, -103, 210), (6, 54, 5), gray, 1.4)
        for z in range(154, 194, 7):
            box("Aft outlet", (s * 57, -157, z), (30, 5, 4), ink, 1)
        box("Running strip", (s * 47, -164, 124), (48, 3, 5), red)
    for y, r, m in (
        (-157, 32, ink),
        (-160, 29, steel),
        (-163, 24, ceramic),
        (-166, 20, ink),
    ):
        disk("Docking plate", (0, y, 175), r, 4, m, Y, 12)
    text("03", (0, -168.2, 175), 35, ivory)
    disk("Pedestal", (0, -101, 212), 24, 6, ink)
    disk("Azimuth bearing", (0, -101, 217), 19, 6, steel)
    disk("Rotator", (0, -101, 221), 17, 4, red)
    for s in (-1, 1):
        rod("Elevation fork", (14 * s, -101, 222), (14 * s, -101, 240), 3, ceramic)
    disk("Tilt trunnion", (0, -101, 240), 6, 35, ink, X)
    rod("Spindle", (0, -101, 240), (0, -101, 248), 6, steel)
    # Revolve a thin concave reflector around its inclined boresight.
    origin, axis = V((0, -101, 246)), V((0.40, -0.72, 0.63)).normalized()
    q = V(Z).rotation_difference(axis)

    def rim(r, h):
        return [
            origin + q @ V((r * cos(i * pi / 24), r * sin(i * pi / 24), h))
            for i in range(48)
        ]

    loft(
        "Parabolic reflector",
        [
            rim(r, h)
            for r, h in (
                (4, -3),
                (18, -1),
                (30, 2),
                (42, 8),
                (42, 10),
                (30, 5),
                (18, 1.7),
                (4, 0),
            )
        ],
        ceramic,
    )
    for j in range(3):
        angle = 2 * pi * j / 3
        rod(
            "Feed support",
            origin + q @ V((39 * cos(angle), 39 * sin(angle), 9)),
            origin + axis * 37,
            1,
            ink,
        )
    disk("Feed horn", origin + axis * 37, 5, 10, red, axis)
    disk("LNB", origin + axis * 42, 3, 3, ink, axis)
    for x, h in ((-60, 272), (-49, 257)):
        disk("Aerial ferrule", (x, -130, 214), 3.8, 10, ink)
        rod("Whip", (x, -130, 219), (x, -130, h), 0.9, gray)
        disk("Aerial tip", (x, -130, h), 1.5, 5, red)


def fit():
    """Check evaluated surfaces against fixed equipment, plus a conservative belt bound."""
    graph = bpy.context.evaluated_depsgraph_get()

    def bounds(o):
        coords = [o.matrix_world @ V(c) for c in o.bound_box]
        return [(min(a), max(a)) for a in zip(*coords)]

    trees = {}

    def tree(o):
        if o not in trees:
            obj = o.evaluated_get(graph)
            mesh = obj.to_mesh()
            trees[o] = BVHTree.FromPolygons(
                [obj.matrix_world @ v.co for v in mesh.vertices],
                [p.vertices[:] for p in mesh.polygons],
            )
            obj.to_mesh_clear()
        return trees[o]

    envelope = {p: bounds(p) for p in parts}
    overlap = []
    for obj in scene.objects:
        if (
            obj.type not in ("MESH", "CURVE", "FONT")
            or obj in envelope
            or not obj.parent
        ):
            continue
        if obj.users_collection[0].name.startswith(("08", "03")):
            continue
        limits = bounds(obj)
        for p, b in envelope.items():
            if all(a[0] < c[1] and c[0] < a[1] for a, c in zip(limits, b)) and tree(
                p
            ).overlap(tree(obj)):
                overlap.append((p.name, obj.name))
    base = min(b[2][0] for b in envelope.values())
    shoes = [
        p
        for p in scene.objects
        if p.type == "MESH" and p.users_collection[0].name.startswith("03")
    ]
    assert shoes
    gaps = []
    for frame in (1, 25, 49, 73, 97):
        scene.frame_set(frame)
        gaps.append(round(1000 * (base - max(bounds(p)[2][1] for p in shoes)), 2))
    scene.frame_set(1)
    print("Fit", overlap, gaps, flush=True)
    assert not overlap and min(gaps) > 0
    return {"intersections": overlap, "track_bound_mm": gaps}


def render(dest, kind, aim_z):
    cam = scene.camera
    scene.cycles.samples = 6 if kind == "preview" else 12
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 96
    scene.render.resolution_percentage = 52 if kind == "preview" else 100
    for name, p in (
        ("Front", (0.68, 0.87, 0.47)),
        ("Rear", (0.92, -0.76, 0.48)),
        ("Profile", (1, 0, aim_z)),
    ):
        bpy.data.objects["Plinth"].hide_render = name == "Profile"
        cam.location = p
        cam.rotation_euler = (
            (V((0, 0.004, aim_z)) - V(p)).to_track_quat("-Z", "Y").to_euler()
        )
        cam.data.ortho_scale = 0.66 if name == "Profile" else 0.705
        scene.render.filepath = str(dest / (name + ".jpg"))
        bpy.ops.render.render(write_still=True)


def build():
    key, output, *options = sys.argv[sys.argv.index("--") + 1 :]
    dest = Path(output).resolve() / key
    dest.mkdir(parents=True, exist_ok=True)
    original = Path(bpy.data.filepath)
    assert original.name == "Neve360.blend" and original.parent != dest
    source = game.sha(original)
    scene.frame_set(1)
    stock = key in ("vermilion", "glacier")
    if stock:
        aim_z = 0.12
        trail()
    else:
        for group in list(scene.collection.children):
            if group.name[:2] not in ("05", "06"):
                continue
            for obj in list(group.objects):
                if obj.name.startswith(game.REAR):
                    bpy.data.objects["Rear housing"].users_collection[0].objects.link(
                        obj
                    )
                else:
                    bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.collections.remove(group)
        global frame
        frame = bpy.data.objects.new("Body_lift_off", None)
        scene.collection.objects.link(frame)
        frame.parent = bpy.data.objects["Neve_360"]
        frame.empty_display_size = 0.012
        aim_z = {
            "selene": 0.143,
            "paramo": 0.134,
            "apex_86": 0.104,
            "titan_900": 0.145,
            "veloce_gt": 0.111,
            "khepri": 0.12,
        }[key]
        if key == "titan_900":
            from neve360_titan import titan_900

            titan_900()
        elif key == "veloce_gt":
            from neve360_veloce import veloce_gt

            veloce_gt()
        elif key == "khepri":
            from neve360_khepri import khepri

            khepri()
        else:
            designs[key]()
    bpy.context.view_layer.update()
    report = fit()
    import neve360_finish

    neve360_finish.studio(key, parts)
    bpy.ops.object.select_all(action="DESELECT")
    scene.view_settings.exposure = -0.38
    cam = scene.camera
    target = V((0, 0.004, aim_z))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.region_3d.view_location = target
                area.spaces.active.region_3d.view_rotation = (
                    cam.rotation_euler.to_quaternion()
                )
    bpy.data.objects["Plinth"].scale = (5, 5, 1)
    scene.render.filepath = "//"
    bpy.ops.wm.save_as_mainfile(filepath=str(dest / (key + ".blend")), compress=True)
    if options:
        render(dest, options[0], aim_z)
    report.update(
        blender=bpy.app.version_string, source_sha256=source, parts=len(parts)
    )
    if stock:
        (dest / "fit.json").write_text(json.dumps(report, indent=2) + "\n")
        return
    for slot, mat in finishes.items():
        game_mat = mat.copy()
        game_mat.name = "Neve_" + slot
        finishes[slot] = game_mat
    game.bake("Body", None, parts, bpy.context.evaluated_depsgraph_get(), finishes)
    output = dest / (key + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=str(output),
        export_apply=True,
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_yup=True,
        export_vertex_color="ACTIVE",
    )
    raw = output.read_bytes()
    doc = json.loads(raw[20 : 20 + int.from_bytes(raw[12:16], "little")])
    assert [node["name"] for node in doc["nodes"]] == ["Body"]
    assert {
        "Neve_Light_Head",
        "Neve_Coach",
        "Neve_Rubber",
        "Neve_Alloy",
        "Neve_Composite",
    } <= {mat["name"] for mat in doc["materials"]}
    assert all("TEXCOORD_0" in p["attributes"] for p in doc["meshes"][0]["primitives"])
    assert not doc.get("images")
    report.update(
        blender=bpy.app.version_string,
        source_sha256=source,
        glb_sha256=game.sha(output),
        parts=len(parts),
        triangles=sum(
            doc["accessors"][p["indices"]]["count"] // 3
            for p in doc["meshes"][0]["primitives"]
        ),
    )
    (dest / "fit.json").write_text(json.dumps(report, indent=2) + "\n")
    print(report)


designs = {"apex_86": apex, "paramo": paramo, "selene": selene}

if __name__ == "__main__":
    sys.modules["neve360_bodies"] = sys.modules[__name__]
    build()
