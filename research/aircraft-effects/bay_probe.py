"""E2 neutral Midnight source geometry. Run with python3 -B research/aircraft-effects/bay_probe.py."""
from collections import Counter
from hashlib import sha256
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
GLB = ROOT / "app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb"
DIGEST = "9fa3b86a9b33cdc16eefde328b347bb8af2c4191684f4c7db922acf7ba2c0851"


def ray_hits(triangles, axis, uv):
    """Two-sided line hits in meters. Axis X takes YZ and Y takes XZ, sorted depths rounded to 1e-7 m."""
    t = np.asarray(triangles, dtype=np.float64)
    uv = np.asarray(uv, dtype=np.float64)
    if axis not in (0, 1) or t.shape[1:] != (3, 3) or uv.shape[1:] != (2,):
        raise ValueError("expected axis 0 or 1, N×3×3 triangles and M×2 coordinates")
    if not np.isfinite(t).all() or not np.isfinite(uv).all():
        raise ValueError("non-finite ray or triangle")
    hits = [[] for _ in uv]
    if not len(uv):
        return hits
    u, v = 1 - axis, 2
    lo, hi = t.min(1), t.max(1)
    # Ignore edge-on triangles. Group rays by Z to bound the candidate arrays on dense meshes.
    a, b, c = t[:, 0], t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
    det = b[:, u] * c[:, v] - b[:, v] * c[:, u]
    keep = (np.abs(det) > 1e-15) & (lo[:, u] <= uv[:, 0].max()) & (hi[:, u] >= uv[:, 0].min())
    order = np.argsort(uv[:, 1])
    for start in range(0, len(uv), 64):
        ids = order[start:start + 64]
        x, z = uv[ids].T
        candidates = np.flatnonzero(keep & (lo[:, v] <= z[-1]) & (hi[:, v] >= z[0]))
        i, j = np.nonzero((lo[candidates, u] <= x[:, None]) & (hi[candidates, u] >= x[:, None])
                          & (lo[candidates, v] <= z[:, None]) & (hi[candidates, v] >= z[:, None]))
        j = candidates[j]
        dx, dz = x[i] - a[j, u], z[i] - a[j, v]
        s = (dx * c[j, v] - dz * c[j, u]) / det[j]
        r = (dz * b[j, u] - dx * b[j, v]) / det[j]
        inside = (s >= -1e-9) & (r >= -1e-9) & (s + r <= 1 + 1e-9)
        depth = a[j, axis] + s * b[j, axis] + r * c[j, axis]
        for index, value in zip(ids[i[inside]], depth[inside]):
            hits[index].append(value)
    return [np.unique(np.round(row, 7)) for row in hits]


def overlaps(t, lo, hi):
    return ((t[:, :, 1:].min(1) <= hi) & (t[:, :, 1:].max(1) >= lo)).all(1)


def clip(poly, axis, bound, sign):
    result = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        inside = sign * (a[axis] - bound) >= 0
        if inside:
            result.append(a)
        if inside != (sign * (b[axis] - bound) >= 0):
            result.append(a + (b - a) * ((bound - a[axis]) / (b[axis] - a[axis])))
    return result


def check_window(core, other, margin, expected):
    # Clip in YZ, then measure directional X clearance. A polygon crossing X=0 has zero clearance.
    lo = np.array([8, -20]) - margin
    hi = np.array([128, 340]) + margin
    half_width = 84 + margin
    if overlaps(other, lo, hi).any():
        raise SystemExit("another primitive's bounds overlap the window")
    ranges = []
    for tri in core[overlaps(core, lo, hi)]:
        poly = list(tri)
        for axis in (1, 2):
            poly = clip(clip(poly, axis, lo[axis - 1], 1), axis, hi[axis - 1], -1)
        if poly:
            x = [p[0] for p in poly]
            ranges.append((min(x), max(x)))
    if not ranges or any(left <= 0 <= right for left, right in ranges):
        raise SystemExit("empty cut or core crosses centerline")
    near, far = np.abs(ranges).min(), np.abs(ranges).max()
    print(f"X ±{half_width} Y {lo[0]}..{hi[0]} Z {lo[1]}..{hi[1]} mm | {len(ranges)} triangles | "
          f"|X| {near:.3f}..{far:.3f} mm | X clearance {near - half_width:.3f} mm | other bounds 0")
    if near <= half_width or (len(ranges), round(near, 3), round(far, 3)) != expected:
        raise SystemExit("unexpected fuselage clearance")


def main():
    if sha256(GLB.read_bytes()).hexdigest() != DIGEST:
        raise SystemExit("Midnight GLB digest mismatch")
    sys.path.insert(0, str(ROOT / "tools/skins"))
    import build_vehicle_paints as kit

    doc, _ = kit.read_glb(GLB)
    names = [n["name"] for n in doc["nodes"] if "mesh" in n and n["name"] != "fuselage_core"]
    body = kit.scene_primitives(GLB, ["paint_body"], mesh_nodes=["fuselage_core"])
    rest = kit.scene_primitives(GLB, [m["name"] for m in doc["materials"]], mesh_nodes=names)
    if len(body) != 1 or len(rest) != 56:
        raise SystemExit("incomplete scene walk")
    _, positions, _, _, indices = body[0]
    core = positions[indices]
    other = np.concatenate([pos[idx] for _, pos, _, _, idx in rest])
    if not np.isfinite(core).all() or not np.isfinite(other).all():
        raise SystemExit("invalid scene geometry")
    for margin, expected in [(0, (858, 94.649, 163.826)), (4, (947, 90.207, 164.267))]:
        check_window(core * 1000, other * 1000, margin, expected)
    grid = np.indices((61, 181)).reshape(2, -1).T * 2 + [8, -20]
    hits = ray_hits(core, 0, grid / 1000)
    if not all(len(h) >= 2 and h[0] < 0 < h[-1] for h in hits):
        raise SystemExit("one or more rays missed an opposing wall")
    counts = Counter(map(len, hits))
    print(f"{len(grid)} broadside rays | hits: {dict(sorted(counts.items()))}")
    for yz, depths in zip(grid, hits):
        if len(depths) > 2:
            print(f"YZ {yz.tolist()} mm | X {(depths * 1000).round(4).tolist()} mm")
    if counts != {2: 11037, 4: 3, 6: 1}:
        raise SystemExit("unexpected number of distinct core intersections")
    for label, triangles, yz in [("cockpit station, core", core, [95, 500]),
                                 ("low station, outside core", other, [-10, 150])]:
        depths = ray_hits(triangles, 0, np.array([yz]) / 1000)[0]
        print(f"{label} | YZ {yz} mm | X {(depths * 1000).round(4).tolist()} mm")
        if len(depths) != 4:
            raise SystemExit(f"unexpected control ray: {label}")


if __name__ == "__main__":
    main()
