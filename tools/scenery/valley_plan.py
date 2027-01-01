#!/usr/bin/env python3
"""Shared deterministic master plan for the Club Field valley (4 x 4 km).

Single source of truth for macro geography used by:
- tools/scenery/place.py (farms, hamlet, west village, pylons)
- tools/trees/place.py (ecological groves-v3 treeline)
- tools/scenery/bake_river.py (river, creek, banks, bridges)
- tools/scenery/bake_countryside.py (coherent roads and contiguous parcels)
- tools/scenery/property/place.py (SC-26 v2 outer hedges and transitional parcels)

Coordinates are local NED metres [north, east] from the pilot station at (0, 0).
Render coordinates are (x=east, y=up, z=-north). Stdlib only.
"""

from __future__ import annotations

import math
from typing import Iterable, Sequence

Point = tuple[float, float]

# --- Protected operational zones ---
CLUB_ENCLOSURE_BOUNDS_NE: tuple[float, float, float, float] = (-96.0, -188.0, 158.0, 212.0)
RUNWAY_CORRIDOR_NORTH_RANGE: tuple[float, float] = (-41.0, 71.0)
LAKE_ORIGIN_NE: Point = (110.0, 125.0)
CLUB_GATE_ROAD_NE: Point = (-680.0, -350.0)  # Exact SC-26 lane entrance on village-road.

# --- Hydrology (estimated art-directed valley drainage, north->east->southeast) ---
MAIN_RIVER_CONTROL: tuple[Point, ...] = (
    (1680.0, -1120.0),
    (1470.0, -860.0),
    (1250.0, -600.0),
    (1020.0, -370.0),
    (790.0, -160.0),
    (565.0, 50.0),
    (465.0, 260.0),
    (448.0, 480.0),
    (472.0, 720.0),
    (512.0, 960.0),
    (495.0, 1225.0),
    (385.0, 1490.0),
    (200.0, 1745.0),
    (-80.0, 1995.0),
    (-380.0, 2240.0),
)
MAIN_RIVER_BASE_WIDTH_M = 18.0

CREEK_CONTROL: tuple[Point, ...] = (
    (158.0, 166.0),
    (208.0, 176.0),
    (260.0, 192.0),
    (326.0, 212.0),
    (395.0, 238.0),
    (465.0, 260.0),
)
CREEK_BASE_WIDTH_M = 3.6

# --- Hierarchical road network (control polylines) ---
HIGHWAY_CONTROL: tuple[Point, ...] = (
    (-2150.0, 1180.0),
    (-1500.0, 1155.0),
    (-980.0, 1135.0),
    (-565.0, 1160.0),
    (-140.0, 1210.0),
    (220.0, 1238.0),
    (495.0, 1225.0),
    (830.0, 1235.0),
    (1180.0, 1345.0),
    (1560.0, 1545.0),
    (1940.0, 1785.0),
)
HIGHWAY_WIDTH_M = 28.0

VILLAGE_ROAD_CONTROL: tuple[Point, ...] = (
    (-855.0, -1120.0),
    (-805.0, -900.0),
    (-742.0, -650.0),
    CLUB_GATE_ROAD_NE,
    (-642.0, -40.0),
    (-610.0, 310.0),
    (-582.0, 690.0),
    (-565.0, 1160.0),
)
VILLAGE_ROAD_WIDTH_M = 6.5

WEST_VILLAGE_ROAD_CONTROL: tuple[Point, ...] = (
    (-855.0, -1120.0),
    (-810.0, -1350.0),
    (-665.0, -1585.0),
    (-465.0, -1800.0),
    (-265.0, -1975.0),
    (-130.0, -2100.0),
)

# Rural farm spine crossing the North Valley River over a bridge near (472, 720).
FARM_SPINE_CONTROL: tuple[Point, ...] = (
    (-582.0, 690.0),
    (-280.0, 700.0),
    (20.0, 704.0),
    (280.0, 712.0),
    (472.0, 720.0),
    (660.0, 715.0),
    (718.0, 690.0),
)
FARM_LINK_WIDTH_M = 4.0

# Connector joining the NNE farmstead gate to the farm spine on the north bank.
NNE_FARM_SPUR_CONTROL: tuple[Point, ...] = (
    (660.0, 715.0),
    (668.0, 560.0),
    (680.0, 410.0),
    (680.0, 368.0),
)

# Connector joining the club's eastern cattle paddock gate to the farm spine.
PADDOCK_LINK_CONTROL: tuple[Point, ...] = (
    (20.0, 442.0),
    (20.0, 570.0),
    (20.0, 704.0),
)

# East highway tie-in from the eastern farmstead across the valley flank.
EAST_FARM_HWY_CONTROL: tuple[Point, ...] = (
    (718.0, 690.0),
    (742.0, 860.0),
    (780.0, 1050.0),
    (830.0, 1235.0),
)

# --- Settlements & functional farm compounds ---
# Two cohesive northern farmsteads sitting north of the river with connected yards.
NNE_FARM = {
    "id": "nne",
    "yard_bounds_ne": (642.0, 286.0, 712.0, 368.0),
    "barn": (690.0, 324.0, 180.0),
    "silo": (696.0, 341.0, 0.0),
    "farmhouse": (664.0, 306.0, 185.0),
    "tractor": (674.0, 338.0, 125.0),
    "orchard_bounds_ne": (644.0, 252.0, 672.0, 284.0),
    "orchard_origin_ne": (648.0, 258.0),
    "gate_east_m": 368.0,
    "gate_north_span": (673.5, 686.5),
}

EAST_FARM = {
    "id": "east",
    "yard_bounds_ne": (676.0, 598.0, 760.0, 690.0),
    "barn": (732.0, 636.0, 185.0),
    "silo": (740.0, 654.0, 0.0),
    "farmhouse": (698.0, 622.0, 10.0),
    "tractor": (716.0, 668.0, 255.0),
    "bales": ((742.0, 614.0, 0.0), (743.5, 616.0, 15.0), (745.0, 618.0, 8.0)),
    "paddock_bounds_ne": (676.0, 540.0, 744.0, 598.0),
    "cows": (
        (692.0, 556.0, 40.0),
        (696.0, 582.0, 215.0),
        (724.0, 558.0, 145.0),
        (728.0, 584.0, 330.0),
    ),
    "gate_east_m": 690.0,
    "gate_north_span": (711.5, 724.5),
}

# Southern hamlet: two small organic clusters near the smoothed village-road plus 1 cottage.
# Each entry: (north_m, east_m, heading_deg, setback_yard_half_m)
HAMLET_HOUSES: tuple[tuple[float, float, float, float], ...] = (
    # Western cluster around road bend (~E -960..-760), facing the road at 21-33 m setbacks
    (-794.0, -960.0, 166.0, 8.0),
    (-838.0, -905.0, 346.0, 8.0),
    (-756.0, -830.0, 166.0, 8.0),
    (-802.0, -765.0, 346.0, 8.0),
    # Mid-road scattered cottage west of club entrance (north side, facing road)
    (-702.0, -585.0, 168.0, 8.0),
    # Small cluster east of club entrance (~E -165..45)
    (-682.0, -165.0, 353.0, 8.0),
    (-618.0, -80.0, 174.0, 8.0),
    (-654.0, 42.0, 354.0, 8.0),
)

# Transmission line across the east valley floor, spanning cleanly over the highway and river.
PYLON_POINTS: tuple[Point, ...] = (
    (52.0, 580.0),
    (52.0, 745.0),
    (52.0, 910.0),
    (52.0, 1085.0),
    (52.0, 1345.0),
    (52.0, 1525.0),
    (52.0, 1735.0),
    (52.0, 1985.0),
    (52.0, 2165.0),
)


def polyline_length(path: Sequence[Point]) -> float:
    return sum(math.dist(a, b) for a, b in zip(path, path[1:]))


def sample_polyline(path: Sequence[Point], s: float) -> tuple[Point, Point]:
    """Return (point, unit_tangent) at arc-length s along a polyline."""
    if len(path) < 2:
        raise ValueError("Polyline requires at least two points")
    s = max(0.0, s)
    for a, b in zip(path, path[1:]):
        length = math.dist(a, b)
        if length <= 1e-12:
            continue
        if s <= length or b == path[-1]:
            t = min(1.0, s / length)
            return ((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t),
                    ((b[0] - a[0]) / length, (b[1] - a[1]) / length))
        s -= length
    a, b = path[-2], path[-1]
    length = math.dist(a, b) or 1.0
    return path[-1], ((b[0] - a[0]) / length, (b[1] - a[1]) / length)


def smooth_catmull_rom(knots: Sequence[Point], step_m: float = 16.0) -> list[Point]:
    """Smooth a control polyline deterministically using Catmull-Rom interpolation."""
    pts = [knots[0]] + list(knots) + [knots[-1]]
    dense: list[Point] = []
    for p0, p1, p2, p3 in zip(pts, pts[1:], pts[2:], pts[3:]):
        seg_steps = max(4, math.ceil(math.dist(p1, p2) / max(4.0, step_m * 0.5)))
        for i in range(seg_steps):
            t = i / seg_steps
            t2 = t * t
            t3 = t2 * t
            n = 0.5 * ((2.0 * p1[0]) + (-p0[0] + p2[0]) * t
                       + (2.0 * p0[0] - 5.0 * p1[0] + 4.0 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3.0 * p1[0] - 3.0 * p2[0] + p3[0]) * t3)
            e = 0.5 * ((2.0 * p1[1]) + (-p0[1] + p2[1]) * t
                       + (2.0 * p0[1] - 5.0 * p1[1] + 4.0 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3.0 * p1[1] - 3.0 * p2[1] + p3[1]) * t3)
            dense.append((n, e))
    dense.append(knots[-1])
    total = polyline_length(dense)
    count = max(2, round(total / step_m))
    return [sample_polyline(dense, total * i / count)[0] for i in range(count + 1)]


def nearest_on_path(point: Point, path: Sequence[Point]) -> Point:
    best = path[0]
    best_d2 = math.inf
    for a, b in zip(path, path[1:]):
        dn, de = b[0] - a[0], b[1] - a[1]
        len2 = dn * dn + de * de
        t = 0.0 if len2 <= 1e-12 else max(0.0, min(1.0, ((point[0] - a[0]) * dn + (point[1] - a[1]) * de) / len2))
        pn, pe = a[0] + t * dn, a[1] + t * de
        d2 = (point[0] - pn) ** 2 + (point[1] - pe) ** 2
        if d2 < best_d2:
            best_d2 = d2
            best = (pn, pe)
    return best


def distance_to_path(point: Point, path: Sequence[Point]) -> float:
    return math.dist(point, nearest_on_path(point, path))


def segment_intersection(a: Point, b: Point, c: Point, d: Point) -> Point | None:
    dn1, de1 = b[0] - a[0], b[1] - a[1]
    dn2, de2 = d[0] - c[0], d[1] - c[1]
    denom = dn1 * de2 - de1 * dn2
    if abs(denom) < 1e-9:
        return None
    t = ((c[0] - a[0]) * de2 - (c[1] - a[1]) * dn2) / denom
    u = ((c[0] - a[0]) * de1 - (c[1] - a[1]) * dn1) / denom
    if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0:
        return (a[0] + t * dn1, a[1] + t * de1)
    return None


def main_river_path(step_m: float = 20.0) -> list[Point]:
    return smooth_catmull_rom(MAIN_RIVER_CONTROL, step_m)


def creek_path(step_m: float = 12.0) -> list[Point]:
    return smooth_catmull_rom(CREEK_CONTROL, step_m)


def river_width_at(s: float, base_width: float = MAIN_RIVER_BASE_WIDTH_M) -> float:
    if base_width < 8.0:
        return base_width * (0.92 + 0.14 * math.sin(s * 0.028 + 0.6))
    return base_width + 3.2 * math.sin(s * 0.0042) + 1.8 * math.cos(s * 0.011 + 1.2)


def highway_path(step_m: float = 28.0) -> list[Point]:
    return smooth_catmull_rom(HIGHWAY_CONTROL, step_m)


def village_road_path(step_m: float = 22.0) -> list[Point]:
    # Preserve the exact SC-26 club entrance knot (-680, -350).
    raw = smooth_catmull_rom(VILLAGE_ROAD_CONTROL, step_m)
    closest = min(range(len(raw)), key=lambda i: math.dist(raw[i], CLUB_GATE_ROAD_NE))
    raw[closest] = CLUB_GATE_ROAD_NE
    return raw


def west_village_road_path(step_m: float = 24.0) -> list[Point]:
    return smooth_catmull_rom(WEST_VILLAGE_ROAD_CONTROL, step_m)


def road_centerlines() -> dict[str, tuple[list[Point], float]]:
    return {
        "divided-highway": (highway_path(28.0), HIGHWAY_WIDTH_M),
        "village-road": (village_road_path(22.0), VILLAGE_ROAD_WIDTH_M),
        "west-village-road": (west_village_road_path(24.0), VILLAGE_ROAD_WIDTH_M),
        "old-farm-link": (list(FARM_SPINE_CONTROL), FARM_LINK_WIDTH_M),
        "nne-farm-spur": (list(NNE_FARM_SPUR_CONTROL), FARM_LINK_WIDTH_M),
        "paddock-link": (list(PADDOCK_LINK_CONTROL), FARM_LINK_WIDTH_M),
        "east-farm-link": (list(EAST_FARM_HWY_CONTROL), FARM_LINK_WIDTH_M),
    }


def find_bridges() -> list[dict[str, object]]:
    """Compute exact road-vs-main-river crossings for bridge placement."""
    river = main_river_path(16.0)
    bridges: list[dict[str, object]] = []
    specs = (
        ("highway-bridge", "divided-highway", HIGHWAY_WIDTH_M, "highway"),
        ("farm-bridge", "old-farm-link", FARM_LINK_WIDTH_M, "rural"),
    )
    roads = road_centerlines()
    for bridge_id, road_id, width_m, style in specs:
        road_path = roads[road_id][0]
        hit: tuple[Point, Point, float] | None = None
        for i in range(len(road_path) - 1):
            a, b = road_path[i], road_path[i + 1]
            r_s = 0.0
            for j in range(len(river) - 1):
                c, d = river[j], river[j + 1]
                pt = segment_intersection(a, b, c, d)
                if pt is not None:
                    dn, de = b[0] - a[0], b[1] - a[1]
                    length = math.hypot(dn, de) or 1.0
                    heading_deg = math.degrees(math.atan2(de / length, dn / length))
                    local_r_w = river_width_at(r_s + math.dist(c, pt), MAIN_RIVER_BASE_WIDTH_M)
                    hit = (pt, (dn / length, de / length), local_r_w)
                    bridges.append({
                        "id": bridge_id,
                        "road_id": road_id,
                        "style": style,
                        "north_m": round(pt[0], 3),
                        "east_m": round(pt[1], 3),
                        "heading_deg": round(heading_deg % 360.0, 3),
                        "width_m": round(width_m + (1.6 if style == "rural" else 0.0), 2),
                        "span_m": round(local_r_w + (16.0 if style == "highway" else 11.0), 2),
                    })
                    break
                r_s += math.dist(c, d)
            if hit is not None:
                break
        if hit is None:
            raise ValueError(f"Expected bridge crossing for {road_id} over main river")
    return bridges


def farm_compound_boxes() -> list[tuple[float, float, float, float]]:
    return [
        NNE_FARM["yard_bounds_ne"],
        NNE_FARM["orchard_bounds_ne"],
        EAST_FARM["yard_bounds_ne"],
        EAST_FARM["paddock_bounds_ne"],
        (-872.0, -985.0, -752.0, -745.0),
        (-722.0, -610.0, -682.0, -560.0),
        (-706.0, -190.0, -598.0, 66.0),
    ]


def _self_check() -> int:
    river = main_river_path()
    creek = creek_path()
    bridges = find_bridges()
    print(f"river pts={len(river)} len={polyline_length(river):.0f}m")
    print(f"creek pts={len(creek)} len={polyline_length(creek):.0f}m")
    print("bridges:", bridges)
    for box_id, box in (("nne", NNE_FARM["yard_bounds_ne"]), ("east", EAST_FARM["yard_bounds_ne"]),
                        ("paddock", EAST_FARM["paddock_bounds_ne"]), ("orchard", NNE_FARM["orchard_bounds_ne"])):
        center = ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2)
        print(f"dist({box_id} -> river) = {distance_to_path(center, river):.1f}m")
    for idx, (n, e, h, _) in enumerate(HAMLET_HOUSES):
        d = distance_to_path((n, e), village_road_path())
        print(f"hamlet[{idx}] ({n:.0f},{e:.0f}) h={h:.0f} dist_to_village_road={d:.1f}m")
    # Check pylons vs highway and river
    hw = highway_path()
    for i, p in enumerate(PYLON_POINTS):
        print(f"pylon[{i}] {p} d_hwy={distance_to_path(p, hw):.1f}m d_river={distance_to_path(p, river):.1f}m")
    return 0


if __name__ == "__main__":
    raise SystemExit(_self_check())
