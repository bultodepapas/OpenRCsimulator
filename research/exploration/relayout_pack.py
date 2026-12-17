"""XPL-09b: lay an existing airframe pack's exploded view out again with explode_rules.py, from its own GLB.

    blender -b --factory-startup -P research/exploration/relayout_pack.py -- <pack.json> [--glb <pack.glb>] [--check]

Reads every part's box from the pack's GLB (a glTF import is the game frame: +X right, +Y nose, +Z up), keeps the
engine's and propeller's offsets as measured, keeps the exported wing and tail offsets as given (the pack does not
record which parts belong to a control surface), recomputes the fuselage, the gear, the section repair and the
sub-assemblies, and rewrites the pack's `explode` values, `assembly`
fields and explode note in place (LF, one-space indent, as the exporter writes it). --check only reports what would
change and exits 1 if anything would. The masters are not needed: a pack exported before XPL-09b is brought up to date in seconds.
"""

import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import explode_rules as R  # noqa: E402


def boxes(glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb))
    result = {}
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        node = obj.name if obj.parent is None or obj.parent.parent is None else obj.parent.name
        points = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        lo = [min(p[i] for p in points) for i in range(3)]
        hi = [max(p[i] for p in points) for i in range(3)]
        if node in result:
            lo = [min(a, b) for a, b in zip(result[node][0], lo)]
            hi = [max(a, b) for a, b in zip(result[node][1], hi)]
        result[node] = (lo, hi)
    return result


def to_game(v):
    return (v[0], -v[2], v[1])


def to_model(v):
    return [round(v[0], 6), round(v[2], 6), round(-v[1], 6)]


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    path = Path(args[0])
    pack = json.loads(path.read_text(encoding="utf-8"))
    glb = Path(args[args.index("--glb") + 1]) if "--glb" in args else \
        Path(__file__).resolve().parents[2] / "app" / pack["asset"]["path"].replace("res://", "")
    box = boxes(glb)
    parts, measured, given = [], {}, {}
    for row in pack["parts"]:
        lo, hi = box[row["node"]]
        parts.append({"id": row["id"], "section": row["assembly"], "system": row["system"], "group": "",
                      "centre": tuple((a + b) / 2 for a, b in zip(lo, hi)), "extent": tuple(b - a for a, b in zip(lo, hi))})
        if row["assembly"] in ("engine", "propeller"):
            measured[row["id"]] = to_game(row["explode"])
        elif row["assembly"] in ("wing_left", "wing_right", "horizontal_tail", "vertical_tail"):
            given[row["id"]] = to_game(row["explode"])  # their control-surface groups are not in the pack
    result = R.layout(parts, measured, given)
    moved = sections = 0
    for row in pack["parts"]:
        section, offset = result[row["id"]]
        new = to_model(offset)
        if max(abs(a - b) for a, b in zip(new, row["explode"])) > 5e-6:  # six-decimal rounding re-added
            moved += 1
        if section != row["assembly"]:
            sections += 1
        row["explode"], row["assembly"] = new, section
    pack["explode"]["vector"] = "GP123 parts: the master's despiece control measured; " + R.NOTE
    print("RELAYOUT %s: %d of %d offsets changed, %d parts moved to another assembly"
          % (path.name, moved, len(pack["parts"]), sections))
    if "--check" in args:
        sys.exit(1 if moved or sections else 0)
    path.write_text(json.dumps(pack, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")


main()
