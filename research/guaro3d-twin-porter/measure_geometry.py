"""Measure source-projected envelopes; these are not aerodynamic identification.

python research/guaro3d-twin-porter/measure_geometry.py --source ORIGINAL.obj --out NEW.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from inspect_source import SOURCE_SHA256

SPAN_UNITS = 339.224412
TARGET_SPAN_M = 1.6
SELECTIONS = {
    "wing": ({"Body1:1", "Body1:7", "Body1:14", "Body1:15"}, (0, 2)),
    "horizontal_tail": ({"Body1:21", "Body1:29"}, (0, 2)),
    "vertical_tail": ({"Body1:23", "Body1:26"}, (1, 2)),
}


def hull(points):
    def cross(o, a, b):
        return (a[0]-o[0])*(b[1]-o[1]) - (a[1]-o[1])*(b[0]-o[0])
    points = sorted(set(points))
    lower, upper = [], []
    for selected, sequence in ((lower, points), (upper, reversed(points))):
        for p in sequence:
            while len(selected) >= 2 and cross(selected[-2], selected[-1], p) <= 0:
                selected.pop()
            selected.append(p)
    return lower[:-1] + upper[:-1]


def area(polygon):
    return abs(sum(p[0]*q[1] - q[0]*p[1]
                   for p, q in zip(polygon, polygon[1:] + polygon[:1]))) / 2


def measure(source):
    points = {key: [] for key in SELECTIONS}
    group = ""
    digest = hashlib.sha256()
    with source.open("rb") as stream:
        for raw in stream:
            digest.update(raw)
            if raw.startswith(b"g "):
                group = raw[2:].strip().decode("ascii")
            elif raw.startswith(b"v "):
                xyz = tuple(map(float, raw.split()[1:4]))
                for key, (groups, axes) in SELECTIONS.items():
                    if group in groups:
                        points[key].append((xyz[axes[0]], xyz[axes[1]]))
    if digest.hexdigest() != SOURCE_SHA256:
        raise ValueError("Source identity changed; inspect the new revision first")
    scale = TARGET_SPAN_M / SPAN_UNITS
    result = {"source_sha256": SOURCE_SHA256, "target_span_m": TARGET_SPAN_M,
        "source_span_units": SPAN_UNITS, "scale_m_per_source_unit": scale,
        "source_units": "undeclared; scale is a design choice",
        "method": "2D convex hull of the named source groups' authored vertices",
        "limit": "gross projected envelope including filled gaps/concavities; not an airfoil polar or validated reference area",
        "surfaces": {}}
    for key, (groups, axes) in SELECTIONS.items():
        polygon = hull(points[key])
        result["surfaces"][key] = {"source_groups": sorted(groups), "source_axes": axes,
            "hull_source_units": polygon, "envelope_area_m2": area(polygon) * scale**2}
    wing_area = result["surfaces"]["wing"]["envelope_area_m2"]
    result["provisional_wing"] = {"mean_chord_m": wing_area/TARGET_SPAN_M,
        "aspect_ratio": TARGET_SPAN_M**2/wing_area}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = measure(args.source)
    with args.out.open("x", encoding="utf8", newline="\n") as stream:
        json.dump(result, stream, indent=2, allow_nan=False)
        stream.write("\n")
    print(json.dumps({key: value["envelope_area_m2"] for key, value in result["surfaces"].items()}))


if __name__ == "__main__":
    main()
