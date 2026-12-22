"""MT8 direct-acting shock pairs. Dimensions in mm in the delivered rig frame."""

from math import cos, hypot, sin, tau

BLACK, TEAL, ALLOY, STEEL, CHROME, SPRING = 2, 8, 9, 11, 13, 14


def turn(part, material, profile, center=(0, 0, 0), axis=1, count=12):
    """Closed lathe section (axial distance, radius), outside in increasing axial order."""
    part.surfaces.setdefault(material, ([], [], []))
    rays = [(round(cos(i * tau / count), 10), round(sin(i * tau / count), 10)) for i in range(count)]

    def vector(height, radius, i):
        u, v = rays[i % count]
        xyz = (height, u * radius, v * radius)
        return tuple(xyz[j - axis] for j in range(3))

    def ring(h, r):
        return [tuple(round(a + b, 8) for a, b in zip(center, vector(h, r, i))) for i in range(count)]

    for (a, r), (b, s) in zip(profile, profile[1:] + profile[:1]):
        u, v = ring(a, r), ring(b, s)
        # Smooth around the barrel while retaining hard lathe shoulders.
        length = hypot(r - s, b - a)
        normals = [vector((r - s) / length, (b - a) / length, i) for i in range(count)]
        for i in range(count):
            part.face(material, [u[i - 1], u[i], v[i], v[i - 1]], normals[i])
            part.surfaces[material][1][-4:] = [normals[i - 1], normals[i], normals[i], normals[i - 1]]


def coil(part):
    # One close-wound turn at either end of seven working turns. The rig
    # scales the entire wire axially about the top seat as the arms move.
    points, normals, indices = part.surfaces.setdefault(SPRING, ([], [], []))
    span, wire, end_pitch = 134.924225, 1.6, 3.65
    pitch = (span - 2 * wire - 2 * end_pitch) / 7
    steps, sides = 16, 6
    for i in range(9 * steps + 1):
        t = i / steps
        a = t * tau
        c, s = round(cos(a), 10), round(sin(a), 10)
        y = -wire - t * end_pitch - min(max(t - 1, 0), 7) * (pitch - end_pitch)
        for j in range(sides):
            u, v = round(cos((j / sides + 0.25) * tau), 10), round(sin((j / sides + 0.25) * tau), 10)
            radius = 12.8 + wire * u
            points.append((radius * c / 1000, (y + wire * v) / 1000, radius * s / 1000))
            normals.append((u * c, v, u * s))
            if i:
                current, following = i * sides + j, i * sides + (j + 1) % sides
                indices.extend(
                    [current - sides, following - sides, following, current - sides, following, current]
                )
    for start, sign in [(0, -1), (len(points) - sides, 1)]:
        end = [tuple(1000 * x for x in point) for point in points[start : start + sides]]
        part.face(SPRING, end, (0, 0, sign))


def shock(part, kind):
    if kind == "Spring":
        coil(part)
        return
    # Pivot eye with a through bushing on the delivered 6 / 5.6 mm pins.
    turn(part, BLACK, [(-5, 5.4), (-4, 6.4), (4, 6.4), (5, 5.4), (5, 4), (-5, 4)], axis=2)
    turn(part, ALLOY, [(-5.3, 4), (5.3, 4), (5.3, 3.15), (-5.3, 3.15)], axis=2)
    if kind == "Body":
        # Seal nose enters the recessed cup on bump. Leave the bore open
        # through the full swept length of the chrome shaft.
        turn(part, BLACK, [(-132.3, 6.5), (-131.3, 7.5), (-127, 7.5), (-127, 3.5), (-132.3, 3.5)])
        turn(part, ALLOY, [(-127, 9), (-125.8, 10.4), (-121, 10.4), (-120, 9.5), (-120, 3.5), (-127, 3.5)])
        turn(part, TEAL, [(-120, 9.5), (-17, 9.5), (-17, 3.5), (-120, 3.5)])
        turn(part, BLACK, [(-17, 10.1), (-13, 10.1), (-12, 10.7), (-12, 3.5), (-17, 3.5)])
        turn(part, ALLOY, [(-12, 14.9), (-10, 14.9), (-9, 11), (-7, 11), (-5.8, 5), (-5.8, 3.5), (-12, 3.5)])
        for y in (-25, -22, -19):
            turn(part, ALLOY, [(y, 10), (y + 1, 10), (y + 1, 9.5), (y, 9.5)])
    else:
        assert kind == "Shaft"
        turn(part, BLACK, [(4.5, 4.3), (9, 5.2), (12, 8), (12, 3), (4.5, 3)])
        turn(part, CHROME, [(12, 3.2), (70.9, 3.2), (70.9, 0.1), (12, 0.1)], count=12)
        turn(
            part,
            ALLOY,
            [(12, 8), (14, 13.6), (15, 14.9), (18, 14.9), (18, 9.5), (13.5, 9.5), (13.5, 3.2), (12, 3.2)],
        )


def plate(part, z):
    """Cut through a 6 mm tower plate. Sweep horizontal strips between contour vertices."""
    edge = [(48, 33), (85, 110), (90, 116), (90, 129), (85, 134), (51, 134), (28, 115)]
    contours = [
        edge + [(-x, y) for x, y in reversed(edge)],
        [(-30, 47), (30, 47), (32, 51), (5, 87), (-5, 87), (-32, 51)],
    ]
    for side in [-1, 1]:
        contours.append(
            [
                (side * x, y)
                for x, y in [(15, 96), (44, 57), (48, 57), (66, 98), (63, 102), (42, 102), (35, 96)]
            ][::side]
        )
        for x in (58, 70, 82):
            contours.append(
                [
                    (side * x + round(3.5 * cos(i * tau / 12), 8), 125 + round(3.5 * sin(i * tau / 12), 8))
                    for i in range(12)
                ]
            )
    edges = []
    for contour in contours:
        for a, b in zip(contour, contour[1:] + contour[:1]):
            x, y = a
            u, v = b
            if y != v:
                edges.append(sorted([a, b], key=lambda p: p[1]))
            # The exterior contour runs counterclockwise. Hole walls face in.
            sign = 1 if contour is contours[0] else -1
            part.face(
                TEAL,
                [(x, y, z - 3), (u, v, z - 3), (u, v, z + 3), (x, y, z + 3)],
                (sign * (v - y), sign * (x - u), 0),
            )
    levels = sorted({y for contour in contours for x, y in contour})
    for lo, hi in zip(levels, levels[1:]):
        spans = []
        for (x, y), (u, v) in edges:
            if y <= lo and hi <= v:
                spans.append(tuple(round(x + (u - x) * (h - y) / (v - y), 8) for h in (lo, hi)))
        spans.sort(key=sum)
        assert len(spans) % 2 == 0
        for (a, b), (c, d) in zip(spans[::2], spans[1::2]):
            for side in (-1, 1):
                face = list(dict.fromkeys([(a, lo), (c, lo), (d, hi), (b, hi)]))
                part.face(TEAL, [(x, y, z + side * 3) for x, y in face], (0, 0, side))


def towers(part):
    for z in (-210, 210):
        plate(part, z)
        differential_cover(part, 1 if z > 0 else -1)
        for side in (-1, 1):
            x = side * 70
            # Split post clamps tie the body mounts to the upper web. The
            # rubber saddles meet the pickup's clip stems at 145 mm.
            outward = 1 if z > 0 else -1
            post_z = z + outward * 20
            part.box(BLACK, (side * 30, 105, z + outward * 9.5), (11, 11, 13))
            turn(
                part,
                BLACK,
                [(97, 6), (99, 7.5), (111, 7.5), (113, 6), (113, 3.5), (97, 3.5)],
                (side * 30, 0, post_z),
            )
            turn(
                part,
                ALLOY,
                [(132, 5), (137, 5), (139, 9), (141, 9), (141, 3.5), (132, 3.5)],
                (side * 30, 0, post_z),
            )
            part.boss(BLACK, (side * 30, 141, post_z), 9, 4, 1, 16)
            for end in (-1, 1):
                # Standoff and socket cap on each end of the common upper pin.
                profile = [(3, 8), (5, 8), (7, 5.5), (22, 5.5), (23, 4.7), (24.6, 4.7), (24.6, 3.15), (3, 3.15)]
                turn(part, ALLOY, [(end * h, r) for h, r in profile][::end], (x, 125, z), 2, 12)
                part.boss(STEEL, (x, 125, z + end * 35.4), 5.4, end * 3.6, 2, 12)
                part.boss(BLACK, (x, 125, z + end * 39), 2.7, end * 0.25, 2, 6)
                part.box(BLACK, (side * 36, 41, z + end * 7), (17, 13, 8))
                part.boss(ALLOY, (side * 36, 41, z + end * 11), 5.5, end * 1.4, 2)
                part.boss(BLACK, (side * 36, 41, z + end * 12.4), 3.9, end * 2.8, 2, 6)


def differential_cover(part, end):
    """Moulded cover between the bumper stays at the foot of each tower."""

    # The axle centre is 25 mm below the chassis datum. Leave the skirt
    # clear of the skid ramp and the two bumper bosses on either side.
    def layer(depth, width, height):
        return [
            (x, y - 11, end * (246 + depth))
            for x, y in (
                (-width, -height + 8),
                (-width + 8, -height),
                (width - 8, -height),
                (width, -height + 8),
                (width, height - 8),
                (width - 8, height),
                (-width + 8, height),
                (-width, height - 8),
            )
        ]

    rings = [layer(0, 27, 36), layer(4, 27, 36), layer(5, 22, 31), layer(10, 17, 26)]
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a)):
            x, y, _ = a[i]
            part.face(BLACK, [a[i - 1], a[i], b[i], b[i - 1]], (x, y + 11, end))
    part.face(BLACK, rings[-1], (0, 0, end))
    for x in (-20, 20):
        for y in (-39, 17):
            part.boss(STEEL, (x, y, end * 250), 3.8, end * 2.5, 2, 10)
            part.boss(BLACK, (x, y, end * 252.5), 1.9, end * 0.25, 2, 6)
    for x in (-12, -6, 0, 6, 12):
        part.box(BLACK, (x, -19, end * 257), (2.4, 28, 2.5))
    part.boss(ALLOY, (0, 5, end * 256), 5, end * 1.5, 2, 12)
    part.boss(STEEL, (0, 5, end * 257.5), 4, end * 1.8, 2, 6)
