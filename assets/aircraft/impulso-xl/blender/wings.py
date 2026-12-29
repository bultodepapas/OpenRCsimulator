"""Two removable semi-wings, their built-up ailerons and carbon accessories."""
from math import cos, sin, sqrt, pi

import workshop as g

LE, H, ROOT, TIP, R = g.D["wing"]
SPAN = g.D["span"]/2
STATIONS = [85, 130, 195, 260, 325, 390, 455, 520, 585, 650, 704, 746]


def nose(x):
    return LE+R-sqrt(max(0, R**2-max(0, x-SPAN+R)**2))


def te(x):
    return ROOT + (TIP-ROOT)*x/SPAN


def section(x, y):
    """Symmetric profile. The mobile surface tapers from a bevel to a blunt TE."""
    f = x/SPAN
    if y > H:
        depth = (y-H)/(te(x)-H)
        return (1-depth)*(16-6*f) + depth*1.8
    t = max(0, (y-nose(x))/(H-nose(x)))
    return (31-6*f)*sqrt(t)*(2.7-3.6*t+1.48*t*t)*(1-.29*f*t)


def profile(x, moving, inset=0):
    begin = nose(x)
    if moving:
        depth = section(x, H)
        upper = [(H+1.8+inset, 1.2-inset*.4), (H+depth+2, section(x, H+depth+2)-inset),
                 (te(x)-inset, 1.8-inset)]
    else:
        upper = [(begin+inset, 0)]
        for j in range(1, 37):
            y = begin + (H-begin-1.4-inset)*(j/36)**2
            upper.append((y+inset, max(.45, section(x, y)-inset)))
    return upper + [(y, -z) for y, z in reversed(upper) if z > 0]


def panel(s, tag, moving):
    wing = "wing_" + tag
    pivot = "aileron_" + tag + "_hinge" if moving else wing
    part = (pivot, "Wing frame " + tag)
    kind = "Aileron" if moving else "Wing"
    name = kind + " " + tag + " • "
    tip = [SPAN-R+R*sin(j*pi/32) for j in range(1, 17)]
    samples = [84 if moving else 81.8, *STATIONS[:-2], SPAN-R, *tip]
    skin = g.loft(name+"tensioned film",
                  [[(s*x, y, z) for y, z in profile(x, moving)] for x in samples],
                  "upper", pivot, "Wing film "+tag, True)
    g.film(skin, lambda x, y, z: ((x+760)/1520, (830-y)/560), "checks")
    for i, x in enumerate(STATIONS):
        outline = profile(x+2.05 if i == 11 and not moving else x, moving, .92)
        if moving:
            end = te(x)
            a, b = H+24, end-18
            slots = [g.ellipse((a+b)/2, 0, (b-a)*.38, 3.3, 16)] if b-a > 38 else []
        else:
            slots = []
            for a, b, h in [(316, 370, 11), (421, 485, 14),
                            (500, 551, 10), (563, 593, 6)]:
                if a > nose(x)+10:
                    slots.append(g.rounded((a+b)/2, 0, b-a, 2*h, h*.81))
            if x <= 260:
                slots.append(g.ellipse(395, 0, 14.6, 14.6, 32))
            if x <= 85:
                slots += [g.ellipse(307, 0, 3, 3), g.ellipse(557, 0, 3, 3)]
                slots.append(g.ellipse(493, 0, 2.6, 2.6))
        thick = 4 if i in (0, 1, 11) else 2.4
        g.plate(name+f"rib {i+1:02}", outline, slots, lambda y, z, t: (s*(x+t), y, z),
                thick, "birch" if i in (0, 1, 11) else "balsa", *part, .12)
        if i == 0:
            continue
        last = STATIONS[i-1]
        for side in (-1, 1):
            if moving:
                a, b = H+20, te(x)-6
                c, d = H+20, te(last)-6
            else:
                a, b = 403, H-7
                c, d = 403, H-7
            if i % 2:
                a, c = b, c
            else:
                a, c = a, d
            def end(u, y):
                return s*u, y, side*max(.8, section(u, y)-3.9)
            g.beam(name+f"diagonal {i:02}", end(last+1.6 if moving and i == 1 else last, c), end(x, a), 4.5, 2.2,
                   "oak" if side == 1 else "balsa", *part)
        if not moving:
            # Thin lightened web bridging the spar caps, outboard of the socket.
            if last >= 260:
                u = section(last, 395)-4.9
                z = section(x, 395)-4.9
                g.plate(name+"shear web", [(-1, -u), (x-last+1, -z), (x-last+1, z), (-1, u)],
                        [g.ellipse((x-last)/2, 0, (x-last)*.32, z*.68)],
                        lambda u, v, t: (s*(last+u), 395+t, v), 1.9, "birch", *part)
    if moving:
        for k in (-1, 1):
            g.beam(name+"bevel cap", (s*86, H+22, k*9.6), (s*747, H+18, k*5.3),
                   5, 3.6, "birch", *part)
        g.beam(name+"trailing strip", (s*85, te(85)-3, 0), (s*747, te(747)-3, 0),
               6, 2.1, "edge", *part)
        g.beam(name+"hinge spar", (s*85, H+8, 0), (s*747, H+8, 0), 5.5, 5, "oak", *part)
        return
    # Laminated leading edge sweeps around the corner into the tip rib.
    bullnose = [(s*84, LE+5.2, 0)]
    for i in range(17):
        t = i*pi/32
        bullnose.append((s*(SPAN-R+(R-5.2)*sin(t)), LE+R-(R-5.2)*cos(t), 0))
    g.wire(name+"bullnose", bullnose, 4.6, "oak", *part, 16)
    for k in (-1, 1):
        for y, width, mat in [(350, 6, "birch"), (395, 11, "oak"),
                              (403, 3, "carbon"), (602, 6, "birch")]:
            for a, b in [(84, 700), (700, 731), (731, 747)]:
                g.beam(name+"spar cap", (s*a, y, k*(section(a, y)-3.6)),
                       (s*b, y, k*(section(b, y)-3.6)), width, 3.6, mat, *part)
    g.beam(name+"rear spar", (s*84, H-5, 0), (s*747, H-5, 0), 6, 14, "birch", *part)
    for x in (115, 224, 352, 480, 620, 724):
        for k in (-1, 1):
            p = "aileron_"+tag+"_hinge" if k == 1 else wing
            g.box(name+"hinge leaf", (s*x, H+k*7, 0), (20, 14, 1.4), "ivory", p, part[1], .4)
        g.rod(name+"pin", (s*(x-11), H, 0), (s*(x+11), H, 0), 1.5, "steel", *part)
    g.sleeve(name+"socket", (s*82, 395, 0), (s*258.95, 395, 0), 13.15, 14.65, "carbon", *part, 40)
    g.sleeve(name+"captive nut", (s*87, 493, 0), (s*92, 493, 0), 2.23, 5, "steel", *part, 12)
    for y in (307, 557):
        g.rod(name+"index dowel", (s*57, y, 0), (s*113, y, 0), 3, "carbon", *part)
    g.box(name+"light strip", (s*395, 439, 6), (625, 1.6, 5), "ivory", wing, "LED rails")
    for x in (130, 325, 520, 704):
        g.box(name+"LED support", (s*(x-4), 439, 10.5), (5.8, 6, 12), "birch", *part, .3)
    for x in range(100, 700, 24):
        g.box(name+"SMD", (s*x, 440, 6), (4, 1.5, 3), "led", wing, "LED rails")
    for k in (-1, 1):
        # The fences stop at the fixed trailing spar.
        ys = list(range(451, 604, 4))
        def fence(y):
            return section(665, y)
        outline = [(y, k*(fence(y)-1.6)) for y in ys] + [
            (y, k*(fence(y)+3+20*sin(pi*(y-451)/156)**.65)) for y in reversed(ys)]
        g.plate(name+"flow fence", outline, [], lambda y, z, t: (s*665+t, y, z),
                1.5, "carbon", wing, "Edge fences "+tag)
        for x in (460, 502, 544, 586, 628):
            z = section(x, 345)
            g.plate(name+"vortex vane", [(333, z-4), (355, z-1), (352, z+8), (348, z+8)],
                    [], lambda y, h, t: (s*(x+.18*(y-345))+t, y, k*h), 1,
                    "carbon", wing, "Edge fences "+tag, .08)


def build():
    g.sleeve("Carry through • tube", (-257, 395, 0), (257, 395, 0), 11.6, 13,
             "carbon", "airplane", "Body frame", 40)
    for s, tag in ((1, "R"), (-1, "L")):
        panel(s, tag, False)
        panel(s, tag, True)
