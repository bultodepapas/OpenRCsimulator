"""Bisonte pickup tooling. Dimensions in millimetres, +Y up and -Z forward."""

import json
from math import cos, dist, sin, sqrt, tau
import struct

import bisonte_electric as electric
import bisonte_suspension as suspension

PAINT, GLASS, TRIM, HEAD, MARKER, WHITE, INK = range(7)
CARBON, STOP, REVERSE = range(19, 22)
HOUSING, REFLECTOR = 23, 24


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
        # Shallow crown between the folded roof edges.
        peak = (0, 236, 22)
        for a, b in zip(rings[-1], rings[-1][1:]):
            self.face(PAINT, [a, b, peak], (0, 1, 0))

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

            if segment == 0:
                # Split the print along the windscreen crease. Its left half is +X.
                self.decal(
                    (256 - 120 * s, 6, 256, 35),
                    [
                        window(0.9, 0.926, 2.6),
                        window(0, 0.926, 2.6),
                        window(0, 0.76, 2.6),
                        window(0.9, 0.76, 2.6),
                    ],
                    offset,
                )
                for left, right, low, high in [(0.07, 0.81, 0.285, 0.315), (0.33, 0.80, 0.25, 0.284)]:
                    self.face(
                        TRIM,
                        [
                            window(left, low, 2.6),
                            window(right, low, 2.6),
                            window(right, high, 2.6),
                            window(left, high, 2.6),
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

        # Flare fasteners run outboard of the tyre return.
        for z in (-256, -208, -166, -136, 136, 166, 208, 256):
            h = 31.5 + sqrt(114**2 - (abs(z) - 210) ** 2)
            x = 181 + 16 * min(1, (abs(z) - 74) / 70)
            self.boss(BRIGHT, (s * (x - 2), h, z), 1.85, s * 2, 0, 6)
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
        self.decal(
            (135, 43, 299, 64),
            [(s * 175.5, y, z * s) for z, y in [(62, 75), (-62, 75), (-62, 61), (62, 61)]],
            (s, 0, 0),
        )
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
        # Racing spears on the pressed tops of both wings, following the deck taper.
        cuts = (145, 250, 256, 262, 268, 274, 277)
        for a, b in zip(cuts, cuts[1:]):

            def wing(x, z):
                return (s * x, 165.5 - 20 * ((max(0, z - 252) / 36) ** 2), -z)

            self.decal(
                (137 + (a - 145) * 1.25, 107, 137 + (b - 145) * 1.25, 139),
                [wing(130, a), wing(130, b), wing(151, b), wing(151, a)],
                (0, 1, 0),
            )
        # Flexible mirrors tucked inside the tyre track, with an amber repeater.
        self.box(TRIM, (s * 167, 174, -83), (37, 6, 8))
        profile = [(177, 173), (179, 188), (205, 188), (209, 183), (207, 174), (199, 171)]
        front = [(s * (192 + (x - 192) * 0.82), 180 + (y - 180) * 0.80, -95) for x, y in profile]
        edge = [(s * x, y, -81) for x, y in profile]
        glass = [(s * (192 + (x - 192) * 0.84), 180 + (y - 180) * 0.78, -79) for x, y in profile]
        for a, b, mat in [(front, edge, HOUSING), (edge, glass, HOUSING)]:
            for i in range(len(a)):
                self.face(
                    mat,
                    [a[i - 1], a[i], b[i], b[i - 1]],
                    (a[i][0] + a[i - 1][0] - 384 * s, a[i][1] + a[i - 1][1] - 360, 0),
                )
        self.face(HOUSING, front, (0, 0, -1))
        self.face(GLASS, glass, (0, 0, 1))
        self.box(MARKER, (s * 193, 178.5, -95.4), (19, 2.5, 1.2))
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
        self.box(TRIM, (s * 92, 161, -192), (23, 2, 76))
        for z in range(-222, -155, 12):
            self.strip(
                CARBON,
                [(s * 82, 162, z - 4), (s * 102, 162, z - 4)],
                [(s * 82, 167, z + 3), (s * 102, 167, z + 3)],
                (0, 1, 0),
            )
            self.box(INK, (s * 92, 164, z + 3), (20, 5, 1))
        for z in (-230, 230):
            self.boss(TRIM, (s * 30, 145, z), 4, 29)
            self.boss(TRIM, (s * 30, 167, z), 10, 4)
            self.box(WHITE, (s * 30, 173, z), (22, 1.6, 1.6))
            self.box(WHITE, (s * 40, 173, z + 3.5), (1.6, 1.6, 8))
            self.box(WHITE, (s * 32, 173, z + 7), (17, 1.6, 1.6))
        self.box(TRIM, (s * 129, 163, 186), (9, 8, 159))

    def decal(self, rect, corners, outward):
        """Top left clockwise, in mt8_trim atlas pixels as seen from outside."""
        u, v, right, bottom = rect
        first = len(self.surfaces[TRIM][0])
        self.face(TRIM, corners, outward)
        for i, (x, y) in enumerate([(u, v), (right, v), (right, bottom), (u, bottom)]):
            self.print_uv[first + i] = (x / 512, y / 512)

    def bezel(self, s, outline, z, inset, depth, material, face=HOUSING):
        """Chamfer the perimeter of a front or rear lamp bucket."""
        x0, y0 = (sum(axis) / len(outline) for axis in zip(*outline))
        base = [(s * x, y, z) for x, y in outline]
        lip = [(s * (x + (x0 - x) * inset), y + (y0 - y) * inset, z + depth) for x, y in outline]
        for i, (x, y) in enumerate(outline):
            dx, dy = outline[i - 1]
            self.face(
                material,
                [base[i - 1], base[i], lip[i], lip[i - 1]],
                (s * (x + dx - 2 * x0), y + dy - 2 * y0, depth),
            )
        self.face(face, lip, (0, 0, depth))
        self.face(material, base, (0, 0, -depth))

    def lamps(self, s):
        # Rearward extensions keep the rigid pods seated when the surrounding shell dents.
        self.box(HOUSING, (s * 122, 121, -281), (57, 19, 16))
        self.box(HOUSING, (s * 116, 132, 278), (45, 30, 16))
        # Keep the projected beams centred between the paired reflector cups.
        self.bezel(
            s,
            [(89, 90), (151, 98), (168, 106), (170, 130), (162, 137), (90, 136)],
            -287.8,
            0.085,
            -2.3,
            HOUSING,
        )
        for x, y, r in [(111, 113, 13), (143, 115, 11)]:

            def circle(radius, z):
                return [
                    (s * (x + radius * cos(tau * i / 20)), y + radius * sin(tau * i / 20), z) for i in range(21)
                ]

            last = circle(r, -290)
            for mat, k, z in [
                (REFLECTOR, 0.93, -292.4),
                (HEAD, 0.78, -292.5),
                (HOUSING, 0.70, -290.6),
                (REFLECTOR, 0.51, -291.5),
                (HEAD, 0.37, -292.5),
            ]:
                ring = circle(r * k, z)
                self.strip(mat, last, ring, (0, 0, -1))
                last = ring
            self.face(HEAD, last[:-1], (0, 0, -1))
        self.face(
            HEAD, [(s * x, y, -290.5) for x, y in [(95, 129), (151, 129), (157, 132), (95, 132)]], (0, 0, -1)
        )
        for y in (111, 117, 123, 129):
            self.box(MARKER, (s * 161, y, -290.6), (5, 4, 1.4))
        # The rear spills stay at x=123 and 104 mm. Space out the individual LED optics.
        self.bezel(
            s, [(89, 109), (131, 109), (146, 117), (146, 150), (140, 155), (89, 155)], 284.9, 0.09, 3.3, HOUSING
        )
        for x, lens in [(123, STOP), (104, REVERSE)]:
            for y in (133, 141):
                self.box(lens, (s * x, y, 289.6), (15, 6.2, 3.4))
        for x in (100, 111, 122, 133):
            self.box(MARKER, (s * x, 119, 289.6), (9, 5, 3))
            self.box(STOP, (s * x, 149, 289.6), (9, 3, 3))
        self.box(STOP, (s * 138, 136, 289.6), (4, 22, 3))
        for x in (4, 12, 20):
            self.box(STOP, (s * x, 235.7, 93), (6.5, 3, 2))

    def roof_bar(self, s):
        # Tuck the light bar into the brow below the 240 mm level roof contact.
        self.box(HOUSING, (s * 112, 232, -25), (13, 10, 40))
        self.box(HOUSING, (s * 108, 232, -40), (6, 13, 14))
        self.boss(REFLECTOR, (s * 118, 232, -40), 3.5, s * 1.8, 0, 6)
        self.boss(HOUSING, (s * 119.8, 232, -40), 1.8, s * 0.5, 0, 6)
        for y in (229, 233, 237):
            self.box(HOUSING, (s * 49, y, -31), (98, 1.5, 5))
        for i in range(6):
            x = 8 + 15 * i
            self.bezel(
                s,
                [(x - 6.6, 227.5), (x + 6.6, 227.5), (x + 6.6, 237.5), (x - 6.6, 237.5)],
                -47.8,
                0.19,
                -1.3,
                REFLECTOR,
            )
            self.box(HEAD, (s * x, 232.5, -49.4), (9, 6.5, 0.9))
        self.box(MARKER, (s * 96, 232.5, -48.7), (6, 9, 1.5))

    def bed_brace(self, s):
        # Open triangular sail panel on each bed rail, with a diagonal web.
        for a, b in [
            ((106, 165), (113, 220)),
            ((113, 220), (186, 165)),
            ((109, 188), (150, 192)),
            ((109, 188), (142, 165)),
        ]:
            dy, dz = b[1] - a[1], b[0] - a[0]
            length = dist(a, b)

            def rim(z, y):
                return [
                    (s * x, y + offset * dz / length, z - offset * dy / length)
                    for x, offset in [(122, -4), (135, -4), (135, 4), (122, 4)]
                ]

            start, end = rim(*a), rim(*b)
            for i, normal in enumerate([(0, -dz, dy), (s, 0, 0), (0, dz, -dy), (-s, 0, 0)]):
                j = (i + 1) % 4
                self.face(CARBON, [start[i], start[j], end[j], end[i]], normal)
            self.face(TRIM, start, (0, -dy, -dz))
            self.face(TRIM, end, (0, dy, dz))
        for z, y in [(108, 168), (113, 219), (181, 168)]:
            self.boss(BRIGHT, (s * 135, y, z), 2.5, s * 1, 0, 6)
        self.box(TRIM, (s * 63, 218, 113), (126, 8, 10))

    def build(self):
        self.print_uv = {}
        for s in (-1, 1):
            self.flank(s)
            self.cab(s)
            self.fittings(s)
            self.coachwork(s)
            self.lamps(s)
            self.roof_bar(s)
            self.bed_brace(s)
        self.bezel(
            1,
            [
                (-99, 225),
                (99, 225),
                (105, 229),
                (105, 236),
                (99, 239.5),
                (-99, 239.5),
                (-105, 236),
                (-105, 229),
            ],
            -32,
            0,
            -16,
            HOUSING,
        )
        grille_start = len(self.surfaces[TRIM][0])
        self.box(TRIM, (0, 109, -289), (185, 54, 3))
        for y in range(86, 134, 7):
            self.box(TRIM, (0, y, -292), (174, 2.5, 5))
        # Put the badge on a single raised lozenge across the grille slats.
        self.bezel(1, [(-21, 109), (0, 96), (21, 109), (0, 122)], -294, 0.08, -2, BRIGHT, TRIM)
        self.grille = range(grille_start, len(self.surfaces[TRIM][0]))
        self.box(WHITE, (0, 133, -292), (180, 2, 4))
        self.box(BRIGHT, (0, 83, -291), (178, 1.8, 3.8))
        self.box(TRIM, (0, 68, -289), (144, 14, 4))
        for x in range(-65, 66, 10):
            self.box(CARBON, (x, 68, -292), (2, 12, 3))
        self.box(INK, (0, 111, 286), (174, 40, 3))
        self.box(TRIM, (0, 142, 287), (46, 9, 5))
        self.decal(
            (141, 71, 296, 102), [(x, y, 286) for x, y in [(-38, 86), (38, 86), (38, 71), (-38, 71)]], (0, 0, 1)
        )
        self.box(BRIGHT, (0, 143, 289.7), (33, 2.2, 1.1))
        # Moulded tonneau with longitudinal stiffeners.
        self.box(CARBON, (0, 164, 186), (215, 12, 154))
        for x in range(-90, 91, 18):
            self.box(TRIM, (x, 171, 186), (6, 2, 146))

    def trim_uv(self):
        # mt8_trim.png repeats every 640 mm. Only the grille faces use its
        # badge at (0, 100 mm). Reserve the centre of the repeat for plain plastic.
        vertices, normals, _ = self.surfaces[TRIM]
        for i, (point, normal) in enumerate(zip(vertices, normals)):
            axis = max(range(3), key=lambda j: abs(normal[j]))
            u, v = point[axis - 2], point[axis - 1]
            if i in self.print_uv:
                yield self.print_uv[i]
            elif i in self.grille and axis == 2:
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


def bumper_face(end):
    """Slotted wear plate on the existing bumper tube. Keep the FPV datum at 78.5 mm."""
    raw = suspension.ALLOY
    plate = Shell([raw, NYLON, WHITE])
    for side in (-1, 1):
        for inner, outer in [(0, 63), (63, 126)]:
            # Eight corresponding vertices at the outside, chamfer and throat
            # keep the opening clear through the entire plate.
            lo = inner + (11 if inner == 0 else 6)
            hi = outer - (6 if inner == 0 else 10)

            def opening(pad):
                return [
                    (lo, 23 - pad),
                    (hi, 23 - pad),
                    (hi + 3 + pad, 26),
                    (hi + 3 + pad, 32),
                    (hi, 35 + pad),
                    (lo, 35 + pad),
                    (lo - 3 - pad, 32),
                    (lo - 3 - pad, 26),
                ]

            rim = [
                (inner, 17),
                (outer, 17),
                (outer, 23),
                (outer, 35),
                (outer, 41),
                (inner, 41),
                (inner, 35),
                (inner, 23),
            ]
            if outer == 126:
                rim[1], rim[4] = (118, 17), (118, 41)

            def ring(points, depth):
                return [(side * x, y, end * depth) for x, y in points]

            face = ring(rim, 78.2)
            lip = ring(opening(1), 78.2)
            slot = ring(opening(0), 77.4)
            back = ring(opening(0), 73)
            base = ring(rim, 73)
            for i in range(8):
                x, y, _ = face[i]
                inward = (side * (inner + outer) / 2 - x, 29 - y, 0)
                # The original bumper badge supplies the livery-specific colour.
                plate.face(WHITE, [face[i - 1], face[i], lip[i], lip[i - 1]], (0, 0, end))
                for a, b, n in [
                    (lip, slot, inward),
                    (slot, back, inward),
                    (back, base, (0, 0, -end)),
                ]:
                    plate.face(raw, [a[i - 1], a[i], b[i], b[i - 1]], n)
                if i in (1, 5) or (outer == 126 and i in (2, 3, 4)):
                    plate.face(raw, [face[i - 1], face[i], base[i], base[i - 1]], (-inward[0], -inward[1], 0))
        for x in (63, 121):
            plate.boss(NYLON, (side * x, 29, end * 77), 2.5, end * 1.5, 2, 6)
    return plate


def pickup(payload):
    """Adapt the pinned GLB, keeping the authored rig and proxies."""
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
    assert len(doc["materials"]) == electric.INSULATION
    doc["materials"].append(
        dict(
            name="MT8_Insulation_Red",
            doubleSided=True,
            pbrMetallicRoughness=dict(
                baseColorFactor=[0.63, 0.012, 0.009, 1], metallicFactor=0, roughnessFactor=0.57
            ),
        )
    )
    # GroundDamageView keeps light surfaces rigid. Share that treatment with the
    # non-emissive cups and rings without binding them to an electrical circuit.
    for index, label, rgb, metal, rough in [
        (HOUSING, "Housing", [0.012, 0.014, 0.018], 0.0, 0.43),
        (REFLECTOR, "Reflector", [0.77, 0.81, 0.86], 0.86, 0.19),
    ]:
        assert len(doc["materials"]) == index
        doc["materials"].append(
            dict(
                name="MT8_Light_" + label,
                doubleSided=True,
                pbrMetallicRoughness=dict(
                    baseColorFactor=[*rgb, 1], metallicFactor=metal, roughnessFactor=rough
                ),
            )
        )
    shell = Shell([*range(7), CARBON, STOP, REVERSE, BRIGHT, HOUSING, REFLECTOR])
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

    def chassis_parts(mesh):
        # Preserve the pinned rails, trays, bulkheads, braces and upper pins.
        # The old solid towers and their top bars share two material streams.
        part = Shell([])
        for primitive in mesh["primitives"]:
            material = primitive["material"]
            attrs = primitive["attributes"]
            positions = list(stream(attrs["POSITION"], "<3f"))
            normals = list(stream(attrs["NORMAL"], "<3f"))
            indices = [i for (i,) in stream(primitive["indices"], "<H")]
            if material in (suspension.TEAL, suspension.ALLOY):
                is_plate = material == suspension.TEAL
                if is_plate:
                    electric.extend_tray(positions)
                remove = {
                    i
                    for i, (x, y, z) in enumerate(positions)
                    if (y > 0.029 and 0.206 < abs(z) < 0.214 and abs(x) > 0.046 if is_plate else y > 0.131)
                }
                assert len(remove) == (176 if is_plate else 80)
                kept_vertices = (i for i in range(len(positions)) if i not in remove)
                keep = {i: j for j, i in enumerate(kept_vertices)}
                assert all(len(set(indices[i : i + 3]) & remove) in (0, 3) for i in range(0, len(indices), 3))
                positions = [positions[i] for i in keep]
                normals = [normals[i] for i in keep]
                indices = [keep[i] for i in indices if i in keep]
            part.surfaces[material] = (positions, normals, indices)
        suspension.towers(part)
        return primitives(part)

    shocks = {}
    wheels = {}
    for mesh in doc["meshes"]:
        if mesh is body:
            mesh["primitives"] = primitives(shell)
        elif mesh["name"] == "Chassis":
            mesh["primitives"] = chassis_parts(mesh)
        elif mesh["name"] == "Propulsion":
            drive = Shell(
                [
                    electric.MOTOR,
                    NYLON,
                    suspension.ALLOY,
                    electric.WRAP,
                    ALLOY,
                    WHITE,
                    electric.GRAPHITE,
                    electric.INSULATION,
                ]
            )
            electric.build(drive)
            mesh["primitives"] = primitives(drive)
        elif "_Shock" in mesh["name"]:
            kind = mesh["name"].split("_")[-1]
            if kind not in shocks:
                part = Shell([])
                suspension.shock(part, kind)
                shocks[kind] = primitives(part)
            mesh["primitives"] = shocks[kind]
        elif mesh["name"].endswith("_WheelMesh"):
            side = -1 if mesh["name"][1] == "L" else 1
            if side not in wheels:
                wheel = Wheel(side)
                wheel.build()
                wheels[side] = primitives(wheel)
            mesh["primitives"] = wheels[side]
        else:
            bumper = mesh["name"] in ("Bumper_F", "Bumper_R")
            if bumper:
                badge = mesh["primitives"].pop()
                assert badge["material"] == WHITE
            for primitive in mesh["primitives"]:
                primitive["indices"] = retain(primitive["indices"])
                primitive["attributes"] = {k: retain(v) for k, v in primitive["attributes"].items()}

            if bumper:
                end = -1 if mesh["name"] == "Bumper_F" else 1
                mesh["primitives"].extend(primitives(bumper_face(end)))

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
