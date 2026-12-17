"""Wing and stabiliser roll damping from a kappa-Weissinger lattice (FWU-38).

Run: python3 research/aero/roll_damping.py  (prints a table; writes nothing)

The generators' strip form ``Clp = -(CLa/12)(1+3 lambda)/(1+lambda)`` applies
2-D strip theory to the finite-wing lift slope. Antisymmetric loading induces
more downwash than the symmetric loading that sets ``CLa``, so the strip form
overstates the wing term by 37-47 % on the fleet
(docs/research/fixed-wing-unification/FWU-38-roll-damping.md). The repair keeps
each generator's own lift slope and replaces the strip ratio ``Clp/CLa`` by the
lifting-surface ratio of the same planform:

    wing_clp = CLa_w * R_kappa(span, area, taper, quarter-chord sweep, dihedral)

Method (pure Python, standard library only):

- One chordwise horseshoe per spanwise panel, bound vortex on the straight
  quarter-chord line, trailing legs straight aft (+x) to infinity at the bound
  vortex height, control point at (1/4 + kappa/2) c, so the 2-D section slope is
  2 pi kappa (kappa-scaled Weissinger 3/4-chord rule).
- Sine spanwise spacing, eta_k = sin(pi k / (2 n)), panels clustered at the tip;
  ``panels_per_side`` panels per half-wing (default 80, the record's oracle).
- Constant dihedral tilts the panel plane, its normal, the control points and
  the moment arms (3-D) at fixed projected span; sweep is the quarter-chord
  sweep.
- The symmetric unit-alpha problem and the antisymmetric unit-p_hat problem
  (onset ``(0, -p z, p y)``) are each solved on one half-wing with the mirror
  image folded into the influence matrix: two n x n dense solves by Gaussian
  elimination with partial pivoting in a fixed order.
- Kutta-Joukowski loads on the bound vortices. ``CLa`` per rad and ``Clp`` per
  ``p_hat = p b / (2 V)`` (body FRD roll rate, damping negative) are both
  referred to the surface's own area and span, so their ratio is
  self-consistent and independent of the reference area.

The record's convergence anchors (Extra 300S planform, kappa 0.9, 20/40/80/160
panels per side: Clp/CLa -0.09765/-0.09729/-0.09709/-0.09699) and its fleet f3D
values are reproduced by research/aero/test_roll_damping.py.

Choosing kappa at a call site (``kappa`` is a required keyword):

- Generators that state a section slope pass it: ``kappa=<the generator's own
  kappa>`` (Extra/EXE/BG/TL 0.9, P-51 0.86, F4U 0.835, Avanti 0.95, Twin Porter
  0.9 x 0.975). This is the record's "best estimate": R is evaluated at the
  section slope the generator already used for its Helmbold ``CLa_w``.
- ``kappa=None`` fits kappa so that the lattice's own ``CLa`` equals the
  supplied ``lift_slope`` (``fit_kappa``). Use it only where no section slope is
  known (a borrowed or identified ``CLa``). Helmbold's ``CLa`` lies about
  4-8 % above this inviscid lattice, so on the fleet the fit moves kappa from
  the generators' 0.84-0.95 to 0.83-1.01 and the wing term 1.0-1.9 % toward
  less damping (F4U 0.2 % more; R moves -2.4 % from kappa 0.9 to 1.0 on the
  Extra 300S).
  The fit is a safeguarded secant on CLa(kappa) started at kappa 0.9 and 1.0,
  kept in [0.3, 1.2], converged to |CLa - lift_slope| <= 1e-11 lift_slope;
  an unreachable lift slope raises ValueError.

Stabiliser referred to the wing: evaluate the stabiliser on its own area and
span, then ``refer_to_wing`` multiplies by ``eta (Sh/S)(bh/b)^2``.

Measured chord (F4U): ``chords=[(y, c), ...]`` from root to tip, piecewise
linear, constant beyond the first and last stations (the F4U generator's
``at()`` rule), replaces ``area`` and ``taper`` (pass ``None`` for both). The
F4U keeps its measured-chord strip integral and multiplies it by
``roll_damping_factor(b, None, None, kappa=kappa, chords=list(zip(ys, cs)))``,
which is ``R_kappa / R_strip`` of the same measured planform (this also keeps
the generator's S_r59/S reference-area factor inside its own integral).

Determinism: no randomness, no caching, fixed panel count and elimination
order. Results are reproducible on one platform; across C libraries
``math.sin``/``math.tan`` may differ in the last bit, so generators must round
the result where they serialise it, as they already do. With 80 panels per
side one call takes about 0.05 s with a given kappa and 0.2 s with a fitted
kappa in CPython 3.12 on the development VM.
"""

from __future__ import annotations

import math
from collections.abc import Sequence

DEFAULT_PANELS_PER_SIDE = 80
MIN_PANELS_PER_SIDE = 4
MAX_PANELS_PER_SIDE = 320
KAPPA_MAX = 1.2
KAPPA_FIT_BRACKET = (0.3, KAPPA_MAX)
KAPPA_FIT_START = (0.9, 1.0)
KAPPA_FIT_RELATIVE_TOLERANCE = 1e-11
KAPPA_FIT_MAX_ITERATIONS = 40
_FOUR_PI = 4.0 * math.pi


def _number(value, name, *, sign="positive"):
    """Return value as a float; sign is "positive", "nonnegative", "nonpositive" or "any"."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{name} must be a finite number")
    try:
        value = float(value)
    except OverflowError as error:
        raise ValueError(f"{name} is unrepresentable") from error
    if not math.isfinite(value):
        raise ValueError(f"{name} must be a finite number")
    if ((sign == "positive" and value <= 0.0) or (sign == "nonnegative" and value < 0.0)
            or (sign == "nonpositive" and value > 0.0)):
        raise ValueError(f"{name} must be finite and {sign}")
    return value


def _angle(value, name, limit):
    value = _number(value, name, sign="any")
    if not abs(value) < limit:
        raise ValueError(f"{name} must lie strictly between -{limit:g} and {limit:g} degrees")
    return value


def _kappa(value):
    value = _number(value, "kappa")
    if value > KAPPA_MAX:
        raise ValueError(f"kappa must lie in (0, {KAPPA_MAX:g}]")
    return value


def _panels(value):
    if isinstance(value, bool) or not isinstance(value, int):
        raise ValueError("panels_per_side must be an integer")
    if not MIN_PANELS_PER_SIDE <= value <= MAX_PANELS_PER_SIDE:
        raise ValueError(f"panels_per_side must lie in [{MIN_PANELS_PER_SIDE}, {MAX_PANELS_PER_SIDE}]")
    return value


def _taper(value):
    value = _number(value, "taper")
    if value > 1.0:
        raise ValueError("taper must lie in (0, 1]")
    return value


def _chord_points(chords, half):
    """Validated breakpoints [(y, c)] from 0 to half (constant extension at both ends)."""
    if not isinstance(chords, Sequence) or isinstance(chords, (str, bytes)) or len(chords) < 2:
        raise ValueError("chords must be a sequence of at least two (y, chord) pairs")
    points = []
    for pair in chords:
        if not isinstance(pair, Sequence) or isinstance(pair, (str, bytes)) or len(pair) != 2:
            raise ValueError("each chords entry must be a (y, chord) pair")
        points.append((_number(pair[0], "chords station y", sign="nonnegative"),
                       _number(pair[1], "chords chord", sign="nonnegative")))
    if any(b[0] <= a[0] for a, b in zip(points, points[1:])):
        raise ValueError("chords stations must increase strictly from root to tip")
    if points[-1][0] > half * (1.0 + 1e-9):
        raise ValueError("chords stations must lie within the half-span")
    if points[0][0] > 0.0:
        points.insert(0, (0.0, points[0][1]))
    if points[-1][0] < half * (1.0 - 1e-9):
        points.append((half, points[-1][1]))
    else:
        points[-1] = (half, points[-1][1])
    # Only the tip may carry zero chord: every control point then sees a positive chord.
    if any(c <= 0.0 for _, c in points[:-1]):
        raise ValueError("chords must be positive inboard of the tip station")
    return points


def _interpolator(points):
    def chord(y):
        for (y0, c0), (y1, c1) in zip(points, points[1:]):
            if y <= y1:
                return c0 + (c1 - c0) * (y - y0) / (y1 - y0)
        return points[-1][1]
    return chord


def _semi_area(points):
    return sum(0.5 * (c0 + c1) * (y1 - y0) for (y0, c0), (y1, c1) in zip(points, points[1:]))


def _planform(span, area, taper, chords):
    """Half-span, chord breakpoints [(y, c)] and geometric area of the whole surface."""
    span = _number(span, "span")
    half = span / 2.0
    if chords is None:
        if area is None or taper is None:
            raise ValueError("give area and taper, or chords with area=None and taper=None")
        area = _number(area, "area")
        taper = _taper(taper)
        root = 2.0 * area / (span * (1.0 + taper))
        points = [(0.0, root), (half, taper * root)]
    else:
        if area is not None or taper is not None:
            raise ValueError("with chords, pass area=None and taper=None (the chords define the planform)")
        points = _chord_points(chords, half)
        area = 2.0 * _semi_area(points)
    if not all(math.isfinite(v) for point in points for v in point) or not math.isfinite(area) or area <= 0.0:
        raise ValueError("planform geometry is unrepresentable")
    return span, half, points, area


class _Lattice:
    """Right-half geometry and mirror-folded influence matrices for one kappa."""

    def __init__(self, span, half, points, area, sweep_deg, dihedral_deg, kappa, n):
        self.span, self.area = span, area
        tan_sweep = math.tan(math.radians(sweep_deg))
        gamma = math.radians(dihedral_deg)
        tan_dih, sin_g, cos_g = math.tan(gamma), math.sin(gamma), math.cos(gamma)
        chord = _interpolator(points)
        edges = [half * math.sin(0.5 * math.pi * k / n) for k in range(n)] + [half]
        self.edges, self.tan_dih, self.sin_g, self.cos_g = edges, tan_dih, sin_g, cos_g
        # Bound-vortex vertices on the quarter-chord line: right (y >= 0) and mirrored left.
        right = [(e * tan_sweep, e, e * tan_dih) for e in edges]
        left = [(e * tan_sweep, -e, e * tan_dih) for e in edges]
        mids = [0.5 * (edges[j] + edges[j + 1]) for j in range(n)]
        controls = [(y * tan_sweep + 0.5 * kappa * chord(y), y, y * tan_dih) for y in mids]
        self.mids = mids
        direct, mirror = [], []
        for px, py, pz in controls:
            # Normal velocity of a semi-infinite unit vortex from each vertex to x = +inf.
            semi_r = [_semi(px, py, pz, v, sin_g, cos_g) for v in right]
            semi_l = [_semi(px, py, pz, v, sin_g, cos_g) for v in left]
            row_d, row_m = [], []
            for j in range(n):
                # Right horseshoe: +inf -> A_j -> A_j+1 -> +inf.
                row_d.append(semi_r[j + 1] - semi_r[j] + _bound(px, py, pz, right[j], right[j + 1], sin_g, cos_g))
                # Mirror horseshoe traversed left to right: +inf -> A'_j+1 -> A'_j -> +inf.
                row_m.append(semi_l[j] - semi_l[j + 1] + _bound(px, py, pz, left[j + 1], left[j], sin_g, cos_g))
            direct.append(row_d)
            mirror.append(row_m)
        self.direct, self.mirror = direct, mirror

    def lift_slope(self):
        """CLa (per rad) on the surface's own area: symmetric unit-alpha solve."""
        matrix = [[a + m for a, m in zip(rd, rm)] for rd, rm in zip(self.direct, self.mirror)]
        gamma = _solve(matrix, [-self.cos_g] * len(matrix))
        edges = self.edges
        lift = 0.0
        for j, g in enumerate(gamma):
            lift += g * (edges[j + 1] - edges[j])
        return 4.0 * lift / self.area

    def roll_damping(self):
        """Clp (per p_hat) on the surface's own area and span: antisymmetric unit-p_hat solve."""
        matrix = [[a - m for a, m in zip(rd, rm)] for rd, rm in zip(self.direct, self.mirror)]
        rate = 2.0 / self.span
        rhs = [-rate * (y * self.tan_dih * self.sin_g + y * self.cos_g) for y in self.mids]
        gamma = _solve(matrix, rhs)
        edges, tan_dih = self.edges, self.tan_dih
        moment = 0.0
        for j, g in enumerate(gamma):
            dy = edges[j + 1] - edges[j]
            y = self.mids[j]
            moment += g * (y * dy + (y * tan_dih) * (dy * tan_dih))
        return -4.0 * moment / (self.area * self.span)


def _semi(px, py, pz, vertex, sin_g, cos_g):
    rx, ry, rz = px - vertex[0], py - vertex[1], pz - vertex[2]
    perp = ry * ry + rz * rz
    norm = math.sqrt(rx * rx + perp)
    if perp <= 1e-24 * norm * norm:
        return 0.0
    # (x_hat x r)(1 + x_hat.r/|r|) / (4 pi |x_hat x r|^2), projected on (0, -sin g, cos g).
    return (sin_g * rz + cos_g * ry) * (1.0 + rx / norm) / (_FOUR_PI * perp)


def _bound(px, py, pz, a, b, sin_g, cos_g):
    r1x, r1y, r1z = px - a[0], py - a[1], pz - a[2]
    r2x, r2y, r2z = px - b[0], py - b[1], pz - b[2]
    cy = r1z * r2x - r1x * r2z
    cz = r1x * r2y - r1y * r2x
    cx = r1y * r2z - r1z * r2y
    c2 = cx * cx + cy * cy + cz * cz
    n1 = math.sqrt(r1x * r1x + r1y * r1y + r1z * r1z)
    n2 = math.sqrt(r2x * r2x + r2y * r2y + r2z * r2z)
    if c2 <= 1e-24 * (n1 * n2) ** 2:
        return 0.0
    dot = ((b[0] - a[0]) * (r1x / n1 - r2x / n2) + (b[1] - a[1]) * (r1y / n1 - r2y / n2)
           + (b[2] - a[2]) * (r1z / n1 - r2z / n2))
    return (cos_g * cz - sin_g * cy) * dot / (_FOUR_PI * c2)


def _solve(matrix, rhs):
    """Gaussian elimination with partial pivoting (first maximum wins), fixed order."""
    n = len(rhs)
    rows = [row[:] + [value] for row, value in zip(matrix, rhs)]
    for col in range(n):
        pivot = col
        for r in range(col + 1, n):
            if abs(rows[r][col]) > abs(rows[pivot][col]):
                pivot = r
        rows[col], rows[pivot] = rows[pivot], rows[col]
        head = rows[col]
        divisor = head[col]
        if not math.isfinite(divisor) or divisor == 0.0:
            raise ValueError("singular vortex-lattice system")
        tail = head[col:]
        for r in range(col + 1, n):
            row = rows[r]
            factor = row[col] / divisor
            if factor != 0.0:
                rows[r] = row[:col] + [x - factor * y for x, y in zip(row[col:], tail)]
    solution = [0.0] * n
    for r in range(n - 1, -1, -1):
        row = rows[r]
        total = row[n]
        for k in range(r + 1, n):
            total -= row[k] * solution[k]
        solution[r] = total / row[r]
    if not all(math.isfinite(v) for v in solution):
        raise ValueError("nonfinite vortex-lattice solution")
    return solution


def _lattice(span, area, taper, sweep, dihedral, panels_per_side, chords):
    """Validate the planform once; return a builder kappa -> _Lattice."""
    span, half, points, geo_area = _planform(span, area, taper, chords)
    sweep = _angle(sweep, "quarter_chord_sweep_deg", 60.0)
    dihedral = _angle(dihedral, "dihedral_deg", 30.0)
    n = _panels(panels_per_side)
    return lambda k: _Lattice(span, half, points, geo_area, sweep, dihedral, k, n)


def weissinger_derivatives(span, area, taper, quarter_chord_sweep_deg=0.0, dihedral_deg=0.0, *,
                           kappa, panels_per_side=DEFAULT_PANELS_PER_SIDE, chords=None):
    """Return (CLa per rad, Clp per p_hat) of the isolated surface on its own area and span."""
    build = _lattice(span, area, taper, quarter_chord_sweep_deg, dihedral_deg, panels_per_side, chords)
    lattice = build(_kappa(kappa))
    return lattice.lift_slope(), lattice.roll_damping()


def weissinger_roll_damping_ratio(span, area, taper, quarter_chord_sweep_deg=0.0, dihedral_deg=0.0, *,
                                  kappa, panels_per_side=DEFAULT_PANELS_PER_SIDE, chords=None):
    """Return R_kappa = Clp/CLa (negative, per p_hat per rad), both from one lattice."""
    cla, clp = weissinger_derivatives(span, area, taper, quarter_chord_sweep_deg, dihedral_deg,
                                      kappa=kappa, panels_per_side=panels_per_side, chords=chords)
    return clp / cla


def strip_roll_damping_ratio(taper=None, *, chords=None):
    """Return the strip-theory Clp/CLa: -(1+3 lambda)/(12(1+lambda)), or -4 int c y^2 / (S b^2) for chords.

    Standalone, the last chords station is taken as the tip (half-span); the
    integrals of the piecewise-linear chord are exact.
    """
    if chords is None:
        if taper is None:
            raise ValueError("give taper or chords")
        taper = _taper(taper)
        return -(1.0 + 3.0 * taper) / (12.0 * (1.0 + taper))
    if taper is not None:
        raise ValueError("give taper or chords, not both")
    if not isinstance(chords, Sequence) or isinstance(chords, (str, bytes)) or len(chords) < 2:
        raise ValueError("chords must be a sequence of at least two (y, chord) pairs")
    tip = chords[-1][0] if isinstance(chords[-1], Sequence) and len(chords[-1]) == 2 else None
    half = _number(tip, "chords tip station")
    points = _chord_points(chords, half)
    second = 0.0
    for (y0, c0), (y1, c1) in zip(points, points[1:]):
        slope = (c1 - c0) / (y1 - y0)
        second += (c0 - slope * y0) * (y1 ** 3 - y0 ** 3) / 3.0 + slope * (y1 ** 4 - y0 ** 4) / 4.0
    # S = 2 int c dy, b = 2 half: -4 int c y^2 / (S b^2) = -int c y^2 / (2 half^2 int c dy).
    return -second / (2.0 * half * half * _semi_area(points))


def roll_damping_factor(span, area, taper, quarter_chord_sweep_deg=0.0, dihedral_deg=0.0, *,
                        kappa, panels_per_side=DEFAULT_PANELS_PER_SIDE, chords=None):
    """Return f3D = R_kappa / R_strip on the same planform (about 0.6-0.8 on the fleet)."""
    ratio = weissinger_roll_damping_ratio(span, area, taper, quarter_chord_sweep_deg, dihedral_deg,
                                          kappa=kappa, panels_per_side=panels_per_side, chords=chords)
    if chords is not None:
        half = _number(span, "span") / 2.0
        strip = strip_roll_damping_ratio(chords=_chord_points(chords, half))
    else:
        strip = strip_roll_damping_ratio(taper)
    return ratio / strip


def fit_kappa(lift_slope, span, area, taper, quarter_chord_sweep_deg=0.0, dihedral_deg=0.0, *,
              panels_per_side=DEFAULT_PANELS_PER_SIDE, chords=None):
    """Return kappa such that the lattice CLa equals lift_slope (on the surface's own area)."""
    return _fit(lift_slope, _lattice(span, area, taper, quarter_chord_sweep_deg, dihedral_deg,
                                     panels_per_side, chords))[0]


def _fit(lift_slope, build):
    """Safeguarded secant on CLa(kappa), started at KAPPA_FIT_START and kept in KAPPA_FIT_BRACKET.

    CLa(kappa) increases monotonically and is concave, so the secant converges from
    the start pair without leaving the bracket when the target is reachable. A step
    outside the bracket is clamped to the bound; if the bound still misses the target,
    the target is unreachable. Converged when |CLa - lift_slope| <= 1e-11 lift_slope.
    """
    target = _number(lift_slope, "lift_slope")
    low, high = KAPPA_FIT_BRACKET
    tolerance = KAPPA_FIT_RELATIVE_TOLERANCE * target
    k0, k1 = KAPPA_FIT_START
    lat0 = build(k0)
    f0 = lat0.lift_slope() - target
    if abs(f0) <= tolerance:
        return k0, lat0
    lat1 = build(k1)
    f1 = lat1.lift_slope() - target
    for _ in range(KAPPA_FIT_MAX_ITERATIONS):
        if abs(f1) <= tolerance:
            return k1, lat1
        if f1 == f0:
            break
        k2 = k1 - f1 * (k1 - k0) / (f1 - f0)
        if k2 < low or k2 > high:
            bound = low if k2 < low else high
            if k1 == bound:
                break
            k2 = bound
        lat2 = build(k2)
        f2 = lat2.lift_slope() - target
        if (k2 == low and f2 > tolerance) or (k2 == high and f2 < -tolerance):
            break
        k0, f0, k1, f1, lat1 = k1, f1, k2, f2, lat2
    raise ValueError(f"lift_slope {target:g} is not reachable by the lattice with kappa in "
                     f"[{low:g}, {high:g}] on this planform")


def surface_roll_damping(lift_slope, span, area, taper, quarter_chord_sweep_deg=0.0, dihedral_deg=0.0, *,
                         kappa, panels_per_side=DEFAULT_PANELS_PER_SIDE, chords=None):
    """Return lift_slope * R_kappa: the surface's Clp on its own area and span.

    kappa is required: a number uses that section slope; None fits kappa so the
    lattice CLa equals lift_slope (then the result equals the lattice Clp).
    """
    lift_slope = _number(lift_slope, "lift_slope")
    build = _lattice(span, area, taper, quarter_chord_sweep_deg, dihedral_deg, panels_per_side, chords)
    if kappa is None:
        _, lattice = _fit(lift_slope, build)
    else:
        lattice = build(_kappa(kappa))
    return lift_slope * (lattice.roll_damping() / lattice.lift_slope())


def refer_to_wing(surface_clp, *, surface_area, surface_span, wing_area, wing_span, dynamic_pressure_ratio=1.0):
    """Return eta (Sh/S)(bh/b)^2 Clp_h: a stabiliser's own-reference Clp on the wing's S and b."""
    surface_clp = _number(surface_clp, "surface_clp", sign="nonpositive")
    ratio = (_number(dynamic_pressure_ratio, "dynamic_pressure_ratio") * _number(surface_area, "surface_area")
             / _number(wing_area, "wing_area")
             * (_number(surface_span, "surface_span") / _number(wing_span, "wing_span")) ** 2)
    return surface_clp * ratio


# Named planforms for the CLI: (span m, area m^2, taper, quarter-chord sweep deg, dihedral deg, kappa),
# from the FWU-38 record's fleet table (app/data/aircraft reference fields and each generator's kappa).
PLANFORMS = {
    "Rectangular AR 5 (Ugly Stik)": (1.524, 0.464515, 1.0, 0.0, 0.0, 0.9),
    "Extra 300S": (1.6256, 0.479999, 0.5235521235521235, -0.56, 0.0, 0.9),
    "Extra 300 EP / Big Gasser": (1.029, 0.19052770548, 0.5291915354144079, 0.0, 0.0, 0.9),
    "Twin Porter": (1.6, 0.31944, 0.9803600654664484, 0.0, 0.0, 0.8775),
    "P-51D": (2.82, 1.372494, 0.4606842737094838, 0.09, 5.0, 0.86),
    "F4U (equivalent trapezoid)": (2.777778, 1.440571, 0.4949108424566319, 0.0, 0.0, 0.835),
    "Avanti S": (2.0, 0.702275, 0.5298309131387592, 14.94, 1.33, 0.95),
    "Turbo Lumber": (1.555, 0.327007, 1.0, 0.0, 1.977, 0.9),
    "MoonRunner X99": (2.1, 0.75, 0.3123359580050854, 21.612020405144687, 1.5, 0.9),
}


def main():
    print("FWU-38 kappa-Weissinger roll damping, one chordwise panel, "
          f"{DEFAULT_PANELS_PER_SIDE} sine-spaced panels per side")
    print(f"{'planform':30s} {'AR':>5s} {'taper':>6s} {'sweep':>6s} {'kappa':>6s} "
          f"{'CLa':>7s} {'Clp':>8s} {'R_kappa':>8s} {'R_strip':>8s} {'f3D':>6s}")
    for name, (span, area, taper, sweep, dihedral, kappa) in PLANFORMS.items():
        cla, clp = weissinger_derivatives(span, area, taper, sweep, dihedral, kappa=kappa)
        strip = strip_roll_damping_ratio(taper)
        print(f"{name:30s} {span * span / area:5.2f} {taper:6.3f} {sweep:6.2f} {kappa:6.3f} "
              f"{cla:7.4f} {clp:8.4f} {clp / cla:8.5f} {strip:8.5f} {clp / cla / strip:6.3f}")
    print("\nkappa sensitivity of R_kappa (Clp/CLa):")
    for name in ("Rectangular AR 5 (Ugly Stik)", "Extra 300S", "MoonRunner X99"):
        span, area, taper, sweep, dihedral, _ = PLANFORMS[name]
        values = [weissinger_roll_damping_ratio(span, area, taper, sweep, dihedral, kappa=k) for k in (0.85, 0.9, 1.0)]
        print(f"  {name:30s} kappa 0.85/0.90/1.00: " + " / ".join(f"{v:.5f}" for v in values)
              + f"  (1.00 vs 0.90: {100 * (values[2] / values[1] - 1):+.2f} %)")


if __name__ == "__main__":
    main()
