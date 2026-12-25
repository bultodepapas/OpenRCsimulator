"""Outer wing, flaps, ailerons, tailplane, elevators and their linkage. Model frame, metres; spans are projected half-spans.

Every hinged surface turns about the hinge line of geometry.json. Its nose is an arc round that line and the fixed skin ends in
two lips just ahead of it, so the joint stays a thin line at any deflection, as on the full-size aircraft. The tailplane follows
North American drawing 73-21001 (stabilizer assembly), tabs and tips AN 01-60-3 and AN 01-60JE-2, the servos and pushrods the
CARF 1:4.3 manual, pages 17 to 22.
"""
import parts_body as pb
import parts_wing as pw
from p51lib import *

HW, HS = W["span"] / 2, T["stab_half_span"]
IN = .0254 * S  # one full-size inch on the model
JOINT = .8210  # flap and aileron meet here (AN 01-60-3); the flight data's ends lie 2 cm to either side
END = .0010  # half the gap between two surfaces' ends
MIRROR = v3(-1, 1, 1)


class Law:
    """Upper and lower skin of a lifting surface over (span, z), with the distance to the edge of its tip."""

    def __init__(self, lims, base, tip, round_from, edge):
        """lims(s) -> le, te of the straight planform; base(s, f, c, law) -> camber, half thickness; tip: (s, le offset, te offset)."""
        self.lims, self.base, self.edge, self.start = lims, base, edge, round_from
        t = np.array(tip)
        self.lo, self.to = Curve(t[t[:, 1] >= 0][:, [0, 1]]), Curve(t[t[:, 2] >= 0][:, [0, 2]])
        s = np.linspace(round_from, t[-1, 0], 500)
        self.sl, self.st = (s, np.array([self.le(q) for q in s])), (s, np.array([self.te(q) for q in s]))
        self.end = t[-1, 0]

    def le(self, s):
        return self.lims(s)[0] + float(self.lo(s))

    def te(self, s):
        return self.lims(s)[1] - float(self.to(s))

    def out(self, z):
        """Span of the tip's edge at z."""
        s0, z0 = self.sl
        s1, z1 = self.st
        return min(float(np.interp(z, z0, s0)), float(np.interp(-z, -z1, s1)))

    def cap(self, s, z):
        """Rounds the thickness off towards the tip's edge, where it is zero."""
        if s <= self.start:
            return 1.0
        out = self.out(z)
        k = 1 - min(max((out - s) / max(min(self.edge, out - self.start), 1e-6), 0), 1)
        return math.sqrt(max(1 - k * k, 0))

    def y(self, s, z, up, table=half_thickness):
        s = min(max(s, 0), self.end)
        le, te = self.lims(s)
        c = te - le
        m, h = self.base(s, min(max((z - le) / c, 0), 1), c, table)
        return m + (h if up else -h) * self.cap(s, z)

    def normal(self, s, z, up, x=lambda s: s):
        a, b = max(s - .006, 0), min(s + .006, self.end - 1e-4)
        dx = (self.y(b, z, up, smooth_thickness) - self.y(a, z, up, smooth_thickness)) / (x(b) - x(a))
        dz = (self.y(s, z + .003, up, smooth_thickness) - self.y(s, z - .003, up, smooth_thickness)) / .006
        return unit(v3(-dx, 1, -dz) * (1 if up else -1))


def _wing_base(s, f, c, table):
    return 4 * W["camber_ratio"] * f * (1 - f) * c, table(f) * thickness_ratio(s) * chord(s)


# Tip outline traced from AN 01-60-3 page 30: offsets from the straight edges. The rear corner lies just outboard of the aileron.
WING = Law(lambda s: (le_z(s) - W["le_z_root"] - root_ext(s), le_z(s) - W["le_z_root"] + chord(s)), _wing_base,
           [(1.3467, 0, -1), (1.3640, .0032, -1), (1.3763, -1, 0), (1.3797, .0103, -1), (1.3851, -1, .0327), (1.3939, -1, .081), (1.4002, .034, -1),
            (1.4027, -1, .144), (1.4075, .058, -1), (1.4086, -1, .198), (1.41, .0785, .2285)], 1.350, .019)
_ST_LE, _ST_TE = (np.polyfit(*np.array([p for p in T["stab_planform"][k] if .083 < p[0] < .461]).T, 1) for k in ("le", "te"))


def _tail_hinge():
    """Station of the elevator hinge as p51d_model.gd _tail() places it."""
    f, pf = T["elevator_hinge_fraction"], T["stab_planform"]
    at = lambda s: [godot_monotone(pf[k], s) for k in ("le", "te")]
    return sum(a + f * (b - a) for a, b in (at(0.0), at(HS * T["elevator_horn"]["span_from_fraction"]))) / 2


TAIL_Z = _tail_hinge()
TAIL = Law(lambda s: (float(np.polyval(_ST_LE, s)) - TAIL_Z, float(np.polyval(_ST_TE, s)) - TAIL_Z),
           lambda s, f, c, table: (0.0, table(f) * T["stab_thickness"] * c / T["stab_root_chord"]),
           [(.4605, -1, 0), (.4660, 0, -1), (.4727, .0008, .0045), (.4848, .0058, .0190), (.4900, -1, .0370), (.4945, -1, .0640), (.4970, .0155, -1), (.4975, -1, .0790),
            (.5005, -1, .0990), (.5015, .0245, -1), (.5025, -1, .1210), (HS, .0356, .1449)], .4605, .011)


# ---- joints ---------------------------------------------------------------------------------------------------------------
class Joint:
    """Section of a hinged surface: hinge(s) -> z, y; lips at d(s, half thickness) ahead of it; gap along the skin; range of travel in degrees."""

    def __init__(self, law, hinge, lips, gap, travel, drop=0.0):
        self.law, self.hinge, self.lips, self.gap, self.travel, self.drop = law, hinge, lips, gap, travel, drop

    def at(self, s):
        """Hinge, and for the upper and lower side: lip distance, height of the lip and of the moving corner over the hinge."""
        hz, hy = self.hinge(s)
        r = abs(self.law.y(s, hz, True) - hy)
        out = []
        for up, d in zip((True, False), self.lips(r)):
            sg = 1 if up else -1
            out.append((d, (self.law.y(s, hz - d, up) - hy) * sg, (self.law.y(s, hz - d + self.gap, up) - hy) * sg))
        return hz, hy, out

    def arc(self, s, corner, n, more=0.0):
        """n points (z, y) round the front of the hinge between the lips (corner False) or the moving corners; ends excluded."""
        hz, hy, ((du, hu, cu), (dl, hl, cl)) = self.at(s)
        swept = max(math.hypot(du - self.gap, cu), math.hypot(dl - self.gap, cl)) + .55 * self.gap  # both corners pass here
        free = min(math.hypot(du, hu), math.hypot(dl, hl)) - .55 * self.gap  # and the nose passes both lips
        if corner:
            du, dl, hu, hl = du - self.gap, dl - self.gap, cu, cl
        a, b, ra, rb = math.atan2(hu, du), -math.atan2(hl, dl), math.hypot(du, hu), math.hypot(dl, hl)
        out = []
        for t in np.linspace(0, 1, n + 2)[1:-1]:
            q = lerp(a, b, t)
            r = lerp(ra, rb, t) + more
            if corner:
                r -= self.drop * float(smoothstep(0, .12, t))
                r -= max(r - free, 0) * float(smoothstep(0, .15, min(t, 1 - t)))
            else:
                r += max(swept - r, 0) * float(smoothstep(0, .15, min(t, 1 - t)))
            out.append((hz - r * math.cos(q), hy + r * math.sin(q)))
        return out


def wing_hinge(name):
    """Hinge line of a flap or aileron, as p51d_model.gd turns it: level in the wing's frame, at the camber line's mean height."""
    h = 1 - W[f"{name}_chord_fraction"]
    y = 2 * W["camber_ratio"] * h * (1 - h) * (chord(W[f"{name}_inner"]) + chord(W[f"{name}_outer"]))
    return lambda s: (le_z(s) - W["le_z_root"] + h * chord(s), y)


FLAP = Joint(WING, wing_hinge("flap"), lambda r: (.30 * r, .46 * r), .0016, (0, 47), .0006)
AILERON = Joint(WING, wing_hinge("aileron"), lambda r: (.48 * r, .48 * r), .0014, (-20, 20))
ELEVATOR = Joint(TAIL, lambda s: (0.0, 0.0), lambda r: (.0080, .0080), .0010, (-30, 20))
ARC = 11


def skin_line(law, s, zs, up):
    return [(z, law.y(s, z, up)) for z in zs]


def fixed_ring(law, s, joint=None, n=24, notch=None, wall=False):
    """Closed section (z, y): the leading edge, the upper skin to its lip, the cove and the lower skin. notch: z of a cut-out's wall."""
    a = 1 - np.cos(np.linspace(0, math.pi / 2, n + 1))
    le = law.le(s)
    if joint is None:
        a = .5 - .5 * np.cos(np.linspace(0, math.pi, n + ARC // 2 + 1))
        z = lerp(le, law.te(s), a)
        up, lo = skin_line(law, s, z, True), skin_line(law, s, z, False)
        return up[:-1] + [(z[-1], (up[-1][1] + lo[-1][1]) / 2)] + lo[-2:0:-1] if ARC % 2 else up + lo[-2:0:-1]
    hz, _hy, ((du, _h, _c), (dl, _h2, _c2)) = joint.at(s)
    k = 4  # the last points of each skin lie aft of a notch's wall
    ends = [min(hz - d, law.te(s) - .0002) for d in (du, dl)]
    cut = notch if notch is not None else None
    sides = []
    for up, e in zip((True, False), ends):
        z = lerp(le, e, a) if cut is None else np.concatenate([lerp(le, cut, 1 - np.cos(np.linspace(0, math.pi / 2, n - k + 1))), np.linspace(cut, e, k + 1)[1:]])
        sides.append(skin_line(law, s, z, up))
    arc = joint.arc(s, False, ARC, .0004)
    if wall:  # everything aft of the wall folds onto it
        yu, yl = sides[0][n - k][1], sides[1][n - k][1]
        y = np.linspace(yu, yl, 2 * k + ARC + 2)
        flat = [(cut, q) for q in y[1:-1]]
        return sides[0][:n - k + 1] + flat + sides[1][n - k:0:-1]
    return sides[0] + arc + sides[1][:0:-1]


def moving_ring(joint, s, n=9, aft=None, cut=False, balance=None):
    """Closed section of a hinged surface from the trailing edge over the top, round the nose and back. aft: z of a tab's front;
    cut: this section ends there; balance: z of the front of a balance ahead of the hinge."""
    law = joint.law
    hz, hy, ((du, _a, _b), (dl, _c, _d)) = joint.at(s)
    te, k = law.te(s), 3
    sides = []
    for up, d in ((True, du), (False, dl)):
        front = min(hz - d + joint.gap, te - .0004)
        z = np.linspace(front, te, n + 1) if aft is None else np.concatenate([np.linspace(front, aft, n - k + 1), np.linspace(aft, te, k + 1)[1:]])
        sides.append(skin_line(law, s, z, up))
    if cut:
        yu, yl = sides[0][n - k][1], sides[1][n - k][1]
        y = np.linspace(yu, yl, 2 * k + 1)
        for i in range(k):
            sides[0][n - k + 1 + i], sides[1][n - k + 1 + i] = (aft, y[i + 1]), (aft, y[2 * k - 1 - i])
    tip = [(sides[0][n][0], (sides[0][n][1] + sides[1][n][1]) / 2)]
    if balance is None:
        nose = joint.arc(s, True, ARC)
    else:  # flush skins forward to a rounded front
        r, m = .0035, (ARC - 3) // 2
        z = np.linspace(sides[0][0][0], balance + r, m + 1)[1:]
        u, l = skin_line(law, s, z, True), skin_line(law, s, z, False)
        nose = u + [(balance + r * .3, u[-1][1] * .72), (balance, (u[-1][1] + l[-1][1]) / 2), (balance + r * .3, l[-1][1] * .72)] + l[::-1]
    return tip + sides[0][n - 1::-1] + nose + sides[1][:n]


def clearance(joint, s, fixed, moving, degrees):
    """Smallest distance between two sections with the moving one turned."""
    hz, hy = joint.hinge(s)
    a = degrees * RAD
    m = np.array(moving) - (hz, hy)
    m = np.column_stack([m[:, 0] * math.cos(a) + m[:, 1] * math.sin(a), m[:, 1] * math.cos(a) - m[:, 0] * math.sin(a)]) + (hz, hy)  # positive: trailing edge down
    f = np.array(fixed)
    e = np.roll(f, -1, 0) - f
    d = resample(m, 900, True)[:, None] - f
    d -= np.clip((d * e).sum(2) / np.maximum((e * e).sum(1), 1e-18), 0, 1)[..., None] * e
    return float(np.sqrt((d ** 2).sum(2)).min())


def sections(law, x, rows, to=None):
    """Rows of (s, ring of (z, y) or (z, y, own s)) as points, in the frame `to`."""
    p = np.array([[(x(q[2] if len(q) > 2 else s), q[1], q[0]) for q in ring] for s, ring in rows], float)
    return p if to is None else apply(np.linalg.inv(to), p.reshape(-1, 3)).reshape(p.shape)


def tip_rows(law, s0, ring, kinds, n=10, arc=None):
    """Rows that carry the section `ring` at s0 out to the tip's edge along lines of constant z, so each line ends on the edge.
    kinds: per point, True or False for a point of the upper or lower skin, None for the mean of both, else its number in arc(s)."""
    front = arc(s0) if arc else None
    rows = []
    for t in np.linspace(0, 1, n + 1)[1:]:
        u, row = 1 - (1 - t) ** 2, []
        for (z, _y), k in zip(ring, kinds):
            s = lerp(s0, law.out(z if k is None or isinstance(k, bool) else front[0][0]), u)
            if k is None:
                row.append((z, (law.y(s, z, True) + law.y(s, z, False)) / 2, s))
            elif isinstance(k, bool):
                row.append((z, law.y(s, z, k), s))
            else:
                row.append((*arc(s)[k], s))
        rows.append((s0, row))
    return rows


def solid(law, x, rows, mat, to=None, caps=(True, True)):
    """Loft with the skins' exact normals attached."""
    m = Mesh()
    m.sharp = 32
    m.loft(sections(law, x, rows, to), mat, caps)
    at, n = [], []
    for s0, ring in rows:
        for z, y, *own in ring:
            s = own[0] if own else s0
            le, te = law.le(s), law.te(s)
            if z < le + .05 * (te - le) or z > te - .004 or law.cap(s, z) < .93:
                continue
            for up in (True, False):
                if abs(law.y(s, z, up) - y) < 1e-7:
                    at.append((x(s), y, z))
                    n.append(law.normal(s, z, up, x))
    at, n = np.array(at).reshape(-1, 3), np.array(n).reshape(-1, 3)
    if to is not None:
        at, n = apply(np.linalg.inv(to), at), n @ to[:3, :3]
    m.exact = at, n
    return m


def place(name, mesh, side, at, **kw):
    """Emit a right-hand part in the frame at(side); the two sides mirror each other in their own frames."""
    ob = emit(name, mesh if side > 0 else mesh.mirrored(), at(side), **kw)
    if hasattr(mesh, "exact") and len(mesh.exact[0]):
        f = v3(side, 1, 1)
        pb.shade(ob, pb.nearest(mesh.exact[0] * f / S, mesh.exact[1] * f), tol=2e-5)
    return ob


# ---- frames of the hinges -------------------------------------------------------------------------------------------------
def hinge_local(name):
    """Hinge frame in the right dihedral frame (p51d_model.gd _wings)."""
    h = wing_hinge(name)
    p, q = (v3(panel_x(s), h(s)[1], h(s)[0]) for s in (W[f"{name}_inner"], W[f"{name}_outer"]))
    d = q - p
    return frame((p + q) / 2, rot((0, 1, 0), math.atan2(-d[2], d[0])))


FLAP_F = hinge_local("flap")
AILERON_F = hinge_local("aileron")


def mirrored_frame(f):
    m = np.diag([-1.0, 1, 1, 1])
    return m @ f @ m


def flap_at(side):
    return wing_frame(side) @ (FLAP_F if side > 0 else mirrored_frame(FLAP_F))


def aileron_at(side):
    return wing_frame(side) @ (AILERON_F if side > 0 else mirrored_frame(AILERON_F))


def tail_at(_side=1):
    return frame((0, T["stab_y"], TAIL_Z), rot((1, 0, 0), T["stab_incidence_deg"] * RAD))


# ---- wing -----------------------------------------------------------------------------------------------------------------
TAB = (136.7 * IN, 174.2 * IN, 4.0 * IN)  # aileron tab: ends and chord (AN 01-60-3 plan, AN 01-60JE-2 table of travel)
SLIT = .0009


def wing_solids():
    """Right-hand fixed panels and surfaces: node suffix -> (mesh, frame)."""
    out = {}
    a, b = W["flap_inner"], W["flap_outer"]
    out["ahead_of_flap"] = solid(WING, panel_x, [(s, fixed_ring(WING, s, FLAP, 28)) for s in pw.spans(a, b, .07)], "skin_wing")
    out["between"] = solid(WING, panel_x, [(b, fixed_ring(WING, b, FLAP)), (JOINT, fixed_ring(WING, JOINT, FLAP)), (JOINT, fixed_ring(WING, JOINT, AILERON)),
                                           (W["aileron_inner"], fixed_ring(WING, W["aileron_inner"], AILERON))], "skin_wing")
    rows = [(s, fixed_ring(WING, s, AILERON)) for s in (W["aileron_inner"], .93, 1.02, 1.11, 1.21, 1.31, 1.345, W["aileron_outer"])]
    out["ahead_of_aileron"] = solid(WING, panel_x, rows, "skin_wing")
    s = W["aileron_outer"]
    ring = fixed_ring(WING, s, n=30)
    m = len(ring) // 2
    out["tip"] = solid(WING, panel_x, [(s, ring)] + tip_rows(WING, s, ring, [i <= m for i in range(len(ring))], 12), "skin_wing", caps=(True, False))
    return out


def tab_ring(law, s, front):
    """Tab let into the trailing edge: flush skins and a round front."""
    te = law.te(s)
    z = np.linspace(front + .0012, te, 6)
    u, l = skin_line(law, s, z, True), skin_line(law, s, z, False)
    mid = (u[0][1] + l[0][1]) / 2
    h = (u[0][1] - l[0][1]) / 2
    return [(te, (u[-1][1] + l[-1][1]) / 2)] + u[-2::-1] + [(front + .0003, mid + .66 * h), (front, mid), (front + .0003, mid - .66 * h)] + l[:-1]


def surface_with_tab(joint, x, spans, tab, mat, to, **kw):
    """Hinged surface with a tab opening. spans: stations; tab: inner end, outer end, chord."""
    ta, tb, c = tab
    law = joint.law
    front = lambda s: law.te(s) - c
    rows = []
    for s in sorted(set([*spans, ta, tb])):
        inside = ta < s < tb
        full, cut = (lambda s=s: (s, moving_ring(joint, s, aft=front(s) - SLIT, **kw))), (lambda s=s: (s, moving_ring(joint, s, aft=front(s) - SLIT, cut=True, **kw)))
        rows += [full(), cut()] if s == ta else [cut(), full()] if s == tb else [cut()] if inside else [full()]
    m = solid(law, x, rows, mat, to)
    t = solid(law, x, [(s, tab_ring(law, s, front(s))) for s in np.linspace(ta + SLIT, tb - SLIT, 6)], mat, to)
    return m, t, front


def join_solids(a, b):
    out = Mesh()
    out.sharp = a.sharp
    out.merge(a).merge(b)
    out.exact = np.vstack([a.exact[0], b.exact[0]]), np.vstack([a.exact[1], b.exact[1]])
    return out


def aileron():
    a, b = JOINT + END, W["aileron_outer"] - .0018
    m, t, front = surface_with_tab(AILERON, panel_x, [a, .95, 1.03, 1.19, 1.31, b], TAB, "skin_ctrl", AILERON_F)
    return join_solids(m, t), front


def flap_end(s, side):
    """End section of the flap. Its hinge sweeps forward, so a lowered flap slides inboard under the hinge and outboard above it:
    the end stands back by that distance. side: 1 at the outer end, -1 at the inner end."""
    hz, hy = FLAP.hinge(s)
    sweep, turn = FLAP_F[2, 0] / -FLAP_F[0, 0], FLAP.travel[1] * RAD
    ring = []
    for z, y in moving_ring(FLAP, s, 11):
        slide = max((y - hy) * side, 0) * math.sin(turn) + (0 if side > 0 else min(max(z - hz, 0), .03) * (1 - math.cos(turn)))
        ring.append((z, y, s - side * sweep * slide))
    return s, ring


def flap():
    a, b = W["flap_inner"] + .0015, JOINT - END - .0006
    rows = [(s, moving_ring(FLAP, s, 11)) for s in np.linspace(a, b, 8)[1:-1]]
    return solid(WING, panel_x, [flap_end(a, -1), *rows, flap_end(b, 1)], "skin_ctrl", FLAP_F)


# ---- tailplane ------------------------------------------------------------------------------------------------------------
NOTCH = (63.3 * IN, 70.1 * IN, -7.04 * IN)  # opening for the elevator's balance (73-21001): ends and front wall
BALANCE = (NOTCH[0] + .0011, NOTCH[1] - .0011, NOTCH[2] + .0012)
E_TAB = (.0920, .2990, 4.3 * IN)  # elevator tab: ends (AN 01-60-3 plan) and chord (0.75 in at 10 degrees)
E_IN = T["fin_thickness"] / 2 + .006


def stab():
    a, b, wall = NOTCH
    r = lambda s, w=False: (s, fixed_ring(TAIL, s, ELEVATOR, 24, wall, w))
    half = [r(0.0), r(.10), r(.20), r(.30), r(a), r(a, True), r(b, True), r(b), r(.4530), r(TAIL.start)]
    half += tip_rows(TAIL, TAIL.start, half[-1][1], [True] * 25 + list(range(ARC)) + [False] * 24, 11, lambda s: ELEVATOR.arc(s, False, ARC, .0004))
    x = lambda s: s
    right = solid(TAIL, x, half, "skin_tail_h")
    m = Mesh()
    m.sharp = 32
    g = sections(TAIL, x, half)
    m.loft(np.concatenate([(g * MIRROR)[:0:-1], g]), "skin_tail_h", (False, False))
    m.exact = np.vstack([right.exact[0], right.exact[0] * MIRROR]), np.vstack([right.exact[1], right.exact[1] * MIRROR])
    return m


def elevator():
    a, b, front = BALANCE
    ta, tb, c = E_TAB
    x = lambda s: s
    edge = lambda s: TAIL.te(s) - c
    # Outboard of the tab the last points of each skin keep the same places, so all sections match.
    ring = lambda s, cut=False, bal=None: (s, moving_ring(ELEVATOR, s, aft=edge(s) - SLIT if s < .47 else None, cut=cut, balance=bal))
    rows = [ring(E_IN), ring(ta), ring(ta, True), ring(.20, True), ring(tb, True), ring(tb), ring(a), ring(a, False, front), ring(b, False, front), ring(b)]
    rows += [ring(.4530), ring(TAIL.start)]
    rows += tip_rows(TAIL, TAIL.start, rows[-1][1], [None] + [True] * 9 + list(range(ARC)) + [False] * 9, 11, lambda s: ELEVATOR.arc(s, True, ARC))
    m = solid(TAIL, x, rows, "skin_elev", caps=(True, False))
    t = solid(TAIL, x, [(s, tab_ring(TAIL, s, edge(s))) for s in np.linspace(ta + SLIT, tb - SLIT, 6)], "skin_elev")
    return m, t, edge


# ---- seals, hinges, horns and pushrods --------------------------------------------------------------------------------------
def seal(m, joint, x, spans, to=None):
    """Dark strip under both lips: it closes the view into the joint, as the full-size aircraft's seals do."""
    rows = []
    for s in spans:
        hz, hy, ((du, hu, _), (dl, hl, _)) = joint.at(s)
        a, b = math.atan2(hu, du - joint.gap + .0001), -math.atan2(hl, dl - joint.gap + .0001)
        ra, rb = math.hypot(du, hu) - .0002, math.hypot(dl, hl) - .0002
        ea, eb = math.hypot(du - joint.gap, hu) + .0002, math.hypot(dl - joint.gap, hl) + .0002
        ring = [(hz - r * math.cos(q), hy + r * math.sin(q)) for q, r in ((a, ea), (math.atan2(hu, du) + .02, ra), (lerp(a, b, .3), ra), (lerp(a, b, .5), (ra + rb) / 2), (lerp(a, b, .7), rb), (-math.atan2(hl, dl) - .02, rb), (b, eb))]
        rows.append((s, ring))
    m.grid(sections(joint.law, x, rows, to), "dark")


def patch(m, law, x, s, z0, z1, width, up, mat="dark", lift=.0002, to=None, n=5, slope=0.0):
    """Rounded slot drawn on the skin; slope: change of span along it."""
    rows = []
    for t in np.linspace(0, 1, n + 4):
        z = lerp(z0, z1, t)
        k = min(t, 1 - t) * (z1 - z0) / (width / 2)
        w = width / 2 * math.sqrt(max(1 - max(1 - k, 0) ** 2, .02))
        c = s + slope * (z - (z0 + z1) / 2)
        rows.append([(x(q), law.y(q, z, up) + (lift if up else -lift), z) for q in (c - w, c, c + w)])
    g = np.array(rows)
    m.grid(g if to is None else apply(np.linalg.inv(to), g.reshape(-1, 3)).reshape(g.shape), mat)


def hinge_slot(m, joint, x, s, to=None):
    """Opening in the nose over a hinge bracket, seen from above and below."""
    hz, _hy, sides = joint.at(s)
    for up, (d, _h, _c) in zip((True, False), sides):
        patch(m, joint.law, x, s, hz - d + joint.gap, hz - d + joint.gap + .0046, .0050, up, lift=.00012, to=to, n=2)


def bracket(m, joint, x, s, to=None):
    """Hinge bracket: a steel tongue from the fixed structure into the slot, with its bolt."""
    hz, _hy, sides = joint.at(s)
    p = []
    for up, (d, _h, _c) in zip((True, False), sides):
        z = hz - d + joint.gap + .0012
        y = joint.law.y(s, z, up)
        p.append(v3(x(s), y - (.0001 if up else -.0001), z))
    m2 = Mesh()
    for q in p:
        m2.box(q, (.0018, .0011, .0052), "steel", .0003, seg=1)
        m2.tube([q + v3(-.0014, 0, .0008), q + v3(.0014, 0, .0008)], .0008, "steel", 6)
    m2.v = (apply(np.linalg.inv(to), m2.v) if to is not None else np.array(m2.v)).tolist()
    m.merge(m2)


def tab_gap(m, law, x, tab, front, to=None):
    """Dark strip at mid thickness behind the slit round a tab, with its three hinges."""
    ta, tb, _c = tab
    mid = lambda s, z: (law.y(s, z, True) + law.y(s, z, False)) / 2
    q = lambda s, z: (x(s), mid(s, z), z)
    g = [[q(s, front(s) - SLIT - .0010), q(s, front(s) + .0010)] for s in np.linspace(ta - .0006, tb + .0006, 7)]
    ends = [[[q(s, z) for s in (e - .0012, e + .0012)] for z in np.linspace(front(e) - SLIT, law.te(e) - .0012, 4)] for e in (ta, tb)]
    f = (lambda p: p) if to is None else (lambda p: apply(np.linalg.inv(to), np.array(p).reshape(-1, 3)).reshape(np.shape(p)))
    for h in (g, *ends):
        h = np.array(h)
        for lift in (.0004, -.0004):  # one sheet for each side
            m.grid(f(h + [0, lift, 0]), "dark")
    for s in (ta + .006, (ta + tb) / 2, tb - .006):
        z = front(s) - SLIT / 2
        patch(m, law, x, s, z - .0022, z + .0020, .0040, True, lift=.00012, to=to, n=1)
        m.tube(f([[x(s) - .0017, law.y(s, z, True) - .0001, z], [x(s) + .0017, law.y(s, z, True) - .0001, z]]), .0007, "steel", 6)


def horn(m, pin, foot, thick=.0020):
    """Glass-epoxy horn: a tapered plate in the hinge's plane from two feet on the skin (z, y) to the pin (z, y) at x."""
    x, y, z = pin
    r = .0036
    (z0, y0), (z1, y1) = foot
    up = 1 if y0 > y else -1
    tip = [(z + r * math.cos(a), y - up * r * math.sin(a)) for a in np.linspace(0, math.pi, 7)]
    ring = np.array([(z1, y1 + up * .002)] + tip + [(z0, y0 + up * .002)])
    m.loft([[(x + e, q[1], q[0]) for q in ring] for e in (-thick / 2, thick / 2)], "black")
    m.tube([(x - .0040, y, z), (x + .0040, y, z)], .0010, "steel", 8)


def pushrod(a, b):
    """Threaded steel rod with a clevis on the horn pin b and a ball link at the servo end a; origin at b."""
    m = Mesh()
    m.sharp = 35
    d = np.asarray(a, float) - b
    n = np.linalg.norm(d)
    u = d / n
    w = np.cross((1, 0, 0), u)
    o = np.zeros(3)
    basis = np.column_stack([(1, 0, 0), w, u])
    for s in (-1, 1):  # fork over the horn
        m.box(u * .0075 + v3(s * .0022, 0, 0), (.0012, .0046, .0200), "steel", .0005, basis, seg=1)
    m.box(u * .0180, (.0056, .0046, .0050), "steel", .0008, basis, seg=1)
    m.tube([u * .020, u * .0245], .0022, "steel", 6)
    m.tube([u * .022, d - u * .004], .0013, "steel", 8, caps=(True, True))
    m.tube([d - u * .0105, d - u * .003], .0023, "black", 8)
    m.tube([d - v3(.0024, 0, 0), d + v3(.0024, 0, 0)], .0031, "black", 10)
    return m


def point(name, p, matrix):
    """An empty: the app reads the linkage's fixed points from the scene."""
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_size = .01
    m = np.asarray(matrix) @ frame(p)
    ob.matrix_world = C4 @ Matrix(m) @ C4.inverted()
    bpy.context.scene.collection.objects.link(ob)


class Link:
    """Servo and pushrod in a hinge frame's own plane: pin and pivot are (z, y) from the hinge line."""

    def __init__(self, s, pin, pivot, arm):
        self.s, self.pin, self.pivot, self.arm = s, v3(*pin), v3(*pivot), v3(*arm)

    def points(self, x):
        p = lambda q: v3(x, q[1], q[0])
        return p(self.pin), p(self.pivot + self.arm), p(self.pivot)


def wing_link(joint, s, z_pivot, below, lead, arm, lean):
    """The horn stands `below` out of the lower skin, `lead` aft of the hinge line; the arm hangs from a servo inside the wing."""
    hz, hy = joint.hinge(s)
    low = lambda z: WING.y(s, hz + z, False) - hy
    return Link(s, (lead, low(lead) - below), (z_pivot, low(z_pivot) + arm * math.cos(lean) + .0065), (arm * math.sin(lean), -arm * math.cos(lean)))


L_AILERON = wing_link(AILERON, .985, -.112, .013, .0010, .0200, 0.0)
L_FLAP = wing_link(FLAP, .600, -.122, .010, .0100, .0230, 23 * RAD)
_low = lambda z: TAIL.y(.089, z, False)
L_ELEVATOR = Link(.089, (.0010, _low(.001) - .0150), (-.0520, -.0010), (0, -.0240))


def local_x(f, joint, s):
    hz, hy = joint.hinge(s)
    return float(apply(np.linalg.inv(f), [(panel_x(s), hy, hz)])[0][0])


def span_x(x):
    """Inverse of panel_x."""
    a, b = panel_x(0.0), panel_x(1.0)
    return float((x - a) / (b - a))


def fittings():
    """Static metal and dark parts: right wing, tailplane."""
    wing, tail = Mesh(), Mesh()
    wing.sharp = tail.sharp = 35
    seal(wing, FLAP, panel_x, np.linspace(W["flap_inner"] + .0005, JOINT - .0003, 8))
    seal(wing, AILERON, panel_x, [JOINT + .0003, .95, 1.1, 1.25, W["aileron_outer"] - .0003])
    for s in FLAP_HINGES:
        bracket(wing, FLAP, panel_x, s)
    for s in AILERON_HINGES:
        bracket(wing, AILERON, panel_x, s)
    for link, joint, f in ((L_FLAP, FLAP, FLAP_F), (L_AILERON, AILERON, AILERON_F)):
        b, a, c = apply(f, link.points(local_x(f, joint, link.s)))
        q = lerp(a, b, np.linspace(0, 1, 200)[:, None])  # the rod passes the lower skin here
        k = int(np.argmax([y < WING.y(span_x(x), z, False) for x, y, z in q]))
        slope = (span_x(a[0]) - span_x(b[0])) / (a[2] - b[2])
        patch(wing, WING, panel_x, span_x(q[k, 0]) + .001 * slope, q[k, 2] - .015, q[k, 2] + .013, .0056, False, slope=slope)
        cover = [(span_x(c[0]) + ds, c[2] + dz) for ds, dz in HATCH_SCREWS]
        for s, z in cover:
            screw(wing, WING, panel_x, s, z, False)
        print("P51 servo cover screws (span, z):", np.round(cover, 4).tolist())
    x = lambda s: s
    one = Mesh()
    seal(one, ELEVATOR, x, [E_IN, .1, .2, .3, NOTCH[0]])
    seal(one, ELEVATOR, x, [NOTCH[1], .455, *np.linspace(.47, TAIL.out(-.008) - .0022, 6)])
    for s in ELEVATOR_HINGES:
        bracket(one, ELEVATOR, x, s)
    a, b, wall = NOTCH
    y = lambda s, z, k: k * .0004
    for k in (1, -1):  # behind the gap round the balance
        one.grid([[(s, k * .0004, z) for z in (wall - .0002, wall + .0030)] for s in (a, b)], "dark")
        for s0, s1 in ((a, a + .0024), (b - .0024, b)):
            one.grid([[(s, k * .0004, z) for s in (s0, s1)] for z in (wall, -.0085)], "dark")
    patch(one, TAIL, x, L_ELEVATOR.s, L_ELEVATOR.pivot[0] - .018, L_ELEVATOR.pivot[0] + .014, .0052, False)
    for ds in (-.0055, .0355):
        for dz in (-.037, .015):
            screw(one, TAIL, x, L_ELEVATOR.s + ds, L_ELEVATOR.pivot[0] + dz, False)
    tail.merge(one).merge(one.mirrored())
    return wing, tail


FLAP_HINGES = (.150, .470, .800)
AILERON_HINGES = (.838, 1.085, 1.352)
ELEVATOR_HINGES = (.060, 35.25 * IN, 72.0 * IN)
HATCH_SCREWS = ((.0255, .0170), (.0255, -.0520))  # one screw at each end of the CARF servo cover (51 x 76 mm)


def screw(m, law, x, s, z, up):
    n = law.normal(s, z, up, x)
    p = v3(x(s), law.y(s, z, up), z)
    m.lathe([(-.0003, .0019), (.00025, .0019), (.0003, .0015), (.0003, .0001)], "steel", origin=p, axis=n, n=10)


def moving_fittings(front_a, front_e):
    """Horns, hinge openings and tab hardware that turn with each surface, in its hinge frame."""
    out = {}
    m = Mesh()
    for s in FLAP_HINGES:
        hinge_slot(m, FLAP, panel_x, s, FLAP_F)
    b, _a, _c = L_FLAP.points(local_x(FLAP_F, FLAP, L_FLAP.s))
    foot = lambda joint, s, z: (z, joint.law.y(s, joint.hinge(s)[0] + z, False) - joint.hinge(s)[1])
    horn(m, b, (foot(FLAP, L_FLAP.s, .0005), foot(FLAP, L_FLAP.s, .0260)))
    out["flap"] = m
    m = Mesh()
    for s in AILERON_HINGES:
        hinge_slot(m, AILERON, panel_x, s, AILERON_F)
    b, _a, _c = L_AILERON.points(local_x(AILERON_F, AILERON, L_AILERON.s))
    horn(m, b, (foot(AILERON, L_AILERON.s, -.0010), foot(AILERON, L_AILERON.s, .0220)))
    tab_gap(m, WING, panel_x, TAB, front_a, AILERON_F)
    out["aileron"] = m
    one = Mesh()
    x = lambda s: s
    for s in ELEVATOR_HINGES:
        hinge_slot(one, ELEVATOR, x, s)
    b, _a, _c = L_ELEVATOR.points(L_ELEVATOR.s)
    horn(one, b, (foot(ELEVATOR, L_ELEVATOR.s, -.0030), foot(ELEVATOR, L_ELEVATOR.s, .0200)))
    tab_gap(one, TAIL, x, E_TAB, front_e)
    # Tab rod: it leaves the elevator through a fairing and pushes a small horn on the tab (walkaround photographs).
    s = lerp(E_TAB[0], E_TAB[1], .62)
    z = front_e(s)
    top = lambda z: TAIL.y(s, z, True)
    one.box((s, top(z - .020) + .0006, z - .020), (.0050, .0034, .0220), "steel", .0012, rot((1, 0, 0), 4 * RAD))
    one.tube([(s, top(z - .014) + .0022, z - .014), (s, top(z) + .0062, z + .0035)], .0009, "steel", 6)
    one.box((s, top(z + .004) + .0026, z + .0045), (.0016, .0080, .0070), "steel", .0006)
    m = Mesh()
    m.merge(one).merge(one.mirrored())
    out["elevator"] = m
    for m in out.values():
        m.sharp = 35
    return out


def servo_arm():
    """Elevator servo arm in the hatch slot; origin on the servo's shaft, drawn hanging down."""
    m = Mesh()
    m.sharp = 35
    y = float(L_ELEVATOR.arm[1])
    ring = [(.0045, .0), (.0036, y * .5), (.0028, y - .001), (.0015, y - .0032), (-.0015, y - .0032), (-.0028, y - .001), (-.0036, y * .5), (-.0045, 0), (0, .0045)]
    m.loft([[(e, q, z) for z, q in ring] for e in (-.0012, .0012)], "black")
    m.tube([(-.0030, y, 0), (.0030, y, 0)], .0012, "steel", 8)
    return m


def report():
    """Smallest gap of each joint over its travel (section by section)."""
    for name, joint, stations, kw in (("flap", FLAP, (.14, .4, .8), {}), ("aileron", AILERON, (.83, 1.1, 1.37), {}), ("elevator", ELEVATOR, (.05, .25, .39, .46, .49), {})):
        worst = min((clearance(joint, s, fixed_ring(joint.law, s, joint, **kw), moving_ring(joint, s), a), s, a) for s in stations for a in np.linspace(*joint.travel, 8))
        print(f"P51 {name} joint: gap {worst[0] * 1000:.2f} mm at span {worst[1]:.2f}, {worst[2]:.0f} deg")
        assert worst[0] > .0005, name


def build():
    report()
    solids = wing_solids()
    ail, front_a = aileron()
    el, el_tab, front_e = elevator()
    fl = flap()
    wing_static, tail_static = fittings()
    moving = moving_fittings(front_a, front_e)
    for side in (1, -1):
        name = "right" if side > 0 else "left"
        for key, mesh in solids.items():
            ob = place(f"wing_{name}_{key}", mesh, side, wing_frame)
            if key == "ahead_of_flap":
                pb.carve(ob, pw.well_cutter(side))
                pb.shade(ob, pb.nearest(mesh.exact[0] * v3(side, 1, 1) / S, mesh.exact[1] * v3(side, 1, 1)), tol=2e-5)
        place(f"aileron_{name}", ail, side, aileron_at)
        place(f"flap_{name}", fl, side, flap_at)
        place(f"elevator_{name}", el, side, tail_at)
        place(f"elevator_tab_{name}", el_tab, side, tail_at)
        place(f"wing_{name}_fittings", wing_static, side, wing_frame, closed=False)
        place(f"horn_aileron_{name}", moving["aileron"], side, aileron_at, closed=False)
        place(f"horn_flap_{name}", moving["flap"], side, flap_at, closed=False)
        for key, link, joint, f, at in (("aileron", L_AILERON, AILERON, AILERON_F, aileron_at), ("flap", L_FLAP, FLAP, FLAP_F, flap_at)):
            b, a, c = (p * v3(side, 1, 1) for p in link.points(local_x(f, joint, link.s)))
            emit(f"rod_{key}_{name}", pushrod(a, b), at(side) @ frame(b))
            point(f"arm_{key}_{name}", a, at(side))
            point(f"servo_{key}_{name}", c, at(side))
    place("stab", stab(), 1, tail_at)
    place("stab_fittings", tail_static, 1, tail_at, closed=False)
    place("horn_elevator", moving["elevator"], 1, tail_at, closed=False)
    b, a, c = L_ELEVATOR.points(L_ELEVATOR.s)
    rods, arms = Mesh(), Mesh()
    rods.sharp = arms.sharp = 35
    for s in (1, -1):
        x = v3(s * L_ELEVATOR.s, 0, 0)
        rods.merge(pushrod(a, b), frame(x))
        arms.merge(servo_arm(), frame(x))
    zero = v3(0, 1, 1)
    emit("rod_elevator", rods, tail_at() @ frame(b * zero))
    emit("arm_elevator", arms, tail_at() @ frame(c * zero))
    point("pin_elevator", a * zero, tail_at())
