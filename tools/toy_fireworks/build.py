"""Original display toys, in mm. Blender +Y is the nose (Godot -Z)."""
import math
import sys
from pathlib import Path

import bmesh
import bpy

OUT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
paint = bpy.data.materials.new("Enamel")
paint.use_backface_culling = True
bsdf = paint.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = 0.32
bsdf.inputs["Metallic"].default_value = 0.16
RED, BLUE, GOLD, WHITE, DARK = "ef3944", "13b4d5", "ffbc28", "fff4df", "253351"


class Part:
    def __init__(self):
        self.vertices, self.faces, self.colors = [], [], []

    def ring(self, points):
        start = len(self.vertices)
        self.vertices.extend(tuple(x * 0.001 for x in p) for p in points)
        return list(range(start, len(self.vertices)))

    def face(self, indices, color):
        self.faces.append(indices)
        self.colors.append(bytes.fromhex(color))

    def loft(self, sections):
        previous = None
        for points, color in sections:
            ring = self.ring(points)
            if previous is None:
                self.face(ring[::-1], color)
            else:
                for i in range(len(ring)):
                    self.face([previous[i-1], previous[i], ring[i], ring[i-1]], color)
            previous = ring
        self.face(previous, color)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.materials.append(paint)
        attr = mesh.color_attributes.new(name="Enamel", type="BYTE_COLOR", domain="CORNER")
        for poly, rgb in zip(mesh.polygons, self.colors, strict=True):
            poly.use_smooth = len(poly.vertices) == 4
            for loop in poly.loop_indices:
                attr.data[loop].color_srgb = [c / 255 for c in rgb] + [1]
        mesh.set_sharp_from_angle(angle=math.radians(40))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)


def toy(name, profile, fin, color):
    part = Part()
    circle = [(math.cos(i * math.tau / 20), math.sin(i * math.tau / 20)) for i in range(20)]
    part.loft(([(x*r, -aft, z*r) for x, z in circle], band) for aft, r, band in profile)
    for i in range(4):
        a = (i + 0.5) * math.pi / 2
        x, z = math.cos(a), math.sin(a)
        part.loft(([(x*r-z*t, -aft, z*r+x*t) for aft, r in fin], color) for t in (2, -2))
    part.finish(name)


def shoe(name, radius):
    part = Part()
    part.loft(([(x*w, y*d, h+radius) for x, y in [(1, 1), (-1, 1), (-1, -1), (1, -1)]], color)
              for h, w, d, color in [(-4, 8, 57, DARK), (2, 8, 57, DARK), (4, 7, 51, GOLD),
                                     (6, 6, 44, DARK), (29, 6, 31, DARK), (36, 9, 35, DARK)])
    part.finish(name)


toy("Bomb", [(-130, 4, GOLD), (-127, 14, GOLD), (-118, 24, RED), (-103, 32, RED),
             (-85, 36, RED), (-76, 37, WHITE), (-70, 37, GOLD), (-62, 37, WHITE),
             (-8, 37, RED), (14, 35, RED), (23, 33, WHITE), (58, 24, RED),
             (95, 15, DARK), (111, 15, GOLD), (114, 12, DARK)],
    [(45, 20), (87, 51), (130, 51), (110, 10)], GOLD)
toy("Rocket", [(-150, 2, GOLD), (-147, 5, GOLD), (-99, 18, RED), (-91, 18, GOLD),
               (-81, 18, WHITE), (24, 18, BLUE), (32, 18, WHITE), (42, 18, BLUE),
               (50, 18, WHITE), (114, 18, BLUE), (122, 18, GOLD), (134, 14, DARK), (146, 16, DARK)],
    [(67, 13), (116, 36), (150, 36), (129, 11)], RED)
shoe("BombShoe", 37)
shoe("RocketShoe", 18)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_apply=True,
                          export_vertex_color="ACTIVE", export_animations=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(OUT))
expected = {"Bomb": .260, "Rocket": .300, "BombShoe": .114, "RocketShoe": .114}
assert set(bpy.context.scene.objects.keys()) == set(expected)
for obj in bpy.context.scene.objects:
    assert abs(obj.dimensions.y - expected[obj.name]) < 1e-6 and obj.data.color_attributes
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-7)
    assert all(e.is_contiguous for e in bm.edges) and bm.calc_volume(signed=True) > 0, obj.name
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    assert all(n.dot(f.normal) > 0.999 for n, f in zip(before, bm.faces)), obj.name
    print(obj.name, tuple(round(v, 4) for v in obj.dimensions), len(bm.faces), "triangles")
    bm.free()
