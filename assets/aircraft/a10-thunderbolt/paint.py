"""Original vector paint, panel and fastener masters for the single RC finish."""

import math
import sys
from pathlib import Path
from functools import lru_cache

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = Path(sys.argv[1]) / "textures"
OUT.mkdir(exist_ok=True, parents=True)
SIZE = 4096
# Rasterize fine seams and curved masks together before sampling the atlas.
MASTER = 3 * SIZE
K = MASTER / 1240
base = "#97a4b1"
pale = "#acb8c3"
slate = "#687b8d"
deep = "#414e5c"
ink = "#19232c"
white = "#f0eee2"
red = "#b3262e"
gold = "#f5b93b"
canvas = Image.new("RGB", (MASTER, MASTER), base)
depth = Image.new("L", (MASTER, MASTER), 128)
color = ImageDraw.Draw(canvas, "RGBA")
bump = ImageDraw.Draw(depth)


def pt(x, y):
    return round(K * (x + ox)), round(K * (y + oy))


def weight(w):
    return max(1, round(K * w))


def box(x, y, w, h, c):
    color.rectangle((pt(x, y), pt(x + w, y + h)), fill=c)


def fill(points, c):
    color.polygon([pt(*p) for p in points], fill=c)


def line(points, c, w=0.5):
    color.line([pt(*p) for p in points], c, weight(w), joint="curve")


def spot(x, y, r, c):
    color.ellipse((pt(x - r, y - r), pt(x + r, y + r)), fill=c)


def seam(a, b, rivets=True):
    # Hairline lap, light-facing edge and structural relief share their source.
    p, q = pt(*a), pt(*b)
    bump.line((p, q), 79, weight(0.37))
    color.line([p, q], (25, 37, 53, 112), weight(0.4))
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dy)
    u, v = -dy / n, dx / n
    color.line(
        [pt(x + u * 0.42, y + v * 0.42) for x, y in (a, b)], (249, 250, 252, 75), weight(0.3)
    )
    if rivets:
        for i in range(2, int(n), 4):
            x = a[0] + dx * i / n + 1.35 * u
            y = a[1] + dy * i / n + 1.35 * v
            dot = (pt(x - 0.31, y - 0.31), pt(x + 0.31, y + 0.31))
            color.ellipse(dot, fill=(22, 34, 49, 125))
            bump.ellipse(dot, 178)


def hatch(x, y, w, h, r=1.6):
    rect = (pt(x, y), pt(x + w, y + h))
    color.rounded_rectangle(
        rect, weight(r), fill=(245, 246, 251, 11), outline=(29, 42, 53, 166), width=weight(0.43)
    )
    bump.rounded_rectangle(rect, weight(r), outline=52, width=weight(0.43))
    if min(h, w) > 7:
        for i in (x + 2, x + w - 2):
            for j in (y + 2, y + h - 2):
                spot(i, j, 0.34, deep)
                bump.ellipse((pt(i - 0.34, j - 0.34), pt(i + 0.34, j + 0.34)), 166)


def grille(x, y, w, n):
    # A shadow and a raised lip on each louvre catch light from opposite directions.
    hatch(x, y, w, 5 + n * 1.7)
    for i in range(n):
        v = y + 3.2 + i * 1.7
        a, b = (x + 3.5, v), (x + w - 3.5, v)
        line([a, b], deep, 0.67)
        bump.line((pt(*a), pt(*b)), 57, weight(0.6))
        line([(a[0], v + 0.6), (b[0], v + 0.6)], (224, 226, 230, 125), 0.33)


def access(x, y, r):
    centre = (pt(x - r, y - r), pt(x + r, y + r))
    color.ellipse(centre, fill=(235, 241, 250, 20), outline=(24, 37, 50, 154), width=weight(0.32))
    bump.ellipse(centre, outline=75, width=weight(0.32))
    for i in range(6):
        a = i * math.pi / 3
        u, v = x + (r - 1.4) * math.cos(a), y + (r - 1.4) * math.sin(a)
        # Flush countersunk screws contrast with the raised lap rivets.
        screw = pt(u - 0.51, v - 0.51), pt(u + 0.51, v + 0.51)
        color.ellipse(screw, outline=deep, width=weight(0.2))
        bump.ellipse(screw, fill=96)
        line([(u - 0.26, v - 0.18), (u + 0.26, v + 0.18)], deep, 0.16)


@lru_cache(None)
def font(size):
    return ImageFont.truetype("DejaVuSans-Bold.ttf", weight(size))


def label(x, y, text, size, c=ink, reverse=False):
    if reverse:
        f = font(size)
        w, h = f.getbbox(text)[2:]
        mask = Image.new("L", (w + 6, h + 6))
        ImageDraw.Draw(mask).text((3, 3), text, font=f, fill=255)
        u, v = pt(x, y)
        canvas.paste(
            c,
            (
                u - mask.width // 2,
                v - mask.height // 2,
                u - mask.width // 2 + mask.width,
                v - mask.height // 2 + mask.height,
            ),
            mask.transpose(Image.Transpose.FLIP_LEFT_RIGHT),
        )
    else:
        color.text(pt(x, y), text, font=font(size), fill=c, anchor="mm")


def star(x, y, r):
    for w, h, c in [(1.94, 0.38, ink), (1.83, 0.23, pale), (1.83, 0.068, ink)]:
        box(x - r * w, y - r * h, 2 * w * r, 2 * h * r, c)
    spot(x, y, r, ink)
    points = []
    for j in range(10):
        a = math.pi * j / 5
        rr = r * (0.91 if j % 2 == 0 else 0.365)
        points.append((x + rr * math.sin(a), y - rr * math.cos(a)))
    fill(points, pale)


def shark():
    # Tangent angle measured on the section from the crown to the keel.
    def curves(t):
        return (
            121 - 35 * math.sin(math.pi * t * 0.93) ** 1.3 - 13 * t,
            181 - 68 * t + 8 * math.sin(math.pi * t) - 9 * t**5,
        )

    t = [i / 64 for i in range(65)]
    fill(
        [(13 + j * 120, curves(j)[0] - 1) for j in t]
        + [(13 + j * 120, curves(j)[1]) for j in t[::-1]],
        "#121923",
    )
    t = t[:60]
    fill(
        [(14 + 119 * j, curves(j)[0] + 5) for j in t]
        + [(14 + 119 * j, curves(j)[1] - 5) for j in t[::-1]],
        "#a32225",
    )
    fill(
        [(14 + 118 * j, curves(j)[0] + 7) for j in t[:55]]
        + [(14 + 118 * j, curves(j)[1] - 10) for j in t[:55][::-1]],
        "#611220",
    )
    for i in range(10):
        a, b = i * 0.089, (i + 1) * 0.089
        u, v = curves(a)
        w, z = curves(b)
        x = 13 + 120 * a
        end = 13 + 120 * b
        fill(
            [
                (x, u + 2),
                (end, w + 2),
                (end - 2, w + 8),
                (x + 4, u + 0.5 * (v - u)),
                (x + 2, u + 10),
            ],
            white,
        )
        fill([(x, v - 3), (x + 8, v - 0.36 * (v - u)), (end, z - 3)], white)
    fill([(52, 49), (74, 54), (93, 42), (109, 28), (99, 57), (90, 68), (81, 71), (72, 69)], ink)
    fill([(61, 54), (75, 58), (92, 49), (104, 36), (97, 56), (89, 64), (82, 67), (74, 65)], white)
    spot(79, 59, 7, ink)
    spot(77, 59, 1.7, white)


def fuselage(reverse):
    box(-3, -5, 1090, 190, base)
    # Ghost grey on the belly, a darker saddle, spine and anti-glare panel.
    fill(
        [
            (-3, 125),
            (142, 135),
            (242, 113),
            (345, 118),
            (443, 130),
            (620, 107),
            (812, 122),
            (980, 94),
            (1084, 132),
            (1084, 185),
            (-3, 185),
        ],
        pale,
    )
    boundary = [(i, 66 + 21 * math.sin(i / 76) + 11 * math.sin(i / 41)) for i in range(0, 1086, 5)]
    fill([(0, -4)] + boundary + [(1085, -4)], slate)
    fill([(0, -4), (0, 76), (45, 60), (103, 49), (232, 40), (324, 28), (321, -4)], deep)
    # Leave the crew stencil, serial and national marking clear in both maps.
    # The forward service doors differ on the pilot's left and right.
    for s in (
        44,
        106,
        136,
        177,
        205,
        273,
        296,
        327,
        367,
        447,
        477,
        511,
        563,
        617,
        676,
        716,
        779,
        841,
        905,
        968,
        1025,
    ):
        seam((s, 0 if s < 106 or s > 315 else 42), (s, 180))
    for start, end, a in (
        (14, 106, 22),
        (321, 1074, 22),
        (14, 205, 53),
        (273, 1074, 53),
        (14, 367, 89),
        (447, 1074, 89),
        (14, 136, 116),
        (327, 1074, 116),
        (14, 1074, 147),
    ):
        seam((start, a), (end, a), a != 89)
    if reverse:
        hatch(141, 94, 29, 24)
        access(154, 107, 6)
        grille(182, 96, 18, 5)
        hatch(180, 116, 19, 18)
    else:
        hatch(141, 94, 30, 42, 3.4)
        for v in (100, 129):
            box(149, v, 13, 2, deep)
            box(150, v + 0.3, 10, 0.7, pale)
        hatch(182, 94, 18, 38)
        for v in (99, 125):
            box(184, v, 4, 2.5, slate)
    hatch(253, 95, 15, 10)
    hatch(211, 115, 56, 22, 2.8)
    line([(216, 126), (228, 126)], deep, 0.8)
    label(246, 126, "GROUND", 3.4, deep, reverse)
    # The matching external rescue pull sits at station 258, 80 degrees from the crown.
    hatch(251, 74.5, 14, 11)
    box(254, 77.5, 8, 5, ink)
    hatch(300, 93, 23, 27)
    for u, v, w, h in [
        (332, 59, 19, 13),
        (332, 95, 28, 16),
        (373, 120, 39, 21),
        (454, 62, 16, 19),
        (492, 94, 12, 18),
        (522, 59, 31, 18),
        (572, 96, 17, 12),
        (624, 124, 28, 15),
        (735, 65, 32, 16),
        (865, 95, 24, 12),
        (917, 58, 15, 19),
        (976, 97, 34, 14),
    ]:
        hatch(u, v, w, h)
    for u, v, w, n in [
        (279, 68, 13, 3),
        (335, 124, 22, 6),
        (450, 95, 21, 6),
        (581, 60, 27, 4),
        (855, 61, 35, 7),
        (939, 97, 22, 4),
    ]:
        grille(u, v, w, n)
    for u, v, r in [
        (347, 36, 6),
        (431, 126, 7),
        (492, 71, 8),
        (549, 102, 6),
        (605, 102, 5),
        (648, 65, 7),
        (747, 102, 6),
        (943, 66, 5),
    ]:
        access(u, v, r)
    hatch(643, 5, 26, 11)
    hatch(681, 5, 29, 11)
    box(54, -3, 39, 18, "#9caebb")
    box(56, -3, 35, 16, "#687988")
    for s in (57, 65, 73, 81, 89):
        line([(s, 0), (s, 12)], white, 0.5)
    line([(48, 0), (48, 16), (53, 16)], white, 1.45)
    line([(48, 10), (54, 10)], white, 1.3)
    box(58, 2, 28, 9, "#5d6a73")
    line([(59, 10), (65, 5), (86, 5)], "#c9cfd0", 0.6)
    star(406, 80, 16.8)
    shark()
    label(156, 70, "267", 12.8, ink, reverse)
    label(240, 50, "LT  J. MORGAN    /    CREW CHIEF", 2.9, ink, reverse)
    box(217, 60, 42, 5.7, ink)
    label(238, 63, "OPENRC    •    1 / 6.25", 3.45, white, reverse)
    # Separate artwork on each side keeps the warning readable both ways.
    fill([(181, 66), (203, 66), (192, 86)], ink)
    fill([(182.5, 67), (201.5, 67), (192, 84)], red)
    label(192, 69.6, "DANGER", 3.25, white, reverse)
    label(192, 73.2, "EJECT", 2.65, white, reverse)
    label(192, 76.4, "SEAT", 2.1, white, reverse)
    fill([(213, 77), (241, 77), (241, 74), (250, 80), (241, 86), (241, 83), (213, 83)], ink)
    label(227, 80, "RESCUE", 4.8, gold, reverse)
    label(228, 86, "CANOPY RELEASE", 2.5, ink, reverse)
    box(276, 94, 17, 3.1, "#f4da8e")
    label(345, 85, "AIR", 3.3, deep, reverse)
    label(462, 85, "CAUTION", 3.1, deep, reverse)
    label(536, 84, "SERVICE", 3.4, deep, reverse)
    label(800, 103, "LIFT HERE", 3.4, deep, reverse)
    for x in range(6):
        for y in range(3):
            box(224 + 4 * x, 97 + 4 * y, 2, 2, ink)


def wing(right, lower):
    box(-4, -12, 606, 220, pale if lower else base)
    if not lower:
        boundary = [
            (i, 43 + 21 * math.cos(i / 76) + 24 * math.sin(i / 46)) for i in range(0, 601, 5)
        ]
        fill([(0, -12)] + boundary + [(600, -12)], slate)
        fill(
            [
                (0, 150),
                (104, 135),
                (185, 168),
                (262, 161),
                (351, 127),
                (478, 112),
                (601, 142),
                (601, 201),
                (0, 201),
            ],
            "#94a2b0",
        )
        # Nonslip strips stepping out from the wing root.
        box(46, 3, 12, 112, deep)
        line([(59, 4), (59, 111), (156, 111)], deep, 1.15)
        label(110, 105, "WALKWAY", 4.6, deep, not right)
    # Each face has its own service covers. The outer star clears the rack at t=395.
    for x in (63, 93, 126, 159, 181, 208, 249, 288, 331, 373, 405, 512, 536, 564):
        seam((x, -12), (x, 204))
    for x in (435, 482):
        seam((x, 114), (x, 204))
    for y, slope in [(21, 0.073), (42, 0.058), (119, 0), (137, -0.014), (188, -0.063)]:
        seam((28, y), (595, y + 565 * slope))
    seam((28, 88), (405, 98))
    seam((512, 98), (566, 99))
    if lower:
        for x, width in [(69, 18), (130, 20), (215, 17), (263, 16), (340, 25), (516, 15)]:
            hatch(x, 71, width, 10, 4.8)
        for x in (83, 224, 275, 348, 471):
            access(x, 109, 5)
        for i, x in enumerate((109, 242, 321, 395), 1):
            label(x - 11, 55 + (x - 109) * 0.06, str(7 + i if right else 5 - i), 4.2, deep, right)
    else:
        for x, w in [(73, 14), (215, 21), (266, 15), (350, 16), (379, 19), (516, 14)]:
            hatch(x, 69, w, 11, 2.5)
        access(110, 68, 4.5)
        for x in (229, 273, 355, 523):
            access(x, 107, 4.5)
        for x in (111, 218, 267, 353, 450, 520):
            label(x, 115, "NO STEP", 3.45, ink, not right)
    for x in (83, 140, 264, 347, 457, 523):
        hatch(x - 5, 145, 10, 14, 2)
    for x, y in [(145, 60), (302, 80), (547, 85)]:
        spot(x, y, 6.5, red)
        spot(x, y, 5.5, pale if lower else base)
        spot(x, y, 2, deep)
    if right == lower:
        star(457, 83, 25)
    box(560, -5, 2, 205, deep)
    box(565, -5, 2, 205, gold)
    box(571, -5, 27, 205, deep)
    box(576, 113, 4.7, 30, "#e2ce95")


def fin(reverse):
    box(0, -30, 156, 220, base)

    # UV runs aft on one face and forward on the opposite face.
    def across(u):
        return 155 - u if reverse else u

    for u in (14, 31, 115, 132):
        seam((across(u + 10), 20), (across(u), 198))
    for v in (46, 73, 113, 151, 173):
        seam((across(5), v), (across(35), v))
        seam((across(115), v), (across(152), v))
    for v in (111, 142, 157):
        seam((across(35), v), (across(115), v))
    # The hinge straps are physical parts. Leave their seats free of false outlines.
    for x in (31, 76):
        access(across(x), 185, 9)
    box(0, -25, 156, 30, ink)
    box(0, 6, 156, 13, ink)
    for i in range(21):
        box(i * 7.5, 6 + (i % 2) * 6.5, 7.45, 6.45, gold)
    box(0, 19, 156, 1.5, ink)
    box(0, 23, 156, 1.7, gold)
    c = 89 if reverse else 66
    label(c, 31, "THUNDERBOLT  II", 3.75, ink)
    label(c, 56, "FT", 38, ink)
    label(c, 81, "23 WG", 9.5, ink)
    label(c - 20, 95, "AF", 7.4, ink)
    label(c - 20, 103, "80", 7.4, ink)
    label(c + 7, 99, "267", 20, ink)
    hatch(c - 17, 124, 34, 10)
    box(c - 16, 126, 32, 3.2, "#e8d496")
    for x in (c - 27, c + 21):
        hatch(x, 115, 7, 21)


def cowl():
    box(0, -7, 259, 276, base)
    fill([(0, -7), (259, -7), (259, 33), (184, 53), (121, 47), (66, 26), (0, 50)], slate)
    fill([(0, 269), (259, 269), (259, 229), (184, 209), (121, 215), (66, 236), (0, 212)], slate)
    box(0, 108, 259, 46, pale)
    box(0, -7, 28, 276, deep)
    box(27, -7, 2.2, 276, ink)
    box(30, -7, 1.25, 276, gold)
    box(220, -7, 2.2, 276, deep)
    box(223, -7, 12, 276, "#82909d")
    box(236, -7, 22, 276, "#616970")
    for x in (34, 47, 91, 95, 151, 155, 199, 223, 234):
        seam((x, 0), (x, 262))
    for y in (8, 42, 85, 106, 156, 177, 220, 254):
        seam((23, y), (245, y))
    for x, y, w, h in [
        (53, 18, 30, 14),
        (112, 20, 19, 10),
        (166, 17, 24, 15),
        (60, 70, 23, 10),
        (107, 56, 31, 18),
        (173, 67, 15, 12),
        (58, 127, 24, 18),
        (168, 117, 23, 16),
        (102, 184, 31, 16),
        (171, 189, 15, 11),
        (53, 229, 30, 14),
        (115, 226, 18, 12),
    ]:
        hatch(x, y, w, h)
        box(x + 2, y - 3.5, 7, 2, deep)
        box(x + 2.7, y - 3, 5, 0.8, white)
    for x, y in ((127, 130), (69, 188), (183, 236)):
        access(x, y, 7)
    for i in range(11):
        line([(162 + i * 2.3, 50), (162 + i * 2.3, 58)], deep, 0.9)
    for y in (57, 199):
        # Both engines share this wrap. Use a directional intake symbol here.
        fill([(38, y + 5), (53, y), (53, y + 10)], red)
        for x in (44, 47, 50):
            line([(x + 1.1, y + 3.6), (x, y + 5), (x + 1.1, y + 6.4)], white, 0.66)
        for j in range(4):
            line([(56 + 2 * j, y + 7), (58 + 2 * j, y + 3)], deep, 0.74)
        line([(39, y - 5), (39, y + 14)], red, 0.62)


for right in (False, True):
    ox, oy = 10, 210 if right else 10
    fuselage(right)
    for lower in (False, True):
        ox, oy = 12 + 610 * right, 415 + 260 * lower
        wing(right, lower)
    ox, oy = 300 + 170 * right, 975
    fin(right)
ox, oy = 12, 956
cowl()
# Gear sponson wrap, including the abrasion cap, inspection doors and pivots.
ox, oy = 946, 970
box(-4, -4, 258, 164, pale)
box(-4, -4, 18, 164, deep)
box(14, -4, 1, 164, slate)
for x in (20, 42, 77, 82, 118, 151, 195, 225):
    seam((x, 0), (x, 155))
for y in (11, 38, 54, 101, 117, 144):
    seam((3, y), (246, y))
for y in (20, 121):
    grille(52, y, 20, 4)
    hatch(89, y, 21, 16)
    access(135, y + 6, 6)
    hatch(164, y, 21, 10, 4.5)
ox, oy = 0, 0
box(1100, 0, 137, 190, "#28303b")
# The rear headbox plate uses [1110,1210] × [235,295]. Bleed protects the
# edge on smaller mip levels. Text is read through the aft canopy.
box(1104, 229, 112, 72, "#14191c")
color.rounded_rectangle((pt(1114, 239), pt(1206, 291)), weight(3), outline=gold, width=weight(1))
label(1160, 254, "ACES II", 18, gold)
box(1120, 268, 80, 18, gold)
label(1160, 277, "CAUTION", 13.5, ink)
for x in (1118, 1202):
    spot(x, 243, 1.4, slate)
for y in (972, 1107):
    for x in (672, 699, 733, 783, 800, 827):
        seam((x, y), (x, y + 126))
    for v in (16, 65, 119):
        seam((659, y + v), (829, y + v))
    for x in (681, 719, 786):
        hatch(x, y + 24, 12, 9)
    for x in (681, 744, 808):
        hatch(x - 5, y + 70, 10, 10)
        hatch(x - 4, y + 88, 8, 9)


def instrument_sheet():
    """Original miniature dial transfers for cockpit._dial, in three columns."""
    black = "#131c23"
    box(1106, 14, 112, 176, black)
    for i, (legend, divisions) in enumerate(
        [
            ("", 0),
            ("HDG", 36),
            ("KTS", 30),
            ("ALT", 40),
            ("FLAP", 20),
            ("CLIMB", 24),
            ("FUEL", 30),
            ("RPM", 20),
            ("OIL", 20),
            ("TEMP", 20),
        ]
    ):
        x, y = 1126 + 36 * (i % 3), 35 + 42 * (i // 3)

        def polar(angle, radius):
            a = math.radians(angle)
            return x + radius * math.sin(a), y - radius * math.cos(a)

        if i == 0:
            spot(x, y, 15, "#3485bf")
            fill([polar(78 + k * 6, 15) for k in range(31)], "#ce7337")
            for k in range(-2, 3):
                half = 12 if k == 0 else 4 if abs(k) == 1 else 2
                line(
                    [(x - half, y + 3 * k + 0.21 * half), (x + half, y + 3 * k - 0.21 * half)],
                    white,
                    0.52,
                )
            line([polar(a, 12) for a in range(-60, 61, 5)], white, 0.44)
            for a in range(-60, 61, 15):
                line([polar(a, 12), polar(a, 14)], white, 0.55)
            continue
        compass = i == 1
        for j in range(divisions + (0 if compass else 1)):
            a = j * 10 if compass else -144 + j * 288 / divisions
            major = j % (3 if compass else 5) == 0
            mark = gold if not compass and j > divisions * 0.85 else white
            line([polar(a, 14.9), polar(a, 12 if major else 13.6)], mark, 0.67 if major else 0.4)
            if major:
                if compass:
                    digit = ("N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33")[
                        j // 3
                    ]
                else:
                    digit = str(j // 5)
                label(*polar(a, 9.6), digit, 3.45, white)
        label(x, y + 5.3, legend, 2.85, white)
    # The paired switch banks share a physical size but have distinct legends.
    box(1106, 305, 112, 85, black)
    for y, names in [
        (326, ("BAT", "GEN", "BUS", "EXT", "INV", "AUX", "DC")),
        (366, ("NAV", "TAXI", "LAND", "PIT", "INST", "MAP", "DIM")),
    ]:
        for j, name in enumerate(names):
            x = 1120 + 14 * j
            label(x, y - 10, name, 4.1, white)
            line([(x - 5, y - 6), (x + 5, y - 6)], slate, 0.52)
            label(x, y + 10, "OFF", 3.5, pale)


instrument_sheet()


def end_island(center, radii, stations):
    # Re-evaluate the two sided angle artwork on concentric rings at the
    # nose and tail. Extend the outer ring colour into the mip gutter.
    half = round(36 * K)
    y, x = np.mgrid[-half:half, -half:half] / K
    theta = np.arctan2(x, -y)
    st = np.interp(np.hypot(x, y) / 1.65, radii, stations)
    sy = np.rint((np.where(x < 0, 10, 210) + np.abs(theta) * 180 / math.pi) * K).astype(int)
    sx = np.rint((10 + st) * K).astype(int)
    for layer in (canvas, depth):
        tile = np.asarray(layer.crop((int(sx.min()), 0, int(sx.max()) + 1, int(400 * K))))
        layer.paste(
            Image.fromarray(tile[sy, sx - sx.min()]),
            (round(888 * K) - half, round(center * K) - half),
        )


end_island(1017, [0.38, 3.3, 6.1, 10, 18], [12.7, 12.85, 13.45, 15, 21])
end_island(1103, [2, 9, 17], [1074, 1070, 1058])
del color, bump
canvas = canvas.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
depth = depth.resize((SIZE, SIZE), Image.Resampling.LANCZOS)

# Low-frequency variations in sprayed finish and a shallow normal relief.
rng = np.random.default_rng(10267)
grain = Image.fromarray(rng.integers(0, 13, (96, 96), dtype=np.uint8)).resize(
    canvas.size, Image.Resampling.BICUBIC
)
pixels = np.asarray(canvas).copy()
for y in range(0, SIZE, 128):
    sl = slice(y, y + 128)
    pixels[sl] = np.clip(pixels[sl].astype(np.int16) + np.asarray(grain)[sl, :, None] - 6, 0, 255)
Image.fromarray(pixels).save(OUT / "paint.png")
height = np.asarray(depth.filter(ImageFilter.GaussianBlur(0.72)))
normal = np.zeros_like(pixels)
for y in range(0, SIZE, 128):
    sl = slice(y, y + 128)
    top = max(0, y - 1)
    a = height[top : y + 129].astype(np.float32) * 0.006
    dy, dx = (g[y - top : y - top + 128] for g in np.gradient(a))
    scale = 127.5 / np.sqrt(1 + dx * dx + dy * dy)
    normal[sl] = np.round(np.stack([127.5 - dx * scale, 127.5 + dy * scale, 127.5 + scale], axis=2))
Image.fromarray(normal).save(OUT / "normal.png")
