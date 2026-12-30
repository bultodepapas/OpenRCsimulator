"""Pack the verified R3 GLB for OpenRC using Blender 5.2.2's bundled Python.

The R3 scene has closed shells. Split only along those boundaries to preserve
winding and shading. Group static opaque parts in each section using one tiny
PBR palette. Keep the Ghost UVs, glass, instruments and lamp groups separate.
"""

import argparse
from collections import defaultdict
import hashlib
import json
from math import cos, radians, sin
from pathlib import Path
import struct
import tempfile
import zlib

import numpy as np

from runtime_gear import DIMENSIONS, DRAWING, EXHAUST_UP_DEG, ROLES, UNIT, hot_outlet, model, samples, wheel_paths

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FAMILY = "a10-thunderbolt"
ASSETS = ROOT / "app/assets/aircraft" / FAMILY
GENERATOR = f"assets/aircraft/{FAMILY}/build_runtime.py"
R3 = "bd87b677dee49f1be8e7e82b2ad6b7d9965c735b892a3cbf1fdcda24c2c8406a"
VECTORS = ("", "SCALAR", "VEC2", "VEC3", "VEC4")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unpack(raw):
    magic, version, size, length, kind = struct.unpack_from("<4sIII4s", raw)
    assert (magic, version, size, kind) == (b"glTF", 2, len(raw), b"JSON")
    start = 20 + length
    assert struct.unpack_from("<I4s", raw, start) == (size - start - 8, b"BIN\0")
    return json.loads(raw[20:start]), raw[start + 8:]


def attribute(doc, binary, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
    assert "byteStride" not in view and "sparse" not in acc
    width = VECTORS.index(acc["type"])
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return np.frombuffer(binary, dtype, acc["count"] * width, offset).reshape(-1, width)


def shells(points, triangles):
    """Weld only for component recognition. Keep original UV and normal splits."""
    neighbors = defaultdict(list)
    for i, face in enumerate(triangles):
        for vertex in face:
            neighbors[tuple(points[vertex])].append(i)
    seen = set()
    for i in range(len(triangles)):
        if i in seen:
            continue
        todo, group = [i], []
        while todo:
            j = todo.pop()
            if j in seen:
                continue
            seen.add(j)
            group.append(j)
            for vertex in triangles[j]:
                todo.extend(neighbors.pop(tuple(points[vertex]), ()))
        faces = triangles[sorted(group)]
        xyz = points[faces.ravel()][:, [0, 2, 1]] / UNIT
        xyz[:, 1] += DRAWING["wing_le"]
        yield xyz.min(axis=0), xyz.max(axis=0), faces


def gear_carrier(lo, hi, material):
    """Separate the gear.py door panels, trunnions, sliders and fixed well lining.

    Use the limits of complete shells in R3 drawing coordinates. The upper
    oleo and wiring follow the trunnion, the piston and axle move with the hub.
    """
    x, station, bottom = lo
    _, aft, top = hi
    if station < 300:
        if station > 230 and (bottom < -30 or station > 244):
            return "door_nose"
        if x > 32 and aft < 170:
            return "door_cheek"
        return "retract_nose" if bottom < -30 else "A10_RC"
    side = "left" if x < 0 else "right"
    # The long panel starts at the rear bulkhead. The lower leaf narrows
    # around the leg and carries two thin ribs plus a line of small screws.
    upper = station > 570 and material != "brass" and (bottom < -28 or aft > 577.7)
    lower = station > 547.4 and bottom < -70 and (top - bottom > 25 or hi[0] - x < 2)
    rib = station > 557 and material == "white" and top - bottom < 1.5 and bottom < -70
    if upper or lower or rib:
        return "door_" + side
    if top < -76 or (top < -74 and bottom < -85):
        return "compression_" + side
    if station > 510 and (bottom < -40 or 540 < station < 543 or aft - station > 22):
        return "retract_" + side
    return "A10_RC"


def portions(name, material, data, faces, parent):
    """Reuse untouched control and wheel meshes in their own moving frame."""
    if name not in ("Undercarriage", "TF34_left", "TF34_right"):
        yield parent, faces
        return
    parts = defaultdict(list)
    for lo, hi, group in shells(data["POSITION"], faces):
        target = parent
        if name == "Undercarriage":
            target = gear_carrier(lo, hi, material)
        elif (lo[1] > 656 and hi[1] < 687 and lo[2] > 42 and hi[2] < 117
              and max(abs(lo[0]), abs(hi[0])) < 134):
            # The 28 blades and hub lie inside the annular intake liner.
            target = "fan_" + name.split("_")[1]
        parts[target].append(group)
    for target, groups in parts.items():
        yield target, np.concatenate(groups)


def rotation(node):
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + 2 * (w * cross + cross @ cross) / (x*x + y*y + z*z + w*w)


def png(rgb):
    """Encode an 8-bit RGB palette or map without file- or host-specific tags."""
    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data)))
    height, width, channels = rgb.shape
    assert channels == 3 and rgb.dtype == np.uint8
    header = struct.pack(">2I5B", width, height, 8, 2, 0, 0, 0)
    rows = b"".join(b"\0" + row.tobytes() for row in rgb)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def paint_maps(doc, binary):
    import OpenImageIO as oiio

    maps = {}
    with tempfile.TemporaryDirectory() as scratch:
        for image in doc["images"]:
            name = image["name"]
            view = doc["bufferViews"][image["bufferView"]]
            offset = view["byteOffset"]
            data = binary[offset:offset + view["byteLength"]]
            maps[name + ".png"] = data
            source = Path(scratch, name + ".png")
            source.write_bytes(data)
            pixels = oiio.ImageBuf(str(source))
            assert pixels.spec().width == pixels.spec().height == 4096
            for side in ([2048, 1024] if name == "paint" else [1024]):
                small = oiio.ImageBufAlgo.resize(
                    pixels, "lanczos3", roi=oiio.ROI(0, side, 0, side, 0, 1, 0, 3), nthreads=2)
                maps[f"{name}_{side}.png"] = png(small.get_pixels(oiio.UINT8))
    return maps


def palette(doc):
    """Sample the centre of a solid 8x8 block for each material."""
    colors = np.zeros((4, 8, 3), dtype=np.uint8)
    orm = np.zeros_like(colors)
    coordinates = {}
    for i, mat in enumerate(doc["materials"]):
        pbr = mat["pbrMetallicRoughness"]
        if mat["name"] == "skin":
            continue
        y, x = divmod(i, 8)
        linear = np.array(pbr["baseColorFactor"][:3])
        srgb = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear**(1/2.4) - 0.055)
        colors[y, x] = np.rint(255 * srgb)
        orm[y, x] = np.rint([255, 255 * pbr["roughnessFactor"], 255 * pbr["metallicFactor"]])
        coordinates[mat["name"]] = [(x + 0.5) / 8, (y + 0.5) / 4]
    return coordinates, [png(a.repeat(8, 0).repeat(8, 1)) for a in [colors, orm]]


def rig(source, add):
    """Build the hierarchy at sample zero. Origins below describe deployed space."""
    add("A10_RC", None, "core")
    positions = {"A10_RC": np.zeros(3)}
    for node in source["nodes"]:
        if node["name"].endswith("_hinge"):
            add(node["name"], "A10_RC", node["extras"]["openrc_section"],
                translation=node["translation"], rotation=node.get("rotation", [0, 0, 0, 1]))
    for side, (x, s, z) in zip(ROLES, DRAWING["fan_centers"]):
        fan = "fan_" + side
        positions[fan] = np.array(model(x, s + 31, z - 1.45))
        add(fan, "A10_RC", "engine", translation=positions[fan].tolist())
    rows = samples()
    wheels = wheel_paths()
    for name, pose in rows[0]["nodes"].items():
        positions[name] = np.array(pose["translation"])
        w, x, y, z = pose["rotation_wxyz"]
        add(name, "A10_RC", "gear", translation=pose["translation"], rotation=[x, y, z, w])
    for role, wheel in wheels.items():
        parent = "retract_" + role
        if role == "nose":
            steer = wheel["steer_node"] = "nose_steering"
            positions[steer] = np.array(model(22, 204, -59))
            add(steer, parent, "gear", translation=(positions[steer] - positions[parent]).tolist())
            parent = steer
        slider = wheel["compression_node"] = "compression_" + role
        spin = wheel["spin_node"] = "wheel_" + role + "_spin"
        hub = positions[slider] = np.array(wheel["center_model"][-1])
        add(slider, parent, "gear", translation=(hub - positions[parent]).tolist())
        add(spin, slider, "gear")
    return positions, dict(version=1, retraction=dict(samples=rows), wheels=wheels)


def batches(doc, binary, origins, palette_uv):
    parents = {i: node["name"] for node in doc["nodes"] for i in node.get("children", [])}
    groups = defaultdict(lambda: defaultdict(list))
    for i, node in enumerate(doc["nodes"]):
        if "mesh" not in node:
            continue
        section, name = node["extras"]["openrc_section"], node["name"]
        assert not any(k in node for k in ("rotation", "translation", "scale", "matrix"))
        for primitive in doc["meshes"][node["mesh"]]["primitives"]:
            material = doc["materials"][primitive["material"]]["name"]
            data = {k: attribute(doc, binary, j) for k, j in primitive["attributes"].items()}
            indices = attribute(doc, binary, primitive["indices"]).reshape(-1, 3)
            for parent, faces in portions(name, material, data, indices, parents[i]):
                used, triangles = np.unique(faces.ravel(), return_inverse=True)
                arrays = {k: a[used] for k, a in data.items()}
                label = name
                if name == "Nose_fork":
                    # Blender's steering axis was local X. The shared rig uses local Y.
                    parent = "compression_nose"
                    for key in ("POSITION", "NORMAL"):
                        attr = arrays[key]
                        attr[:, :2] = attr[:, [1, 0]] * [-1, 1]
                    arrays["POSITION"] += origins["nose_steering"] - origins[parent]
                elif parent in origins:
                    arrays["POSITION"] -= origins[parent]
                    if name == "Undercarriage":
                        label = "Wells" if parent == "A10_RC" else "Hardware_" + parent
                    elif parent.startswith("fan_"):
                        label = "Blades_" + parent
                    elif name.startswith("Cockpit_"):
                        label = "Cockpit"
                    elif name in ("Belly_fittings", "Nose_and_antennas"):
                        label = "Fuselage"
                target = material
                if material == "lamp":
                    target = "light_landing" if name == "Undercarriage" else (
                        "light_strobe" if name.startswith("Fin_") else "light_tail")
                elif material in ("port", "starboard"):
                    target = "light_red" if material == "port" else "light_green"
                elif material not in ("skin", "glass", "phosphor"):
                    target = "hardware"
                    arrays["TEXCOORD_0"] = np.tile(palette_uv[material], (len(used), 1))
                if target != "skin":
                    arrays.pop("TANGENT", None)
                    if target != "hardware":
                        arrays.pop("TEXCOORD_0", None)
                arrays["indices"] = triangles.reshape(-1, 1)
                groups[parent, label, section][target].append(arrays)
    return groups


def convert(doc, binary):
    blob = bytearray()
    nodes, meshes, views, attributes = [], [], [], []
    indices, materials = {}, []

    def view(raw):
        blob.extend(b"\0" * (-len(blob) % 4))
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(raw)))
        blob.extend(raw)
        return len(views) - 1

    def accessor(key, data):
        a = data.astype("<f4" if key != "indices" else "<u2" if data.max() < 65536 else "<u4")
        acc = dict(bufferView=view(a.tobytes()), count=len(a), type=VECTORS[a.shape[1]],
                   componentType={"f": 5126, "H": 5123, "I": 5125}[a.dtype.char])
        if key == "POSITION":
            acc.update(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())
        attributes.append(acc)
        return len(attributes) - 1

    def add(name, parent, section, **fields):
        assert name not in indices
        indices[name] = len(nodes)
        if parent:
            nodes[indices[parent]].setdefault("children", []).append(len(nodes))
        nodes.append(dict(name=name, extras={"openrc_section": section}, **fields))

    origins, gear = rig(doc, add)
    palette_uv, images = palette(doc)
    originals = {m["name"]: m for m in doc["materials"]}
    # SkinQuality binds only the requested Ghost maps on the built instance.
    materials.append(dict(name="skin", pbrMetallicRoughness=dict(metallicFactor=0.14, roughnessFactor=0.47)))
    materials.append(dict(name="hardware", pbrMetallicRoughness=dict(
        baseColorTexture={"index": 0}, metallicRoughnessTexture={"index": 1})))
    for name, original in (("glass", "glass"), ("phosphor", "phosphor"), ("light_red", "port"),
                           ("light_green", "starboard"), ("light_tail", "lamp"),
                           ("light_strobe", "lamp"), ("light_landing", "lamp")):
        materials.append(dict(originals[original], name=name))
    slots = {m["name"]: i for i, m in enumerate(materials)}
    counts = {}
    for (parent, name, section), batches_by_slot in batches(doc, binary, origins, palette_uv).items():
        add(name, parent, section, mesh=len(meshes))
        primitives = []
        counts[name] = 0
        for slot in sorted(batches_by_slot, key=slots.get):
            batch = batches_by_slot[slot]
            offset = 0
            for item in batch:
                item["indices"] += offset
                offset += len(item["POSITION"])
            merged = {k: np.concatenate([s[k] for s in batch]) for k in batch[0]}
            triangles = merged.pop("indices")
            counts[name] += len(triangles) // 3
            primitives.append(dict(indices=accessor("indices", triangles), material=slots[slot],
                                   attributes={k: accessor(k, v) for k, v in merged.items()}))
        meshes.append(dict(name=name, primitives=primitives))
    for side in ("left", "right"):
        assert counts["Blades_fan_" + side] == 28 * 60 + 380 + 668 + 60 + 8 * 48, counts
    assert sum(counts.values()) == 175198, counts
    scene = dict(asset=dict(version="2.0", generator=GENERATOR), scene=0, scenes=[dict(nodes=[0])],
                 nodes=nodes, meshes=meshes, bufferViews=views, accessors=attributes, materials=materials,
                 images=[dict(mimeType="image/png", name=n, bufferView=view(im))
                         for n, im in zip(("color", "orm"), images)],
                 textures=[dict(source=0), dict(source=1)], buffers=[dict(byteLength=len(blob))])
    encoded = json.dumps(scene, separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    glb = (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(encoded) + len(blob), len(encoded), b"JSON")
           + encoded + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    stats = dict(triangles=sum(counts.values()), mesh_instances=len(meshes),
                 surfaces=sum(len(m["primitives"]) for m in meshes), materials=len(materials))
    return glb, gear, stats


def geometry(glb, gear, counts, maps):
    scene, _ = unpack(glb)
    # Godot compares the stowed sample and the scene via a float32 quaternion
    # dot product. At 90 degrees, two rounded sqrt(1/2) components give a
    # squared length below one. Normalize in the consumer's representation.
    # Wheel paths and the GLB stay in the original coordinate precision.
    for row in gear["retraction"]["samples"]:
        for pose in row["nodes"].values():
            q = np.array(pose["rotation_wxyz"], dtype=np.float32)
            pose["rotation_wxyz"] = (q / np.linalg.norm(q)).tolist()
    nodes = scene["nodes"]
    by_name = {n["name"]: n for n in nodes}
    parents = {nodes[i]["name"]: n["name"] for n in nodes for i in n.get("children", [])}

    def binding(name, **fields):
        node = by_name[name]
        return dict(node=name, parent=parents[name], rest_translation=node.get("translation", [0, 0, 0]),
                    rest_basis=dict(zip("xyz", rotation(node).T.round(10).tolist())), **fields)

    controls = {}
    for name in by_name:
        if not name.endswith("_hinge"):
            continue
        role = name.split("_")[0]
        angle = {"aileron": 15, "elevator": 30, "rudder": 25, "flap": 45}[role]
        sign = 1 if role in ("flap", "rudder") else -1
        positive = {"flap": "down", "rudder": "right"}.get(role, "up")
        controls[name] = binding(name, range_deg=[0 if role == "flap" else -angle, angle],
                                 app_sign=sign, positive="trailing edge " + positive)
    assert len(controls) == 10
    gear["bindings"] = {n["name"]: binding(n["name"]) for n in nodes
                        if "mesh" not in n and n["extras"]["openrc_section"] == "gear"}
    angle = radians(EXHAUST_UP_DEG)
    outlets = [dict(position=hot_outlet(*center), direction=[0, sin(angle), cos(angle)],
                    radius_m=14.1 * UNIT, kind="turbine") for center in DRAWING["fan_centers"]]
    return {
        "schema": "openrc-a10-geometry v1", "catalog_id": FAMILY, "source_alias": "a10_thunderbolt",
        "generator": GENERATOR, "revision": "r3-flight-" + sha(glb)[:12],
        "status": "R3 RC exterior. Retract pivots, door motion and visual limits are estimates.",
        "inputs": dict(source="export/A-10.glb", source_sha256=R3, glb_sha256=sha(glb),
                       glb_path=f"res://assets/aircraft/{FAMILY}/{FAMILY}.glb",
                       map_sha256={key: sha(data) for key, data in maps.items()}),
        "units": "m", "axes": dict(nose="-Z", right="+X", up="+Y"),
        "datum": dict(definition="R3 station 455, wing root leading edge", model_z_le=0, model_y_thrust=0),
        "dimensions": {k + "_m": DIMENSIONS[k]["value"] * 0.001 for k in ("span", "length")},
        "scene": dict(counts=counts), "articulations": controls, "gear_rig": gear, "exhausts": outlets,
        "landmarks": dict(nose_tip=dict(model_m=model(-5.5, 0, -18), source="body.py cosmetic muzzle rim")),
    }


def metadata(glb, gear, counts, maps):
    data = geometry(glb, gear, counts, maps)
    script = (f"# Generated by {GENERATOR}.\nextends RefCounted\n\n"
              'const VISUAL := preload("res://aircraft/a10_visual.gd")\n\n'
              'const DATA := ' + json.dumps(data, indent="\t") + '\n')
    return {ROOT / "app/aircraft/a10_geometry.gd": script.encode(),
            HERE / "geometry.json": (json.dumps(data, indent=2) + "\n").encode()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True, help="R3 export/A-10.glb")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    raw = args.source.read_bytes()
    if sha(raw) != R3:
        raise SystemExit("Expected the verified A-10 R3 Blender export")
    doc, binary = unpack(raw)
    glb, gear, counts = convert(doc, binary)
    maps = paint_maps(doc, binary)
    outputs = metadata(glb, gear, counts, maps)
    outputs[ASSETS / (FAMILY + ".glb")] = glb
    outputs.update({ASSETS / name: content for name, content in maps.items()})
    for path, content in outputs.items():
        if args.check:
            if not path.is_file() or path.read_bytes() != content:
                raise SystemExit("Stale " + str(path))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
    print(json.dumps(dict(counts, glb_sha256=sha(glb))))


if __name__ == "__main__":
    main()
