"""Blender 5.2.2. Original clip-on bodies for the MT8 and nitro rigs.

Tooling coordinates are right, up, aft in millimetres. The two GLBs use
the respective Body mesh datums. No transforms or animation on the parts.
"""

import sys
import tempfile
from math import cos, sin, tau, sqrt
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2] / "app/assets/vehicles"
SIDES = (-1, 1)
UP = (0, 1, 0)
FRONT = (0, 0, -1)
BACK = (0, 0, 1)

# sRGB pigments, metal fraction and roughness. Lamp materials stay separate.
FINISH = {
    "paint": ("138984", 0.12, 0.22),
    "glass": ("203442", 0.32, 0.13),
    "cream": ("ffebc2", 0.04, 0.27),
    "orange": ("fe531d", 0.15, 0.26),
    "ochre": ("ffb637", 0.12, 0.28),
    "ink": ("151b23", 0.08, 0.39),
    "white": ("fff8df", 0.05, 0.27),
    "trim": ("222930", 0.04, 0.49),
    "silver": ("cad4d5", 0.68, 0.25),
    "carbon": ("333740", 0.28, 0.34),
    "head": ("e3f7ff", 0.18, 0.12),
    "amber": ("ff7810", 0.12, 0.19),
    "red": ("e01522", 0.18, 0.18),
    "reverse": ("d6e3ee", 0.21, 0.2),
    "neon": ("40f4ed", 0.15, 0.19),
}
ELECTRIC = {
    "paint": "MT8_Paint_Orange",
    "glass": "MT8_Glass_Dark",
    "ink": "MT8_Decal_Black",
    "white": "MT8_Decal_White",
    "trim": "MT8_Plastic_Black",
    "carbon": "MT8_Carbon",
    "head": "MT8_Light_White",
    "amber": "MT8_Light_Amber",
    "red": "MT8_Light_Stop",
    "reverse": "MT8_Light_Reverse",
}
NITRO = {
    "paint": "MantaLacquer",
    "glass": "Vidrio_Polarizado",
    "carbon": "Fibra_Carbono",
    "neon": "MantaStrip",
    "orange": "Aluminio_Rojo",
    "silver": "Gris_Metalico",
}


def pigment(key, nitro):
    hexcolor, metal, rough = FINISH[key]
    if nitro and key == "paint":
        hexcolor = "ed3515"
    name = (NITRO if nitro else ELECTRIC).get(key, "Shell_" + key)
    mat = bpy.data.materials.new(name)
    bs = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (
        *(((b / 255 + 0.055) / 1.055) ** 2.4 for b in bytes.fromhex(hexcolor)),
        1,
    )
    bs.inputs["Metallic"].default_value = metal
    bs.inputs["Roughness"].default_value = rough
    return mat


class Tool:
    def __init__(self, nitro):
        self.nitro = nitro
        self.parts = {}
        self.main = "Carroceria_Casco" if nitro else "Body"

    def face(self, mat, pts, out, node=None):
        pts = [Vector(p) for p in pts]
        # Omit the internal caps where the symmetric halves meet.
        if all(abs(p.x) < 1e-5 for p in pts):
            return
        normal = (pts[1] - pts[0]).cross(pts[2] - pts[0])
        assert normal.length > 1e-6, pts
        if normal.dot(Vector(out)) < 0:
            pts.reverse()
        self.parts.setdefault(node or self.main, []).append((mat, pts))

    def strip(self, mat, a, b, out, node=None):
        for i in range(len(a) - 1):
            self.face(mat, [a[i], a[i + 1], b[i + 1], b[i]], out, node)

    def block(self, mat, center, size, node=None):
        for axis in range(3):
            for sign in SIDES:
                pts = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    pts.append(
                        tuple(
                            x + d * (sign, a, b)[i - axis] / 2 for i, (x, d) in enumerate(zip(center, size))
                        )
                    )
                self.face(mat, pts, [sign if i == axis else 0 for i in range(3)], node)

    def rod(self, mat, start, end, r, steps=8, node=None):
        a, b = Vector(start), Vector(end)
        n = (b - a).normalized()
        u = n.orthogonal().normalized() * r
        v = n.cross(u)
        rim = [u * cos(i * tau / steps) + v * sin(i * tau / steps) for i in range(steps)]
        for i, x in enumerate(rim):
            y = rim[i - 1]
            self.face(mat, [a + x, a + y, b + y, b + x], x, node)
        self.face(mat, [a + x for x in rim], -n, node)
        self.face(mat, [b + x for x in rim], n, node)

    def rail(self, mat, pts, r):
        for a, b in zip(pts, pts[1:]):
            self.rod(mat, a, b, r)

    def fascia(self, mat, outline, z, depth, node=None):
        # Extruded front/rear silhouette in the X/Y plane.
        a = [Vector((x, y, z)) for x, y in outline]
        b = [p + Vector((0, 0, depth)) for p in a]
        self.face(mat, b, (0, 0, depth), node)
        center = sum(a, Vector()) / len(a)
        for i, p in enumerate(a):
            self.face(mat, [p, a[i - 1], b[i - 1], b[i]], p + a[i - 1] - 2 * center, node)

    def finish(self):
        mats = {}
        for name, faces in self.parts.items():
            verts = []
            indices = []
            lookup = {}
            slots = []
            for key, pts in faces:
                if key not in mats:
                    mats[key] = pigment(key, self.nitro)
                if key not in slots:
                    slots.append(key)
                ids = []
                for x, y, z in pts:
                    xyz = (-z, -x, y) if self.nitro else (x, -z, y)
                    point = tuple(round(i * 0.001, 8) for i in xyz)
                    if point not in lookup:
                        lookup[point] = len(verts)
                        verts.append(point)
                    ids.append(lookup[point])
                indices.append(ids)
            mesh = bpy.data.meshes.new(name)
            mesh.from_pydata(verts, [], indices)
            assert not mesh.validate(verbose=True), name
            for key in slots:
                mesh.materials.append(mats[key])
            for poly, (key, _) in zip(mesh.polygons, faces):
                poly.material_index = slots.index(key)
            if not self.nitro:
                # Use the MT8 trim atlas only on the grille. Other plastic
                # samples its unprinted centre, away from the pickup labels.
                uv = mesh.uv_layers.new()
                for loop in mesh.loops:
                    x, z, y = verts[loop.vertex_index]
                    uv.data[loop.index].uv = (
                        (1 + x / 0.640, 1 - (y - 0.009) / 0.640)
                        if z >= 0.290 and abs(x) < 0.093 and 0.078 < y < 0.147
                        else (0.5 + 0.4 * x, 0.5 - 0.4 * y)
                    )
            bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))


# Original straight-sided competition stencil. Draw in local panel space
# to keep the numbers readable from either side without a mirrored atlas.
DIGITS = {
    "7": [[(0, 1), (0, 0.79), (0.57, 0.79), (0.19, 0), (0.46, 0), (0.86, 0.82), (0.86, 1)]],
    "4": [
        [(0, 0.37), (0.36, 1), (0.62, 1), (0.27, 0.37)],
        [(0, 0.37), (0.89, 0.37), (0.89, 0.17), (0, 0.17)],
        [(0.55, 0), (0.78, 0), (0.78, 1), (0.55, 1)],
    ],
    "0": [
        [(0, 0.13), (0.23, 0.22), (0.23, 0.78), (0, 0.87)],
        [(0, 0.87), (0.23, 0.78), (0.59, 0.78), (0.82, 0.87), (0.7, 1), (0.12, 1)],
        [(0.59, 0.22), (0.82, 0.13), (0.82, 0.87), (0.59, 0.78)],
        [(0, 0.13), (0.12, 0), (0.7, 0), (0.82, 0.13), (0.59, 0.22), (0.23, 0.22)],
    ],
    "9": [
        [(0, 0.53), (0.23, 0.59), (0.23, 0.78), (0, 0.87)],
        [(0, 0.87), (0.23, 0.78), (0.6, 0.78), (0.82, 0.87), (0.7, 1), (0.12, 1)],
        [(0.6, 0.19), (0.82, 0.13), (0.82, 0.87), (0.6, 0.78)],
        [(0, 0.53), (0.12, 0.41), (0.6, 0.41), (0.6, 0.59), (0.23, 0.59)],
        [(0.06, 0.2), (0.06, 0), (0.7, 0), (0.82, 0.13), (0.6, 0.2)],
    ],
}


def number(t, text, project, out, mat="white", node=None):
    for i, char in enumerate(text):
        for poly in DIGITS[char]:
            t.face(mat, [project(x + i - 0.91 + 0.12 * (y - 0.5), y - 0.5) for x, y in poly], out, node)


def lower(t, s):
    # The front tire sweeps a wider opening than the rear at full lock.
    n = t.nitro
    w, front, back, belt, skirt = (154, -289, 273, 218, 96) if n else (179, -286, 285, 151, 33)
    out = (s, 0, 0)
    stations = [front, front + 8, front + 18, back - 18, back - 8, back]
    for end in SIDES:
        axle = end * (200 if n else 210)
        r = 106 if n else 119
        for i in range(-12, 13):
            z = round(axle + r * sin(tau * i / 48), 2)
            if front + 18 < z < back - 18:
                stations.append(z)
    stations = sorted(stations)

    def section(z):
        d = min(z - front, back - z)
        width = w - (21 if d == 0 else 6 if d == 8 else 0)
        dz = abs(z) - (200 if n else 210)
        r = 106 if n else 119
        h = skirt + sqrt(max(0, r * r - dz * dz)) * (0.99 if n else 0.86)
        # Roll the edge back into the wheel well.
        return [
            (s * x, y, z)
            for x, y in [
                (width - 16, h + 3),
                (width + 5, h),
                (width + 8, h + 4),
                (width + 7, h + 10),
                (width, h + 14),
                (width, belt),
                (width - 3, belt + 4),
                (width - 10, belt + 6),
                (0, belt + 6),
            ]
        ]

    rows = [section(z) for z in stations]
    for a, b in zip(rows, rows[1:]):
        for i, mat in enumerate(["ink", "trim", "ink", "carbon", "paint", "paint", "paint", "paint"]):
            t.strip(mat, a[i : i + 2], b[i : i + 2], (s, -1 if i == 0 else 0 if i < 5 else 1, 0))
    for row, sign in [(rows[0], -1), (rows[-1], 1)]:
        z = row[0][2]
        h = 146 if n else 61
        # Close the nose and tail between the two high wheel openings.
        t.face("paint", [(0, h, z), (s * (w - 61), h, z), row[1], *row[2:]], (0, 0, sign))
    # Painted waist stripe and slim pinlines on the vertical side panel.
    if not n:
        for a, b in zip(rows, rows[1:]):
            for lo, hi, mat in [(0, 2, "ochre"), (3, 7, "orange"), (8, 10, "cream")]:

                def edge(p):
                    x, y, z = p[5]
                    return [(x + 0.65 * s, y + v, z) for v in (lo - 10, hi - 10)]

                t.strip(mat, edge(a), edge(b), out)
    # A sill under the door doubles as a visible return on the open bottom.
    t.block("ink", (s * (w - 3), skirt + 4, 0), (22, 9, 178))
    t.block("silver", (s * (w + 9), skirt + 5, 0), (2, 3, 166))
    for z in (-65, 0, 65):
        t.rod("silver", (s * w, skirt + 10, z), (s * (w + 8), skirt + 10, z), 2.5, 8)


def greenhouse(t, s):
    # A common folded perimeter with independent cowl, roof and hatch stations.
    n = t.nitro
    a, b, w, y, c = (-188, 165, 126, 223, 23) if n else (-139, 267, 163, 156, 18)
    f, r, u, h = (-62, 32, 92, 298) if n else (-81, 235, 145, 241)

    def ring(front, back, width, height, radius):
        return [
            (s * x, height, z)
            for x, z in [
                (0, front),
                (width - radius, front),
                (width - 4, front + radius * 0.46),
                (width, front + radius),
                (width, back - radius),
                (width - 4, back - radius * 0.46),
                (width - radius, back),
                (0, back),
            ]
        ]

    base = ring(a, b, w, y, c)
    upper = ring(f, r, u, h, 14)

    def pane(i, poly, offset, mat):
        axis = (s, 0, 0) if i == 3 else (0, 0, -1 if i == 0 else 1)

        def point(v, k):
            p = Vector(base[i]).lerp(Vector(upper[i]), k)
            q = Vector(base[i + 1]).lerp(Vector(upper[i + 1]), k)
            return p.lerp(q, v) + Vector(axis) * offset

        t.face(mat, [point(v, k) for v, k in poly], axis)

    roof_color = "ink" if n else "cream"
    shoulder = ring(f + 3, r - 3, u - 3, h + 5, 14)
    crown = ring(f + 9, r - 9, u - 11, h + 8, 11)
    for i in range(7):
        axis = (0 if i in (0, 6) else s, 0.4, -1 if i < 3 else 1 if i > 3 else 0)
        t.strip("paint", base[i : i + 2], upper[i : i + 2], axis)
        t.strip(roof_color, upper[i : i + 2], shoulder[i : i + 2], axis)
        t.strip(roof_color, shoulder[i : i + 2], crown[i : i + 2], UP)
    t.face(roof_color, crown, UP)
    for idx in (0, 6):
        for off, edge, mat in [(0.95, 0.04, "ink"), (1.55, 0.085, "glass")]:
            d = 1 - edge
            pts = [(0, edge), (d - 0.03, edge), (d, edge + 0.09), (d, d - 0.08), (d - 0.035, d), (0, d)]
            pane(idx, [(1 - x, k) if idx == 6 else (x, k) for x, k in pts], off, mat)
    panels = [(0.028, 0.68), (0.71, 0.955)] if n else [(0.024, 0.40), (0.423, 0.658), (0.681, 0.977)]
    for left, right in panels:
        for off, pad, mat in [(0.85, 0, "ink"), (1.5, 0.012, "glass")]:
            start, end = left + pad, right - pad
            bot = 0.075 + pad * 3
            top = 0.934 - pad * 3
            pane(
                3,
                [
                    (start, bot + 0.1),
                    (start + 0.018, bot),
                    (end - 0.018, bot),
                    (end, bot + 0.07),
                    (end, top - 0.08),
                    (end - 0.02, top),
                    (start + 0.018, top),
                    (start, top - 0.09),
                ],
                off,
                mat,
            )
    if n:
        for k in range(4):
            x = 0.724 + 0.051 * k
            pane(3, [(x, 0.16), (x + 0.023, 0.16), (x + 0.04, 0.83), (x + 0.017, 0.83)], 2.4, "carbon")
        for k in range(6):
            v = 0.15 + k * 0.116
            pane(6, [(0.105, v), (0.985, v), (0.985, v + 0.045), (0.105, v + 0.045)], 3, "carbon")
    else:
        for i in range(3):
            t.block("cream", (s * (50 + 29 * i), 249, 79), (7, 4, 272))
        t.rail(
            "silver",
            [(s * 163, 157, -122), (s * 145, 241, -67), (s * 145, 241, 221), (s * 163, 157, 249)],
            1.5,
        )


def sierra(t, s):
    # Slotted grille, round main lights, split tail lenses.
    for i in range(11):
        t.block("trim", (s * 45, 85 + 5 * i, -289), (90, 3, 5))
    t.fascia(
        "ink", [(s * x, y) for x, y in [(0, 81), (122, 81), (154, 103), (154, 139), (0, 139)]], -285.8, -2.2
    )
    for h in (81, 138):
        length = 121 if h == 81 else 155
        t.block("silver", (s * length / 2, h, -289), (length, 3, 4))
    for radius, z, mat in [
        (24, -290, "silver"),
        (21.8, -291, "ink"),
        (18, -292, "silver"),
        (15, -293, "head"),
    ]:
        t.rod(mat, (s * 127, 114, z + 3), (s * 127, 114, z), radius, 28)
    for i in (-2, -1, 0, 1, 2):
        t.block("silver", (s * 127 + i * 5, 114, -293.4), (1, 27 - abs(i) * 3, 1))
    t.block("amber", (s * 88, 95, -293), (14, 9, 4))
    t.block("ink", (s * 123, 110, 286), (36, 74, 8))
    for h, d, mat in [(136, 18, "red"), (116, 16, "amber"), (99, 12, "reverse"), (84, 11, "red")]:
        t.block(mat, (s * 123, h, 290), (28, d, 3))
    t.block("cream", (s * 50, 114, 286), (100, 33, 3))
    t.block("ink", (s * 50, 144, 286), (100, 3, 3))
    # Hood ribs, clips and louvres.
    t.block("paint", (s * 109, 158, -207), (9, 5, 131))
    t.block("ink", (s * 71, 157, -164), (57, 2, 28))
    for z in range(-174, -150, 5):
        t.block("carbon", (s * 71, 159, z), (55, 3, 2))
    x = s * 69
    t.rod("ink", (x, 157, -239), (x, 161, -239), 9, 16)
    t.rod("silver", (x, 161, -239), (x, 167, -239), 3)
    t.rail(
        "silver",
        [
            (x - 7, 163, -232),
            (x - 5, 163, -243),
            (x, 163, -248),
            (x + 5, 163, -243),
            (x, 163, -236),
            (x + 3, 163, -232),
        ],
        1,
    )
    # Door shut lines and a round rally plate with an orange keyline.
    for z in (-91, 32, 112):
        t.block("ink", (s * 179.4, 99 if z < 100 else 119, z), (1, 104 if z < 100 else 64, 1.6))
    for z in (10, 89):
        t.block("ink", (s * 181, 129, z), (4, 7, 28))
        t.block("silver", (s * 183, 130, z), (3, 3, 21))
    for r, x, mat in [(42, 180, "orange"), (40, 181, "cream"), (35, 182, "ink")]:
        t.rod(mat, (179 * s, 91, -33), (s * x, 91, -33), r, 40)
    number(t, "74", lambda a, b: (s * 182.7, 91 + 38 * b, -33 - 29 * s * a), (s, 0, 0))
    for i, mat in enumerate(("orange", "ochre", "cream")):
        z = 38 + i * 15
        t.face(
            mat,
            [(s * 180, 58, z), (s * 180, 58, z + 11), (s * 180, 118, z + 42), (s * 180, 118, z + 31)],
            (s, 0, 0),
        )
    t.rod("ink", (s * 159, 167, -102), (s * 181, 177, -110), 3.6)
    t.block("ink", (s * 188, 181, -111), (28, 19, 12))
    t.block("silver", (s * 188, 181, -104), (23, 14, 3))
    # Tubular basket with floor battens and four rally projectors.
    for z in (-30, 69, 169):
        t.block("ink", (s * 104, 253, z), (18, 12, 15))
        t.rod("ink", (s * 122, 258, z), (s * 122, 277, z), 3)
    for h in (259, 276):
        t.rail(
            "ink",
            [
                (0, h, -50),
                (s * 110, h, -50),
                (s * 122, h, -37),
                (s * 122, h, 183),
                (s * 110, h, 195),
                (0, h, 195),
            ],
            3.2,
        )
    for z in range(-31, 185, 26):
        t.block("carbon", (s * 61, 259, z), (122, 4, 9))
    for x in (25 * s, 75 * s):
        t.block("ink", (x, 259, -54), (12, 12, 17))
        for r, z, mat in ((21, -64, "ink"), (18, -66, "silver"), (15, -68, "amber")):
            t.rod(mat, (x, 273, z + 16), (x, 273, z), r, 20)
        for i in (-8, 0, 8):
            t.block("ink", (x + i, 273, -69), (2, 29 - abs(i) * 0.5, 2))
    if s == 1:
        t.block("ink", (0, 110, -293), (66, 22, 4))
        for x in (-14, 0, 14):
            t.fascia("orange", [(x - 8, 104), (x, 116), (x + 8, 116), (x, 104)], -296, -2)


def manta(t, s):
    # Keep the original lamp-node vocabulary so low beam, running lights,
    # roof/fog, brake and underglow respond to their independent switches.
    def nose(mat, pts, z, depth, node=None):
        t.fascia(mat, [(s * x, y) for x, y in pts], z, -depth, node)

    nose("carbon", [(0, 145), (86, 145), (136, 175), (136, 207), (0, 200)], -288, 2)
    nose("ink", [(64, 181), (93, 175), (134, 187), (132, 211), (91, 202)], -289, 3)
    nose("head", [(100, 186), (129, 191), (129, 201), (100, 197)], -292, 2, "Faros")
    for x in (108, 119):
        t.block("silver", (s * x, 193, -294), (1.4, 13, 1))
    nose("head", [(78, 190), (100, 201), (132, 205), (132, 208), (99, 205)], -292, 3, "Faros_Diurna")
    nose("amber", [(134, 189), (138, 191), (138, 204), (134, 204)], -289, 4, "Faros_Direccional")
    nose("ink", [(0, 156), (62, 156), (85, 180), (0, 190)], -290, 2)
    for x in range(5, 70, 9):
        t.block("carbon", (s * x, 172, -293), (3, 27 - x * 0.12, 4))
    nose("ochre", [(0, 149), (72, 149), (94, 168), (71, 154), (0, 154)], -291, 3)
    t.block("head", (s * 32, 181, -295), (55, 4, 3), "LED_Frontal")
    t.rod("amber", (s * 79, 166, -290), (s * 79, 166, -296), 6, 12, "Antiniebla_Lente")
    t.block("neon", (s * 30, 150, -295), (60, 2, 2), "Neon_Frente_Cola")
    t.fascia("ink", [(s * x, y) for x, y in [(0, 158), (94, 158), (132, 183), (132, 210), (0, 210)]], 272, 4)
    for i in range(3):
        x = 73 + i * 19
        t.fascia(
            "red",
            [(s * a, h) for a, h in [(x, 176), (x + 10, 176), (x + 18, 203), (x + 8, 203)]],
            276,
            3,
            "Calaveras",
        )
    for x in range(6, 68, 12):
        t.block("carbon", (s * x, 168, 277), (3, 25, 8))
    # Hood stripe, separate from the four actual R-clips at ±230.
    for sign in SIDES:
        t.block("ink", (s * 81, 224.4, sign * 224), (48, 1, 66), "Capo_Bulto" if sign < 0 else "Parrilla")
        for z in (201, 213, 225, 237, 249):
            t.block("carbon", (s * 81, 226, sign * z), (44, 4, 6))
        t.rod("ink", (s * 28, 224, sign * 230), (s * 28, 228, sign * 230), 8, 20)
    t.face("ink", [(s * x, 224.7, z) for x, z in [(0, -289), (24, -289), (14, -188), (0, -188)]], UP)
    t.face("ochre", [(s * x, 225, z) for x, z in [(26, -289), (32, -289), (21, -188), (16, -188)]], UP)

    # Split flank graphics stay on the door skin below the canopy.
    def side(mat, pts, offset=0.9, node=None):
        t.face(mat, [(s * (154 + offset), h, z) for z, h in pts], (s, 0, 0), node)

    side("ink", [(-90, 116), (33, 114), (126, 204), (135, 217), (-40, 200)])
    side("ochre", [(-98, 115), (-91, 116), (-40, 200), (139, 217), (66, 217), (-49, 205)])
    side("orange", [(40, 113), (56, 114), (133, 196), (115, 185)])
    side("white", [(62, 115), (72, 115), (127, 180), (114, 174)])
    number(t, "09", lambda a, b: (s * 156, 158 + 56 * b, -12 - 42 * s * a), (s, 0, 0))
    for i in range(3):
        z = 43 + i * 14
        side("carbon", [(z, 169), (z + 8, 169), (z + 32, 199), (z + 23, 199)], 2.6)
    t.block("neon", (s * 164, 101, 0), (3, 3, 166), "Neon_Lateral")
    t.block("amber", (s * 155, 211, -138), (3, 4, 24), "Marcadores_Ambar")
    # Roof intake with split throat and amber identification lamps.
    t.block("ink", (s * 39, 308, -46), (78, 10, 13))
    t.block("head", (s * 37, 309, -53), (68, 5, 2), "LED_Techo")
    t.block("head", (s * 69, 309, -53.5), (4, 5, 2), "Focos_Antivuelco_LED")
    t.face(
        "paint", [(0, 325, -31), (s * 55, 325, -31), (s * 46, 307, 23), (0, 307, 23)], UP, "Carroceria_Cabina"
    )
    t.face("paint", [(s * 55, 325, -31), (s * 55, 306, -31), (s * 46, 306, 23), (s * 46, 307, 23)], (s, 0, 0))
    t.block("ink", (s * 27, 315, -30), (54, 18, 3))
    for x in range(5, 55, 10):
        t.block("carbon", (s * x, 315, -32), (2, 17, 3))
    t.block("orange", (s * 54, 324, -32), (5, 4, 4))
    # Stepped rear airfoil, triangulated stays, end plates and side numbers.
    for z in (180, 250):
        t.rod("carbon", (s * 67, 224, z), (s * 82, 285, 249), 6)
    t.rod("silver", (s * 67, 224, 180), (0, 280, 249), 3)
    t.face("carbon", [(0, 280, 214), (s * 168, 280, 214), (s * 168, 298, 293), (0, 298, 293)], UP)
    t.rod("ink", (0, 280, 214), (s * 168, 280, 214), 3)
    t.block("neon", (s * 84, 300, 293), (168, 5, 3), "Aleron_Gurney")
    wing = [(204, 268), (300, 277), (308, 320), (242, 320), (204, 290)]
    t.face("ink", [(s * 168, h, z) for z, h in wing], (s, 0, 0), "Aleron_Aletas")
    t.face("ochre", [(s * 169, h, z) for z, h in [(210, 273), (299, 281), (300, 285), (210, 278)]], (s, 0, 0))
    number(t, "09", lambda a, b: (s * 169, 301 + 26 * b, 266 - s * 22 * a), (s, 0, 0))


# Original monoline lettering. Each pair of digits is a pen coordinate.
STENCIL = {
    "S": ("50100103044553594809",),
    "I": ("2029",),
    "E": ("50000959", "0444"),
    "R": ("09004051534404", "2459"),
    "A": ("090210405259", "0444"),
    "M": ("0900245059",),
    "N": ("09005950",),
    "T": ("0050", "2029"),
    "D": ("09003052473909",),
    "O": ("100108194958514010",),
    "3": ("004051534424", "4455584909"),
    "1": ("023039", "1959"),
    "8": ("100103144453514010", "1405081949585544"),
}


def word(t, label, origin, right, up, size, mat):
    # Apply the same slant in each local sign frame.
    r, u = Vector(right).normalized(), Vector(up).normalized()
    normal = r.cross(u)

    def at(x, y):
        return Vector(origin) + size * 0.1 * ((x + 0.18 * (4.5 - y)) * r + (4.5 - y) * u)

    for i, char in enumerate(label):
        start = (i - (len(label) - 1) / 2) * 8 - 2.5
        for stroke in STENCIL[char]:
            pts = [at(start + int(x), int(y)) for x, y in zip(stroke[::2], stroke[1::2])]
            for a, b in zip(pts, pts[1:]):
                tangent = (b - a).normalized()
                width = normal.cross(tangent) * size * 0.084
                d = tangent * size * 0.042
                t.face(mat, [a - d - width, b + d - width, b + d + width, a - d + width], normal)


def details(t):
    if t.nitro:
        y, z = 223, -188
        dy, dz = 75, 126
        label = "MANTA"
    else:
        y, z = 156, -139
        dy, dz = 85, 58
        label = "SIERRA"

    def screen(x, v, depth):
        return (x, y + dy * v, z + dz * v - depth)

    # Printed sun strip and windshield moulding.
    w = 76 if t.nitro else 131
    t.face(
        "ink",
        [screen(x, v, 2.3) for x, v in [(-w, 0.795), (w, 0.795), (w - 4, 0.946), (-w + 4, 0.946)]],
        FRONT,
    )
    word(t, label, screen(0, 0.87, 3.3), (-1, 0, 0), (0, dy, dz), 14 if t.nitro else 11, "white")
    for s in SIDES:
        for k, mat in enumerate(("ochre", "orange", "cream")):
            x = (w - 14 - k * 7) * s
            t.face(
                mat,
                [screen(x + i * s, v, 3.1) for i, v in [(0, 0.82), (5, 0.82), (2, 0.92), (-3, 0.92)]],
                FRONT,
            )
        if t.nitro:
            # Side guide and tip fence folded around the wing edge.
            t.block("carbon", (s * 166, 291, 257), (5, 38, 5))
            t.rod("ink", (s * 168, 268, 204), (s * 168, 277, 300), 2)
            for z1, z2, h1, h2 in [(214, 252, 280, 288.66), (252, 293, 288.66, 298)]:
                t.face(
                    "ink",
                    [(0, h1 - 4, z1), (s * 168, h1 - 4, z1), (s * 168, h2 - 4, z2), (0, h2 - 4, z2)],
                    (0, -1, 0),
                )
            t.rod("silver", (s * 82, 287.5, 249), (s * 82, 290, 249), 4, 10)
            t.block("ink", (s * 80, 224.8, 182), (56, 2, 18))
            t.block("ink", (s * 65, 224.8, 250), (22, 2, 16))
            t.rod("ink", (s * 82, 281, 249), (s * 82, 287, 249), 9, 12)
        else:
            # Parallel wipers pivot at two separate points on the cowl.
            x = s * 64
            t.rod("ink", screen(x + 42, 0.04, 0), screen(x + 42, 0.04, 6), 4, 12)
            t.rod("ink", screen(x + 42, 0.04, 5), screen(x - 3, 0.21, 4), 1.8)
            t.rod("ink", screen(x - 50, 0.26, 4), screen(x + 38, 0.16, 4), 2)
            t.rod("silver", screen(x - 18, 0.226, 6), screen(x + 12, 0.193, 6), 0.65)
            # Tailgate returns, latch and fasteners.
            t.block("ink", (s * 103, 113, 286), (2, 75, 2))
            t.block("ink", (s * 52, 76, 286), (104, 2, 2))
            for y0 in (80, 141):
                t.block("silver", (s * 101, y0, 288), (12, 4, 3))
            for z0 in (-75, 0, 75):
                t.block("silver", (s * 183, 43, z0), (5, 3, 8))
            for z0 in (-236, -184, -144, 144, 184, 236):
                h = 33 + sqrt(119**2 - (abs(z0) - 210) ** 2) * 0.86
                t.rod("silver", (s * 185, h + 6, z0), (s * 188, h + 6, z0), 2, 8)
    if t.nitro:
        word(t, label, (0, 289.5, 252), (-1, 0, 0), (0, 18, 79), 42, "white")
        t.block("ink", (0, 295, 293), (335, 6, 3))
        # Rubber pass-through where the existing aerial exits the windshield.
        t.rod("ink", (-69.8, 281, -82.5), (-69.8, 289, -82.5), 6, 20)
    else:
        word(t, label, (0, 114, 288.5), (1, 0, 0), UP, 21, "ink")
        t.block("ink", (0, 91, 287), (46, 9, 5))
        t.block("silver", (0, 93, 290), (34, 3, 2))
        # Recessed rear roof stop strip.
        t.block("ink", (0, 230, 242), (85, 10, 6))
        t.block("red", (0, 230, 246), (74, 5, 2))


def build():
    if not bpy.app.background:
        raise RuntimeError("Run Blender in background mode")
    for nitro, target in enumerate(["mt8-bisonte/sierra_74.glb", "monster-car-2/manta_09.glb"]):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        tool = Tool(nitro)
        for s in SIDES:
            lower(tool, s)
            greenhouse(tool, s)
            (manta if nitro else sierra)(tool, s)
        details(tool)
        tool.finish()
        with tempfile.TemporaryDirectory() as scratch:
            path = Path(scratch) / Path(target).name
            bpy.ops.export_scene.gltf(
                filepath=str(path), export_format="GLB", export_apply=True, export_animations=False
            )
            payload = path.read_bytes()
            if "--check" in sys.argv:
                if (ROOT / target).read_bytes() != payload:
                    raise RuntimeError("Stale shell " + target)
            else:
                (ROOT / target).write_bytes(payload)
            print(target, len(payload), "bytes")


if __name__ == "__main__":
    build()
