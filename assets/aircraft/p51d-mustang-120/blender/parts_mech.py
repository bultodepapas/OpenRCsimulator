"""Propeller, spinner, exhausts and landing gear of the P-51D (model frame, metres)."""
from p51lib import *

AXLE = v3(G["track"] / 2, G["main_axle"][1], G["main_axle"][0])  # right side; the left is its mirror image
TOP = v3(*G["retraction"]["main_trunnion"])
WHEEL_R, WHEEL_W = G["main_wheel_diameter"] / 2, G["main_wheel_width"]
RIM_R = 0.0452
TAIL_R = G["tail_wheel_diameter"] / 2


def arc(c, r, a0, a1, n):
    """(axial, radius) arc points about c, degrees."""
    return [(c[0] + r * math.cos(a * RAD), c[1] + r * math.sin(a * RAD)) for a in np.linspace(a0, a1, n)]


def sgnpow(q, e):
    return math.copysign(abs(q) ** e, q)


# ---- wheels --------------------------------------------------------------------------------------------------------
def tyre(radius, width, rim, grooves, around=56, across=45):
    """Smooth-contour aircraft tyre: superelliptic carcass with circumferential tread grooves; axis +X."""
    half, mid = width / 2, (radius + rim) / 2
    h = (radius - rim) / 2
    pts = []
    for a in np.linspace(-118, 118, across):  # 0 = tread centre, +-118 = under the bead
        c, s = math.cos(a * RAD), math.sin(a * RAD)
        x = half * math.copysign(abs(s) ** (2 / 2.5), s)
        r = mid + h * math.copysign(abs(c) ** (2 / 2.5), c)
        pts.append([x, r])
    # The sidewalls close on the rim's flanges.
    pts = [[-half + .0030, rim + .0004]] + pts + [[half - .0030, rim + .0004]]
    out = []
    marks = np.linspace(-0.5, 0.5, grooves) * width * 0.62 if grooves else []
    g, d = width * 0.018, width * 0.022
    for p, q in zip(pts, pts[1:]):
        out.append(tuple(p))
        for m in marks:
            if p[0] < m <= q[0]:
                r = lerp(p[1], q[1], (m - p[0]) / (q[0] - p[0]))
                out += [(m - g, r), (m - g * 0.6, r - d), (m + g * 0.6, r - d), (m + g, r)]
    out.append(tuple(pts[-1]))
    out = [p for i, p in enumerate(out) if i == 0 or p[0] > out[i - 1][0] - 1e-9 or abs(p[0]) > width * 0.35]
    m = Mesh()
    m.sharp = 50
    return m.lathe(out, "tyre", axis=(1, 0, 0), n=around)


def spoked_face(m, x, side, r0, r1, radial, tangential, holes=10):
    """Disc between r0 and r1 at axial position x with rounded openings between its spokes; side +1 faces +X. The openings take
    the given shares of the disc's width and of the pitch between spokes."""
    rm, h, half = (r0 + r1) / 2, (r1 - r0) / 2, math.pi / holes
    th = np.linspace(0, 2 * math.pi, 25)[:-1]
    box = 1 / np.maximum(np.abs(np.cos(th)), np.abs(np.sin(th)))  # the sector's own outline, in the same directions
    soft = lambda q: np.sign(q) * np.abs(q) ** .72
    for k in range(holes):
        am = 2 * math.pi * (k + .5) / holes
        ring = lambda fr, fa, dx, shape: [(x + side * dx, r * math.cos(a), r * math.sin(a)) for r, a in zip(rm + h * fr * shape(np.cos(th)), am + half * fa * shape(np.sin(th)))]
        square = lambda q: q * box
        rows = [ring(1, 1, 0, square), ring(radial + .10, tangential + .10, 0, soft), ring(radial, tangential, -.0010, soft), ring(radial, tangential, -.0054, soft)]
        m.grid(rows if side > 0 else [r[::-1] for r in rows], "gear_alloy", close_u=True)


def main_wheel():
    """Tyre and hub in the wheel frame (right wheel: +X outboard). Ten large openings outboard, ten small ones and the brake
    housing inboard (walkaround photographs)."""
    t = tyre(WHEEL_R, WHEEL_W, RIM_R - 0.002, 5)
    hub = Mesh()
    hub.sharp = 32
    o = WHEEL_W / 2
    # Outer rim flange, bead seat, dished face with a pressed step, bearing boss and dust cap.
    face = [(o - 0.0035, RIM_R + 0.0012), (o - 0.0008, RIM_R + 0.0008), (o + 0.0002, RIM_R - 0.0006), (o - 0.0010, RIM_R - 0.0026),
            (o - 0.0055, RIM_R - 0.0042), (o - 0.0115, RIM_R - 0.0062), (o - 0.0128, RIM_R - 0.0085)]
    hub.lathe(face, "gear_alloy", axis=(1, 0, 0), n=48)
    r0, x = 0.0165, o - 0.0128
    spoked_face(hub, x, 1, r0, RIM_R - 0.0085, .84, .64)
    boss = [(x, r0), (x + 0.0030, 0.0150), (x + 0.0048, 0.0120), (x + 0.0052, 0.0092), (x + 0.0100, 0.0088), (x + 0.0116, 0.0074), (x + 0.0120, 0.0001)]
    hub.lathe(boss, "gear_alloy", axis=(1, 0, 0), n=32)
    # Dark well behind the holes, then the inboard rim and the brake drum.
    hub.lathe([(x - 0.0055, RIM_R - 0.0065), (x - 0.0056, 0.0001)], "dark", axis=(1, 0, 0), n=32)
    inner = [(-o + 0.0035, RIM_R + 0.0012), (-o + 0.0008, RIM_R + 0.0008), (-o - 0.0002, RIM_R - 0.0006), (-o + 0.0010, RIM_R - 0.0026), (-o + 0.0090, RIM_R - 0.0050)]
    hub.lathe(inner, "gear_alloy", axis=(1, 0, 0), n=48)
    # Inboard face: ten smaller openings round the finned brake housing.
    r1 = 0.0275
    spoked_face(hub, -o + 0.0090, -1, r1, RIM_R - 0.0050, .72, .50)
    hub.lathe([(-o + 0.0145, RIM_R - 0.0040), (-o + 0.0146, r1)], "dark", axis=(1, 0, 0), n=32)
    drum = [(-o + 0.0090, r1), (-o + 0.0030, r1 - 0.0002), (-o + 0.0024, 0.0265), (-o + 0.0036, 0.0262), (-o + 0.0036, 0.0250), (-o + 0.0016, 0.0246), (-o + 0.0012, 0.0236), (-o + 0.0024, 0.0232), (-o + 0.0024, 0.0222),
            (-o + 0.0006, 0.0216), (-o + 0.0004, 0.0165), (-o - 0.0004, 0.0155), (-o - 0.0004, 0.0001)]
    hub.lathe(drum, "gear_alloy", axis=(1, 0, 0), n=40)
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        hub.lathe([(-o + 0.0006, 0.0015), (-o - 0.0008, 0.0015), (-o - 0.0011, 0.0010), (-o - 0.0011, 0.00005)], "steel",
                  origin=(0, 0.0190 * math.cos(a), 0.0190 * math.sin(a)), axis=(1, 0, 0), n=6)
    return t, hub


# ---- main leg ------------------------------------------------------------------------------------------------------
def leg_axis():
    foot = v3(AXLE[0] - 0.030, AXLE[1], AXLE[2])
    return TOP, foot, unit(foot - TOP), np.linalg.norm(foot - TOP)


def main_leg():
    """Outer cylinder, piston, fork crown and the inboard half fork (reference: front view of a restored P-51D)."""
    top, foot, d, length = leg_axis()
    out = v3(1, 0, 0) - d * d[0]
    out = unit(out)  # outboard, square to the leg
    aft = np.cross(out, d)
    aft = aft if aft[2] > 0 else -aft
    at = lambda f, o=0.0, a=0.0: top + d * length * f + out * o + aft * a
    m = Mesh()
    m.sharp = 35
    r = G["strut_radius"]
    lathe = lambda prof, mat, n=28: m.lathe([(f * length, q) for f, q in prof], mat, origin=top, axis=d, n=n, caps=(True, True))
    # Trunnion head, tapered cylinder with its collars, chrome piston.
    lathe([(-0.026, r * 0.30), (-0.022, r * 0.46), (0.02, r * 0.50), (0.075, r * 0.94), (0.10, r * 1.0), (0.44, r * 0.96), (0.455, r * 1.10), (0.485, r * 1.10), (0.495, r * 0.98), (0.505, r * 0.84), (0.507, r * 0.70)], "gear_alloy")
    m.tube([at(0, 0, -0.017), at(0, 0, 0.030)], r * 0.42, "gear_alloy", 20)
    lathe([(0.50, r * 0.66), (0.605, r * 0.66)], "chrome", 24)
    # Fork casting: a socket as wide as the cylinder, open below, with bosses and lugs.
    lathe([(0.580, r * 0.70), (0.583, r * 0.98), (0.594, r * 1.04), (0.640, r * 1.02), (0.655, r * 0.98), (0.660, r * 0.92), (0.660, r * 0.74)], "gear_alloy")
    lathe([(0.660, r * 0.74), (0.648, r * 0.70), (0.647, r * 0.05)], "dark")
    for o_, a_ in ((0.45, -1.02), (-0.45, -1.02), (0.45, 1.02), (-0.45, 1.02)):
        p = at(0.606, r * o_, r * a_)
        m.box(p, (.0050, .0100, .0060), "gear_alloy", .0012, np.stack([out, -d, aft], 1))
    m.lathe([(0, .0040), (.0022, .0040), (.0028, .0032), (.0028, .0001)], "steel", origin=at(0.630, 0, -r * 0.99), axis=-aft, n=14)
    # Half fork: a flattened, curved arm from the crown, inboard of the tyre, to the axle.
    clear = AXLE[0] - WHEEL_W / 2 - 0.0125
    pts = [at(0.622, -.002), at(0.652, -0.0060), v3(clear + 0.0055, lerp(at(0.7)[1], AXLE[1], 0.02), at(0.70)[2]),
           v3(clear + 0.0006, lerp(at(0.7)[1], AXLE[1], 0.28), at(0.77)[2]), v3(clear, lerp(at(0.7)[1], AXLE[1], 0.62), at(0.88)[2]), v3(clear, AXLE[1], AXLE[2])]
    c = [Curve([(i, p[k]) for i, p in enumerate(pts)]) for k in range(3)]
    t = np.linspace(0, len(pts) - 1, 26)
    path = np.stack([k(t) for k in c], 1)
    rad = np.interp(t, [0, 1, 2, 3.4, 4.6, 5], [0.0110, 0.0120, 0.0120, 0.0112, 0.0118, 0.0128])
    squash = [(lerp(1.0, 0.56, float(smoothstep(0.6, 2.2, q))), 1.0) for q in t]
    m.tube(path, rad, "gear_alloy", 20, squash=squash, up=(1, 0, 0))
    m.lathe([(-0.0095, 0.0001), (-0.0092, 0.0085), (-0.0080, 0.0118), (0.0075, 0.0122), (0.0085, 0.0100), (0.0085, 0.0062), (0.0155, 0.0060)], "gear_alloy", origin=(clear, AXLE[1], AXLE[2]), axis=(1, 0, 0), n=28)
    m.lathe([(-0.0095, 0.0062), (-0.0125, 0.0062), (-0.0130, 0.0055), (-0.0130, 0.0001)], "steel", origin=(clear, AXLE[1], AXLE[2]), axis=(1, 0, 0), n=6)
    # Torque links behind the leg: two forged, tapered V links meeting at a knee.
    knee = at(0.565, 0, r * 2.55)
    for f, rr in ((0.468, r * 1.05), (0.637, r * 0.78)):
        for s in (-1, 1):
            m.tube([at(f, s * 0.0085, rr), lerp(at(f, s * 0.0070, rr), knee, 0.55), knee + out * s * 0.0030], [0.0030, 0.0025, 0.0027], "gear_alloy", 10, squash=(1.0, 0.62))
        m.tube([at(f, -0.0112, rr), at(f, 0.0112, rr)], 0.0031, "gear_alloy", 12)
    m.tube([knee - out * 0.0062, knee + out * 0.0062], 0.0030, "steel", 12)
    # Tow ring and brake line.
    m.tube([at(0.47, -r * 0.6, -r * 0.4), at(0.47, -r * 1.55, -r * 0.55)], 0.0026, "gear_alloy", 10)
    line = [at(0.02, -r * 0.55, -r * 0.95), at(0.25, -r * 0.55, -r * 0.95), at(0.45, -r * 0.60, -r * 1.12), at(0.53, -r * 0.95, -r * 1.35), at(0.60, -r * 1.10, -r * 1.05),
            at(0.70, -0.0145, -0.0110), v3(clear - 0.0085, lerp(at(0.7)[1], AXLE[1], 0.5), at(0.85)[2] - 0.006), v3(clear - 0.0080, AXLE[1] + 0.012, AXLE[2] - 0.006)]
    c = [Curve([(i, p[k]) for i, p in enumerate(line)]) for k in range(3)]
    t = np.linspace(0, len(line) - 1, 40)
    m.tube(np.stack([k(t) for k in c], 1), 0.0013, "rubber", 8)
    return m


def steer_point():
    return v3(0, native_skin_bottom(G["tail_axle"][0]) + 0.006, G["tail_axle"][0])


def tail_unit():
    """Tail strut and wheel in the steering frame (origin at the steering point on the belly). Drawing R24, side view: the
    casting's axis leans 20 degrees and its single arm runs 36 degrees aft and down to the axle, on the left of the wheel."""
    steer = steer_point()
    axle = v3(0, G["tail_axle"][1], G["tail_axle"][0]) - steer
    q = lambda z, y, x=0.0: axle + v3(x, y, z) * 0.0254 * S  # inches from the axle, as measured on R24
    m = Mesh()
    m.sharp = 35
    # Casting: rounded-rectangle sections from inside the well down to its bottom flange.
    a = np.arange(28) * 2 * math.pi / 28
    ring = lambda z, y, hz, hx, tilt=.17: [q(z + hz * sgnpow(math.cos(t_), .6), y - tilt * hz * sgnpow(math.cos(t_), .6), hx * sgnpow(math.sin(t_), .6)) for t_ in a]
    m.loft([ring(-7.4, 19.0, 1.4, 1.3), ring(-6.9, 17.0, 1.6, 1.5), ring(-5.4, 13.8, 2.9, 2.0), ring(-4.7, 11.6, 4.0, 2.2), ring(-4.2, 9.9, 3.9, 2.2), ring(-4.1, 9.6, 4.3, 2.5), ring(-3.9, 8.8, 4.2, 2.5), ring(-3.85, 8.6, 3.9, 2.2)], "gear_alloy")
    for z, x in ((-7.1, 1.4), (-7.1, -1.4), (-.7, 1.4), (-.7, -1.4)):
        m.lathe([(0, .0020), (.0014, .0020), (.0018, .0014), (.0018, .0001)], "steel", origin=q(z, 8.75 - .17 * (z + 3.9), x), axis=(0, -1, -.17), n=6)
    m.box(q(-.2, 9.3), (.0060, .0085, .0110), "gear_alloy", .0015)  # steering-lock lug
    # Arm: round at the socket, flattened beside the tyre.
    pts = [q(-6.0, 9.6, -.1), q(-5.5, 8.1, -.5), q(-4.7, 6.75, -1.9), q(-3.9, 5.5, -2.75), q(-2.2, 3.1, -2.95), q(0, 0, -2.95)]
    c = [Curve([(i, p[k]) for i, p in enumerate(pts)]) for k in range(3)]
    t = np.linspace(0, 5, 24)
    m.tube(np.stack([k(t) for k in c], 1), np.interp(t, [0, 1, 2, 4.6, 5], [.0082, .0082, .0074, .0062, .0066]), "gear_alloy", 18, squash=[(lerp(1, .70, float(smoothstep(.8, 2.6, u))), 1.0) for u in t], up=(1, 0, 0))
    side = -2.95 * 0.0254 * S
    m.lathe([(-.0052, .0001), (-.0050, .0050), (-.0040, .0068), (.0040, .0072), (.0052, .0060), (.0080, .0052)], "gear_alloy", origin=axle + v3(side, 0, 0), axis=(1, 0, 0), n=22)
    m.lathe([(-.0052, .0040), (-.0072, .0040), (-.0076, .0032), (-.0076, .0001)], "steel", origin=axle + v3(side, 0, 0), axis=(1, 0, 0), n=6)
    m.tube([axle + v3(side, 0, 0), axle + v3(.0125, 0, 0)], .0030, "steel", 12)
    m.lathe([(.0110, .0046), (.0136, .0046), (.0142, .0036), (.0142, .0001)], "steel", origin=axle, axis=(1, 0, 0), n=6)
    w = 0.0215
    rim = TAIL_R * 0.50
    t = tyre(TAIL_R, w, rim - 0.001, 3, 40, 25)
    hub = Mesh()
    hub.sharp = 32
    for s in (-1, 1):
        o = w / 2
        hub.lathe([(s * (o - 0.0020), rim + 0.0008), (s * (o - 0.0002), rim + 0.0004), (s * o, rim - 0.0008), (s * (o - 0.0022), rim - 0.0026), (s * (o - 0.0040), rim - 0.0046), (s * (o - 0.0040), 0.0085),
                   (s * (o - 0.0008), 0.0072), (s * (o + 0.0008), 0.0062), (s * (o + 0.0008), 0.0001)], "gear_alloy", axis=(1, 0, 0), n=30)
        for k in range(6):
            a = k * math.pi / 3
            hub.lathe([(o - .0040, .0016), (o - .0026, .0016), (o - .0026, .0001)], "dark", origin=(0, .0128 * math.cos(a), .0128 * math.sin(a)), axis=(s, 0, 0), n=8)
    return m, t, hub


def native_skin_bottom(z):
    return native_profile(z, 3)


# ---- propeller -----------------------------------------------------------------------------------------------------
TIP = P["diameter"] / 2
SPIN_R, SPIN_L = 28.125 * 0.0254 / 2 * S, D["spinner"]["back_z"] - D["spinner"]["tip_z"]
# Spinner meridian traced from the section on North American drawing S56 (radius over base radius against t, the fraction of
# the length from the tip); the fit follows the traced line within 0.2 % and the FlightGear mesh within 0.5 %.
S56 = (0.75639, 1.69503, -3.24883, 2.30177, -0.50417)
SPLIT = 0.716  # joint of the front and rear shells, just behind the blade axis
PLUG_R = 1.15 * 0.0254 * S  # rubber plug in the nose


def spinner_radius(z):
    """Radius at z in the thrust frame (0 = back plate, -SPIN_L = tip)."""
    t = min(max((z + SPIN_L) / SPIN_L, 0.0), 1.0)
    return SPIN_R * sum(c * t ** e for c, e in zip(S56, (.5, 1, 1.5, 2, 3)))


def spinner():
    m = Mesh()
    m.sharp = 30
    at = lambda t: (-SPIN_L * (1 - t), max(spinner_radius(-SPIN_L * (1 - t)), 0.00005))
    tp = float(np.interp(PLUG_R, [at(t)[1] for t in np.linspace(0, .03, 200)], np.linspace(0, .03, 200)))
    joint = lambda t, d: [at(t - .0009), (at(t)[0] - .0001, at(t)[1] - d), (at(t)[0] + .0001, at(t)[1] - d), at(t + .0009)]
    plug = [at(t) for t in (0, tp * .1, tp * .35, tp * .7, tp * .97)]
    m.lathe(plug + [(plug[-1][0], PLUG_R * .97), (plug[-1][0] + .0006, PLUG_R * .985)], "rubber", axis=(0, 0, 1), n=40)
    prof = [(at(tp)[0] + .0006, PLUG_R * .985)] + [at(t) for t in (tp * 1.04, tp * 1.5, tp * 2.3, tp * 3.6, .045)] + [at(t) for t in np.linspace(.065, SPLIT - .012, 15)]
    prof += joint(SPLIT, .0007) + [at(t) for t in np.linspace(SPLIT + .012, .985, 6)]
    # Trailing edge: a chamfered lip, then a dark return, so the gap to the cowl reads as a gap.
    edge = [(-.0011, spinner_radius(-.0011)), (-.0002, SPIN_R - .0001), (.0002, SPIN_R - .0008)]
    m.lathe(prof + edge, "skin_spinner", axis=(0, 0, 1), n=72)
    m.lathe([edge[-1], (-.0020, SPIN_R - .0018), (-.0040, SPIN_R - .0040), (-.0040, SPIN_R * .75)], "dark", axis=(0, 0, 1), n=72)
    return m


# Hamilton Standard K6523A-24 with cuffs, the P-51D's propeller (AN 01-60JE-2). Chord and thickness against the fraction of the
# blade outside the spinner, from photographs; the diameter and pitch stay those of the model's 26 x 12 propeller.
ROOT_R = spinner_radius(P["z"] - D["spinner"]["back_z"])
CHORD = Curve([(0, .0655), (.10, .0670), (.25, .0695), (.40, .0715), (.60, .0725), (.80, .0720), (1, .0710)])
THICK = Curve([(0, .34), (.10, .27), (.25, .185), (.40, .135), (.60, .100), (.80, .078), (1, .062)])
CUFF, TIP_BAND, CUFF_GAP = .32, .0255, .0040


def blade_section(r, s):
    """(chordwise offset, camber line, half thickness) at radius r and chord fraction s (0 = leading edge)."""
    u = (r - ROOT_R) / (TIP - ROOT_R)
    c, r0 = float(CHORD(min(max(u, 0), 1))), TIP - .028
    full = c
    if r > r0:
        c *= max(1 - ((r - r0) / (TIP - r0)) ** 2.4, 1e-4) ** (1 / 2.4)
    t = float(THICK(min(max(u, 0), 1))) * full * (c / full) ** .7
    s = np.asarray(s, float)
    half = (0.2969 * np.sqrt(s) - 0.126 * s - 0.3516 * s**2 + 0.2843 * s**3 - 0.1036 * s**4) / 0.2 * t
    return (0.5 - s) * c, 0.32 * np.sqrt(s) * (1 - s) * (1 + s) * t, half + (.00035 if u < CUFF else 0) * np.minimum(1, 8 * s * (1 - s) + .3)


def blade_axes(r):
    """Chord (towards the leading edge) and forward face of the blade along +X. The propeller turns clockwise seen from
    behind, so this blade goes down (-Y) and its leading edge sits low and forward."""
    beta = math.atan(P["pitch"] / (2 * math.pi * r))
    return v3(0, -math.cos(beta), -math.sin(beta)), v3(0, math.sin(beta), -math.cos(beta))


def blade_ring(r, samples=18):
    """Section at radius r along +X (propeller frame) with the twist of geometry.json."""
    along, face = blade_axes(r)
    s = 0.5 - 0.5 * np.cos(np.linspace(0, math.pi, samples + 1))
    x, mid, half = blade_section(r, s)
    up = np.outer(x, along) + np.outer(mid + half, face)
    lo = np.outer(x, along) + np.outer(mid - half, face)
    return np.vstack([up, lo[-2:0:-1]])[::-1] + v3(r, 0, 0)


def blade_point(r, x, side, out=.00022):
    """Point of the blade's front (side 1) or rear (-1) face at chordwise offset x from the pitch axis, `out` above it."""
    along, face = blade_axes(r)
    c = float(blade_section(r, 0)[0]) * 2
    _, mid, half = blade_section(r, min(max(.5 - x / c, .001), .999))
    return v3(r, 0, 0) + x * along + (float(mid) + side * (float(half) + out)) * face


# Strokes on a 2 x 4 grid.
GLYPHS = {"A": ["0 0 0 3 1 4 2 3 2 0", "0 2 2 2"], "D": ["0 0 0 4 1 4 2 3 2 1 1 0 0 0"], "E": ["2 0 0 0 0 4 2 4", "0 2 1.6 2"], "G": ["2 3.4 1 4 0 3 0 1 1 0 2 1 2 2 1 2"], "H": ["0 0 0 4", "2 0 2 4", "0 2 2 2"], "I": ["1 0 1 4"],
          "L": ["0 4 0 0 2 0"], "N": ["0 0 0 4 2 0 2 4"], "O": ["0 1 0 3 1 4 2 3 2 1 1 0 0 1"], "W": ["0 4 .5 0 1 2.6 1.5 0 2 4"], "-": ["0 2 2 2"], "2": ["0 3.3 1 4 2 3 0 0 2 0"], "3": ["0 4 2 4 1 2.4 2 1.2 1 0 0 .5"],
          "4": ["1.5 0 1.5 4 0 1.3 2 1.3"], "5": ["2 4 0 4 0 2.3 1.4 2.4 2 1.2 1.2 0 0 .2"], "6": ["1.8 4 .3 2.4 0 1 1 0 2 1 1 2.2 .2 1.8"], " ": []}


def stencil(m, text, r, x, side, h=.0042):
    """Line of stencilled letters reading outwards along the blade from (r, x)."""
    k, w = h / 4, .00036
    for ch in text:
        for stroke in GLYPHS[ch]:
            q = np.array([float(a) for a in stroke.split()]).reshape(-1, 2) * k
            for a, b in zip(q[:-1], q[1:]):
                d = unit(np.append(b - a, 0))[:2]
                n = np.array([-d[1], d[0]]) * w
                corners = [a - d * w * .6 - n, b + d * w * .6 - n, b + d * w * .6 + n, a - d * w * .6 + n]
                m.add([blade_point(r + c[0], x + side * c[1], side) for c in corners], [(0, 1, 2, 3)], "prop_tip")
        r += 3 * k


def plate(m, r, side, a=.0135, b=.0082):
    """Oval maker's plate without a name: gold rim, red field and a white two-blade propeller."""
    ang = np.linspace(0, 2 * math.pi, 33)[:-1]
    ring = lambda f, out: [blade_point(r + f * a * math.cos(q), -f * b * math.sin(q), side, out) for q in ang]
    m.grid([ring(1, .00005), ring(1, .00024), ring(.76, .00026)], "strap", close_u=True)
    m.cap(ring(.76, .00026), "red", blade_point(r, 0, side, .00026))
    q = np.linspace(-1, 1, 13)
    half = .0011 * np.sqrt(np.maximum(1 - q**2, 0)) * (.55 + .9 * np.abs(q)) + .0001
    m.grid([[blade_point(r + v * a * .74, -e * h, side, .00040) for v, h in zip(q, half)] for e in (-1, 1)], "white")


def blade():
    """One blade: cuff cut parallel to the spinner, dark paddle, yellow tip, stencils and maker's plate; its shank and opening."""
    m = Mesh()
    m.sharp = 40
    split, joint = TIP - TIP_BAND, ROOT_R + CUFF * (TIP - ROOT_R)
    base, zp = ROOT_R + CUFF_GAP, P["z"] - D["spinner"]["back_z"]
    r = [base, base + .004, base + .010, base + .018, base + .030] + list(np.linspace(base + .042, joint - .0002, 5)) + [joint + .0002] + list(np.linspace(joint + .012, split, 11))
    r += list(TIP - TIP_BAND * (1 - np.sin(np.linspace(0, math.pi / 2, 11)[1:])))
    rings = []
    for q in r:
        ring = blade_ring(min(q, TIP - 1e-5))
        if q < base + .04:  # the cuff's edge keeps its distance from the spinner
            gap = np.array([math.sqrt((spinner_radius(zp + z) + CUFF_GAP) ** 2 - y * y) for _, y, z in ring]) - base
            ring[:, 0] += gap * (1 - float(smoothstep(0, .034, q - base)))
        rings.append(ring)
    m.loft(rings, lambda i, j: "prop_tip" if r[i] >= split - 1e-9 else "prop", (True, True))
    for side in (1, -1):
        plate(m, ROOT_R + .43 * (TIP - ROOT_R), side)
    for k, line in enumerate(("DWG NO 6523A-24", "LOW ANGLE 23", "HIGH ANGLE 65")):
        stencil(m, line, base + .019, .0085 - k * .0068, 1)
    m.tube([v3(ROOT_R - .012, 0, 0), v3(base + .012, 0, 0)], .0128, "prop", 20, caps=(False, False))
    # Opening in the spinner (S56), draped 0.35 mm over the dome; it turns with the blade.
    rows = []
    for k in (0.0, 0.55, 0.9, 1.0):
        row = []
        for a in np.linspace(0, 2 * math.pi, 41)[:-1]:
            ca, sa = math.cos(a), math.sin(a)
            z, y = k * (.0215 if ca > 0 else .0185) * math.copysign(abs(ca) ** .92, ca), k * .0170 * math.copysign(abs(sa) ** .92, sa)
            q = spinner_radius(zp + z) + (0.00035 if k < 1 else -0.0002)
            row.append((math.sqrt(max(q * q - y * y, 1e-9)), y, z))
        rows.append(row)
    m.grid(rows, "dark", close_u=True)
    return m
