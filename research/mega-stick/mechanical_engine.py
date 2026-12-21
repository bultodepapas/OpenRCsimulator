"""MGS-17 engine details. R7 and the six installed copies share the original reed coordinates."""
import hashlib
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

R7 = "ce4519cc92c8f79ff50539502f5cee8d6db907728515a574a3bf2b3ccde3efb0"


def shorten():
    # E2. The screw and its head share one mesh. Only the upper end changes.
    screw = bpy.data.objects["Tornillo_Carb_1"]
    for v in screw.data.vertices:
        if v.co.z > -.060:
            v.co.z -= .0017
    screw.data.update()


def metering():
    # E3. The original sheet also owns the exploded-view driver. Keep its perimeter
    # as the gasket between the carburettor body and the detailed diaphragm.
    gasket = bpy.data.objects["Carburador_Membrana_Dosif"]
    for v in gasket.data.vertices:
        if v.co.y > .005:
            v.co.y = .00509
    gasket.data.update()
    cover = bpy.data.objects["Carburador_Tapa_Dosif"]
    for v in cover.data.vertices:
        if v.co.y < .00534:
            v.co.y += .00001
    cover.data.update()
    bpy.context.view_layer.update()


SCREW_X = (-.0085, .0085)
SCREW_Z = .00155


def drill(obj, leaf, side):
    """Bore a pair in leaf coordinates before the original inspection modifiers."""
    bm = bmesh.new()
    local = obj.matrix_world.inverted() @ leaf.matrix_world
    for x in SCREW_X:
        bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=.00033, radius2=.00033,
                              depth=.00224, matrix=local @ Matrix.Translation((x, -side * .00002, SCREW_Z))
                              @ Matrix.Rotation(math.pi / 2, 4, 'X'))
    mesh = bpy.data.meshes.new("Reed drill")
    bm.to_mesh(mesh)
    bm.free()
    tool = bpy.data.objects.new("Reed drill", mesh)
    bpy.context.scene.collection.objects.link(tool)
    tool.matrix_world = obj.matrix_world
    mod = obj.modifiers.new("Reed drill", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = tool
    obj.modifiers.move(len(obj.modifiers) - 1, 0)
    with bpy.context.temp_override(object=obj, active_object=obj):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(tool, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    if not obj.data.polygons:
        raise ValueError(f"Empty drilled mesh on {obj.name}")


def clamp_screw(leaf, x, side, material):
    """Low-profile socket head with a solid shank and a blind hex recess."""
    bm = bmesh.new()
    rings = []
    for radius, y, socket in ((.25, -.98, False), (.30, -.93, False), (.30, .755, False),
                              (.54, .755, False), (.60, .805, False), (.60, 1.055, False),
                              (.53, 1.115, False), (.25, 1.115, True), (.22, 1.085, True),
                              (.22, .945, True)):
        ring = []
        for i in range(36):
            a = math.tau * i / 36
            r = radius / math.cos(a % (math.pi / 3) - math.pi / 6) if socket else radius
            ring.append(bm.verts.new((x + .001 * r * math.cos(a), side * y * .001,
                                      SCREW_Z + .001 * r * math.sin(a))))
        if rings:
            prior = rings[-1]
            for i in range(36):
                bm.faces.new([prior[i-1], prior[i], ring[i], ring[i-1]])
        rings.append(ring)
    for ring in (rings[0], rings[-1]):
        bm.faces.new(ring)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new("Reed clamp screw")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(leaf.name + ("_Tornillo_1" if x < 0 else "_Tornillo_2"), mesh)
    leaf.users_collection[0].objects.link(obj)
    obj.parent = leaf
    mesh.materials.append(material)


def reed(obj, side):
    # E4. The R7 mesh is in metres even under the scaled installation parent.
    # Both tongues share the unslit foot. Move only the cantilever, not the clamp.
    bm = bmesh.new()
    rows = []
    length = max(v.co.z for v in obj.data.vertices) * 1000
    for z in [.8] + [2.4 + (length - 2.4) * i / 8 for i in range(9)]:
        rows.append([bm.verts.new(Vector((x, side * .005, z)) * .001) for x in (-9.5, -.12, .12, 9.5)])
    for i, (row, following) in enumerate(zip(rows, rows[1:])):
        for j in (0, 1, 2):
            if i and j == 1:
                continue
            bm.faces.new([row[j], row[j+1], following[j+1], following[j]])
    out = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    bmesh.ops.translate(bm, vec=(0, side * .00035, 0), verts=[v for v in out["geom"] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    prefix = obj.name.split("Valvula_")[0]
    drill(obj, obj, side)
    drill(bpy.data.objects[prefix + "Valvula_Laminas_Jaula"], obj, side)
    obj.shape_key_add(name="Seated")
    key = obj.shape_key_add(name="Reed lift")
    for point in key.data:
        distance = max(0, point.co.z - .0024)
        angle = .22 * distance / (length * .001 - .0024)
        point.co.y += side * distance * math.sin(angle)
        point.co.z -= distance * (1 - math.cos(angle))

    previous = obj.animation_data.drivers.find("rotation_euler", index=0)
    driver = key.driver_add("value").driver
    for source in previous.driver.variables:
        var = driver.variables.new()
        var.name = source.name
        var.type = source.type
        var.targets[0].id = source.targets[0].id
        var.targets[0].data_path = source.targets[0].data_path
    driver.expression = "(0.3 + 0.7*t)*max(0.0, sin(a))"
    obj.driver_remove("rotation_euler", 0)
    obj.rotation_euler.x = side * .61073

    # One hold-down strip and two low screw heads on each outside face.
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation((0, side * .000555, SCREW_Z))
                          @ Matrix.Diagonal((.019, .0004, .0015, 1)))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.000055, segments=3, affect='EDGES')
    mesh = bpy.data.meshes.new("Reed retainer")
    bm.to_mesh(mesh)
    bm.free()
    bar = bpy.data.objects.new(obj.name + "_Retenedor", mesh)
    obj.users_collection[0].objects.link(bar)
    bar.parent = obj
    steel = bpy.data.objects[prefix + "Tornillo_Carb_1"].active_material
    mesh.materials.append(steel)
    bpy.context.view_layer.update()
    drill(bar, obj, side)
    for x in SCREW_X:
        clamp_screw(obj, x, side, steel)


def details(prefix=""):
    bpy.context.scene["mount_centres_mm"] = [70, 70]
    bpy.data.objects[prefix + "Brida_Montaje"]["mount_centres_mm"] = [70, 70]
    for suffix, sign in (("N", -1), ("P", 1)):
        reed(bpy.data.objects[prefix + "Valvula_Laminas_Petalo_" + suffix], sign)
    bpy.context.view_layer.update()


def save(destination):
    output = Path(destination).resolve()
    if output.suffix.lower() != ".blend" or output.exists():
        raise ValueError("Specify an unused .blend output path")
    output.parent.mkdir(parents=True, exist_ok=True)
    if 'FINISHED' not in bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True, relative_remap=True):
        raise RuntimeError(f"Could not save {output}")


if __name__ == "__main__":
    if hashlib.sha256(Path(bpy.data.filepath).read_bytes()).hexdigest() != R7:
        raise ValueError("Expected the pinned R7 engine")
    shorten()
    metering()
    details()
    save(sys.argv[sys.argv.index("--") + 1])
