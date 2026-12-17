"""MGS-01: inventory one Ultra Stick master for the Mega Stick pipeline.

Run inside the pinned Blender 5.2.2 against an owner master kept outside Git:

    blender -b --factory-startup --disable-autoexec <master.blend> \
        --python research/mega-stick/inventory.py -- --out <inventory.json> [--check]

The script refuses a master whose SHA-256 is not listed in MASTERS. It evaluates every mesh in the
main scene through the dependency graph (about 7.5 GB of memory for one airframe) and writes a
deterministic summary: datablock counts, the collection tree with evaluated triangles, and one row
per visible mesh object. With --check it compares against the existing file instead of writing.
"""

from __future__ import annotations

import collections
import hashlib
import json
import sys
from pathlib import Path

import bpy

GENERATOR = "research/mega-stick/inventory.py"
SCHEMA = "openrc-mega-stick-source-inventory v1"
ROOT_NAME = "AVION_ULTRA_STICK"
MAIN_SCENE = "Scene"
# Joined-file SHA-256 from assets/source-deliveries/ultra-stick-delivery/Inventario_Blender_SHA256.csv.
MASTERS = {
    "0db1b168af237fafd1490e9f019ac999c7afa968357d9487bed39258c3c2af1a": ("high_wing", "Ultra_Stick_Lite_V249_Ala_Alta.blend"),
    "0320ae1b821a780433df88b6aa9e5c5522a94c43c4f107b825137955cfb9d56a": ("low_wing", "Ultra_Stick_Lite_V249_Ala_Baja_Recta.blend"),
    "06ffea2dedbb2460f9df3fcb2b73ba8277f70a8fc63043d19ea13f1b85729732": ("forward_sweep_5", "Ultra_Stick_Lite_V249_Ala_Baja_Flecha_Adelante_5.blend"),
    "95ec0d93689d4681fef55ec52f8263a7bdd529d247f677dd780d7fb62d7a9a58": ("aft_sweep_7_5", "Ultra_Stick_Lite_V249_Ala_Baja_Flecha_Atras_7_5.blend"),
    "598cd27b790ee4fcdf452af9fe721facbe3bbe2b7e6cceeb60205043e2f89388": ("extended_high_wing", "Ultra_Stick_V272_Ala_Alta_Planeadora.blend"),
    "e439469796a3d24a2ccb605072d90083b6b38d2eff688ff0adb416364b9b82e6": ("biplane", "Ultra_Stick_V283_Biplano.blend"),
}


def args() -> dict:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"out": None, "check": False}
    i = 0
    while i < len(argv):
        if argv[i] == "--out":
            out["out"] = Path(argv[i + 1]); i += 2
        elif argv[i] == "--check":
            out["check"] = True; i += 1
        else:
            raise SystemExit(f"unknown argument {argv[i]!r}")
    if out["out"] is None:
        raise SystemExit("--out is required")
    return out


def file_sha256(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def collection_tree(collection, parent, counts, rows):
    objects = [o for o in collection.objects]
    meshes = [o for o in objects if o.type == "MESH"]
    visible = [o for o in meshes if o.visible_get()]
    rows.append({
        "name": collection.name,
        "parent": parent,
        "objects": len(objects),
        "meshes": len(meshes),
        "visible_meshes": len(visible),
        "visible_triangles": sum(counts.get(o.name, 0) for o in visible),
        "all_triangles": sum(counts.get(o.name, 0) for o in meshes),
        "hidden": bool(collection.hide_viewport or collection.hide_render),
    })
    for child in sorted(collection.children, key=lambda c: c.name):
        collection_tree(child, collection.name, counts, rows)


def main() -> None:
    options = args()
    master = bpy.data.filepath
    digest = file_sha256(master)
    if digest not in MASTERS:
        raise SystemExit(f"unpinned master {Path(master).name}: {digest}")
    variant, expected_name = MASTERS[digest]
    scene = bpy.data.scenes[MAIN_SCENE]
    root = bpy.data.objects[ROOT_NAME]
    depsgraph = bpy.context.evaluated_depsgraph_get()

    triangles: dict[str, int] = {}
    rows = []
    for obj in sorted(scene.objects, key=lambda o: o.name):
        if obj.type != "MESH":
            continue
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        mesh.calc_loop_triangles()
        triangles[obj.name] = len(mesh.loop_triangles)
        evaluated.to_mesh_clear()
        if not obj.visible_get():
            continue
        materials = sorted({slot.material.name for slot in obj.material_slots if slot.material})
        rows.append([
            obj.name,
            obj.users_collection[0].name if obj.users_collection else "",
            obj.parent.name if obj.parent else "",
            triangles[obj.name],
            len(materials),
            len(obj.modifiers),
            obj.data.users,
        ])

    tree: list[dict] = []
    collection_tree(scene.collection, "", triangles, tree)
    visible_rows = rows
    visible_materials = {
        slot.material.name
        for obj in scene.objects if obj.type == "MESH" and obj.visible_get()
        for slot in obj.material_slots if slot.material
    }
    modifiers = collections.Counter(m.type for o in scene.objects for m in o.modifiers)
    drivers = sum(len(o.animation_data.drivers) for o in scene.objects if o.animation_data)
    images = [i for i in bpy.data.images if i.packed_file]
    attitude = root.get("actitud_suelo_grados")

    data = {
        "schema": SCHEMA,
        "generator": GENERATOR,
        "master": {"variant": variant, "file": expected_name, "sha256": digest},
        "blender": bpy.app.version_string,
        "file_version": list(bpy.data.version),
        "units": {
            "scene_scale_length": round(scene.unit_settings.scale_length, 6),
            "author_convention": "206 mm per model unit (2060 mm span over 10 units); objects are not transformed",
        },
        "frame": {
            "root": ROOT_NAME,
            "axes": "root-local +X aft, +Y left, +Z up",
            "ground_attitude_deg": round(float(attitude), 6) if attitude is not None else None,
        },
        "scenes": {s.name: len(s.objects) for s in sorted(bpy.data.scenes, key=lambda s: s.name)},
        "datablocks": {k: len(getattr(bpy.data, k)) for k in (
            "objects", "meshes", "materials", "images", "collections", "actions", "curves",
            "node_groups", "texts", "cameras", "lights")},
        "packed_images": {"count": len(images), "bytes": sum(i.packed_file.size for i in images)},
        "main_scene": {
            "objects": len(scene.objects),
            "mesh_objects": len(triangles),
            "visible_mesh_objects": len(visible_rows),
            "triangles_all": sum(triangles.values()),
            "triangles_visible": sum(r[3] for r in visible_rows),
            "visible_surfaces": sum(max(1, r[4]) for r in visible_rows),
            "visible_materials": len(visible_materials),
            "visible_unique_mesh_data": len({scene.objects[r[0]].data.name for r in visible_rows}),
            "drivers": drivers,
            "modifiers": dict(sorted(modifiers.items())),
        },
        "collections": tree,
        "visible_objects": {
            "columns": ["name", "collection", "parent", "triangles", "materials", "modifiers", "mesh_data_users"],
            "rows": visible_rows,
        },
    }
    text = json.dumps(data, ensure_ascii=False, indent=1, sort_keys=False) + "\n"
    out = options["out"]
    if options["check"]:
        if not out.is_file() or out.read_text(encoding="utf-8") != text:
            raise SystemExit(f"stale output: {out}")
        print("INVENTORY_CHECK_OK", out)
        return
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8", newline="\n")
    print("INVENTORY_DONE", variant, data["main_scene"]["triangles_visible"], out)


main()
