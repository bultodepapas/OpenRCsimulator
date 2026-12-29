"""Scale cockpit visible through the closed canopy, in drawing units.

The Skymaster A-10 ARF Pro gallery (image7 DSC00029 / DSC00030) sets the
panel and console layout. The Ejection Site's A-10 ACES II photographs
inform the headbox, paired breakers, restraint webbing and side pulls.
All interior dimensions are visual estimates. The instruments are static.
"""

from math import cos, pi, sin

from kit import Group
from body import smooth


def _prism(group, mat, loop, offset):
    """Extrude a simple outline with the same correspondence at both ends."""
    back = [(x + offset[0], y + offset[1], z + offset[2]) for x, y, z in loop]
    group.grid(mat, [loop, back], smooth=False)


def _dial(g, index, x, z, radius, angle):
    # One closed insert with a printed front and an unpainted edge.
    # Corresponds to paint.instrument_sheet, viewed looking forward.
    n = 24
    g.rod("steel", (x, 171.8, z), (x, 172.9, z), radius, n)
    u, v = 1126 + 36 * (index % 3), 35 + 42 * (index // 3)
    ring = [(cos(k * 2 * pi / n), sin(k * 2 * pi / n)) for k in range(n)]
    r = radius * 0.89
    points = [(x + r * a, y, z + r * b) for y in (172.8, 173) for a, b in ring]
    points.append((x, 173, z))
    faces = [tuple(reversed(range(n)))]
    for k in range(n):
        j = (k + 1) % n
        faces.extend([(k, j, n + j, n + k), (2 * n, n + k, n + j)])
    g.mesh(
        lambda face: "skin" if face[0] == 2 * n else "black",
        points,
        faces,
        smooth=False,
        uv=[(u + a * 16, v - b * 16) for a, b in ring] * 2 + [(u, v)],
    )
    if index == 0:
        g.box("white", (x, 173.04, z), (5.3, 0.13, 0.19))
        g.box("white", (x, 173.05, z), (0.17, 0.14, 2.1))
        return
    g.rod(
        "white",
        (x, 173, z),
        (x + radius * 0.67 * cos(angle), 173.06, z + radius * 0.67 * sin(angle)),
        0.22,
        6,
        r2=0.08,
    )
    g.rod("red", (x, 172.98, z), (x, 173.25, z), 0.31, 8)


def _instruments():
    g = Group("Cockpit_flight_deck", "core")
    brow = [
        (-23.5, 58),
        (-22.5, 64),
        (-20, 68.5),
        (-16, 71.6),
        (-12, 73),
        (12, 73),
        (16, 71.6),
        (20, 68.5),
        (22.5, 64),
        (23.5, 58),
    ]
    brow = list(smooth(brow, 4))
    panel = [(-23.5, 43)] + brow + [(23.5, 43)]
    _prism(g, "graphite", [(x, 147, z) for x, z in panel], (0, 25, 0))
    # The curved coaming overhangs the gauge faces.
    rim = [(x, 146, z + 1.1) for x, z in brow]
    rim += [(x * 0.93, 146, z - 0.9) for x, z in reversed(brow)]
    g.grid("black", [rim, [(x, 175, z) for x, _, z in rim]])
    g.tube("rubber", [(0.98 * x, 175, z) for x, z in brow], 0.72, n=8)

    g.box("steel", (0, 171.8, 59.7), (10.6, 0.75, 21.4), bevel=0.3)
    _dial(g, 0, 0, 64.2, 4.9, 0)
    _dial(g, 1, 0, 54, 4.65, 1)
    for index, (x, z, r, a) in enumerate(
        [
            (-9.8, 65, 3.9, 2.3),
            (-9, 56.7, 3.6, 2.8),
            (-16.8, 56.7, 3.8, 1.3),
            (9, 66.8, 3.55, 2.2),
            (9, 59.1, 3.5, 3.6),
            (8.5, 52.5, 2.4, 2.6),
            (14, 52.5, 2.4, 0.4),
            (19.5, 52.5, 2.4, 1.1),
        ],
        start=2,
    ):
        _dial(g, index, x, z, r, a)

    # Right-hand display with a stepped trace and two caution lights.
    g.box("black", (16.9, 172.4, 61.4), (8.1, 1.1, 10.7), bevel=0.45)
    g.box("lcd", (16.9, 173, 61.4), (6.8, 0.3, 9.3), bevel=0.12)
    for k in range(4):
        g.box("phosphor", (15, 173.15, 62.2 + k), (2.0, 0.1, 0.18))
    g.tube(
        "phosphor",
        [(14, 173.15, 59), (16, 173.15, 60), (17.5, 173.15, 59.6), (19.7, 173.15, 63)],
        0.12,
        n=5,
    )
    for i, color in enumerate(["red", "orange"]):
        g.box(color, (-18 + 2.3 * i, 172.2, 64), (1.7, 0.6, 0.95))
    for side in (-1, 1):
        # Mount the legend strip against the panel beneath the switch caps.
        x0 = 13.85 * side
        v = 326 if side < 0 else 366
        corners = [(-1, 1), (1, 1), (1, -1), (-1, -1)]
        g.mesh(
            lambda f: "skin" if min(f) == 4 else "black",
            [(x0 + i * 8.225, y, 47 + j * 2.45) for y in (171.9, 172.48) for i, j in corners],
            [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)]
            + [(3, 2, 1, 0), (4, 5, 6, 7)],
            smooth=False,
            uv=[(1162 + 49 * i, v - 15 * j) for i, j in corners] * 2,
        )
        for i in range(7):
            x = side * (6.8 + i * 2.35)
            g.box("white", (x, 172.6, 47.5), (1.45, 0.6, 0.5))
            g.box(("phosphor", "red", "white", "blue")[i % 4], (x, 172.5, 46.5), (1, 0.55, 0.82))
    g.box("black", (0, 169, 36), (11, 7, 20), bevel=0.7)
    for i in range(4):
        g.box("steel", (0, 172.5, 35 + 2 * i), (8.2, 0.55, 0.62))

    # HUD combiner leans towards the windscreen. The struts sit on the hood.
    g.box("graphite", (0, 162, 75), (15, 11, 3), bevel=0.7)
    g.rod("lcd", (0, 162, 76.2), (0, 162, 76.8), 4.3, 16)
    for s in (-1, 1):
        g.rod("black", (6 * s, 166, 76), (6 * s, 160, 88.3), 0.59, 8)
        g.rod("black", (6 * s, 158, 76), (6 * s, 162, 84), 0.45, 8)
    pane = [
        (-6, 165.1, 78),
        (6, 165.1, 78),
        (6, 160.6, 87),
        (4.7, 159.95, 88.3),
        (-4.7, 159.95, 88.3),
        (-6, 160.6, 87),
    ]
    _prism(g, "glass", pane, (0, 0.22, 0))
    g.finish()


def _consoles():
    g = Group("Cockpit_side_consoles", "core")
    for s in (-1, 1):
        x = 19.35 * s
        g.box("graphite", (x, 207, 38), (9.1, 74, 24.4), bevel=0.55)
        for j in range(6):
            y = 178 + 11.25 * j
            g.box("black", (x, y, 50.2), (8.2, 10.7, 0.6))
            if s == -1 and j in (1, 2):
                continue
            # Knurled selectors with index stripes, collared toggles and fuses.
            if (s == 1 and j in (1, 4)) or (s == -1 and j == 5):
                for d in (-2.43, 2.43):
                    g.rod("steel", (x, y + d, 50.32), (x, y + d, 50.84), 2.15, 16)
                    g.rod("rubber", (x, y + d, 50.75), (x, y + d, 52), 1.65, 12)
                    g.rod("white", (x, y + d, 52), (x + s * 1.32, y + d + 0.55, 52), 0.18, 6)
                continue
            for k in range(3):
                st = y + 3.1 * (k - 1)
                g.rod("steel", (x - 1.9, st, 50.32), (x - 1.9, st, 50.97), 1.08, 6)
                g.rod("alloy", (x - 1.9, st, 50.76), (x - 1.9, st + 0.5 * s, 52.26), 0.34, 8)
                g.rod(
                    "white",
                    (x - 1.9, st + 0.36 * s, 51.85),
                    (x - 1.9, st + 0.65 * s, 52.75),
                    0.49,
                    8,
                )
                if j == 0:
                    g.box(("red", "olive", "phosphor")[k], (x + 1.53, st, 50.7), (2.45, 1.61, 0.61))
                else:
                    g.rod("graphite", (x + 1.63, st, 50.37), (x + 1.63, st, 51.2), 1.13, 10)
                    g.rod(
                        "red" if k == 1 and j == 3 else "alloy",
                        (x + 1.63, st, 51),
                        (x + 1.63, st, 51.38),
                        0.71,
                        8,
                    )
        g.box("rubber", (x, 239, 51), (8.3, 9.5, 2), bevel=0.7)
    # Pair of linked throttle grips at the left shoulder of the stick.
    g.box("steel", (-19.35, 194.7, 51), (7.1, 19.5, 2.8), bevel=0.75)
    for x in (-20.8, -17.9):
        g.box("rubber", (x, 194.7, 52.4), (1.6, 15, 0.4))
        g.rod("alloy", (x, 195, 52), (x, 192, 56.5), 0.78, 7)
        g.rod("black", (x - 1.4, 192, 56.5), (x + 1.4, 192, 56.5), 1.85, 10)
    g.rod("red", (-22.15, 192, 56.5), (-22.5, 192, 56.5), 0.68, 8)
    g.rod("rubber", (0, 194, 25.9), (0, 194, 34), 4.8, 12, r2=2)
    g.rod("black", (0, 194, 33), (0, 193, 55), 1.12, 10)
    g.rod("steel", (0, 193, 50), (0, 193, 51), 1.9, 10)
    g.box("rubber", (0, 193, 56), (4.3, 4.1, 8.7), bevel=1.05)
    g.rod("red", (1, 194, 58.5), (1, 195.5, 58.5), 0.69, 8)
    g.finish()


def _webbing(g, path, width=2.55, depth=0.35):
    """Sweep flat shoulder webbing between the two sides of the seat."""
    profile = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    rows = [
        [(x + side * width / 2, y + front * depth / 2, z) for side, front in profile]
        for x, y, z in path
    ]
    g.grid("khaki", rows, smooth=False)


def _seat():
    g = Group("Cockpit_ACES_II", "core")
    g.box("steel", (0, 221, 37), (26.4, 34, 22.4), bevel=1.5)
    g.box("rubber", (0, 222, 48.3), (24.7, 33.5, 3.6), bevel=1.4)
    g.box("olive", (0, 222, 50.1), (24.3, 33.0, 4.6), bevel=1.65)
    # Backrest and parallel guide rails lean aft together.
    _prism(
        g,
        "graphite",
        [(-11.8, 232, 42), (-11.8, 243, 42), (-11.8, 250, 88), (-11.8, 239, 88)],
        (23.6, 0, 0),
    )
    for i in range(-3, 4):
        x = i * 3.15
        _prism(
            g,
            "olive",
            [
                (x - 1.53, 227.8, 51),
                (x - 1.53, 235, 51),
                (x - 1.53, 239, 83),
                (x - 1.53, 232.6, 83),
            ],
            (3.06, 0, 0),
        )
    g.box("olive", (0, 235.6, 82.3), (21.8, 6.7, 4), bevel=1)
    g.box("steel", (0, 243.8, 93), (15, 13.2, 18.4), bevel=1.15)
    g.box("rubber", (0, 237, 94), (13.4, 5.6, 12.8), bevel=1.55)
    g.box("graphite", (0, 243.8, 101.5), (12.2, 10.2, 3.1), bevel=1.45)
    # Stencilled headbox placard faces the rear glazing.
    g.box("black", (0, 250.4, 94), (10.6, 0.45, 6.8))
    face = [(x, y, h) for y in (250.57, 250.74) for x, h in ((-5, 97), (5, 97), (5, 91), (-5, 91))]
    sides = [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)]
    g.mesh(
        lambda f: "skin" if min(f) == 4 else "black",
        face,
        sides + [(0, 1, 2, 3), (4, 5, 6, 7)],
        smooth=False,
        uv=[(1110, 235), (1210, 235), (1210, 295), (1110, 295)] * 2,
    )
    for s in (-1, 1):
        g.rod("alloy", (s * 10, 243, 43), (s * 10, 250, 89.5), 1.15, 8)
        g.box("graphite", (10 * s, 244, 85), (4, 12, 7), bevel=0.95)
        _prism(g, "steel", [(s * 7, 238, 95), (s * 9.2, 237, 103), (s * 7, 237, 102)], (0, 8, 0))
        g.rod("alloy", (7 * s, 242, 99), (12 * s, 236, 97), 0.47, 7)
        g.rod("black", (12 * s, 236, 97), (12 * s, 234, 97), 0.55, 7)
        # The upper webbing splits at the shoulder and rejoins at the latch.
        _webbing(
            g,
            [
                (2 * s, 237.2, 86),
                (2.7 * s, 233.1, 84.8),
                (3 * s, 231.8, 83),
                (3.5 * s, 230.9, 80),
                (3.7 * s, 230.4, 77),
                (3.8 * s, 229.2, 75),
                (4 * s, 228.4 + s * 0.65, 71),
                (4 * s, 227.8, 67),
                (3.7 * s, 228, 64),
            ],
        )
        _webbing(
            g,
            [
                (9 * s, 238.4, 87),
                (9.2 * s, 233.8, 85.7),
                (9.3 * s, 231.9, 84),
                (9.9 * s, 229.5, 76 + s),
                (8.5 * s, 227.6 + 0.7 * s, 70),
                (6.7 * s, 227.2, 67.5),
                (4 * s, 228, 65),
            ],
        )
        for x, y, z in [(3.7, 230.4, 77), (4, 228, 65)]:
            # Open adjuster frame with a strip of webbing folded around its bar.
            for edge in (-1, 1):
                g.box("alloy", (s * x, y - 0.39, z + 1.03 * edge), (3.85, 1.02, 0.47), 0.1)
                g.box("alloy", (s * x + edge * 1.69, y - 0.39, z), (0.51, 1, 2.31), 0.1)
            g.box("steel", (s * x, y - 0.52, z), (3.5, 0.85, 0.49), 0.08)
            g.box("khaki", (s * x, y - 0.96, z), (2.52, 0.3, 0.74), 0.09)
        # The loose lap straps fold differently across the pad and meet under the lock.
        lap = []
        for dx, y, z, tilt in [
            (11.5, 225, 51.3, 0.12),
            (9.6, 224.2, 52.35, 0.16),
            (7.2, 222 + s, 52.54, 0.06),
            (5.6, 220.8 + s, 53.42 + 0.45 * s, -0.12),
            (3.8, 219.8, 52.63, -0.04),
            (1.3, 218.1, 52.56, 0),
        ]:
            lap.append(
                [
                    (s * dx, y + dy, z + tilt * dy + dz)
                    for dy, dz in [(-1.6, 0), (1.6, 0), (1.6, 0.51), (-1.6, 0.51)]
                ]
            )
        g.grid("khaki", lap, smooth=False)
        # U-shaped side pulls and alternating grip bands.
        x = s * 12.9
        g.tube(
            "yellow",
            [
                (x, 205, 47),
                (x, 205, 53),
                (x, 206.5, 55),
                (x, 211.5, 55),
                (x, 213, 53),
                (x, 213, 47),
            ],
            0.7,
            n=8,
        )
        for y in (207, 209, 211):
            g.rod("black", (x, y - 0.4, 55), (x, y + 0.4, 55), 0.75, 8)
    g.box("alloy", (0, 218.1, 53.45), (5.2, 3.8, 1.5), bevel=0.42)
    g.rod("rubber", (0, 218.1, 54), (0, 218.1, 54.45), 1.35, 12)
    # Seat-side oxygen bottle, two clips and hose.
    g.rod("olive", (-13.2, 239, 61), (-13.2, 241.7, 78.4), 1.82, 12)
    g.ball("olive", (-13.2, 241.7, 78.4), (1.82, 1.82, 1.82), n=10, m=5)
    for z in (63, 74):
        y = 239 + (z - 61) * 0.155
        g.rod("alloy", (-13.2, y, z), (-13.2, y + 0.23, z + 1.5), 1.95, 12)
    g.tube(
        "rubber",
        [(-13.2, 239, 62), (-13, 237, 59), (-13, 234, 60), (-13, 230, 71), (-10, 230, 73)],
        0.48,
        n=7,
    )
    g.finish()


def _rear_shelf():
    g = Group("Cockpit_aft_shelf", "core")
    g.box("graphite", (0, 269, 77), (47.8, 32.2, 6.2), bevel=0.75)
    g.box("black", (0, 254, 50), (47.8, 4.3, 49), bevel=0.75)
    for s in (-1, 1):
        g.box("steel", (s * 12, 266, 82.6), (14, 18.5, 5.4), bevel=0.9)
        for k in range(6):
            g.box("black", (s * 12, 261 + k * 2, 85.3), (10, 0.85, 0.35))
        g.tube(
            "rubber",
            [(6 * s, 248, 91), (6 * s, 255, 91), (8 * s, 259, 90), (9 * s, 261, 85)],
            0.9,
            n=8,
        )
    g.finish()


def build():
    _instruments()
    _consoles()
    _seat()
    _rear_shelf()
