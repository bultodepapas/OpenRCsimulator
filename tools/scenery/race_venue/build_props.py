"""Build the club race ground's props (app/assets/scenery/race_venue/*.glb) in Blender.

    blender --background --factory-startup --python build_props.py -- --out DIR [--preview]

Original OpenRC geometry (MIT). Local frame: X right, +Y forward (the heading), Z up, metres, origin on the ground.
The exporter turns +Y into Godot's -Z. Each prop is one mesh. Material NAMES are the contract with
app/render/race_venue_view.gd, which installs the shared game materials; the colours here are for previews only.
Ambient occlusion is baked into the vertex colour. The solid boxes in app/scenery/race_venue.gd follow these sizes.
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

COLORS = {
    "ALU": (0.62, 0.64, 0.66, 1), "BLACK": (0.03, 0.03, 0.035, 1), "WHITE": (0.85, 0.86, 0.88, 1),
    "FABRIC_A": (0.84, 0.03, 0.23, 1), "FABRIC_B": (0.02, 0.10, 0.90, 1), "FABRIC_DARK": (0.03, 0.035, 0.05, 1),
    "LED": (0.4, 0.9, 1, 1), "LAMP": (1, 0.95, 0.85, 1), "SCREEN": (0.1, 0.2, 0.3, 1), "BANNER": (0.1, 0.1, 0.12, 1),
    "GLOW_A": (0.9, 0.2, 0.5, 1), "GLOW_B": (0.2, 0.4, 0.95, 1), "NET": (0.05, 0.06, 0.06, 1),
    "ORANGE": (0.9, 0.2, 0.02, 1), "WOOD": (0.4, 0.27, 0.15, 1), "RUBBER": (0.02, 0.02, 0.02, 1),
}


class Prop:
    def __init__(self, name):
        self.name, self.verts, self.faces, self.uvs, self.mats, self.smooth = name, [], [], [], [], []
        self.slots = []

    def _slot(self, material):
        if material not in self.slots:
            self.slots.append(material)
        return self.slots.index(material)

    def add(self, verts, faces, material, uvs=None, smooth=False):
        base, slot = len(self.verts), self._slot(material)
        self.verts += [tuple(v) for v in verts]
        for i, face in enumerate(faces):
            self.faces.append([base + v for v in face])
            self.uvs.append(uvs[i] if uvs else [(0, 0)] * len(face))
            self.mats.append(slot)
            self.smooth.append(smooth)

    def box(self, center, size, material, rot=None, bevel=0.0):
        """A box; `bevel` cuts the vertical edges so large faces do not meet at a razor edge."""
        x, y, z = (s / 2 for s in size)
        b = min(bevel, x * 0.9, y * 0.9)
        ring = [(-x, -y), (x, -y), (x, y), (-x, y)] if b <= 0 else [
            (-x + b, -y), (x - b, -y), (x, -y + b), (x, y - b), (x - b, y), (-x + b, y), (-x, y - b), (-x, -y + b)]
        n = len(ring)
        pts = [Vector((px, py, -z)) for px, py in ring] + [Vector((px, py, z)) for px, py in ring]
        m = rot or Matrix.Identity(3)
        pts = [m @ p + Vector(center) for p in pts]
        faces = [list(range(n - 1, -1, -1)), list(range(n, 2 * n))]
        faces += [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
        self.add(pts, faces, material)

    def tube(self, a, b, radius, material, sides=8, radius_b=None, caps=True):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        side = axis.orthogonal().normalized()
        up = axis.cross(side)
        rb = radius if radius_b is None else radius_b
        pts, faces, uvs = [], [], []
        length = (b - a).length
        for k in range(sides):
            t = math.tau * k / sides
            d = side * math.cos(t) + up * math.sin(t)
            pts += [a + d * radius, b + d * rb]
        for k in range(sides):
            j = (k + 1) % sides
            faces.append([2 * k, 2 * j, 2 * j + 1, 2 * k + 1])
            uvs.append([(k / sides, 0), ((k + 1) / sides, 0), ((k + 1) / sides, length), (k / sides, length)])
        self.add(pts, faces, material, uvs, smooth=True)
        if caps:
            self.add(pts[0::2], [list(range(sides))[::-1]], material)
            self.add(pts[1::2], [list(range(sides))], material)

    def quad(self, corners, material, uv=((0, 0), (1, 0), (1, 1), (0, 1)), double=False):
        corners = [Vector(c) for c in corners]
        self.add(corners, [[0, 1, 2, 3]], material, [list(uv)])
        if double:
            # The back face stands 4 mm behind the front, so neither shades nor z-fights the other.
            back = (corners[1] - corners[0]).cross(corners[3] - corners[0]).normalized() * -0.004
            self.add([c + back for c in corners[::-1]], [[0, 1, 2, 3]], material, [list(uv)[::-1]])

    def truss(self, a, b, up, section=0.34, bay=0.40, lod=1.0):
        """Square aluminium stage truss: four 50 mm chords and zigzag 20 mm lacing on every face."""
        a, b, up = Vector(a), Vector(b), Vector(up).normalized()
        axis = (b - a).normalized()
        side = axis.cross(up).normalized()
        h = section / 2 - 0.025
        corner = [side * h + up * h, side * -h + up * h, side * -h + up * -h, side * h + up * -h]
        for c in corner:
            self.tube(a + c, b + c, 0.025, "ALU", 8)
        n = max(2, round((b - a).length / bay))
        for f in range(4):
            c0, c1 = corner[f], corner[(f + 1) % 4]
            for i in range(n):
                p, q = a.lerp(b, i / n), a.lerp(b, (i + 1) / n)
                self.tube(p + (c0 if i % 2 else c1), q + (c1 if i % 2 else c0), 0.010, "ALU", 5, caps=False)
        for end in (a, b):
            for f in range(4):
                self.tube(end + corner[f], end + corner[(f + 1) % 4], 0.016, "ALU", 6, caps=False)

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for name in self.slots:
            mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes["Principled BSDF"]
            bsdf.inputs["Base Color"].default_value = COLORS[name]
            bsdf.inputs["Roughness"].default_value = 0.35 if name == "ALU" else 0.7
            bsdf.inputs["Metallic"].default_value = 0.9 if name == "ALU" else 0.0
            mesh.materials.append(mat)
        uv = mesh.uv_layers.new(name="UVMap")
        for poly, slot, uvs, smooth in zip(mesh.polygons, self.mats, self.uvs, self.smooth):
            poly.material_index, poly.use_smooth = slot, smooth
            for loop, value in zip(poly.loop_indices, uvs):
                uv.data[loop].uv = value
        mesh.validate()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def start_arch():
    p = Prop("start_arch")
    x, top = 3.35, 5.05
    for s in (-1, 1):
        p.truss((s * x, 0, 0.06), (s * x, 0, top - 0.17), (0, 1, 0))
        p.box((s * x, 0, 0.03), (0.95, 0.95, 0.06), "BLACK", bevel=0.05)
        for bx, by in ((-0.34, -0.34), (0.34, -0.34), (0.34, 0.34), (-0.34, 0.34)):
            p.box((s * x + bx, by, 0.13), (0.22, 0.22, 0.14), "RUBBER", bevel=0.03)
            p.tube((s * x + bx, by, 0.2), (s * x + bx * 0.45, by * 0.45, 1.0), 0.014, "ALU", 6)
        # LED tubes run up the inner faces, front and back.
        for y in (-0.19, 0.19):
            p.tube((s * (x - 0.13), y, 0.35), (s * (x - 0.13), y, top - 0.4), 0.018, "LED", 8)
        # A fabric sleeve covers the lower tower, where people pass.
        for y in (-1, 1):
            c = [(s * x - 0.18, y * 0.185, 0.45), (s * x + 0.18, y * 0.185, 0.45), (s * x + 0.18, y * 0.185, 2.3), (s * x - 0.18, y * 0.185, 2.3)]
            p.quad(c if y < 0 else c[::-1], "FABRIC_A" if s < 0 else "FABRIC_B", ((0, 0), (0.36, 0), (0.36, 1.85), (0, 1.85)))
    p.truss((-x - 0.17, 0, top), (x + 0.17, 0, top), (0, 0, 1))
    for y in (-0.19, 0.19):
        p.tube((-x + 0.15, y, top - 0.2), (x - 0.15, y, top - 0.2), 0.018, "LED", 8)
    # The title banner hangs from the beam; both faces read left to right.
    w, lo, hi = 2.75, 4.12, 4.80
    p.quad([(-w, -0.03, lo), (w, -0.03, lo), (w, -0.03, hi), (-w, -0.03, hi)], "BANNER")
    p.quad([(w, 0.03, lo), (-w, 0.03, lo), (-w, 0.03, hi), (w, 0.03, hi)], "BANNER")
    p.box((0, 0, hi), (2 * w, 0.075, 0.03), "ALU")
    p.box((0, 0, lo), (2 * w, 0.075, 0.03), "ALU")
    # Four profile lamps on the beam light the straight, two each way.
    for lx in (-1.9, 1.9):
        for s in (-1, 1):
            tilt = Matrix.Rotation(math.radians(-38 * s), 3, "X")
            c = Vector((lx, s * 0.33, top + 0.08))
            p.box(c, (0.34, 0.12, 0.26), "BLACK", tilt, 0.02)
            q = [tilt @ Vector(v) + c for v in ((-0.14, s * 0.064, -0.10), (0.14, s * 0.064, -0.10), (0.14, s * 0.064, 0.10), (-0.14, s * 0.064, 0.10))]
            p.quad(q if s < 0 else q[::-1], "LAMP")
            p.tube((lx - 0.19, s * 0.33, top + 0.08), (lx - 0.19, s * 0.15, top + 0.15), 0.012, "BLACK", 6)
            p.tube((lx + 0.19, s * 0.33, top + 0.08), (lx + 0.19, s * 0.15, top + 0.15), 0.012, "BLACK", 6)
    return p


def turn_pylon(glow):
    """An inflated, internally lit turn marker: a tapered twelve-gore cone on a weighted skirt."""
    p = Prop("turn_pylon_" + glow[-1].lower())
    sides, rows = 24, 14
    height = 2.5

    def radius(t):
        return 0.46 * (1 - t) ** 0.82 + 0.10 * math.sin(math.pi * min(t * 1.02, 1)) + 0.015
    verts, faces, uvs, mats = [], [], [], []
    for r in range(rows + 1):
        t = r / rows
        for k in range(sides):
            gore = 1 - 0.035 * (0.5 + 0.5 * math.cos(math.tau * k / sides * 12))
            rad = radius(t) * gore
            a = math.tau * k / sides
            verts.append((rad * math.cos(a), rad * math.sin(a), 0.08 + t * height))
    for r in range(rows):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append([r * sides + k, r * sides + j, (r + 1) * sides + j, (r + 1) * sides + k])
            uvs.append([(k / sides, r / rows), ((k + 1) / sides, r / rows), ((k + 1) / sides, (r + 1) / rows), (k / sides, (r + 1) / rows)])
    p.add(verts, faces, glow, uvs, True)
    p.add(verts[-sides:], [list(range(sides))], glow, [[(0, 1)] * sides])
    p.tube((0, 0, 0.0), (0, 0, 0.10), 0.52, "RUBBER", 24, 0.47)
    p.box((0.62, 0, 0.13), (0.24, 0.3, 0.26), "BLACK", bevel=0.03)  # blower
    p.tube((0.42, 0, 0.15), (0.55, 0, 0.15), 0.08, "BLACK", 10)
    for k in range(3):
        a = math.tau * (k + 0.5) / 3
        p.tube((0.5 * math.cos(a), 0.5 * math.sin(a), 0.9), (1.0 * math.cos(a), 1.0 * math.sin(a), 0.0), 0.004, "WHITE", 4, caps=False)
    return p


def race_tent():
    """A 3 x 3 m pop-up canopy with the timing desk: laptop, monitors, charger, receiver mast."""
    p = Prop("race_tent")
    h, eave, peak = 1.5, 2.1, 2.95
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box((sx * (h - 0.04), sy * (h - 0.04), eave / 2), (0.045, 0.045, eave), "ALU")
            p.box((sx * (h - 0.04), sy * (h - 0.04), 0.01), (0.16, 0.16, 0.02), "BLACK")
            p.box((sx * (h - 0.04), sy * (h + 0.10), 0.09), (0.34, 0.18, 0.18), "FABRIC_DARK", bevel=0.05)
    for sy in (-1, 1):
        for sx in (-1, 1):
            p.tube((0, sy * 1.45, 2.06), (sx * 1.45, sy * 1.45, 1.72), 0.011, "ALU", 5, caps=False)
            p.tube((0, sy * 1.45, 1.72), (sx * 1.45, sy * 1.45, 2.06), 0.011, "ALU", 5, caps=False)
    # Canopy: four sagging panels, subdivided so the light rolls across the fabric. Alternating colours.
    n = 8
    for q in range(4):
        rot = Matrix.Rotation(q * math.pi / 2, 3, "Z")
        verts, faces, uvs = [], [], []
        for i in range(n + 1):
            t = i / n
            half = (h + 0.05) * (1 - t)
            for j in range(n + 1):
                s = j / n * 2 - 1
                sag = -0.10 * math.sin(math.pi * t) * (1 - 0.5 * abs(s))
                verts.append(rot @ Vector((s * half, -half, eave + (peak - eave) * t ** 1.08 + sag)))
        for i in range(n):
            for j in range(n):
                a = i * (n + 1) + j
                faces.append([a, a + 1, a + n + 2, a + n + 1])
                uvs.append([(j / n, i / n), ((j + 1) / n, i / n), ((j + 1) / n, (i + 1) / n), (j / n, (i + 1) / n)])
        mat = "FABRIC_B" if q % 2 else "FABRIC_A"
        p.add(verts, faces, mat, uvs, True)
        p.add([v - Vector((0, 0, 0.012)) for v in verts], [f[::-1] for f in faces], "FABRIC_DARK", [u[::-1] for u in uvs], True)
        # Valance with a scalloped lower edge.
        m = 12
        for j in range(m):
            s0, s1 = (j / m * 2 - 1) * (h + 0.05), ((j + 1) / m * 2 - 1) * (h + 0.05)
            drop = 0.26 + 0.03 * (j % 2)
            c = [rot @ Vector(v) for v in ((s0, -h - 0.05, eave - drop + 0.24), (s1, -h - 0.05, eave - drop + 0.24), (s1, -h - 0.05, eave), (s0, -h - 0.05, eave))]
            p.quad(c, mat, ((0, 0), (0.25, 0), (0.25, 0.25), (0, 0.25)), double=True)
        a, b = rot @ Vector((-h + 0.1, -h - 0.02, eave - 0.05)), rot @ Vector((h - 0.1, -h - 0.02, eave - 0.05))
        p.tube(a, b, 0.014, "LED", 6)
    # Desk along the front, seen by people behind it; screens face them, cables fall at the side.
    p.box((0, 0.75, 0.73), (2.0, 0.7, 0.035), "WHITE", bevel=0.03)
    for sx in (-0.9, 0.9):
        p.tube((sx, 0.48, 0), (sx, 0.48, 0.71), 0.014, "ALU", 6)
        p.tube((sx, 1.02, 0), (sx, 1.02, 0.71), 0.014, "ALU", 6)
    c = [(-1.0, 1.105, 0.03), (1.0, 1.105, 0.03), (1.0, 1.105, 0.72), (-1.0, 1.105, 0.72)]
    p.quad(c[::-1], "FABRIC_DARK", ((1, 0), (0, 0), (0, 1), (1, 1))[::-1], double=True)
    for mx, w in ((-0.55, 0.56), (0.12, 0.56)):
        p.box((mx, 0.86, 1.03), (w, 0.035, 0.34), "BLACK", bevel=0.01)
        p.quad([(mx + w / 2 - .02, 0.84, 0.88), (mx - w / 2 + .02, 0.84, 0.88), (mx - w / 2 + .02, 0.84, 1.18), (mx + w / 2 - .02, 0.84, 1.18)][::-1], "SCREEN", ((1, 0), (0, 0), (0, 1), (1, 1))[::-1])
        p.box((mx, 0.88, 0.80), (0.05, 0.03, 0.14), "BLACK")
        p.box((mx, 0.86, 0.755), (0.22, 0.16, 0.012), "BLACK")
    p.box((0.72, 0.70, 0.80), (0.26, 0.20, 0.11), "BLACK", bevel=0.02)  # charger
    p.box((0.72, 0.60, 0.80), (0.10, 0.004, 0.04), "LED")
    for k in range(5):
        p.box((0.50 + 0.055 * k, 0.98, 0.79), (0.04, 0.08, 0.08), ("FABRIC_A", "FABRIC_B", "BLACK")[k % 3])
    p.tube((1.30, 1.30, 0), (1.30, 1.30, 3.35), 0.018, "ALU", 8)  # video receiver mast
    for k, z in enumerate((3.1, 3.3)):
        p.box((1.30, 1.36, z), (0.14, 0.03, 0.14), "WHITE", Matrix.Rotation(0.3 * (1 - 2 * k), 3, "Z"), 0.02)
    for sx in (-0.7, 0.15):
        chair(p, sx, -0.05, math.pi)
    return p


def chair(p, x, y, yaw):
    m = Matrix.Rotation(yaw, 3, "Z")

    def at(v):
        return m @ Vector(v) + Vector((x, y, 0))
    for sx in (-0.24, 0.24):
        p.tube(at((sx, -0.22, 0)), at((sx, 0.24, 0.62)), 0.011, "BLACK", 6)
        p.tube(at((sx, 0.24, 0)), at((sx, -0.26, 0.90)), 0.011, "BLACK", 6)
        p.tube(at((sx, -0.20, 0.62)), at((sx, 0.26, 0.62)), 0.014, "BLACK", 6)
    seat = [at(v) for v in ((-0.24, -0.16, 0.41), (0.24, -0.16, 0.41), (0.24, 0.22, 0.45), (-0.24, 0.22, 0.45))]
    back = [at(v) for v in ((-0.24, -0.17, 0.46), (0.24, -0.17, 0.46), (0.24, -0.26, 0.90), (-0.24, -0.26, 0.90))]
    p.quad(seat, "FABRIC_DARK", double=True)
    p.quad(back, "FABRIC_DARK", double=True)


def pilot_row():
    p = Prop("pilot_row")
    for k in range(4):
        chair(p, -1.65 + 1.1 * k, 0.03 * (-1) ** k, 0.08 * (-1) ** k)
    p.box((2.35, 0.1, 0.22), (0.62, 0.42, 0.44), "BLACK", bevel=0.03)
    p.box((2.35, 0.1, 0.45), (0.64, 0.44, 0.03), "ALU", bevel=0.03)
    p.box((2.28, 0.1, 0.53), (0.19, 0.12, 0.10), "WHITE", bevel=0.03)  # goggles
    p.box((2.28, 0.165, 0.53), (0.17, 0.02, 0.08), "BLACK", bevel=0.005)
    return p


def course_board():
    """A weatherproof course map screen on a ground-support frame, facing forward."""
    p = Prop("course_board")
    for s in (-1, 1):
        p.truss((s * 1.62, 0, 0.05), (s * 1.62, 0, 2.95), (0, 1, 0), 0.24, 0.36)
        p.box((s * 1.62, -0.25, 0.025), (0.55, 1.5, 0.05), "BLACK", bevel=0.05)
        p.tube((s * 1.62, -0.85, 0.05), (s * 1.62, -0.10, 1.7), 0.02, "ALU", 6)
        p.box((s * 1.62, -0.85, 0.14), (0.42, 0.34, 0.18), "RUBBER", bevel=0.03)
    p.box((0, 0, 2.02), (2.96, 0.14, 1.70), "BLACK", bevel=0.02)
    w, lo, hi, y = 1.42, 1.22, 2.82, 0.073
    p.quad([(w, y, lo), (-w, y, lo), (-w, y, hi), (w, y, hi)], "SCREEN")
    for z in (1.15, 2.89):
        p.tube((-1.46, 0.08, z), (1.46, 0.08, z), 0.014, "LED", 6)
    for z in (1.6, 2.4):
        p.tube((-1.5, -0.1, z), (1.5, -0.1, z), 0.02, "ALU", 6)
    return p


def light_mast():
    """A telescopic work-light tower: tripod base with ballast, four stepped sections, a cross bar with four LED heads."""
    p = Prop("light_mast")
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        p.tube((0, 0, 0.55), d * 0.95 + Vector((0, 0, 0.04)), 0.026, "ALU", 8)
        p.tube((0, 0, 1.25), d * 0.62 + Vector((0, 0, 0.24)), 0.016, "ALU", 6)
        p.tube(d * 0.95, d * 0.95 + Vector((0, 0, 0.05)), 0.09, "RUBBER", 10)
    for k, (z0, z1, r) in enumerate(((0.12, 2.1, 0.060), (2.0, 3.7, 0.050), (3.6, 5.2, 0.041), (5.1, 6.35, 0.033))):
        p.tube((0, 0, z0), (0, 0, z1), r, "ALU", 12)
        p.tube((0, 0, z1 - 0.10), (0, 0, z1), r + 0.013, "BLACK", 12)
    p.box((0.13, 0, 0.95), (0.14, 0.18, 0.30), "BLACK", bevel=0.02)
    p.tube((0.07, 0.03, 0.9), (0.05, 0.03, 6.3), 0.009, "RUBBER", 5, caps=False)
    p.box((0, 0, 6.35), (1.70, 0.07, 0.07), "ALU")
    for k in range(4):
        x = -0.66 + 0.44 * k
        tilt = Matrix.Rotation(math.radians(-32), 3, "X") @ Matrix.Rotation(math.radians(9 * (1.5 - k)), 3, "Z")
        c = Vector((x, 0.12, 6.52))
        p.box(c, (0.36, 0.09, 0.27), "BLACK", tilt, 0.02)
        for f in range(6):
            p.box(c + tilt @ Vector((-0.14 + 0.056 * f, -0.075, 0)), (0.008, 0.06, 0.23), "ALU", tilt)
        q = [tilt @ Vector(v) + c for v in ((0.155, 0.048, -0.11), (-0.155, 0.048, -0.11), (-0.155, 0.048, 0.11), (0.155, 0.048, 0.11))]
        p.quad(q, "LAMP")
        p.tube((x, 0, 6.38), (x, 0.08, 6.44), 0.014, "BLACK", 6)
    return p


def feather_flag(fabric):
    """A 3.2 m feather flag. UV.x is the distance from the pole, which the wind shader reads."""
    p = Prop("feather_flag_" + fabric[-1].lower())
    rows, cols = 18, 5
    pole = []
    for i in range(rows + 1):
        t = i / rows
        pole.append(Vector((0.42 * max(0, t - 0.62) ** 1.7 * 3.0, 0, 0.35 + 2.85 * t - 0.25 * max(0, t - 0.8))))
    p.tube((0, 0, 0.02), pole[0], 0.016, "ALU", 8)
    for a, b in zip(pole, pole[1:]):
        p.tube(a, b, 0.011, "WHITE", 6, caps=False)
    width = [0.66 * min(1, (i / rows) * 7 + 0.45) * (1 - max(0, (i / rows - 0.72) / 0.28) ** 1.5 * 0.62) for i in range(rows + 1)]
    verts, faces, uvs = [], [], []
    for i in range(rows + 1):
        for j in range(cols + 1):
            s = j / cols
            verts.append(pole[i] + Vector((width[i] * s, 0.03 * math.sin(3.1 * s + 5 * i / rows) * s, 0.10 * s * (1 - i / rows))))
    for i in range(rows):
        for j in range(cols):
            a = i * (cols + 1) + j
            faces.append([a, a + 1, a + cols + 2, a + cols + 1])
            uvs.append([(j / cols, i / rows), ((j + 1) / cols, i / rows), ((j + 1) / cols, (i + 1) / rows), (j / cols, (i + 1) / rows)])
    p.add(verts, faces, fabric, uvs, True)
    p.box((0, 0, 0.02), (0.62, 0.07, 0.03), "BLACK")
    p.box((0, 0, 0.02), (0.07, 0.62, 0.03), "BLACK")
    p.tube((0, 0, 0.03), (0, 0, 0.09), 0.24, "RUBBER", 16, 0.22)
    return p


def net_bay():
    p = Prop("net_bay")
    w, h = 2.5, 2.7
    for s in (-1, 1):
        p.tube((s * w, 0, 0), (s * w, 0, h), 0.024, "ALU", 8)
        p.tube((s * w, 0.95, 0), (s * w, 0, 1.9), 0.004, "WHITE", 4, caps=False)
        p.tube((s * w, -0.95, 0), (s * w, 0, 1.9), 0.004, "WHITE", 4, caps=False)
        p.box((s * w, 0, 0.015), (0.22, 0.22, 0.03), "BLACK")
    for z in (0.10, h - 0.05):
        p.tube((-w, 0, z), (w, 0, z), 0.007, "WHITE", 5, caps=False)
    p.quad([(-w, 0, 0.08), (w, 0, 0.08), (w, 0, h - 0.05), (-w, 0, h - 0.05)], "NET", ((0, 0), (5, 0), (5, h - .13), (0, h - .13)))
    p.quad([(-w, -0.012, 0.95), (w, -0.012, 0.95), (w, -0.012, 1.0), (-w, -0.012, 1.0)], "ORANGE", double=True)
    return p


def power_set():
    p = Prop("power_set")
    p.box((0, 0, 0.30), (0.56, 0.40, 0.36), "FABRIC_A", bevel=0.05)
    p.box((0, 0, 0.51), (0.50, 0.34, 0.07), "BLACK", bevel=0.04)
    p.tube((-0.24, 0, 0.60), (0.24, 0, 0.60), 0.016, "BLACK", 8)
    for s in (-0.24, 0.24):
        p.tube((s, 0, 0.52), (s, 0, 0.60), 0.013, "BLACK", 6)
        p.tube((s, -0.24, 0.10), (s, 0.24, 0.10), 0.03, "RUBBER", 8)
    p.box((0.281, 0, 0.31), (0.012, 0.30, 0.22), "BLACK")
    p.box((0.288, 0.08, 0.36), (0.008, 0.05, 0.03), "LED")
    for k, (x, z, w, h) in enumerate(((1.05, 0.24, 0.78, 0.46), (1.02, 0.66, 0.70, 0.34))):
        p.box((x, 0, z), (w, 0.48, h), "BLACK", bevel=0.01)
        for sx in (-1, 1):
            for sy in (-1, 1):
                p.box((x + sx * w / 2, sy * 0.24, z), (0.03, 0.03, h + 0.01), "ALU")
        for sz in (-1, 1):
            p.box((x, 0.241, z + sz * h / 2), (w, 0.012, 0.025), "ALU")
            p.box((x, -0.241, z + sz * h / 2), (w, 0.012, 0.025), "ALU")
        for lx in (-0.18, 0.18):
            p.box((x + lx, 0.25, z), (0.09, 0.015, 0.09), "ALU")
    return p


def launch_block():
    p = Prop("launch_block")
    top = [(-0.24, -0.24, 0.10), (0.24, -0.24, 0.10), (0.24, 0.24, 0.21), (-0.24, 0.24, 0.21)][::1]
    low = [(x, y, 0.0) for x, y, _ in top]
    p.add(low + top, [[3, 2, 1, 0], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], "BLACK")
    for s in (-1, 1):
        p.tube((s * 0.245, -0.24, 0.10), (s * 0.245, 0.24, 0.21), 0.012, "LED", 6)
    p.add([(-0.17, -0.17, 0.1185), (0.17, -0.17, 0.1185), (0.17, 0.17, 0.1965), (-0.17, 0.17, 0.1965)], [[0, 1, 2, 3]], "FABRIC_DARK")
    return p


def cone():
    p = Prop("cone")
    p.box((0, 0, 0.012), (0.30, 0.30, 0.024), "ORANGE", bevel=0.04)
    for z0, z1, r0, r1, m in ((0.02, 0.15, 0.110, 0.078, "ORANGE"), (0.15, 0.27, 0.078, 0.049, "WHITE"), (0.27, 0.40, 0.049, 0.020, "ORANGE")):
        p.tube((0, 0, z0), (0, 0, z1), r0, m, 16, r1, caps=False)
    p.tube((0, 0, 0.398), (0, 0, 0.40), 0.020, "ORANGE", 16)
    return p


def bake_occlusion(obj):
    """Cycles ambient occlusion with a ground plane, stored in the vertex colour the exporter writes."""
    scene = bpy.context.scene
    attribute = obj.data.color_attributes.new(name="AO", type="BYTE_COLOR", domain="CORNER")
    obj.data.color_attributes.active_color = attribute
    obj.data.color_attributes.render_color_index = 0
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0, -0.002))
    ground = bpy.context.object
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    scene.world.light_settings.distance = 1.2
    scene.render.bake.target = "VERTEX_COLORS"
    bpy.ops.object.bake(type="AO")
    bpy.data.objects.remove(ground)


def preview(obj, path):
    scene = bpy.context.scene
    size = max(obj.dimensions)
    centre = Vector((0, 0, obj.dimensions.z / 2))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    cam.location = centre + Vector((0.75, 1.25, 0.35)) * size * 1.25
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.rotation_euler = 3.5, (0.7, 0.3, 2.6)
    scene.collection.objects.link(sun)
    scene.camera, scene.render.filepath = cam, path
    scene.render.resolution_x, scene.render.resolution_y = 800, 600
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(sun)


def main():
    args = argparse.ArgumentParser()
    args.add_argument("--out", required=True)
    args.add_argument("--preview", action="store_true")
    opt = args.parse_args(sys.argv[sys.argv.index("--") + 1:])
    os.makedirs(opt.out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.65, 0.8, 1)
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.seed = 48, 0
    props = [start_arch(), turn_pylon("GLOW_A"), turn_pylon("GLOW_B"), race_tent(), pilot_row(), course_board(), light_mast(),
             feather_flag("FABRIC_A"), feather_flag("FABRIC_B"), net_bay(), power_set(), launch_block(), cone()]
    for prop in props:
        obj = prop.build()
        bake_occlusion(obj)
        if opt.preview:
            preview(obj, os.path.join(opt.out, prop.name + ".png"))
        for o in scene.objects:
            o.select_set(o == obj)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=os.path.join(opt.out, prop.name + ".glb"), export_format="GLB", use_selection=True,
                                  export_apply=True, export_yup=True, export_animations=False, export_vertex_color="ACTIVE",
                                  export_tangents=False)
        obj.data.calc_loop_triangles()
        print("PROP %s tris=%d dims=%.2fx%.2fx%.2f surfaces=%d" % (prop.name, len(obj.data.loop_triangles), *obj.dimensions, len(prop.slots)))
        bpy.data.objects.remove(obj)


main()
