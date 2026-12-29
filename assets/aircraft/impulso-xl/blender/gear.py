"""Impulso XL running gear. Visual estimates in millimetres, level-flight pose.

The PA Addiction XL product and flying photos inform the swept legs, spats
and wire tail spring. The stripe layout, hubs and fittings are our own.
"""

from math import cos, hypot, pi, sin, tau

MAIN = "Main gear"
TAIL = "Tail gear"
TRACK_HALF = 218
MAIN_AXLE = (263, -252)
TAIL_AXLE = (1380, -149)


def _wheel(g, side, y, z, parent, group, *, tail=False):
    """Revolve closed profiles about X. Only the tyre, hub and bushes spin."""
    x = side * TRACK_HALF if not tail else 0
    suffix = "tail" if tail else parent[-1]

    def turn(name, mat, profile, n=48):
        circles = [(cos(tau * i / n), sin(tau * i / n)) for i in range(n)]
        rings = [[(x + d, y + r * c, z + r * s) for c, s in circles]
                 for d, r in profile]
        g.loft(name + " " + suffix, rings[::-1], mat, parent, group, smooth=True, loop=True)

    # Half sections from the bead to the middle of the running surface.
    # The small grooves and moulded rings are geometry, including inside the spat.
    if tail:
        tread = [(3.3, 7), (3.9, 7.5), (4.3, 9.4), (4.1, 10.7), (3.5, 12.7),
                 (2.6, 14), (1.4, 14.8), (.45, 15)]
        flange = [(2.9, 5.9), (3.6, 6.6), (3.6, 7.4), (2.6, 7.4), (2.5, 7)]
        hub = [(4, 1.85), (4, 2.75), (3.6, 3.1), (2.3, 3.1)]
        sleeve = [(3.8, 1.32), (4.25, 1.48), (4.25, 2.05), (3.8, 1.9)]
        n = 40
    else:
        tread = [(7.5, 16.8), (8.7, 17.2), (9.4, 18.4), (9.8, 20),
                 (10.1, 20.3), (9.9, 20.6), (10.2, 23.5), (10.15, 25.2),
                 (10.3, 25.5), (10.05, 25.8), (9.6, 28.9), (8.8, 31),
                 (7.4, 33), (5.7, 34.2), (4.4, 34.6), (4.2, 33.7),
                 (3.5, 33.8), (3.3, 34.8), (1.4, 35)]
        flange = [(5.8, 14.9), (7.4, 15.3), (8.4, 16.2), (8.4, 17.6),
                  (7.3, 17.6), (7, 17)]
        hub = [(9, 2.95), (9, 4.7), (8.6, 5.1), (5.3, 5.3), (4.8, 6.2)]
        sleeve = [(8.5, 2.08), (9.3, 2.35), (9.3, 3.4), (8.5, 3.0)]
        n = 64
    nylon = "black" if tail else "ivory"
    for name, mat, half, segments in (
        ("Tyre", "rubber", tread, n), ("Rim", nylon, flange, n),
        ("Hub", nylon, hub, 32), ("Oilite bush", "gold", sleeve, 28),
    ):
        turn(name, mat, half + [(-d, r) for d, r in reversed(half)], segments)

    # Tapered webs leave actual daylight between the spokes.
    for i in range(5):
        angle = tau * i / 5
        c, s = cos(angle), sin(angle)
        stations = ((2.6, 1.9, .85), (6.4, 1.25, .6)) if tail else (
            (5, 4.7, 1.8), (8, 3.5, 1.4), (13.5, 3, 1.25), (15.6, 3.8, 1.7))
        rings = []
        for r, a, b in stations:
            rings.append([(x + dx, y + r * c - t * s, z + r * s + t * c)
                          for dx, t in ((a, b), (-a, b), (-a, -b), (a, -b))])
        g.loft(f"Wheel web {suffix} {i + 1}", rings[::-1], nylon, parent, group, smooth=True)


def _bezier(p, t):
    u = 1 - t
    return tuple(a * u**3 + 3 * b * t * u**2 + 3 * c * t**2 * u + d * t**3
                 for a, b, c, d in zip(*p))


def _leg(g, sign, suffix):
    """Spring with flat root and axle pads, tapered chord and rounded edges."""
    # x, y, z, chord. The transition is tangent to each mounting flat.
    stations = [(1.2, 344.5, -104.8, 39), (38, 344.5, -104.8, 39)]
    for curve in (
        [stations[-1], (54, 344.5, -104.8, 39), (61, 339, -111, 38),
         (72, 333, -121, 36)],
        [(72, 333, -121, 36), (106, 315, -152, 30), (150, 291, -194, 24),
         (180, 273, -222, 21)],
        [(180, 273, -222, 21), (188, 268.2, -229.5, 20),
         (189.5, 263, -234, 19), (189.5, 263, -243, 19)],
    ):
        stations.extend(_bezier(curve, i / 8) for i in range(1, 9))
    stations += [(189.5, 263, -257, 19), (189.5, 263, -260, 16),
                 (189.5, 263, -261, 12)]
    sections = []
    for i, (x, y, z, width) in enumerate(stations):
        prev, nxt = stations[max(0, i - 1)], stations[min(len(stations) - 1, i + 1)]
        dx, dz = nxt[0] - prev[0], nxt[2] - prev[2]
        length = hypot(dx, dz)
        nx, nz = -dz / length, dx / length
        half = width / 2
        section = []
        for q in range(4):
            for angle in (0, pi / 4, pi / 2):
                t = q * pi / 2 + angle
                d = (1 if q in (0, 3) else -1) * 1.25 + .7 * cos(t)
                chord = (1 if q in (0, 1) else -1) * (half - .7) + .7 * sin(t)
                section.append((sign * (x + d * nx), y + chord, z + d * nz))
        sections.append(section if sign < 0 else section[::-1])
    g.loft("Swept carbon leaf " + suffix, sections, "carbon", "gear", MAIN, smooth=True)

    for i, (x, y) in enumerate(((14, 335), (14, 354), (41, 344.5))):
        for name, mat, radius, z0, z1, n in (
            ("Anchor", "steel", 1.6, -108, -98, 12),
            ("Cup washer", "alloy", 4.6, -107.6, -106.6, 20),
            ("Cap screw", "steel", 3.0, -110.1, -107.5, 16),
            ("Hex socket", "black", 1.5, -110.15, -109.9, 6),
        ):
            g.rod(f"{name} {suffix} {i + 1}", (sign * x, y, z0), (sign * x, y, z1),
                  radius, mat, "gear", MAIN, n=n)


def _spat(g, sign, suffix):
    """Hollow, painted wheel fairing. The rim bridges both skins around the slot."""
    # Axial station from wheel, half beam, half height, height above axle.
    fore = [(-67, 1.5, 2, 4), (-67, 14, 17, 4), (-46, 25.5, 35, 8),
            (-6, 25.5, 35, 10)]
    aft = [fore[-1], (40, 25.5, 35, 12), (97, 7, 5, 10), (114, 1.5, 2, 9)]
    stations = [_bezier(fore, i / 20) for i in range(20)]
    stations += [_bezier(aft, i / 20) for i in range(21)]
    coords, faces, colors, index = {}, [], [], {}
    verts = []

    def vertex(key):
        if key not in index:
            index[key] = len(verts)
            verts.append(coords[key])
        return index[key]

    def face(keys, color):
        indices = tuple(vertex(k) for k in keys)
        faces.append(indices if sign > 0 else indices[::-1])
        colors.append(color)

    # Colour boundaries follow the same lattice as the shell. No offset decals.
    for i, (dy, a, b, h) in enumerate(stations):
        t = (dy + 67) / 181
        start = .58 + .68 * sin(pi * t) + .23 * sin(tau * t)
        trim = start + .2
        end = trim + .27 + .15 * sin(pi * t)
        opening = 2.29 + (.1 if i in (12, 27) else 0)
        theta, bands = [], []
        for lo, hi, count, color in (
            (0, start, 7, 0), (start, trim, 2, 1), (trim, end, 3, 2),
            (end, end + .065, 1, 1), (end + .065, opening, 5, 0),
            (opening, pi, 4, 0),
        ):
            theta.extend(lo + (hi - lo) * j / count for j in range(count))
            bands.extend([color] * count)
        angles = theta + [pi] + [-v for v in theta[:0:-1]]
        paint = bands + bands[::-1]
        n = len(angles)
        for layer in (0, 1):
            inset = .95 * layer
            # Recess the inner caps to leave solid material at both ends.
            y = MAIN_AXLE[0] + dy + inset * ((1 - t)**8 - 1.8 * t**8)
            for j, angle in enumerate(angles):
                x = sign * (TRACK_HALF + (a - inset) * sin(angle))
                z = MAIN_AXLE[1] + h + (b - inset) * cos(angle)
                coords[layer, i, j] = (x, y, z)

    # Record boundary edges of the outer skin. The only uncapped loop is the
    # underside wheel opening, which gets a dark, full-thickness return.
    boundary = {}
    for i in range(len(stations) - 1):
        for j in range(n):
            if 12 <= i < 27 and 18 <= j < n - 18:
                continue
            k = (j + 1) % n
            loop = [(i, j), (i, k), (i + 1, k), (i + 1, j)]
            for u, v in zip(loop, loop[1:] + loop[:1]):
                if (v, u) in boundary:
                    del boundary[v, u]
                else:
                    boundary[u, v] = True
            face([(0, *p) for p in loop], paint[j])
            face([(1, *p) for p in reversed(loop)], 3)
    last = len(stations) - 1
    for layer in (0, 1):
        for i in (0, last):
            order = reversed(range(n)) if (layer == 0) == (i == 0) else range(n)
            face([(layer, i, j) for j in order], 0 if layer == 0 else 3)
    for u, v in boundary:
        if u[0] == v[0] and u[0] in (0, last):
            continue
        face([(0, *v), (0, *u), (1, *u), (1, *v)], 3)

    obj = g.mesh("Wheel spat " + suffix, verts, faces, "red", "gear", MAIN, smooth=True)
    for key in ("ivory", "navy", "carbon"):
        obj.data.materials.append(g.materials[key])
    for polygon, color in zip(obj.data.polygons, colors, strict=True):
        polygon.material_index = color


def _axle(g, sign, suffix):
    y, z = MAIN_AXLE
    for name, material, lo, hi, radius, n in (
        ("Axle", "chrome", 184, 236, 2, 16),
        ("Retaining head", "steel", 183.8, 187, 3.8, 6),
        ("Socket", "black", 183.7, 184, 2.1, 6),
        ("Washer", "alloy", 186.9, 187.7, 5.6, 24),
        ("Spat boss", "rubber", 191.3, 196, 7, 24),
        ("Spacer", "alloy", 195.9, 204.8, 3.5, 20),
        ("Axle stop", "steel", 204.7, 208.7, 4.3, 6),
        ("Thrust washer", "alloy", 227.3, 228.2, 4, 20),
        ("Locknut", "steel", 228.1, 233.2, 4.3, 6),
        ("Nylon insert", "navy", 233, 233.9, 3.2, 20),
    ):
        g.rod(f"{name} {suffix}", (sign * lo, y, z), (sign * hi, y, z),
              radius, material, "gear", MAIN, n=n)
    for name, material, lo, hi, radius, n in (
        ("Anti-turn pad", "rubber", 191.3, 195.1, 4.8, 20),
        ("Spat screw", "steel", 185, 196, 1.2, 10),
        ("Button", "alloy", 185.6, 187.7, 2.8, 16),
        ("Recess", "black", 185.5, 185.7, 1.45, 6),
    ):
        g.rod(f"{name} {suffix}", (sign * lo, y, z + 11), (sign * hi, y, z + 11),
              radius, material, "gear", MAIN, n=n)


def _tail(g):
    """Fixed rudder-post bearing, bent spring wire and free-running tail wheel."""
    g.box("Tail shoe", (0, 1307, -97.45), (17, 42, 2.1), "carbon", "gear", TAIL, bevel=.7)
    for x in (-4.5, 4.5):
        for y in (1292, 1315):
            g.rod(f"Shoe shank {x} {y}", (x, y, -98), (x, y, -91), 1.2,
                  "steel", "gear", TAIL)
            g.rod(f"Shoe screw {x} {y}", (x, y, -99), (x, y, -97.7), 2.1,
                  "alloy", "gear", TAIL, n=6)
    steer = "tail_steer"
    g.rod("Pivot bush", (0, 1325, -97.7), (0, 1325, -102), 4.2, "gold", "gear", TAIL, n=24)
    g.rod("Steering collar", (0, 1325, -101.95), (0, 1325, -107), 3.9,
          "steel", steer, TAIL, n=24)
    g.rod("Steering pin", (0, 1325, -96.6), (0, 1325, -107.6), 1.55,
          "chrome", steer, TAIL, n=12)
    # The raised dog engages the rudder base, carrying its movement to the spring.
    g.rod("Steering dog", (0, 1346, -105), (0, 1346, -92), 1.5, "steel", steer, TAIL)
    g.box("Rudder socket", (0, 1346, -97.7), (7, 11, 3.5), "carbon", steer, TAIL, bevel=.6)
    # One working turn with 3.2 mm pitch separates the two ends of the wire.
    spring = [(0, 1325, -104.5), (0, 1346, -104.5)]
    for i in range(38):
        angle = tau * i / 32
        spring.append((-3.2 * i / 32, 1350 + 6 * sin(angle), -110.5 + 6 * cos(angle)))
    spring.extend([(-5.7, 1365, -125), (-7, 1368, -130), (-7, 1378, -145)])
    for i in range(5):
        angle = i * pi / 8
        spring.append((-5 - 2 * cos(angle), 1379.1 + .9 * sin(angle), -147.2 - 1.8 * sin(angle)))
    g.wire("Tail spring", spring, 1.25, "chrome", steer, TAIL, n=12)
    y, z = TAIL_AXLE
    for name, material, lo, hi, radius in (
        ("Tail axle", "chrome", -5.1, 8.8, 1.25),
        ("Inner stop", "steel", -6.1, -4.25, 2.5),
        ("Wheel collet", "steel", 4.25, 8.2, 2.65),
    ):
        g.rod(name, (lo, y, z), (hi, y, z), radius, material, steer, TAIL, n=16)
    g.rod("Collet screw", (6.2, y, z + 2.4), (6.2, y, z + 3.3), 1.1,
          "black", steer, TAIL, n=6)
    _wheel(g, 1, y, z, "wheel_tail", TAIL, tail=True)


def build(g):
    for sign, suffix in ((-1, "L"), (1, "R")):
        _leg(g, sign, suffix)
        _wheel(g, sign, *MAIN_AXLE, "wheel_" + suffix, MAIN)
        _spat(g, sign, suffix)
        _axle(g, sign, suffix)
    _tail(g)
