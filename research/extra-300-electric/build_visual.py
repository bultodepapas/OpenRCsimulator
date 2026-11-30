#!/usr/bin/env python3
"""Build the OpenRC presentation from the immutable Extra 300 EP delivery.

The input is the author's complete GLB, pinned below.  We retain every source
triangle, material, decoded embedded-image pixel and morph target. The pinned
Pillow decoder converts delivered JPEGs to lossless PNG because the pinned
Windows Godot JPEG memory loader rejects the delivery's JPEG streams. Install
`research/extra-300-electric/requirements.txt` before generating. Only leaf primitives with
the same rigid parent, exact local transform, crash section, assembly and
material are concatenated; vertex bytes are copied without modification.  The
output hierarchy supplies OpenRC's rigid control, rotor and wheel pivots.

Usage: python research/extra-300-electric/build_visual.py [--check]
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import io
import json
import math
import struct
from collections import defaultdict
from pathlib import Path

import PIL
from PIL import Image, PngImagePlugin
from zlib_ng import zlib_ng

if PIL.__version__ != "11.2.1" or zlib_ng.ZLIBNG_RUNTIME_VERSION != "2.2.5":
    raise SystemExit("Install the pinned research/extra-300-electric/requirements.txt")

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "EXTRA 300 Electric/Extra300_completo.glb"
SOURCE_SHA = "dc9e55dfc881243a6975565581a1506c1692d2f78c40e4866001c90b7eba8524"
ANIMATION_SOURCE = ROOT / "EXTRA 300 Electric/Extra300_mandos_animado.glb"
ANIMATION_SHA = "c434d42f19cbbcf727e1afd1cd7eff768ae3f124362cc8ef75c0d1d91b591d58"
GLB = ROOT / "app/assets/aircraft/extra-300-electric/extra-300-electric.glb"
SIDECAR = GLB.with_suffix(".glb.import")
GEOMETRY = ROOT / "assets/aircraft/extra-300-electric/geometry.json"
SCRIPT = ROOT / "app/aircraft/extra_300_electric_geometry.gd"
GENERATOR = "research/extra-300-electric/build_visual.py"


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_glb(raw: bytes) -> tuple[dict, bytes]:
    magic, version, size = struct.unpack_from("<4sII", raw)
    if (magic, version, size) != (b"glTF", 2, len(raw)):
        raise ValueError("Expected a complete glTF 2 binary")
    offset = 12
    chunks = {}
    while offset < len(raw):
        length, kind = struct.unpack_from("<I4s", raw, offset)
        offset += 8
        if kind in chunks or offset + length > len(raw):
            raise ValueError("Invalid GLB chunk")
        chunks[kind] = raw[offset:offset + length]
        offset += length
    document = json.loads(chunks[b"JSON"])
    if len(document["buffers"]) != 1 or document["buffers"][0].get("uri"):
        raise ValueError("Expected one embedded buffer")
    return document, chunks[b"BIN\0"]


def write_glb(doc: dict, binary: bytes) -> bytes:
    js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    js += b" " * (-len(js) % 4)
    binary += b"\0" * (-len(binary) % 4)
    size = 12 + 8 + len(js) + 8 + len(binary)
    return (struct.pack("<4sII", b"glTF", 2, size)
            + struct.pack("<I4s", len(js), b"JSON") + js
            + struct.pack("<I4s", len(binary), b"BIN\0") + binary)


def vector_basis(rotation: list[float]) -> dict:
    x, y, z, w = rotation
    norm = math.sqrt(x*x + y*y + z*z + w*w)
    x, y, z, w = (v / norm for v in (x, y, z, w))
    return {
        "x": [1-2*(y*y+z*z), 2*(x*y+z*w), 2*(x*z-y*w)],
        "y": [2*(x*y-z*w), 1-2*(x*x+z*z), 2*(y*z+x*w)],
        "z": [2*(x*z+y*w), 2*(y*z-x*w), 1-2*(x*x+y*y)],
    }


def section(name: str, parent_section: str = "") -> str:
    if parent_section:
        return parent_section
    if name in ("Canopy", "Marco_Canopy"):
        return "canopy"
    if name.startswith(("Motor_", "Tornillo_Motor_")):
        return "engine"
    if name.startswith(("Carenado_", "Eje_", "Llanta_", "Rin_", "Tren_", "Tuerca_Eje_", "Montante_Tren_")):
        return "gear"
    if name.startswith(("Bisagra_Elevador_", "Estabilizador_", "Film_Estabilizador")):
        return "horizontal_tail"
    if name.startswith(("Bisagra_Timon_", "Deriva_", "Film_Deriva")):
        return "vertical_tail"
    wing_prefixes = ("A2_", "Alma_Larguero_", "Bancada_Servo_Ala_", "Bisagra_Aleron_",
                     "Borde_Ataque_", "Borde_Fuga_", "Chapa_Raiz_", "Diagonal_BS_", "Escuadra_",
                     "Film_Ala_", "Gancho_Ala_", "Horquilla_Aleron_", "Larguero_Inf_", "Larguero_Sup_",
                     "Larguero_Trasero_", "Refuerzo_Tubo_", "Servo_Aleron_", "Tapa_Servo_Ala_",
                     "Tornillo_Tapa_", "Varilla_Aleron_", "W1_", "W1b_", "W2_", "W3_", "W4_",
                     "W5_", "W6_", "WS_")
    if name.startswith(wing_prefixes):
        if "_L" in name:
            return "wing_left"
        if "_R" in name:
            return "wing_right"
    return "core"


def assembly(name: str, part: str) -> str:
    """Do not merge separate visible assemblies merely because materials match."""
    if name.startswith(("Piloto", "Casco_", "Arnes_", "Paracaidas_")):
        return "pilot"
    if name.startswith(("Instrumento_", "Breaker_", "Interruptor_", "Radio_", "Cuadrante_",
                        "Palanca_", "Tablero", "Brujula_", "Llave_", "Tina_", "Asiento_")):
        return "cockpit"
    if name.startswith("Film_") or name in ("Canopy", "Capota", "Marco_Canopy"):
        return name.lower()
    if name.startswith(("Servo_", "Pivote_Servo_", "Giro_Servo_", "Bancada_Servo_")):
        return "servo"
    return part


def reparent(nodes: list, child: int, old_parent: int, new_parent: int) -> None:
    nodes[old_parent]["children"].remove(child)
    nodes[new_parent].setdefault("children", []).append(child)


def prepare_hierarchy(doc: dict) -> tuple[int, dict]:
    nodes = doc["nodes"]
    root = doc["scenes"][doc.get("scene", 0)]["nodes"][0]
    assert nodes[root]["name"] == "Extra300_root"
    nodes[root]["name"] = "Extra300Electric"
    frame = len(nodes)
    nodes.append({"name": "visual_frame", "translation": [0.0, 0.03415, 0.05982472],
                  "rotation": [0.0, 1.0, 0.0, 0.0], "children": nodes[root]["children"]})
    nodes[root]["children"] = [frame]
    by_name = {n.get("name"): i for i, n in enumerate(nodes)}
    pivots = {}
    for old, new, part in (
        ("Pivote_Aleron_L", "aileron_left_hinge", "wing_left"),
        ("Pivote_Aleron_R", "aileron_right_hinge", "wing_right"),
        ("Pivote_Elevador", "elevator_hinge", "horizontal_tail"),
        ("Pivote_Timon", "rudder_hinge", "core"),
        ("Pivote_Helice", "thrust_frame", "core"),
    ):
        index = by_name[old]
        nodes[index]["name"] = new
        nodes[index]["extras"] = {"openrc_section": part, "articulation": True}
        pivots[new] = index

    # Local +X of the author's shaft is its positive spin axis.  The separate
    # frame and identity spin child satisfy the shared rotor wrapper contract.
    thrust = nodes[pivots["thrust_frame"]]
    spin = len(nodes)
    nodes.append({"name": "propeller_spin", "children": thrust["children"],
                  "extras": {"openrc_section": "propeller", "articulation": True}})
    thrust["children"] = [spin]
    pivots["propeller_spin"] = spin

    # The delivered rudder uses local +Y.  Expose it as +X, preserving every
    # child's rest pose through an inverse, rigid basis on the content node.
    rudder = nodes[pivots["rudder_hinge"]]
    h = math.sqrt(0.5)
    rudder["rotation"] = [0.0, 0.0, h, h]
    content = len(nodes)
    nodes.append({"name": "rudder_content", "rotation": [0.0, 0.0, -h, h], "children": rudder["children"]})
    rudder["children"] = [content]

    # Main wheel tyre and rim share an authored geometric centre.  Preserve the
    # tyres and rims in their source positions under physical spin pivots.
    for side, sign in (("left", 1), ("right", -1)):
        suffix = "L" if side == "left" else "R"
        origin = [sign * 0.0983, -0.14505, 0.0574]
        index = len(nodes)
        nodes.append({"name": "wheel_" + side + "_axle", "translation": origin, "children": [],
                      "extras": {"openrc_section": "gear", "articulation": True}})
        nodes[frame]["children"].append(index)
        for prefix in ("Llanta_", "Rin_"):
            child = by_name[prefix + suffix]
            reparent(nodes, child, frame, index)
            assert not any(k in nodes[child] for k in ("translation", "rotation", "scale", "matrix"))
            nodes[child]["translation"] = [-v for v in origin]
        pivots["wheel_" + side + "_axle"] = index

    tail_origin = nodes[by_name["Rueda_Cola"]]["translation"]
    tail = len(nodes)
    nodes.append({"name": "tailwheel_axle", "translation": tail_origin, "children": [],
                  "extras": {"openrc_section": "gear", "articulation": True}})
    nodes[content]["children"].append(tail)
    for name in ("Rueda_Cola", "Rueda_Cola_Rin"):
        child = by_name[name]
        assert nodes[child]["translation"] == tail_origin
        reparent(nodes, child, content, tail)
        nodes[child].pop("translation")
    pivots["tailwheel_axle"] = tail
    return root, pivots


def consolidate(doc: dict, root: int, pivots: dict) -> dict:
    nodes, meshes, accessors = doc["nodes"], doc["meshes"], doc["accessors"]
    fixed_sections = {pivots["aileron_left_hinge"]: "wing_left", pivots["aileron_right_hinge"]: "wing_right",
                      pivots["elevator_hinge"]: "horizontal_tail", pivots["propeller_spin"]: "propeller",
                      pivots["wheel_left_axle"]: "gear", pivots["wheel_right_axle"]: "gear",
                      pivots["tailwheel_axle"]: "gear"}
    groups = defaultdict(list)
    original_triangles = 0
    original_surfaces = 0

    def visit(index: int, parent: int | None, inherited: str = "") -> None:
        nonlocal original_triangles, original_surfaces
        node = nodes[index]
        part = fixed_sections.get(index, inherited)
        if node.get("name") == "rudder_content":
            part = "vertical_tail"
        if node.get("name") == "tailwheel_axle":
            part = "gear"
        if "mesh" in node:
            part = section(node["name"], part)
            node["extras"] = dict(node.get("extras", {}), openrc_section=part)
            mesh = meshes[node["mesh"]]
            for primitive in mesh["primitives"]:
                original_triangles += accessors[primitive["indices"]]["count"] // 3
                original_surfaces += 1
            if len(mesh["primitives"]) == 1 and not node.get("children"):
                prim = mesh["primitives"][0]
                # Morph targets must stay on their original named mesh and weights.
                if not prim.get("targets") and prim.get("mode", 4) == 4:
                    transform = tuple(tuple(node.get(k, default)) for k, default in
                                      (("translation", (0, 0, 0)), ("rotation", (0, 0, 0, 1)), ("scale", (1, 1, 1))))
                    assert "matrix" not in node
                    key = (parent, part, assembly(node["name"], part), transform, prim.get("material"),
                           tuple(sorted(prim["attributes"])))
                    groups[key].append(index)
        for child in node.get("children", []):
            visit(child, index, part)
    visit(root, None)
    return {"groups": [v for v in groups.values() if len(v) > 1],
            "source_triangles": original_triangles, "source_surfaces": original_surfaces}


class BufferBuilder:
    def __init__(self, source: dict, binary: bytes):
        self.source, self.binary = source, binary
        self.data = bytearray()
        self.views, self.accessors = [], []
        self.view_map, self.acc_map = {}, {}

    def add_view(self, data: bytes, attrs: dict | None = None) -> int:
        self.data.extend(b"\0" * (-len(self.data) % 4))
        view = dict(attrs or {}, buffer=0, byteOffset=len(self.data), byteLength=len(data))
        self.data.extend(data)
        self.views.append(view)
        return len(self.views) - 1

    def copy_view(self, index: int) -> int:
        if index not in self.view_map:
            view = self.source["bufferViews"][index]
            start = view.get("byteOffset", 0)
            attrs = {k: v for k, v in view.items() if k not in ("buffer", "byteOffset", "byteLength")}
            self.view_map[index] = self.add_view(self.binary[start:start + view["byteLength"]], attrs)
        return self.view_map[index]

    def copy_accessor(self, index: int) -> int:
        if index not in self.acc_map:
            accessor = copy.deepcopy(self.source["accessors"][index])
            if "bufferView" in accessor:
                accessor["bufferView"] = self.copy_view(accessor["bufferView"])
            if "sparse" in accessor:
                for key in ("indices", "values"):
                    v = accessor["sparse"][key]
                    v["bufferView"] = self.copy_view(v["bufferView"])
            self.acc_map[index] = len(self.accessors)
            self.accessors.append(accessor)
        return self.acc_map[index]

    def raw_accessor(self, index: int) -> bytes:
        a = self.source["accessors"][index]
        assert "sparse" not in a
        view = self.source["bufferViews"][a["bufferView"]]
        size = {5123: 2, 5125: 4, 5126: 4}[a["componentType"]] * {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = view.get("byteStride", size)
        if stride == size:
            return self.binary[start:start + size * a["count"]]
        return b"".join(self.binary[start + i*stride:start + i*stride + size] for i in range(a["count"]))

    def merged(self, primitives: list[dict]) -> dict:
        first = primitives[0]
        out = {k: copy.deepcopy(v) for k, v in first.items() if k not in ("attributes", "indices")}
        out["attributes"] = {}
        count = sum(self.source["accessors"][p["attributes"]["POSITION"]]["count"] for p in primitives)
        for attr in first["attributes"]:
            records = [self.source["accessors"][p["attributes"][attr]] for p in primitives]
            assert all((a["componentType"], a["type"], a.get("normalized", False)) ==
                       (records[0]["componentType"], records[0]["type"], records[0].get("normalized", False)) for a in records)
            data = b"".join(self.raw_accessor(p["attributes"][attr]) for p in primitives)
            a = {k: copy.deepcopy(v) for k, v in records[0].items() if k not in ("bufferView", "byteOffset", "count", "min", "max", "name")}
            a.update(bufferView=self.add_view(data, {"target": 34962}), count=count)
            if attr == "POSITION":
                a["min"] = [min(r["min"][i] for r in records) for i in range(3)]
                a["max"] = [max(r["max"][i] for r in records) for i in range(3)]
            out["attributes"][attr] = len(self.accessors)
            self.accessors.append(a)
        indices, offset = [], 0
        for p in primitives:
            a = self.source["accessors"][p["indices"]]
            fmt = {5123: "<H", 5125: "<I"}[a["componentType"]]
            indices.extend(v[0] + offset for v in struct.iter_unpack(fmt, self.raw_accessor(p["indices"])))
            offset += self.source["accessors"][p["attributes"]["POSITION"]]["count"]
        assert max(indices) < count
        index_bytes = struct.pack("<%dI" % len(indices), *indices)
        out["indices"] = len(self.accessors)
        self.accessors.append({"bufferView": self.add_view(index_bytes, {"target": 34963}),
                               "componentType": 5125, "count": len(indices), "type": "SCALAR"})
        return out


def quat_mul(a: list[float], b: list[float]) -> list[float]:
    x, y, z, w = a
    X, Y, Z, W = b
    return [w*X+x*W+y*Z-z*Y, w*Y-x*Z+y*W+z*X,
            w*Z+x*Y-y*X+z*W, w*W-x*X-y*Y-z*Z]


def unit(q: list[float]) -> list[float]:
    length = math.sqrt(sum(x*x for x in q))
    return [x / length for x in q]


def rotate(q: list[float], v: list[float]) -> list[float]:
    q = unit(q)
    inv = [-q[0], -q[1], -q[2], q[3]]
    return quat_mul(quat_mul(q, [*v, 0.0]), inv)[:3]


def slerp(a: list[float], b: list[float], t: float) -> list[float]:
    a, b = unit(a), unit(b)
    dot = sum(x*y for x, y in zip(a, b))
    if dot < 0:
        b, dot = [-x for x in b], -dot
    if dot > 0.9995:
        return unit([x + t*(y-x) for x, y in zip(a, b)])
    theta = math.acos(min(1.0, dot))
    sin_theta = math.sin(theta)
    return [(math.sin((1-t)*theta)*x + math.sin(t*theta)*y) / sin_theta for x, y in zip(a, b)]


def spinner_tip(doc: dict, binary: bytes) -> list[float]:
    """Measure the foremost actual spinner vertex in the final model frame."""
    nodes = doc["nodes"]
    index = next(i for i, n in enumerate(nodes) if n.get("name") == "Spinner")
    parents = {child: i for i, n in enumerate(nodes) for child in n.get("children", [])}
    reader = BufferBuilder(doc, binary)
    mesh = doc["meshes"][nodes[index]["mesh"]]
    points = []
    for primitive in mesh["primitives"]:
        for point in struct.iter_unpack("<3f", reader.raw_accessor(primitive["attributes"]["POSITION"])):
            v = list(point)
            current = index
            while current in parents:
                n = nodes[current]
                v = [a*b for a, b in zip(v, n.get("scale", [1.0, 1.0, 1.0]))]
                v = rotate(n.get("rotation", [0.0, 0.0, 0.0, 1.0]), v)
                v = [a+b for a, b in zip(v, n.get("translation", [0.0, 0.0, 0.0]))]
                current = parents[current]
            points.append([-v[0], v[1]+0.03415, 0.05982472-v[2]])
    return [round(v, 9) for v in min(points, key=lambda p: p[2])]


def linkage_samples(source: bytes, candidate: dict, candidate_binary: bytes) -> dict:
    """Sample one monotone full-range sweep per channel, then check all 240 frames.

    Each clevis and rod follows only its own surface, including the combined
    portion of the clip.  Saved TRS values are in their existing parent frame.
    """
    if digest(source) != ANIMATION_SHA:
        raise ValueError("Control animation hash differs from the reviewed delivery")
    doc, binary = read_glb(source)
    assert len(doc["animations"]) == 1
    animation = doc["animations"][0]
    reader = BufferBuilder(doc, binary)
    candidate_reader = BufferBuilder(candidate, candidate_binary)
    nodes = {n["name"]: n for n in doc["nodes"]}
    output_nodes = {n["name"]: n for n in candidate["nodes"]}
    channels = {}
    for channel in animation["channels"]:
        name = doc["nodes"][channel["target"]["node"]]["name"]
        prop = channel["target"]["path"]
        sampler = animation["samplers"][channel["sampler"]]
        if prop == "weights":
            continue
        assert sampler.get("interpolation", "LINEAR") == "LINEAR"
        accessor = doc["accessors"][sampler["output"]]
        assert accessor["count"] == 240 and accessor["componentType"] == 5126
        width = {"VEC3": 3, "VEC4": 4}[accessor["type"]]
        channels[name, prop] = [list(v) for v in struct.iter_unpack("<%df" % width, reader.raw_accessor(sampler["output"]))]
    specs = [
        ("aileron_left", "Pivote_Aleron_L", 129, 149, 0,
         ["Giro_Servo_Aleron_L", "Horquilla_Aleron_L", "Varilla_Aleron_L"]),
        ("aileron_right", "Pivote_Aleron_R", 129, 149, 0,
         ["Giro_Servo_Aleron_R", "Horquilla_Aleron_R", "Varilla_Aleron_R"]),
        ("elevator", "Pivote_Elevador", 19, 39, 0,
         ["Giro_Servo_Elevador", "Horquilla_Elevador", "Varilla_Elevador_Cuerno"]),
        ("rudder", "Pivote_Timon", 74, 94, 1,
         ["Giro_Servo_Timon", "Horquilla_Timon", "Varilla_Timon_Cuerno"]),
    ]
    tracks = {}
    for role, pivot, first, last, axis, names in specs:
        baseline = unit(nodes[pivot].get("rotation", [0, 0, 0, 1]))
        inverse = [-baseline[0], -baseline[1], -baseline[2], baseline[3]]
        def angle(frame: int) -> float:
            relative = quat_mul(inverse, unit(channels[pivot, "rotation"][frame]))
            return math.degrees(2*math.atan2(relative[axis], relative[3]))
        props = {name: [p for p in ("translation", "rotation", "scale") if (name, p) in channels] for name in names}
        for name in names:
            assert name in output_nodes, "animated node was consolidated: " + name
            original_node, candidate_node = nodes[name], output_nodes[name]
            if "mesh" in original_node:
                original_mesh = doc["meshes"][original_node["mesh"]]
                candidate_mesh = candidate["meshes"][candidate_node["mesh"]]
                assert len(original_mesh["primitives"]) == len(candidate_mesh["primitives"])
                for original, output in zip(original_mesh["primitives"], candidate_mesh["primitives"]):
                    assert reader.raw_accessor(original["attributes"]["POSITION"]) == candidate_reader.raw_accessor(output["attributes"]["POSITION"])
                    assert reader.raw_accessor(original["indices"]) == candidate_reader.raw_accessor(output["indices"])
            # Frame one is the delivered neutral, and must match the built node.
            for prop in props[name]:
                neutral = output_nodes[name].get(prop, {"translation": [0, 0, 0], "rotation": [0, 0, 0, 1], "scale": [1, 1, 1]}[prop])
                sampled = channels[name, prop][0]
                if prop == "rotation":
                    assert abs(sum(a*b for a, b in zip(unit(neutral), unit(sampled)))) > 1.0-1e-9
                else:
                    assert math.dist(neutral, sampled) < 1e-6, (name, prop, neutral, sampled)
        sweep = sorted((angle(i), i) for i in range(first, last+1))
        limit = 30 if role.startswith("aileron") else 35
        assert abs(sweep[0][0]+limit) < 0.001 and abs(sweep[-1][0]-limit) < 0.001
        assert all(a[0] < b[0] for a, b in zip(sweep, sweep[1:]))
        error = {"translation_m": 0.0, "rotation_deg": 0.0, "scale": 0.0}
        for frame in range(240):
            x = angle(frame)
            upper = next((i for i in range(1, len(sweep)-1) if sweep[i][0] >= x), len(sweep)-1)
            a, b = sweep[upper-1], sweep[upper]
            t = min(1.0, max(0.0, (x-a[0])/(b[0]-a[0])))
            for name in names:
                for prop in props[name]:
                    ref = channels[name, prop][frame]
                    v0, v1 = channels[name, prop][a[1]], channels[name, prop][b[1]]
                    if prop == "rotation":
                        pred = slerp(v0, v1, t)
                        dot = min(1.0, abs(sum(v*w for v, w in zip(unit(ref), pred))))
                        delta = math.degrees(2*math.acos(dot))
                        key = "rotation_deg"
                    else:
                        pred = [v+t*(w-v) for v, w in zip(v0, v1)]
                        delta = math.dist(ref, pred)
                        key = "translation_m" if prop == "translation" else "scale"
                    error[key] = max(error[key], delta)
        assert error["translation_m"] < 0.000025 and error["rotation_deg"] < 0.05 and error["scale"] < 0.00006
        samples = []
        for degrees, frame in sweep:
            poses = []
            for name in names:
                poses.append({p: channels[name, p][frame] for p in props[name]})
            # libm's atan2 can differ by one ulp across hosts.
            samples.append({"angle_deg": round(degrees, 12), "poses": poses})
        tracks[role] = {"hinge": role, "nodes": names, "samples": samples,
                        "max_source_error": {k: round(v, 9) for k, v in error.items()}}
    return {"source": "EXTRA 300 Electric/Extra300_mandos_animado.glb", "sha256": ANIMATION_SHA,
            "method": "21 keyed poses per control; linear translation/scale and shortest quaternion slerp",
            "verification": "all 240 source frames, including combined inputs, compared with angle lookup",
            "tracks": tracks}


def encode_texture(image: Image.Image) -> bytes:
    """Preserve Pillow's scanline filters and ICC profile with a pinned deflater."""
    chunks = PngImagePlugin.getchunks(image, compress_level=0)
    rows = zlib_ng.decompress(b"".join(data for kind, data, _ in chunks if kind == b"IDAT"))
    encoder = zlib_ng.compressobj(9, zlib_ng.DEFLATED, 15, 9, zlib_ng.Z_FILTERED)
    compressed = encoder.compress(rows) + encoder.flush()
    output = io.BytesIO()
    output.write(b"\x89PNG\r\n\x1a\n")
    for kind, data, _ in chunks:
        if kind != b"IDAT":
            PngImagePlugin.putchunk(output, kind, data)
        elif compressed:
            # Use the same 64 KiB IDAT layout as the reviewed stock textures.
            for start in range(0, len(compressed), 65536):
                PngImagePlugin.putchunk(output, kind, compressed[start:start + 65536])
            compressed = b""
    return output.getvalue()


def output_scene(doc: dict, binary: bytes, root: int, state: dict) -> tuple[dict, bytes, dict]:
    nodes, meshes = doc["nodes"], doc["meshes"]
    parent = {child: i for i, n in enumerate(nodes) for child in n.get("children", [])}
    builder = BufferBuilder(doc, binary)
    # Godot's pinned Windows JPEG memory loader rejected these valid JPEGs even
    # when loading an extracted image directly. Decode once and re-encode the
    # exact RGB/L samples losslessly as PNG for the engine's PNG loader.
    images = copy.deepcopy(doc.get("images", []))
    for im in images:
        if "bufferView" in im:
            view = doc["bufferViews"][im["bufferView"]]
            start = view.get("byteOffset", 0)
            original = binary[start:start + view["byteLength"]]
            assert im["mimeType"] == "image/jpeg"
            with Image.open(io.BytesIO(original)) as image:
                image.load()
                assert image.mode in ("RGB", "L")
                encoded = encode_texture(image)
            im["bufferView"] = builder.add_view(encoded)
            im["mimeType"] = "image/png"
    merged_nodes = {}
    for number, group in enumerate(state["groups"]):
        first = group[0]
        primitives = [meshes[nodes[i]["mesh"]]["primitives"][0] for i in group]
        merged_nodes[first] = builder.merged(primitives)
        nodes[first]["name"] = "batch_%s_%03d" % (nodes[first]["extras"]["openrc_section"], number)
        for index in group[1:]:
            nodes[parent[index]]["children"].remove(index)

    new_nodes, new_meshes = [], []
    counts = {"mesh_instances": 0, "surfaces": 0, "triangles": 0}
    def emit(index: int) -> int:
        src = nodes[index]
        node = {k: copy.deepcopy(v) for k, v in src.items() if k not in ("children", "mesh")}
        output_index = len(new_nodes)
        new_nodes.append(node)
        if "mesh" in src:
            original = meshes[src["mesh"]]
            mesh = {k: copy.deepcopy(v) for k, v in original.items() if k != "primitives"}
            if index in merged_nodes:
                mesh = {"name": node["name"], "primitives": [merged_nodes[index]]}
                # merged_nodes already refers to the new builder's accessors.
                tri = sum(doc["accessors"][meshes[nodes[i]["mesh"]]["primitives"][0]["indices"]]["count"] // 3
                          for i in next(group for group in state["groups"] if group[0] == index))
            else:
                mesh["primitives"] = copy.deepcopy(original["primitives"])
                tri = 0
                for p in mesh["primitives"]:
                    tri += doc["accessors"][p["indices"]]["count"] // 3
                    p["indices"] = builder.copy_accessor(p["indices"])
                    p["attributes"] = {k: builder.copy_accessor(v) for k, v in p["attributes"].items()}
                    for target in p.get("targets", []):
                        for key in target:
                            target[key] = builder.copy_accessor(target[key])
            node["mesh"] = len(new_meshes)
            new_meshes.append(mesh)
            counts["mesh_instances"] += 1
            counts["surfaces"] += len(mesh["primitives"])
            counts["triangles"] += tri
        if src.get("children"):
            node["children"] = [emit(child) for child in src["children"]]
        return output_index
    new_root = emit(root)
    result = {k: copy.deepcopy(v) for k, v in doc.items() if k not in
              ("nodes", "meshes", "scenes", "scene", "images", "bufferViews", "accessors", "buffers")}
    # Godot Compatibility draws transmission-only glTF glass as an opaque surface.
    # A thin clear sheet retains a little reflected light and reveals the cockpit.
    glass_opacity = {"Canopy_PETG_Claro": 0.12, "Instrumento_Vidrio": 0.06}
    for material in result["materials"]:
        if material["name"] in glass_opacity:
            material["alphaMode"] = "BLEND"
            material["pbrMetallicRoughness"]["baseColorFactor"][3] = glass_opacity[material["name"]]
    result.update(scene=0, scenes=[{"name": "Extra300Electric", "nodes": [new_root]}], nodes=new_nodes,
                  meshes=new_meshes, images=images, bufferViews=builder.views, accessors=builder.accessors,
                  buffers=[{"byteLength": len(builder.data)}])
    assert counts["triangles"] == state["source_triangles"]
    return result, bytes(builder.data), counts


def geometry(doc: dict, source: bytes, glb: bytes, counts: dict, state: dict,
             tip: list[float], linkage: dict) -> dict:
    nodes = {n.get("name"): n for n in doc["nodes"]}
    parents = {doc["nodes"][c]["name"]: n["name"] for n in doc["nodes"] for c in n.get("children", [])}
    def record(name: str, **extra: object) -> dict:
        n = nodes[name]
        return dict(node=name, parent=parents[name], rest_translation=n.get("translation", [0.0, 0.0, 0.0]),
                    rest_basis=vector_basis(n.get("rotation", [0.0, 0.0, 0.0, 1.0])), **extra)
    controls = {}
    for name, travel, positive in (("aileron_left_hinge", 30, "trailing edge up"),
                                   ("aileron_right_hinge", 30, "trailing edge up"),
                                   ("elevator_hinge", 35, "trailing edge up"),
                                   ("rudder_hinge", 35, "trailing edge right")):
        controls[name] = record(name, range_deg=[-travel, travel], app_sign=1, positive=positive,
                                range_source="Owner audit v11: delivered mechanical range; not flight qualification")
    controls["propeller_spin"] = record("propeller_spin", positive="CCW viewed from the nose; +X of thrust_frame")
    for name in ("wheel_left_axle", "wheel_right_axle", "tailwheel_axle"):
        controls[name] = record(name)
    source_hash, glb_hash = digest(source), digest(glb)
    return {
        "schema": "openrc-extra-300-electric-geometry v1", "revision": "visual-v1-" + glb_hash[:12],
        "catalog_id": "extra-300-electric", "source_alias": "extra_300_electric",
        "status": "Owner complete GLB, visual presentation; physical qualification is separate",
        "generator": GENERATOR,
        "inputs": {"source": "EXTRA 300 Electric/Extra300_completo.glb", "source_sha256": source_hash,
                   "glb_sha256": glb_hash, "audit": "EXTRA 300 Electric/Auditoria_Extra300.md"},
        "units": "m", "axes": {"nose": "-Z", "right": "+X", "up": "+Y"},
        "datum": {"position": [0.0, 0.0, 0.0], "definition": "wing-root leading edge, centreline, chord height",
                  "source_gltf_m": [0.0, -0.03415, 0.05982472],
                  "contract_frame": "[x_aft, y_right, z_up] = [z_model, x_model, y_model - 0.03415]; structural z = 0 is the thrust-axis height"},
        "scene": {"source_triangles": state["source_triangles"], "source_surfaces": state["source_surfaces"],
                  "counts": counts, "consolidated_groups": len(state["groups"]),
                  "policy": "same rigid parent, exact local transform, section, assembly and material; morph targets retained",
                  "textures": "source JPEGs decoded by Pillow 11.2.1 and stored as lossless PNG; decoded RGB/L samples unchanged"},
        "articulations": controls,
        "thrust": dict(record("thrust_frame"), spin_node="propeller_spin",
                       propeller_diameter={"value": 0.2286, "unit": "m", "kind": "manual",
                                           "source": "Owner audit v13, APC 9x6E"}),
        "landmarks": {"nose_spinner_tip": {"model_m": tip,
                      "source": "foremost delivered Spinner vertex after source-node transforms and model datum conversion"}},
        "linkage": linkage,
        "evidence": {"source": "Owner complete GLB and audit v14; transforms read from delivered glTF",
                     "linkage": "Surface-driven sampled rigid/scale poses derived from the separate owner animation; film morph defaults unchanged"},
    }


def sidecar() -> bytes:
    # UID is stable per resource and this path hash is Godot's md5(res:// path).
    res = "res://assets/aircraft/extra-300-electric/extra-300-electric.glb"
    name = "extra-300-electric.glb-" + hashlib.md5(res.encode()).hexdigest() + ".scn"
    return (f'''[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\nuid="uid://cyn4xw23j8ptl"\npath="res://.godot/imported/{name}"\n\n[deps]\n\nsource_file="{res}"\ndest_files=["res://.godot/imported/{name}"]\n\n[params]\n\nnodes/root_type=""\nnodes/root_name=""\nnodes/root_script=null\nmesh_library/use_node_names_as_mesh_names=false\nmesh_library/create_categories_from_hierarchy=false\narray_mesh/deduplicate_surfaces=true\nnodes/apply_root_scale=true\nnodes/root_scale=1.0\nnodes/import_as_skeleton_bones=false\nnodes/use_name_suffixes=true\nnodes/use_node_type_suffixes=true\nmeshes/ensure_tangents=true\nmeshes/generate_lods=true\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=1\nmeshes/lightmap_texel_size=0.2\nmeshes/force_disable_compression=true\nskins/use_named_skins=true\nanimation/import=false\nanimation/fps=30\nanimation/trimming=false\nanimation/remove_immutable_tracks=true\nanimation/import_rest_as_RESET=false\nimport_script/path=""\nmaterials/extract=0\nmaterials/extract_format=0\nmaterials/extract_path=""\n_subresources={{}}\ngltf/naming_version=2\ngltf/embedded_image_handling=2\ngltf/texture_map_mode=1\n''').encode()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    source = SOURCE.read_bytes()
    if digest(source) != SOURCE_SHA:
        raise SystemExit("Source GLB hash differs from the reviewed owner delivery")
    doc, binary = read_glb(source)
    tip = spinner_tip(doc, binary)
    root, pivots = prepare_hierarchy(doc)
    state = consolidate(doc, root, pivots)
    result, binary, counts = output_scene(doc, binary, root, state)
    glb = write_glb(result, binary)
    linkage = linkage_samples(ANIMATION_SOURCE.read_bytes(), result, binary)
    data = geometry(result, source, glb, counts, state, tip, linkage)
    json_data = (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode()
    gd = ("# Generated by " + GENERATOR + "; do not edit.\n"
          "extends RefCounted\n\nconst LINKAGE := preload(\"res://aircraft/extra_300_electric_linkage.gd\")\n"
          "const CRASH_SECTIONS := preload(\"res://aircraft/extra_300_electric_crash.gd\")\n\n"
          "const DATA := " + json.dumps(data, ensure_ascii=False, indent="\t") + "\n").encode()
    outputs = {GLB: glb, SIDECAR: sidecar(), GEOMETRY: json_data, SCRIPT: gd}
    for dest, content in outputs.items():
        if args.check:
            if not dest.exists() or dest.read_bytes() != content:
                raise SystemExit("Stale output: " + str(dest.relative_to(ROOT)))
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(content)
    print(json.dumps({"glb_sha256": digest(glb), "source_triangles": state["source_triangles"],
                      "source_surfaces": state["source_surfaces"], **counts,
                      "merged_groups": len(state["groups"])}, indent=2))


if __name__ == "__main__":
    main()
