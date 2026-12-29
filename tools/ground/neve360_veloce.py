"""Veloce GT • original fastback coachwork for the R4 tracked chassis.

All dimensions are styling estimates in the R4 millimetre system. The central
bucket clears the receiver and the two motor cassettes. The front wing crests
rise above it and terminate at the headlamp buckets.
"""

from math import cos, pi, sin

from neve360_bodies import (
    FRONT,
    X,
    Y,
    black,
    box,
    disk,
    enamel,
    flank,
    glass,
    ivory,
    lamp,
    loft,
    marker,
    rod,
    saddles,
    section,
    shell,
    silver,
    steel,
    text,
)


def _sweep(name, stations, material, steps=24):
    """Loft aligned elliptical sections from rear to front."""
    rings = []
    for y, x, z, width, height in stations:
        rings.append(
            [
                (
                    x + width * cos(i * 2 * pi / steps),
                    y,
                    z + height * sin(i * 2 * pi / steps),
                )
                for i in range(steps)
            ]
        )
    return loft(name, rings, material)


def _trim(name, points, radius, material):
    for a, b in zip(points, points[1:]):
        rod(name, a, b, radius, material, 10)


def _greenhouse(blue):
    # Window stations also locate the pillars, so the quarter lights taper
    # along the same radii as the rear glass and the windscreen.
    windows = [
        (147, 84, -131, 79, 30),
        (154, 82, -122, 73, 28),
        (182, 72, -83, 43, 21),
        (194, 66, -63, 27, 19),
        (199, 62, -53, 18, 17),
    ]
    shell(
        "Waist seal", [(145, 85, -133, 81, 30), (150, 84, -129, 77, 29)], black, 1, 0, 8
    )
    shell("Panoramic glazing", windows, glass, 0, 0, 8)
    shell(
        "Bright waist trim",
        [(147, 85.5, -132, 80, 30), (149.5, 85, -130, 79, 29)],
        silver,
        0.7,
        0,
        8,
    )
    shell(
        "Drip rail",
        [(195, 67.2, -64, 27, 20), (198, 65, -60, 24, 19)],
        silver,
        0.95,
        0,
        8,
    )
    shell(
        "Crowned hardtop",
        [
            (197, 65, -61, 25, 18),
            (201, 62, -55, 20, 19),
            (205, 54, -49, 15, 18),
            (207, 39, -42, 9, 16),
        ],
        blue,
        0.8,
        0,
        8,
    )
    for s in (-1, 1):
        for direction, name in ((1, "Windscreen"), (-1, "Rear quarter")):

            def edge(angle):
                return [
                    (
                        s * (width - r + r * cos(angle)),
                        (front - r if direction > 0 else rear + r)
                        + direction * r * sin(angle),
                        z,
                    )
                    for z, width, rear, front, r in windows
                ]

            # The C posts are wider than the windscreen pillars. A strip
            # of rolled chrome borders each light opening.
            low, high = (0.54, 1.04) if direction > 0 else (0.10, 1.23)
            mid = (low + high) * 0.5
            net = [edge(low + (high - low) * j / 6) for j in range(7)]
            bands = []
            for i in range(len(windows)):
                inner = [column[i] for column in net]
                outer = [
                    (x + s * 2.5 * cos(mid), y + direction * 2.5 * sin(mid), z)
                    for x, y, z in inner
                ]
                bands.append(inner + outer[::-1])
            loft(name + " pillar", bands, blue, 0.42)
            for profile in (net[0], net[-1]):
                _trim(name + " chrome", profile, 1.45, silver)
        for name, points, r, m in (
            (
                "Window divider",
                [(84, -47, 149), (71, -39, 184), (66, -37, 196)],
                2.5,
                black,
            ),
            (
                "Window brightwork",
                [(86, -46, 149), (73, -38, 184), (68, -36, 196)],
                1,
                silver,
            ),
            ("Vent window", [(84, 28, 149), (72, 13, 182), (66, 7, 196)], 1.25, silver),
        ):
            _trim(name, [(s * x, y, z) for x, y, z in points], r, m)
        # Both blades park on the lower part of the curved glass.
        disk("Wiper ferrule", (s * 45, 80, 150), 2.3, 4, silver, Y)
        rod("Wiper arm", (s * 45, 81, 149), (s * 23, 71, 159), 1, steel)
        rod("Wiper blade", (s * 44, 73, 156), (s * 4, 69, 161), 1.35, black)


def _front(blue, gold):
    # A shallow oval surround and a recessed egg-crate grille sit between
    # the lamps. Keep the bottom of the valance clear of the R4 bumper.
    _sweep(
        "Grille casting",
        [(171, 0, 130, 56, 15), (176, 0, 130, 57, 15), (178, 0, 130, 56, 14)],
        silver,
        48,
    )
    _sweep(
        "Grille throat", [(177, 0, 130, 53, 11.5), (178.6, 0, 130, 53, 11.5)], black, 48
    )
    for x in range(-49, 50, 7):
        h = 22 * (1 - (x / 53) ** 2) ** 0.5
        box("Grille mullion", (x, 178.8, 130), (1.15, 1.3, h), steel, 0.32)
    for z in (-6, 0, 6):
        box(
            "Grille blade",
            (0, 179.1, 130 + z),
            (104 * (1 - (z / 11.5) ** 2) ** 0.5, 1.4, 1.25),
            silver,
            0.4,
        )
    disk("Cloisonné mount", (0, 180, 130), 9.5, 3, silver, Y, 32)
    disk("Cloisonné field", (0, 181, 130), 8, 2, blue, Y, 32)
    text("V", (0, 182, 130), 16, gold, FRONT, 0.16)
    _sweep(
        "Bonnet dome",
        [
            (69, 0, 144, 42, 3),
            (85, 0, 144, 41, 8),
            (120, 0, 144, 37, 10),
            (138, 0, 144, 31, 8),
            (152, 0, 144, 25, 5),
            (161, 0, 143, 16, 2),
        ],
        blue,
        32,
    )
    _sweep(
        "Ram air scoop",
        [(84, 0, 150, 15, 1), (117, 0, 152, 26, 7), (129, 0, 152, 26, 7)],
        blue,
    )
    _sweep("Scoop bezel", [(128, 0, 155, 23, 3.5), (130, 0, 155, 23, 3.5)], silver)
    _sweep("Scoop intake", [(129, 0, 155, 21, 2.4), (131, 0, 155, 21, 2.4)], black)
    for s in (-1, 1):
        _sweep(
            "Raised front wing",
            [
                (35, s * 83, 141, 13, 5),
                (59, s * 83, 141, 19, 9),
                (95, s * 82, 141, 25, 16),
                (125, s * 81, 141, 27, 20),
                (145, s * 80, 141, 26, 20.5),
                (164, s * 79, 141, 23, 19),
                (173, s * 79, 141, 19, 17),
            ],
            blue,
            32,
        )
        for r, depth, y, m in (
            (17.2, 6, 172, silver),
            (15.3, 3.5, 174, black),
            (13.4, 3, 175, silver),
            (11.8, 2.5, 176, lamp),
        ):
            disk("Sealed beam", (s * 79, y, 141), r, depth, m, Y, 40)
        # Fluted optics and a small centre cap leave the powered lens
        # visible. The ribs terminate in the rolled headlamp rim.
        for offset in (-8, -4, 4, 8):
            x = s * 79 + offset
            h = (11.8**2 - offset**2) ** 0.5
            rod(
                "Fluted lens", (x, 177.2, 141 - h), (x, 177.2, 141 + h), 0.34, silver, 8
            )
        disk("Lamp reflector", (s * 79, 177.3, 141), 3.2, 1, silver, Y)
        disk("Lamp centre", (s * 79, 177.8, 141), 2.25, 0.7, ivory, Y)
        box("Corner lamp ring", (s * 78, 173, 119), (26, 7, 6), silver, 2.7)
        box("Corner marker", (s * 78, 176.8, 119), (20, 2.2, 4.3), marker, 1)
        # Twin rising creases give the long bonnet a finished trailing edge.
        _trim(
            "Bonnet reveal",
            [
                (s * 47, 78, 146.1),
                (s * 48, 127, 146.1),
                (s * 44, 151, 146.1),
                (s * 40, 162, 146.1),
            ],
            0.67,
            black,
        )
        _trim(
            "Bonnet spear",
            [
                (s * 51, 79, 146.3),
                (s * 52, 127, 146.3),
                (s * 48, 151, 146.3),
                (s * 44, 162, 146.3),
            ],
            1,
            silver,
        )
        box("Overrider", (s * 42, 177, 114), (6, 9, 14), silver, 2.7)
        box("Bumper rubber", (s * 42, 181, 114), (4, 3, 11), black, 1.4)
    box("Front bumper", (0, 174, 112), (181, 10, 6), silver, 2.9)


def _doors(blue, gold):
    for s in (-1, 1):
        # The skins are flat at the door centres. Move the top edge of the
        # cut line inwards as the body rolls over into the window seals.
        seam = [
            (85, -48, 148),
            (99, -51, 143),
            (104, -53, 137),
            (104, -52, 122),
            (104, -48, 118),
            (104, 46, 118),
            (104, 52, 122),
            (104, 55, 137),
            (99, 55, 143),
            (84, 51, 148),
        ]
        _trim("Door gap", [(s * x, y, z) for x, y, z in seam], 0.74, black)
        box("Lower moulding", (s * 104, -1, 117), (2.8, 279, 2.7), silver, 1.2)
        box("Rocker pinstripe", (s * 104.2, -1, 121), (1, 276, 1.3), gold, 0.38)
        box("Handle recess", (s * 104, -35, 135), (2, 21, 6), black, 0.95)
        box("Door pull", (s * 105.6, -35, 136), (3, 18, 2.6), silver, 1.2)
        disk("Key cylinder", (s * 104.4, -42, 129), 1.8, 1.9, silver, X)
        # Set the words along the local reading direction of each door.
        flank("Veloce", s, 104.06, 12 - 8 * s, 132, 15, ivory, 0.29)
        flank("GT", s, 104.06, 12 + 25 * s, 132, 12, gold, 0.16)
        # The port and starboard mirror housings taper into separate stalks.
        rod("Mirror stalk", (s * 97, 39, 144), (s * 111, 44, 158), 1.8, silver)
        _sweep(
            "Bullet mirror",
            [
                (39, s * 112, 160, 8, 7),
                (43, s * 112, 160, 8, 7),
                (49, s * 112, 160, 6, 5),
                (53, s * 112, 160, 1, 1),
            ],
            blue,
        )
        disk("Mirror rim", (s * 112, 39, 160), 7.3, 1.5, silver, Y)
        disk("Mirror glass", (s * 112, 38, 160), 6.2, 1, steel, Y)
        for y in (69, 78, 87):
            for x, h, w, m in ((104, 15, 6, silver), (105.1, 12, 4, black)):
                box(
                    "Fender vent", (s * x, y, 131.5), (2.2, w, h), m, 0.9
                ).rotation_euler.x = -0.38


def _tail(blue, gold):
    ruby = enamel("Garnet reflectors", "b91220", 0.12, 0.18)
    cherry = enamel("Prismatic red", "ff3024", 0.19, 0.2)
    for s in (-1, 1):
        _sweep(
            "Rear haunch",
            [
                (-168, s * 79, 137, 18, 15),
                (-147, s * 80, 137, 24, 21),
                (-117, s * 80, 137, 28, 24),
                (-93, s * 80, 137, 27, 22),
                (-68, s * 81, 137, 23, 16),
                (-45, s * 82, 137, 16, 8),
            ],
            blue,
            32,
        )
        for x, r, m in ((79, 12, ruby), (55, 8, marker)):
            disk("Tail bezel", (s * x, -168, 135), r + 2.5, 6, silver, Y, 32)
            disk("Tail seal", (s * x, -171, 135), r + 1.1, 2, black, Y, 32)
            disk("Reflector", (s * x, -172, 135), r, 3, m, Y, 32)
            disk(
                "Fresnel ring",
                (s * x, -173.4, 135),
                r * 0.78,
                1.1,
                cherry if m == ruby else gold,
                Y,
                32,
            )
            disk("Reflector centre", (s * x, -174, 135), r * 0.46, 1.25, m, Y)
            disk("Lens fastener", (s * x, -174.6, 135), 1.2, 0.8, silver, Y, 8)
        disk("Tip surround", (s * 77, -171, 111), 6, 14, silver, Y)
        disk("Tip insert", (s * 77, -177, 111), 4.8, 3, black, Y)
        box("Bumper stop", (s * 41, -171, 115), (6, 10, 14), silver, 2.6)
        box("Tail rubber", (s * 41, -176, 115), (4, 3, 10), black, 1.3)
    box("Tail bumper", (0, -168, 116), (183, 11, 6), silver, 2.8)
    box("Number plate frame", (0, -168, 128), (60, 5, 16), silver, 2)
    box("Black plate", (0, -170, 128), (57, 3, 13), black, 1.3)
    text("GT  •  360", (0, -171.5, 128), 11, ivory)
    box("Deck pull", (0, -166, 140), (48, 4, 8), blue, 1.9)
    text("V e l o c e", (0, -168, 140), 9, gold, italic=0.25)
    for y in (-145, -139, -133):
        box("Hatch vent", (0, y, 146.1), (80, 3, 1.4), black, 0.6)
    # A single hinged filler cap sits on the left rear wing.
    disk("Filler seal", (-107, -110, 139), 9.4, 4, black, X, 32)
    disk("Filler flange", (-109.5, -110, 139), 8.6, 2, silver, X, 32)
    disk("Filler cap", (-110.6, -110, 139), 6.8, 1.5, steel, X, 32)
    box("Filler latch", (-111.4, -110, 139), (2.5, 13, 3), silver, 1)


def veloce_gt():
    section("05 | Veloce GT • coachwork")
    blue = enamel("Lapis blue", "2449b1", 0.36, 0.22, "Coach")
    gold = enamel("Champagne pinstripe", "ffbf59", 0.53, 0.26)
    shell(
        "Touring monocoque",
        [
            (108, 99, -162, 170, 23),
            (112, 102, -165, 173, 24),
            (117, 104, -167, 174, 24),
            (138, 104, -167, 174, 24),
            (143, 99, -165, 170, 25),
            (146, 89, -156, 163, 26),
        ],
        blue,
        0.52,
        2.5,
        8,
    )
    saddles(101)
    _greenhouse(blue)
    _front(blue, gold)
    _doors(blue, gold)
    section("06 | Veloce GT • rear coachwork")
    _tail(blue, gold)
