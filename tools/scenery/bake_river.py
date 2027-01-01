#!/usr/bin/env python3
"""Bake deterministic static river, creek, gravel bank skirts and bridges for Club Field.

Reads hydrology and bridge crossings from tools/scenery/valley_plan.py and follows
app/data/fields/horizon.json elevations outside 1,500 m. Visual-only (no physics terrain).
"""

from __future__ import annotations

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
HORIZON = ROOT / "app/data/fields/horizon.json"
OUTPUT = ROOT / "app/data/scenery/river.json"


def horizon_sampler():
    profile = json.loads(HORIZON.read_text(encoding="utf-8"))
    radii = [r / 1000.0 for r in profile["radii_mm"]]
    heights = profile["heights_q"]
    count = profile["azimuth_samples"]
    scaled_radii = [r * math.cos(math.pi / count) for r in radii]

    def sample(n: float, e: float) -> float:
        radius = math.hypot(n, e)
        if radius <= radii[0] or radius >= radii[-1]:
            return 0.0
        angle = math.atan2(e, n) % math.tau
        col = int(angle / math.tau * count)
        projected_radius = radius * math.cos(angle - (col + 0.5) * math.tau / count)
        row = max(0, min(len(radii) - 2, bisect.bisect_right(scaled_radii, projected_radius) - 1))

        def point(r: int, c: int) -> tuple[float, float, float]:
            a = c * math.tau / count
            return (radii[r] * math.cos(a), radii[r] * math.sin(a), heights[r][c % count] / 256.0)

        a, b = point(row, col), point(row, col + 1)
        c, d = point(row + 1, col), point(row + 1, col + 1)
        for p, q, r in ((a, c, b), (b, c, d)):
            denom = (q[1] - r[1]) * (p[0] - r[0]) + (r[0] - q[0]) * (p[1] - r[1])
            u = ((q[1] - r[1]) * (n - r[0]) + (r[0] - q[0]) * (e - r[1])) / denom
            v = ((r[1] - p[1]) * (n - r[0]) + (p[0] - r[0]) * (e - r[1])) / denom
            if min(u, v, 1.0 - u - v) >= -1e-7:
                return u * p[2] + v * q[2] + (1.0 - u - v) * r[2]
        return 0.0

    return sample


def _emit_ribbon(
    path: list[vp.Point],
    base_width_m: float,
    bank_extra_m: float,
    height_fn,
    water_lift: float,
    bank_lift: float,
    water_mesh: dict[str, list],
    bank_mesh: dict[str, list],
) -> None:
    """Emit upward clockwise triangles for a river/creek water ribbon and gravel bank skirts."""
    s = 0.0
    stations = []
    for i, pt in enumerate(path):
        if i > 0:
            s += math.dist(path[i - 1], pt)
        prev_pt = path[max(0, i - 1)]
        next_pt = path[min(len(path) - 1, i + 1)]
        dn = next_pt[0] - prev_pt[0]
        de = next_pt[1] - prev_pt[1]
        length = math.hypot(dn, de) or 1.0
        # Left/right perpendicular unit vectors in (north, east).
        ln, le = -de / length, dn / length
        half_w = vp.river_width_at(s, base_width_m) * 0.5
        taper = 1.0
        if base_width_m < 8.0:
            # Smoothly taper creek origin outside the club hedge so it emerges softly from reeds/grass.
            taper = min(1.0, max(0.35, s / 28.0))
        half_w *= taper
        b_ext = bank_extra_m * (0.72 + 0.28 * math.sin(s * 0.017 + 0.8)) * taper
        stations.append((pt, (ln, le), half_w, b_ext, s))

    # --- Water surface (3 verts across: left bank, centerline, right bank for UV.x distance-to-bank) ---
    w_start = len(water_mesh["vertices"])
    for (n, e), (ln, le), half_w, _b_ext, dist_s in stations:
        for side, u_bank in ((-1.0, 0.0), (0.0, half_w), (1.0, 0.0)):
            pn = n + ln * side * half_w
            pe = e + le * side * half_w
            water_mesh["vertices"].append([
                round(pe, 3), round(height_fn(pn, pe) + water_lift, 4), round(-pn, 3),
                round(u_bank, 3), round(dist_s, 3),
            ])
    for i in range(len(stations) - 1):
        row0 = w_start + i * 3
        row1 = row0 + 3
        for col in (0, 1):
            a, b, c, d = row0 + col, row0 + col + 1, row1 + col + 1, row1 + col
            va, vb, vc = water_mesh["vertices"][a], water_mesh["vertices"][b], water_mesh["vertices"][c]
            cross_y = (vb[2] - va[2]) * (vc[0] - va[0]) - (vb[0] - va[0]) * (vc[2] - va[2])
            if cross_y > 0.0:
                water_mesh["indices"].extend([a, c, b, a, d, c])
            else:
                water_mesh["indices"].extend([a, b, c, a, c, d])

    # --- Bank skirts (left & right gravel/mud strips overlapping slightly under the water edge) ---
    for side in (-1.0, 1.0):
        b_start = len(bank_mesh["vertices"])
        for (n, e), (ln, le), half_w, b_ext, dist_s in stations:
            inner_off = max(0.0, half_w - 0.8) * side
            outer_off = (half_w + b_ext) * side
            for off, u_edge in ((inner_off, 0.0), (outer_off, 1.0)):
                pn = n + ln * off
                pe = e + le * off
                bank_mesh["vertices"].append([
                    round(pe, 3), round(height_fn(pn, pe) + bank_lift, 4), round(-pn, 3),
                    round(u_edge, 3), round(dist_s, 3),
                ])
        for i in range(len(stations) - 1):
            a = b_start + i * 2
            b = a + 1
            c = a + 3
            d = a + 2
            va, vb, vc = bank_mesh["vertices"][a], bank_mesh["vertices"][b], bank_mesh["vertices"][c]
            cross_y = (vb[2] - va[2]) * (vc[0] - va[0]) - (vb[0] - va[0]) * (vc[2] - va[2])
            if cross_y > 0.0:
                bank_mesh["indices"].extend([a, c, b, a, d, c])
            else:
                bank_mesh["indices"].extend([a, b, c, a, c, d])


def generate() -> bytes:
    height_fn = horizon_sampler()
    river = vp.main_river_path(22.0)
    creek = vp.creek_path(14.0)
    water_mesh: dict[str, list] = {"vertices": [], "indices": []}
    bank_mesh: dict[str, list] = {"vertices": [], "indices": []}

    _emit_ribbon(river, vp.MAIN_RIVER_BASE_WIDTH_M, 5.2, height_fn, 0.068, 0.052, water_mesh, bank_mesh)
    _emit_ribbon(creek, vp.CREEK_BASE_WIDTH_M, 1.8, height_fn, 0.064, 0.048, water_mesh, bank_mesh)

    bridges = vp.find_bridges()
    for bridge in bridges:
        bridge["elevation_m"] = round(height_fn(float(bridge["north_m"]), float(bridge["east_m"])), 3)

    water_tris = len(water_mesh["indices"]) // 3
    bank_tris = len(bank_mesh["indices"]) // 3
    assert water_tris < 4000 and bank_tris < 4000, f"River geometry budget exceeded: {water_tris}, {bank_tris}"

    payload = {
        "format": "openrc-river v1",
        "generator": "tools/scenery/bake_river.py",
        "physical_terrain": False,
        "source_sha256": {
            "app/data/fields/horizon.json": hashlib.sha256(HORIZON.read_bytes()).hexdigest(),
            "tools/scenery/valley_plan.py": hashlib.sha256((HERE / "valley_plan.py").read_bytes()).hexdigest(),
        },
        "river_width_m": vp.MAIN_RIVER_BASE_WIDTH_M,
        "creek_width_m": vp.CREEK_BASE_WIDTH_M,
        "river_centerline_ne_m": [[round(n, 2), round(e, 2)] for n, e in river],
        "creek_centerline_ne_m": [[round(n, 2), round(e, 2)] for n, e in creek],
        "bridges": bridges,
        "water_triangles": water_tris,
        "bank_triangles": bank_tris,
        "water": water_mesh,
        "banks": bank_mesh,
    }
    return (json.dumps(payload, separators=(",", ":")) + "\n").encode("utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    data = generate()
    if args.check:
        if not args.output.is_file() or args.output.read_bytes() != data:
            print("River geometry is stale or edited", file=sys.stderr)
            return 1
        print("River geometry matches valley_plan.py and horizon.json")
        return 0
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(data)
    info = json.loads(data)
    print(f"Wrote {args.output.relative_to(ROOT)}: {info['water_triangles']} water tris, "
          f"{info['bank_triangles']} bank tris, {len(info['bridges'])} bridges ({len(data)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
