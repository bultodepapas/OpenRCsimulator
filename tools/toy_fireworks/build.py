"""Original display toys, in mm. Blender +Y is the nose (Godot -Z)."""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, str(Path(__file__).resolve().parent))
from finishes import FINISHES, oval

args = sys.argv[sys.argv.index("--") + 1:]
OUT = Path(args[0]).resolve()
finish = FINISHES[args[1]] if len(args) > 1 else None
bpy.ops.wm.read_factory_settings(use_empty=True)
paint = bpy.data.materials.new("Enamel")
paint.use_backface_culling = True
bsdf = paint.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = finish.roughness if finish else 0.43
bsdf.inputs["Metallic"].default_value = finish.metallic if finish else 0.07
RED, BLUE, GOLD, WHITE, DARK = "ff3941", "16bfed", "ffbe19", "fff5da", "171934"
ORANGE, SCARLET, AQUA = "ed6726", "c91942", "0882ce"
PINK, INK, MILK = "ff5871", "280e2a", "fffefe"
SLATE = "445979"
SIDES = 24


class Part:
    def __init__(self):
        self.vertices, self.faces, self.colors = [], [], []
        self.skin_normals = {}

    def ring(self, points):
        start = len(self.vertices)
        self.vertices.extend(tuple(x * 0.001 for x in p) for p in points)
        return list(range(start, len(self.vertices)))

    def face(self, indices, color):
        self.faces.append(indices)
        self.colors.append(bytes.fromhex(color))

    def loft(self, sections, start_cap=True, end_cap=True):
        previous = None
        for points, color in sections:
            ring = self.ring(points)
            if previous is None:
                first = ring
                if start_cap:
                    self.face(ring[::-1], color)
            else:
                for i in range(len(ring)):
                    self.face([previous[i-1], previous[i], ring[i], ring[i-1]], color)
            previous = ring
        if end_cap:
            self.face(previous, color)
        return first, previous

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.materials.append(paint)
        attr = mesh.color_attributes.new(name="Enamel", type="BYTE_COLOR", domain="CORNER")
        for poly, rgb in zip(mesh.polygons, self.colors, strict=True):
            poly.use_smooth = len(poly.vertices) <= 4
            for loop in poly.loop_indices:
                attr.data[loop].color_srgb = [c / 255 for c in rgb] + [1]
        mesh.set_sharp_from_angle(angle=math.radians(40))
        if self.skin_normals:
            # The painted shapes subdivide the surface unevenly. Keep the
            # original lathed normals across every colour boundary.
            mesh.normals_split_custom_set([self.skin_normals.get(loop.vertex_index, (0, 0, 0))
                                           for loop in mesh.loops])
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)


def artwork(rocket):
    """Layers of enamel in unwrapped coordinates. The nose points left."""
    # Dark lip, open smile and the little curl at the back of the cheek.
    yield DARK, [(4, -1), (12, 1), (27, -2), (50, -5), (69, -3), (84, 3),
                 (89, 6), (93, 3), (84, -4), (75, -16), (61, -28), (46, -35),
                 (33, -36), (20, -32), (10, -23), (6, -14)]
    yield INK, [(9, -5), (31, -7), (51, -10), (80, -3), (62, -23), (43, -31),
                (29, -31), (16, -23)]
    yield PINK, [(21, -24), (27, -21), (36, -20), (43, -22), (48, -26),
                 (41, -31), (33, -32), (26, -30)]
    # A row of ivory fangs, with a wider front tooth on the round toy.
    if rocket:
        rim = [(8, -3), (20, -4), (33, -6), (46, -7.5), (60, -7.5), (72, -5), (82, -1)]
    else:
        rim = [(8, -3), (25, -5), (42, -7), (57, -8), (70, -6), (82, -1)]
    depths = (12, 11, 11, 10, 7, 5) if rocket else (12, 11, 10, 7, 5)
    for (x, y), (u, v), depth in zip(rim[:-1], rim[1:], depths, strict=True):
        yield MILK, [(x, y), (u - 1, v), (x + (u - x) * 0.52, (y + v) / 2 - depth)]
    for x, y, u, v, tip in [(12, -19, 22, -27, -18), (23, -27, 32, -32, -22),
                             (44, -31, 57, -26, -20), (58, -25, 70, -16, -16)]:
        yield WHITE, [(x, y), (u, v), ((x + u) / 2, tip)]
    # Big glossy eyes with different lid shapes and a pair of catchlights.
    if rocket:
        yield DARK, [(17, 20), (24, 16), (46, 27), (66, 38), (82, 38), (68, 32),
                     (59, 15), (52, 7), (44, 2), (35, 1), (28, 3), (22, 8)]
        yield MILK, [(25, 14), (44, 21), (63, 31), (54, 14), (46, 8), (37, 5), (30, 7)]
        yield GOLD, oval(38, 13, 8.7, 8)
        yield DARK, oval(36, 13, 6.6, 8.1)
        yield MILK, oval(33.5, 16, 2.3, 2.6, 10)
        yield WHITE, [(70, 16), (87, 28), (81, 19), (97, 24), (72, 8), (79, 17)]
    else:
        yield DARK, oval(43, 21, 18, 19, 24)
        yield MILK, oval(43, 21, 15.1, 15.9, 24)
        yield BLUE, oval(40, 19, 10, 12)
        yield DARK, oval(38, 19, 8, 10)
        yield MILK, oval(35, 23, 3.2, 3.8, 12)
        yield MILK, oval(41, 15, 1.6, 1.8, 8)
        yield DARK, [(19, 27), (26, 33), (42, 42), (57, 45), (66, 42), (56, 51),
                     (44, 52), (33, 46), (20, 34)]
        yield WHITE, [(71, 18), (75, 25), (77, 19), (84, 16), (77, 14), (74, 7), (72, 14), (66, 16)]


def cut_artwork(profile, rocket, scale, flip=False):
    half = SIDES // 2
    points, edges, regions, colors = [], [], [], []

    def point(x, y):
        points.append(Vector((x, y)))
        return len(points) - 1

    # Constrain both the profile rings and the meridians so long teeth
    # cannot take a shortcut through the curved shell.
    grid = [[point(u, scale * (2 * j / half - 1)) for j in range(half + 1)] for u, _, _ in profile]
    for line in grid + list(zip(*grid)):
        edges.extend(zip(line, line[1:]))
    for color, polygon in (finish.art if finish else artwork)(rocket):
        if flip:
            polygon = [(100 - u, v) for u, v in polygon]
        ids = [point(*p) for p in polygon]
        if sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(polygon, polygon[1:] + polygon[:1])) < 0:
            ids.reverse()
        regions.append(ids)
        colors.append(color)
    verts, _, triangles, _, _, layers = delaunay_2d_cdt(points, edges, regions, 0, 0.001)
    return verts, triangles, layers, colors


def painted_shell(part, profile, front, back, rocket, coat):
    """Cut the artwork into the skin itself. No decal planes or extra draw calls."""
    scale = 54 if rocket else 72
    half = SIDES // 2
    art = cut_artwork(profile, rocket, scale)
    # Both sides share the same vertices on the top and bottom seams.
    seam = {}
    for side in (1, -1):
        # Mirror only the stencil artwork, keeping both profiles nose-first.
        flip = side == 1 and finish and finish.lettering
        verts, triangles, layers, colors = cut_artwork(profile, rocket, scale, True) if flip else art
        ids = []
        for u, v in verts:
            k = next(i for i in range(1, len(profile)) if u <= profile[i][0] + 0.001)
            a, y0, r0 = profile[k-1]
            b, y1, r1 = profile[k]
            t = (u - a) / (b - a)
            aft, r = y0 + (y1 - y0) * t, r0 + (r1 - r0) * t
            angle = v * math.pi / (2 * scale)
            x, z = side * math.cos(angle), math.sin(angle)
            if u < 0.001 or u > 99.999:
                j = round((v / scale + 1) * half / 2)
                index = (front if u < 1 else back)[(side * j) % SIDES]
            elif abs(v) >= scale - 0.001 and (u, v) in seam:
                index = seam[u, v]
            else:
                index, = part.ring([(r*x, -aft, r*z)])
                if abs(v) >= scale - 0.001:
                    seam[u, v] = index
            slope = (r1 - r0) / (y1 - y0)
            if abs(u - b) < 0.001 and k+1 < len(profile):
                _, y2, r2 = profile[k+1]
                slope = (slope + (r2 - r1) / (y2 - y1)) / 2
            part.skin_normals[index] = Vector((x, slope, z)).normalized()
            ids.append(index)
        for tri, stack in zip(triangles, layers, strict=True):
            color = colors[max(stack)] if stack else coat
            order = reversed(tri) if side == 1 else tri
            part.face([ids[i] for i in order], color)


def toy(name, nose, skin, tail, fin):
    part = Part()
    circle = [(math.sin(i * math.tau / SIDES), -math.cos(i * math.tau / SIDES)) for i in range(SIDES)]

    def rings(stations):
        for aft, radius, band in stations:
            yield [(x*radius, -aft, z*radius) for x, z in circle], band

    # Skin stations are (artwork x, aft mm, radius mm).
    rocket = name == "Rocket"
    coat = BLUE if rocket else RED
    if finish:
        coat = finish.rocket if rocket else finish.bomb
        shell = {RED: finish.cap if rocket else coat, BLUE: coat, SCARLET: finish.edge,
                 AQUA: finish.edge, GOLD: finish.band, WHITE: finish.trim, ORANGE: finish.edge}
        nose = [(y, r, shell.get(c, c)) for y, r, c in nose]
        tail = [(y, r, shell.get(c, c)) for y, r, c in tail]
        vanes = {RED if rocket else GOLD: finish.fins, GOLD if rocket else RED: finish.band,
                 WHITE: finish.trim}
        fin = [(y, lo, hi, w, vanes[c]) for y, lo, hi, w, c in fin]
    _, front = part.loft(rings(nose + [(*skin[0][1:], coat)]), end_cap=False)
    back, _ = part.loft(rings([(*skin[-1][1:], coat)] + tail), start_cap=False)
    painted_shell(part, skin, front, back, rocket, coat)
    for i in range(4):
        a = (i + 0.5) * math.pi / 2
        x, z = math.cos(a), math.sin(a)

        # Octagonal cross-sections round the rims of the moulded vanes.
        def section(aft, low, high, width):
            bevel = width * 0.45
            pairs = [(low + bevel, -width), (high - bevel, -width), (high, -bevel), (high, bevel),
                     (high - bevel, width), (low + bevel, width), (low, bevel), (low, -bevel)]
            return [(x*r - z*t, -aft, z*r + x*t) for r, t in pairs]

        part.loft((section(aft, low, high, width), tint) for aft, low, high, width, tint in fin)
    part.finish(name)


def shoe(name, radius):
    """A flared foot and an open, rolled-edge web. Preserve the four pad corners."""
    part = Part()
    # Side profiles in fore/aft and height. Pair the contours so the cutout
    # has its own continuous rim, even on the tiny helicopter version.
    outside = [(-51, -4), (51, -4), (57, -1), (55, 3), (45, 7), (31, 23),
               (31, 28), (35, 32), (35, 36), (-35, 36), (-35, 32), (-31, 28),
               (-31, 23), (-45, 7), (-55, 3), (-57, -1)]
    inside = [(-22, 9), (22, 9), (25, 10), (26, 12), (25, 15), (17, 23),
              (15, 24), (13, 25), (10, 25.5), (-10, 25.5), (-13, 25), (-15, 24),
              (-17, 23), (-25, 15), (-26, 12), (-25, 10)]
    for side in (-1, 1):
        edge = part.ring([(side * (9 if z >= 32 else 7), y, radius + z) for y, z in outside])
        rim = part.ring([(side * 7, y * 1.14, radius + 17 + (z - 17) * 1.25) for y, z in inside])
        hole = part.ring([(side * 5, y, radius + z) for y, z in inside])
        for i in range(len(edge)):
            part.face([edge[i-1], edge[i], rim[i], rim[i-1]][::side], DARK if i in (1, 9) else SLATE)
            part.face([rim[i-1], rim[i], hole[i], hole[i-1]][::side], GOLD)
        if side < 0:
            back_edge, back_hole = edge, hole
    for i in range(len(edge)):
        part.face([back_edge[i-1], back_edge[i], edge[i], edge[i-1]], DARK)
        part.face([back_hole[i], back_hole[i-1], hole[i-1], hole[i]], INK)
    part.finish(name)


def rack(name, gondola=False, short=False):
    """The gondola needs a low centre section below the cabin windows."""
    part = Part()
    # The flat belly spans at least +/- 38 mm under the outer 70 mm pad.
    # Round the nose in section, draw the trailing edge out to a narrow lip.
    profile = [(-39, 0), (39, 0), (44, 1), (49, 4), (51, 8), (51, 12),
               (48, 17), (41, 21), (29, 24), (15, 25), (-14, 23),
               (-38, 18), (-49, 13), (-52, 10), (-52, 6), (-48, 2)]
    # X, chord factor, height factor, rise and colour of the preceding band.
    stations = [(0, 1.35, 1.70, 0, None), (120, 1.28, 1.58, 0, None),
                (260, 1.14, 1.27, 0, None), (345, 1.07, 1.12, 0, None),
                (352, 1.06, 1.11, 0, WHITE), (361, 1.05, 1.09, 0, DARK),
                (381, 1.04, 1.06, 0, BLUE), (416, 1.01, 1.01, 0, None),
                (444, 1.00, 1.00, 0, None), (455, .98, .98, 0, GOLD),
                (468, .85, .85, 2, GOLD), (477, .54, .63, 5, GOLD),
                (480, .24, .35, 8, ORANGE)]
    if gondola:
        # The glass extends down to about -575 mm in model space. Keep the
        # root below it and return to the shoe plane before the first pad.
        root = [(0, 1.10, .76, -57, None), (75, 1.10, .76, -57, None),
                (84, 1.10, .83, -55, None), (95, 1.11, 1.00, -48, None),
                (119, 1.14, 1.19, -21, None), (132, 1.14, 1.22, -8, None),
                (144, 1.14, 1.24, -2, None), (153, 1.14, 1.25, 0, None)]
        if short:
            stations_tip = stations[-5:]
            # Keep the cabin joint rigid. Shorten only the outboard fairing.
            stations = root + [(160, 1.11, 1.17, 0, WHITE), (170, 1.07, 1.08, 0, BLUE)]
            stations += [(x - 265, *section) for x, *section in stations_tip]
        else:
            stations = root + stations[2:]
    colors = [DARK, DARK, SLATE, SLATE, GOLD, GOLD, SLATE, SLATE,
              SLATE, SLATE, SLATE, SLATE, DARK, DARK, DARK, DARK]
    # Build out from a shared centre loop. Slant the racing bands toward the tips.
    centre = None
    for side in (-1, 1):
        for x, chord, thickness, rise, stripe in stations:
            sweep = 0.24 if 340 <= x <= 385 else 0
            if x == 0 and centre is not None:
                previous = centre
                continue
            ring = part.ring([(side * (x + y * sweep), y * chord, rise + z * thickness) for y, z in profile])
            if x == 0:
                centre = ring
            else:
                for i, color in enumerate(colors):
                    part.face([previous[i-1], previous[i], ring[i], ring[i-1]][::side], stripe or color)
            previous = ring
        part.face(previous[::side], ORANGE)
    part.finish(name)


toy("Bomb",
    [(-130, 5, GOLD), (-128, 11, GOLD), (-125, 14, ORANGE), (-123, 18, WHITE)],
    [(0, -119, 24), (9, -111, 32), (23, -98, 39), (40, -80, 43), (58, -61, 43),
     (79, -39, 40), (100, -16, 37)],
    [(-10, 37, RED), (-8, 38, DARK), (0, 38, GOLD), (2, 37, DARK),
     (8, 37, RED), (13, 36, WHITE), (30, 31, RED), (55, 21, SCARLET), (77, 15, SCARLET),
     (88, 15, DARK), (91, 17, GOLD), (100, 17, GOLD), (103, 15, ORANGE), (107, 15, DARK),
     (110, 18, DARK), (116, 18, GOLD), (116, 13, ORANGE), (108, 12, DARK)],
    [(36, 21, 24, 1.5, GOLD), (62, 13, 47, 3, GOLD), (73, 12, 52, 3, GOLD),
     (83, 11, 53, 3, GOLD), (92, 11, 53, 3, RED), (97, 13, 53, 3, WHITE),
     (106, 30, 53, 3, GOLD), (119, 36, 53, 3, GOLD), (126, 39, 51, 2.6, GOLD),
     (130, 43, 46, 1.3, GOLD)])
toy("Rocket",
    [(-150, 3, GOLD), (-148, 7, GOLD), (-142, 12, RED), (-130, 18, RED),
     (-118, 21, RED), (-114, 22, SCARLET), (-110, 22, GOLD), (-108, 22, WHITE)],
    [(0, -107, 22), (20, -90, 23), (41, -72, 23), (68, -49, 21), (100, -22, 18)],
    [(5, 18, BLUE), (9, 18, WHITE), (15, 18, AQUA), (19, 18, WHITE),
     (32, 18, BLUE), (37, 17, GOLD), (68, 15, AQUA), (95, 15, BLUE), (111, 17, BLUE),
     (116, 17, GOLD), (119, 14, DARK), (132, 13, DARK), (141, 17, SCARLET),
     (146, 17, RED), (146, 12, GOLD), (139, 10, DARK)],
    [(56, 11, 14, 1.2, RED), (99, 11, 34, 2.4, RED), (112, 11, 39, 2.4, RED),
     (117, 11, 40, 2.4, GOLD), (123, 16, 40, 2.4, WHITE), (130, 25, 40, 2.4, RED),
     (143, 29, 40, 2.4, RED), (148, 31, 38, 2, RED), (150, 33, 36, 1.2, RED)])
if not finish:
    shoe("BombShoe", 37)
    shoe("RocketShoe", 18)
    rack("FireworkRack")
    rack("GondolaRack", gondola=True)
    rack("GondolaRackShort", gondola=True, short=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_apply=True,
                          export_vertex_color="ACTIVE", export_animations=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(OUT))
expected = {"Bomb": .260, "Rocket": .300, "BombShoe": .114, "RocketShoe": .114,
            "FireworkRack": .13905, "GondolaRack": .11742, "GondolaRackShort": .11742}
if finish:
    expected = {name: expected[name] for name in ("Bomb", "Rocket")}
assert set(bpy.context.scene.objects.keys()) == set(expected)
trees = {}
for obj in bpy.context.scene.objects:
    assert abs(obj.dimensions.y - expected[obj.name]) < 1e-6 and obj.data.color_attributes
    assert obj.matrix_world.determinant() > 0 and len(obj.data.materials) == 1
    if "Rack" in obj.name:
        width = .430 if obj.name == "GondolaRackShort" else .960
        drop = .057 if obj.name.startswith("Gondola") else 0
        assert abs(obj.dimensions.x - width) < 1e-6
        assert abs(min(v.co.z for v in obj.data.vertices) + drop) < 1e-6
    if obj.name in ("Bomb", "Rocket"):
        # Every artwork colour must survive export on both sides of the nose.
        marks = {color for color, _ in finish.art(obj.name == "Rocket")} if finish else {PINK, MILK, DARK}
        enamel = obj.data.color_attributes.active_color
        colors = {-1: set(), 1: set()}
        for loop in obj.data.loops:
            vertex = obj.data.vertices[loop.vertex_index]
            if vertex.co.y > 0.02:
                index = loop.index if enamel.domain == "CORNER" else vertex.index
                rgb = enamel.data[index].color_srgb[:3]
                colors[1 if vertex.co.x > 0 else -1].add(bytes(round(c * 255) for c in rgb).hex())
        for side, palette in colors.items():
            assert marks.issubset(palette), (obj.name, side, palette)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-7)
    assert all(e.is_contiguous for e in bm.edges) and bm.calc_volume(signed=True) > 0, obj.name
    before = [f.normal.copy() for f in bm.faces]
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    assert all(n.dot(f.normal) > 0.999 for n, f in zip(before, bm.faces)), obj.name
    print(obj.name, tuple(round(v, 4) for v in obj.dimensions), len(bm.faces), "triangles")
    trees[obj.name] = BVHTree.FromBMesh(bm)
    bm.free()
if not finish:
    for name in ("Bomb", "Rocket"):
        assert trees[name].overlap(trees[name + "Shoe"]), name
