"""Pod, rolls and figure of the toy parachute. Metres, Godot axes: +X right, +Y up, -Z forward.

A Part keeps shared points (one texture column each) apart from the corners that a UV seam splits."""
import math

import numpy as np

ATLAS = 512
# Pixel rectangles in the shared colour texture: x, y, width, height. Two pixels inside each one stay as a gutter.
RECTS = {
    "helmet": (0, 0, 256, 112), "face": (256, 0, 160, 80), "goggles": (416, 0, 96, 48), "torso": (0, 112, 192, 72),
    "arm": (192, 112, 96, 72), "leg": (288, 112, 96, 72), "boot": (384, 80, 64, 64), "pack": (448, 80, 64, 64),
    "metal": (384, 144, 64, 40), "white": (448, 144, 64, 40),
    "body": (0, 184, 512, 184), "nose": (0, 368, 144, 144), "tail": (144, 368, 144, 144),
    "shutter": (288, 368, 160, 144), "rubber": (448, 368, 64, 72), "end": (448, 440, 64, 72),
}


def rect_uv(name, u, v):
    x, y, w, h = RECTS[name]
    return (x + 2 + u * (w - 4)) / ATLAS, (y + 2 + v * (h - 4)) / ATLAS


class Part:
    """points per pose, corner list [(point, uv, colour)], triangles over corners (counterclockwise outside)."""

    def __init__(self):
        self.points, self.corners, self.triangles = [], [], []

    def corner(self, point, uv, colour):
        self.corners.append((point, uv, colour))
        return len(self.corners) - 1

    def face(self, *corners):
        for i in range(1, len(corners) - 1):
            triangle = (corners[0], corners[i], corners[i + 1])
            if len({self.corners[c][0] for c in triangle}) == 3:
                self.triangles.append(triangle)

    def outward(self, first):
        """Turns the triangles from `first` on, which form one closed lump, to face out."""
        lump = np.array([[self.points[self.corners[c][0]] for c in t] for t in self.triangles[first:]])
        lump -= lump.reshape(-1, 3).mean(0)
        if np.einsum("ij,ij->", lump[:, 0], np.cross(lump[:, 1], lump[:, 2])) < 0:
            self.triangles[first:] = [t[::-1] for t in self.triangles[first:]]


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def tube(part, rings, sides, rect, colour, phase=0.0, change=None):
    """rings: (centre, side axis, front axis) with the axes already scaled. A zero side axis makes a pole.

    change = (ring, colour): a hard colour change at that ring."""
    rows, start = [], len(part.triangles)
    for i, (centre, side, front) in enumerate(rings):
        v = i / (len(rings) - 1)
        centre, side, front = (np.asarray(x, float) for x in (centre, side, front))
        first = len(part.points)
        pole = not side.any()
        if pole:
            part.points.append(centre)
        else:
            for k in range(sides):
                a = math.tau * (k + phase) / sides
                part.points.append(centre + side * math.sin(a) - front * math.cos(a))
        def row():
            return [part.corner(first if pole else first + k % sides,
                rect_uv(rect, (k + 0.5 * pole) / sides, v), colour) for k in range(sides + 1)]
        above = row()
        if change and i == change[0]:
            colour = change[1]
            rows.append((above, row()))
        else:
            rows.append((above, above))
    for (_, a), (b, _) in zip(rows, rows[1:]):
        for k in range(sides):
            part.face(a[k], a[k + 1], b[k + 1], b[k])
    part.outward(start)


def normals(points, triangles, corners):
    result = np.zeros((len(points), 3))
    points = np.asarray(points)
    for triangle in triangles:
        i, j, k = (corners[c][0] for c in triangle)
        n = np.cross(points[j] - points[i], points[k] - points[i])
        for p in (i, j, k):
            result[p] += n
    return result / np.maximum(np.linalg.norm(result, axis=1, keepdims=True), 1e-12)


# ---------------------------------------------------------------- figure

SUIT, HAT, PLAIN = (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 0)
LAMPS = ("right", "left", "top")
WRIST = 2  # ring of the arm where the sleeve ends; the mitten takes no player colour

POSES = {
    # Hands hold the risers. Boots end 35 mm below the origin, the contact distance of the flight law.
    "hanging": dict(hips=(0, -0.0125, 0.0005), chest=(0, 0.0030, 0), head=(0, 0.0190, -0.0008), tilt=0.10,
        elbow=((0.0185, 0.0050, -0.0010), (-0.0185, 0.0050, -0.0010)),
        hand=((0.0205, 0.0195, -0.0030), (-0.0205, 0.0195, -0.0030)),
        knee=((0.0070, -0.0200, -0.0045), (-0.0072, -0.0205, -0.0030)),
        ankle=((0.0078, -0.0290, -0.0015), (-0.0080, -0.0290, 0.0002)), toe=(0, -0.12, -1), riser=(0.0205, 0.0225, -0.003)),
    # A second leg position for a gentle kick under the canopy.
    "kicking": dict(hips=(0, -0.0125, 0.0005), chest=(0, 0.0030, 0), head=(0, 0.0190, -0.0008), tilt=0.02,
        elbow=((0.0185, 0.0050, -0.0010), (-0.0185, 0.0050, -0.0010)),
        hand=((0.0205, 0.0195, -0.0030), (-0.0205, 0.0195, -0.0030)),
        knee=((0.0072, -0.0205, -0.0028), (-0.0070, -0.0200, -0.0048)),
        ankle=((0.0080, -0.0290, 0.0010), (-0.0078, -0.0288, -0.0020)), toe=(0, -0.12, -1), riser=(0.0205, 0.0225, -0.003)),
    "sitting": dict(hips=(0, -0.0275, 0.0040), chest=(0, -0.0120, 0.0060), head=(0, 0.0040, 0.0045), tilt=-0.12,
        elbow=((0.0185, -0.0085, 0.0035), (-0.0165, -0.0200, 0.0010)),
        hand=((0.0225, 0.0055, 0.0005), (-0.0130, -0.0270, -0.0080)),
        knee=((0.0085, -0.0225, -0.0090), (-0.0080, -0.0280, -0.0080)),
        ankle=((0.0100, -0.0300, -0.0170), (-0.0095, -0.0300, -0.0200)), toe=(0, 0.75, -0.65), riser=(0.0085, -0.0060, 0.010)),
    # Water level is 35 mm below the origin: head, chest, hands and boots stay above it.
    "floating": dict(hips=(0, -0.0385, -0.0040), chest=(0, -0.0320, 0.0110), head=(0, -0.0235, 0.0245), tilt=-0.75,
        elbow=((0.0195, -0.0330, 0.0085), (-0.0195, -0.0330, 0.0085)),
        hand=((0.0300, -0.0315, 0.0020), (-0.0300, -0.0315, 0.0020)),
        knee=((0.0085, -0.0365, -0.0135), (-0.0080, -0.0360, -0.0130)),
        ankle=((0.0100, -0.0350, -0.0225), (-0.0095, -0.0345, -0.0225)), toe=(0, 0.85, -0.5), riser=(0.0090, -0.0290, 0.0190)),
}


def figure(pose):
    """The toy of our own design: big helmet, goggles, smile, mittens, boots, a small open pack and three lamp seats."""
    p, part, x = POSES[pose], Part(), np.array((1.0, 0, 0))
    head, chest, hips = (np.array(p[k], float) for k in ("head", "chest", "hips"))
    up = unit((0, math.cos(p["tilt"]), math.sin(-p["tilt"])))
    front = np.cross(up, x)  # points forward
    spine = unit(chest - hips)
    belly = np.cross(spine, x)

    def ball(centre, r, levels, sides, rect, colour, stretch=1.0, start=0.0, stop=1.0):
        rings = []
        for i in range(levels + 1):
            a = math.pi * (start + (stop - start) * i / levels)
            s = max(0.0, math.sin(a)) if 0 < i < levels or start or stop < 1 else 0.0
            rings.append((centre + up * r * stretch * math.cos(a), x * r * s, front * r * 1.04 * s))
        tube(part, rings, sides, rect, colour)

    # Helmet: open below, with a rolled rim. The face sits inside.
    rings = []
    for a, k in ((0, 1), (0.17, 1), (0.34, 1), (0.5, 1), (0.63, 1.0), (0.665, 0.93)):
        s = math.sin(math.pi * a) * 0.0170 * k
        rings.append((head + up * (0.0165 * math.cos(math.pi * a) + 0.0008), x * s, front * s * 1.05))
    tube(part, rings, 12, "helmet", HAT)
    ball(head - up * 0.0022 + front * 0.0012, 0.0140, 4, 10, "face", PLAIN, 0.98, 0.36, 1.0)

    # Goggles: a wraparound lens standing off the helmet.
    rows = []
    for j, (e, r) in enumerate(((0.36, 0.0164), (0.27, 0.0190), (-0.13, 0.0190), (-0.24, 0.0158))):
        row = []
        for i in range(7):
            w = (i / 6 - 0.5) * 2
            k = r if 0 < i < 6 else min(r, 0.0166)
            a, lift = w * 1.12, e - 0.10 * abs(w) ** 3 * (1 if j < 2 else -1)
            part.points.append(head + (x * math.sin(a) + front * math.cos(a) * 1.05) * k * math.cos(lift) + up * k * math.sin(lift))
            row.append(part.corner(len(part.points) - 1, rect_uv("goggles", i / 6, j / 3), PLAIN))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(6):
            part.face(a[i], a[i + 1], b[i + 1], b[i])

    low = hips - spine * 0.0045
    tube(part, [(chest + spine * 0.0050, x * 0.0058, belly * 0.0052), (chest + spine * 0.0012, x * 0.0112, belly * 0.0082),
        (hips + spine * 0.0055, x * 0.0118, belly * 0.0092), (hips, x * 0.0108, belly * 0.0088), (low, x * 0, belly)], 10, "torso", SUIT)
    for side in (0, 1):
        sign = 1 - 2 * side
        shoulder = chest + x * sign * 0.0090 + spine * 0.0008
        elbow, hand = np.array(p["elbow"][side]), np.array(p["hand"][side])
        reach = unit(hand - elbow)
        limb(part, [(shoulder, 0.0046), (elbow, 0.0044), (hand - reach * 0.0040, 0.0042), (hand - reach * 0.0014, 0.0058),
            (hand + reach * 0.0018, 0.0049), (hand + reach * 0.0036, 0.0)], 6, "arm", SUIT, (WRIST, PLAIN))
        hip = hips + x * sign * 0.0062 - spine * 0.0010
        knee, ankle = np.array(p["knee"][side]), np.array(p["ankle"][side])
        limb(part, [(hip, 0.0056), (knee, 0.0054), (ankle, 0.0050)], 6, "leg", SUIT)
        toe = unit(p["toe"])
        limb(part, [(ankle - toe * 0.0052, 0.0), (ankle - toe * 0.0034, 0.0056), (ankle + toe * 0.0030, 0.0060),
            (ankle + toe * 0.0076, 0.0)], 6, "boot", PLAIN)
    back = -belly
    tube(part, [(chest + back * 0.0060 - spine * 0.002, x * 0.0080, spine * 0.0082),
        (chest + back * 0.0125 - spine * 0.002, x * 0.0072, spine * 0.0074),
        (chest + back * 0.0135 - spine * 0.002, x * 0, spine)], 8, "pack", PLAIN, 0.5)

    for lamp, (direction, seat) in enumerate(((x, 0.0160), (-x, 0.0160), (up, 0.0168))):
        tag = (lamp + 1) / 4
        a = up if lamp < 2 else x
        b = np.cross(direction, a)
        base = head + direction * seat + up * (0.0030 if lamp < 2 else 0.0008)
        tube(part, [(base + direction * 0.0030, a * 0.0030, b * 0.0030), (base - direction * 0.0012, a * 0.0044, b * 0.0044)],
            6, "metal", (0, 0, 0, tag))
        lens(part, base + direction * 0.0034, direction, a, b, tag)
    risers = [np.array(p["riser"]) * (s, 1, 1) for s in (1, -1)]
    return part, risers


LENS_R = 0.0036


def lens(part, centre, direction, a, b, tag, sides=6):
    rings = []
    for angle in (0, 0.27, 0.6, 1.0):
        s = math.sin(math.pi * angle) if angle < 1 else 0.0
        rings.append((centre + direction * LENS_R * math.cos(math.pi * angle), a * LENS_R * s, b * LENS_R * s))
    tube(part, rings, sides, "white", (0, 0, 1, tag))


def limb(part, path, sides, rect, colour, change=None):
    path = [(np.asarray(c, float), r) for c, r in path]
    rings, a = [], None
    for i, (c, r) in enumerate(path):
        axis = unit(path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0])
        if a is None:
            a = np.array((1.0, 0, 0)) if abs(axis[0]) < 0.8 else np.array((0, 0, 1.0))
        a = unit(a - axis * np.dot(a, axis))  # carried along the limb, so a bend never twists it
        b = np.cross(axis, a)
        rings.append((c, a * r, b * r))
    tube(part, rings, sides, rect, colour, 0.0, change)


def far_figure(pose):
    """24 triangles for the body and 4 for each lamp."""
    p, part, x = POSES[pose], Part(), np.array((1.0, 0, 0))
    head, chest, hips = (np.array(p[k], float) for k in ("head", "chest", "hips"))
    knee = (np.array(p["ankle"][0]) + np.array(p["ankle"][1])) / 2
    up = unit((0, math.cos(p["tilt"]), math.sin(-p["tilt"])))
    front = np.cross(up, x)
    tube(part, [(head + up * 0.018, x * 0, front), (head, x * 0.0185, front * 0.0195), (head - up * 0.016, x * 0, front)],
        4, "white", HAT)
    spine = unit(chest - hips)
    belly = np.cross(spine, x)
    tube(part, [(chest + spine * 0.006, x * 0, belly), (chest, x * 0.0155, belly * 0.011), (hips, x * 0.0135, belly * 0.0115),
        (knee - np.array((0, 0.004, 0)), x * 0, belly)], 4, "white", SUIT, 0.5)
    for lamp, (direction, seat) in enumerate(((x, 0.0160), (-x, 0.0160), (up, 0.0168))):
        tag = (lamp + 1) / 4
        a = up if lamp < 2 else x
        b = np.cross(direction, a)
        centre = head + direction * (seat + 0.0034) + up * (0.0030 if lamp < 2 else 0.0008)
        tube(part, [(centre + direction * LENS_R, a * 0, b), (centre - direction * LENS_R / 3, a * LENS_R * 0.943, b * LENS_R * 0.943)],
            3, "white", (0, 0, 1, tag))
        n = len(part.corners)
        part.face(n - 2, n - 3, n - 4)
        part.outward(len(part.triangles) - 4)
    return part


# ---------------------------------------------------------------- pod

HALF = np.array((0.054, 0.035, 0.1075))
FLOOR_Y = -0.0337        # sliding path of the shutters
RAIL_X, RAIL_R = 0.0395, 0.0085
SHUTTER = 0.0425         # length of one half along the path
TRAVEL = 0.0385
IVORY_KIND = (0, 0, 0, 0)


def pod():
    """Rounded body with two side windows, tambour shutters that slide up inside the walls, and a rubber saddle."""
    part = Part()
    # Outline from the right lip, over the top, to the left lip: a soft box, squarer below to hold the shutters.
    outline = [(0.0410, -0.0318), (0.0410, -0.0350)]
    for i in range(23):
        a = math.radians(-66 + (180 + 132) * i / 22)
        c, s = math.cos(a), math.sin(a)
        n = 2 / (3.4 if s >= 0 else 7.0)
        outline.append((HALF[0] * math.copysign(abs(c) ** n, c), HALF[1] * math.copysign(abs(s) ** n, s)))
    outline += [(-0.0410, -0.0350), (-0.0410, -0.0318)]
    outline = np.array(outline)
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(outline, axis=0), axis=1))])
    length /= length[-1]
    stations = [-0.0880, -0.0780, -0.0740, 0.0, 0.0740, 0.0780, 0.0880]
    sides = [i for i in range(len(outline) - 1) if 0.0 <= (outline[i, 1] + outline[i + 1, 1]) / 2 <= 0.0215 and abs(outline[i, 0]) > 0.045]
    rows = []
    for z in stations:
        row = []
        for i, (px, py) in enumerate(outline):
            part.points.append(np.array((px, py, z)))
            row.append(part.corner(len(part.points) - 1, rect_uv("body", (z + 0.0880) / 0.176, length[i]), IVORY_KIND))
        rows.append(row)
    for j, (a, b) in enumerate(zip(rows, rows[1:])):
        for i in range(len(outline) - 1):
            if i in sides and 1 <= j <= 4 and not j in (1, 4):
                continue  # window
            part.face(a[i], a[i + 1], b[i + 1], b[i])
    window_sills(part, outline, sides, 0.0740)
    for sign, rect in ((-1, "nose"), (1, "tail")):
        cap(part, outline[1:-1], sign, rect)
    saddle(part)
    leaves(part)
    return part


def window_sills(part, outline, sides, z):
    """An inward lip around each window gives the shell a visible thickness."""
    for right in (True, False):
        run = [i for i in sides if (outline[i, 0] > 0) == right]
        loop = [(outline[i], -z) for i in run + [run[-1] + 1]] + [(outline[i], z) for i in reversed(run + [run[-1] + 1])]
        first = len(part.points)
        for (px, py), pz in loop:
            part.points.append(np.array((px, py, pz)))
            part.points.append(np.array((px * 0.955, py, pz)))
        n = len(loop)
        for k in range(n):
            q = [first + 2 * k, first + 2 * ((k + 1) % n), first + 2 * ((k + 1) % n) + 1, first + 2 * k + 1]
            part.face(*[part.corner(c, rect_uv("rubber", 0.2 + 0.6 * (i % 3 > 0), 0.05 + 0.2 * (i > 1)), IVORY_KIND) for i, c in enumerate(q)])


def cap(part, outline, sign, rect):
    """Rounded end, closed below by a flat sill that also covers the ends of the shutters."""
    rows = []
    for k, (depth, size) in enumerate(((0.0, 1.0), (0.45, 0.955), (0.80, 0.80), (0.97, 0.52), (1.0, 0.0))):
        z = sign * (0.0880 + 0.0195 * depth)
        row = []
        if size == 0:
            part.points.append(np.array((0, 0.0, z)))
        for px, py in outline:
            if size:
                part.points.append(np.array((px * size, py * size, z)))
            u, v = 0.5 + 0.5 * px / HALF[0] * size * sign, 0.5 - 0.5 * py / HALF[1] * size
            row.append(part.corner(len(part.points) - 1, rect_uv(rect, u, v), IVORY_KIND))
        rows.append(row)
    n = len(outline)
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            j = (i + 1) % n
            quad = (a[i], a[j], b[j], b[i])
            part.face(*(quad if sign > 0 else quad[::-1]))
    inner = [part.corner(part.corners[c][0], rect_uv("rubber", 0.5, 0.9), IVORY_KIND) for c in rows[0]]
    centre = part.corner(len(part.points), rect_uv("rubber", 0.5, 0.9), IVORY_KIND)
    part.points.append(np.array((0, 0.0, sign * 0.0879)))
    for i in range(n):
        triangle = (centre, inner[(i + 1) % n], inner[i])
        part.face(*(triangle if sign > 0 else triangle[::-1]))


def saddle(part):
    """Reaches 5 mm above the seat plane so a curved belly shows no gap."""
    rings = []
    for y, sx, sz in ((0.0300, 0.0290, 0.0620), (0.0380, 0.0250, 0.0580), (0.0400, 0.0215, 0.0540)):
        rings.append([(np.array((sx * math.copysign(abs(math.sin(a)) ** 0.5, math.sin(a)), y,
            sz * math.copysign(abs(math.cos(a)) ** 0.35, math.cos(a))))) for a in [math.tau * k / 16 for k in range(16)]])
    rows = []
    for j, ring in enumerate(rings):
        first = len(part.points)
        part.points += ring
        rows.append([part.corner(first + k % 16, rect_uv("rubber", k / 16, 0.35 + 0.2 * j), IVORY_KIND) for k in range(17)])
    for a, b in zip(rows, rows[1:]):
        for k in range(16):
            part.face(a[k], a[k + 1], b[k + 1], b[k])
    part.face(*rows[-1][:16])


def rail(s):
    """Position and outward normal of the right shutter at path length s. The game's shader repeats this."""
    if s < RAIL_X:
        return np.array((s, FLOOR_Y)), np.array((0, -1.0))
    a = min((s - RAIL_X) / RAIL_R, math.pi / 2)
    p = np.array((RAIL_X + RAIL_R * math.sin(a), FLOOR_Y + RAIL_R * (1 - math.cos(a))))
    return p + (0, max(0.0, s - RAIL_X - RAIL_R * math.pi / 2)), np.array((math.sin(a), -math.cos(a)))


def leaves(part, slats=11):
    """Two tambour halves. Colour alpha marks them (right 1, left 0.5) and colour red holds the path length."""
    for sign, tag in ((1, 1.0), (-1, 0.5)):
        rows = []
        for i in range(slats + 1):
            s = SHUTTER * i / slats
            (px, py), _ = rail(s)
            row = []
            for j, z in enumerate((-0.0878, 0.0878)):
                part.points.append(np.array((sign * px, py, z)))
                row.append(part.corner(len(part.points) - 1, rect_uv("shutter", i / slats, j if sign > 0 else j), (s / SHUTTER, 0, 0, tag)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            quad = (a[0], b[0], b[1], a[1])
            part.face(*(quad if sign > 0 else quad[::-1]))


ROLL_R = 0.0215


def rolls():
    """Four packed toys in one mesh. Colour red holds the slot (0, 1/3, 2/3, 1), UV.x the length across the bay."""
    part = Part()
    for slot in range(4):
        rows = []
        profile = ((-0.0350, 0.0), (-0.0348, 0.0125), (-0.0300, 0.0205), (0.0, ROLL_R), (0.0300, 0.0205), (0.0348, 0.0125), (0.0350, 0.0))
        for px, r in profile:
            row, first = [], len(part.points)
            for k in range(11):
                a = math.tau * k / 11
                if r or k == 0:
                    wobble = 1 - 0.035 * (k % 2)
                    part.points.append(np.array((px, r * wobble * math.cos(a), r * wobble * math.sin(a))))
            for k in range(12):
                row.append(part.corner(first + (k % 11 if r else 0), (px / 0.07 + 0.5, k / 11), (slot / 3, r / ROLL_R, 0, 1)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for k in range(11):
                part.face(a[k], b[k], b[k + 1], a[k + 1])
        part.outward(slot * 110)
    return part


# ---------------------------------------------------------------- paint

def srgb(hex_colour):
    return np.array([int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)])


INK, IVORY, AMBER, RIM = (srgb(c) for c in ("21354c", "eff3ed", "ffa735", "49647c"))


def paint(scale=4):
    """RGBA colour before occlusion. Alpha 0 swaps the two player colours, for stripes and cuffs."""
    n = ATLAS * scale
    image = np.zeros((n, n, 4))
    image[..., 3] = 1

    def area(name):
        x, y, w, h = (k * scale for k in RECTS[name])
        g = 2 * scale
        u = ((np.arange(w) + 0.5 - g) / (w - 2 * g))[None, :].repeat(h, 0)
        v = ((np.arange(h) + 0.5 - g) / (h - 2 * g))[:, None].repeat(w, 1)
        return image[y:y + h, x:x + w], u, v

    def fill(block, mask, colour):
        block[mask, :3] = colour

    b, u, v = area("helmet")
    b[..., :3] = 1
    b[(np.abs(u - 0.5) < 0.045) | (u < 0.045) | (u > 0.955), 3] = 0          # centre stripe, front to back
    fill(b, v > 0.90, INK * 1.1)
    fill(b, (np.abs(v - 0.62) < 0.035), INK * 1.2)                            # goggle strap
    b[np.abs(v - 0.62) < 0.035, 3] = 1

    b, u, v = area("face")                                                    # u 0.5 = front
    b[..., :3] = srgb("f2b98c")
    du = u - 0.5
    smile = 0.50 + 0.12 * (1 - (du / 0.105) ** 2)
    fill(b, (np.abs(v - smile) < 0.028) & (np.abs(du) < 0.095), srgb("6b2b2b"))
    fill(b, ((np.abs(du) - 0.145) / 0.042) ** 2 + ((v - 0.46) / 0.075) ** 2 < 1, srgb("f08a78"))
    fill(b, v > 0.86, INK)

    b, u, v = area("goggles")
    b[..., :3] = INK * 0.8
    glass = (np.abs(u - 0.5) < 0.42) & (np.abs(v - 0.5) < 0.30)
    tint = srgb("16324f")[None, None] * (1 - v[..., None]) + srgb("3f8fae")[None, None] * v[..., None]
    b[glass, :3] = tint[glass]
    glint = np.abs((u - 0.30) + (v - 0.5) * 0.22) < 0.045
    fill(b, glass & glint, srgb("d7f1f6"))
    fill(b, glass & (np.abs((u - 0.40) + (v - 0.5) * 0.22) < 0.014), srgb("d7f1f6"))

    b, u, v = area("torso")
    b[..., :3] = 1
    du = u - 0.5
    straps = (np.abs(np.abs(du) - 0.115) < 0.026) & (v < 0.62)
    fill(b, straps | (np.abs(v - 0.62) < 0.05), INK)
    fill(b, (np.abs(du) < 0.03) & (np.abs(v - 0.62) < 0.05), AMBER)
    fill(b, (np.abs(du) < 0.005) & (v < 0.57), np.array((0.7, 0.7, 0.7)))
    b, u, v = area("arm")
    b[..., :3] = 1
    wrist = WRIST / 5
    b[(v > wrist - 0.09) & (v < wrist), 3] = 0
    fill(b, v > wrist + 0.02, srgb("f4f1e6"))
    b, u, v = area("leg")
    b[..., :3] = 1
    b[np.abs(v - 0.52) < 0.07, 3] = 0
    b, u, v = area("boot")
    b[..., :3] = INK * 0.95
    fill(b, np.abs(v - 0.62) < 0.05, AMBER)
    b, u, v = area("pack")
    b[..., :3] = INK * 1.25
    fill(b, (v > 0.60), INK * 0.75)
    b, u, v = area("metal")
    b[..., :3] = RIM * 0.8
    b, u, v = area("white")
    b[..., :3] = 1

    b, u, v = area("body")                                                    # u along, v lip to lip over the top
    b[..., :3] = IVORY
    edge = np.abs(v - 0.5)
    fill(b, edge > 0.445, INK)                                                # rails
    fill(b, np.abs(edge - 0.432) < 0.006, AMBER)
    fill(b, np.abs(u - 0.5) > 0.487, RIM)                                     # joint rings
    shoulder = np.abs(edge - 0.165) < 0.012
    fill(b, shoulder, INK)
    for end, sign in (("nose", 1), ("tail", -1)):
        b, u, v = area(end)
        b[..., :3] = IVORY
        px, py = (u - 0.5) * 2 * HALF[0] * 1000, (0.5 - v) * 2 * HALF[1] * 1000
        fill(b, (np.abs(px) / 39) ** 3.4 + (np.abs(py) / 25) ** 3.4 < 1, INK)
        if end == "tail":                                                     # parachute badge
            dome = (px / 19) ** 2 + ((py - 1) / 15) ** 2 < 1
            gore = np.floor((np.arctan2(py - 1, px)) / math.pi * 6)
            fill(b, dome & (py > 1) & (gore % 2 == 0), AMBER)
            fill(b, dome & (py > 1) & (gore % 2 == 1), IVORY)
            for t in (-1, -0.35, 0.35, 1):
                fill(b, (np.abs(px - t * 18 * (py + 14) / 15) < 0.8) & (py < 1) & (py > -14), IVORY)
            fill(b, px ** 2 + (py + 15) ** 2 < 14, AMBER)
        else:
            fill(b, (np.abs(px) < 24) & (np.abs(py) < 1.6), AMBER)
    b, u, v = area("shutter")                                                 # u from the seam outward, v along
    b[..., :3] = IVORY
    fill(b, u < 0.62, INK)
    arrow = np.abs(np.abs(v - 0.5) * 2 / 0.30 + u / 0.50 - 1) < 0.17                # a diamond that parts in the middle
    fill(b, arrow & (u < 0.60), AMBER)
    groove = np.abs((u * 11 + 0.5) % 1 - 0.5) / 11
    b[groove < 0.010, :3] *= 0.62
    fill(b, u < 0.022, AMBER)
    b, u, v = area("rubber")
    b[..., :3] = INK * 0.8
    b, u, v = area("end")
    b[..., :3] = 1
    small = image.reshape(ATLAS, scale, ATLAS, scale, 4).mean((1, 3))
    return small
