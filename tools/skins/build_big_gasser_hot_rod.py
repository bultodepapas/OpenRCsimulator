"""Build the Hot Rod's true-fire atlas with the pinned visual venv.

The flame engine and its settings come from the owner's Extra 300 v19 sources
(ex_llamas.py and ex_skin_hotrod.py). They painted each part from plan
coordinates; this file paints the same fire into cells that hot_rod.gdshader
reads from rest-space position, because the delivered model repacked the UVs.
Everything is drawn on black and added as light, so the atlas needs no alpha.
"""
import argparse
import io
import math
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "app/assets/vehicle-paints/big-gasser-123/hot_rod.png"
FONT = ROOT / "tools/trailer/assets/fonts/BarlowCondensed-SemiBold.ttf"
SIZE = 2048
GUTTER = 8
BONE, PIN = (242, 239, 226), (219, 23, 10)
RAMP_AT = np.array([0.0, 0.12, 0.30, 0.48, 0.64, 0.80, 0.92, 1.0])
RAMP = np.array([[0.0, 0.0, 0.0], [0.22, 0.01, 0.0], [0.62, 0.04, 0.0], [0.93, 0.18, 0.0], [1.0, 0.40, 0.02],
                 [1.0, 0.64, 0.10], [1.0, 0.86, 0.38], [1.0, 0.97, 0.82]])


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Perlin:
    def __init__(self, seed):
        rng = np.random.default_rng(seed)
        order = rng.permutation(256)
        self.order = np.r_[order, order]
        angle = rng.uniform(0, 2 * np.pi, 256)
        self.gradient = np.c_[np.cos(angle), np.sin(angle)]

    def __call__(self, x, y):
        xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
        xf, yf = x - xi, y - yi
        xi, yi = xi & 255, yi & 255

        def fade(t):
            return t * t * t * (t * (t * 6 - 15) + 10)

        def corner(ix, iy, dx, dy):
            g = self.gradient[self.order[self.order[ix] + iy]]
            return g[:, 0] * dx + g[:, 1] * dy

        u, v = fade(xf), fade(yf)
        low = corner(xi, yi, xf, yf)
        low = low + u * (corner(xi + 1, yi, xf - 1, yf) - low)
        high = corner(xi, yi + 1, xf, yf - 1)
        high = high + u * (corner(xi + 1, yi + 1, xf - 1, yf - 1) - high)
        return (low + v * (high - low)) * 1.414


def fbm(noise, x, y, octaves=4):
    total, gain, scale = 0.0, 0.5, 1.0
    for k in range(octaves):
        total = total + gain * noise(x * scale + 17.3 * k, y * scale - 9.1 * k)
        gain, scale = gain * 0.5, scale * 2.03
    return total


class Fire:
    """Airbrushed fire: four layers of curling tongues from dark red to a white core, plus fine filaments."""

    def __init__(self, seed, w0, w1, length, scale, drift, mirror=None, heat=1.0, threads=0.55):
        self.scale, self.mirror, self.threads = scale, mirror, threads
        self.noise = [Perlin(seed + i) for i in range(6)]

        def tongues(key, spacing, reach, sigma, sway, uneven, jitter=0.35):
            rng = np.random.default_rng(seed + key)
            count = max(int(round((w1 - w0) / (spacing * scale))), 1)
            out = []
            for k in range(count + 1):
                centre = w0 + (k + rng.uniform(-jitter, jitter)) * (w1 - w0) / count
                span = length(centre) * reach * ((1 - uneven) + uneven * (1.0 if k % 2 == 0 else rng.uniform(0.25, 0.6))) \
                    * rng.uniform(0.85, 1.08)
                out.append((centre, span, sigma * scale * rng.uniform(0.75, 1.2),
                            sway * scale * rng.uniform(0.6, 1.3) * rng.choice([-1, 1]), rng.uniform(0, 6.28),
                            rng.uniform(2.2, 4.2), drift, rng.uniform(0.8, 1.0)))
            return out

        self.layers = [(tongues(11, 36, 1.04, 10.5, 24, 0.35), 0.80 * heat, 0.45),
                       (tongues(23, 28, 0.84, 7.0, 18, 0.45), 1.02 * heat, 0.50),
                       (tongues(37, 23, 0.60, 4.3, 12, 0.50), 1.30 * heat, 0.58),
                       (tongues(51, 18, 0.34, 2.5, 7, 0.55), 1.55 * heat, 0.70)]
        self.filaments = tongues(71, 15, 1.10, 1.3, 20, 0.6, 0.5)

    def field(self, u, w, tongues):
        glow, along, best = np.zeros_like(u), np.ones_like(u), np.zeros_like(u)
        for centre, span, sigma, sway, phase, waves, drift, gain in tongues:
            t = np.clip(u / span, 0.0, 1.3)
            path = centre + drift * u + sway * t ** 1.4 * np.sin(phase + waves * t) \
                + 0.9 * sway * np.clip(t - 0.65, 0, None) ** 2 * np.sign(sway)
            body = sigma * (0.55 + 0.45 * smooth(0.0, 0.28, t)) * np.clip(1 - t, 0, 1) ** 0.95 + 0.2
            offset = w - path
            if self.mirror is not None:
                offset = np.minimum(np.abs(offset), np.abs(w + path - 2 * self.mirror))
            part = gain * np.exp(-(offset / body) ** 2) * smooth(0.0, 2.5, u) * (1 - smooth(0.82, 1.0, t))
            glow = 1 - (1 - glow) * (1 - part)
            along = np.where(part > best, t, along)
            best = np.maximum(best, part)
        return glow, along

    def colour(self, u, w):
        def ramp(heat):
            return np.stack([np.interp(np.clip(heat, 0, 1), RAMP_AT, RAMP[:, i]) for i in range(3)], 1)

        e, n = self.scale, self.noise
        uw = u + 5.0 * e * fbm(n[0], u / (38 * e), w / (19 * e))
        ww = w + (2.0 * e + 0.11 * np.maximum(u, 0)) * fbm(n[1], u / (62 * e) + 7.0, w / (30 * e) - 3.0)
        streak = 1 - np.abs(n[2](uw / (30 * e), ww / (3.2 * e)))
        fine = 1 - np.abs(n[3](uw / (14 * e) + 3.3, ww / (1.7 * e)))
        mottle = 0.5 + 0.5 * fbm(n[4], uw / (11 * e), ww / (6 * e), 3)
        out = np.zeros(u.shape + (3,))
        for tongues, gain, cooling in self.layers:
            glow, t = self.field(uw, ww, tongues)
            light = glow * (0.50 + 0.30 * streak ** 2 + 0.20 * fine ** 3) * (0.75 + 0.5 * mottle)
            out = 1 - (1 - out) * (1 - ramp(light * gain * (1 - cooling * np.clip(t, 0, 1) ** 0.9)))
        glow, t = self.field(uw + 3 * e * n[5](uw / (9 * e), ww / (2 * e)), ww, self.filaments)
        out = 1 - (1 - out) * (1 - ramp(glow * (0.4 + 0.6 * fine ** 4) * self.threads * (1 - 0.6 * np.clip(t, 0, 1))))
        return np.clip(out, 0, 1)


# Plan stations of the fuselage and cowl: half width, crown and keel in millimetres.
HALF_GIRTH = 165.0
STATION = np.array([400., 480, 560, 640, 720, 790, 830, 848, 858, 867])
WIDTH = np.array([33.2, 42.3, 47.1, 51.9, 56.8, 61.3, 61.4, 60.9, 57.8, 46.5])
CROWN = np.array([68., 26, 22, 26, 31.8, 32, 29.2, 25.4, 22.3, 18.6])
KEEL = np.array([-47.2, -54.7, -62, -69.4, -73.1, -68.4, -58, -46.8, -37.9, -28.3])


def girth(station, turn):
    """Arc length from the crown for a direction around the section (0 up, 1 down), so tongues keep their width."""
    angle = np.linspace(0, math.pi, 181)
    table = []
    for width, crown, keel in zip(WIDTH, CROWN, KEEL):
        s, c = np.sin(angle), np.cos(angle)
        r = (np.abs(s / width) ** 3 + np.abs(c / (0.5 * (crown - keel))) ** 3) ** (-1 / 3)
        arc = np.r_[0, np.cumsum(np.hypot(np.diff(r * s), np.diff(r * c)))]
        table.append(arc / arc[-1])
    table = np.array(table)
    i = np.clip(np.searchsorted(STATION, station) - 1, 0, len(STATION) - 2)
    a = np.clip((station - STATION[i]) / (STATION[i + 1] - STATION[i]), 0, 1)
    g = np.clip(turn * 180, 0, 179.999)
    j = g.astype(int)
    b = g - j
    return HALF_GIRTH * ((table[i, j] * (1 - b) + table[i, j + 1] * b) * (1 - a)
                         + (table[i + 1, j] * (1 - b) + table[i + 1, j + 1] * b) * a)


# name: cell x, y, width, height; downstream and crosswise ranges in millimetres. Mirrored in hot_rod.gdshader.
CELLS = {
    "body": ((0, 0, 2048, 800), (0, 400), (0, 1)),
    "wing_top": ((0, 808, 1440, 560), (0, 183), (42, 512)),
    "wing_under": ((0, 1376, 1440, 400), (0, 130), (42, 512)),
    "tail_top": ((1448, 808, 600, 230), (0, 80), (2, 212)),
    "tail_under": ((1448, 1046, 600, 200), (0, 70), (2, 212)),
    "fin": ((1448, 1254, 400, 400), (0, 118), (24, 142)),
    "pant": ((1448, 1662, 600, 220), (0, 120), (0, 1)),
}


def fire(name):
    if name == "body":
        return Fire(301, 3.0, 0.97 * HALF_GIRTH,
                    lambda w: 150 + 190 * np.exp(-((w / HALF_GIRTH - 0.47) / 0.22) ** 2) + 40 * (w / HALF_GIRTH),
                    1.0, -0.03, 0.0, 1.15)
    if name == "wing_top":
        return Fire(401, 56.0, 498.0, lambda w: 164 - 0.19 * (w - 56), 1.15, 0.12, None, 1.1, 0.35)
    if name == "wing_under":
        return Fire(451, 60.0, 500.0, lambda w: 110 - 0.07 * (w - 60), 0.95, 0.05, None, 1.05, 0.35)
    if name == "tail_top":
        return Fire(501, 8.0, 196.0, lambda w: 68 - 0.14 * w, 0.75, 0.10, None, 1.1, 0.3)
    if name == "tail_under":
        return Fire(531, 8.0, 196.0, lambda w: 58 - 0.12 * w, 0.75, 0.06, None, 1.1, 0.3)
    if name == "fin":
        return Fire(601, 30.0, 132.0, lambda w: 96 - 0.22 * (w - 30), 0.9, 0.28, None, 1.1, 0.35)
    return Fire(701, 2.0, 15.0 * math.pi * 0.96, lambda w: 92 + 12 * math.sin(w / 9.0), 0.62, -0.04, 0.0, 1.1, 0.35)


def paint(name):
    (_, _, width, height), (u0, u1), (w0, w1) = CELLS[name]
    down, across = (np.arange(height) + 0.5) / height, (np.arange(width) + 0.5) / width
    if name in ("body", "pant"):  # air flows along the cell
        u, w = np.meshgrid(u0 + across * (u1 - u0), w0 + down * (w1 - w0))
        w = girth(866.7 - u, w) if name == "body" else w * 15.0 * math.pi
    else:  # the leading edge runs along the top of the cell
        w, u = np.meshgrid(w0 + across * (w1 - w0), u0 + down * (u1 - u0))
    u, w = u.ravel(), w.ravel()
    engine = fire(name)
    rgb = np.concatenate([engine.colour(u[i:i + 200000], w[i:i + 200000]) for i in range(0, len(u), 200000)])
    return (rgb.reshape(height, width, 3) * 255 + 0.5).astype(np.uint8)


def lettering(atlas):
    s = 4

    def word(text, w, h, lean, weight):
        font = ImageFont.truetype(str(FONT), 210 * 2)
        box = font.getbbox(text, stroke_width=weight)
        mask = Image.new("L", (box[2] - box[0], box[3] - box[1]))
        ImageDraw.Draw(mask).text((-box[0], -box[1]), text, font=font, fill=255, stroke_width=weight)
        mask = mask.resize(((w - lean) * s, h * s), Image.Resampling.LANCZOS)
        return mask.transform((w * s, h * s), Image.Transform.AFFINE, (1, lean / h, -lean * s, 0, 1, 0),
                              Image.Resampling.BICUBIC)

    # Registration in sign-painter italics with an offset red shadow.
    plate = Image.new("RGB", (900 * s, 160 * s))
    mask = word("HK-300E", 860, 136, 30, 14)
    plate.paste(PIN, (22 * s, 18 * s), mask)
    plate.paste((0, 0, 0), (13 * s, 9 * s), mask)
    plate.paste(BONE, (10 * s, 6 * s), mask)
    atlas.paste(plate.resize((900, 160), Image.Resampling.LANCZOS), (0, 1784))

    # Drag-strip number: the gasser class wore a white disc on the door.
    disc = Image.new("RGB", (256 * s, 256 * s))
    draw = ImageDraw.Draw(disc)
    draw.ellipse((4 * s, 4 * s, 252 * s, 252 * s), fill=PIN)
    draw.ellipse((13 * s, 13 * s, 243 * s, 243 * s), fill=(6, 6, 7))
    draw.ellipse((18 * s, 18 * s, 238 * s, 238 * s), fill=BONE)
    disc.paste((8, 8, 9), (38 * s, 66 * s), word("123", 178, 116, 14, 16))
    atlas.paste(disc.resize((256, 256), Image.Resampling.LANCZOS), (908, 1784))


def artwork():
    atlas = Image.new("RGB", (SIZE, SIZE))
    boxes = [cell for cell, _, _ in CELLS.values()] + [(0, 1784, 900, 160), (908, 1784, 256, 256)]
    for i, (x, y, w, h) in enumerate(boxes):
        for a, b, c, d in boxes[:i]:
            if x < a + c and a < x + w and y < b + d and b < y + h:
                raise ValueError("Atlas cells overlap")
    with ProcessPoolExecutor(3) as pool:
        for name, cell in zip(CELLS, pool.map(paint, CELLS)):
            x, y, width, height = CELLS[name][0]
            padded = Image.fromarray(np.pad(cell, ((0, GUTTER), (0, GUTTER), (0, 0)), "edge"))
            atlas.paste(padded, (x, y))
    lettering(atlas)
    return atlas


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare the delivered atlas with a fresh build")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    atlas = artwork()
    if args.check:
        delivered = np.asarray(Image.open(args.output).convert("RGB"), np.int16)
        if delivered.shape != (SIZE, SIZE, 3) or np.abs(delivered - np.asarray(atlas, np.int16)).max() > 2:
            raise SystemExit(f"Stale atlas: {args.output}")
        return
    data = io.BytesIO()
    atlas.save(data, "PNG", optimize=True)
    args.output.write_bytes(data.getvalue())


if __name__ == "__main__":
    main()
