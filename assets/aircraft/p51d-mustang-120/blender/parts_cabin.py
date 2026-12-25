"""Windscreen, bubble hood, cockpit and pilot. Full-size metres."""
from functools import lru_cache

from parts_body import *

P0, P1 = v3(.205, .572, .680), sh.hood_point(0.0, 20.2 * sh.IN, .1665)  # lower and upper outboard corners of the armour glass


# ---- windscreen -----------------------------------------------------------------------------------------------------------
def _bulge(n):
    """Outward offset of the bow's side from its chord, by chord fraction (upper glass corner -> split line)."""
    c = sh.bow_curve(400)
    c = c[np.argmax(c[:, 0] >= .1665):]
    d = c[-1] - c[0]
    e = unit(d)
    nrm = v3(-e[1], e[0]) if e[0] * 1 > 0 else v3(e[1], -e[0])
    if nrm[0] < 0:
        nrm = -nrm
    t = (c - c[0]) @ e / np.linalg.norm(d)
    return np.interp(np.linspace(0, 1, n), t, (c - c[0]) @ nrm / np.linalg.norm(d))


def side_point(v, t, sgn=1, out=0.0):
    """Side of the windscreen: v along the post (0 = front corner, 1 = bow), t from the post down to the sill."""
    a = lerp(P0, P1, v)
    q = lerp(sh.SKIRT_FRONT[0], sh.BOW_Z, v ** .9)
    b = v3(float(sh.half(q, sh.edge_y(q))), sh.edge_y(q), q)
    e = b - a
    ln = np.linalg.norm(e)
    nrm = unit(np.cross(e, np.array([0, .53, .85])))
    nrm = nrm if nrm[0] > 0 else -nrm
    g = np.interp(np.atleast_1d(t), np.linspace(0, 1, 60), _BULGE)
    p = a + np.outer(np.atleast_1d(t), e) + np.outer(g * ln * lerp(.55, 1.0, v) + out, nrm)
    return p * [sgn, 1, 1]


_BULGE = _bulge(60)


def slab(m, outer, inner, mat, mat_in=None):
    """Closed plate between two grids of the same size."""
    o, i = np.asarray(outer), np.asarray(inner)
    m.grid(o, mat)
    m.grid(i, mat_in or mat)
    for a, b in ((o[0], i[0]), (o[-1], i[-1]), (o[:, 0], i[:, 0]), (o[:, -1], i[:, -1])):
        m.grid([a, b], mat)


# Lower edge of the side pane in side view: a D whose front corner is rounded and whose sill runs just above the fuselage
# (walkaround photographs, AN 01-60-3 side view).
PANE_Z = .703
_PANE = Curve([(PANE_Z, .566), (.7045, .552), (.709, .535), (.718, .514), (.735, .489), (.765, .461), (.81, .437), (.87, .419), (.95, .405), (1.05, .396), (1.16, .392)])
V0 = (PANE_Z - P0[2]) / (P1[2] - P0[2])


@lru_cache(maxsize=None)
def glass_low(v):
    """Chord fraction at which the side pane meets its metal sill."""
    t = np.linspace(0, 1, 900)
    p = side_point(v, t)
    return float(t[np.argmax(p[:, 1] <= _PANE(p[:, 2]))])


def smooth_line(p, sigma, mirror):
    """Gaussian smoothing of an evenly spaced line; it continues as its mirror image across x = 0, or straight on."""
    ds = np.linalg.norm(np.diff(p, axis=0), axis=1).mean()
    n = int(4 * sigma / ds)
    g = np.exp(-.5 * (np.arange(-n, n + 1) * ds / sigma) ** 2)
    a = p[n:0:-1] * [-1, 1, 1] if mirror else 2 * p[0] - p[n:0:-1]
    q = np.vstack([a, p, 2 * p[-1] - p[-2:-n - 2:-1]])
    return np.column_stack([np.convolve(q[:, k], g / g.sum(), "valid") for k in range(3)])


def skirt_sheet(pane2, n=41, m=10):
    """Right half of the windscreen's metal base, one fair sheet from the cowl deck and the fuselage side up to the glass.

    It leaves the fuselage along the skin and arrives along the glass, so it reads as part of the airframe."""
    # Lower edge on the fuselage: across the deck, round the corner of the anti-glare panel, back to the bow.
    side = lambda z: math.atan2(float(sh.half(z, sh.edge_y(z))), sh.edge_y(z) - sh.axis_y(z))
    z0 = .600
    a = [(z0, th) for th in np.linspace(0, side(z0), 120)] + [(z, side(z)) for z in np.linspace(z0, sh.BOW_Z, 160)[1:]]
    a = resample(np.array([(0, .5 * th, z) for z, th in a]), 400)
    a = smooth_line(a, .035, False)
    a[:, 1] -= a[0, 1]
    low = []
    for _, th, z in a:
        z = min(z, sh.BOW_Z)
        r = sh._ring(round(z, 5))
        low.append((np.interp(th * 2, sh.TH, r[:, 0]), np.interp(th * 2, sh.TH, r[:, 1]), z))
    low = np.array(low)
    # Upper edge on the glass.
    vs = V0 + (1 - V0) * np.linspace(0, 1, 160) ** 1.8
    up = np.vstack([[pane2(x, .030, 0) for x in np.linspace(0, .97, 40)], [side_point(v, glass_low(float(v)))[0] for v in vs]])
    up = smooth_line(resample(up, 400), .010, True)
    slope = unit(P1 * [0, 1, 1] - P0 * [0, 1, 1])
    lean = []
    for q in up:
        v = np.clip((q[2] - P0[2]) / (P1[2] - P0[2]), 0, 1)  # near enough: only the direction of the pane's rulings
        e = unit(lerp(P0, P1, v) - side_point(v, 1.0)[0])
        lean.append(lerp(slope, e, float(smoothstep(.150, .235, q[0]))))
    lean = np.array([unit(q) for q in smooth_line(np.array(lean), .03 * 400 * np.linalg.norm(np.diff(lean, axis=0), axis=1).mean() + 1e-3, False)])
    knot = lambda p, f: np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    sl, su = knot(low, 0), knot(up, 0)
    cl, cu = sl[np.argmin(np.abs(low[:, 2] - .640))], su[np.argmin(np.linalg.norm(up - P0, axis=1))]
    t = np.linspace(0, 1, n)
    along = lambda s, c, p: np.column_stack([np.interp(Curve([(0, 0), (.38, c), (1, s[-1])])(t), s, p[:, k]) for k in range(3)])
    L, U, E = along(sl, cl, low), along(su, cu, up), along(su, cu, lean)
    N = sh.normals(L)[0]
    q = np.linspace(0, 1, m)[:, None]
    rows, inner = [], []
    for l, u, e, nl in zip(L, U, E, N):
        d = u - l
        k = np.linalg.norm(d)
        a_ = unit(d - nl * np.dot(d, nl)) * k
        b_ = e * k
        p = (2 * q**3 - 3 * q**2 + 1) * l + (q**3 - 2 * q**2 + q) * a_ + (3 * q**2 - 2 * q**3) * u + (q**3 - q**2) * b_
        rows.append(p)
    return np.array(rows)


def offset(g, d):
    """Grid moved along its own normals (outwards from the centreline)."""
    n = np.cross(np.gradient(g, axis=0), np.gradient(g, axis=1))
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-12)
    c = g - [0, .1, 0] - g * [0, 0, 1]
    n = np.where((n * c).sum(2, keepdims=True) < 0, -n, n)
    return g + n * np.reshape(d, (1, -1, 1) if np.ndim(d) else (1, 1, 1))


def windscreen():
    glass, frame_ = Mesh(), Mesh()
    glass.sharp, frame_.sharp = 60, 35
    # Armour glass: a flat pane.
    pane = lambda u, w, out: lerp(P0, P1, w) * [u, 1, 1] + out * unit(np.cross(P1 - P0, (1, 0, 0))) * -1
    up = 1 if np.cross(P1 - P0, (1, 0, 0))[1] < 0 else -1
    pane2 = lambda u, w, out: pane(u, w, out * up)
    glass.grid([[pane2(u * (.985 if w < .05 else 1), w, 0) for u in np.linspace(-1, 1, 5)] for w in (.024, .06, .3, .55, .8, 1)], "glass")
    vs = V0 + (1 - V0) * np.linspace(0, 1, 26) ** 1.7
    for s in (1, -1):
        glass.grid([side_point(v, np.linspace(.0, min(1, glass_low(float(v)) + .035), 15), s) for v in vs], "glass")
        vv = np.linspace(.035, 1, 26)
        # Post between the armour glass and the side pane, and the bow.
        w = lambda v: .024 / max(np.linalg.norm(side_point(v, 1)[0] - lerp(P0, P1, v)), .05)
        post = [[pane2(s * (1 - .034 / lerp(P0, P1, v)[0]), v, .007), pane2(s * .97, v, .008), side_point(v, 0, s, .006)[0], side_point(v, w(v) * .5, s, .006)[0], side_point(v, w(v), s, .005)[0]] for v in vv]
        inn = [[pane2(s * (1 - .034 / lerp(P0, P1, v)[0]), v, -.010), pane2(s * .97, v, -.018), side_point(v, 0, s, -.018)[0], side_point(v, w(v) * .5, s, -.016)[0], side_point(v, w(v), s, -.010)[0]] for v in vv]
        slab(frame_, post, inn, "black")
        t = np.linspace(0, 1, 26)
        slab(frame_, [side_point(v, t, s, .006) for v in (.945, .96, .99, 1.0)], [side_point(v, t, s, -.014) for v in (.945, .96, .99, 1.0)], "black")
    # Crown of the bow above the armour glass, and the sill strip along its lower edge.
    c = sh.bow_curve(300)
    c = c[c[:, 0] <= .1665]
    arc = np.vstack([(c * [-1, 1])[::-1], c[1:]])[:: max(1, len(c) // 9)]
    arc = np.vstack([[-.1665, 20.2 * sh.IN], arc[1:-1], [.1665, 20.2 * sh.IN]])
    top_ = np.array([sh.hood_point(0.0, h + .004, x) for x, h in arc])
    edge = lambda q: np.array([pane2(x / .1665, q, .007) for x in arc[:, 0]])
    for off, sgn in ((0, 1),):
        slab(frame_, [edge(.90), edge(.93), edge(.965), top_], [edge(.90) - [0, .016, 0], edge(.93) - [0, .018, 0], edge(.965) - [0, .018, 0], top_ - [0, .018, 0]], "black")
    # Metal base in the anti-glare paint, its inner face and the rolled edge under the glass.
    g = skirt_sheet(pane2)
    out = offset(g, .0016)
    lap, back = offset(g, -.004), offset(g, -.007)
    sheet = np.concatenate([lap[:, :1], out, back[:, -1:]], axis=1)
    base = Mesh()
    base.sharp = 35
    base.grid(np.concatenate([(sheet * [-1, 1, 1])[:0:-1], sheet]), "skin_glare")
    k = int(np.argmax(g[:, 0, 2] > .72))
    for s in (1, -1):
        frame_.grid(offset(g, -.009)[k:] * [s, 1, 1], "interior")
    return glass, frame_, base


# ---- hood -------------------------------------------------------------------------------------------------------------------
def hood_row(s, h0, h1, n, out=0.0):
    """Half row of the hood from height h1 (upper) down to h0, offset outwards."""
    e = (np.linspace(0, 1, n) * math.pi / 2)
    hh = sh.crown(s)
    a0, a1 = math.asin(min(h0 / hh, 1)), math.asin(min(h1 / hh, 1))
    h = hh * np.sin(np.linspace(a1, a0, n))
    x = sh.hood_half(s, h)
    if abs(h1 - hh) < 1e-9:
        x[0] = 0
    p = sh.hood_point(s, h, x)
    if out:
        c = sh.hood_point(s, np.full(n, h0 * .5), np.zeros(n))
        d = p - c
        p = p + out * d / np.maximum(np.linalg.norm(d, axis=1), 1e-6)[:, None]
    return p


def hood_surf(s, phi, out=0.0, direction=False):
    """Points of the hood's shell at distances s and angles phi (0 = split line, 90 degrees = crown), moved out along the normal;
    or the normals themselves."""
    s, phi, out = [np.array(q, float) for q in np.broadcast_arrays(s, phi, out)]

    def at(si, a):
        x = float(sh.hood_half(si, sh.crown(si) * math.sin(a)))
        return sh.hood_point(si, sh.crown(si) * math.sin(a), 0.0 if abs(a - math.pi / 2) < 1e-9 else math.copysign(x, math.cos(a)))
    res = np.zeros(s.shape + (3,))
    for i in np.ndindex(s.shape):
        si, a = float(s[i]), float(phi[i])
        p = at(si, a)
        if out[i] or direction:
            s0, s1 = max(si - .004, 0), min(si + .004, sh.END_S - 1e-4)
            n = np.cross(at(s1, a) - at(s0, a), at(si, min(a + .01, math.pi - .01)) - at(si, max(a - .01, 0)))
            n = n / max(np.linalg.norm(n), 1e-12)
            n = -n if n @ v3(math.cos(a), math.sin(a), .0) < 0 else n
            if abs(a - math.pi / 2) < 1e-9:
                n = unit(n * [0, 1, 1])
            p = n if direction else p + n * out[i]
        res[i] = p
    return res


def both(p, n):
    """Points and normals of a half and its mirror image, as flat lists."""
    p, n = p.reshape(-1, 3), n.reshape(-1, 3)
    return np.vstack([p, p * [-1, 1, 1]]), np.vstack([n, n * [-1, 1, 1]])


def glass_angle(s):
    return math.asin(min(1.0, sh.skirt(s) / sh.crown(s)))


def skirt_rays(ss, n):
    """Lines across the metal skirt from the split line up to the glass line, as (s, phi) grids. They fan round the tail, where
    the skirt closes behind the glass."""
    sg, pg = [], []
    for sb in ss:
        se = sb - (sh.END_S - sh.GLASS_S) * float(sh.smoother(40 * sh.IN, sh.END_S, sb))
        q = np.linspace(0, 1, n)
        s = lerp(sb, se, q)
        flat = glass_angle(se) * q
        x0, x1 = sh.hood_base(round(float(sb), 6)), float(sh.hood_half(se, sh.skirt(se)))
        grid = np.linspace(0, math.pi / 2, 400)
        plan = []
        for si, x in zip(s, lerp(x0, x1, q)):
            xs = np.minimum.accumulate(sh.hood_half(si, sh.crown(si) * np.sin(grid)))
            plan.append(float(np.interp(-x, -xs, grid)))
        plan[0] = 0.0
        k = float(smoothstep(46 * sh.IN, 60 * sh.IN, sb))
        sg.append(s)
        pg.append(lerp(flat, np.array(plan), k))
    pg[-1][1:] = math.pi / 2
    return np.array(sg), np.array(pg)


def full(row):
    return np.vstack([(row * [-1, 1, 1])[::-1], row[1:]])


def hood():
    glass, frame_ = Mesh(), Mesh()
    glass.sharp, frame_.sharp = 60, 35
    q = np.linspace(0, 1, 40)
    ss = .004 + (sh.GLASS_S - .0045) * (1 - (1 - q) ** 1.45)
    lap = lambda s: max(glass_angle(s) - .010 / max(sh.crown(s) * math.cos(min(glass_angle(s), 1.3)), .02), 0)
    angles = np.array([np.linspace(math.pi / 2, lap(s), 21) for s in ss])
    g = hood_surf(ss[:, None], angles)
    glass.grid(np.concatenate([(g * [-1, 1, 1])[:, :0:-1], g], axis=1), "glass")
    glass.exact = both(g, hood_surf(ss[:, None], angles, 0, True))
    # Metal skirt, closing in a collar behind the glass.
    sb = sh.END_S * (1 - (1 - np.linspace(0, 1, 44)) ** 1.5)
    sb[-1] = sh.END_S - 1e-4
    a, b = skirt_rays(sb, 9)
    lift = np.array([.0022] * 8 + [.0030])
    o, i = hood_surf(a, b, lift), hood_surf(a, b, -.004)
    low = hood_surf(a[:, -1:], b[:, -1:], -.007)
    frame_.exact = both(o[:-2], hood_surf(a[:-2], b[:-2], 0, True))
    for sgn in (1, -1):
        frame_.grid(np.concatenate([i[:, :1], o, low], axis=1) * [sgn, 1, 1], "skin_plain")
        frame_.grid(i * [sgn, 1, 1], "interior")
    # The gap under the skirt, round to its tail: a dark line on the fuselage.
    edge = o[:-1, 0]
    along = np.gradient(edge, axis=0)
    rows = []
    for p, t in zip(edge, along):
        n = sh.normals([p])[0][0]
        d = unit(np.cross(t, n))
        d = d if d[1] - d[2] * .5 < 0 else -d  # away from the hood
        rows.append([p - d * .004, p + d * .0055 + n * .0004])
    last = v3(0, 0, .0055)
    rows.append([edge[-1] * [0, 1, 1], edge[-1] * [0, 1, 1] + last + v3(0, .0008, 0)])
    for sgn in (1, -1):
        frame_.grid([[q_ * [sgn, 1, 1] for q_ in r] for r in rows], "dark")
    # Bow: outer band and inner tube.
    band = [full(hood_row(s * sh.IN, 0, sh.crown(s * sh.IN), 24, k)) for s, k in ((.05, .001), (.1, .005), (1.4, .005), (1.5, .001))]
    frame_.grid(band, "black")
    seal = full(hood_row(.05 * sh.IN, 0, sh.crown(.05 * sh.IN), 24, -.004))  # weather strip against the windscreen's bow
    frame_.grid([seal, seal + v3(0, 0, -.026)], "rubber")
    frame_.tube(full(hood_row(.8 * sh.IN, 0.02, sh.crown(.8 * sh.IN), 24, -.012)), .011, "interior", 8)
    # Rear cross frame carrying the hood's balloon.
    q = full(hood_row(47 * sh.IN, 0.01, sh.skirt(47 * sh.IN), 8, -.016))
    frame_.tube([q[0], q[-1]], .010, "interior", 8)
    return glass, frame_


def rail(sgn):
    """Hood rail: the slim strip that shows under the skirt."""
    m = Mesh()
    m.sharp = 30
    rows = []
    for z in np.linspace(sh.BOW_Z + .01, 2.75, 28):
        y = sh.split_y(z)
        x = body_x(z, y)
        x1 = body_x(z, y - .015)
        rows.append([v3(sgn * (x + .0005), y - .0055, z), v3(sgn * (x + .0008), y - .006, z), v3(sgn * (x1 + .0008), y - .014, z), v3(sgn * (x1 - .0005), y - .015, z)])
    m.grid(rows, "gear_dark")
    return m


# ---- cockpit ---------------------------------------------------------------------------------------------------------------
def dial(m, c, r, basis, seed):
    """Instrument: bezel, dark face, ticks and a needle; basis columns: right, up, toward the pilot."""
    b = np.asarray(basis)
    R, U, N = b[:, 0], b[:, 1], b[:, 2]
    m.lathe([(0, r * 1.12), (.006, r * 1.12), (.007, r * 1.06), (.005, r * .98), (.002, r * .96)], "gear_dark", origin=c, axis=N, n=20)
    m.lathe([(.0022, r * .97), (.0022, .0001)], "dark", origin=c, axis=N, n=20)
    for k in range(10):
        a = (k * 36 + 18) * RAD
        d = R * math.sin(a) + U * math.cos(a)
        e = np.cross(N, d)
        q = c + d * r * .80 + N * .0028
        m.add([q - d * r * .06 - e * r * .020, q + d * r * .06 - e * r * .020, q + d * r * .06 + e * r * .020, q - d * r * .06 + e * r * .020], [(0, 1, 2, 3)], "dial")
    a = (seed * 77 % 300 - 150) * RAD
    d = R * math.sin(a) + U * math.cos(a)
    e = np.cross(N, d)
    q = c + N * .0034
    m.add([q - d * r * .22 - e * r * .05, q + d * r * .70 - e * r * .02, q + d * r * .70 + e * r * .02, q - d * r * .22 + e * r * .05], [(0, 1, 2, 3)], "dial")


def cockpit():
    m = Mesh()
    m.sharp = 35
    zs = np.linspace(0.735, 2.70, 26)
    walls, sill_o = [], []
    for z in zs:
        w, y = tub_half(z), sill_y(z)
        fl = float(np.interp(z, [.70, 2.05, 2.25, 2.70], [-.34, -.34, .20, .33]))
        lo = float(sh.half(z, max(fl, -.3))) - 0.045
        r = [v3(w, y, z)] + [v3(lerp(w, lo, q ** 1.3), lerp(y, fl, q), z) for q in np.linspace(0, 1, 7)[1:]] + [v3(0, fl, z)]
        walls.append(r + [p * [-1, 1, 1] for p in r[-2::-1]])
        sill_o.append((v3(w, y, z), sill(z) - [.001, 0, 0]))
    n = len(walls[0])
    m.grid(walls, "interior")
    for s in (1, -1):
        m.grid([[a * [s, 1, 1], b * [s, 1, 1]] for a, b in sill_o], "interior")
    m.cap(walls[-1], "interior")
    # Longerons, frames and side consoles.
    for s in (1, -1):
        for f in (.45, .78):
            m.tube([lerp(np.array(r[0]), np.array(r[7]), f) * [s, 1, 1] + v3(-s * .012, 0, 0) for r in walls[2:19]], .012, "interior", 6)
        for z in (1.30, 1.62, 1.95):
            i = int(np.argmin(np.abs(zs - z)))
            m.tube([walls[i][j] * np.array([s, 1, 1]) + v3(-s * .008, 0, 0) for j in range(8)], .012, "interior", 6)
        m.box((s * .315, .165, 1.36), (.075, .10, .62), "interior", .008)
        m.box((s * .310, .221, 1.36), (.066, .012, .60), "black", .003)
        for k in range(9):
            m.lathe([(0, .008), (.012, .007), (.014, .0001)], "dial" if k % 4 == 0 else "steel", origin=v3(s * (.300 + .022 * (k % 2)), .227, 1.10 + .062 * k), axis=(0, 1, 0), n=8)
    # Throttle quadrant (left) with its three levers, trim wheels; crank and radio box (right).
    m.box((-.318, .262, 1.17), (.050, .075, .16), "black", .008)
    for k, (dz, col) in enumerate(((-.03, "red"), (0, "black"), (.03, "steel"))):
        a = v3(-.290 + .012 * k, .27, 1.165)
        b = a + v3(.004, .095 - .018 * k, -.04 + dz)
        m.tube([a, b], .005, "steel", 6)
        m.lathe([(-.018, .0001), (-.017, .014), (.017, .014), (.018, .0001)], col, origin=b, axis=(1, 0, 0), n=10)
    m.lathe([(-.010, .0001), (-.010, .050), (.010, .050), (.010, .0001)], "black", origin=(-.272, .150, 1.33), axis=(1, 0, 0), n=18)
    m.box((.325, .285, 1.22), (.040, .055, .10), "black", .006)
    m.lathe([(0, .045), (.012, .045), (.013, .0001)], "steel", origin=(.302, .285, 1.36), axis=(-1, 0, 0), n=16)
    m.tube([v3(.288, .285, 1.36), v3(.288, .315, 1.385), v3(.262, .315, 1.385)], .006, "steel", 6)
    # Floor, rudder pedals, stick with its grip.
    m.box((0, -.325, 1.42), (.46, .016, 1.05), "interior", .004)
    for s in (1, -1):
        m.box((s * .13, -.13, .90), (.095, .15, .018), "steel", .006, basis=rot((1, 0, 0), -.35))
        m.tube([v3(s * .13, -.31, .93), v3(s * .13, -.12, .905)], .010, "steel", 6)
    m.lathe([(0, .045), (.05, .032), (.06, .018)], "black", origin=(0, -.317, 1.22), axis=(0, 1, 0), n=14)
    stick = [v3(0, -.27, 1.22), v3(0, -.05, 1.215), v3(0, .06, 1.20), v3(0, .12, 1.185)]
    m.tube(stick, .012, "black", 8)
    m.tube([v3(0, .06, 1.20), v3(0, .10, 1.196), v3(0, .15, 1.185), v3(0, .175, 1.172)], [.016, .019, .018, .020], "black", 10)
    # Seat: pan, wrapped back and cushions, with the armour behind it.
    seat_z, seat_w = 1.565, .205
    back = []
    for q in np.linspace(0, 1, 9):
        c = lerp(v3(0, -.14, seat_z), v3(0, .43, seat_z + .115), q)
        w = seat_w * (1 - .25 * q ** 2)
        wing = .085 * (1 - q) + .025
        back.append([c + v3(x * w, 0, -wing * abs(x) ** 3) for x in np.linspace(-1, 1, 11)])
    back = np.array(back)
    slab(m, back, back + [0, 0, .012], "steel")
    pan = [[v3(x * seat_w, -.14 + .055 * abs(x) ** 4 - .02 * (1 - q), lerp(seat_z - .40, seat_z, q)) for x in np.linspace(-1, 1, 9)] for q in np.linspace(0, 1, 6)]
    slab(m, pan, np.array(pan) - [0, .012, 0], "steel")
    m.box((0, -.115, seat_z - .20), (.33, .05, .36), "leather", .02, seg=3)
    m.box((0, .17, seat_z + .028), (.31, .46, .04), "leather", .018, basis=rot((1, 0, 0), .20), seg=3)
    # Shelf behind the seat with the battery and radio.
    m.box((0, .335, 2.02), (.36, .13, .30), "black", .012)
    m.box((-.09, .415, 2.02), (.15, .03, .24), "steel", .008)
    m.box((.10, .43, 2.36), (.26, .11, .24), "black", .012)
    for k in range(5):
        m.lathe([(0, .012), (.012, .011), (.013, .0001)], "steel", origin=v3(.02 + .04 * k, .45, 2.24), axis=(0, 0, -1), n=10)
    # Instrument shroud and panel.
    sh_rows = []
    for q in np.linspace(0, 1, 8):
        z = lerp(.70, 1.03, q)
        y0 = .455
        y = np.linspace(y0, sh.params(.70)[0], 200)
        x = sh.half(.70, y)
        c = sh.spread(np.vstack([np.column_stack([x, y])[:-1], [[0, y[-1]]]]), 13)
        s_ = np.column_stack([c[:, 0] * lerp(1, .93, q), lerp(c[:, 1], .465 + (c[:, 1] - y0) * .42 + 0 * y0, float(smoothstep(0, 1, q))) - .003 * q])
        sh_rows.append(np.column_stack([np.vstack([s_, (s_ * [-1, 1])[-2::-1]]), np.full(25, z)]))
    slab(m, sh_rows, np.array(sh_rows) - [0, .010, 0], "black")
    pz = 1.000
    tilt = rot((1, 0, 0), -.10)
    outline = np.array([(-.315, .455), (.315, .455), (.340, .30), (.330, .135), (.150, .060), (-.150, .060), (-.330, .135), (-.340, .30)])
    top_ = [(x, .458 + .030 * (1 - (x / .315) ** 2), 0) for x in np.linspace(-.315, .315, 11)]
    poly = np.array(top_ + [(x, y, 0) for x, y in outline[2:]]) - [0, .27, 0]
    face = poly @ tilt.T + [0, .27, pz]
    m.cap(face, "black", centre=face.mean(0))
    m.cap(face + v3(0, 0, -.012), "interior")
    m.grid([face, face + v3(0, 0, -.012)], "black", close_u=True)
    N = tilt @ v3(0, 0, 1)
    basis = np.column_stack([v3(1, 0, 0), tilt @ v3(0, 1, 0), N])
    dials = [(-.245, .405, .036), (-.160, .420, .040), (-.075, .428, .040), (.010, .430, .036), (.095, .425, .040), (.180, .415, .040), (.260, .395, .034),
             (-.215, .310, .040), (-.120, .325, .042), (-.025, .330, .046), (.075, .325, .042), (.165, .315, .040), (.250, .300, .036),
             (-.215, .215, .036), (-.120, .225, .040), (-.025, .225, .040), (.075, .222, .040), (.165, .212, .036), (.250, .205, .030), (-.05, .125, .030), (.05, .125, .030)]
    for k, (x, y, r) in enumerate(dials):
        dial(m, tilt @ v3(x, y - .27, 0) + v3(0, .27, pz) + N * .001, r, basis, k + 3)
    m.box((0, .015, 1.00), (.20, .12, .03), "interior", .006)
    for k in range(6):
        m.tube([v3(-.075 + .03 * k, .03, 1.015), v3(-.075 + .03 * k, .045, 1.035)], .004, "dial" if k % 2 else "red", 6)
    return m


def gunsight():
    """K-14 gyro sight: body, crash pad, collimator lens and reflector glass."""
    m = Mesh()
    m.sharp = 35
    m.box((0, .555, .985), (.110, .070, .150), "black", .012, seg=3)
    m.box((0, .590, .945), (.085, .030, .060), "black", .008)
    m.box((0, .555, 1.070), (.120, .050, .030), "leather", .012, seg=3)
    for x in (-.028, .028):
        m.lathe([(0, .024), (.016, .024), (.018, .020), (.010, .018), (.009, .0001)], "steel", origin=(x, .600, .950), axis=(0, 1, 0), n=16)
    b = rot((1, 0, 0), .75)
    for s in (1, -1):
        m.tube([v3(s * .052, .590, .925), v3(s * .052, .685, .975)], .004, "black", 6)
    g = Mesh()
    g.grid([[(x, .605, .930) for x in (-.05, .05)], [(x, .685, .978) for x in (-.05, .05)]], "glass")
    return m, g


def armour():
    m = Mesh()
    m.sharp = 35
    o = [(-.115, .43), (-.120, .60), (-.085, .690), (-.04, .712), (.04, .712), (.085, .690), (.120, .60), (.115, .43)]
    f = lambda d: np.array([(x, y, 1.690 + (y - .43) * .20 + d) for x, y in o])
    m.cap(f(0), "interior")
    m.cap(f(.012), "interior")
    m.grid([f(0), f(.012)], "interior", close_u=True)
    m.box((0, .665, 1.705), (.150, .105, .050), "leather", .022, basis=rot((1, 0, 0), .19), seg=3)
    # Roll-over tube behind the head.
    for s in (1, -1):
        m.tube([v3(s * .10, .60, 1.735), v3(s * .15, .42, 1.86), v3(s * .17, .30, 1.98)], .012, "interior", 8)
    return m


# ---- pilot -----------------------------------------------------------------------------------------------------------------
def ball(m, c, r, mat, basis=None, n=16):
    """Ellipsoid."""
    rows = []
    for a in np.linspace(0, math.pi, n // 2 + 2):
        rows.append([(math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b)) for b in np.arange(n) * 2 * math.pi / n])
    g = np.array(rows) * np.asarray(r, float)
    if basis is not None:
        g = g @ np.asarray(basis).T
    m.grid(g + np.asarray(c, float), mat, close_u=True)


def fuse(name, mesh, voxel, smooth=6, ratio=1.0, mat=None):
    """Union of overlapping solids as one smooth skin (voxel remesh, relax, decimate)."""
    ob = put(name, mesh)
    for kind in ("REMESH", "SMOOTH", "DECIMATE"):
        mod = ob.modifiers.new(kind, kind)
        if kind == "REMESH":
            mod.mode, mod.voxel_size = "VOXEL", voxel * S
        elif kind == "SMOOTH":
            mod.factor, mod.iterations = .5, smooth
        else:
            mod.ratio = ratio
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = me
    me.name = name
    me.materials.clear()
    me.materials.append(material(mat))
    me.polygons.foreach_set("material_index", [0] * len(me.polygons))
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    return ob


HEAD = v3(0, .775, 1.292)


def pilot():
    """Seated 1/4-scale figure in flying kit. Node names are the ones the app and its checks already use."""
    H = HEAD
    # Torso: jacket with shoulders, collar and arms to the stick and throttle.
    t = Mesh()
    ball(t, (0, .33, 1.44), (.175, .20, .115), "cloth", rot((1, 0, 0), .16), 20)
    ball(t, (0, .47, 1.40), (.185, .115, .105), "cloth", None, 20)
    ball(t, (0, .12, 1.47), (.165, .17, .125), "cloth", None, 20)
    ball(t, (0, -.03, 1.46), (.175, .10, .15), "cloth", None, 20)
    ball(t, (0, .585, 1.375), (.095, .055, .085), "cloth", None, 16)
    hand = {1: v3(.015, .115, 1.175), -1: v3(-.272, .345, 1.150)}
    elbow = {1: v3(.245, .165, 1.330), -1: v3(-.262, .180, 1.345)}
    for s in (1, -1):
        sh_ = v3(s * .172, .485, 1.405)
        t.tube([sh_ - v3(s * .05, -.01, 0), sh_, lerp(sh_, elbow[s], .5) + v3(s * .012, 0, 0), elbow[s]], [.060, .070, .062, .052], "cloth", 14)
        ball(t, elbow[s], (.053, .053, .053), "cloth")
        t.tube([elbow[s], lerp(elbow[s], hand[s], .5), lerp(elbow[s], hand[s], .84)], [.052, .046, .036], "cloth", 14)
        # Legs to the pedals.
        hip, knee, foot = v3(s * .085, -.06, 1.42), v3(s * .130, .035, 1.065), v3(s * .130, -.22, .945)
        t.tube([hip, lerp(hip, knee, .5), knee], [.085, .078, .062], "cloth", 14)
        ball(t, knee, (.062, .062, .062), "cloth")
        t.tube([knee, lerp(knee, foot, .5), foot], [.060, .055, .045], "cloth", 14)
    fuse("pilot_torso", t, .0085, 5, .13, "cloth")
    kit = Mesh()
    kit.sharp = 40
    # Life vest lobes, harness, gloves and boots.
    for s in (1, -1):
        path = [v3(s * .050, .640, 1.425), v3(s * .078, .600, 1.330), v3(s * .083, .500, 1.292), v3(s * .080, .400, 1.312), v3(s * .072, .310, 1.325)]
        c = [Curve([(i, p[a]) for i, p in enumerate(path)]) for a in range(3)]
        q = np.linspace(0, 4, 14)
        kit.tube(np.stack([f(q) for f in c], 1), np.interp(q, [0, 1, 2, 3, 3.7, 4], [.026, .036, .044, .046, .036, .012]), "yellow", 14, squash=(1.0, .72), up=(0, 0, 1))
        strap = [v3(s * .110, .530, 1.500), v3(s * .118, .572, 1.420), v3(s * .124, .555, 1.330), v3(s * .118, .470, 1.268), v3(s * .095, .330, 1.262), v3(s * .055, .215, 1.300), v3(s * .02, .165, 1.322)]
        c = [Curve([(i, p[a]) for i, p in enumerate(strap)]) for a in range(3)]
        q = np.linspace(0, 6, 24)
        kit.tube(np.stack([f(q) for f in c], 1), .020, "strap", 8, squash=(.16, 1.0), up=(0, .4, -1))
        h = hand[s]
        d = unit(h - elbow[s])
        ball(kit, h, (.034, .040, .034), "leather", None, 14)
        kit.tube([h - d * .070, h - d * .025], [.042, .034], "leather", 12)
        for k in range(4):
            a = h + v3(0, .022 - .016 * k, 0)
            kit.tube([a + v3(-s * .020, 0, -.018), a + v3(0, 0, -.034), a + v3(s * .022, -.002, -.020)], .0095, "leather", 6)
        ball(kit, (s * .130, -.245, .915), (.045, .040, .100), "leather", rot((1, 0, 0), .35), 14)
    kit.box((0, .150, 1.318), (.060, .045, .014), "steel", .005)
    put("pilot_kit", kit)
    # Neck and scarf, face, helmet with ear cups, oxygen mask, goggles.
    n = Mesh()
    ball(n, (0, .640, 1.375), (.068, .034, .062), "white", rot((1, 0, 0), .2))
    ball(n, (.018, .615, 1.318), (.040, .036, .022), "white", rot((0, 0, 1), .4))
    n.tube([(0, .60, 1.385), H + v3(0, -.075, .02)], .052, "flesh", 14)
    put("pilot_neck", n)
    f = Mesh()
    ball(f, H + v3(0, .010, .010), (.074, .098, .088), "flesh", None, 22)
    ball(f, H + v3(0, -.055, -.022), (.056, .050, .058), "flesh", None, 18)
    ball(f, H + v3(0, -.012, -.083), (.013, .024, .018), "flesh", rot((1, 0, 0), -.3), 12)
    ball(f, H + v3(0, .022, -.062), (.055, .012, .022), "flesh", None, 14)
    for s in (1, -1):
        ball(f, H + v3(s * .036, -.022, -.058), (.024, .022, .020), "flesh", None, 12)
    fuse("pilot_head", f, .0045, 4, .22, "flesh")
    e = Mesh()
    # Helmet: a cap over the crown, nape and cheeks, open at the face.
    rows = []
    for a in np.linspace(0, 1, 17):
        row = []
        for b in np.linspace(0, 1, 33):
            th = b * 2 * math.pi  # 0 = forward (-z)
            face = .5 + .5 * math.cos(th)
            low = lerp(2.45, 1.02, smoothstep(.40, .92, face))
            ph = a * low
            row.append(H + v3(math.sin(ph) * math.sin(th) * .083, .008 + math.cos(ph) * .108, .012 - math.sin(ph) * math.cos(th) * .098))
        rows.append(row)
    rows = np.array(rows, float)
    e.grid(rows, "leather")
    e.tube(rows[-1], .0055, "leather", 6, caps=(False, False))
    for s in (1, -1):
        e.lathe([(-.012, .0001), (-.012, .036), (.010, .036), (.019, .030), (.021, .012), (.024, .0001)], "leather", origin=H + v3(s * .080, -.008, .022), axis=(s, 0, 0), n=18)
        e.lathe([(.018, .014), (.026, .013), (.027, .0001)], "black", origin=H + v3(s * .080, -.008, .022), axis=(s, 0, 0), n=12)
    put("pilot_helmet", e)
    k = Mesh()
    k.sharp = 40
    # Oxygen mask with its hose, goggles pushed onto the forehead.
    ball(k, H + v3(0, -.052, -.080), (.040, .042, .036), "rubber", rot((1, 0, 0), -.25), 16)
    k.lathe([(0, .018), (.020, .017), (.022, .0001)], "black", origin=H + v3(0, -.066, -.106), axis=(0, -.5, -.85), n=14)
    hose = [H + v3(0, -.088, -.096), H + v3(.012, -.150, -.092), H + v3(.045, -.235, -.055), v3(.115, .420, 1.300), v3(.190, .290, 1.330), v3(.265, .200, 1.440)]
    c = [Curve([(i, p[a]) for i, p in enumerate(hose)]) for a in range(3)]
    q = np.linspace(0, 5, 61)
    k.tube(np.stack([z(q) for z in c], 1), np.where(np.arange(61) % 2, .0155, .0125), "rubber", 9)
    for s in (1, -1):
        k.tube([H + v3(s * .030, -.045, -.092), H + v3(s * .064, -.030, -.045), H + v3(s * .082, -.010, .010)], .006, "strap", 6, squash=(.4, 1.3))
        g = H + v3(s * .033, .066, -.075)
        ax = unit(v3(s * .28, .42, -.85))
        k.lathe([(-.010, .034), (.008, .033), (.012, .030), (.010, .027)], "black", origin=g, axis=ax, n=18)
        k.lathe([(.0085, .0275), (.0095, .0001)], "dial", origin=g, axis=ax, n=18)
    band = [H + v3(math.sin(a) * .090, .062 - .020 * (1 - math.cos(a)) * .5, .008 - math.cos(a) * .095) for a in np.linspace(.65, 2 * math.pi - .65, 26)]
    k.tube(band, .012, "strap", 6, squash=(1.0, .25), up=(0, 1, 0))
    put("pilot_goggles", k)
