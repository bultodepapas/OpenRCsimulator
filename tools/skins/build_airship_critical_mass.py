"""BL-09: bake Critical Mass panels on the original articulated Histórico UVs."""
import argparse
import hashlib
import io

import numpy as np

from build_airship_open_horizon import DETAIL_MAPS, OUT, bake_material

GRAPHITE = (15, 24, 25)
LIME = (174, 255, 22)
GOLD = (255, 177, 12)
STEEL = (113, 132, 121)


def panels(pos, _normal, part):
    x, y, z = pos.transpose(2, 0, 1)
    h = np.hypot(x, y)
    paint = np.full(pos.shape, GRAPHITE, dtype=float)
    if part in ("gondola", "door"):
        paint[:] = (41, 57, 55)
        paint[y < -0.576] = GRAPHITE
        paint[abs(y + 0.588) < 0.004] = LIME
        paint[abs(y + 0.601) < 0.003] = STEEL
        paint[(y > -0.484) & ((z * 29 + y * 23) % 1 < 0.44)] = GOLD
        paint[(y < -0.594) & (abs(z + 1.15) < 0.055) & ((z * 67) % 1 < 0.56)] = GOLD
        if part == "door":
            paint[abs(z + 0.738) > 0.029] = GOLD
            paint[(abs(z + 0.735) < 0.017) & (abs(y + 0.554) < 0.005)] = LIME
        return paint

    if part.startswith("rudder"):
        paint[:] = (36, 47, 42)
        paint[(z > 1.992) & ((h * 12 + z * 8) % 1 < 0.52)] = GOLD
        paint[abs(z - 1.98) < 0.008] = STEEL
        paint[z > 2.092] = GRAPHITE
        paint[z > 2.106] = LIME
        paint[(h > 0.58) & (z > 2.0)] = LIME
        return paint

    # Coordinate along the swept leading edge of each of the three fins.
    sweep = z - 0.68 * (h - 0.37)
    paint[(sweep * 23 + h * 13) % 1 < 0.46] = (29, 42, 43)
    paint[abs(sweep - 1.426) < 0.046] = LIME
    paint[abs(sweep - 1.504) < 0.008] = GOLD
    paint[abs(h - 0.59) < 0.009] = LIME
    paint[h > 0.603] = STEEL
    paint[abs(z - 1.94) < 0.012] = LIME
    # Three glowing vanes in a recessed circular intake, with a steel bezel.
    dz, dh = z - 1.764, h - 0.458
    r, angle = np.hypot(dz, dh), np.arctan2(dh, dz)
    paint[r < 0.124] = STEEL
    paint[r < 0.117] = GRAPHITE
    paint[abs(r - 0.101) < 0.005] = LIME
    paint[(r < 0.085) & (np.sin(3 * angle + 12 * r) > -0.22)] = LIME
    paint[r < 0.036] = GRAPHITE
    paint[r < 0.023] = GOLD
    paint[(abs(r - 0.113) < 0.004) & (np.cos(10 * angle) > 0.95)] = (233, 245, 224)
    paint[(abs(z - 1.8) < 0.073) & (h < 0.304) & ((z * 36) % 1 < 0.52)] = GOLD
    return paint


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    parts = dict(DETAIL_MAPS)
    for name, (material, _) in DETAIL_MAPS.items():
        if name.startswith("fin_"):
            parts[name.replace("fin_", "rudder_")] = (material.replace("estabilizador", "timon_movil"), (256, 256))
    for name, (material, size) in parts.items():
        image = bake_material(material, (1024, 1024) if name == "gondola" else size, panels, name)
        buffer = io.BytesIO()
        image.save(buffer, "PNG", optimize=True)
        data = buffer.getvalue()
        path = OUT / f"critical_mass_{name}.png"
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit(f"Out of date: {path}")
        else:
            path.write_bytes(data)
        print(hashlib.sha256(data).hexdigest(), path.name)


if __name__ == "__main__":
    main()
