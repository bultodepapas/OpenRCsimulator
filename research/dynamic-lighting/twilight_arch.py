#!/usr/bin/env python3
"""LGT-34: what the atmosphere of tools/world/sky_table.py shows opposite a set sun, and how high its light still reaches.

Prints two tables. First, the sky at several heights above the horizon opposite the sun, as luminance and as
red:green:blue, next to the sky that app/render/world/clear_sky.gdshaderinc draws from the committed table. Second, the
direct sunlight that reaches a point at several heights above the field. It writes nothing. About 10 seconds.

    python3 -I research/dynamic-lighting/twilight_arch.py
"""
import importlib.util
import json
import math
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SUN_DEG = [1.0, 0.0, -1.0, -2.0, -3.0, -4.0, -5.0, -6.0, -7.0]
UP_DEG = [0.5, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 15.0, 20.0, 25.0, 30.0, 45.0]
BEAM_SUN_DEG = [10.0, 5.0, 2.0, 1.0, 0.5, 0.0, -0.5, -1.0, -1.5, -2.0, -2.5, -3.0, -3.5]
HEIGHTS_M = [2.0, 300.0, 600.0, 1200.0, 1500.0, 3000.0, 6000.0, 9000.0, 12000.0]


def model():
    spec = importlib.util.spec_from_file_location("sky_table", ROOT / "tools" / "world" / "sky_table.py")
    out = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(out)
    return out


def part(nm):
    m = model()
    m.use_wavelengths(nm)
    psi = m.psi_table()
    sky = {(e, up): m.radiance(m.direction(up, 180.0), m.direction(e, 0.0), psi) for e in SUN_DEG for up in UP_DEG}
    beam = {(e, h): m.transmittance([0.0, m.R_GROUND + h, 0.0], m.direction(e, 0.0), 128) for e in BEAM_SUN_DEG for h in HEIGHTS_M}
    return sky, beam


def main():
    m = model()
    groups = [tuple(m.WAVELENGTHS[i:i + 3]) for i in range(0, len(m.WAVELENGTHS), 3)]
    with ProcessPoolExecutor(max_workers=len(groups)) as pool:
        parts = list(pool.map(part, groups))
    rgb = lambda which, key: m.to_rgb([v for p in parts for v in p[which][key]])
    rows = {r["elevation_deg"]: r for r in json.loads((ROOT / "app/data/sky/sky_table.json").read_text(encoding="utf-8"))["rows"]}
    print("sun | up | model: luminance, r:g:b | drawn from the table: luminance, r:g:b")
    for e in SUN_DEG:
        for up in UP_DEG:
            real = rgb(0, (e, up))
            fade = 1.0 - (1.0 - math.sin(math.radians(up))) ** m.GRADIENT_CURVE
            drawn = [h + (z - h) * fade for h, z in zip(rows[e]["haze"], rows[e]["zenith"])]
            print(f"{e:g} | {up:g} | " + " | ".join(f"{m.lum(c):.2e}, " + ":".join(f"{v / m.lum(c):.2f}" for v in c) for c in (real, drawn)))
    print("\nsun | " + " | ".join(f"{h:g} m" for h in HEIGHTS_M))
    for e in BEAM_SUN_DEG:
        print(f"{e:g} | " + " | ".join(":".join(f"{v:.3f}" for v in rgb(1, (e, h))) for h in HEIGHTS_M))


if __name__ == "__main__":
    main()
