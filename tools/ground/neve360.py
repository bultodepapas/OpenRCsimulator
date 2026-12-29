"""Build the RCV-53 articulated study. Blender -b --factory-startup -P neve360.py -- OUTPUT"""

import json
import sys
from math import atan2, cos, sin, pi, hypot, radians, degrees, sqrt
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import neve360_drive as drive_spec

out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.length_unit = "MILLIMETERS"
scene.frame_end = 97
scene.render.fps = 24
V = Vector
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
zero = (0, 0, 0)
# Design estimates in mm. A flexible belt follows the circular pitch line.
pitch, count, teeth = drive_spec.PITCH_MM, 52, drive_spec.DOGS
radius = pitch * teeth / (2 * pi)
parts = {}
end_z = 52
track_x = 120
road_radius = 24


# Drive bench. Positive travel puts the upper run toward the nose.
def travel(side, frame):
    def sweep(start, duration):
        u = max(0, min(1, (frame - start) / duration))
        return u * u * (3 - 2 * u)

    return pitch * (
        12 * sweep(1, 40)
        + (7 if side == "L" else -7) * sweep(41, 28)
        - 8 * sweep(69, 28)
    )


def group(name):
    global collection
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)


def finish(name, color, metal=0, rough=0.38, glow=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    rgba = tuple((int(color[i : i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1,)
    m.diffuse_color = rgba
    m.use_backface_culling = True
    p = m.node_tree.nodes.get("Principled BSDF").inputs
    p["Base Color"].default_value = rgba
    p["Metallic"].default_value = metal
    p["Roughness"].default_value = rough
    if glow:
        p["Emission Color"].default_value = rgba
        p["Emission Strength"].default_value = glow
    return m


red = finish("Vermilion enamel", "ec3818", 0.22, 0.24)
orange = finish("Anodized amber", "ffa21f", 0.48, 0.26)
white = finish("Porcelain", "f4f0dd", 0.15, 0.26)
dark = finish("Graphite", "303942", 0.44)
black = finish("EPDM", "171b20", 0, 0.56)
pad = finish("Traction rubber", "292d31", 0, 0.61)
alloy = finish("Machined alloy", "acb8c2", 0.82, 0.26)
steel = finish("Gunmetal", "556372", 0.72, 0.31)
glass = finish("Smoked glazing", "203949", 0.42, 0.13)
light = finish("Running lights", "d6f6ff", 0.12, 0.18, 2)
tail = finish("Stop lamps", "ff3010", 0.18, 0.2, 0.6)
amber = finish("Beacon", "ff8c0a", 0.2, 0.24, 0.8)


def obj(name, p, parent, data=None):
    o = bpy.data.objects.new(name, data)
    collection.objects.link(o)
    o.parent = parent
    o.location = V(p) * 0.001
    if data is None:
        o.empty_display_size = 0.004
        parts[o.name] = o
    return o


def solid(name, pts, faces, m, p, parent, b=0, smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([V(v) * 0.001 for v in pts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if b:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=b * 0.001,
            segments=3,
            affect="EDGES",
            clamp_overlap=True,
        )
    assert all(e.is_manifold for e in bm.edges), name
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    if smooth or b:
        for f in mesh.polygons:
            f.use_smooth = True
        mesh.set_sharp_from_angle(angle=radians(40))
    mesh.materials.append(m)
    return obj(name, p, parent, mesh)


def loft(name, rings, m, p, parent, b=0, smooth=False):
    n = len(rings[0])
    last = n * (len(rings) - 1)
    faces = [tuple(range(n)), tuple(range(last, last + n))]
    for j in range(0, last, n):
        for i in range(n):
            a = j + i
            c = j + (i + 1) % n
            faces.append((a, c, c + n, a + n))
    return solid(name, sum(rings, []), faces, m, p, parent, b, smooth)


cache = {}


def box(name, p, d, m, parent, b=0.6):
    key = (tuple(d), m, b)
    if key in cache:
        return obj(name, p, parent, cache[key])
    x, y, z = [v / 2 for v in d]
    o = loft(
        name,
        [[(-x, -y, h), (x, -y, h), (x, y, h), (-x, y, h)] for h in (-z, z)],
        m,
        p,
        parent,
        b,
    )
    cache[key] = o.data
    return o


def cyl(name, p, r, h, m, parent, axis=X, n=32):
    key = (r, h, m, n)
    if key in cache:
        o = obj(name, p, parent, cache[key])
    else:
        o = loft(
            name,
            [
                [
                    (r * cos(i * 2 * pi / n), r * sin(i * 2 * pi / n), z)
                    for i in range(n)
                ]
                for z in (-h / 2, h / 2)
            ],
            m,
            p,
            parent,
            0,
            True,
        )
        cache[key] = o.data
    o.rotation_euler = V(Z).rotation_difference(V(axis).normalized()).to_euler()
    return o


def bar(name, a, b, r, m, parent):
    a, b = V(a), V(b)
    return cyl(name, (a + b) / 2, r, (a - b).length, m, parent, b - a, 16)


def label(text, p, size, m, parent, rot):
    f = bpy.data.curves.new(text, "FONT")
    f.body = text
    f.size = size * 0.001
    f.align_x = f.align_y = "CENTER"
    f.materials.append(m)
    o = obj(text, p, parent, f)
    o.rotation_euler = rot
    return o


def pose(o, f, p=None, angle=None, axis=0):
    if p is not None:
        o.location = V(p) * 0.001
        o.keyframe_insert("location", frame=f)
    if angle is not None:
        o.rotation_euler[axis] = angle
        o.keyframe_insert("rotation_euler", index=axis, frame=f)


def annulus(name, p, inner, outer, width, m, parent, n=48):
    # Axial sleeve with an open bore, about local X.
    verts = []
    for x, r in [
        (-width / 2, inner),
        (-width / 2, outer),
        (width / 2, outer),
        (width / 2, inner),
    ]:
        verts.extend(
            (x, r * cos(2 * pi * j / n), r * sin(2 * pi * j / n)) for j in range(n)
        )
    faces = []
    for i in range(4):
        a = i * n
        b = (i + 1) % 4 * n
        for j in range(n):
            k = (j + 1) % n
            faces.append((a + j, a + k, b + k, b + j))
    return solid(name, verts, faces, m, p, parent, smooth=True)


group("01 | Tub and suspension hardpoints")
root = obj("Neve_360", zero, None)
# Split pan clears the two low reduction units beside the front bulkhead.
box("Belly pan", (0, -40, 36), (136, 230, 6), dark, root, 2)
box("Keel", (0, 116, 36), (85, 86, 6), steel, root, 1)
box("Rear bulkhead", (0, -152, 60), (136, 8, 50), dark, root, 1)
box("Front bulkhead", (0, 155, 62), (85, 9, 52), dark, root, 1)
box("Service deck", (0, 23.5, 90), (148, 107, 11), steel, root, 2)
box("Rear deck", (0, -134, 90), (148, 58, 11), steel, root, 2)
box("Battery sled", (0, -67, 41), (116, 74, 5), steel, root, 1)
for side in (-1, 1):
    box("Deck lip", (side * 64.5, -67.5, 90), (19, 77, 11), steel, root, 1)
    box("Tray guide", (side * 54, -60, 55), (3, 58, 25), dark, root, 1)
    box("Pack stop", (0, -67 + side * 35.5, 51), (101, 3, 15), pad, root)

box("Gear cradle", (0, 118, 88.5), (85, 86, 6), steel, root, 2)
for s in (-1, 1):
    box("Longeron", (s * 71.5, -18, 62), (6, 186, 47), steel, root, 1)
    box("Rear tie", (s * 70, -152, 62), (6, 11, 47), steel, root)
    box("Lower slider rail", (s * 68, -129, 41), (10, 47, 6), steel, root)
    box("Upper slider rail", (s * 68, -129, 74), (10, 47, 20), steel, root)
    box("Wear strip", (s * 35, 0, 33), (10, 286, 4), alloy, root)
    # No external bridges or shock towers. The torsion units react on
    # the side of the tub, below the upper track run.

    box("Sill mount", (s * 71, 9, 100), (8, 12, 12), dark, root)
    box("Cab foot", (s * 74, 9, 105), (5, 15, 5), steel, root)
    box("Front cab seat", (s * 73, 128, 101), (5, 10, 10), black, root)

    box("Sill trim", (s * 74.5, 58, 101), (4, 145, 10), dark, root, 1)
    box("Side sill", (s * 72, 58, 94), (6, 149, 10), dark, root, 2)
    box("Side protection", (s * 74, -91, 93), (6, 120, 7), dark, root, 2)
    box("Rear pad", (s * 35, -157, 61), (24, 14, 32), black, root, 3)


def wheel(parent, x, drive=False, split=False):
    # Two running lands. Teeth occupy the inner windows between guide horns.
    for k in (-1, 1):
        dx = 32 * k
        annulus("Tread ring", (dx, 0, 0), 20.5, road_radius, 11, black, parent)
        annulus("Wheel flange", (dx, 0, 0), 15, 20.65, 10, steel, parent)
        for j in range(8):
            a = j * pi / 4
            box(
                "Spoke", (dx, 12 * cos(a), 12 * sin(a)), (7, 11, 5), dark, parent, 1
            ).rotation_euler.x = a
        if drive:
            disc = k * 14
            annulus("Drive web", (disc, 0, 0), 8, 22, 8, steel, parent)
            for i in range(teeth):
                a = i * 2 * pi / teeth
                tooth = loft(
                    "Drive dog",
                    [
                        [
                            (q, y, z)
                            for y, z in [
                                (21, -2.5),
                                (25, -2.35),
                                (29, -1.55),
                                (29, 1.55),
                                (25, 2.35),
                                (21, 2.5),
                            ]
                        ]
                        for q in (-4, 4)
                    ],
                    alloy,
                    (disc, 0, 0),
                    parent,
                    0.28,
                )
                tooth.rotation_euler.x = a
    if split:
        for k in (-1, 1):
            annulus("Bearing sleeve", (k * 27, 0, 0), 3.52, 8.5, 20, dark, parent)
            annulus("Bearing seal", (k * 17, 0, 0), 3.5, 7, 2, alloy, parent)
    else:
        annulus("Wheel barrel", zero, 4.1, 8.5, 73, dark, parent)
    for k in (-1, 1):
        annulus("Hub seal", (k * 37, 0, 0), 3.5, 8, 2, alloy, parent)
    annulus(
        "Rim lip", (x * 37.1, 0, 0), 19.3, 20.6, 1.3, orange if drive else alloy, parent
    )
    annulus("Dust lip", (x * 37.3, 0, 0), 8, 10, 1.8, steel, parent)
    cyl("Hub cap", (x * 38, 0, 0), 7.9, 1.6, dark, parent)
    cyl("Hub nut", (x * 39.5, 0, 0), 5, 2.5, orange if drive else alloy, parent, X, 6)
    cyl("Recessed retainer", (x * 40.8, 0, 0), 2.5, 0.8, black, parent, X, 6)

    for j in range(8):
        a = j * pi / 4
        cyl(
            "Rim screw",
            (x * 37.5, 18 * cos(a), 18 * sin(a)),
            1.3,
            2,
            alloy,
            parent,
            X,
            6,
        )


def coil(parent):
    rings = []
    for i in range(145):
        a = i * pi / 8
        rings.append(
            [
                (
                    (8.25 + cos(t)) * cos(a),
                    (8.25 + cos(t)) * sin(a),
                    i * 36 / 144 + sin(t),
                )
                for t in (j * pi / 4 for j in range(8))
            ]
        )
    return loft("Coil spring", rings, orange, (0, 0, 6), parent, 0, True)


# Each leading pivot contains a bonded torsion bush. The outer sleeve
# is fixed to the chassis, the inner shaft turns with the trailing arm.
# No oil/gas pressure or elastomer material law is inferred from this pose.
pivot_offset = 51
pivot_z = 62
drop = pivot_z - 34
stations = (-56, 56)


def suspension(s, name, y):
    py = y + pivot_offset
    arm = obj("Arm_" + name, (s * track_x, py, pivot_z), root)
    seat = obj("Anchor_" + name, (s * 82, py, pivot_z), root)
    annulus("Reaction flange", (-s * 9, 0, 0), 4.1, 11, 5, steel, seat)
    annulus("Torsion housing", zero, 7.5, 8.6, 16, dark, seat)
    annulus("Elastomer", zero, 5, 7.51, 13, black, seat)
    annulus("End shield", (s * 8, 0, 0), 4.1, 8.5, 1.7, steel, seat)
    for i in range(6):
        a = i * pi / 3
        cyl(
            "Sleeve screw",
            (s * 9, 6.4 * cos(a), 6.4 * sin(a)),
            1.15,
            1.4,
            alloy,
            seat,
            X,
            6,
        )
    cyl("Pivot shaft", (-s * 20, 0, 0), 4, 48, steel, arm)
    annulus("Inner race", (-s * 38, 0, 0), 4, 5.05, 12, orange, arm)
    # The hollow centre between the wheel rows admits the arm even at bump.
    loft(
        "Forged arm",
        [
            [
                (x, y, z)
                for y, z in [
                    (5, 4),
                    (-3, 6),
                    (-pivot_offset, -drop + 6),
                    (-pivot_offset - 5, -drop + 1),
                    (-pivot_offset, -drop - 6),
                    (-pivot_offset + 8, -drop - 4),
                    (3, -5),
                ]
            ]
            for x in (-5, 5)
        ],
        dark,
        zero,
        arm,
        1.2,
    )
    cyl("Arm boss", zero, 7, 13, steel, arm)
    cyl("Pivot cap", (s * 7, 0, 0), 5, 2, orange, arm, X, 8)
    beam = obj("Rocker_" + name, (0, -pivot_offset, -drop), arm)
    cyl("Rocker pin", zero, 4, 29, alloy, beam)
    wheels = []
    for k in (-1, 1):
        bar("Bogie cheek", (k * 10, -26, 0), (k * 10, 26, 0), 3.7, steel, beam)
        cyl("Bogie boss", (k * 10, 0, 0), 6.5, 7, dark, beam)
        cyl("Fulcrum cap", (k * 14.5, 0, 0), 4, 2, orange, beam, X, 6)
    for k in (-1, 1):
        for q in (-1, 1):
            cyl("Half spindle", (q * 24, k * 26, 0), 3.5, 30, alloy, beam)
            cyl("Axle shoulder", (q * 11, k * 26, 0), 5.3, 6, dark, beam)
        w = obj("Roller_" + name + str(k), (0, k * 26, 0), beam)
        wheel(w, s, split=True)
        wheels.append(w)
    return arm, beam, wheels


# Convex envelope of equal-radius rollers. Sample straight spans and arcs
# by distance, starting on the top tangent of the drive sprocket.
def envelope(points):
    hull = []
    for y, z in points:
        while len(hull) > 1:
            a, b = hull[-2:]
            if (b[0] - a[0]) * (z - b[1]) > (b[1] - a[1]) * (y - b[0]):
                break
            hull.pop()
        hull.append((y, z))
    return hull


def path(rollers):
    lo, hi = 125, 152
    for _ in range(26):
        rear = (lo + hi) / 2
        hull = envelope([(-rear, end_z), *rollers, (140, end_z)])
        length = (
            rear
            + 140
            + 2 * pi * radius
            + sum(hypot(c - a, d - b) for (a, b), (c, d) in zip(hull, hull[1:]))
        )
        if length > pitch * count:
            hi = rear
        else:
            lo = rear
    assert abs(length - pitch * count) < 0.001 and 128 < rear < 150

    def sample(distance):
        t = distance % length
        if t < rear + 140:
            return 140 - t, end_z + radius, 0
        t -= rear + 140
        angle = pi / 2
        for j, (y, z) in enumerate(hull):
            if j + 1 < len(hull):
                u, v = hull[j + 1]
                end = atan2(v - z, u - y) + 1.5 * pi
            else:
                end = 2.5 * pi
            arc = radius * (end - angle)
            if t <= arc or j == len(hull) - 1:
                a = angle + t / radius
                return y + radius * cos(a), z + radius * sin(a), a - pi / 2
            t -= arc
            span = hypot(u - y, v - z)
            if t < span:
                return (
                    y + radius * cos(end) + (u - y) * t / span,
                    z + radius * sin(end) + (v - z) * t / span,
                    end - pi / 2,
                )
            t -= span
            angle = end

    return rear, sample


def belt_skin(side, s, k, sample, frame, band):
    # The continuous cord neutral surface follows the pitch line. Sample
    # every quarter pitch so the wrap does not open at the web seam.
    n = count * 4
    vertices = []
    for i in range(n):
        y, z, a = sample(i * pitch / 4)
        for x, h in [
            (-6, road_radius - radius),
            (6, road_radius - radius),
            (6, 1),
            (-6, 1),
        ]:
            vertices.append((k * 32 + x, y - h * sin(a), z + h * cos(a)))
    if frame == 1:
        faces = []
        for i in range(n):
            j = (i + 1) % n
            for u in range(4):
                v = (u + 1) % 4
                faces.append((i * 4 + u, i * 4 + v, j * 4 + v, j * 4 + u))
        band = solid(
            f"Band_{side}_{k}",
            vertices,
            faces,
            black,
            (s * track_x, 0, 0),
            root,
            smooth=True,
        )
        band.shape_key_add(name="Basis")
        band.data.shape_keys.use_relative = False
    else:
        key = band.shape_key_add(name=str(frame), from_mix=False)
        key.data.foreach_set("co", [v * 0.001 for vertex in vertices for v in vertex])
        key.interpolation = "KEY_LINEAR"
    keys = band.data.shape_keys
    keys.eval_time = keys.key_blocks[-1].frame
    keys.keyframe_insert("eval_time", frame=frame)
    return band


def idler_adjuster(s, slide):
    # A carriage slides between two fixed rails. Its stem enters a
    # chassis-mounted guide, reacting against a fixed spring seat.
    cyl("Idler shaft", (-s * 13, 0, 0), 3.5, 104, alloy, slide)
    box("Sliding shoe", (-s * 56, 0, 2), (19, 15, 19.96), dark, slide, 1)
    cyl("Spring mandrel", (-s * 58, 24, 0), 2, 46, alloy, slide, Y)
    cyl("Moving perch", (-s * 58, 8, 0), 6, 2, steel, slide, Y)
    box("Adjuster bridge", (s * 63, -98, 67), (13, 8, 22), dark, root, 1)
    box("Adjuster foot", (s * 63, -98, 43.5), (13, 8, 9), dark, root, 0.5)
    box("Adjuster cheek", (s * 68, -98, 52), (4, 8, 10), dark, root, 0.5)
    annulus(
        "Preload nut", (s * 62, -105, end_z), 3.5, 6, 6, orange, root, 6
    ).rotation_euler.z = (pi / 2)
    annulus(
        "Threaded sleeve", (s * 62, -96, end_z), 2.2, 4.1, 24, alloy, root
    ).rotation_euler.z = (pi / 2)
    spring = coil(root)
    spring.name = "Idler return"
    spring.rotation_euler.x = pi / 2
    spring.location = V((s * 62, -108, end_z)) * 0.001
    spring.scale.x = spring.scale.y = 0.56
    return spring


checks = []
idlers = []
gaps = []


for s, side in [(-1, "L"), (1, "R")]:
    group("02 | " + side + " running gear")
    drive = obj("Sprocket_" + side, (s * 120, 140, end_z), root)
    wheel(drive, s, True)
    cyl("Drive shaft", (-s * 20, 0, 0), 3.5, 120, alloy, drive)
    for x in (-36, 36):
        annulus("Key hub", (x, 0, 0), 3.48, 6.6, 5, orange, drive)

    slide = obj("Tensioner_" + side, (s * 120, -140, end_z), root)
    idler = obj("Idler_" + side, zero, slide)
    wheel(idler, s)
    idler_spring = idler_adjuster(s, slide)

    units = [
        suspension(s, side + zone, y) for y, zone in zip(stations, ("_rear", "_front"))
    ]
    group("03 | " + side + " belt • 52 shoes")
    shoes = []
    for j in range(count):
        shoe = obj(f"Shoe_{side}_{j:02}", zero, root)
        shoes.append(shoe)
        box("Cleat", zero, (88, 6.4, 3.8), steel, shoe, 0.5)
        for k in (-1, 1):
            loft(
                "Guide horn",
                [
                    [
                        (k * 22 + dx, dy, z)
                        for dx, dy in [(-w, -w), (w, -w), (w, w), (-w, w)]
                    ]
                    for z, w in [(-1, 2.6), (-10, 1.6)]
                ],
                dark,
                zero,
                shoe,
                0.4,
            )
            box(
                "Grip block", (k * 30.5, 0, 4), (25, 8, 5), pad, shoe, 0.7
            ).rotation_euler.z = (k * 0.105)
            box(
                "Grip rib", (k * 31, 0, 6.5), (23, 3, 1.2), black, shoe, 0.3
            ).rotation_euler.z = (k * 0.105)
            cyl("Cleat rivet", (k * 32, 0, 2.3), 1.45, 9.6, alloy, shoe, Z, 8)
        box("Centre lug", (0, 0, 4), (14, 7, 5), pad, shoe, 1)
    bands = {-1: None, 1: None}

    previous = [0] * count
    for f in range(1, 98):
        t = (f - 1) / 96
        advance = travel(side, f)
        rollers = []
        for index, (arm, beam, wheels) in enumerate(units):
            y = stations[index]
            u = max(0, 1 - abs(t - (0.60 - 0.30 * index + 0.08 * s)) / 0.21)
            lift = sin(u * pi / 2) ** 2
            angle = -0.17 * lift
            rock = 0.15 * sin((t - 0.60 + 0.30 * index - 0.08 * s) * 22) * lift
            cy = y + pivot_offset * (1 - cos(angle)) + drop * sin(angle)
            cz = pivot_z - pivot_offset * sin(angle) - drop * cos(angle)
            pose(arm, f, angle=angle)
            pose(beam, f, angle=rock - angle)
            for k, w in zip((-1, 1), wheels):
                rollers.append((cy + k * 26 * cos(rock), cz + k * 26 * sin(rock)))
                pose(
                    w,
                    f,
                    angle=-(advance + cy - y + k * 26 * (cos(rock) - 1)) / road_radius
                    - rock,
                )
            checks.append((abs(angle), cz - 34))

        rear, sample = path(rollers)
        idlers.append(rear)
        centres = [(-rear, end_z), *rollers, (140, end_z)]
        for i, ((y, z), (u, v)) in enumerate(zip(centres, centres[1:])):
            gap = hypot(u - y, v - z) - 24 - (29.1 if i == 4 else 24)
            assert gap > 0, (side, f, i, gap)
            gaps.append(gap)
        for k in (-1, 1):
            bands[k] = belt_skin(side, s, k, sample, f, bands[k])
        idler_spring.scale.z = (rear - 117) / 36
        idler_spring.keyframe_insert("scale", index=2, frame=f)
        pose(slide, f, (s * 120, -rear, end_z))
        pose(idler, f, angle=-(advance + rear - idlers[0]) / radius)
        pose(drive, f, angle=-advance / radius + pi / teeth)
        for j, shoe in enumerate(shoes):
            y, z, a = sample(j * pitch - advance)
            a += round((previous[j] - a) / (2 * pi)) * 2 * pi
            previous[j] = a
            pose(shoe, f, (s * 120, y, z), a)

group("04 | Electric drive and service tray")


# The opposed input helices and spur output share the R3 shaft positions.
fast, final = drive_spec.FAST, drive_spec.FINAL
centre = drive_spec.CENTER
dz = 27.5
dy = sqrt(centre**2 - dz**2)
line = atan2(-dz, dy)
axles = [(140 - 2 * dy, end_z + 2 * dz), (140 - dy, end_z + dz), (140, end_z)]


def input_shaft(motor, s):
    # The last 8.5 mm have a 0.30 mm flat. Include a short transition
    # at the runout. The output starts at the mounting face, |x| = 43.
    rings = []
    for station, flat in [(43, 1.15), (47.9, 1.15), (48, 0.85), (56.5, 0.85)]:
        rings.append(
            [
                (
                    s * station,
                    1.15 * cos(i * pi / 48),
                    min(flat, 1.15 * sin(i * pi / 48)),
                )
                for i in range(96)
            ]
        )
    loft("Rotor shaft", rings, alloy, zero, motor)
    annulus("Spindle seat", (s * 43.6, 0, 0), 1.15, 2.7, 1.4, steel, motor)


def gear(name, shaft, side, x, stage, n, phase):
    profile = stage.profile(n)
    bore = 1.15 if name == "Pinion" else 3.5
    half = stage.face / 2
    relief = stage.radius(n) - 1.25 * stage.normal_module - 0.15
    # Walk from one end face to the other. A narrow waist joins two
    # opposite-handed involute bands. Both sides meet the gap at zero twist.
    if stage.gap:
        edge = stage.gap / 2
        band = [edge + (half - edge) * i / 8 for i in range(9)]
        sections = [(-dx, None) for dx in reversed(band)]
        sections += [(-edge, relief), (edge, relief)]
        sections += [(dx, None) for dx in band]
    else:
        sections = [(-half, None), (half, None)]
    # Both ends have the same phase. Keep the bore parallel to the shaft.
    sections += [(half, bore), (-half, bore)]
    ring = []
    for dx, radial in sections:
        twist = stage.twist(n, dx)
        c, t = cos(twist), sin(twist)
        for y, z in profile:
            scale = radial / hypot(y, z) if radial else 1
            u, v = (y * c - z * t) * scale, (y * t + z * c) * scale
            if name == "Pinion" and radial == bore:
                excess = max(0, u * sin(phase) + v * cos(phase) - 0.85)
                u -= excess * sin(phase)
                v -= excess * cos(phase)
            ring.append((dx, u, v))
    npts = len(profile)
    faces = []
    for i in range(len(sections)):
        a = i * npts
        b = (i + 1) % len(sections) * npts
        for j in range(npts):
            k = (j + 1) % npts
            faces.append((a + j, a + k, b + k, b + j))
    wheel = solid(
        name + "_" + side,
        ring,
        faces,
        orange if n == stage.pinion else steel,
        (x, 0, 0),
        shaft,
    )
    wheel.rotation_euler.x = phase
    wheel["teeth"] = n
    wheel["width_mm"] = stage.face
    wheel["relief_mm"] = stage.gap
    wheel["helix_deg"] = degrees(stage.beta)
    wheel["normal_module_mm"] = stage.normal_module
    if name == "Compound":
        annulus("Compound collar", zero, bore, 4.2, stage.face + 0.4, alloy, wheel)
    if n == stage.wheel:
        for j in range(6):
            a = pi * j / 3
            cyl(
                "Recess",
                (0, 16 * cos(a), 16 * sin(a)),
                4.8,
                stage.face + 0.1,
                dark,
                wheel,
            )
        annulus("Locking boss", zero, 3.5, 8, stage.face + 0.5, alloy, wheel)
        annulus("Machined rim", zero, 20.9, 22.1, stage.face + 0.13, alloy, wheel, 96)
        annulus("Hub register", zero, 8, 9.6, stage.face + 0.12, dark, wheel)
    return wheel


def bearing_plate(s, x, side, motor_y, counter, output):
    # Closed, pierced sections with actual clearance for the rotating shafts.
    for i, (y, z) in enumerate(axles):
        if i == 0:
            # Motor supports its own spindle. Only the inner plate needs
            # a clearance hole. The opposite cheek closes the gearbox.
            if x == 69:
                box(
                    "Cassette cheek",
                    (s * x, 121, 106.125),
                    (4, 54, 25.75),
                    dark,
                    root,
                    1,
                )
                continue
            y = motor_y
        low, high = [(94, 151), (94, 166), (94, 169)][i]
        bottom, top = [(93.25, 119), (65.75, 93.25), (23, 65.75)][i]
        pts = []
        for dx, outer in [(-2, True), (2, True), (2, False), (-2, False)]:
            for j in range(48):
                a = 2 * pi * j / 48
                u, v = cos(a), sin(a)
                r = 4 if i == 0 else 7
                if outer:
                    r = min(
                        ((high - y) if u > 0 else (y - low)) / max(1e-9, abs(u)),
                        ((top - z) if v > 0 else (z - bottom)) / max(1e-9, abs(v)),
                    )
                pts.append((dx, r * u, r * v))
        faces = []
        for row in range(4):
            a = row * 48
            b = (row + 1) % 4 * 48
            for j in range(48):
                k = (j + 1) % 48
                faces.append((a + j, a + k, b + k, b + j))
        solid("Cassette cheek", pts, faces, dark, (s * x, y, z), root)
        if i == 0:
            # Two M3 face fasteners on the 17 mm pattern. Countersunk
            # hardware and tapped holes are represented schematically.
            for k in (-1, 1):
                a = radians(60)
                cyl(
                    "Face screw",
                    (s * 47.3, y + k * 8.5 * cos(a), z + k * 8.5 * sin(a)),
                    2.4,
                    0.85,
                    alloy,
                    root,
                    X,
                    12,
                )
            continue
        # Sealed 687-2RS envelope. The two races follow different bodies.
        # Ring sections and seal profile are illustrative.
        seat = (s * x, y, z)
        shaft, station = (counter, x) if i == 1 else (output, x - track_x)
        name = f"Bearing_{side}_{i}_{x}"
        race = annulus(name, seat, 6.15, 7, 5, alloy, root)
        race["part"] = "Avid 687-2RS"
        annulus(name + "_seal", seat, 4.25, 6.15, 4.7, black, root)
        annulus(name + "_inner", (s * station, 0, 0), 3.5, 4.25, 5, alloy, shaft)


for s, side in [(-1, "L"), (1, "R")]:
    # Mirror the first mesh about the countershaft on one side only.
    # A 42 mm long can on each 43 mm half would leave 2 mm tail-to-tail.
    my = axles[1][0] + s * dy
    mz = axles[0][1]
    input_line = atan2(-dz, -s * dy)
    housing = obj("Mini16_" + side, (s * 22, my, mz), root)
    housing["part"] = "Hobbywing 30120403"
    housing["esc"] = "Integrated FOC, 3000 KV"
    cyl("Fusion envelope", zero, 11.45, 42, black, housing, X, 64)
    cyl("Controller sleeve", (-s * 15, 0, 0), 12, 12, dark, housing, X, 64)
    for i in range(14):
        cyl("Motor fin", (s * (-8 + i * 1.65), 0, 0), 12, 0.68, steel, housing, X, 64)
    cyl("Drive end", (s * 18, 0, 0), 12, 6, dark, housing, X, 64)
    cyl("End trim", (-s * 20.2, 0, 0), 12, 0.6, red, housing, X, 64)
    box("Motor ID", (-s * 15, 0, 11.45), (9, 9, 1.3), black, housing, 0.4)
    label("FOC", (-s * 15, 0, 12.17), 4, white, housing, zero)

    counter = obj("Countershaft_" + side, (0, *axles[1]), root)
    # Output dog, axle and bull gear are carried by one pivot.
    output = parts["Sprocket_" + side]
    for x in (45, 69):
        bearing_plate(s, x, side, my, counter, output)
        box("Rail splice", (s * x, 84, 83), (4, 26, 18), dark, root)
    box("Cassette roof", (s * 57, 121, 118), (20, 54, 2), dark, root)
    box("Splash cover", (s * 57, 163, 81), (22, 12, 2), dark, root)
    box("Upper shield", (s * 57, 149, 109), (20, 2, 18), dark, root)
    box(
        "Guard bridge", (s * 57, 153.6, 92), (20, 2, 22), dark, root
    ).rotation_euler.x = 0.44
    box("Front guard", (s * 57, 168, 52), (25, 3, 57), dark, root)
    box("Bottom guard", (s * 57, 137, 23), (24, 60, 3), steel, root)
    for z in (33, 41, 49):
        box("Guard flute", (s * 57, 169.7, z), (17, 2, 3), steel, root, 0.7)
    box("Motor saddle", (s * 22, my, 93.25), (34, 12, 3.5), pad, root, 1)

    motor = obj("Rotor_" + side, (0, my, mz), root)
    input_shaft(motor, s)
    cyl("Counter shaft", (s * 57, 0, 0), 3.5, 30, alloy, counter)
    gear("Pinion", motor, side, s * 52, fast, fast.pinion, input_line)
    # Point a tooth at the mating space. Include the half-turn for an
    # odd wheel count. Adjacent pairs rotate in opposite directions.
    gear(
        "Intermediate",
        counter,
        side,
        s * 52,
        fast,
        fast.wheel,
        input_line + pi + pi / fast.wheel,
    )
    gear("Compound", counter, side, s * 62, final, final.pinion, line)
    gear(
        "Final",
        output,
        side,
        s * (62 - track_x),
        final,
        final.wheel,
        line + pi / final.wheel - pi / teeth,
    )

    # Nominal axial stack, from the 687 inner races at 47.5 and 66.5 mm.
    # The countershaft has 0.04 mm end clearance at each side in this pose.
    # Shoulder heights stay inside the inner race OD. Select on the bench.
    def spacer(name, owner, lo, hi, offset=0):
        annulus(
            name + "_" + side,
            (s * ((lo + hi) / 2 - offset), 0, 0),
            3.5,
            4.1,
            hi - lo,
            alloy,
            owner,
        )

    spacer("Counter shim in", counter, 47.54, 48.35)
    spacer("Counter distance sleeve", counter, 55.65, 58)
    spacer("Counter shim out", counter, 66, 66.46)
    spacer("Output distance sleeve", output, 47.56, 57.95, track_x)
    spacer("Output shim", output, 66.05, 66.44, track_x)
    for f in range(1, 98):
        spin = -travel(side, f) / radius
        pose(motor, f, angle=drive_spec.REDUCTION * spin)
        pose(counter, f, angle=-final.ratio * spin)

# RC electronics. The product dimensions are catalog envelopes. The
# connector bodies, lead paths and strain reliefs are packaging estimates.
group("04b | Radio and power distribution")
blue = finish("EC2 blue", "1760cd", 0.15, 0.33)
yellow = finish("Power yellow", "ffbc22", 0.06, 0.35)
signal = finish("PWM signal", "f3f1d9", 0.08, 0.42)
wire_lengths = {}


def loom(name, points, r, material):
    # Round the elbows, then sweep one closed tube with a transported frame.
    points = list(map(V, points))
    path = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        reach = min(7, 0.44 * (b - a).length, 0.44 * (c - b).length)
        start, end = b + (a - b).normalized() * reach, b + (c - b).normalized() * reach
        for i in range(6):
            t = i / 5
            path.append((1 - t) ** 2 * start + 2 * t * (1 - t) * b + t * t * end)
    path.append(points[-1])
    normal = (path[1] - path[0]).orthogonal().normalized()
    rings = []
    for i, point in enumerate(path):
        tangent = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        normal = (normal - tangent * normal.dot(tangent)).normalized()
        across = tangent.cross(normal)
        rings.append(
            [
                point + r * (normal * cos(j * pi / 8) + across * sin(j * pi / 8))
                for j in range(16)
            ]
        )
    loft(name, rings, material, zero, root, smooth=True)
    wire_lengths[name] = round(sum((a - b).length for a, b in zip(path, path[1:])), 1)


# Nominal 92 x 31 x 17. Reserve the larger measured retail envelope.
box("Pack cushion", (0, -73, 45), (99, 39, 3), pad, root, 1)
box("2S pack", (0, -73, 55.5), (93, 32, 18), black, root, 2)
box("Pack graphic", (0, -73, 64.5), (75, 27, 0.3), dark, root, 0.1)
box("Pack stripe", (0, -82, 64.8), (74, 3, 0.4), red, root, 0.1)
label("2S    2200 mAh", (0, -72, 64.8), 6, white, root, zero)
for s in (-1, 1):
    box("Pack locator", (s * 49, -73, 52), (5, 37, 17), pad, root, 1)
    box("Strap", (s * 30, -73, 65.5), (8, 36, 1.6), pad, root)
    for y in (-90, -56):
        box("Strap anchor", (s * 30, y, 55), (8, 2, 23), pad, root)
        box("Buckle", (s * 30, y + (1 if y > -73 else -1), 59), (11, 3, 4), steel, root)
    box("Foam stop", (0, -73 + s * 18, 49), (47, 4, 12), pad, root)
# Battery main connector in the service well, under the removable hatch.
box("Power plug XT60", (0, -43, 74), (35, 11, 17), yellow, root, 1.3)
box("XT seam", (0, -43, 74), (2, 11.4, 17.4), black, root, 0.35)
box("Balance cap", (-35, -93, 75), (15, 7, 8), yellow, root, 1)
for j, m in enumerate((black, white, red)):
    loom(
        "Balance " + str(j),
        [
            (-44 + j * 2.5, -79, 63),
            (-44 + j * 2.5, -82, 74),
            (-39 + j * 2.5, -92, 75),
        ],
        0.72,
        m,
    )
box("Splitter pad", (0, -4, 95.8), (44, 22, 1), pad, root, 0.35)
box("Power splitter", (0, -4, 101), (45, 24, 10), black, root, 1.8)
box("Splitter cover", (0, -4, 106), (40, 18, 2), steel, root, 1)
label("2S    /    L   R", (0, -4, 107.1), 4, white, root, zero)
for j, m in enumerate((black, red)):
    loom(
        "Pack lead " + str(j),
        [
            (44, -60 - 8 * j, 62),
            (49, -58 - 8 * j, 71 + 6 * j),
            (47, -45, 71 + 6 * j),
            (16, -43, 71 + 6 * j),
        ],
        2,
        m,
    )
    loom(
        "Main bus " + str(j),
        [
            (-16, -43, 71 + 6 * j),
            (-29 + j * 5, -43, 71 + 6 * j),
            (-29 + j * 5, -39, 101),
            (-29 + j * 5, -4 - j * 6, 101),
            (-20, -4 - 6 * j, 101),
        ],
        1.9,
        m,
    )

# ER6 has six PWM channels. Only outputs one and two feed the tracks.
box("Receiver pad", (0, 34, 97), (28, 45, 3), pad, root, 1)
rx = box("ER6", (0, 34, 106), (25, 43, 15), dark, root, 1.7)
rx["part"] = "RadioMaster HP0157.RX-ER6"
box("RX face", (0, 32, 113.5), (22, 32, 0.35), black, root, 0.12)
box("RX status", (0, 22, 113.8), (18, 2, 0.45), red, root, 0.16)
label("ER6", (0, 32, 113.8), 7.5, white, root, zero)
label("ELRS", (0, 41, 113.8), 4, signal, root, zero)
for k in range(6):
    box("PWM socket", (-7.5 + 3 * k, 55, 106), (2.8, 4, 9), black, root, 0.4)
# Receiver antenna routes show placement intent, not tuned radiating lengths.
for s, side in [(-1, "L"), (1, "R")]:
    loom(
        "RF " + side,
        [
            (s * 9, 16, 106),
            (s * 13, 13, 99),
            (s * 50, 10, 98),
            (s * 59, 19, 110),
            (s * 60, 66, 110),
        ],
        0.56,
        black,
    )
    bar(
        "Diversity tip",
        (s * 60, 66, 110),
        (s * 60, 88 if s < 0 else 66, 110 if s < 0 else 132),
        1,
        steel,
        root,
    )
    box("Switch base", (s * 48, 53, 99), (15, 24, 7), dark, root, 2)
    box("SET switch " + side, (s * 48, 53, 105), (12, 20, 7), black, root, 2)
    cyl("Power key", (s * 48, 56, 109), 3.7, 1.6, red, root, Z)
    label(side, (s * 48, 47, 108.7), 5, white, root, zero)
    box("EC2 branch " + side, (s * 32, 49, 104), (12, 26, 10), blue, root, 1)
    box("EC2 joint", (s * 32, 49, 104), (12.4, 2, 10.4), black, root, 0.3)
    box("Strain relief", (s * 32, 49, 98), (14, 20, 5), pad, root, 1)
    my = axles[1][0] + s * dy
    for j, m in enumerate((black, red)):
        x = s * (29.5 + j * 5)
        loom(
            "Branch " + side + str(j),
            [
                (s * (11 + j * 7), 5, 102),
                (s * (19 + j * 7), 15, 104),
                (x, 24, 104),
                (x, 38, 104),
            ],
            1.3,
            m,
        )
        loom(
            "ESC supply " + side + str(j),
            [
                (x, 61, 104),
                (x, 72, 111 + j * 4),
                (x, my - 25, 126 + j * 5),
                (-s * (6 + j * 5), my - 14 + j * 6, 126 + j * 5),
                (-s * (6 + j * 5), my - 2 + j * 4, 116),
                (s * 2, my - 2 + j * 4, 116),
            ],
            1.25,
            m,
        )
    loom(
        "Switch harness " + side,
        [
            (s * 48, 61, 104),
            (s * 44, 76, 103),
            (s * 29, 84, 104),
            (s * 12, my - 17, 110),
            (s * 10, my - 8, 113),
        ],
        1.1,
        black,
    )
    # The yellow AUX lead doubles as a programming connection. Park it
    # by the service deck to leave drag brake under the ESC's control.
    box("AUX holder " + side, (s * 24, 69, 97), (7, 12, 3), pad, root)
    box("AUX plug " + side, (s * 24, 69, 100), (3, 10, 4), black, root)
    loom(
        "AUX wire " + side,
        [
            (s * 24, 73, 100),
            (s * 24, 85, 98),
            (s * 14, my - 16, 99),
            (s * 9, my - 9, 104),
        ],
        0.65,
        yellow,
    )
    plug = -7.5 if s < 0 else -4.5
    box("PWM plug " + side, (plug, 62, 106), (2.8, 12, 9), dark, root, 0.4)
    for j, m in enumerate((black, red, signal)):
        if m == red and side == "R":
            # Only L feeds the receiver positive bus. Insulated spare on R.
            box("BEC insulated end", (13, 71, 107), (6, 3, 3), red, root, 0.6)
            start = (13, 71, 107)
        else:
            start = (plug, 67, 103 + j * 3)
        loom(
            "PWM " + side + str(j),
            [
                start,
                (s * (12 + j * 2), 77, 103 + j * 3),
                (s * (8 + j * 2), 86, 115 + j * 3),
                *([(16 + j * 2, 109, 117 + j * 2)] if s > 0 else []),
                (s * (3 + j * 2), my - 16, 116 + j * 2),
                (s * (3 + j * 2), my - 7, 115),
            ],
            0.7,
            m,
        )
    for y in (-78, -5, 71):
        cyl("Deck fastener", (s * 67, y, 96), 2.6, 2, alloy, root, Z, 6)


box("Rear housing", (0, -134, 103), (136, 45, 20), dark, root, 3)
for x in (-51, 51):
    box("Rear lamp bezel", (x, -158, 101), (26, 5, 16), black, root, 2)
    for k in (-4, 0, 4):
        box("Brake strip", (x, -161, 101 + k), (20, 2, 2), tail, root)

group("05 | Removable coachwork")
cab = obj("Cab_lift_off", zero, root)


def shell(name, levels, m, b):
    rings = []
    for z, x, a, c, r in levels:
        rings.append(
            [
                (-x + r, a, z),
                (x - r, a, z),
                (x, a + r, z),
                (x, c - r, z),
                (x - r, c, z),
                (-x + r, c, z),
                (-x, c - r, z),
                (-x, a + r, z),
            ]
        )
    if name == "Engine skirt":
        # Leave a cavity for the motors and gearsets. The underside stays open.
        inner = [
            [
                (x - (2 if x > 0 else -2), y - (2 if y > 0 else -2), z)
                for x, y, z in ring
            ]
            for ring in rings
        ]
        walls = rings + inner[::-1]
        faces = []
        for row in range(len(walls)):
            for k in range(8):
                j = (k + 1) % 8
                a = row * 8
                c = ((row + 1) % len(walls)) * 8
                faces.append((a + k, a + j, c + j, c + k))
        return solid(name, sum(walls, []), faces, m, zero, cab, 0.65)
    return loft(name, rings, m, zero, cab, b)


shell(
    "Engine skirt",
    [(105, 76, -26, 162, 15), (125, 82, -30, 166, 19), (145, 79, -25, 154, 16)],
    red,
    3,
)
shell("Window gasket", [(142, 80, -24, 155, 15), (149, 79, -24, 152, 16)], black, 1.5)
shell("Panoramic glass", [(147, 78, -23, 151, 16), (204, 71, -14, 133, 12)], glass, 1.6)
shell("Drip rail", [(202, 75, -19, 139, 15), (208, 76, -20, 140, 15)], black, 1.5)
shell("Roof cap", [(207, 77, -21, 141, 14), (215, 72, -16, 135, 16)], white, 2.5)
for s in (-1, 1):
    for a, b in [
        ((78, -7, 145), (71, -2, 206)),
        ((78, 135, 145), (71, 121, 206)),
        ((62, 151, 145), (59, 133, 206)),
        ((62, -23, 145), (59, -14, 206)),
    ]:
        bar("Pillar", (s * a[0], *a[1:]), (s * b[0], *b[1:]), 3, red, cab)
    bar("Window divider", (s * 78, 36, 146), (s * 71, 37, 204), 2, black, cab)
    box("Step", (s * 83, 62, 109), (16, 115, 6), black, cab, 2)
    for j in range(12):
        box("Foot grip", (s * 86, 12 + 9 * j, 112), (9, 3, 1), steel, cab, 0.3)
    for cy in (9, 128):
        box("Cab catch", (s * 78, cy, 109), (6, 10, 11), steel, cab, 1)
        cyl("Quarter turn fastener", (s * 82, cy, 110), 3, 3, orange, cab, X, 6)
    box("Handle", (s * 82, 51, 135), (4, 18, 4), black, cab)
    for y in (4, 117):
        cyl("Roof screw", (s * 62, y, 215), 2, 2, steel, cab, Z, 6)
    bar("Mirror stalk", (s * 76, 117, 167), (s * 96, 125, 178), 2, steel, cab)
    box("Mirror", (s * 96, 125, 180), (15, 7, 24), black, cab, 3)
    box("Mirror lens", (s * 96, 121, 180), (12, 1, 20), alloy, cab)
    box("Light pod", (s * 57, 163, 123), (34, 12, 18), black, cab, 3)
    box("Daylight", (s * 56, 169, 127), (25, 2, 3), light, cab)
    for dx in (-7, 0, 7):
        cyl("Projector", (s * 56 + dx, 169, 120), 2.7, 2, light, cab, Y)
    box("Indicator", (s * 72, 165, 124), (4, 4, 11), amber, cab)
    for j in range(5):
        box(
            "Side vent", (s * 81, -8 + j * 6, 125), (3, 3, 16), dark, cab
        ).rotation_euler.x = -0.26
    box("Nameplate", (s * 81, 93, 127), (3, 75, 14), dark, cab, 1)
    label(
        "N E V E   /   360",
        (s * 82.55, 93, 127),
        9,
        white,
        cab,
        (pi / 2, 0, s * pi / 2),
    )
box("Radiator", (0, 165, 120), (74, 6, 35), black, cab, 4)
for z in range(109, 136, 5):
    box("Slat", (0, 169, z), (66, 3, 2), steel, cab)
box("Badge", (0, 171, 123), (35, 2, 13), dark, cab)
label("N E V E", (0, 172.3, 123), 8, white, cab, (pi / 2, 0, pi))
bar("Wiper arm", (-41, 153, 145), (12, 143, 178), 1.4, steel, cab)
bar("Wiper blade", (-19, 144, 173), (42, 141, 184), 2, black, cab)
box("Roof lamp rail", (0, 135, 213), (100, 12, 11), dark, cab, 2)
for j in range(12):
    box("LED", (-44 + 8 * j, 141, 213), (6, 1, 6), light, cab)
cyl("Beacon base", (44, 8, 216), 11, 5, black, cab, Z)
cyl("Beacon", (44, 8, 224), 9, 12, amber, cab, Z)
cyl("Beacon cap", (44, 8, 230), 9, 2, orange, cab, Z)
bar("Aerial", (-48, 10, 214), (-48, -5, 249), 1, black, cab)

group("06 | Deck and cargo rails")
deck = obj("Battery_hatch", zero, root)
box("Hatch", (0, -95, 124), (151, 126, 5), dark, deck, 2)
for x in range(-60, 61, 12):
    box("Deck rib", (x, -94, 127), (5, 105, 3), steel, deck)
for s in (-1, 1):
    for y in (-145, -95, -45):
        bar("Stanchion", (s * 72, y, 122), (s * 72, y, 144), 2, alloy, deck)
    bar("Grab rail", (s * 72, -147, 144), (s * 72, -43, 144), 2.5, steel, deck)
    bar("Hatch riser", (s * 70, -104, 95), (s * 70, -104, 123), 4, steel, deck)
    bar("Hatch riser", (s * 70, -37, 95), (s * 70, -37, 123), 4, steel, deck)
    box("Service skirt", (s * 73, -94, 109), (3, 120, 26), dark, deck, 1)
    box("Skirt rail", (s * 75, -94, 117), (3, 111, 3), steel, deck, 0.7)
    for y in (-145, -105, -38):
        cyl("Hatch screw", (s * 75, y, 106), 2, 3, alloy, deck, X, 6)
    for j in range(8):
        box(
            "Cooling slot", (s * 75, -92 + j * 6, 106), (2, 3, 12), black, deck, 0.6
        ).rotation_euler.x = -0.32
    box("Latch", (s * 53, -157, 122), (16, 6, 10), orange, deck)
bar("Rear rail", (-72, -145, 144), (72, -145, 144), 2, steel, deck)
box("Tool case", (0, -65, 138), (104, 40, 22), red, deck, 3)
box("Case lid", (0, -65, 149), (106, 42, 5), black, deck, 2)
for x in (-36, 36):
    box("Catch", (x, -86, 144), (9, 3, 10), alloy, deck)
box("Rear plaque", (0, -157, 103), (65, 2, 12), steel, root)
label("360   /   DUAL", (0, -158.05, 103), 8, white, root, (pi / 2, 0, 0))

group("07 | Trail bumper")
nose = obj("Nose_module", zero, root)
# Compact bumper tied to the central bulkhead. Nothing spans the track mouths.
for s in (-1, 1):
    box("Crash rail", (s * 32, 166, 64), (13, 28, 35), steel, nose, 2)
    box("Corner guard", (s * 59, 176, 75), (21, 15, 33), black, nose, 4)
    for z in (68, 81):
        cyl("Guard screw", (s * 58, 183.5, z), 2.6, 2, alloy, nose, Y, 6)
    for x in (29, 39):
        box("Recovery lug", (s * x, 180, 57), (4, 18, 14), steel, nose, 1)
    cyl("Shackle pin", (s * 34, 186, 55), 2.6, 19, alloy, nose)
    # A captive D-shackle with a radiused bow.
    points = [(s * 27, 186, 55), (s * 25, 190, 47)]
    points.extend(
        (s * (34 - 9 * cos(a * pi / 12)), 190, 47 - 9 * sin(a * pi / 12))
        for a in range(1, 13)
    )
    points.append((s * 41, 186, 55))
    for a, b in zip(points, points[1:]):
        bar("Recovery bow", a, b, 2.5, orange, nose)
box("Bumper", (0, 175, 74), (122, 11, 28), dark, nose, 3)
box("Inset", (0, 181, 76), (85, 3, 13), black, nose, 2)
for j in range(-6, 7):
    box(
        "Cooling louvre", (j * 6, 183, 76), (2, 2, 10), steel, nose, 0.5
    ).rotation_euler.y = 0.28
box("Brow", (0, 177, 88), (118, 11, 4), red, nose, 1)
box("Nose valance", (0, 164, 96), (84, 9, 21), dark, nose, 2)
box("Approach skid", (0, 165, 47), (83, 4, 44), steel, nose, 1.8).rotation_euler.x = (
    -0.71
)
for x in (-21, -7, 7, 21):
    bar("Pressed rib", (x, 156, 33), (x, 178, 58), 2.4, alloy, nose)
for frame, title in [
    (1, "Forward"),
    (41, "Counter-rotate"),
    (69, "Reverse"),
    (97, "Stop"),
]:
    scene.timeline_markers.new(title, frame=frame)

scene.frame_set(1)
bpy.context.view_layer.update()
assert all(o.matrix_world.determinant() > 0 for o in scene.objects)
report = {
    "drive": {**drive_spec.report(), "shoes": count},
    "equipment": {
        "drive": "2 x Hobbywing 30120403",
        "receiver": "ER6",
        "battery": "GEA222S60X76GT",
        "gearbox_bearings": "8 x 687-2RS",
        "mount_pitch_mm": 17,
        "input_bore_mm": 2.3,
        "shaft_flat_length_mm": 8.5,
        "shaft_across_flat_mm": 2.0,
        "esc_supply_limit_mm": 150,
        "pwm_outputs": {"1": "L, BEC 6 V", "2": "R, positive isolated"},
        "motor_stagger_mm": 2 * dy,
    },
    "routed_lengths_mm": wire_lengths,
    "objects": len(scene.objects),
    "meshes": len(bpy.data.meshes),
    "arm_angle_max_rad": max(checks)[0],
    "rocker_rise_mm": max(checks)[1],
    "frames": scene.frame_end,
    "idler_mm": [min(idlers), max(idlers)],
    "minimum_roller_gap_mm": min(gaps),
    "pivots_m": {n: list(o.location) for n, o in parts.items()},
}
(out / "assembly.json").write_text(json.dumps(report, indent=2))
print("Assembly", len(scene.objects), report["rocker_rise_mm"], flush=True)

group("08 | Studio • hide for inspection")
floor = finish("Studio floor", "87939e", 0, 0.75)
ground = box("Plinth", (0, 0, -6), (5000, 5000, 12), floor, None, 0)
ground.hide_set(True)
world = bpy.data.worlds.new("Softbox")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.51, 0.65, 1)


def aim(o, p, target):
    o.location = p
    o.rotation_euler = (V(target) - V(p)).to_track_quat("-Z", "Y").to_euler()


for i, (pos, power, size) in enumerate(
    [
        ((0.45, 0.35, 0.82), 15, 0.58),
        ((-0.62, 0.06, 0.45), 9, 0.48),
        ((0.18, -0.48, 0.6), 18, 0.42),
        ((-0.2, 0.65, 0.15), 4, 0.35),
    ]
):
    data = bpy.data.lights.new("Softbox", "AREA")
    data.energy = power
    data.shape = "DISK"
    data.size = size
    lamp = obj("Softbox", zero, None, data)
    aim(lamp, pos, (0, 0, 0.08))
    lamp.hide_set(True)
cam = obj("Inspection camera", zero, None, bpy.data.cameras.new("Studio lens"))
scene.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 0.705
cam.hide_set(True)
aim(cam, (0.68, 0.87, 0.47), (0, 0.01, 0.111))
scene.render.engine = "CYCLES"
scene.cycles.samples = 8
scene.cycles.use_denoising = True
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            view = area.spaces.active
            view.clip_start = 0.001
            view.overlay.show_overlays = False
            view.shading.color_type = "MATERIAL"
            view.region_3d.view_distance = 0.68
            view.region_3d.view_location = (0, 0.01, 0.11)
            view.region_3d.view_rotation = cam.rotation_euler.to_quaternion()
            view.region_3d.view_perspective = "ORTHO"
bpy.ops.wm.save_as_mainfile(filepath=str(out / "Neve360.blend"), compress=True)
if "build-only" in sys.argv:
    sys.exit(0)
if "preview" in sys.argv:
    scene.render.resolution_percentage = 48
    scene.cycles.samples = 4
if "gpu" in sys.argv:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "CUDA"
    prefs.refresh_devices()
    for device in prefs.devices:
        device.use = device.type == "CUDA"
        print("Cycles", device.name, device.use, flush=True)
    if any(device.use for device in prefs.devices):
        scene.cycles.device = "GPU"
if "motion" in sys.argv:
    scene.render.resolution_percentage = 50
    scene.cycles.samples = 2
    for frame in range(1, 98):
        scene.frame_set(frame)
        t = (frame - 1) / 96
        az = 0.91 - 1.57 * (1 - cos(t * pi)) / 2
        aim(cam, (cos(az), sin(az), 0.41), (0, 0.008, 0.108))
        scene.render.filepath = str(out / f"roll_{frame:03}.png")
        bpy.ops.render.render(write_still=True)
    scene.frame_set(1)
    aim(cam, (0.68, 0.87, 0.47), (0, 0.01, 0.111))
    scene.render.resolution_percentage = 100
    scene.cycles.samples = 8


def render(name):
    scene.render.filepath = str(out / (name + ".png"))
    bpy.ops.render.render(write_still=True)


render("Front")
scene.frame_set(45)
aim(cam, (0.96, -0.57, 0.43), (0, 0.0, 0.115))
render("Rear")
scene.frame_set(25)
ground.hide_render = True
aim(cam, (1, 0, 0.116), (0, 0.0, 0.116))
render("Profile")
scene.frame_set(1)
ground.hide_render = False


def hide_tree(o):
    o.hide_render = True
    for child in o.children:
        hide_tree(child)


hide_tree(cab)
hide_tree(deck)
aim(cam, (0.4, 0.24, 0.9), (0, 0.01, 0.075))
cam.data.ortho_scale = 0.98
render("Service")
aim(cam, (0.07, -0.29, 1.0), (0, 0.032, 0.09))
cam.data.ortho_scale = 0.505
render("Electronics")
aim(cam, (0.28, -0.38, 0.61), (0, 0.105, 0.10))
cam.data.ortho_scale = 0.305
render("Fusion")
aim(cam, (0.88, 0.33, 0.18), (0.14, 0.005, 0.054))
cam.data.ortho_scale = 0.445
render("Suspension")
for o in scene.objects:
    if o.users_collection[0].name.startswith("03 | R") or (
        o.parent and o.parent.name.startswith("Roller_R") and o.location.x > 0
    ):
        o.hide_render = True
aim(cam, (0.71, 0.16, 0.23), (0.106, 0.007, 0.053))
cam.data.ortho_scale = 0.393
render("Bogie")
# Look into the right rear pivot with the nearest wheel row removed.
ground.hide_render = True
aim(cam, (0.39, -0.26, 0.066), (0.102, -0.026, 0.049))
cam.data.ortho_scale = 0.174
render("Cartridge")
ground.hide_render = False
# Open the right cassette for inspection. The saved master retains the guards.
for o in scene.objects:
    if (
        o.users_collection[0].name.startswith(("02", "03", "07"))
        or (
            o.matrix_world.translation.x > 0.066
            and o.name.startswith(
                (
                    "Front cab seat",
                    "Cassette cheek",
                    "Bearing",
                    "Rail splice",
                    "Side sill",
                    "Sill trim",
                )
            )
        )
        or o.name.startswith(
            (
                "Splash cover",
                "Cassette roof",
                "Upper shield",
                "Guard bridge",
                "Front guard",
                "Guard flute",
            )
        )
    ):
        o.hide_render = True
aim(cam, (0.76, 0.32, 0.29), (0.05, 0.121, 0.078))
cam.data.ortho_scale = 0.264
render("Reduction")

# In the two detail views remove the housing and wires without changing the
# saved assembly. Aim across the tooth width to show the two helix hands.
for o in scene.objects:
    if o.type in {"MESH", "FONT"}:
        o.hide_render = not (
            o.name == "Plinth"
            or (
                o.parent
                and o.parent.name
                in (
                    "Rotor_R",
                    "Countershaft_R",
                    "Pinion_R",
                    "Intermediate_R",
                    "Compound_R",
                    "Final_R",
                )
            )
            or o.name in ("Final_R", "Output distance sleeve_R", "Output shim_R")
        )
# Reduce specular glare on the exposed tooth flanks.
scene.view_settings.exposure = -0.85
aim(cam, (0.31, -0.18, 0.32), (0.055, 0.124, 0.078))
cam.data.ortho_scale = 0.17
render("Gearset")
# Standalone inspection file. The vehicle saved above keeps its full motion.
# Only the three shafts, their geometry and the studio belong to this copy.
axes = [parts[n] for n in ("Rotor_R", "Countershaft_R", "Sprocket_R")]
for o in list(scene.objects):
    if (
        o in [root, *axes, cam, ground]
        or o.type == "LIGHT"
        or (o.type == "MESH" and not o.hide_render)
    ):
        continue
    for col in list(o.users_collection):
        col.objects.unlink(o)
scene.frame_end = 193
scene.timeline_markers.clear()
scene.timeline_markers.new("One input turn at inspection speed", frame=1)
scene.timeline_markers.new("One turn complete", frame=193)
for o in axes:
    o.animation_data_clear()
for f in range(1, 194):
    input_angle = -2 * pi * (f - 1) / 192
    pose(axes[0], f, angle=input_angle)
    pose(axes[1], f, angle=-input_angle / fast.ratio)
    pose(axes[2], f, angle=pi / teeth + input_angle / drive_spec.REDUCTION)
scene.frame_set(1)
for area in bpy.context.screen.areas:
    if area.type == "VIEW_3D":
        view = area.spaces.active.region_3d
        view.view_distance = 0.155
        view.view_location = (0.055, 0.124, 0.078)
        view.view_rotation = cam.rotation_euler.to_quaternion()
scene.render.filepath = "//Gearset.png"
bpy.ops.wm.save_as_mainfile(filepath=str(out / "Neve360-Gearbox.blend"), compress=True)
for o in scene.objects:
    if o.type in {"MESH", "FONT"}:
        o.hide_render = not (
            o.name in ("Pinion_R", "Intermediate_R", "Plinth")
            or (o.parent and o.parent.name in ("Rotor_R", "Intermediate_R"))
        )
aim(cam, (0.23, -0.47, 0.405), (0.052, 0.138, 0.102))
cam.data.ortho_scale = 0.055
render("Helix")
