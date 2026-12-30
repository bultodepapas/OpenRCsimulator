"""FLP-02/03/07. Generate the three experimental Heron installations and N120 cycle data."""
import argparse
import ast
import hashlib
import json
import math
import runpy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'app/data'
sys.path.insert(0, str(ROOT / 'research/p51/p51-06'))
sys.path.insert(0, str(ROOT / 'research/p51/p51-20'))
sys.path.insert(0, str(ROOT / 'research/aircraft-standardization'))
sys.path.insert(0, str(ROOT / 'research/aero'))
sys.path.insert(0, str(ROOT / 'research/glow-engines'))
from aileron_effectiveness import derive_effectiveness
from antisymmetric_loading import antisymmetric_factor
from bem import bem_tables
from ground_effect_vlm import ALPHA, fit_planform
from physical_identity import validate_physical_identity
from build_installations import static_rpm, fuel_feed
from rate_moments import rate_moments_at_arp
from roll_damping import refer_to_wing, surface_roll_damping
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates
import carburetor
import cycle_oracle
import stik_witness
import stopped_propeller

disc_loads = runpy.run_path(str(ROOT / 'research/mega-stick/build_aircraft.py'))['disc_loads']

SOURCE = "FLP estimate, research/heron-110/build_aircraft.py and docs/research/floatplane-2026-12-29.md"
DONOR = "Dimensionless Mega Stick high-wing surrogate, uncalibrated on Heron"
GEOMETRY = 'assets/aircraft/heron-110/generate.py'
AERO = "FLP-03c, research/heron-110/build_aircraft.py from " + GEOMETRY
AREA, SPAN = .982, 2.794
CHORD = AREA / SPAN
ARP = [.095, 0, .13]
SPEED = 16.
H_POS, SH, H_SPAN = [1.20, 0, .015], .258, .96
V_POS, SV = [1.20, 0, .16], .094
SECTION_CM = -.05
# Effective incidence, downwash included. It sets the stick-free speed: level flight near 16 m/s with a neutral stick.
TAIL_INCIDENCE = -.055
TRIM = ', rigged for level flight near 16 m/s with a neutral stick'
TAIL_FLOW = .9  # dynamic pressure at the tail over free stream, as on the other airplanes
PROPS = {'g30': (18, 8), 'n120': (16, 8), 'e6s': (19, 10)}
PACK_BYTES = (DATA / 'batteries/packs/lipo-6s1p-5000-30c-class.json').read_bytes()
PACK = json.loads(PACK_BYTES)
OS = 'https://www.os-engines.co.jp/english/line_up/engine/air/aircraft/catalog/19210.htm'
SCORPION = 'https://www.scorpionsystem.com/catalog/aeroplane/a_series/A_50_series/A_5025_415/'
N120 = 'heron_110_n120'


def q(value, unit, source=SOURCE):
    return dict(value=value, unit=unit, kind="estimated", source=source)


def derived(value, unit, detail=''):
    return dict(value=round(value, 12), unit=unit, kind='derived', source=AERO + detail)


def drawing():
    """The tables of the Blender source, read without Blender. Heights there run down from the wing plane."""
    tree = ast.parse((ROOT / GEOMETRY).read_text(encoding='utf-8'))
    loops = {}
    for node in ast.walk(tree):
        if isinstance(node, ast.For) and isinstance(node.iter, ast.List):
            names = tuple(n.id for n in ast.walk(node.target) if isinstance(n, ast.Name))
            try:
                loops.setdefault(names, []).append(ast.literal_eval(node.iter))
            except ValueError:
                pass
    (cabin,), (panels,) = loops['x', 'w', 'roof', 'floor'], loops['name', 'lo', 'hi']
    fins, = loops['name', 'profile']
    slabs, = loops['name', 'start', 'end', 'size']
    return dict(cabin=cabin, aileron=dict((row[0], row[1:]) for row in panels)['aileron'],
                fin=dict(fins), tail={row[0]: row[1:] for row in slabs})


def slope(aspect):
    """Helmbold finite-wing lift slope with a section slope of 0.9 * 2 pi."""
    return 2 * math.pi * aspect / (2 + math.sqrt(4 + (aspect / .9)**2))


def flap_gain(fraction):
    """Thin-airfoil plain flap, with 0.8 for viscosity and gap losses."""
    angle = math.acos(2 * fraction - 1)
    return .8 * (1 - (angle - math.sin(angle)) / math.pi)


def integrate(rows, value):
    """Trapezoids of value(row) over the first column."""
    return math.fsum(abs(b[0] - a[0]) * (value(a) + value(b)) / 2 for a, b in zip(rows, rows[1:]))


def aerodynamics(aero, mass, cg):
    """Replace the donor's wing, tail and fuselage terms by this airframe's. Both flight laws read these numbers.

    Still the donor's: profile drag, control drag, stall limits and separated flow.
    """
    draw = drawing()
    aspect = SPAN * SPAN / AREA
    aw, ah = slope(aspect), slope(H_SPAN**2 / SH)
    clref = mass * 9.80665 / (.5 * 1.225 * SPEED**2 * AREA)

    wing = dict(span=SPAN, root_chord=CHORD, tip_chord=CHORD, le_z_root=0., le_z_tip=0., chord_plane_y=0.,
                incidence_deg=0., dihedral_deg=0., washout_deg=0.)
    start, _, half_tail = draw['tail']['stabilizer']
    hinge, tail_te, elevator_half = draw['tail']['elevator_hinge']
    free, _, induced, downwash = fit_planform(wing, dict(stab_half_span=half_tail, stab_y=H_POS[2] - ARP[2],
                                              stab_root_le_z=start, stab_tip_le_z=start,
                                              stab_root_chord=SH / H_SPAN, stab_tip_chord=SH / H_SPAN))
    gradient = free['eps'] / ALPHA
    tail_slope = ah * TAIL_FLOW * (1 - gradient)
    share = tail_slope * SH / AREA
    # The elevator leaves start outboard of the tailpost.
    elevator = flap_gain((tail_te - hinge) / (tail_te - start)) * (elevator_half - .088) / half_tail
    ce_h = elevator / (1 - gradient)
    cla, clde = aw + share, share * ce_h

    fin, rudder = draw['fin']['fin'], draw['fin']['rudder_hinge']
    height = abs(fin[-1][0] - fin[0][0])
    # 1.55 for the end plate of the fuselage and stabilizer, 0.85 for the sidewash and wake, as on the Impulso XL.
    av = .85 * slope(1.55 * height**2 / SV)
    rudder_area = integrate(rudder, lambda row: row[2] - row[1])
    ce_v = flap_gain(rudder_area / (rudder_area + integrate(fin, lambda row: row[2] - row[1])))
    cy_v = -av * SV / AREA
    cy_dr = -cy_v * ce_v

    cabin = draw['cabin']
    # Rounded-box sections fill about 0.9 of their frame.
    volume = integrate(cabin, lambda row: .9 * 2 * row[1] * (row[3] - row[2]))
    side = integrate(cabin, lambda row: row[3] - row[2])
    side_x = -integrate(cabin, lambda row: row[0] * (row[3] - row[2])) / side
    side_z = ARP[2] - integrate(cabin, lambda row: (row[3]**2 - row[2]**2) / 2) / side
    width, depth = max(2 * row[1] for row in cabin), max(row[3] - row[2] for row in cabin)
    # Munk's slender-body yawing moment, apparent mass factor 0.86. Each float encloses about 7 litres.
    body_cn = -2 * .86 * (volume + 2 * .007) / (AREA * SPAN)
    body_cy = -2 * 1.3 * .8 * width * depth / AREA
    # No dihedral. The fuselage under the wing and the lift add the rest (DATCOM, as on the P-51 and F4U).
    body_cl = -1.2 * math.sqrt(aspect) * (ARP[2] - side_z) / SPAN * 2 * depth / SPAN - .03 * clref

    inner, outer = draw['aileron']
    aileron = flap_gain((.363 - .278) / .363)
    lift = aw * aileron * CHORD * (outer - inner) / AREA
    roll = -aw * aileron * CHORD * (outer**2 - inner**2) / 2 / (AREA * SPAN)
    roll *= antisymmetric_factor(SPAN, [(0., CHORD), (SPAN / 2, CHORD)], lambda y: float(inner <= y <= outer), kappa=.9)
    tau = derive_effectiveness(AREA, SPAN, cla, share, roll, (CHORD, CHORD))

    # Rate derivatives about the CG, then moved to the aerodynamic reference point once (FWU-39).
    lh, lv, zv = H_POS[0] - cg[0], V_POS[0] - cg[0], V_POS[2] - cg[2]
    dx, dz = cg[0] - ARP[0], cg[2] - ARP[2]
    clq = 2 * TAIL_FLOW * ah * SH / AREA * lh / CHORD
    cyr, cyp = -2 * cy_v * lv / SPAN, 2 * cy_v * zv / SPAN
    cmq, cnr = rate_moments_at_arp(cmq_cg=-clq * lh / CHORD, cnr_cg=-cyr * lv / SPAN - .02, clq=clq, cyr=cyr,
                                   cg_aft_of_arp=dx, chord=CHORD, span=SPAN)
    clp = surface_roll_damping(aw, SPAN, AREA, 1., kappa=.9)
    clp += refer_to_wing(surface_roll_damping(ah, H_SPAN, SH, 1., kappa=.9), surface_area=SH, surface_span=H_SPAN,
                         wing_area=AREA, wing_span=SPAN, dynamic_pressure_ratio=TAIL_FLOW)
    drag = aero['coefficients']['CD0']['value'] + .052 * (clref - aero['coefficients']['CL_minD']['value'])**2
    # FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fin already does.
    zero_lift = .25  # 2 degrees of zero-lift angle for the drawn camber and about one of rigging
    angle = level_angle(clref, zero_lift, cla)
    planform = [(0., CHORD), (SPAN / 2, CHORD)]
    factors = induced_yaw(SPAN, planform, lambda y: float(inner <= y <= outer), kappa=.9)
    profile = aero['coefficients']['CD0']['value'] / 3
    wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(angle, clref, factors, clp=clp - drag / 6, cnr=-profile)
    roll_body, yaw_body = aileron_moments(angle, clref, factors, clda=roll)
    clp = wing_clp + cyp * zv / SPAN + dz * cyp / SPAN
    cnr += wing_cnr + profile  # the lumped -0.02 above holds the wing's share in stability axes
    cross = -2 * cy_v * lv * zv / SPAN**2
    h_arm, v_arm, v_z = H_POS[0] - ARP[0], V_POS[0] - ARP[0], V_POS[2] - ARP[2]
    cma = -share * h_arm / CHORD
    coefficients = dict(
        CLa=cla, CLq=clq, CLde=clde, CLda_each=lift, Cma=cma, Cmq=cmq, Cmde=-clde * h_arm / CHORD,
        Cm0=SECTION_CM + cma * TAIL_INCIDENCE, Cmda_each=-.12 * lift,
        CYb=cy_v + body_cy, CYp=cyp, CYr=cyr, CYdr=cy_dr, Clb=cy_v * v_z / SPAN + body_cl, Clp=clp,
        Clr=wing_clr + cross + dz * cyr / SPAN, Clda_right=roll_body, Clda_left=-roll_body, Cldr=cy_dr * v_z / SPAN,
        Cnb=-cy_v * v_arm / SPAN + body_cn, Cnp=wing_cnp + cross - dx * cyp / SPAN, Cnr=cnr,
        Cnda_right=yaw_body, Cnda_left=-yaw_body, Cndr=-cy_dr * v_arm / SPAN)
    for key, value in coefficients.items():
        aero['coefficients'][key] = derived(value, aero['coefficients'][key]['unit'])
    # Trefftz efficiency 0.77.
    aero['coefficients'].update(CL0=q(zero_lift, '1'), k_induced=q(.052, '1'))
    aero['reference_coefficients']['CLadot'] = derived(
        2 * TAIL_FLOW * ah * SH / AREA * h_arm / CHORD * gradient, '1/rad', ', tail downwash lag')
    aero['ground_effect'] = {
        f'{term}_{key}': derived(round(value, 6), '1', ', image vortex lattice in ground_effect_vlm.py')
        for term, fit in (('induced', induced), ('downwash', downwash))
        for key, value in zip(('coefficient', 'exponent'), fit)}
    surfaces = aero['surfaces']
    surfaces['horizontal'].update(
        area=q(SH, 'm2'), position=q(H_POS, 'm'), incidence=q(TAIL_INCIDENCE, 'rad', SOURCE + TRIM),
        lift_slope=derived(tail_slope, '1/rad'), downwash_gradient=derived(gradient, '1'),
        control_effectiveness=derived(ce_h, '1'))
    surfaces['vertical'].update(area=q(SV, 'm2'), position=q(V_POS, 'm'), lift_slope=derived(av, '1/rad'),
                                control_effectiveness=derived(ce_v, '1'))
    surfaces.update(
        wing_aileron_effectiveness=derived(tau, '1', ', six-strip calibration to Clda'),
        wing_section_cm_ac=q(SECTION_CM, '1', SOURCE + ', 2.3 percent drawn camber'),
        body_cn_beta=derived(body_cn, '1/rad', ', Munk moment of the fuselage and floats'),
        body_cy_beta=derived(body_cy, '1/rad', ', fuselage width and depth'),
        wing_body_cl_beta=derived(body_cl, '1/rad', ', high wing without dihedral'),
        body_crossflow_area=derived(.91 * side, 'm2', ', projected fuselage side'),
        body_crossflow_position=dict(derived(0, 'm', ', fuselage side centroid'), value=[round(side_x, 6), 0, round(side_z, 6)]))


def inventory(variant):
    # LE x aft, y right, z above thrust line. Shell mass excludes spreaders and rudders.
    items = []

    def part(key, mass, pos, size):
        items.append(dict(id=key, name=key.replace('_', ' '), mass=q(mass, 'kg'),
                          position=q(pos, 'm'), size=q(size, 'm')))

    for sign, side in [(-1, "left"), (1, "right")]:
        part('wing_' + side, .87, [.159, sign*.64, .13], [.35, 1.28, .05])
        part('float_' + side, .60, [.091, sign*.30, -.333], [1.41, .1, .1])
        part('water_rudder_' + side, .05, [.849, sign*.30, -.35], [.16, .02, .15])
    part('float_frame', .36, [.112, 0, -.19], [.55, .6, .23])
    diameter = PROPS[variant][0] * .0254
    if variant == 'g30':
        part('engine', 1.11, [-.307, 0, 0], [.19, .13, .18])
        part('propeller', .105, [-.435, 0, 0], [.025, diameter, diameter])
        part('ignition_pack', .09, [-.135, 0, -.03], [.085, .05, .045])
        part('fuel_tank', .08, [.035, 0, 0], [.13, .06, .065])
    elif variant == 'n120':
        part('engine_and_silencer', .823, [-.378, 0, 0], [.12, .15, .15])
        part('engine_mount', .085, [-.279, 0, 0], [.12, .08, .06])
        part('propeller', .09, [-.435, 0, 0], [.025, diameter, diameter])
        part('fuel_tank', .09, [-.15, 0, 0], [.13, .07, .06])
    else:
        part('motor', .5484, [-.389, 0, 0], [.053, .059, .059])
        part('standoffs_and_hardware', .2162, [-.291, 0, 0], [.144, .08, .08])
        part('esc', .155, [-.16, 0, -.04], [.075, .0365, .027])
        part('propeller', .11, [-.435, 0, 0], [.025, diameter, diameter])
        part('battery_main', PACK['mass_kg']['value'], [0, 0, -.02], PACK['dimensions_m']['value'])
        items[-1].update(energy_source='lipo', mass=PACK['mass_kg'], size=PACK['dimensions_m'])
    part('tail', .36, [1.24, 0, .061], [.31, .79, .24])
    part('fuselage', 1.40, [.163, 0, .031], [1.31, .17, .22])
    # Locate the remaining radio/servo package to balance the empty installation.
    dry_cg = .1183 if variant == 'n120' else .1143
    station = (dry_cg * math.fsum(i['mass']['value'] for i in items) + dry_cg * .25
               - math.fsum(i['mass']['value'] * i['position']['value'][0] for i in items)) / .25
    assert -.22 < station < 1.15, station
    part('radio', .25, [station, 0, .015 if variant == 'g30' else .065], [.18, .10, .055])
    if variant == 'g30':
        # Use the registered generic two-stroke premix for this fictional engine.
        part('fuel_flight', round(.300 * (40 * .745 + .862) / 41, 6), [.035, 0, 0], [.12, .05, .05])
        items[-1]['energy_source'] = 'gasoline'
    elif variant == 'n120':
        part('fuel_flight', .350 * .85692, [-.15, 0, 0], [.12, .06, .05])
        items[-1].update(energy_source='glow_fuel', name='usable glow premix')
    return items


def gasoline(propulsion, diameter, cp):
    curve = [[1000, 135], [1600, 260], [3000, 650], [5000, 1450], [7000, 2290],
             [8500, 2760], [9500, 2360], [10800, 480]]

    def friction(rpm):
        return (.13 + .03 * rpm / 1000) * math.tau * rpm / 60

    def load(rpm):
        return cp[0][1] * 1.225 * (rpm / 60)**3 * diameter**5

    low, high = 1600., 10800.
    for _ in range(48):
        rpm = (low + high) / 2
        brake = next(p + (r-p)*(rpm-a)/(b-a) for (a, p), (b, r) in zip(curve, curve[1:]) if a <= rpm <= b)
        if brake > load(rpm):
            low = rpm
        else:
            high = rpm
    shaft = dict(power_curve=q(curve, "rpm, W"), friction_torque=q([.13, .03], "N·m, N·m/krpm"),
                 idle_power=q(friction(1600) + load(1600), 'W'),
                 peak_indicated_power=q(max(p + friction(r) for r, p in curve), 'W'))
    propulsion.update(description="G30 gasoline single, generic registered 40:1 blend, estimated 18x8",
                      engine=dict(name="Heron G30", shaft=shaft, peak_power=q(2760, 'W'),
                                  peak_power_rpm=q(8500, 'rpm'), max_rpm_static=q(low, 'rpm'),
                                  idle_rpm=q(1600, 'rpm'), lag_time_constant=q(.25, 's')))
    propulsion['fuel_consumption']['idle_flow'] = q(.000035, 'kg/s')


def electric(d, blade):
    d.pop('fuel_system')
    d['capabilities']['energy'] = 'pack_ecm'
    power = d['propulsion']
    power.pop('engine')
    power.pop('fuel_consumption')
    # Shared finite-pack supervisor parameters, including a generic soft cutoff.
    donor = json.loads((DATA / 'aircraft/battery/stik_electric_6s_pack.json').read_bytes())['propulsion']
    battery = donor['battery']
    battery.update(pack=dict(id=PACK['id'], sha256=hashlib.sha256(PACK_BYTES).hexdigest()),
                   mount_inventory_id='battery_main')
    # Treat published internal resistance as winding equivalent. No-load rpm
    # follows from the three-constant model, not an independent bench reading.
    kv, resistance, i0 = 415, .00545, 2.15
    motor = dict(kv_rpm_per_volt=q(kv, 'rpm/V', SCORPION),
                 resistance_ohm=q(resistance, 'ohm', SCORPION + '; assumed winding equivalent'),
                 resistance_scope='motor_winding_equivalent', no_load_current_a=q(i0, 'A', SCORPION),
                 no_load_context=dict(voltage_v=q(20., 'V', SCORPION), rpm=q((20.-i0*resistance)*kv, 'rpm'),
                                      temperature_c=q(25., '°C')))
    d['description'] += ' 415 rpm/V, 6S 5 Ah class pack, ideal ESC with generic soft cutoff.'
    power.pop('description', None)
    power.update(kind='electric_prop', motor=motor, battery=battery, esc=donor['esc'])
    prop = power['propeller']
    prop.pop('rotation')
    prop['stopped_drag'] = stopped_propeller.stopped_drag(
        stopped_propeller.solidity(blade, 2), stopped_propeller.blade_angle(*PROPS['e6s']))


def glow_profile():
    # Similarity estimate in normalized rpm. Fit one point only, leaving the rest
    # of the donor's combustion and breathing assumptions explicitly provisional.
    profile = json.loads((DATA / 'glow/os_max_55ax_candidate.json').read_bytes())
    profile.update(id=N120 + '_profile', manufacturer='OpenRC', model='Heron N120 (120AX-class estimate)')
    params = profile['parameters']
    for key in ('mechanical_torque_nm', 'delivery_ratio', 'trapping_efficiency',
                'scavenge_pressure_pa', 'indicated_efficiency'):
        factor = 19.96 / 8.93 if key == 'mechanical_torque_nm' else 1.
        params[key] = q([[rpm*9000/16000, value*factor] for rpm, value in params[key]['value']],
                        params[key]['unit'], SOURCE + '; MAX-55AX candidate at scaled rpm, torque by displacement')
    params.update(displacement_m3=q(19.96e-6, 'm3', OS), bore_m=q(.0304, 'm', OS), stroke_m=q(.0275, 'm', OS),
                  reciprocating_mass_kg=q(.025*.647, 'kg', SOURCE + '; 2.5% of 647 g dry engine'))
    operation = profile['operation']
    operation.update(max_rpm=q(18000., 'rpm', SOURCE + '; numerical curve extent only'),
                     rated_rpm=q(9000., 'rpm', OS), recommended_max_rpm=q(9500., 'rpm', OS),
                     rated_power_w=q(3.1 * 735.49875, 'W', OS + '; metric PS to W'))
    # Admission is relative to wide-open flow at this rpm in carburetor.py.
    cycle = cycle_oracle.family_inputs(profile, 9000., admission=1.,
                                       mixture=operation['nominal_mixture']['value'], rho=1.225)
    loss = cycle['mechanical_torque_nm'] + cycle['pumping_torque_nm']
    factor = (operation['rated_power_w']['value'] / (math.tau*150) + loss) / cycle['indicated_mean_torque_nm']
    for row in params['indicated_efficiency']['value']:
        row[1] *= factor
    params['indicated_efficiency']['source'] += '; scaled to 3.1 PS at full throttle, 9000 rpm'
    return profile


def glow_installation(profile):
    installation = json.loads((DATA / 'glow/stik_61fx_2t.json').read_bytes())
    installation.update(profile='res://data/glow/' + profile['id'] + '.json', fuel_feed=fuel_feed(True))
    installation['fuel_feed']['carburetor_position'] = q([-.385, 0, .02], 'm')
    params = profile['parameters']
    demand = carburetor.demand_m3_s(9000., carburetor.sample_table(params['delivery_ratio']['value'], 9000.),
                                    params['displacement_m3']['value'], 1.)
    area = carburetor.effective_area_for_capacity(demand * carburetor.demand_ratio_for_charge(1.-6000./101325.))
    settings = installation['settings']
    settings.update(throttle_effective_area_m2=q(area, 'm2'), idle_opening=q(.015, '1'),
                    throttle_travel_exponent=q(.55, '1'))
    settings['thermal'].update(heat_capacity_j_k=q(235., 'J/K'), cooling_base_w_k=q(2.3, 'W/K'),
                               cooling_airflow_w_s_m_k=q(.19, 'W/(K m/s)'))
    prop = installation['propeller']
    prop.update(diameter_m=q(16*.0254, 'm'), pitch_m=q(8*.0254, 'm'), chord_m=q(.023, 'm'),
                zero_lift_angle_rad=q(-.075, 'rad'), max_rpm=q(190000/16, 'rpm',
                'APC sport envelope estimate, https://www.apcprop.com/technical-information/rpm-limits/'))
    return installation


def glow(d, profile, install):
    d['capabilities']['energy'] = 'finite_glow_fuel'
    d['fuel_system']['tanks'][0].update(fuel='glow_10n_18castor', capacity=q(.35, 'l'), unusable=q(.005, 'l'),
                                       pickup='clunk', feed='suction_muffler')
    power = d['propulsion']
    power.pop('fuel_consumption')
    settings = install['settings']
    prop = {key: term['value'] for key, term in install['propeller'].items()}
    idle, full = (static_rpm(profile, prop, settings['throttle_effective_area_m2']['value'],
                             settings['idle_opening']['value'], settings['throttle_travel_exponent']['value'], servo)
                  for servo in (0., 1.))
    assert 1800. <= idle < full <= min(profile['operation']['recommended_max_rpm']['value'], prop['max_rpm'])
    power.update(description='N120 two-stroke glow, 10% nitromethane and 18% castor by volume',
                 engine=dict(name='Heron N120', peak_power=profile['operation']['rated_power_w'],
                             peak_power_rpm=profile['operation']['rated_rpm'], max_rpm_static=q(full, 'rpm'),
                             idle_rpm=q(idle, 'rpm'), lag_time_constant=q(.25, 's'),
                             glow_installation='res://data/glow/' + N120 + '.json'))
    # The installed glow law uses its annuli directly. Derive the reference
    # tables and disc-angle coefficients from that same section and chord.
    diameter = prop['diameter_m']
    ct, cp = [], []
    for k in range(31):
        j = k / 20
        load = cycle_oracle.propeller_load(9000., j*150*diameter, 1.225, prop)
        if load['thrust_n'] > 0.:
            assert load['ideal_power_bound_pass'], (j, load)
        ct.append([j, round(load['thrust_n'] / (1.225*150**2*diameter**4), 6)])
        # The v2 glow Cp table describes the motoring branch only.
        if load['shaft_power_w'] >= 0.:
            cp.append([j, round(load['shaft_power_w'] / (1.225*150**3*diameter**5), 6)])
    normal, moment, _ = stik_witness.propeller_tables(stik_witness.table_ct(ct), stik_witness.section_of(install))
    return ct, cp, normal, moment


def power(d, cg, variant, profile, install):
    propulsion = d['propulsion']
    hub = [-.435, 0, 0]
    width, pitch = PROPS[variant]
    diameter = width*.0254
    if variant == 'n120':
        ct, cp, normal, moment = glow(d, profile, install)
        inertia = .060*diameter**2/12 + .00024
    else:
        blade = [[.2, .10], [.4, .14], [.6, .13], [.8, .10], [1., .04]]
        # End the electric map in windmilling before post-stall extrapolation.
        # At high J the runtime transitions to the locked-blade drag law.
        ct, cp = bem_tables(diameter, pitch*.0254, 2, blade, pitch_factor=1.1 if variant == 'g30' else 1.,
                            j_max=1.1 if variant == 'e6s' else 2.)
        normal, moment = disc_loads(blade, ct, 2)
        if variant == 'g30':
            gasoline(propulsion, diameter, cp)
            inertia = .075*diameter*diameter/12 + .00036
        else:
            electric(d, blade)
            # The thin electric prop exceeded its trial rpm limit. Assume a
            # Sport-class blade (225000 / diameter in inches on electric).
            # https://www.apcprop.com/technical-information/rpm-limits/
            inertia = .100*diameter**2/12 + .00019
    prop = propulsion['propeller']
    prop.update(name=f"{width}x{pitch} two-blade", diameter=q(diameter, 'm'), ct_table=q(ct, '1'), cp_table=q(cp, '1'),
                normal_force=q(normal, '1'), pfactor_moment=q(moment, '1'), rotating_inertia=q(inertia, 'kg·m2'),
                thrust_line_offset=q([x-y for x, y in zip(hub, cg)], 'm'), thrust_angles=q([0., 0.], 'deg'))
    if variant == 'e6s':
        prop['name'] = '19x10 two-blade Sport-class estimate on electric motor'
    prop['slipstream']['hub'] = q(hub, 'm')
    prop['slipstream']['vertical_drift'] = derived(
        1 - d['aero']['surfaces']['horizontal']['downwash_gradient']['value'], '1', ', downwashed share')
    for piece in prop['slipstream']['pieces']:
        vert = piece['surface'] == 'vertical'
        span, area = (.365, .094) if vert else (.48, .129)
        piece.update(span=q(span, 'm'), area=q(area, 'm2'), root=q([1.20, 0, .015], 'm'),
                     chords=q([1.1*area/span, .9*area/span], 'm'))


def build(variant, profile, install):
    d = json.loads((DATA / 'aircraft/mega_stick.json').read_bytes())

    def provenance(obj):
        if isinstance(obj, dict):
            if 'value' in obj:
                obj.update(kind='borrowed', source=DONOR)
            else:
                for part in obj.values():
                    provenance(part)
        if isinstance(obj, list):
            for part in obj:
                provenance(part)
    provenance(d)
    d.update(id='heron-110-' + variant,
             description=f'Heron 110 experimental floatplane. Estimated {variant.upper()} installation.')
    d.pop('landing_gear')
    d['capabilities']['gear'] = 'locked_up'
    d['inventory'] = items = inventory(variant)
    mass = math.fsum(i['mass']['value'] for i in items)
    cg = [math.fsum(i['mass']['value'] * i['position']['value'][k] for i in items) / mass for k in range(3)]
    d['balance'].update(plan_cg=q(cg, 'm'), firewall=q([-.219, 0, 0], 'm'), cg_tolerance=q(.001, 'm'))
    d['fuel_system']['tanks'][0].update(capacity=q(.30, 'l'), unusable=q(.01, 'l'))
    d['plausibility']['mass_range'] = q([6., 7.26], 'kg')
    d['start']['level_speed'] = q(SPEED, 'm/s')
    d['reference'].update(wing_area=q(AREA, 'm2'), wing_span=q(SPAN, 'm'), mean_chord=q(CHORD, 'm'),
                          aero_reference_point=q(ARP, 'm'))
    for k, throw in zip(('aileron', 'elevator', 'rudder'), (26., 21., 25.)):
        d['controls']['max_throw'][k] = q(throw, 'deg')
        d['controls']['rates']['normal'][k] = q(.75, '1')
    # Sport has full travel. Its exponential keeps the roll response around neutral equal to Normal's.
    rates = d['controls']['rates']
    normal = rates['normal']['aileron']['value'] * (1 - rates['normal']['aileron_expo']['value'])
    rates['sport']['aileron_expo'] = derived(1 - normal, '1', ', equal center response to Normal')
    aero = d['aero']
    aero['source'] = DONOR
    aerodynamics(aero, mass, cg)
    probes = [('nose', [-.30, 0, -.1]), ('belly', [.15, 0, -.14]), ('fin_top', [1.30, 0, .38]),
              ('tail_end', [1.445, 0, .012]), ('spinner', [-.479, 0, 0])]
    for sign, side in [(-1, 'left'), (1, 'right')]:
        probes += [(side+'_wing_tip', [.15, sign*1.397, .13]), (side+'_stab_tip', [1.26, sign*.48, .015])]
    d.update(crash_hull=q([p for _, p in probes], 'm'), crash_hull_ids=['probe_'+key for key, _ in probes],
             crash_hull_components=[key for key, _ in probes])
    power(d, cg, variant, profile, install)
    validate_physical_identity(d)
    return d


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    check = parser.parse_args().check
    profile = glow_profile()
    install = glow_installation(profile)
    outputs = {DATA / f'glow/{N120}_profile.json': profile, DATA / f'glow/{N120}.json': install}
    for variant in PROPS:
        outputs[DATA / f'floatplanes/heron_110_{variant}.json'] = build(variant, profile, install)
    for path, value in outputs.items():
        payload = json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False) + '\n'
        if check:
            if not path.exists() or payload != path.read_text(encoding='utf-8'):
                raise SystemExit('Regenerate ' + str(path))
        else:
            path.parent.mkdir(exist_ok=True)
            path.write_bytes(payload.encode('utf-8'))
