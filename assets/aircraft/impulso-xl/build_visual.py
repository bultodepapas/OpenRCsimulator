#!/usr/bin/env python3
"""Pack the neutral Blender export for OpenRC. Requires Python 3 and NumPy.

Keep the full geometry, UVs, print sheets and PBR materials. Bake the rigid
parts into each moving frame and batch by section and material. The propeller
blur and break effects need the blades separate from the spinner and motor.
"""
import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import struct

import numpy as np

from crash_sections import assign_sections

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FAMILY = "impulso-xl"
SOURCE = ROOT / "output/impulso-xl/Impulso-XL.glb"
ASSET = ROOT / "app/assets/aircraft/impulso-xl/impulso-xl.glb"
URI = "res://" + ASSET.relative_to(ROOT / "app").as_posix()
SCRIPT = ROOT / "app/aircraft/impulso_xl_geometry.gd"
GENERATOR = Path(__file__).resolve().relative_to(ROOT).as_posix()
HINGES = {"aileron_left": "aileron_L_hinge", "aileron_right": "aileron_R_hinge",
          "elevator": "elevator_hinge", "rudder": "rudder_hinge"}
GEAR = {"left": "wheel_left_axle", "right": "wheel_right_axle",
        "steering": "tail_steer", "tail": "tailwheel_axle"}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unpack(raw):
    magic, version, size, length, kind = struct.unpack_from("<4sIII4s", raw)
    if (magic, version, size, kind) != (b"glTF", 2, len(raw), b"JSON"):
        raise ValueError("Expected Blender's binary glTF 2.0 export")
    start = 20 + length
    if struct.unpack_from("<I4s", raw, start) != (size - start - 8, b"BIN\0"):
        raise ValueError("Expected a single embedded binary buffer")
    return json.loads(raw[20:start]), raw[start + 8:]


def pack(scene, binary):
    scene["buffers"] = [{"byteLength": len(binary)}]
    data = json.dumps(scene, separators=(",", ":"), ensure_ascii=False).encode()
    data += b" " * (-len(data) % 4)
    binary += b"\0" * (-len(binary) % 4)
    return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(data) + len(binary), len(data), b"JSON")
            + data + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def read_array(doc, binary, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[acc["type"]]
    if "byteStride" in view or "sparse" in acc:
        raise ValueError("Expected tightly packed Blender attributes")
    return np.frombuffer(binary, dtype, acc["count"] * width, offset).reshape(-1, width)


def rotation(node):
    if "scale" in node or "matrix" in node:
        raise ValueError("Expected rigid translation/rotation nodes")
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + 2 * (w * cross + cross @ cross) / (x*x + y*y + z*z + w*w)


def frames():
    """Map Blender empties to runtime pivots. Keep cable spans and eyes distinct."""
    mapping = {"wheel_L": GEAR["left"], "wheel_R": GEAR["right"], "wheel_tail": GEAR["tail"],
               "tail_steer": "tail_steer", "propeller": "propeller_spin"}
    rods = {}
    guides = {}
    for role, source in HINGES.items():
        mapping[source] = role + "_hinge"
        label = source.removesuffix("_hinge").capitalize().replace("_l", " L").replace("_r", " R")
        mapping[label + " • servo pivot"] = "servo_" + role
        if role != "rudder":
            rod = "Drive • " + source + (" R" if role.endswith("right") else " L")
            mapping[rod] = "rod_" + role
            rods[role] = rod + " end"
    for side, suffix in (("left", " L"), ("right", " R")):
        for segment in ("input", "output"):
            key = segment + "_" + side
            source = segment.capitalize() + " cable" + suffix
            eye = "Drive • rudder_hinge" + suffix + (" end" if segment == "output" else "")
            mapping[eye] = "rod_" + key
            mapping[source] = "wire_" + key
            guides[key] = source + " guide"
    return mapping, rods, guides


def batch(doc, binary):
    assign_sections(doc)
    mapping, rods, guides = frames()
    world, sections = {}, {}
    groups = defaultdict(lambda: defaultdict(list))

    def visit(index, pos, basis, frame):
        node = doc["nodes"][index]
        name = node["name"]
        pos = pos + basis @ node.get("translation", [0, 0, 0])
        basis = basis @ rotation(node)
        world[name] = pos
        section = node["extras"]["openrc_section"]
        if name in mapping:
            frame = mapping[name]
            sections[frame] = section
        if "mesh" in node:
            part = "blades" if "Laminated blade" in name else "mesh"
            # Main-leg damage must leave the independent tail mount in place.
            if section == "gear" and frame == "visual_frame" and name.startswith(
                    ("Tail shoe", "Shoe screw", "Shoe shank", "Pivot bush")):
                part = "tail_mount"
            for p in doc["meshes"][node["mesh"]]["primitives"]:
                attrs = p["attributes"]
                if p.get("mode", 4) != 4 or set(attrs) - {"POSITION", "NORMAL", "TEXCOORD_0"}:
                    raise ValueError("Unexpected primitive in " + name)
                arrays = {key: read_array(doc, binary, val) for key, val in attrs.items()}
                arrays["POSITION"] = arrays["POSITION"] @ basis.T + pos
                arrays["NORMAL"] = arrays["NORMAL"] @ basis.T
                arrays["indices"] = read_array(doc, binary, p["indices"]).astype("<u4")
                groups[frame, section, part][p["material"]].append(arrays)
        for child in node.get("children", []):
            visit(child, pos, basis, frame)

    visit(doc["scenes"][doc["scene"]]["nodes"][0], np.zeros(3), np.eye(3), "visual_frame")
    pivots = {name: world[src] for src, name in mapping.items()}
    pivots["visual_frame"] = np.zeros(3)
    linkage = {"horns": {k: world[v].tolist() for k, v in rods.items()},
               "guides": {k: world[v].tolist() for k, v in guides.items()}}
    return groups, pivots, sections, linkage


def convert(doc, binary):
    groups, pivots, sections, linkage = batch(doc, binary)
    scene = {key: doc[key] for key in ("asset", "extensionsUsed", "textures", "materials", "samplers")}
    nodes, meshes, views, accessors = [], [], [], []
    blob = bytearray()
    scene.update(scene=0, scenes=[{"nodes": [0]}], nodes=nodes, meshes=meshes, bufferViews=views,
                 accessors=accessors, images=[])
    indices = {}

    def view(data):
        blob.extend(b"\0" * (-len(blob) % 4))
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
        blob.extend(data)
        return len(views) - 1

    def accessor(key, data):
        array = data.astype("<f4" if key != "indices" else "<u2" if data.max() < 65536 else "<u4")
        acc = {"bufferView": view(array.tobytes()), "count": len(array),
               "componentType": {"f": 5126, "H": 5123, "I": 5125}[array.dtype.char],
               "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3"}[array.shape[1]]}
        if key == "POSITION":
            acc.update(min=array.min(axis=0).tolist(), max=array.max(axis=0).tolist())
        accessors.append(acc)
        return len(accessors) - 1

    def add(name, parent, section, **fields):
        indices[name] = len(nodes)
        if parent:
            nodes[indices[parent]].setdefault("children", []).append(len(nodes))
        nodes.append(dict(name=name, extras={"openrc_section": section}, **fields))

    for image in doc["images"]:
        src = doc["bufferViews"][image["bufferView"]]
        start = src.get("byteOffset", 0)
        scene["images"].append(dict(image, bufferView=view(binary[start:start + src["byteLength"]])))
    add("airplane", None, "core")
    add("visual_frame", "airplane", "core")
    add("thrust_frame", "visual_frame", "propeller", translation=pivots["propeller_spin"].tolist())
    for name, section in sections.items():
        parent = {"tailwheel_axle": "tail_steer", "propeller_spin": "thrust_frame"}.get(name, "visual_frame")
        origin = pivots["propeller_spin"] if parent == "thrust_frame" else pivots[parent]
        add(name, parent, section, translation=(pivots[name] - origin).tolist())
        # The common adapter turns about local X, so give the rudder an upright X axis.
        if name == "rudder_hinge":
            nodes[-1]["rotation"] = [0, 0, 0.5**0.5, 0.5**0.5]

    triangles = 0
    for (frame, section, part), materials in groups.items():
        basis = rotation(nodes[indices[frame]])
        name = f"{section}_{frame}_{part}"
        add(name, frame, section, mesh=len(meshes))
        primitives = []
        for material, sources in materials.items():
            offset = 0
            for source in sources:
                source["indices"] += offset
                offset += len(source["POSITION"])
            merged = {key: np.concatenate([s[key] for s in sources]) for key in sources[0]}
            merged["POSITION"] = (merged["POSITION"] - pivots[frame]) @ basis
            merged["NORMAL"] = merged["NORMAL"] @ basis
            faces = merged.pop("indices")
            triangles += len(faces) // 3
            primitives.append({"indices": accessor("indices", faces), "material": material,
                               "attributes": {k: accessor(k, v) for k, v in merged.items()}})
        meshes.append({"name": name, "primitives": primitives})
    counts = {"triangles": triangles, "mesh_instances": len(meshes),
              "surfaces": sum(len(m["primitives"]) for m in meshes)}
    return pack(scene, blob), scene, counts, linkage


def geometry(scene, source, glb, counts, linkage):
    nodes = scene["nodes"]
    by_name = {n["name"]: n for n in nodes}
    parents = {nodes[i]["name"]: n["name"] for n in nodes for i in n.get("children", [])}
    design = json.loads((HERE / "blender/dimensions.json").read_text())

    def record(name, **extra):
        node = by_name[name]
        basis = dict(zip("xyz", rotation(node).T.round(10).tolist()))
        return dict(node=name, parent=parents[name], rest_translation=node["translation"],
                    rest_basis=basis, **extra)

    parts = {}
    for role in HINGES:
        name = role + "_hinge"
        rudder = role == "rudder"
        parts[name] = record(name, app_sign=1 if rudder else -1, range_deg=[-55, 55],
                             positive="trailing edge right" if rudder else "trailing edge up",
                             range_source="Blender linkage inspection range. Flight travel belongs to aircraft data.")
    for name in GEAR.values():
        parts[name] = record(name)
    parts["propeller_spin"] = record("propeller_spin", positive="CCW viewed from nose")
    diameter = dict(design["propeller"], unit="m", value=design["propeller"]["value"] / 1000)
    return {
        "schema": "openrc-impulso-xl-geometry v1", "revision": "visual-v1-" + sha(glb)[:12],
        "catalog_id": FAMILY, "source_alias": "impulso_xl", "generator": GENERATOR,
        "status": "Original Impulso XL airframe. Rig dimensions and servo layout are design estimates.",
        "inputs": {"source": "Impulso-XL.glb", "source_sha256": sha(source),
                   "glb_path": URI, "glb_sha256": sha(glb)},
        "units": "m", "axes": {"nose": "-Z", "right": "+X", "up": "+Y"},
        "datum": {"definition": "Spinner tip on thrust axis. Wing root leading edge lies aft along +Z.",
                  "model_z_le": design["wing"]["value"][0] / 1000, "model_y_thrust": 0},
        "dimensions": {"span_m": design["span"]["value"] / 1000, "length_m": design["length"]["value"] / 1000},
        "scene": {"counts": counts}, "linkage": linkage, "articulations": parts,
        "thrust": record("thrust_frame", spin_node="propeller_spin", propeller_diameter=diameter),
        "landmarks": {"nose_spinner_tip": {"model_m": [0, 0, 0], "source": "Blender assembly origin"}},
    }


def bindings():
    controls = {}
    for role in HINGES:
        node = role + "_hinge"
        hinge = dict(key=role, node=node, source="geometry_articulation", geometry_ref="articulations." + node)
        controls[role] = dict(visual_only=False, hinges=[hinge])
    gear = [dict(role=role, node=node, wrapper="gear_steering" if role == "steering" else "gear_" + role + "_wheel",
                 geometry_ref="articulations." + node) for role, node in GEAR.items()]
    family = {
        "family_id": FAMILY, "builder": {"script": "res://aircraft/imported_model.gd", "adapter": "imported_glb"},
        "geometry": {"script": "res://aircraft/impulso_xl_geometry.gd",
                     "source": (HERE / "geometry.json").relative_to(ROOT).as_posix(),
                     "revision_path": "revision", "identity_path": "catalog_id",
                     "datum": {k: {"path": "datum." + k} for k in ("model_z_le", "model_y_thrust")}},
        "asset": {"kind": "imported_glb", "path": URI, "identity_path": "source_alias"},
        "bindings": {"controls": controls,
                     "rotor": {"present": True, "node": "propeller", "spin_node": "propeller_spin",
                               "diameter": {"path": "thrust.propeller_diameter.value"},
                               "source": "geometry_articulation", "geometry_ref": "articulations.propeller_spin"},
                     "gear": {"keys": {key: key for key in GEAR}},
                     "crash": {"provider": "gltf_extras", "metadata_script": "", "asset_node": ""}},
        "authoring_sources": [],
        "construction": {"version": 1, "hinge_axis": "+X", "gear": gear, "material_grow": [],
                         "rotor": {"frame_node": "thrust_frame", "geometry_ref": "thrust", "axis": "-Z"}},
    }
    return {"schema": "openrc-aircraft-model-bindings", "version": 2, "families": [family]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    source = args.source.read_bytes()
    doc, binary = unpack(source)
    glb, scene, counts, linkage = convert(doc, binary)
    original = sum(doc["accessors"][p["indices"]]["count"] for n in doc["nodes"] if "mesh" in n
                   for p in doc["meshes"][n["mesh"]]["primitives"])
    if counts["triangles"] * 3 != original:
        raise ValueError("Triangle count changed while consolidating the rig")
    data = geometry(scene, source, glb, counts, linkage)
    script = (f"# Generated by {GENERATOR}.\nextends RefCounted\n\n"
              'const LINKAGE := preload("res://aircraft/impulso_xl_linkage.gd")\n'
              'const CRASH_SECTIONS := preload("res://aircraft/impulso_xl_crash.gd")\n\n'
              'const DATA := ' + json.dumps(data, indent="\t") + '\n')
    outputs = {ASSET: glb, SCRIPT: script.encode(),
               HERE / "geometry.json": (json.dumps(data, indent=2) + "\n").encode(),
               HERE / "model-bindings.json": (json.dumps(bindings(), indent=2) + "\n").encode()}
    for dest, content in outputs.items():
        if args.check:
            if not dest.is_file() or dest.read_bytes() != content:
                raise SystemExit(f"Stale {dest.relative_to(ROOT)}")
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(content)
    print(json.dumps(dict(counts, glb_sha256=sha(glb))))


if __name__ == "__main__":
    main()
