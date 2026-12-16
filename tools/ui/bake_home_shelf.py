"""UI-25-R3. Bake the immutable T12D and original field kit for the Home workbench.

Run in factory-startup Blender 5.2.2 with --python-exit-code 1 --python
tools/ui/bake_home_shelf.py -- /path/to/shelf.bin, then package_home_shelf.gd.
Author in millimetres, Z up, facing -Y. No external textures or live rig.
"""
from math import cos, pi, radians, sin
from pathlib import Path
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/source-deliveries/radiolink-t12d/Radiolink_T12D.blend"
STEEL = "b4babe"
RUBBER = "24262a"
CASE = "373d43"
RED = "c25532"
positions, normals, colors = bytearray(), bytearray(), bytearray()


def move(x, y, z, yaw=0):
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(radians(yaw), 4, 'Z')


def emit(mesh, frame, paint):
    mesh.transform(frame)
    bmesh.ops.triangulate(mesh, faces=list(mesh.faces))
    mesh.normal_update()
    # Bevel can return faces in allocator order. Keep clockwise winding while
    # choosing a stable first corner and order for each component.
    triangles = []
    for f in mesh.faces:
        col = paint[f.material_index] if isinstance(paint, list) else paint
        rgba = bytes.fromhex(col) + bytes([230 if col == STEEL else 255])
        if f.calc_area() < 0.00001:
            continue
        corners = [tuple(v.co) for v in reversed(f.verts)]
        start = corners.index(min(corners))
        triangles.append((corners[start:] + corners[:start], tuple(f.normal), rgba))
    for corners, (nx, ny, nz), rgba in sorted(triangles):
        for x, y, z in corners:
            positions.extend(struct.pack('<3f', x / 1000, z / 1000, -y / 1000))
            normals.extend(struct.pack('<3f', nx, nz, -ny))
            colors.extend(rgba)
    mesh.free()


def block(frame, center, size, paint, edge=0):
    mesh = bmesh.new()
    bmesh.ops.create_cube(mesh, size=1)
    bmesh.ops.scale(mesh, vec=Vector(size), verts=list(mesh.verts))
    if edge:
        bmesh.ops.bevel(mesh, geom=list(mesh.edges), offset=edge, segments=1, affect='EDGES')
    emit(mesh, frame @ Matrix.Translation(center), paint)


def rod(frame, a, b, radius, paint, sides=8):
    axis = Vector(b) - Vector(a)
    mesh = bmesh.new()
    bmesh.ops.create_cone(mesh, cap_ends=True, segments=sides, radius1=radius,
                          radius2=radius, depth=axis.length)
    emit(mesh, frame @ Matrix.Translation(Vector(a) + axis * 0.5)
         @ axis.to_track_quat('Z', 'Y').to_matrix().to_4x4(), paint)


def toolbox():
    frame = move(-361, -13, 0, -4)
    # Moulded feet, rub rails, gasket, raised lid and handle well.
    block(frame, (0, 0, 94), (456, 246, 172), CASE, 16)
    for x in (-179, 179):
        for y in (-91, 91):
            block(frame, (x, y, 7), (65, 42, 14), RUBBER, 3)
    for z, width, depth, height, color in [(23, 465, 254, 22, RUBBER), (170, 470, 262, 24, RUBBER),
                                           (185, 474, 265, 12, "873519"), (207, 470, 261, 38, RED),
                                           (226, 285, 85, 5, "78341f")]:
        block(frame, (0, 0, z), (width, depth, height), color, min(9, height * 0.35))
    for side in (-1, 1):
        for x in (-199, -172, -82, 82, 172, 199):
            block(frame, (x, side * 123, 96), (13, 13, 130), "494f54", 4)
        for y in (-87, -61, 61, 87):
            block(frame, (side * 228, y, 95), (12, 12, 132), CASE, 3)
        block(frame, (side * 229, 0, 119), (15, 105, 32), RUBBER, 6)
        block(frame, (side * 235, 0, 135), (21, 117, 14), CASE, 4)
        block(frame, (0, side * 84, 226), (416, 48, 8), "db6942", 3)
        # Front over-centre clips, hinge barrels on the back.
        x = side * 136
        block(frame, (x, -131, 168), (51, 14, 74), RUBBER, 4)
        block(frame, (x, -142, 162), (38, 10, 49), STEEL, 3)
        block(frame, (x, -148, 167), (25, 3, 14), "717b84")
        # The latch hooks onto the lid barrel and pivots at the lower pin.
        for end in (-1, 1):
            block(frame, (x + end * 15, -139, 189), (5, 17, 18), STEEL)
            rod(frame, (x + end * 10, -147, 152), (x + end * 10, -150, 152), 3, "56616d")
        for z in (141, 191):
            rod(frame, (x - 21, -145, z), (x + 21, -145, z), 5, STEEL)
        rod(frame, (x - 38, 132, 179), (x + 38, 132, 179), 9, RUBBER)
        rod(frame, (x - 16, 132, 179), (x + 16, 132, 179), 10, STEEL)
        block(frame, (side * 99, 0, 235), (38, 49, 24), RUBBER, 5)
        rod(frame, (side * 99, -27, 237), (side * 99, 27, 237), 7, STEEL)
        block(frame, (side * 99, 0, 259), (20, 25, 55), CASE, 5)
    block(frame, (0, 0, 283), (216, 32, 25), RUBBER, 7)
    block(frame, (0, 0, 283), (137, 35, 28), CASE, 7)
    block(frame, (0, -128, 111), (125, 11, 43), RUBBER, 4)
    for x in (-33, -16, 1):
        block(frame, (x, -134, 111), (10, 2, 20), RED)
    block(frame, (31, -134, 111), (31, 2, 20), "e1d8bb")


def transmitter():
    with bpy.data.libraries.load(str(SOURCE), link=False) as (src, dst):
        dst.objects = list(src.objects)
    for obj in dst.objects:
        bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.update()
    root = bpy.data.objects["T12D_root"]
    # A foam stand supports the case, with its display visible over the lip.
    stand = move(22, -18, 0, 24)
    block(stand, (0, 0, 9), (206, 186, 18), RUBBER, 6)
    block(stand, (0, -82, 26), (189, 17, 23), CASE, 4)
    block(stand, (0, 65, 54), (117, 31, 89), CASE, 6)
    tilt = Matrix.Rotation(radians(-26), 4, 'X') @ Matrix.Scale(1000, 4)
    parts = []
    for obj in sorted(root.children_recursive, key=lambda part: part.name):
        if obj.type not in ('MESH', 'CURVE') or max(obj.dimensions) < 0.010:
            continue
        if obj.name in ("Rejilla_altavoz", "Bahia_pines") or obj.name.endswith("_marcas"):
            continue
        for mod in list(obj.modifiers):
            if mod.type in {'BEVEL', 'WEIGHTED_NORMAL'}:
                obj.modifiers.remove(mod)
        if obj.type == "CURVE":
            deps = bpy.context.evaluated_depsgraph_get()
            converted = bpy.data.meshes.new_from_object(obj.evaluated_get(deps))
            part = bpy.data.objects.new("Trim", converted)
            bpy.context.scene.collection.objects.link(part)
            part.matrix_world = obj.matrix_world
            obj = part
        if len(obj.data.polygons) > 3:
            merge = obj.modifiers.new("Merge flat panels", 'DECIMATE')
            merge.decimate_type = 'DISSOLVE'
            merge.angle_limit = radians(9)
            merge.delimit = {'MATERIAL'}
        obj.modifiers.new("Tessellate", 'TRIANGULATE')
        budget = 690 if obj.name == "Carcasa_principal" else 28
        graph = bpy.context.evaluated_depsgraph_get()
        count = len(obj.evaluated_get(graph).data.polygons)
        if count > budget:
            obj.modifiers.new("Shelf detail", 'DECIMATE').ratio = budget / count
        mesh = bmesh.new()
        mesh.from_object(obj, bpy.context.evaluated_depsgraph_get())
        mesh.transform(tilt @ obj.matrix_world)
        colors_by_slot = []
        for slot in obj.material_slots:
            mat = slot.material
            node = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
            rgb = node.inputs['Base Color'].default_value
            swatch = ''.join(f'{round(255 * c ** (1 / 2.2)):02x}' for c in rgb[:3])
            colors_by_slot.append({"Pantalla_LCD": "40565b", "Cromo": STEEL,
                                   "Acero_satinado": "88969e"}.get(mat.name, swatch))
        parts.append((mesh, colors_by_slot))
    bounds = [v.co for mesh, _ in parts for v in mesh.verts]
    width = max(p.x for p in bounds) - min(p.x for p in bounds)
    if not 165 < width < 185:
        raise ValueError("Check the delivered transmitter scale")
    frame = stand @ move(0, -75 - min(p.y for p in bounds), 18 - min(p.z for p in bounds))
    for mesh, paint in parts:
        emit(mesh, frame, paint)


def starter():
    # Turn the motor housing and hollow rubber drive cup on the same axis.
    frame = move(422, -79, 47, -22)
    profile = [(-104, 0, RUBBER), (-104, 29, "dda348"), (-99, 34, "edae47"),
               (-77, 34, "eca243"), (-77, 35, STEEL), (-72, 35, STEEL),
               (-72, 34, "e4e3d9"), (53, 34, "e4e3d9"), (55, 35, STEEL),
               (59, 35, STEEL), (61, 42, "e79b31"), (67, 47, "ffc25c"),
               (73, 47, "e89c26"), (87, 35, "edac47"), (88, 17, "cd8124"),
               (94, 17, RUBBER), (94, 22, STEEL), (118, 22, STEEL),
               (119, 23, RUBBER), (132, 23, "353537"), (133, 18, RUBBER),
               (121, 12, "191a1b"), (117, 0, "101213")]
    mesh = bmesh.new()
    last = []
    for i, (x, r, _) in enumerate(profile):
        ring = [mesh.verts.new((x, r * cos(j * pi / 8), r * sin(j * pi / 8)))
                for j in range(16 if r else 1)]
        if last:
            for j in range(16):
                loop = [last[j % len(last)], last[(j + 1) % len(last)],
                        ring[(j + 1) % len(ring)], ring[j % len(ring)]]
                mesh.faces.new(list(dict.fromkeys(loop))).material_index = i
        last = ring
    emit(mesh, frame, [color for _, _, color in profile])
    # Paddle switch, rubber rests and a warm enamel identification plate.
    block(frame, (-13, 0, -37), (146, 23, 12), RUBBER, 4)
    block(frame, (-90, 0, -38), (26, 29, 18), "e7a44c", 3)
    plate = frame @ Matrix.Rotation(radians(-24), 4, 'X')
    block(plate, (-11, -34, 0), (91, 3, 27), "bb852e", 1)
    for z, width in ((7, 77), (0, 66), (-6, 43)):
        block(plate, (-11, -36, z), (width, 1, 3), CASE)
    for side, color in [(-1, "c53826"), (1, RUBBER)]:
        rod(frame, (-114, side * 15, 0), (-104, side * 15, 0), 5, STEEL)
        # Leads lie in two loose turns behind the starter, with insulated plugs.
        points = [frame @ Vector((-114, side * 15, 0)), Vector((262, -24 + side * 12, 32))]
        for j in range(35):
            a = pi + j * pi / 9
            points.append(Vector((388 + (150 - j + side * 5) * cos(a),
                                  88 + (80 - j + side * 5) * sin(a), 3 + 0.19 * j)))
        points.append(Vector((199, 118 + side * 12, 5)))
        for a, b in zip(points, points[1:]):
            rod(Matrix.Identity(4), a, b, 2.6, color, 5)
        tip = points[-1]
        rod(Matrix.Identity(4), tip, tip + Vector((-32, 0, 0)), 5, color)
        rod(Matrix.Identity(4), tip + Vector((-32, 0, 0)), tip + Vector((-45, 0, 0)), 2, "cea95c")


if __name__ == "__main__":
    for item in (toolbox, transmitter, starter):
        start = len(positions)
        item()
        print(item.__name__, (len(positions) - start) // 36, "triangles")
    Path(sys.argv[sys.argv.index("--") + 1]).write_bytes(positions + normals + colors)
