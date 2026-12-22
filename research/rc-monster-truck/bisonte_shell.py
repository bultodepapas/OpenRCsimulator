"""Bisonte pickup tooling. Dimensions in millimetres, +Y up and -Z forward."""

import json
from math import cos, dist, sin, sqrt, tau
import struct

PAINT, GLASS, TRIM, HEAD, MARKER, WHITE, INK = range(7)
CARBON, STOP, REVERSE = range(19, 22)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


class Shell:
    def __init__(self, materials=range(7)):
        self.surfaces = {key: ([], [], []) for key in materials}

    def face(self, material, points, outward):
        a, b, c = points[:3]
        u, v = ([p - q for p, q in zip(point, a)] for point in (b, c))
        n = [u[i - 2] * v[i - 1] - u[i - 1] * v[i - 2] for i in range(3)]
        length = dist(n, (0, 0, 0))
        if length < 1e-6:
            raise ValueError(f"Degenerate face {points}")
        sign = -1 if sum(x * y for x, y in zip(n, outward)) < 0 else 1
        positions, normals, indices = self.surfaces[material]
        start = len(positions)
        # Wheel facets at the cardinal angles can leave different signed
        # roundoff on Windows and Linux. Store the same axis-aligned normal.
        normal = tuple(0.0 if abs(x) < length * 1e-12 else sign * x / length for x in n)
        for point in points:
            positions.append(tuple(value / 1000 for value in point))
            normals.append(normal)
        for i in range(1, len(points) - 1):
            tri = [start, start + i, start + i + 1]
            indices.extend(tri[::sign])

    def strip(self, material, a, b, outward):
        for i in range(1, len(a)):
            self.face(material, [a[i - 1], a[i], b[i], b[i - 1]], outward)

    def box(self, material, center, size):
        for axis in range(3):
            for side in (-1, 1):
                normal = [0, 0, 0]
                normal[axis] = side
                corners = []
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    scale = [side, u, v]
                    corners.append(
                        tuple(c + d * scale[i - axis] / 2 for i, (c, d) in enumerate(zip(center, size)))
                    )
                self.face(material, corners, normal)

    def boss(self, material, center, radius, height, axis=1, count=12):
        """Body pins, washers and projector bezels."""

        def point(i, h):
            angle = tau * i / count
            delta = (h, radius * cos(angle), radius * sin(angle))
            return tuple(round(c + delta[j - axis], 8) for j, c in enumerate(center))

        for i in range(count):
            a, b = point(i, 0), point(i + 1, 0)
            c, d = point(i + 1, height), point(i, height)
            self.face(material, [a, b, c, d], [p - q for p, q in zip(a, center)])
        self.face(
            material, [point(i, height) for i in range(count)], [height if axis == j else 0 for j in range(3)]
        )

    def cab(self, s):
        # Raked A-pillar, tucked roof rails and extended rear quarter glass.
        def ring(y, w, front, back, corner):
            return [
                (0, y, front - 3),
                (s * (w - corner), y, front),
                (s * (w - 3), y, front + corner * 0.45),
                (s * w, y, front + corner),
                (s * w, y, back - corner),
                (s * (w - 3), y, back - corner * 0.45),
                (s * (w - corner), y, back),
                (0, y, back + 2),
            ]

        base = ring(155, 158, -127, 99, 17)
        top = ring(224, 134, -35, 77, 13)
        rings = [base, top, ring(229, 131, -32, 75, 13), ring(232, 124, -26, 70, 13)]
        for lower, upper in zip(rings, rings[1:]):
            for i in range(7):
                facing = (s if 0 < i < 6 else 0, 0.4, -1 if i < 3 else int(i > 3))
                self.strip(PAINT, lower[i : i + 2], upper[i : i + 2], facing)
        self.face(PAINT, rings[-1], (0, 1, 0))

        # Follow the same ruled panels for the smoked screens and rubber seals.
        for segment, offset in [(0, (0, 0, -1)), (3, (s, 0, 0)), (6, (0, 0, 1))]:

            def window(u, v, depth):
                p, q = (mix(row[segment], row[segment + 1], u) for row in (base, top))
                return tuple(x + d * depth for x, d in zip(mix(p, q, v), offset))

            for material, inset, depth in [(TRIM, 0, 1.1), (GLASS, 0.042, 1.8)]:
                ranges = [(0, 0.95 - inset)] if segment == 0 else [(0.05 + inset, 1)]
                if segment == 3:
                    ranges = (
                        [(0.01 + inset, 0.985 - inset)] if material == TRIM else [(0.045, 0.647), (0.69, 0.942)]
                    )
                for left, right in ranges:
                    bottom, upper = 0.20 + inset, 0.97 - inset
                    cut = 0.02 if segment == 3 else 0
                    self.face(
                        material,
                        [
                            window(left + cut, bottom, depth),
                            window(right - cut, bottom, depth),
                            window(right, upper, depth),
                            window(left, upper, depth),
                        ],
                        offset,
                    )

    def flank(self, s):
        # Sections along the frame. The opening clears the 200 x 90 tyre swept
        # through lock at full bump. Return flanges give the cut edge thickness.
        stations = [-288, -283, -274] + list(range(-268, -99, 6)) + [-96, -90, -82, -68, 0, 68, 82, 90, 96]
        stations += list(range(100, 269, 6)) + [274, 281, 285]
        last = None
        for z in stations:
            az = abs(z)
            arch = sqrt(max(0, 114**2 - (az - 210) ** 2))
            lip = max(49, 26 + arch)
            flare = min(1, max(0, (az - 74) / 70))
            taper = max(0, az - 252) / 36
            width = 174 + 16 * flare - 17 * taper * taper
            deck = 160 + 5 * flare - (20 if z < 0 else 5) * taper * taper
            row = [
                (s * x, y, z)
                for x, y in [
                    (width - 28, lip + 1),
                    (width + 5, lip),
                    (width + 7, lip + 3),
                    (width + 6, lip + 8),
                    (width, lip + 12),
                    (width, deck - 12),
                    (width - 2, deck - 6),
                    (width - 8, deck - 2),
                    (width - 19, deck),
                    (128, deck),
                    (102, deck - 4),
                    (82, deck - 4),
                    (68, deck + 2),
                    (57, deck + 3),
                    (0, deck + 3),
                ]
            ]
            if last:
                for i in range(len(row) - 1):
                    material = TRIM if i < 3 else PAINT
                    self.strip(
                        material,
                        last[i : i + 2],
                        row[i : i + 2],
                        (s if i < 8 else 0, -1 if i == 0 else int(i >= 6), 0),
                    )
            last = row
            if z in (-288, 285):
                # Close each end down to a narrower lower valance between the tyres.
                edge = [
                    (0, 58, z),
                    (s * 102, 58, z),
                    (s * 115, 67, z),
                    (s * 121, 94, z),
                    (s * 166, 106, z),
                    row[1],
                ] + row[2:]
                for a, b in zip(edge, edge[1:] + edge[:1]):
                    self.face(PAINT, [(s * 68, 110, z), a, b], (0, 0, z))

        # Rocker protection, race flashes and a recessed handle on the flat door.
        self.box(TRIM, (s * 173, 54, 0), (10, 13, 182))
        for material, depth, path in [
            (INK, 174.6, [(-74, 82), (72, 82), (73, 141), (-61, 138)]),
            (WHITE, 175, [(-42, 72), (72, 79), (-38, 76), (-74, 79)]),
            (WHITE, 175, [(-59, 141), (19, 142), (60, 145), (5, 144)]),
        ]:
            self.face(material, [(s * depth, y, z) for z, y in path], (s, 0, 0))
        self.box(TRIM, (s * 175, 145, 45), (5, 5, 26))
        self.box(WHITE, (s * 178, 146, 45), (1, 1.5, 18))
        # Swept stripes pick up the shoulder crease over each wheel opening.
        for end in (-1, 1):
            for material, lo, hi in [(INK, 0, 1), (WHITE, 0.70, 0.78)]:

                def flash(t, h):
                    z = 69 + 121 * t
                    flare = min(1, max(0, (z - 74) / 70))
                    y = 98 + 50 * (1 - (1 - t) ** 2) + h * (42 - 41 * t) + 3 * t
                    return (s * (175 + 16 * flare + (0.45 if material == WHITE else 0)), y, end * z)

                self.strip(
                    material,
                    [flash(i / 24, lo) for i in range(25)],
                    [flash(i / 24, hi) for i in range(25)],
                    (s, 0, 0),
                )

    def coachwork(self, s):
        # Black composite scoop. The mouth clears both post clips and the
        # insert follows the hood down to the base of the windscreen.
        rings = []
        for z, width, y in [(-209, 44, 184), (-199, 46, 186), (-172, 48, 182), (-124, 54, 165)]:
            row = [(s * x, h, z) for x, h in [(0, y), (width - 7, y - 1), (width, y - 4), (width + 8, 159)]]
            if rings:
                for i in range(3):
                    self.strip(CARBON, rings[-1][i : i + 2], row[i : i + 2], (s, 1, 0))
            rings.append(row)
        self.face(TRIM, [(0, 166, -209)] + rings[0], (0, 0, -1))
        for x in range(4, 40, 6):
            self.box(INK, (s * x, 175, -209.9), (1.4, 12, 1.6))
        for y in (170, 175, 180):
            self.box(TRIM, (s * 20, y, -211), (40, 1.3, 1.6))
        # Flexible mirrors tucked inside the tyre track, with a painted cap.
        self.box(TRIM, (s * 167, 174, -83), (37, 6, 8))
        profile = [(177, 173), (179, 188), (205, 188), (209, 183), (207, 174), (199, 171)]
        front = [(s * (192 + (x - 192) * 0.82), 180 + (y - 180) * 0.80, -95) for x, y in profile]
        edge = [(s * x, y, -81) for x, y in profile]
        glass = [(s * (192 + (x - 192) * 0.84), 180 + (y - 180) * 0.78, -79) for x, y in profile]
        for a, b, mat in [(front, edge, PAINT), (edge, glass, TRIM)]:
            for i in range(len(a)):
                self.face(
                    mat,
                    [a[i - 1], a[i], b[i], b[i - 1]],
                    (a[i][0] + a[i - 1][0] - 384 * s, a[i][1] + a[i - 1][1] - 360, 0),
                )
        self.face(PAINT, front, (0, 0, -1))
        self.face(GLASS, glass, (0, 0, 1))
        # Door shut lines, side sill fins and a small rain gutter.
        for z in (-71, 67):
            self.box(TRIM, (s * 175.4, 106, z), (0.8, 89, 1.2))
        for z in (-59, -36, -13, 10, 33, 56):
            self.box(CARBON, (s * 179, 56, z), (5, 4, 17))
        self.box(CARBON, (s * 112, 232, 23), (5, 5, 87))
        self.box(TRIM, (s * 111, 229, 65), (14, 7, 16))
        # Rear visor with a trailing lip. Shallow crease across the tailgate.
        self.strip(CARBON, [(0, 234, 65), (s * 121, 234, 65)], [(0, 237, 91), (s * 121, 237, 91)], (0, 1, 0))
        self.box(CARBON, (s * 60.5, 236, 91), (121, 5, 3))
        self.box(TRIM, (s * 75, 90, 286), (150, 3, 3))

    def fittings(self, s):
        # Hood louvers and paired post clips above the shock towers.
        for z in range(-222, -155, 12):
            self.box(TRIM, (s * 90, 160, z), (20, 8, 6))
        for z in (-230, 230):
            self.boss(TRIM, (s * 30, 145, z), 4, 29)
            self.boss(TRIM, (s * 30, 167, z), 10, 4)
            self.box(WHITE, (s * 30, 173, z), (22, 1.6, 1.6))
            self.box(WHITE, (s * 40, 173, z + 3.5), (1.6, 1.6, 8))
            self.box(WHITE, (s * 32, 173, z + 7), (17, 1.6, 1.6))
        self.box(TRIM, (s * 129, 163, 186), (9, 8, 159))
        # Low-profile grille surround, projectors and turn signal.
        self.face(
            TRIM, [(s * x, y, -289) for x, y in [(89, 91), (164, 105), (166, 130), (91, 134)]], (0, 0, -1)
        )
        for x, y, r in [(111, 113, 13), (143, 115, 12)]:
            self.boss(WHITE, (s * x, y, -289), r, -1.5, 2, 18)
            self.boss(TRIM, (s * x, y, -290.5), r - 1.5, -1, 2, 18)
            self.boss(HEAD, (s * x, y, -291.5), r - 4, -1, 2, 18)
        self.box(MARKER, (s * 161, 121, -290), (5, 14, 2))
        self.box(TRIM, (s * 115, 132, 286), (49, 42, 3))
        self.box(MARKER, (s * 115, 119, 288), (37, 5, 2))
        for x, radius, lens in [(123, 12, STOP), (104, 6, REVERSE)]:
            self.boss(WHITE, (s * x, 137, 287.5), radius, 1.3, 2, 20)
            self.boss(TRIM, (s * x, 137, 288.8), radius - 1, 0.9, 2, 20)
            self.boss(lens, (s * x, 137, 289.7), radius - 2, 1.6, 2, 20)

    def build(self):
        for s in (-1, 1):
            self.flank(s)
            self.cab(s)
            self.fittings(s)
            self.coachwork(s)
        self.box(STOP, (0, 235, 93), (48, 3, 2))
        grille_start = len(self.surfaces[TRIM][0])
        self.box(TRIM, (0, 109, -289), (185, 54, 3))
        for y in range(86, 134, 7):
            self.box(TRIM, (0, y, -292), (174, 3, 5))
        self.grille = range(grille_start, len(self.surfaces[TRIM][0]))
        self.box(WHITE, (0, 133, -292), (180, 2, 4))
        self.box(TRIM, (0, 68, -289), (144, 14, 4))
        self.box(INK, (0, 111, 286), (174, 40, 3))
        self.box(TRIM, (0, 142, 287), (46, 9, 5))
        # Moulded tonneau with longitudinal stiffeners.
        self.box(CARBON, (0, 164, 186), (215, 12, 154))
        for x in range(-90, 91, 18):
            self.box(TRIM, (x, 171, 186), (6, 2, 146))

    def trim_uv(self):
        # mt8_trim.png repeats every 640 mm. Only the grille faces use its
        # badge at (0, 100 mm). Project other faces into blank plastic.
        vertices, normals, _ = self.surfaces[TRIM]
        for i, (point, normal) in enumerate(zip(vertices, normals)):
            axis = max(range(3), key=lambda j: abs(normal[j]))
            u, v = point[axis - 2], point[axis - 1]
            if i in self.grille and axis == 2:
                yield 1 + u / 0.640, (v - 0.009) / 0.640
            else:
                yield 0.5 + 0.4 * u, 0.5 + 0.4 * v


# Keep the three existing wheel slots so the stock paint and grime bindings
# follow the wheel as a single rigid assembly. The axle is local X.
RUBBER, RIM, BRIGHT = 15, 16, 13
NYLON, ALLOY, STEEL = 2, 8, 11


class Wheel(Shell):
    def __init__(self, side):
        self.surfaces = {key: ([], [], []) for key in (RUBBER, RIM, BRIGHT)}
        self.side = side

    def turn(self, material, profile, count=48):
        # Closed radial section, traced from the inner bore toward the
        # outboard lip. Share normals around each ring but keep ledges crisp.
        vertices, normals, indices = self.surfaces[material]
        for (x, r), (u, v) in zip(profile, profile[1:] + profile[:1]):
            length = dist((x, r), (u, v))
            first = len(vertices)
            for i in range(count):
                a = tau * i / count
                c, s = cos(a), sin(a)
                normal = (self.side * (v - r) / length, (x - u) * c / length, (x - u) * s / length)
                for offset, radius in [(x, r), (u, v)]:
                    vertices.append((self.side * offset / 1000, radius * c / 1000, radius * s / 1000))
                    normals.append(normal)
                p, q = first + 2 * i, first + 2 * ((i + 1) % count)
                for tri in [(p, p + 1, q), (q, p + 1, q + 1)]:
                    indices.extend(tri[:: self.side])

    def block(self, material, angle, rows):
        # Rows describe axial station, radial height, tangential offset and
        # half-width. Both forks of the spoke and each lug taper independently.
        c, s = cos(angle), sin(angle)

        def point(x, r, t):
            return (self.side * x, r * c - t * s, r * s + t * c)

        loops = [[point(x, r, t + k * half) for x, r, t, half in row for k in (-1, 1)] for row in rows]
        vertices = loops[0] + loops[1]
        center = [sum(axis) / 8 for axis in zip(*vertices)]
        for ids in [(0, 1, 3, 2), (4, 5, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5), (0, 1, 5, 4), (2, 3, 7, 6)]:
            points = [vertices[i] for i in ids]
            self.face(material, points, [sum(axis) / 4 - m for axis, m in zip(zip(*points), center)])

    def build(self):
        # 200 x 90 mm mould. Keep the projecting tread inside the rolling
        # radius, with a rounded shoulder and protective ribs over each bead.
        half = [
            (0, 92),
            (29, 92),
            (38, 89),
            (43, 84),
            (45, 78),
            (45, 70),
            (43.5, 68),
            (44, 66),
            (42, 64),
            (38, 62),
        ]
        self.turn(RUBBER, half[::-1] + [(-x, r) for x, r in half[1:]])
        for i in range(24):
            for side in (-1, 1):
                # Leading chevrons point toward -Z on top of the tyre.
                a = tau * i / 24
                self.block(
                    RUBBER,
                    a,
                    [
                        [(side * 0.7, 90, -5, 7), (side * 24, 90, 4, 7)],
                        [(side * 1.6, 99.4, -5, 5.5), (side * 23, 99.4, 4, 5.5)],
                    ],
                )
                self.block(
                    RUBBER,
                    a + tau / 48,
                    [
                        [(side * 24, 89, -4, 8), (side * 43, 80, 3, 8)],
                        [(side * 26, 98, -4, 6), (side * 45, 88, 3, 6)],
                    ],
                )
        # Hollow barrel and machined outer ring. The web sits outboard of
        # the knuckle. The inboard end flares to clear the steering link.
        self.turn(
            RIM,
            [
                (-36, 60),
                (-24, 56),
                (20, 54),
                (33, 51),
                (39, 52),
                (41, 56),
                (41, 63),
                (39, 65),
                (35, 65),
                (33, 62),
                (-36, 63),
            ],
        )
        self.turn(BRIGHT, [(40, 61), (42, 62), (42, 63), (40, 64)])
        self.turn(RIM, [(16, 7), (36, 7), (36, 14), (32, 18), (21, 18), (16, 13)], 24)
        for i in range(6):
            a = tau * i / 6
            for fork in (-1, 1):
                self.block(
                    RIM,
                    a,
                    [
                        [(20, 15, fork * 3.1, 3.5), (25, 52, fork * 13, 5.5)],
                        [(32, 15, fork * 3.1, 3), (38, 52, fork * 13, 4)],
                    ],
                )
                self.block(
                    BRIGHT,
                    a,
                    [
                        [(30, 18, fork * 4, 2), (35, 49, fork * 12, 2.6)],
                        [(33, 18, fork * 4, 1), (38, 49, fork * 12, 1.5)],
                    ],
                )
        for i in range(18):
            angle = tau * i / 18
            self.boss(BRIGHT, (self.side * 40, 58 * cos(angle), 58 * sin(angle)), 1.85, self.side * 3, 0, 6)
        self.turn(BRIGHT, [(35, 5), (44, 5), (44, 9), (42, 10.5), (35, 10.5)], 6)
        self.boss(RIM, (self.side * 31, 0, 0), 5, self.side * 11, 0)


def steering(add):
    # Two independent servo horns below the chassis. The outer extension
    # carries the original stud at (10, 26, 38) inboard past the wheel barrel.
    for prefix, side in [("FL_", -1), ("FR_", 1)]:
        eye = Shell([ALLOY, STEEL])
        eye.box(ALLOY, (side * 22, -12, -9), (42, 6, 9))
        eye.box(ALLOY, (0, -9, -4), (9, 12, 14))
        eye.boss(STEEL, (0, -6, 0), 4.5, 10)
        mount = (-side * 51, 36, 49)
        add(prefix + "TieEye", prefix + "Steer", eye, mount)

        pivot = (side * 43, -12, -118)
        base = Shell([NYLON, STEEL])
        base.box(NYLON, (0, 18, -1), (25, 18, 34))
        base.boss(STEEL, (0, -4, 0), 7, 15)
        add(prefix + "Servo", "MT8_Root", base, pivot)
        crank = Shell([ALLOY, STEEL])
        crank.box(ALLOY, (0, 4, 18.5), (11, 6, 37))
        crank.boss(ALLOY, (0, 1, 0), 9, 6)
        crank.boss(STEEL, (0, -4, 37), 4, 11)
        add(prefix + "Horn", "MT8_Root", crank, pivot)
        add(prefix + "HornEye", prefix + "Horn", None, (0, 0, 37))

        # Local +X goes from the horn ball to the knuckle ball at rest.
        origin = (pivot[0], pivot[1], pivot[2] + 37)
        end = (side * 215 + mount[0], -25 + mount[1], -210 + mount[2])
        length = dist(origin, end)
        rod = Shell([NYLON, STEEL, ALLOY])
        rod.boss(STEEL, (10, 0, 0), 2.6, length - 20, 0, 10)
        rod.boss(ALLOY, (length / 2 - 22, 0, 0), 4.5, 44, 0, 6)
        for x, direction in [(0, 1), (length, -1)]:
            rod.boss(NYLON, (x, -3, 0), 6, 6)
            rod.boss(NYLON, (x, 0, 0), 4, direction * 18, 0)
        dx, dy, dz = (b - a for a, b in zip(origin, end))
        q = (0, -dz, dy, length + dx)
        add(prefix + "TieRod", "MT8_Root", rod, origin, [x / dist(q, (0, 0, 0, 0)) for x in q])


def pickup(payload):
    """Adapt the pinned GLB, keeping the authored rig, chassis and proxies."""
    length = struct.unpack_from("<I", payload, 12)[0]
    doc = json.loads(payload[20 : 20 + length])
    binary = payload[28 + length :]
    views, accessors = doc["bufferViews"], doc["accessors"]
    body = doc["meshes"][0]
    assert body["name"] == "Body" and len(body["primitives"]) == 7
    for i, primitive in enumerate(body["primitives"]):
        assert primitive["material"] == i and primitive["indices"] == 3 * i + 2
        assert primitive["attributes"] == {"POSITION": 3 * i, "NORMAL": 3 * i + 1}
    assert all(a["bufferView"] == i for i, a in enumerate(accessors[:21]))
    assert len(doc["materials"]) == CARBON
    doc["materials"].append(
        dict(
            name="MT8_Carbon",
            doubleSided=True,
            pbrMetallicRoughness=dict(
                baseColorFactor=[0.025, 0.026, 0.03, 1], metallicFactor=0, roughnessFactor=0.35
            ),
        )
    )
    for name, rgb in [("Stop", [0.66, 0.006, 0.003]), ("Reverse", [0.5, 0.58, 0.64])]:
        doc["materials"].append(
            dict(
                name="MT8_Light_" + name,
                doubleSided=True,
                pbrMetallicRoughness=dict(baseColorFactor=[*rgb, 1], metallicFactor=0.0, roughnessFactor=0.22),
            )
        )
    shell = Shell([*range(7), CARBON, STOP, REVERSE])
    shell.build()
    # Preserve the owner's raised 08 and BISONTE lettering, reseated on the new panels.
    positions, normals, indices = shell.surfaces[WHITE]
    base = len(positions)

    def stream(i, fmt):
        view = views[i]
        start = view["byteOffset"]
        return struct.iter_unpack(fmt, binary[start : start + view["byteLength"]])

    for x, y, z in stream(15, "<3f"):
        if z > 0.25:
            positions.append((x, y, z + 0.003))
        else:
            positions.append((x - (0.014 if x > 0 else -0.014), y, z))
    normals.extend(stream(16, "<3f"))
    indices.extend(base + i for (i,) in stream(17, "<H"))

    # Each original accessor has a dedicated buffer view. Keep untouched
    # streams byte-identical and discard replaced streams (some are shared).
    data = bytearray()
    doc["accessors"], doc["bufferViews"] = [], []
    kept = {}

    def append(accessor, view, content):
        index = len(doc["accessors"])
        doc["accessors"].append(dict(accessor, bufferView=index))
        doc["bufferViews"].append(dict(view, byteOffset=len(data), byteLength=len(content)))
        data.extend(content)
        data.extend(bytes(-len(data) % 4))
        return index

    def retain(i):
        if i not in kept:
            meta = accessors[i]
            view = views[meta["bufferView"]]
            start = view["byteOffset"]
            kept[i] = append(meta, view, binary[start : start + view["byteLength"]])
        return kept[i]

    def pack(values, kind="VEC3", bounds=False):
        fmt = {"VEC3": "<3f", "VEC2": "<2f", "SCALAR": "<H"}[kind]
        scalar = kind == "SCALAR"
        content = b"".join(struct.pack(fmt, *item) for item in values)
        count = len(content) // struct.calcsize(fmt)
        meta = dict(componentType=5123 if scalar else 5126, type=kind, count=count)
        if bounds:
            assert count < 65536
            axes = list(zip(*struct.iter_unpack(fmt, content)))
            meta.update(min=list(map(min, axes)), max=list(map(max, axes)))
        return append(meta, dict(buffer=0, target=34963 if scalar else 34962), content)

    def primitives(part):
        result = []
        for material, (positions, normals, indices) in part.surfaces.items():
            assert len(positions) == len(normals) and max(indices) < len(positions)
            attrs = dict(POSITION=pack(positions, bounds=True), NORMAL=pack(normals))
            if part is shell and material == TRIM:
                attrs["TEXCOORD_0"] = pack(shell.trim_uv(), "VEC2")
            result.append(
                dict(material=material, attributes=attrs, indices=pack(((i,) for i in indices), "SCALAR"))
            )
        return result

    wheels = {}
    for mesh in doc["meshes"]:
        if mesh is body:
            mesh["primitives"] = primitives(shell)
        elif mesh["name"].endswith("_WheelMesh"):
            side = -1 if mesh["name"][1] == "L" else 1
            if side not in wheels:
                wheel = Wheel(side)
                wheel.build()
                wheels[side] = primitives(wheel)
            mesh["primitives"] = wheels[side]
        else:
            for primitive in mesh["primitives"]:
                primitive["indices"] = retain(primitive["indices"])
                primitive["attributes"] = {k: retain(v) for k, v in primitive["attributes"].items()}

    nodes = {node["name"]: node for node in doc["nodes"]}

    def add(name, parent, part, offset, rotation=None):
        node = dict(name=name, translation=[v / 1000 for v in offset])
        if part:
            node["mesh"] = len(doc["meshes"])
            doc["meshes"].append(dict(name=name, primitives=primitives(part)))
        if rotation:
            node["rotation"] = rotation
        nodes[parent].setdefault("children", []).append(len(doc["nodes"]))
        doc["nodes"].append(node)
        nodes[name] = node

    steering(add)
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
