"""Draw the original Minuet enamel, fabric and dial artwork. Use the visual venv."""

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

parser = argparse.ArgumentParser()
parser.add_argument("out", type=Path)
parser.add_argument(
    "--fonts", type=Path, default=Path("/usr/share/fonts/truetype/ibm-plex")
)
args = parser.parse_args()
args.out.mkdir(exist_ok=True, parents=True)
cream, gold, red, teal, ink = "#fff1cd", "#f4ac38", "#e84319", "#006466", "#06303b"


def label(d, x, y, words, size, col=cream, face="Sans-BoldItalic"):
    d.text(
        (x, y),
        words,
        font=ImageFont.truetype(str(args.fonts / f"IBMPlex{face}.ttf"), size),
        anchor="mm",
        fill=col,
    )


def crest(d, x, y, r):
    for frac, col in [(1, ink), (0.958, gold), (0.91, cream), (0.85, red)]:
        a = frac * r
        d.ellipse((x - a, y - a, x + a, y + a), fill=col)
    for sign in (-1, 1):
        d.polygon(
            [
                (x + r * sign * a, y + r * b)
                for a, b in [
                    (0, 0.08),
                    (0.37, -0.35),
                    (0.94, -0.47),
                    (0.45, -0.14),
                    (0, 0.52),
                ]
            ],
            cream,
        )
    d.polygon(
        [
            (x - r * 0.1, y + r * 0.04),
            (x, y - r * 0.22),
            (x + r * 0.1, y + r * 0.04),
            (x, y + r * 0.6),
        ],
        ink,
    )


def fabric(w, h, cells):
    x = np.arange(w, dtype="f")[None, :]
    y = np.arange(h, dtype="f")[:, None]
    rib = np.abs((x * cells / w + 0.5) % 1 - 0.5)
    panel = -26 * np.exp(-(((rib - 0.06) / 0.036) ** 2)) + 11 * np.cos(
        2 * math.pi * rib
    )
    phase = np.clip((y / h - 0.27) * 40, 0, 1)
    grain = 2 * np.sin(x * 2.4) * np.cos(y * 2.7) + 1.4 * np.sin(y * 0.5 + x * 0.13)
    tone = (panel - 18) * phase + grain
    a = np.array([255, 239, 202], dtype="f") + tone[:, :, None]
    im = Image.fromarray(a.clip(0, 255).astype("uint8"))
    d = ImageDraw.Draw(im)
    for u in (0.265, 0.28, 0.75):
        d.line((0, u * h, w, u * h), "#d2b27f", 2)
    for i in range(1, cells):
        s = i * w / cells
        d.line((s, h * 0.28, s, h * 0.97), "#f9e9c6", 5)
        for v in range(int(h * 0.30), int(h * 0.97), 15):
            d.line((s - 4, v, s + 4, v), "#dabd8d", 2)
    return im


def wing():
    atlas = Image.new("RGB", (4096, 3072), cream)
    for row in range(4):
        im = fabric(4096, 768, 35)
        d = ImageDraw.Draw(im)
        lower = row >= 2
        # Curves sweep back from the wing saddle and wrap around the tip.
        for shift, color in [(58, ink), (50, gold), (35, cream), (25, red), (0, teal)]:
            path = [
                (x, 28 + shift + 680 * math.exp(-x / 354) + 860 * (x / 4080) ** 10)
                for x in range(0, 4100, 4)
            ]
            d.polygon([(0, 0), (4096, 0)] + path[::-1], color)
        for a, b, c in [
            (0, 134, ink),
            (140, 169, red),
            (1282, 1310, teal),
            (1319, 1330, gold),
            (3306, 3341, ink),
            (3351, 3395, gold),
            (3402, 3456, red),
            (3625, 3800, red),
            (3800, 3817, gold),
            (3990, 4096, ink),
        ]:
            d.polygon([(a, 0), (b, 0), (b + 104, 768), (a + 104, 768)], c)
        if lower:
            for pos in (722, 1920, 2350):
                d.polygon(
                    [(pos, 0), (pos + 252, 0), (pos + 425, 768), (pos + 173, 768)], ink
                )
            d.rectangle((3004, 0, 3296, 768), red)
        else:
            # Compensate local chord/span texel density with a separate placard.
            mark = Image.new("RGBA", (980, 480))
            pen = ImageDraw.Draw(mark)
            if row == 0:
                crest(pen, 490, 240, 210)
            else:
                label(pen, 490, 207, "MX–42", 248, ink)
                label(
                    pen,
                    494,
                    362,
                    "S O A R I N G   /   E L E C T R I C",
                    35,
                    teal,
                    "Mono-Bold",
                )
            width = 810 if row == 0 else 930
            mark = mark.resize((width, 634), Image.Resampling.LANCZOS)
            im.paste(mark, (2300 - width // 2, 80), mark)
        if not lower:
            # Echo the gull break with a pair of tapered flashes along the trailing edge.
            for y, color in [(0, teal), (54, gold), (80, red)]:
                d.polygon(
                    [
                        (1405, 553 + y),
                        (1580, 682 + y),
                        (3160, 680 + y),
                        (1558, 646 + y),
                        (1405, 464 + y),
                    ],
                    color,
                )
        for x in (340, 1380, 2870):
            d.line((x, 170, x + 43, 170), ink, 5)
            d.line((x, 160, x, 180), ink, 4)
        atlas.paste(im, (0, row * 768))
    atlas.save(args.out / "Gull.jpg", quality=96, subsampling=0)


def tail():
    im = fabric(2048, 1024, 10)
    d = ImageDraw.Draw(im)
    for shift, color in [(120, ink), (105, gold), (78, cream), (58, red), (0, teal)]:
        d.polygon(
            [(0, 0), (2048, 0), (2048, 1024), (1900, 1024)]
            + [(x, 28 + shift + 1070 * (x / 1910) ** 7) for x in range(1900, -1, -4)],
            color,
        )
    for x, w, col in [
        (1290, 42, ink),
        (1360, 50, gold),
        (1435, 119, red),
        (1870, 180, red),
    ]:
        d.polygon([(x, 0), (x + w, 0), (x + w + 96, 1024), (x + 96, 1024)], col)
    im.save(args.out / "Stabilizer.jpg", quality=96, subsampling=0)
    im = Image.new("RGB", (1024, 1024), cream)
    d = ImageDraw.Draw(im)
    for level, color in [
        (510, ink),
        (490, gold),
        (452, cream),
        (421, red),
        (226, teal),
    ]:
        d.polygon([(0, 0), (1024, 0), (1024, level - 164), (0, level + 109)], color)
    crest(d, 799, 413, 117)
    d.line((0, 915, 1024, 827), ink, 20)
    d.line((0, 947, 1024, 859), gold, 10)
    # Both sides read upright, with the registration inside the moving rudder.
    atlas = Image.new("RGB", (1024, 2048), cream)
    for face in range(2):
        side = im.copy()
        plate = Image.new("RGBA", (226, 145))
        pen = ImageDraw.Draw(plate)
        label(pen, 113, 44, "42", 108, ink)
        pen.line((13, 101, 213, 101), red, 7)
        label(pen, 113, 125, "M I N U E T", 27, teal, "Mono-Bold")
        if face:
            plate = plate.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        side.paste(plate, (710, 566), plate)
        atlas.paste(side, (0, face * 1024))
    atlas.save(args.out / "Fin.png")


def dial():
    # Five individual faceplates in one strip, from port to starboard.
    atlas = Image.new("RGB", (2560, 512), ink)
    for n, (unit, step, reading, base) in enumerate(
        [
            ("KPH", 10, 223, 0),
            ("m x 100", 1, 168, 0),
            ("m/s", 1, 288, -5),
            ("V", 2, 343, 6),
            ("°C", 10, 193, 0),
        ]
    ):
        light = n in (1, 3)
        bg, fg = (cream, ink) if light else ("#10202a", cream)
        im = Image.new("RGB", (512, 512), bg)
        d = ImageDraw.Draw(im)
        for j in range(51):
            angle = math.radians(120 + 6 * j)
            c, s = math.cos(angle), math.sin(angle)

            def pt(r, c=c, s=s):
                return (256 + r * c, 256 + r * s)

            d.line([pt(166 if j % 5 == 0 else 189), pt(208)], fg, 5)
            if j % 5 == 0:
                label(d, *pt(139), str(base + step * j // 5), 32, fg, "Mono-Bold")
        d.arc((35, 35, 477, 477), 190, 305, teal if light else "#53c3a2", 9)
        if n != 1:
            d.arc((35, 35, 477, 477), 315, 358, red, 9)
        label(d, 256, 321, unit, 32, fg)
        label(d, 256, 403, "MX 42", 24, teal if light else gold, "Mono-Bold")
        angle = math.radians(reading)
        c, s = math.cos(angle), math.sin(angle)
        d.polygon(
            [
                (256 + u * c - v * s, 256 + u * s + v * c)
                for u, v in [(-52, 10), (0, 9), (193, 0), (0, -9), (-52, -10)]
            ],
            red if light else cream,
        )
        d.ellipse((238, 238, 274, 274), fill=gold, outline=ink, width=4)
        atlas.paste(im, (n * 512, 0))
    atlas.save(args.out / "Dial.png")


wing()
tail()
dial()


def fascia():
    # UVs follow the sheer line on each flank. Type reads from the observer's side.
    atlas = Image.new("RGB", (4096, 384), cream)
    for side in range(2):
        piece = Image.new("RGB", (4096, 192), cream)
        d = ImageDraw.Draw(piece)

        def station(s, side=side):
            a = (s - 219) * 4096 / (1744 - 219)
            return 4096 - a if side else a

        crest(d, station(304), 94, 61)
        label(d, station(430), 93, "Minuet", 114, ink)
        label(d, station(431), 155, "E  L  E  C  T  R  I  C", 19, teal, "Mono-Bold")
        label(d, station(697), 84, "OPENRC    /    MX 42 E", 32, ink, "Mono-Bold")
        label(d, station(697), 122, "4.2 M    •    GULL SERIES", 21, teal, "Mono-Bold")
        label(d, station(1110), 89, "MX–42", 117, teal)
        for i in range(3):
            a = station(840 + 14 * i)
            d.polygon(
                [(a, 45), (a + 25, 45), (a + 15, 143), (a - 10, 143)],
                (ink, red, gold)[i],
            )
        for s in (249, 570, 668, 734, 880, 981, 1220, 1460):
            x = station(s)
            for y in (17, 176):
                d.ellipse((x - 3, y - 3, x + 3, y + 3), fill="#b6a68a")
        atlas.paste(piece, (0, side * 192))
    atlas.save(args.out / "Fascia.png")
    x = np.arange(2048)[None, :] / 19
    y = np.arange(384)[:, None] / 19
    a, b = (x + y) * 0.71, (x - y) * 0.71
    warp = (np.floor(a) - np.floor(b)) % 4 < 2
    strand = np.where(warp, a, b)
    grain = 5 * np.sin(6 * np.pi * strand) + np.where(warp, 31, 12) * np.sin(
        np.pi * (strand % 1)
    )
    blade = Image.fromarray((grain[:, :, None] + [19, 25, 32]).astype("uint8"))
    d = ImageDraw.Draw(blade)
    label(d, 904, 185, "M  /  42", 91, cream)
    d.line((665, 246, 1135, 246), gold, 8)
    blade.save(args.out / "Twill.png")


fascia()


def timber():
    # Long grain follows the ribs. Use a different part of the same board per bay.
    y, x = np.mgrid[:512, :2048]
    grain = y + 3 * np.sin(x * 0.01 + y * 0.04) + 4 * np.sin(x * 0.006 - y * 0.1)
    tone = (
        7 * np.sin(grain * 0.65) + 4 * np.sin(grain * 2.71) + 9 * np.sin(grain * 0.14)
    )
    tone += np.random.default_rng(42).normal(0, 3.2, tone.shape)
    rgb = np.clip(tone[:, :, None] + [226, 168, 101], 0, 255)
    Image.fromarray(rgb.astype("uint8")).save(args.out / "Spruce.jpg", quality=94)


timber()


def equipment():
    atlas = Image.new("RGB", (1024, 2048), ink)
    for n, (title, sub) in enumerate(
        [
            ("RX  •  06", "MINUET    /    DIVERSITY"),
            ("MX–42", "FLIGHT   PACK    •    +    –"),
            ("ELE", "TAIL  01"),
            ("RUD", "TAIL  02"),
            ("PACK", "1    2    3    4"),
            ("AUX", "RX    /    VARIO"),
            ("MX–42", "E L E C T R I C"),
        ]
    ):
        tile = Image.new("RGB", (1024, 256), ink)
        d = ImageDraw.Draw(tile)
        d.rounded_rectangle((13, 10, 1010, 245), radius=24, outline=gold, width=6)
        for x in (47, 102, 157):
            d.polygon(
                [(x, 211), (x + 38, 211), (x + 107, 41), (x + 69, 41)],
                red if x == 47 else gold,
            )
        label(d, 588, 99, title, 124)
        label(d, 580, 199, sub, 43, cream, "Mono-Bold")
        atlas.paste(tile, (0, n * 256))
    atlas.save(args.out / "Equipment.png")


equipment()
