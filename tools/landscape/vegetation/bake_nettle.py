"""Bake a two-sided pair of crossed nettle cards from the CC0 Poly Haven gallery."""

import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

from convert_realistic_understory import read_accessor_values

ROOT = Path(__file__).resolve().parents[3] / "assets/landscape/vegetation"
SOURCE = ROOT / "source/nettle_plant"
DERIVED = ROOT / "derived/nettle_plant"
PIXELS = 192


def bake_view(positions, uvs, triangles, texture, axis, side):
    """Orthographically sample the source triangles, depth testing opaque texels."""
    size = PIXELS
    screen = (
        np.stack(
            [0.5 + positions[:, axis] / side, 1.0 - positions[:, 1] / side], axis=1
        )
        * size
    )
    depth = positions[:, 2 if axis == 0 else 0]
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    nearest = np.full((size, size), -np.inf)
    for face in triangles:
        a, b, c = screen[face]
        x0, y0 = np.maximum(np.floor(np.minimum.reduce([a, b, c])), 0).astype(int)
        x1, y1 = np.minimum(np.ceil(np.maximum.reduce([a, b, c])), size).astype(int)
        if x1 <= x0 or y1 <= y0:
            continue
        ab, ac = b - a, c - a
        det = ab[0] * ac[1] - ab[1] * ac[0]
        if abs(det) < 1e-8:
            continue
        yy, xx = np.mgrid[y0:y1, x0:x1]
        dx, dy = xx + 0.5 - a[0], yy + 0.5 - a[1]
        v = (dx * ac[1] - dy * ac[0]) / det
        w = (ab[0] * dy - ab[1] * dx) / det
        weights = np.stack([1.0 - v - w, v, w], axis=-1)
        uv = (weights @ uvs[face]) % 1
        color = texture[
            (uv[..., 1] * texture.shape[0]).astype(int),
            (uv[..., 0] * texture.shape[1]).astype(int),
        ]
        distance = weights @ depth[face]
        region = np.s_[y0:y1, x0:x1]
        keep = (
            (weights.min(axis=2) >= 0)
            & (color[..., 3] >= 128)
            & (distance > nearest[region])
        )
        rgba[region][keep] = color[keep]
        nearest[region][keep] = distance[keep]
    return rgba


def main():
    DERIVED.mkdir(exist_ok=True)
    doc = json.loads((SOURCE / "nettle_plant_1k.gltf").read_text())
    binary = (SOURCE / "nettle_plant.bin").read_bytes()
    node = next(n for n in doc["nodes"] if n["name"] == "nettle_plant_tall_a_LOD0")
    (prim,) = doc["meshes"][node["mesh"]]["primitives"]

    def values(accessor):
        return np.asarray(read_accessor_values(doc, binary, accessor))

    pos = values(prim["attributes"]["POSITION"])
    pos[:, 1] -= pos[:, 1].min()
    uvs = values(prim["attributes"]["TEXCOORD_0"])
    triangles = values(prim["indices"]).reshape(-1, 3)
    color = Image.open(SOURCE / "textures/nettle_plant_diff_1k.jpg").convert("RGBA")
    alpha = np.asarray(
        Image.open(SOURCE / "textures/nettle_plant_alpha_1k.png"), dtype=np.uint32
    )
    color.putalpha(Image.fromarray(((alpha * 255 + 32767) // 65535).astype(np.uint8)))
    height = pos[:, 1].max()
    side = max(height, 2 * abs(pos[:, [0, 2]]).max()) * 1.02
    atlas = np.concatenate(
        [
            bake_view(pos, uvs, triangles, np.asarray(color), axis, side)
            for axis in (0, 2)
        ],
        axis=1,
    )
    Image.fromarray(atlas).save(DERIVED / "nettle.png")
    r = 0.5 * side / height
    top = side / height
    coords = [
        [-r, 0, 0],
        [r, 0, 0],
        [r, top, 0],
        [-r, top, 0],
        [0, 0, -r],
        [0, 0, r],
        [0, top, r],
        [0, top, -r],
    ]
    arrays = [
        np.array(coords, dtype="<f4"),
        np.array([[0, 0, 1]] * 4 + [[-1, 0, 0]] * 4, dtype="<f4"),
        np.array(
            [[0, 1], [0.5, 1], [0.5, 0], [0, 0], [0.5, 1], [1, 1], [1, 0], [0.5, 0]],
            dtype="<f4",
        ),
        np.array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7], dtype="<u2"),
    ]
    data = bytearray()
    views, accessors = [], []
    for i, arr in enumerate(arrays):
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": arr.nbytes})
        accessors.append(
            {
                "bufferView": i,
                "componentType": 5123 if i == 3 else 5126,
                "count": len(arr),
                "type": ["VEC3", "VEC3", "VEC2", "SCALAR"][i],
            }
        )
        data.extend(arr.tobytes())
    accessors[0].update(min=arrays[0].min(0).tolist(), max=arrays[0].max(0).tolist())
    gltf = {
        "asset": {"version": "2.0"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0}],
        "meshes": [
            {
                "primitives": [
                    {
                        "attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2},
                        "indices": 3,
                        "material": 0,
                    }
                ]
            }
        ],
        "materials": [
            {
                "doubleSided": True,
                "alphaMode": "MASK",
                "alphaCutoff": 0.45,
                "pbrMetallicRoughness": {
                    "baseColorTexture": {"index": 0},
                    "metallicFactor": 0,
                    "roughnessFactor": 0.9,
                },
            }
        ],
        "images": [{"uri": "nettle.png"}],
        "textures": [{"source": 0}],
        "buffers": [{"uri": "nettle.bin", "byteLength": len(data)}],
        "bufferViews": views,
        "accessors": accessors,
    }
    (DERIVED / "nettle.bin").write_bytes(data)
    (DERIVED / "nettle.gltf").write_text(json.dumps(gltf, indent=2) + "\n")

    def records(base, paths):
        return [
            {
                "path": str(p.relative_to(base)),
                "bytes": p.stat().st_size,
                "sha256": hashlib.sha256(p.read_bytes()).hexdigest(),
            }
            for p in sorted(paths)
        ]

    manifest = {
        "source": {
            "url": "https://polyhaven.com/a/nettle_plant",
            "license": "CC0-1.0",
            "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
        },
        "inputs": records(SOURCE, [p for p in SOURCE.rglob("*") if p.is_file()]),
        "outputs": records(
            DERIVED, [DERIVED / n for n in ["nettle.gltf", "nettle.bin", "nettle.png"]]
        ),
        "variants": [
            {
                "id": "polyhaven_nettle_cards",
                "source_name": node["name"],
                "gltf": "nettle.gltf",
                "triangles": 4,
            }
        ],
    }
    (DERIVED / "conversion_manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n"
    )


if __name__ == "__main__":
    main()
