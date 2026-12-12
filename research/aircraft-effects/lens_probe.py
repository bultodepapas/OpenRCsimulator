"""Measure the neutral Midnight rotor and Sun Eater's right tip sampling opportunities.

Run python3 -B research/aircraft-effects/lens_probe.py with the visual tools environment.
This tests source triangles and ideal point lookups. It omits import, occlusion by
other parts, filtering, motion and GPU costs. Geometry is in metres, projections in pixels.
"""

import argparse
import hashlib
import json
import math
import sys

import numpy as np

from bay_probe import DIGEST, GLB, ROOT

sys.path.insert(0, str(ROOT / "tools/skins"))
from build_vehicle_paints import scene_primitives

PHASES = 16
FOCAL_PX = 540 / math.tan(math.radians(25))


def primitive(node, material):
    matches = scene_primitives(GLB, [material], mesh_nodes=[node])
    if len(matches) != 1:
        raise ValueError(f"expected one {node}/{material}, found {len(matches)}")
    _, positions, _, _, triangles = matches[0]
    return positions, triangles


def rotor():
    data = ROOT / "app/data"
    manifest = json.loads((data / "aircraft_models/f4u-corsair-250.json").read_text(encoding="utf-8"))
    aircraft = json.loads((data / "aircraft/f4u_corsair_250.json").read_text(encoding="utf-8"))
    authored = manifest["bindings"]["rotor"]["authored_diameter_m"]
    stock = aircraft["propulsion"]["propeller"]["diameter"]
    if stock["unit"] != "m" or stock["value"] != 0.762 or authored != 0.9003021457332075:
        raise ValueError("stock or authored diameter changed, review the fixture")
    scale = stock["value"] / authored

    # Match propeller_blur.gd's outer-half mean, including repeated indices.
    blades, indices = primitive("propeller_rotor", "naval_blade_paint")
    radius = np.linalg.norm(blades[:, :2], axis=1)
    tip = radius.max()
    z = blades[indices[radius[indices] >= tip / 2], 2].mean()
    alloy, indices = primitive("propeller_rotor", "alloy")
    a = alloy[indices]
    b = np.roll(a, -1, axis=1)
    crossing = (a[:, :, 2] < z) != (b[:, :, 2] < z)
    count = crossing.any(axis=1).sum()
    if not count:
        raise ValueError("no alloy intersections at the blade plane")
    a, b = a[crossing], b[crossing]
    points = a + (b - a) * ((z - a[:, 2]) / (b[:, 2] - a[:, 2]))[:, None]
    cut = np.linalg.norm(points[:, :2], axis=1).max() * scale
    width = tip * scale / 36
    first = math.ceil(cut / width - 1e-6)
    if count != 696 or first != 7 or not np.allclose(
            [z, cut, tip*scale], [-0.4559741, 0.065436, 0.380993], rtol=0, atol=1e-6):
        raise ValueError("rotor crossing reference changed")
    print(f"Blade plane Z {z:.7f} m | {count} alloy triangles | scaled cut {1000*cut:.3f} mm")
    print(f"Scaled tip {1000*tip*scale:.3f} mm | cut rounded up to ring {first} at {1000*first*width:.3f} mm")


def control(r):
    return 4.8 * (r - 4 / r)


def hermite(r):
    knots = np.array([1, 1.15, 1.45, 2])
    values = np.array([-14.4, -10.4, -8, 0])
    slopes = np.array([28, 7, 7, 9.6])
    i = np.clip(np.searchsorted(knots, r) - 1, 0, 2)
    h = knots[i + 1] - knots[i]
    t = (r - knots[i]) / h
    return ((1 - t)**2 * ((1 + 2*t) * values[i] + t*h * slopes[i])
            + t**2 * ((3 - 2*t) * values[i + 1] + (t - 1)*h * slopes[i + 1]))


def covered(points, triangles):
    """Test the union of projected triangles, including edges and either winding."""
    # Limit each test to the span of samples inside the triangle's X bounds.
    order = points[:, 0].argsort()
    x = points[order, 0]
    starts = np.searchsorted(x, triangles[:, :, 0].min(1))
    stops = np.searchsorted(x, triangles[:, :, 0].max(1), side="right")
    inside = np.zeros(len(points), dtype=bool)
    for tri, start, stop in zip(triangles, starts, stops):
        if start == stop:
            continue
        candidates = order[start:stop]
        edge = tri - np.roll(tri, 1, axis=0)
        delta = points[candidates, None, :] - tri
        side = edge[:, 0] * delta[:, :, 1] - edge[:, 1] * delta[:, :, 0]
        inside[candidates] |= (side >= 0).all(1) | (side <= 0).all(1)
    return inside


def phase_counts(source, triangles, radius, curve):
    # All source X are positive. Negative b sends the tip to the left half of
    # the annulus. The maximum absolute Y/X bounds every point in each triangle.
    if source[:, 0].min() <= 0:
        raise ValueError("right tip crosses the optical axis")
    extent = 2 * radius * PHASES
    height = math.ceil(extent * np.abs(source[:, 1] / source[:, 0]).max())
    lattice = np.mgrid[-extent:0, -height:height+1].reshape(2, -1).T
    r = np.linalg.norm(lattice, axis=1) / (PHASES * radius)
    inner = (r >= 1) & (r < 2)
    lattice, r = lattice[inner], r[inner]
    points = lattice / PHASES * (curve(r) / r)[:, None]
    near = ((points >= source.min(0)) & (points <= source.max(0))).all(1)
    hits = lattice[near][covered(points[near], source[triangles])]
    phase = hits % PHASES
    return np.bincount(phase[:, 0] * PHASES + phase[:, 1], minlength=PHASES**2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.parse_args()
    if hashlib.sha256(GLB.read_bytes()).hexdigest() != DIGEST:
        raise ValueError("Midnight GLB hash mismatch, review the fixture")
    rotor()
    r = np.linspace(1, 2, 10001)
    slopes = np.diff(hermite(r)) / np.diff(r)
    if not (slopes > 0).all():
        raise ValueError("trial mapping lost monotonicity")
    print(f"Hermite slopes over 10000 intervals | {slopes.min():.3f} to {slopes.max():.3f}")
    tip, triangles = primitive("wing_right_fixed", "paint_wing_tip")
    if len(triangles) != 3980:
        raise ValueError("unexpected right tip triangle count")
    print(f"Right tip | {len(triangles)} triangles | 1080p, 50 deg vertical | {PHASES**2} phases")
    print("R px   curve    mean hits   min   max   misses")
    # Integer counts over 16 x 16 phases. Review a changed sampling pattern explicitly.
    fixtures = {18: ((209, 59), (431, 0)), 24: ((402, 2), (841, 0)),
                32: ((791, 0), (1692, 0)), 48: ((2154, 0), (4572, 0))}
    for radius, expected in fixtures.items():
        distance = FOCAL_PX * 0.134 / radius
        source = FOCAL_PX * tip[:, :2] / (distance + 0.365 + tip[:, 2:3])
        for curve, target in zip((control, hermite), expected):
            hits = phase_counts(source, triangles, radius, curve)
            if (hits.sum(), (hits == 0).sum()) != target:
                raise ValueError(f"{curve.__name__} at R={radius} missed the reference")
            print(f"{radius:4}   {curve.__name__:7}  {hits.mean():9.4f}   {hits.min():3}   "
                  f"{hits.max():3}   {(hits == 0).sum():6}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        raise SystemExit(f"lens_probe: {error}") from error
