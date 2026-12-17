"""FWU-39 study: the Ugly Stik's lateral-directional oracle by the fleet rule (research/extra-300/ex05/derive_physics.py,
lines 354-453), on the Stik's own geometry, mass properties and reference CL. Writes nothing under app/.

  python3 derive_lateral.py                 # derivative table (current / fleet rule / 25e flight / local / theory)
  python3 derive_lateral.py --out DIR       # also write the scratch candidates (A current, B rule, C B with CYb -0.35,
                                            # D B + camber 0.5, E D + swirl 0.6, F D + CLq 2.358, M B with the current
                                            # Cnp, MD M + camber, G the rule except CYb and Cnp, GD G + camber,
                                            # H1/H2 GD + the rule's Cnp + a power-off Cnb, H1E H1 + swirl 0.6) as
                                            # DIR/<name>/jensen_ugly_stik_60.json; never under app/
  python3 derive_lateral.py --modes         # linear 4x4 lateral modes about the CG for every candidate (numpy)

Rule (ex05): wing terms at CL_ref (level flight at the start speed), the fin with its own slope, area and CG arms, the
stabiliser and wing roll damping from research/aero/roll_damping.py, all built about the reference CG and transferred
once to the ARP with the runtime's signs; force derivatives (CYp, CYr) keep CG arms. Stik-specific choices (each stated):
  * fin: the local law's own fin (lift_slope 2.4, efficiency 1), so oracle and strips share one fin; D10-R2's DATCOM
    efficiency 0.684 stays in Cnb through body_cn_beta (unchanged), as FWU-41 section 9 leaves the move to the fin open;
  * wing-body Clb: D10-R5's lifting-line dihedral (-0.01335/deg x 2.86 deg) and DATCOM high-wing interference
    (-0.01549), plus the fleet's CL-proportional wing term -0.03 CL_ref (P-51/F4U value for an unswept AR 5-6 wing);
  * body CYb: D10-R2's DATCOM-style body -0.069 (FWU-41: 2 x the slender-body -0.034, Letko fig. 18 wing doubling) and
    DATCOM's dihedral side force -0.0001/deg per deg of dihedral;
  * Cnr: ex05's form (wing -CD0/4, fin 2 (l_v/b)^2 CYb_v) with the Stik body's own yaw damping (FWU-41 table: -0.0013)
    in place of ex05's generic -0.02.
"""
import argparse
import copy
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'research/aero'))
sys.path.insert(0, str(ROOT / 'research/glow-engines'))
from roll_damping import surface_roll_damping, refer_to_wing  # noqa: E402
import stik_witness  # noqa: E402

G0, RHO = 9.80665, 1.225
SCRIPT = 'research/fixed-wing-unification/stik-lateral/derive_lateral.py'
RECORD = 'docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md'
BASE = ROOT / 'app/data/aircraft/jensen_ugly_stik_60.json'
GEOMETRY = ROOT / 'assets/aircraft/ugly-stik-60/geometry.json'
# Loader values of the current file 9a8c92ae (AircraftData.load_file, Godot 4.8-beta2): mass, CG, inertia, free tail slope.
MASS, CG = 2.8786621383898, [0.10939243735198, 0.0, 0.00020837596465]
IXX, IZZ, IXZ = 0.11573524791512, 0.46611754023941, -0.00954
FREE_SLOPE_H = 3.22283609576427
# Dorobantu 2013 eq. 3.26 converted in the D10-R2 record (sister airframe, about its own CG) and FWU-38 (Clp).
FLIGHT_25E = dict(CYb=-0.35, Clb=-0.039, Cnb=0.046, Cnr=-0.17, Clp=-0.38)
# FWU-03 local strip law at 15 m/s (basic Stik, about the CG), FWU-03-rate-derivatives.md and the promotion record.
LOCAL_15 = dict(Clp=-0.422, Cnr=-0.1336, CYp=-0.0246, CYr=0.247, Clr=0.1033, Cnp=-0.0674)
# Dorobantu 2013 wind-tunnel baseline (Ultra Stick Mini data), D10-R2 record table: Cnb 0.033.
TUNNEL_25E_CNB = 0.033
# d(oracle Cnb about the CG at the 25e trim)/d(authored Cnb): 0.99998 measured between A and H1 (record "Candidate H").
AERO_PER_CNB = 1.0


def v(x):
    return x['value']


def fleet_rule(raw):
    ref, c, s = raw['reference'], raw['aero']['coefficients'], raw['aero']['surfaces']
    S, b = v(ref['wing_area']), v(ref['wing_span'])
    AR = b * b / S
    arp = v(ref['aero_reference_point'])
    fin, ht = s['vertical'], s['horizontal']
    geo = json.loads(GEOMETRY.read_text())
    V = v(raw['start']['level_speed'])
    CL_ref = MASS * G0 / (0.5 * RHO * V * V * S)
    n = {}
    # fin, efficiency 1 (the local law's fin)
    CYb_v = -v(fin['lift_slope']) * v(fin['area']) / S
    l_v, z_v = v(fin['position'])[0] - CG[0], v(fin['position'])[2] - CG[2]
    dx, dz = CG[0] - arp[0], CG[2] - arp[2]  # ex05: body FRD ARP minus reference CG (dx aft, dz up)
    # side force
    body_datcom = -0.069
    dihedral_deg = geo['wing']['dihedral_deg']
    cy_dihedral = -0.0001 * dihedral_deg * 180.0 / math.pi
    CYb = CYb_v + body_datcom + cy_dihedral
    # roll due to sideslip, about the ARP (couples + fin about the ARP)
    dihedral_ll = -0.01335 * dihedral_deg
    high_wing = -0.01549
    wing_cl = -0.03 * CL_ref
    wing_body = dihedral_ll + high_wing + wing_cl
    fin_arp = CYb_v * (v(fin['position'])[2] - arp[2]) / b
    Clb = wing_body + fin_arp
    # yaw due to sideslip: D10-R2 unchanged (fin about the ARP x 1 + body_cn_beta)
    Cnb = v(fin['lift_slope']) * v(fin['area']) / S * (v(fin['position'])[0] - arp[0]) / b + v(s['body_cn_beta'])
    # roll damping
    CLa_h_share = v(ht['lift_slope']) * v(ht['area']) / S
    CLa_w = v(c['CLa']) - CLa_h_share
    Clp_wing = surface_roll_damping(CLa_w, b, S, 1.0, 0.0, 0.0, kappa=0.9)
    bh, Sh = geo['tail']['span'], v(ht['area'])
    root_h = Sh / bh  # mean; the outline is nearly rectangular with clipped tips
    Clp_tail = refer_to_wing(surface_roll_damping(FREE_SLOPE_H, bh, Sh, 0.87, kappa=0.9), surface_area=Sh,
                             surface_span=bh, wing_area=S, wing_span=b, dynamic_pressure_ratio=1.0)
    CD_ref = v(c['CD0']) + v(c['k_induced']) * (CL_ref - v(c['CL_minD'])) ** 2
    Clp_drag = -CD_ref * (1 + 3 * 1.0) / (12 * (1 + 1.0))
    Clp_fin = 2 * CYb_v * (z_v / b) ** 2
    Clp_cg = Clp_wing + Clp_tail + Clp_drag + Clp_fin
    # cross and yaw rate terms about the CG
    fin_cross = -2 * l_v * z_v / b ** 2 * CYb_v
    Clr_cg = CL_ref / 4 + fin_cross
    Cnp_cg = -CL_ref / 8 + fin_cross
    Cnr_wing, Cnr_fin, Cnr_body = -0.25 * v(c['CD0']), 2 * (l_v / b) ** 2 * CYb_v, -0.0013
    Cnr_cg = Cnr_wing + Cnr_fin + Cnr_body
    CYp = 2 * CYb_v * z_v / b
    CYr = -2 * CYb_v * l_v / b
    out = dict(CYb=CYb, Clb=Clb, Cnb=Cnb, Clp=Clp_cg + dz * CYp / b, Clr=Clr_cg + dz * CYr / b,
               Cnp=Cnp_cg - dx * CYp / b, Cnr=Cnr_cg - dx * CYr / b, CYp=CYp, CYr=CYr,
               body_cy_beta=CYb - CYb_v, wing_body_cl_beta=Clb - fin_arp, body_cn_beta=v(s['body_cn_beta']))
    parts = dict(CL_ref=CL_ref, V=V, CYb_v=CYb_v, l_v=l_v, z_v=z_v, dx=dx, dz=dz, body_datcom=body_datcom,
                 cy_dihedral=cy_dihedral, dihedral_ll=dihedral_ll, high_wing=high_wing, wing_cl=wing_cl, fin_arp=fin_arp,
                 CLa_w=CLa_w, Clp_wing=Clp_wing, Clp_tail=Clp_tail, Clp_drag=Clp_drag, Clp_fin=Clp_fin, Clp_cg=Clp_cg,
                 fin_cross=fin_cross, Clr_cg=Clr_cg, Cnp_cg=Cnp_cg, Cnr_wing=Cnr_wing, Cnr_fin=Cnr_fin,
                 Cnr_body=Cnr_body, Cnr_cg=Cnr_cg, AR=AR, root_h=root_h)
    return out, parts


def about_cg(coef, raw):
    """Runtime about-CG values at alpha = 0 of the oracle (aero.gd _global_loads transfer), as the FWU-41 spiral model."""
    ref = raw['reference']
    b, arp = v(ref['wing_span']), v(ref['aero_reference_point'])
    rx, rz = -(arp[0] - CG[0]), -(arp[2] - CG[2])
    return dict(CYb=coef['CYb'], Clb=coef['Clb'] - rz * coef['CYb'] / b, Cnb=coef['Cnb'] + rx * coef['CYb'] / b,
                Clp=coef['Clp'] - rz * coef['CYp'] / b, Clr=coef['Clr'] - rz * coef['CYr'] / b,
                Cnp=coef['Cnp'] + rx * coef['CYp'] / b, Cnr=coef['Cnr'] + rx * coef['CYr'] / b,
                CYp=coef['CYp'], CYr=coef['CYr'])


LATERAL = ('CYb', 'Clb', 'Cnb', 'Clp', 'Clr', 'Cnp', 'Cnr', 'CYp', 'CYr')
BODY = ('body_cy_beta', 'wing_body_cl_beta', 'body_cn_beta')


def current(raw):
    c, s = raw['aero']['coefficients'], raw['aero']['surfaces']
    out = {k: v(c[k]) for k in LATERAL}
    out.update({k: v(s[k]) for k in BODY})
    return out


def source(key, parts):
    p = parts
    D = '%s; %s' % (SCRIPT, RECORD)
    text = {
        'CYb': 'FWU-39 fleet rule (%s): fin -a_v S_v/S %.6f (efficiency 1, the local fin) + body and wing-body interference -0.069 (D10-R2 DATCOM-style; FWU-41 slender body -0.034 x 2, Letko TN 3551 fig. 18) + DATCOM dihedral -0.0001/deg x %.2f deg = %.6f; estimated, not measured' % (D, p['CYb_v'], 2.86, p['cy_dihedral']),
        'Clb': 'FWU-39 fleet rule (%s): wing-body couple %.6f (D10-R5 lifting-line dihedral %.6f, DATCOM high wing %.5f, wing at CL_ref %.4f -0.03 CL_ref) + fin about the ARP %.6f; estimated, not measured' % (D, p['dihedral_ll'] + p['high_wing'] + p['wing_cl'], p['dihedral_ll'], p['high_wing'], p['CL_ref'], p['fin_arp']),
        'Clp': 'FWU-39 fleet rule (%s): kappa-Weissinger wing %.6f (research/aero/roll_damping.py, CLa_w %.4f, kappa 0.9) + stabiliser %.6f + strip drag %.6f + fin %.6f about the CG, transferred with CYp to the ARP; derived, not measured' % (D, p['Clp_wing'], p['CLa_w'], p['Clp_tail'], p['Clp_drag'], p['Clp_fin']),
        'Clr': 'FWU-39 fleet rule (%s): CL_ref/4 (CL_ref %.4f, level at %.0f m/s) + fin %.6f about the CG, transferred with CYr to the ARP; derived, not measured' % (D, p['CL_ref'], p['V'], p['fin_cross']),
        'Cnp': 'FWU-39 fleet rule (%s): -CL_ref/8 (CL_ref %.4f) + fin %.6f about the CG, transferred with CYp to the ARP; derived, not measured' % (D, p['CL_ref'], p['fin_cross']),
        'Cnr': 'FWU-39 fleet rule (%s): wing profile -CD0/4 %.6f + fin 2 (l_v/b)^2 CYb_v %.6f + fuselage %.4f (FWU-41 slender-body table) about the CG, transferred with CYr to the ARP; equals the D11g strip value about the CG within 0.0003; derived, not measured' % (D, p['Cnr_wing'], p['Cnr_fin'], p['Cnr_body']),
        'CYp': 'FWU-39 fleet rule (%s): fin 2 CYb_v z_v/b, CG arm %.4f m; derived, not measured' % (D, p['z_v']),
        'CYr': 'FWU-39 fleet rule (%s): fin -2 CYb_v l_v/b, CG arm %.4f m; derived, not measured' % (D, p['l_v']),
    }
    return text[key]


KIND = dict(CYb='estimated', Clb='estimated', Clp='derived', Clr='derived', Cnp='derived', Cnr='derived', CYp='derived', CYr='derived')


def build(raw, values, parts, keys, sources=True):
    raw = copy.deepcopy(raw)
    c, s = raw['aero']['coefficients'], raw['aero']['surfaces']
    for k in keys:
        c[k]['value'] = values[k]
        if sources:
            c[k]['kind'] = KIND[k]
            c[k]['source'] = source(k, parts)
    if 'CYb' in keys:
        s['body_cy_beta']['value'] = values['CYb'] - parts['CYb_v']
        s['body_cy_beta']['source'] = 'FWU-39 (%s; %s): exact residual of the oracle CYb minus the fin %.8f as the loader computes it; body, wing-body interference and dihedral side force; not measured' % (SCRIPT, RECORD, parts['CYb_v'])
    if 'Clb' in keys:
        s['wing_body_cl_beta']['value'] = values['Clb'] - parts['fin_arp']
        s['wing_body_cl_beta']['source'] = 'FWU-39 (%s; %s): exact residual of the oracle Clb minus the fin about the ARP %.8f; D10-R5 lifting-line dihedral, DATCOM high-wing interference and the wing at CL_ref; not measured' % (SCRIPT, RECORD, parts['fin_arp'])
    return raw


def candidates(raw):
    rule, parts = fleet_rule(raw)
    keys = list(LATERAL)
    keys.remove('Cnb')  # unchanged: D10-R2 fin x 1 + body_cn_beta
    out = {'A': raw}
    B = build(raw, rule, parts, keys)
    out['B'] = B
    rc = dict(rule)
    rc['CYb'] = -0.35
    C = build(raw, rc, parts, keys)
    C['aero']['coefficients']['CYb']['source'] = 'FWU-39 study variant C: Ultra Stick 25e flight identification (Dorobantu 2013 eq. 3.26, D10-R2 record), sister airframe; not measured on this airplane'
    C['aero']['coefficients']['CYb']['kind'] = 'borrowed'
    out['C'] = C
    D = copy.deepcopy(B)
    h = D['aero']['surfaces']['horizontal']
    h['elevator_camber_fraction'] = {'value': 0.5, 'unit': '1', 'kind': 'estimated', 'source': 'FWU-33 (research/fixed-wing-unification/tail_camber_scan.gd on this file, 20 deg throw): first tenth with positive small-signal authority past the tail stall (f 0.4 -0.290, 0.5 +0.091 /rad); split-camber-v1; not measured'}
    out['D'] = D
    E = copy.deepcopy(D)
    E['propulsion']['propeller']['slipstream']['swirl_factor']['value'] = 0.6
    out['E'] = E
    F = copy.deepcopy(D)
    F['aero']['coefficients']['CLq']['value'] = 2.358
    out['F'] = F
    # M: the rule for every lateral leaf except Cnp, which keeps its current value (record section 4); MD adds D's camber.
    keys_m = [k for k in keys if k != 'Cnp']
    M = build(raw, rule, parts, keys_m)
    out['M'] = M
    MD = copy.deepcopy(M)
    MD['aero']['surfaces']['horizontal']['elevator_camber_fraction'] = copy.deepcopy(D['aero']['surfaces']['horizontal']['elevator_camber_fraction'])
    out['MD'] = MD
    # G: the rule except CYb and Cnp (both kept, record section 4); GD adds D's camber.
    G = build(raw, rule, parts, [k for k in keys if k not in ('Cnp', 'CYb')])
    out['G'] = G
    GD = copy.deepcopy(G)
    GD['aero']['surfaces']['horizontal']['elevator_camber_fraction'] = copy.deepcopy(D['aero']['surfaces']['horizontal']['elevator_camber_fraction'])
    out['GD'] = GD
    # H: GD plus the rule's Cnp and a power-off oracle Cnb (record section "Candidate H"); HE adds swirl 0.6 (static row).
    for name, value in candidate_h_cnb(raw).items():
        H = build(raw, rule, parts, [k for k in keys if k != 'CYb'])
        H['aero']['surfaces']['horizontal']['elevator_camber_fraction'] = copy.deepcopy(D['aero']['surfaces']['horizontal']['elevator_camber_fraction'])
        set_cnb(H, value, name)
        out[name] = H
        if name == 'H1':
            HE = copy.deepcopy(H)
            HE['propulsion']['propeller']['slipstream']['swirl_factor']['value'] = 0.6
            out['H1E'] = HE
    return out, rule, parts


# Candidate H, measured on the reference backend (Godot 4.8-beta2) with a scratch probe that splits the yaw stiffness about
# the CG at the level trim of the Ultra Stick 25e CL (18.82 m/s, 6397 rpm, 4.55 N) into Dynamics.evaluate's components
# (finite difference of +-0.25 deg of sideslip): the oracle aero term, the propeller and the wake on the tail
# (Slipstream.stage_loads, added on top of either aero regime). Current file: aero 0.0654664 for the authored Cnb
# 0.0742129, propeller -0.0033269, wake +0.0191495. The wake and propeller terms do not depend on the authored Cnb.
TRIM_25E = dict(aero=0.0654664, prop=-0.0033269, wake=0.0191495, slope=AERO_PER_CNB)
FIN_TERM = 0.12741  # a_v S_v/S x arm/b about the ARP, D10-R2
BODY_RAYMER, BODY_MUNK = -0.0130, -0.0192  # D10-R2 fuselage Cnb


def candidate_h_cnb(raw):
    """Authored (ARP) Cnb for H1 (powered effective stiffness = the 25e flight 0.046) and H2 (oracle about the CG = the
    25e tunnel baseline 0.033); the oracle's about-CG value at the trim moves AERO_PER_CNB per unit of authored Cnb."""
    c0 = v(raw['aero']['coefficients']['Cnb'])
    t = TRIM_25E
    aero_h1 = FLIGHT_25E['Cnb'] - t['prop'] - t['wake']
    return {'H1': c0 + (aero_h1 - t['aero']) / t['slope'], 'H2': c0 + (TUNNEL_25E_CNB - t['aero']) / t['slope']}


def set_cnb(data, value, name):
    c, s = data['aero']['coefficients'], data['aero']['surfaces']
    delta = value - v(c['Cnb'])
    c['Cnb']['value'] = value
    s['body_cn_beta']['value'] = v(s['body_cn_beta']) + delta
    eta = (value - BODY_RAYMER) / FIN_TERM
    what = ('the oracle aero term about the CG at the Ultra Stick 25e trim (18.82 m/s, level) such that it plus the measured propeller (%.7f) and wake (%.7f) terms equals the 25e flight identification 0.046 (Dorobantu 2013 eq. 3.26)' % (TRIM_25E['prop'], TRIM_25E['wake'])
            if name == 'H1' else 'the oracle aero term about the CG at the Ultra Stick 25e trim equal to the 25e wind-tunnel baseline 0.033 (Dorobantu 2013, Ultra Stick Mini tunnel data)')
    c['Cnb']['kind'] = 'estimated'
    c['Cnb']['source'] = 'FWU-39 candidate %s (%s; %s): power-off oracle, %s; fin term %.5f x 1 plus body_cn_beta; implies a fin efficiency eta_v(1 + dsigma/dbeta) %.3f with the Raymer fuselage term; not measured' % (name, SCRIPT, RECORD, what, FIN_TERM, eta)
    s['body_cn_beta']['source'] = 'FWU-39 candidate %s (%s; %s): exact residual of the oracle Cnb minus the fin term %.5f (efficiency 1); D10-R2 placed the fin-efficiency deficit and the fuselage here; not measured' % (name, SCRIPT, RECORD, FIN_TERM)


def modes(coef_cg, V, CLa=4.58, CL0=0.1068, CD0=0.0434, k=0.0814934, CLmd=0.23, S=0.464515, b=1.524):
    import numpy as np
    W = MASS * G0
    q = 0.5 * RHO * V * V
    CL = W / (q * S)
    alpha = (CL - CL0) / CLa
    CD = CD0 + k * (CL - CLmd) ** 2
    c = dict(coef_cg)
    CYb = c['CYb'] - CD
    kq = q * S
    Yv, Yp, Yr = kq * CYb / V, kq * b / (2 * V) * c['CYp'], kq * b / (2 * V) * c['CYr']
    Lv, Lp, Lr = kq * b * c['Clb'] / V, kq * b * b / (2 * V) * c['Clp'], kq * b * b / (2 * V) * c['Clr']
    Nv, Np, Nr = kq * b * c['Cnb'] / V, kq * b * b / (2 * V) * c['Cnp'], kq * b * b / (2 * V) * c['Cnr']
    u0, w0 = V * math.cos(alpha), V * math.sin(alpha)
    Minv = np.linalg.inv(np.array([[IXX, -IXZ], [-IXZ, IZZ]]))
    A = np.zeros((4, 4))
    A[0] = [Yv / MASS, Yp / MASS + w0, Yr / MASS - u0, G0 * math.cos(alpha)]
    LN = Minv @ np.array([[Lv, Lp, Lr, 0.0], [Nv, Np, Nr, 0.0]])
    A[1], A[2] = LN[0], LN[1]
    A[3] = [0.0, 1.0, math.tan(alpha), 0.0]
    ev = np.linalg.eigvals(A)
    osc = [e for e in ev if e.imag > 1e-9]
    real = sorted([e.real for e in ev if abs(e.imag) < 1e-9], key=abs)
    dr = osc[0] if osc else complex(float('nan'), float('nan'))
    wn = abs(dr)
    return dict(CL=CL, f=wn / (2 * math.pi), zeta=-dr.real / wn, spiral=real[0] if real else float('nan'),
                roll=real[-1] if len(real) > 1 else float('nan'), E=c['Clb'] * c['Cnr'] - c['Cnb'] * c['Clr'])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--out', help='scratch directory for the candidates (refused under app/)')
    ap.add_argument('--modes', action='store_true')
    args = ap.parse_args()
    raw = json.loads(BASE.read_text(encoding='utf-8-sig'))
    if stik_witness.render(raw) != BASE.read_bytes():
        raise SystemExit('render does not reproduce the basic Stik bytes')
    cands, rule, parts = candidates(raw)
    cur = current(raw)
    print('CL_ref %.5f at %.1f m/s; CG arms of the fin l_v %.5f z_v %.5f; CG - ARP dx %+.5f dz %+.5f' % (
        parts['CL_ref'], parts['V'], parts['l_v'], parts['z_v'], parts['dx'], parts['dz']))
    for k in ('CYb_v', 'body_datcom', 'cy_dihedral', 'dihedral_ll', 'high_wing', 'wing_cl', 'fin_arp', 'CLa_w', 'Clp_wing',
              'Clp_tail', 'Clp_drag', 'Clp_fin', 'Clp_cg', 'fin_cross', 'Clr_cg', 'Cnp_cg', 'Cnr_wing', 'Cnr_fin', 'Cnr_cg'):
        print('  %-12s %+.6f' % (k, parts[k]))
    cg_a = about_cg(cur, raw)
    cg_b = about_cg(rule, raw)
    th = dict(Clr=parts['CL_ref'] / 4, Cnp=-parts['CL_ref'] / 8)
    print('\n| key | current (ARP) | fleet rule (ARP) | current about CG | rule about CG | 25e flight | local 15 m/s | wing theory |')
    for k in LATERAL:
        print('| %s | %+.5f | %+.5f | %+.5f | %+.5f | %s | %s | %s |' % (k, cur[k], rule[k], cg_a[k], cg_b[k],
              '%+.3f' % FLIGHT_25E[k] if k in FLIGHT_25E else '-', '%+.4f' % LOCAL_15[k] if k in LOCAL_15 else '-',
              '%+.4f' % th[k] if k in th else '-'))
    for k in BODY:
        print('| %s | %+.6f | %+.6f |' % (k, cur[k], rule[k]))
    if args.out:
        out = Path(args.out).resolve()
        if (ROOT / 'app') in out.parents or out == ROOT / 'app':
            raise SystemExit('candidates are scratch data: write them outside app/')
        for name, data in cands.items():
            d = out / name
            d.mkdir(parents=True, exist_ok=True)
            (d / 'jensen_ugly_stik_60.json').write_bytes(stik_witness.render(data))
        print('wrote', ', '.join(sorted(cands)), 'under', out)
    if args.modes:
        variants = {'A': cg_a, 'B': cg_b}
        rc = dict(rule); rc['CYb'] = -0.35
        variants['C'] = about_cg(rc, raw)
        for nm, cc in variants.items():
            for V in (12.66, 15.0, 18.82, 25.0):
                r = modes(cc, V)
                sp = r['spiral']
                t2 = math.log(2) / abs(sp)
                print('%s V %5.2f CL %.3f DR %.3f Hz zeta %.3f spiral %+.4f (%s %.1f s) E %+.5f' % (
                    nm, V, r['CL'], r['f'], r['zeta'], sp, 'doubles' if sp > 0 else 'halves', t2, r['E']))


if __name__ == '__main__':
    main()
