"""Stik family: one rule for the fleet baseline mechanisms on every Stik-family installation (FWU-37/25, FWU-34),
the FWU-38 step 2 aileron gain, and the unshipped FWU-39 re-reference (W1).

  W2 FWU-37/25  body side force (exact residual of the oracle CYb minus the fin), crossflow area and centroid from the
                committed fuselage stations. Aerodynamic: it lives in the basic Stik and every variant inherits it.
  W3 FWU-34     propeller normal force and P-factor tables from the installation's own Ct(J) and blade section.
  W4 FWU-34     segmented quasi-static tail wake (fleet constants, swirl 0) behind the installation's hub.
  W1 FWU-39     re-reference of the borrowed roll/yaw cross set: qualified on the 61FX, NOT shipped (D10 lateral work);
                superseded on the basic Stik by L below, so it now refuses the landed file (its guard wants the donor set).
  L  FWU-39     the fleet's geometry rule (ex05) for Clb, Clp, Clr, CYp, CYr and the wing-body Clb residual, candidate GD
                of docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md; CYb, Cnp and Cnb keep their
                values. Cnr and CLq are D11g's (research/aero/d11g/apply_rate_derivatives.py); --check compares the rule's
                Cnr with the stored one. Aerodynamic: it lives in the basic Stik and every variant inherits it.
  C  FWU-33     split elevator camber fraction 0.5 from the Stik's own tail scan.

`apply()` is the one function: the basic Stik (hand-owned file, prescribed engine and its own ct_table) and each glow
variant (research/glow-engines/build_installations.py, its Glow surrogate) call it with their own propeller and hub.
The electric Stik (research/propulsion/stik-6s/build_aircraft.py, FWU-34) calls it too, with its own ct_table and the solidity of
APC's published 12x8E blade table. The basic Stik's additions are reproducible: `python3 research/glow-engines/stik_witness.py [--check]` strips the keys
this rule owns from app/data/aircraft/jensen_ugly_stik_60.json, re-derives them and writes (or compares) the bytes.
Nothing here is measured. Records: docs/research/fixed-wing-unification/FWU-stik-family-promotion.md (promotion),
docs/research/fixed-wing-unification/FWU-stik-61fx-witness.md (witness),
docs/research/fixed-wing-unification/FWU-stik-round2-landing.md (L and C).
"""
import argparse
import copy
import importlib.util
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = 'research/glow-engines/stik_witness.py'
RECORD = 'docs/research/fixed-wing-unification/FWU-stik-family-promotion.md'
GEOMETRY = ROOT / 'assets/aircraft/ugly-stik-60/geometry.json'
BASE = ROOT / 'app/data/aircraft/jensen_ugly_stik_60.json'
E0B2 = ROOT / 'research/propwash/e0b2/derive_geometry.py'
# The physical APC Sport 12x6 of the basic Stik is the propeller of the 61FX installation; its blade section (count,
# chord, slope, cd0) feeds the basic Stik's McCormick tables, its own measured-proxy ct_table feeds Ct(J).
BASIC_SECTION = ROOT / 'app/data/glow/stik_61fx_2t.json'
ALL = ('W1', 'W2', 'W3', 'W4')
SHIPPED = ('W2', 'W3', 'W4')
# Swirl 0: with the fleet's 0.6 the scripted full-throttle dive of app/tests/test_glow_dive_support.gd yaws off
# (-59 deg instead of -79 deg) and the takeoff swings 19-20 deg left in 3 s; pilot acceptance is open (witness record).
SHIPPED_SWIRL = 0.0
FLEET_SWIRL = 0.6
RHO = 1.225
N_REF = 12000.0  # Ct of the no-induction surrogate does not depend on rpm at fixed J
DONOR = ('OpenFlightSim UltraStick25e @ b020511: AeroOpenFlight.xml value about the donor CG (MetricsOpenFlight.xml '
         'aero reference (0.2175, 0, 0.046) m lies 4.5 mm from the MassOpenFlight.xml CG at the same height)')
DONOR_VALUES = {'Clb': -0.0545, 'Clp': -0.4496, 'Clr': 0.1086, 'Cnp': 0.118}
W2_KEYS = ('body_cy_beta', 'body_crossflow_area', 'body_crossflow_position')
PROPELLER_KEYS = ('thrust_angles', 'normal_force', 'pfactor_moment', 'slipstream')


def _q(value, unit, kind, source):
    return dict(value=value, unit=unit, kind=kind, source=source)


def _insert_after(raw, key, new_key, value):
    out = {}
    for k, v in raw.items():
        if k == new_key:
            continue
        out[k] = v
        if k == key:
            out[new_key] = value
    return out


def _inventory_cg(inv):
    """The runtime body datum and the start CG: the authored inventory CG, summed left to right as aircraft_data.gd."""
    mass, first = 0.0, [0.0, 0.0, 0.0]
    for item in inv:
        m = item['mass']['value']
        mass += m
        for k in range(3):
            first[k] += m * item['position']['value'][k]
    return [first[k] / mass for k in range(3)]


def hub_le(raw):
    """The installation's propeller disc centre in the LE frame: its datum (inventory CG) plus its thrust-line offset."""
    return [c + o for c, o in zip(_inventory_cg(raw['inventory']), raw['propulsion']['propeller']['thrust_line_offset']['value'])]


def _shoelace(points):
    """Signed-area-independent area and centroid of a closed planar polygon [(u, v), ...]."""
    a = cu = cv = 0.0
    for (u0, v0), (u1, v1) in zip(points, points[1:] + points[:1]):
        cross = u0 * v1 - u1 * v0
        a += cross
        cu += (u0 + u1) * cross
        cv += (v0 + v1) * cross
    a *= 0.5
    return abs(a), cu / (6.0 * a), cv / (6.0 * a)


# --- W1 FWU-39 (qualified on the 61FX witness, not shipped) -------------------------------------------------------
def rereference(raw):
    """Authored ARP value = donor about-CG value minus the runtime's transfer of the oracle side force (convention of
    docs/research/fixed-wing-unification/2026-12-16-oracle-moment-references.md): dCl = CY dz/b, dCn = CY rx/b."""
    c = raw['aero']['coefficients']
    for key, value in DONOR_VALUES.items():
        if c[key]['value'] != value or c[key]['kind'] != 'borrowed':
            raise ValueError('W1: %s is not the borrowed donor value %r' % (key, value))
    cg = _inventory_cg(raw['inventory'])
    arp = raw['reference']['aero_reference_point']['value']
    b = raw['reference']['wing_span']['value']
    dz, rx = arp[2] - cg[2], cg[0] - arp[0]
    where = ('the ARP lies %.1f mm above and %.1f mm ahead of the full-tank inventory CG (the runtime datum and start CG)'
             % (dz * 1e3, rx * 1e3))
    for key, cy, arm, axis in (('Clb', 'CYb', dz, 'dz'), ('Clp', 'CYp', dz, 'dz'), ('Clr', 'CYr', dz, 'dz'),
                               ('Cnp', 'CYp', rx, 'rx')):
        donor = c[key]['value']
        c[key] = _q(donor - c[cy]['value'] * arm / b, '1/rad', 'borrowed',
                    'FWU-39 (%s): %s %s re-referred to this airplane\'s ARP so the runtime\'s transfer of the oracle '
                    'side force returns it about the CG: %s_ARP = %s_CG - %s %s/b; %s; not measured'
                    % (SCRIPT, DONOR, repr(donor), key, key, cy, axis, where))
    fin = raw['aero']['surfaces']['vertical']
    S = raw['reference']['wing_area']['value']
    fin_term = -fin['lift_slope']['value'] * fin['area']['value'] / S * (fin['position']['value'][2] - arp[2]) / b
    old = raw['aero']['surfaces']['wing_body_cl_beta']
    raw['aero']['surfaces']['wing_body_cl_beta'] = _q(
        c['Clb']['value'] - fin_term, '1/rad', 'derived',
        'FWU-39/FWU-30 (%s): exact residual of the re-referred oracle Clb minus the fin term about the ARP (%.8f) as the '
        'loader computes it, so the local law matches the oracle; replaces D10-R5 %r, whose independent lifting-line plus '
        'DATCOM estimate (-0.0537) described the donor value before the re-reference; not measured'
        % (SCRIPT, fin_term, old['value']))
    return {'cg': cg, 'dz': dz, 'rx': rx}


# --- W2 FWU-37 + FWU-25 -------------------------------------------------------------------------------------------
def side_profile():
    """Fuselage side profile from the committed visual stations, firewall to tail post, in the LE frame [x_aft, z_up]
    (wing.leading_z and equipment.shaft_y datums, as research/propwash/e0b2/derive_geometry.py converts the hub)."""
    g = json.loads(GEOMETRY.read_text(encoding='utf-8'))
    lz, sy = g['wing']['leading_z'], g['equipment']['shaft_y']
    rows = [(z - lz, top - sy, bottom - sy, half) for z, half, top, bottom in g['fuselage_stations']]
    polygon = [(x, top) for x, top, _, _ in rows] + [(x, bottom) for x, _, bottom, _ in reversed(rows)]
    area, cx, cz = _shoelace(polygon)
    return {'rows': rows, 'area': area, 'centroid': (cx, cz), 'length': rows[-1][0] - rows[0][0],
            'max_height': max(t - b for _, t, b, _ in rows), 'max_width': 2 * max(h for *_, h in rows)}


def body_side_force(raw):
    s = raw['aero']['surfaces']
    c = raw['aero']['coefficients']
    S = raw['reference']['wing_area']['value']
    fin = s['vertical']
    fin_cy = -fin['lift_slope']['value'] * fin['area']['value'] / S
    body_cy = c['CYb']['value'] - fin_cy
    prof = side_profile()
    eta, cd = 0.65, 1.4
    cda = eta * cd * prof['area']
    s0 = 0.8 * prof['max_width'] * prof['max_height']
    slender = -2.0 * s0 / S
    new = {
        'body_cy_beta': _q(body_cy, '1/rad', 'derived',
            'FWU-37 (%s; %s): exact residual of the borrowed oracle CYb %r minus the fin %.8f (-a_v S_v/S) as the loader '
            'computes it, so the local side force equals the oracle\'s; a consistency residual of a borrowed coefficient, '
            '%.1f times the slender-body estimate -2 S0/S = %.4f (S0 = 0.8 w h of the largest station); not measured'
            % (SCRIPT, RECORD, c['CYb']['value'], fin_cy, body_cy / slender, slender)),
        'body_crossflow_area': _q(round(cda, 6), 'm2', 'estimated',
            'FWU-37 (%s; %s), EX-14d method (research/extra-300/ex05/derive_physics.py): eta 0.65 x c_d 1.4 x side area '
            '%.6f m2 of the nine fuselage stations in assets/aircraft/ugly-stik-60/geometry.json, firewall to tail post '
            '(engine, gear, fin and ventral left out); L/h %.1f against the Extra\'s 6.7, so eta 0.65 is on the low side; '
            'not measured' % (SCRIPT, RECORD, prof['area'], prof['length'] / prof['max_height'])),
        'body_crossflow_position': _q([round(prof['centroid'][0], 6), 0.0, round(prof['centroid'][1], 6)], 'm', 'derived',
            'FWU-25 (%s; %s): area centroid of the same side profile in the LE frame [aft, right, up] (uniform crossflow '
            'loading assumed); not measured' % (SCRIPT, RECORD)),
    }
    surfaces, key = raw['aero']['surfaces'], 'wing_body_cl_beta'
    for name, value in new.items():
        surfaces = _insert_after(surfaces, key, name, value)
        key = name
    raw['aero']['surfaces'] = surfaces
    return {'fin_cy': fin_cy, 'slender': slender, 'profile': prof}


# --- FWU-38 step 2: aileron gain for the antisymmetric induced map ------------------------------------------------
def aileron(raw):
    """research/aero/aileron_effectiveness.py with the D11-R1 inputs (wing slope CLa, horizontal effective slope x
    area share, borrowed Clda_right, rectangular planform); the default (antisymmetric) map is the loader's since
    FWU-38 step 2. antisymmetric_fit=False reproduces the D11-R1 value exactly."""
    aero_dir = str(ROOT / 'research/aero')
    if aero_dir not in sys.path:
        sys.path.insert(0, aero_dir)
    from aileron_effectiveness import derive_effectiveness
    S = raw['reference']['wing_area']['value']
    b = raw['reference']['wing_span']['value']
    c = raw['aero']['coefficients']
    h = raw['aero']['surfaces']['horizontal']
    args = (S, b, c['CLa']['value'], h['lift_slope']['value'] * h['area']['value'] / S, c['Clda_right']['value'], None)
    old = derive_effectiveness(*args, antisymmetric_fit=False)
    tau = derive_effectiveness(*args)
    raw['aero']['surfaces']['wing_aileron_effectiveness'] = _q(tau, '1', 'derived',
        'FWU-38 step 2 (%s; %s): research/aero/aileron_effectiveness.py with the D11-R1 inputs on the loader\'s '
        'antisymmetric induced map (docs/research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md); matches the '
        'borrowed Clda_right through the calibrated section slope; the plain map gives the former D11-R1 %.6f; model '
        'consistency, not measured flight calibration' % (SCRIPT, RECORD, old))
    return old, tau


# --- W3 FWU-34 propeller terms ------------------------------------------------------------------------------------
def glow_ct(install):
    """Ct(J) of a Glow installation's 12-annulus no-induction surrogate (what the runtime flies on that route)."""
    glow = str(Path(__file__).resolve().parent)
    if glow not in sys.path:
        sys.path.insert(0, glow)
    from calibration_report import annular_prop_performance, section_from_installation
    prop = install['propeller']
    gp = {k: v['value'] for k, v in prop.items()}
    section = section_from_installation(prop)
    d, n = gp['diameter_m'], N_REF / 60.0
    return lambda j: annular_prop_performance(N_REF, j * n * d, d, gp['pitch_m'], gp['chord_m'], RHO, section)['thrust_n'] \
        / (RHO * n ** 2 * d ** 4)


def table_ct(table):
    """Ct(J) of a prescribed propeller's ct_table, linear between rows and extrapolated past the last."""
    def ct(j):
        for (j0, c0), (j1, c1) in zip(table, table[1:]):
            if j0 <= j <= j1:
                return c0 + (c1 - c0) * (j - j0) / (j1 - j0)
        (j0, c0), (j1, c1) = table[-2], table[-1]
        return c1 + (c1 - c0) / (j1 - j0) * (j - j1)
    return ct


def propeller_tables(ct_of_j, section):
    """research/extra-300/ex05/derive_physics.py EX-14c: McCormick blade-element normal force and P-factor per radian of
    disc angle of attack (Selig, AIAA 2010-7938), from Ct(J) and the blade section {blades, chord_m, diameter_m,
    lift_slope, cd0}. A section may carry its own `solidity` (blade area over disc area, from a manufacturer's station/chord
    table: the electric Stik's APC 12x8E, FWU-34) in place of the single-chord estimate of the glow and basic Stik."""
    d = section['diameter_m']
    sigma = section['solidity'] if 'solidity' in section else \
        section['blades'] * section['chord_m'] * 0.8 * (d / 2) / (math.pi * (d / 2) ** 2)
    a_bl, cd_bl = section['lift_slope'], section['cd0']
    nf, pm = [], []
    for k in range(22):
        j = 0.05 * k
        if j == 0.0:
            nf.append([0.0, 0.0])
            pm.append([0.0, 0.0])
            continue
        ct = ct_of_j(j)
        lg = math.log(1 + (math.pi / j) ** 2)
        clb = 3 * j / (2 * math.pi) * (16 * ct / (sigma * math.pi ** 2 * j) + cd_bl)
        cn = sigma * math.pi * j ** 2 / 16 * (clb + a_bl * j / (2 * math.pi) * lg + math.pi / j * cd_bl)
        cm = sigma * math.pi * j ** 2 / 32 * (2 * math.pi / (3 * j) * clb + a_bl / 2 * (1 - (j / math.pi) ** 2 * lg)
                                             - math.pi / j * cd_bl)
        nf.append([round(j, 2), round(max(cn, 0.0), 6)])
        pm.append([round(j, 2), round(max(cm, 0.0), 6)])
    return nf, pm, sigma


def section_of(install):
    gp = {k: v['value'] for k, v in install['propeller'].items()}
    return {k: gp[k] for k in ('blades', 'chord_m', 'diameter_m', 'lift_slope', 'cd0')}


def propeller_terms(raw, ct_of_j, section, ct_note, section_note):
    nf, pm, sigma = propeller_tables(ct_of_j, section)
    p = raw['propulsion']['propeller']
    p['normal_force'] = _q(nf, '1', 'derived',
        'FWU-34 (%s; %s), EX-14c method: McCormick blade-element normal force per rad of disc angle of attack (Selig, '
        'AIAA 2010-7938), x rho n2 D4; Ct(J) of %s, solidity %.4f, section slope and cd0 of %s; not measured'
        % (SCRIPT, RECORD, ct_note, sigma, section_note))
    p['pfactor_moment'] = _q(pm, '1', 'derived',
        'FWU-34 (%s; %s), EX-14c method: McCormick P-factor yawing moment per rad of disc angle of attack (Selig, AIAA '
        '2010-7938), x rho n2 D5; same Ct(J) and section; not measured' % (SCRIPT, RECORD))
    return {'sigma': sigma}


# --- W4 FWU-34 tail wake ------------------------------------------------------------------------------------------
def _e0b2_pieces():
    spec = importlib.util.spec_from_file_location('stik_e0b2_geometry', E0B2)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    visual = json.loads(GEOMETRY.read_text(encoding='utf-8'))
    _, report = module.derive(visual, json.loads(BASE.read_text(encoding='utf-8-sig')))
    return report['pieces']


def _linear_chords(piece, axis, origin):
    """Linear chord [root, tip] with the footprint's own area and spanwise centroid (span measured from origin)."""
    area = moment = 0.0
    for footprint in piece['footprints']:
        pts = [(p[0], abs(p[axis] - origin)) for p in footprint['outline_le']['value']]
        a, _, cs = _shoelace(pts)
        area += a
        moment += a * cs
    span = max(abs(p[axis] - origin) for f in piece['footprints'] for p in f['outline_le']['value'])
    k = 2.0 * area / span
    c0 = 2.0 * k - 6.0 * moment / span ** 2
    return span, [c0, k - c0], area, moment / area


def wake(raw, hub, swirl):
    s = raw['aero']['surfaces']
    h, v = s['horizontal'], s['vertical']
    pieces, notes = [], {}
    for piece in _e0b2_pieces():
        horizontal = piece['surface'] == 'horizontal'
        outline = [p for f in piece['footprints'] for p in f['outline_le']['value']]
        if horizontal:
            plane = outline[0][2]
            span, chords, area, centroid = _linear_chords(piece, 1, 0.0)
            side = 1.0 if piece['name'].endswith('right') else -1.0
            root, direction = [h['position']['value'][0], 0.0, plane], [0.0, side, 0.0]
            aero_area = h['area']['value'] / 2
        else:
            bottom = min(p[2] for p in outline)
            span, chords, area, centroid = _linear_chords(piece, 2, bottom)
            root, direction = [v['position']['value'][0], 0.0, bottom], [0.0, 0.0, 1.0]
            aero_area = v['area']['value']
        notes[piece['name']] = {'footprint_area': area, 'centroid': centroid}
        how = ('FWU-34 (%s; %s): %s footprint of research/propwash/e0b2/derive_geometry.py (assets/aircraft/ugly-stik-60/'
               'geometry.json, the R06-A piece geometry); ' % (SCRIPT, RECORD, piece['name']))
        pieces.append({
            'surface': piece['surface'],
            'area': _q(round(aero_area, 6), 'm2', 'derived', how + 'the aero surface\'s own area (%s/%s), so the per-area '
                       'tail law is unchanged; footprint %.6f m2' % ('half the horizontal' if horizontal else 'vertical',
                                                                     'stabilizer' if horizontal else 'fin', area)),
            'root': _q([round(x, 6) + 0.0 for x in root], 'm', 'derived', how + 'x at the aero surface position, height '
                       'of the %s' % ('neutral stabilizer plane' if horizontal else 'rudder bottom edge')),
            'span_dir': _q(direction, '1', 'derived', how + 'outward from the root'),
            'span': _q(round(span, 6), 'm', 'derived', how + 'footprint span'),
            'chords': _q([round(c, 6) for c in chords], 'm', 'derived', how + 'linear chord with the footprint\'s area '
                         'and spanwise centroid (%.4f m from the root)' % centroid),
        })
    # Same piece order as the Extra: fin first, then the two stabilizer halves (right, then left).
    pieces.sort(key=lambda p: (p['surface'] != 'vertical', -p['span_dir']['value'][1]))
    deps = h['downwash_gradient']['value']
    raw['propulsion']['propeller']['slipstream'] = {
        'hub': _q([round(x, 12) + 0.0 for x in hub], 'm', 'derived',
                  'FWU-34 (%s; %s): this installation\'s propeller disc centre (datum plus thrust_line_offset; the base '
                  'Stik hub of research/propwash/e0b2/derive_geometry.py)' % (SCRIPT, RECORD)),
        'wash_factor': _q([0.8, 1.8], '1', 'borrowed',
                          'velocity added at the tail per disc induced velocity w (Selig, AIAA 2010-7938, eqs. 17-19, m = '
                          'V/(V + w)): 0.8 at m = 0 and 1.8 at m >= 0.75 (Fig. 5); the fleet value (P-51, Extra). No Stik '
                          'wake measurement'),
        'swirl_factor': _q(swirl, '1', 'estimated',
                           'part of the propeller\'s angular momentum that reaches the tail: research synthesis 0.5-0.8, the '
                           'fleet value; physics/slipstream.gd warns that the torque-scaled swirl has no measurement behind it'
                           if swirl == FLEET_SWIRL else 'FWU-34 (%s; %s): swirl left out. With the fleet\'s 0.6 the scripted '
                           'full-throttle dive (app/tests/test_glow_dive_support.gd, pitch and roll held, no rudder) yaws off and '
                           'ends at -59 deg instead of -79 deg; the torque-scaled swirl has no measurement (physics/slipstream.gd); '
                           'pilot acceptance of 0.6 is open (docs/research/fixed-wing-unification/FWU-stik-61fx-witness.md)'
                           % (SCRIPT, RECORD)),
        'vertical_drift': _q(round(1.0 - deps, 6), '1', 'derived',
                             'FWU-34 (%s; %s): 1 - d(eps)/d(alpha) of aero.surfaces.horizontal.downwash_gradient: the wake '
                             'drifts with the downwashed flow' % (SCRIPT, RECORD)),
        'propeller_sidewash': _q(1.0, '1', 'borrowed',
                                 'Ribner, NACA ARR L4I12a (1944) eq. 8: far-wake crossflow of a propeller at incidence, '
                                 'applied as published (1); also selects the piecewise swirl quadrature (P51-26). The quasi-'
                                 'static segmented wake is the one the Glow and prescribed routes support (EX-14c)'),
        'pieces': pieces,
    }
    return notes


# --- L FWU-39 lateral derivatives by the fleet rule (candidate GD) ------------------------------------------------
STUDY = 'docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md'
G0 = 9.80665
# Loader mass properties of the basic Stik (AircraftData.load_file, Godot 4.8-beta2): mass and start CG. lateral()
# checks them against the authored inventory, so a mass or balance change forces a re-derivation.
LOADER_MASS, LOADER_CG = 2.8786621383898, [0.10939243735198, 0.0, 0.00020837596465]
# Rule leaves written by lateral(); Cnr is the rule's too, but stored from D11g (within RULE_CNR_TOLERANCE).
RULE_KEYS = ('Clb', 'Clp', 'Clr', 'CYp', 'CYr')
RULE_CNR_TOLERANCE = 5e-4
CAMBER_FRACTION = 0.5


def fleet_rule(raw):
    """research/extra-300/ex05/derive_physics.py lines 354-453 on the Stik's own geometry, mass properties and CL_ref
    (level flight at the start speed); every term about the CG, transferred once to the ARP with the runtime's signs.
    Stik choices: the local law's own fin (slope, area, efficiency 1); wing-body Clb from D10-R5's lifting-line dihedral,
    DATCOM high-wing interference and the fleet's -0.03 CL_ref; body CYb -0.069 plus DATCOM dihedral side force; the
    body's own yaw damping (FWU-41) in Cnr. Moved here from research/fixed-wing-unification/stik-lateral/derive_lateral.py."""
    aero_dir = str(ROOT / 'research/aero')
    if aero_dir not in sys.path:
        sys.path.insert(0, aero_dir)
    from roll_damping import surface_roll_damping, refer_to_wing

    def v(x):
        return x['value']

    ref, c, s = raw['reference'], raw['aero']['coefficients'], raw['aero']['surfaces']
    S, b = v(ref['wing_area']), v(ref['wing_span'])
    arp = v(ref['aero_reference_point'])
    fin, ht = s['vertical'], s['horizontal']
    geo = json.loads(GEOMETRY.read_text())
    V = v(raw['start']['level_speed'])
    CL_ref = LOADER_MASS * G0 / (0.5 * RHO * V * V * S)
    CG = LOADER_CG
    CYb_v = -v(fin['lift_slope']) * v(fin['area']) / S
    l_v, z_v = v(fin['position'])[0] - CG[0], v(fin['position'])[2] - CG[2]
    dx, dz = CG[0] - arp[0], CG[2] - arp[2]
    body_datcom = -0.069
    dihedral_deg = geo['wing']['dihedral_deg']
    cy_dihedral = -0.0001 * dihedral_deg * 180.0 / math.pi
    CYb = CYb_v + body_datcom + cy_dihedral
    dihedral_ll = -0.01335 * dihedral_deg
    high_wing = -0.01549
    wing_cl = -0.03 * CL_ref
    wing_body = dihedral_ll + high_wing + wing_cl
    fin_arp = CYb_v * (v(fin['position'])[2] - arp[2]) / b
    Clb = wing_body + fin_arp
    Cnb = v(fin['lift_slope']) * v(fin['area']) / S * (v(fin['position'])[0] - arp[0]) / b + v(s['body_cn_beta'])
    CLa_h_share = v(ht['lift_slope']) * v(ht['area']) / S
    CLa_w = v(c['CLa']) - CLa_h_share
    Clp_wing = surface_roll_damping(CLa_w, b, S, 1.0, 0.0, 0.0, kappa=0.9)
    bh, Sh = geo['tail']['span'], v(ht['area'])
    free_slope_h = 3.22283609576427  # loader free stabiliser slope of this file
    Clp_tail = refer_to_wing(surface_roll_damping(free_slope_h, bh, Sh, 0.87, kappa=0.9), surface_area=Sh,
                             surface_span=bh, wing_area=S, wing_span=b, dynamic_pressure_ratio=1.0)
    CD_ref = v(c['CD0']) + v(c['k_induced']) * (CL_ref - v(c['CL_minD'])) ** 2
    Clp_drag = -CD_ref * (1 + 3 * 1.0) / (12 * (1 + 1.0))
    Clp_fin = 2 * CYb_v * (z_v / b) ** 2
    Clp_cg = Clp_wing + Clp_tail + Clp_drag + Clp_fin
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
                 Cnr_body=Cnr_body, Cnr_cg=Cnr_cg, AR=b * b / S, root_h=Sh / bh, dihedral_deg=dihedral_deg)
    return out, parts


def lateral(raw):
    """Write the rule's Clb, Clp, Clr, CYp, CYr (kind derived) and the exact wing-body Clb residual; CYb, Cnp, Cnb and
    the body keys keep their values and sources (record: why GD and not H1). Returns the rule and its parts."""
    inv = raw['inventory']
    mass = 0.0
    for item in inv:
        mass += item['mass']['value']
    cg = _inventory_cg(inv)
    if abs(mass - LOADER_MASS) > 1e-12 or any(abs(a - b) > 1e-12 for a, b in zip(cg, LOADER_CG)):
        raise ValueError('L: the inventory mass or CG moved; re-derive LOADER_MASS/LOADER_CG from the loader')
    rule, p = fleet_rule(raw)
    D = '%s; %s' % (SCRIPT, STUDY)
    text = {
        'Clb': 'FWU-39 fleet rule (%s), candidate GD: wing-body couple %.6f (D10-R5 lifting-line dihedral %.6f, DATCOM '
               'high wing %.5f, wing -0.03 CL_ref %.6f at CL_ref %.4f) + fin about the ARP %.6f; derived, not measured'
               % (D, p['dihedral_ll'] + p['high_wing'] + p['wing_cl'], p['dihedral_ll'], p['high_wing'], p['wing_cl'],
                  p['CL_ref'], p['fin_arp']),
        'Clp': 'FWU-39 fleet rule (%s), candidate GD: kappa-Weissinger wing %.6f (research/aero/roll_damping.py, CLa_w '
               '%.4f, kappa 0.9) + stabiliser %.6f + strip drag %.6f + fin %.6f about the CG, transferred with CYp to the '
               'ARP; derived, not measured' % (D, p['Clp_wing'], p['CLa_w'], p['Clp_tail'], p['Clp_drag'], p['Clp_fin']),
        'Clr': 'FWU-39 fleet rule (%s), candidate GD: CL_ref/4 (CL_ref %.4f, level at %.0f m/s) + fin %.6f about the CG, '
               'transferred with CYr to the ARP; derived, not measured' % (D, p['CL_ref'], p['V'], p['fin_cross']),
        'CYp': 'FWU-39 fleet rule (%s), candidate GD: fin 2 CYb_v z_v/b, CG arm %.4f m; derived, not measured'
               % (D, p['z_v']),
        'CYr': 'FWU-39 fleet rule (%s), candidate GD: fin -2 CYb_v l_v/b, CG arm %.4f m; derived, not measured'
               % (D, p['l_v']),
    }
    c, s = raw['aero']['coefficients'], raw['aero']['surfaces']
    for key in RULE_KEYS:
        c[key]['value'] = rule[key]
        c[key]['kind'] = 'derived'
        c[key]['source'] = text[key]
    s['wing_body_cl_beta']['value'] = rule['Clb'] - p['fin_arp']
    s['wing_body_cl_beta']['source'] = (
        'FWU-39 (%s), candidate GD: exact residual of the oracle Clb minus the fin about the ARP %.8f as the loader '
        'computes it; D10-R5 lifting-line dihedral, DATCOM high-wing interference and the wing at CL_ref; not measured'
        % (D, p['fin_arp']))
    return rule, p


def camber(raw):
    """FWU-33 split-camber-v1 on the Stik's own tail (research/fixed-wing-unification/tail_camber_scan.gd, 20 deg)."""
    h = raw['aero']['surfaces']['horizontal']
    h.pop('elevator_camber_fraction', None)
    h['elevator_camber_fraction'] = _q(CAMBER_FRACTION, '1', 'estimated',
        'FWU-33 (research/fixed-wing-unification/tail_camber_scan.gd on this file, 20 deg throw): first tenth with '
        'positive small-signal authority past the tail stall (f 0.4 -0.290, 0.5 +0.091 /rad); split-camber-v1; %s; not '
        'measured' % STUDY)


# --- The one rule -------------------------------------------------------------------------------------------------
def apply(raw, ct_of_j, section, ct_note, section_note, mechanisms=SHIPPED, swirl=SHIPPED_SWIRL):
    """Return a copy of a Stik-family installation with the selected mechanisms derived from its own Ct(J), blade
    section and hub. W2 and the aileron gain are aerodynamic and belong to the basic Stik (variants inherit them)."""
    raw = copy.deepcopy(raw)
    unknown = set(mechanisms) - set(ALL)
    if unknown:
        raise ValueError('unknown Stik-family mechanisms: %s' % sorted(unknown))
    if 'W1' in mechanisms:
        rereference(raw)
    if 'W2' in mechanisms:
        body_side_force(raw)
    if 'W3' in mechanisms or 'W4' in mechanisms:
        p = raw['propulsion']['propeller']
        if 'thrust_angles' not in p:  # the loader needs an explicit shaft for these laws; the Stik's is axial
            p['thrust_angles'] = _q([0.0, 0.0], 'deg', 'estimated',
                                    'FWU-34 (%s; %s): axial shaft, as every Stik variant; the propeller laws require an '
                                    'authored axis; no measured downthrust or right thrust' % (SCRIPT, RECORD))
    if 'W3' in mechanisms:
        propeller_terms(raw, ct_of_j, section, ct_note, section_note)
    if 'W4' in mechanisms:
        wake(raw, hub_le(raw), swirl)
    return raw


def basic():
    """The hand-owned basic Stik with this rule's keys re-derived: strip them, re-add them in a fixed order."""
    raw = json.loads(BASE.read_text(encoding='utf-8-sig'))
    for key in W2_KEYS:
        raw['aero']['surfaces'].pop(key, None)
    for key in PROPELLER_KEYS:
        raw['propulsion']['propeller'].pop(key, None)
    aileron(raw)
    lateral(raw)
    camber(raw)
    install = json.loads(BASIC_SECTION.read_text(encoding='utf-8'))
    p = raw['propulsion']['propeller']
    return apply(raw, table_ct(p['ct_table']['value']), section_of(install),
                 'this propeller\'s own ct_table (%s)' % p['name'],
                 'the same APC Sport 12x6 blade of app/data/glow/stik_61fx_2t.json')


def render(value):
    return (json.dumps(value, indent=2, ensure_ascii=False) + '\n').replace('\n', '\r\n').encode('utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='fail if the basic Stik differs from this rule')
    args = parser.parse_args()
    data = render(basic())
    if args.check:
        if BASE.read_bytes() != data:
            raise SystemExit('Stale: ' + str(BASE.relative_to(ROOT)) + '; run ' + SCRIPT)
        raw = json.loads(BASE.read_text(encoding='utf-8-sig'))
        rule, _ = fleet_rule(raw)
        stored = raw['aero']['coefficients']['Cnr']['value']
        if abs(rule['Cnr'] - stored) > RULE_CNR_TOLERANCE:
            raise SystemExit('Cnr: stored D11g %r differs from the rule %.5f by more than %g; run research/aero/d11g'
                             % (stored, rule['Cnr'], RULE_CNR_TOLERANCE))
        print('Basic Stik family terms current (Cnr: D11g %r, rule %.5f)' % (stored, rule['Cnr']))
    else:
        BASE.write_bytes(data)
        print('Wrote the basic Stik family terms')


if __name__ == '__main__':
    main()
