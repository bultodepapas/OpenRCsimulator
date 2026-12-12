"""Concept 18, El Tren de las Nubes. Neutral source only, in local meters.

    python3 -B research/aircraft-effects/rail_probe.py

Sample both portal-to-portal routes with wings spread. No hidden tunnel,
moving hardware, swept coach envelope or imported geometry is qualified.
"""
from hashlib import sha256

import numpy as np

from anchor_probe import check, kit
from bay_probe import DIGEST, GLB, ray_hits


def surfaces():
    if sha256(GLB.read_bytes()).hexdigest() != DIGEST:
        raise SystemExit("Midnight GLB digest mismatch")
    doc, _ = kit.read_glb(GLB)
    fixed = {"wing_center_fixed", "wing_left_fixed", "wing_right_fixed"}
    paint = {"paint_wing", "paint_wing_tip"}
    nodes = {n["name"] for n in doc["nodes"] if "mesh" in n}
    materials = {m["name"] for m in doc["materials"]}
    # Include both paints. Flaps and gear doors share paint_wing but never support rail.
    deck = kit.scene_primitives(GLB, paint, mesh_nodes=fixed)
    other = kit.scene_primitives(GLB, materials - paint, mesh_nodes=fixed)
    other += kit.scene_primitives(GLB, materials, mesh_nodes=nodes - fixed)
    check("support and obstruction primitives", [len(deck), len(other)], [5, 52])
    return [np.concatenate([p[idx] for _, p, _, _, idx in parts]) for parts in (deck, other)]


def top(triangles, xz):
    return np.array([h[-1] if len(h) else np.nan for h in ray_hits(triangles, 1, xz)])


def lane(sign, radius):
    # 1 mm stations on each straight. Keep the tangent joins and apex exactly once.
    x = np.arange(180, 1291) / 1000
    angle = np.linspace(0, np.pi, 191)[1:-1]
    turn = np.column_stack((1.290 + radius * np.sin(angle), .270 - radius * np.cos(angle)))
    path = np.vstack((np.column_stack((x, np.full_like(x, .270-radius))), turn,
                      np.column_stack((x[::-1], np.full_like(x, .270+radius)))))
    return path * [sign, 1]


def measure(side, sign, deck, other, expected):
    lanes = [lane(sign, r) for r in (.060, .045, .075)]
    xz = lanes[0]
    x = abs(xz[:, 0])
    apex = len(x) // 2
    station = np.arange(len(x))
    skin = []
    obstacles = []
    for path in lanes:
        y = top(deck, path)
        # Interpolate only over the observed fold seam, once on each leg.
        gap = np.isin(abs(path[:, 0]), [.586, .587])
        if not np.array_equal(np.isnan(y), gap):
            raise SystemExit(f"{side}: unexpected gap in paint support")
        y[gap] = np.interp(station[gap], station[~gap], y[~gap])
        skin.append(y)
        obstacles.append(top(other, path))

    # Two straight viaduct decks over the gull bend, then a 6 mm vertical lift.
    rail = skin[0].copy()
    for leg in (station < apex, station > apex):
        span = np.flatnonzero(leg & (x >= .310) & (x <= .530))
        rail[span] = np.linspace(rail[span[0]], rail[span[-1]], len(span))
    rail += .006
    paint_gap = np.min(rail - skin)
    other_gap = np.nanmin(rail - obstacles)
    if not (paint_gap > .003 and other_gap > .003):
        raise SystemExit(f"{side}: less than 3 mm vertical clearance on a witness line")

    xyz = np.column_stack((xz[:, 0], rail, xz[:, 1]))
    arc = np.r_[0., np.cumsum(np.linalg.norm(np.diff(xyz, axis=0), axis=1))]
    outbound = np.flatnonzero((station < apex) & (x <= 1.290))
    naive = arc[outbound[60]] - arc[outbound[0]]
    advance = np.interp(.060, arc, x) - x[0]
    # 17 centers at 60 mm arc pitch put the last coach over the viaduct.
    tail = np.interp(arc[apex] - 16 * .060, arc, x)
    pair = [np.interp(arc[apex] + np.array([-.030, .030]), arc, axis) for axis in xyz.T]
    chord = np.linalg.norm(np.diff(pair, axis=1))
    # Negative control. A track 30 mm farther forward drops into a paint opening.
    forward = top(deck, xz[outbound] - [0, .030])
    jump = np.nanmax(abs(np.diff(forward)))
    values = [arc[-1], arc[apex], tail, naive, advance, chord, max(rail - skin[0]),
              paint_gap, other_gap, jump]
    check(side, values, np.array(expected) / 1000)
    print(f"{side} (mm) " + " ".join(f"{v * 1000:.3f}" for v in values))


if __name__ == "__main__":
    wing, obstacles = surfaces()
    print("Route, apex distance, tail |X|, arc for first 60 X, X for first 60 arc, "
          "apex chord, max pier, min paint/other clearance, control jump")
    measure("left", -1, wing, obstacles,
            [2452.885, 1226.377, 433.584, 66.671, 53.779, 57.480, 27.606, 3.138, 6.248, 85.729])
    measure("right", 1, wing, obstacles,
            [2452.800, 1226.382, 433.590, 66.670, 53.780, 57.490, 27.606, 3.989, 6.387, 86.133])
