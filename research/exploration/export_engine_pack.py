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
import math
import os
import re
import sys
import unicodedata
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glossary import ENGINE_FUEL_PATH, ENGINE_NOTES, NOTES_SOURCE, disambiguate, flows, label, metadata, side_of  # noqa: E402
import mechanisms  # noqa: E402
import reed_lift  # noqa: E402

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mega-stick"))
import mechanical_engine  # noqa: E402

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "engine"))
import engine_lab  # noqa: E402  (XPL-06/07: the engine lab's declaration and measured geometry)
import derived_parts  # noqa: E402  (added internal parts: transfer passages, impulse line, muffler interiors)

GENERATOR = "research/exploration/export_engine_pack.py"
SOURCE_SHA256 = mechanical_engine.R7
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
CRANK = "Ciguenal"
TO_MODEL_ROTATION = Matrix(((-1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 1.0, 0.0)))  # Blender world -> model axes
# The file's own rigs, sampled (XPL-06 / XPL-07). Values are the Control_Motor property (crank: degrees).
MECHANISMS = (
    dict(id="crank", label="Engine running", kind="cyclic", unit="deg", values=[5.0 * k for k in range(72)],
         source="the file's crank action and its connecting-rod, piston and spark drivers"),
    dict(id="throttle", label="Throttle", kind="range", unit="fraction", prop="acelerador",
         values=[k / 10 for k in range(11)], source="Control_Motor acelerador: throttle shaft 8 + 82 x opening degrees"),
    dict(id="choke", label="Choke", kind="range", unit="fraction", prop="estrangulador",
         values=[k / 5 for k in range(6)], source="Control_Motor estrangulador: choke shaft 90 - 85 x closing degrees"),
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


def to_model_vector(v):
    return [round(-v.x, 6) + 0.0, round(v.z, 6) + 0.0, round(v.y, 6) + 0.0]


def sample_mechanisms(control, objects, ids, rest, centres):
    """The file's rigs as pack mechanisms: every moving part's measured motion per control value."""
    watched = {ids[o.name]: o for o in objects}
    effects = [ids[n] for n in EFFECT_PARTS if n in ids]
    crank = bpy.data.objects[CRANK]
    action = crank.animation_data.action if crank.animation_data else None
    start = crank.rotation_euler[1]
    out = []
    for spec in MECHANISMS:
        if spec["id"] == "crank":
            if crank.animation_data:
                crank.animation_data.action = None  # set the angle directly; the action would override it

            def apply(value):
                crank.rotation_euler[1] = start + math.radians(value)
                crank.update_tag()
                settle(control)
        else:
            def apply(value, prop=spec["prop"]):
                settle(control, **{prop: value})
        parts, visibility = mechanisms.sample(watched, rest, spec["values"], apply, to_model_vector,
                                              TO_MODEL_ROTATION, effects, centres)
        if spec["id"] == "crank":
            crank.rotation_euler[1] = start
            if action is not None:
                crank.animation_data.action = action
        else:
            settle(control, **{spec["prop"]: 0.0})
        row = {k: v for k, v in spec.items() if k != "prop"}
        row["parts"] = dict(sorted(parts.items()))
        if visibility:
            row["visibility"] = dict(sorted(visibility.items()))
        out.append(row)
    settle(control)
    return out


def section_cut(control, parts, ids, rest, export, root, used, centres):
    """Meshes the file cuts open with its corte control become hidden alternate nodes; parts it hides are marked."""
    settle(control, corte=1)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    out = {}
    for obj in parts:
        part_id = ids[obj.name]
        if not obj.visible_get():
            out[part_id] = {"hidden_in_section": True}
            continue
        if not any(m.name.startswith("Corte") and m.show_viewport for m in obj.modifiers):
            continue
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
        mesh.transform(rest[obj.name])
        mesh.calc_loop_triangles()
        node_id = part_id + "__section"
        used.add(node_id)
        copy = bpy.data.objects.new(node_id, mesh)
        export.objects.link(copy)
        count = len(mesh.loop_triangles)
        if count > DECIMATE_ABOVE:
            modifier = copy.modifiers.new("decimate", "DECIMATE")
            modifier.decimate_type = "COLLAPSE"
            modifier.ratio = DECIMATE_RATIO
            reduced = bpy.data.meshes.new_from_object(copy.evaluated_get(bpy.context.evaluated_depsgraph_get()))
            copy.modifiers.clear()
            copy.data = reduced
            reduced.calc_loop_triangles()
            count = len(reduced.loop_triangles)
        centre = centres[part_id]
        copy.data.transform(Matrix.Translation(-centre))
        copy.matrix_world = Matrix.Translation(centre)
        copy.parent = root
        out[part_id] = {"section_node": node_id, "section_triangles": count}
    settle(control, corte=0)
    return out


def main():
    check = "--check" in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else False
    source = bpy.data.filepath
    if file_sha256(source) != SOURCE_SHA256:
        raise SystemExit("unpinned engine source: " + source)
    scene = bpy.context.scene
    scene.frame_set(1)  # the crank action's rest frame
    control = bpy.data.objects[CONTROL]
    settle(control, instalacion=1, corte=0, despiece=0.0, acelerador=0.0, estrangulador=0.0)
    original = set(scene.objects.keys())
    mechanical_engine.shorten()
    mechanical_engine.metering()
    mechanical_engine.details()
    hardware = set(scene.objects.keys()) - original
    derived = derived_parts.build()  # new objects fitted to the file at rest; the .blend itself is never saved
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

    lab = engine_lab.lab_entry()  # measured at the rest pose, before any copies exist
    clearance = derived_parts.clearances(derived, parts)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    export = bpy.data.collections.new("EXPORT_exploration")
    scene.collection.children.link(export)
    root = bpy.data.objects.new("GP123_WJ71", None)
    export.objects.link(root)
    root.rotation_euler = (0.0, 0.0, 3.141592653589793)
    rows, used, triangles = [], set(), 0
    ids, centres = {}, {}
    for obj in parts + effects:
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
        mesh.transform(rest[obj.name])  # world space at the assembled pose
        mesh.calc_loop_triangles()
        count = len(mesh.loop_triangles)
        node_id = slug(obj.name)
        while node_id in used:
            node_id += "_x"
        used.add(node_id)
        ids[obj.name] = node_id
        copy = bpy.data.objects.new(node_id, mesh)
        export.objects.link(copy)
        if count > DECIMATE_ABOVE and obj.name not in derived and not reed_lift.is_leaf(obj):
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
        reed_lift.attach(obj, copy, rest[obj.name])
        copy["openrc_part"] = node_id
        centres[node_id] = centre.copy()
        triangles += count
        delta = moved[obj.name] - rest[obj.name].translation
        materials = [s.material.name for s in obj.material_slots if s.material]
        mass = scalar(obj, "masa_g")
        seat = to_model(centre)
        side = side_of(seat[0])  # sides measured, not named
        rows.append({
            "id": node_id,
            "node": node_id,
            "source_name": obj.name,
            "label": label(obj.name, side),
            "assembly": assembly(obj.name),
            "effect": obj.name in EFFECT_PARTS,
            "material": metadata(scalar(obj, "material")),
            "process": metadata(scalar(obj, "proceso")),
            "standard": metadata(scalar(obj, "norma")),
            "mass": None if mass is None else {"value": round(float(mass), 3), "unit": "g", "kind": "as_modelled",
                                               "source": "engine file part metadata; the author marks it inherited and unverified"},
            "seat": seat,
            "explode": to_model(delta),
            "triangles": count,
            "surface_materials": materials,
        })
        source_text = {k: v for k, v in (("material", scalar(obj, "material")), ("process", scalar(obj, "proceso")),
                                         ("standard", scalar(obj, "norma"))) if isinstance(v, str) and metadata(v) != v}
        if source_text:
            rows[-1]["source_text"] = source_text
    for row, text in zip(rows, disambiguate([r["label"] for r in rows])):
        row["label"] = text
        if row["source_name"] in hardware:
            row.update(label=text + " (added)", added=True,
                       process="Generated by research/mega-stick/mechanical_engine.py")
    # Added parts: their own labels and notes, their host's explode offset, and the lab's routing and clearance data.
    by_id = {r["id"]: r for r in rows}
    lab["data"]["added"] = []
    for name, meta in derived.items():
        row = by_id[ids[name]]
        host = by_id[ids[meta["host"]]]
        row.update({"label": meta["label"], "assembly": meta["assembly"], "material": meta["material"],
                    "process": "Generated by " + derived_parts.GENERATOR, "explode": list(host["explode"]),
                    "added": True, "section_only": meta["section_only"]})
        entry = {"id": ids[name], "kind": meta["kind"], "host": ids[meta["host"]], "section_only": meta["section_only"],
                 "clearance": clearance[name]}
        for key in ("side", "normal", "path", "measured"):
            if key in meta:
                entry[key] = meta[key]
        lab["data"]["added"].append(entry)
    mechanism_rows = sample_mechanisms(control, parts + effects, ids, rest, centres)
    for row in mechanism_rows:
        if row["id"] == "crank":
            # The file's crank action runs 0 to -360 degrees: the engine turns toward decreasing values.
            row["direction"] = lab["data"]["crank"]["direction"]
    section = section_cut(control, parts, ids, rest, export, root, used, centres)
    for row in rows:
        row.update(section.get(row["id"], {}))
    for obj in list(scene.objects):
        if obj.name not in {o.name for o in export.objects}:
            bpy.data.objects.remove(obj, do_unlink=True)
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    out_glb = GLB if not check else GLB + ".check.glb"
    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=False, export_extras=True,
                              export_yup=True, export_apply=False, export_animations=False, export_cameras=False,
                              export_lights=False, export_texcoords=True, export_normals=True)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import glb_strides  # byteStride on vertex buffers: Godot warns three times per mesh without it
    glb_strides.rewrite(Path(out_glb), check=False)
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
        "view": {"yaw_deg": -120.0, "pitch_deg": -18.0},  # ahead and to the left: cylinders and carburettor
        "assemblies": [a for a in ASSEMBLY_ORDER if any(r["assembly"] == a for r in rows)],
        "explode": {"vector": "model-frame displacement at full explode, measured by driving the source's despiece control",
                    "levels": {"assemblies": [0.0, 0.5], "parts": [0.5, 1.0]}},
        "triangles": triangles + sum(v.get("section_triangles", 0) for v in section.values()),
        "mechanisms": mechanism_rows,
        "notes": {"assemblies": ENGINE_NOTES, "source": NOTES_SOURCE},
        "flows": flows(ENGINE_FUEL_PATH, {r["id"] for r in rows}),
        "labs": [lab],
        "section": {"label": "Section cut",
                    "source": "the file's corte control: its cutting modifiers open the carburettor, cylinders and crankcase"},
        "parts": rows,
        "limits": [
            "Geometry is the owner's interpretive 1:1 model; dimensions are nominal.",
            "Part materials, processes and masses are the file's inherited metadata, not verified for calculation.",
            "Explode offsets are the author's explanatory view, not an interference-free disassembly path.",
            "Heavy parts are decimated to a third of their triangles; fine threads and fillets are simplified.",
            "Added passages, muffler internals and reed clamps are fitted to the model, not measured on an engine.",
            "The revised reeds flex from a fixed foot using the source crank and throttle law.",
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
