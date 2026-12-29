"""Deployed RC undercarriage in the same drawing coordinates as the airframe.

The wheelbase, track and radii follow the three-view. The machined oleos, hub
vents and side stays are visual estimates from the Skymaster gear set and
the Prime Portal walkaround. Only steering and wheel spin have pivots.
"""

from math import cos, sin, tau

from kit import D, Group, pivot


def _vent_ring(g, center, side, r, w, count):
    """Mill a ring of recessed ports, sharing the sector edges between holes."""
    x, y, h = center
    vertices, faces = [], []
    pitch = tau / count

    def point(depth, u, v):
        vertices.append((x + side * depth * w, y + r * u, h + r * v))
        return len(vertices) - 1

    def polar(depth, a, radius):
        return point(depth, radius * cos(a), radius * sin(a))

    # Each hole sits in a curved octagonal cell. Two layers give the
    # opening a slight countersink above the dark backing plate.
    rings = []
    for d in (0.38, 0.74):
        rings.append(
            [
                [
                    None if k == 1 and j % 2 else polar(d, j * pitch / 2, rad)
                    for k, rad in enumerate((0.34, 0.46, 0.565))
                ]
                for j in range(count * 2)
            ]
        )

    for i in range(count):
        a = (i + 0.5) * pitch
        loops = []
        for layer, (d, hole) in enumerate(((0.38, 0.050), (0.74, 0.059))):
            u, v, z = (rings[layer][j % (2 * count)] for j in (2 * i, 2 * i + 1, 2 * i + 2))
            cell = [u[0], v[0], z[0], z[1], z[2], v[2], u[2], u[1]]
            bore = []
            for j in range(8):
                b = a + (5 - j) * tau / 8
                bore.append(point(d, 0.46 * cos(a) + hole * cos(b), 0.46 * sin(a) + hole * sin(b)))
            for j in range(8):
                faces.append((cell[j - 1], cell[j], bore[j], bore[j - 1]))
            loops.append(bore)
        for j in range(8):
            faces.append((loops[0][j - 1], loops[1][j - 1], loops[1][j], loops[0][j]))
        for j in (2 * i, 2 * i + 1):
            k = (j + 1) % (2 * count)
            for edge in (0, 2):
                faces.append(
                    (rings[0][j][edge], rings[0][k][edge], rings[1][k][edge], rings[1][j][edge])
                )

        # A steel fastener halfway between the ports.
        u, v = y + r * 0.46 * cos(i * pitch), h + r * 0.46 * sin(i * pitch)
        g.rod("alloy", (x + side * 0.70 * w, u, v), (x + side * 0.80 * w, u, v), 0.032 * r, 6)
    g.mesh("white", vertices, faces, smooth=False)


def _wheel(name, center, r, w, outside, parent=None):
    hub = pivot(f"wheel_{name}_spin", "gear", center, parent=parent)
    g = Group(f"Wheel_{name}", "gear", hub)
    x, y, h = center
    nose = name == "nose"
    n = 36 if nose else 44

    def turn(material, profile, segments=n):
        g.lathe(material, center, (outside, 0, 0), [(u * w, v * r) for u, v in profile], n=segments)

    def shaft(material, a, b, radius, segments=24):
        g.rod(
            material, (x + outside * a * w, y, h), (x + outside * b * w, y, h), r * radius, segments
        )

    # The two shallow circumferential grooves are cut into the crown.
    sidewall = [
        (0.67, 0.602),
        (0.82, 0.63),
        (0.945, 0.69),
        (1, 0.776),
        (0.976, 0.846),
        (0.87, 0.92),
        (0.70, 0.967),
        (0.50, 0.99),
        (0.34, 0.997),
        (0.31, 0.973),
        (0.25, 0.973),
        (0.22, 0.998),
    ]
    turn("rubber", sidewall + [(0, 1)] + [(-a, b) for a, b in reversed(sidewall)])
    turn(
        "white",
        [
            (-0.86, 0.616),
            (0.86, 0.616),
            (0.90, 0.604),
            (0.88, 0.578),
            (0.79, 0.548),
            (-0.79, 0.548),
            (-0.88, 0.578),
            (-0.90, 0.604),
        ],
    )
    shaft("graphite", -0.42, 0.42, 0.57, 32)
    shaft("white", -0.73, 0.735, 0.357, 32)
    shaft("alloy", -0.78, 0.82, 0.206)
    shaft("graphite", -0.83, 0.88, 0.147)
    shaft("alloy", -0.87, 0.94, 0.085, 8)
    _vent_ring(g, center, outside, r, w, 8 if nose else 12)
    if nose:
        _vent_ring(g, center, -outside, r, w, 8)
    else:
        shaft("white", -0.66, -0.33, 0.57, 32)
        turn(
            "alloy",
            [(-0.64, 0.23), (-0.78, 0.23), (-0.80, 0.416), (-0.74, 0.45), (-0.64, 0.45)],
            28,
        )
    g.finish()


def _panel(g, material, sections):
    """Solid door or strap lofted through successive four-corner sections."""
    faces = [(3, 2, 1, 0)]
    for k in range(0, 4 * (len(sections) - 1), 4):
        for j in range(4):
            a, b = k + j, k + (j + 1) % 4
            faces.append((a, b, b + 4, a + 4))
    faces.append(tuple(range(4 * len(sections) - 4, 4 * len(sections))))
    g.mesh(material, [p for section in sections for p in section], faces, smooth=False)


def _door(g, stations):
    # Each entry specifies the outer edges across the airframe, station and height.
    _panel(
        g,
        "light",
        [
            [(x, y + d, z) for x, d in ((a, -0.7), (b, -0.7), (b, 0.7), (a, 0.7))]
            for a, b, y, z in stations
        ],
    )
    for edge in (0, 1):
        a, b, y, z = stations[0]
        x = (a, b)[edge] * 0.78 + (b, a)[edge] * 0.22
        g.box("alloy", (x, y - 0.75, z - 3.82), (3.7, 1.24, 7.52), 0.42)
        g.rod("steel", (x - 2.25, y - 1, z - 1.8), (x + 2.25, y - 1, z - 1.8), 0.94, 10)
        for dz in (-4, -6.3):
            g.rod("graphite", (x, y - 1.65, z + dz), (x, y - 0.92, z + dz), 0.44, 6)
        for a, b, y, z in stations[1:]:
            x = (a, b)[edge] * 0.89 + (b, a)[edge] * 0.11
            g.rod("steel", (x, y - 1.53, z), (x, y - 0.4, z), 0.51, 8)
    for edge in (0, 1):
        g.tube(
            "white",
            [(s[edge] * 0.89 + s[1 - edge] * 0.11, s[2] - 0.75, s[3]) for s in stations],
            0.63,
            6,
        )
    for a, b, y, z in stations[1:-1]:
        g.rod("white", (a * 0.9 + b * 0.1, y - 0.75, z), (b * 0.9 + a * 0.1, y - 0.75, z), 0.67, 6)


def _scissors(g, x, low, knee, high, width):
    """Flat forged links on two sides of the piston and their cross pins."""
    for a, b in ((low, knee), (knee, high)):
        for side in (-1, 1):
            off = x + side * width
            _panel(
                g,
                "white",
                [
                    [
                        (off + dx, y + dy, z)
                        for dx, dy in ((-0.77, -2), (0.77, -2), (0.77, 2), (-0.77, 2))
                    ]
                    for y, z in (a, b)
                ],
            )
    for y, z in (low, knee, high):
        g.rod("white", (x - width - 1, y, z), (x + width + 1, y, z), 1.6, 10)
        g.rod("steel", (x - width - 1.35, y, z), (x + width + 1.35, y, z), 0.85, 8)


def _main(g, side):
    *center, radius = D["wheels"][0 if side < 0 else 1]
    _wheel("left" if side < 0 else "right", center, radius, 10, side)

    # A dark false well follows the underside of each gear sponson. It
    # overlaps the shell and narrows where the nacelle tapers into the wing.
    for lane in (-1, 1):
        sections = []
        for y, z, half in (
            (456, -42, 12),
            (500, -39, 14),
            (520, -36, 14),
            (540, -32, 14),
            (560, -27, 13),
            (577, -22.75, 12),
        ):
            sections.append(
                [
                    (side * 182 + lane * d, y, z + h)
                    for d, h in ((-0.1, 4), (half, 5), (half, 0.4), (-0.1, -0.9))
                ]
            )
        _panel(g, "dark", sections)
        # Curved returns stand below the shallow liner. The inboard pair
        # carries a clipped service run with unions at the forward bulkhead.
        for dx, dz, r, mat in (
            (0, -1.9, 2.28, "light"),
            (1.58, -3.15, 0.84, "alloy"),
            (2.61, -1.46, 0.74, "steel"),
        ):
            g.tube(
                mat,
                [(x - lane * dx, st, h + dz) for x, st, h in (row[2] for row in sections)],
                r,
                10,
            )
        # A dark step under the rolled return frames the recessed liner.
        _panel(
            g,
            "graphite",
            [
                [
                    (x - lane * dx, st, h + dz)
                    for dx, dz in ((0.7, 0.25), (3.7, 0.55), (3.55, -2.15), (1.35, -3.1))
                ]
                for x, st, h in (row[2] for row in sections)
            ],
        )
        for row in sections[1:-1]:
            x, st, h = row[2]
            g.rod("steel", (x - lane * 0.4, st, h - 3.31), (x - lane * 0.4, st, h - 4.38), 0.56, 8)
        if lane == -side:
            for dx in (4.12, 6.53):
                path = [(x - lane * dx, st, h - 2.29) for x, st, h in (row[2] for row in sections)]
                g.tube("black", path, 0.69, 8)
                x, st, h = path[0]
                g.rod("brass", (x, st, h), (x, st + 4, h + 0.34), 1.14, 6)
                x, st, h = path[-1]
                g.rod("brass", (x, st - 4, h - 0.95), (x, st + 0.38, h + 0.13), 1.11, 6)
                g.rod("steel", (x, st, h), (x, st, h + 2.42), 1.19, 8)
            for row in sections[1:-1]:
                x, st, h = row[2]
                g.box("alloy", (x - 4.71 * lane, st, h - 2.81), (8, 1.8, 1.2), 0.3)
        for row in (sections[0], sections[2], sections[-1]):
            x, y, z = row[2]
            g.rod("light", (x, y, z - 1.67), (side * 182, y, z - 2.62), 1.35)
    for dy in (465, 484):
        z = -43.25 + (dy - 456) * 3 / 44
        g.box("light", (side * 182, dy, z), (11, 12, 2.9), 0.47)
        for dx in (-3.6, 3.6):
            g.rod(
                "steel", (side * 182 + dx, dy, z - 1.79), (side * 182 + dx, dy, z - 0.78), 0.75, 6
            )
    _door(
        g,
        [
            (side * a, side * b, y, z)
            for a, b, y, z in (
                (168, 196, 579, -16),
                (168, 196, 578, -31),
                (168, 196, 575, -49),
                (170, 194, 572, -62),
            )
        ],
    )
    _door(
        g,
        [
            (side * a, side * b, y, z)
            for a, b, y, z in (
                (164, 173, 572, -62),
                (164, 173, 567, -75),
                (165, 173, 559, -87),
                (166, 173, 549, -97),
            )
        ],
    )
    leg_x = side * D["leg_offset"]
    g.rod("steel", (leg_x, 547, -57), (side * 180, 575, -48), 0.87, 8)
    g.rod("white", (side * 167, 579, -23), (side * 197, 579, -23), 1.55)

    # Brace and hinge housing, oleo, piston and axle.
    g.rod("white", (leg_x, 547, -19), (leg_x, 547, -68), 6, 18, 4.6)
    g.rod("white", (leg_x, 517, -28), (leg_x, 545, -56), 4, 12, 2.8)
    g.rod("white", (leg_x, 534, -46), (leg_x, 546, -57), 4.1)
    g.rod("white", (leg_x - 6, 542, -54), (leg_x + 6, 542, -54), 4.7, 16)
    g.rod("steel", (leg_x - 6.3, 542, -54), (leg_x + 6.3, 542, -54), 2.6)
    g.rod("alloy", (leg_x - 6.6, 542, -54), (leg_x + 6.6, 542, -54), 1.55, 6)
    for h, radius, length, mat in (
        (-35, 6.1, 1.7, "steel"),
        (-41, 5.9, 0.9, "red"),
        (-60, 5.3, 1.3, "graphite"),
        (-67, 5.1, 7.2, "rubber"),
        (-74, 5.2, 4, "white"),
        (-77.9, 3.2, 20.5, "chrome"),
    ):
        g.rod(mat, (leg_x, 547, h), (leg_x, 547, h - length), radius, 16)
    g.rod("white", (leg_x - side * 5, 547, -98.5), (side * 178, 547, -98.5), 4.35, 16)
    g.rod("steel", (leg_x - side * 5.5, 547, -98.5), (leg_x, 547, -98.5), 2.1, 8)
    _scissors(g, leg_x, (549, -98.5), (563, -88), (550, -76), 3.4)

    # The flexible brake lines leave a loop by the inboard end of the axle.
    for d in (-1, 1):
        g.tube(
            "graphite",
            [
                (side * a, y + 1.4 * d, z)
                for a, y, z in (
                    (169, 537, -20),
                    (163, 540, -32),
                    (162, 546, -46),
                    (161, 547, -55),
                    (163, 547, -68),
                    (163, 547, -77),
                    (162, 553, -86),
                    (161, 557, -94),
                    (161, 555, -100),
                    (163, 550, -103),
                    (168, 546, -103),
                    (174, 544, -100),
                )
            ],
            0.54,
            6,
        )
    for z in (-65, -75):
        g.rod("alloy", (side * 162, 547, z), (leg_x, 547, z), 2.1, 8)


def _nose(g):
    from body import section

    # Keep the moulded gear kit in its original fixture coordinates. Locate
    # the entire bay, steering shaft and fork from the same tire centre.
    *center, radius = D["wheels"][2]
    dx = center[0] - 10
    well = len(g.verts)
    # Two transverse returns follow the curved lower skin at the forward end.
    for a, b in ((-2.5, 10), (10, 22.5)):
        _panel(
            g,
            "steel",
            [
                [(a, st, -22), (b, st, -22), (b, st, -26), (a, st, -26)]
                for st in (102.5, 110, 125, 145, 180, 205, 249.5)
            ],
        )
    for x in (-2, 22):
        g.box("light", (x, 176, -25), (2.3, 148, 6.2), 0.64)
        g.rod("alloy", (x, 103, -28), (x, 248, -28), 0.91, 10)
    for y in (106, 142, 186, 242):
        g.box("alloy", (10, y, -26), (23, 1.3, 2.1), 0.41)
    for x in (2, 5):
        g.tube(
            "black",
            [(x + 6, 106, -26.4), (x + 2, 110, -26.7), (x, 116, -26.8), (x, 241, -26.8)],
            0.65,
            8,
        )
        g.rod("brass", (x, 118, -26.9), (x, 122, -26.9), 0.94, 8)
    g.box("dark", (15, 148, -26.05), (9, 63, 1.12), 0.4)
    for y in (122, 172):
        for x in (12, 18):
            g.rod("alloy", (x, y, -27.45), (x, y, -25.4), 0.53, 6)
    for y in (116, 152, 194, 233):
        g.box("white", (3.5, y, -26.5), (6, 1.8, 2.1), 0.3)
    _door(
        g,
        [
            (-4, 24, 246, -20),
            (-4, 24, 243, -37),
            (-4, 24, 240, -51),
            (-4, 24, 237, -65),
            (1, 20, 235, -76),
            (2, 20, 233, -87),
        ],
    )
    _panel(
        g,
        "light",
        [
            [(x, y, z) for x, z in ((21, -17), (22.3, -17), (26, h), (24.7, h))]
            for y, h in ((100, -36), (107, -40), (163, -48), (166, -48))
        ],
    )
    for h, start, end in ((-26, 22.5, 22), (-33, 23.8, 23)):
        g.rod("white", (start, 102, h), (end, 165, h), 0.84, 8)
    # Hem, seal, hinge barrels and flush screw heads on the small door.
    edge = [(100, -36), (107, -40), (163, -48), (166, -48)]
    g.tube("alloy", [(25.44, st, h + 0.21) for st, h in edge], 0.8, 10)
    g.tube("steel", [(25.45, st, h + 2.85) for st, h in edge], 0.41, 8)
    for st in (105, 112, 136, 156, 163):
        h = -40 - (st - 107) / 7 if st >= 107 else -36 - (st - 100) * 4 / 7
        g.rod("alloy", (24.6, st, h + 1.63), (26.26, st, h + 1.63), 0.48, 8)
    for st in (111, 151):
        g.rod("steel", (22.98, st - 5, -27), (22.98, st + 5, -27), 1.38, 10)
        g.box("alloy", (22.51, st, -28.5), (2.4, 5.3, 4.2), 0.39)
    for index in range(well, len(g.verts)):
        x, st, z = g.verts[index]
        width, b, h, n = section(st)
        keel = (b + h - (h - b) * (1 - (abs(x + dx) / width) ** n) ** (1 / n)) / 2
        g.verts[index] = (x + dx, st, z + (keel + 25) * max(0, min(1, (z + 48) / 19)))
    fixed = len(g.verts)
    g.rod("white", (10, 204, -20), (10, 204, -59), 4.8, 16, 4.2)
    g.rod("white", (10, 232, -22), (10, 211, -55), 3.3, 12, 2.1)
    g.rod("white", (10, 205, -54), (10, 217, -46), 3.5)
    g.rod("steel", (4, 212, -49), (16, 212, -49), 1.55, 8)
    g.rod("alloy", (9, 213, -49), (9, 236, -69), 0.86, 8)
    g.rod("steel", (10, 204, -55), (10, 204, -60), 5.2, 16)
    # Single forward lamp and bezel on the fixed upper leg.
    g.rod("graphite", (10, 202, -45), (10, 196, -45), 5.7, 20)
    # Spun reflector, separate bulb and front cover sit inside the bezel.
    g.lathe(
        "chrome",
        (10, 196, -45),
        (0, -1, 0),
        [
            (-0.5, 5.29),
            (1.66, 5.29),
            (2, 4.94),
            (1.86, 4.62),
            (0.42, 2.2),
            (0.22, 1.03),
            (-0.5, 1.03),
        ],
        32,
    )
    g.ball("lamp", (10, 195.4, -45), (1.37, 1.12, 1.37), 20, 10)
    g.ball("glass", (10, 194.29, -45), (4.86, 0.76, 4.86), 32, 10)
    g.verts[fixed:] = [(x + dx, y, h) for x, y, h in g.verts[fixed:]]
    steer = pivot("nose_steering", "gear", (center[0], center[1], -59), axis=(0, 0, 1))
    fork = Group("Nose_fork", "gear", steer)
    fork.rod("white", (10, 204, -59), (10, 204, -64), 4.9, 16)
    fork.rod("chrome", (10, 204, -63), (10, 204, -83), 2.8, 16)
    _scissors(fork, 10, (205, -81), (222, -75), (207, -61), 3)
    fork.box("white", (14.5, 204, -82), (15, 8, 6), 1)
    _panel(
        fork,
        "white",
        [
            [(a, 204 - w, h), (b, 204 - w, h), (b, 204 + w, h), (a, 204 + w, h)]
            for h, a, b, w in (
                (-80.6, 15, 20.25, 3.52),
                (-86, 18, 21.65, 3.48),
                (-104, 18.4, 21.8, 3),
                (-109, 18, 22, 4),
            )
        ],
    )
    fork.rod("white", (14, 204, -109), (22.3, 204, -109), 4.3, 16)
    fork.rod("alloy", (22, 204, -109), (22.9, 204, -109), 2.8, 12)
    fork.rod("graphite", (22.6, 204, -109), (23.2, 204, -109), 1.45, 6)
    fork.verts = [(x + dx, y, h) for x, y, h in fork.verts]
    fork.finish()
    _wheel("nose", center, radius, 7, -1, steer)


def build():
    fixed = Group("Undercarriage", "gear")
    for side in (-1, 1):
        _main(fixed, side)
    _nose(fixed)
    fixed.finish()
