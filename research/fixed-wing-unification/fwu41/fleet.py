"""FWU-41 (d): the prototype body law on every airplane's real geometry and mass data.
Run from the repository root:  python3 <scratch>/fwu41/fleet.py
Reads app/data/aircraft/*.json (reference, inventory, surfaces, coefficients) and the station tables in
assets/aircraft/*/geometry*.json. Station tables are shifted rigidly so their side-area centroid equals the
generator's authored (or recorded) centroid; the area check printed beside it validates the parse."""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from body_law import Body, derivatives, arm

ROOT = os.getcwd()
AC = os.path.join(ROOT, 'app/data/aircraft')
G = os.path.join(ROOT, 'assets/aircraft')
RHO = 1.225
LAW = dict(eta_after=0.15, theta1=4.0, theta2=14.0, kappa=1.0)


def val(q):
    return q['value'] if isinstance(q, dict) and 'value' in q else q


def load(name):
    d = json.load(open(os.path.join(AC, name + '.json')))
    ref = d['reference']
    a = d['aero']
    s = a['surfaces']
    m = 0.0; mx = [0, 0, 0]; parts = []
    for it in d['inventory']:
        mi = val(it['mass']); p = val(it['position']); sz = val(it.get('size', {'value': [0, 0, 0]}))
        m += mi; parts.append((mi, p, sz))
        for k in range(3):
            mx[k] += mi*p[k]
    cg = [x/m for x in mx]
    J = [0.0]*6
    for mi, p, sz in parts:
        x, y, z = -(p[0]-cg[0]), p[1]-cg[1], -(p[2]-cg[2])
        J[0] += mi*(y*y+z*z) + mi*(sz[1]**2+sz[2]**2)/12
        J[1] += mi*(x*x+z*z) + mi*(sz[0]**2+sz[2]**2)/12
        J[2] += mi*(x*x+y*y) + mi*(sz[0]**2+sz[1]**2)/12
        J[4] += mi*x*z  # Ixz = sum m x z (body FRD)
    out = dict(d=d, S=val(ref['wing_area']), b=val(ref['wing_span']), c=val(ref['mean_chord']),
               arp=val(ref['aero_reference_point']), cg=cg, m=m, Ixx=J[0], Iyy=J[1], Izz=J[2], Ixz=J[4],
               coef={k: val(v) for k, v in a['coefficients'].items()},
               surf={k: val(v) for k, v in s.items() if not isinstance(val(v), dict)},
               fin={k: val(v) for k, v in s['vertical'].items()})
    return out


def shoelace(poly):
    A = cx = cz = 0.0
    for (x0, z0), (x1, z1) in zip(poly, poly[1:] + poly[:1]):
        cr = x0*z1 - x1*z0
        A += cr; cx += (x0+x1)*cr; cz += (z0+z1)*cr
    A *= 0.5
    return abs(A), cx/(6*A), cz/(6*A)


def rows_to_stations(rows, centroid):
    """rows: (x_model_aft, top, bottom, width); shift so the side-profile centroid equals centroid (x, z)."""
    poly = [(x, t) for x, t, _, _ in rows] + [(x, bt) for x, _, bt, _ in reversed(rows)]
    A, cx, cz = shoelace(poly)
    dx, dz = centroid[0]-cx, centroid[1]-cz
    return [(x+dx, 0.5*(t+bt)+dz, t-bt, w) for x, t, bt, w in rows], A


def stations(name, ac):
    s = ac['surf']
    pos = s.get('body_crossflow_position')
    if name.startswith('stik_glow_61fx') or name.startswith('jensen') or name.startswith('stik_'):
        g = json.load(open(os.path.join(G, 'ugly-stik-60/geometry.json')))
        lz = g['wing']['leading_z']; sy = g['equipment']['shaft_y']
        rows = [(z-lz, top-sy, bot-sy, 2*half) for z, half, top, bot in g['fuselage_stations']]
        st, A = rows_to_stations(rows, [0.284982, -0.006157])
        # bluff firewall/engine front: a zero-area station 20 mm ahead, so the nose carries its potential load
        st = [(st[0][0]-0.02, st[0][1], 0.0, 0.0)] + st
        return st, A
    if name == 'gp_extra_300s_60':
        g = json.load(open(os.path.join(G, 'extra-300s-60/geometry.json')))
        tip = g['spinner']['tip_z']
        rows = [(tip, 0.0, 0.0, 0.0)] + [(r[0], r[2], r[3], 2*r[1]) for r in g['fuselage_stations']]
        return rows_to_stations(rows, [0.296133, -0.00789])
    if name == 'p51d_mustang_120':
        g = json.load(open(os.path.join(G, 'p51d-mustang-120/geometry.json')))
        tip = g['spinner']['tip_z']
        rows = [(tip, 0.0, 0.0, 0.0)] + [(r[0], r[2], r[3], 2*r[1]) for r in g['fuselage_stations']]
        return rows_to_stations(rows, [pos[0], pos[2]])
    if name == 'sebart_avanti_s_a200':
        g = json.load(open(os.path.join(G, 'avanti-s-a200/geometry.json')))
        rows = [(r[0], r[2], r[3], 2*r[1]) for r in g['fuselage_stations']]
        return rows_to_stations(rows, [pos[0], pos[2]])
    if name == 'f4u_corsair_250':
        g = json.load(open(os.path.join(G, 'f4u-corsair-250/geometry-r59.json')))
        rows = [(r['x'], r['top'], r['bottom'], 2*r['half_width']) for r in g['fuselage_stations']]
        st, A = rows_to_stations(rows, [pos[0], pos[2]])
        return [(st[0][0]-0.05, st[0][1], 0.0, 0.0)] + st, A  # cowl/spinner front
    if name == 'turbo_lumber_evolution':
        g = json.load(open(os.path.join(G, 'turbo-lumber-evolution/geometry.json')))
        col = {n: k for k, n in enumerate(g['fuselage']['stations_columns'])}
        tip = g['landmarks']['nose_spinner_tip']['measured']
        rows = [(tip[2], tip[1], tip[1], 0.0)] + [(r[col['z']], r[col['y_top']], r[col['y_bottom']],
                2*r[col.get('half_width', 1)]) for r in g['fuselage']['stations']]
        return rows_to_stations(rows, [pos[0], pos[2]])
    # lumped: a box of the side area at L/h 6.7 (X99: 0.79 m x 0.10 m), spindle ends, at the authored point or the ARP
    cda = s['body_crossflow_area']
    if name == 'moonrunner_x99':
        L, h = 0.79, 0.10
    else:
        A = cda/0.91
        L = math.sqrt(A*6.7); h = A/L
    c = pos if pos else ac['arp']
    xs = [c[0]-L/2 + L*k/10 for k in range(11)]
    prof = [0.0, 0.8, 1, 1, 1, 1, 1, 1, 0.8, 0.5, 0.0]
    st = [(x, c[2], h*f, h*f) for x, f in zip(xs, prof)]
    A = sum(0.5*(a[2]+b[2])*(b[0]-a[0]) for a, b in zip(st, st[1:]))
    st = [(x, z, hh*h*L/A if False else hh, w) for x, z, hh, w in st]
    return st, None


def old_law(ac, vair, om):
    """Today's Aero._local_loads body terms (couple with sideslip fade, attached slope at ARP, crossflow)."""
    s = ac['surf']; S, b = ac['S'], ac['b']; cg = ac['cg']; arp = ac['arp']
    v0, v1, v2 = vair
    V = math.sqrt(v0*v0+v1*v1+v2*v2)
    beta = math.asin(max(-1, min(1, v1/V))) if V > 0 else 0.0
    env = ac['d']['aero'].get('envelope', {})
    b1 = math.radians(val(env.get('sideslip_linear_limit', {'value': 15}))) if False else math.radians(15)
    b2 = math.radians(25)
    x = (abs(beta)-b1)/(b2-b1); x = 0 if x <= 0 else (1 if x >= 1 else x*x*(3-2*x))
    F = [0, 0, 0, 0, 0, 0]
    cn = s.get('body_cn_beta', 0.0)
    F[5] += 0.5*RHO*S*b*cn*v0*v1*(1-x)
    cy = s.get('body_cy_beta', 0.0); cda = s.get('body_crossflow_area', 0.0)
    ax, az = -(arp[0]-cg[0]), -(arp[2]-cg[2])
    fa = 0.5*RHO*S*cy*max(v0, 0)*v1
    fc = -0.5*RHO*cda*math.sqrt(v1*v1+v2*v2)*v1
    p = s.get('body_crossflow_position', arp)
    cx, cz = -(p[0]-cg[0]), -(p[2]-cg[2])
    F[1] += fa+fc; F[3] += -az*fa - cz*fc; F[5] += ax*fa + cx*fc
    return F


FLEET = ['stik_glow_61fx_2t', 'jensen_ugly_stik_60', 'gp_extra_300s_60', 'extra_300_electric', 'big_gasser_123',
         'guaro3d_twin_porter', 'p51d_mustang_120', 'f4u_corsair_250', 'sebart_avanti_s_a200', 'turbo_lumber_evolution',
         'moonrunner_x99']


def make_body(name, ac, cdc=None, **kw):
    st, A = stations(name, ac)
    cda = ac['surf'].get('body_crossflow_area', 0.0)
    side = sum(0.5*(a[2]+b[2])*(b[0]-a[0]) for a, b in zip(st, st[1:]))
    if cdc is None:
        cdc = cda/side if cda else 0.91
    law = dict(LAW); law.update(kw)
    # pitch-plane crossflow only on planform outside the wing root chord [0, c] (the strips' flat plate covers it there)
    exposed = [0.0 if 0.0 <= 0.5*(a[0]+b[0]) <= ac['c'] else 1.0 for a, b in zip(st, st[1:])]
    return Body(st, ac['cg'], cdc=cdc, exposed=exposed, **law), side, A


def main():
    print("aircraft | side m2 (geom/authored-implied) | cdc | body law about CG at alpha 0: CYb Cnb Clb CYr Cnr Clr Cma Cmq "
          "| today's keys CYb_B Cnb_B")
    for n in FLEET:
        ac = load(n)
        bd, side, A = make_body(n, ac)
        cda = ac['surf'].get('body_crossflow_area', 0.0)
        d = derivatives(bd, 20.0, 0.0, ac['S'], ac['b'], ac['c'])
        print(f"{n:28s} {side:.4f}/{cda/0.91 if cda else 0:.4f} {bd.cdc:.2f} | CYb {d['CYb']:+.4f} Cnb {d['Cnb']:+.4f} "
              f"Clb {d['Clb']:+.4f} CYr {d['CYr']:+.4f} Cnr {d['Cnr']:+.4f} Clr {d['Clr']:+.4f} | "
              f"keys {ac['surf'].get('body_cy_beta', 0):+.4f} {ac['surf'].get('body_cn_beta', 0):+.4f} | "
              f"cg {ac['cg'][0]:.4f},{ac['cg'][2]:.4f} m {ac['m']:.3f}")


if __name__ == '__main__':
    main()
