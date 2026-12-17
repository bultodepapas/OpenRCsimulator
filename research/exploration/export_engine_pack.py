"""XPL-05: export the GP123 V2 + Walbro WJ-71 exploration pack from the owner's 1:1 engine file.

    blender -b --factory-startup --disable-autoexec engines/GP123_Walbro_WJ71_R7_Escala_Real.blend \
        --python research/exploration/export_engine_pack.py -- [--check]

Writes app/assets/exploration/gp123-wj71/gp123-wj71.glb and app/data/exploration/gp123-wj71.json
(format openrc-exploration v1). Every visible part of the installed engine becomes one named node at its
assembled pose. Its explode vector is measured, not guessed: the file's own `despiece` control is driven
from 0 to 1 and each part's displacement is recorded in the model frame (metres, glTF axes).
Heavy parts are decimated to keep the slice interactive; names, pivots and materials are preserved.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import sys
import unicodedata

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glossary import label  # noqa: E402

GENERATOR = "research/exploration/export_engine_pack.py"
SOURCE_SHA256 = "ce4519cc92c8f79ff50539502f5cee8d6db907728515a574a3bf2b3ccde3efb0"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GLB = os.path.join(ROOT, "app/assets/exploration/gp123-wj71/gp123-wj71.glb")
PACK = os.path.join(ROOT, "app/data/exploration/gp123-wj71.json")
RES_GLB = "res://assets/exploration/gp123-wj71/gp123-wj71.glb"
CONTROL = "Control_Motor"
EXCLUDED_COLLECTIONS = {"LD_Lookdev", "Cortadores"}
EFFECT_PARTS = {"Chispa_D", "Chispa_I"}  # spark meshes: shown only by the ignition lab
DECIMATE_ABOVE = 2000
DECIMATE_RATIO = 0.33
# Godot frame: +X right, +Y up, nose -Z. The engine file has the propeller toward Blender -Y, which glTF
# export would place at +Z; the root therefore turns 180 degrees about the vertical, and model coordinates
# below are Blender (x, y, z) -> (-x, z, y).
ASSEMBLIES = (  # (name prefix or exact, assembly)
    ("WJ71", "carburettor"), ("Carburador", "carburettor"), ("Junta_Adm", "carburettor"),
    ("Valvula_Laminas", "intake"), ("Tornillo_Carb", "carburettor"), ("Tornillo_Dosif", "carburettor"),
    ("Tornillo_Bomba", "carburettor"),
    ("Helice", "propeller"), ("Cono_Helice", "propeller"), ("Buje", "propeller"), ("Tornillo_Buje", "propeller"),
    ("Arandela_Buje", "propeller"), ("Tuerca_Buje", "propeller"), ("Chaveta_Buje", "propeller"),
    ("Arandela_Central", "propeller"), ("Tuerca_Central", "propeller"),
    ("Piston", "rotating"), ("Biela", "rotating"), ("Ciguenal", "rotating"), ("Contrapeso", "rotating"),
    ("Rodamiento", "rotating"), ("Iman_Encendido", "ignition"),
    ("Bujia", "ignition"), ("Capuchon", "ignition"), ("Cable", "ignition"), ("Sensor", "ignition"),
    ("Encendido", "ignition"), ("Chispa", "ignition"), ("Tornillo_CDI", "ignition"), ("Tuerca_CDI", "ignition"),
    ("Arandela_CDI", "ignition"), ("Tornillo_Sensor", "ignition"),
    ("Silenciador", "exhaust"), ("Junta_Escape", "exhaust"), ("Tornillo_Escape", "exhaust"),
    ("Separador", "mount"), ("Cortafuegos", "mount"), ("Refuerzo_Cortafuegos", "mount"), ("Cuna", "mount"),
    ("Tornillo_Bancada", "mount"), ("Tornillo_Cortafuegos", "mount"), ("Arandela_Cortafuegos", "mount"),
    ("Brida", "crankcase"), ("Tornillo_Brida", "crankcase"),
    ("Cilindro", "cylinders"), ("Junta_D", "cylinders"), ("Junta_I", "cylinders"), ("Tornillo_Cil", "cylinders"),
    ("Carter", "crankcase"), ("Junta_Carter", "crankcase"), ("Reten", "crankcase"), ("Tornillo_Carter", "crankcase"),
    ("Tornillo_Tapa", "crankcase"),
)
ASSEMBLY_ORDER = ("crankcase", "rotating", "cylinders", "intake", "carburettor", "ignition", "exhaust", "mount",
                  "propeller")


def file_sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def slug(name):
    text = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    text = re.sub(r"[^A-Za-z0-9]+", "_", text).strip("_").lower()
    return text or "part"


def assembly(name):
    for prefix, label in ASSEMBLIES:
        if name.startswith(prefix):
            return label
    return "crankcase"


def settle(control, **values):
    for key, value in values.items():
        control[key] = value
    control.update_tag()
    bpy.context.scene.frame_set(bpy.context.scene.frame_current)
    bpy.context.view_layer.update()


def scalar(obj, key):
    value = obj.get(key)
    return value if isinstance(value, (int, float, str)) else None


def main():
    check = "--check" in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else False
    source = bpy.data.filepath
    if file_sha256(source) != SOURCE_SHA256:
        raise SystemExit("unpinned engine source: " + source)
    scene = bpy.context.scene
    scene.frame_set(1)  # the crank action's rest frame
    control = bpy.data.objects[CONTROL]
    settle(control, instalacion=1, corte=0, despiece=0.0, acelerador=0.0, estrangulador=0.0)
    parts = sorted((o for o in scene.objects if o.type == "MESH" and o.visible_get()
                    and not any(c.name in EXCLUDED_COLLECTIONS for c in o.users_collection)), key=lambda o: o.name)
    effects = [bpy.data.objects[n] for n in sorted(EFFECT_PARTS) if n in bpy.data.objects]
    rest = {o.name: o.matrix_world.copy() for o in parts + effects}
    settle(control, despiece=1.0)
    moved = {o.name: o.matrix_world.translation.copy() for o in parts + effects}
    settle(control, despiece=0.0)

    # Blender (x, y, z) -> root turned 180 degrees about Z -> glTF/Godot (-x, z, y)
    def to_model(v):
        return [round(-v.x, 6) + 0.0, round(v.z, 6) + 0.0, round(v.y, 6) + 0.0]

    depsgraph = bpy.context.evaluated_depsgraph_get()
    export = bpy.data.collections.new("EXPORT_exploration")
    scene.collection.children.link(export)
    root = bpy.data.objects.new("GP123_WJ71", None)
    export.objects.link(root)
    root.rotation_euler = (0.0, 0.0, 3.141592653589793)
    rows, used, triangles = [], set(), 0
    for obj in parts + effects:
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
        mesh.transform(rest[obj.name])  # world space at the assembled pose
        mesh.calc_loop_triangles()
        count = len(mesh.loop_triangles)
        node_id = slug(obj.name)
        while node_id in used:
            node_id += "_x"
        used.add(node_id)
        copy = bpy.data.objects.new(node_id, mesh)
        export.objects.link(copy)
        if count > DECIMATE_ABOVE:
            modifier = copy.modifiers.new("decimate", "DECIMATE")
            modifier.decimate_type = "COLLAPSE"
            modifier.ratio = DECIMATE_RATIO
            evaluated = copy.evaluated_get(bpy.context.evaluated_depsgraph_get())
            reduced = bpy.data.meshes.new_from_object(evaluated)
            copy.modifiers.clear()
            copy.data = reduced
            reduced.calc_loop_triangles()
            count = len(reduced.loop_triangles)
        # Each part's pivot is its bounding-box centre so an explode offset reads as a clean slide.
        corners = [Vector(c) for c in copy.bound_box]
        centre = sum(corners, Vector()) / 8
        copy.data.transform(Matrix.Translation(-centre))
        copy.matrix_world = Matrix.Translation(centre)
        copy.parent = root
        copy["openrc_part"] = node_id
        triangles += count
        delta = moved[obj.name] - rest[obj.name].translation
        materials = [s.material.name for s in obj.material_slots if s.material]
        mass = scalar(obj, "masa_g")
        seat = to_model(centre)
        side = "right" if seat[0] > 0.01 else ("left" if seat[0] < -0.01 else "")  # sides measured, not named
        rows.append({
            "id": node_id,
            "node": node_id,
            "source_name": obj.name,
            "label": label(obj.name, side),
            "assembly": assembly(obj.name),
            "effect": obj.name in EFFECT_PARTS,
            "material": scalar(obj, "material"),
            "process": scalar(obj, "proceso"),
            "standard": scalar(obj, "norma"),
            "mass": None if mass is None else {"value": round(float(mass), 3), "unit": "g", "kind": "as_modelled",
                                               "source": "engine file part metadata; the author marks it inherited and unverified"},
            "seat": seat,
            "explode": to_model(delta),
            "triangles": count,
            "surface_materials": materials,
        })
    for obj in list(scene.objects):
        if obj.name not in {o.name for o in export.objects}:
            bpy.data.objects.remove(obj, do_unlink=True)
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    out_glb = GLB if not check else GLB + ".check.glb"
    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=False, export_extras=True,
                              export_yup=True, export_apply=False, export_animations=False, export_cameras=False,
                              export_lights=False, export_texcoords=True, export_normals=True)
    pack = {
        "format": "openrc-exploration v1",
        "id": "gp123-wj71",
        "title": "GP123 V2 twin with Walbro WJ-71",
        "generator": GENERATOR,
        "source": {"file": "engines/GP123_Walbro_WJ71_R7_Escala_Real.blend", "sha256": SOURCE_SHA256,
                   "blender": bpy.app.version_string},
        "asset": {"path": RES_GLB, "root_node": "GP123_WJ71"},
        "units": "m",
        "axes": {"right": "+X", "up": "+Y", "forward": "-Z"},
        "assemblies": [a for a in ASSEMBLY_ORDER if any(r["assembly"] == a for r in rows)],
        "explode": {"vector": "model-frame displacement at full explode, measured by driving the source's despiece control",
                    "levels": {"assemblies": [0.0, 0.5], "parts": [0.5, 1.0]}},
        "triangles": triangles,
        "parts": rows,
        "limits": [
            "Geometry is the owner's interpretive 1:1 model; dimensions are nominal.",
            "Part materials, processes and masses are the file's inherited metadata, not verified for calculation.",
            "Explode offsets are the author's explanatory view, not an interference-free disassembly path.",
            "Heavy parts are decimated to a third of their triangles; fine threads and fillets are simplified.",
        ],
    }
    text = json.dumps(pack, ensure_ascii=False, indent=1) + "\n"
    if check:
        with open(PACK, encoding="utf-8") as existing:
            if existing.read() != text:
                raise SystemExit("stale pack: " + PACK)
        os.remove(out_glb)
        print("EXPORT_ENGINE_CHECK_OK")
        return
    os.makedirs(os.path.dirname(PACK), exist_ok=True)
    with open(PACK, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    print("EXPORT_ENGINE_DONE", len(rows), "parts", triangles, "triangles")


main()
