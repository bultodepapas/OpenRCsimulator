"""Titán 900 conventional tractor body for the articulated Névé R4.

Original styling study in millimetres. The R4 equipment envelope leaves
room for a 138 mm deck, 162 mm cab and 110 mm tapering bonnet. Tanks,
stacks, air lines and coupling are removable exterior scale details.
"""

from math import cos, pi, sin

from neve360_bodies import (
    FRONT,
    V,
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
    orange,
    rod,
    saddles,
    section,
    shell,
    side,
    silver,
    slab,
    steel,
    text,
)


def _nose(wine, crimson, gold):
    shell(
        "Long bonnet",
        [
            (137, 55, 50, 171, 9),
            (177, 55, 50, 171, 9),
            (185, 51, 50, 171, 9),
            (188, 45, 50, 171, 8),
        ],
        wine,
        1.3,
        2.6,
        4,
    )
    box("Bonnet centre hinge", (0, 113, 188.8), (3, 109, 2.2), silver, 1)
    # A paired spear travels up the cowl and fans out near the grille.
    for s in (-1, 1):
        for dx, size, material in ((0, 13, crimson), (16, 2, gold)):
            slab(
                "Bonnet spear",
                [
                    (s * (9 + dx * 0.48), 60, 188.15),
                    (s * (9 + dx * 0.48 + size * 0.35), 60, 188.15),
                    (s * (19 + dx + size), 163, 188.15),
                    (s * (19 + dx), 163, 188.15),
                ],
                (0, 0, 0.4),
                material,
                0.12,
            )
        side(
            "Hood sweep",
            s,
            55.15,
            [(69, 151), (150, 156), (162, 169), (69, 169)],
            crimson,
            0.5,
        )
        box("Hood pinstripe", (s * 55.25, 114, 171.5), (0.65, 92, 1.5), gold, 0.18)
        for j in range(7):
            box(
                "Bonnet gill", (s * 55.7, 98 + j * 5, 160), (2, 2.6, 10), black, 0.8
            ).rotation_euler.x = -0.23
        box("Model lozenge", (s * 56, 145, 163), (2, 25, 10), wine, 0.95)
        flank("900", s, 57.06, 145, 163, 11, ivory, 0.12)
        for y in (90, 149):
            box("Hood latch", (s * 56, y, 149), (3, 4, 11), silver)
        # An L-section rests on the 138 mm deck and wraps over the outer
        # subframe wall. Leave its inboard underside clear for the gearboxes
        # and the 132 mm receiver antenna at x = 60 mm.
        wing = []
        for y, bottom, top in (
            (56, 113, 142),
            (75, 113, 151),
            (158, 113, 151),
            (171, 121, 141),
        ):
            profile = [
                (54.5, 137),
                (80.5, 137),
                (80.5, bottom),
                (107.5, bottom),
                (107.5, top),
                (54.5, top),
            ]
            wing.append([(s * x, y, z) for x, z in profile])
        loft("Swept fender", wing, crimson, 1.7)
        side(
            "Fender inset",
            s,
            107.3,
            [
                (64, 121),
                (152, 121),
                (168, 129),
                (168, 140),
                (158, 146),
                (78, 146),
                (64, 140),
            ],
            wine,
            1,
            0.46,
        )
        side(
            "Fender flash",
            s,
            107.9,
            [(72, 127), (154, 127), (165, 133), (165, 137), (73, 132)],
            ivory,
            0.65,
            0.22,
        )
        rod("Coach line", (s * 108, 72, 135), (s * 108, 158, 140), 0.85, gold)
        disk("Side repeater", (s * 108, 158, 135), 3.1, 1.8, marker, X)
        box("Headlamp casting", (s * 79, 171, 134), (51, 9, 23), silver, 3.3)
        box("Lamp surround", (s * 79, 175.5, 134), (47, 3, 19), black, 1.4)
        for x in (68, 86):
            box("Sealed beam rim", (s * x, 177, 134), (16, 3, 14), silver, 1.45)
            box("Sealed beam", (s * x, 178.5, 134), (13, 2, 11), lamp, 0.95)
        box("Indicator", (s * 98, 177, 134), (4, 2, 14), marker, 0.95)
        # One intake barrel per bank. Each pipe enters the bonnet above the wing.
        rod("Filter spigot", (s * 52, 77, 167), (s * 67, 77, 167), 4, black)
        disk("Air cleaner", (s * 68, 77, 172), 10, 42, silver)
        for z in (156, 184):
            disk("Filter band", (s * 68, 77, z), 10.5, 3, steel)
        disk("Filter inlet", (s * 68, 77, 193), 9.7, 5, black)
        disk("Rain cap", (s * 68, 77, 196), 11, 3, silver)

    box("Radiator frame", (0, 172, 149), (103, 11, 81), silver, 5)
    box("Radiator shadow", (0, 177, 147), (91, 5, 67), black, 2.35)
    for z in (128, 147, 166):
        box("Core brace", (0, 179.4, z), (88, 1.6, 2), steel)
    for x in range(-40, 41, 5):
        box("Polished grille bar", (x, 180, 147), (2.2, 3, 64), silver, 1)
    box("Centre spear", (0, 181, 147), (4, 2, 65), gold, 0.9)
    box("Radiator badge", (0, 178.5, 183.4), (36, 4, 9.5), wine, 1.8)
    text("T I T Á N", (0, 180.56, 183.4), 8.5, ivory, FRONT)
    disk("Filler base", (0, 161, 190), 4.5, 3, silver)
    for s in (-1, 1):
        slab(
            "Flying chevron",
            [(0, 161, 190), (s * 11, 161, 195), (s * 13, 161, 199), (0, 161, 194)],
            (0, 1.7, 0),
            gold,
            0.5,
        )


def _cab(wine, crimson, gold):
    shell(
        "Highway cab",
        [(137, 81, -56, 62, 11), (237, 81, -56, 62, 11), (244, 76, -53, 59, 10)],
        wine,
        1.3,
        2.6,
        4,
    )
    shell(
        "Drip moulding",
        [(236, 83, -58, 64, 12), (241, 83, -58, 64, 12)],
        silver,
        1.2,
        0,
        4,
    )
    shell(
        "Ivory crown",
        [(240, 84, -59, 65, 13), (247, 82, -57, 63, 13), (253, 72, -51, 58, 14)],
        ivory,
        1.45,
        0,
        4,
    )
    for x in (-60, -30, 0, 30, 60):
        box("Clearance base", (x, 57, 250), (11, 17, 7), silver, 2.8)
        box("Amber roof marker", (x, 63, 252), (8, 11, 6), marker, 2.4)
    box("Brow", (0, 68, 236), (162, 21, 4), wine, 1.5).rotation_euler.x = -0.085
    box("Sun visor trim", (0, 78, 235), (161, 2.6, 3), silver)
    for s in (-1, 1):
        box("Windscreen trim", (s * 35, 62, 211), (68, 5, 44), silver, 2.35)
        box("Windscreen seal", (s * 35, 63.5, 211), (65, 4, 41), black, 1.95)
        box("Windshield", (s * 35, 64.5, 211), (62, 3, 38), glass, 1.45)
        disk("Wiper pivot", (s * 56, 65, 191), 2, 5, steel, Y)
        rod("Wiper arm", (s * 56, 67, 191), (s * 35, 67, 204), 1, steel)
        rod("Wiper blade", (s * 13, 67, 200), (s * 56, 67, 208), 1.5, black)
        # Side stripe turns upwards behind the split side glass.
        side(
            "Cab scallop",
            s,
            81.1,
            [(-45, 144), (48, 144), (48, 168), (-12, 168), (-45, 216)],
            crimson,
            0.7,
        )
        for dz, thickness, mat in ((0, 6, ivory), (9, 1.8, gold)):
            side(
                "Climbing chevron",
                s,
                81.65,
                [
                    (-44, 194 + dz),
                    (-16, 166 + dz),
                    (49, 166 + dz),
                    (49, 166 + dz + thickness),
                    (-16, 166 + dz + thickness),
                    (-44, 194 + dz + thickness),
                ],
                mat,
                0.55,
                0.19,
            )
        box("Threshold trim", (s * 81.4, 0, 142), (2.4, 92, 3), silver)
        box("Quarter light trim", (s * 81, 14, 208), (5, 73, 47), silver, 2.35)
        box("Quarter light seal", (s * 82.6, 14, 208), (4, 70, 44), black, 1.85)
        box("Door glazing", (s * 83.8, 14, 208), (3, 67, 41), glass, 1.4)
        box("Vent post", (s * 85.3, 33, 208), (1.6, 2.2, 41), silver)
        box("Latch recess", (s * 81.7, -10, 180), (2, 14, 4.8), black)
        box("Door latch", (s * 83, -10, 181), (2.5, 12, 2.5), silver)
        flank("T I T Á N", s, 81.51, 13, 155, 11, ivory)
        for z in (190, 225):
            rod("Mirror outrigger", (s * 81, 47, z), (s * 106, 53, z), 1.45, silver)
        box("Mirror housing", (s * 106, 53, 208), (14, 7, 39), silver, 2.9)
        box("Rear view", (s * 106, 49.5, 208), (11, 1.6, 35), glass, 0.75)
        # Forward-facing trumpets on two saddles.
        for y in (-26, 16):
            box("Horn stand", (s * 53, y, 255), (8, 7, 6), steel)
        rod("Air horn", (s * 53, -31, 259), (s * 53, 20, 259), 2.8, silver)
        loft(
            "Horn bell",
            [
                [
                    (s * 53 + r * cos(j * pi / 10), y, 259 + r * sin(j * pi / 10))
                    for j in range(20)
                ]
                for y, r in ((17, 2.8), (25, 3.6), (32, 7.2))
            ],
            silver,
            0.4,
        )
        disk("Horn opening", (s * 53, 32, 259), 6, 1, black, Y)

    box("Rear window seal", (0, -56, 210), (103, 5, 34), black, 2.4)
    box("Rear light", (0, -57.5, 210), (98, 4, 30), glass, 1.9)
    for x in (-31, 31):
        box("Sliding pane post", (x, -59.5, 210), (2, 2, 30), silver)
    box("Back panel", (0, -56, 183), (112, 3, 12), crimson)
    text("T I T Á N    /    9 0 0", (0, -57.55, 183), 10, ivory)


def _running_boards(s):
    disk("Saddle tank", (s * 96, -43, 123), 14.8, 91, silver, Y, 32)
    for y in (-77, -12):
        box("Tank anchor", (s * 82, y, 123), (11, 7, 18), steel)
        disk("Tank strap", (s * 96, y, 123), 15.4, 6, steel, Y)
        disk("Tank band", (s * 96, y, 123), 15.65, 2, black, Y)
    disk("Filler cap", (s * 96, -64, 138), 4.5, 3, steel)
    for y in (12, 48):
        box("Stair stringer", (s * 89, y, 123), (18, 5, 32), steel)
    for x, z in ((100, 110), (95, 130)):
        box("Cab step", (s * x, 30, z), (25, 49, 5), silver)
        for j in range(-3, 4):
            box("Tread", (s * x, 30 + 6 * j, z + 2.5), (20, 2, 1.5), black)
    for z in (151, 224):
        box("Stack bracket", (s * 88, -37, z), (16, 8, 5), steel)
        disk("Exhaust strap", (s * 94, -37, z), 10.3, 4, steel)
    disk("Stack elbow", (s * 88, -37, 147), 5, 14, black, X)
    disk("Muffler shield", (s * 94, -37, 187), 9.5, 81, silver, Z, 32)
    for z in range(160, 221, 10):
        disk("Shield groove", (s * 94, -37, z), 9.6, 2, steel)
    disk("Straight pipe", (s * 94, -37, 250), 6.5, 50, silver)
    # Slash-cut exhaust tip, with the dark face inset into the bright lip.
    for radius, height, mat in ((6.5, 279, silver), (5.3, 279.2, black)):
        loft(
            "Mitred tip",
            [
                [
                    (
                        s * 94 + radius * cos(j * pi / 12),
                        -37 + radius * sin(j * pi / 12),
                        z + k * radius * sin(j * pi / 12),
                    )
                    for j in range(24)
                ]
                for z, k in ((274, 0), (height, 0.6))
            ],
            mat,
        )


def _line(x, material):
    # A sweep with its axis running down and back, between real socket ends.
    top = V((x, -66, 171))
    bottom = V((x, -77, 148))
    axis = (bottom - top).normalized()
    u = V(X)
    v = axis.cross(u)
    rings = []
    for i in range(51):
        a = i * pi / 5
        radial = cos(a) * u + sin(a) * v
        p = top.lerp(bottom, i / 50) + radial * 5
        rings.append(
            [
                p + (cos(j * pi / 4) * radial + sin(j * pi / 4) * axis) * 1.35
                for j in range(8)
            ]
        )
    loft("Coiled service hose", rings, material)
    for p, target in ((top, (x + 5, -56, 171)), (bottom, (x + 5, -77, 138))):
        rod("Hose tail", p + 5 * u, target, 1.45, material)
    disk("Cab gladhand", (x + 5, -59, 171), 3.5, 7, silver, Y)
    disk("Parking socket", (x + 5, -77, 141), 3.5, 7, steel)


def _coupler():
    # A rear-facing throat and circular kingpin relief cut into the plate outline.
    for s in (-1, 1):
        box("Slider rail", (s * 32, -116, 140), (13, 81, 5), steel)
        box("Coupling pedestal", (s * 32, -118, 147), (9, 30, 12), gray)
        disk("Fifth wheel pivot", (s * 36, -118, 148), 5, 6, silver, X, 12)
        for y in (-148, -91):
            disk("Rail anchor", (s * 32, y, 143), 2.3, 2, silver, Z, 6)
    outline = [(16, -36), (32, -34), (39, -16)]
    outline.extend((39 * cos(i * pi / 16), 34 * sin(i * pi / 16)) for i in range(17))
    outline.extend([(-39, -16), (-32, -34), (-16, -36), (-5, -8)])
    outline.extend((7 * cos(i * pi / 8), 7 * sin(i * pi / 8)) for i in range(9, -2, -1))
    outline.append((5, -8))
    slab("Fifth wheel", [(x, y - 118, 154) for x, y in outline], (0, 0, 7), gray, 1)
    for s in (-1, 1):
        for i in range(3):
            box("Wear pad", (s * 25, -129 + i * 12, 157.5), (18, 6, 1.6), steel)
    rod("Release handle", (34, -120, 154), (58, -120, 154), 1.5, silver)
    rod("Release grip", (58, -125, 154), (58, -115, 154), 2, orange)


def titan_900():
    section("05 | Titán 900 • highway tractor")
    wine = enamel("Oxblood pearl", "871135", 0.32, 0.21, "Coach")
    crimson = enamel("Carmine lacquer", "d62231", 0.23, 0.25)
    gold = enamel("Champagne coach line", "efb64f", 0.52, 0.27)
    blue = enamel("Air service blue", "287cc1", 0.08, 0.45)
    shell(
        "Tractor subframe",
        [(108, 82, -163, 169, 13), (133, 82, -163, 169, 13), (138, 79, -160, 166, 12)],
        gray,
        0.8,
        2.5,
        3,
    )
    saddles(82)
    _nose(wine, crimson, gold)
    _cab(wine, crimson, gold)
    for s in (-1, 1):
        _running_boards(s)
    section("06 | Titán 900 • sliding fifth wheel")
    for s in (-1, 1):
        box("Catwalk", (s * 61, -110, 139), (30, 96, 3), silver)
        for y in range(-151, -65, 9):
            box("Pressed channel", (s * 61, y, 140.5), (24, 4, 1.4), steel)
        box("Tail reflector", (s * 56, -163, 122), (29, 2, 6), crimson)
    _line(-18, crimson)
    _line(8, blue)
    _coupler()
    text("T  /  9 0 0", (0, -163.06, 122), 10, ivory)
