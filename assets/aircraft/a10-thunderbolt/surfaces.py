"""Closed wing, fairings, twin fins, stabilizer and independent control leaves."""

from math import pi, sin, cos, sqrt, dist
from kit import Group, pivot, TIP, D
from body import ellipse, smooth


def half_depth(chord, ratio, f):
    return (
        chord
        * 5
        * ratio
        * (0.2969 * sqrt(f) - 0.126 * f - 0.3516 * f * f + 0.2843 * f**3 - 0.1015 * f**4)
    )


def panel(g, stations, profile, corners, place, chart, leaf=0):
    """Cut the same local airfoil at each side of a hinge gap."""
    verts, faces = [], []
    n = 44
    for i, t in enumerate(stations):
        le, te, h, ratio = profile(t)
        a, b = corners(t, le, te)
        for k in range(n):
            q = (1 - cos(2 * pi * k / n)) * 0.5
            s = a + (b - a) * q
            f = max(0, min(1, (s - le) / (te - le)))
            # Blunt the trailing edge slightly, preserving a printable edge at the tip.
            d = half_depth(te - le, ratio, f)
            if k in (0, n // 2):
                d = 0
            elif a > le and q < 0.02:
                d *= 0.7 if q < 0.01 else 0.97
            elif b < te and q > 0.98:
                d *= 0.8 if q > 0.99 else 0.98
            offset = (1 if k < n // 2 else -1) * d
            if leaf:
                # Independent clamshell skins, shut. Keep a visible rebate at the trailing lip.
                offset = leaf * (0.21 + max(0.37, d) if offset > 0 else 0.21)
                if k in (0, n // 2):
                    offset = leaf * 0.34
            verts.append(place(t, s, h + offset, f))
            if i:
                start = (i - 1) * n
                j, l = start + k, start + (k + 1) % n
                faces.append((j, l, l + n, j + n))
    faces.extend((tuple(range(n)), tuple(range(len(verts) - n, len(verts)))))

    # Relax the rounded leading edge in arc length up to the sixth sample.
    # Map the two painted sides independently. Neutral finishes cover the
    # narrow unpainted returns inside the control gaps.
    coords = list(verts)
    for row, t in enumerate(stations):
        le, te, *_ = profile(t)
        a, b = corners(t, le, te)
        if a > le:
            continue
        for step in (1, -1):
            edge = [row * n + (step * k) % n for k in range(7)]
            arc = [0.0]
            for u, v in zip(edge, edge[1:]):
                arc.append(arc[-1] + dist(verts[u], verts[v]))
            for u, d in zip(edge[1:-1], arc[1:-1]):
                x, s, z = verts[u]
                coords[u] = (
                    x,
                    verts[edge[0]][1] + d / arc[-1] * (verts[edge[-1]][1] - verts[edge[0]][1]),
                    z,
                )
    if stations[0] > 500:
        # Spread the turned-down tip across its own painted strip.
        turn = stations.index(560)
        arc = [0.0]
        for j in range(turn + 1, len(stations)):
            arc.append(arc[-1] + dist(verts[j * n + 5], verts[(j - 1) * n + 5]))
        for j, d in enumerate(arc, turn):
            for k in range(n):
                x, s, z = coords[j * n + k]
                coords[j * n + k] = ((1 if x > 0 else -1) * (560 + (TIP - 560) * d / arc[-1]), s, z)

    def uv(f):
        top = (f[0] % n < n // 2) != (leaf < 0)
        return [chart(*coords[j], top) for j in f]

    def finish(f):
        if len(f) > 4:
            return "dark"
        k = f[0] % n
        if (a > le and k in (0, 1, n - 2, n - 1)) or (b < te and n // 2 - 2 <= k < n // 2 + 2):
            return "dark"
        return "skin"

    g.mesh(finish, verts, faces, uv=uv)


def _cover_panels(g, sign, positions, width, length, z):
    """Shallow framed fields on the moulded underside pads (rc11 and rc13)."""
    for x, s in positions:
        g.box("steel", (sign * x, s, z), (width, length, 0.86), 0.23)
        for i in range(4):
            for j in range(5):
                t = x + (i - 1.5) * (width - 1) / 4
                st = s + (j - 2) * (length - 1) / 5
                g.box(
                    "graphite", (sign * t, st, z - 0.43), ((width - 2) / 4, (length - 2) / 5, 0.21)
                )


def _wingtip_pad(g, sign):
    # rc13 shows one rounded housing tapering aft beyond the four covers.
    rows = []
    for s, w, bottom, top in smooth(
        [
            (516, 1, 29, 33),
            (521, 4.7, 25.5, 33),
            (526, 7.3, 23.8, 33),
            (548, 7.6, 23.8, 33),
            (582, 7.3, 23.8, 33),
            (592, 5.6, 25.4, 33),
            (602, 2.6, 28.3, 33),
            (608, 0.65, 30.3, 33),
        ]
    ):
        rows.append(
            [
                (sign * (571 + w * u), s, bottom + (v + 1) * (top - bottom) / 2)
                for u, v in [ellipse(k * pi / 12, 5) for k in range(24)]
            ]
        )
    g.grid("dark", rows)
    _cover_panels(g, sign, [(571, s) for s in (532, 546, 562, 576)], 10, 12.5, 23.77)


def _sponson_lip(g, sign):
    # A rolled lip wraps around the front, then runs on either side of
    # the flatter inset surface. Edges return into the existing sponson.
    rows = []
    for s, w, z, depth in smooth(
        [
            (390, 3, -33, 0.3),
            (397, 9, -38.7, 0.8),
            (406, 14, -42, 1.4),
            (416, 16, -43.6, 1.8),
            (435, 16.7, -43.6, 1.8),
            (451, 16.7, -43.6, 1.6),
            (456, 16, -42.6, 1.2),
        ]
    ):
        half = [
            (0.79, 0),
            (0.85, -0.2 * depth),
            (0.89, -0.85 * depth),
            (0.93, -depth),
            (0.97, -0.75 * depth),
            (1, 0),
            (1, 6),
            (0.85, 8),
        ]
        ring = half + [(-u, v) for u, v in reversed(half)]
        rows.append([(sign * (182 + w * u), s, z + v) for u, v in ring])
    g.grid("light", rows)
    _cover_panels(g, sign, [(x, s) for x in (175.75, 188.25) for s in (425, 441)], 11.2, 14, -43.65)


def wing(sign, side):
    section = "wing_" + side
    g = Group("Wing_" + side, section)
    dihedral = 0.0992

    def profile(t):
        r = max(0, t - 185)
        # Keep the lower contour while raising the crest to z ~51 at
        # lateral 560 in the front projection of the three-view.
        return (
            455 + 0.105 * r + 3.8 * min(1, r / 24),
            659 - 0.067 * r,
            1 + dihedral * r,
            0.177 - 0.052 * min(t, 185) / TIP + 0.0117 * r / 375,
        )

    def place(t, s, h, f):
        return (t * sign, s, h + 2 * sin(f * pi) - 2.1 * f)

    def chart(x, s, z, top):
        return (12 + abs(x) + (610 if sign > 0 else 0), s - 40 + (260 if not top else 0))

    stations = [41, 58, 125, 175, 185, 202, 209, 260, 321, 335, 400, 480, 535]
    panel(g, stations, profile, lambda t, a, b: (a, 578.25), place, chart)
    # The moulded saddle widens under each intake. Keep its trailing land
    # fixed and start the movable flap outboard of the fillet.
    panel(g, [41, 53, 70], profile, lambda t, a, b: (578.35, b), place, chart)
    g.rod("dark", (sign * 57, 575, 1), (sign * 57, 582, 1), 2)
    saddle = []
    for s, shoulder, edge, crown in smooth(
        [
            (489, 43, 49, 20),
            (530, 43, 54, 24),
            (572, 43, 60, 35),
            (610, 44, 65, 49),
            (635, 47, 68, 53.5),
            (655, 48, 65, 52),
            (675, 46, 56, 47),
            (690, 43, 48, 39),
        ]
    ):
        f = min(1, (s - 455) / 204)
        z = 1 + 2 * sin(f * pi) - 2.1 * f + half_depth(204, 0.172, f)
        if s > 655:
            z += (s - 655) * 0.95
        # Roll down from the underside of the engine shelf into the
        # wing. The buried return stays clear of the moving flap.
        row = [(sign * 39, s, z - 3), (sign * 39, s, crown)]
        for j in range(10):
            a = j * pi / 18
            t = shoulder + (edge - shoulder) * (1 - cos(a))
            row.append((sign * t, s, crown + (z - 0.75 - crown) * sin(a)))
        saddle.append(row)
    g.grid("dark", saddle)

    # The hinge axis rises with the outboard panel, hence the split flaps.
    for name, r0, r1 in [("flap_inner", 71, 184), ("flap_outer", 186, 330), ("aileron", 332, 534)]:
        dh = dihedral if r0 >= 185 else 0
        hinge_z = profile(r0)[2] + 0.6

        def hinge_point(t):
            return sign * t, 579.8, hinge_z + dh * (t - r0)

        q = pivot(
            name + "_" + side + "_hinge",
            section,
            hinge_point(r0),
            (1, 0, sign * dh),
        )
        control = Group(name.title() + "_" + side, section, q)
        for leaf in (1, -1) if name == "aileron" else (0,):
            panel(
                control,
                [r0, (r0 + r1) / 2, r1],
                profile,
                lambda t, a, b: (580.6, b),
                place,
                chart,
                leaf,
            )
        if name == "aileron":
            for t in (r0 + 30, r1 - 30):
                mid = profile(t)[2] - 0.1
                control.rod("steel", (sign * t - 2, 592, mid), (sign * t + 2, 592, mid), 1.33)
                g.rod("steel", (sign * t, 573, mid - 5), (sign * t, 578, mid - 6), 1.3)
        for t in (r0 + 9, r1 - 9):
            control.rod("steel", hinge_point(t - 2), hinge_point(t + 2), 1.8)
        control.finish()

    def tip(t):
        a, b, h, r = profile(t)
        f = max(0, (t - 560) / (TIP - 560))
        return a + 62 * (1 - sqrt(max(0, 1 - f * f))), b, h - 19.2 * f * f, r * (1 - 0.55 * f * f)

    panel(
        g,
        [535.5, 550, 560, 563, 568, 574, 578, 581, 584, 586, 587, 587.7, TIP],
        tip,
        lambda t, a, b: (a, b),
        place,
        chart,
    )
    for s in (525, 555):
        g.rod("dark", (sign * 531, s, 32), (sign * 541, s, 32), 2.2)
    _wingtip_pad(g, sign)
    pickup = profile(551)[2] - 1.6
    g.rod("alloy", (sign * 551, 626, pickup), (sign * 551, 645, pickup - 1), 0.89, 8, 0.46)
    # Only the starboard wing carries the long forward probe (rc41).
    if sign > 0:
        le, _, z, _ = profile(550)
        g.rod("dark", (550, le + 10, z), (550, le - 5, z), 3.1, 14, 2.2)
        g.rod("steel", (550, le - 4, z), (550, le - 10, z), 2.3, 12, 1.55)
        g.rod("alloy", (550, le - 9, z), (550, le - 54, z), 1.42, 12, 0.74)
    # A metal bezel and a separate clear cover enclose each coloured lamp.
    g.ball("dark", (sign * 581.6, 563, 28.4), (5.4, 14, 5.6), 20, 10)
    g.ball("alloy", (sign * 584.3, 562, 29), (3.05, 10, 4.4), 20, 10)
    g.ball("port" if sign < 0 else "starboard", (sign * 585.6, 562, 29), (2.05, 7.3, 3.2), 16, 8)
    g.ball("glass", (sign * 585.2, 562, 29), (2.74, 9.5, 4.15), 20, 10)
    # Main gear sponson and the inset oblong service cover.
    rows = []
    for s, w, b, h in smooth(
        [
            (388.08, 1.4, -29.4, -26.6),
            (388.85, 4.65, -32.3, -23.3),
            (392, 9, -35, -19),
            (406, 16, -40, -9),
            (429, 20.5, -43, 4),
            (455, 22, -42, 15),
            (475, 22, -41, 20),
            (500, 22, -39, 19),
            (520, 22, -36, 17),
            (540, 21, -32, 14),
            (560, 20, -27, 10),
            (578, 18, -22.5, 6),
        ]
    ):
        rows.append(
            [
                (sign * (182 + w * u), s, (b + h + v * (h - b)) / 2)
                for u, v in [ellipse(j * pi / 16, 3.5) for j in range(32)]
            ]
        )
    n = len(rows[0])
    verts = [p for row in rows for p in row]
    faces = []
    for i in range(1, len(rows)):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            faces.append((a - n, b - n, b, a))
    # End the abrasion guard at one smooth pole. Project the return
    # into the solid patch between service lines on its own chart.
    pole = len(verts)
    faces.append(tuple(range(pole - n, pole)))
    verts.append((sign * 182, 388, -28))
    faces.extend((pole, (j + 1) % n, j) for j in range(n))

    def fairing(f):
        if max(verts[k][1] for k in f) <= 392:
            return [
                (952.5 + 0.51 * (abs(verts[k][0]) - 182), 1016 - 0.51 * (verts[k][2] + 27))
                for k in f
            ]
        seam = f[0] % n == n - 1
        return [(946 + verts[k][1] - 388, 970 + 155 * (k % n or (n if seam else 0)) / n) for k in f]

    g.mesh("skin", verts, faces, uv=fairing)
    _sponson_lip(g, sign)
    g.ball("dark", (sign * 182, 515, 16.4), (8, 46, 4.3), 20, 8)

    def underside(x, s):
        a, b, h, ratio = profile(abs(x))
        f = (s - a) / (b - a)
        return place(abs(x), s, h - half_depth(b - a, ratio, f), f)[2]

    for t in (109, 242, 321, 395):
        # Keep the entire fixed mounting lip ahead of the flap cut.
        start = profile(t)[0] + 9
        length = min(47, (577 - start) / 2 - 1)
        s = start + length + 1
        rack(g, sign * t, s, underside, underside(t, s) - 25, length)
    g.finish()


def rack(g, x, s, surface, foot, length):
    """Empty display station with a conformal shoe, inspection plates and braces."""

    # The root flange follows the parent skin in both directions (walk19).
    def loop(width, reach, lift, level=None, shift=0):
        ring = []
        for j in range(24):
            u, v = ellipse(j * pi / 12, 4)
            t, st = x + u * width, s + v * reach + shift
            z = surface(t, st) if level is None else level
            ring.append((t, st, z + lift))
        return ring

    # The lower leading edge projects forward while the trailing edge
    # stays clear of the flap. Rake is estimated from walk08 and walk20.
    rake = 12 if abs(x) < 50 else 16
    shift = -(rake + 4) / 2
    reach = length + (rake - 4) / 2
    g.grid("dark", [loop(6.4, length + 1, 1.2), loop(6.4, length + 1, -1.25)])
    g.grid(
        "light",
        [
            loop(5, length, 0.35),
            loop(5, length, -2),
            loop(4.1, reach, 1, foot, shift),
            loop(3.8, reach - 1, 0, foot, shift),
        ],
    )
    g.box("graphite", (x, s - 5, foot - 0.56), (6.4, 72, 1.8), 0.55)
    for k in (-1, 1):

        def face(y, f):
            st = s + y
            span = (y - shift * f) / (length + (reach - length) * f)
            t = x + k * (5 - 0.9 * f) * (1 - span**4) ** 0.25
            top = surface(t, st) - 2
            return t, st, top + (foot + 1 - top) * f

        # A pressed doubler drops around the front corner, then steps
        # down again at the rear. Keep each flange embedded in the wall.
        rows = []
        for fraction, drop in (
            (-0.88, 0.37),
            (-0.61, 0.37),
            (-0.58, 0.19),
            (-0.07, 0.19),
            (0.10, 0.29),
            (0.44, 0.29),
            (0.55, 0.17),
            (0.78, 0.17),
        ):
            row = []
            for f, depth in ((0.02, -0.9), (0.02, 0.38), (drop, 0.38), (drop, -0.9)):
                t, st, z = face(fraction * length, f)
                row.append((t + k * depth, st, z))
            rows.append(row)
        g.grid("dark", rows, smooth=False)
        for fraction, drop in (
            (-0.81, 0.11),
            (-0.81, 0.29),
            (-0.66, 0.29),
            (-0.48, 0.11),
            (-0.16, 0.11),
            (0.16, 0.21),
            (0.39, 0.21),
            (0.69, 0.1),
        ):
            t, st, z = face(fraction * length, drop)
            g.rod("alloy", (t, st, z), (t + k * 0.68, st, z), 0.46, 6)

        # Upper access seams vary by station family. Avoid mirroring the
        # same pair of inspection covers across the entire lower wing.
        if abs(x) > 350:
            covers = ((-34, -16, 0.47, 0.78),)
            plugs = (-9, 18)
        elif abs(x) > 280:
            covers = ((-33, -24, 0.44, 0.84), (7, 25, 0.43, 0.73))
            plugs = (-13,)
        elif abs(x) < 50:
            covers = ((-30, -18, 0.5, 0.82), (16, 25, 0.38, 0.76))
            plugs = (-9, 7)
        else:
            covers = ((-36, -21, 0.45, 0.85), (16, 26, 0.36, 0.81))
            plugs = (-12, 10)
        for a, b, top, bottom in covers:
            # Keep the rails mitered at the corners. A transported round
            # cross-section can roll through itself on this very short path.
            outline = []
            for yedge, fraction, dy, df in (
                (a, top, -1, -1),
                (b, top, 1, -1),
                (b, bottom, 1, 1),
                (a, bottom, -1, 1),
            ):
                row = []
                for width, depth in ((-0.29, -0.66), (-0.29, 0.23), (0.29, 0.23), (0.29, -0.66)):
                    t, st, z = face(
                        yedge + dy * width, fraction + df * width / (surface(x, s) - foot - 3)
                    )
                    row.append((t + k * depth, st, z))
                outline.append(row)
            g.grid("steel", outline, loop=True, smooth=False)
            for st in (a + 2, b - 2):
                t, u, z = face(st, top + 0.10)
                g.rod("steel", (t - k * 1, u, z), (t + k * 0.36, u, z), 0.63, 7)
        for offset in plugs:
            t, u, z = face(offset, 0.58)
            g.rod("graphite", (t - k, u, z), (t + k * 0.27, u, z), 1.56, 10)
            g.rod("alloy", (t, u, z), (t + k * 0.47, u, z), 1.01, 8)
        for y in (-23, 14):
            end = (x + k * 7.4, s + y, foot - 2)
            g.rod("steel", (x + k * 2.6, s + y, foot + 2.2), end, 1.1, 8, 0.8)
            g.rod("graphite", end, (end[0], end[1], foot - 3), 1.55, 8)


def horizontal(sign, side):
    def profile(t):
        return 934, 1060, 26, 0.109

    def place(t, s, h, f):
        return sign * t, s, h

    def chart(x, s, h, top):
        return (640 + abs(x), 972 + s - 934 + (0 if top else 135))

    section = "horizontal_tail"
    g = Group("Stabilizer_" + side, section)
    panel(
        g,
        [17, 49, 115, 173, 181, 189],
        profile,
        lambda t, a, b: (a, 1017 - 0.32 * max(0, t - 173)),
        place,
        chart,
    )
    for t in (41, 104, 168):
        g.box("dark", (sign * t, 1015.5, 26), (8, 4.5, 3), 0.75)
        for k in (-1, 1):
            # Taper the hinge plates with the tail section.
            rows = []
            for st in (1006, 1010, 1015):
                z = 26 + k * half_depth(126, 0.109, (st - 934) / 126)
                rows.append(
                    [
                        (sign * t + dx, st, z + k * dz)
                        for dx, dz in [(-4, -0.55), (-4, 0.35), (4, 0.35), (4, -0.55)]
                    ]
                )
            g.grid("dark", rows, smooth=False)
            for dx in (-2.5, 2.5):
                g.rod(
                    "steel",
                    (sign * t + dx, 1010, 26 + k * 3.5),
                    (sign * t + dx, 1010, 26 + k * 5.76),
                    0.55,
                    8,
                )
    g.finish()
    # The inner edge runs just outside the tail at the hinge, leaving
    # the clearance to widen naturally as the tail cone narrows (rc10).
    root = 26.5
    q = pivot("elevator_" + side + "_hinge", section, (sign * root, 1018, 26))
    g = Group("Elevator_" + side, section, q)
    for t in (41, 104, 168):
        g.rod("steel", (sign * (t - 3), 1018, 26), (sign * (t + 3), 1018, 26), 1.92)
    panel(g, [root, 75, 156, 176], profile, lambda t, a, b: (1018.4, b), place, chart)
    g.finish()


def fin(x, side):
    section = "vertical_tail"

    def profile(z):
        r = z + 28
        # Round lower forward and upper forward corners, straight swept spars.
        a = 914 + 0.158 * r + 33 * (1 - sqrt(max(0, 1 - (max(0, 31 - r) / 31) ** 2)))
        a += 24 * (1 - sqrt(max(0, 1 - (max(0, z - 154) / 20) ** 2)))
        b = 1061 - 0.142 * (z - 3)
        return a, b, x, 0.14

    def place(t, s, u, f):
        # The foot of the fin and rudder share one swept lower edge.
        # Raise the lower rings along the hinge and trailing edge slopes.
        sweep = 0.085 + 0.057 * max(0, (s - joint(t)) / (profile(t)[1] - joint(t)))
        weight = 0.267 * max(0, (18 - t) / 46)
        # Ease into the swept edge. An abrupt corner at station 945
        # inverts triangles between the first two rings near the toe.
        offset = s - 945
        distance = max(0, offset) if abs(offset) >= 10 else (offset + 10) ** 2 / 40
        rise = weight * distance / (1 + sweep * weight)
        return u, s - sweep * rise, t + rise

    def chart(x, s, h, top):
        return (300 + (s - 910 if not top else 170 + 1065 - s), 1155 - h)

    def joint(z):
        return 1019 - 0.085 * z

    hinges = (3, 105, 163)

    def seat(k, z, offset, lift):
        a, b, _, ratio = profile(z)
        s = joint(z) + offset
        depth = half_depth(b - a, ratio, (s - a) / (b - a))
        return x + k * (depth + lift), s, z

    def fitting(group, h, k, direction):
        # Each leaf owns its half of the exposed tongue and its own
        # reinforcement. The receiver on the rudder follows the pivot.
        reach = 13 if direction < 0 else 10
        rows = []
        for distance, half in ((2.7, 2.8), (reach - 1.4, 3.2), (reach, 2.1)):
            rows.append(
                [
                    seat(k, h + dz, direction * distance, lift)
                    for dz, lift in ((-half, -1.4), (-half, 0.39), (half, 0.39), (half, -1.4))
                ]
            )
        group.grid("dark" if direction < 0 else "alloy", rows, smooth=False)
        for distance in (4.6, reach - 2.4):
            for dz in (-1.75, 1.75):
                t, st, z = seat(k, h + dz, direction * distance, 0)
                group.rod("steel", (t - k, st, z), (t + k * 0.72, st, z), 0.49, 8)
        tongue = []
        for distance, half in ((0.15, 0.84), (3.5, 1.22), (6.2, 0.95)):
            tongue.append(
                [
                    seat(k, h + dz, direction * distance, lift)
                    for dz, lift in ((-half, -0.25), (-half, 0.92), (half, 0.92), (half, -0.25))
                ]
            )
        group.grid("steel", tongue, smooth=False)

    g = Group("Fin_" + side, section)
    levels = [-28, -27, -25, -21, -16, -8, 3, 18, 55, 120, 154, 162, 168, 171, 173, 174]
    panel(g, levels, profile, lambda t, a, b: (a, joint(t) - 0.95), place, chart)
    for h in hinges:
        g.rod("steel", (x, joint(h - 3), h - 3), (x, joint(h + 3), h + 3), 1.72)
        for k in (-1, 1):
            fitting(g, h, k, -1)
    for k in (-1, 1):
        for s, h in ((941, -7), (986, -3)):
            g.ball("dark", (x + k * 8.3, s, h), (3.6, 8.2, 7.1), 16, 8)
            g.rod("light", (x + k * 10.5, s, h), (x + k * 12.6, s, h), 4.2, 12, 3.6)
            for j in range(6):
                a = j * pi / 3
                y, z = s + 2.7 * sin(a), h + 2.7 * cos(a)
                g.rod("steel", (x + k * 12, y, z), (x + k * 12.81, y, z), 0.45, 6)
        # The low teardrop follows the changing airfoil thickness all the
        # way down to the lowest tongue (walk05).
        fairing = []
        for distance, height, radius in (
            (56, 12, 0.55),
            (54, 11.9, 2.7),
            (49, 11.3, 3.5),
            (36, 9.4, 3.2),
            (21, 6.6, 2.3),
            (12, 4.6, 1.7),
            (5, 3, 1.22),
        ):
            fairing.append(
                [
                    seat(k, height + radius * sin(j * pi / 6), -distance, radius * cos(j * pi / 6))
                    for j in range(12)
                ]
            )
        g.grid("light", fairing)
    g.ball("lamp", (x, 969, 173), (3, 6, 1.9))
    g.finish()
    q = pivot("rudder_" + side + "_hinge", section, (x, joint(0), 0), (0, -0.085, 1))
    g = Group("Rudder_" + side, section, q)
    panel(g, levels, profile, lambda t, a, b: (joint(t) + 0.95, b), place, chart)
    for h in hinges:
        for k in (-1, 1):
            fitting(g, h, k, 1)
    g.finish()


def belly():
    # The three short centre-section stations sit lower than the wing racks.
    g = Group("Belly_fittings", "core")

    def keel(t, s):
        # Interpolate the adjacent stations of the fuselage superellipse.
        body = D["body"]
        a, b = next((a, b) for a, b in zip(body, body[1:]) if a[0] <= s <= b[0])
        f = (s - a[0]) / (b[0] - a[0])
        w, lo, hi, power = [u + (v - u) * f for u, v in zip(a[1:], b[1:])]
        return (lo + hi - (hi - lo) * (1 - (abs(t) / w) ** power) ** (1 / power)) / 2

    for t in (-37, 0, 37):
        rack(g, t, 519, keel, -35, 57)
    for t in (-24, 24):
        g.box("steel", (t, 412, -23), (11, 35, 3), 1)
        for s in range(400, 427, 4):
            g.box("graphite", (t, s, -24.65), (8, 1.35, 0.6))
    g.finish()


def build():
    belly()
    for sign, x, side in zip((-1, 1), D["fin_centers"], ("left", "right")):
        wing(sign, side)
        horizontal(sign, side)
        fin(x, side)
