#!/usr/bin/env python3
"""Generate the estimated 1:6.25 A-10 installation. Run with --check to verify bytes."""
from __future__ import annotations

import argparse
from copy import deepcopy
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
for folder in ("research/aero", "research/aircraft-standardization", "research/fuel-systems",
               "research/p51/p51-20", "assets/aircraft/a10-thunderbolt"):
    sys.path.insert(0, str(ROOT / folder))

from aileron_effectiveness import derive_effectiveness
from antisymmetric_loading import antisymmetric_factor
from fuel_registry import blend_density
from ground_effect_vlm import fit_planform
from modules import classify
from physical_identity import validate_physical_identity
from rate_moments import rate_moments_at_arp
from roll_damping import refer_to_wing, surface_roll_damping
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates
from runtime_gear import DIMENSIONS, DRAWING, EXHAUST_UP_DEG, UNIT, hot_outlet, model, wheel_paths

OUTPUT = ROOT / "app/data/aircraft/a10_thunderbolt.json"
DONOR = "app/data/aircraft/sebart_avanti_s_a200.json"
MANUAL = "Skymaster ARF Plus Pro A-10 1:6.25 https://www.skymasterjets.net/A10.pdf"
SOURCE = "research/a10-thunderbolt/build_aircraft.py"
GEOM = "assets/aircraft/a10-thunderbolt/dimensions.json and surfaces.py, R3 drawing estimates"
EST = SOURCE + ", unmeasured RC installation estimate"
BLEND = "kerosene_5pct_turbine_oil"
CAPACITY = 8.0
DRY_MASS = 21.5
DRY_CG = .1525
TRIM_SPEED = 33.0
SPAN = DIMENSIONS["span"]["value"] / 1000
HALF = SPAN / 2
TAIL_SPAN = (DRAWING["fin_centers"][1] - DRAWING["fin_centers"][0]) * UNIT
TAIL_CHORD = 126 * UNIT
# surfaces.py wing(): flat center section to this station, then this rise per unit of span. The mean rise over
# the whole half span is 3.9 degrees.
PANEL_BREAK = 185 * UNIT
PANEL_RISE = .0992


def q(value, unit, kind="estimated", source=EST):
    return dict(value=value, unit=unit, kind=kind, source=source)


def le(station, lateral=0., height=0.):
    right, up, aft = model(lateral, station, height)
    return [aft, right, up]


def wing(y):
    """R3 planform through the centre section. Ignore the rounded tip cap."""
    r = max(0., (y - PANEL_BREAK) / UNIT)
    lead = .105 * r + 3.8 * min(1., r / 24)
    return lead * UNIT, (204 - .067 * r - lead) * UNIT


def reference():
    # Equivalent taper preserves both area and the first moment of the semi-wing.
    dy = HALF / 1200
    strips = [(y, *wing(y)) for y in ((i + .5) * dy for i in range(1200))]
    area = 2 * dy * sum(c for _, _, c in strips)
    span_fraction = 2 * dy * sum(y * c for y, _, c in strips) / (area * HALF)
    taper = (1 - 3 * span_fraction) / (3 * span_fraction - 2)
    cr = 2 * area / SPAN / (1 + taper)
    x_ac = 2 * dy * sum(c * (x + .25 * c) for _, x, c in strips) / area
    source = GEOM + ", projected chord integrals including centre section, equivalent taper matches area and lateral centroid"
    return dict(wing_span=q(SPAN, "m", "manual", MANUAL + " p.1 metric span"),
                wing_area=q(area, "m2", "derived", source), planform="tapered",
                root_chord=q(cr, "m", "derived", source), tip_chord=q(cr * taper, "m", "derived", source),
                mean_chord=q(area / SPAN, "m", "derived", source + ", S/b"),
                aero_reference_point=q([x_ac, 0., 0.], "m", "derived", source + ", area-weighted quarter chord"))


def inventory():
    rows = []

    def item(key, label, mass, pos, size, source=EST, kind="estimated"):
        row = dict(id=key, name=label, mass=q(mass, "kg", kind, source),
                   position=q(pos, "m", "estimated", GEOM + ", component centroid"),
                   size=q(size, "m", "estimated", GEOM + ", aligned inertia box"))
        rows.append(row)
        return row

    for side, sign, (lateral, station, height) in zip(("left", "right"), (-1, 1), DRAWING["fan_centers"]):
        item("wing_" + side, side + " wing, flap pair, aileron, servos and pylons", 1.95,
             le(543, sign * 280, 12), [.42, 1.25, .065])
        item("fin_" + side, side + " fin, rudder and servo", .39,
             le(978, sign * 189, 68), [.28, .035, .46])
        item("nacelle_" + side, side + " nacelle, mount, dummy fan and pipe", .66,
             le(station + 102, lateral, height - 5), [.52, .24, .24])
        item("turbine_" + side, side + " JetCat P100-RX", 1.08,
             le(station + 94, lateral, height - .048 * 94), [.241, .097, .097],
             DONOR + ", engine_main JetCat P100-RX, one per pod", "borrowed")
        item("main_gear_" + side, side + " main retract, wheel, brake and door", .85,
             le(535, sign * 179, -56), [.18, .07, .28])
    item("fuselage_forward", "forward shell, cockpit and canopy", 1.55, le(252, 0, 46), [.89, .21, .26])
    item("fuselage_aft", "aft shell and tailcone", 1.13, le(840, 0, 31), [.89, .16, .17])
    item("horizontal_tail", "stabilizer, elevators and servos", .68, le(995, 0, 26), [TAIL_CHORD, TAIL_SPAN, .03])
    item("nose_gear", "nose retract, steering, wheel and doors", .62, le(204, 22, -65), [.15, .07, .28])
    item("ecu_and_pumps", "dual ECUs, pumps, valves, tubing and full air traps", .72, [-.03, 0., .045], [.22, .15, .10])
    # Place the radio opposite the offset nosewheel to balance the lateral moment.
    item("radio_and_batteries", "receiver, wiring, radio and turbine battery packs", 1.18,
         [-.76, -.62 * 22 * UNIT / 1.18, .061], [.28, .12, .10])
    tank = [.14, 0., .073]
    item("fuel_tank", "two main cells and fittings", .48, tank, [.35, .18, .17])
    # Resolve the two remaining mass allocations from dry mass and empty-tank moment.
    centre_x, nose_x = .155, -.90
    remainder = DRY_MASS - sum(i["mass"]["value"] for i in rows)
    dry_moment = sum(i["mass"]["value"] * i["position"]["value"][0] for i in rows)
    ballast = (dry_moment + remainder * centre_x - DRY_MASS * DRY_CG) / (centre_x - nose_x)
    balance_src = MANUAL + " pp.1,25, virtual allocation for 21.5 kg dry and midpoint 152.5 mm aft of LE"
    item("fuselage_center", "central shell, saddle, spars, joiners and pneumatics", remainder - ballast,
         [centre_x, 0., .072], [.62, .23, .23], balance_src, "derived")
    item("nose_ballast_virtual", "virtual nose trim ballast", ballast, [nose_x, 0., .03], [.10, .075, .055], balance_src, "derived")
    dry_z = sum(i["mass"]["value"] * i["position"]["value"][2] for i in rows) / DRY_MASS
    fuel = .5 * CAPACITY * .001 * blend_density(BLEND)
    item("fuel_flight", "paired main cells, kerosene with 5% oil", fuel, tank, [.34, .17, .16],
         SOURCE + ", 50% of aggregate nominal capacity times fuel registry blend density", "derived")["energy_source"] = "kerosene"
    mass = DRY_MASS + fuel
    cg = [sum(i["mass"]["value"] * i["position"]["value"][k] for i in rows) / mass for k in range(3)]
    return rows, mass, cg, dict(plan_cg=q([DRY_CG, 0., dry_z], "m", "derived", balance_src + ", vertical CG from inventory"),
        cg_tolerance=q(.001, "m"), configuration="a10-virtual-balanced-empty-cells", fuel_state="empty_tanks",
        firewall=q(le(685, 0, 79), "m", "estimated", GEOM + ", mean forward turbine mount station"))


def propulsion(donor, cg):
    engine = deepcopy(donor["propulsion"]["engine"])
    engine["name"] = "2 × JetCat P100-RX, synchronized equivalent"
    for key, value in engine.items():
        if not isinstance(value, dict):
            continue
        note = "same shared RPM and ECU response"
        if key in ("static_thrust", "mass_flow", "fuel_flow"):
            value["value"] = [[rpm, 2 * flow] for rpm, flow in value["value"]]
            note = "sum of two identical engines at common RPM"
        elif key == "rotor_inertia":
            value["value"] *= 2
            note = "sum of two co-rotating shaft inertias"
        value["source"] = DONOR + ", P100-RX " + key + ", " + note
        value["kind"] = "derived" if note.startswith("sum") else "borrowed"
    def offset(location):
        points = [location(*center) for center in DRAWING["fan_centers"]]
        right, up, aft = (sum(axis) / len(points) for axis in zip(*points))
        return [aft - cg[0], right - cg[1], up - cg[2]]

    # The internal RC pipes turn the jet upwards relative to the nacelle shell.
    angle = (MANUAL + " p.18, angled pipe. Upward outlet reported by Mark H in "
             "https://www.rcuniverse.com/forum/rc-jets-120/10316140-skymaster-1-6-a10-build-25.html"
             " (direction only). Magnitude estimated from simulated runway rotation.")
    mounts = "assets/aircraft/a10-thunderbolt/runtime_gear.py, R3 geometry relative to reference CG"
    return dict(id="propulsion_pair", kind="turbine", engine=engine,
        description="Symmetric twin P100-RX resultant at the mean pod axis. Equal RPM and inflow, common fuel state, no engine-out.",
        thrust_angles=q([EXHAUST_UP_DEG, 0.], "deg", "estimated", angle),
        thrust_line_offset=q(offset(hot_outlet), "m", "derived", mounts + ", mean hot outlet"),
        intake_offset=q(offset(model), "m", "derived", mounts + ", mean inlet"),
        fuel_consumption=dict(law="turbine_map_v1", tank_id="main_tank"))


def landing_gear(donor, mass, cg):
    paths = {key: [[z, x, y] for x, y, z in row["contact_model"]] for key, row in wheel_paths().items()}
    left, right, nose = (paths[key][-1] for key in ("left", "right", "nose"))
    front = (left[0] - cg[0]) / (left[0] - nose[0])
    starboard = (cg[1] - nose[1] * front - left[1] * (1 - front)) / (right[1] - left[1])
    shares = dict(left=1 - front - starboard, right=starboard, nose=front)
    contacts = []
    src = "assets/aircraft/a10-thunderbolt/runtime_gear.py, estimated tire bottoms mapped from [right, up, aft] to LE"
    spring = SOURCE + ", static reaction shares at reference fill, 21.6 rad/s aggregate spring and 0.30 damping ratio on m/3, AV09 estimate"
    for key, path in paths.items():
        k = shares[key] * mass * 21.6**2
        contacts.append(dict(id="contact_" + key, name=key,
            position=q(path[-1], "m", "derived", src),
            retraction_path=q([x for xyz in path for x in xyz], "m", "derived", src),
            stiffness=q(k, "N/m", "derived", spring),
            damping=q(.6 * math.sqrt(k * mass / 3), "N·s/m", "derived", spring),
            max_compression=q(.1, "m", "estimated", EST + ", pneumatic gear compliance limit, survives the GP-06c reserve drop"),
            max_steering=q(20. if key == "nose" else 0., "deg")))
    gear = dict(description="Pneumatic tricycle retracts with offset steerable nosewheel and braked mains", contacts=contacts)
    for key in ("rolling_resistance", "side_friction", "peak_slip_angle", "breakaway_factor"):
        coefficient = donor["landing_gear"][key]
        gear[key] = q(coefficient["value"], coefficient["unit"], "borrowed", DONOR + ", provisional runway tire coefficients")
    gear["retraction"] = dict(extension_time=q(2.5, "s"), retraction_time=q(2.5, "s"),
        drag_area=q(.027, "m²", "estimated", EST + ", exposed wheels, struts and doors"),
        drag_center=q([sum(p[j] for p in (left, right, nose)) / 3 for j in range(3)], "m", "derived", src + ", mean deployed point"))
    return gear


def ground_effect(cr, ct):
    # Unswept quarter chord for the shared midpoint Trefftz fit, preserving taper and mean dihedral.
    wing_fit = dict(span=SPAN, root_chord=cr, tip_chord=ct, le_z_root=0., le_z_tip=(cr - ct) / 4,
                    chord_plane_y=0., incidence_deg=0., dihedral_deg=3.9, washout_deg=0.)
    tail = dict(stab_half_span=TAIL_SPAN / 2, stab_y=26 * UNIT,
                stab_root_le_z=le(934)[0], stab_tip_le_z=le(934)[0],
                stab_root_chord=TAIL_CHORD, stab_tip_chord=TAIL_CHORD)
    _, _, induced, downwash = fit_planform(wing_fit, tail)
    source = SOURCE + ", ground_effect_vlm.py image method, equivalent unswept quarter-chord wing and rectangular stabilizer"
    return {f"{term}_{key}": q(round(value, 6), "1", "derived", source)
            for term, result in (("induced", induced), ("downwash", downwash))
            for key, value in zip(("coefficient", "exponent"), result)}


def slope(ar):
    return 2 * math.pi * ar / (2 + math.sqrt(4 + (ar / .9)**2))


def control_gain(cf):
    th = math.acos(2 * cf - 1)
    return .8 * (1 - (th - math.sin(th)) / math.pi)


def wing_dihedral_roll(aw, area, ar, cr, ct, cl_ref):
    """Wing-body rolling moment slope in sideslip, by the terms the P-51 and F4U use.

    The outer panels meet a sideslip with opposite incidence on each side. The flat center section does not.
    The body above the low wing takes part of that roll away.
    """
    gamma = math.atan(PANEL_RISE)
    dy = HALF / 1200
    stations = [(i + .5) * dy for i in range(1200)]
    outer = 2 * dy * sum(y * wing(y)[1] for y in stations if y > PANEL_BREAK)
    panels = -aw * gamma * outer / (area * SPAN)
    panels *= antisymmetric_factor(SPAN, [(0., cr), (HALF, ct)], lambda y: float(y > PANEL_BREAK), kappa=.9)
    # DATCOM wing-body interference from the body section nearest the wing's quarter chord.
    _, _, bottom, top, _ = min(DRAWING["body"], key=lambda row: abs(row[0] - 455 - 204 / 4))
    below, depth = ((bottom + top) / 2 - 1) * UNIT, (top - bottom) * UNIT
    interference = 1.2 * math.sqrt(ar) * below / SPAN * 2 * depth / SPAN
    return panels + interference - .03 * cl_ref


def aerodynamics(donor, ref, mass, cg):
    area, c, cr, ct, arp = (ref[k]["value"] for k in
                            ("wing_area", "mean_chord", "root_chord", "tip_chord", "aero_reference_point"))
    src = SOURCE + ", Helmbold finite-wing, tail-volume and strip estimates on R3 geometry, no flight identification"
    b = SPAN
    ar = b*b / area
    aw = slope(ar)
    downwash = 2 * aw / (math.pi * ar)
    sh = TAIL_SPAN * TAIL_CHORD
    hpos = le(934 + .25 * 126, 0, 26)
    ah = slope(TAIL_SPAN**2 / sh)
    ah_static = .9 * ah * (1 - downwash)
    h_share = ah_static * sh / area
    he = control_gain(42 / 126) * (176 - 26.5) / 189 / (1 - downwash)
    # Combine two similar fins, using each fin's aspect ratio and an estimated endplate correction.
    height = (174 + 28) * UNIT
    sv = 2 * height * 115 * UNIT
    vpos = le(965, 0, 64)
    av = .85 * slope(1.3 * height**2 / (sv / 2))
    ve = control_gain(38 / 115) * .87 / .85
    cy_v = -av * sv / area
    cy_dr = -cy_v * ve
    cl_ref = mass * 9.80665 / (.5 * 1.225 * TRIM_SPEED**2 * area)
    # Interpolate R3 chord and hinge fraction over the aileron panel.
    y1, y2 = 332 * UNIT, 534 * UNIT
    dy = (y2 - y1) / 120
    lift, roll = 0., 0.
    for i in range(120):
        y = y1 + (i + .5) * dy
        x, chord = wing(y)
        delta = aw * control_gain(1 - (le(579.8)[0] - x) / chord) * chord * dy / area
        lift += delta
        roll -= delta * y / b
    roll *= antisymmetric_factor(b, [(0., cr), (HALF, ct)], lambda y: float(y1 <= y <= y2), kappa=.9)
    # Free tail slopes use CG arms for rate forces, moments stored about the ARP.
    lh, lv, zv = hpos[0] - cg[0], vpos[0] - cg[0], vpos[2] - cg[2]
    dx, dz = cg[0] - arp[0], cg[2] - arp[2]
    clq = 2 * .9 * ah * sh / area * lh / c
    cyp, cyr = 2 * cy_v * zv / b, -2 * cy_v * lv / b
    cmq, cnr = rate_moments_at_arp(cmq_cg=-clq * lh / c, cnr_cg=-cyr * lv / b - .02,
        clq=clq, cyr=cyr, cg_aft_of_arp=dx, chord=c, span=b)
    clp = surface_roll_damping(aw, b, area, ct/cr, dihedral_deg=3.9, kappa=.9)
    clp += refer_to_wing(surface_roll_damping(ah, TAIL_SPAN, sh, 1., kappa=.9),
        surface_area=sh, surface_span=TAIL_SPAN, wing_area=area, wing_span=b, dynamic_pressure_ratio=.9)
    cross_rate = -2 * cy_v * lv * zv / b**2
    body_cy = -2 * math.pi * .11 * .125 / area
    wing_clb = wing_dihedral_roll(aw, area, ar, cr, ct, cl_ref)
    h_arm, v_arm = hpos[0] - arp[0], vpos[0] - arp[0]
    v_z = vpos[2] - arp[2]
    cla, clde = aw + h_share, he * h_share
    # Mild section camber and 0.6 degree geometric incidence, estimated low-Re drag.
    cl0 = aw * math.radians(2.)
    cm0 = -.022
    cd0 = .045
    k = 1 / (math.pi * .78 * ar)
    clp -= (cd0 + k * (cl_ref - .15)**2) * (1 + 3 * ct/cr) / (12 * (1 + ct/cr))
    # FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fins already do.
    angle = level_angle(cl_ref, cl0, cla)
    factors = induced_yaw(b, [(0., cr), (HALF, ct)], lambda y: float(y1 <= y <= y2), kappa=.9)
    wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(angle, cl_ref, factors, clp=clp, cnr=-cd0 / 4)
    roll_body, yaw_body = aileron_moments(angle, cl_ref, factors, clda=roll)
    clp = wing_clp + cyp * (zv + dz) / b
    cnr += wing_cnr + cd0 / 4  # the lumped -0.02 above holds the wing's share in stability axes
    coeff = dict(CL0=cl0, CLa=cla, CLq=clq, CLde=clde, CLda_each=lift,
        CD0=cd0, CL_minD=.15, k_induced=k,
        CYb=cy_v + body_cy, CYp=cyp, CYr=cyr, CYdr=cy_dr,
        Clb=cy_v*v_z/b + wing_clb, Clp=clp, Clr=wing_clr + cross_rate + dz*cyr/b,
        Clda_right=roll_body, Clda_left=-roll_body, Cldr=cy_dr*v_z/b,
        Cm0=cm0, Cma=-h_share*h_arm/c, Cmq=cmq, Cmde=-clde*h_arm/c, Cmda_each=-.12*lift,
        Cnb=-cy_v*v_arm/b, Cnp=wing_cnp + cross_rate - dx*cyp/b, Cnr=cnr,
        Cnda_right=yaw_body, Cnda_left=-yaw_body, Cndr=-cy_dr*v_arm/b)
    values = {key: q(value, donor["aero"]["coefficients"][key]["unit"], "estimated", src) for key, value in coeff.items()}
    for key in ("CDde", "CDdr", "CDda_each"):
        values[key] = q(donor["aero"]["coefficients"][key]["value"], "1/rad", "borrowed", DONOR + ", generic control drag")
    surfaces = dict(
        horizontal=dict(area=q(sh, "m2", "derived", GEOM), position=q(hpos, "m", "derived", GEOM + ", quarter chord"),
            lift_slope=q(ah_static, "1/rad", "derived", src), control_effectiveness=q(he, "1", "derived", src),
            incidence=q(0., "rad"), downwash_gradient=q(downwash, "1", "derived", src),
            elevator_camber_fraction=q(.6, "1", "borrowed", DONOR + ", provisional elevator camber fraction")),
        vertical=dict(area=q(sv, "m2", "estimated", GEOM + ", twin fins as a single equivalent surface"),
            position=q(vpos, "m", "estimated", GEOM + ", equivalent fin quarter chord"),
            lift_slope=q(av, "1/rad", "derived", src), control_effectiveness=q(ve, "1", "derived", src), incidence=q(0., "rad")),
        wing_aileron_effectiveness=q(derive_effectiveness(area, b, cla, h_share, roll, (cr, ct)), "1", "derived", src + ", six-strip calibration"),
        wing_section_cm_ac=q(cm0, "1"), wing_body_cl_beta=q(wing_clb, "1/rad", "derived",
            src + ", outer-panel dihedral with the antisymmetric factor, DATCOM low-wing interference and wing CL term"),
        body_cy_beta=q(body_cy, "1/rad", "derived", src), body_crossflow_area=q(.52, "m2"),
        body_crossflow_position=q(le(490, 0, 38), "m", "estimated", GEOM + ", projected side centroid"))
    for key in ("attached_limit", "tail_local_limit", "tail_stall_end", "tail_CD0", "tail_k", "tail_CD90"):
        term = donor["aero"]["surfaces"][key]
        surfaces[key] = q(term["value"], term["unit"], "borrowed", DONOR + ", local separated-flow estimates")
    return dict(source=src, conventions=donor["aero"]["conventions"], coefficients=values, surfaces=surfaces,
        reference_coefficients=dict(CLadot=q(2 * .9 * ah * sh / area * h_arm / c * downwash, "1/rad", "derived", src)),
        envelope=dict(CL_max=q(1.20, "1"), CL_min=q(-.97, "1"), stall_blend_width=q(5., "deg"),
                      CD90=q(1.11 + .018 * ar, "1", "derived", src + ", Viterna aspect-ratio estimate"),
                      sideslip_blend=q([15., 25.], "deg")), ground_effect=ground_effect(cr, ct))


def hull():
    probes = [
        ("nose", "nose", le(0, -5.5, -18)), ("canopy", "canopy", le(220, 0, 121.6)),
        ("belly_forward", "belly", le(164, 0, -25)), ("belly_center", "belly", le(515, 0, -46)),
        ("tail", "tail_end", le(1078, 0, 28))]
    for side, sign in (("left", -1), ("right", 1)):
        probes += [
            ("wing_" + side + "_le", side + "_wing_tip", le(508, sign * 577, 31)),
            ("wing_" + side + "_te", side + "_wing_tip", le(620, sign * 577, 31)),
            ("root_" + side, side + "_wing_root", le(435, sign * 182, -44)),
            ("stab_" + side, side + "_stab_tip", le(1040, sign * 189, -16)),
            ("fin_" + side, "fin_top", le(990, sign * 189, 174)),
            ("engine_" + side, "engine", le(714, sign * 96, 129))]
    # The stowed main tires stay half exposed below the sponsons, as on the real airplane, and take a gear-up landing.
    # They slide like the rest of the airframe: the wheels do not roll. The stowed nose tire lies inside the hull.
    paths = wheel_paths()
    for side in ("left", "right"):
        right, up, aft = paths[side]["contact_model"][0]
        probes.append(("tire_" + side, side + "_wing_root", [aft, right, up]))
    return dict(crash_hull_ids=["probe_" + name for name, _, _ in probes],
                crash_hull_components=[key for _, key, _ in probes],
                crash_hull=q([p for _, _, p in probes], "m", "estimated", GEOM + ", body.py muzzle rim and canopy crown, fixed exterior probes"))


def controls():
    source = MANUAL + " p.25, root travel divided by the R3 hinge arm, converted with asin"
    travel = {"aileron": (.0375, 659 - .067 * (332 - 185) - 579.8), "elevator": (.0425, 42), "rudder": (.035, 42.255)}
    throws = {key: q(math.degrees(math.asin(metres / (arm * UNIT))), "deg", "derived", source)
              for key, (metres, arm) in travel.items()}
    rates = {key: q(value, "1") for key, value in
             dict(aileron=.85, elevator=.75, rudder=.85, aileron_expo=.25, elevator_expo=.3, rudder_expo=.25).items()}
    return dict(surface_ids={k: "surface_" + k for k in ("aileron_left", "aileron_right", "elevator", "rudder")},
                max_throw=throws, servo_full_throw_time=q(.14, "s"), rates=dict(normal=rates))


def build():
    donor = json.loads((ROOT / DONOR).read_text(encoding="utf-8"))
    inv, mass, cg, balance = inventory()
    ref = reference()
    flaps = dict(max_angle_deg=q(40., "deg"), takeoff_angle_deg=q(20., "deg", "derived", MANUAL + " p.25, half of estimated landing setting"),
        inner_span_m=q(71 * UNIT, "m", "derived", GEOM), outer_span_m=q(330 * UNIT, "m", "derived", GEOM),
        hinge_fraction=q(.61, "1", "estimated", GEOM + ", hinge at station 579.8"), extension_time=q(1.8, "s"), retraction_time=q(1.8, "s"),
        max_speed_mps=q(90 * .44704, "m/s", "derived", MANUAL + " p.25, 90 mph flap limit"),
        elevator_mix_per_flap_fraction=q(0., "1"), effective_angle_limit_deg=q(16., "deg"),
        profile_drag_coefficient=q(.16, "1"), aerodynamic_gain=q(1., "1"), stall_shift_fraction=q(.45, "1"))
    tank = dict(id="main_tank", fuel=BLEND, liquid_inventory_id="fuel_flight", shell_inventory_id="fuel_tank",
        capacity=q(CAPACITY, "l", "borrowed", MANUAL + " pp.18–19, two cells. Builder reports 4 l each at https://www.rcuniverse.com/forum/rc-jets-120/10316140-skymaster-1-6-a10-build-33.html"),
        unusable=q(.04, "l", "estimated", EST + ", 20 ml clunk residue per side"), pickup="felt_clunk", feed="ecu_pump")
    data = dict(format="openrc-aircraft v2", convention_id="openrc-le-frd-v1", physical_identity_version=1,
        id="a10-thunderbolt", description="A-10 Thunderbolt II, 1:6.25 RC twin turbine, 21.5 kg dry. Experimental R3 geometry and Skymaster setup estimates. "
            "Synchronized twin JetCat P100-RX resultant and paired fuel cells under equal inflow and delivery. No independent engine failure or split speed brakes. No flight identification.",
        frames=dict(le_frame="Metres [aft,right,up] from station 455, root leading edge", body="FRD about reference CG"),
        capabilities=dict(controls="conventional", gear="retractable_tricycle", propulsion_layout="single_centerline_jet",
                          energy="finite_liquid_fuel", damage="terminal_hull", flaps="simulated"),
        reference=ref, start=dict(level_speed=q(TRIM_SPEED, "m/s")),
        balance=balance, fuel_system=dict(tanks=[tank]), inventory=inv,
        plausibility=dict(mass_range=q([19., 30.], "kg", "estimated", MANUAL + " p.1, allowance through full fuel"),
                          inertia_reference=donor["plausibility"]["inertia_reference"]),
        controls=controls(), flaps=flaps, aero=aerodynamics(donor, ref, mass, cg), propulsion=propulsion(donor, cg),
        landing_gear=landing_gear(donor, mass, cg), **hull())
    data = canonical(data)
    validate_physical_identity(data)
    result = classify(data)
    if not result["ok"]:
        raise ValueError(result["errors"])
    return data


def canonical(value):
    """Keep platform libm differences out of regenerated data and downstream hash pins."""
    if isinstance(value, float):
        return round(value, 12)
    if isinstance(value, list):
        return [canonical(child) for child in value]
    if isinstance(value, dict):
        return {key: canonical(child) for key, child in value.items()}
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = (json.dumps(build(), indent=2, ensure_ascii=False, allow_nan=False) + "\n").replace("\n", "\r\n").encode()
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_bytes() != output:
            raise SystemExit("stale: " + str(OUTPUT))
    else:
        OUTPUT.write_bytes(output)
    print(OUTPUT.relative_to(ROOT))


if __name__ == "__main__":
    main()
