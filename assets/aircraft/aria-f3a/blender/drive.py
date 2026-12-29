"""Aria F3A contra drive. Original presentation geometry in millimetres.

Nominal 22 × 20 front and 22 × 22 rear, combined belt and gear architecture
https://adverrun.com/?page_id=21
8 and 19 mm hub bores and general proportions
https://www.lindinger.at/en/Airplanes/Aircraft-Engines/Power-Set-Combos/HACKER-F3A-VERSUS-DRIVE-ADVERRUN/9721630
The spinner, airfoils, mounting and internal parts are design estimates.
The tooth profiles and winding detail are illustrative, unsuitable for manufacture.
"""

from math import asin, atan, cos, hypot, pi, sin, sqrt, tau

from studio import cable, group, loft, mesh, paint, pivot, strips, tube


def polar(r, a, s, z=0):
    return (r * cos(a), s, z + r * sin(a))


def turn(name, profile, mat, parent=None, z=0, n=64):
    """Turn a closed cross-section about a shaft, retaining its through bore."""
    rows = [[polar(r, tau*j/n, s, z) for j in range(n)] for s, r in profile]
    return loft(name, rows, mat, parent, loop=True)


def sleeve(name, s, end, bore, r, mat, parent=None, z=0, n=48):
    b = min(.45, (end-s)*.25, (r-bore)*.35)
    profile = [(s,bore), (s,r-b), (s+b,r), (end-b,r), (end,r-b), (end,bore)]
    if n in (6,12):
        # The spanner flats stop at the outside. Keep a round shaft seat.
        rows = []
        for station,radius in profile:
            row = []
            for i in range(48):
                angle = tau*i/48
                flat = cos(pi/n)/cos(angle % (tau/n)-pi/n)
                row.append(polar(radius if radius==bore else radius*flat,angle,station,z))
            rows.append(row)
        loft(name, rows, mat, parent, loop=True)
    else:
        turn(name, profile, mat, parent, z, n)


def slotted(name, profile, n, opening, mat, parent=None, z=0, warp=None):
    """Two nested skins joined around the perimeter of every aperture."""
    verts, faces, boundary, index = [], [], {}, {}

    def point(row, col, inside):
        key = row, col % n, inside
        if key not in index:
            s, r, inner, roll = profile[row]
            index[key] = len(verts)
            offset = warp(s, r, col) if warp else 0
            verts.append(polar(inner if inside else r, roll + tau*col/n + offset, s, z))
        return index[key]

    for i in range(len(profile)-1):
        for j in range(n):
            if opening(i, j):
                continue
            pair = [tuple(point(k, m, side) for k, m in
                          ((i,j), (i,j+1), (i+1,j+1), (i+1,j))) for side in (0,1)]
            outer, inner = pair
            faces.extend((outer, inner[::-1]))
            for k in range(4):
                a, b = outer[k-1], outer[k]
                if (b, a) in boundary:
                    del boundary[b, a]
                else:
                    boundary[a, b] = (a, inner[k-1], inner[k], b)
    faces.extend(boundary.values())
    mesh(name, verts, faces, mat, parent)


# Radius, chord, thickness and sweep. The round shank blends into a cambered
# section. Narrow radial intervals at the tip are the paint boundaries.
BLADE = [
    (12, 17, 14, 0), (18, 17, 13, 0), (23, 18, 11, 0), (28, 19, 10, 0),
    (34, 20, 9, 0), (41, 21, 8.3, 0), (49, 23, 7.6, .2), (59, 26, 7.1, .6),
    (71, 29, 6.6, 1), (86, 32.3, 6.1, 1.6), (103, 35.6, 5.6, 2.6),
    (120, 38, 5.1, 3.4), (139, 39.4, 4.7, 4), (157, 39.8, 4.3, 4.4),
    (174, 39.2, 4, 4.5), (192, 37.8, 3.7, 4.5), (208, 35.8, 3.5, 4.3),
    (223, 33.4, 3.2, 4.1), (237, 30.5, 3, 4.2), (247, 27.9, 2.8, 4.8),
    (250, 27, 2.7, 5.1), (254, 25.7, 2.6, 5.6), (262, 22.5, 2.4, 6.9),
    (268, 19, 2.2, 8.1), (272, 15.8, 2, 8.9), (275, 12.4, 1.8, 9.2),
    (277, 9.5, 1.5, 9.1), (278.5, 6.3, 1.1, 8.8), (279.2, 3.5, .7, 8.5),
    (279.4, 1.1, .35, 8.2)
]


def blade(name, station, angle, hand, pitch, parent):
    n = 36
    verts, colors = [], []
    for i, (r, chord, thickness, sweep) in enumerate(BLADE):
        # Blend the helix into a less twisted, thickened root.
        beta = min(.27 + .043*(r-12), atan(pitch/(tau*r)))
        for j in range(n):
            u = (1-cos(tau*j/n)) * .5
            camber = .094 * chord * u * (1-u)
            h = 5 * thickness * (.2969*sqrt(u) - .126*u - .3516*u**2
                                 + .2843*u**3 - .1036*u**4)
            normal = camber + (h if j < n//2 else -h)
            c = (u-.47) * chord
            tangent = hand * (sweep + c*cos(beta) + normal*sin(beta))
            s = station + c*sin(beta) - normal*cos(beta)
            # Use a chordwise offset in the disk plane. Trim the last
            # sections to the exact 11 inch swept radius.
            span = min(r, sqrt(279.4**2 - tangent**2))
            verts.append((span*cos(angle) - tangent*sin(angle), s,
                          span*sin(angle) + tangent*cos(angle)))
        if i:
            color = "cloth"
            if 247 < r <= 250:
                color = "gold"
            elif r > 254:
                color = "white"
            colors.extend([color]*n)
    faces = strips(n, len(BLADE))
    faces.extend([tuple(range(n)), tuple(range(len(verts)-n, len(verts)))])
    blade_mesh = mesh(name, verts, faces, colors + ["carbon", "white"], parent).data
    uv = blade_mesh.uv_layers.new(name="Span and chord")
    for loop in blade_mesh.loops:
        i,j = divmod(loop.vertex_index,n)
        radius,chord,_,sweep = BLADE[i]
        arc = -.5*chord*cos(tau*j/n)+sweep
        uv.data[loop.index].uv = ((radius-arc)*.000707107,(radius+arc)*.000707107)


def spinner(name, station, angle, hand, pitch, parent):
    # Elliptical ogive shared across the joint. Shear the aperture edges
    # along the local blade pitch so the spinner turns with its own rotor.
    fore = hand == 1
    first = [.42, .65, 1, 1.6, 2.5, 4, 6, 9, 13, 17, 22, 26] if fore else [67, 68, 71, 75]
    last = [61, 63, 64.2] if fore else [110, 112, 114]
    # Sample a 2 mm quarter-circle at both ends of the blade port.
    steps = [4, 7, 10] + [11 + 2*sin(pi*i/12) for i in range(7)]
    samples = first + [station-d for d in reversed(steps)] + [station]
    samples += [station+d for d in steps] + last
    profile = []
    for s in samples:
        r = 43.25 * (1-((117-s)/117)**2)**.56
        shift = max(-13, min(13, s-station))
        roll = angle + hand * (tau * shift/pitch + .032)
        profile.append((s, r, r-1.2, roll))

    half = 4 if fore else 3

    def opening(i, j):
        d = abs((samples[i]+samples[i+1])*.5 - station)
        return d < 13 and abs((j+24) % 48 - 23.5) < half

    def corner(s, r, col):
        d = abs(s-station)
        if not 11 < d <= 13:
            return 0
        # Taper the displacement into the neighbouring skin. Both faces of
        # the rolled edge share the same polar angle, including at the seam.
        k = (col+24) % 48 - 24
        arc = 2 - sqrt(max(0, 4-(d-11)**2))
        return -arc/r * k/half * max(0, 1-max(0, abs(k)-half)/4)

    slotted(name + " | slotted ogive", profile, 96, opening, "red", parent, warp=corner)
    if fore:
        sleeve("Nose | socket bezel", 0, 3, 1.5, 3.8, "steel", parent, n=32)
        tube("Nose | hex recess", (0,.26,0), (0,2,0), 1.6, "black", 6, parent=parent)
        tube("Nose | spinner stud", (0,1.7,0), (0,34,0), 2.5, "alloy", parent=parent)
        sleeve("Front | retaining nut", 28, 34.1, 3.95, 10.6, "alloy", parent, n=6)
        sleeve("Front | prop washer", 34, 35.85, 3.95, 14, "steel", parent)
        sleeve("Front | carbon boss", 35.75, 51.5, 4, 16.5, "carbon", parent)
        turn("Front | drive spider", [(51.4,4), (51.4,13), (55,13), (63,37.2),
                                       (64.1,37.2), (64.1,38.4),
                                       (65.6,38.7), (65.6,4)], "graphite", parent)
    else:
        turn("Aft | inner flange", [(67.1,9.5), (67.1,38.8), (68.3,39), (68.3,38),
                                     (69.8,38), (69.8,36), (77,14), (77,9.5)],
             "graphite", parent)
        sleeve("Aft | knurled collar", 76.9, 83.85, 9.45, 15, "alloy", parent, n=12)
        sleeve("Aft | carbon boss", 83.75, 100, 9.5, 18, "carbon", parent)
        turn("Aft | backplate", [(99.8,9.45), (99.8,16), (106,16), (114,40),
                                  (112,41.8), (112,42.2), (113.9,42.2), (113.9,43.1),
                                  (116.5,43.2), (117,42.7), (117,9.45)], "graphite", parent)
        sleeve("Aft | rim inlay", 114.5, 115.5, 43, 43.35, "gold", parent, n=96)


# A 62:16 helical gear pair and open belt give opposite directions.
# Both outputs have the same nominal reduction, through concentric shafts.
MOTOR_Z = -31.2


def gear(name, teeth, bore, z, hand, mat, parent=None):
    n = teeth*4
    verts = []
    # Relieve both flanks and interpolate the helix along its face width.
    for s, shift in ((138,0), (144.5,.23), (151,.46)):
        for i in range(teeth):
            for t, height in ((-.33,-.95), (-.11,.68), (.11,.68), (.33,-.95)):
                a = tau * (i + t + hand*shift) / teeth
                verts.append(polar(teeth*.4 + height, a, s, z))
    for s in (151,138):
        verts.extend(polar(bore, tau*j/n, s, z) for j in range(n))
    mesh(name, verts, strips(n, 5, loop=True), mat, parent, smooth=False)


def belt():
    # Two external tangents, with a half wrap plus/minus the contact angle.
    a = asin((21.7-5.6)/-MOTOR_Z)
    path = [(21.7, -a+(pi+2*a)*j/40, 0) for j in range(41)]
    path += [(5.6, pi+a+(pi-2*a)*j/16, MOTOR_Z) for j in range(17)]
    verts = [polar(r+h, t, s, z) for s, h in ((159,-.05), (159,1.5), (173,1.5), (173,-.05))
             for r, t, z in path]
    mesh("Reduction | timing belt", verts, strips(len(path), 4, loop=True), "rubber")


def reduction(front, rear):
    group("32 Reduction")
    rotor = pivot("motor_rotor", (0,209,MOTOR_Z))
    tube("Inner | front spindle", (0,29,0), (0,194,0), 4, "steel", 36, .3, front)
    sleeve("Outer | rear spindle", 66.9, 154, 5.4, 9.5, "steel", rear)
    # Two replaceable bushings support the inner shaft in the counter-rotating tube.
    for s in (69,144):
        sleeve("Outer | guide bush", s, s+8, 4.12, 5.46, "gold", rear)
    sleeve("Outer | quill", 116.8, 122.5, 9.45, 10.3, "alloy", rear)
    sleeve("Outer | thrust race", 122.4, 124.5, 9.45, 13.8, "alloy", rear)
    tube("Input | layshaft", (0,123.4,MOTOR_Z), (0,272,MOTOR_Z), 3.5, "steel", 32, .25, rotor)
    sleeve("Input | shaft retainer", 123.3, 124.5, 3.45, 5.7, "steel", rotor, MOTOR_Z)
    sleeve("Inner | shaft retainer", 189.1, 191.5, 3.95, 7.7, "steel", front)
    gear("Outer | helical wheel", 62, 9.45, 0, 1, "acetal", rear)
    gear("Input | helical pinion", 16, 3.45, MOTOR_Z, -1, "steel", rotor)
    sleeve("Outer | wheel collet", 135, 138.1, 9.45, 14.3, "alloy", rear)
    sleeve("Inner | pulley collet", 154.5, 156.1, 3.95, 10, "alloy", front)
    for tag, z, r, bore, owner in (("Inner",0,21.7,4,front), ("Input",MOTOR_Z,5.6,3.5,rotor)):
        flange = r+1.8  # 0.3 mm between facing flanges on 31.2 mm centres.
        turn(tag + " | flanged pulley", [(156,bore), (156,r+1.3), (157,flange),
                                         (158.5,flange), (158.5,r), (173.5,r),
                                         (173.5,flange), (175,flange), (176,r+1.3),
                                         (176,bore)], "anodized", owner, z)
    belt()
    return rotor


def cheek(name, s):
    """Weld two perforated lobes along a common bridge between the bearings."""
    verts, faces, indices = [], [], {}

    def point(x, y, z):
        key = (x,y,z)
        if key not in indices:
            indices[key] = len(verts)
            verts.append(key)
        return indices[key]

    for axis, radius, curve in (
            (0, 13.6, [(0,31), (19,28), (28,21), (30,9), (29,-16)]),
            (MOTOR_Z, 7.6, [(0,-41), (9,-39.5), (19,-32), (29,-16)])):
        outline = curve + [(-x,z) for x,z in curve[:0:-1]]
        rows = []
        for i, (x,z) in enumerate(outline):
            x0,z0 = outline[i-1]
            bridge = z0 == z == -16
            count = 10 if bridge else 4
            for j in range(count):
                a = x0 + (x-x0)*j/count
                b = z0 + (z-z0)*j/count
                scale = radius/hypot(a,b-axis)
                rows.append(([point(a,t,b) for t in (s,s+4)] +
                             [point(a*scale,t,axis+(b-axis)*scale) for t in (s+4,s)], bridge))
        for i, (row, bridge) in enumerate(rows):
            nxt = rows[(i+1)%len(rows)][0]
            for j in range(1 if bridge else 0, 4):
                k = (j+1)%4
                faces.append((row[j], row[k], nxt[k], nxt[j]))
    mesh(name + " | gearbox cheek", verts, faces, "carbon", smooth=False, bevel=.3)


def mounts(front, rear, rotor):
    group("33 Motor bed")
    for name, s in (("Forward",127), ("Aft",183)):
        cheek(name, s)
        # Split sealed bearings at the running interface. The metal rings
        # have a 0.22 radial gap. Only the rubber lip wipes the inner land.
        if name == "Forward":
            output = (rear,9.5,11.3,124.4,135.1)
            input_land = (rotor,3.5,5.3,124.4,138.1)
        else:
            output = (front,4,7.1,175.9,189.2)
            input_land = (rotor,3.5,5.3,175.9,189.2)
        for axis, z, r, land in (("Output",0,14,output), ("Input",MOTOR_Z,8,input_land)):
            owner,shaft,journal,start,end = land
            tag = name + " | " + axis
            sleeve(tag + " journal", start, end, shaft-.05, journal, "steel", owner, z)
            sleeve(tag + " race", s-2, s+6, journal+.22, r, "alloy", z=z)
            sleeve(tag + " dust seal", s-2.3, s-1.7, journal-.04, r-1, "rubber", z=z)
    for x in (-24,24):
        for z in (-19,18):
            tube("Bed | spacer", (x,130,z), (x,184,z), 3.8, "anodized", 20, .45)
            tube("Bed | cap screw", (x,124.3,z), (x,127.5,z), 3.6, "steel", 12, .3)
            tube("Bed | socket", (x,124.2,z), (x,124.7,z), 1.8, "black", 6)
            # Splay the standoffs to leave a clear path past the bell.
            side = 1 if x > 0 else -1
            tube("Bed | clevis", (x,186,z), (side*31,200,z), 5, "alloy", 20, .6)
            tube("Bed | composite strut", (side*31,198,z), (side*31,300,z),
                 4.4, "carbon", 24, .45)
            for s in (200,290):
                tube("Bed | ferrule", (side*31,s,z), (side*31,s+9,z),
                     5.35, "anodized", 24, .45)
            tube("Bed | isolator", (side*31,298,z), (side*31,308,z), 7, "rubber", 24, .75)
            tube("Bed | firewall foot", (side*31,307,z), (side*31,310.5,z),
                 8.3, "alloy", 24, .45)


def motor(rotor):
    group("34 Brushless motor")
    z = MOTOR_Z
    # The cheek carries the pedestal around a counterbore for the aft race.
    turn("Motor | bearing pedestal", [(186.85,8.3), (186.85,9.3), (187.35,10),
                                      (191,10), (208,17), (212,20), (216,20),
                                      (216,3.8), (189.6,3.8), (189.6,8.3)], "graphite", z=z)
    for i in range(4):
        s = 192 + i*4
        sleeve("Motor | pedestal fin", s, s+1.6, 8, 12.5+1.65*i, "anodized", z=z)
    sleeve("Motor | stator stack", 214, 265, 3.8, 14.5, "steel", z=z)
    for i in range(12):
        a = tau*i/12
        tube("Motor | copper winding", polar(16.7,a,216,z), polar(16.7,a,265,z),
             4.2, "copper", 14, 1.65)
    # Angled vent bands expose the winding ends.
    profile = [(s,r,21.25,(s-214)*.009) for s,r in
               ((214,22), (215,23), (218,23), (226,23), (229,23), (252,23),
                (255,23), (263,23), (266,23), (267,22))]
    slotted("Motor | vented bell", profile, 72,
            lambda i,j: i in (2,6) and j%6 < 4, "anodized", rotor, z)
    sleeve("Motor | rotor band", 229, 252, 22.8, 23.3, "graphite", rotor, z)
    for s in (230,249):
        sleeve("Motor | accent", s, s+1, 23.2, 23.55, "gold", rotor, z)
    sleeve("Motor | rear cap", 266.5, 270, 3.46, 22, "anodized", rotor, z)
    sleeve("Motor | shaft retainer", 269.9, 272, 3.46, 9, "alloy", rotor, z)
    # Fixed windings terminate at the pedestal. Pass below the rotating
    # can, then climb behind the retainer to the three firewall connections.
    route = [(209,-44), (209,-51), (210,-54), (212,-57), (215,-59), (219,-60),
             (267,-60), (272,-59), (276,-56), (288,-26), (292,-22), (296,-20), (302,-20)]
    for i, x in enumerate((-6, 0, 6)):
        cable("Motor | phase " + "ABC"[i], [(x,s,h) for s,h in route], 2.55, "black")
        tube("Motor | phase marker", (x,279,-48.5), (x,285,-33.5),
             2.85, ("red","gold","navy")[i], 16, .3)


def build():
    paint("acetal", "EADFC5", .02, .41)
    paint("anodized", "A62326", .72, .26)
    pivots = []
    for hand, station, pitch, name, collection in (
            (1, 44, 20, "Front", "30 Front rotor"),
            (-1, 92, 22, "Aft", "31 Aft rotor")):
        group(collection)
        parent = pivot("propeller" if hand == 1 else "propeller_rear", (0,station,0))
        pivots.append(parent)
        angle = hand * pi/4
        for side in (0,1):
            blade(f"{name} | 22×{pitch} blade {side+1}", station, angle+side*pi,
                  hand, pitch*25.4, parent)
        spinner(name, station, angle, hand, pitch*25.4, parent)
    rotor = reduction(*pivots)
    mounts(*pivots, rotor)
    motor(rotor)
