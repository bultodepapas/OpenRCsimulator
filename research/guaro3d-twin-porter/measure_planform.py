#!/usr/bin/env python3
"""Reproduce the estimated Twin Porter wing area from its pinned OBJ.

Run with --source ORIGINAL.obj --out NEW_RECEIPT.json. The selected triangles
are projected onto source XZ, with their column intervals unioned before an
explicit, estimated center fill is added. Source units are unknown: the 1.6 m
span is a design choice. This is not an aerodynamic measurement.
"""
from __future__ import annotations

import argparse
from array import array
import hashlib
import json
import math
from pathlib import Path
import sys

from inspect_source import SOURCE_SHA256, inspect_source


GROUPS = ("Body1:1", "Body1:7", "Body1:14", "Body1:15")
X_MIN = -169.612206
X_MAX = 169.612206
TARGET_SPAN_M = 1.6
SCALE = TARGET_SPAN_M / (X_MAX - X_MIN)
CENTER_HALF_WIDTH = 13.86
CENTER_Z_MIN = 0.433696
CENTER_Z_MAX = 43.180963
STATIONS = (3200, 6400)


def read_triangles(source: Path) -> tuple[array, dict[str, int]]:
    """Load selected XZ triangles with a second, independent hash of the read bytes.

    The full inspector has already validated all face indices and OBJ syntax.
    Hashing this pass too prevents a changed file between inspection and use.
    Only X and Z are retained; compact doubles bound memory without rounding.
    """
    vertices = array("d")
    triangles = array("d")
    counts = {name: 0 for name in GROUPS}
    active: tuple[str, ...] = ()
    digest = hashlib.sha256()
    with source.open("rb") as stream:
        for line_number, raw in enumerate(stream, 1):
            digest.update(raw)
            parts = raw.split(b"#", 1)[0].split()
            if not parts:
                continue
            if parts[0] == b"v":
                x, z = float(parts[1]), float(parts[3])
                if not math.isfinite(x) or not math.isfinite(z):
                    raise ValueError(f"line {line_number}: nonfinite projected vertex")
                vertices.extend((x, z))
            elif parts[0] == b"g":
                names = {part.decode("utf-8") for part in parts[1:]}
                active = tuple(name for name in GROUPS if name in names)
            elif parts[0] == b"f" and active:
                if len(parts) != 4:
                    raise ValueError(f"line {line_number}: selected face is not a triangle")
                count = len(vertices) // 2
                for token in parts[1:]:
                    index = int(token.split(b"/", 1)[0])
                    index = index - 1 if index > 0 else count + index
                    if index < 0 or index >= count:
                        raise ValueError(f"line {line_number}: invalid vertex reference")
                    triangles.extend((vertices[2 * index], vertices[2 * index + 1]))
                for name in active:
                    counts[name] += 1
    if digest.hexdigest() != SOURCE_SHA256:
        raise ValueError("source SHA-256 changed during triangle read")
    if any(count == 0 for count in counts.values()):
        raise ValueError(f"one or more selected groups have no faces: {counts}")
    return triangles, counts


def union_length(intervals: list[tuple[float, float]]) -> float:
    """Length of a union, including overlapping and duplicate intervals only once."""
    if not intervals:
        return 0.0
    ordered = sorted(intervals)
    lo, hi = ordered[0]
    total = 0.0
    for next_lo, next_hi in ordered[1:]:
        if next_lo > hi:
            total += hi - lo
            lo, hi = next_lo, next_hi
        else:
            hi = max(hi, next_hi)
    return total + hi - lo


def integrate(triangles: array, stations: int, x_min: float, x_max: float,
              center_half_width: float, center_z_min: float, center_z_max: float) -> dict:
    """Midpoint quadrature; assign each triangle only to columns it spans."""
    if stations <= 0 or x_max <= x_min or len(triangles) % 6:
        raise ValueError("invalid station count, span or triangle array")
    dx = (x_max - x_min) / stations
    columns: list[list[tuple[float, float]]] = [[] for _ in range(stations)]
    for i in range(0, len(triangles), 6):
        xa, za, xb, zb, xc, zc = triangles[i:i + 6]
        xmin = min(xa, xb, xc)
        xmax = max(xa, xb, xc)
        if xmin == xmax:
            continue  # a vertical projected line has zero area
        first = max(0, math.ceil((xmin - x_min) / dx - 0.5))
        last = min(stations - 1, math.floor((xmax - x_min) / dx - 0.5))
        for column in range(first, last + 1):
            x = x_min + (column + 0.5) * dx
            hits = []
            for x0, z0, x1, z1 in ((xa, za, xb, zb), (xb, zb, xc, zc), (xc, zc, xa, za)):
                if x0 != x1 and min(x0, x1) <= x <= max(x0, x1):
                    hits.append(z0 + (x - x0) * (z1 - z0) / (x1 - x0))
            if len(hits) >= 2:
                lo, hi = min(hits), max(hits)
                if hi > lo:
                    columns[column].append((lo, hi))

    open_lengths = []
    filled_lengths = []
    for column, intervals in enumerate(columns):
        open_length = union_length(intervals)
        open_lengths.append(open_length)
        x = x_min + (column + 0.5) * dx
        if abs(x) < center_half_width:
            filled_lengths.append(union_length(intervals + [(center_z_min, center_z_max)]))
        else:
            filled_lengths.append(open_length)
    open_area = math.fsum(open_lengths) * dx
    total_area = math.fsum(filled_lengths) * dx
    return {"stations": stations, "open_area_source_units2": open_area,
            "added_center_area_source_units2": total_area - open_area,
            "total_area_source_units2": total_area}


def measure(source: Path) -> dict:
    audit = inspect_source(source, expected_sha256=SOURCE_SHA256)
    triangles, counts = read_triangles(source)
    rows = []
    for stations in STATIONS:
        row = integrate(triangles, stations, X_MIN, X_MAX, CENTER_HALF_WIDTH, CENTER_Z_MIN, CENTER_Z_MAX)
        for key in ("open_area", "added_center_area", "total_area"):
            row[key + "_m2"] = row[key + "_source_units2"] * SCALE * SCALE
        rows.append(row)
    return {
        "format": "openrc-planform-measurement-v1",
        "source": audit["source"],
        "source_counts": audit["counts"],
        "measurement_script_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "python_version": sys.version.split()[0],
        "method": "XZ projected triangle column interval union; midpoint quadrature",
        "source_groups": list(GROUPS),
        "selected_faces_by_group": counts,
        "selected_triangles": len(triangles) // 6,
        "source_span_x": [X_MIN, X_MAX],
        "target_span_m": TARGET_SPAN_M,
        "scale_m_per_source_unit": SCALE,
        "center_fill": {"condition": "abs(x) < half_width", "half_width": CENTER_HALF_WIDTH,
                        "z_interval": [CENTER_Z_MIN, CENTER_Z_MAX],
                        "treatment": "unioned with the projected triangles; added area excludes overlap"},
        "limitations": "Source units unknown; selected groups and center fill are estimated; no airfoil or aerodynamic area is identified.",
        "samples": rows,
        "convergence": {"from_stations": STATIONS[0], "to_stations": STATIONS[1],
                        "total_area_delta_m2": rows[1]["total_area_m2"] - rows[0]["total_area_m2"]},
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True, help="new JSON receipt; never overwritten")
    args = parser.parse_args()
    try:
        if args.out.exists():
            raise FileExistsError(f"output already exists: {args.out}")
        receipt = measure(args.source)
        with args.out.open("x", encoding="utf-8", newline="\n") as output:
            json.dump(receipt, output, indent=2, allow_nan=False)
            output.write("\n")
        print(json.dumps({"samples": receipt["samples"], "convergence": receipt["convergence"]}))
    except (OSError, UnicodeError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
