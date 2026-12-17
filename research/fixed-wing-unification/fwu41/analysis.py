"""FWU-41 (d): knife-edge tables, trim-alpha rate derivatives, jet spin state, Extra knife-edge variants.
Run from the repository root:  python3 <scratch>/fwu41/analysis.py"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fleet import load, make_body, old_law, FLEET, RHO
from body_law import derivatives

V = 20.0


def residual_terms(ac, bd, vair):
    """Today's forms for the residual (key minus the geometric small-angle part about the ARP): slope at the ARP
    with max(u,0), couple with the sideslip fade. Geometric parts from the law at alpha 0 about the ARP."""
    S, b = ac['S'], ac['b']; cg, arp = ac['cg'], ac['arp']
    d = geom_arp(ac, bd)
    res_cy = ac['surf'].get('body_cy_beta', 0.0) - d['CYb']
    res_cn = ac['surf'].get('body_cn_beta', 0.0) - d['Cnb']
    v0, v1, v2 = vair
    Vt = math.sqrt(v0*v0+v1*v1+v2*v2)
    beta = math.asin(v1/Vt)
    x = (abs(beta)-math.radians(15))/math.radians(10); x = 0 if x <= 0 else (1 if x >= 1 else x*x*(3-2*x))
    ax, az = -(arp[0]-cg[0]), -(arp[2]-cg[2])
    fa = 0.5*RHO*S*res_cy*max(v0, 0)*v1
    return [0, fa, 0, -az*fa, 0, ax*fa + 0.5*RHO*S*b*res_cn*v0*v1*(1-x)], res_cy, res_cn


def geom_arp(ac, bd):
    """Geometric small-angle body derivatives about the ARP at alpha 0 (what a loader identity would use)."""
    saved = bd.cg
    bd.cg = ac['arp']
    d = derivatives(bd, V, 0.0, ac['S'], ac['b'], ac['c'])
    bd.cg = saved
    return d


def new_law(ac, bd, vair, om=(0, 0, 0)):
    g = bd.loads(vair, om)
    r, _, _ = residual_terms(ac, bd, vair)
    return [g[k]+r[k] for k in range(6)]


def knife_edge():
    print("\n(d1) body side force CY and yaw Cn about the CG vs beta, alpha 0, 20 m/s: old law / new law (geom + residual)")
    print("aircraft | " + " | ".join(f"b{bb}: CY old/new, Cn old/new" for bb in (10, 20, 40, 60, 90)))
    for n in FLEET:
        ac = load(n); bd, side, A = make_body(n, ac)
        q = 0.5*RHO*V*V; S, b = ac['S'], ac['b']
        cells = []
        for bb in (10, 20, 40, 60, 90):
            br = math.radians(bb)
            va = (V*math.cos(br), V*math.sin(br), 0.0)
            o = old_law(ac, va, (0, 0, 0)); nw = new_law(ac, bd, va)
            cells.append(f"{o[1]/(q*S):+.3f}/{nw[1]/(q*S):+.3f} {o[5]/(q*S*b):+.4f}/{nw[5]/(q*S*b):+.4f}")
        _, rcy, rcn = residual_terms(ac, bd, (V, 0.1, 0))
        print(f"{n:26s} res CY {rcy:+.3f} Cn {rcn:+.4f} | " + " | ".join(cells))


def trim_rates():
    print("\n(d2) body rate and static derivatives about the CG at alpha 0 / 4 / 8 deg (20 m/s); Cmq, CZa with the pitch"
          " potential OFF (ARP already carries it), viscous on the exposed planform")
    for n in FLEET:
        ac = load(n); bd, side, A = make_body(n, ac)
        row = []
        for a in (0, 4, 8):
            d = derivatives(bd, V, math.radians(a), ac['S'], ac['b'], ac['c'])
            row.append(f"a{a}: CYb {d['CYb']:+.3f} Cnb {d['Cnb']:+.4f} Cnr {d['Cnr']:+.4f} CYr {d['CYr']:+.4f} Cmq {d['Cmq']:+.3f}")
        print(f"{n:26s} oracle Cnr {ac['coef']['Cnr']:+.3f} Cmq {ac['coef']['Cmq']:+.2f} | " + " | ".join(row))


def jet_spin():
    n = 'sebart_avanti_s_a200'
    ac = load(n); bd, side, A = make_body(n, ac)
    S, b = ac['S'], ac['b']
    Vs = math.sqrt(2*ac['m']*9.80665/(RHO*S*1.2))  # flat-spin descent, wing CN 1.2 (E)
    print(f"\n(d3) jet flat spin: mass {ac['m']:.2f} kg, S {S:.3f}, b {b:.3f}; descent speed estimate {Vs:.1f} m/s (CN 1.2)")
    print(f"  old couple Cn_B {ac['surf'].get('body_cn_beta', 0):+.4f} (file); the record's M5 was -0.0449")
    for a in (76, 85):
        ar = math.radians(a)
        print(f"  alpha {a}: N (N m) about the CG; columns beta -10, 0, +10 deg; rows yaw rate r")
        for r in (0.0, 2.5, 5.0):
            cells = []
            for bb in (-10, 0, 10):
                br = math.radians(bb)
                va = (Vs*math.cos(ar)*math.cos(br), Vs*math.sin(br), Vs*math.sin(ar)*math.cos(br))
                old_couple = 0.5*RHO*S*b*(-0.0449)*va[0]*va[1]*(1-min(1, max(0, (abs(br)-math.radians(15))/math.radians(10))))
                o = old_law(ac, va, (0, 0, r))
                g = bd.loads(va, (0, 0, r))
                cells.append(f"old {o[5]+old_couple:+6.2f} new {g[5]:+6.2f}")
            print(f"    r {r:.1f}: " + " | ".join(cells))


def extra_knife():
    n = 'gp_extra_300s_60'
    ac = load(n); bd, side, A = make_body(n, ac)
    S, b = ac['S'], ac['b']; Vk = 22.0
    q = 0.5*RHO*Vk*Vk
    print("\n(d4) Extra 300S knife-edge body loads about the CG, 22 m/s, alpha 0 / -5 deg, beta 20 deg (N, N m)")
    for a in (0.0, -5.0):
        ar = math.radians(a); br = math.radians(20)
        va = (Vk*math.cos(ar)*math.cos(br), Vk*math.sin(br), Vk*math.sin(ar)*math.cos(br))
        base = old_law(ac, va, (0, 0, 0))
        ac2 = dict(ac); ac2['surf'] = dict(ac['surf']); ac2['surf']['body_crossflow_position'] = [0.296133, 0.0, -0.00789]
        m2 = old_law(ac2, va, (0, 0, 0))
        nw = new_law(ac, bd, va)
        geo = bd.loads(va, (0, 0, 0), parts=True)
        print(f"  alpha {a:+.0f}: Fy / N  baseline (ARP) {base[1]:+.2f} / {base[5]:+.2f} | M2 centroid {m2[1]:+.2f} / {m2[5]:+.2f}"
              f" | complete law {nw[1]:+.2f} / {nw[5]:+.2f} (potential N {geo[1][5]:+.2f}, viscous N {geo[2][5]:+.2f})")


if __name__ == '__main__':
    knife_edge(); trim_rates(); jet_spin(); extra_knife()
