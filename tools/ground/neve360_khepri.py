"""Khepri • scarab-inspired tracked field robot. Dimensions in R4 millimetres."""

from math import sin, cos, pi

from neve360_bodies import (
    FRONT,
    X,
    Y,
    Z,
    black,
    box,
    disk,
    enamel,
    flank,
    glass,
    gray,
    ivory,
    lamp,
    loft,
    marker,
    rod,
    saddles,
    section,
    shell,
    side,
    silver,
    steel,
    text,
)


def wing(s, jade, gold, ink):
    # Each elytron wraps over one side of the electronics bay. Leave the
    # spine exposed and curl the tips in below the aft ventilation grille.
    stations = [
        (-164, 28, 154),
        (-157, 58, 165),
        (-145, 76, 179),
        (-126, 93, 195),
        (-100, 101, 207),
        (-70, 105, 215),
        (-41, 107, 219),
        (-14, 107, 219),
        (10, 105, 216),
        (29, 101, 211),
        (42, 95, 203),
        (48, 87, 195),
    ]

    def arc(y, w, h, angle):
        t = angle * pi / 180
        return (s * (4 + (w - 4) * sin(t)), y, 144 + (h - 144) * cos(t))

    rings = []
    for y, w, h in stations:
        edge = [arc(y, w, h, i * 6) for i in range(16)]
        rings.append(edge + [(s * (w - 3), y, 139), (s * 4, y, 139)])
    loft("Sculpted wing case", rings, jade, 0.7)
    for angle, r, m in (
        (1, 1.45, gold),
        (36, 0.84, ink),
        (64, 1.18, gold),
        (70, 0.82, ink),
    ):
        line = [arc(*p, angle) for p in stations]
        for a, b in zip(line, line[1:]):
            rod("Elytral inlay", a, b, r, m, 10)
    for angle in (47, 52):
        for j in range(2, 10):
            rod(
                "Recessed flute",
                arc(*stations[j], angle),
                arc(*stations[j + 1], angle),
                0.75,
                jade,
            )
    for j in (4, 6, 8):
        x, y, z = arc(*stations[j], 86)
        disk("Wing pivot", (x, y, z), 6, 4, black, X)
        disk("Hinge cap", (x + s * 2, y, z), 4.3, 3, gold, X)
        disk("Allen key", (x + s * 4, y, z), 1.65, 1, ink, X, 6)


def khepri():
    section("05 | Khepri • crawler")
    jade = enamel("Malachite pearl", "008757", 0.53, 0.195, "Coach")
    ink = enamel("Petroleum black", "0d2927", 0.27, 0.27)
    gold = enamel("Satin brass", "e4aa42", 0.74, 0.28)
    gold["neve_finish"] = "Alloy"
    shell(
        "Thorax pan",
        [
            (108, 85, -162, 168, 15),
            (114, 96, -164, 173, 20),
            (133, 96, -164, 173, 20),
            (142, 90, -159, 170, 20),
        ],
        ink,
        0.7,
        2.5,
        4,
    )
    saddles(96)
    shell(
        "Ventral gasket",
        [(141, 94, -124, 164, 30), (148, 91, -118, 165, 31)],
        gray,
        1,
        0,
        4,
    )
    shell(
        "Neck collar",
        [
            (142, 98, 35, 166, 29),
            (165, 99, 39, 168, 34),
            (194, 82, 40, 129, 26),
            (207, 50, 45, 88, 16),
        ],
        ink,
        2,
        0,
        4,
    )
    shell(
        "Cockpit glass",
        [
            (153, 92, 66, 171, 30),
            (165, 92, 64, 172, 32),
            (191, 78, 60, 143, 30),
            (205, 57, 57, 106, 20),
        ],
        glass,
        2.4,
        0,
        5,
    )
    shell(
        "Armoured brow",
        [(202, 64, 51, 114, 19), (211, 56, 46, 101, 19), (214, 45, 46, 86, 12)],
        jade,
        1.7,
        0,
        5,
    )
    box("Frontal sensor bridge", (0, 173, 141), (78, 8, 21), gray, 3.9)
    for j in range(-4, 5):
        box("Pollen filter", (j * 7, 177, 142), (3.3, 2.6, 14), gold, 1.2)
    box("Badge mount", (0, 173, 119), (69, 4, 10), black, 1)
    text("K H E P R I", (0, 175.3, 119), 10, ivory, FRONT)
    for s in (-1, 1):
        # Compound eyes, each with a septet of recessed LED optics.
        for y, r, h, mat in (
            (163, 26, 19, ink),
            (172, 22, 9, gold),
            (176, 19.5, 5, black),
        ):
            disk("Compound eye bezel", (s * 61, y, 149), r, h, mat, Y, 36)
        for j in range(7):
            a = j * pi / 3
            r = 10.7 if j < 6 else 0
            x = s * (61 + r * sin(a))
            z = 149 + r * cos(a)
            disk("Optic well", (x, 179, z), 5, 2.5, steel, Y, 12)
            disk("Optic", (x, 180, z), 3.65 if j < 6 else 4.4, 2, lamp, Y, 12)
        for y, r in ((66, 8), (96, 6)):
            disk("Proximity sensor", (s * 94, y, 162), r, 10, steel, X)
            disk("Side lens", (s * 99, y, 162), r * 0.75, 2, glass, X)
        # Short flexible feelers on ball mounts sweep back over the shoulders.
        for a, b, r, m in [
            ((s * 41, 73, 206), (s * 53, 78, 220), 4.7, ink),
            ((s * 51, 77, 218), (s * 85, 68, 246), 2, gold),
            ((s * 85, 68, 246), (s * 97, 51, 250), 2, gold),
            ((s * 95, 53, 250), (s * 103, 44, 250), 3.6, ink),
            ((s * 103, 44, 250), (s * 105, 41, 250), 3.2, marker),
        ]:
            rod("Feeler", a, b, r, m)
        # Three articulated-looking covers over the side sills.
        for y in (-108, -39, 30):
            side(
                "Abdominal scute",
                s,
                97,
                [
                    (y - 17, 113),
                    (y + 26, 113),
                    (y + 36, 131),
                    (y + 25, 140),
                    (y - 25, 140),
                    (y - 32, 130),
                ],
                jade,
                6,
                1.6,
            )
            for j in range(5):
                box(
                    "Breather", (s * 100, y - 13 + 7 * j, 125), (2.6, 3, 12), ink, 0.8
                ).rotation_euler.x = -0.38
            rod(
                "Brass guard", (s * 100, y - 23, 136), (s * 100, y + 24, 136), 1.4, gold
            )
        flank("K   /   7", s, 96.2, 102, 124, 12, ivory)
        for z in (116, 133):
            box("Pinstripe", (s * 96, 102, z), (1, 51, 1.3), gold, 0.4)
    section("06 | Khepri • split carapace")
    for s in (-1, 1):
        wing(s, jade, gold, ink)
    # Segmented dorsal lock down the centre seam.
    for y, z in [
        (-129, 191),
        (-111, 200),
        (-93, 207),
        (-75, 211),
        (-57, 214),
        (-39, 216),
        (-21, 216),
        (-3, 215),
        (15, 212),
        (33, 208),
    ]:
        box("Dorsal lock", (0, y, z), (10, 14, 8), ink, 2)
        box("Spine key", (0, y, z + 4), (6, 7, 2), gold, 0.8)
    disk("Crown", (0, 68, 214), 15, 2, ink)
    disk("Sun", (0, 68, 215), 11, 2, gold)
    disk("Iris", (0, 68, 216.35), 6, 2, glass)
    box("Heat exchanger", (0, -163, 131), (106, 9, 24), black, 3)
    for z in (123, 129, 135, 141):
        box("Rear blade", (0, -168, z), (92, 4, 2.6), steel, 1.2)
    for x in (-40, 40):
        box("Rear keeper", (x, -169, 132), (5, 3, 22), gold, 1)
