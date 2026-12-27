#!/usr/bin/env python3
"""SC-26: bake the hedge textures of the club property from licensed photographs.

Writes to app/assets/scenery/property/:
  sprays.png       2048x1024 cut-out atlas: four leaf sprays, cow parsley, two ragged hedge tops, two rough-grass tufts
  hedge_wall.png   1024x1024 tile of 2.4 m of dense hedge face; alpha holds how open the foliage is (1 = outer leaves)
  hedge_wall_n.png 512x512 normal map (OpenGL, +Y) of the same tile
  meadow.png       2048x512: uncut hay meadow 0.5 m tall, fresh and ripe: a strip of 2 m that tiles and two tussocks

Sources: LandscapeLab twig photographs (CC BY 4.0, git-ignored references/). Grass, cow parsley and the meadow are drawn here.
See LICENSE.txt beside the output.
Usage: python3 tools/scenery/property/bake_foliage.py [--out DIR]
"""
import argparse
import concurrent.futures
import math
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

ROOT = pathlib.Path(__file__).resolve().parents[3]
TWIGS = ROOT / "references/scenery/club-field-hedgerow/landscapelab/Natural/Plants/Foliage/Textures"
# Cells of sprays.png in pixels (x, y, width, height). app/render/property/hedge_kit.gd repeats them as UV rectangles.
CELLS = {
    "ilex_a": (0, 0, 512, 512), "ilex_b": (512, 0, 512, 512), "prunus_a": (1024, 0, 400, 512),
    "prunus_b": (1424, 0, 312, 512), "parsley": (1736, 0, 312, 512),
    "top_clipped": (0, 512, 1024, 256), "top_free": (0, 768, 1024, 256),
    "grass_a": (1024, 512, 512, 512), "grass_b": (1536, 512, 512, 512),
}
GUTTER = 6
WALL_PX = 1024
WALL_M = 2.4


def crop(image, box):
    piece = image.crop(box)
    bounds = piece.getchannel("A").point(lambda v: 255 * (v > 40)).getbbox()
    return piece.crop(bounds)


def tone(image, gain, saturation=1.0):
    rgba = np.asarray(image).astype(np.float32)
    grey = rgba[..., :3] @ np.array([0.30, 0.59, 0.11], np.float32)
    rgba[..., :3] = (grey[..., None] + (rgba[..., :3] - grey[..., None]) * saturation) * np.array(gain, np.float32)
    return Image.fromarray(rgba.clip(0, 255).astype(np.uint8))


def harden(image):
    """The photographs have soft, blurred cut edges; keep only the solid leaves."""
    rgba = np.asarray(image).copy()
    rgba[..., 3] = (np.clip((rgba[..., 3].astype(np.float32) - 150) / 70, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(rgba)


def sources():
    ilex = harden(Image.open(TWIGS / "ilex-twig-01.png").convert("RGBA"))
    prunus = harden(Image.open(TWIGS / "prunus-twig-01.png").convert("RGBA"))
    half = ilex.width // 2
    # Holly is glossy and blue-green; field hedges are mostly hawthorn. Warm it, and calm the saturated prunus.
    return {
        "ilex_a": tone(crop(ilex, (0, 0, half, ilex.height)), (1.16, 1.14, 0.78), 0.95),
        "ilex_b": tone(crop(ilex, (half, 0, ilex.width, ilex.height)), (1.10, 1.12, 0.80), 0.95),
        "prunus_a": tone(crop(prunus, (0, 0, half, prunus.height)), (1.22, 1.16, 1.1), 0.74),
        "prunus_b": tone(crop(prunus, (half, 0, prunus.width, prunus.height)), (1.28, 1.20, 1.1), 0.74),
    }


def fit(image, width, height, stretch=False):
    if stretch:
        return image.resize((width, height), Image.LANCZOS)
    scale = min(width / image.width, height / image.height)
    return image.resize((max(1, round(image.width * scale)), max(1, round(image.height * scale))), Image.LANCZOS)


def parsley(rng, width, height):
    """Cow parsley, the white umbels of every June verge. Drawn, so it needs no source."""
    k = 3
    image = Image.new("RGBA", (width * k, height * k))
    draw = ImageDraw.Draw(image)
    for _ in range(9):
        x0, x1 = rng.uniform(0.35, 0.65) * width * k, rng.uniform(0.10, 0.90) * width * k
        top = rng.uniform(0.05, 0.45) * height * k
        stem = tuple(int(v) for v in rng.normal((104, 124, 62), 8)) + (255,)
        fork = (x0 + (x1 - x0) * 0.7, top + 0.16 * height * k)
        draw.line([(x0, height * k), fork], fill=stem, width=2 * k)
        for ray in range(5):
            tip = (x1 + (ray - 2) * 0.055 * width * k, top + abs(ray - 2) * 0.012 * height * k)
            draw.line([fork, tip], fill=stem, width=k + 1)
            for _ in range(26):
                dx, dy = rng.normal(0, 0.020 * width * k), rng.normal(0, 0.007 * height * k)
                r = rng.uniform(1.0, 2.0) * k
                white = tuple(int(v) for v in rng.uniform(200, 238) * np.array((1.0, 1.0, 0.93))) + (255,)
                draw.ellipse([tip[0] + dx - r, tip[1] + dy - r, tip[0] + dx + r, tip[1] + dy + r], fill=white)
    for _ in range(60):
        x, y = rng.uniform(0.15, 0.85) * width * k, rng.uniform(0.62, 0.99) * height * k
        leaf = tuple(int(v) for v in rng.normal((82, 108, 48), 10)) + (255,)
        for _ in range(9):
            dx, dy = rng.normal(0, 0.05 * width * k), rng.normal(0, 0.022 * height * k)
            draw.line([(x, y), (x + dx, y + dy)], fill=leaf, width=2 * k)
    return image.resize((width, height), Image.LANCZOS)


def grass_tuft(rng, width, height, seed_heads):
    """Rough uncut grass with bleached blades and seed heads, over a clump of the bundled grass photograph."""
    k = 3
    image = Image.new("RGBA", (width * k, height * k))
    draw = ImageDraw.Draw(image)
    blades = []
    for _ in range(520):
        # A tussock: a narrow foot whose outer blades arch away from the middle.
        x = rng.normal(0.5, 0.095)
        bend = (rng.normal(0, 0.10) + 1.5 * (x - 0.5)) * width * k
        x *= width * k
        tall = rng.uniform(0.35, 0.92) * height * k * (1.0 - 0.45 * min(1.0, abs(bend) / (0.4 * width * k)))
        blades.append((tall, x, bend, rng.uniform(2.0, 4.6) * k * 0.7))
    for tall, x, bend, thick in sorted(blades, reverse=True):
        dry = rng.random() < 0.24
        low = np.array((66, 78, 34) if not dry else (120, 108, 66), float) * rng.uniform(0.8, 1.1)
        high = np.array((122, 144, 66) if not dry else (172, 160, 104), float) * rng.uniform(0.85, 1.1)
        previous = None
        for step in range(9):
            t = step / 8
            point = (x + bend * t * t, height * k - tall * t)
            if previous:
                colour = tuple(int(v) for v in low + (high - low) * t) + (255,)
                draw.line([previous, point], fill=colour, width=max(1, round(thick * (1 - 0.75 * t))))
            previous = point
        if rng.random() < seed_heads:
            for _ in range(16):
                dx, dy = rng.normal(0, 0.008) * width * k, rng.uniform(-0.01, 0.085) * height * k
                draw.line([(previous[0] + dx, previous[1] + dy), (previous[0] + dx * 2.2, previous[1] + dy - 5 * k)],
                          fill=(176, 158, 104, 255), width=k)
    return image.resize((width, height), Image.LANCZOS)


def meadow_grass(rng, width, height, ripe, tussock):
    """Grass before the hay cut, with buttercups and daisies in the fresh kind and brown seed heads in the ripe one: a
    strip that tiles along its length, or one tussock whose outer blades arch away from a narrow foot."""
    k = 2
    image = Image.new("RGBA", (width * k, height * k))
    draw = ImageDraw.Draw(image)
    wave = lambda x, a, b: math.sin(math.tau * (a * x + b)) # whole turns, so the strip tiles
    plants = []
    for _ in range(620 if tussock else 2600):
        x = float(rng.normal(0.5, 0.105)) if tussock else rng.uniform(0, 1)
        stand = 0.80 if tussock else 0.64 + 0.09 * wave(x, 1, 0.1) + 0.09 * wave(x, 3, 0.6) + 0.07 * wave(x, 5, 0.3)
        kind = rng.choice(["blade", "seed", "flower"], p=[0.86, 0.12, 0.02] if ripe else [0.93, 0.03, 0.04])
        tall = stand * {"blade": rng.uniform(0.25, 0.85), "seed": rng.uniform(0.85, 1.15), "flower": rng.uniform(0.7, 1.0)}[kind]
        bend = rng.normal(0, 26) * k
        if tussock:
            bend += 1.25 * (x - 0.5) * width * k
            tall *= 1.0 - 0.45 * min(1.0, abs(bend) / (0.45 * width * k))
        plants.append((min(tall, 0.97) * height * k, x * width * k, bend, kind))
    for tall, x, bend, kind in sorted(plants, key=lambda plant: -plant[0]):
        dry = rng.random() < (0.45 if ripe else 0.16)
        low = np.array((74, 78, 38) if dry else (56, 74, 28), float) * rng.uniform(0.85, 1.1)
        high = np.array((166, 150, 96) if dry else (112, 134, 58), float) * rng.uniform(0.85, 1.12)
        line = [(x + bend * (t / 7) ** 2, height * k - tall * t / 7) for t in range(8)]
        thick, taper = (rng.uniform(1.6, 3.2) * k, 0.7) if kind == "blade" else (1.7 * k, 0.15)
        flower = (np.array((214, 182, 40)) if rng.random() < 0.6 else np.array((226, 226, 214))) if not ripe else \
            (np.array((122, 58, 44)) if rng.random() < 0.6 else np.array((138, 84, 134)))
        for shift in (0,) if tussock else (-width * k, 0, width * k):
            if not -40 * k < x + shift < (width + 40) * k:
                continue
            for t in range(7):
                colour = tuple(int(v) for v in low + (high - low) * t / 7) + (255,)
                draw.line([(line[t][0] + shift, line[t][1]), (line[t + 1][0] + shift, line[t + 1][1])], fill=colour,
                          width=max(1, round(thick * (1 - taper * t / 7))))
            tip = (line[7][0] + shift, line[7][1])
            if kind == "seed":
                draw.ellipse([tip[0] - 1.9 * k, tip[1] - 3 * k, tip[0] + 1.9 * k, tip[1] + 14 * k], fill=(158, 134, 88, 255))
            elif kind == "flower":
                r = rng.uniform(3.0, 4.6) * k
                draw.ellipse([tip[0] - r, tip[1] - r * 0.7, tip[0] + r, tip[1] + r * 0.7], fill=(*(int(v) for v in flower), 255))
    return image.resize((width, height), Image.LANCZOS)


def meadow(rng):
    """Two rows, fresh above and ripe below: a strip of 2 m and two tussocks of 1 m (app/render/property/meadow.gd)."""
    sheet = Image.new("RGBA", (2048, 512))
    for row, ripe in enumerate((False, True)):
        for x, width in ((0, 1024), (1024, 512), (1536, 512)):
            sheet.paste(bleed(meadow_grass(rng, width, 256, ripe, x > 0)), (x, 256 * row))
    return sheet


def hedge_top(rng, parts, width, height, ragged):
    """A tileable strip of hedge crown: solid below, shoots above."""
    strip = Image.new("RGBA", (width, height))
    for layer in range(150):
        t = layer / 149
        name = rng.choice(["ilex_a", "ilex_b", "prunus_a", "prunus_b"], p=[0.38, 0.37, 0.13, 0.12])
        size = rng.uniform(0.42, 0.66) * height * (1.35 if ragged and rng.random() < 0.3 else 1.0)
        spray = fit(parts[name], int(size), int(size)).rotate(rng.normal(0, 26), expand=True, resample=Image.BICUBIC)
        lift = (0.55 if ragged else 0.74) + rng.exponential(0.08 if not ragged else 0.10)
        x, y = int(rng.uniform(0, width)), int(height * (lift + 0.5 * (1 - t) * 0.5) - spray.height * 0.5)
        y = max(y, 2)
        shade = tone(spray, (0.55 + 0.5 * t,) * 3)
        for shift in (-width, 0, width):
            strip.alpha_composite(shade, (x + shift, y)) if 0 <= x + shift <= width - spray.width else paste(strip, shade, x + shift, y)
    return strip


def paste(canvas, image, x, y):
    x0, y0, x1, y1 = max(0, x), max(0, y), min(canvas.width, x + image.width), min(canvas.height, y + image.height)
    if x1 > x0 and y1 > y0:
        canvas.alpha_composite(image.crop((x0 - x, y0 - y, x1 - x, y1 - y)), (x0, y0))


def bleed(rgba):
    """Extend leaf colours into the transparent pixels, so that filtering never pulls in a dark edge."""
    array = np.asarray(rgba).copy()
    solid = array[..., 3] > 100
    index = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    array[..., :3] = array[..., :3][index[0], index[1]]
    return Image.fromarray(array)


def atlas(rng, parts):
    sheet = Image.new("RGBA", (2048, 1024))
    drawn = dict(parts)
    for name, (x, y, w, h) in CELLS.items():
        inner_w, inner_h = w - 2 * GUTTER, h - 2 * GUTTER
        if name == "parsley":
            image = parsley(rng, inner_w, inner_h)
        elif name.startswith("grass"):
            image = grass_tuft(rng, inner_w, inner_h, 0.10 if name == "grass_a" else 0.28)
        elif name.startswith("top"):
            # The strips tile along x: no side gutter, solid pixels run out of the bottom.
            image = hedge_top(rng, parts, w, inner_h, name == "top_free")
            cell = Image.new("RGBA", (w, h))
            cell.alpha_composite(image, (0, GUTTER))
            cell.alpha_composite(image.crop((0, inner_h - GUTTER, w, inner_h)), (0, h - GUTTER))
            sheet.paste(bleed(cell), (x, y))
            continue
        else:
            image = fit(drawn[name], inner_w, inner_h)
        cell = Image.new("RGBA", (w, h))
        cell.alpha_composite(image, ((w - image.width) // 2, h - GUTTER - image.height))
        sheet.paste(bleed(cell), (x, y))
    return sheet


def wall(rng, parts):
    """Dense hedge face: sprays pile up from dark inner twigs to lit outer leaves, wrapping on both axes."""
    n = WALL_PX
    colour = np.zeros((n, n, 3), np.float32) + np.array((30, 32, 18), np.float32)
    depth = np.zeros((n, n), np.float32)
    count = 520
    for layer in range(count):
        t = layer / (count - 1)
        name = rng.choice(["ilex_a", "ilex_b", "prunus_a", "prunus_b"], p=[0.39, 0.39, 0.11, 0.11])
        size = int(rng.uniform(0.34, 0.62) * n / WALL_M)
        spray = fit(parts[name], size, size).rotate(rng.normal(0, 48), expand=True, resample=Image.BICUBIC)
        rgba = np.asarray(spray).astype(np.float32)
        h, w = rgba.shape[:2]
        rows, cols = (np.arange(h) + int(rng.uniform(0, n))) % n, (np.arange(w) + int(rng.uniform(0, n))) % n
        cover = rgba[..., 3:4] / 255
        # A spray hangs out of the face at its tip and sinks into it at its stem.
        out = 0.35 + 0.65 * t + 0.10 * (1 - np.arange(h)[:, None] / h)
        shade = (0.42 + 0.58 * t ** 0.8) * rng.normal(1.0, 0.07) * (1.06 - 0.22 * np.arange(h)[:, None, None] / h)
        at = np.ix_(rows, cols)
        colour[at] = colour[at] * (1 - cover) + rgba[..., :3] * shade * cover
        depth[at] = depth[at] * (1 - cover[..., 0]) + out * cover[..., 0]
    blurred = ndimage.gaussian_filter(depth, 9, mode="wrap")
    openness = np.clip(0.62 + 1.5 * (depth - blurred) + 0.5 * (blurred - blurred.mean()), 0.12, 1)
    mean = colour.reshape(-1, 3).mean(0)
    colour *= np.array((88, 106, 54), np.float32) / mean
    image = np.dstack([colour, openness * 255]).clip(0, 255).astype(np.uint8)
    leaf = colour @ np.array([0.3, 0.6, 0.1], np.float32) / 255
    relief = ndimage.gaussian_filter(depth, 2.2, mode="wrap") * 9 + ndimage.gaussian_filter(leaf, 1.2, mode="wrap") * 5
    relief = relief.reshape(n // 2, 2, n // 2, 2).mean((1, 3))
    dx = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) * 0.5
    dy = (np.roll(relief, -1, 0) - np.roll(relief, 1, 0)) * 0.5
    normal = np.dstack([-dx, dy, np.ones_like(dx)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    return Image.fromarray(image), Image.fromarray(((normal * 0.5 + 0.5) * 255).round().astype(np.uint8))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=pathlib.Path, default=ROOT / "app/assets/scenery/property")
    out = parser.parse_args().out
    parts = sources()
    small = {name: fit(image, 700, 700) for name, image in parts.items()}
    with concurrent.futures.ProcessPoolExecutor(3) as pool:
        sheet = pool.submit(atlas, np.random.default_rng(26), small)
        face = pool.submit(wall, np.random.default_rng(27), small)
        grass = pool.submit(meadow, np.random.default_rng(28))
        sheet.result().save(out / "sprays.png")
        grass.result().save(out / "meadow.png")
        for image, name in zip(face.result(), ("hedge_wall.png", "hedge_wall_n.png")):
            image.save(out / name)


if __name__ == "__main__":
    main()
