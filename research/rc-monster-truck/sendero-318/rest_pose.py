"""Build the Sendero 318 rest pose. Blender axes in mm are aft, right, up."""

import sys
from math import cos, pi, radians, sin, tau
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Quaternion as Q
from mathutils import Vector as V

bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
s.name = "SENDERO   /   318     •     4×4"
s.unit_settings.system = "METRIC"
s.unit_settings.length_unit = "MILLIMETERS"
bpy.context.preferences.filepaths.save_version = 0


def collection(name):
    c = bpy.data.collections.new(name)
    s.collection.children.link(c)
    return c


rails = collection("01    Bastidor  /  318 mm")
plates = collection("02    Bandejas y defensas")
gear = collection("03    Reductora · transferencia")
front = collection("04    Eje delantero · manguetas")
back = collection("05    Eje trasero")
links = collection("06    Tirantes · Panhard · dirección")
drive = collection("07    Cardanes telescópicos")
shocks = collection("08    Amortiguadores · 74–96 mm")
wheels = collection("09    OPCIONAL   /   Ruedas 1.9")


def mat(name, color, metal, rough, grain=0):
    m = bpy.data.materials.new(name)
    p = m.node_tree.nodes.get("Principled BSDF")
    rgba = (*color, 1)
    m.diffuse_color = rgba
    m.metallic = metal
    m.roughness = rough
    p.inputs["Base Color"].default_value = rgba
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if grain:
        nt = m.node_tree
        tc = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = grain
        noise.inputs["Detail"].default_value = 2
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.31
        bump.inputs["Distance"].default_value = 0.000045
        tc.location = (-940, 80)
        noise.location = (-720, 80)
        bump.location = (-430, 80)
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], p.inputs["Normal"])
    return m


an = mat("01 · Aluminio anodizado grafito", (0.022, 0.022, 0.028), 0.66, 0.39, 5900)
ny = mat("02 · PA6 inyectado", (0.022, 0.024, 0.029), 0.07, 0.42, 5000)
gf = mat("03 · Nylon reforzado", (0.025, 0.025, 0.029), 0.10, 0.445, 4700)
blk = mat("04 · Acero pavonado", (0.024, 0.027, 0.033), 0.72, 0.28)
dark = mat("05 · Nitrilo", (0.009, 0.011, 0.014), 0, 0.59)
ti = mat("06 · Amortiguador titanio", (0.31, 0.269, 0.24), 0.94, 0.21)
st = mat("07 · Acero inoxidable", (0.53, 0.518, 0.495), 0.95, 0.19)
cr = mat("08 · Vástago cromado", (0.68, 0.7, 0.74), 1, 0.13)
wire = mat("09 · Muelle templado", (0.185, 0.205, 0.235), 0.9, 0.23)
red = mat("10 · Retén bermellón", (0.73, 0.042, 0.009), 0.26, 0.3)
gold = mat("11 · Bronce satinado", (0.4, 0.202, 0.076), 0.85, 0.28, 3900)
rub = mat("12 · Compuesto blando", (0.017, 0.019, 0.021), 0.0, 0.58, 2800)
lug = mat("13 · Tacos vulcanizados", (0.026, 0.028, 0.031), 0.0, 0.54, 2400)
X = V((1, 0, 0))
Y = V((0, 1, 0))
Z = V((0, 0, 1))
O = V((0, 0, 0))
parent = None
col = rails


def end_name(h):
    return "F" if h < 0 else "R"


def corner(h, q):
    return end_name(h) + ("L" if q < 0 else "R")


def group(name, pos=O, par=None):
    ob = bpy.data.objects.new(name, None)
    col.objects.link(ob)
    ob.empty_display_size = 0.004
    ob.parent = par
    ob.location = V(pos) * 0.001
    ob.rotation_mode = "QUATERNION"
    return ob


def mesh(name, verts, faces, m, bevel=0, smooth=False, origin=None):
    me = bpy.data.meshes.new(name)
    pts = [V(t) for t in verts]
    center = V(origin) if origin is not None else sum(pts, O.copy()) / len(pts)
    me.from_pydata([(p - center) * 0.001 for p in pts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    ob.parent = parent
    ob.location = center * 0.001
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=radians(38))
    if bevel:
        mod = ob.modifiers.new("Radio de canto", "BEVEL")
        mod.width = 0.001 * bevel
        mod.segments = 2 if bevel >= 0.5 else 1
        mod.harden_normals = True
        mod.limit_method = "ANGLE"
        mod.angle_limit = 0.49
        w = ob.modifiers.new("Normales", "WEIGHTED_NORMAL")
        w.keep_sharp = True
    return ob


def strips(n, k, closed=False):
    return [
        (i * n + j, i * n + (j + 1) % n, ((i + 1) % k) * n + (j + 1) % n, ((i + 1) % k) * n + j)
        for i in range(k if closed else k - 1)
        for j in range(n)
    ]


def extr(name, poly, axis, c, t, m=ny, b=0.45):
    n = len(poly)
    verts = []
    for d in (c - t / 2, c + t / 2):
        for u, v in poly:
            verts.append([(d, u, v), (u, d, v), (u, v, d)][axis])
    return mesh(name, verts, [tuple(range(n)), tuple(range(n, 2 * n))] + strips(n, 2), m, b)


def box(name, ctr, size, m=ny, b=0.45, rot=None):
    x, y, z = V(size) / 2
    ob = extr(name, [(-x, -y), (x, -y), (x, y), (-x, y)], 2, 0, 2 * z, m, b)
    ob.location = V(ctr) * 0.001
    if rot:
        ob.rotation_euler = rot
    return ob


def basis(a):
    a = V(a).normalized()
    u = a.cross(Y if abs(a.y) < 0.8 else Z).normalized()
    return u, a.cross(u)


def turn(name, ctr, a, profile, m=ny, n=32, b=0, loop=False, phase=0):
    a = V(a).normalized()
    u, v = basis(a)
    vs = [
        V(ctr) + a * h + r * (cos(i * tau / n + phase) * u + sin(i * tau / n + phase) * v)
        for h, r in profile
        for i in range(n)
    ]
    faces = strips(n, len(profile), loop)
    if not loop:
        faces.extend([tuple(range(n)), tuple(range(len(vs) - n, len(vs)))])
    return mesh(name, vs, faces, m, b, n > 10, ctr)


def cyl(name, aa, bb, r, m=ny, n=32, b=0.13):
    a = V(aa)
    d = V(bb) - a
    return turn(name, a + d / 2, d, [(-d.length / 2, r), (d.length / 2, r)], m, n, b)


def disc(name, p, a, r, t, m=ny, n=32, b=0.13):
    return cyl(name, V(p) - V(a) * t / 2, V(p) + V(a) * t / 2, r, m, n, b)


def ring(name, p, a, r, ir, t, m=ny, n=40, b=0.1):
    d = t / 2
    return turn(name, p, a, [(-d, ir), (-d, r), (d, r), (d, ir)], m, n, b, True)


def tube(name, ps, r, m=ny, n=12):
    pts = list(map(V, ps))
    vs = []
    u = basis(pts[1] - pts[0])[0]
    for i, p in enumerate(pts):
        a = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = (u - a * u.dot(a)).normalized()
        v = a.cross(u)
        vs.extend([p + r * (u * cos(tau * j / n) + v * sin(tau * j / n)) for j in range(n)])
    return mesh(name, vs, strips(n, len(pts)) + [tuple(range(n)), tuple(range(len(vs) - n, len(vs)))], m, 0, True)


def bolt(p, a=Z, r=2.55, m=blk):
    p = V(p)
    a = V(a)
    turn(
        "Allen · cabeza",
        p,
        a,
        [
            (-0.52 * r, 0.39 * r),
            (-0.52 * r, 0.97 * r),
            (0.13 * r, r),
            (0.38 * r, 0.9 * r),
            (0.58 * r, 0.64 * r),
            (0.58 * r, 0.49 * r),
            (0.5 * r, 0.45 * r),
        ],
        m,
        24,
        0,
        True,
    )
    disc("Fondo de hueco", p + a * 0.105 * r, a, 0.47 * r, 0.05, dark, 6, 0)


def eye(p, a=Y, r=4.8):
    ring("Ojiva de rótula", p, a, r, 2.68, 5.6, gf, 28, 0.58)
    turn("Rótula esférica", p, a, [(-4, 2.6), (-2.4, 2.75), (0, 3.05), (2.4, 2.75), (4, 2.6)], st, 24)


def cut(ob, tools):
    bpy.context.view_layer.update()
    bm = bmesh.new()
    for t in tools:
        t.data.transform(ob.matrix_world.inverted() @ t.matrix_world)
        bm.from_mesh(t.data)
        bpy.data.objects.remove(t, do_unlink=True)
    me = bpy.data.meshes.new("Troqueles")
    bm.to_mesh(me)
    bm.free()
    tool = bpy.data.objects.new("Troqueles", me)
    col.objects.link(tool)
    tool.parent = ob.parent
    tool.matrix_basis = ob.matrix_basis.copy()
    mod = ob.modifiers.new("Calado", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.object = tool
    mod.solver = "EXACT"
    mod.use_self = True
    ob.modifiers.move(len(ob.modifiers) - 1, 0)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(tool, do_unlink=True)
    assert len(ob.data.polygons) > 6


# Profile traced from reference 05. Origin at the midpoint of the axle line.
def rounded(points, rad):
    ps = [V(x) for x in points]
    out = []
    for i, p in enumerate(ps):
        da = ps[i - 1] - p
        db = ps[(i + 1) % len(ps)] - p
        d = min(rad, da.length * 0.4, db.length * 0.4)
        for t in (0, 0.25, 0.5, 0.75, 1):
            out.append(tuple(p + d * ((1 - t) ** 2 * da.normalized() + t * t * db.normalized())))
    return out


def side(coords):
    return rounded([((x - 394) * 0.5, (489 - z) * 0.5) for x, z in coords], 2.2)


outline = side(
    [
        (19, 377),
        (19, 346),
        (70, 346),
        (88, 342),
        (100, 333),
        (115, 300),
        (122, 294),
        (141, 293),
        (198, 302),
        (211, 306),
        (259, 366),
        (283, 389),
        (297, 393),
        (483, 393),
        (501, 385),
        (539, 359),
        (557, 306),
        (561, 300),
        (642, 289),
        (659, 290),
        (664, 296),
        (677, 341),
        (682, 346),
        (776, 346),
        (776, 369),
        (668, 369),
        (592, 369),
        (568, 375),
        (496, 416),
        (301, 421),
        (271, 413),
        (206, 369),
        (174, 359),
        (124, 359),
        (73, 367),
        (51, 377),
    ]
)
holes = [
    side([(111, 340), (128, 316), (160, 319), (188, 329), (201, 345), (177, 342)]),
    side([(561, 350), (585, 331), (614, 323), (647, 313), (657, 346), (602, 346)]),
]
for q in (-1, 1):
    y = 39 * q
    ob = extr("Larguero " + ("L" if q < 0 else "R"), outline, 1, y, 3, an, 0.68)
    cuts = [extr("ventana", p, 1, y, 10, an, 0) for p in holes]
    for h in (-1, 1):
        for j in range(6):
            x = h * (124 - 6 * j)
            z = 92 - 1.12 * j
            cuts.append(disc("ajuste", (x, y, z), Y, 1.62, 9, ny, 20, 0))
    for x, z in [
        (-162, 66),
        (-144, 69),
        (-106, 68),
        (-87, 64),
        (-59, 39),
        (55, 42),
        (76, 56),
        (95, 66),
        (133, 66),
        (157, 66),
        (164, 66),
        (180, 66),
    ]:
        cuts.append(disc("M3", (x, y, z), Y, 1.62, 10, ny, 20, 0))
    cut(ob, cuts)
    for x, z in [
        (-162, 66),
        (-144, 69),
        (-106, 68),
        (-87, 64),
        (-59, 39),
        (55, 42),
        (76, 56),
        (95, 66),
        (133, 66),
        (180, 66),
    ]:
        bolt((x, 41 * q, z), q * Y)
    for h in (-1, 1):
        x = 131 * h
        box("Base de torreta", (x, 43 * q, 91.5), (12, 18, 5.6), ny, 1.4)
        turn(
            "Poste de carrocería",
            (x, 50 * q, 94),
            Z,
            [(-3, 6), (1, 6), (1.6, 4), (2, 3), (7, 3), (8.7, 2.3), (9, 1.2)],
            gf,
        )
        disc("Goma de apoyo", (x, 50 * q, 96), Z, 5.5, 1, dark)
        disc("Pasador", (x, 50 * q, 100), X, 0.96, 6.12, blk)
        bolt((x, 43 * q, 91.6), q * Y, 2.4, blk)
        bolt((x + 4 * h, 41 * q, 94), q * Y, 2.55, blk)
for x, z in [(-165, 66), (-87, 65), (75, 55), (180, 66)]:
    box("Travesaño", (x, 0, z), (6, 76, 8), ny, 1)
    box("Nervio", (x, 0, z + 4), (2.8, 73, 1.6), gf)
# One-piece molded rear shock bridge and returned sill lips
web = [
    (98, -38),
    (103, -38),
    (115, -20),
    (132, -20),
    (145, -38),
    (150, -38),
    (150, 38),
    (145, 38),
    (132, 20),
    (115, 20),
    (103, 38),
    (98, 38),
]
bridge = extr("Puente moldeado", rounded(web, 1.8), 2, 66, 5, ny, 0.6)
slots = []
for h in (-1, 1):
    pts = [(124 + h * a, b) for a, b in [(21, -30), (21, 30), (8, 13), (8, -13)]]
    slots.append(extr("Ventana", rounded(pts, 1.4), 2, 66, 12, ny, 0))
    for q in (-1, 1):
        tube("Costilla", [(124 + h * x, y * q, 68.45) for x, y in [(23, 37), (22, 31), (9, 17), (0, 17)]], 1.22, gf)
        bolt((124 + h * 23, 40.6 * q, 66), q * Y, 2.35)
    box("Canto del puente", (124 + h * 24, 0, 68.55), (2, 72, 2), gf, 0.45)
cut(bridge, slots)
col = plates
for q in (-1, 1):
    poly = [(-70, 40 * q), (64, 40 * q), (99, 80 * q), (-83, 80 * q)]
    extr("Estribo inyectado", rounded(poly, 1.8), 2, 42, 2.25, ny, 0.58)
    extr("Refuerzo inferior", [(-70, 42 * q), (64, 42 * q), (65, 77 * q), (-76, 77 * q)], 2, 40.6, 1.5, ny)
    extr("Patín exterior", rounded([(-83, 46), (99, 46), (97, 37), (91, 35), (-75, 35)], 1.4), 1, 80 * q, 2.3, ny, 0.54)
    box("Carril interior", (-2, 42 * q, 44), (130, 2, 4), ny)
    box("Rebaje de bandeja", (-1, 60 * q, 43.25), (127, 30, 0.52), gf, 0.18)
    box("Guía de cable", (-1, 76 * q, 44.3), (132, 1.95, 3.4), ny, 0.7)
    for x in (-63, 62):
        box("Partición", (x, 60 * q, 43.65), (1.4, 33, 1.4), ny, 0.5)
        bolt((x, 81.5 * q, 39), q * Y, 2.45, blk)
    for x in (-53, 48):
        for y in (45, 74):
            disc("Punto de fijación", (x, y * q, 43.55), Z, 1.14, 0.18, dark)
        ring("Tetón", (x, 76 * q, 44.6), Z, 1.7, 0.89, 2.7, gf, 20)
    for x in (-36, 34):
        box("Grapa de estribo", (x, 76 * q, 45), (9, 2.6, 2), gf)
skid = extr("Quilla", [(-50, 40), (50, 40), (31, 23), (23, 21), (-24, 21), (-31, 22)], 1, 0, 74, ny, 0.27)
cut(skid, [box("Canal", (h * 45, 0, 35), (36, 18, 22), ny, 0) for h in (-1, 1)])
cut(skid, [box("Alojamiento", (h * 42, 18.65 * q, 25), (52, 17.3, 20.5), ny, 0) for h in (-1, 1) for q in (-1, 1)])
extr(
    "Quilla · patín moldeado",
    rounded(
        [
            (-36, -10),
            (-36, 10),
            (-13, 10),
            (-13, 22),
            (-22, 26),
            (-22, 36),
            (22, 36),
            (22, 26),
            (13, 22),
            (13, 10),
            (36, 10),
            (36, -10),
            (13, -10),
            (13, -22),
            (22, -26),
            (22, -36),
            (-22, -36),
            (-22, -26),
            (-13, -22),
            (-13, -10),
        ],
        1.3,
    ),
    2,
    21.65,
    3.4,
    ny,
    0.66,
)
for q in (-1, 1):
    for x in (-20, 20):
        bolt((x * 0.41, 15 * q, 19.8), -Z, 2.4)
        bolt((x, 37 * q, 26), q * Y, 2.6)
for h in (-1, 1):
    x = -186 if h < 0 else 193
    w = 45 if h < 0 else 53
    # Broad top edge and continuous angled underside visible in 04 and 05
    rows = [(-9, 0.84, 1), (-6, 0.95, 3), (0, 1, 4), (6, 1, 5)]
    vs = []
    for z, ratio, d in rows:
        for a, b in [(d, -1), (d + 4, -0.64), (d + 4, 0.64), (d, 1), (-5, 1), (-5, -1)]:
            vs.append((x + h * a, b * w * ratio, 64 + z))
    mesh("Rig_Bumper_" + end_name(h), vs, strips(6, len(rows)) + [tuple(range(6)), tuple(range(18, 24))], ny, 0.83)
    box("Soporte transversal", (x - h * 11, 0, 65), (16, 74, 9), gf, 1.45)
    for q in (-1, 1):
        cyl("Soporte defensa", (x, q * 26, 65), (x - 24 * h, q * 26, 65), 4.2, ny)
        disc("Casquillo defensa", (x - h * 22, 26 * q, 65), X, 5.3, 2, gf)
        ring("Avellanado", (x - 10 * h, 23 * q, 69.6), Z, 4.7, 2.05, 0.9, ny)
        bolt((x - 10 * h, 23 * q, 69.7), Z, 2.1)
tube(
    "Arco de ataque",
    [
        (-190, y, z)
        for y, z in [
            (-28, 69),
            (-17, 89),
            (-15, 91),
            (-12, 92.5),
            (-9, 93),
            (9, 93),
            (12, 92.5),
            (15, 91),
            (17, 89),
            (28, 69),
        ]
    ],
    2.5,
    gf,
    20,
)
fair = extr(
    "Guía de cable",
    rounded([(-20, 69), (-20, 76), (-17, 79), (17, 79), (20, 76), (20, 69)], 1.35),
    0,
    -190,
    6,
    an,
    0.55,
)
cut(fair, [extr("Boca de guía", rounded([(-11, 72), (-11, 76), (11, 76), (11, 72)], 2), 0, -190, 12, ny, 0)])
for q in (-1, 1):
    bolt((-193, 16 * q, 74), -X, 1.86, st)
# 09-10: molded winch/servo plate, reliefs, hooks and fixing bosses
tray = extr(
    "Soporte CMS",
    [(-168, -38), (-159, -38), (-159, -20), (-116, -20), (-116, -38), (-107, -38), (-107, 38), (-168, 38)],
    2,
    71,
    3.6,
    ny,
    0.55,
)
cuts = []
for x in (-162, -113):
    for y in (-29, -20):
        cuts.append(disc("M3", (x, y, 71), Z, 1.56, 9, ny, 24, 0))
        ring("Asiento CMS", (x, y, 73.1), Z, 3.37, 1.7, 1.4, gf)
        bolt((x, y, 73.8), Z, 1.94)
for u in (-1, 1):
    for v in (-1, 1):
        pat = [(16, 12), (16, 1.8), (7, 1.8)]
        cuts.append(extr("Relieve CMS", rounded([(-137 + u * i, 12 + v * j) for i, j in pat], 1.5), 2, 73, 2, ny, 0))
        pat = [(14, 15), (1.5, 15), (1.5, 7)]
        cuts.append(extr("Relieve CMS", rounded([(-137 + u * i, 12 + v * j) for i, j in pat], 1.35), 2, 73, 2, ny, 0))
    cuts.append(
        extr(
            "Bajo relieve",
            rounded([(-137 + u * i, j) for i, j in [(19, -17), (19, -2), (13, -7), (13, -15)]], 1.1),
            2,
            73,
            2,
            ny,
            0,
        )
    )
    x = -137 + u * 21
    extr(
        "Gancho de bandeja",
        rounded([(7, 72), (7, 82), (9, 85), (15, 85), (17, 83), (17, 81), (11, 81), (11, 72)], 1),
        0,
        x,
        5.2,
        ny,
        0.52,
    )
cut(tray, cuts)
ring("Refuerzo central", (-137, 12, 72.78), Z, 6.8, 5.75, 0.74, gf)
box("Plataforma de servo", (-137, -10, 73.35), (24, 10, 2.2), gf, 0.73)
for x in (-167, -108):
    box("Labio de bandeja", (x, 0, 73.3), (2, 73, 2), ny, 0.65)
    bolt((x, 32, 74.15), Z, 2.1)
for h in (-1, 1):
    box("Nervio lateral", (-137 + 13 * h, 34, 73), (22, 2, 1.6), ny)
col = gear
# Stepped two-part casing and open pockets in the skid top
for q in (-1, 1):
    for k in range(-5, 6):
        for row in range(2):
            p0 = (k * 7.62 + (row - 0.5) * 3.81, q * (25 + row * 6.6), 41.05)
            ring("Panal", p0, Z, 4.405, 3.66, 2.25, ny, 6, 0.08).rotation_euler.z = pi / 6
    box("Borde de quilla", (0, 36 * q, 40.45), (86, 1.85, 4.1), ny)
    for h in (-1, 1):
        bolt((h * 31, q * 32, 42.2), Z, 2.23)
shell = [(-24, 39), (-23, 51), (-13, 61), (0, 64), (15, 63), (26, 57), (26, 42), (22, 39)]
extr("Cárter escalonado", shell, 0, 0, 42, ny, 1.85)
extr("Tapa lateral", shell, 0, 15, 4, gf, 0.78)
extr("Junta lateral", shell, 0, 12.7, 1, blk, 0.18)
for k in (-1, 1):
    box("Bancada", (k * 15, 23, 52), (8, 7, 12), ny, 1)
    bolt((k * 15, 23, 58), Z, 2.2)
    cyl("Tensor", (k * 15, 23, 45), (k * 15, 23, 54), 3.7, gf)
turn("Salida baja delantera", (-35, 0, 35), -X, [(0, 10), (9, 10), (11, 7), (16, 6)], ny, 40, 0.46)
box("Solapa de cierre", (-29, 3, 58), (16, 32, 6), ny, 2.1)
for y in (-8, 13):
    bolt((-29, y, 61), Z, 2.14)
box("Protector trasero", (43, -6, 52), (60, 12, 4), ny, 1.4)
bolt((33, -6, 54.2), Z, 2.1, st)

turn(
    "Transfer",
    (0, 0, 46),
    X,
    [(-47, 8), (-44, 10), (-39, 10), (-38, 15), (-32, 16), (23, 16), (26, 14), (41, 14), (44, 10), (47, 9)],
    ny,
    48,
    0.6,
)
turn("Reductor superior", (-26, -9, 53), X, [(-13, 11), (-10, 13), (31, 13), (35, 12), (39, 9)], gf, 48, 0.8)
for x in (-36, -31, 20, 39):
    disc("Junta de caja", (x, 0, 46), X, 16 if x < 30 else 14.6, 1.8, blk, 44)
for q in (-1, 1):
    box("Ala de fijación", (2, 20 * q, 46), (38, 8, 8), gf, 1.2)
    for x in (-13, 17):
        bolt((x, 20 * q, 50.2), Z, 2.2)
    cyl("Poste separador", (-98, 15 * q, 54), (-35, 15 * q, 54), 3.15, st)
    disc("Casquillo", (-36, 15 * q, 54), X, 5, 5, ny)
    bolt((-100, 15 * q, 54), -X, 3, st)
gp = V((-104, -9, 58))
parent = group("Spur offset", -gp, group("Rig_Spur", gp))
cyl("Eje primario", (-104, -9, 58), (-38, -9, 58), 4, blk)
for x in (-83, -46):
    disc("Cardán", (x, -9, 58), X, 5.5, 14, blk)
    bolt((x, -9, 63.5), Z, 1.5, st)
shaft_group = parent
parent = None
extr(
    "Placa motor",
    [(-27, 48), (-21, 41), (16, 41), (29, 44), (29, 59), (19, 65), (-17, 65), (-27, 61)],
    0,
    -96,
    5,
    an,
    1,
)
for y in (-20, 20):
    bolt((-99, y, 48), -X, 2.3, st)
# Exposed spur and slipper plates
parent = shaft_group
disc("Corona", gp, X, 20.6, 6, ny, 96)
for i in range(72):
    t = i * tau / 72
    poly = [
        (-9 + r * cos(t + a), 58 + r * sin(t + a))
        for r, a in [(20.35, -0.034), (22.1, -0.014), (22.1, 0.014), (20.35, 0.034)]
    ]
    extr("Diente", poly, 0, -104, 5.9, ny, 0.16)
for h in (-1, 1):
    ring("Corona · nervio", gp + X * 3 * h, X, 19, 16.8, 2, ny, 64)
    disc("Plato de fricción", gp + X * 4 * h, X, 13, 2, ti, 60)
    disc("Arandela", gp + X * 5.5 * h, X, 7, 1.4, st)
disc("Tuerca de precarga", gp - X * 8, X, 5, 4, blk, 6, 0.38)
bolt(gp - X * 10, -X, 2.5, st)
parent = None
ax = {}
king = {}
hub = {}
pin = {}

for h in (-1, 1):
    col = front if h < 0 else back
    x = h * 159
    ax[h] = parent = group("Rig_" + end_name(h) + "_Axle", (x, 0, 0))
    dy = -22 if h < 0 else 0
    cyl("Camisa de acero", (0, -80, 0), (0, 80, 0), 6.35, blk, 48)
    for q in (-1, 1):
        j = q * Y
        turn(
            "Tubo de eje",
            O,
            j,
            [(39, 7), (46, 7.2), (47, 8.3), (51, 8.3), (51, 7.5), (74, 7.5), (76, 8.3), (81, 8.3)],
            ny,
            40,
            0.25,
        )
        ring("Abrazadera", (0, q * 41, 0), Y, 9.1, 6.15, 9, gf)
        bolt((h * 9, q * 41, 0), h * X, 2.2, blk)
        for a in (35, 45, 56):
            extr(
                "Soporte de tirante",
                [(0, 7), (-h * 19, 11), (-h * 23, 10), (-h * 26, 6), (-h * 25, -1), (-h * 22, -5), (0, -7)],
                1,
                q * a,
                2.5,
                ny,
                0.7,
            )
        box("Nervadura", (-h * 6, q * 45, 2), (11, 20, 7), ny)
        cyl("Perno inferior", (-h * 22, q * 33, 1), (-h * 22, q * 57, 1), 1.55, st)
        bolt((-h * 22, q * 56.6, 1), j, 2.6, blk)
        if h > 0:
            turn("Portarodamiento", O, j, [(75, 9.3), (86, 9.3), (87, 8.4), (87, 6.6), (92, 6.6), (93, 5)], gf, 40, 0.3)
            bolt((0, q * 80, 9.4), Z, 2.45, st)
        else:
            turn("Mangueta fija", O, j, [(72, 8.5), (76, 9.6), (80, 10), (82, 8)], ny, 32, 0.38)
            for k in (-1, 1):
                extr(
                    "Horquilla de dirección",
                    [(-7, 73 * q), (-6, 87 * q), (-4, 91 * q), (4, 91 * q), (7, 74 * q)],
                    2,
                    k * 10,
                    5,
                    ny,
                    0.96,
                )
                bolt((0, q * 86, k * 12.5), Z * k, 2.7, st)
            disc("Cruceta", (0, q * 85, 0), Y, 5.1, 10, blk)
            disc("Bulón", (0, q * 86, 0), X, 2.55, 12, st)
            # Kingpin on the wheel-side arm, local rest frame at the axle
            king[q] = group("Rig_" + corner(h, q) + "_Knuckle", (0, q * 86, 0), parent)
            parent = hub[q] = group("Portamazas móvil", (0, -q * 86, 0), king[q])
            for k in (-1, 1):
                disc("Arandela de empuje", (0, q * 86, k * 7.45), Z, 4.45, 0.65, st)
                disc("Pivote de mangueta", (0, q * 86, k * 6.8), Z, 3.8, 2.35, blk)
            extr(
                "Portamazas",
                [(-5, 84 * q), (-8, 89 * q), (-6, 96 * q), (5, 96 * q), (9, 90 * q), (6, 84 * q)],
                2,
                0,
                15,
                gf,
                1.4,
            )
            extr(
                "Brazo de dirección",
                [(-4, q * 94), (-23, q * 85), (-24, q * 79), (-20, q * 77), (0, q * 83)],
                2,
                8,
                5,
                ny,
                0.95,
            )
            extr(
                "Cuerpo exterior",
                rounded([(-8, 2), (-7, -6), (-4, -9), (4, -9), (8, -4), (7, 6), (4, 9), (-5, 9)], 1.65),
                1,
                q * 93,
                5.3,
                ny,
                0.58,
            )
            for k in (-1, 1):
                tube("Nervio radial", [(6 * k, 95 * q, -4), (5 * k, 96 * q, 2), (2 * k, 96 * q, 7)], 1.04, gf)
            for delta, radius in ((95, 7.44), (96, 6.48)):
                ring("Sello metálico", (0, delta * q, 0), j, radius, radius - 1.3, 0.92, wire, 12)
            turn("Rodamiento", O, j, [(90, 8), (95, 8), (96, 7), (96, 6), (98, 6)], blk)
            bolt((-21, q * 81, 28 if q > 0 else 17), Z, 2.5, st)
        # Wheel-end hardware rotates with the tire, independently of steering.
        wheel = group("Rig_" + corner(h, q) + "_WheelMesh", (0, q * 106, 0), parent)
        parent = group("Flange", (0, -q * 106, 0), wheel)
        disc("Eje de salida", (0, q * 100, 0), j, 2.1, 18, blk)
        disc("Arrastre de 12 mm", (0, q * 97, 0), j, 6.928, 5.4, blk, 6, 0.4)
        tube(
            "Rosca M4",
            [(2.06 * cos(2 * pi * u), q * (99.7 + 0.7 * u), 2.06 * sin(2 * pi * u)) for u in np.linspace(0, 10, 160)],
            0.225,
            wire,
            6,
        )
        disc("Arandela", (0, q * 106, 0), j, 4.55, 1, st)
        disc("Tuerca autofrenante", (0, q * 108, 0), j, 4.1, 3.3, st, 6, 0.3)
        ring("Freno", (0, q * 109.6, 0), j, 3.4, 2, 0.9, blk)
        parent = ax[h]
    turn(
        "Diferencial",
        (0, dy, 0),
        Y,
        [(-25, 7.8), (-21, 8), (-16, 12), (-12, 15), (-9, 16.6), (9, 16.6), (13, 14.4), (18, 9), (24, 8)],
        ny,
        12,
        0.7,
    )
    for q in (-1, 1):
        disc("Pestaña de carcasa", (0, dy + 16 * q, 0), Y, 11.25, 3, ny)
        bolt((h * 10, dy + 17 * q, 0), h * X, 2.4)
    outlines = [(10, 1.0), (12, 0.99), (14, 0.92), (16, 0.78)]
    cap = [
        (-15, -10),
        (-13, -14),
        (-5, -16),
        (2, -16),
        (12, -13),
        (15, -9),
        (15, 8),
        (11, 13),
        (4, 15),
        (-10, 14),
        (-15, 10),
    ]
    vs = [(h * x, dy + u * fac, v * fac) for x, fac in outlines for u, v in cap]
    mesh(
        "Tapa de diferencial",
        vs,
        strips(len(cap), 4) + [tuple(range(len(cap))), tuple(range(len(cap) * 3, len(cap) * 4))],
        gf,
        0.57,
    )
    for a in (-1, 1):
        for z in (-10.5, 10.5):
            bolt((h * 14.5, dy + a * 10.6, z), h * X, 1.44, blk)
        tube(
            "Nervio de tapa",
            [(h * 15, dy + 9 * a, 10), (h * 16.2, dy + 3 * a, 2), (h * 16.1, dy + 2 * a, -8)],
            0.97,
            ny,
        )
    tube(
        "Puente de tapa",
        [(16 * h, dy - 10, 1), (16 * h, dy - 7, 2), (16 * h, dy + 6, 2), (16 * h, dy + 10, 1)],
        0.9,
        ny,
    )
    disc("Registro de aceite", (16.3 * h, dy, -4), X, 3.33, 0.95, ny)
    turn(
        "Cuello de piñón",
        (0, dy, 0),
        (-h * X + (0.191 if h < 0 else 0.31) * Z).normalized(),
        [(8, 11), (17, 9), (24, 7.5), (27, 7.5)],
        ny,
        32,
        0.4,
    )
    for q in (1,) if h < 0 else (-1, 1):
        for d in (-4.4, 4.4):
            extr(
                "Anclaje superior",
                [(0, 5), (-h * 5, 22), (-h * 8, 25), (-h * 14, 25), (-h * 17, 22), (-h * 15, 8)],
                1,
                10 * q + d,
                2.8,
                ny,
                0.8,
            )
        box("Pedestal", (-h * 5, q * 10, 8), (15, 11, 11), ny, 1)
        bolt((-h * 11, 16 * q, 21), q * Y, 2.4, st)
        cyl("Pivote", (-h * 11, 4 * q, 21), (-h * 11, 16 * q, 21), 1.6, st)
    if h < 0:
        extr("Soporte Panhard", [(-3, 1), (-10, 4), (-11, 23), (-7, 26), (1, 26), (6, 6)], 1, 69, 6, ny, 1)
        cyl("Eje Panhard", (-17, 69, 21), (-5, 69, 21), 1.8, st)
        bolt((-17, 69, 21), -X, 2.6, st)
        crossbar = group("Rig_TieRod", O, parent)
        for q in (-1, 1):
            parent = hub[q]
            pin[q] = group("Espiga de mando", (-21, q * 81, 14), parent)
            cyl("Espárrago de mando", (-21, q * 81, 8), (-21, q * 81, 28 if q > 0 else 17), 1.55, st)
            parent = crossbar
            eye((-21, q * 81, 14), Z)
            ring("Arandela de enlace", (-21, q * 81, 16.8), Z, 3.5, 1.82, 0.6, st)
            cyl("Terminal dirección", (-21, q * 81, 14), (-22, q * 66, 14), 3.5, gf)
        tube(
            "Barra de dirección",
            [
                (-22, 68, 14),
                (-24.8, 50, 14),
                (-25.4, 42, 14),
                (-25.6, 34, 14),
                (-25.6, -34, 14),
                (-25.4, -42, 14),
                (-24.8, -50, 14),
                (-22, -68, 14),
            ],
            2.55,
            st,
            24,
        )
parent = None
col = links
for y in (-43, -34):
    extr("Anclaje Panhard", [(-170, 69), (-161, 69), (-163, 46), (-167, 42), (-175, 43), (-177, 49)], 1, y, 3, an, 0.65)
cyl("Bulón", (-171, -45, 48), (-171, -30, 48), 1.6, st)
bolt((-171, -45, 48), -Y)
# Servo-saver arm, on unpowered chassis
cyl("Eje de dirección", (-151, -19, 67), (-151, -19, 56), 3, blk)
box("Apoyo del eje", (-151, -19, 67), (9, 24, 6), an)
# Three front links plus Panhard and four rear links.
L = {}
for h in (-1, 1):
    L[h] = [(V((23 * h, 16 * q, 24)), V((-h * 22, 40.5 * q, 1))) for q in (-1, 1)]
    L[h] += [(V((40 * h, 31 * q, 36)), V((-h * 11, 10 * q, 21))) for q in ((1,) if h < 0 else (-1, 1))]
    if h < 0:
        L[h].append((V((-171, -38.5, 48)), V((-12, 69, 21))))


def place(ob, p, r):
    ob.location = V(p) * 0.001
    ob.rotation_quaternion = r


def line(a, b):
    return (V(b) - V(a)).normalized().to_track_quat("Z", "Y")


for h in (-1, 1):
    t = 159 * h * X
    col = links
    for k, (a, b) in enumerate(L[h]):
        pan = k == 3 and h < 0
        kind = "Panhard" if pan else ("Inferior" if k < 2 else "Superior")
        parent = g = group(
            "Rig_" + ("Panhard" if pan else corner(h, 1 if a.y > 0 else -1) + ("_Lower" if k < 2 else "_Upper"))
        )
        le = (159 * h * X + b - a).length
        if h > 0 and k < 2:
            tube(
                "Tirante acodado",
                [
                    (2.9, 0, 11),
                    (5, 0, 34),
                    (9, 0, 62),
                    (10, 0, 76),
                    (9.6, 0, 81),
                    (8.6, 0, 86),
                    (6, 0, 93),
                    (2.9, 0, le - 11),
                ],
                2.35,
                st,
                24,
            )
        else:
            cyl(kind, Z * 10, Z * (le - 10), 2.38, st)
        for e in (0, 1):
            pp = Z * (le * e)
            eye(pp, X if pan and e else Y)
            v = Z * (1 - 2 * e)
            turn(
                "Terminal",
                pp,
                (v + 0.27 * X).normalized() if h > 0 and k < 2 else v,
                [(2, 3.85), (6, 3.7), (10, 3.5), (14, 3.1)],
                gf,
                24,
                0.25,
            )
            disc(
                "Casquillo",
                pp + ((v + 0.27 * X).normalized() if h > 0 and k < 2 else v) * 13.8,
                (v + 0.27 * X).normalized() if h > 0 and k < 2 else v,
                3.15,
                1.5,
                wire,
            )
        place(g, a, line(a, t + b) if pan else (t + b - a).to_track_quat("Z", "X"))
        parent = None
        if not pan:
            q = 1 if a.y > 0 else -1
            for e in (-1, 1):
                box("Oreja de quilla", a + Y * 4.8 * e, (11, 2, 10), ny, 1)
            bolt(a + Y * 6 * q, q * Y, 2.15, blk)
    col = drive
    a = V((h * 50, 0, 35 if h < 0 else 45))
    b = V((-h * 28, -22 if h < 0 else 0, 5.35 if h < 0 else 8.7))
    parent = u = group("Rig_" + end_name(h) + "_Shaft")
    le = (159 * h * X + b - a).length
    parent = v = group("Rig_" + end_name(h) + "_Pinion")
    for ob in (u, v):
        parent = ob
        turn("Horquilla", O, Z, [(-6, 5), (-4, 6.8), (5, 6.8), (8, 4.9), (12, 4.9)], blk, 32, 0.3)
        disc("Cruceta", O, Y, 2.35, 14, wire)
        bolt(7 * Y, Y, 1.7, st)
        bolt(-7 * Y, -Y, 1.7, st)
        disc("Fuelle", Z * 10, Z, 5.6, 2, dark)
    parent = u
    turn("Manguito estriado", O, Z, [(11, 5.3), (14, 6.4), (le * 0.61, 6.4), (le * 0.63, 5.8)], ny, 36, 0.3)
    for g in (16, le * 0.56, le * 0.595):
        disc("Aro", Z * g, Z, 6.65, 1, blk)
    parent = v
    cyl("Árbol deslizante", Z * 11, Z * le * 0.64, 4.85, blk, 12)
    p = t + b
    place(u, a, line(a, p))
    place(v, p, line(p, a))
    col = shocks
    for q in (-1, 1):
        j = Y * q
        a = V(((-106 if h < 0 else 100), 49.6 * q, (88.64 if h < 0 else 87.52)))
        b = V((-22 * h, 50.5 * q, 1))
        parent = None
        eye(a, Y)
        disc("Separador superior", a - j * 6.4, j, 3.4, 5.9, st)
        cyl("Espárrago superior", a - j * 13, a + j * 4.6, 1.65, st)
        bolt(a + j * 5.25, j, 2.92, blk)
        parent = ax[h]
        eye(b, Y)
        parent = can = group("Rig_" + corner(h, q) + "_Damper")
        turn("Copa superior", O, Z, [(3, 3), (6, 5.2), (7, 7.3), (14, 7.3), (14.5, 6.1)], ti, 40, 0.3)
        turn("Cilindro de aceite", O, Z, [(12, 5.85), (38, 5.85), (39, 6.1), (44, 6.1)], ti, 48, 0.24)
        for z in (7.45, 13.8):
            disc("Moleteado", Z * z, Z, 7.42, 0.26, st, 44, 0.055)
        turn("Guía del vástago", O, Z, [(37, 6.2), (44, 6.2), (45, 5.9), (47, 5.9), (48, 4)], blk, 40, 0.3)
        for z in (42, 44, 46):
            disc("Retén", Z * z, Z, 6.42, 0.7, ny, 36, 0.13)
        disc("Asiento superior", Z * 47, Z, 7.1, 1.7, blk)
        parent = rod = group("Rig_" + corner(h, q) + "_Piston")
        cyl("Vástago", O, Z * 53, 1.75, cr, 28)
        turn(
            "Asiento de muelle",
            O,
            Z,
            [(2, 3.2), (6, 4), (10, 4), (11, 6.95), (13, 6.95), (14, 5.2), (16, 5)],
            ny,
            40,
            0.35,
        )
        disc("Junta de color", Z * 13.4, Z, 5.95, 1.2, red)
        parent = sp = group("Rig_" + corner(h, q) + "_Spring")
        p = t + b
        free = (p - a).length - 61.6
        tube(
            "Hélice de acero",
            [(5.72 * cos(tau * f * 7.25), 5.72 * sin(tau * f * 7.25), free * f) for f in np.linspace(0, 1, 280)],
            0.49,
            wire,
            12,
        )
        place(can, a, line(a, p))
        place(rod, p, line(p, a))
        place(sp, a + (p - a).normalized() * 48.3, line(a, p))
        parent = None
# Drag link follows the front axle and pivots the unattached servo arm.
col = links
a = V((-182, -19, 39))
b = V((-21, 81, 24))
piv = V((-151, -19, 56))
parent = arm = group("Rig_Horn")
extr("Brazo de servo", rounded([(-34, -3), (-2, -5), (2, -3), (2, 3), (-2, 5), (-34, 3)], 1.8), 2, 0, 5.6, ti, 0.6)
disc("Cabeza del balancín", -31 * X, Z, 4.5, 5.5, ti)
bolt(-31 * X + 3.7 * Z, Z, 2.3, st)
disc("Articulación", O, Z, 4.9, 8, blk)
turn("Calce cónico", -31 * X, -Z, [(2.8, 3.7), (5.5, 3.7), (11.8, 2.8), (13, 2.4)], ti, 28, 0.22)
cyl("Espárrago", -31 * X, -31 * X - 19 * Z, 1.6, st)
parent = g = group("Rig_DragLink")
le = (V((-159, 0, 0)) + b - a).length
cyl("Biela de mando", Z * 7, Z * (le - 7), 2.25, st)
for e in (0, 1):
    eye(Z * le * e, Y)
    cyl("Terminal", Z * le * e, Z * (le * e + 11 * (1 - 2 * e)), 3.4, gf)
place(arm, piv, Q())
place(g, a, line(a, -159 * X + b))
parent = None
col = wheels
for h in (-1, 1):
    for q in (-1, 1):
        parent = bpy.data.objects["Rig_" + corner(h, q) + "_WheelMesh"]
        j = Y * q
        # Bead, shoulder and crown sections
        section = [
            (-18, 23.8),
            (-20, 26),
            (-21.6, 31),
            (-22.3, 37),
            (-21.6, 44),
            (-20.3, 49),
            (-18, 52),
            (-14, 53.2),
            (0, 54),
        ]
        turn("Cubierta 116 × 45", O, j, section + [(-x, y) for x, y in section[-2::-1]], rub, 108, 0, True)
        for f in (-1, 1):
            for y, r in [(21.1, 30), (22.2, 35), (22.3, 38.6), (21.8, 43)]:
                ring("Cordón", j * f * y, j, r, r - 0.55, 0.77, lug, 100)
        # Joined tread blocks, alternating handed steps and split shoulder lugs.
        tv = []
        tf = []

        def block(pattern, angle, r1, r2, side):
            ids = len(tv)
            n = len(pattern)
            for d, r in enumerate((r1, r2)):
                for a, w in pattern:
                    theta = angle + a / 55
                    tv.append((r * cos(theta), w * side, r * sin(theta)))
            tf.extend(
                [tuple(ids + x for x in face) for face in strips(n, 2) + [tuple(range(n)), tuple(range(n, 2 * n))]]
            )

        for i in range(30):
            a = tau * i / 30
            for f in (-1, 1):
                th = a + 0.085 * (f + 1) / 2
                block(
                    [(-4, 0), (-1, -1.2), (3.3, 3.5), (3.3, 6), (1, 6.6), (2, 10), (-2, 12), (-3.2, 7), (-1, 5.5)],
                    th,
                    52,
                    58,
                    f,
                )
                block(
                    [(-4.5, 13), (2, 10.6), (3.4, 14), (1, 15.3), (4, 18), (3, 21), (-2, 21), (-4.4, 18)],
                    th + 0.075,
                    49,
                    57.1,
                    f,
                )
                if i % 2 == 0:
                    block([(-4, 20.1), (3, 20.1), (5, 23), (1, 24), (-2, 23.8)], th + 0.075, 42.7, 52.5, f)
        mesh("Tacos · hombros y banda", tv, tf, lug, 0.58)
        turn(
            "Canal 1.9",
            O,
            j,
            [
                (-19.8, 21),
                (-19.8, 25),
                (-17, 25),
                (-16, 23.8),
                (15, 23.8),
                (17, 25),
                (19, 25),
                (19, 21),
                (12, 20.4),
                (-15, 20.4),
            ],
            an,
            80,
            0.35,
            True,
        )
        ring("Buje", O, j, 9.8, 4.65, 13, an, 48, 0.6)
        for i in range(6):
            t = tau * i / 6
            poly = [
                (r * cos(t + a), r * sin(t + a))
                for r, a in [(8, -0.34), (15, -0.12), (21, -0.26), (21, 0.21), (14, 0.29), (8, 0.31)]
            ]
            extr("Radio forjado", poly, 1, 3 * q, 6, an, 0.85)
            bolt((7.2 * cos(t), 7 * q, 7.2 * sin(t)), j, 1.28, st)
        ring("Beadlock", j * 19.8, j, 26.3, 20.8, 3.2, gold, 96, 0.42)
        ring("Borde", j * 21.4, j, 26, 25.1, 0.7, ti, 96)
        for i in range(18):
            t = tau * i / 18
            bolt((23.15 * cos(t), 21.5 * q, 23.15 * sin(t)), j, 1.48, blk)
parent = None

bpy.context.view_layer.update()
output = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
bpy.ops.export_scene.gltf(
    filepath=str(output),
    export_format="GLB",
    use_active_scene=True,
    export_apply=True,
    export_animations=False,
    export_yup=True,
    export_cameras=False,
    export_lights=False,
)
