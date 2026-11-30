"""Recompute the generated Extra 300 EP GLB metadata from its retained JSON chunk."""

import argparse
import hashlib
import json
import struct
from collections import Counter
from pathlib import Path
from urllib.request import Request, urlopen


def summarize(document):
    nodes = document["nodes"]
    meshes = document["meshes"]
    roots = document["scenes"][document["scene"]]["nodes"]
    pending = list(roots)
    reachable = set()
    while pending:
        index = pending.pop()
        if index in reachable:
            raise ValueError(f"Repeated scene node {index}")
        reachable.add(index)
        pending.extend(nodes[index].get("children", []))

    mesh_references = Counter()
    primitive_instances = 0
    triangles = 0
    fixed_meshes = {}
    morphs = {}
    for index in sorted(reachable):
        node = nodes[index]
        if "mesh" not in node:
            continue
        mesh_index = node["mesh"]
        mesh_references[mesh_index] += 1
        mesh = meshes[mesh_index]
        subtotal = 0
        for primitive in mesh["primitives"]:
            if primitive.get("mode", 4) != 4 or "indices" not in primitive:
                raise ValueError(f"Expected indexed triangles on {node['name']}")
            count = document["accessors"][primitive["indices"]]["count"]
            if count % 3:
                raise ValueError(f"Non-triangular index count on {node['name']}")
            subtotal += count // 3
        triangles += subtotal
        primitive_instances += len(mesh["primitives"])
        if node["name"] in ("Film_Fuselaje", "Capota"):
            fixed_meshes[node["name"]] = subtotal
        if any(primitive.get("targets") for primitive in mesh["primitives"]):
            morphs[node["name"]] = {
                "weights": mesh.get("weights"),
                "names": mesh.get("extras", {}).get("targetNames"),
            }

    glass = {}
    for material in document["materials"]:
        if material["name"] in ("Canopy_PETG_Claro", "Instrumento_Vidrio"):
            glass[material["name"]] = {
                "alpha_mode": material.get("alphaMode", "OPAQUE"),
                "alpha": material["pbrMetallicRoughness"]["baseColorFactor"][3],
                "transmission_factor": material["extensions"]["KHR_materials_transmission"]["transmissionFactor"],
            }
    return {
        "scene_roots": len(roots),
        "reachable_nodes": len(reachable),
        "one_reference_per_mesh": mesh_references == Counter(range(len(meshes))),
        "reachable_mesh_instances": mesh_references.total(),
        "primitive_instances": primitive_instances,
        "source_triangles_from_indices": triangles,
        "material_count": len(document["materials"]),
        "embedded_image_mime_counts": dict(Counter(
            image["mimeType"] for image in document.get("images", []) if "bufferView" in image
        )),
        "animation_count": len(document.get("animations", [])),
        "glass": glass,
        "fixed_mesh_triangles": fixed_meshes,
        "source_morphs": morphs,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify-remote", action="store_true", help="Also verify the exact public GLB prefix")
    args = parser.parse_args()
    here = Path(__file__).resolve().parent
    receipt = json.loads((here / "extra-current-966793d-metadata.json").read_bytes())
    raw = (here / "extra-current-966793d.json").read_bytes()
    if len(raw) != receipt["padded_json_bytes"] or hashlib.sha256(raw).hexdigest() != receipt["padded_json_sha256"]:
        raise SystemExit("Retained JSON length or digest differs from receipt")
    header = struct.pack("<4s4I", b"glTF", 2, receipt["source_full_bytes"], len(raw), 0x4E4F534A)
    prefix = header + raw
    if hashlib.sha256(prefix).hexdigest() != receipt["prefix_sha256"]:
        raise SystemExit("Reconstructed GLB prefix digest differs from receipt")
    summary = summarize(json.loads(raw))
    for name, value in summary.items():
        if value != receipt[name]:
            raise SystemExit(f"{name}: computed {value!r}, expected {receipt[name]!r}")
    if args.verify_remote:
        first, last = receipt["source_prefix_range_http_206"]
        if first != 0 or last != len(prefix) - 1:
            raise SystemExit("Receipt range is inconsistent with GLB prefix")
        base = "https://raw.githubusercontent.com/bultodepapas/OpenRCsimulator"
        url = f"{base}/{receipt['commit']}/{receipt['path']}?openrc_json_length={len(raw)}"
        request = Request(url, headers={"Range": f"bytes={first}-{last}", "Accept-Encoding": "identity"})
        with urlopen(request, timeout=25) as response:
            expected_range = f"bytes {first}-{last}/{receipt['source_full_bytes']}"
            if response.status != 206 or response.headers.get("Content-Range") != expected_range:
                raise SystemExit("Server did not return the exact requested byte range")
            if response.read(len(prefix) + 1) != prefix:
                raise SystemExit("Downloaded GLB prefix differs from receipt")
    print("Verified generated Extra 300 EP JSON, prefix identity and metadata counts")


if __name__ == "__main__":
    main()
