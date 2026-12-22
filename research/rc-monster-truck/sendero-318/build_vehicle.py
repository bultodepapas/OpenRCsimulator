"""Batch the neutral Sendero Blender export into moving assemblies.

Python 3.13, numpy==2.3.3, meshoptimizer==0.2.30a0. Use the GLB from rest_pose.py.
"""

import argparse
import json
import struct
from collections import defaultdict
from hashlib import sha256
from pathlib import Path

import meshoptimizer
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
OUTPUT = ROOT / "app/assets/vehicles/sendero-318/sendero_318.glb"
AUTHOR = Path(__file__).with_name("rest_pose.py")
DESCRIPTOR = ROOT / "app/data/vehicles/ground/sendero_318.json"


def matrix(node):
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    result = np.eye(4)
    skew = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    result[:3, :3] = (np.eye(3) + 2 * (w * skew + skew @ skew)) * node.get("scale", 1)
    result[:3, 3] = node.get("translation", 0)
    return result


def collect(raw):
    size = struct.unpack_from("<I", raw, 12)[0]
    src = json.loads(raw[20 : 20 + size])
    pivots = {"Frame": np.zeros(3)}
    groups = defaultdict(lambda: defaultdict(list))

    def read(index):
        acc = src["accessors"][index]
        view = src["bufferViews"][acc["bufferView"]]
        dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
        width = 3 if acc["type"] == "VEC3" else 1
        offset = 28 + size + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return np.frombuffer(raw, dtype, width * acc["count"], offset).reshape(-1, width)

    def visit(index, parent, group):
        node = src["nodes"][index]
        world = parent @ matrix(node)
        if node["name"].startswith("Rig_"):
            group = node["name"].removeprefix("Rig_")
            if group in pivots:
                raise ValueError("Duplicate assembly " + group)
            pivots[group] = world[:3, 3]
        for child in node.get("children", []):
            visit(child, world, group)
        if "mesh" not in node:
            return
        for primitive in src["meshes"][node["mesh"]]["primitives"]:
            attr = primitive["attributes"]
            pos = read(attr["POSITION"]) @ world[:3, :3].T + world[:3, 3] - pivots[group]
            norm = read(attr["NORMAL"]) @ np.linalg.inv(world[:3, :3])
            norm /= np.linalg.norm(norm, axis=1)[:, None]
            idx = read(primitive["indices"]).ravel() if "indices" in primitive else np.arange(len(pos))
            groups[group][primitive["material"]].append((pos, norm, idx))

    # glTF from Blender +X aft, +Y up. Game +X right, -Z forward.
    frame = np.array([[0, 0, -1, 0], [0, 1, 0, -0.020], [1, 0, 0, 0], [0, 0, 0, 1]])
    for root in src["scenes"][0]["nodes"]:
        visit(root, frame, "Frame")
    return groups, pivots, src["materials"]


def simplify(items):
    pos, normals, indices = zip(*items)
    offsets = np.cumsum([0] + [len(v) for v in pos[:-1]])
    idx = np.concatenate([a + b for a, b in zip(indices, offsets)])
    vertices = np.column_stack((np.vstack(pos), np.vstack(normals))).astype("<f4")
    # Weld duplicate triangle corners, preserving sharp edges.
    keys = np.rint(vertices * [1e6, 1e6, 1e6, 100, 100, 100])
    _, first, mapping = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    vertices = vertices[first]
    idx = mapping[idx].astype("<u4")
    out = np.empty_like(idx)
    count = meshoptimizer.simplify(
        out,
        idx,
        vertices[:, :3].copy(),
        target_index_count=len(idx) // 6,
        target_error=0.00026,
        options=meshoptimizer.SIMPLIFY_ERROR_ABSOLUTE,
    )
    used, remap = np.unique(out[:count], return_inverse=True)
    return vertices[used], remap.astype("<u2" if len(used) < 65535 else "<u4")


def build(raw):
    groups, pivots, materials = collect(raw)
    finishes = [
        "Rails",
        "Polymer",
        "Nylon",
        "BlackSteel",
        "Rubber",
        "Damper",
        "Steel",
        "Chrome",
        "Spring",
        "Seal",
        "Beadlock",
        "Tire",
        "Lug",
    ]
    for mat in materials:
        name = finishes[int(mat["name"][:2]) - 1]
        mat["name"] = "Sendero_" + name
        mat.pop("doubleSided", None)
    data = dict(
        asset={"version": "2.0"},
        scenes=[{"nodes": []}],
        scene=0,
        nodes=[],
        meshes=[],
        materials=materials,
        accessors=[],
        bufferViews=[],
    )
    binary = bytearray()

    def write(array):
        binary.extend(bytes(-len(binary) % 4))
        view = dict(buffer=0, byteOffset=len(binary), byteLength=array.nbytes)
        acc = dict(
            bufferView=len(data["bufferViews"]),
            count=len(array),
            type="SCALAR",
            componentType=5123 if array.itemsize == 2 else 5125,
        )
        if array.ndim == 2:
            acc.update(type="VEC3", componentType=5126, min=array.min(0).tolist(), max=array.max(0).tolist())
        binary.extend(array.tobytes())
        data["bufferViews"].append(view)
        data["accessors"].append(acc)
        return len(data["accessors"]) - 1

    for name, surfaces in groups.items():
        data["scenes"][0]["nodes"].append(len(data["nodes"]))
        data["nodes"].append(dict(name=name, mesh=len(data["meshes"]), translation=pivots[name].tolist()))
        primitives = []
        for mat, items in surfaces.items():
            verts, idx = simplify(items)
            if len(idx):
                primitives.append(
                    dict(
                        material=mat,
                        indices=write(idx),
                        attributes=dict(POSITION=write(verts[:, :3]), NORMAL=write(verts[:, 3:])),
                    )
                )
        data["meshes"].append(dict(name=name, primitives=primitives))
    binary.extend(bytes(-len(binary) % 4))
    data["buffers"] = [{"byteLength": len(binary)}]
    header = json.dumps(data, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    print(
        len(groups),
        "assemblies,",
        sum(a["count"] // 3 for a in data["accessors"] if a["type"] == "SCALAR"),
        "triangles",
    )
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(binary), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(binary), b"BIN\0")
        + binary
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    raw = args.source.read_bytes()
    result = build(raw)
    # The SI quantities are the authored data. Refresh their geometry provenance together with the mesh.
    spec = json.loads(DESCRIPTOR.read_text())
    spec["geometry_source"].update(
        spec_path=AUTHOR.resolve().relative_to(ROOT).as_posix(),
        spec_sha256=sha256(AUTHOR.read_bytes()).hexdigest(),
        glb_sha256=sha256(result).hexdigest(),
    )
    payload = (json.dumps(spec, indent=2) + "\n").encode()
    for path, data in [(OUTPUT, result), (DESCRIPTOR, payload)]:
        if args.check:
            if path.read_bytes() != data:
                raise SystemExit(f"{path} is stale")
        else:
            path.write_bytes(data)
