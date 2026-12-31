#!/usr/bin/env python3
"""Build the estimated Impulso XL 6S installations. Pass --check to verify both files.

The V3 equipment sheet supplies gross dimensions, flying weight and hardware.
The original Blender design supplies stations and envelopes. The control setup,
component breakdown, flight coefficients and handling are simulator estimates.
The generator uses the shared FWU aero methods, without inheriting a donor plane.
"""
import argparse
import ast
import copy
import hashlib
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BLENDER = HERE.parent / "blender"
DATA = ROOT / "app/data/aircraft"
PACK_ID = "lipo-6s1p-2600-30c-class"
for path in ("aero", "aircraft-standardization", "p51/p51-20", "p51/p51-06"):
    sys.path.insert(0, str(ROOT / "research" / path))
from aileron_effectiveness import derive_effectiveness
from bem import bem_tables
from antisymmetric_loading import antisymmetric_factor
from physical_identity import validate_physical_identity
from rate_moments import rate_moments_at_arp
from roll_damping import refer_to_wing, surface_roll_damping
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates
import ground_effect_vlm as vlm
import stopped_propeller

SOURCE = "assets/aircraft/impulso-xl/physics/build_aircraft.py"
GEOMETRY = "assets/aircraft/impulso-xl/blender/"
SHEET = "https://www.precisionaerobatics.com/wp-content/uploads/2021/12/ADXL-iPAs-set-up.pdf"
MOTOR = "https://precisionaerobatics.com/thrustwp/product/thrust-60-revo-24-poles-motor-with-rotorkool-technology/"
SERVO = "https://www.precisionaerobatics.com/product/nexatec-nxt-200hv/"
BENCH = MOTOR + " VOX 16x7 on 6S, 23.16 V, 45 A, 8055 rpm and 5443 g static with Quantum 70 Pro"
DIMS = {key: row["value"] for key, row in json.loads((BLENDER / "dimensions.json").read_text()).items()
        if key != "frame"}
LE, HINGE, ROOT_TE, TIP_TE, _ = DIMS["wing"]
S = DIMS["area"] * .0254**2
B = DIMS["span"] / 1000
C = S / B
CR = (ROOT_TE - LE) / 1000
CT = 2*C - CR  # preserve the gross area across the rounded tips
SH, SV = .145567, .073758  # gross projections of the separate surfaces, including horn balances
MASS = 2.080
# The two laminated blades and maple boss in the source GLB have an estimated
# volume-weighted mean squared radius of 0.00786 m² (uniform wood). Round to
# allow for root overlaps. Use the same moment in the locked inventory box.
PROP_MASS = .035
PROP_R2 = .008
BELL_AND_SPINNER_J = .00004
SPEED = 14.
START_SPEED = 13.  # below the level speed at half throttle for both supplies, so the 50 % start exists
PI = math.pi


def le(aft, right=0., up=0.):
    return [(aft - LE)/1000, right/1000, up/1000]


CG = le(440, 0, -5)
ARP = le(405)
HUB = le(45)
H_POS = le(1176, 0, -12)
V_POS = le(1328, 0, 55)


def q(value, unit, source, kind="estimated"):
    return dict(value=value, unit=unit, kind=kind, source=source)


def derived(value, unit, detail):
    return q(value, unit, SOURCE + " " + detail, "derived")


def inventory(pack):
    rows = []

    def item(key, name, grams, station, box, source=None):
        rows.append(dict(id="item_" + key, name=name,
                         mass=q(grams/1000, "kg", source or SOURCE + " partition of the V3 flying weight",
                                "manual" if source else "estimated"),
                         position=q(le(*station), "m", GEOMETRY + " component centroid estimate"),
                         size=q([v/1000 for v in box], "m", GEOMETRY + " aligned inertia envelope")))

    item("wing_main", "Wing, ailerons and joiner", 430, (500,), (440, 1440, 50))
    item("horizontal_tail", "Stabilizer and elevator", 70, (1210, 0, -12), (240, 696, 12))
    item("vertical_tail", "Fin and rudder", 48, (1390, 0, 55), (245, 12, 319))
    item("motor_main", "24-pole 450 Kv outrunner", 213, (99,), (44.7, 46.2, 46.2), MOTOR)
    span_mm = math.sqrt(12*PROP_R2*1e6 - 32**2)
    item("propeller_main", "16x7 laminated wood propeller", PROP_MASS*1000, (45,), (12, span_mm, 32))
    item("spinner_main", "Carbon spinner and adapter", 19, (35,), (55, 55, 55))
    item("esc_main", "80 A ESC and leads", 86, (190, 0, -25), (55, 32, 16))
    item("receiver_main", "Receiver and antenna leads", 16, (540, 0, 20), (40, 28, 16))
    # Equivalent spread of the pair at ±340.5 mm, preserving their roll inertia.
    item("servos_wing", "Aileron servos", 46.8, (535, 0, -17), (28, math.sqrt(12)*340.5, 18),
         SERVO + " two at 23.4 g each")
    item("servo_elevator", "Elevator servo", 23.4, (1048, -43, -46), (28, 18, 12.6), SERVO)
    item("servo_rudder", "Pull-pull rudder servo", 23.4, (1120, 0, 8), (28, 12.6, 18), SERVO)
    item("gear_main", "Carbon legs, wheels and fairings", 138, (308, 0, -191), (100, 550, 170))
    item("gear_tail", "Tailwheel and spring wire", 10, (1350, 0, -120), (75, 15, 62))
    item("cowling", "Cowling and cooling baffles", 68, (172,), (190, 162, 194))
    item("motor_box", "Motor box and mount", 78, (194,), (132, 90, 76))
    rows.append(dict(id="item_battery_main", name="6S 2600 mAh LiPo", energy_source="lipo",
                     mass=pack["mass_kg"], size=pack["dimensions_m"],
                     position=q(le(370, 0, 39), "m", GEOMETRY + "avionics.py pack centre, class dimensions replace the visual sleeve")))
    # Close all three first moments with the still unallocated structure. It
    # includes the canopy, film, glue, LEDs, cables, radio tray and controls.
    remainder = MASS - sum(row["mass"]["value"] for row in rows)
    centroid = [(MASS*CG[k] - sum(row["mass"]["value"]*row["position"]["value"][k]
                                  for row in rows)) / remainder for k in range(3)]
    if remainder <= 0 or not .0 < centroid[0] < .6 or max(map(abs, centroid[1:])) > .08:
        raise ValueError("implausible residual fuselage mass or centroid")
    rows.insert(1, dict(id="item_fuselage_main", name="Fuselage, canopy, covering, LEDs and remaining hardware",
                        mass=derived(remainder, "kg", "residual of the approximate 2080 g flying weight in " + SHEET),
                        position=derived(centroid, "m", "aggregate centre closes the estimated balance point"),
                        size=q([.85, .15, .18], "m", GEOMETRY + " forward concentration of equipment in fuselage")))
    return rows


def controls():
    axes = dict(aileron=45., elevator=55., rudder=50.)
    setup = SOURCE + " estimated 3D setup within the model's 55 degree inspection range, no measured throws"
    normal = {}
    for key, degrees, expo in (("aileron", 14., .35), ("elevator", 12., .35), ("rudder", 24., .3)):
        normal[key] = q(degrees/axes[key], "1", SOURCE + f" Normal {degrees:g} degrees, low-rate aerobatics estimate")
        normal[key + "_expo"] = q(expo, "1", SOURCE + " estimated Normal centre softening")
    return dict(surface_ids={s: "surface_" + s for s in ("aileron_left", "aileron_right", "elevator", "rudder")},
                max_throw={k: q(v, "deg", setup) for k, v in axes.items()},
                servo_full_throw_time=q(.12, "s", SERVO + " 0.116 s/60 deg at 7.4 V, 55 deg plus linkage and load allowance"),
                rates=dict(normal=normal, sport=dict(aileron_expo=q(.45, "1", SOURCE + " estimated full-roll centre softening"))))


def ground_effect():
    wing = dict(span=B, root_chord=CR, tip_chord=CT, le_z_root=0., le_z_tip=0.,
                chord_plane_y=0., incidence_deg=0., dihedral_deg=0., washout_deg=0.)
    tail = dict(stab_half_span=.348, stab_y=-.012, stab_root_le_z=.81, stab_tip_le_z=.851,
                stab_root_chord=.24, stab_tip_chord=.18)
    free, _, induced, downwash = vlm.fit_planform(wing, tail)
    fit = {f"{term}_{key}": derived(value, "1", "FWU-31 image Weissinger fit, research/p51/p51-20/ground_effect_vlm.py")
           for term, result in (("induced", induced), ("downwash", downwash))
           for key, value in zip(("coefficient", "exponent"), result)}
    return fit, free["eps"]/vlm.ALPHA


def helmbold(ar):
    return 2*PI*ar/(2 + math.sqrt((ar/.9)**2 + 4))


def flap_tau(fraction):
    theta = math.acos(2*fraction - 1)
    return .8 * (1 - (theta - math.sin(theta))/PI)


def aerodynamics():
    ground, gradient = ground_effect()
    ar = B*B/S
    aw, ah = helmbold(ar), helmbold(.696**2/SH)
    av = .85 * helmbold(1.55*.319**2/SV)
    # The effective static slope includes downwash. Both powered controls have
    # large forward balances. Discount the free elevator for balance, hinge
    # gaps and exposed span. This is the installed tau, before downwash.
    tail_slope = ah*.9*(1-gradient)
    tail_share = tail_slope*SH/S
    ce_h = flap_tau(.56) * .72 / (1-gradient)
    ce_v = flap_tau(.833*(1-.072))/.85
    cla, clde = aw+tail_share, tail_share*ce_h
    clref = MASS*9.80665/(.5*1.225*SPEED**2*S)
    lh, lv = H_POS[0]-CG[0], V_POS[0]-CG[0]
    dx, dz = CG[0]-ARP[0], CG[2]-ARP[2]
    zv = V_POS[2]-CG[2]
    # FWU-38: integrate the changing control chord in the strip estimate,
    # then use the same onset for the antisymmetric circulation correction.
    root, tip = .084, B/2
    hinge = (HINGE-LE)/1000
    def chord(y):
        return CR + (CT-CR)*y/tip

    def onset(y):
        return flap_tau(1 - hinge/chord(y)) if root <= y <= tip else 0.

    dy = (tip-root)/400
    ys = [root+(k+.5)*dy for k in range(400)]
    factor = antisymmetric_factor(B, [(0., CR), (tip, CT)], onset, kappa=.9)
    clda = aw*sum(chord(y)*onset(y) for y in ys)*dy/S
    roll_da = -factor*aw*sum(chord(y)*y*onset(y) for y in ys)*dy/(S*B)
    tau = derive_effectiveness(S, B, cla, tail_share, roll_da, (CR, CT))
    # FWU-38/39 roll damping and rate moments about the aerodynamic reference.
    cy_v = -av*SV/S
    cy_dr = -cy_v*ce_v
    clq = 2*ah*.9*SH/S*lh/C
    cyr, cyp = -2*cy_v*lv/B, 2*cy_v*zv/B
    cmq, cnr = rate_moments_at_arp(cmq_cg=-clq*lh/C, cnr_cg=-cyr*lv/B-.03,
                                   clq=clq, cyr=cyr, cg_aft_of_arp=dx, chord=C, span=B)
    lam = CT/CR
    wing_roll = surface_roll_damping(aw, B, S, lam, kappa=.9)
    tail_roll = refer_to_wing(surface_roll_damping(ah, .696, SH, .18/.24, kappa=.9),
                              surface_area=SH, surface_span=.696, wing_area=S, wing_span=B, dynamic_pressure_ratio=.9)
    cd0, induced = .042, 1/(PI*.78*ar)
    drag_roll = -(cd0+clref**2*induced)*(1+3*lam)/(12*(1+lam))
    fin_rate = -2*cy_v*lv*zv/B**2
    # FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fin already does.
    angle = level_angle(clref, 0., cla)
    factors = induced_yaw(B, [(0., CR), (tip, CT)], onset, kappa=.9)
    wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(angle, clref, factors, clp=wing_roll+tail_roll+drag_roll, cnr=-cd0/4)
    clda_body, cnda_body = aileron_moments(angle, clref, factors, clda=roll_da)
    cnr += wing_cnr + cd0/4  # the lumped -0.03 above holds the wing's share in stability axes
    cy_body = -2*1.3*.8*.164*.195/S
    cl_body = -.034*clref
    coeff = dict(CL0=0., CLa=cla, CLq=clq, CLde=clde, CLda_each=clda,
                 CD0=cd0, CL_minD=0., k_induced=induced, CDda_each=.0151, CDdr=.0303, CDde=.0135,
                 CYb=cy_v+cy_body, CYp=cyp, CYr=cyr, CYdr=cy_dr,
                 Clb=cy_v*V_POS[2]/B+cl_body,
                 Clp=wing_clp+2*cy_v*(zv/B)**2+dz*cyp/B,
                 Clr=wing_clr+fin_rate+dz*cyr/B, Clda_right=clda_body, Clda_left=-clda_body, Cldr=cy_dr*V_POS[2]/B,
                 Cm0=0., Cma=-tail_share*(lh+dx)/C, Cmq=cmq, Cmde=-clde*(lh+dx)/C, Cmda_each=-clda*.12,
                 Cnb=-cy_v*(lv+dx)/B, Cnp=wing_cnp+fin_rate-dx*cyp/B, Cnr=cnr,
                 Cnda_right=cnda_body, Cnda_left=-cnda_body, Cndr=-cy_dr*(lv+dx)/B)
    if coeff["Cma"] + cla*dx/C >= 0:
        raise ValueError("estimated balance is aft of the neutral point")
    source = SOURCE + " Helmbold slopes, tail volume, FWU-38/39 lattice roll and CG rate moments transferred to ARP, FWU-48 wing roll and yaw in body axes"
    def quantity(key, value):
        if key in ("CDda_each", "CDdr", "CDde"):
            return q(value, "1/rad", "Extra 300 EP generic control drag estimates", "borrowed")
        if key in ("CD0", "CL_minD", "CL0", "Cm0"):
            return q(value, "1", SOURCE + " symmetric wing, flat tail and fixed gear, unmeasured drag")
        return q(value, "1" if key == "k_induced" else "1/rad", source, "derived")

    aero = dict(source=source, ground_effect=ground,
                conventions=json.loads((DATA / "extra_300_electric.json").read_bytes())["aero"]["conventions"],
                coefficients={k: quantity(k, v) for k, v in coeff.items()},
                reference_coefficients=dict(CLadot=derived(2*ah*.9*SH/S*(lh+dx)/C*gradient, "1/rad", "tail downwash lag")))
    general = "Borrowed Extra 300 EP local surface model, unmeasured on Impulso XL"
    aero["envelope"] = dict(CL_max=q(1.1, "1", SOURCE + " low aspect ratio symmetric section estimate"),
                            CL_min=q(-1.1, "1", SOURCE + " symmetric section estimate"),
                            stall_blend_width=q(6., "deg", general, "borrowed"),
                            CD90=derived(1.11+.018*ar, "1", "Viterna AR estimate"),
                            sideslip_blend=q([15., 25.], "deg", general, "borrowed"))
    surf = {k: q(v, unit, general, "borrowed") for k, v, unit in (
        ("attached_limit", 8., "deg"), ("tail_local_limit", 12., "deg"), ("tail_stall_end", 24., "deg"),
        ("tail_CD0", .012, "1"), ("tail_k", .08, "1"), ("tail_CD90", 1.2, "1"))}
    tail = GEOMETRY + "tail.py projected outline with horn balances, approximate quarter chord"
    surf.update(
        horizontal=dict(area=q(SH, "m2", tail), position=q(H_POS, "m", tail), incidence=q(0., "rad", tail),
                        lift_slope=derived(tail_slope, "1/rad", "Helmbold with 0.9 dynamic pressure ratio and downwash"),
                        downwash_gradient=derived(gradient, "1", "free-air VLM mean tail downwash at four degrees"),
                        control_effectiveness=derived(ce_h, "1", "tail.py, estimated 56 percent aft chord and 72 percent effective span after balance and gap losses"),
                        elevator_camber_fraction=q(.5, "1", "BG-05d estimated equal split of stall and camber effects", "borrowed")),
        vertical=dict(area=q(SV, "m2", tail), position=q(V_POS, "m", tail), incidence=q(0., "rad", tail),
                      lift_slope=derived(av, "1/rad", "Helmbold with end plate and sidewash"),
                      control_effectiveness=derived(ce_v, "1", "flap estimate excluding rudder area ahead of hinge")),
        wing_aileron_effectiveness=derived(tau, "1", "FWU-38 strip calibration to tapered aileron roll moment"),
        wing_body_cl_beta=derived(cl_body, "1/rad", "Extra EP wing-body estimate at reference CL"),
        body_cy_beta=derived(cy_body, "1/rad", "DATCOM estimate from maximum body width and depth"),
        body_crossflow_area=q(.225, "m2", GEOMETRY + "body.py projected side area with cowl and canopy, 0.91 crossflow factor"),
        body_crossflow_position=q(le(660, 0, 4), "m", GEOMETRY + "body.py approximate side-area centroid"),
        wing_separated_force_offset=q(.125, "1", "BG-05c intermediate local chord offset for separated 3D flight", "borrowed"),
        wing_separated_cl_beta=q(-.19, "1/rad", "BG-14 Owens et al. AIAA 2006-3306 fig. 2b, separated minus attached", "borrowed"),
        separated_rotation_cm=q(-1.5, "1", "BG-14 Denham and Owens 2016 fig. 25, estimated transfer from FASER", "borrowed"),
        wing_separated_aileron=derived(.55*tau, "1", "BG-14 TU Delft 10.4121/16620226 separated flap retention estimate"))
    aero["surfaces"] = surf
    return aero


def wake(gradient):
    # Segmented wake on the tail and the inboard wing, including the exposed
    # part of the aileron. Preserve area when tapering the tail footprints.
    def piece(surface, area, position, direction, span, root_z, tip_chord):
        return dict(surface=surface, area=derived(area, "m2", "tail load area"),
                    root=derived([position[0], 0., root_z], "m", "tail force station and span origin"),
                    span_dir=derived(direction, "1", "outward in the LE frame"),
                    span=derived(span, "m", "neutral tail span from tail.py"),
                    chords=derived([2*area/span-tip_chord, tip_chord], "m", "area-equivalent tail trapezoid"))

    pieces = [piece("vertical", SV, V_POS, [0., 0., 1.], .319, -.108, .16)]
    pieces.extend(piece("horizontal", SH/2, H_POS, [0., sign, 0.], .348, H_POS[2], .181)
                  for sign in (-1., 1.))
    flow = "FWU-34 and BG-05 segmented propwash estimate, unmeasured on this installation"
    return dict(hub=derived(HUB, "m", "drive.py blade centre"),
                pieces=pieces, wash_factor=q([.8, 1.8], "1", flow, "borrowed"),
                swirl_factor=q(.50, "1", flow + " lower end of FWU-34 retained swirl range for broad inboard wing"),
                propeller_sidewash=q(1., "1", flow, "borrowed"),
                vertical_drift=derived(1-gradient, "1", "downwashed vertical velocity fraction"),
                wing_stations=derived([.0818, .084, B/2, (HINGE-LE)/1000], "m",
                                      "wings.py exposed root, aileron limits and hinge station"))


def blade_stations():
    # Read the actual neutral blade table without importing Blender's Python modules.
    module = ast.parse((BLENDER / "drive.py").read_text(encoding="utf-8"))
    propeller = next(fn for fn in module.body if isinstance(fn, ast.FunctionDef) and fn.name == "propeller")
    rows = next(ast.literal_eval(n.value) for n in propeller.body if isinstance(n, ast.Assign)
                and isinstance(n.targets[0], ast.Name) and n.targets[0].id == "stations")
    radius = DIMS["propeller"]/2
    if rows[-1][0] != radius:
        raise ValueError("drive.py and dimensions.json disagree on blade radius")
    return [(r/radius, c/radius) for r, c, _, _ in rows]


def disc_loads(sigma, ct):
    """McCormick normal force and P-factor, as in research/big-gasser/build_aircraft.py."""
    normal, moment = [[0., 0.]], [[0., 0.]]
    for j, thrust in ct[1:]:
        log = math.log1p((PI/j)**2)
        lift = 3*j/(2*PI) * (16*thrust/(sigma*PI*PI*j)+.02)
        n = sigma*PI*j*j/16 * (lift+.9*j*log+PI/j*.02)
        m = sigma*PI*j*j/32 * (2*PI/(3*j)*lift+.9*PI*(1-(j/PI)**2*log)-PI/j*.02)
        normal.append([j, round(max(0., n), 6)])
        moment.append([j, round(max(0., m), 6)])
    return normal, moment


def propulsion(gradient):
    diameter = DIMS["propeller"]/1000
    blade = blade_stations()
    sigma = stopped_propeller.solidity(blade, 2)
    kv, rpm, amps, voltage, idle = 450., 8055., 45., 23.16, 2.
    resistance = (voltage-rpm/kv)/amps
    shaft_power = (amps-idle)*rpm/kv
    n = rpm/60
    ct_static = 5.443*9.80665/(1.225*n*n*diameter**4)
    cp_static = shaft_power/(1.225*n**3*diameter**5)
    # The reported thrust and shaft speed constrain only the static point.
    # Fade each fractional correction to zero near zero thrust, preserving the
    # blade-element zero crossings and windmilling branch.
    ct, cp = bem_tables(diameter, .1778, 2, blade, n_rps=n)
    for table, target in ((ct, ct_static), (cp, cp_static)):
        scale = target/table[0][1]-1
        for row in table:
            row[1] *= 1 + scale*max(0., 1-row[0]/.5)
    for (j, thrust), (_, power) in zip(ct, cp):
        if thrust > 0 and power < thrust*(j + math.sqrt(j*j+8*thrust/PI))/2:
            raise ValueError("propeller exceeds ideal actuator disc limit")
    normal, moment = disc_loads(sigma, ct)
    prop_src = (BENCH + ". Static calibration at 1.225 kg/m3, Cp from estimated shaft power. "
                "research/p51/p51-06/bem.py with drive.py chord distribution, correction fades by J=0.5, no tunnel data")
    disc = "McCormick blade elements as BG-03, drive.py projected blade solidity and estimated Ct(J)"
    motor = dict(kv_rpm_per_volt=q(kv, "rpm/V", MOTOR, "manual"),
                 resistance_scope="motor_winding_equivalent",
                 resistance_ohm=q(resistance, "ohm", BENCH + ". Equivalent winding R=(V-rpm/Kv)/I assuming ideal ESC, not separately measured"),
                 no_load_current_a=q(idle, "A", SOURCE + " unmeasured 24-pole outrunner friction and iron loss estimate"),
                 no_load_context=dict(voltage_v=q(22.2, "V", SHEET + " nominal test condition assumed"),
                                      rpm=derived(kv*(22.2-resistance*idle), "rpm", "predicted no-load RPM at nominal voltage"),
                                      temperature_c=q(25., "°C", SOURCE + " assumed room temperature")))
    prop = dict(name="16x7 wood, two blades (VOX static reference)",
                diameter=q(diameter, "m", SHEET + " 16 inches", "derived"),
                ct_table=q(ct, "1", prop_src), cp_table=q(cp, "1", prop_src),
                thrust_angles=derived([0., 0.], "deg", "drive.py axial mounting"),
                thrust_line_offset=derived([x-y for x, y in zip(HUB, CG)], "m", "drive.py hub minus CG"),
                rotating_inertia=q(PROP_MASS*PROP_R2 + BELL_AND_SPINNER_J, "kg·m2",
                                   SOURCE + " 35 g wood at rounded mean squared radius 0.008 m² plus estimated bell and spinner"),
                stopped_drag=stopped_propeller.stopped_drag(sigma, stopped_propeller.blade_angle(16, 7)),
                normal_force=q(normal, "1", disc, "derived"), pfactor_moment=q(moment, "1", disc, "derived"),
                hover_h_force=q(.012, "1", "BG-03 Gill and D'Andrea 2019 Table A5 grc-10x4 k4, similar pitch ratio", "borrowed"),
                slipstream=wake(gradient))
    return dict(id="propulsion_main", kind="electric_prop", motor=motor, propeller=prop,
                esc=dict(kind="ideal_motoring", command_mapping="identity"),
                battery=dict(kind="fixed_voltage", voltage_v=q(22.2, "V", SHEET + " nominal 6S voltage", "manual")))


def landing_gear():
    main, tail = le(263, 218, -287), le(1380, 0, -164)
    pitch = math.atan2(tail[2]-main[2], tail[0]-main[0])

    def arm(point):
        return math.cos(pitch)*(CG[0]-point[0])+math.sin(pitch)*(CG[2]-point[2])

    share = arm(main)/(arm(main)-arm(tail))
    source = SOURCE + " Extra 300 EP gear model scaled to Impulso weight and static wheel shares"
    # Static sag 2.96 mm and three contact substeps at 240 Hz. A compliant
    # foam tyre builds lateral force progressively, particularly during a
    # low-speed touchdown when the normal impulse can exceed the static load.
    tyre = SOURCE + " estimated compliant foam tyre, gradual lateral saturation at high slip"

    def contact(name, pos, load, travel, steer):
        k = MASS*(.24*240)**2*load
        return dict(id="contact_" + name, name=name, position=derived(pos, "m", "gear.py axle minus tyre radius"),
                    stiffness=q(k, "N/m", source), damping=q(2*.22*math.sqrt(k*MASS/3), "N·s/m", tyre + " leg damping ratio 0.22"),
                    max_compression=q(travel, "m", source + " estimated leg and tyre collapse travel"),
                    max_steering=q(steer, "deg", SOURCE + " rudder-linked spring tailwheel allowing steering compliance"))

    return dict(description="Fixed carbon legs with foam tyres and steerable wire tailwheel",
                contacts=[contact("main_left", le(263, -218, -287), (1-share)/2, .045, 0.),
                          contact("main_right", main, (1-share)/2, .045, 0.),
                          contact("tail", tail, share, .0375, -40.)],
                rolling_resistance=q(.04, "1", source, "borrowed"), side_friction=q(.4, "1", tyre),
                peak_slip_angle=q(18., "deg", tyre), breakaway_factor=q(1.25, "1", source, "borrowed"))


PROBES = [
    ("wing_left_tip", "left_wing_tip", le(390, -750)),
    ("wing_right_tip", "right_wing_tip", le(390, 750)),
    ("spinner_tip", "spinner", le(0)),
    ("tail_rudder_edge", "tail_end", le(1585, 0, -108)),
    ("stabilizer_left_tip", "left_stab_tip", le(1322, -348, -12)),
    ("stabilizer_right_tip", "right_stab_tip", le(1322, 348, -12)),
    ("fin_top", "fin_top", le(1435, 0, 211)),
    ("propeller_bottom", "propeller", le(45, 0, -203.2)),
    ("belly_cowl", "belly", le(194, 0, -104)),
    ("belly_wing", "belly", le(340, 0, -103)),
    ("belly_cabin", "belly", le(720, 0, -101)),
    ("belly_rear", "belly", le(1090, 0, -98)),
    ("belly_tail", "belly", le(1322, 0, -96)),
    ("cowl_front", "nose", le(59, 0, -72)),
    ("canopy", "canopy", le(610, 0, 155)),
    ("rudder_bottom", "tail_end", le(1333, 0, -95)),
]


def finite_pack(ideal, pack_bytes):
    finite = copy.deepcopy(ideal)
    finite["description"] = ideal["description"].replace("nominal bus", "2600 mAh finite LiPo")
    finite["capabilities"]["energy"] = "pack_ecm"
    source = SOURCE + " estimated full matched pack, enclosed airflow and average receiver, servo and LED load"
    finite["propulsion"]["battery"] = dict(
        kind="pack_ecm", pack=dict(id=PACK_ID, sha256=hashlib.sha256(pack_bytes).hexdigest()),
        mount_inventory_id="item_battery_main", initial_soc=q(1., "1", source),
        auxiliary_current_a=q(.35, "A", source), cooling_airflow_fraction=q(.1, "1", source),
        weak_cell=dict(capacity_factor=q(1., "1", source), resistance_factor=q(1., "1", source), soc_offset=q(0., "1", source)))
    cutoff = SOURCE + " estimated soft cutoff, 80 A ESC programming unknown"
    finite["propulsion"]["esc"]["low_voltage_cutoff"] = dict(
        mode="soft", cell_detection="fixed", fixed_cells=q(6, "1", SHEET, "manual"),
        cutoff_per_cell_v=q(3.2, "V", cutoff), soft_limit=q(.5, "1", cutoff), soft_ramp_s=q(3., "s", cutoff),
        debounce_s=q(.5, "s", cutoff), recovery="throttle_reset", reset_throttle_max=q(.05, "1", cutoff),
        voltage_filter_s=q(.1, "s", cutoff))
    return finite


def build():
    pack_bytes = (DATA.parent / "batteries/packs" / (PACK_ID + ".json")).read_bytes()
    aero = aerodynamics()
    ideal = dict(
        format="openrc-aircraft v2", id="impulso-xl", convention_id="openrc-le-frd-v1", physical_identity_version=1,
        description="Impulso XL, light electric 3D aerobat, 6S nominal bus and 16x7 wood prop. Estimated installation without flight validation.",
        frames=dict(le_frame="Aft/right/up from the wing root leading edge at station 290 mm on the shaft axis",
                    body="Forward/right/down about inventory CG"),
        capabilities=dict(controls="conventional", gear="fixed_taildragger", propulsion_layout="single_tractor",
                          energy="fixed_voltage", damage="terminal_hull", flaps="not_simulated"),
        reference=dict(wing_area=q(S, "m2", SHEET + " 1055 square inches", "derived"),
                       wing_span=q(B, "m", SHEET, "manual"), mean_chord=derived(C, "m", "S/b"),
                       root_chord=derived(CR, "m", "dimensions.json centre chord"),
                       tip_chord=derived(CT, "m", "area-equivalent trapezoid from span, area and root"),
                       aero_reference_point=q(ARP, "m", GEOMETRY + "wings.py approximate quarter MAC, 457.6 mm MAC"),
                       planform="tapered"),
        balance=dict(plan_cg=q(CG, "m", SOURCE + " estimated 32.8 percent MAC and 5 mm below thrust axis"),
                     configuration="estimated-6s-2600-v1", cg_tolerance=q(.001, "m", SOURCE + " inventory closure tolerance"),
                     firewall=derived(le(122), "m", "drive.py motor cross mount")),
        inventory=inventory(json.loads(pack_bytes)),
        start=dict(level_speed=q(START_SPEED, "m/s", SOURCE + " initial level flight near twice estimated stall speed")),
        controls=controls(), aero=aero, propulsion=propulsion(aero["surfaces"]["horizontal"]["downwash_gradient"]["value"]),
        landing_gear=landing_gear(),
        crash_hull=q([p for _, _, p in PROBES], "m", GEOMETRY + " neutral surface probes and lower propeller sweep"),
        crash_hull_ids=["probe_" + name for name, _, _ in PROBES],
        crash_hull_components=[component for _, component, _ in PROBES],
        plausibility=dict(mass_range=q([1.9, 2.3], "kg", SHEET + " approximate flying weight with 10 percent allowance"),
                          inertia_reference=q([.07151, .08636, .15364], "kg·m2",
                                              "Shared UltraStick 25e check scaled in aircraft_data.gd", "borrowed")))
    return ideal, finite_pack(ideal, pack_bytes)


def rounded(obj):
    if isinstance(obj, float):
        return float(f"{obj:.12g}")
    if isinstance(obj, dict):
        return {k: rounded(v) for k, v in obj.items()}
    if isinstance(obj, list):
        return [rounded(v) for v in obj]
    return obj


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    paths = DATA / "impulso_xl.json", DATA / "battery/impulso_xl_pack.json"
    for path, model in zip(paths, build()):
        model = rounded(model)
        validate_physical_identity(model)
        raw = (json.dumps(model, ensure_ascii=False, indent=2, allow_nan=False) + "\n").replace("\n", "\r\n").encode()
        if args.check:
            if not path.exists() or raw != path.read_bytes():
                raise SystemExit(f"stale {path}")
        else:
            path.write_bytes(raw)
        print(hashlib.sha256(raw).hexdigest(), path.relative_to(ROOT))


if __name__ == "__main__":
    main()
