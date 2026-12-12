"""UI-FS-07 E3–E5. Reproduce neutral source geometry in model meters.

    python3 -B research/aircraft-effects/anchor_probe.py

Uses the visual tools environment. No import, articulation or visibility proof.
"""
import hashlib
import sys

import numpy as np

from bay_probe import DIGEST, GLB, ROOT, ray_hits

sys.path.insert(0, str(ROOT / "tools/skins"))
import build_vehicle_paints as kit


def check(label, measured, expected):
    # One micrometer covers the shared ray reader's depth rounding and printed references.
    if not np.allclose(measured, expected, rtol=0, atol=1e-6):
        raise SystemExit(f"{label}: expected {expected}, found {measured}")


def surface(node, material):
    parts = kit.scene_primitives(GLB, [material], mesh_nodes=[node])
    check(f"{node}/{material} primitive count", len(parts), 1)
    _, points, _, _, faces = parts[0]
    return points, points[faces]


def wing(side, sign, expected):
    node = f"wing_{side}_fixed"
    _, wing_faces = surface(node, "paint_wing")
    _, tip_faces = surface(node, "paint_wing_tip")
    # A whole-face test misses broad triangles straddling the sampling rectangle.
    x, z = abs(wing_faces[:, :, 0]), wing_faces[:, :, 2]
    a, b, c = wing_faces.transpose(1, 0, 2)
    normal = np.cross(b - a, c - a)
    inside = ((x >= .67) & (x <= 1.20) & (z >= .09) & (z <= .34)).all(axis=1)
    whole = np.count_nonzero(inside & (normal[:, 1] > .8 * np.linalg.norm(normal, axis=1)))
    uv = np.array([(sign * (.675 + .010 * i), .095 + .010 * j)
                   for i in range(53) for j in range(25)])

    # Keep the highest hit of each paint material before comparing. A miss loses to any hit.
    def top(faces):
        return np.array([h[-1] if len(h) else -np.inf for h in ray_hits(faces, 1, uv)])

    main, tip = top(wing_faces), top(tip_faces)
    counts = [whole, np.count_nonzero(main > tip), np.count_nonzero(tip > main)]
    check(node, counts, expected)  # A tie or a double miss also fails the total.
    print(f"E3 {side} whole faces {whole}, upper wing/tip {counts[1]}/{counts[2]}")
    if side == "left":
        k = 25 * 25 + 12  # x = -0.925, z = 0.215
        check("E3 left wing/tip Y", [main[k], tip[k]], [-.137869, -.064927])
        print(f"E3 left wing/tip Y {main[k]:.7f}/{tip[k]:.7f}, gap {1000 * (tip[k] - main[k]):.3f} mm")


def windows(faces):
    uv = np.array([(.050 + .065 * j / 20, .920 + .140 * i / 40)
                   for j in range(-20, 21) for i in range(-40, 41) if i**2 + 4 * j**2 <= 1600])
    hits = ray_hits(faces, 0, uv)
    check("E4 unique hit on each flank", sum(len(h) == 2 and h[0] < 0 < h[1] for h in hits), 2509)
    basis = np.column_stack((np.ones(len(uv)), uv[:, 1] - .920, uv[:, 0] - .050))
    for side, sign, expected in [("left", -1, [.098528, .121827, -.007544, .003672]),
                                 ("right", 1, [.098580, .121843, -.007707, .003673])]:
        x = np.array([-h[0] if sign < 0 else h[-1] for h in hits])
        residual = x - basis @ np.linalg.lstsq(basis, x, rcond=None)[0]
        center = sign * x[len(x) // 2]
        check(f"E4 {side} center X", center, sign * .11415054)
        check(f"E4 {side} extent and residual", [x.min(), x.max(), residual.min(), residual.max()], expected)
        print(f"E4 {side} {len(x)} rays, center X {center:.7f}, |X| {x.min():.7f}..{x.max():.7f}, "
              f"plane residual {1000 * residual.min():.3f}..{1000 * residual.max():.3f} mm")


def crown(points, faces):
    frame, _ = surface("canopy_frame", "paint_body")
    aft = frame[:, 2].max()
    high = points[(points[:, 2] > .73) & (points[:, 2] < 1.20) & (points[:, 1] > .28)]
    check("E5 high fuselage vertex count", len(high), 521)
    z0, z1, peak = high[:, 2].min(), high[:, 2].max(), high[:, 1].max()
    hit = ray_hits(faces, 1, np.array([[0., .85]]))[0]
    root = hit[-1] if len(hit) else np.nan
    check("E5 aft, obstruction bounds, peak and root", [aft, z0, z1, peak, root],
          [.729312, .988034, 1.012079, .372336, .252074])
    print(f"E5 frame aft Z {aft:.7f}, {len(high)} high vertices at Z {z0:.7f}..{z1:.7f}, "
          f"peak Y {peak:.7f}, root Y {root:.7f}")


if __name__ == "__main__":
    digest = hashlib.sha256(GLB.read_bytes()).hexdigest()
    if digest != DIGEST:
        raise SystemExit(f"Expected GLB {DIGEST}, found {digest}")
    print(f"Neutral F4U source {digest} (m)")
    wing("left", -1, [3, 1085, 240])
    wing("right", 1, [1, 1325, 0])
    body, triangles = surface("fuselage_core", "paint_body")
    windows(triangles)
    crown(body, triangles)
