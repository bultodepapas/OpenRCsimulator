"""Build the P-51D markings: one distance-field atlas of codes, serials and stencils for every finish.

Codes and serials are our own chamfered block letters, drawn on a 3 by 5 grid after the 45-degree lettering in the photographs
named in app/assets/vehicle-paints/SOURCE.txt. Stencils are set in the bundled Noto Sans CJK. Each pixel holds the distance to
the nearest edge, so p51d_skin.gdshaderinc draws sharp edges at any range. The cells go to a shader include beside the atlas.

    .tools/visual-venv/bin/python tools/skins/build_p51_markings.py [--check]
"""
import argparse
import io
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

APP = Path(__file__).resolve().parents[2] / "app"
FOLDER = APP / "assets/aircraft/p51d-mustang-120"
ATLAS, CELLS = FOLDER / "markings.png", FOLDER / "markings.gdshaderinc"
FONT = APP / "assets/fonts/NotoSansCJKjp-Regular.otf"
WIDTH, HEIGHT = 1024, 512
SPREAD = 8  # pixels of distance on each side of an edge
FINE = 4  # drawing scale

K = .8  # chamfer
RING = [(K, 0), (3 - K, 0), (3, K), (3, 5 - K), (3 - K, 5), (K, 5), (0, 5 - K), (0, K), (K, 0)]
SIX = [[(K, 2.2), (3 - K, 2.2), (3, 2.2 + K), (3, 5 - K), (3 - K, 5), (K, 5), (0, 5 - K), (0, K), (K, 0), (3 - K, 0), (3, K), (3, 1.2)], [(0, 3), (K, 2.2)]]
GLYPHS = {
    "0": [RING], "O": [RING], "1": [[(1.5, 0), (1.5, 5)]],
    "2": [[(0, 1.3), (0, K), (K, 0), (3 - K, 0), (3, K), (3, 1.9), (0, 4.3), (0, 5), (3, 5)]],
    "3": [[(0, 1.2), (0, K), (K, 0), (3 - K, 0), (3, K), (3, 1.8), (2.3, 2.5), (3, 3.2), (3, 5 - K), (3 - K, 5), (K, 5), (0, 5 - K), (0, 3.8)], [(1.1, 2.5), (2.4, 2.5)]],
    "4": [[(2.2, 5), (2.2, 0), (0, 3.2), (0, 3.7), (3.2, 3.7)]],
    "5": [[(2.8, 0), (0, 0), (0, 2.1), (3 - K, 2.1), (3, 2.1 + K), (3, 5 - K), (3 - K, 5), (K, 5), (0, 5 - K), (0, 3.9)]],
    "6": SIX, "9": [[(3 - x, 5 - y) for x, y in line] for line in SIX],
    "7": [[(0, 0), (3, 0), (3, .8), (1.2, 5)]],
    "8": [[(K, 0), (3 - K, 0), (3, K), (3, 1.75), (2.25, 2.5), (.75, 2.5), (0, 1.75), (0, K), (K, 0)],
          [(.75, 2.5), (2.25, 2.5), (3, 3.25), (3, 5 - K), (3 - K, 5), (K, 5), (0, 5 - K), (0, 3.25), (.75, 2.5)]],
    "C": [[(3, 1.3), (3, K), (3 - K, 0), (K, 0), (0, K), (0, 5 - K), (K, 5), (3 - K, 5), (3, 5 - K), (3, 3.7)]],
    "E": [[(3, 0), (0, 0), (0, 5), (3, 5)], [(0, 2.5), (2.3, 2.5)]],
    "N": [[(0, 5), (0, 0), (3, 5), (3, 0)]],
    "P": [[(0, 5), (0, 0), (3 - K, 0), (3, K), (3, 2.1), (3 - K, 2.9), (0, 2.9)]],
    "R": [[(0, 5), (0, 0), (3 - K, 0), (3, K), (3, 2.0), (3 - K, 2.8), (0, 2.8)], [(1.3, 2.8), (3, 5)]],
    "S": [[(3, 1.2), (3, K), (3 - K, 0), (K, 0), (0, K), (0, 1.7), (K, 2.5), (3 - K, 2.5), (3, 3.3), (3, 5 - K), (3 - K, 5), (K, 5), (0, 5 - K), (0, 3.8)]],
}
# Name, text, height in pixels, stroke in grid units.
BLOCKS = [("E2", "E2", 124, 1.02), ("S", "S", 124, 1.02), ("N51", "51", 124, 1.02), ("N24", "24", 124, 1.02), ("N120", "120", 124, 1.15),
          ("SERIAL_FACTORY", "413256", 56, .72), ("SERIAL_E2S", "413926", 56, .72), ("SERIAL_IWO", "463719", 56, .72), ("SERIAL_TAIL", "415317", 56, .72),
          ("OPENRC", "OPENRC", 72, 1.0)]
STENCILS = [("NO_STEP", ["NO STEP"], 22), ("DATA", ["U.S. ARMY P-51D", "AIR FORCES", "CREW WEIGHT 200 LBS", "SERVICE THIS AIRPLANE WITH", "GRADE 100/130 FUEL"], 13),
            ("FUEL", ["FUEL 100/130 OCT", "CAP. 92 U.S. GAL"], 13), ("LIFT", ["LIFT HERE"], 15), ("HOIST", ["HOIST"], 15)]


def stroke(draw, line, width, to):
    """Mitred stroke with square ends."""
    p = np.array(line, float)
    closed = np.allclose(p[0], p[-1])
    if closed:
        p = p[:-1]
    n = len(p)
    unit = lambda v: v / np.linalg.norm(v)
    sides = ([], [])
    for i in range(n):
        a = unit(p[i] - p[i - 1]) if closed or i else unit(p[1] - p[0])
        b = unit(p[(i + 1) % n] - p[i]) if closed or i < n - 1 else a
        na, nb = np.array([-a[1], a[0]]), np.array([-b[1], b[0]])
        m = (na + nb) / (1 + na @ nb)
        for k, side in enumerate(sides):
            side.append(p[i] + m * width / 2 * (1 - 2 * k))
    if closed:  # one quadrilateral a segment, so the middle stays open
        for i in range(n):
            j = (i + 1) % n
            draw.polygon([tuple(to(q)) for q in (sides[0][i], sides[0][j], sides[1][j], sides[1][i])], fill=255)
    else:
        for i in range(n - 1):
            draw.polygon([tuple(to(q)) for q in (sides[0][i], sides[0][i + 1], sides[1][i + 1], sides[1][i])], fill=255)


def block(text, height, weight):
    unit = height * FINE / (5 + weight)
    widths = [weight if c == "1" else 3 + weight + (.2 if c == "4" else 0) for c in text]
    gap = .62
    total = sum(widths) + gap * (len(text) - 1)
    image = Image.new("L", (round(total * unit), height * FINE))
    draw = ImageDraw.Draw(image)
    x = 0
    for c, w in zip(text, widths):
        off = x + weight / 2 - (1.5 if c == "1" else 0)
        for line in GLYPHS[c]:
            stroke(draw, line, weight, lambda q: ((q[0] + off) * unit, (q[1] + weight / 2) * unit))
        x += w + gap
    return image


def stencil(lines, size):
    font = ImageFont.truetype(str(FONT), size * FINE, layout_engine=ImageFont.Layout.BASIC)
    boxes = [font.getbbox(t) for t in lines]
    step = round(size * FINE * 1.18)
    top = font.getbbox("H")[1]
    cap = font.getbbox("H")[3] - top
    image = Image.new("L", (max(b[2] for b in boxes), step * (len(lines) - 1) + cap + FINE * 3))
    draw = ImageDraw.Draw(image)
    for i, t in enumerate(lines):
        draw.text((0, i * step - top + FINE), t, font=font, fill=255, stroke_width=FINE // 3)
    return image


def distance(mask):
    """Signed distance in fine pixels from a boolean image, exact within the spread."""
    r = SPREAD * FINE + 2
    out = []
    for m in (mask, ~mask):  # distance to the nearest pixel that is not in m
        far = 4.0 * r * r
        a = np.where(m, far, 0).astype(np.float32)
        for axis in (0, 1):
            best = a.copy()
            pad = np.pad(a, [(r, r) if k == axis else (0, 0) for k in (0, 1)], constant_values=far)
            size = a.shape[axis]
            for d in range(-r, r + 1):
                part = pad[r + d:r + d + size] if axis == 0 else pad[:, r + d:r + d + size]
                np.minimum(best, part + d * d, out=best)
            a = best
        out.append(np.sqrt(a))
    return np.where(mask, out[0] - .5, .5 - out[1])


def artwork():
    marks = [(n, block(t, h, w)) for n, t, h, w in BLOCKS] + [(n, stencil(t, h)) for n, t, h in STENCILS]
    sheet = np.zeros((HEIGHT * FINE, WIDTH * FINE), np.uint8)
    cells, x, y, row = [], 0, 0, 0
    for name, image in sorted(marks, key=lambda m: -m[1].height):
        w, h = -(-image.width // FINE), -(-image.height // FINE)
        if x + w + 2 * SPREAD > WIDTH:
            x, y, row = 0, y + row, 0
        assert y + h + 2 * SPREAD <= HEIGHT, "The atlas is full"
        px, py = (x + SPREAD) * FINE, (y + SPREAD) * FINE
        sheet[py:py + image.height, px:px + image.width] = np.asarray(image)
        cells.append((name, x + SPREAD, y + SPREAD, image.width / FINE, image.height / FINE))
        x, row = x + w + 2 * SPREAD, max(row, h + 2 * SPREAD)
    d = distance(sheet >= 128).reshape(HEIGHT, FINE, WIDTH, FINE).mean((1, 3)) / FINE
    atlas = Image.fromarray(np.clip(np.round(127.5 + d * 127.5 / SPREAD), 0, 255).astype(np.uint8), "L")
    text = ["// Generated by tools/skins/build_p51_markings.py; do not edit. Left, top, width and height of each mark in atlas pixels.",
            f"const vec2 MARKS_SIZE = vec2({WIDTH}.0, {HEIGHT}.0);", f"const float MARKS_SPREAD = {SPREAD}.0;"]
    text += [f"const vec4 MARK_{n} = vec4({a}.0, {b}.0, {w:.2f}, {h:.2f});" for n, a, b, w, h in sorted(cells)]
    return atlas, "\n".join(text) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="compare the stored atlas and cells with a new build")
    args = parser.parse_args()
    atlas, cells = artwork()
    data = io.BytesIO()
    atlas.save(data, format="PNG", optimize=True)
    if args.check:
        if ATLAS.read_bytes() != data.getvalue() or CELLS.read_text(encoding="utf-8") != cells:
            raise SystemExit("The P-51D markings are stale: run tools/skins/build_p51_markings.py")
    else:
        ATLAS.write_bytes(data.getvalue())
        CELLS.write_text(cells, encoding="utf-8")
    print(f"P-51D markings: {ATLAS.name}, {len(cells.splitlines()) - 3} marks ({'verified' if args.check else 'built'})")


if __name__ == "__main__":
    main()
