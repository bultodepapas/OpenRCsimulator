"""Bisonte pickup tooling. Dimensions in millimetres, +Y up and -Z forward."""

import json
from math import cos, dist, sin, sqrt, tau
import struct

PAINT, GLASS, TRIM, HEAD, MARKER, WHITE, INK = range(7)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


class Shell:
    def __init__(self):
        self.surfaces = [([], [], []) for _ in range(7)]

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
        for point in points:
            positions.append(tuple(value / 1000 for value in point))
            normals.append(tuple(sign * x / length for x in n))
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
            (WHITE, 175, [(-74, 79), (-42, 72), (72, 79), (-38, 76)]),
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

    def fittings(self, s):
        # Hood louvers and paired post clips above the shock towers.
        for z in range(-222, -155, 12):
            self.box(TRIM, (s * 90, 160, z), (20, 8, 6))
        for z in (-230, 230):
            self.boss(TRIM, (s * 30, 145, z), 4, 29)
            self.boss(TRIM, (s * 30, 167, z), 10, 4)
            self.box(WHITE, (s * 30, 173, z), (22, 1.6, 1.6))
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

    def build(self):
        for s in (-1, 1):
            self.flank(s)
            self.cab(s)
            self.fittings(s)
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
        self.box(TRIM, (0, 164, 186), (215, 12, 154))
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


def pickup(payload):
    """Replace only the seven Body streams of the pinned, tightly packed GLB."""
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
    shell = Shell()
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

    data = bytearray()
    for surface, (positions, normals, indices) in enumerate(shell.surfaces):
        offset = surface * 3
        assert len(positions) == len(normals) < 65536
        for slot, values, fmt in [
            (offset, positions, "<3f"),
            (offset + 1, normals, "<3f"),
            (offset + 2, ((i,) for i in indices), "<H"),
        ]:
            start = len(data)
            for item in values:
                data.extend(struct.pack(fmt, *item))
            views[slot].update(byteOffset=start, byteLength=len(data) - start)
            data.extend(bytes(-len(data) % 4))
            accessors[slot]["count"] = len(indices) if slot == offset + 2 else len(positions)
        # Bounds must enclose the actual packed float32 coordinates.
        start = views[offset]["byteOffset"]
        coords = struct.iter_unpack("<3f", data[start : start + views[offset]["byteLength"]])
        axes = list(zip(*coords))
        accessors[offset].update(min=list(map(min, axes)), max=list(map(max, axes)))
    tail = views[21]["byteOffset"]
    delta = len(data) - tail
    for view in views[21:]:
        view["byteOffset"] += delta
    data.extend(binary[tail:])
    start = len(data)
    for uv in shell.trim_uv():
        data.extend(struct.pack("<2f", *uv))
    body["primitives"][TRIM]["attributes"]["TEXCOORD_0"] = len(accessors)
    accessors.append(
        dict(bufferView=len(views), componentType=5126, type="VEC2", count=len(shell.surfaces[TRIM][0]))
    )
    views.append(dict(buffer=0, byteOffset=start, byteLength=len(data) - start, target=34962))
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON")
        + header
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
