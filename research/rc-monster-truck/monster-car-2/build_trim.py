"""Bake rigid fittings for the supplied nitro body in Blender 5.2.2.

Use the local coordinates of Carroceria_Casco in millimetres, X forward and Z up.
The adapter supplies the common body offset at installation.
"""

import sys
import tempfile
from math import cos, sin, tau
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

TARGET = Path(__file__).resolve().parents[3] / "app/assets/vehicles/monster-car-2/nitro_trim.glb"
BLACK, ALLOY, ACCENT = range(3)
FINISHES = [
    ("Plastico_Negro_Mate", (0.012, 0.016, 0.018), 0, 0.54),
    ("Plastico_Cromado", (0.58, 0.65, 0.7), 0.74, 0.24),
    ("Aluminio_Rojo", (0.56, 0.028, 0.012), 0.64, 0.35),
]


class Trim:
    def __init__(self):
        self.mesh = bmesh.new()

    def loft(self, mat, sections, loop=False):
        """Join polygon rings. Loop the last section back to the first for hollow bezels."""
        rings = [[self.mesh.verts.new(v) for v in row] for row in sections]
        for a, b in zip(rings, rings[1:] + rings[: int(loop)]):
            for i in range(len(a)):
                self.mesh.faces.new([a[i - 1], a[i], b[i], b[i - 1]]).material_index = mat
        if not loop:
            for cap in (rings[0], rings[-1]):
                self.mesh.faces.new(cap).material_index = mat

    def box(self, mat, center, size):
        x, y, z = center
        a, b, c = (v / 2 for v in size)
        self.loft(
            mat,
            [
                [(x - a, y - b, h), (x + a, y - b, h), (x + a, y + b, h), (x - a, y + b, h)]
                for h in (z - c, z + c)
            ],
        )

    def pin(self, mat, start, end, radius, n=8):
        a, b = Vector(start), Vector(end)
        frame = (b - a).to_track_quat("Z", "Y")
        offsets = [frame @ Vector((radius * cos(tau * i / n), radius * sin(tau * i / n), 0)) for i in range(n)]
        self.loft(mat, [[p + d for d in offsets] for p in (a, b)])

    def rim(self, mat, center, radius, width, height, front=False):
        x, y, z = center

        def point(angle, r, h):
            a, b = r * cos(angle), r * sin(angle)
            return (x + h, y + a, z + b) if front else (x + a, y + b, z + h)

        profile = [
            (radius, 0),
            (radius, height * 0.6),
            (radius - width * 0.42, height),
            (radius - width, height),
            (radius - width, 0),
        ]
        self.loft(mat, [[point(i * tau / 24, r, h) for i in range(24)] for r, h in profile], loop=True)

    def lights(self, s):
        # A mask on each projector leaves a luminous outer annulus and a central aperture.
        for offset in (-11, 10):
            y = s * 116 + offset
            self.rim(BLACK, (293.5, y, 192.5), 4.8, 1.8, 1.5, True)
            self.rim(ALLOY, (294.7, y, 192.5), 3.8, 0.65, 0.62, True)
        self.box(BLACK, (292.4, 116 * s, 204.1), (8.5, 50, 1.9))
        self.rim(ALLOY, (308.6, 92 * s, 161), 7.65, 1.8, 2, True)
        # Stone guards on the four existing roll-bar lamps, clear of the roof light bar.
        for y in (s * 24, s * 72):
            self.rim(ALLOY, (-110.5, y, 327), 10.7, 2.2, 3, True)
            for offset in (-4, 4):
                self.pin(BLACK, (-107.4, y + offset, 318), (-107.4, y + offset, 336), 0.86)
            self.pin(BLACK, (-106.6, y - 10, 327), (-106.6, y + 10, 327), 0.78)
        # The five original red stop apertures remain exposed between the ribs.
        for i in range(6):
            self.box(ALLOY, (-277.8, 145 * s, 180 + 8.5 * i), (2, 16, 1.25))
        for y in (137, 153):
            self.box(BLACK, (-277, y * s, 202), (3, 2.1, 48))

    def hood(self, s):
        # Fold a tapered surround over the original louver bank on the sloped hood.
        def point(x, y, h):
            return (x, s * y, 216.5 + (270 - x) * 19.5 / 202 + h)

        footprint = [(100, 94), (103, 84), (159, 84), (198, 100), (195, 126), (161, 140), (105, 140)]

        def edge(scale, height):
            return [point(143 + (x - 143) * scale, 112 + (y - 112) * scale, height) for x, y in footprint]

        self.loft(BLACK, [edge(1, -2), edge(0.95, 6), edge(0.83, 6), edge(0.80, 1)], loop=True)
        for x in range(116, 165, 11):
            self.loft(
                ALLOY,
                [
                    [point(x, y, 2), point(x + 2, y, 2), point(x + 6, y, 7), point(x + 4, y, 7)]
                    for y in (91, 133)
                ],
            )
        for x, y in [(109, 135), (109, 89), (190, 112)]:
            self.pin(ACCENT, point(x, y, 5), point(x, y, 7), 1.7, 6)
        # R-clips return over the four supplied hood posts.
        for x, y in [(268, 122), (90, 135)]:
            path = [(x - 4, y), (x + 7, y), (x + 10, y + 3), (x + 8, y + 6), (x - 1, y + 5), (x - 4, y + 3)]
            for a, b in zip(path, path[1:]):
                self.pin(ALLOY, point(*a, 4.5), point(*b, 4.5), 0.72, 6)

        # Follow the actual glass plane, including its stand-off from the cab.
        def screen(y, z, stand):
            return ((207.31 - 0.65571 * z) / 0.75501 + stand, s * y, z)

        self.pin(BLACK, screen(10, 253, 2), screen(109, 258, 2), 1.9)
        self.pin(ALLOY, screen(59, 255, 2), screen(104, 246, 2), 1.0)
        self.pin(BLACK, screen(104, 246, -3), screen(104, 246, 3), 3.2)

    def cooler(self):
        # A scale twin-fan cassette stands between the cage diagonal and the wing struts.
        self.box(BLACK, (-194, 0, 224), (101, 210, 10))
        for s in (-1, 1):
            y = 53 * s
            for x in (-236, -152):
                self.box(BLACK, (x, y, 217), (10, 96, 6))
                for dy in (-42, 42):
                    self.pin(ALLOY, (x, y + dy, 229), (x, y + dy, 232), 2.6, 6)
            self.box(ALLOY, (-194, 104 * s, 231), (101, 3, 8))
            self.rim(ALLOY, (-194, y, 229), 46, 3, 6)
            self.pin(ACCENT, (-194, y, 229), (-194, y, 239), 10, 16)
            self.pin(ALLOY, (-194, y, 239), (-194, y, 241), 4, 6)
            for i in range(9):

                def radial(a, r, h):
                    angle = i * tau / 9 + a
                    return (-194 + r * cos(angle), y + r * sin(angle), h)

                blade = [(-0.14, 9), (0.02, 29), (0.18, 41), (0.52, 40), (0.29, 22), (0.26, 9)]
                self.loft(ACCENT, [[radial(a, r, 231 + h + 4 * a) for a, r in blade] for h in (0, 1.6)])
            self.rim(BLACK, (-194, y, 236), 31, 1.8, 2)
            for dx, dy in [(44, 0), (0, 44), (31, 31), (31, -31)]:
                self.pin(BLACK, (-194 - dx, y - dy, 237), (-194 + dx, y + dy, 237), 1.1)
            for dx in (-44, 44):
                self.box(ALLOY, (-194 + dx, y, 235), (3, 5, 6))


def build():
    if not bpy.app.background:
        raise RuntimeError("Use a clean Blender background session")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    trim = Trim()
    for side in (-1, 1):
        trim.lights(side)
        trim.hood(side)
    trim.cooler()
    bm = trim.mesh
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    assert all(e.is_manifold for e in bm.edges)
    bm.transform(Matrix.Scale(0.001, 4))
    mesh = bpy.data.meshes.new("NitroTrim")
    bm.to_mesh(mesh)
    bm.free()
    for name, rgb, metal, roughness in FINISHES:
        mat = bpy.data.materials.new(name)
        shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = (*rgb, 1)
        shader.inputs["Metallic"].default_value = metal
        shader.inputs["Roughness"].default_value = roughness
        mat.use_backface_culling = True
        mesh.materials.append(mat)
    bpy.context.collection.objects.link(bpy.data.objects.new(mesh.name, mesh))
    with tempfile.TemporaryDirectory() as scratch:
        path = Path(scratch) / TARGET.name
        bpy.ops.export_scene.gltf(
            filepath=str(path), export_format="GLB", export_apply=True, export_animations=False
        )
        payload = path.read_bytes()
        if "--check" in sys.argv:
            if TARGET.read_bytes() != payload:
                raise RuntimeError("Stale nitro trim")
        else:
            TARGET.write_bytes(payload)
    print("Nitro trim", len(mesh.loop_triangles), "triangles", len(payload), "bytes")


if __name__ == "__main__":
    build()
