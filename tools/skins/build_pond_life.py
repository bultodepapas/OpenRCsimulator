"""Glasswater Garden. Run in a factory-startup Blender with --background --python."""
from math import radians
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "app/assets/vehicle-paints/rc-blimp-5m/pond_life.glb"
WORK = ROOT / "tmp/glasswater-garden"
WORK.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
material = bpy.data.materials.new("Candy enamel")
material.use_nodes = True
nodes = material.node_tree.nodes
pigment = nodes.new("ShaderNodeVertexColor")
pigment.layer_name = "Pigment"
bsdf = nodes.get("Principled BSDF")
material.node_tree.links.new(pigment.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.31
mesh = bmesh.new()
colors = mesh.verts.layers.float_color.new("Pigment")
INK, WHITE, GOLD, ORANGE = "160d28", "fffef0", "ffcf12", "ff6310"


def part(center, size, color, angles=(0, 0, 0), segments=12):
    """Ellipsoid, in metres. Blender +Y becomes Godot -Z."""
    transform = (Matrix.Translation(center) @ Euler(tuple(map(radians, angles))).to_matrix().to_4x4()
                 @ Matrix.Diagonal((*size, 1.0)))
    verts = bmesh.ops.create_uvsphere(mesh, u_segments=segments, v_segments=segments//2,
                                      radius=1, matrix=transform)["verts"]
    for vert in verts:
        rgb = color(vert.co) if callable(color) else color
        vert[colors] = (*[pow(x/255, 2.2) for x in bytes.fromhex(rgb)], 1.0)


def finish(name):
    global mesh, colors
    data = bpy.data.meshes.new(name)
    for face in mesh.faces:
        face.smooth = True
    mesh.to_mesh(data)
    mesh.free()
    assert not data.validate() and len(data.color_attributes) == 1
    data.materials.append(material)
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    print(name, "dimensions", tuple(round(v, 4) for v in obj.dimensions), "triangles",
          sum(len(p.vertices)-2 for p in data.polygons))
    mesh = bmesh.new()
    colors = mesh.verts.layers.float_color.new("Pigment")
    return obj


# Weighted bottom sits just below the surface. Raised tail and two-lobed bill.
part((0, 0, .034), (.105, .152, .082), GOLD, segments=24)
part((0, -.109, .072), (.063, .066, .033), GOLD, (-34, 0, 0))
part((0, .071, .138), (.091, .088, .091), "ffe12a", segments=24)
part((0, .157, .122), (.057, .056, .017), "ee530c", (5, 0, 0))
part((0, .159, .136), (.058, .057, .019), "ff8012", (-4, 0, 0))
for s in (-1, 1):
    part((s*.094, -.022, .056), (.025, .082, .038), "ffb40b", (-12, 0, 0), 16)
    part((s*.063, .13, .16), (.014, .014, .017), INK, segments=16)
    part((s*.069, .138, .167), (.005,)*3, WHITE)
    part((s*.076, .112, .131), (.012, .021, .009), "ff8341", (0, 0, -s*29))
duck = finish("Duck")


def scales(p):
    if p.z < -.024:
        return "ffebad"
    if -.032 < p.y + .3*p.z < -.008 or .041 < p.y - .4*p.z < .057:
        return WHITE
    return "ff5714" if p.z > 0 else "ff9321"


part((0, 0, 0), (.044, .108, .06), scales, segments=24)
part((0, -.015, .055), (.007, .047, .021), ORANGE, (-15, 0, 0))
for s in (-1, 1):
    part((s*.032, .065, .01), (.009, .011, .011), INK)
    part((s*.038, .07, .014), (.003,)*3, WHITE, segments=8)
    part((s*.039, -.015, -.016), (.021, .037, .007), GOLD, (15, 0, -s*27))
fish = finish("Koi")
for s in (-1, 1):
    part((0, -.027, s*.017), (.009, .049, .019), "ff7410", (-s*32, 0, 0))
tail = finish("Fan")
part((0, 0, 0), (.022, .032, .022), INK)
part((0, -.008, 0), (.023, .009, .023), GOLD)
for s in (-1, 1):
    part((s*.013, .023, .006), (.012, .012, .014), "fe485d")
    part((s*.015, .032, .01), (.005,)*3, WHITE, segments=8)
fly = finish("Fly")
part((.031, -.009, 0), (.036, .017, .005), "acfaff", (0, 0, -25))
wing = finish("Wing")
mesh.free()

# All five mesh origins are animation pivots. Keep the inspection layout out of the GLB.
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_apply=True,
                          export_yup=True, export_animations=False, export_texcoords=False)
duck.location.x = -.35
tail.location.y = -.09
fly.location.x = wing.location.x = .27
wing.location.z = .017
other = wing.copy()
bpy.context.collection.objects.link(other)
other.rotation_euler.y = radians(180)
bpy.ops.wm.save_as_mainfile(filepath=str(WORK / "pond-life.blend"))
