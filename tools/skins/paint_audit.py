"""Quantitative skin audit: texel density, stretch and texel conflicts for painted materials.

    .tools/visual-venv/Scripts/python.exe tools/skins/paint_audit.py <model.glb> <material>[,<material>...] <width>x<height>
    ... app/assets/aircraft/avanti-s-a200/avanti_s.glb paint_wing 2048x2048

Texel density (px/mm) says how small lettering and decals can be: aim for letters >= 20 px tall.
Conflict estimates bin triangle centres on a fixed grid. They flag possible overlaps for review.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_vehicle_paints as paints  # noqa: E402


def triangle_metrics(p, t):
    """World area (mm²), equivalent px/mm and worst directional stretch for non-tiny faces."""
    a, b = ((p[:, i] - p[:, 0]) * 1000 for i in (1, 2))
    twice_area = np.linalg.norm(np.cross(a, b), axis=1)
    keep = twice_area > 2e-3
    area = twice_area[keep]
    a, b = a[keep], b[keep]
    u, v = (t[keep, i] - t[keep, 0] for i in (1, 2))
    det = np.abs(u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]) / area

    # Express the Jacobian in an orthonormal frame along a and perpendicular
    # to it in the triangle plane. Equal edge lengths alone can hide shear.
    length = np.linalg.norm(a, axis=1)
    dx = u / length[:, None]
    dy = (v * length[:, None] - dx * np.sum(a * b, axis=1)[:, None]) / area[:, None]
    # For a 2x2 matrix the longest scale is half the sum of these two norms.
    # The product of both scales is |det|. Collapsed UVs have infinite stretch.
    major = 0.5 * (np.hypot(dx[:, 0] + dy[:, 1], dx[:, 1] - dy[:, 0])
                   + np.hypot(dx[:, 0] - dy[:, 1], dx[:, 1] + dy[:, 0]))
    stretch = np.divide(major**2, det, out=np.full_like(det, np.inf), where=det > 0)
    return 0.5 * area, np.sqrt(det), stretch


def weighted_percentile(values, areas, q):
    order = np.argsort(values)
    cumulative = np.cumsum(areas[order])
    return values[order[np.searchsorted(cumulative, np.asarray(q) * cumulative[-1])]]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("glb", type=Path)
    parser.add_argument("materials")
    parser.add_argument("size", help="atlas size, e.g. 2048x2048 (the size you will bake, not the stock image)")
    args = parser.parse_args()
    try:
        width, height = (int(v) for v in args.size.lower().split("x"))
    except ValueError:
        parser.error("expected WIDTHxHEIGHT")
    if min(width, height) <= 0:
        parser.error("atlas dimensions must be positive")
    materials = tuple(args.materials.split(","))
    density, area, stretch = [], [], []
    grid = (512, 512)
    count = np.zeros(grid)
    up_sum = np.zeros(grid)
    z_min = np.full(grid, np.inf)
    z_max = np.full(grid, -np.inf)
    mapped = set()

    def report_skip(node, name, reason):
        print(f"  ! {node} [{name or 'unassigned'}]: {reason}, excluded from UV audit", file=sys.stderr)

    for name, pos, nrm, uv, tris in paints.scene_primitives(args.glb, materials, on_skip=report_skip):
        p = pos[tris]
        t = uv[tris] * np.array([width, height])
        world, scale, ratio = triangle_metrics(p, t)
        if not world.size:
            continue
        if np.any(scale > 0):
            mapped.add(name)
        area.append(world)
        density.append(scale)
        stretch.append(ratio)
        centre = uv[tris].mean(1)
        u = ((centre[:, 0] % 1.0) * grid[1]).astype(int) % grid[1]
        v = ((centre[:, 1] % 1.0) * grid[0]).astype(int) % grid[0]
        up = (nrm[tris].mean(1)[:, 1] >= 0).astype(float)
        np.add.at(count, (v, u), 1)
        np.add.at(up_sum, (v, u), up)
        np.minimum.at(z_min, (v, u), p.mean(1)[:, 2])
        np.maximum.at(z_max, (v, u), p.mean(1)[:, 2])
    missing = set(materials) - mapped
    if missing:
        parser.error("no measurable UV triangles for " + ", ".join(sorted(missing)))
    d = np.concatenate(density)
    a = np.concatenate(area)
    s = np.concatenate(stretch)
    p10, p50, p90 = weighted_percentile(d, a, [0.1, 0.5, 0.9])
    minor_p10 = weighted_percentile(d / np.sqrt(s), a, 0.1)
    covered = count > 0
    mixed_faces = covered & (up_sum > 0) & (up_sum < count)
    far_apart = covered & (z_max - z_min > 0.05)
    print(f"{','.join(materials)} at {width}x{height}: surface {a.sum() / 1e6:.3f} m2")
    print(f"  texel density px/mm (area-weighted) p10 {p10:.2f} p50 {p50:.2f} p90 {p90:.2f}"
          f" | area under 0.5 px/mm {a[d < 0.5].sum() / a.sum() * 100:.1f}%")
    print(f"  directional stretch > 3:1 on {a[s > 3].sum() / a.sum() * 100:.1f}% of the area")
    print(f"  occupied 512x512 bins shared by up- and down-facing centres {mixed_faces.sum() / covered.sum() * 100:.1f}%,"
          f" by points > 5 cm apart along z {far_apart.sum() / covered.sum() * 100:.1f}%")
    height_hint = f"{np.ceil(20 / minor_p10):.0f} mm" if minor_p10 > 0 else "unavailable (collapsed UVs)"
    print(f"  20 px letter height at weakest-direction p10 ({minor_p10:.2f} px/mm): {height_hint}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
