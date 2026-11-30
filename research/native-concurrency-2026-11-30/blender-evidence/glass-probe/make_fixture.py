"""Reproduce a self-contained four-material glTF from the pinned exterior JSON."""

import argparse
import base64
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import struct


HERE = Path(__file__).resolve().parent
EXTERIOR_SHA256 = "b876a108292bdc73dc226cb718a2c2a2059b4f981c42b4ba5648f73970adfa13"
SOURCE_MATERIALS = ("Canopy_PETG_Claro", "Instrumento_Vidrio")


def make_fixture(source):
    raw = source.read_bytes()
    if hashlib.sha256(raw).hexdigest() != EXTERIOR_SHA256:
        raise ValueError("Unexpected SHA-256 for the exterior GLB's padded JSON chunk")
    asset = json.loads(raw)
    if "extensionsRequired" in asset:
        raise ValueError("Unexpected required extensions in the exterior source")
    materials = []
    for name in SOURCE_MATERIALS:
        matches = [material for material in asset["materials"] if material["name"] == name]
        if len(matches) != 1:
            raise ValueError(f"Expected exactly one source material named {name}")
        materials.append(matches[0])
    used = {extension for material in materials for extension in material["extensions"]}
    extensions = [name for name in asset["extensionsUsed"] if name in used]
    if set(extensions) != {"KHR_materials_transmission", "KHR_materials_ior"}:
        raise ValueError("The two source materials changed their extension set")

    opaque = deepcopy(materials[0])
    opaque["name"] = "OpenRC_Opaque_Control"
    del opaque["extensions"]
    blend = deepcopy(opaque)
    blend["name"] = "OpenRC_Blend_Control"
    blend["alphaMode"] = "BLEND"
    blend["pbrMetallicRoughness"]["baseColorFactor"][3] = 0.25
    materials.extend((opaque, blend))

    positions = struct.pack("<9f", 0, 0, 0, 1, 0, 0, 0, 1, 0)
    normals = struct.pack("<9f", 0, 0, 1, 0, 0, 1, 0, 0, 1)
    indices = struct.pack("<3H", 0, 1, 2)
    data = positions + normals + indices
    fixture = {
        "asset": {"version": "2.0", "generator": "OpenRC Extra 300 EP material probe"},
        "extensionsUsed": extensions,
        "scene": 0,
        "scenes": [{"name": "MaterialProbe", "nodes": [0]}],
        "nodes": [{"name": "ProbeSurfaces", "mesh": 0}],
        "meshes": [{"name": "ProbeMesh", "primitives": [
            {"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2, "material": index}
            for index in range(len(materials))
        ]}],
        "materials": materials,
        "buffers": [{"byteLength": len(data), "uri": "data:application/octet-stream;base64,"
                     + base64.b64encode(data).decode("ascii")}],
        "bufferViews": [
            {"buffer": 0, "byteOffset": 0, "byteLength": len(positions), "target": 34962},
            {"buffer": 0, "byteOffset": len(positions), "byteLength": len(normals), "target": 34962},
            {"buffer": 0, "byteOffset": len(positions) + len(normals), "byteLength": len(indices), "target": 34963},
        ],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3",
             "min": [0, 0, 0], "max": [1, 1, 0]},
            {"bufferView": 1, "componentType": 5126, "count": 3, "type": "VEC3"},
            {"bufferView": 2, "componentType": 5123, "count": 3, "type": "SCALAR"},
        ],
    }
    return (json.dumps(fixture, indent=2, ensure_ascii=False) + "\n").encode("utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=HERE.parent / "exterior.json")
    parser.add_argument("--output", type=Path, default=HERE / "materials.gltf.json")
    parser.add_argument("--check", action="store_true", help="Require the stored fixture to match")
    args = parser.parse_args()
    expected = make_fixture(args.source)
    if args.check:
        if args.output.read_bytes() != expected:
            raise SystemExit("Stored fixture differs from the pinned source and controls")
    else:
        args.output.write_bytes(expected)
    print(hashlib.sha256(expected).hexdigest(), args.output.name)


if __name__ == "__main__":
    main()
