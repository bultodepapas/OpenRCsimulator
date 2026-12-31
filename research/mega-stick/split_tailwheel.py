#!/usr/bin/env python3
"""Let only the tail wheel spin: move its wire and collar from the axle to a steering pivot.

The master joins tyre, rim, wire and collar in one tail-wheel mesh. This last step of the Low derivation separates its
loose parts in the exported GLB, without touching a vertex, and gives it the rig of the real installation: the wire runs
up the rudder's hinge line into the rudder, so wire and wheel steer with it and only the wheel turns on the wire.

    MegaStick
      tailwheel_steering     on the rudder hinge line, +Y up along it
        tailwheel_axle       spins about +X:   mesh_tailwheel       (tyre, rim)
        tailwheel_fork       stays with it:    mesh_tailwheel_fork  (wire, collar)

derive_low.py calls finish() on its export. The command applies the same step to the committed GLBs and reports:

    python3 research/mega-stick/split_tailwheel.py [--check]

Pure Python. A GLB that already has the rig is left alone.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FAMILIES = ("mega-stick", "mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep", "mega-stick-glider",
            "mega-stick-biplane")
STEERING, AXLE, FORK = "tailwheel_steering", "tailwheel_axle", "tailwheel_fork"
WHEEL_MESH, FORK_MESH = "mesh_tailwheel", "mesh_tailwheel_fork"


def quat_mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz]


def turn(q, v):
    x, y, z, _ = quat_mul(quat_mul(q, [*v, 0.0]), [-q[0], -q[1], -q[2], q[3]])
    return [x, y, z]


def unit(v):
    n = math.sqrt(sum(c * c for c in v))
    return [c / n for c in v]


def loose_parts(points, triangles):
    """Triangles grouped by shared positions (the export splits vertices along sharp edges)."""
    parent = {}

    def find(key):
        while parent.setdefault(key, key) != key:
            parent[key] = parent[parent[key]]
            key = parent[key]
        return key

    keys = [tuple(round(c, 6) for c in p) for p in points]
    for a, b, c in triangles:
        parent[find(keys[b])] = find(keys[a])
        parent[find(keys[c])] = find(keys[a])
    parts = {}
    for triangle in triangles:
        parts.setdefault(find(keys[triangle[0]]), []).append(triangle)
    return list(parts.values())


def rolls(points, wheel_radius):
    """Points about the axle centre. Tyre and rim lie inside the wheel and span its mid-plane; the collar sits beside
    it on the wire, and the wire leaves it."""
    return (max(math.hypot(p[1], p[2]) for p in points) < 1.05 * wheel_radius
            and min(p[0] for p in points) < -0.25 * wheel_radius and max(p[0] for p in points) > 0.25 * wheel_radius)


def split(data: bytes, wheel_radius: float):
    """Returns (GLB, triangles {tailwheel, tailwheel_fork}); the GLB is unchanged if it already has the rig."""
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    blob = bytearray(data[28 + length:])
    nodes = doc["nodes"]
    named = {n["name"]: i for i, n in enumerate(nodes)}

    def count(name):
        return sum(doc["accessors"][p["indices"]]["count"] // 3 for p in doc["meshes"][nodes[named[name]]["mesh"]]["primitives"])

    if FORK_MESH in named:
        return data, {"tailwheel": count(WHEEL_MESH), "tailwheel_fork": count(FORK_MESH)}

    axle, wheel, rudder = (nodes[named[n]] for n in (AXLE, WHEEL_MESH, "rudder_hinge"))
    if axle.get("rotation") or wheel.get("rotation") or len(doc["meshes"][wheel["mesh"]]["primitives"]) != 1:
        raise SystemExit("unexpected tail-wheel node or mesh")
    primitive = doc["meshes"][wheel["mesh"]]["primitives"][0]

    def rows(index, fmt, width):
        accessor = doc["accessors"][index]
        view = doc["bufferViews"][accessor["bufferView"]]
        if view.get("byteStride") or accessor.get("byteOffset") or accessor["count"] * struct.calcsize(fmt) * width > view["byteLength"]:
            raise SystemExit("tail-wheel accessors must own their buffer views")
        return view["byteOffset"], [struct.unpack_from("<%d%s" % (width, fmt), blob, view["byteOffset"] + i * struct.calcsize(fmt) * width)
                                    for i in range(accessor["count"])]

    if set(primitive["attributes"]) != {"POSITION", "NORMAL"} or doc["accessors"][primitive["indices"]]["componentType"] != 5123:
        raise SystemExit("unexpected tail-wheel vertex format")
    at_position, positions = rows(primitive["attributes"]["POSITION"], "f", 3)
    at_normal, normals = rows(primitive["attributes"]["NORMAL"], "f", 3)
    at_index, flat = rows(primitive["indices"], "H", 1)
    flat = [row[0] for row in flat]
    offset = wheel["translation"]
    local = [[a + b for a, b in zip(p, offset)] for p in positions]
    parts = loose_parts(positions, [flat[i:i + 3] for i in range(0, len(flat), 3)])
    groups = {True: [], False: []}
    for part in parts:
        groups[rolls([local[i] for triangle in part for i in triangle], wheel_radius)] += part
    if not groups[True] or not groups[False]:
        raise SystemExit("could not tell the tail wheel from its fork")

    # Reorder the vertices in place, wheel first, so each mesh owns one contiguous range of the same buffer views.
    meshes, first_vertex, first_index = [], 0, 0
    for name, triangles in ((WHEEL_MESH, groups[True]), (FORK_MESH, groups[False])):
        used = sorted({i for triangle in triangles for i in triangle})
        order = {old: new for new, old in enumerate(used)}
        values = [positions[i] for i in used]
        for k, (old_p, old_n) in enumerate((positions[i], normals[i]) for i in used):
            struct.pack_into("<3f", blob, at_position + 12 * (first_vertex + k), *old_p)
            struct.pack_into("<3f", blob, at_normal + 12 * (first_vertex + k), *old_n)
        indices = [order[i] for triangle in triangles for i in triangle]
        struct.pack_into("<%dH" % len(indices), blob, at_index + 2 * first_index, *indices)
        made = {}
        for key, source, start, size in (("POSITION", primitive["attributes"]["POSITION"], 12 * first_vertex, len(used)),
                                         ("NORMAL", primitive["attributes"]["NORMAL"], 12 * first_vertex, len(used)),
                                         ("indices", primitive["indices"], 2 * first_index, len(indices))):
            accessor = {k: v for k, v in doc["accessors"][source].items() if k not in ("min", "max")}
            accessor.update(byteOffset=start, count=size)
            if key == "POSITION":
                accessor.update(min=[min(v[i] for v in values) for i in range(3)], max=[max(v[i] for v in values) for i in range(3)])
            made[key] = accessor
        meshes.append((name, made))
        first_vertex += len(used)
        first_index += len(indices)
    if first_vertex != len(positions):
        raise SystemExit("tail-wheel parts share vertices")

    def primitives(made, slots):
        for key, slot in slots.items():
            if slot == len(doc["accessors"]):
                doc["accessors"].append(made[key])
            else:
                doc["accessors"][slot] = made[key]
        return [{**primitive, "attributes": {k: slots[k] for k in ("POSITION", "NORMAL")}, "indices": slots["indices"]}]

    old = {**primitive["attributes"], "indices": primitive["indices"]}
    doc["meshes"][wheel["mesh"]]["primitives"] = primitives(meshes[0][1], old)
    base = len(doc["accessors"])
    doc["meshes"].append({"name": FORK_MESH, "primitives": primitives(
        meshes[1][1], {"POSITION": base, "NORMAL": base + 1, "indices": base + 2})})

    # The rudder hinge's +X runs along its line. Stand the pivot where the axle is nearest to it.
    line = unit(turn(rudder["rotation"], [1.0, 0.0, 0.0]))
    if line[1] < 0.0:
        line = [-c for c in line]
    line = unit([0.0, line[1], line[2]])
    centre, hinge = axle["translation"], rudder["translation"]
    along = sum((c - h) * d for c, h, d in zip(centre, hinge, line))
    pivot = [0.0, hinge[1] + along * line[1], hinge[2] + along * line[2]]
    half = math.atan2(line[2], line[1]) / 2  # turn about +X that carries +Y onto the hinge line
    lean, back = [math.sin(half), 0.0, 0.0, math.cos(half)], [-math.sin(half), 0.0, 0.0, math.cos(half)]
    seat = turn(back, [c - p for c, p in zip(centre, pivot)])
    parent = next(n for n in nodes if named[AXLE] in n.get("children", []))
    base = len(nodes)
    extras = {"openrc_section": "gear", "articulation": True}
    parent["children"][parent["children"].index(named[AXLE])] = base
    nodes.append({"name": STEERING, "translation": pivot, "rotation": lean, "children": [named[AXLE], base + 1], "extras": extras})
    axle.update(translation=seat, rotation=back)
    nodes.append({"name": FORK, "translation": seat, "rotation": back, "children": [base + 2], "extras": {"openrc_section": "gear"}})
    nodes.append({"name": FORK_MESH, "translation": offset, "mesh": len(doc["meshes"]) - 1, "extras": {"openrc_section": "gear"}})

    text = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * (-len(text) % 4)
    out = (struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
           + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))
    return out, {"tailwheel": len(groups[True]), "tailwheel_fork": len(groups[False])}


def finish(glb: Path, report: dict) -> bytes:
    """Split the GLB of one derivation and bring its report up to date. Returns the GLB."""
    before = glb.read_bytes()
    data, triangles = split(before, report["wheel_radius_m"]["tailwheel"])
    if data != before:
        doc = json.loads(before[20:20 + struct.unpack_from("<I", before, 12)[0]])
        # The contact data keeps the wheel's place in the model frame; the node now sits in the steering frame.
        report["tailwheel_axle_m"] = next(n["translation"] for n in doc["nodes"] if n["name"] == AXLE)
        report["tailwheel_split"] = {"generator": "research/mega-stick/split_tailwheel.py",
                                     "exported_glb_sha256": hashlib.sha256(before).hexdigest()}
    report["triangles"].update(triangles)
    report["triangles_total"] = sum(report["triangles"].values())
    report["glb_sha256"] = hashlib.sha256(data).hexdigest()
    return data


def report_bytes(report: dict) -> bytes:
    return (json.dumps(report, ensure_ascii=False, indent=1) + "\n").encode()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if a committed GLB still spins its fork")
    check = parser.parse_args().check
    for family in FAMILIES:
        glb = ROOT / "app/assets/aircraft/mega-stick" / (family + ".glb")
        path = ROOT / "assets/aircraft/mega-stick" / ("" if family == "mega-stick" else "variants/" + family) / "derive-low-report.json"
        report = json.loads(path.read_text(encoding="utf-8"))
        if report["glb_sha256"] != hashlib.sha256(glb.read_bytes()).hexdigest():
            raise SystemExit(family + ": the GLB does not match its derivation report")
        data = finish(glb, report)
        for target, content in ((glb, data), (path, report_bytes(report))):
            if check and target.read_bytes() != content:
                raise SystemExit("stale output: " + str(target.relative_to(ROOT)))
            if not check:
                target.write_bytes(content)
        print(family, "tail wheel", report["triangles"]["tailwheel"], "fork", report["triangles"]["tailwheel_fork"], "triangles")


if __name__ == "__main__":
    main()
