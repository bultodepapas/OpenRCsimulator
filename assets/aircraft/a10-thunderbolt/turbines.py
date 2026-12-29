"""Scale display fans recessed into the nacelles. No motor or thrust model."""

from math import pi, cos, sin, tau
from kit import Group, D
from body import smooth, ellipse


def engine(center, side):
    x, s, h = center
    sign = 1 if x > 0 else -1
    g = Group("TF34_" + side, "engine")
    # Pylon chord increases inboard to blend the nacelle into the shoulder.
    rows = []
    for t, a, b, z, w in smooth(
        [
            (29, 590, 902, 52, 9),
            (43, 610, 895, 52, 6),
            (49, 619, 874, 52, 5),
            (55, 635, 852, 52, 4.5),
            (61.5, 657, 827, 52, 4),
        ],
        4,
    ):
        rows.append(
            [
                (sign * t, (a + b) / 2 - 0.5 * (b - a) * v, z + w * u)
                for u, v in [ellipse(k * pi / 16, 3.6) for k in range(32)]
            ]
        )
    g.grid("dark", rows)

    def polar(st, r, angle):
        return x + sign * r * sin(angle), st, h - 0.048 * (st - s) + r * cos(angle)

    def rake(st, height):
        # The outer nozzle cut advances at the crown. Only the aft sleeve
        # and matching return follow the rake, leaving the core concentric.
        f = max(0, min(1, (st - s - 195) / 24))
        return st - f * (1.5 + 2.5 * (height - h + 10.5) / 33.8)

    def ring(st, r, n=64):
        return [polar(st, r, j * tau / n) for j in range(n)]

    shell = list(
        smooth(
            [
                (s - 4, 40.4),
                (s - 3, 44.3),
                (s, 47.2),
                (s + 6, 49.4),
                (s + 15, 50.7),
                (s + 43, 51.1),
                (s + 134, 51.2),
                (s + 170, 49.1),
                (s + 195, 43.7),
                (s + 214, 36.2),
                (s + 219, 33.8),
            ],
            3,
        )
    )
    # Fold the front edge back into a bellmouth and give the rear a thin wall.
    section = shell + [
        (s + 219, 31.8),
        (s + 201, 35.7),
        (s + 160, 42),
        (s + 60, 42),
        (s + 38, 37.8),
        (s + 12, 36),
        (s + 4, 36.4),
        (s, 37.2),
        (s - 2.8, 38.6),
    ]
    rows = [[(u, rake(st, z), z) for u, st, z in ring(*row)] for row in section]
    n = len(rows[0])
    v = [p for row in rows for p in row]
    faces = []
    for i in range(len(section)):
        k, l = i * n, ((i + 1) % len(section)) * n
        for j in range(n):
            a = (j + 1) % n
            faces.append((k + j, k + a, l + a, l + j))

    def uv(f):
        seam = f[0] % n == n - 1
        return [(12 + v[j][1] - 620, 956 + 262 * ((j % n or (n if seam else 0)) / n)) for j in f]

    def finish(f):
        # Only the outside unwraps along the station axis. The annular cut
        # and the inside return carry solid finishes all the way to the lip.
        strip = f[0] // n
        if strip < len(shell) - 1:
            return "skin"
        if strip == len(shell) - 1:
            return "steel"
        return "graphite" if strip >= len(section) - 3 else "black"

    g.mesh(finish, v, faces, uv=uv)
    # Inner intake liner. Dark backing stops light leaking through the dummy fan.
    g.grid(
        "alloy",
        [
            ring(s + u, r)
            for u, r in [
                (2, 36.95),
                (2.3, 36.45),
                (4, 36),
                (11, 35.55),
                (23, 36.2),
                (23.4, 36.42),
                (23.8, 36.25),
                (42, 37.2),
                (42, 39.4),
                (4, 38),
            ]
        ],
        loop=True,
    )
    g.rod("black", (x, s + 42, h - 1.8), (x, s + 46, h - 2), 39, 64)
    hub = (x, s + 31, h - 1.45)
    # Cambered blades, stagger and twist change across the radius.
    for i in range(28):
        rows = []
        for r, twist, chord in [
            (11, 0, 6.8),
            (19, 0.07, 8.1),
            (30, 0.135, 9.3),
            (36.7, 0.18, 10.5),
        ]:
            points = []
            for k in range(8):
                t = 0.5 * cos(k * pi / 4)
                a = tau * i / 28 + twist + t * chord / r
                points.append(
                    (
                        x + r * sin(a),
                        s + 30 + t * (11 - r * 0.1) + 0.48 * sin(k * pi / 4) + 3 * t * t,
                        hub[2] + r * cos(a),
                    )
                )
            rows.append(points)
        g.grid("steel", rows)
    g.lathe("graphite", hub, (0, 1, 0), [(-7, 12), (-6, 13.6), (8, 14.2), (13, 14)], 48, False)
    g.lathe(
        "alloy",
        hub,
        (0, 1, 0),
        [(-15, 0.85), (-14.9, 3), (-14, 6.1), (-12, 9.1), (-9, 11.4), (-6, 12.3), (-4.8, 12.4)],
        48,
        False,
    )
    g.rod("steel", (x, s + 15, hub[2]), (x, s + 18, hub[2]), 2.4, 16)
    for j in range(8):
        a = tau * j / 8
        g.ball(
            "graphite",
            (x + 7.3 * sin(a), s + 18.14, hub[2] + 7.3 * cos(a)),
            (0.59, 0.74, 0.59),
            8,
            4,
        )
    # Separate hot-section skins, exhaust cone and dark bore.
    aft = (x, s + 212, h - 10.1)
    for material, prof in [
        (
            "steel",
            [
                (-18, 35),
                (-3, 33),
                (4, 31.6),
                (6, 31),
                (6.3, 30.7),
                (6.3, 30.2),
                (6, 29.9),
                (-18, 31),
            ],
        ),
        (
            "burnt",
            [
                (-14, 19.6),
                (4, 18.8),
                (16, 15.6),
                (18, 15.1),
                (18.25, 14.85),
                (18.25, 14.35),
                (18, 14.1),
                (-14, 16),
            ],
        ),
    ]:
        first = len(g.verts)
        g.lathe(material, aft, (0, 1, 0), prof, 48)
        if material == "steel":
            g.verts[first:] = [(u, rake(st, z), z) for u, st, z in g.verts[first:]]
    g.rod("black", (x, s + 192, aft[2]), (x, s + 199, aft[2]), 38, 48)
    g.lathe("graphite", aft, (0, 1, 0), [(-16, 10), (0, 8), (10, 5), (17, 1.7)], 32, False)
    # Flattened vanes bridge the two exhaust rings. Bury both ends in metal.
    for j in range(14):
        rows = []
        for r, u, sweep in [(18.3, 208, 0), (31.5, 206, 0.13)]:
            a = tau * j / 14 + sweep
            rows.append(
                [
                    (x + r * sin(a) + w * cos(a), s + u + dy, aft[2] + r * cos(a) - w * sin(a))
                    for w, dy in [(0, -3), (0.6, -2), (0.7, 1), (0, 3), (-0.7, 1), (-0.6, -2)]
                ]
            )
        g.grid("steel", rows)

    def radius(st):
        # Interpolate the actual ring samples, including the aft taper.
        for (a, ra), (b, rb) in zip(shell, shell[1:]):
            if a <= st <= b:
                return ra + (rb - ra) * (st - a) / (b - a)
        raise ValueError(f"Outside cowl at station {st}")

    # Sweep a shallow half-round cover over the crown. Its skirt reaches
    # below the skin at every section, even where the cowl starts to taper.
    rows = []
    for u, width, rise in smooth(
        [
            (49, 0.9, 0.16),
            (52, 4, 0.8),
            (62, 6.8, 1.8),
            (80, 7.5, 2.1),
            (134, 7.5, 2.1),
            (152, 6, 1.6),
            (159, 3.2, 0.6),
            (161, 0.85, 0.15),
        ]
    ):
        r = radius(s + u)
        row = []
        for k in range(16):
            a = k * tau / 16
            lift = (rise + 0.12 if k <= 4 or k >= 12 else 0.75) * cos(a) - 0.12
            row.append(polar(s + u, r + lift, width * sin(a) / r))
        rows.append(row)
    g.grid("dark", rows)

    # Recessed latch handles on curved doubler plates at both cowl seams.
    # Coordinates follow the perimeter of the outboard and lower panels.
    for st in (s + 25, s + 177):
        for angle in (1.67, 2.67):
            # Curved bed, inset handle and four coaming returns. Stagger the
            # radial offsets at the corner joints to avoid coplanar faces.
            for mat, center_s, arc, length, width, lift in [
                ("steel", 0, 0, 6.6, 5.6, 0.19),
                ("graphite", 0, 0, 4.05, 0.87, 0.34),
                ("dark", 0, -3.37, 6.56, 2.17, 0.73),
                ("dark", 0, 3.37, 6.56, 2.17, 0.73),
                ("dark", -5.44, 0, 1.14, 1.32, 0.65),
                ("dark", 5.44, 0, 1.14, 1.32, 0.65),
            ]:
                rows = []
                for d in (center_s - length, center_s, center_s + length):
                    r = radius(st + d)
                    rows.append(
                        [
                            polar(st + d, r + z, angle + (arc + t * width) / r)
                            for t, z in [
                                (-1, -0.37),
                                (-1, lift - 0.16),
                                (-0.84, lift),
                                (0.84, lift),
                                (1, lift - 0.16),
                                (1, -0.37),
                            ]
                        ]
                    )
                g.grid(mat, rows)
            for d in (-5, 0, 5):
                r = radius(st + d)
                for edge in (-4, 4):
                    a = angle + edge / r
                    g.rod("alloy", polar(st + d, r + 0.31, a), polar(st + d, r + 0.93, a), 0.46, 8)
    g.rod("steel", (x, s + 146, h - 55), (x, s + 149, h - 64), 1.65)
    g.finish()


def build():
    for c, side in zip(D["fan_centers"], ("left", "right")):
        engine(c, side)
