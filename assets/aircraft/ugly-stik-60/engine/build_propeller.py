"""US-V20. Blender 5.2, in millimetres until export. See the Stik asset guide.

Blender +Y faces forward from the engine drive face. +Z is one blade.
The station table is a rounded visual fit to the APC 12x6 Sport PE0, not
the electric 12x6E. The root, section curves and torn ends are estimates.
"""
import hashlib
import json
from math import cos, radians, sin, tau
from pathlib import Path
import sys
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector


HERE = Path(__file__).resolve().parent
TARGET = HERE.parents[3] / "app/assets/aircraft/ugly-stik-60/propeller.glb"
SEAT = 1000 * json.loads((HERE / "engine-build.json").read_text())["propeller_seat_m"]
RADIUS = 500 * json.loads((HERE.parent / "geometry.json").read_text())["equipment"]["prop_diameter"]
STEPS = 24
# Radius, true chord, twist (degrees), maximum thickness, leading-edge sweep.
# Millimetres from 12x6-PERF.PE0 (v2022-0915), rounded at selected stations.
STATIONS = [
    (38.13, 23.27, 30.48, 6.98, 12.70),
    (46.24, 23.49, 27.99, 6.17, 13.25),
    (55.10, 23.95, 25.24, 5.46, 13.90),
    (63.19, 24.45, 22.70, 4.96, 14.48),
    (75.34, 25.13, 19.38, 4.41, 15.17),
    (87.48, 25.40, 16.95, 4.09, 15.55),
    (99.63, 24.90, 15.10, 3.84, 15.31),
    (111.77, 23.28, 13.61, 3.43, 14.30),
    (123.91, 20.18, 12.37, 2.84, 12.29),
    (132.01, 17.10, 11.58, 2.33, 10.30),
    (140.11, 13.12, 10.84, 1.73, 7.73),
    (144.16, 10.75, 10.75, 1.39, 6.19),
    (148.02, 8.24, 10.89, 1.05, 4.57),
    (151.89, 2.32, 11.15, 0.29, -0.29),
]


def root(i):
    # Sanded corners, with flat seats for the driver and washer.
    a = tau * i / STEPS
    x, y = cos(a), sin(a)
    return Vector((12.7 * max(-1, min(1, 1.06*x)), SEAT * (0.5 + 0.5 * max(-1, min(1, 1.65*y))), 0))


def profile(i, chord, twist, thickness, sweep):
    a = tau * i / STEPS
    u = (1 - cos(a)) / 2
    # Full nose, flatish pressure face, a thin closed trailing edge.
    h = thickness * (0.5 * sin(a) * (1.55 - 1.32*u) + 0.73*u*(1-u))
    c, s = cos(radians(twist)), sin(radians(twist))
    return Vector((sweep - chord*u*c - h*s, SEAT/2 + chord*(0.5-u)*s + h*c, 0))


def loft(name, rings, tip=False, torn=False):
    verts, faces = [], []
    for radius, section in rings:
        for i in range(STEPS):
            v = section(i)
            verts.append((v.x, v.y, radius + v.z))
    last = len(verts) - STEPS
    for start in range(0, last, STEPS):
        for i in range(STEPS):
            a, b = start + i, start + (i+1) % STEPS
            faces.append((a, b, b+STEPS, a+STEPS))
    # Flat mating surfaces avoid a pinched seam at the blade roots.
    def flat_cap(offset):
        center = len(verts)
        verts.append((0, SEAT/2, verts[offset][2]))
        for i in range(STEPS):
            faces.append((offset+i, offset+(i+1) % STEPS, center))

    flat_cap(0)
    if tip:
        verts.append((-2.43, SEAT/2, RADIUS))
        for i in range(STEPS):
            faces.append((last+i, last+(i+1) % STEPS, len(verts)-1))
    elif torn:
        # Join corresponding points across the airfoil. An n-gon here
        # would triangulate the non-planar break across the grain.
        for i in range(STEPS // 2):
            corners = [i, i+1, (-i-1) % STEPS, -i % STEPS]
            faces.append(tuple(last+j for j in dict.fromkeys(corners)))
    else:
        flat_cap(last)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(bpy.data.materials["Varnish"])
    if torn:
        mesh.materials.append(bpy.data.materials["End grain"])
        for face in list(mesh.polygons)[-STEPS//2:]:
            face.material_index = 1
    for face in mesh.polygons:
        face.use_smooth = (len(face.vertices) == 4 or (tip and face.index >= len(faces)-STEPS)) and not face.material_index
    bm = bmesh.new()
    bm.from_mesh(mesh)
    if torn:
        bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    return obj


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for mat in ("Varnish", "End grain"):
        bpy.data.materials.new(mat).use_backface_culling = True
    hub = loft("propeller_hub", [(-9, root), (9, root)])
    # Clearance bore for the delivered .61 shaft.
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=4.15, depth=40, rotation=(tau/4, 0, 0))
    cutter = bpy.context.object
    cutter.data.transform(Matrix.Rotation(tau / 80, 4, "Z"))
    bpy.context.view_layer.objects.active = hub
    cut = hub.modifiers.new("Crank bore", "BOOLEAN")
    cut.operation = 'DIFFERENCE'
    cut.object = cutter
    bpy.ops.object.modifier_apply(modifier=cut.name)
    bpy.data.objects.remove(cutter, do_unlink=True)
    bm = bmesh.new()
    bm.from_mesh(hub.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.001)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.to_mesh(hub.data)
    bm.free()
    # The section morphs out of the hub over the first inch of blade.
    def transition(i, t):
        return root(i).lerp(profile(i, 23, 33, 8, 12.2), t)

    neck = [(9, root), (11, root), (14, lambda i: transition(i, .12)),
            (18, lambda i: transition(i, .38)), (23, lambda i: transition(i, .72)),
            (30, lambda i: transition(i, 1.0))]
    for torn in (False, True):
        name = "propeller_stubs" if torn else "propeller_blades"
        parts = []
        for side in (1, -1):
            rings = neck.copy()
            if torn:
                end = RADIUS * (.21 if side == 1 else .27)
                rings = [r for r in rings if r[0] < end - 8]
                rings.append((end - 7, lambda i: transition(i, 1.0)))
                def break_point(i):
                    p = profile(i, 23, 33, 8, 12.2)
                    p.z = .35 * p.x + 2.3 * sin(7 * tau * i / STEPS)
                    return p
                rings.append((end, break_point))
            else:
                rings.extend((r, lambda i, args=args: profile(i, *args)) for r, *args in STATIONS)
            ob = loft(name, rings, tip=not torn, torn=torn)
            if side < 0:
                for v in ob.data.vertices:
                    v.co.x *= -1
                    v.co.z *= -1
            parts.append(ob)
        bpy.ops.object.select_all(action='DESELECT')
        for ob in parts:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
    for obj in bpy.context.scene.objects:
        mesh = obj.data
        uv = mesh.uv_layers.new()
        for loop in mesh.loops:
            p = mesh.vertices[loop.vertex_index].co
            uv.data[loop.index].uv = (0.5 + p.z / (2*RADIUS), 0.5 + p.x / 34)
        for v in mesh.vertices:
            v.co *= .001
        mesh.update()


def verify(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = {o.name: o for o in bpy.context.scene.objects if o.type == 'MESH'}
    assert set(meshes) == {"propeller_hub", "propeller_blades", "propeller_stubs"}
    for obj in meshes.values():
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-6)
        assert all(e.is_contiguous for e in bm.edges) and bm.calc_volume(signed=True) > 0, obj.name
        assert obj.matrix_world.determinant() > 0
        for f in obj.data.polygons:
            normal = sum((obj.data.corner_normals[j].vector for j in f.loop_indices), Vector())
            assert f.normal.dot(normal) > 0, (obj.name, f.index, f.area, f.normal.dot(normal))
        print(obj.name, len(bm.faces), "triangles")
        bm.free()
    assert abs(meshes["propeller_blades"].dimensions.z * 500 - RADIUS) < .001
    assert abs(meshes["propeller_hub"].dimensions.y * 1000 - SEAT) < .001


if __name__ == "__main__":
    build()
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / TARGET.name
        bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_apply=True,
                                  export_animations=False, export_yup=True)
        verify(path)
        data = path.read_bytes()
        if "--check" in sys.argv:
            assert data == TARGET.read_bytes(), "Stale Stik propeller"
        else:
            TARGET.parent.mkdir(parents=True, exist_ok=True)
            TARGET.write_bytes(data)
        print("Stik propeller", hashlib.sha256(data).hexdigest())
