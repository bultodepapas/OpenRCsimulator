"""Impulso XL electric drive, in millimetres from the tip of the spinner.

The PA Addiction XL iPAs sheet specifies a 16 × 7 prop and 2.17 in spinner.
The 24 poles, 46.2 × 44.7 mm envelope and 5 mm shaft follow the PA Thrust
60 Revo data sheet. Internal construction, airfoil, pitch transition, colour
breaks and mounting stations are estimates for this original installation.
https://www.precisionaerobatics.com/product/thrust-60r-motor-with-rotorkool-technology/
"""

from math import atan, cos, pi, radians, sin, sqrt, tau

PROP = ("propeller", "Propeller")
ROTOR = ("propeller", "Motor")
FIXED = ("motor", "Motor")
BOX = ("motor", "Motor box")
BLADE = radians(54)


def polar(r, angle, y, tangent=0):
    return r * cos(angle) - tangent * sin(angle), y, r * sin(angle) + tangent * cos(angle)


def strips(n, rows, loop=False):
    """Quads between successive closed rings, optionally returning to the first."""
    faces = []
    for i in range(rows if loop else rows - 1):
        a, b = n * i, n * ((i + 1) % rows)
        for j in range(n):
            k = (j + 1) % n
            faces.append((a + j, a + k, b + k, b + j))
    if not loop:
        faces.extend((tuple(reversed(range(n))), tuple(range(n * (rows - 1), n * rows))))
    return faces


def colour(g, ob, names):
    slots = ob.data.materials
    indices = {}
    for i, name in enumerate(dict.fromkeys(names)):
        if i:
            slots.append(g.materials[name])
        indices[name] = i
    for poly, name in zip(ob.data.polygons, names, strict=True):
        poly.material_index = indices[name]


def turn(g, name, section, mat, owner, n=48):
    """Turn a closed (station, radius) profile, keeping the through bore."""
    vertices = [polar(r, tau * i / n, y) for y, r in section for i in range(n)]
    return g.mesh(name, vertices, strips(n, len(section), True), mat, *owner, smooth=True)


def ring(g, name, y0, y1, bore, radius, mat, owner):
    turn(g, name, [(y0, bore), (y0, radius), (y1, radius), (y1, bore)], mat, owner)


def screw(g, name, x, y, z, scale, owner, reverse=False, length=None):
    """Counterbored socket and shank based on the Mega Stick reed fasteners."""
    profile = [(length/scale if length else 6, 1.48), (0, 1.48), (0, 2.64), (-1.9, 2.64),
               (-2.2, 2.35), (-2.2, 1.25), (-1.1, 1.25)]
    verts = []
    for row, (dy, radius) in enumerate(profile):
        for j in range(18):
            a = tau * j / 18
            r = scale * radius
            if row >= 5:
                r /= cos(a % (pi / 3) - pi / 6)
            verts.append((x + r * cos(a), y + scale * (-dy if reverse else dy), z + r * sin(a)))
    faces = strips(18, len(profile))
    bottom = faces.pop()
    center = len(verts)
    verts.append((x, verts[-1][1], z))
    faces.extend((a, b, center) for a, b in zip(bottom, bottom[1:] + bottom[:1]))
    g.mesh(name, verts, faces, "steel", *owner, smooth=True)


def propeller(g):
    # Radius, chord, thickness, aft sweep in the disk plane. The blade root
    # flattens into the hub. Outboard twist follows the nominal 7 inch pitch.
    stations = [
        (6, 20, 12, 0), (12, 20, 12, 0), (20, 19, 11, 0), (25, 19, 10, 0),
        (30, 20, 9.4, 0), (37, 22, 8.8, 0), (46, 25, 8.1, 0), (59, 29, 7, 0.1),
        (74, 33, 6.2, 0.3), (91, 35.5, 5.3, 0.6), (108, 36, 4.7, 1),
        (124, 35, 4.1, 1.6), (139, 33, 3.6, 2.3), (152, 30.5, 3.2, 3.1),
        (162, 28, 2.9, 4), (166, 27, 2.8, 4.4), (169, 26.2, 2.7, 4.7),
        (173, 25, 2.6, 5), (185, 21, 2.2, 6), (188, 19.5, 2.1, 6.3),
        (194, 16.2, 1.9, 6.6), (199, 12.1, 1.6, 6.3), (201.5, 8.1, 1.3, 5.6),
        (202.6, 4.8, 1, 4.9), (203.2, 1.3, 0.6, 4.6),
    ]
    # The laminations follow the twist. Give both faces the same ply breaks.
    wood = ["oak"] * 3 + ["birch"] * 4 + ["walnut"] + ["oak"] * 2 + ["birch"] * 4 + ["oak"] * 2
    tip = {162: "black", 166: "ivory", 169: "black", 173: "red", 185: "ivory"}
    for side, angle in enumerate((BLADE, BLADE + pi), 1):
        verts, names = [], []
        for r, chord, thick, sweep in stations:
            pitch = min(atan(177.8 / (tau * r)), radians(max(0, r - 12) * 1.12))
            for j in range(32):
                t = tau * j / 32
                u = cos(t)
                u += (1 - u * u) * 0.085 * sin(r * 0.045)
                v = (sin(t) * (1 + 0.43 * u) + 0.22 * (1 - u * u)) * thick * 0.47
                h = 0.5 * chord * u
                y = 45 - h * sin(pitch) - v * cos(pitch)
                # From behind, the right-hand blade advances toward -Z.
                tangent = -h * cos(pitch) + v * sin(pitch) + sweep
                # Keep the swept tips inside the specified 16-inch disk.
                radial = min(r, sqrt(203.2**2 - tangent**2))
                verts.append(polar(radial, angle, y, tangent))
            if r < 162:
                names.extend(wood + wood[::-1])
            elif r < 203.2:
                names.extend([tip.get(r, "black")] * 32)
        names.extend(("oak", "black"))
        ob = g.mesh(f"16 × 7 • Laminated blade {side}", verts, strips(32, len(stations)),
                    names[0], *PROP, smooth=True)
        colour(g, ob, names)

    ring(g, "Rock maple boss", 38, 52.9, 4, 12.5, "oak", PROP)
    ring(g, "Hub compression washer", 36.5, 38.05, 4, 10, "alloy", PROP)
    turn(g, "Prop hex nut", [(29, 4), (29, 7), (30, 8), (36.55, 8), (36.55, 4)],
         "steel", PROP, 6)
    g.rod("Adapter thread", (0, 26, 0), (0, 56, 0), 4.02, "steel", *PROP, n=32)
    turn(g, "CNC backing plate", [(52.85, 4), (52.85, 27.55), (54.6, 27.55),
                                  (55, 27.1), (55, 4)], "carbon", PROP, 72)
    spinner(g)


def spinner(g):
    # Close both the inner skin and the edges of the two opposing blade slots.
    ys = [0.65, 1.3, 2.6, 4, 6, 9, 13, 17, 21, 24, 25, 26.5, 29.5, 32, 34, 36, 39, 43, 48, 52.9]
    n = 72
    verts, faces, names, rim = [], [], [], {}
    for depth in (0, 0.9):
        for y in ys:
            r = 27.55 * sqrt(1 - (1 - y / 52.9) ** 1.55)
            verts.extend(polar(r - depth, BLADE + i * tau / n, y) for i in range(n))
    size = len(ys) * n
    for i, y in enumerate(ys[:-1]):
        for j in range(n):
            if y >= 34 and abs((j + 18.5) % 36 - 18) < (5 if y == 34 else 6):
                continue
            a, b = i * n + j, i * n + (j + 1) % n
            face = (a, b, b + n, a + n)
            faces.extend((face, tuple(v + size for v in reversed(face))))
            names.extend(({24: "ivory", 26.5: "red"}.get(y, "carbon"), "black"))
            for u, v in zip(face, face[1:] + face[:1]):
                if (v, u) in rim:
                    del rim[v, u]
                else:
                    rim[u, v] = True
    for u, v in rim:
        faces.append((v, u, u + size, v + size))
        names.append("carbon")
    # The omitted slot cells leave unused points on both skins.
    used = {v: i for i, v in enumerate(sorted({k for f in faces for k in f}))}
    ob = g.mesh("Spinner • cut carbon shell", [verts[v] for v in used],
                [tuple(used[v] for v in f) for f in faces], "carbon", *PROP, smooth=True)
    colour(g, ob, names)
    turn(g, "Nose ferrule", [(0.4, 1.2), (0.4, 3.4), (0.7, 4), (1.1, 3.6), (1.1, 1.2)],
         "black", PROP, 36)
    screw(g, "Spinner retaining screw", 0, 1.1, 0, 0.5, PROP)
    g.rod("Spinner stud", (0, 2, 0), (0, 29.2, 0), 1.45, "steel", *PROP)


def winding(g, tooth, angle):
    # Six enamelled turns around each tooth, with elliptical return bends.
    verts, faces = [], []
    for k in range(6):
        r = 11.2 + 1.18 * k
        width = 0.115 * r
        base = len(verts)
        for end in (0, 1):
            for j in range(9):
                a = pi * (end + j / 8)
                for m in range(8):
                    t = tau * m / 8
                    reach = width + 0.56 * cos(t)
                    y = (110 if not end else 88.5) + reach * sin(a)
                    verts.append(polar(r + 0.56 * sin(t), angle, y, reach * cos(a)))
        faces.extend(tuple(base + i for i in face) for face in strips(8, 18, True))
    g.mesh(f"Enamel winding {tooth + 1:02}", verts, faces, "copper", *FIXED, smooth=True)


def sector(g, name, a, sweep, inner, outer, start, end, material, owner):
    points = [polar(r, a + sweep * (j / 4 - 0.5), y) for j in range(5)
              for r, y in [(inner, start), (outer, start), (outer, end), (inner, end)]]
    g.mesh(name, points, strips(4, 5), material, *owner, smooth=True)


def motor(g):
    turn(g, "Prop drive • adapter", [(55, 3.9), (55, 12.3), (55.7, 13), (58, 13),
                                     (58.7, 12.3), (58.7, 6.2), (68, 6.2), (70, 7.7),
                                     (70, 11.4), (71, 12.4), (77.35, 12.4), (77.35, 3.9)],
         "alloy", ROTOR)
    for i in range(3):
        x, _, z = polar(9.55, tau * i / 3, 0)
        screw(g, f"Adapter socket {i + 1}", x, 70.1, z, 0.78, ROTOR, length=10.5)
    g.rod("Hardened shaft • 5 mm", (0, 55, 0), (0, 127, 0), 2.5, "chrome", *ROTOR, n=28)
    turn(g, "Front rotor boss", [(77.3, 2.49), (77.3, 10.1), (80, 10.1),
                                (82.6, 8.4), (82.6, 2.49)], "alloy", ROTOR)
    ring(g, "Front fan rim", 83.3, 85.05, 21.55, 23.1, "alloy", ROTOR)
    ring(g, "Rear vent rim", 113.55, 115.15, 21.55, 23.1, "alloy", FIXED)
    ring(g, "Rear bearing carrier", 116.7, 122, 5.8, 12, "alloy", FIXED)
    for i in range(6):
        a = i * pi / 3
        # The front fan rotates with the prop. The rear spider stays put.
        for front, owner in ((True, ROTOR), (False, FIXED)):
            verts = []
            for j in range(6):
                t = j / 5
                y = 77.9 + 5.4 * t if front else 116.9 - 3.2 * t
                for w, d in [(-1, 0), (1, 0), (1, 1), (-1, 1)]:
                    lift = w * 0.72 * (1 - t) if front else 0
                    # Open the lower window in the static spider for three phase leads.
                    offset = {4: -.12, 5: .12}.get(i, 0)
                    verts.append(polar(9 + 13.1 * t, a + (0.12 * t if front else offset),
                                       y + lift + 2.1 * d, w * (2.3 + 0.5 * t)))
            name = "Rotor fan" if front else "Rear stay"
            g.mesh(f"{name} {i + 1}", verts, strips(4, 6), "alloy", *owner, smooth=True)

    # Circumferential cooling grooves cut into the black outrunner bell.
    section = [(85, 22), (85, 23.1)]
    for i in range(26):
        y = 85 + i * 1.08
        section.extend([(y + 0.55, 23.1), (y + 0.8, 22.84), (y + 1.08, 23.1)])
    turn(g, "Finned rotor can", section + [(113.35, 23.1), (113.35, 22)], "black", ROTOR)
    for i in range(24):
        sector(g, f"Rotor magnet {i + 1:02}", tau * i / 24, radians(14.6), 19.8,
               22.04, 85.5, 113, "steel", ROTOR)

    ring(g, "Stator yoke", 86.3, 117, 5.7, 10.8, "steel", FIXED)
    for i in range(18):
        a = i * tau / 18
        sector(g, f"Tooth {i + 1:02}", a, radians(9.3), 10.6, 18.5, 88.4, 110.2, "steel", FIXED)
        sector(g, f"Pole shoe {i + 1:02}", a, radians(18), 18.1, 19.4, 87.1, 111, "steel", FIXED)
        winding(g, i, a)
    for y in (86.3, 118.6):
        ring(g, "Bearing outer race", y, y + 3.4, 4.9, 5.86, "chrome", FIXED)
        ring(g, "Bearing inner race", y, y + 3.4, 2.49, 3.65, "chrome", ROTOR)
        ring(g, "Bearing seal", y + 0.25, y + 3.15, 3.6, 4.95, "rubber", FIXED)
    ring(g, "Retaining collar", 121.95, 124.2, 2.48, 3.9, "gold", ROTOR)


def hole(x, y, r, n=16):
    return [(x + r * cos(i * tau / n), y + r * sin(i * tau / n)) for i in range(n)]


def rounded(path, size):
    result = []
    for i, (x, y) in enumerate(path):
        u, v = path[i - 1]
        a, b = path[(i + 1) % len(path)]
        for k in range(5):
            t = k / 4
            s0 = (1 - t) ** 2 * size
            s1 = t ** 2 * size
            result.append((x + (u - x) * s0 + (a - x) * s1, y + (v - y) * s0 + (b - y) * s1))
    return result


def plate(g, name, outline, holes, depth, transform, mat="birch"):
    """Register a panel on one face and darken the exposed laser-cut edges."""
    ob = g.plate(name, outline, holes, lambda x, y, t: transform(x, y, t + depth / 2),
                 depth, mat, *BOX, bevel=0)
    if mat == "birch":
        ob.data.materials.append(g.materials["edge"])
        for face in ob.data.polygons:
            if len(face.vertices) == 4:
                face.material_index = 1


def mount(g):
    # Scalloped carbon X with a centre bearing relief and two bolt circles.
    quadrant = [(13.6, 0), (14.1, 4.4), (15.9, 8), (19.7, 12)]
    quadrant += [(22 + 6.5 * cos(i * pi / 12), 22 + 6.5 * sin(i * pi / 12)) for i in range(-3, 10)]
    quadrant += [(12, 19.7), (8, 15.9), (4.4, 14.1)]
    outline = []
    for _ in range(4):
        outline.extend(quadrant)
        quadrant = [(-y, x) for x, y in quadrant]
    holes = [hole(0, 0, 6.5, 32)]
    joints = [(x, z) for x in (-1, 1) for z in (-1, 1)]
    for x, z in joints:
        holes.extend([hole(7.5 * x, 7.5 * z, 1.5), hole(22 * x, 22 * z, 1.6)])
        screw(g, "Rear carrier socket", x * 7.5, 125, z * 7.5, 1, BOX, reverse=True)
        screw(g, "Cross mount bolt", x * 22, 122, z * 22, 1.15, BOX, length=12)
        g.rod("Mount locknut", (x * 22, 129, z * 22), (x * 22, 133, z * 22), 3.4,
              "alloy", *BOX, n=6)
    plate(g, "Carbon X mount", outline, holes, 3, lambda x, z, d: (x, 121.97 + d, z), "carbon")
    bore = [(x, z - max(0, 1-abs(x)/13)*3.6 if z < 0 else z) for x, z in hole(0, 0, 19.7, 48)]
    holes = [bore] + [hole(22 * x, 22 * z, 1.75) for x, z in joints]
    for x, z in [(26, 0), (0, 26), (-26, 0)]:
        holes.append(hole(x, z, 3.7))
    plate(g, "Engine bearer", rounded([(-34, -34), (34, -34), (34, 34), (-34, 34)], 0.07),
          holes, 5, lambda x, z, d: (x, 124.95 + d, z))

    def half(y):
        return 34 + (y - 130) * 0.09

    # The side panels retain a central web and a pair of pilot holes at each end.
    front, aft = 129.8, 248.2
    side = [(front, -34), (aft, -half(aft)), (aft, half(aft)), (front, 34)]
    vents = [
        rounded([(139, -20), (139, 20), (178, 0)], 0.18),
        rounded([(238, -26), (238, 26), (200, 0)], 0.18),
        hole(189, 0, 5),
    ]
    for s in (1, -1):
        vents += [rounded([(147, s * 26), (230, s * 33), (189, s * 7.5)], 0.14),
                  hole(140, s * 26, 2.65), hole(238, s * 33, 3.1)]
    for sign in (-1, 1):
        plate(g, "Motor box • X truss", side, vents, 2.8,
              lambda y, z, d: (sign * (half(y) - d), y, z))
        cuts = [rounded([(139, -24), (139, 24), (183, 27), (183, -27)], 0.12),
                rounded([(193, -28), (193, 28), (239, 33), (239, -33)], 0.12)]
        plate(g, "Motor box • longeron deck", [(y, z * 0.94) for y, z in side], cuts, 2.8,
              lambda y, x, d: (x, y, sign * (half(y) - d)))
        for t in (-1, 1):
            g.rod("Carbon corner cap", (sign * 31.6, 129.4, t * 31.6),
                  (sign * 42.2, 248.3, t * 42.2), 2.2, "carbon", *BOX)
            for y in (144, 220):
                g.box("Dovetail tenon", (sign * (half(y) - 1.3), y, t * (half(y) - 1.35)),
                      (3.2, 8.5, 2.8), "edge", *BOX)

    rear = rounded([(-46, -46), (-46, 46), (46, 46), (46, -46)], 0.07)
    slots = [rounded([(-34, -35), (34, -35), (34, 35), (-34, 35)], 0.12)]
    for x, z in joints:
        slots.append(hole(x * 38.2, z * 38.2, 1.7))
        screw(g, "Firewall screw", x * 38.2, 247.95, z * 38.2, 1.2, BOX)
    plate(g, "Motor box • firewall flange", rear, slots, 4.2, lambda x, z, d: (x, 247.9 + d, z))


def speed_control(g):
    # Cross rails support a removable tray inside the lower cooling window.
    for y in (168, 214):
        g.box("ESC bridge", (0, y, -33), (70 + (y - 168) * 0.18, 6, 4), "birch", *BOX, bevel=0.4)
    g.box("ESC thermal pad", (0, 190, -30), (31, 52, 2.1), "rubber", *BOX, bevel=0.5)
    g.box("ESC • heat shrink", (0, 190, -24.8), (32, 55, 8.5), "teal", *BOX, bevel=1.4)
    g.box("ESC • heat spreader", (0, 190, -19.8), (27, 47, 1.8), "alloy", *BOX, bevel=0.45)
    for x in range(-12, 13, 3):
        g.box("ESC • cooling fin", (x, 190, -17), (1.2, 47, 4), "steel", *BOX, bevel=0.24)
    for y in (170, 210):
        g.box("ESC • retention strap", (0, y, -14.55), (34, 3, 1.1), "black", *BOX, bevel=0.25)
        for s in (-1, 1):
            g.box("Strap return", (s * 16.5, y, -24.7), (1.1, 3, 21), "black", *BOX, bevel=0.25)
        g.box("Strap base", (0, y, -35.3), (34, 3, 1), "black", *BOX, bevel=0.25)
    for x, mat in ((-6, "red"), (6, "black")):
        g.rod("Filter capacitor", (x, 216, -22), (x, 232, -22), 5.3, "black", *BOX, n=24)
        g.rod("Can crimp", (x, 231.9, -22), (x, 232.25, -22), 4.7, "alloy", *BOX, n=24)
        g.wire("6S supply", [(x, 216, -27), (x, 223, -30.3), (x, 233, -30.5),
                             (x, 245, -26), (x, 252, -26)], 2.1, mat, *BOX)
    g.wire("Throttle lead", [(12, 216, -25), (15, 224, -21), (16, 235, -21),
                             (12, 246, -26), (12, 252, -26)], 1.3, "rubber", *BOX)
    for i, colour_code in enumerate(("amber", "red", "teal")):
        k = i - 1
        x = 8 * k
        g.wire(f"Phase {i + 1}", [(3.8 * k, 111, -16), (3.8 * k, 118, -17),
                                  (3.8 * k, 124, -17.4), (4 * k, 131, -18.1),
                                  (x, 138, -23), (x, 151, -23), (x, 164, -24)], 1.75, "black", *BOX)
        for y, length, r, mat in [(138, 6, 2.7, "rubber"), (143.8, 2, 2.4, "gold"),
                                  (145.5, 7, 2.7, "rubber"), (151, 2, 2.8, colour_code)]:
            g.rod("Phase bullet", (x, y, -23), (x, y + length, -23), r, mat, *BOX, n=16)


def build(g):
    propeller(g)
    motor(g)
    mount(g)
    speed_control(g)
