"""Declare byteStride on the vertex-attribute buffer views of a GLB, in place (pure Python).

    python3 research/exploration/glb_strides.py <file.glb> [...] [--check]

Blender's glTF exporter leaves byteStride out of tightly packed vertex buffers. That is valid glTF, but Godot's
importer prints three warnings per mesh for it ("Buffer view byte stride should be declared for vertex attributes").
An exploration pack has about 1,500 meshes, so the import log of a checkout with the six Mega Stick packs exceeded the
8 MiB limit of the CI import step on Windows and macOS. Only the JSON chunk changes: each buffer view that holds
exactly one vertex attribute's accessor gets the accessor's element size as its stride, when glTF allows it (a multiple
of 4 from 4 to 252). The binary chunk is copied byte for byte. --check exits 1 if any file would change.
"""

from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

COMPONENT_BYTES = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
TYPE_COUNT = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}
GLB_MAGIC, JSON_CHUNK, BIN_CHUNK = 0x46546C67, 0x4E4F534A, 0x004E4942


def declare(gltf: dict) -> int:
    """Adds byteStride where it is missing and allowed; returns how many buffer views changed."""
    accessors, views = gltf.get("accessors", []), gltf.get("bufferViews", [])
    users: dict[int, set[int]] = {}
    for accessor in accessors:  # every accessor of a view, so a shared view is left alone
        if "bufferView" in accessor:
            users.setdefault(accessor["bufferView"], set()).add(id(accessor))
    attribute_accessors: set[int] = set()
    for mesh in gltf.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            attribute_accessors.update(primitive.get("attributes", {}).values())
            for target in primitive.get("targets", []):
                attribute_accessors.update(target.values())
    changed = 0
    for index in sorted(attribute_accessors):
        accessor = accessors[index]
        view_index = accessor.get("bufferView")
        if view_index is None or len(users.get(view_index, ())) != 1:
            continue
        view = views[view_index]
        stride = COMPONENT_BYTES[accessor["componentType"]] * TYPE_COUNT[accessor["type"]]
        if "byteStride" in view or stride % 4 or not 4 <= stride <= 252:
            continue
        view["byteStride"] = stride
        changed += 1
    return changed


def rewrite(path: Path, check: bool) -> int:
    data = path.read_bytes()
    magic, version, _ = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC or version != 2:
        raise SystemExit(f"{path}: not a glTF 2.0 binary")
    json_length, json_type = struct.unpack_from("<II", data, 12)
    if json_type != JSON_CHUNK:
        raise SystemExit(f"{path}: first chunk is not JSON")
    gltf = json.loads(data[20:20 + json_length])
    rest = data[20 + json_length:]  # the binary chunk, header included, unchanged
    changed = declare(gltf)
    if changed and not check:
        text = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
        text += b" " * (-len(text) % 4)
        header = struct.pack("<III", GLB_MAGIC, 2, 12 + 8 + len(text) + len(rest))
        path.write_bytes(header + struct.pack("<II", len(text), JSON_CHUNK) + text + rest)
    return changed


def main() -> None:
    args = [a for a in sys.argv[1:] if a != "--check"]
    check = "--check" in sys.argv[1:]
    pending = 0
    for name in args:
        changed = rewrite(Path(name), check)
        pending += changed
        print(f"{name}: {changed} buffer view(s) {'to declare' if check else 'declared'}")
    if check and pending:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
