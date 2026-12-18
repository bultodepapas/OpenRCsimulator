"""FWU-45 reduced steady-spin model (research prototype, stdlib only; not a generator, not the runtime law).

Mirrors the loads of app/physics/aero.gd _local_loads for one airplane file at a prescribed state:
  - wing: 3 equal-area strips per side (AircraftData.station_ys), the file's wing_polar table (linear interpolation of
    its rows; the runtime uses a shape-preserving cubic, so values between rows differ slightly), attached base
    CL = (first-row CL / first-row angle)·α instead of the induced map, profile CD + attached share of k·CL²,
    wing_separated_force_offset couple;
  - free horizontal tail with downwash from mean(Vp·CL), split elevator camber (tail_lift), legacy fin;
  - body: today's keys (fleet.old_law) or the FWU-41 station law (fleet.make_body) with local velocity.
Candidate terms (FWU-45), each off by default:
  wake_q   wing wake dynamic-pressure deficit on the tail pieces (Silverstein-Katzoff TR 648 form, cd -> section CD)
  shield   horizontal-tail wake on the fin pieces (same law, source = stabiliser)
  body41   FWU-41 body law instead of today's body keys
  shadow   alternative to shield: the TP-1009 (fig. 18) stabiliser wake band, flow angle at the stabiliser +-15 deg,
           drawn from the stabiliser leading edge (upper line) and trailing edge (lower line); dead air inside, cos^2
           edges 5 deg wide, gated by the stabiliser's geometric stall (tail limits); fin sampled over its chord (pieces' roots read as quarter-chord points, E)
  gyro     propeller angular momentum h = I_p·omega_idle along +x
  rotpitch sensitivity probe, not a law: the FASER rotary-balance pitch increment dCm = -k(alpha)·(Omega b/2V)^2,
           k = 0.45, 0.28, 1.0, 1.0 at alpha 15, 25, 34, 50 deg (Owens/Denham 2016 fig. 25, read from the figure)
Frames: LE frame [x_aft, y_right, z_up]; body FRD about the CG. Steady spin = rotation about the velocity vector
(zero helix), so omega = Omega·v_hat; residual = aero moment − omega × (I·omega) (− omega × h with gyro).
"""
import json
import math
import os
import sys

ROOT = os.getcwd()
sys.path.insert(0, os.path.join(ROOT, 'research/fixed-wing-unification/fwu41'))
import fleet  # noqa: E402  (FWU-41 loader: mass, CG, inertia from the inventory; body station law)

RHO = 1.225
N_SIDE = 3


def val(q):
    return q['value'] if isinstance(q, dict) and 'value' in q else q


def station_ys(span, cr, ct, n=N_SIDE):
    h = span / 2.0
    slope = (ct - cr) / h
    if abs(slope) < 1e-12:  # rectangular: equal strips
        c = [(k + 0.5) / n * h for k in range(n)]
        ys = [-v for v in reversed(c)] + c
        return ys, [cr] * len(ys)
    area = lambda y: cr * y + slope * y * y / 2.0
    mom = lambda y: cr * y * y / 2.0 + slope * y ** 3 / 3.0
    total = area(h)
    c, y0 = [], 0.0
    for k in range(n):
        t = total * (k + 1) / n
        y1 = h if k == n - 1 else (-cr + math.sqrt(cr * cr + 2.0 * slope * t)) / slope
        c.append((mom(y1) - mom(y0)) / (area(y1) - area(y0)))
        y0 = y1
    ys = [-v for v in reversed(c)] + c
    chords = [cr + slope * abs(y) for y in ys]
    return ys, chords


def smooth(x):
    x = 0.0 if x <= 0.0 else (1.0 if x >= 1.0 else x)
    return x * x * (3.0 - 2.0 * x)


def sep_fraction(alpha):
    a = abs(alpha)
    if a > math.pi / 2:
        a = math.pi - a
    lin = a / (math.pi / 2)
    if lin < 1 / 6:
        t = max(0.0, lin) * 6
        return (2 * t * t - t ** 3) / 6
    if lin <= 2 / 3:
        return lin
    t = 3 * lin - 2
    return (2 + t + t * t - t ** 3) / 3


class Airplane:
    def __init__(self, stem):
        self.stem = stem
        ac = fleet.load(stem)
        self.ac = ac
        d = ac['d']
        ref = d['reference']
        a = d['aero']
        s = a['surfaces']
        co = {k: val(v) for k, v in a['coefficients'].items()}
        env = a['envelope']
        self.S, self.b, self.c = ac['S'], ac['b'], ac['c']
        self.m, self.cg = ac['m'], ac['cg']
        self.I = [[ac['Ixx'], 0.0, -ac['Ixz']], [0.0, ac['Iyy'], 0.0], [-ac['Ixz'], 0.0, ac['Izz']]]
        self.arp = val(ref['aero_reference_point'])
        cr = val(ref.get('root_chord', ref['mean_chord']))
        ct = val(ref.get('tip_chord', ref['mean_chord']))
        self.ys, self.chords = station_ys(self.b, cr, ct)
        self.root_chord = cr
        self.CD0, self.k, self.CLa, self.CL0 = co['CD0'], co['k_induced'], co['CLa'], co['CL0']
        self.CD90 = val(env['CD90'])
        polar = a.get('wing_polar')
        if polar:
            self.pos = self._rows(val(polar['positive']))
            self.neg = self._rows(val(polar['negative']))
        else:  # legacy blend: synthesize rows from the attached line and the flat plate (a1 at CL_max)
            self.pos = self.neg = None
            self.clmax = val(env['CL_max'])
            self.width = math.radians(val(env['stall_blend_width']))
        self.slope0 = (self.pos[0][1] / self.pos[0][0]) if self.pos else self.CLa
        self.sep_offset = val(s.get('wing_separated_force_offset', 0.0)) or 0.0
        self.attached_limit = math.radians(val(s['attached_limit']))
        self.tl_limit = math.radians(val(s['tail_local_limit']))
        self.tl_end = math.radians(val(s['tail_stall_end']))
        self.tCD0, self.tk, self.tCD90 = val(s['tail_CD0']), val(s['tail_k']), val(s['tail_CD90'])
        h = {k: val(v) for k, v in s['horizontal'].items()}
        v = {k: val(v) for k, v in s['vertical'].items()}
        grad = h.get('downwash_gradient', 0.0)
        keep = 1.0 - grad
        self.h = dict(area=h['area'], pos=h['position'], free_slope=h['lift_slope'] / keep,
                      tau=h['control_effectiveness'] * keep, per_cl=grad / self.CLa,
                      inc=keep * h['incidence'], camber=h['control_effectiveness'] * keep * h.get('elevator_camber_fraction', 0.0))
        self.v = dict(area=v['area'], pos=v['position'], slope=v['lift_slope'], ce=v['control_effectiveness'],
                      inc=v.get('incidence', 0.0))
        self.surf = {k: val(x) for k, x in s.items() if not isinstance(val(x), dict)}
        thr = d['controls']['max_throw']
        self.throw = {k: math.radians(val(x)) for k, x in thr.items()}
        prop = d.get('propulsion', {}).get('propeller', {})
        self.prop_I = val(prop.get('rotating_inertia', 0.0)) or 0.0
        self.pieces = [{k: val(x) for k, x in p.items()} for p in val(prop.get('slipstream', {}).get('pieces', []))] \
            if prop.get('slipstream') else []
        self.body41 = None

    @staticmethod
    def _rows(flat):
        return [(math.radians(flat[i]), flat[i + 1], flat[i + 2], flat[i + 3]) for i in range(0, len(flat), 4)]

    def polar(self, alpha):
        """[CL, profile CD, attached fraction] at a section-plane angle; even/odd like WingPolar._evaluate."""
        side = 1.0 if alpha >= 0.0 else -1.0
        a = abs(alpha)
        if a > math.pi / 2:  # periodic flat plate beyond 90 deg
            return 0.5 * self.CD90 * math.sin(2 * alpha), self.CD0 + self.CD90 * math.sin(alpha) ** 2, 0.0
        rows = self.pos if side > 0 else self.neg
        if rows is None:  # legacy smoothstep blend
            a1 = self.clmax / self.CLa
            w = smooth((a - a1) / self.width)
            base = self.CLa * a
            cl = (1 - w) * base + w * 0.5 * self.CD90 * math.sin(2 * a)
            return side * cl, self.CD0 + w * self.CD90 * math.sin(a) ** 2, 1 - w
        if a <= rows[0][0]:
            return side * self.slope0 * a, self.CD0, 1.0
        for (x0, c0, d0, f0), (x1, c1, d1, f1) in zip(rows, rows[1:]):
            if a <= x1:
                t = (a - x0) / (x1 - x0)
                return side * (c0 + t * (c1 - c0)), d0 + t * (d1 - d0), f0 + t * (f1 - f0)
        return 0.0, self.CD0 + self.CD90, 0.0


def arm(le, cg):
    return (-(le[0] - cg[0]), le[1] - cg[1], -(le[2] - cg[2]))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def tail_lift(eff, slope, limit, span, cd90, camber):
    ang = eff - camber
    ang = (ang + math.pi) % (2 * math.pi) - math.pi
    bl = smooth((abs(ang) - limit) / span)
    cl = (1 - bl) * slope * eff + bl * 0.5 * cd90 * math.sin(2 * ang)
    if camber != 0.0 and bl > 0.0:
        fw = max(0.0, math.cos(ang))
        cl += bl * slope * camber * fw * fw
    return cl


def surface(flow, r, area, cl, cd, vertical, q_scale=1.0):
    n = flow[1] if vertical else flow[2]
    ps = math.hypot(flow[0], n)
    if ps == 0.0:
        return [0.0] * 6
    fs = -0.5 * RHO * ps * area * cd * q_scale
    fx, fy, fz = flow[0] * fs, (n * fs if vertical else 0.0), (0.0 if vertical else n * fs)
    lift = 0.5 * RHO * ps * ps * area * cl * q_scale
    fx += lift * n / ps
    if vertical:
        fy -= lift * flow[0] / ps
    else:
        fz -= lift * flow[0] / ps
    m = cross(r, (fx, fy, fz))
    return [fx, fy, fz, m[0], m[1], m[2]]


def wake_deficit(src_le, src_flow, chord, cd, point_le, cg, eps=0.0):
    """TR 648 eqs. (5)-(7) with cd0 -> section CD and an initial half-width c·|sin a|/2 (E). Returns q loss fraction.
    The wake leaves src_le along the local air direction (−flow), rotated nose-down by the downwash angle eps."""
    fx, fz = src_flow[0], src_flow[2]
    sp = math.hypot(fx, fz)
    if sp == 0.0 or cd <= 0.0:
        return 0.0
    # air direction in body x-z (x fwd, z down) is −flow; rotate by downwash (air turned down = +z component)
    th = math.atan2(-fz, -fx)
    th += -eps if fx > 0.0 else eps  # turn the aft-going air toward +z (down) by the downwash angle
    dx, dz = math.cos(th), math.sin(th)
    ps, pp = arm(src_le, cg), arm(point_le, cg)
    rx, rz = pp[0] - ps[0], pp[2] - ps[2]
    along = rx * dx + rz * dz
    if along <= 0.0:
        return 0.0
    perp = abs(rx * dz - rz * dx)
    xc = along / chord
    sina = abs(fz) / sp
    zeta = chord * math.sqrt((0.68 ** 2) * cd * (xc + 0.15) + (0.5 * sina) ** 2)
    dq0 = min(1.0, 2.42 * math.sqrt(cd) / (xc + 0.3))
    if perp >= zeta:
        return 0.0
    return dq0 * math.cos(math.pi * perp / (2 * zeta)) ** 2


def fin_points(ap, n=6):
    """Fin sample points (LE frame) and weights from the slipstream pieces, else the fin centroid ± half height."""
    pts = []
    for p in ap.pieces:
        if p.get('surface') != 'vertical':
            continue
        root, sd, span, ch = p['root'], p['span_dir'], p['span'], p['chords']
        for k in range(n):
            t = (k + 0.5) / n
            c = ch[0] + t * (ch[1] - ch[0])
            pts.append(((root[0], 0.0, root[2] + sd[2] * span * t), c * span / n))
    if not pts:
        x, _, z = ap.v['pos']
        hh = math.sqrt(ap.v['area'] / 1.5)
        for k in range(n):
            pts.append(((x, 0.0, z - hh / 2 + hh * (k + 0.5) / n), 1.0))
    return pts


def shadow_fraction(ap, flow_tail, n_span=6, n_chord=4, edge=math.radians(5.0)):
    """Area-weighted fraction of the fin inside the stabiliser wake band (TP-1009 fig. 18 geometry)."""
    hp = [p for p in ap.pieces if p.get('surface') == 'horizontal']
    vp = [p for p in ap.pieces if p.get('surface') == 'vertical']
    if not hp or not vp:
        return 0.0
    c_h = hp[0]['chords'][0]
    x_h, z_h = hp[0]['root'][0], hp[0]['root'][2]
    le, te = x_h - 0.25 * c_h, x_h + 0.75 * c_h
    # flow angle at the stabiliser, measured up-aft from the body x axis in the x-z plane (air moves aft and up)
    a_t = math.atan2(flow_tail[2], flow_tail[0])
    tot = sh = 0.0
    for p in vp:
        root, sd, span, ch = p['root'], p['span_dir'], p['span'], p['chords']
        for k in range(n_span):
            t = (k + 0.5) / n_span
            c = ch[0] + t * (ch[1] - ch[0])
            z = root[2] + sd[2] * span * t - z_h
            for j in range(n_chord):
                x = root[0] - 0.25 * c + c * (j + 0.5) / n_chord
                wgt = c * span / n_span / n_chord
                tot += wgt
                if z <= 0.0:  # below the stabiliser: shielded only for flow from above (not modelled here)
                    continue
                up = math.atan2(z, x - le) if x > le else math.pi / 2   # angle of the point seen from the LE
                lo = math.atan2(z, x - te) if x > te else math.pi / 2   # seen from the TE
                inside_upper = smooth(((a_t + math.radians(15)) - up) / edge + 0.5)
                inside_lower = smooth((lo - (a_t - math.radians(15))) / edge + 0.5)
                sh += wgt * inside_upper * inside_lower
    # dead air only behind a separated stabiliser: gate on its geometric flow angle over the tail stall range
    gate = smooth((abs(a_t) - ap.tl_limit) / (ap.tl_end - ap.tl_limit))
    return gate * sh / tot if tot else 0.0


def loads(ap, alpha, beta, omega_hat, de, dr, opts=(), V=15.0, rpm=2800.0, w_body=None):
    """Body-axis [Fx,Fy,Fz,L,M,N] about the CG (N, N·m) at airspeed V, rotation about the velocity vector."""
    vh = (math.cos(alpha) * math.cos(beta), math.sin(beta), math.sin(alpha) * math.cos(beta))
    Om = omega_hat * 2.0 * V / ap.b
    w = tuple(Om * x for x in vh) if w_body is None else tuple(w_body)
    v = tuple(V * x for x in vh)
    tot = [0.0] * 6
    ra = arm(ap.arp, ap.cg)
    wake_v = 0.0
    root_cd, root_flow = 0.0, None
    for i, (y, ch) in enumerate(zip(ap.ys, ap.chords)):
        r = (ra[0], ra[1] + y, ra[2])
        f = tuple(v[j] + cross(w, r)[j] for j in range(3))
        ang = math.atan2(f[2], f[0])
        cl, cdp, att = ap.polar(ang)
        cd = cdp + att * ap.k * cl * cl
        ps = math.hypot(f[0], f[2])
        A = ap.S / len(ap.ys)
        fs = -0.5 * RHO * ps * A * cd
        L = 0.5 * RHO * ps * ps * A * cl
        fx = f[0] * fs + (L * f[2] / ps if ps else 0.0)
        fz = f[2] * fs - (L * f[0] / ps if ps else 0.0)
        m = cross(r, (fx, 0.0, fz))
        my = m[1]
        if ap.sep_offset and att < 1.0:
            my += ap.sep_offset * (1 - att) * sep_fraction(ang) * ch * fz
        for j, x in enumerate((fx, 0.0, fz, m[0], my, m[2])):
            tot[j] += x
        wake_v += ps * cl / len(ap.ys)
        if abs(y) == min(abs(t) for t in ap.ys):
            root_cd += 0.5 * cd
            root_flow = f
    # horizontal tail
    h = ap.h
    rh = arm(h['pos'], ap.cg)
    fh = tuple(v[j] + cross(w, rh)[j] for j in range(3))
    sp = math.hypot(fh[0], fh[2])
    eps = math.atan2(h['per_cl'] * wake_v, sp) if wake_v else 0.0
    eff = math.atan2(fh[2], fh[0]) - eps + h['tau'] * de + h['inc']
    eff = (eff + math.pi) % (2 * math.pi) - math.pi
    camber = h['camber'] * de
    clh = tail_lift(eff, h['free_slope'], ap.tl_limit, ap.tl_end - ap.tl_limit, ap.tCD90, camber)
    cdh = ap.tCD0 + ap.tk * clh * clh + ap.tCD90 * math.sin(eff) ** 2
    wing_src = (ap.root_chord / 2.0, 0.0, ap.arp[2])
    qh = 1.0
    if 'wake_q' in opts:
        qh = 1.0 - wake_deficit(wing_src, root_flow, ap.root_chord, root_cd, h['pos'], ap.cg, eps)
    th = surface(fh, rh, h['area'], clh, cdh, False, qh)
    # fin
    fv = ap.v
    rv = arm(fv['pos'], ap.cg)
    ff = tuple(v[j] + cross(w, rv)[j] for j in range(3))
    effv = math.atan2(ff[1], ff[0]) + fv['ce'] * dr + fv['inc']
    effv = (effv + math.pi) % (2 * math.pi) - math.pi
    clv = tail_lift(effv, fv['slope'], ap.tl_limit, ap.tl_end - ap.tl_limit, ap.tCD90, 0.0)
    cdv = ap.tCD0 + ap.tk * clv * clv + ap.tCD90 * math.sin(effv) ** 2
    qv = 1.0
    if 'wake_q' in opts or 'shield' in opts:
        pts = fin_points(ap)
        wsum = sum(wt for _, wt in pts)
        loss = 0.0
        hc = math.sqrt(h['area'] / 3.0)  # stabiliser root-chord scale when no piece chord is known
        for p, wt in pts:
            d = 0.0
            if 'wake_q' in opts:
                d = wake_deficit(wing_src, root_flow, ap.root_chord, root_cd, p, ap.cg, eps)
            if 'shield' in opts:
                stab_src = (h['pos'][0], 0.0, h['pos'][2])
                d = 1.0 - (1.0 - d) * (1.0 - wake_deficit(stab_src, fh, hc, cdh, p, ap.cg, 0.0))
            loss += wt * d
        qv = 1.0 - loss / wsum
    if 'shadow' in opts:
        qv *= 1.0 - shadow_fraction(ap, fh)
    tv = surface(ff, rv, fv['area'], clv, cdv, True, qv)
    for j in range(6):
        tot[j] += th[j] + tv[j]
    # body
    if 'body41' in opts:
        if ap.body41 is None:
            ap.body41 = fleet.make_body(ap.stem, ap.ac)[0]
        bl = ap.body41.loads(v, w)
    else:
        bl = fleet.old_law(ap.ac, v, w)
    for j in range(6):
        tot[j] += bl[j]
    if 'rotpitch' in opts:
        ad = math.degrees(abs(alpha))
        kk = 0.45 if ad <= 15 else (0.45 + (ad - 15) / 10 * (0.28 - 0.45) if ad <= 25 else
                                    (0.28 + (ad - 25) / 9 * 0.72 if ad <= 34 else 1.0))
        tot[4] += -kk * omega_hat ** 2 * 0.5 * RHO * V * V * ap.S * ap.c
    extra = dict(qh=qh, qv=qv, tail_alpha=math.degrees(eff), fin_beta=math.degrees(effv), Om=Om, w=w)
    return tot, extra


def residual(ap, alpha, beta, omega_hat, de, dr, opts=(), V=15.0, rpm=2800.0):
    """Aero − inertial moments as coefficients (Cl, Cm, Cn on qSb, qSc, qSb) and the vertical-force coefficient."""
    F, ex = loads(ap, alpha, beta, omega_hat, de, dr, opts, V, rpm)
    w = ex['w']
    Iw = [sum(ap.I[i][j] * w[j] for j in range(3)) for i in range(3)]
    gyro = cross(w, Iw)
    if 'gyro' in opts:
        hvec = (ap.prop_I * rpm * 2 * math.pi / 60.0, 0.0, 0.0)
        gh = cross(w, hvec)
        gyro = tuple(gyro[j] + gh[j] for j in range(3))
    qS = 0.5 * RHO * V * V * ap.S
    vh = (math.cos(alpha) * math.cos(beta), math.sin(beta), math.sin(alpha) * math.cos(beta))
    drag = -sum(F[j] * vh[j] for j in range(3))  # force opposing the velocity = vertical support (zero helix)
    return ((F[3] - gyro[0]) / (qS * ap.b), (F[4] - gyro[1]) / (qS * ap.c), (F[5] - gyro[2]) / (qS * ap.b),
            drag / qS, ex)


def sink_speed(ap, cv):
    return math.sqrt(2.0 * ap.m * 9.80665 / (RHO * ap.S * cv)) if cv > 0 else float('nan')


if __name__ == '__main__':
    ap = Airplane(sys.argv[1] if len(sys.argv) > 1 else 'gp_extra_300s_60')
    print(ap.stem, 'm', round(ap.m, 3), 'ys', [round(y, 3) for y in ap.ys], 'throws', {k: round(math.degrees(x), 1) for k, x in ap.throw.items()})
    for a in (20, 30, 33, 40, 50):
        r = residual(ap, math.radians(a), 0.0, 0.37, -ap.throw['elevator'], ap.throw['rudder'])
        print(a, [round(x, 4) for x in r[:4]])
