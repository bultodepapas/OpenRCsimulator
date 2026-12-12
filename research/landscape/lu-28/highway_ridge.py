"""LU-28 / LU-16. Compare source triangles before camera-space depth offsets.

North/east plan area only. Sum per road face, so self-overlapping faces count
separately. Does not sample rasterization, tilted camera depth or collisions.
"""
import json
from math import floor, isclose
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3] / "app/data"


def clip(poly, signed):
    """Keep the nonnegative side. Interpolate all coordinates on crossings."""
    out = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        a, b = signed(p), signed(q)
        if a >= 0:
            out.append(p)
        if (a > 0 > b) or (a < 0 < b):
            t = a / (a - b)
            out.append(tuple(x + t * (y - x) for x, y in zip(p, q)))
    return out


def area(poly):
    if len(poly) < 3:
        return 0.0
    x, y, *_ = poly[0]
    return 0.5 * abs(sum((p[0]-x)*(q[1]-y) - (p[1]-y)*(q[0]-x)
                         for p, q in zip(poly[1:], poly[2:])))


def terrain(m):
    cols, rows = m["columns"], m["rows"]
    assert (cols, rows) == (192, 72) and len(m["heights_m"]) == (cols+1)*(rows+1)
    east, north = m["east_min_m"], m["north_min_m"]
    de, dn = (m["east_max_m"]-east)/cols, (m["north_max_m"]-north)/rows

    def uv(v):
        return (v[0]-east)/de, (-v[2]-north)/dn, v[1]

    def height(p, i, j):
        # ridges.gd draws [SW, NW, SE] and [NW, NE, SE], lifted 20 mm.
        k = j*(cols+1) + i
        h = m["heights_m"]
        sw, se = h[k], h[k+1]
        nw, ne = h[k+cols+1], h[k+cols+2]
        x, y = p[0]-i, p[1]-j
        if x+y <= 1:
            return sw*(1-x-y) + se*x + nw*y + 0.02
        return ne*(x+y-1) + nw*(1-x) + se*(1-y) + 0.02

    def sample(p, i, j):
        ground = height(p, i, j)
        return ground-p[2], north+p[1]*dn, east+p[0]*de, p[2], ground

    return cols, rows, uv, sample, de*dn


def audit(plain, mountains):
    cols, rows, uv, sample, scale = terrain(mountains)
    vertices, gaps = {}, []
    total = below = 0.0
    for cell in plain["cells"].values():
        vs, idx = cell["vertices"], cell["indices"]
        for k in range(0, len(idx), 3):
            face = [vs[index] for index in idx[k:k+3]]
            if face[0][5] != 2:
                continue
            assert all(v[5] == 2 for v in face)
            tri = [uv(v) for v in face]
            for p in tri:
                x, y, z = p
                if 0 <= x <= cols and 0 <= y <= rows:
                    s = sample(p, min(floor(x), cols-1), min(floor(y), rows-1))
                    assert vertices.setdefault((x, y), s) == s
            xs, ys = zip(*(p[:2] for p in tri))
            for j in range(max(0, floor(min(ys))), min(rows, floor(max(ys))+1)):
                for i in range(max(0, floor(min(xs))), min(cols, floor(max(xs))+1)):
                    poly = clip(clip(tri, lambda p: p[0]-i), lambda p: i+1-p[0])
                    poly = clip(clip(poly, lambda p: p[1]-j), lambda p: j+1-p[1])
                    for side in (-1, 1):
                        half = clip(poly, lambda p: side*(p[0]+p[1]-i-j-1))
                        if area(half) < 1e-14:
                            continue
                        samples = [sample(p, i, j) for p in half]
                        gaps.extend(samples)
                        signed = [(*p, s[0]) for p, s in zip(half, samples)]
                        total += area(half)*scale
                        if max(p[-1] for p in signed) > 0:
                            below += area(clip(signed, lambda p: p[-1]))*scale
    assert 0 <= below <= total and vertices and gaps
    return vertices, gaps, total, below


def main():
    # Linear half-plane controls for a diagonal, a cross section and both extremes.
    square = [(0, 0), (1, 0), (1, 1), (0, 1)]
    assert isclose(area(clip(square, lambda p: p[0]+p[1]-1)), .5)
    assert isclose(area(clip(square, lambda p: p[0]-.75)), .25)
    assert not clip(square, lambda p: -1)
    assert isclose(area(clip(square, lambda p: 1)), 1)
    # Grid with one lifted NE corner. The midpoint of the NW-SE diagonal is
    # on the lower plane. Bilinear sampling here would incorrectly add 0.25.
    m = dict(columns=192, rows=72, heights_m=[0.] * (193 * 73), east_min_m=0,
             north_min_m=0, east_max_m=192, north_max_m=72)
    m["heights_m"][194] = 1
    _, _, _, sample, _ = terrain(m)
    assert isclose(sample((.5, .5, 0), 0, 0)[0], .02)
    assert isclose(sample((.75, .75, 0), 0, 0)[0], .52)
    # Flat road at 0.52. Only the triangle x+y > 1.5 is below the ridge.
    square_mesh = dict(vertices=[[x, .52, -y, 0, 0, 2] for x, y in square],
                       indices=[0, 1, 2, 0, 2, 3])
    pts, _, covered, lower = audit({"cells": {"fixture": square_mesh}}, m)
    assert len(pts) == 4 and isclose(covered, 1) and isclose(lower, .125)
    plain = json.loads((ROOT / "scenery/countryside.json").read_text(encoding="utf-8"))
    mountains = json.loads((ROOT / "fields/mountains.json").read_text(encoding="utf-8"))
    assert mountains["format"] == "openrc-visual-mountains v1"
    assert plain["format"] == "openrc-countryside v1"
    vertices, gaps, total, below = audit(plain, mountains)
    print(f"Road vertices below ridge: {sum(s[0]>0 for s in vertices.values())}/{len(vertices)}")
    print(f"Plan area below ridge: {below:.2f} of {total:.2f} square metres ({below/total:.2%})")
    for name, samples in (("vertex", vertices.values()), ("triangle intersection", gaps)):
        gap, n, e, road, ridge = max(samples)
        print(f"Max signed {name} gap {gap:.4f} m at N {n:.4f}, E {e:.4f} "
              f"(road {road:.4f}, ridge {ridge:.4f})")


if __name__ == "__main__":
    main()
