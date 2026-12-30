"""Generate the experimental articulated model from the frozen reduced source.

The original OBJ and neutral reduction are immutable inputs. This adds OpenRC's
authored pivots, section tags and original high-visibility material assignment.
No physical state or coefficients are obtained from a running renderer.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FAMILY = "guaro3d-twin-porter"
ASSETS = ROOT / "assets/aircraft" / FAMILY
SOURCE = ASSETS / "source/twin-porter-game-input-r2.glb"
SOURCE_SHA = "98d7ba15cb10cbb9a83384addb36c5dff9b4976c892073f721c799247a583168"
SCALE = 1.6 / 339.224412
LE = 43.180963
CHORD_Y = 55.0
THRUST_Y = 54.0736181667
SCRIPT = "research/guaro3d-twin-porter/build_game_visual.py"
IDENTITY = {"x": [1, 0, 0], "y": [0, 1, 0], "z": [0, 0, 1]}
COLORS = [("OpenRC Ivory", [.84, .84, .77, 1]),
          ("OpenRC Orange", [.95, .22, .025, 1]),
          ("OpenRC Navy", [.018, .055, .10, 1]),
          ("OpenRC Rubber", [.018, .021, .025, 1]),
          ("OpenRC Metal", [.33, .36, .39, 1])]
CONTROL = {
    "aileron_left": ("Body1:1", (20, 54.39682, 10.25), [-1, -.004421, 0], -1, 25),
    "aileron_right": ("Body1:15", (-20, 54.39682, 10.25), [-1, .004421, 0], -1, 25),
    "elevator": ("Body1:29", (0, 44.856796, -109.472572), [-1, 0, 0], -1, 30),
    "rudder": ("Body1:23", (0, 69.49, -93.744710), [0, 1, 0], 1, 30),
}
PROPELLER_HUB = {"left": (51.319, 54.439, 95.19), "right": (-51.319, 54.439, 95.19)}
PROPELLER_AXIS = {"left": (.03423, -.06031, .99759), "right": (-.03423, -.06031, .99759)}
SECTIONS = {
    "wing_left": [1, 7, 30, 33], "wing_right": [5, 10, 14, 15],
    "horizontal_tail": [21, 22, 29, 32, 38], "vertical_tail": [16, 23, 26],
    "engine": [3, 4, 6, 12, 20, 25], "propeller": [9, 13],
    "gear": [8, 11, 17, 18, 19, 24, 27, 31, 34, 35, 36],
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def model_point(raw):
    return [-raw[0] * SCALE, raw[1] * SCALE, -raw[2] * SCALE]


def model_axis(raw):
    xyz = [-raw[0], raw[1], -raw[2]]
    length = math.sqrt(sum(v*v for v in xyz))
    return [v/length for v in xyz]


def read_glb(data):
    if struct.unpack_from("<4sII", data) != (b"glTF", 2, len(data)):
        raise ValueError("Expected complete GLB 2")
    length, kind = struct.unpack_from("<I4s", data, 12)
    if kind != b"JSON":
        raise ValueError("Expected JSON first")
    doc = json.loads(data[20:20+length])
    start = 20+length
    size, kind = struct.unpack_from("<I4s", data, start)
    if kind != b"BIN\0":
        raise ValueError("Expected embedded BIN")
    return doc, bytearray(data[start+8:start+8+size])


def write_glb(doc, blob):
    doc["buffers"][0]["byteLength"] = len(blob)
    header = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode()
    header += b" " * (-len(header) % 4)
    blob += b"\0" * (-len(blob) % 4)
    size = 12 + 8 + len(header) + 8 + len(blob)
    return (struct.pack("<4sII", b"glTF", 2, size) + struct.pack("<I4s", len(header), b"JSON")
            + header + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def accessor(doc, blob, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    fmt = {5123: "H", 5125: "I", 5126: "f"}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    step = struct.calcsize(fmt) * n
    offset = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = view.get("byteStride", step)
    return [struct.unpack_from("<" + fmt*n, blob, offset+i*stride) for i in range(a["count"])]


def index_accessor(doc, blob, values):
    blob.extend(b"\0" * (-len(blob) % 4))
    start = len(blob)
    blob.extend(struct.pack("<" + "I"*len(values), *values))
    view = len(doc["bufferViews"])
    doc["bufferViews"].append({"buffer": 0, "byteOffset": start, "byteLength": 4*len(values), "target": 34963})
    result = len(doc["accessors"])
    doc["accessors"].append({"bufferView": view, "componentType": 5125, "count": len(values), "type": "SCALAR"})
    return result


def float_accessor(doc, blob, values, kind):
    blob.extend(b"\0" * (-len(blob) % 4))
    start = len(blob)
    flat = [v for row in values for v in row]
    blob.extend(struct.pack("<"+"f"*len(flat), *flat))
    view = len(doc["bufferViews"])
    doc["bufferViews"].append({"buffer": 0, "byteOffset": start, "byteLength": 4*len(flat), "target": 34962})
    result = len(doc["accessors"])
    doc["accessors"].append({"bufferView": view, "componentType": 5126, "count": len(values), "type": kind})
    if kind == "VEC3":
        doc["accessors"][-1].update(min=[min(v[i] for v in values) for i in range(3)],
                                     max=[max(v[i] for v in values) for i in range(3)])
    return result


def clip(polygon, axis, sign, bound, inside=True):
    """Keep one side of sign*p[axis] = bound. The axis is a coordinate index or a unit vector."""
    def along(p):
        return p[axis] if isinstance(axis, int) else sum(c*n for c, n in zip(p, axis))

    result = []
    if not polygon:
        return result
    for a, b in zip(polygon, polygon[1:] + polygon[:1]):
        da, db = sign*along(a["POSITION"])-bound, sign*along(b["POSITION"])-bound
        ina, inb = (da <= 0, db <= 0) if inside else (da >= 0, db >= 0)
        if ina:
            result.append(a)
        if ina != inb:
            t = da/(da-db)
            p = {key: tuple(x+t*(y-x) for x, y in zip(a[key], b[key])) for key in a}
            if "NORMAL" in p:
                length = math.sqrt(sum(v*v for v in p["NORMAL"]))
                if length > 0:
                    p["NORMAL"] = tuple(v/length for v in p["NORMAL"])
            result.append(p)
    return result


def triangles_of(polygon):
    return [(polygon[0], polygon[i], polygon[i+1]) for i in range(1, len(polygon)-1)]


def primitive_from_triangles(doc, blob, source, triangles):
    if not triangles:
        return None
    keys = list(source["attributes"])
    vertices, indices, lookup = [], [], {}
    for triangle in triangles:
        for vertex in triangle:
            key = tuple(vertex[k] for k in keys)
            if key not in lookup:
                lookup[key] = len(vertices)
                vertices.append(vertex)
            indices.append(lookup[key])
    attributes = {key: float_accessor(doc, blob, [v[key] for v in vertices],
        doc["accessors"][source["attributes"][key]]["type"]) for key in keys}
    return {"attributes": attributes, "indices": index_accessor(doc, blob, indices), "material": source["material"], "mode": 4}


def split_part(doc, blob, node_index, planes, suffix, parent):
    """Geometric half-space clipping, retaining every polygon on either side."""
    node = doc["nodes"][node_index]
    source = doc["meshes"][node["mesh"]]
    selected, stationary = [], []
    for primitive in source["primitives"]:
        arrays = {k: accessor(doc, blob, i) for k, i in primitive["attributes"].items()}
        indices = [r[0] for r in accessor(doc, blob, primitive["indices"])]
        inner, outer = [], []
        for at in range(0, len(indices), 3):
            polygon = [{k: rows[i] for k, rows in arrays.items()} for i in indices[at:at+3]]
            for axis, sign, bound in planes:
                outer.extend(triangles_of(clip(polygon, axis, sign, bound, False)))
                polygon = clip(polygon, axis, sign, bound, True)
            inner.extend(triangles_of(polygon))
        for output, triangles in ((selected, inner), (stationary, outer)):
            p = primitive_from_triangles(doc, blob, primitive, triangles)
            if p:
                output.append(p)
    if not selected or not stationary:
        raise ValueError("Expected a nonempty movable and fixed split: "+node["name"])
    doc["meshes"][node["mesh"]] = {"name": source.get("name", "")+"_moving", "primitives": selected}
    mesh = len(doc["meshes"])
    doc["meshes"].append({"name": source.get("name", "")+suffix, "primitives": stationary})
    index = len(doc["nodes"])
    doc["nodes"].append({"name": node["name"]+suffix, "mesh": mesh, "extras": copy.deepcopy(node["extras"])})
    doc["nodes"][parent]["children"].append(index)


def same_hand_propeller(doc, blob, left, right):
    """Draw the right propeller with the left one's blades. The print mirrors them, but both shafts turn clockwise
    seen from behind (the flight data's one equivalent drive), and a mirrored blade would then push backwards.
    The left rotor is carried rigidly from its shaft to the right one, which leans outboard the other way."""
    hub_left, hub_right = (model_point(PROPELLER_HUB[side]) for side in ("left", "right"))
    a, b = (model_axis(PROPELLER_AXIS[side]) for side in ("left", "right"))
    v = [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
    c = sum(p*q for p, q in zip(a, b))
    skew = [[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]]
    turn = [[(i == j) + skew[i][j] + sum(skew[i][k]*skew[k][j] for k in range(3))/(1+c) for j in range(3)]
            for i in range(3)]

    def carry(rows, origin, target):
        return [[sum(turn[i][k]*(row[k]-origin[k]) for k in range(3))+target[i] for i in range(3)] for row in rows]

    primitives = copy.deepcopy(doc["meshes"][doc["nodes"][left]["mesh"]]["primitives"])
    moved = {}
    for primitive in primitives:
        for key, origin, target in (("POSITION", hub_left, hub_right), ("NORMAL", [0]*3, [0]*3)):
            index = primitive["attributes"][key]
            if index not in moved:
                moved[index] = float_accessor(doc, blob, carry(accessor(doc, blob, index), origin, target), "VEC3")
            primitive["attributes"][key] = moved[index]
    doc["meshes"][doc["nodes"][right]["mesh"]]["primitives"] = primitives


def color_png(color):
    def srgb(v):
        return 12.92*v if v <= .0031308 else 1.055*v**(1/2.4)-.055
    rgb = bytes(round(255*max(0, min(1, srgb(v)))) for v in color[:3]) + b"\xff"
    raw = (b"\0"+rgb*512)*512
    def chunk(kind, data):
        return struct.pack(">I", len(data))+kind+data+struct.pack(">I", zlib.crc32(kind+data))
    return b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR", struct.pack(">IIBBBBB",512,512,8,6,0,0,0))+chunk(b"IDAT",zlib.compress(raw,9))+chunk(b"IEND",b"")


def build():
    source = SOURCE.read_bytes()
    if sha(source) != SOURCE_SHA:
        raise ValueError("Frozen reduced source changed; re-inspect before generation")
    doc, blob = read_glb(source)
    nodes = doc["nodes"]
    groups = {n.get("extras", {}).get("source_group"): i for i, n in enumerate(nodes) if "mesh" in n}
    if len(groups) != 40:
        raise ValueError("Expected exactly forty inspected source groups")
    root = next(i for i, n in enumerate(nodes) if n.get("name") == "airplane")
    nodes[root]["name"] = "visual_frame"
    nodes[root]["translation"] = [0, -CHORD_Y*SCALE, LE*SCALE]
    doc["materials"] = [{"name": name, "pbrMetallicRoughness": {"baseColorFactor": color,
        "metallicFactor": .45 if i == 4 else 0, "roughnessFactor": .78 if i == 3 else .57}}
        for i, (name, color) in enumerate(COLORS)]
    sections = {"Body1:"+str(index): section for section, ids in SECTIONS.items() for index in ids}
    sections["Body673"] = "wing_right"
    for group, node_index in groups.items():
        node = nodes[node_index]
        section = sections.get(group, "core")
        node["extras"] = {"source_group": group, "openrc_section": section}
        node["name"] = "part_" + group.replace(":", "_").lower()
        mesh = doc["meshes"][node["mesh"]]
        output = []
        for primitive in mesh["primitives"]:
            positions = accessor(doc, blob, primitive["attributes"]["POSITION"])
            indices = [row[0] for row in accessor(doc, blob, primitive["indices"])]
            colors = {}
            for at in range(0, len(indices), 3):
                triangle = indices[at:at+3]
                color = 3 if section in ("gear", "propeller") else 1 if section == "vertical_tail" else 0
                if section.startswith("wing_"):
                    a, b, c = (positions[k] for k in triangle)
                    normal_y = (b[2]-a[2])*(c[0]-a[0]) - (b[0]-a[0])*(c[2]-a[2])
                    color = 2 if normal_y < -1e-9 else 1 if abs(sum(positions[k][0] for k in triangle)/3) > .61 else 0
                colors.setdefault(color, []).extend(triangle)
            for color, values in sorted(colors.items()):
                p = copy.deepcopy(primitive)
                p["material"] = color
                p["indices"] = index_accessor(doc, blob, values)
                output.append(p)
        mesh["primitives"] = output
    same_hand_propeller(doc, blob, groups["Body1:9"], groups["Body1:13"])
    # This RC adaptation uses the physical model's outboard aileron region.
    # The print joins the inboard aft panel and tip to it; keep both fixed.
    for group, sign in (("Body1:1", -1), ("Body1:15", 1), ("Body673", 1)):
        split_part(doc, blob, groups[group], [(0, sign, 166*SCALE), (0, -sign, -.36)], "_fixed_aft_panel", root)
    # Deliberately separate the printed tail tire from its connected fork at
    # interior axle/clearance planes; visible geometry remains at its source pose.
    # The last plane cuts the corner between the upper two, or a piece of fork outside the tire would spin with it.
    slant = math.sqrt(.5)
    tail_planes = [(0,1,1.05*SCALE),(0,-1,1.05*SCALE),(1,1,32.6*SCALE),(2,-1,-114.75*SCALE),
                   ((0,slant,-slant),1,((29.1584773-118.1871099)*slant+3.44)*SCALE)]
    for group in ("Body1:8", "Body1:27"):
        split_part(doc, blob, groups[group], tail_planes, "_fixed_fork", root)
    # Original OpenRC solid-color images make the retained CAD UVs usable by the
    # existing paint-kit route. Repeating/overlapping CAD UVs remain documented.
    doc["images"], doc["textures"] = [], []
    for i, (name, color) in enumerate(COLORS[:3]):
        png = color_png(color)
        blob.extend(b"\0"*(-len(blob)%4))
        view = len(doc["bufferViews"])
        doc["bufferViews"].append({"buffer":0,"byteOffset":len(blob),"byteLength":len(png)})
        blob.extend(png)
        doc["images"].append({"name":name,"mimeType":"image/png","bufferView":view})
        doc["textures"].append({"source":i})
        pbr = doc["materials"][i]["pbrMetallicRoughness"]
        pbr["baseColorFactor"] = [1,1,1,1]
        pbr["baseColorTexture"] = {"index":i}
    articulations = {}

    def pivot(name, members, raw, section, axis=None, sign=1, travel=30):
        point = model_point(raw)
        children = [groups[g] for g in members]
        for child in children:
            nodes[root]["children"].remove(child)
            nodes[child]["translation"] = [-v for v in point]
        index = len(nodes)
        nodes.append({"name": name, "translation": point, "children": children,
                      "extras": {"articulation": name, "openrc_section": section}})
        nodes[root]["children"].append(index)
        record = {"node": name, "parent": "visual_frame", "rest_translation": point,
                  "rest_basis": IDENTITY, "source_groups": members,
                  "range_source": "GTP-04 source interfaces; mechanical travel is an OpenRC estimate"}
        if axis is not None:
            record.update(axis=model_axis(axis), app_sign=sign, range_deg=[-travel, travel],
                          positive="trailing edge right" if name == "rudder_hinge" else "trailing edge up")
        articulations[name] = record

    for role, (group, point, axis, sign, travel) in CONTROL.items():
        section = "wing_left" if role == "aileron_left" else "wing_right" if role == "aileron_right" else "horizontal_tail" if role == "elevator" else "vertical_tail"
        members = [group]+(["Body673"] if role == "aileron_right" else [])
        pivot(role+"_hinge", members, point, section, axis, sign, travel)
    for side, group in (("left", "Body1:9"), ("right", "Body1:13")):
        name = "propeller_"+side+"_spin"
        pivot(name, [group], PROPELLER_HUB[side], "propeller")
        articulations[name]["shaft_axis"] = model_axis(PROPELLER_AXIS[side])
        articulations[name]["positive"] = "OpenRC +Z shaft rotation; both shafts co-rotate under the equivalent-drive assumption"
    pivot("wheel_left_axle", ["Body1:18", "Body1:31"], (32.052244, 6.989315, 51.545961), "gear")
    pivot("wheel_right_axle", ["Body1:36", "Body1:35"], (-32.052244, 6.989315, 51.545961), "gear")
    pivot("tailwheel_axle", ["Body1:8", "Body1:27"], (0,29.1584773,-118.1871099), "gear")
    nose = None
    def measure_nose(index, translation):
        nonlocal nose
        node = nodes[index]
        offset = [a+b for a,b in zip(translation,node.get("translation", [0,0,0]))]
        if "mesh" in node:
            for primitive in doc["meshes"][node["mesh"]]["primitives"]:
                for vertex in accessor(doc,blob,primitive["attributes"]["POSITION"]):
                    point = [a+b for a,b in zip(offset,vertex)]
                    if nose is None or point[2] < nose[2]:
                        nose = point
        for child in node.get("children", []):
            measure_nose(child, offset)
    measure_nose(root, [0,0,0])
    public_root = len(nodes)
    nodes.append({"name": "airplane", "children": [root]})
    doc["scenes"][doc.get("scene", 0)]["nodes"] = [public_root]
    doc["asset"]["generator"] = SCRIPT
    data = write_glb(doc, blob)
    geometry = {"schema": "openrc-guaro3d-twin-porter-geometry v1", "catalog_id": FAMILY,
        "source_alias": "guaro3d_twin_porter", "revision": "gtp-v1-"+sha(data)[:12],
        "status": "Experimental RC adaptation; same-RPM aggregate propulsion, estimated physics",
        "inputs": {"source": str(SOURCE.relative_to(ROOT)).replace('\\', '/'), "source_sha256": SOURCE_SHA,
                   "original_obj_sha256": "d4834593e89a067e459ec12b512456618d99a2aa576e61f5214853ed564b5135",
                   "glb_sha256": sha(data)}, "units": "m", "axes": {"nose": "-Z", "right": "+X", "up": "+Y"}, "generator": SCRIPT,
        "datum": {"model_z_le": 0, "model_y_thrust": (THRUST_Y-CHORD_Y)*SCALE,
                  "definition": "wing-root LE, selected chord plane; structural height zero at the estimated centerline drive axis"},
        "scene": {"triangles": sum(doc["accessors"][p["indices"]]["count"]//3 for m in doc["meshes"] for p in m["primitives"]),
                  "source_groups": 40, "material_policy": "Original OpenRC ivory/orange/navy finish; missing author MTL is not reconstructed",
                  "uv_policy": "Retained overlapping/repeating CAD UVs; 512px original flat-color paint bases, not a unique atlas",
                  "adaptations": "Exact source overlap removed before reduction; ailerons clipped to |x|>=0.36 m with inboard aft panels and wingtip caps fixed; connected printed tail tire clipped from fixed fork at interior clearance planes; the right propeller repeats the left one, not its mirror image, so both push forward"},
        "articulations": articulations, "propeller_diameter_m": .308494,
        "landmarks": {"nose_tip": {"model_m": nose, "source": "Foremost retained source vertex at neutral articulation"}},
        "physical_limits": "Two visual co-rotating propellers follow one native equivalent drive; no independent thrust or strike positions"}
    return data, geometry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    glb, geometry = build()
    prefix = ROOT / "app/assets/aircraft" / FAMILY
    encoded = (json.dumps(geometry, ensure_ascii=False, indent=2)+"\n").encode()
    gd = ("# Generated by "+SCRIPT+"; do not edit.\nextends RefCounted\n\nconst DATA := "
          + json.dumps(geometry, ensure_ascii=False, indent="\t")+"\n").encode()
    outputs = {prefix / "guaro3d-twin-porter.glb": glb, ASSETS/"geometry.json": encoded,
               ROOT/"app/aircraft/guaro3d_twin_porter_geometry.gd": gd}
    for path, content in outputs.items():
        if args.check:
            if not path.exists() or path.read_bytes() != content:
                raise SystemExit("Stale output: "+str(path))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
    print(json.dumps({"glb_sha256": sha(glb), "bytes": len(glb), "revision": geometry["revision"]}))


if __name__ == "__main__":
    main()
