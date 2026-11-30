#!/usr/bin/env python3
"""Export bounded, uncompressed glTF triangle primitives for native_probe.cpp.

The GLB reader is the repository's F4U-04 preflight reader. No vertices are
welded, no transforms are baked, and each mesh primitive remains separate.
Format v1 (little endian): magic[8], source SHA-256[32], surface_count:u32;
then, for each surface, mesh:u32, primitive:u32, material:u32 (UINT32_MAX
means absent), vertex_count:u32, index_count:u32, flags:u32, followed by
14 float32s per vertex (position3, normal3, uv0_2, tangent4, uv1_2) and
uint32 indices. Flags bit 0/1 indicate whether tangent/uv1 were present.
Missing optional attributes are zero filled; absent and zero are distinguishable
by flags. The binary is a probe interchange format, not a delivery asset.
"""
import argparse
import hashlib
import importlib.util
import json
import math
import struct
import sys
from pathlib import Path

RESEARCH = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True  # Keep the existing reader's directory unchanged.
SPEC = importlib.util.spec_from_file_location("f4u_preflight", RESEARCH / "f4u-corsair/F4U-04/preflight_glb.py")
preflight = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(preflight)

MAX_SOURCE_BYTES = 32 * 1024 * 1024
MAX_SURFACES = 1024
MAX_VERTICES = 1_000_000
MAX_INDICES = 3_000_000
UINT32_MAX = 0xFFFFFFFF
VERTEX = struct.Struct("<14f")


def read_accessor(gltf, binary, index, expected_type, allowed_components):
    """Check the reader's assumptions and bounds before calling accessor_values."""
    a = gltf["accessors"][index]
    if (a.get("type") != expected_type or a.get("componentType") not in allowed_components
            or a.get("normalized", False) or "sparse" in a or "bufferView" not in a):
        raise ValueError(f"unsupported accessor {index}")
    count = a.get("count", -1)
    if not isinstance(count, int) or count < 1 or count > MAX_INDICES:
        raise ValueError(f"invalid accessor count {index}")
    view = gltf["bufferViews"][a["bufferView"]]
    if view.get("buffer", 0) != 0 or "extensions" in view:
        raise ValueError(f"unsupported buffer view for accessor {index}")
    component_size = preflight.COMPONENTS[a["componentType"]][1]
    item_size = component_size * preflight.TYPE_WIDTH[expected_type]
    stride = view.get("byteStride", item_size)
    offset = view.get("byteOffset", 0)
    within = a.get("byteOffset", 0)
    size = view.get("byteLength", -1)
    if (stride < item_size or offset < 0 or within < 0 or size < 0
            or offset + size > len(binary) or within + (count - 1) * stride + item_size > size):
        raise ValueError(f"accessor {index} lies outside its buffer view")
    return preflight.accessor_values(gltf, binary, index)


def export(source, destination):
    if source.stat().st_size > MAX_SOURCE_BYTES:
        raise ValueError("source exceeds 32 MiB")
    source_hash = hashlib.sha256(source.read_bytes()).digest()
    gltf, binary = preflight.read_glb(source)
    if (len(gltf.get("buffers", [])) != 1 or "uri" in gltf["buffers"][0]
            or gltf["buffers"][0]["byteLength"] > len(binary)):
        raise ValueError("expected one embedded GLB buffer")

    surfaces = []
    total_vertices = total_indices = 0
    for mesh_id, mesh in enumerate(gltf.get("meshes", [])):
        for primitive_id, primitive in enumerate(mesh.get("primitives", [])):
            if len(surfaces) >= MAX_SURFACES or primitive.get("mode", 4) != 4:
                raise ValueError("surface limit exceeded or primitive is not triangles")
            if primitive.get("extensions") or primitive.get("targets") or "indices" not in primitive:
                raise ValueError("compressed, morph-target or unindexed primitives are unsupported")
            attrs = primitive["attributes"]
            if not {"POSITION", "NORMAL", "TEXCOORD_0"} <= attrs.keys() or set(attrs) - {
                    "POSITION", "NORMAL", "TEXCOORD_0", "TANGENT", "TEXCOORD_1"}:
                raise ValueError("unsupported or missing vertex attributes")
            # Enforce aggregate limits before reading or materializing accessors;
            # a GLB may point many primitives to the same underlying data.
            declared_vertices = gltf["accessors"][attrs["POSITION"]].get("count", -1)
            declared_indices = gltf["accessors"][primitive["indices"]].get("count", -1)
            if (not isinstance(declared_vertices, int) or not isinstance(declared_indices, int)
                    or declared_vertices < 1 or declared_indices < 1 or declared_indices % 3):
                raise ValueError("invalid primitive counts")
            total_vertices += declared_vertices
            total_indices += declared_indices
            if total_vertices > MAX_VERTICES or total_indices > MAX_INDICES:
                raise ValueError("aggregate geometry limit exceeded")
            if any(gltf["accessors"][accessor].get("count") != declared_vertices for accessor in attrs.values()):
                raise ValueError("vertex attributes have different declared lengths")
            columns = [read_accessor(gltf, binary, attrs[key], typ, {5126})
                       for key, typ in (("POSITION", "VEC3"), ("NORMAL", "VEC3"), ("TEXCOORD_0", "VEC2"))]
            n = len(columns[0])
            tangent = read_accessor(gltf, binary, attrs["TANGENT"], "VEC4", {5126}) if "TANGENT" in attrs else None
            uv1 = read_accessor(gltf, binary, attrs["TEXCOORD_1"], "VEC2", {5126}) if "TEXCOORD_1" in attrs else None
            if any(len(column) != n for column in columns + [x for x in (tangent, uv1) if x is not None]):
                raise ValueError("vertex attributes have different lengths")
            indices = [row[0] for row in read_accessor(gltf, binary, primitive["indices"], "SCALAR", {5121, 5123, 5125})]
            if len(indices) % 3 or any(index >= n for index in indices):
                raise ValueError("invalid triangle indices")
            material = primitive.get("material", UINT32_MAX)
            if material != UINT32_MAX and not 0 <= material < len(gltf.get("materials", [])):
                raise ValueError("invalid material index")
            flags = int(tangent is not None) | (int(uv1 is not None) << 1)
            vertex_bytes = bytearray(n * VERTEX.size)
            for i in range(n):
                values = columns[0][i] + columns[1][i] + columns[2][i] + (tangent[i] if tangent else (0.,) * 4) + (uv1[i] if uv1 else (0.,) * 2)
                if not all(math.isfinite(value) for value in values):
                    raise ValueError("non-finite vertex attribute")
                VERTEX.pack_into(vertex_bytes, i * VERTEX.size, *values)
            surfaces.append((mesh_id, primitive_id, material, n, indices, flags, vertex_bytes))
    if not surfaces:
        raise ValueError("source has no surfaces")

    with destination.open("wb") as out:
        out.write(b"ORCPRB01" + source_hash + struct.pack("<I", len(surfaces)))
        for mesh_id, primitive_id, material, n, indices, flags, vertex_bytes in surfaces:
            out.write(struct.pack("<6I", mesh_id, primitive_id, material, n, len(indices), flags))
            out.write(vertex_bytes)
            out.write(struct.pack(f"<{len(indices)}I", *indices))
    return {"source_sha256": source_hash.hex(), "surfaces": len(surfaces),
            "vertices": sum(s[3] for s in surfaces), "triangles": sum(len(s[4]) // 3 for s in surfaces),
            "probe_bytes": destination.stat().st_size,
            "surface_counts": [{"mesh": s[0], "primitive": s[1], "vertices": s[3], "triangles": len(s[4]) // 3} for s in surfaces]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    if args.source.resolve() == args.destination.resolve():
        parser.error("destination must not replace the source asset")
    try:
        print(json.dumps(export(args.source, args.destination), separators=(",", ":")))
    except (OSError, KeyError, IndexError, TypeError, ValueError, struct.error) as exc:
        print(f"export failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
