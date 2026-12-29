"""Fuselage, removable hatch, shell and built-up internal cage."""
from math import cos, sin, pi, tau
import workshop as g

FRAME = ("airplane", "Body frame")
COWL = ("cowling", "Cowl")
CANOPY = ("hatch", "Canopy")
STATIONS = g.D["body"]
RUDDER_ARM = 35.5
EXIT_Y = 1090+(44-RUDDER_ARM)*10


def blend(table, y):
    for a, b in zip(table, table[1:]):
        if y <= b[0]:
            t = (y-a[0])/(b[0]-a[0])
            return tuple(p+(q-p)*t for p, q in zip(a[1:], b[1:]))
    return table[-1][1:]


def body(y):
    w, z, keel = blend(STATIONS, y)
    sill = blend([(252, 62), (720, 62), (810, 60), (1090, 38), (1322, 22)], y)[0]
    return w, sill, keel, z


def markings(ob):
    g.film(ob, lambda x, y, z: (y/1600, (z+140)/400))
    me = ob.data
    # Booleans can append the cutting tool's material. Rebuild the print
    # pair before assigning the UVs to either side, including cut edges.
    me.materials.clear()
    me.materials.append(g.materials["port"])
    me.materials.append(g.materials["starboard"])
    uv = me.uv_layers.active
    for p in me.polygons:
        if p.normal.x > 0:
            p.material_index = 1
            for i in p.loop_indices:
                uv.data[i].uv.x = 1-uv.data[i].uv.x
    return ob


def shell(name, stations, shape, mat, part, thickness=.8):
    # Each open section comes back along the inside of the skin.
    rings = [shape(y, 0) + shape(y, thickness)[::-1] for y in stations]
    return g.loft(name, rings, mat, *part, True)


def wrap(y, inset):
    w, sill, keel, _ = body(y)
    w -= inset
    keel += inset
    r = min(10, .38*w)
    arc = [(-w+r-r*cos(i*pi/16), y, keel+r-r*sin(i*pi/16)) for i in range(9)]
    return [(-w, y, sill), *arc, *((-x, y, z) for x, y, z in reversed(arc)), (w, y, sill)]


# Side view of the top spine. The shoulder of the canopy starts above the hatch sill.
CROWN = [(252, 92), (422, 92), (438, 93), (452, 98), (475, 113), (501, 127),
         (540, 143), (575, 151), (610, 155), (639, 155), (676, 151),
         (707, 145), (780, 129), (810, 122), *[(y, z) for y, _, z, _ in STATIONS if y > 810]]


def arch(y, inset):
    w, sill, _, _ = body(y)
    h = blend(CROWN, y)[0]-sill
    return [((w-inset)*cos(t), y, sill+(h-inset)*sin(t)**.79)
            for i in range(33) for t in [i*pi/32]]


def hull():
    stations = [st[0] for st in STATIONS]
    skin = shell("Taut sides and belly", stations, wrap, "port", ("airplane", "Body film"), .38)
    for y, z, r in [(307, 0, 3.32), (395, 0, 15), (493, 0, 2.6), (557, 0, 3.2),
                    (1210, -12, 3.65)]:
        g.punch(skin, g.rod("Drill", (-90, y, z), (90, y, z), r, "steel", *FRAME, 32))
    for y, z, width, height in [(EXIT_Y, 20.8, 21, 3.6), (480, -3, 7, 6), (439, 6, 8, 8)]:
        g.punch(skin, g.box("Slot", (0, y, z), (190, width, height), "steel", *FRAME))
    g.punch(skin, g.box("Elevator servo opening", (-49, 1048, -46),
                        (18, 29, 13.4), "steel", *FRAME))
    markings(skin)
    shell("Forward hatch", [252, 340, 422, 438, 452], arch, "red", CANOPY, 1.2)
    shell("Smoke • removable bubble", [y for y, _ in CROWN if 452 <= y <= 780],
          arch, "smoke", CANOPY, 1.1)
    cover = ("airplane", "Body film")
    lid = ("service_lid", "Service hatch")
    shell("Turtledeck", [780, 810, 880, 940, 990, 1060], arch, "red", cover, .45)
    shell("Rudder servo access", [1060, 1090, 1153], arch, "red", lid, .7)
    shell("Turtledeck", [1153, 1195, 1210, 1268, 1322], arch, "red", cover, .45)
    for y in (1061, 1152):
        shell("Inspection seam", [y-1, y+1], lambda u, d: arch(u, d-.5), "navy", lid, .9)
        for s in (-1, 1):
            x, z = s*body(y)[0], body(y)[1]+5
            g.rod("Access screw", (x-s*5, y, z), (x+s, y, z), 2, "steel", *lid, 12)
    for y, width, color in [(452, 16, "ivory"), (462, 4, "navy"), (622, 12, "ivory"),
                            (633, 4, "navy"), (770, 4, "navy"), (780, 16, "ivory")]:
        shell("Canopy bow", [y-width*.5, y, y+width*.5],
              lambda u, i: arch(u, i-1.65), color, CANOPY, 2)
    for s in (-1, 1):
        rail = [(s*(body(y)[0]-.5), y, body(y)[1]) for y in [252, 425, 452, 630, 720, 782]]
        g.wire("Sill piping", rail, 3.7, "ivory", *CANOPY)
        g.wire("Glazing gasket", [(x, y, z+4) for x, y, z in rail[2:]], 1.45, "navy", *CANOPY)
        for x, y, z in rail:
            g.rod("Hatch rivet", (x-2*s, y, z), (x+4*s, y, z), 1.7, "steel", *CANOPY)
        for y in (278, 743):
            x = s*(body(y)[0]-12)
            g.box("Latch pad", (x, y, 55), (19, 23, 8), "birch", *FRAME, 1)
            g.rod("Latch magnet", (x, y, 58), (x, y, 62), 6, "chrome", *FRAME, 20)
            g.rod("Hatch keeper", (x, y, 61.8), (x, y, 65), 6, "steel", *CANOPY, 20)
            g.box("Keeper foot", (x+s*2, y, 65), (17, 20, 3), "birch", *CANOPY, .45)
        g.beam("Hatch stringer", (s*77, 252, 65), (s*77, 452, 65), 6, 5, "oak", *CANOPY)
    g.box("Lock slide", (0, 800, 125), (18, 37, 4), "carbon", *FRAME, 1.7)
    g.rod("Hatch bolt", (0, 776, 128), (0, 810, 128), 2.2, "alloy", *FRAME)
    g.rod("Knurled lock", (0, 797, 128), (0, 797, 137), 3, "steel", *FRAME, 18)


def cowl():
    # The rolled intake returns inside the cowl. Both ends of the duct are open.
    sections = [(72, 34, 66, 0), (62, 34, 66, 0), (59, 36, 68, 0),
                (59, 41, 72, 0), (61, 47, 77, -1), (67, 56, 82, -2),
                (78, 64, 87, -3), (95, 71, 91, -4), (118, 77, 94, -5),
                (151, 81, 96, -6), (194, 83, 98, -6), (251, 84, 99, -6)]
    gills = [162+14*i for i in range(5)]
    edges = [102, 139, 86, 125]+[y+d for y in gills for d in (-4, 4)]
    sections = sections[:6]+sorted(sections[6:]+[(y, *blend(sections[5:], y)) for y in edges])
    section = sections + [(y, w-1.4, h-1.4, z) for y, w, h, z in sections[:2:-1]]
    section += [(60.6, 36.9, 69, 0), (63, 35.5, 67.5, 0), (72, 35.5, 67.5, 0)]
    def power(a, e):
        return abs(a)**e * (1 if a >= 0 else -1)
    def ring(row):
        y, w, h, z = row
        return [(w*power(cos(t), .73), y, z+h*power(sin(t), .73)) for t in
                (i*tau/64 for i in range(64))]
    # Omit matched quads in both skins. Bridge the open boundary all the way
    # around each vent, so looking into a duct reveals the engine installation.
    def opening(y, j):
        angle = min(j+.5, 63.5-j)
        if 86 <= y < 125 and abs(j+.5-16) < 1:
            return True
        side = min(angle, 32-angle)
        return ((102 <= y < 139 and side < 1) or
                (2 < side < 5 and any(a-4 <= y < a+4 for a in gills)))

    n = len(sections)
    coords = [p for row in section for p in ring(row)]
    def cell(k, i):
        return 64*(k % len(section)) + i % 64
    faces, codes, rim = [], [], set()
    for k, row in enumerate(section):
        for j in range(64):
            indices = (cell(k, j), cell(k, j+1), cell(k+1, j+1), cell(k+1, j))
            # The inner stations are in reverse order.
            outer = k if k < n else 2*n-2-k
            if 5 <= outer < n-1 and opening(sections[outer][0], j):
                if k < n:
                    for a, b in zip(indices, indices[1:]+indices[:1]):
                        rim.symmetric_difference_update([tuple(sorted((a, b)))])
                continue
            faces.append(indices)
            codes.append((3, 3, 1, 2)[k] if k < 4 else 0)
    def inner(i):
        return cell(2*n-1-i//64, i%64)
    for a, b in sorted(rim):
        faces.append((a, b, inner(b), inner(a)))
        codes.append(1)
    used = sorted({v for f in faces for v in f})
    remap = {v: i for i, v in enumerate(used)}
    ob = g.mesh("Rolled intake • glass cowl", [coords[i] for i in used],
                [tuple(remap[i] for i in f) for f in faces], "red", *COWL, True)
    for mat in ["navy", "ivory", "carbon"]:
        ob.data.materials.append(g.materials[mat])
    for p, code in zip(ob.data.polygons, codes, strict=True):
        p.material_index = code

    def duct(name, section_indices, rows):
        # Thin bent hoods. A flared return at each edge lands on the cowl.
        rings = []
        for y, rise in rows:
            w, h, z = blend(sections[5:], y)
            shape = ring((y, w, h, z))
            path = []
            for j, index in enumerate(section_indices):
                x, _, height = shape[index % 64]
                lift = rise if j and j < len(section_indices)-1 else .2
                path.append((x, height, lift))
            def offset(t):
                return [(x+(lift-t)*x/w, y, a+(lift-t)*(a-z)/h) for x, a, lift in path]
            rings.append(offset(0)+offset(1.45)[::-1])
        g.loft(name, rings, "red", *COWL, True)
    duct("Crown induction hood", range(14, 19), [(84, 9), (88, 9.5), (114, 5), (128, .6)])
    # The shaped flange closes the shoulder between the rounded moulding and
    # the square corners of the laser-cut firewall, without blocking the centre.
    def flange(y, shrink):
        beam = 82-shrink
        rim = [(x, y, z) for x, _, z in arch(252, shrink)]
        return (rim + [(-beam, y, z) for z in (42, 16, -8, -36, -64, -93)]
                + [(-beam+10-10*cos(i*pi/10), y, -93-10*sin(i*pi/10)+shrink)
                   for i in range(1, 6)]
                + [(a*(beam-10)/5, y, -103+shrink) for a in range(-4, 5)]
                + [(beam-10+10*sin(i*pi/10), y, -93-10*cos(i*pi/10)+shrink)
                   for i in range(5)]
                + [(beam, y, z) for z in (-93, -64, -36, -8, 16, 42)])
    def collar(y, inset):
        # Resample by polar angle to match the profile of the ovoid cowl.
        from math import atan2
        contour = flange(y, inset)
        angles = [(atan2(z+6, x) % tau, x, z) for x, _, z in contour]
        a = sorted(angles)
        extended = [(a[-1][0]-tau, *a[-1][1:]), *a, (a[0][0]+tau, *a[0][1:])]
        points = []
        for i in range(64):
            t = i*tau/64
            x, z = blend(extended, atan2(99*power(sin(t), .73), 84*power(cos(t), .73)) % tau)
            points.append((x, y, z))
        return points
    g.loft("Cowl skirt", [ring((224, 83.8, 98.9, -6)), collar(250, -1.8), collar(254, -1.8),
                           collar(254, 3.2), collar(248, 3.2), ring((224, 81, 96, -6))],
           "red", *COWL, True, loop=True)
    g.loft("Cowl joint", [collar(251, -2), collar(255, -2), collar(255, 2), collar(251, 2)],
           "navy", *COWL, True, loop=True)
    for s in (-1, 1):
        def side(y, z):
            w, h, center = blend(sections[5:], y)
            return s*w*(1-abs((z-center)/h)**(2/.73))**(.73/2)
        for z in (-1, 1):
            for y in gills:
                duct("Louvre lip", [(16-16*s)+z*j for j in range(1, 7)],
                     [(y-6, .6), (y-4, 3), (y, 6.3), (y+2, 6.4)])
        for z in (-49, 0, 41):
            x = side(239, z)
            g.beam("Cowl mounting tab", (x-5*s, 238, z), (s*71, 253, z), 8, 12,
                   "birch", *FRAME, .45)
            g.rod("Cowl screw", (x-9*s, 239, z), (x, 239, z), 1.35, "steel", *COWL)
            g.rod("Cowl washer", (x-4*s, 239, z), (x+s, 239, z), 3.8, "alloy", *COWL)
            g.rod("Socket head", (x+s, 239, z), (x+s*2, 239, z), 2.1, "black", *COWL, 6)
        duct("Cheek induction hood", range(14-16*s, 19-16*s),
             [(100, 10), (104, 10.5), (123, 7), (142, .8)])
        g.plate("Baffle", [(73, -45), (128, -29), (251, -35),
                           (251, -70), (128, -62), (73, -54)],
                [g.ellipse(y, -47, 7, 5) for y in (141, 164, 187, 210, 233)],
                lambda y, z, t: (s*(32+(y-130)*.09+t), y, z),
                2.2, "birch", "motor", "Motor box")


def frame():
    stations = [252, 320, 375, 473, 610, 710, 780, 880, 990, 1090, 1195, 1268, 1319]
    for i, y in enumerate(stations):
        w, top, bottom, _ = body(y)
        w -= 2
        bottom += 2
        top -= 1
        open_top = i in (1, 2)
        mid = (top+bottom)/2
        ht = top-bottom
        outline = g.rounded(0, mid, 2*w, ht, 9)
        if i == 0:
            holes = [g.rounded(0, -23, 50, 24, 6), g.rounded(0, 19, 47, 31, 6)]
            holes += [g.ellipse(s*59, z, 9, 10) for s in (-1, 1) for z in (-66, -30, 8, 38)]
            holes += [g.rounded(0, -73, 73, 22, 7)]
        elif w > 46:
            holes = [g.rounded(0, mid, w*2-29, ht-24, 11)]
            if open_top:
                # A U frame ties the sill ends into the undercarriage plate.
                # The upper bridge lifts away with the magnetic hatch.
                inner = w-14.5
                outline = [(-w, top), (-w, bottom+8), (8-w, bottom),
                           (w-8, bottom), (w, bottom+8), (w, top),
                           (inner, top), (inner, bottom+21), (inner-9, bottom+12),
                           (9-inner, bottom+12), (-inner, bottom+21), (-inner, top)]
                holes = []
                g.box("Removable bridge", (0, y, 70), (145, 3, 8), "birch", *CANOPY, .4)
            holes += [g.ellipse(s*(w-7), z, 3.7, 7, 12)
                      for s in (-1, 1) for z in range(-71, 41, 25) if z < top-10]
        else:
            holes = [g.rounded(0, mid, w*2-13, ht-17, 6)]
        g.plate(f"F{i+1:02} • former {y}", outline, holes, lambda x, z, t: (x, y+t, z),
                5 if i == 0 else 3, "birch", *FRAME)
        top = body(y)[1]-1
        if i in (3, 4, 6, 8):
            g.box("Carbon flange", (0, y, top), (2*w, 8, 1.5), "carbon", *FRAME)
        if y >= 780 or y <= 375:
            points = [(x, z) for x, _, z in arch(y, 2)]
            points += [(x, z) for x, _, z in reversed(arch(y, 7))]
            g.plate("Dorsal former", points, [], lambda x, z, t: (x, y+t, z),
                    3, "balsa", *(CANOPY if open_top else FRAME), .09)
        if not i:
            continue
        u = stations[i-1]
        wu, tu, bu, _ = body(u)
        for s in (-1, 1):
            for j, (a, b, mat) in enumerate([(tu-4, top-3, "oak"), (bu+7, bottom+5, "oak"),
                                              (-23, -23, "balsa")]):
                g.beam("Longeron", (s*(wu-4), u, a), (s*(w-2), y, b), 5, 6, mat, *FRAME)
                if j < 2:
                    g.beam("Carbon tow", (s*(wu-1.6), u, a), (s*(w+.4), y, b),
                           1.1, 5.5, "carbon", *FRAME, .08)
            a, b = (bu+8, top-4) if i % 2 else (tu-4, bottom+6)
            g.beam("Warren web", (s*(wu-5), u, a), (s*(w-3), y, b), 4, 6, "birch", *FRAME)
            if y <= 780:
                g.beam("Side doubler", (s*(wu-7), u, tu-5), (s*(w-5), y, top-4),
                       6, 9, "birch", *FRAME)
        s = 1 if i % 2 else -1
        g.beam("Keel lattice", (s*(wu-6), u, bu+5), (-s*(w-4), y, bottom+3),
               6, 4, "balsa", *FRAME)
        if u == 1090:
            for a, b, owner in [(1090, 1153, ("service_lid", "Service hatch")), (1153, y, FRAME)]:
                g.beam("Spine cap", (0, a, blend(CROWN, a)[0]-4.2),
                       (0, b, blend(CROWN, b)[0]-4.2), 8, 5, "oak", *owner)
        elif u >= 780 or open_top:
            g.beam("Spine cap", (0, u, blend(CROWN, u)[0]-4.2),
                   (0, y, blend(CROWN, y)[0]-4.2), 8, 5, "oak", *(CANOPY if open_top else FRAME))
    for s in (-1, 1):
        g.plate("Wing saddle", g.rounded(436, 0, 308, 75, 12),
                [g.ellipse(y, 0, r, r) for y, r in [(307, 3.2), (395, 15), (493, 2.6), (557, 3.2)]]
                + [g.rounded(y, 0, w, 48, 7) for y, w in [(346, 44), (435, 24), (473, 21), (524, 28)]],
                lambda y, z, t: (s*(78+t), y, z), 4, "birch", *FRAME)
        g.sleeve("Joiner bush", (s*72, 395, 0), (s*82, 395, 0), 13, 15.2, "steel", *FRAME, 40)
        g.rod("Nylon wing bolt", (s*70, 493, 0), (s*93, 493, 0), 2.25, "ivory", *FRAME, 16)
        g.rod("Thumb screw", (s*69, 493, 0), (s*76, 493, 0), 5.6, "ivory", *FRAME, 8)
    g.box("Gear plate", (0, 344, -97), (155, 72, 10), "birch", *FRAME, 2)
    g.box("Gear load spreader", (0, 344, -91), (124, 42, 3), "carbon", *FRAME, 1)
    for s in (-1, 1):
        g.beam("Gear gusset", (s*78, 337, -31), (s*40, 337, -95), 13, 8, "oak", *FRAME)
    g.box("Stern block", (0, 1294, -89), (27, 54, 12), "birch", *FRAME, 1.5)
    g.box("Rudder hinge post", (0, 1317, -30), (12, 11, 130), "oak", *FRAME, .5)
    for s in (-1, 1):
        g.beam("Tail post brace", (s*13, 1321, 18), (s*4, 1317, 3), 6, 5, "birch", *FRAME)


def trays():
    for y in (286, 455, 504, 584):
        z = 11 if y < 480 else 5.5
        g.box("Tray bearer", (0, y, z), (155, 8, 6), "birch", *FRAME, .45)
    holes = [g.rounded(x, y, 4, 19, 1.9) for x in (-26, 26) for y in (326, 414)]
    for s in (-1, 1):
        for i in range(5):
            y = 295+37*i
            holes.append(g.rounded(45*s, y, 16, 27, 6))
            holes.append(g.rounded(12*s, y, 12, 27, 5))
    g.plate("Carbon sled • 6S", g.rounded(0, 370, 125, 200, 9), holes,
            lambda x, y, t: (x, y, 15+t), 2, "carbon", *FRAME, .09)
    holes = []
    for s in (-1, 1):
        holes += [[(x*s, 546+y) for x, y in [(6, 0), (36, 41), (36, -41)]],
                  [(x, 546+y*s) for x, y in [(0, 7), (-31, 48), (31, 48)]]]
        holes += [g.ellipse(49*s, y, 8, 8) for y in (498, 594)]
        holes += [g.rounded(49*s, 546, 16, 60, 7)]
    g.plate("Radio deck • cross brace", g.rounded(0, 546, 126, 126, 6), holes,
            lambda x, y, t: (x, y, 8.5+t), 3, "birch", *FRAME)
    for s in (-1, 1):
        rail = ("airplane", "LED rails")
        g.box("LED bus", (s*61, 596, 37), (3, 305, 5), "ivory", *rail)
        for y in (473, 610, 710):
            g.box("Bus standoff", (s*65, y, 37), (6, 5, 7), "birch", *FRAME)
        for y in range(450, 748, 22):
            g.box("Luminous diode", (s*63, y, 37), (2, 4, 3), "led", *rail)
        g.wire("LED branch", [(s*61, 446, 37), (s*66, 439, 23), (s*69, 439, 6),
                              (s*79, 439, 6)], 1.15, "red", *rail)
        g.box("Light connector", (s*79, 439, 6), (8, 6, 5), "black", *rail, .45)
        g.wire("Aft feed", [(s*61, 745, 37), (s*54, 752, 8), (s*52, 760, -55),
                            (s*50, 790, -55)], 1.3, "black", *rail)
        for y, end in [(780, 880), (880, 990), (990, 1090), (1090, 1195)]:
            g.beam("Aft light strip", (s*(body(y)[0]-27), y, -55),
                   (s*(body(end)[0]-27), end, -55), 2, 5, "ivory", *rail)
            g.box("Aft rail seat", (s*(body(y)[0]-18), y, -55), (19, 4, 6), "birch", *FRAME)
            for u in range(y+10, end, 24):
                g.box("Aft diode", (s*(body(u)[0]-25.5), u, -55), (2, 4, 3), "led", *rail)


def build():
    hull()
    cowl()
    frame()
    trays()
