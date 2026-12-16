"""Export the display-only GP123 insert from an unmodified owner file.

Blender 5.2.2 -b --factory-startup --disable-autoexec GP123_Walbro_WJ71_R7_Escala_Real.blend
  --python-exit-code 1 -P tools/skins/build_big_gasser_diamond.py -- output.glb

Use the standalone 1:1 GP123 V2 from GP123_Ultra_Stick_Escala_Real_1a1.zip.
Its LEEME.txt pins the source and reference dimensions. Use a working copy.
Keep the exterior, ignition, exhaust and WJ-71 controls. Omit cutaway modifiers,
enclosed internals and the donor's propeller, spinner and firewall.
"""
import hashlib
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

SOURCE = "ce4519cc92c8f79ff50539502f5cee8d6db907728515a574a3bf2b3ccde3efb0"


# Individual limits keep the WJ-71 silhouette and brass details readable
# without carrying the source threads, full bevels or diaphragm mechanisms.
WALBRO = {
    "Carburador_Cuerpo": 2600, "Carburador_Admision": 650,
    "Carburador_Placa": 780, "Carburador_Tapa": 850, "Carburador_Tapa_Dosif": 560,
    "Carburador_Membrana": 88, "Carburador_Membrana_Dosif": 88,
    "Carburador_Resortes": 720, "Carburador_Racor": 220, "Carburador_Agujas": 550,
    "Carburador_Estrangulador": 490, "Carburador_Acelerador": 360,
    "WJ71 · placa 123CBP · GP": 760, "WJ71 · palanca estampada con retorno": 640,
    "WJ71 · arandela de horquilla": 90, "WJ71 · diafragma de bomba": 88,
    "WJ71 · R7 inserto del surtidor principal": 72,
}


def budget(name):
    if name in WALBRO:
        return WALBRO[name]
    if name.startswith(("WJ71 · tornillo Phillips", "WJ71 · fijación", "Tornillo_Carb_")):
        return 150
    if name.startswith(("WJ71 · asiento", "WJ71 · R7 punta de aguja")):
        return 48
    if name in ("Cilindro_D", "Cilindro_I"):
        return 4800
    if name in ("Carter_Delantero", "Carter_Trasero"):
        return 1450
    if name.startswith("Silenciador_") or name == "Buje_Helice":
        return 850
    if name in ("Cable_AT_D", "Cable_AT_I", "Cable_Sensor"):
        return 450
    if name in ("Encendido_Modulo", "Brida_Montaje", "Sensor_Encendido", "Cable_Casquillo"):
        return 180
    if name.startswith(("Bujia_", "Capuchon_Bujia_", "Separador_")):
        return 140
    if name.startswith(("Tornillo_Cil_", "Tornillo_Carter_")):
        return 72
    return 0


def fit_ignition(obj, name):
    # The Ultra Stick's CDI and cable bends stand proud of the Big Gasser cowl.
    # Lower the module 8 mm and tuck the leads inside the plug caps' envelope.
    if name == "Encendido_Modulo":
        obj.location.z -= 0.008
    elif name == "Cable_Sensor":
        # The donor's loose sensor connector would hang outside the engine.
        # Route the last bend back to the CDI, keeping the 16-sided tube.
        obj.data = obj.data.copy()
        vertices = obj.data.vertices
        for first in range(0, len(vertices), 16):
            ring = vertices[first:first+16]
            centre = sum((v.co for v in ring), Vector()) / len(ring)
            t = min(1.0, max(0.0, (centre.x-0.03)/0.116))
            offset = Vector((-0.117*t*t, 0.052*t, t*(0.068-centre.z)))
            for vertex in ring:
                vertex.co += offset
    elif name.startswith("Cable_AT_"):
        obj.data = obj.data.copy()
        vertices = obj.data.vertices
        # The pinned source uses 14 vertices per cross section. Move each
        # centre line as a unit so the insulation retains its circular profile.
        for first in range(0, len(vertices), 14):
            ring = vertices[first:first+14]
            centre = sum((v.co for v in ring), Vector()) / len(ring)
            bend = max(0.0, abs(centre.x)-0.137)
            offset = math.copysign(bend-0.010*math.tanh(bend/0.010), centre.x)
            drop = 0.008 * min(1.0, max(0.0, (centre.y-0.04)/0.05))
            for vertex in ring:
                vertex.co -= Vector((offset, 0, drop))


# The flight renderer can have no sky reflections. Leave enough diffuse
# response for the metals to retain their colour in that environment.
FINISHES = (("GP123_Cast", 0.57, 0.54), ("GP123_Machined", 0.66, 0.26),
            ("GP123_Insulators", 0.0, 0.54))


def finish(material):
    inputs = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
    slot = int(inputs["Roughness"].default_value < 0.4) if inputs["Metallic"].default_value > 0.4 else 2
    # Long, flat triangles in the pressed covers would otherwise spread the
    # screw holes' occlusion across the entire face.
    pressed = "chapa prensada" in material.name
    return slot, tuple(inputs["Base Color"].default_value[:3]), pressed


def shade(mesh):
    # Bake short-range occlusion into vertex colours, particularly between
    # cooling fins. No runtime texture or ambient occlusion setting required.
    tree = BVHTree.FromPolygons([v.co for v in mesh.vertices],
                               [p.vertices[:] for p in mesh.polygons], all_triangles=True)
    samples = [Vector((math.cos(i*2.4), math.sin(i*2.4), 1.0)).normalized() for i in range(10)]
    for v in mesh.vertices:
        rotation = v.normal.to_track_quat('Z', 'Y')
        origin = v.co + v.normal*0.00015
        hits = sum(tree.ray_cast(origin, rotation @ d, 0.012)[0] is not None for d in samples)
        yield 1.0 - 0.88*hits/len(samples)


def verify_dimensions():
    def extent(name, axis, outer):
        obj = bpy.data.objects[name]
        return outer((obj.matrix_world @ v.co)[axis] for v in obj.data.vertices)

    span = extent("Cilindro_D", 0, max) - extent("Cilindro_I", 0, min)
    depth = extent("Brida_Montaje", 1, max) - extent("Buje_Helice", 1, min)
    if abs(span - 0.2535) > 1e-5 or abs(depth - 0.1575) > 1e-5:
        raise ValueError(f"Unexpected R7 dimensions in metres: {span}, {depth}")


def build(output):
    if hashlib.sha256(Path(bpy.data.filepath).read_bytes()).hexdigest() != SOURCE:
        raise ValueError("Expected the original GP123 assembly")
    if output.suffix != ".glb":
        raise ValueError("Pass a .glb destination")
    verify_dimensions()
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
        fit_ignition(copy, obj.name)
        parts.append(copy)
        obj.data.calc_loop_triangles()
        collapse = copy.modifiers.new("Display LOD", "DECIMATE")
        collapse.ratio = min(1.0, limit / len(obj.data.loop_triangles))
    # Retain the owner's cover inscription as a thin face, without its
    # microscopic rounded bevel. It shares the machined-metal draw.
    marking = bpy.data.objects["WJ71 · marcado Walbro"]
    label = bpy.data.objects.new("Display_Walbro", marking.data.copy())
    bpy.context.scene.collection.objects.link(label)
    label.matrix_world = marking.matrix_world
    label.data.resolution_u = 3
    label.data.extrude = label.data.bevel_depth = 0.0
    label.data.fill_mode = 'FRONT'
    label.location.y -= 0.00012
    graph = bpy.context.evaluated_depsgraph_get()
    parts.append(label)
    verts, faces, finishes = [], [], []
    for obj in parts:
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.to_mesh() if obj == label else evaluated.data
        mesh.calc_loop_triangles()
        start = len(verts)
        # The donor prop plane is at Y=-110 mm. In Godot, local +Z faces aft.
        for vertex in mesh.vertices:
            position = evaluated.matrix_world @ vertex.co
            verts.append(Vector((-position.x, -position.y - 0.110, position.z)))
        slots = {i: finish(m) for i, m in enumerate(mesh.materials) if m is not None}
        if obj == label:
            slots = {0: (1, (0.075, 0.08, 0.09), True)}
        for tri in mesh.loop_triangles:
            faces.append(tuple(start+i for i in tri.vertices))
            finishes.append(slots[tri.material_index])
    if not 26000 <= len(faces) <= 36000:
        raise ValueError(f"Unexpected GP123 triangle count: {len(faces)}")
    # One mesh shared by both variants. Diamond ignores the vertex colours.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh = bpy.data.meshes.new("GP123")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    for name, metallic, roughness in FINISHES:
        material = bpy.data.materials.new(name)
        inputs = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
        inputs["Metallic"].default_value = metallic
        inputs["Roughness"].default_value = roughness
        inputs["Base Color"].default_value = (1, 1, 1, 1)
        mesh.materials.append(material)
    colours = mesh.color_attributes.new(name="Finish", type='BYTE_COLOR', domain='CORNER')
    light = list(shade(mesh))
    for face, (slot, colour, pressed) in zip(mesh.polygons, finishes, strict=True):
        face.material_index = slot
        for loop in face.loop_indices:
            ao = light[mesh.loops[loop].vertex_index] * (0.69 if slot == 0 else 1.0)
            if pressed:
                ao = 0.78 + 0.22*ao
            colours.data[loop].color = (*[c*ao for c in colour], 1.0)
    mesh.validate()
    mesh.update()
    # Smooth cylindrical parts without blending across the fin edges.
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(35))
    node = bpy.data.objects.new("GP123", mesh)
    bpy.context.collection.objects.link(node)
    weighted = node.modifiers.new("Flat machined faces", "WEIGHTED_NORMAL")
    weighted.keep_sharp = True
    result = bpy.ops.export_scene.gltf(export_apply=True, filepath=str(output), export_format="GLB",
        export_yup=True, export_vertex_color="ACTIVE", export_animations=False, export_texcoords=False,
        export_skins=False, export_morph=False, export_cameras=False, export_lights=False)
    if result != {"FINISHED"}:
        raise RuntimeError(result)
    print(output, len(mesh.polygons), "triangles", hashlib.sha256(output.read_bytes()).hexdigest())


if __name__ == "__main__":
    build(Path(sys.argv[sys.argv.index("--")+1]).resolve())
