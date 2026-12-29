"""Sectioned meshes in right/aft/up drawing coordinates. Convert exactly once."""

import json
from math import cos, sin, pi, radians
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

SPEC = json.loads(Path(__file__).with_name("dimensions.json").read_text())
D = SPEC["drawing"]
UNIT = SPEC["length"]["value"] / (1000 * D["length"])
TIP = SPEC["span"]["value"] / (2000 * UNIT)
MATS = {}
ROOT = None


def world(p):
    return Vector((p[0], D["wing_le"] - p[1], p[2])) * UNIT


def direction(p):
    return Vector((p[0], -p[1], p[2])).normalized()


def srgb(hexstr):
    def linear(v):
        return v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return tuple(linear(c / 255) for c in bytes.fromhex(hexstr))


def setup(textures):
    global ROOT
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.length_unit = "MILLIMETERS"
    scene.world = bpy.data.worlds.new("Daylight")
    scene.world.color = (0.55, 0.62, 0.72)
    collection = bpy.data.collections.new("EXPORT_aircraft")
    scene.collection.children.link(collection)
    ROOT = bpy.data.objects.new("A10_RC", None)
    ROOT.empty_display_size = 0.03
    collection.objects.link(ROOT)
    for name, color, metal, rough in [
        ("skin", "97a4b1", 0.14, 0.47),
        ("light", "b3bec8", 0.10, 0.46),
        ("dark", "83929f", 0.14, 0.44),
        ("white", "dce0df", 0.17, 0.37),
        ("alloy", "b4bdc4", 0.72, 0.34),
        ("chrome", "dfe2e4", 0.96, 0.17),
        ("steel", "5f6872", 0.74, 0.4),
        ("black", "10131a", 0.12, 0.52),
        ("graphite", "323843", 0.37, 0.4),
        ("rubber", "22252b", 0, 0.69),
        ("blue", "4075aa", 0, 0.41),
        ("orange", "ec6623", 0.1, 0.4),
        ("red", "c7282f", 0.15, 0.36),
        ("yellow", "f4bb31", 0.08, 0.42),
        ("olive", "535337", 0, 0.83),
        ("khaki", "b2a375", 0, 0.76),
        ("lcd", "10363b", 0.12, 0.23),
        ("phosphor", "6cf0b7", 0, 0.33),
        ("glass", "4c778e", 0.22, 0.105),
        ("lamp", "fff0ca", 0.1, 0.16),
        ("port", "ef2028", 0.1, 0.18),
        ("starboard", "05cb72", 0.1, 0.16),
        ("brass", "93704c", 0.64, 0.4),
        ("burnt", "544b47", 0.73, 0.39),
    ]:
        mat = bpy.data.materials.new(name)
        MATS[name] = mat
        mat.use_backface_culling = True
        nodes = mat.node_tree.nodes
        bs = nodes["Principled BSDF"]
        inp = bs.inputs
        inp["Base Color"].default_value = (*srgb(color), 1)
        mat.diffuse_color = (*srgb(color), 1)
        inp["Roughness"].default_value = rough
        inp["Metallic"].default_value = metal
        if name == "glass":
            inp["Alpha"].default_value = 0.19
            mat.surface_render_method = "BLENDED"
            mat.use_transparency_overlap = False
            mat.diffuse_color = (*srgb(color), 0.19)
        if name in ("lamp", "port", "starboard", "phosphor"):
            inp["Emission Color"].default_value = (*srgb(color), 1)
            inp["Emission Strength"].default_value = 0.65
        if name == "skin":
            for suffix in ("paint", "normal"):
                tex = nodes.new("ShaderNodeTexImage")
                tex.image = bpy.data.images.load(str(textures / (suffix + ".png")))
                tex.image.pack()
                connect = mat.node_tree.links.new
                if suffix == "normal":
                    tex.location = (-750, -320)
                    tex.image.colorspace_settings.name = "Non-Color"
                    normal = nodes.new("ShaderNodeNormalMap")
                    normal.location = (-415, -320)
                    connect(tex.outputs[0], normal.inputs["Color"])
                    connect(normal.outputs[0], inp["Normal"])
                else:
                    tex.location = (-500, 120)
                    connect(tex.outputs[0], inp["Base Color"])
    return scene


def attach(o, section, parent):
    assert "." not in o.name, o.name
    label = "Cockpit" if o.name.startswith("Cockpit_") else section.replace("_", " ").title()
    collection = bpy.data.collections.get(label)
    if collection is None:
        collection = bpy.data.collections.new(label)
        bpy.data.collections["EXPORT_aircraft"].children.link(collection)
    collection.objects.link(o)
    o["openrc_section"] = section
    o.parent = parent or ROOT


def pivot(name, section, center, axis=(1, 0, 0), parent=None):
    ob = bpy.data.objects.new(name, None)
    attach(ob, section, parent)
    ob.empty_display_size = 0.013
    mat = (
        Matrix.Translation(world(center))
        @ Vector((1, 0, 0)).rotation_difference(direction(axis)).to_matrix().to_4x4()
    )
    ob.matrix_local = ob.parent.matrix_world.inverted() @ mat
    bpy.context.view_layer.update()
    return ob


def basis(axis):
    w = Vector(axis).normalized()
    u = Vector((0, 0, 1) if abs(w.z) < 0.9 else (1, 0, 0))
    v = w.cross(u).normalized()
    return v.cross(w), v, w


class Group:
    """Collect hardware by its physical parent and avoid one draw per fastener."""

    def __init__(self, name, section, parent=None):
        self.name, self.section, self.parent = name, section, parent
        self.verts, self.faces, self.uv, self.attrs = [], [], [], []

    def mesh(self, mat, verts, faces, smooth=True, uv=None):
        k = len(self.verts)
        self.verts.extend(verts)
        for f in faces:
            self.faces.append(tuple(k + i for i in f))
            # Cross-section caps have no extent along the station chart. Keep them
            # untextured with a hard perimeter so tangent frames stay well-defined.
            material = mat(f) if callable(mat) else mat
            if material == "skin" and len(f) > 4:
                material = "dark"
            self.attrs.append((material, smooth and len(f) <= 4))
            if uv is not None and material == "skin":
                coords = uv(f) if callable(uv) else [uv[i] for i in f]
                self.uv.extend([(u / 1240, 1 - v / 1240) for u, v in coords])
            else:
                self.uv.extend([(0, 0)] * len(f))

    def grid(self, mat, rows, wrap=True, loop=False, caps=True, uv=None, smooth=True):
        m, n = len(rows), len(rows[0])
        faces = []
        for i in range(m if loop else m - 1):
            a, b = i * n, ((i + 1) % m) * n
            for j in range(n if wrap else n - 1):
                t = (j + 1) % n
                faces.append((a + j, a + t, b + t, b + j))
        if caps and not loop and wrap:
            faces.extend((tuple(reversed(range(n))), tuple(range((m - 1) * n, m * n))))
        self.mesh(
            mat,
            [v for row in rows for v in row],
            faces,
            smooth,
            [v for row in uv for v in row] if uv is not None else None,
        )

    def rod(self, mat, point_a, point_b, radius, n=12, r2=None):
        a, b = Vector(point_a), Vector(point_b)
        u, v, w = basis(b - a)
        ring = [cos(i * 2 * pi / n) * u + sin(i * 2 * pi / n) * v for i in range(n)]
        self.grid(
            mat,
            [
                [p + d * r for d in ring]
                for p, r in [(a, radius), (b, r2 if r2 is not None else radius)]
            ],
        )

    def lathe(self, mat, center, axis, profile, n=32, closed=True):
        u, v, w = basis(axis)
        ring = [cos(i * 2 * pi / n) * u + sin(i * 2 * pi / n) * v for i in range(n)]
        self.grid(
            mat, [[Vector(center) + d * r + w * z for d in ring] for z, r in profile], loop=closed
        )

    def tube(self, mat, points, radius, n=8, closed=False):
        pts = list(map(Vector, points))
        rows = []
        for i, p in enumerate(pts):
            a = pts[i - 1] if closed or i else p
            b = pts[(i + 1) % len(pts)] if closed or i + 1 < len(pts) else p
            w = (b - a).normalized()
            if i:
                v = w.cross(u).normalized()
                u = v.cross(w)
            else:
                u, v, w = basis(w)
            rows.append(
                [p + radius * (cos(j * 2 * pi / n) * u + sin(j * 2 * pi / n) * v) for j in range(n)]
            )
        self.grid(mat, rows, loop=closed)

    def ball(self, mat, center, radii, n=12, m=8):
        x, y, z = center
        r, s, t = radii
        pts = [(x, y, z - t), (x, y, z + t)]
        faces = []
        for i in range(1, m):
            a = pi * i / m
            for j in range(n):
                b = 2 * pi * j / n
                pts.append((x + r * sin(a) * cos(b), y + s * sin(a) * sin(b), z - t * cos(a)))
                k, l = 2 + (i - 1) * n + j, 2 + (i - 1) * n + (j + 1) % n
                faces.append((0, l, k) if i == 1 else (k - n, l - n, l, k))
                if i == m - 1:
                    faces.append((k, l, 1))
        self.mesh(mat, pts, faces)

    def box(self, mat, center, size, bevel=0):
        from itertools import product

        half = [s / 2 for s in size]
        b = min(bevel, min(half) * 0.92)
        corners = list(product((-1, 1), repeat=3))
        points = []
        for c in corners:
            for axis in range(3 if b else 1):
                points.append(
                    [center[i] + c[i] * (half[i] - (b if i != axis else 0)) for i in range(3)]
                )
        faces = []
        for i, bit in enumerate((4, 2, 1)):
            others = [j for j in (1, 2, 4) if j != bit]
            for k in (0, bit):
                faces.append(
                    [
                        3 * v + i if b else v
                        for v in (k, k + others[0], k + sum(others), k + others[1])
                    ]
                )
            if b:
                a, d = (i + 1) % 3, (i + 2) % 3
                for k in range(8):
                    if k & bit:
                        continue
                    faces.append([3 * k + a, 3 * k + d, 3 * (k + bit) + d, 3 * (k + bit) + a])
        if b:
            faces.extend([(3 * k, 3 * k + 1, 3 * k + 2) for k in range(8)])
        self.mesh(mat, points, faces, False)

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        ob = bpy.data.objects.new(self.name, me)
        attach(ob, self.section, self.parent)
        inv = ob.parent.matrix_world.inverted()
        me.from_pydata([inv @ world(p) for p in self.verts], [], self.faces)
        mats = list(dict.fromkeys(k for k, _ in self.attrs))
        for k in mats:
            me.materials.append(MATS[k])
        for face, (k, s) in zip(me.polygons, self.attrs):
            face.material_index = mats.index(k)
            face.use_smooth = s
        if "skin" in mats:
            layer = me.uv_layers.new(name="Paint")
            layer.data.foreach_set("uv", [x for pair in self.uv for x in pair])
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        for e in bm.edges:
            if e.is_manifold and e.calc_face_angle() > radians(47):
                e.smooth = False
        bm.to_mesh(me)
        bm.free()
        me.update()
        assert not me.validate(verbose=True), self.name
        return ob
