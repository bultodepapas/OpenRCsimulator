"""FWU-44a: blade area of a drawn propeller seen along its shaft, for the stopped-propeller drag.

Used where the propeller is not an identified product with a published blade: the drawn blades are then the best
evidence of its area. Rasters the shipped model (NumPy). `--check` compares with the generators' values.
"""
import argparse
import json
import math
from pathlib import Path
import re
import struct
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
# model, spinning node, the model axis along the shaft, and the generator (path, constant) that uses the result
DRAWN = {
    "guaro3d-twin-porter": ("guaro3d-twin-porter/guaro3d-twin-porter.glb", "propeller_left_spin", 2,
                            "research/guaro3d-twin-porter/build_aircraft.py"),
    "turbo-lumber-evolution": ("turbo-lumber-evolution/timber.glb", "propeller_spin", 0,
                               "research/timber/tt07/derive_physics.py"),
}
HUB = 0.15  # the spinner covers the blades inside this fraction of the radius
TYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5122: "<i2", 5121: "u1", 5120: "i1"}


def triangles(model, spin_name):
    data = (ROOT / "app/assets/aircraft" / model).read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    scene, blob = json.loads(data[20:20 + size]), data[28 + size:]

    def accessor(index):
        item = scene["accessors"][index]
        view = scene["bufferViews"][item["bufferView"]]
        kind, count = np.dtype(TYPES[item["componentType"]]), {"SCALAR": 1, "VEC3": 3}[item["type"]]
        start = view.get("byteOffset", 0) + item.get("byteOffset", 0)
        stride = view.get("byteStride") or kind.itemsize * count
        return np.stack([np.frombuffer(blob, kind, count, start + k * stride) for k in range(item["count"])]).astype(float)

    spin = next(node for node in scene["nodes"] if node.get("name") == spin_name)
    found = []
    for child in spin["children"]:
        node = scene["nodes"][child]
        if any(key in node for key in ("rotation", "scale", "matrix", "children")):
            raise SystemExit("the propeller mesh is now turned or scaled; extend this script")
        offset = np.array(node.get("translation", (0.0, 0.0, 0.0)))
        for part in scene["meshes"][node["mesh"]]["primitives"]:
            found.append(accessor(part["attributes"]["POSITION"])[accessor(part["indices"]).ravel().astype(int)].reshape(-1, 3, 3) + offset)
    return np.concatenate(found)


def frontal_solidity(aircraft, pixels=1200):
    """Blade area outside the spinner, projected along the shaft, over the disc area."""
    model, spin_name, shaft, _ = DRAWN[aircraft]
    flat = np.delete(triangles(model, spin_name), shaft, axis=2)
    radius = np.linalg.norm(flat.reshape(-1, 2), axis=1).max()
    scale = pixels / (2.08 * radius)
    image = np.zeros((pixels, pixels), bool)
    for p in flat * scale + pixels / 2:
        (ax, ay), (bx, by), (cx, cy) = p
        det = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if abs(det) < 1e-9:
            continue
        lo, hi = np.floor(p.min(0)).astype(int), np.ceil(p.max(0)).astype(int) + 1
        x, y = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
        u = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / det
        v = ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / det
        image[lo[1]:hi[1], lo[0]:hi[0]] |= (u >= 0) & (v >= 0) & (u + v <= 1)
    y, x = np.mgrid[0:pixels, 0:pixels] + 0.5 - pixels / 2
    blades = image & (np.hypot(x, y) >= HUB * radius * scale)
    return blades.sum() / scale ** 2 / (math.pi * radius ** 2), radius


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    options = parser.parse_args()
    failed = []
    for name, (_, _, _, generator) in DRAWN.items():
        ratio, tip = frontal_solidity(name)
        print(f"{name}: frontal blade area / disc area {ratio:.4f}, tip radius {tip:.4f} m")
        if options.check:
            used = re.search(r"^DRAWN_BLADE_FRONTAL = ([0-9.]+)", (ROOT / generator).read_text(encoding="utf-8"), re.M)
            if used is None or abs(ratio / float(used[1]) - 1.0) > 0.01:
                failed.append(generator)
    sys.exit(f"other value in {', '.join(failed)}" if failed else 0)
