#!/usr/bin/env python3
"""XPL-09: tileable wood and carbon textures for the explorer's airframe materials (our own procedural images).

    python3 research/exploration/make_materials.py [--check]

Writes app/explore/materials/<name>_albedo.png and <name>_height.png (512 px, tileable: every pattern is a sum of
periodic terms with integer frequencies). Grain runs along +U. The explorer maps them triplanar onto the exported
parts (no UVs needed). --check regenerates in memory and compares bytes.
"""
from __future__ import annotations

import argparse
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "app/explore/materials"
SIZE = 512
TAU = 2.0 * np.pi


def grid():
    u = np.arange(SIZE) / SIZE
    return np.meshgrid(u, u)  # x along the grain (U), y across it (V)


def periodic_noise(rng, x, y, terms, kx_range, ky_range):
    """Sum of sinusoids with integer frequencies: tileable on the unit square."""
    total = np.zeros_like(x)
    for _ in range(terms):
        kx = rng.integers(*kx_range)
        ky = rng.integers(*ky_range)
        amplitude = 1.0 / np.sqrt(1.0 + kx * kx + 0.05 * ky * ky)
        total += amplitude * np.sin(TAU * (kx * x + ky * y) + rng.uniform(0, TAU))
    total -= total.min()
    return total / max(total.max(), 1e-9)


def wood(seed, light, dark, fibre, rings, ring_sharpness, warp, pores, knots=0):
    """Straight-grained wood: fibres along U, optional growth rings (dark latewood lines), warp, pores and knots."""
    rng = np.random.default_rng(seed)
    x, y = grid()
    bend = warp * periodic_noise(rng, x, y, 6, (1, 4), (0, 3))
    yy = y + bend
    tone = 0.6 * periodic_noise(rng, x, yy, 40, (0, 3), (8, 90)) + 0.4 * periodic_noise(rng, x, yy, 12, (0, 2), (1, 8))
    height = fibre * periodic_noise(rng, x, yy, 60, (0, 2), (60, 200))
    if rings:
        phase = rings * yy + 0.15 * periodic_noise(rng, x, y, 4, (1, 3), (0, 2))
        line = 0.5 + 0.5 * np.cos(TAU * phase)
        late = line ** ring_sharpness
        tone = 0.55 * tone + 0.45 * late
        height += 0.6 * late
    if pores:
        speck = periodic_noise(rng, x, yy, 90, (8, 40), (120, 250))
        mask = (speck > 1.0 - pores).astype(float)
        tone = tone * (1 - 0.35 * mask)
    for _ in range(knots):
        cx, cy = rng.uniform(0, 1, 2)
        dx = (x - cx + 0.5) % 1.0 - 0.5
        dy = (y - cy + 0.5) % 1.0 - 0.5
        r = np.sqrt((dx / 0.05) ** 2 + (dy / 0.02) ** 2)
        tone = np.minimum(tone, np.clip(r, 0, 1) * 0.6 + 0.4 * tone)
    tone = np.clip(tone, 0, 1)
    light, dark = np.array(light, float), np.array(dark, float)
    rgb = light[None, None, :] * (1 - tone[..., None]) + dark[None, None, :] * tone[..., None]
    height = np.clip(height / max(height.max(), 1e-9), 0, 1)
    return rgb, height


def carbon(seed):
    """2x2 twill carbon weave, 16 tows across the tile."""
    x, y = grid()
    tows = 16
    cell_x = np.floor(x * tows).astype(int)
    cell_y = np.floor(y * tows).astype(int)
    over = ((cell_x + cell_y) // 2) % 2 == 0
    fx = (x * tows) % 1.0
    fy = (y * tows) % 1.0
    bump = np.where(over, np.sin(np.pi * fx), np.sin(np.pi * fy))
    sheen = np.where(over, 0.5 + 0.5 * np.cos(TAU * fy * 3), 0.5 + 0.5 * np.cos(TAU * fx * 3))
    tone = 0.25 + 0.5 * bump * (0.7 + 0.3 * sheen)
    base = np.array([0.05, 0.05, 0.055])
    rgb = base[None, None, :] + tone[..., None] * 0.12
    return np.clip(rgb, 0, 1), np.clip(bump, 0, 1)


# Colours are sRGB 0..1. Balsa: pale, fine, faint rings. Lite-ply (poplar): pale cream with soft, broad grain and
# small knots. Spruce: clear straight grain with crisp latewood lines (spar caps). Hardwood (beech): pinkish brown
# with fine flecks (mounts, blocks).
TEXTURES = {
    "balsa": lambda: wood(11, (0.93, 0.85, 0.68), (0.78, 0.64, 0.45), 0.5, 7, 6, 0.012, 0.03),
    "liteply": lambda: wood(23, (0.92, 0.86, 0.72), (0.74, 0.65, 0.48), 0.4, 3, 2, 0.03, 0.0, knots=3),
    "spruce": lambda: wood(37, (0.92, 0.80, 0.62), (0.70, 0.50, 0.30), 0.35, 14, 10, 0.008, 0.0),
    "hardwood": lambda: wood(41, (0.80, 0.60, 0.44), (0.58, 0.38, 0.24), 0.45, 9, 4, 0.015, 0.06),
    "carbon": lambda: carbon(53),
}


def png(array, mode):
    data = (np.clip(array, 0, 1) * 255 + 0.5).astype(np.uint8)
    buffer = io.BytesIO()
    Image.fromarray(data).save(buffer, "PNG", optimize=True)  # mode follows the array shape (RGB or L)
    return buffer.getvalue()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    stale = []
    for name, make in TEXTURES.items():
        rgb, height = make()
        for suffix, blob in (("albedo", png(rgb, "RGB")), ("height", png(height, "L"))):
            path = OUT / f"{name}_{suffix}.png"
            if args.check:
                if not path.is_file() or path.read_bytes() != blob:
                    stale.append(str(path.relative_to(ROOT)))
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(blob)
    if stale:
        print("stale:", ", ".join(stale))
        return 1
    print("make_materials", "checked" if args.check else "wrote", len(TEXTURES), "textures")
    return 0


if __name__ == "__main__":
    sys.exit(main())
