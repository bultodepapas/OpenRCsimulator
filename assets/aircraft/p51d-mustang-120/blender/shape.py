"""Surface laws of the P-51D airframe in FULL-SIZE metres: z aft of the centreline wing leading edge, y above the fuselage
reference line (F.R.L.), x half-breadth.

Sources (see README.md in this folder): North American lines plan and drawings S100 (cowl), S56 (spinner) and R185
(canopy), AN 01-60JE-2/-4 station and three-view diagrams. z = (fuselage station - 72.75) x 0.0254, because the wing 25 %
line is station 99. Sections are written as x/w = (1 - k u)(1 - u^n)^(1/p), u from the widest height to the top or bottom;
fitted to the lines plan this reproduces the drawn half-breadths within about 1 mm RMS on the aft fuselage.
"""
from functools import lru_cache

import numpy as np

from p51lib import Curve, Fair, S, T, W, fair_matrix, cubic, smoothstep, lerp, round_factor, upper_z_at

HZ = 6.4883  # rudder hinge
# z, top, bottom, half width, widest height, upper k n p, lower k n p
_T = np.array([
    [-1.985, .3625, -.478, .3625, .000, .00, 2.0, 2.0, .02, 1.55, 2.15],
    [-1.900, .379, -.540, .377, -.012, .05, 2.5, 2.05, .00, 1.60, 2.15],
    [-1.826, .391, -.565, .388, -.03, .06, 3.3, 2.2, -.03, 1.85, 2.1],
    [-1.676, .414, -.606, .402, -.08, .07, 4.3, 2.2, .00, 2.4, 2.1],
    [-1.426, .441, -.677, .418, -.14, .085, 5.8, 2.2, .03, 3.3, 2.1],
    [-1.176, .457, -.742, .427, -.21, .09, 6.8, 2.2, .04, 3.98, 2.14],
    [-.926, .478, -.788, .432, -.26, .085, 6.8, 2.2, .03, 4.27, 2.2],
    [-.676, .496, -.823, .436, -.32, .088, 7.0, 2.15, .05, 4.46, 2.16],
    [-.376, .513, -.852, .439, -.38, .087, 7.0, 2.1, .06, 5.0, 2.1],
    [-.076, .527, -.866, .441, -.43, .09, 6.9, 2.05, .06, 5.0, 2.0],
    [.300, .5385, -.856, .4435, -.47, .10, 6.8, 1.95, .06, 5.0, 2.0],
    [.603, .5433, -.835, .4445, -.50, .11, 6.6, 1.9, .06, 5.0, 2.0],
    [.800, .560, -.80, .4445, -.50, .105, 5.0, 2.4, .06, 5.0, 2.0],
    [1.022, .630, -.76, .4445, -.50, .09, 3.53, 3.2, .06, 5.0, 2.0],
    [1.353, .665, -.74, .444, -.50, .05, 2.61, 3.2, .06, 5.0, 2.0],
    [1.784, .700, -.72, .439, -.50, -.013, 2.35, 2.7, .06, 5.0, 2.0],
    [2.419, .700, -.70, .4245, -.50, -.17, 1.55, 2.45, .06, 5.0, 2.0],
    [2.826, .605, -.68, .4095, -.50, -.15, 1.47, 2.85, .06, 5.0, 2.0],
    [2.978, .574, -.66, .4035, -.50, -.147, 1.475, 2.9, .06, 5.0, 2.0],
    [3.232, .554, -.64, .393, -.50, -.14, 1.48, 2.95, .06, 5.0, 2.0],
    [3.639, .546, -.62, .371, -.50, -.11, 1.65, 2.75, .06, 5.0, 2.0],
    [4.045, .534, -.58, .344, -.47, -.02, 2.2, 2.45, .05, 4.0, 2.1],
    [4.451, .5185, -.487, .310, -.30, .09, 2.3, 2.2, -.01, 3.1, 2.2],
    [4.655, .5065, -.462, .2918, -.2537, .085, 2.254, 2.07, -.024, 3.08, 2.27],
    [4.858, .4778, -.4333, .2725, -.244, .082, 2.285, 2.037, -.03, 2.72, 2.44],
    [5.290, .411, -.370, .2289, -.2057, .087, 2.282, 2.012, -.02, 3.00, 2.26],
    [5.544, .372, -.3317, .201, -.186, .101, 2.392, 1.964, .006, 3.19, 2.17],
    [5.772, .335, -.2955, .1737, -.1666, .11, 2.45, 1.80, .015, 3.3, 2.2],
    [6.064, .285, -.2475, .1376, -.140, .10, 2.4, 1.90, .015, 3.5, 2.1],
    [6.191, .262, -.2268, .1211, -.128, .10, 2.4, 1.90, .015, 3.5, 2.1],
    [6.306, .238, -.2073, .1055, -.118, .10, 2.4, 1.90, .015, 3.4, 2.15],
    [6.458, .205, -.1820, .0835, -.090, .10, 2.4, 1.90, .015, 3.3, 2.2],
    [6.560, .185, -.1640, .0700, -.075, .10, 2.4, 1.90, .015, 3.3, 2.2]])
TAN8 = float(np.tan(np.radians(8.0)))
COS8, SIN8 = float(np.cos(np.radians(8.0))), float(np.sin(np.radians(8.0)))
IN = 0.0254
BOW_Z, BOW_Y = 1.1432, 0.305  # hood split line at the windscreen bow (R185)
TAIL_Z = 3.02  # where the hood ends on the rear deck
SKIRT_FRONT = (0.665, 0.368)  # front end of the windscreen skirt's lower edge, at the anti-glare panel's corner


def split_y(z):
    """The hood's split line rises aft at 8 degrees from station 117.759."""
    return BOW_Y + (z - BOW_Z) * TAN8


def edge_y(z):
    """Lower edge of the windscreen skirt, then of the hood: the airframe skin ends here."""
    if z >= BOW_Z:
        return split_y(z)
    z0, y0 = SKIRT_FRONT
    return float(lerp(y0, BOW_Y, (z - z0) / (BOW_Z - z0)))


# ---- fair skin: every station is read as a radius about AXIS and faired lengthwise, one curve per direction -----------------
TH = np.linspace(0, np.pi, 721)  # direction from the axis: 0 = up, pi = down
_AXIS = Fair([(-1.985, -.05), (-1.2, -.14), (0, -.17), (1.3, -.16), (2.6, -.12), (3.6, -.05), (4.45, .015), (5.5, .012), (6.56, .010)], 1e-6)


def axis_y(z):
    return float(_AXIS(z))


def _shape(u, k, n, p):
    return (1 - k * u) * np.maximum(1 - np.minimum(np.abs(u), 1) ** n, 0) ** (1 / p)


def _polar(ys, xs, z):
    """Radius of a half outline (falling y, x) in the directions TH."""
    c = axis_y(z)
    a = np.maximum.accumulate(np.arctan2(xs, ys - c))
    return np.interp(TH, a, np.hypot(xs, ys - c))


def _station(row):
    z, t, b, w, yw, k1, n1, p1, k2, n2, p2 = row
    y = lerp(t, b, 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, 5000)))
    x = np.where(y >= yw, _shape((y - yw) / (t - yw), k1, n1, p1), _shape((yw - y) / (yw - b), k2, n2, p2)) * w
    r = _polar(y, x, z)
    # Rounds the slight corner where the upper and lower halves of the section law meet.
    g = np.exp(-.5 * (np.arange(-24, 25) / 6.0) ** 2)
    return np.convolve(np.concatenate([r[24:0:-1], r, r[-2:-26:-1]]), g / g.sum(), "valid")


def _fair_skin():
    zs = _T[:, 0]
    raw = np.array([_station(r) for r in _T])
    stiff = lambda z: 2e-10 + 1e-5 * smoothstep(-1.80, -1.1, z) ** 2
    base = np.gradient(zs)
    base[[0, -1]] *= 6
    # Under the enclosure the table's crown is the cockpit coaming, which the canopy opening removes. It must not pull on the
    # visible sides, so those directions carry the deck straight from the cowl to the spine.
    hidden = np.full(len(zs), -1.0)
    for i, z in enumerate(zs):
        if .7 < z < 2.95:
            y = edge_y(z) - axis_y(z)
            k = np.argmin(np.abs(raw[i] * np.cos(TH) - y) + (TH > 1.6))
            hidden[i] = TH[k]
    X, M = fair_matrix(zs, base, stiff)
    out = M @ raw
    step, last = 6, None
    for j in range(0, int(np.argmax(TH > hidden.max() + .10)) + step, step):
        now = fair_matrix(zs, base * np.where(hidden > 0, smoothstep(hidden - .06, hidden + .06, TH[j]), 1.0), stiff)[1]
        for k in range(step + 1 if last is not None else 0):
            out[:, j - step + k] = lerp(last, now, k / step) @ raw[:, j - step + k]
        last = now
    g = np.exp(-.5 * (np.arange(-24, 25) / 5.0) ** 2)
    wide = np.concatenate([out[:, 24:0:-1], out, out[:, -2:-26:-1]], axis=1)
    out = np.array([np.convolve(r, g / g.sum(), "valid") for r in wide])
    return X, out, raw


_X, _R, _RAW = _fair_skin()
_YW = Fair(_T[:, [0, 4]], 2e-6)


_RADII = {}  # station -> radii of the outline last built there, for the exact half-breadth


@lru_cache(maxsize=None)
def _plain(z):
    """Outline (rising y, x) of the plain section at station z."""
    i, c = cubic(_X, min(max(z, _X[0]), _X[-1]))
    r = c @ _R[i:i + 4]
    r.flags.writeable = False
    _RADII[z] = r
    y, x = axis_y(z) + r * np.cos(TH), r * np.sin(TH)
    x[0] = x[-1] = 0.0
    return y[::-1], np.maximum(x[::-1], 0.0)


# ---- rudder and fin outlines -----------------------------------------------------------------------------------------
RUD_BOTTOM = Curve([(6.35, -.180), (6.488, -.172), (6.60, -.147), (6.80, -.090), (6.95, -.036), (7.05, .024), (7.09, .078), (7.128, .172), (7.149, .275)])
Y_TOP = T["fin_top_y"] / S


def fin_le(y):
    """Leading edge of the fin: the drawing's contour, continued straight down inside the dorsal fairing."""
    ym = y * S
    z = upper_z_at(ym, True) if ym > 0.262 else upper_z_at(0.262, True) - 0.376 * (0.262 - ym)
    return z / S


# Production rudder, NACA RM L6J25 figure 5 (drawn to scale): offset aft of the hinge line against height over the F.R.L.
_RUD_TE = Curve([(.275, .6607), (.320, .6575), (.395, .648), (.478, .630), (.862, .561), (1.420, .457), (1.640, .417), (1.672, .408), (1.695, .391), (1.711, .355), (1.729, .285), (1.749, .185), (1.767, .100)])


def rudder_te(y):
    if y >= .275:
        return HZ + float(_RUD_TE(y))
    z = np.linspace(6.36, 7.149, 400)
    return float(np.interp(y, RUD_BOTTOM(z), z))


def foil_half(y, z):
    """Half thickness of the fin-and-rudder section at height y."""
    le, te = fin_le(y), rudder_te(max(y, .2))
    c = te - le
    ref = rudder_te(.6) - fin_le(.6)
    cap = round_factor((Y_TOP - y) * S, 0.02)
    f = np.clip((np.asarray(z, float) - le) / c, 0, 1)
    t = T["fin_thickness"] / S * min(1.0, c / ref) * cap
    h = np.interp(f, [q[0] for q in W["section"]], [q[1] for q in W["section"]])
    return np.maximum(h * t, 0.0035 * cap * np.minimum(1, (1 - f) * 40 + .4) * (f > .5))


@lru_cache(maxsize=None)
def _fin_root(z):
    y = np.linspace(.0, 1.25, 126)
    return y, np.array([float(foil_half(q, z)) for q in y])


# ---- dorsal fairing --------------------------------------------------------------------------------------------------
# Dorsal fin crest, and the fin's own leading edge above it (AN 01-60-3 side view, geometry.json).
_CREST = Curve([(4.40, .515), (4.50, .525), (4.64, .546), (4.84, .586), (5.04, .636), (5.24, .697), (5.44, .765), (5.60, .828), (5.70, .885), (5.755, .945), (5.80, 1.020), (5.83, 1.078), (5.848, 1.098), (5.87, 1.115), (5.90, 1.02), (5.95, .92), (6.05, .80), (6.12, .70), (6.20, .57), (6.60, .57)])
_CREST_FAIR = Fair([(4.40, .515), (4.50, .525), (4.64, .546), (4.84, .586), (5.04, .636), (5.24, .697), (5.44, .765), (5.60, .828), (5.70, .885)], 1e-6, 4)
CREST_R = Curve([(4.40, .004), (4.6, .010), (5.0, .019), (5.5, .028), (5.70, .024), (5.80, .014), (5.848, .0095), (5.95, .0095), (6.6, .0095)])
CREST_S = Curve([(4.40, .30), (5.0, .16), (5.6, .12), (5.75, .095), (5.848, .075), (5.95, .075), (6.6, .075)])


def CREST(z):
    return lerp(float(_CREST_FAIR(z)), float(_CREST(z)), float(smoothstep(5.55, 5.70, z)))


def smoother(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t ** 3 * (t * (6 * t - 15) + 10)


def flank(z, y):
    """Half-breadth of the dorsal fairing: a straight flank under a round crest. Along the fin it eases down to the fin's
    greatest thickness and ends just inside it, so the two sheets meet without a step."""
    y = np.asarray(y, float)
    c, r, s = float(CREST(z)), float(CREST_R(z)), float(CREST_S(z))

    def wedge(h):
        return np.where(h <= 0, 0.0, np.where(h < r, np.sqrt(np.maximum(h * (2 * r - h), 0)), r + s * (h - r)))
    d = wedge((c if z < 5.87 else max(c, 1.115)) - y)
    t = float(smoother(FLUSH[0], FLUSH[1], z))
    if t > 0:
        d = lerp(d, np.minimum(d, np.interp(y, *_fin_root(max(z, FLUSH[1]))) - .0015), t)
    h = c - y
    return np.where(h <= 0, 0.0, np.where(h < r, np.minimum(d, np.sqrt(np.maximum(h * (2 * r - h), 0))), d))


FLUSH = (5.52, 6.14)  # where the flank leaves its straight line, and the fin's thickest point where it has arrived


def smax(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.maximum(a, b) + h * h * k / 4


def params(z):
    """Top, bottom, half width and widest height of the plain section."""
    y, _ = _plain(round(float(z), 6))
    yw = float(_YW(z))
    return float(y[-1]), float(y[0]), float(_raw(z, yw)), yw


def top(z):
    t = params(z)[0]
    return max(t, float(CREST(z))) if z > 4.45 else t


def keel(z, x):
    """Height of the plain section's underside at half-breadth x, or None outside it."""
    ys, xs = _plain(round(float(z), 6))
    r = _RADII[round(float(z), 6)]
    k = int(np.argmax(xs))  # the widest height
    if x >= xs[k]:
        return None
    a = float(np.interp(x, xs[:k + 1], TH[::-1][:k + 1]))

    def radius(a):
        i, w = cubic(TH, a)
        return float(sum(w[j] * r[i + j] for j in range(4)))
    for _ in range(3):
        e = 1e-4
        slope = (radius(a + e) * np.sin(a + e) - radius(a - e) * np.sin(a - e)) / (2 * e)
        a -= (radius(a) * np.sin(a) - x) / slope if abs(slope) > .02 else 0.0
    return axis_y(z) + radius(a) * float(np.cos(a))


def bottom(z):
    return params(z)[1]


def _raw(z, y):
    """Half-breadth of the plain section joined to the dorsal fairing, before the corner between them is rounded."""
    ys, xs = _plain(round(float(z), 6))
    y = np.asarray(y, float)
    # Between the outline's points the radius is a cubic of the direction: solve for the direction at height y.
    r, c = _RADII[round(float(z), 6)], axis_y(z)
    a = np.interp(y, ys, TH[::-1])

    def radius(a):
        i, w = cubic(TH, a)
        return sum(w[k] * r[i + k] for k in range(4))
    for _ in range(2):
        e = 1e-4
        f0, f1, f = (radius(a + d) * np.cos(a + d) for d in (-e, e, 0))
        slope = (f1 - f0) / (2 * e)
        a = np.clip(a - np.where(np.abs(slope) > .02, (f - (y - c)) / np.where(slope == 0, 1, slope), 0), 0, np.pi)
    x = np.where((y >= ys[-1]) | (y <= ys[0]), 0.0, np.maximum(radius(a) * np.sin(a), 0))
    if z > 4.40:
        w, yw = float(np.max(xs)), float(_YW(z))
        x = np.where((y >= float(CREST(z))) | (y < yw), x, np.maximum(x, np.minimum(flank(z, y), w)))
    return x


@lru_cache(maxsize=4096)
def corner_y(z):
    """Height where the crown of the plain section meets the fairing's flank."""
    ys, xs = _plain(round(float(z), 6))
    yy = np.linspace(params(z)[3] + .1, params(z)[0], 600)
    gap = np.interp(yy, ys, xs) - flank(z, yy)
    i = int(np.argmax(gap < 0)) if (gap < 0).any() else len(yy) - 1
    return float(np.interp(0, [-gap[i - 1], -gap[i]], yy[[i - 1, i]])) if i and gap[i] < 0 else float(yy[-1])


@lru_cache(maxsize=4096)
def _outline(z):
    """Dense outline (rising y, x). Aft of the canopy the corner between the crown and the dorsal fairing is rounded along the arc."""
    a, b = top(z), bottom(z)
    y = lerp(a, b, 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, 1400)))
    p = np.column_stack([_raw(z, y), y])
    p[0, 0] = p[-1, 0] = 0.0
    if z > 4.40:
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
        s = np.linspace(0, d[-1], 1200)
        q = np.column_stack([np.interp(s, d, p[:, k]) for k in (0, 1)])
        yc = corner_y(z)
        c = float(np.interp(-yc, -q[:, 1], s))
        size = .003 + .064 * float(smoothstep(4.40, 5.2, z))
        ds = s[1] - s[0]
        k = np.exp(-.5 * (np.arange(-150, 151) * ds / size) ** 2)
        k /= k.sum()
        mirror = np.vstack([(q * [-1, 1])[150:0:-1], q, (q * [-1, 1])[-2:-152:-1]])
        smooth = np.column_stack([np.convolve(mirror[:, i], k, "valid") for i in (0, 1)])
        m = np.exp(-.5 * ((s - c) / (2.2 * size)) ** 2) * smoothstep(0, 3 * size, s) * float(smoothstep(4.44, 4.72, z))
        p = lerp(q, smooth, m[:, None])
    return p[::-1, 1], np.maximum(p[::-1, 0], 0.0)


def half(z, y):
    """Half-breadth of the airframe section at station z and height y (0 outside)."""
    if z <= 4.40:
        return _raw(z, y)
    ys, xs = _outline(round(float(z), 5))
    return np.interp(y, ys, xs, left=0.0, right=0.0)


@lru_cache(maxsize=16384)
def _ring(z):
    """Points (x, y) of the half outline in the directions TH."""
    if z <= 4.40:
        ys, xs = _plain(z)
        return np.column_stack([xs, ys])[::-1]
    ys, xs = _outline(round(z, 5))
    r = _polar(ys[::-1], xs[::-1], z)
    return np.column_stack([r * np.sin(TH), axis_y(z) + r * np.cos(TH)])


class Shell:
    """Exact normals of a surface given as half outlines: ring(z) is a dense (x, y) line from top to bottom about axis(z)."""

    def __init__(self, ring, axis, z0, z1, n=700, warp=None):
        self.axis, self.z = axis, np.linspace(z0, z1, n)
        p = np.zeros((n, len(TH), 3))
        for i, q in enumerate(self.z):
            r, c = np.asarray(ring(float(q)), float), axis(float(q))
            a = np.maximum.accumulate(np.arctan2(r[:, 0], r[:, 1] - c))
            d = np.interp(TH, a, np.hypot(r[:, 0], r[:, 1] - c))
            p[i] = np.column_stack([d * np.sin(TH), c + d * np.cos(TH), np.full(len(TH), q)])
        self.r = np.hypot(p[:, :, 0], p[:, :, 1] - np.array([axis(float(q)) for q in self.z])[:, None])
        if warp:
            p = np.array([warp(row, q) for row, q in zip(p, self.z)])
        m = np.cross(np.gradient(p, axis=1), np.gradient(p, axis=0))
        m /= np.maximum(np.linalg.norm(m, axis=2, keepdims=True), 1e-12)
        m[(m[:, :, 0] * np.sin(TH) + m[:, :, 1] * np.cos(TH)) < 0] *= -1
        m[:, [0, -1], 0] = 0
        self.n = m

    def __call__(self, p, z=None):
        """Normals at points near the surface and each point's distance from it along the radius. z: station before the warp."""
        p = np.asarray(p, float)
        z = p[:, 2] if z is None else z
        c = np.array([self.axis(float(q)) for q in z])
        a = np.arctan2(np.abs(p[:, 0]), p[:, 1] - c)
        u = np.clip((z - self.z[0]) / (self.z[1] - self.z[0]), 0, len(self.z) - 1.001)
        v = np.clip(a / TH[1], 0, len(TH) - 1.001)
        i, j = u.astype(int), v.astype(int)
        fu, fv = u - i, v - j

        def mix(g):
            return (g[i, j].T * (1 - fu) * (1 - fv) + g[i + 1, j].T * fu * (1 - fv) + g[i, j + 1].T * (1 - fu) * fv + g[i + 1, j + 1].T * fu * fv).T
        q = mix(self.n)
        q /= np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9)
        q[:, 0] *= np.where(p[:, 0] < 0, -1, 1)
        return q, np.abs(np.hypot(p[:, 0], p[:, 1] - c) - mix(self.r))


@lru_cache(maxsize=1)
def _skin():
    return Shell(lambda z: _ring(round(z, 5)), axis_y, _X[0], _X[-1], 901)


def normals(p):
    return _skin()(p)


def profile(z, y0=None, y1=None, n=700):
    """Dense half outline (x, y) from the top (y1) to the bottom (y0)."""
    a, b = (top(z) if y1 is None else y1), (bottom(z) if y0 is None else y0)
    y = lerp(a, b, 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, n)))
    return np.column_stack([half(z, y), y])


def spread(poly, n, turn=0.35):
    """n points on a polyline, denser where it curves."""
    d = np.diff(poly, axis=0)
    ds = np.linalg.norm(d, axis=1)
    a = np.unwrap(np.arctan2(d[:, 1], d[:, 0]))
    da = np.concatenate([[0], np.abs(np.diff(a))])
    w = ds / max(ds.sum(), 1e-9) + turn * da / max(da.sum(), 1e-9) * (da.sum() / np.pi)
    s = np.concatenate([[0], np.cumsum(w)])
    t = np.linspace(0, s[-1], n)
    return np.column_stack([np.interp(t, s, poly[:, k]) for k in range(poly.shape[1])])


# ---- canopy (R185) -----------------------------------------------------------------------------------------------------
END_S = 74.85 * IN
GLASS_S = 68.5 * IN  # the glass ends here; a metal collar closes the tail


def hood_point(s, h, x):
    """Point at distance s along the split line, height h square to it and half-breadth x."""
    s, h, x = np.broadcast_arrays(np.asarray(s, float), h, x)
    return np.stack([x, BOW_Y + s * SIN8 + h * COS8, BOW_Z + s * COS8 - h * SIN8], -1)


# Side view: inches along the split line from the bow -> inches square to it. Crown of the glass, landing on the rear deck,
# and the upper edge of the metal skirt, which meets the crown where the glass ends.
_CROWN = Fair([(0, 21.25), (3, 22.3), (7.6, 23.3), (14.5, 23.9), (21.7, 23.6), (28.2, 22.8), (37, 20.7), (47.4, 16.1), (57, 10.6), (62, 7.7), (66.7, 4.8), (70, 2.8), (72.6, 1.2), (74, .4), (74.6, .04)], 2e-8, 30)
_SKIRT = Fair([(0, 5.9), (10, 5.9), (28, 5.8), (38, 5.3), (47, 4.75), (58, 4.15), (64, 3.8), (68.5, 3.63), (74.6, 3.5)], 1e-6)
# Lean of the hood's sides. The plan view gives the glass line's half-breadth at the skirt: the bubble stands upright on its
# skirt behind the pilot instead of following the fuselage's tumblehome.
_LEAN = Fair([(0, .10), (14, .10), (29, .07), (40, .01), (48, .0), (56, .05), (62, .16), (67, .33), (71, .40), (74.6, .42)], 1e-6)


def crown(s):
    return float(_CROWN(s / IN)) * IN


def skirt(s):
    """Height of the glass line above the split line."""
    return min(float(_SKIRT(s / IN)) * IN, crown(s))


# Half section at the bow (view B-B): inches from the centreline and above the split line.
_BOW = np.array([(0, 21.25), (2.0, 21.25), (4.05, 21.15), (5.6, 20.75), (7.1, 19.7), (8.7, 17.6), (9.8, 15.35), (11.2, 11.75), (12.5, 7.55), (13.5, 4.05), (14.55, 0)])
_a = np.arctan2(_BOW[:, 0], _BOW[:, 1])
_bow_r = Fair(np.column_stack([_a, np.hypot(_BOW[:, 0], _BOW[:, 1])]), 3e-8, 30)


def bow_curve(n=200):
    """Dense smooth (x, h) curve of the bow from the crown to the split line."""
    a = np.linspace(0, np.pi / 2, n)
    r = _bow_r(a) * IN
    return np.column_stack([r * np.sin(a), r * np.cos(a)])


BOW = bow_curve(800)
BOW[:, 1] = np.minimum(np.maximum.accumulate(BOW[::-1, 1])[::-1], BOW[0, 1])


# ---- rudder and fin outlines -----------------------------------------------------------------------------------------


def hinge_half(y):
    """Half-breadth at the rudder hinge: tail cone below, the fin foil's thickness above."""
    return half(HZ, y)


@lru_cache(maxsize=4096)
def hood_base(s):
    """Half-breadth of the hood on the split line: it lands on the fuselage."""
    z = BOW_Z + s * COS8
    return max(float(half(z, split_y(z))), .0005)


def hood_half(s, h):
    """Half-breadth of the hood at distance s and heights h (split line = 0): the bow of view B-B easing into a round shell."""
    v = np.clip(np.asarray(h, float) / crown(s), 0, 1)
    bow = np.interp(v, BOW[::-1, 1] / BOW[0, 1], BOW[::-1, 0] / BOW[-1, 0])
    aft = (1 - float(_LEAN(s / IN)) * v) * np.maximum(1 - v ** 2.1, 0) ** (1 / 2.05)
    return hood_base(round(float(s), 6)) * lerp(bow, aft, float(smoother(0, 36 * IN, s)))
