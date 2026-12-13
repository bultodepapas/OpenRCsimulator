"""Prepare two licensed Club Field trees from the pinned hedge intake and install the results."""
from __future__ import annotations

from collections import defaultdict
import argparse
import hashlib
import io
import json
from pathlib import Path
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[3]
PLAN = ROOT / "docs/plans/club-field-hedgerow"
OUTPUT = ROOT / "assets/landscape/vegetation/derived/club_hedge_trees"
SOURCE = "landscapelab_hedge_trees"
OUTPUT_SHA256 = {
    "betula.glb": "8ea1ed1ba78b4296611266669ee13c23217e16706cd92b55a769c11daa6c4400",
    "fraxinus.glb": "8dd859d4f6d67231b6e5b54effb9f1322ffe7f3e3b992783e931121d66c9412e",
    "LICENSE_HEDGE_TREES.txt": "686ec9af44b290b4643e1803c76918365d4d1885997ce5d060ba95dac29c1904",
}


def pack_glb(doc, binary):
    data = json.dumps(doc, separators=(",", ":")).encode()
    data += b" " * (-len(data) % 4)
    binary += bytes(-len(binary) % 4)
    return (struct.pack("<4sIIII", b"glTF", 2, 28 + len(data) + len(binary), len(data), 0x4E4F534A)
            + data + struct.pack("<II", len(binary), 0x004E4942) + binary)


def ash(source):
    raw = (source / "Fraxinus/Fraxinus.glb").read_bytes()
    end = 20 + struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:end])
    assert all(set(n) <= {"name", "mesh", "children"} for n in doc["nodes"])
    # The second source mesh is a redundant foliage shell with no UVs for its leaf atlas.
    prims = doc["meshes"][0]["primitives"]
    assert all("TEXCOORD_0" in p["attributes"] for p in prims)
    doc["materials"] = doc["materials"][:2]
    doc.update(nodes=[{"mesh": 0}], meshes=[{"primitives": prims}], scenes=[{"nodes": [0]}], scene=0)
    for mat in doc["materials"]:
        mat["pbrMetallicRoughness"]["metallicFactor"] = 0
    return doc, raw[end + 8:]


def birch(source):
    from PIL import Image
    folder = source / "Betula"
    doc = {"asset": {"version": "2.0"}, "nodes": [{"mesh": 0}], "scene": 0, "scenes": [{"nodes": [0]}],
           "materials": [], "images": [], "textures": [], "accessors": [], "bufferViews": []}
    buf = bytearray()

    def view(data):
        buf.extend(bytes(-len(buf) % 4))
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(data)})
        buf.extend(data)
        return len(doc["bufferViews"]) - 1

    def accessor(rows, form, typ):
        n = len(rows[0])
        v = view(b"".join(struct.pack("<" + form * n, *row) for row in rows))
        doc["accessors"].append({"bufferView": v, "componentType": typ, "count": len(rows),
                                 "type": {1: "SCALAR", 2: "VEC2", 3: "VEC3"}[n],
                                 "min": list(map(min, zip(*rows))), "max": list(map(max, zip(*rows)))})
        return len(doc["accessors"]) - 1

    def texture(data):
        index = len(doc["images"])
        doc["images"].append({"bufferView": view(data), "mimeType": "image/png"})
        doc["textures"].append({"source": index})
        return {"index": index}

    streams = defaultdict(list)
    faces = defaultdict(list)
    group = None
    for ln in (folder / "Betula.obj").read_text().splitlines():
        fields = ln.split()
        if not fields:
            continue
        key, values = fields[0], fields[1:]
        if key in {"v", "vt", "vn"}:
            streams[key].append(tuple(map(float, values)))
        elif key == "usemtl":
            group = values[0]
        elif key == "f":
            corners = [tuple(int(k) - 1 for k in v.split("/")) for v in values]
            for i in range(1, len(corners) - 1):
                faces[group].extend((corners[0], corners[i], corners[i + 1]))
    prims = []
    for group, name in (("LP_Trunk_PS", "trunk"), ("LP_Leaves", "branches")):
        corners = list(dict.fromkeys(faces[group]))
        indices = {c: i for i, c in enumerate(corners)}
        pos = [streams["v"][v] for v, t, n in corners]
        floor = min(p[1] for p in streams["v"])
        pos = [(x, y-floor, z) for x, y, z in pos]
        uv = [(streams["vt"][t][0], 1-streams["vt"][t][1]) for v, t, n in corners]
        attrs = {"POSITION": accessor(pos, "f", 5126), "TEXCOORD_0": accessor(uv, "f", 5126),
                 "NORMAL": accessor([streams["vn"][n] for v,t,n in corners], "f", 5126)}
        prefix = folder / ("Betula_" + name)
        albedo = texture(prefix.with_name(prefix.name + "_albedo.png").read_bytes())
        normal = texture(prefix.with_name(prefix.name + "_normal.png").read_bytes())
        # Supplier RAO/transmission channels -> glTF occlusion/roughness/metallic.
        with Image.open(prefix.with_name(prefix.name + "_raotrans.png")) as im:
            rough, ao, transmission = im.convert("RGB").split()
            png = io.BytesIO()
            Image.merge("RGB", (ao, rough, Image.new("L", im.size, 0))).save(png, "PNG")
        orm = texture(png.getvalue())
        material = {"name": name, "normalTexture": normal, "occlusionTexture": orm,
                    "pbrMetallicRoughness": {"baseColorTexture": albedo, "metallicFactor": 0, "metallicRoughnessTexture": orm}}
        if name == "branches":
            material.update(alphaMode="MASK", alphaCutoff=0.5, doubleSided=True)
        prims.append({"attributes": attrs, "indices": accessor([(indices[c],) for c in faces[group]], "H", 5123),
                      "material": len(doc["materials"])})
        doc["materials"].append(material)
    doc.update(meshes=[{"primitives": prims}], buffers=[{"byteLength": len(buf)}])
    return doc, bytes(buf)


def simplify_bark(doc, binary, work):
    from convert_forest_shrub import accessor_values
    bark = doc["meshes"][0]["primitives"][0]
    accessor = doc["accessors"][bark["indices"]]
    mesh = {"positions": accessor_values(doc, binary, bark["attributes"]["POSITION"]),
            "normals": accessor_values(doc, binary, bark["attributes"]["NORMAL"]),
            "indices": accessor_values(doc, binary, bark["indices"])}
    result = subprocess.check_output(
        ["node", Path(__file__).with_name("simplify_hedge_bark.mjs"), work], input=json.dumps(mesh).encode())
    indices = json.loads(result)
    assert len(indices) % 3 == 0 and len(indices) < accessor["count"]
    binary += bytes(-len(binary) % 4)
    data = struct.pack("<" + "H" * len(indices), *indices)
    accessor.update(bufferView=len(doc["bufferViews"]), byteOffset=0, componentType=5123,
                    count=len(indices), min=[min(indices)], max=[max(indices)])
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(data)})
    binary += data
    doc["buffers"][0]["byteLength"] = len(binary)
    return binary


def convert(work):
    manifest = json.loads((PLAN / "sources.json").read_text())
    intake = ROOT / manifest["source_root"]
    for f in manifest["upstream_files"]:
        if "/Plants/Trees/" in f["path"]:
            assert hashlib.sha256((intake/f["path"]).read_bytes()).hexdigest() == f["sha256"]
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for name, convert_tree in (("fraxinus", ash), ("betula", birch)):
        doc, binary = convert_tree(intake / "landscapelab/Natural/Plants/Trees")
        binary = simplify_bark(doc, binary, work)
        (OUTPUT / (name + ".glb")).write_bytes(pack_glb(doc, binary))


def install(catalog, files):
    notice = OUTPUT / "LICENSE_HEDGE_TREES.txt"
    url = "https://github.com/boku-ilen/landscapelab-assets/tree/5db3a1f78694fb6f31db06464281b5196780b2a4"
    for path in (notice, OUTPUT / "fraxinus.glb", OUTPUT / "betula.glb"):
        data = path.read_bytes()
        key = path.name if path == notice else "models/club_hedge_trees/" + path.name
        files[key] = data
        entry = path.relative_to(ROOT).as_posix()
        digest = hashlib.sha256(data).hexdigest()
        if digest != OUTPUT_SHA256[path.name]:
            raise ValueError(f"unexpected converted tree source: {entry}")
        catalog["files"].append({"path": key, "source_entry": entry, "bytes": len(data), "sha256": digest})
        if path == notice:
            catalog["sources"].append({"id": SOURCE, "author": "LandscapeLab contributors", "title": "Club Field hedge trees",
                                       "license": "CC BY-SA 4.0", "url": url, "license_evidence": entry, "license_sha256": digest})
            continue
        doc = json.loads(data[20:20+struct.unpack_from("<I", data, 12)[0]])
        prims = doc["meshes"][0]["primitives"]
        positions = [doc["accessors"][p["attributes"]["POSITION"]] for p in prims]
        lo = list(map(min, zip(*(v["min"] for v in positions))))
        hi = list(map(max, zip(*(v["max"] for v in positions))))
        size = [b-a for a,b in zip(lo,hi)]
        bounds = {"min":lo,"max":hi,"height":size[1],"size":size}
        triangles = sum(doc["accessors"][p["indices"]]["count"]//3 for p in prims)
        catalog["assets"].append({"id": "landscapelab_"+path.stem, "source_id": SOURCE, "source_name": path.stem,
            "description": "Hedgerow "+path.stem, "role": "tree", "scene": "res://assets/landscape/vegetation/"+key,
            "source_entry":entry, "source_sha256":digest, "source_bounds_m":bounds, "grounded_bounds_m":bounds,
            "source_triangles":triangles, "source_materials":len(doc["materials"]), "source_surfaces":len(prims),
            "dependencies": [], "lod":{"source_supplied":False,"godot_import_generate":True}})
        catalog["counts"]["total_assets"] += 1
        catalog["counts"]["trees"] += 1
        catalog["counts"]["source_triangles_one_of_each"] += triangles


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", help="scratch directory containing node_modules/meshoptimizer 1.0.1")
    convert(parser.parse_args().work)
