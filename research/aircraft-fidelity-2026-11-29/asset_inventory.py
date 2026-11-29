#!/usr/bin/env python3
"""Inventory raw aircraft GLBs, without importing or rendering them.

Example: python3 research/aircraft-fidelity-2026-11-29/asset_inventory.py \
    --out /absolute/new-inventory.json

Counts describe the selected glTF scene and encoded data, not Godot's imported
resources, runtime visibility, draw calls, GPU allocation, or simultaneous
residency. Unsupported input is reported and makes the inventory incomplete.
"""

import argparse
import hashlib
import importlib.util
import json
import math
import struct
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path


# Loading the retained preflight must not write bytecode into its source tree.
sys.dont_write_bytecode = True
SCRIPT = Path(__file__).resolve()
DEFAULT_ROOT = SCRIPT.parents[2]
COMPONENT = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load_reader(root):
    path = root / "research/f4u-corsair/F4U-04/preflight_glb.py"
    spec = importlib.util.spec_from_file_location("openrc_f4u_preflight", path)
    if spec is None or spec.loader is None:
        raise ValueError(f"cannot load GLB reader: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def checked_view(gltf, binary, index):
    view = gltf["bufferViews"][index]
    buffer_index = view.get("buffer", 0)
    buffers = gltf.get("buffers", [])
    if buffer_index != 0 or not buffers or "uri" in buffers[0]:
        raise ValueError("external or non-GLB buffer is unsupported")
    if view.get("extensions", {}).get("EXT_meshopt_compression"):
        raise ValueError("meshopt-compressed bufferView is unsupported")
    start = view.get("byteOffset", 0)
    end = start + view["byteLength"]
    if start < 0 or end > len(binary):
        raise ValueError("bufferView lies outside GLB binary chunk")
    return view, start, end


def accessor(gltf, binary, index):
    """Hash actual tightly gathered accessor data; return occupied byte intervals."""
    item = gltf["accessors"][index]
    if "sparse" in item or "bufferView" not in item:
        raise ValueError("sparse or implicit-zero accessor is unsupported")
    component = COMPONENT[item["componentType"]]
    kind = item["type"]
    # glTF matrix columns with byte/short components are four-byte aligned.
    if kind.startswith("MAT"):
        n = int(kind[-1])
        element = ((n * component + 3) // 4 * 4) * n
    else:
        element = component * WIDTH[kind]
    view, begin, end = checked_view(gltf, binary, item["bufferView"])
    start = begin + item.get("byteOffset", 0)
    count = item["count"]
    stride = view.get("byteStride", element)
    if count < 0 or stride < element or start < begin or (count and start + (count - 1) * stride + element > end):
        raise ValueError("accessor range or stride is invalid")
    metadata = {key: item.get(key) for key in ("componentType", "type", "count", "normalized")}
    metadata["normalized"] = bool(metadata["normalized"])
    h = hashlib.sha256(json.dumps(metadata, sort_keys=True, separators=(",", ":")).encode())
    if not count:
        intervals = []
    elif stride == element:
        stop = start + count * element
        h.update(binary[start:stop])
        intervals = [(start, stop)]
    else:
        intervals = []
        for i in range(count):
            a = start + i * stride
            h.update(binary[a:a + element])
            intervals.append((a, a + element))
    return {"sha256": h.hexdigest(), "logical_payload_bytes": count * element, "metadata": metadata}, intervals


def union_bytes(intervals):
    total, end = 0, -1
    for first, last in sorted(intervals):
        total += max(0, last - max(first, end))
        end = max(end, last)
    return total


def texture_estimate(width, height):
    """Full mip chains; byte estimates are hypothetical, not imported formats."""
    rgba, block = 0, 0
    while True:
        rgba += width * height * 4
        block += math.ceil(width / 4) * math.ceil(height / 4) * 16
        if width == height == 1:
            return {"rgba8_bytes": rgba, "block_4x4_16_bytes": block}
        width, height = max(1, width // 2), max(1, height // 2)


def image_size(reader, blob):
    """Reuse preflight PNG/JPEG sizes; inspect WebP container headers when needed."""
    size = reader.png_size(blob)
    if size or len(blob) < 12 or blob[:4] != b"RIFF" or blob[8:12] != b"WEBP":
        return size
    pos = 12
    while pos + 8 <= len(blob):
        tag, length = blob[pos:pos + 4], int.from_bytes(blob[pos + 4:pos + 8], "little")
        start, end = pos + 8, pos + 8 + length
        if end > len(blob):
            return None
        data = blob[start:end]
        if tag == b"VP8X" and len(data) >= 10:
            return 1 + int.from_bytes(data[4:7], "little"), 1 + int.from_bytes(data[7:10], "little")
        if tag == b"VP8 " and len(data) >= 10 and data[3:6] == b"\x9d\x01\x2a":
            return int.from_bytes(data[6:8], "little") & 0x3fff, int.from_bytes(data[8:10], "little") & 0x3fff
        if tag == b"VP8L" and len(data) >= 5 and data[0] == 0x2f:
            bits = int.from_bytes(data[1:5], "little")
            return 1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff)
        pos = end + (length & 1)
    return None


def texture_roles(gltf):
    roles = defaultdict(list)
    textures = gltf.get("textures", [])

    def visit(value, path, material):
        if isinstance(value, dict):
            for key, child in value.items():
                if key.endswith("Texture") and isinstance(child, dict) and "index" in child:
                    texture = textures[child["index"]]
                    sources = {"core": texture.get("source")}
                    for ext in ("KHR_texture_basisu", "EXT_texture_webp"):
                        sources[ext] = texture.get("extensions", {}).get(ext, {}).get("source")
                    for source_kind, source in sources.items():
                        if source is not None:
                            roles[source].append({"material": material, "slot": ".".join(path + [key]),
                                                  "texture_source": source_kind})
                visit(child, path + [key], material)
        elif isinstance(value, list):
            for i, child in enumerate(value):
                visit(child, path + [str(i)], material)

    for i, material in enumerate(gltf.get("materials", [])):
        visit(material, [], {"index": i, "name": material.get("name", "")})
    return roles


def active_instances(gltf):
    scenes, nodes = gltf.get("scenes", []), gltf.get("nodes", [])
    if not scenes:
        return None, "no_scene", Counter(), defaultdict(list)
    selected = gltf.get("scene", 0)
    selection = "declared_default" if "scene" in gltf else "scene_0_fallback"
    counts, names = Counter(), defaultdict(list)

    def visit(index, ancestors):
        if index in ancestors:
            raise ValueError("cycle in scene node tree")
        node = nodes[index]
        if "mesh" in node:
            instances = 1
            instancing = node.get("extensions", {}).get("EXT_mesh_gpu_instancing")
            if instancing is not None:
                counts_set = {gltf["accessors"][i]["count"] for i in instancing.get("attributes", {}).values()}
                if len(counts_set) != 1:
                    raise ValueError("GPU instance attribute counts missing or inconsistent")
                instances = counts_set.pop()
            mesh = node["mesh"]
            counts[mesh] += instances
            names[mesh].append({"node_index": index, "name": node.get("name", ""), "instances": instances})
        for child in node.get("children", []):
            visit(child, ancestors | {index})

    for root in scenes[selected].get("nodes", []):
        visit(root, set())
    return selected, selection, counts, names


def inspect(path, label, reader):
    before = sha(path.read_bytes())
    gltf, binary = reader.read_glb(path)
    meshes = gltf.get("meshes", [])
    scene, selection, instances, node_names = active_instances(gltf)
    warnings, intervals, payloads, primitive_hashes, rows = [], [], {}, [], []
    geometry_complete = True
    if scene is None:
        warnings.append("no glTF scene: scene instances cannot be established")

    def get_accessor(index):
        if index not in payloads:
            try:
                payloads[index], occupied = accessor(gltf, binary, index)
                intervals.extend(occupied)
            except (IndexError, KeyError, TypeError, ValueError) as exc:
                payloads[index] = None
                warnings.append(f"accessor {index}: {exc}")
        return payloads[index]

    for i, mesh in enumerate(meshes):
        triangles, surfaces, unsupported_modes = 0, 0, []
        for primitive in mesh.get("primitives", []):
            surfaces += 1
            mode = primitive.get("mode", 4)
            source = primitive.get("indices", primitive.get("attributes", {}).get("POSITION"))
            if source is None:
                warnings.append(f"mesh {i} primitive has no count accessor")
                geometry_complete = False
                unsupported_modes.append(mode)
                continue
            count = gltf["accessors"][source]["count"]
            if mode == 4:
                triangles += count // 3
            elif mode in (5, 6):
                triangles += max(0, count - 2)
            else:
                unsupported_modes.append(mode)
            references = {"indices": primitive.get("indices")}
            references.update({f"attribute:{k}": v for k, v in primitive.get("attributes", {}).items()})
            for target, attributes in enumerate(primitive.get("targets", [])):
                references.update({f"target:{target}:{k}": v for k, v in attributes.items()})
            signature = {"mode": mode}
            for key, index in sorted(references.items()):
                if index is not None:
                    data = get_accessor(index)
                    signature[key] = data["sha256"] if data else None
            if "KHR_draco_mesh_compression" in primitive.get("extensions", {}):
                warnings.append(f"mesh {i}: Draco-compressed primitive is unsupported")
                geometry_complete = False
                signature["draco_unsupported"] = True
            primitive_hashes.append(sha(json.dumps(signature, sort_keys=True).encode()))
        rows.append({"mesh_index": i, "name": mesh.get("name", ""), "surfaces": surfaces,
                     "nominal_triangles": triangles, "non_triangle_modes": sorted(set(unsupported_modes)),
                     "active_instances": instances[i], "active_nodes": node_names[i]})

    roles = texture_roles(gltf)
    images = []
    for i, item in enumerate(gltf.get("images", [])):
        row = {"index": i, "name": item.get("name", ""), "mime": item.get("mimeType"),
               "roles": roles[i], "sha256": None, "encoded_bytes": None, "dimensions": None,
               "mip_estimates": None}
        if "uri" in item:
            row["status"] = "unsupported_uri"
            row["uri_kind"] = "data_uri" if item["uri"].startswith("data:") else "external_uri"
            warnings.append(f"image {i}: URI is not read ({row['uri_kind']})")
        else:
            try:
                view, start, end = checked_view(gltf, binary, item["bufferView"])
                blob = binary[start:end]
                size = image_size(reader, blob)
                row.update(status="embedded", sha256=sha(blob), encoded_bytes=len(blob),
                           dimensions=list(size) if size else None,
                           binary_range=[start, end])
                if size and min(size) > 0:
                    width, height = size
                    estimates = {"original": {"dimensions": [width, height], **texture_estimate(width, height)}}
                    for cap in (1024, 2048, 4096):
                        scale = min(1.0, cap / max(width, height))
                        w, h = max(1, round(width * scale)), max(1, round(height * scale))
                        estimates[str(cap)] = {"dimensions": [w, h], **texture_estimate(w, h)}
                    row["mip_estimates"] = estimates
                else:
                    warnings.append(f"image {i}: PNG/JPEG/WebP dimensions unavailable")
            except (IndexError, KeyError, TypeError, ValueError, struct.error) as exc:
                row["status"] = "unsupported_or_invalid"
                warnings.append(f"image {i}: {exc}")
        images.append(row)

    materials = gltf.get("materials", [])
    data = path.read_bytes()
    if before != sha(data):
        raise ValueError("GLB bytes changed during inventory")
    return {"path": label, "sha256": sha(data), "bytes": len(data),
            "scene": {"index": scene, "selection": selection},
            "counts": {"nodes": len(gltf.get("nodes", [])), "meshes": len(meshes),
                       "mesh_surfaces": sum(r["surfaces"] for r in rows),
                       "mesh_triangles_nominal": sum(r["nominal_triangles"] for r in rows),
                       "active_mesh_instances": sum(instances.values()) if scene is not None else None,
                       "active_surfaces": sum(r["surfaces"] * r["active_instances"] for r in rows) if scene is not None else None,
                       "active_triangles_nominal": sum(r["nominal_triangles"] * r["active_instances"] for r in rows) if scene is not None else None,
                       "materials": len(materials), "material_alpha_modes": dict(sorted(Counter(m.get("alphaMode", "OPAQUE") for m in materials).items())),
                       "skins": len(gltf.get("skins", [])), "animations": len(gltf.get("animations", [])),
                       "images": len(images)},
            "geometry_accessor_binary_unique_range_bytes": union_bytes(intervals),
            "geometry_accessors": {str(k): v for k, v in sorted(payloads.items())},
            "geometry_primitive_multiset_sha256": sha("".join(sorted(primitive_hashes)).encode()) if geometry_complete and all(payloads.values()) else None,
            "meshes": sorted(rows, key=lambda r: (-r["nominal_triangles"], r["mesh_index"])),
            "images": images, "warnings": warnings}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=DEFAULT_ROOT)
    parser.add_argument("--out", type=Path, required=True, help="new JSON output; never overwritten")
    parser.add_argument("--paths", type=Path, nargs="+", help="GLBs relative to root or absolute; default: app/assets/aircraft/**/*.glb")
    args = parser.parse_args()
    root = args.root.resolve()
    if args.out.exists():
        parser.error(f"output already exists: {args.out}")
    reader = load_reader(root)
    scanned = {(p if p.is_absolute() else root / p).resolve() for p in args.paths} if args.paths else {
        p.resolve() for p in (root / "app/assets/aircraft").rglob("*.glb")}
    try:
        commit = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
        tracked = subprocess.check_output(["git", "-C", str(root), "ls-files", "-z", "--", "app/assets/aircraft"])
        tracked_paths = {(root / p.decode()).resolve() for p in tracked.split(b"\0") if p.endswith(b".glb")}
    except (OSError, subprocess.CalledProcessError):
        commit = None
        tracked_paths = set()
    files = sorted(scanned | (tracked_paths if args.paths is None else set()))
    if not files:
        parser.error("no GLB paths found")
    results, errors = [], []
    for path in files:
        label = path.relative_to(root).as_posix() if path.is_relative_to(root) else str(path)
        try:
            results.append(inspect(path, label, reader))
        except (OSError, ValueError, TypeError, IndexError, KeyError, OverflowError, struct.error) as exc:
            errors.append({"path": label, "error": str(exc)})
    if args.paths is None and scanned != {p.resolve() for p in (root / "app/assets/aircraft").rglob("*.glb")}:
        errors.append({"path": "app/assets/aircraft", "error": "GLB inventory changed during scan"})
    geometry, images, image_ranges = defaultdict(set), defaultdict(list), set()
    for row in results:
        for item in row["geometry_accessors"].values():
            if item:
                geometry[(item["sha256"], item["logical_payload_bytes"])].add(row["path"])
        for item in row["images"]:
            if item["sha256"]:
                key = (row["path"], *item["binary_range"])
                if key not in image_ranges:
                    image_ranges.add(key)
                    images[(item["sha256"], item["encoded_bytes"])].append({"path": row["path"], "image_index": item["index"]})
    image_total = sum(size * len(uses) for (_, size), uses in images.items())
    image_unique = sum(size for _, size in images)
    report = {"schema": "openrc-raw-aircraft-glb-inventory-v1", "source_commit": commit,
              "script_sha256": sha(SCRIPT.read_bytes()),
              "reader_sha256": sha((root / "research/f4u-corsair/F4U-04/preflight_glb.py").read_bytes()),
              "scope": {"geometry": "raw glTF mesh primitives; counts include instancing but not visibility, runtime LOD or draw calls; strips/fans are nominal upper counts",
                        "accessor_ranges": "union of geometry accessor byte ranges in the GLB BIN chunk, including matrix padding; excludes images and is not VRAM",
                        "texture_estimates": "hypothetical full mip chains: RGBA8 or 4x4 16-byte blocks, aspect-preserving max-dimension caps; not imported format or residency",
                        "deduplication": "content-identical encoded image ranges and accessor payloads only; hypothetical storage opportunities, not runtime allocations or verified savings",
                        "fingerprints": "primitive accessor content and interpretation, excluding materials, images and node transforms; differing primitive splits need not match"},
              "selection": {"mode": "explicit" if args.paths else "all_aircraft_glbs",
                            "tracked_aircraft_glbs": len(tracked_paths)},
              "files": results, "errors": errors,
              "cross_file_geometry_accessor_payloads": [{"sha256": digest, "logical_payload_bytes": size, "files": sorted(paths)}
                  for (digest, size), paths in sorted(geometry.items()) if len(paths) > 1],
              "image_content_dedup": {"known_encoded_bytes": image_total, "known_unique_content_bytes": image_unique,
                                      "hypothetical_duplicate_encoded_bytes": image_total - image_unique,
                                      "shared": [{"sha256": digest, "encoded_bytes": size, "occurrences": uses}
                                          for (digest, size), uses in sorted(images.items()) if len(uses) > 1]},
              "complete": commit is not None and not errors and not any(row["warnings"] for row in results)}
    with args.out.open("x", encoding="utf-8") as out:
        json.dump(report, out, indent=2, sort_keys=True)
        out.write("\n")
    print(f"{len(results)}/{len(files)} GLBs; complete={report['complete']}; wrote {args.out}")
    return 0 if report["complete"] else 1


if __name__ == "__main__":
    sys.exit(main())
