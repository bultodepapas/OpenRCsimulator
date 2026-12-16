"""Export the display-only GP123 insert from an unmodified owner file.

Blender 5.2.2 -b --factory-startup --disable-autoexec motor_gp123.blend
  --python-exit-code 1 -P tools/skins/build_big_gasser_diamond.py -- output.glb

Source SHA-256 from assets/source-deliveries/recovered-aircraft-blends/manifest.csv,
Sbach 342, motor_gp123/motor_gp123.blend. Use a working copy. The owner delivery
is not tracked. Keep the source crankcase intact (ignore the cutaway modifiers),
remove the demonstration prop, firewall, microscopic hardware and cutters.
"""
import hashlib
import sys
from pathlib import Path

import bpy
from mathutils import Vector

SOURCE = "6b2315308fb278b27a03a2c03863b74dc0841b167a6af582f163917fa212ee2e"


def budget(name):
    if name in ("Cilindro_D", "Cilindro_I"):
        return 2900
    if name in ("Carter_Delantero", "Carter_Trasero"):
        return 950
    if name in ("Buje_Helice", "Ciguenal", "Brida_Montaje", "Carburador_Cuerpo",
                "Carburador_Admision", "Piston_D", "Piston_I", "Biela_I", "Biela_D"):
        return 300
    if name.startswith(("Silenciador_", "Bujia_", "Capuchon_Bujia_", "Separador_", "Tornillo_Cil_")):
        return 120
    return 0


def build(output):
    if hashlib.sha256(Path(bpy.data.filepath).read_bytes()).hexdigest() != SOURCE:
        raise ValueError("Expected the original GP123 assembly")
    if output.suffix != ".glb":
        raise ValueError("Pass a .glb destination")
    # Simplify separately so both fin stacks keep their silhouette.
    parts = []
    for obj in list(bpy.context.scene.objects):
        limit = budget(obj.name)
        if not limit or obj.type != "MESH":
            continue
        # Detached copies also include parts hidden in the donor animation.
        copy = bpy.data.objects.new("Display_" + obj.name, obj.data)
        bpy.context.scene.collection.objects.link(copy)
        copy.matrix_world = obj.matrix_world
        parts.append(copy)
        obj.data.calc_loop_triangles()
        collapse = copy.modifiers.new("Display LOD", "DECIMATE")
        collapse.ratio = min(1.0, limit / len(obj.data.loop_triangles))
    graph = bpy.context.evaluated_depsgraph_get()
    verts, faces = [], []
    for obj in parts:
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.data
        mesh.calc_loop_triangles()
        start = len(verts)
        # The donor prop plane is at Y=-110 mm. In Godot, local +Z faces aft.
        for vertex in mesh.vertices:
            position = evaluated.matrix_world @ vertex.co
            verts.append(Vector((-position.x, -position.y - 0.110, position.z)))
        faces.extend(tuple(start+i for i in tri.vertices) for tri in mesh.loop_triangles)
    if not 8000 <= len(faces) <= 16000:
        raise ValueError(f"Unexpected GP123 triangle count: {len(faces)}")
    # A single flat-shaded surface with no textures, animation or live modifiers.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh = bpy.data.meshes.new("GP123")
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    mesh.materials.append(bpy.data.materials.new("GP123_Crystal"))
    node = bpy.data.objects.new("GP123", mesh)
    bpy.context.collection.objects.link(node)
    result = bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB",
        export_yup=True, export_animations=False, export_texcoords=False,
        export_skins=False, export_morph=False, export_cameras=False, export_lights=False)
    if result != {"FINISHED"}:
        raise RuntimeError(result)
    print(output, len(faces), "triangles", hashlib.sha256(output.read_bytes()).hexdigest())


if __name__ == "__main__":
    build(Path(sys.argv[sys.argv.index("--")+1]).resolve())
