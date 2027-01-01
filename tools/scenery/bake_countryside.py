"""Contiguous agricultural patchwork and coherent road network for the Club valley.

Reads macro geography (roads, river, creek, farm compounds, hamlet) from valley_plan.py
and follows the visual horizon at sampled vertices. Visual-only (no physics terrain).
"""
import argparse
import bisect
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import valley_plan as vp

ROOT = HERE.parents[1]
OUTPUT = ROOT / "app/data/scenery/countryside.json"
FIELD = ROOT / "app/data/fields/default.json"
SCENERY = ROOT / "app/data/scenery/default.json"
HORIZON = ROOT / "app/data/fields/horizon.json"
KINDS = {"crop": 0, "soil": 1, "highway": 2, "road": 3, "track": 4, "yard": 5}
KINDS.update({"wheat": 0, "maize": 6, "pasture": 7, "stubble": 8, "wheat_harvest": 9})

# Richer temperate rural palette (golden wheat, varied olive pastures, dark maize, warm stubble, tilled loam).
PALETTE_CHOICES = (
    ("pasture", "#626d3d"),
    ("wheat", "#958547"),
    ("maize", "#4f6235"),
    ("pasture", "#586839"),
    ("wheat", "#a39150"),
    ("soil", "#6e5f46"),
    ("stubble", "#9a8a5b"),
    ("pasture", "#6c7644"),
    ("wheat", "#8b7c42"),
    ("maize", "#495d32"),
)
HEADLAND_M = 6.0
HEADLAND_FRACTION = 0.18
HARVESTED_LENGTH_M = 24.0


def color(hex_color):
    return [int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5)]


def nearest_on_path(point, path):
    return vp.nearest_on_path(point, path)


def horizon_sampler():
    profile = json.loads(HORIZON.read_text())
    radii = [r / 1000 for r in profile["radii_mm"]]
    heights = profile["heights_q"]
    count = profile["azimuth_samples"]

    def sample(n, e):
        radius = math.hypot(n, e)
        if radius <= radii[0] or radius >= radii[-1]:
            return 0.0
        angle = math.atan2(e, n) % math.tau
        col = int(angle / math.tau * count)
        projected_radius = radius * math.cos(angle - (col + 0.5) * math.tau / count)
        scaled_radii = [r * math.cos(math.pi / count) for r in radii]
        row = max(0, min(len(radii) - 2, bisect.bisect_right(scaled_radii, projected_radius) - 1))

        def point(r, c):
            a = c * math.tau / count
            return (radii[r] * math.cos(a), radii[r] * math.sin(a), heights[r][c % count] / 256)

        a, b = point(row, col), point(row, col + 1)
        c, d = point(row + 1, col), point(row + 1, col + 1)
        for p, q, r in ((a, c, b), (b, c, d)):
            denominator = (q[1] - r[1]) * (p[0] - r[0]) + (r[0] - q[0]) * (p[1] - r[1])
            u = ((q[1] - r[1]) * (n - r[0]) + (r[0] - q[0]) * (e - r[1])) / denominator
            v = ((r[1] - p[1]) * (n - r[0]) + (p[0] - r[0]) * (e - r[1])) / denominator
            if min(u, v, 1 - u - v) >= -1e-7:
                return u * p[2] + v * q[2] + (1 - u - v) * r[2]
        raise ValueError(f"Point outside located visual horizon cell: {n}, {e}")

    return sample


def _parcel_corners(bounds, shear):
    n0, e0, n1, e1 = bounds
    pivot = (n0 + n1) * 0.5
    return [(n, e + (n - pivot) * shear) for n, e in ((n0, e0), (n1, e0), (n1, e1), (n0, e1))]


def _parcel_sample_points(bounds, shear, step=35.0):
    n0, e0, n1, e1 = bounds
    pivot = (n0 + n1) * 0.5
    rows = max(2, math.ceil((n1 - n0) / step))
    cols = max(2, math.ceil((e1 - e0) / step))
    pts = []
    for r in range(rows + 1):
        n = n0 + (n1 - n0) * r / rows
        for c in range(cols + 1):
            e = e0 + (e1 - e0) * c / cols
            pts.append((n, e + (n - pivot) * shear))
    return pts


def _box_clear(bounds, shear, trees, river, creek, road_lines, compounds):
    n0, e0, n1, e1 = bounds
    if n1 - n0 < 52 or e1 - e0 < 52 or n1 - n0 > 255 or e1 - e0 > 255:
        return False
    # Check corners and sampled interior against protected club circle and outer rim.
    pts = _parcel_sample_points(bounds, shear, 40.0)
    if any(math.hypot(n, e) < 406.0 or math.hypot(n, e) > 1580.0 for n, e in pts):
        return False
    pivot = (n0 + n1) * 0.5
    # Exact tree clearance check after shear.
    for tn, te in trees:
        ue = te - (tn - pivot) * shear
        if n0 - 4.5 < tn < n1 + 4.5 and e0 - 4.5 < ue < e1 + 4.5:
            return False
    # Compound check (with small buffer).
    cn0, ce0 = min(p[0] for p in pts), min(p[1] for p in pts)
    cn1, ce1 = max(p[0] for p in pts), max(p[1] for p in pts)
    for a0, b0, a1, b1 in compounds:
        if cn0 < a1 + 4.0 and cn1 > a0 - 4.0 and ce0 < b1 + 4.0 and ce1 > b0 - 4.0:
            return False
    # Keep crops clear of the river water & gravel bank corridor and creek.
    for p in pts:
        if vp.distance_to_path(p, river) < 22.0:
            return False
        if vp.distance_to_path(p, creek) < 9.0:
            return False
    # Keep crops cleanly outside road corridors so no road slices through farmland.
    for path, width_m in road_lines:
        margin = width_m * 0.5 + 5.5
        if any(vp.distance_to_path(p, path) < margin for p in pts):
            return False
    return True


def _trim_parcel(bounds, shear, trees, river, creek, road_lines, compounds):
    """Try keeping a full block, or gracefully trim one edge to hug roads/river/trees without gaping holes."""
    if _box_clear(bounds, shear, trees, river, creek, road_lines, compounds):
        return bounds, shear
    # Also try unsheared if shear clipped a road/tree.
    if shear != 0.0 and _box_clear(bounds, 0.0, trees, river, creek, road_lines, compounds):
        return bounds, 0.0
    n0, e0, n1, e1 = bounds
    # Try clean 1-side edge trims so remaining fields still share neighbor boundaries
    # instead of shrinking all four sides into floating square islands.
    for shrink in (20, 38, 56):
        candidates = (
            (n0 + shrink, e0, n1, e1),
            (n0, e0, n1 - shrink, e1),
            (n0, e0 + shrink, n1, e1),
            (n0, e0, n1, e1 - shrink),
        )
        for cand in candidates:
            icand = tuple(round(v) for v in cand)
            if _box_clear(icand, 0.0, trees, river, creek, road_lines, compounds):
                return icand, 0.0
    return None


def generate():
    field = json.loads(FIELD.read_text())
    scenery = json.loads(SCENERY.read_text())
    trees = [p[:2] for obj in field["objects"] if obj["type"] == "treeline"
             for p in obj["positions"]["value"]]
    river = vp.main_river_path(24.0)
    creek = vp.creek_path(16.0)
    road_map = vp.road_centerlines()
    road_lines = list(road_map.values())
    compounds = vp.farm_compound_boxes()
    height = horizon_sampler()
    cells = {}
    parcels = []
    roads = []

    def quad(points, uvs, kind, width, tint, lift, across=0):
        centre_n = sum(p[0] for p in points) / 4
        centre_e = sum(p[1] for p in points) / 4
        key = f"{math.floor(centre_n / 600)}_{math.floor(centre_e / 600)}"
        cell = cells.setdefault(key, {"vertices": [], "indices": []})
        start = len(cell["vertices"])
        for (n, e), (u, v) in zip(points, uvs):
            cell["vertices"].append([round(e, 4), round(height(n, e) + lift, 4), round(-n, 4),
                                     round(u, 4), round(v, 4), kind, width, *[round(c, 5) for c in tint], across])
        p, q, r = cell["vertices"][start:start + 3]
        cross_y = (q[2] - p[2]) * (r[0] - p[0]) - (q[0] - p[0]) * (r[2] - p[2])
        order = [0, 2, 1, 0, 3, 2] if cross_y > 0 else [0, 1, 2, 0, 2, 3]
        cell["indices"].extend(start + i for i in order)

    def rectangle(bounds, kind, tint, lift=0.045, rotate=False, shear=0.0, pivot=None, cell_step=58):
        n0, e0, n1, e1 = bounds
        pivot = (n0 + n1) / 2 if pivot is None else pivot
        rows, cols = max(1, math.ceil((n1 - n0) / cell_step)), max(1, math.ceil((e1 - e0) / cell_step))
        for row in range(rows):
            a, b = n0 + (n1 - n0) * row / rows, n0 + (n1 - n0) * (row + 1) / rows
            for col in range(cols):
                c, d = e0 + (e1 - e0) * col / cols, e0 + (e1 - e0) * (col + 1) / cols
                points = [(a, c), (b, c), (b, d), (a, d)]
                uvs = [(n - n0, e - e0) if rotate else (e - e0, n - n0) for n, e in points]
                points = [(n, e + (n - pivot) * shear) for n, e in points]
                extent = (e1 - e0 if rotate else n1 - n0) if kind < 2 or kind >= 6 else e1 - e0
                across = n1 - n0 if rotate else e1 - e0
                assert 0 < across <= 255 and int(across) == across
                quad(points, uvs, kind, extent, tint, lift, across)

    def field_parcel(bounds, cover, tint, rotate=False, shear=0.0):
        rectangle(bounds, KINDS[cover], color(tint), rotate=rotate, shear=shear)
        row_length = bounds[3] - bounds[1] if rotate else bounds[2] - bounds[0]
        parcels.append({"bounds_ne_m": list(bounds), "kind": KINDS[cover], "cover": cover,
                        "row_axis": 0 if rotate else 1, "shear": shear,
                        "headland_m": 0 if cover == "pasture" else min(HEADLAND_M, row_length * HEADLAND_FRACTION),
                        "harvested_length_m": HARVESTED_LENGTH_M if cover == "wheat_harvest" else 0})

    # Tight contiguous farm patchwork: 192 m pitch with crisp 4 m grass/hedge borders between neighbors.
    # Varying shear by row (or 0 for trimmed blocks) keeps side-by-side neighbors parallel with zero overlap.
    STEP = 192
    GAP = 4
    for ni, n in enumerate(range(-1344, 1345, STEP)):
        for ei, e in enumerate(range(-1344, 1345, STEP)):
            raw_bounds = (n, e, n + STEP - GAP, e + STEP - GAP)
            # Consistent row shear keeps adjacent field borders crisp and parallel.
            shear = [-0.035, 0.02, 0.035, -0.02][ni % 4]
            result = _trim_parcel(raw_bounds, shear, trees, river, creek, road_lines, compounds)
            if result is None:
                continue
            bounds, used_shear = result
            cover, tint = PALETTE_CHOICES[(ni * 7 + ei * 3) % len(PALETTE_CHOICES)]
            rotate = (ni + ei) % 2 == 0
            field_parcel(bounds, cover, tint, rotate=rotate, shear=used_shear)
            # Narrow 2 m field-edge grass margins along north/west edges for visual crispness.
            n0, e0, n1, e1 = bounds
            pivot = (n0 + n1) / 2
            if math.hypot(n0 - 2, e0) > 406 and math.hypot(n0 - 2, e1) > 406:
                rectangle((n0 - 2, e0, n0, e1), KINDS["pasture"], color("#596637"), rotate=True,
                          shear=used_shear, pivot=pivot, cell_step=96)
            if math.hypot(n0, e0 - 2) > 406 and math.hypot(n1, e0 - 2) > 406:
                rectangle((n0, e0 - 2, n1, e0), KINDS["pasture"], color("#606a3b"),
                          shear=used_shear, pivot=pivot, cell_step=96)

    # Dedicated hero parcels right beside the NNE farmstead (visible from pilot and aerial shots).
    # Placed cleanly between the farm road spine (E ~670) and NNE farm yard (N 642..712, E 286..368).
    wheat_bounds = [535, 390, 645, 525]
    maize_bounds = [515, 540, 635, 650]
    for label, b, cover, tint in (
        ("wheat_harvest", wheat_bounds, "wheat_harvest", "#938547"),
        ("maize", maize_bounds, "maize", "#4d6134"),
    ):
        assert _box_clear(b, 0.0, trees, river, creek, road_lines, compounds), (label, b)
        field_parcel(b, cover, tint)

    # Small soil plot directly under the NNE farmhouse kitchen berry garden (countryside-orchard).
    ob = vp.NNE_FARM["orchard_bounds_ne"]
    berry_bed = [round(ob[0]), round(ob[1]), round(ob[2]), round(ob[3])]
    field_parcel(berry_bed, "soil", "#6f6045")

    def route(name, points, width, kind, tint, lift=0.085):
        path = [points[0]]
        for a, b, c in zip(points, points[1:], points[2:]):
            ab, bc = math.dist(a, b), math.dist(b, c)
            if ab < 1e-6 or bc < 1e-6:
                continue
            cut = min(width * 2, ab * 0.2, bc * 0.2)
            entry = tuple(b[i] + (a[i] - b[i]) * cut / ab for i in range(2))
            leave = tuple(b[i] + (c[i] - b[i]) * cut / bc for i in range(2))
            path.append(entry)
            for step in range(1, 7):
                t = step / 6
                path.append(tuple((1 - t) ** 2 * entry[i] + 2 * (1 - t) * t * b[i]
                                  + t * t * leave[i] for i in range(2)))
        path.append(points[-1])
        dense = [path[0]]
        for a, b in zip(path, path[1:]):
            steps = max(1, math.ceil(math.dist(a, b) / 22))
            dense.extend([(a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps)
                         for i in range(1, steps + 1)])
        if kind == KINDS["track"]:
            total_length = sum(math.dist(a, b) for a, b in zip(dense, dense[1:]))
            refined, travelled = [dense[0]], 0.0
            for a, b in zip(dense, dense[1:]):
                segment_length = math.dist(a, b)
                for mark in (2.0, total_length - 2.0):
                    if travelled + 1e-6 < mark < travelled + segment_length - 1e-6:
                        t = (mark - travelled) / segment_length
                        refined.append(tuple(a[i] + (b[i] - a[i]) * t for i in range(2)))
                refined.append(b)
                travelled += segment_length
            dense = refined
        edges = []
        distance = 0.0
        for i, point in enumerate(dense):
            a, b = dense[max(0, i - 1)], dense[min(len(dense) - 1, i + 1)]
            length = math.dist(a, b) or 1.0
            normal = (-(b[1] - a[1]) / length, (b[0] - a[0]) / length)
            if i:
                distance += math.dist(dense[i - 1], point)
            edges.append(([(point[0] + normal[0] * side * width / 2,
                            point[1] + normal[1] * side * width / 2) for side in (-1, 1)], distance))

        def lane_vertex(edge, side, endpoint_side):
            left, right = edge[0]
            half = ((right[0] - left[0]) / 2, (right[1] - left[1]) / 2)
            if kind == KINDS["track"]:
                flare = max(0, 1 - min(edge[1], distance - edge[1]) / 2)
                side = side * (1 - flare) + endpoint_side * flare
                side += 0.035 * math.sin(edge[1] * 1.7) * (1 - flare)
            point = tuple((left[i] + right[i]) / 2 + half[i] * side for i in range(2))
            return point, (side * width / 2, edge[1])

        starts = {key: len(cell["indices"]) for key, cell in cells.items()}
        for a, b in zip(edges, edges[1:]):
            lanes = [(-0.70, -0.38), (0.38, 0.70)] if kind == KINDS["track"] else [(-1, 1)]
            for low, high in lanes:
                lo_end, hi_end = (-1, 0) if low < 0 and high < 0 else (0, 1)
                if kind != KINDS["track"]:
                    lo_end, hi_end = low, high
                vertices = [lane_vertex(a, low, lo_end), lane_vertex(b, low, lo_end),
                            lane_vertex(b, high, hi_end), lane_vertex(a, high, hi_end)]
                quad([v[0] for v in vertices], [v[1] for v in vertices], kind, width, tint, lift)
        roads.append({"id": name, "kind": kind, "width_m": width,
                      "points_ne_m": [list(p) for p in points], "length_m": round(distance, 2),
                      "mesh_ranges": {key: [starts.get(key, 0), len(cell["indices"])]
                                      for key, cell in cells.items() if len(cell["indices"]) > starts.get(key, 0)},
                      "centerline_ne_m": [[round(n, 4), round(e, 4)] for n, e in dense]})
        return dense

    # Hierarchical road network from valley_plan.py.
    hwy_path = route("divided-highway", road_map["divided-highway"][0], vp.HIGHWAY_WIDTH_M, 2, color("#515351"), 0.075)
    village_path = route("village-road", road_map["village-road"][0], vp.VILLAGE_ROAD_WIDTH_M, 3, color("#61625c"), 0.085)
    route("west-village-road", road_map["west-village-road"][0], vp.VILLAGE_ROAD_WIDTH_M, 3, color("#61625c"), 0.085)
    route("club-link", [(-656.0, -350.0), vp.CLUB_GATE_ROAD_NE], 4, 4, color("#948772"), 0.07)
    farm_spine = route("old-farm-link", road_map["old-farm-link"][0], vp.FARM_LINK_WIDTH_M, 4, color("#948772"), 0.08)
    nne_spur = route("nne-farm-spur", road_map["nne-farm-spur"][0], vp.FARM_LINK_WIDTH_M, 4, color("#948772"), 0.08)
    route("east-farm-link", road_map["east-farm-link"][0], vp.FARM_LINK_WIDTH_M, 4, color("#948772"), 0.08)
    route("paddock-link", road_map["paddock-link"][0], vp.FARM_LINK_WIDTH_M, 4, color("#948772"), 0.075)

    # Field access tracks into the hero wheat and maize parcels, ending inside their headlands.
    for name, target, parent_name, parent_path, field_index in (
        ("wheat-field-entry", (641.0, 460.0), "nne-farm-spur", nne_spur, -3),
        ("maize-field-entry", (631.0, 595.0), "nne-farm-spur", nne_spur, -2),
    ):
        join = nearest_on_path(target, parent_path)
        route(name, [join, target], 4, KINDS["track"], color("#948772"), 0.07)
        roads[-1]["parcel_index"] = len(parcels) + field_index
        roads[-1]["parent_road"] = parent_name

    # Farmyard gravel pads matching valley_plan.py fence boundaries.
    ny0, ne0, ny1, ne1 = vp.NNE_FARM["yard_bounds_ne"]
    ey0, ee0, ey1, ee1 = vp.EAST_FARM["yard_bounds_ne"]
    rectangle((ny0, ne0, ny1, ne1), 5, color("#8a8474"), lift=0.095, cell_step=80)
    rectangle((ey0, ee0, ey1, ee1), 5, color("#8a8474"), lift=0.095, cell_step=80)

    # Compact gravel driveways & modest cottage aprons (not oversized 18x18 m squares).
    for group in scenery["groups"]:
        if group["id"] == "countryside-hamlet":
            for i, (n, e, _) in enumerate(group["placements"]["value"]):
                join = nearest_on_path((n, e), village_path)
                route(f"house-drive-{i}", [join, (n, e)], 3.0, 4, color("#938a76"))
                rectangle((n - 7, e - 7, n + 7, e + 7), 5, color("#8b8778"), lift=0.09, cell_step=20)

    triangles = sum(len(c["indices"]) // 3 for c in cells.values())
    assert len(parcels) >= 20, f"Layout unexpectedly lost most agricultural parcels ({len(parcels)})"
    assert triangles <= 14000 and len(cells) <= 40, f"Countryside exceeded static geometry budget: tris={triangles}, cells={len(cells)}"
    return (json.dumps({
        "format": "openrc-countryside v2", "generator": "tools/scenery/bake_countryside.py",
        "source": "Contiguous art-directed valley layout from valley_plan.py; existing visual horizon",
        "physical_terrain": False,
        "surface_style": {"headland_m": HEADLAND_M, "headland_fraction": HEADLAND_FRACTION,
                          "harvested_length_m": HARVESTED_LENGTH_M},
        "source_sha256": {str(p.relative_to(ROOT)).replace("\\", "/"): hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in (FIELD, SCENERY, HORIZON)},
        "parcels": parcels, "roads": roads, "triangles": triangles, "cells": cells,
    }, separators=(",", ":")) + "\n").encode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    data = generate()
    if args.check:
        if args.output.read_bytes() != data:
            raise SystemExit("Countryside geometry is stale or edited")
        print("Countryside geometry matches retained field, scenery and horizon")
    else:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(data)
        result = json.loads(data)
        print(f"Wrote {len(result['parcels'])} parcels, {len(result['roads'])} routes, "
              f"{len(result['cells'])} cells, {result['triangles']} triangles ({len(data)} bytes)")


if __name__ == "__main__":
    main()
