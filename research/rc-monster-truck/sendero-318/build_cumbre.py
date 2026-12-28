"""Cumbre 318 clip-on pickup. Run with Blender 5.2.2 in background mode.

Chassis space in mm, right/up/aft. See ../README.md for the reference photos.
The installed Sendero's axle centres are (+/-106, -20, +/-159) with 58 mm
tires (radius), 26 mm bump, 21 degrees lock and tower tops at 82.7 mm.
The shell and accessory dimensions are design estimates.
"""

import sys
import tempfile
from math import asin, cos, radians, sin, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from build_shells import SIDES, word
from check_bisonte_clearance import SEGMENTS, mesh_tree, tyre_envelope

OUTPUT = HERE.parents[2] / "app/assets/vehicles/sendero-318/cumbre_318.glb"
UP, BACK, FRONT = (0, 1, 0), (0, 0, 1), (0, 0, -1)
# sRGB pigment, metalness, roughness. Lamp slots are driven from the bumper circuit.
FINISHES = {
    "Enamel": ("ff6819", 0.22, 0.24),
    "Ivory": ("fff1cb", 0.06, 0.28),
    "Navy": ("12314a", 0.24, 0.28),
    "Ochre": ("ffbf32", 0.14, 0.33),
    "Red": ("d92625", 0.15, 0.32),
    "Glass": ("233e50", 0.36, 0.135),
    "Rubber": ("10151b", 0.02, 0.55),
    "Moulding": ("272f39", 0.10, 0.44),
    "Steel": ("475361", 0.60, 0.32),
    "Alloy": ("d6dce0", 0.78, 0.23),
    "Light_Head": ("fffbdf", 0.15, 0.15),
    "Light_Tail": ("fa2023", 0.14, 0.17),
    "Light_Backup": ("d6eeff", 0.14, 0.17),
    "Amber": ("ff820e", 0.16, 0.19),
}


class Shell:
    """Keep each moulding closed, then batch into one Body with shared paint slots."""

    def __init__(self):
        self.mesh = bmesh.new()
        self.slots = list(FINISHES)

    def loft(self, mat, rows, bevel=0):
        bm = bmesh.new()
        rings = [[bm.verts.new(v) for v in row] for row in rows]
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        for a, b in zip(rings, rings[1:]):
            for i in range(len(a)):
                bm.faces.new((a[i - 1], a[i], b[i], b[i - 1]))
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if bevel:
            steps = 3 if bevel >= 2 else 2 if bevel >= 1 else 1
            bmesh.ops.bevel(bm, geom=list(bm.edges), affect="EDGES", profile=0.5,
                            offset=bevel, segments=steps, clamp_overlap=True)
        assert all(e.is_manifold for e in bm.edges) and bm.calc_volume(signed=True) > 0, mat
        verts = {v: self.mesh.verts.new(v.co) for v in bm.verts}
        for f in bm.faces:
            self.mesh.faces.new([verts[v] for v in f.verts]).material_index = self.slots.index(mat)
        bm.free()

    def plate(self, mat, outline, delta, bevel=0):
        self.loft(mat, [outline, [Vector(p) + Vector(delta) for p in outline]], bevel)

    def box(self, mat, center, size, bevel=0):
        x, y, z = center
        w, h, d = size
        self.plate(mat, [(x + a * w / 2, y + b * h / 2, z - d / 2)
                         for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1))], (0, 0, d), bevel)

    def rod(self, mat, start, end, radius, steps=10):
        a, b = Vector(start), Vector(end)
        n = (b - a).normalized()
        u = n.orthogonal().normalized() * radius
        v = n.cross(u)
        self.plate(mat, [a + u * cos(i * tau / steps) + v * sin(i * tau / steps)
                         for i in range(steps)], b - a)

    def tube(self, mat, points, radius, steps=10):
        # Mitred joints with a continuous highlight through each bend.
        points = list(map(Vector, points))
        axes = [(b - a).normalized() for a, b in zip(points, points[1:])]
        u = axes[0].orthogonal().normalized()
        rows = []
        for i, p in enumerate(points):
            n = (axes[max(i - 1, 0)] + axes[min(i, len(axes) - 1)]).normalized()
            v = n.cross(u).normalized()
            u = v.cross(n)
            rows.append([p + radius * (u * cos(j * tau / steps) + v * sin(j * tau / steps))
                         for j in range(steps)])
        self.loft(mat, rows)

    def face(self, mat, points, out):
        # Graphics are single-sided films in the panel's own coordinate frame.
        face = self.mesh.faces.new([self.mesh.verts.new(p) for p in points])
        face.normal_update()
        if face.normal.dot(Vector(out)) < 0:
            face.normal_flip()
        face.material_index = self.slots.index(mat)

    def finish(self):
        bm = self.mesh
        bm.normal_update()
        for edge in bm.edges:
            edge.smooth = edge.is_manifold and edge.calc_face_angle() < radians(47)
        for face in bm.faces:
            face.smooth = True
        bm.transform(Matrix.Rotation(radians(90), 4, "X"))
        bmesh.ops.scale(bm, vec=(0.001,) * 3, verts=list(bm.verts))
        mesh = bpy.data.meshes.new("Body")
        bm.to_mesh(mesh)
        bm.free()
        assert not mesh.validate(verbose=True)
        for slot, (rgb, metal, rough) in FINISHES.items():
            mat = bpy.data.materials.new("Cumbre_" + slot)
            mat.use_backface_culling = True
            shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            color = [((c / 255 + 0.055) / 1.055) ** 2.4 for c in bytes.fromhex(rgb)]
            shader.inputs["Base Color"].default_value = (*color, 1)
            shader.inputs["Metallic"].default_value = metal
            shader.inputs["Roughness"].default_value = rough
            mesh.materials.append(mat)
        obj = bpy.data.objects.new("Body", mesh)
        bpy.context.collection.objects.link(obj)
        normals = obj.modifiers.new("Panel highlights", "WEIGHTED_NORMAL")
        normals.keep_sharp = True


def flank(t, s):
    # Elliptic trim lines leave the tread exposed through bump and full lock.
    # Front cutout is longer because the kingpin is 20 mm inboard of the hub.
    def arch(z, width, extra, start, end):
        return [(z + (width + extra) * sin(a), 8 + (61 + extra) * cos(a))
                for a in [radians(start + i * (end - start) / 24) for i in range(25)]]

    cuts = [(-159, 77, -59, 88), (159, 66, -88, 88)]
    front, rear = [arch(z, w, 0, start, end) for z, w, start, end in cuts]
    side = front + rear + [(225, 94), (-225, 94)]
    t.plate("Enamel", [(s * 86, y, z) for z, y in side], (s * 6, 0, 0), 1.4)
    for z, w, start, end in cuts:
        # A radiused return lip, black gasket, bolt-on flares and socket heads.
        section = [(87, 1), (98, 0), (102, 1), (104, 3), (104, 6), (101, 8), (91, 9), (87, 7)]
        rows = [[(s * x, y, p) for p, y in arch(z, w, offset, start, end)] for x, offset in section]
        t.loft("Moulding", list(zip(*rows)))
        for i in (1, 5, 9, 13, 17, 21, 23):
            p, y = arch(z, w, 4.5, start, end)[i]
            t.rod("Alloy", (103 * s, y, p), (104.7 * s, y, p), 1.35, 8)
            t.rod("Rubber", (104.6 * s, y, p), (104.85 * s, y, p), 0.72, 6)
    t.box("Moulding", (s * 91, 12, 5), (9, 8, 171), 1.6)
    t.tube("Steel", [(s * x, 8, z) for x, z in [(77, -75), (98, -72), (104, -63),
                                               (104, 70), (98, 79), (77, 84)]], 3)
    for z in (-55, 0, 55):
        t.rod("Steel", (s * 77, 8, z), (s * 104, 8, z), 2.3)
    t.box("Moulding", (s * 99, 10, 0), (11, 2, 106), 0.8)
    for z in range(-48, 50, 6):
        t.box("Steel", (s * 99, 11, z), (7, 1.3, 2))

    # Long lower stripe kicks up towards the rear bed rail.
    def vinyl(mat, outline, height=0.22):
        t.face(mat, [(s * (92 + height), y, z) for z, y in outline], (s, 0, 0))

    def band(v):
        return [(-80, 20 + v), (13, 20 + v), (78, 74 + v), (104, 74 + v),
                (135, 79 + v * 0.68), (219, 79 + v * 0.68)]

    for y, h, mat in [(0, 5, "Ochre"), (5, 4, "Red"), (9, 7, "Navy"), (16, 2, "Ivory")]:
        vinyl(mat, band(y) + band(y + h)[::-1])
    for y, h, mat in [(81, 5, "Navy"), (86, 2, "Ivory")]:
        vinyl(mat, [(-217, y), (-118, y), (-118 + h, y + h), (-217, y + h)])
    for z, mat in [(-113, "Navy"), (-105, "Red"), (-97, "Ochre")]:
        vinyl(mat, [(z, 81), (z + 5, 81), (z + 12, 88), (z + 7, 88)])
    # Competition roundel with clear, handed door numbers.
    x = s * 92
    for r, dx, mat in [(29, 0.45, "Navy"), (27.4, 0.68, "Ivory"), (25.8, 0.9, "Navy")]:
        vinyl(mat, [(-17 + r * cos(i * tau / 40), 58 + r * sin(i * tau / 40)) for i in range(40)], dx)
    word(t, "318", (s * 93.2, 58, -17), (0, 0, -s), UP, 19, "Ivory")
    for y in (42, 72):
        vinyl("Ochre", [(-27, y), (-7, y), (-7, y + 1.5), (-27, y + 1.5)], 1.2)
    seam = [(-79, 91), (-74, 21), (-70, 18), (54, 18), (58, 21), (58, 92)]
    t.tube("Rubber", [(x, y, z) for z, y in seam], 0.75, 6)
    t.box("Rubber", (x, 50, 64), (1.3, 84, 1.4))
    t.box("Rubber", (x, 82, 39), (2, 6, 18), 0.8)
    t.box("Alloy", (s * 94, 83, 39), (3, 3, 16), 1)
    t.rod("Alloy", (x, 75, 44), (s * 93.5, 75, 44), 1.6)
    for y in (45, 78):
        z = -74 - (y - 21) / 14
        t.box("Moulding", (x, y, z), (3, 6, 12), 1)
        t.rod("Steel", (s * 94, y - 4, z), (s * 94, y + 4, z), 1.5)
        for dz in (-4, 4):
            t.rod("Alloy", (s * 93, y, z + dz), (s * 94, y, z + dz), 0.85, 6)
    if s < 0:
        t.rod("Rubber", (x, 49, 82), (x - 1.4, 49, 82), 8.5, 20)
        t.rod("Steel", (x - 1, 49, 82), (x - 2, 49, 82), 6.6, 16)
        t.box("Moulding", (x - 2, 49, 82), (2.5, 3, 10), 0.8)
    t.box("Moulding", (x, 72, -212), (2.3, 6, 13), 1)
    t.box("Amber", (s * 93.6, 72, -212), (1.5, 4, 11), 0.6)


def cab(t):
    def belt(y, w, front, rear, radius):
        return [(x, y, z) for x, z in [(-w + radius, front), (w - radius, front), (w, front + radius),
                (w, rear - radius), (w - radius, rear), (-w + radius, rear),
                (-w, rear - radius), (-w, front + radius)]]

    t.loft("Enamel", [belt(90, 92, -95, 64, 6), belt(164, 81, -54, 58, 6)], 2.6)
    t.loft("Ivory", [belt(161, 83, -59, 60, 8), belt(165, 83, -59, 60, 8),
                     belt(169, 77, -54, 56, 9), belt(171, 61, -41, 44, 9)], 1.35)
    for x in (-53, -36, 36, 53):
        t.box("Ivory", (x, 171, 4), (4, 2.4, 75), 1.1)
    for s in SIDES:
        # Project the quarter light, window gasket and mirror onto the tapered cab.
        def side(y):
            return s * (92 - 11 * (y - 90) / 74)

        for inset, offset, mat in [(0, 0.9, "Rubber"), (2.7, 1.4, "Glass")]:
            outline = [(-80 + inset * 1.6, 100 + inset), (-50 + inset * 0.6, 156 - inset),
                       (41 - inset, 156 - inset), (46 - inset, 152 - inset),
                       (50 - inset, 103 + inset), (46 - inset, 100 + inset)]
            t.plate(mat, [(side(y), y, z) for z, y in outline], (s * offset, 0, 0), 0.35)
        t.rod("Rubber", (side(101) + s, 101, 20), (side(156) + s, 156, 18), 1.9)
        t.rod("Rubber", (side(101) + s, 101, -48), (side(156) + s, 156, -35), 1.1)
        t.box("Rubber", (s * 91, 99, -68), (6, 14, 12), 2)
        t.tube("Moulding", [(s * 92, 98, -68), (s * 103, 99, -68), (s * 109, 109, -67)], 2.7)
        t.box("Moulding", (s * 110, 115, -67), (20, 17, 8), 3)
        t.box("Alloy", (s * 110, 115, -63.2), (16, 13, 1.5), 0.7)
        t.rod("Moulding", (s * 82, 162, -50), (s * 82, 162, 51), 1.45)

    def screen(x, y, offset=0):
        return (x, y, -95 + (y - 90) * 41 / 74 - offset)

    for inset, depth, mat in [(0, 1.1, "Rubber"), (3, 1.6, "Glass")]:
        outline = [(-79 + inset, 100 + inset), (79 - inset, 100 + inset),
                   (71 - inset, 157 - inset), (-71 + inset, 157 - inset)]
        t.plate(mat, [screen(x, y) for x, y in outline], (0, 0, -depth), 0.45)
        t.plate(mat, [(x * 0.9, y, 64 - (y - 90) * 6 / 74) for x, y in outline], (0, 0, depth), 0.45)
    for s in SIDES:
        x = s * 35
        t.rod("Moulding", screen(x + 18, 100), screen(x + 18, 100, 4), 2.3)
        t.rod("Steel", screen(x + 18, 100, 3), screen(x - 5, 111, 3), 1)
        t.rod("Rubber", screen(x - 30, 115, 3), screen(x + 18, 107.3, 3), 1.35)
        t.rod("Rubber", (s * 29, 101, 64), (s * 29, 156, 59), 1.6)
    t.face("Navy", [screen(x, y, 2) for x, y in [(-69, 154), (69, 154), (71, 144), (-71, 144)]], FRONT)
    word(t, "SENDERO", screen(0, 149, 2.45), (-1, 0, 0), (0, 74, 41), 8, "Ivory")

    # Finned auxiliary LED bar on the leading roof edge.
    for s in SIDES:
        t.box("Steel", (s * 62, 170, -48), (7, 16, 18), 1)
        t.rod("Alloy", (s * 65, 176, -51), (s * 67, 176, -51), 2.4, 6)
    t.box("Moulding", (0, 176, -51), (122, 11, 12), 2)
    for i in range(-7, 8):
        t.box("Steel", (i * 7.7, 176, -57), (7, 7.5, 1.5))
        t.rod("Light_Head", (i * 7.7, 176, -57.5), (i * 7.7, 176, -58.3), 2.5, 8)
    for i in range(-11, 12):
        t.box("Rubber", (i * 5, 176, -45), (1.6, 9, 3))

    # High intake on the passenger A-pillar. The bracket ends in the roof gutter.
    t.box("Rubber", (92, 91, -102), (8, 11, 20), 2)
    t.tube("Moulding", [(91, 92, -102), (98, 93, -102), (99, 99, -96), (98, 105, -87),
                        (88, 157, -59), (88, 171, -59)], 5.4, 16)
    t.rod("Steel", (83, 160, -53), (89, 160, -60), 3)
    t.box("Moulding", (88, 174, -62), (14, 13, 19), 3)
    t.box("Rubber", (88, 174, -71.5), (11, 9, 1.5), 0.6)
    for y in range(171, 179, 2):
        t.box("Steel", (88, y, -72.4), (10, 1, 0.8))


def clip(t, x, y, z):
    """Body post with a rubber washer and a bent spring-wire R clip."""
    t.rod("Rubber", (x, y - 9, z), (x, y + 1.3, z), 6, 20)
    t.rod("Steel", (x, y, z), (x, y + 2, z), 4.9, 20)
    t.rod("Moulding", (x, y, z), (x, y + 6, z), 2.7, 12)
    path = [(11, 0), (-8, 0), (-10, 1.4), (-10.6, 4), (-9, 6.2), (-6, 6.2),
            (-2, 3), (1, 3.4), (3, 4.7), (7, 3), (10, 3)]
    t.tube("Alloy", [(x + u, y + 3.5, z + v) for u, v in path], 0.65, 8)


def nose(t):
    # Raised centre pressing and two banks of recessed cooling louvres.
    t.box("Enamel", (0, 92, -155), (182, 10, 140), 3)
    t.loft("Enamel", [[(s * w, y, z) for s, y in [(-1, 95), (1, 95), (1, h), (-1, h)]]
                      for z, w, h in [(-220, 41, 97), (-195, 45, 101), (-97, 56, 103)]], 0.8)
    for s in SIDES:
        t.box("Navy", (s * 65, 97.1, -132), (13, 1, 51), 0.4)
        for i in range(7):
            t.box("Steel", (s * 65, 98, -112 - 6.5 * i), (12, 1.8, 2.9), 0.7)
        t.rod("Navy", (s * 79, 97, -217), (s * 79, 97, -96), 0.8)
        t.rod("Moulding", (s * 39, 50, -173), (s * 39, 100, -173), 3)
        clip(t, s * 39, 101.6, -173)
    t.face("Navy", [(x, 101.3 + (z + 195) / 49, z)
                    for x, z in [(-30, -191), (30, -191), (37, -105), (-37, -105)]], UP)
    word(t, "318", (0, 102.6, -155), (-1, 0, 0), (0, 1, 49), 24, "Ivory")
    for z, mat in [(-184, "Ochre"), (-179, "Red")]:
        t.face(mat, [(x, 101.6 + (p + 195) / 49, p)
                     for x, p in [(-29, z), (29, z), (29, z + 4), (-29, z + 4)]], UP)
    # Mountain insignia, upright when seen over the front grille.
    t.face("Ivory", [(x, 101.6 + (z + 195) / 49, z) for x, z in
                     [(-31, -138), (-17, -122), (-12, -127), (1, -110), (16, -128),
                      (20, -124), (32, -138), (17, -132), (1, -126), (-8, -136), (-17, -131)]], UP)

    # Stepped fascia, slatted radiator and inset projector buckets.
    t.box("Enamel", (0, 69, -221), (180, 50, 9), 3)
    t.box("Alloy", (0, 73, -225), (174, 39, 4), 1.9)
    t.box("Rubber", (0, 73, -227), (170, 35, 3), 1.4)
    for y in range(60, 89, 5):
        t.box("Steel", (0, y, -229), (94, 1.8, 3), 0.65)
    for x in range(-44, 45, 11):
        t.box("Moulding", (x, 73, -229), (2, 31, 1.8))
    t.box("Rubber", (0, 74, -231), (68, 14, 2), 0.8)
    word(t, "SENDERO", (0, 74, -232.3), (-1, 0, 0), UP, 9.6, "Ivory")
    for s in SIDES:
        x = s * 63
        for r, z, mat in [(15.5, -230, "Moulding"), (13.7, -231, "Alloy"), (12.4, -231.6, "Rubber"),
                          (11.2, -232.1, "Light_Head"), (9.5, -232.5, "Steel"), (7.2, -233, "Glass"),
                          (5.5, -233.6, "Light_Head")]:
            t.rod(mat, (x, 74, z + 2.5), (x, 74, z), r, 28)
        t.box("Amber", (s * 81, 73, -229), (5, 23, 3.5), 1)
        for y in range(64, 85, 5):
            t.box("Ochre", (s * 81, y, -230.8), (4.8, 0.7, 0.8))
        for y in (59, 87):
            t.rod("Alloy", (s * 49, y, -228), (s * 49, y, -229.4), 1.1, 6)
    # A tucked bumper, recovery eyes, roller fairlead and folded aluminium skid.
    t.box("Moulding", (0, 42, -225), (146, 17, 17), 3)
    t.box("Steel", (0, 42, -234), (55, 13, 4), 1.8)
    t.box("Rubber", (0, 42, -236), (42, 6, 2), 0.9)
    t.rod("Alloy", (-19, 42, -237), (19, 42, -237), 1.8)
    t.plate("Steel", [(-40, 36, -230), (40, 36, -230), (30, 23, -204), (-30, 23, -204)],
            (0, 2, 0))
    for x in (-28, -14, 0, 14, 28):
        t.rod("Moulding", (x, 34, -226), (x, 26, -210), 1.6)
    t.tube("Moulding", [(-47, 47, -232), (-35, 61, -235), (-30, 63, -235),
                        (30, 63, -235), (35, 61, -235), (47, 47, -232)], 2.3)
    for s in SIDES:
        t.box("Steel", (s * 29, 43, -205), (9, 10, 31), 1)
        x = s * 48
        t.box("Steel", (x, 43, -235), (10, 10, 9), 1.5)
        t.rod("Alloy", (x - 8, 43, -239), (x + 8, 43, -239), 2)
        t.tube("Red", [(x + u, y, -239) for u, y in [(-5, 44), (-6, 35), (-4, 31),
                                                      (0, 30), (4, 31), (6, 35), (5, 44)]], 2)


def bed(t):
    t.box("Enamel", (0, 66, 222), (181, 56, 7), 3)
    t.box("Moulding", (0, 85, 141), (176, 4, 157), 1.4)
    for i in range(-8, 9):
        t.box("Steel", (i * 9, 87, 141), (3, 1.8, 151), 0.7)
    t.box("Navy", (0, 66, 225.5), (142, 34, 2), 0.9)
    word(t, "SENDERO", (0, 64, 226.8), (1, 0, 0), UP, 15, "Ivory")
    t.box("Rubber", (0, 83, 226.5), (27, 7, 2.5), 1)
    t.box("Alloy", (0, 84, 228), (21, 3, 2), 0.8)
    t.box("Moulding", (0, 38, 223), (151, 13, 16), 3)
    t.box("Rubber", (0, 94, 222), (179, 3, 8), 1)
    for s in SIDES:
        x = s * 81
        t.box("Rubber", (x, 65, 225), (16, 44, 5), 2)
        for mat, y, height in [("Light_Tail", 60, 13), ("Amber", 80, 9), ("Light_Backup", 71, 6)]:
            t.box(mat, (x, y, 228), (12, height, 3), 1)
        t.rod("Alloy", (x, 49, 227), (x, 49, 228.5), 1.5, 6)
        t.box("Steel", (s * 33, 42, 208), (10, 8, 24), 1)
        t.box("Rubber", (s * 89, 94, 142), (8, 3, 155), 1)
        t.box("Steel", (s * 50, 48, 226), (17, 5, 4), 1.2)
        t.rod("Moulding", (s * 39, 48, 180), (s * 39, 92, 180), 3)
        t.box("Rubber", (s * 39, 89, 180), (15, 4, 15), 1)
        clip(t, s * 39, 91, 180)

    # Bed cage with padded crossbar and rearward braces seated on bolted feet.
    t.tube("Moulding", [(-79, 86, 76), (-75, 149, 78), (-72, 155, 78), (-66, 158, 78),
                        (66, 158, 78), (72, 155, 78), (75, 149, 78), (79, 86, 76)], 4.6, 12)
    t.rod("Rubber", (-39, 158, 78), (39, 158, 78), 5.6, 12)
    for s in SIDES:
        t.tube("Moulding", [(s * 74, 147, 78), (s * 74, 147, 91), (s * 75, 142, 103),
                            (s * 79, 92, 191), (s * 79, 87, 192)], 3.7, 12)
        t.rod("Moulding", (s * 78, 88, 113), (s * 75, 130, 124), 2.7)
        for z in (76, 192):
            t.box("Steel", (s * 78, 89, z), (14, 4, 19), 1)
            for end in SIDES:
                t.rod("Alloy", (s * 78, 90, z + 7 * end), (s * 78, 92, z + 7 * end), 1.7, 6)
        t.rod("Ochre", (s * 30, 158, 78), (s * 35, 158, 78), 5.8, 12)
    t.box("Moulding", (0, 150, 78), (44, 8, 7), 2)
    t.box("Light_Tail", (0, 150, 81.5), (39, 4, 2), 0.9)

    # Ribbed equipment case, two over-centre latches and a strapped fuel can.
    t.box("Steel", (-24, 99, 99), (86, 24, 50), 3)
    t.box("Rubber", (-24, 111, 99), (88, 3, 52), 1.3)
    t.box("Moulding", (-24, 116, 99), (88, 9, 52), 3)
    for x in range(-58, 15, 12):
        t.box("Steel", (x, 120, 99), (4, 3, 42), 1)
    for x in (-52, 4):
        t.box("Alloy", (x, 109, 125), (9, 12, 3), 1)
        t.box("Rubber", (x, 112, 127), (6, 7, 2), 0.8)
    t.box("Red", (44, 107, 89), (38, 41, 21), 3.5)
    t.tube("Red", [(33, 126, 89), (34, 133, 89), (49, 133, 89), (49, 126, 89)], 2)
    t.rod("Rubber", (57, 126, 89), (57, 132, 89), 4, 12)
    for s in SIDES:
        t.rod("Red", (44 - s * 13, 95, 99), (44 + s * 13, 121, 99), 2.1)
    t.box("Moulding", (44, 105, 101), (41, 6, 3), 1)
    for x in (25, 63):
        t.box("Moulding", (x, 105, 90), (3, 6, 23), 0.8)
        t.box("Steel", (x, 96, 80), (4, 20, 4), 0.9)
    t.box("Alloy", (45, 105, 103), (7, 6, 2), 0.6)
    # Twin toothed recovery boards along the tailgate with rubber hold-downs.
    for z in (144, 163):
        t.box("Ochre", (0, 90.5, z), (126, 6, 17), 2.5)
        for x in range(-56, 57, 7):
            t.box("Enamel", (x, 94, z), (3.2, 2.8, 13))
        for x in (-45, 45):
            t.box("Rubber", (x, 95, z), (6, 5, 17), 1)
            for s in SIDES:
                t.box("Rubber", (x, 91, z + 8 * s), (6, 10, 2), 0.8)
            t.rod("Alloy", (x, 97, z), (x, 99, z), 1.8, 6)
    # Flexible antenna with a spring base and a high-visibility tip.
    t.rod("Steel", (-84, 91, 210), (-84, 101, 210), 4, 12)
    t.rod("Rubber", (-84, 99, 210), (-84, 116, 210), 2.3)
    for y in range(102, 116, 3):
        t.rod("Steel", (-84, y, 210), (-84, y + 1.3, 210), 2.9)
    t.rod("Moulding", (-84, 115, 210), (-84, 190, 218), 0.95, 8)
    t.rod("Enamel", (-84, 188, 217.8), (-84, 195, 218.5), 1.6, 8)


def check_fit():
    """Sweep the same rolling tyre envelope as the Bisonte check against the shipped mesh."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for path in (OUTPUT, OUTPUT.with_name("sendero_318.glb")):
        bpy.ops.import_scene.gltf(filepath=str(path))
    objects = bpy.data.objects
    body = objects["Body"]
    assert body.matrix_world == Matrix.Identity(4)
    assert 0.46 < body.dimensions.y < 0.49 and body.dimensions.x < 0.26
    tree = mesh_tree(body, body.matrix_world)
    n = SEGMENTS
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces.extend([list(range(n)), list(range(n, 2 * n))])
    checked = 0
    travel = (-10, 0, 10, 19, 26)
    for corner in ("FL", "FR", "RL", "RR"):
        front = corner.startswith("F")
        wheel = objects[corner + "_WheelMesh"]
        tire = list(map(Vector, tyre_envelope(wheel)))
        pivot = objects[corner + "_Knuckle"].location if front else wheel.location
        axle = objects[corner[0] + "_Axle"].location
        # Mirror sendero_318_model.gd::_axle in Blender's right/forward/up frame.
        for left in travel:
            for right in travel:
                center = axle + Vector((0, 0, (right + left) / 2000))
                roll = Matrix.Rotation(-asin((right - left) / 212), 4, "Y")
                hub = Matrix.Translation(center) @ roll @ Matrix.Translation(pivot - axle)
                for angle in range(-21, 22, 3) if front else (0,):
                    steer = Matrix.Rotation(radians(angle), 4, "Z")
                    pose = hub @ steer @ Matrix.Translation(wheel.location - pivot)
                    envelope = BVHTree.FromPolygons([pose @ v for v in tire], faces)
                    if tree.overlap(envelope):
                        raise ValueError(f"{corner} contact at {left}/{right} mm and {angle} degrees")
                    checked += 1
    print(f"Cumbre: {len(body.data.polygons)} triangles, {checked} padded tyre poses clear")


def build():
    if not bpy.app.background:
        raise RuntimeError("Run in a separate Blender background session")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    t = Shell()
    for s in SIDES:
        flank(t, s)
    cab(t)
    nose(t)
    bed(t)
    t.finish()
    with tempfile.TemporaryDirectory() as scratch:
        path = Path(scratch) / OUTPUT.name
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_apply=True,
                                  export_animations=False)
        payload = path.read_bytes()
        if "--check" in sys.argv:
            if OUTPUT.read_bytes() != payload:
                raise RuntimeError(f"Stale shell {OUTPUT}")
            check_fit()
        else:
            OUTPUT.write_bytes(payload)
        print(OUTPUT.name, len(payload), "bytes")


if __name__ == "__main__":
    build()
