"""Electric MT8 installation. Work in chassis millimetres until the final node offset."""

from math import cos, hypot, sin, tau

from bisonte_suspension import ALLOY, BLACK, TEAL, turn

WHITE, GRAPHITE, MOTOR, WRAP, INSULATION = 5, 10, 17, 18, 22


def extend_tray(positions):
    """Match the left 160 mm battery tray, retaining the 1 mm end bevels."""
    corners = [
        i for i, (x, y, z) in enumerate(positions) if x > 0.043 and y < 0.0001 and 0.038 < abs(z) < 0.041
    ]
    assert len(corners) == 96
    for i in corners:
        x, y, z = positions[i]
        positions[i] = (x, y, z + (0.04 if z > 0 else -0.04))


def casing(part, material, x, z, width, depth, base, top, corner=4, lip=1):
    """Moulded case with clipped corners and a highlight around its upper edge."""

    def outline(h, inset):
        w, d = width / 2 - inset, depth / 2 - inset
        r = corner - inset / 2
        return [
            (x + u, h, z + v)
            for u, v in (
                (w, -d + r),
                (w, d - r),
                (w - r, d),
                (-w + r, d),
                (-w, d - r),
                (-w, -d + r),
                (-w + r, -d),
                (w - r, -d),
            )
        ]

    rings = [outline(base, 0), outline(top - lip, 0), outline(top, lip)]
    part.face(material, rings[0], (0, -1, 0))
    for a, b in zip(rings, rings[1:]):
        for i, (u, _, v) in enumerate(a):
            part.face(material, [a[i - 1], a[i], b[i], b[i - 1]], (u - x, 1, v - z))
    part.face(material, rings[-1], (0, 1, 0))


def cable(part, material, controls, radius, reference, steps=12):
    """Sweep a jacket along a cubic bend. The reference axis stays transverse to the run."""

    def cross(a, b):
        return [a[i - 2] * b[i - 1] - a[i - 1] * b[i - 2] for i in range(3)]

    def unit(v):
        length = hypot(*v)
        return [x / length for x in v]

    points, normals, indices = part.surfaces[material]
    for i in range(steps + 1):
        t = i / steps
        k = 1 - t
        p = [
            sum(c * q for c, q in zip(row, (k**3, 3 * t * k * k, 3 * t * t * k, t**3)))
            for row in zip(*controls)
        ]
        tangent = [(b - a) * k * k + 2 * (c - b) * t * k + (d - c) * t * t for a, b, c, d in zip(*controls)]
        u = unit(cross(tangent, reference))
        v = unit(cross(tangent, u))
        start = len(points)
        for j in range(8):
            angle = j * tau / 8
            normal = tuple(round(a * cos(angle) + b * sin(angle), 9) for a, b in zip(u, v))
            points.append(tuple(round(c + radius * n, 7) / 1000 for c, n in zip(p, normal)))
            normals.append(normal)
            if i:
                a, b = start + j, start + (j + 1) % 8
                indices.extend((a - 8, b - 8, b, a - 8, b, a))


def socket(part, x, y, z):
    part.boss(ALLOY, (x, y, z), 2.35, 1, 1, 8)
    part.boss(BLACK, (x, y + 1, z), 1.2, 0.15, 1, 6)


def pack(part, side):
    x = 74 * side
    casing(part, BLACK, x, 0, 54, 152, 0, 5)
    casing(part, WRAP, x, 0, 50, 148, 5, 42, 5, 2)
    # Raised end stops and a removable longitudinal latch, offset so the
    # connector pair remains accessible without disturbing the clamp.
    latch = x - 9 * side
    for sign in (-1, 1):
        part.box(BLACK, (latch, 23, sign * 77), (17, 46, 5))
        part.box(GRAPHITE, (x + 8 * side, 14, sign * 76), (18, 28, 4))
        for dz in (-51, 51):
            part.box(BLACK, (x + sign * 26, 11, dz), (2, 20, 21))
    casing(part, BLACK, latch, 0, 14, 158, 42, 48, 3)
    casing(part, GRAPHITE, latch, 0, 8, 123, 48, 50, 2, 0.6)
    part.box(TEAL, (latch, 48.8, -69), (12, 2, 11))
    for z in (-72, -69, -66):
        part.box(BLACK, (latch, 50, z), (9, 0.65, 1))
    socket(part, latch, 48, 70)
    # Original charge motif and diagonals, without an invented capacity.
    label = x + 11 * side
    part.box(BLACK, (label, 42.1, -7), (20, 0.3, 108))
    for z in (-54, -47, -40):
        part.face(WHITE, [(label + u, 42.4, z + v) for u, v in [(-8, 0), (8, 5), (8, 8), (-8, 3)]], (0, 1, 0))
    for shape in [[(-7, 6), (2, -12), (2, 1)], [(7, -6), (-2, 12), (-2, -1)]]:
        part.face(WHITE, [(label + u, 42.4, v - 6) for u, v in shape], (0, 1, 0))
    for i in range(4):
        part.box(TEAL, (label, 42.5, 18 + i * 6), (13, 0.6, 4))


def motor(part):
    # The delivered gearbox roof is y=60. Seat the plate there, with the
    # can bolted on the rear face and the pinion under a removable guard.
    part.box(ALLOY, (0, 85, -40), (52, 50, 8))
    casing(part, BLACK, 0, -53, 58, 18, 60, 103, 5, 2)
    turn(part, GRAPHITE, [(-64, 16), (-62, 18), (-60, 18), (-60, 1), (-64, 1)], (0, 89, 0), 2, 20)
    part.boss(ALLOY, (0, 89, -64), 6, -2, 2, 6)
    for x in (-20, 20):
        for y in (62, 96):
            part.boss(ALLOY, (x, y, -62), 3, -1.4, 2, 8)
            part.boss(BLACK, (x, y, -63.4), 1.45, -0.3, 2, 6)
    center = (0, 89, 0)
    turn(part, MOTOR, [(-36, 20), (-33, 22), (37, 22), (40, 20), (40, 1), (-36, 1)], center, 2, 28)
    for z in (-30, -25, -20, -15, -10, -5, 0, 5, 10, 15, 20, 25, 30):
        turn(part, ALLOY, [(z, 24.5), (z + 1.65, 24.5), (z + 1.65, 22), (z, 22)], center, 2, 24)
    turn(part, BLACK, [(40, 20), (44, 20), (47, 17), (47, 1), (40, 1)], center, 2, 24)
    for i in range(6):
        angle = (i + 0.5) * tau / 6
        part.boss(ALLOY, (round(14 * cos(angle), 6), round(89 + 14 * sin(angle), 6), 47), 1.7, 1, 2, 6)


def speed_control(part):
    # Transverse bridge above the rear shaft and below the tower braces.
    part.box(TEAL, (0, 60, 86), (90, 4, 58))
    casing(part, GRAPHITE, 0, 86, 62, 56, 62, 85)
    casing(part, BLACK, 0, 86, 64, 56, 85, 89)
    for side in (-1, 1):
        for i in range(7):
            part.box(ALLOY, (side * 28, 93, 71 + i * 6.5), (6, 8, 2))
        for z in (64, 108):
            socket(part, side * 42, 62, z)
    # Recessed seven-blade cooling fan behind a protective grille.
    turn(part, GRAPHITE, [(89, 22), (99, 22), (100, 21), (100, 18), (89, 18)], (0, 0, 91), 1, 24)
    part.boss(TEAL, (0, 89, 91), 6.3, 8)
    for i in range(7):
        a = i * tau / 7
        blade = [
            (round(r * cos(a + b), 6), y, round(91 + r * sin(a + b), 6))
            for r, b, y in [(5, 0, 95), (17, 0.24, 96), (17, 0.65, 92), (5, 0.55, 92)]
        ]
        part.face(ALLOY, blade, (0, 1, 0))
    for x in range(-15, 16, 5):
        part.box(BLACK, (x, 100, 91), (1.9, 2, 2 * (20**2 - x * x) ** 0.5))
    part.box(BLACK, (0, 100, 91), (40, 2, 2.2))
    # Three motor phase leads leave the endbell and bend into the ESC.
    for x, material in [(-10, BLACK), (0, WHITE), (10, INSULATION)]:
        part.boss(BLACK, (x, 100, 43), 3.8, 11, 1)
        part.boss(ALLOY, (x, 89, 64), 4, 5)
        cable(part, material, [(x, 110, 43), (x, 129, 43), (x, 126, 64), (x, 93, 64)], 2.65, (1, 0, 0))


def harness(part, side):
    # One two-pole inline disconnect above each frame rail.
    for z, material in [(78, INSULATION), (86, BLACK)]:
        x = side * (81 if z == 78 else 90)
        part.boss(BLACK, (x, 42, 58), 3.9, 6)
        cable(
            part, material, [(x, 47, 58), (x, 80, 58), (side * 72, 76, z), (side * 59, 76, z)], 2.5, (0, 0, 1)
        )
        cable(
            part,
            material,
            [(side * 43, 76, z), (side * 38, 76, z), (side * 36, 76, z), (side * 30, 76, z)],
            2.5,
            (0, 0, 1),
            steps=1,
        )
    part.box(BLACK, (side * 51, 76, 82), (18, 12, 18))
    part.box(TEAL, (side * 51, 76, 82), (2, 13, 19))
    for d in (-5, 5):
        part.box(GRAPHITE, (side * 51 + d, 82, 82), (3, 2, 12))


def receiver(part):
    part.box(TEAL, (0, 60, -93), (90, 4, 46))
    casing(part, BLACK, 0, -93, 65, 40, 62, 80)
    casing(part, GRAPHITE, 0, -93, 67, 42, 80, 84)
    for x in (-27, 27):
        for z in (-108, -78):
            socket(part, x, 84, z)
    casing(part, BLACK, 0, -93, 34, 20, 84, 87, 3)
    part.box(INSULATION, (-5, 88, -93), (12, 3, 11))
    part.boss(TEAL, (10, 87, -93), 2.4, 1.3)
    for x in (-42, 42):
        for z in (-108, -78):
            socket(part, x, 62, z)
    for z in (-37, 30):
        part.box(BLACK, (38, 66, z), (5, 5, 4))
    # A low, clipped signal lead follows the inside of the right frame rail.
    cable(part, BLACK, [(32, 72, -88), (37, 72, -88), (36, 66, -84), (36, 66, -70)], 1.6, (0, 1, 0))
    cable(part, BLACK, [(36, 66, -70), (36, 66, -36), (36, 66, 28), (36, 66, 51)], 1.6, (0, 1, 0), steps=1)
    cable(part, BLACK, [(36, 66, 51), (36, 66, 59), (34, 72, 67), (30, 72, 67)], 1.6, (0, 1, 0))


def build(part):
    motor(part)
    receiver(part)
    speed_control(part)
    for side in (-1, 1):
        pack(part, side)
        harness(part, side)
    # Propulsion's authored local origin is 60 mm above the chassis datum.
    for positions, _, _ in part.surfaces.values():
        positions[:] = [(x, y - 0.060, z) for x, y, z in positions]
