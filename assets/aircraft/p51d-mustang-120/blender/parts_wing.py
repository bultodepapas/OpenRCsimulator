"""Inner wing with its wheel well, the gear doors, guns, lights, pitot, mast and caps. Model frame, metres.

The doors are patches of the closed airframe surface. The strut door is swung back to the gear-down pose with the app's own
retraction axis and angle, so it closes flush with the skin when the leg is stowed."""
import parts_body as pb
import parts_mech as pm
import shape as sh
from p51lib import *

R = G["retraction"]
TRUNNION = v3(*R["main_trunnion"])
STOW = rot(R["main_hinge_axis_right"], R["main_stow_deg"] * RAD)
COS_D = math.cos(W["dihedral_deg"] * RAD)


def stowed(p):
    return (np.asarray(p, float) - TRUNNION) @ STOW.T + TRUNNION


def deployed(p):
    return (np.asarray(p, float) - TRUNNION) @ STOW + TRUNNION


# ---- the lower surface as a height field --------------------------------------------------------------------------------
_FR = wing_frame(1)
_FI = np.linalg.inv(_FR)


def wing_y(x, z, upper=False, thickness=half_thickness):
    """Height of the right wing's skin at the airframe position (x, z)."""
    q = apply(_FI, [(x, -0.17, z)])[0]
    for _ in range(4):
        p = apply(_FR, [wing_skin(q[0] * COS_D, q[2], upper, thickness)])[0]
        q = q + apply(_FI, [(x, p[1], z)])[0] - apply(_FI, [p])[0]
    return float(p[1])


def belly_y(x, z):
    """Height of the fuselage underside at half-breadth x (above the wing where the belly is narrower)."""
    y = sh.keel(z / S, abs(x) / S)
    return 9.0 if y is None else y * S


def under_y(x, z, thickness=half_thickness):
    """Closed underside: the lower of wing and belly with their corner eased."""
    a, b = wing_y(x, z, False, thickness), belly_y(x, z)
    if abs(a - b) > .008:
        return min(a, b)
    return -float(sh.smax(-a, -b, .008))


def under_normals(g, d=.006):
    """Exact outward normals of the closed underside at a grid of points on it."""
    flat = np.asarray(g, float).reshape(-1, 3)
    h = lambda x, z: under_y(x, z, smooth_thickness)
    n = np.array([[(h(x + d, z) - h(x - d, z)) / (2 * d), -1, (h(x, z + d) - h(x, z - d)) / (2 * d)] for x, _y, z in flat])
    return n / np.linalg.norm(n, axis=1)[:, None]


def wing_normals(side):
    """Exact normals of the wing's skin for pb.shade: the gradient of the section law, away from the round leading edge."""
    dx, dz = .008, .005

    def look(v):
        p = v * S
        n, off = np.zeros_like(p), np.full(len(p), 1.0)
        for i, (x, y, z) in enumerate(p):
            x = abs(x) * panel_x(1.0) ** -1
            span = min(x, .80)
            le, te = le_z(span) - W["le_z_root"] - root_ext(span), le_z(span) - W["le_z_root"] + chord(span)
            if (z - le) / (te - le) < .05 or z > te - dz * 1.5:
                continue
            up = y > (wing_skin(span, z, True)[1] + wing_skin(span, z, False)[1]) / 2
            f = lambda a, b: float(wing_skin(max(a, 0), b, up, smooth_thickness)[1])
            q = v3(-(f(x + dx, z) - f(x - dx, z)) / (min(x, dx) + dx), 1, -(f(x, z + dz) - f(x, z - dz)) / (2 * dz))
            n[i], off[i] = unit(q) * (side if p[i, 0] * side >= 0 else -side, 1, 1) * (1 if up else -1), abs(f(x, z) - y) / S
        return n, off
    return look


# ---- openings and doors, in plan (x outboard, z aft) of the closed right side ----------------------------------------------
WHEEL = stowed(pm.AXLE)
WR = pm.WHEEL_R + .0062
HINGE_X = .0065
SLOT_END = .4437
A, B, CC, DD = v3(.441, .0455), v3(.441, .0905), v3(.153, WHEEL[2] + WR - .001), v3(.1348, .1153)  # strut door: front and rear outboard, rear and front inboard
GAP = .0011


def front_edge(x):
    return float(np.interp(x, [DD[0], A[0], SLOT_END], [DD[1], A[1], A[1] + .002]))


def rear_edge(x):
    return float(np.interp(x, [CC[0], B[0], SLOT_END], [CC[1], B[1], B[1] - .003]))


def opening(n=16):
    """Outline of the wheel well and strut slot."""
    def dz(x):
        return math.sqrt(max(WR ** 2 - max(x - WHEEL[0], 0) ** 2, 0))
    def zf(x):
        return min(WHEEL[2] - dz(x), front_edge(x)) if x < WHEEL[0] + WR else front_edge(x)
    def zr(x):
        return max(WHEEL[2] + dz(x), rear_edge(x)) if x < WHEEL[0] + WR else rear_edge(x)
    x0, r = HINGE_X + .0022, .028
    xs = np.concatenate([np.linspace(x0 + r, WHEEL[0], 5), WHEEL[0] + WR * np.sin(np.linspace(0, math.pi / 2, n)[1:]), np.linspace(WHEEL[0] + WR, SLOT_END - .0015, 8)[1:]])
    f = [(x, zf(x)) for x in xs] + [(SLOT_END, zf(SLOT_END) + .0015)]
    b = [(SLOT_END, zr(SLOT_END) - .0015)] + [(x, zr(x)) for x in xs[::-1]]
    a = np.linspace(0, math.pi / 2, 7)
    zf0, zr0 = f[0][1], b[-1][1]
    c1 = [(x0 + r - r * math.sin(q), zr0 - r + r * math.cos(q)) for q in a[1:]]
    c0 = [(x0 + r - r * math.cos(q), zf0 + r - r * math.sin(q)) for q in a[:-1]]
    return np.array(f + b + c1 + c0)


def well_cutter(side):
    o = opening()
    # Up to just under the well's roof, so no rib or fuselage edge shows below it.
    return pb.prism([[(side * x / S, y(x, z) / S, z / S) for x, z in o] for y in (lambda x, z: -.30, lambda x, z: wing_y(max(x, .02), z, True) - .0058)])


def plate(rows, thick, outer, inner, flange=.0):
    """Closed door from a grid of points on the skin: outside face, an inner face offset by the thickness, and the rim."""
    g = np.asarray(rows, float)
    du, dv = np.gradient(g, axis=0), np.gradient(g, axis=1)
    n = np.cross(du, dv)
    n /= np.linalg.norm(n, axis=2)[:, :, None]
    n = np.where(n[:, :, 1:2] < 0, -n, n)  # towards the inside of the wing
    i = g + n * thick
    if flange:
        i[1:-1, 1:-1] -= n[1:-1, 1:-1] * thick * .55
        for k in (1, -2):
            i[k, 1:-1] = lerp(i[k, 1:-1], i[0 if k == 1 else -1, 1:-1], .35)
            i[1:-1, k] = lerp(i[1:-1, k], i[1:-1, 0 if k == 1 else -1], .35)
    m = Mesh()
    m.sharp = 30
    m.grid(g, outer)
    m.grid(i, inner)
    for p, q in ((g[0], i[0]), (g[-1], i[-1]), (g[:, 0], i[:, 0]), (g[:, -1], i[:, -1])):
        m.grid([p, q], outer)
    return m, g, i


def strut_door():
    """Door on the main leg, drawn deployed: the outer half of the wheel and the leg."""
    a, b, c, d = (np.asarray(q) for q in (A + v3(-GAP, GAP), B + v3(-GAP, -GAP), CC + v3(GAP, -GAP * 2), DD + v3(GAP, GAP)))
    rows = []
    for u in np.linspace(0, 1, 13):
        p, q = lerp(a, d, u), lerp(b, c, u)
        reach = WR ** 2 - (q[0] - WHEEL[0]) ** 2  # the rear edge follows the wheel's opening where that bulges past the straight line
        q = v3(q[0], max(q[1], WHEEL[2] + math.sqrt(max(reach, 0)) - GAP) if reach > 0 else q[1])
        rows.append([(lerp(p[0], q[0], v), 0, lerp(p[1], q[1], v)) for v in np.linspace(0, 1, 9)])
    rows = np.array(rows)
    for r in rows:
        for p in r:
            p[1] = under_y(p[0], p[2]) - .0004
    m, _g, inner = plate(rows, .0022, "skin_plain", "chromate", .003)
    m.exact = deployed(rows).reshape(-1, 3), under_normals(rows) @ STOW
    for k in (3, 6, 9):  # pressed stiffeners across the inner face
        m.tube(inner[k, 1:-1] + v3(0, .0014, 0), .0017, "chromate", 6)
    m.v, inner = deployed(m.v).tolist(), deployed(inner)
    top, _foot, axis, length = pm.leg_axis()
    # Links from the two lugs of the leg to brackets that lie flat on the door.
    k = inner.shape[1]
    flat = inner.reshape(-1, 3)
    for f in (.17, .47):
        at = top + axis * length * f
        i, j = divmod(int(np.argmin(np.linalg.norm((flat - at) * [.2, 1, 1], axis=1))), k)
        i, j = min(max(i, 1), len(inner) - 2), min(max(j, 1), k - 2)
        a = unit(inner[i + 1, j] - inner[i - 1, j])
        n = unit(np.cross(a, inner[i, j + 1] - inner[i, j - 1]))
        n = n if np.dot(n, at - inner[i, j]) > 0 else -n
        q = inner[i, j] + n * .0032
        m.box(q, (.0050, .018, .014), "gear_alloy", .0008, np.column_stack([n, a, np.cross(n, a)]))
        for s in (-.006, .006):
            m.tube([at + v3(G["strut_radius"] * .7, s, 0), q + n * .001 + a * s * .7], [.0034, .0026], "gear_alloy", 10)
    return m


def inner_door():
    """Inboard door over the inner half of the wheel, hinged at the keel, drawn closed."""
    zf, zr = WHEEL[2] - WR + .0012, WHEEL[2] + WR - .0012
    rows = []
    # The corner where the wheel circle meets the strut door's front edge gets a row of its own.
    zs = np.linspace(zf, DD[1], 400)
    over = WHEEL[0] + np.sqrt(np.maximum(WR ** 2 - (zs - WHEEL[2]) ** 2, 0)) - (A[0] - (zs - A[1]) / (DD[1] - A[1]) * (A[0] - DD[0]))
    corner = zs[int(np.argmax(over > 0))]
    even = np.linspace(zf + .020, zr - .020, 14)
    even[int(np.argmin(np.abs(even - corner)))] = corner
    even[int(np.argmin(np.abs(even - DD[1])))] = DD[1]
    for z in np.concatenate([[zf, zf + .003, zf + .010], even, [zr - .010, zr - .003, zr]]):
        circle = WHEEL[0] + math.sqrt(max(WR ** 2 - (z - WHEEL[2]) ** 2, 0))
        if z < DD[1]:
            x1 = min(circle, A[0] - (z - A[1]) / (DD[1] - A[1]) * (A[0] - DD[0]))
        else:
            x1 = float(np.interp(z, [DD[1], CC[1]], [DD[0], CC[0]]))
        d = min(z - zf, zr - z)
        r = .028
        x0 = HINGE_X + .0030 + (r - math.sqrt(max(r * r - (r - d) ** 2, 0)) if d < r else 0)
        rows.append([(x, under_y(x, z) - .0004, z) for x in np.linspace(x0, max(x1 - GAP * 1.5, x0 + .004), 23)])
    m, g, i = plate(rows, .0022, "skin_plain", "chromate", .003)
    m.exact = np.array(g).reshape(-1, 3), under_normals(g)
    for k in (6, 12):
        m.tube(i[k, 1:-1] + v3(0, .0014, 0), .0017, "chromate", 6)
        m.box(g[k, 0] + v3(-.0010, .0040, 0), (.0060, .0050, .010), "gear_alloy", .0008)
    return m


def inner_hinge():
    return v3(HINGE_X, under_y(HINGE_X, WHEEL[2]), WHEEL[2])


def well():
    """Lining of the well: walls up to the upper skin, ribs, a stiffened roof and the uplock."""
    o = opening()
    m = Mesh()
    m.sharp = 30
    roof = np.array([wing_y(max(x, .02), z, True) - .0065 for x, z in o])
    low = np.array([under_y(x, z) + .0012 for x, z in o])
    grow = lambda y: np.column_stack([o[:, 0], y, o[:, 1]])
    m.grid([grow(low), grow(roof)], "chromate", close_u=True)
    # Roof as strips across the outline (front and rear points pair up by x).
    x0, x1 = o[:, 0].min(), o[:, 0].max()
    c = len(o)
    up = np.argmax(o[:, 0])
    f = o[: up + 1][np.argsort(o[: up + 1, 0])]
    b = o[up + 1:][np.argsort(o[up + 1:, 0])]
    rows = []
    for x in np.linspace(x0 + .0005, x1 - .0005, 34):
        z0, z1 = np.interp(x, f[:, 0], f[:, 1]), np.interp(x, b[:, 0], b[:, 1])
        if x < x0 + .028:
            q = math.sqrt(max(.028 ** 2 - (x0 + .028 - x) ** 2, 0))
            z0, z1 = WHEEL[2] - WR + .028 - q, WHEEL[2] + WR - .028 + q
        rows.append([(x, wing_y(max(x, .02), z, True) - .0065, z) for z in np.linspace(z0 - .001, z1 + .001, 9)])
    m.grid(rows, "chromate")
    for x in (.055, .105, .150, .195):
        k = int(np.argmin(np.abs(np.array([r[0][0] for r in rows]) - x)))
        m.tube(np.array(rows[k]) - [0, .0022, 0], .0030, "chromate", 6)
    for q in (2, 5):
        m.tube(np.array([r[q] for r in rows[4:22]]) - [0, .0015, 0], .0024, "chromate", 6)
    # Hydraulic lines and the uplock hook.
    for q, s in ((3, .0014), (3.25, .0011)):
        i = int(q)
        m.tube(np.array([lerp(np.array(r[i]), np.array(r[i + 1]), q - i) for r in rows[6:30]]) - [0, .0070, 0], s, "steel", 6)
    y = roof.min()
    m.box((WHEEL[0], y - .004, WHEEL[2] + .02), (.014, .012, .020), "gear_dark", .002)
    m.tube([v3(*TRUNNION) + v3(0, 0, -.015), v3(*TRUNNION) + v3(0, 0, .022)], .0070, "gear_alloy", 16)
    return m


# ---- inner wing panels --------------------------------------------------------------------------------------------------------
def spans(a, b, step):
    knots = [r[0] for r in W["root_extension"] if a + .003 < r[0] < b - .003]
    n = int(round((b - a) / step))
    s = sorted(set([a, b] + knots + [q for q in np.linspace(a, b, n + 1) if all(abs(q - k) > step * .45 for k in knots)]))
    return s


def panel(stations, x1=None):
    m = Mesh()
    m.sharp = 40
    rings = [wing_ring(x, 1.0 if x1 is None else x1(x), 30) for x in stations]
    if stations[0] == 0.0:  # the two tilted halves meet on the plane of symmetry
        rings[0][:, 0] = rings[0][:, 1] * math.tan(W["dihedral_deg"] * RAD)
    m.loft(rings, "skin_wing")
    return m


def wing_panels(side):
    """wing_*_root and wing_*_ahead_of_flap with the wheel well cut out of their lower skin."""
    f = wing_frame(side)
    name = "right" if side > 0 else "left"
    g, h = W["hinge_gap"] / 2, 1 - W["flap_chord_fraction"]
    parts = {"root": panel(spans(0.0, W["flap_inner"], .05)),
             "ahead_of_flap": panel(spans(W["flap_inner"], W["flap_outer"], .07), lambda x: h - g / chord(x))}
    for key, mesh in parts.items():
        mesh = mesh if side > 0 else mirror_frame(mesh)
        ob = emit(f"wing_{name}_{key}", mesh, f)
        pb.carve(ob, well_cutter(side))
        pb.shade(ob, wing_normals(side))


def mirror_frame(mesh):
    """The two dihedral frames mirror each other about x = 0, so a right-hand part mirrors in its own frame."""
    return mesh.mirrored()


# ---- tail-wheel doors ---------------------------------------------------------------------------------------------------------
TAIL_HX, TAIL_Z = .0295, (4.475 * S, 5.265 * S)


def tail_hinge():
    z = sum(TAIL_Z) / 2
    return v3(TAIL_HX, belly_y(TAIL_HX, z), z)


def tail_door():
    rows = []
    for z in np.linspace(*TAIL_Z, 12):
        rows.append([(x, belly_y(x, z) - .0003, z) for x in np.linspace(.0006, TAIL_HX - .0004, 7)])
    m, _g, _i = plate(rows, .0014, "skin_plain", "chromate", .003)
    return m


# ---- guns, lights, pitot, mast, caps ---------------------------------------------------------------------------------------------
def le_point(x):
    return apply(_FR, [wing_skin(x, le_z(x) - W["le_z_root"] - root_ext(x), True)])[0]


def gun(i):
    """Blast-tube fairing in the leading edge with the barrel inside; the inboard gun's barrel stands furthest forward."""
    gp = D["details"]["gun_ports"]
    m = Mesh()
    m.sharp = 35
    r = gp["bore_radius"]
    p = gp["protrusion"][i]
    m.lathe([(.030, r * 1.02), (.012, r * 1.42), (.002, r * 1.36), (-.0045, r * 1.26), (-.0062, r * 1.18), (-.0066, r * 1.08), (-.0058, r * .99), (.012, r * .97)], "skin_plain", axis=(0, 0, 1), n=24)
    m.lathe([(.012, r * .97), (.0121, .0001)], "dark", axis=(0, 0, 1), n=24)
    b = r * .56
    e = -p - .004
    m.lathe([(.012, b), (e + .010, b), (e + .009, b * 1.22), (e + .001, b * 1.22), (e, b * 1.10), (e, b * .66), (e + .010, b * .60), (e + .0101, .0001)], lambda k: "dark" if k > 5 else "gear_dark", axis=(0, 0, 1), n=16)
    return m


NAV_IN = .0035  # lens centre inboard of the tip


def nav_light(side):
    """Teardrop lens standing out of the tip's edge (AN 01-60JE-2 figure 50, item 19); the origin is the lens centre."""
    r = D["details"]["nav_lights"]["radius"]
    m = Mesh()
    m.sharp = 50
    k = [(-1.0, .02), (-.90, .40), (-.70, .68), (-.40, .90), (-.05, 1.0), (.4, .95), (.95, .72), (1.5, .42), (1.95, .18), (2.15, .02)]
    m.lathe([(a * r * .92, q * r * .56) for a, q in k], "green_lens" if side > 0 else "red_lens", axis=(0, 0, 1), n=18)
    return m


def tip_edge():
    """Outermost point of the right wing tip a little ahead of mid chord, where the lens is half sunk in the edge."""
    x = W["span"] / 2 - NAV_IN
    return apply(_FR, [(panel_x(x), .001, le_z(x) - W["le_z_root"] + .42 * chord(x))])[0]


def fuel_cap():
    fc = D["details"]["fuel_caps"]
    r = fc["radius"] * .8
    m = Mesh()
    m.sharp = 30
    m.lathe([(-.003, r), (.0004, r), (.0007, r * .97), (.0007, r * .90), (.0001, r * .88), (.0001, r * .84), (.0008, r * .82), (.0010, r * .5), (.0010, .0001)], lambda k: "skin_plain" if k < 3 else ("dark" if k < 5 else "steel"), axis=(0, 1, 0), n=32)
    m.box((0, .0012, 0), (r * 1.1, .0010, .0030), "dark", .0003)
    return m


def cap_frame(side):
    """The filler cap lies in the upper skin."""
    fc = D["details"]["fuel_caps"]
    x, z = fc["x"], le_z(fc["x"]) + fc["chord_fraction"] * chord(fc["x"])
    e = .004
    p = v3(x, wing_y(x, z, True), z)
    n = unit(np.cross(v3(0, wing_y(x, z + e, True) - wing_y(x, z - e, True), 2 * e), v3(2 * e, wing_y(x + e, z, True) - wing_y(x - e, z, True), 0)))
    a = unit(np.cross(n, (0, 0, 1)))
    b = np.column_stack([a, n, np.cross(a, n)])
    if side < 0:
        n = n * [-1, 1, 1]
        p = p * [-1, 1, 1]
        a = unit(np.cross(n, (0, 0, 1)))
        b = np.column_stack([a, n, np.cross(a, n)])
    return frame(p, b)


def pitot():
    """L-shaped head under the right wing: a streamlined mast and the heated tube."""
    pi = D["details"]["pitot"]
    x = pi["x"]
    z = le_z(x) + pi["chord_fraction"] * chord(x)
    y = wing_y(x, z)
    r = pi["radius"]
    foot = v3(x, y - pi["drop"], z)
    mast, tube = Mesh(), Mesh()
    mast.sharp = tube.sharp = 40
    mast.tube([v3(x, y + .004, z + .004), v3(x, y - .004, z + .003), foot + v3(0, .010, .0015), foot], [r * 2.0, r * 1.5, r * 1.15, r * 1.0], "steel", 16, squash=(.55, 1.7), up=(1, 0, 0))
    q = pi["length"]
    tube.lathe([(.016, .0001), (.014, r * .5), (.004, r * .95), (-.010, r * 1.0), (-q * .62, r * .95), (-q * .66, r * .70), (-q * .98, r * .62), (-q, r * .55), (-q, r * .32), (-q + .008, r * .30), (-q + .0081, .0001)], lambda k: "dark" if k > 7 else "steel", origin=foot, axis=(0, 0, 1), n=16)
    return mast, tube


MAST_Z = 3.99


def mast():
    """AN/ARC-3 blade mast on the spine (AN 01-60JE-2 general arrangement)."""
    m = Mesh()
    m.sharp = 40
    y0, h = sh.params(MAST_Z)[0], .530
    rows = []
    for t in np.concatenate([[-.03, 0, .02], np.linspace(.08, .96, 8), [.985, 1.0]]):
        c = float(np.interp(t, [0, .04, 1], [.150, .120, .066])) * (1 if t < .97 else (.86 if t < .99 else .5))
        k = c * float(np.interp(t, [0, .04, 1], [.30, .20, .20]))
        a = np.arange(16) * 2 * math.pi / 16
        z = MAST_Z + .045 * t + c * (.5 * np.cos(a) + .12 * (np.cos(a) ** 2 - .5) * 0)
        rows.append(np.column_stack([k * .5 * np.sin(a) * (1 - .35 * np.cos(a)), np.full(16, y0 + h * t), z]))
    m.loft(rows, "black")
    m.box((0, y0 + .002, MAST_Z), (.070, .010, .190), "skin_plain", .003)
    return m


LAMP_PIN = v3(0, .0163, .0120)  # the hinge from the lamp's centre, lowered; p51d_model.gd LAMP_HINGE


def landing_lamp(radius):
    """Sealed-beam lamp that swings down from the rear edge of the left strut slot; origin at its centre, the beam along -Z."""
    m = Mesh()
    m.sharp = 35
    r = radius
    m.lathe([(-.0030, r * .90), (-.0036, r * .60), (-.0040, .0001)], "lamp_glass", axis=(0, 0, 1), n=24)
    m.lathe([(-.0030, r * .90), (-.0036, r * .94), (-.0034, r * 1.04), (.0010, r * 1.06), (.0050, r * .92), (.0095, r * .55), (.0105, r * .20), (.0105, .0001)], "gear_alloy", axis=(0, 0, 1), n=24)
    m.box((0, 0, .0125), (.008, .012, .008), "gear_alloy", .001)
    for s in (-1, 1):
        m.tube([LAMP_PIN + v3(s * .0060, 0, 0), LAMP_PIN + v3(s * .0060, -.0080, .0010), v3(s * .0040, .002, .0110)], .0018, "gear_alloy", 8)
    m.tube([LAMP_PIN - v3(.0100, 0, 0), LAMP_PIN + v3(.0100, 0, 0)], .0022, "steel", 10)
    return m


def tail_light():
    m = Mesh()
    r = .008
    m.lathe([(-1.6 * r, .55 * r), (-.6 * r, .62 * r), (0, .60 * r), (.45 * r, .48 * r), (.80 * r, .25 * r), (.95 * r, .0001)], lambda k: "steel" if k < 1 else "tail_lens", axis=(0, 0, 1), n=14)
    return m


def skin(ob, mesh, ms, origin=np.zeros(3)):
    """Applies a door's exact outside normals."""
    p, n = mesh.exact
    pb.shade(ob, pb.nearest((p - origin) * ms / S, n * ms), tol=.0002)


def build():
    for side in (1, -1):
        name = "right" if side > 0 else "left"
        flip = (lambda m: m) if side > 0 else (lambda m: m.mirrored())
        ms = v3(side, 1, 1)
        wing_panels(side)
        f = wing_frame(side)
        w = flip(well())
        w.v = apply(np.linalg.inv(f), w.v).tolist()
        orient_in(emit(f"wheel_well_{name}", w, f, closed=False), f, inner_axis(side))
        door = strut_door()
        skin(emit(f"gear_door_{name}", flip(door)), door, ms)
        for node, mesh, hinge in ((f"well_door_{name}", inner_door(), inner_hinge()), (f"tail_door_{name}", tail_door(), tail_hinge())):
            q = flip(mesh)
            q.v = (np.asarray(q.v) - hinge * ms).tolist()
            ob = emit(node, q, frame(hinge * ms))
            if hasattr(mesh, "exact"):
                skin(ob, mesh, ms, hinge)
        for i in range(3):
            emit(f"gun_port_{name}_{i}", gun(i), frame(le_point(D["details"]["gun_ports"]["x"][i]) * ms))
        emit(f"nav_light_{name}", nav_light(side), frame(tip_edge() * ms))
        emit(f"fuel_cap_{name}", fuel_cap(), cap_frame(side))
    a, b = pitot()
    emit("pitot_mast", a)
    emit("pitot_tube", b)
    pb.put("antenna_mast", mast())
    emit("landing_lamp_left", landing_lamp(.0125), frame((-.342, -.1793, .125)))
    emit("tail_light", tail_light(), frame((0, .0195, 1.7807)))


def inner_axis(side):
    c = v3(side * WHEEL[0], -.165, WHEEL[2])
    return c


def orient_in(ob, f, centre):
    """Lining faces look towards the middle of the well (their own frame)."""
    c = apply(np.linalg.inv(f), [centre])[0]
    slots = [s.name for s in ob.data.materials]

    def outward(p):
        q = apply(f, [p])[0]
        near = v3(min(abs(q[0]), .42) * (1 if centre[0] > 0 else -1), -.175, lerp(TRUNNION[2], WHEEL[2], min(1, (TRUNNION[0] - min(abs(q[0]), .42)) / .25)))
        return apply(np.linalg.inv(f), [near])[0] - p
    return orient(ob, outward)
