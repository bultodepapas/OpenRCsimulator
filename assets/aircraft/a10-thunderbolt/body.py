"""Loft the boat tail, shoulder, real cockpit opening and framed glazing."""

from math import pi, sin, cos
from kit import Group, D


def smooth(table, steps=3):
    """Shape-preserving Hermite interpolation over nonuniform stations."""
    slopes = [
        [(y - x) / (b[0] - a[0]) for x, y in zip(a[1:], b[1:])] for a, b in zip(table, table[1:])
    ]
    deriv = [slopes[0]]
    for p, q in zip(slopes, slopes[1:]):
        deriv.append([2 * x * y / (x + y) if x * y > 0 else 0 for x, y in zip(p, q)])
    deriv.append(slopes[-1])
    for i, (a, b) in enumerate(zip(table, table[1:])):
        width = b[0] - a[0]
        for j in range(steps):
            t = j / steps
            yield [a[0] + t * width] + [
                u + (v - u) * t * t * (3 - 2 * t) + width * t * (1 - t) * ((1 - t) * du - t * dv)
                for u, v, du, dv in zip(a[1:], b[1:], deriv[i], deriv[i + 1])
            ]
    yield table[-1]


def ellipse(t, n):
    x, z = sin(t), cos(t)
    s = (abs(x) ** n + abs(z) ** n) ** (-1 / n)
    return x * s, z * s


def hull():
    g = Group("Fuselage", "core")
    rows = list(smooth(D["body"]))
    verts, faces, uv = [], [], []
    n = 64
    for i, (s, r, b, h, e) in enumerate(rows):
        for k in range(n):
            a = k * 2 * pi / n
            x, z = ellipse(a, e)
            verts.append((x * r, s, (b + h + (h - b) * z) / 2))
            uv.append((10 + s, min(k, n - k) * 180 / (n // 2)))
            if i and not (145 < s <= 285 and (k < 5 or k >= n - 5)):
                a, b0 = (i - 1) * n, i * n
                l = (k + 1) % n
                faces.append((a + k, b0 + k, b0 + l, a + l))
    faces.extend([tuple(range(n)), tuple(range(len(verts) - n, len(verts)))])
    # Follow the boundary left by the ten missing strips. Close the recess with
    # side walls and a floor so the outside still forms a single solid.
    first, last = [next(i for i, row in enumerate(rows) if row[0] == s) for s in (145, 285)]
    edge = [first * n + k % n for k in range(-5, 5)]
    edge += [i * n + 5 for i in range(first, last)]
    edge += [last * n + k % n for k in range(5, -5, -1)]
    edge += [i * n + n - 5 for i in range(last, first, -1)]
    floor = len(verts)
    for i, p in enumerate(edge):
        x, s, _ = verts[p]
        verts.append((x, s, 26))

        faces.append((edge[i - 1], p, floor + i, floor + (i - 1) % len(edge)))
    # The walls and floor use a solid finish.
    faces.append(tuple(range(floor, len(verts))))

    def chart(f):
        # Polar islands preserve the angular markings without squeezing
        # a full strip into the last few tenths of a millimetre at each pole.
        ends = [verts[j][1] for j in f]
        if max(ends) <= 21 or min(ends) >= 1058:
            center = 1017 if max(ends) <= 21 else 1103

            def cap(j):
                r = rows[j // n][1] * 1.65
                angle = 2 * pi * (j % n) / n
                return 888 + r * sin(angle), center - r * cos(angle)

            return [cap(j) for j in f]
        v = 10 if sum(verts[j][0] for j in f) < 0 else 210
        return [(uv[j][0], uv[j][1] + v) for j in f]

    g.mesh(lambda f: "graphite" if max(f) >= floor else "skin", verts, faces, uv=chart)
    g.finish()


HULL = list(smooth(D["body"]))


def section(s):
    for a, b in zip(HULL, HULL[1:]):
        if a[0] <= s <= b[0]:
            return [v + (w - v) * (s - a[0]) / (b[0] - a[0]) for v, w in zip(a[1:], b[1:])]
    raise ValueError(s)


def skin_height(s, x):
    w, b, h, e = section(s)
    return (b + h + (h - b) * (1 - (abs(x) / w) ** e) ** (1 / e)) / 2


HOOD = [
    # station, half width, top height, top station offset
    (102, 18, 56.5, 0),
    (110, 22, 61, 0),
    (126, 25, 74, 0),
    (149, 28, 92, -4),
    (172, 29.5, 110, -10),
    (191, 30, 116.5, -15),
    (207, 30.5, 121, -11),
    (226, 30, 121.6, -6),
    (248, 29, 118, -3),
    (272, 27.8, 113, 0),
    (295, 25.4, 105.5, 0),
    (315, 22.35, 96.65, 0),
]


def hood_rings():
    return list(smooth(HOOD, 4))


def canopy():
    glass = Group("Canopy_Plexiglass", "canopy")
    frame = Group("Canopy_Fairing", "canopy")
    table = hood_rings()
    meeting = table.index(list(HOOD[5]))

    # Make the forward center pane planar up to the windscreen posts. Blend
    # its section into the round bubble aft of the meeting bow.
    def profile(row, k, shrink=0):
        s, w, top, lean = row
        b = skin_height(s, w) - 0.64
        x, z = ellipse(k * pi / 32, 2.34)
        blend = max(0, min(1, (209 - s) / 18))
        flat = 1 if abs(k) <= 4 else z / ellipse(pi / 8, 2.34)[1]
        z += blend * (flat - z)
        if s <= 191:
            top = 56.5 + (s + lean - 102) * 60 / 74
        return (x * (w - shrink), s + lean * z, b + (top - b - shrink) * z)

    def arch(row, thick=0):
        return [profile(row, k, thick) for k in range(-16, 17)]

    glass.grid("glass", [arch(r) + arch(r, 0.48)[::-1] for r in table])
    glass.finish()
    for i in (0, meeting, len(table) - 1):
        p = arch(table[i])
        if i == meeting:
            # Keep the flat forward pane under a rounded crown strip.
            p = [(x, y, z + 2.12 * max(0, 1 - (x / 12.15) ** 2)) for x, y, z in p]
            frame.tube("black", p, 2.38, 12)
            frame.tube("dark", [(x * 1.024, s, z + 0.6) for x, s, z in p], 1.87, 12)
        else:
            # At either foot the arch flattens almost flush to the hull.
            # Sweep vertically over the transverse stations to avoid folding
            # a circular section back on itself at the two small end radii.
            for mat, depth, width, lift in (("black", 1.6, 2.35, 0), ("dark", 1.27, 2.12, 0.78)):
                rows = []
                for x, st, z in p:
                    rows.append(
                        [
                            (
                                x * (1.035 if mat == "black" else 1.046),
                                st + width * cos(k * pi / 6),
                                z + lift + depth * sin(k * pi / 6),
                            )
                            for k in range(12)
                        ]
                    )
                frame.grid(mat, rows)
        if i == meeting:
            # Place each head radially on its own section of the painted bow.
            # A constant lift hides the fasteners where the hoop is vertical.
            for j in range(2, len(p) - 2, 2):
                x, st, z = p[j]
                dx = (p[j + 1][0] - p[j - 1][0]) * 1.024
                dz = p[j + 1][2] - p[j - 1][2]
                norm = (dx**2 + dz**2) ** 0.5
                center = (x * 1.024 - 1.77 * dz / norm, st, z + 0.6 + 1.77 * dx / norm)
                frame.ball("alloy", center, (0.56, 0.56, 0.56), 10, 6)
    for sign in (-1, 1):
        # The foot of the sill follows the exterior mould line at both edges.
        rail = []
        rows = []
        for s, w, _, _ in table:
            z = skin_height(s, w)
            rail.append((sign * w, s, z + 1.67))
            rows.append(
                [
                    (sign * (w + d), s, skin_height(s, w + d) + h)
                    for d, h in (
                        (-1.55, -1.8),
                        (3.6, -1.8),
                        (3.6, 0.54),
                        (2.94, 1.22),
                        (1.6, 2.16),
                        (0, 2.76),
                        (-1.55, 2.66),
                    )
                ]
            )
        frame.grid("dark", rows)
        frame.tube("black", [(x - sign * 0.46, s, z + 1) for x, s, z in rail], 0.75, 8)
        for x, s, z in rail[1:-1]:
            w = abs(x) + 2.61
            frame.ball("alloy", (sign * w, s, skin_height(s, w) + 1.41), (0.46, 0.53, 0.46), 8, 4)
        divider = [profile(row, sign * 4) for row in table[: meeting + 1]]
        frame.tube("graphite", divider, 1.52, 10)
        frame.tube("dark", [(x * 1.028, s - 0.26, z + 0.56) for x, s, z in divider], 1.39, 10)
        for x, s, z in divider[2:-1:2]:
            frame.ball("alloy", (x + sign * 0.45, s - 1.25, z + 1.5), (0.41, 0.41, 0.41), 8, 4)
    frame.finish()


def equipment():
    g = Group("Nose_and_antennas", "core")
    # Cosmetic perforated muzzle shroud and the very short offset chin fairing.
    x, z = -5.5, -18
    g.grid(
        "light",
        [
            [(x + w * u, s, h + d * v) for u, v in [ellipse(k * pi / 12, 3.2) for k in range(24)]]
            for s, w, h, d in [
                (15, 7.5, -17, 8),
                (28, 9, -12, 13),
                (51, 12, -12, 13),
                (78, 14, -12, 15),
            ]
        ],
    )
    g.rod("graphite", (x, 0.6, z), (x, 22, z), 7.36, 40)
    g.lathe(
        "steel", (x, 0, z), (0, 1, 0), [(0, 6.65), (0, 7.26), (0.6, 7.65), (2, 7.65), (2, 6.6)], 40
    )
    g.rod("black", (x, 0.23, z), (x, 1, z), 1.25)
    for i in range(7):
        a = 2 * pi * i / 7
        xx, zz = x + 4.36 * sin(a), z + 4.36 * cos(a)
        g.rod("alloy", (xx, 0.16, zz), (xx, 1, zz), 1.62)
        g.rod("black", (xx, 0.09, zz), (xx, 0.45, zz), 1.31)
        for s in (5.3, 11.7):
            dx, dz = sin(a), cos(a)
            g.rod("black", (x + 6.8 * dx, s, z + 6.8 * dz), (x + 7.48 * dx, s, z + 7.48 * dz), 2.12)
    for sign in (-1, 1):
        g.rod("steel", (sign * 5, 762, 22), (sign * 5, 779, -13), 1.32, 8, 0.68)
        for s, w, h in [(32, 24.2, 5), (360, 44, 43), (366, 41, 68), (695, 42, 51)]:
            g.ball("dark", (sign * w, s, h), (3, 8 if s > 40 else 4.2, 3.8), 16, 8)
        g.ball("graphite", (sign * 26, 31, 5), (2, 3.1, 2.7))
        # Five external fittings in the tail cap (rc14 and walk12).
        # Tilt the outer bezels to follow the narrowing aft body.
        origin = (sign * 11.5, 1066, 29)
        axis = (sign * 0.7, 0.714, 0)
        g.lathe(
            "dark",
            origin,
            axis,
            [(-3, 4.9), (1.6, 4.9), (2.1, 4.55), (2.1, 3.66), (2.7, 3.42), (2.7, 3.02), (-3, 3.02)],
            24,
        )
        g.rod("steel", origin, (sign * 13.74, 1068.284, 29), 3.16, 24)
        g.ball("graphite", (sign * 13.7, 1068.24, 29), (2, 2, 2.66), 18, 10)
        for j in range(10):
            t = j * pi / 5
            g.ball(
                "alloy",
                (sign * (12.91 + 3 * cos(t)), 1067.44 - 2.94 * cos(t), 29 + 4.23 * sin(t)),
                (0.29, 0.29, 0.29),
                6,
                4,
            )
        g.rod("steel", (sign * 3.16, 1072, 30.14), (sign * 3.16, 1075.68, 30.14), 1.22, 14)
        g.ball("glass", (sign * 3.16, 1075.66, 30.14), (1.1, 1.03, 1.1), 14, 8)
        g.ball("graphite", (sign * 3.16, 1075.68, 30.14), (0.92, 0.87, 0.92), 14, 8)
        # The contrasting pull sits inside the painted recess at 80 degrees.
        w, b, h, e = section(258)
        u, v = ellipse(80 * pi / 180, e)
        x0 = sign * w * u
        z0 = (b + h + (h - b) * v) * 0.5
        g.box("graphite", (x0, 258, z0), (1.42, 11.2, 7.2), 0.62)
        g.box("black", (x0 + sign * 0.7, 258, z0), (0.48, 9.7, 5.9), 0.21)
        for st in (254.5, 261.5):
            g.rod("alloy", (x0 + sign * 0.6, st, z0), (x0 + sign * 1.4, st, z0), 0.74, 8)
        g.rod("yellow", (x0 + sign * 1.31, 254.3, z0), (x0 + sign * 1.31, 261.7, z0), 0.64, 10)

        if sign < 0:
            # Stepped moulded port cheek piece with two returns and a narrow
            # forward-facing opening. rc17 shows this flange in profile.
            g.box("dark", (-44.32, 310, 12), (3.98, 27, 21), 1.32)
            g.box("light", (-46.33, 313, 12), (4.78, 13.1, 19.6), 1.43)
            g.box("dark", (-45.12, 302, 15.4), (2.83, 9.52, 12.14), 1.25)
            for h0 in (4, 8, 12, 16, 20):
                g.rod("steel", (-48.24, 308.4, h0), (-48.98, 308.4, h0), 0.35, 8)
            # Loft a shorter rectangular rolled lip around the step.
            g.grid(
                "light",
                [
                    [
                        (-49.4 + u * w, st, 15.6 + v * d)
                        for u, v in [ellipse(k * pi / 12, 4) for k in range(24)]
                    ]
                    for st, w, d in [
                        (298.8, 3.1, 4),
                        (299.44, 3.69, 4.54),
                        (307, 3.53, 4.42),
                        (309, 3.13, 4.02),
                        (309, 2.45, 3.16),
                        (299.29, 2.54, 3.33),
                    ]
                ],
                loop=True,
            )
            g.box("graphite", (-49.4, 301.8, 15.6), (5.65, 2.45, 7.35), 1.05)
            g.box("black", (-49.4, 300.78, 15.6), (5.23, 1.02, 6.85), 0.46)
        else:
            # Place the flange downstream of the throat. The backed liner
            # keeps the aperture dark right up to its annular edge.
            g.box("dark", (45.26, 314, 12), (6.42, 18, 15), 2)
            mouth = (51, 299, 14)
            axis = (-5, 21, 0)
            g.lathe(
                "light",
                mouth,
                axis,
                [
                    (0, 5.23),
                    (0.3, 5.79),
                    (1.12, 6.15),
                    (5, 5.97),
                    (15, 4.78),
                    (22, 2.9),
                    (22, 2.2),
                    (5, 4.76),
                    (0.45, 4.85),
                ],
                32,
            )
            g.lathe(
                "graphite", mouth, axis, [(0.24, 5.01), (3.4, 4.96), (3.4, 4.45), (0.25, 4.64)], 32
            )
            g.rod("black", (50.62, 300.596, 14), (49.34, 306, 14), 4.82, 32, 4.44)
    g.lathe(
        "dark",
        (0, 1070, 29),
        (0, 1, 0),
        [(0, 5.54), (3.4, 5.56), (4.48, 5.31), (4.68, 4.86)],
        32,
        False,
    )
    g.rod("alloy", (0, 1074.4, 28.5), (0, 1075.89, 28.5), 2.13, 24, 1.94)
    g.ball("lamp", (0, 1076, 28.5), (1.8, 1.83, 1.8), 20, 10)
    g.ball("glass", (0, 1076, 28.5), (1.97, 2, 1.97), 20, 10)
    for s, h, depth, sweep in [
        (336, skin_height(336, 0) - 0.65, 8, 1.5),
        (421, skin_height(421, 0) - 0.65, 18, 2),
        (812, -6, -28, 2),
        (840, -5, -24, 16),
        (867, -3, -28, 14),
        (303, -23, -14, 1),
    ]:
        sign = 1 if depth > 0 else -1
        g.grid(
            "light",
            [
                [
                    (u * w, s + v * l, h + dz * sign)
                    for u, v in [ellipse(k * pi / 10, 3) for k in range(20)]
                ]
                for dz, w, l in [(-1, 3.65, 10.2), (1.36, 3.65, 10.2), (1.96, 2.85, 9.38)]
            ],
        )
        g.grid(
            "dark",
            [
                [
                    (1.4 * sin(a), s + dy + w * cos(a), h + dz)
                    for a in [j * pi / 8 for j in range(16)]
                ]
                for dz, dy, w in [(0, 0, 8), (depth * 0.88, sweep, 5), (depth, sweep, 4)]
            ],
        )
    g.rod("graphite", (0, 724, -7), (0, 728, -17), 5, 16, 6)
    g.rod("steel", (0, 728, -16), (0, 732, -20), 6, 16, 5.5)
    g.rod("black", (0, 732, -19), (0, 733, -21), 4.9, 16)
    # Built-up avionics dome and beacon pedestals on the sloping spine.
    for s, r in ((365, 16.5), (471, 6.3), (631, 8.66)):
        z = skin_height(s, 0)
        axis = (0, 0.055, 1)
        g.lathe(
            "dark",
            (0, s, z),
            axis,
            [(-2, r), (0.55, r), (0.82, 0.96 * r), (1, 0.73 * r), (1.7, 0.71 * r), (2, 0.65 * r)],
            32,
            False,
        )
        if s == 365:
            g.lathe(
                "light",
                (0, s, z),
                axis,
                [(0.7, 13.1), (1.78, 12.5), (2.14, 9.88), (3.45, 8.32), (4.82, 4.8), (5.25, 3.5)],
                32,
                False,
            )
            g.ball("dark", (0, s, z + 4.32), (3.64, 3.64, 2.6), 18, 10)
            for i in range(24):
                a = i * pi / 12
                g.ball(
                    "steel",
                    (14.66 * cos(a), s + 14.66 * sin(a), z + 0.61 - 0.8 * sin(a)),
                    (0.36, 0.36, 0.32),
                    8,
                    4,
                )
        elif s == 471:
            g.ball("red", (0, s, z + 1.85), (3.8, 3.8, 2.82), 20, 10)
            g.ball("glass", (0, s, z + 1.85), (4, 4, 3.12), 20, 10)
        else:
            g.ball("light", (0, s, z + 0.52), (6.3, 6.3, 2.18), 18, 8)
    g.finish()


def build():
    hull()
    canopy()
    equipment()
