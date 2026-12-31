#!/usr/bin/env python3
"""Build the fictional 104-inch Big Gasser installation. See docs/plans/big-gasser.md."""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "research/aero"))
sys.path.insert(0, str(ROOT / "research/aircraft-standardization"))
sys.path.insert(0, str(ROOT / "research/p51/p51-06"))
from physical_identity import validate_physical_identity
from bem import bem_tables
from rate_moments import rate_moments_at_arp
from wing_axes import aileron_moments, induced_yaw, level_angle, moments_in_body_axes, wing_rates

ID = "big-gasser-123"
DATA = ROOT / "app/data"
SPAN = 2.6416
SCALE = SPAN / 1.029
WING_ROOT = .0384 * SCALE  # First exposed station, also used by the powered wing.
PANEL_KG = 1.210  # One panel including its share of the joiner, excluding the servos.
JOINER_SPAN = 1.180
JOINER_KG = .394 * JOINER_SPAN / 1.220
WING_INERTIA = ("BG-02: tapered exposed panel and 1.18 m tube with sleeve, mass scaled from Gator RC GC1008. "
                "Equivalent box for spanwise inertia, other dimensions estimated. See docs/plans/big-gasser.md")
SPEED = 22.0
DIAMETER = 28 * .0254
HUB = [(-.210 + .05982472) * SCALE, 0., 0.]
RHO = 1.225
CAPACITY = .90
EST = "research/big-gasser/build_aircraft.py and docs/plans/big-gasser.md, fictional class estimate"
GEO = "BG-02: v19 Extra donor in docs/research/big-gasser/2026-12-16-delivery.md, 104 in / 1.029 m"
AERO = "BG-05: similar-planform estimate from research/extra-300-electric/build_aircraft.py, unvalidated at this scale"
PROP = "BG-03: research/p51/p51-06/bem.py, estimated 28x10 blade geometry and effective pitch, no measured prop map"
ROLL_NOTE = dict(
    Clp="; FWU-38: Extra 300 EP kappa-Weissinger wing and stabiliser terms by similarity, this airplane's strip drag and fin at the wet CG, fin moment about the ARP; FWU-48: body axes, research/aero/wing_axes.py",
    Clr="; FWU-39: wing CL/4 plus the fin's yaw-rate side force at the wet CG, moment about the ARP; FWU-48: body axes, research/aero/wing_axes.py",
    Cnp="; FWU-48: tilted lift and induced drag of the wing in body axes (research/aero/wing_axes.py) plus the fin's roll-rate side force at the wet CG, moment about the ARP",
    Cnda_right="; FWU-48: induced drag K CL Clda, K from the lattice, in body axes (research/aero/wing_axes.py)",
    Cnda_left="; FWU-48: induced drag K CL Clda, K from the lattice, in body axes (research/aero/wing_axes.py)")
SHAFT = "BG-03: hypothetical twin brake curve, GP123 class (https://www.gpengine.world/product/17/25), no dynamometer data"


def q(value, unit, kind="estimated", source=EST):
    return dict(value=value, unit=unit, kind=kind, source=source)


def wing_mass_box(donor_reference):
    """Match the first two spanwise mass moments of one panel and half the joiner, in metres."""
    half_span = SPAN / 2
    length = half_span - WING_ROOT
    root = donor_reference["root_chord"]["value"] * SCALE
    tip = donor_reference["tip_chord"]["value"] * SCALE
    inner = root + (tip - root) * WING_ROOT / half_span
    # Integrate y and y² against a linear chord, starting at the fuselage side.
    mean = length * (inner + 2 * tip) / (3 * (inner + tip))
    second = length**2 * (inner + 3 * tip) / (6 * (inner + tip))
    tube_fraction = JOINER_KG / (2 * PANEL_KG)
    center = (1 - tube_fraction) * (WING_ROOT + mean) + tube_fraction * JOINER_SPAN / 4
    panel_second = WING_ROOT**2 + 2 * WING_ROOT * mean + second
    moment = (1 - tube_fraction) * panel_second + tube_fraction * JOINER_SPAN**2 / 12
    return center, math.sqrt(12 * (moment - center**2))


def inventory(donor_reference):
    """Grouped estimates in kg and mm from BG-02b. Use finite boxes for intrinsic inertia."""
    items = []

    def add(key, name, kg, x, y, z, size, source=EST, geometry_source=EST):
        items.append(dict(id=key, name=name, mass=q(kg, "kg", source=source),
                          position=q([x/1000, y/1000, z/1000], "m", source=geometry_source),
                          size=q([v/1000 for v in size], "m", source=geometry_source)))

    gp = EST + ", BG-02b GP123 V2 net weight, ignition and mufflers listed separately in GP June 2023 manual p. 3"
    servo = EST + ", BG-04 Savox SB-2290SG nominal mass"
    add("engine", "123 cc opposed twin", 2.300, -273, 0, 0, [195, 295, 155], gp)
    add("ignition", "Ignition", .202, -100, 0, -60, [90, 50, 30], gp)
    add("propeller", "28x10 two-blade and spinner", .250, -386, 0, 0, [60, 415, 415])
    add("cowl", "Mount and cowl", .430, -215, 0, 0, [280, 330, 340])
    # Accumulate mirrored parts consecutively so the loaded first moments
    # and products of inertia cancel even with JSON decimal round-off.
    def pair(key, name, kg, x, y, z, size, source=EST, geometry_source=EST):
        for side, sign in (("left", -1), ("right", 1)):
            add(key + "_" + side, side + " " + name, kg, x, sign*y, z, size, source, geometry_source)

    pair("muffler", "muffler", .165, -180, 130, -135, [190, 52, 55], gp)
    center, width = wing_mass_box(donor_reference)
    pair("wing", "wing, tube and aileron", PANEL_KG, 200, center*1000, -88, [480, width*1000, 70],
         geometry_source=WING_INERTIA)
    pair("gear", "main gear and wheel", .400, 20, 245, -304, [180, 115, 210])
    for station, y in (("inner", 500), ("outer", 1000)):
        pair("aileron_" + station, station + " aileron servo", .081, 291, y, -100, [40, 20, 40], servo)
    pair("elevator", "elevator servo", .081, 1360, 80, 36, [40, 20, 40], servo)
    pair("pack", "avionics battery", .205, -120, 85, -60, [110, 45, 28])
    add("fuselage", "Fuselage structure", 2.950, 255, 0, -5, [1360, 275, 304])
    add("horizontal_tail", "Stabilizer and elevator", .440, 1470, 0, 10, [350, 1088, 30])
    add("vertical_tail", "Fin and rudder", .220, 1470, 0, 220, [412, 24, 473])
    add("tailwheel", "Tailwheel assembly", .075, 1600, 0, -128, [100, 30, 60])
    add("rudder", "Rudder servo", .081, 390, 0, -30, [40, 20, 40], servo)
    add("throttle", "Throttle servo", .062, -142, 0, -30, [40, 20, 40], EST + ", BG-04 Savox SB-2262SG")
    add("fuel_tank", "Tank, plumbing and mounts", .140, 178, 0, -40, [160, 90, 85])
    add("canopy", "Pilot and canopy", .374, 417, 0, 132, [430, 235, 160])
    add("radio", "Receiver, switches, wiring and linkages", .330, 144, 0, -40, [550, 170, 100])
    add("fuel_flight", "40:1 premix, full", CAPACITY*(40*745+862)/41000, 178, 0, -40, [150, 80, 75])
    items[-1]["energy_source"] = "gasoline"
    items[-1]["mass"].update(kind="derived", source="BG-02b: 0.90 L x gasoline_premix_40_1 in app/data/fuels/openrc-fuel-registry.json")
    return items


AILERON_ROOT = .1155  # inner end of the Extra 300 EP's full-tip aileron, metres on its 1.029 m wing


def strip_drag_roll(data, cl):
    """FWU-38: the strip-drag part of Clp in stability axes; it follows the loading, not shape alone."""
    ref, aero = data["reference"], data["aero"]
    c = {k: v["value"] for k, v in aero["coefficients"].items()}
    taper = ref["tip_chord"]["value"]/ref["root_chord"]["value"]
    return -(c["CD0"]+c["k_induced"]*(cl-c["CL_minD"])**2)*(1+3*taper)/(12*(1+taper))


def wing_yaw_factors(data):
    """FWU-48: cross-derivative factors of this planform. They do not change with scale."""
    ref = data["reference"]
    span = ref["wing_span"]["value"]
    inner = AILERON_ROOT/1.029*span
    return induced_yaw(span, [(0., ref["root_chord"]["value"]), (span/2, ref["tip_chord"]["value"])],
                       lambda y: float(y >= inner), kappa=.9)


def wing_in_stability_axes(data, cl):
    """FWU-48: undo the donor's body-axis turn. Return its lifting-surface Clp without strip drag, and its Clda."""
    ref, aero = data["reference"], data["aero"]
    c = {k: v["value"] for k, v in aero["coefficients"].items()}
    fin_z = aero["surfaces"]["vertical"]["position"]["value"][2]
    fin = c["CYp"]*(fin_z-ref["aero_reference_point"]["value"][2])/ref["wing_span"]["value"]
    angle = level_angle(cl, c["CL0"], c["CLa"])
    factors = wing_yaw_factors(data)
    # The turn is linear in Clp: Clp_body = Clp*cos(angle)^2 + (the turn of the other three wing terms).
    others = wing_rates(angle, cl, factors, clp=0., cnr=-c["CD0"]/4)[0]
    clp = (c["Clp"]-fin-others)/math.cos(angle)**2
    clda = moments_in_body_axes(-angle, roll=c["Clda_right"], yaw=c["Cnda_right"])[0]
    return clp-strip_drag_roll(data, cl), clda


def geometry(donor, mass, cg):
    ref = donor["reference"]
    aero = donor["aero"]
    donor_mass = sum(item["mass"]["value"] for item in donor["inventory"])
    donor_cl = donor_mass*9.80665/(.5*RHO*donor["start"]["level_speed"]["value"]**2*ref["wing_area"]["value"])
    lifting_roll, clda = wing_in_stability_axes(donor, donor_cl)

    def rescale(obj, key, power=1):
        v = obj[key]["value"]
        value = [a*SCALE for a in v] if isinstance(v, list) else v*SCALE**power
        obj[key] = q(value, obj[key]["unit"], "derived", GEO)

    for key in ("wing_span", "root_chord", "tip_chord", "mean_chord", "aero_reference_point"):
        rescale(ref, key)
    rescale(ref, "wing_area", 2)
    aero["source"] = AERO
    # BG-14: a wing measured to 90 deg replaces the donor's section table.
    measured = json.loads(Path(__file__).with_name("wing_polar.json").read_text(encoding="utf-8"))
    polar_source = "BG-14: research/big-gasser/measured_polar.gd, NACA Report 317 table IV past the stall"
    aero["wing_polar"] = dict(
        method="tabulated-wing-v1", basis="finite-wing-strip-reference",
        spanwise_progression=q(1., "1", "derived", "BG-14: stall follows this wing's own strip loading, as D8b-R2d"),
        **{side: q(measured["rows"], "deg, 1, 1, 1", "estimated", polar_source) for side in ("positive", "negative")})
    surfaces = aero["surfaces"]
    surfaces.pop("wing_separated_force_offset", None)  # Insert the Gasser estimate in its usual order below.
    for group in (aero["coefficients"], aero["reference_coefficients"], aero["envelope"],
                  surfaces, surfaces["horizontal"], surfaces["vertical"]):
        for value in group.values():
            if isinstance(value, dict) and "value" in value:
                value.update(kind="borrowed", source=AERO)
    aero["envelope"]["CD90"] = q(measured["cd90"], "1", "estimated", polar_source)
    for tail in ("horizontal", "vertical"):
        rescale(surfaces[tail], "position")
        rescale(surfaces[tail], "area", 2)
    rescale(surfaces, "body_crossflow_area", 2)
    # Dimensionless strip derivatives survive similarity. Re-evaluate terms
    # depending on loading, speed or the moment arm about the wet CG.
    h, v = surfaces["horizontal"], surfaces["vertical"]
    h["elevator_camber_fraction"] = q(
        .50, "1", "estimated", "BG-05d: split the effective elevator angle equally between stall shift and "
        "camber lift, see docs/research/big-gasser/2026-12-16-elevator.md. No measured Gasser tail polar")
    area, chord = ref["wing_area"]["value"], ref["mean_chord"]["value"]
    cl = mass*9.80665 / (.5*RHO*SPEED**2*area)
    ah = h["lift_slope"]["value"] / (1-h["downwash_gradient"]["value"]) * h["area"]["value"]/area
    arm = (h["position"]["value"][0]-cg[0])/chord
    cy = -v["lift_slope"]["value"] * v["area"]["value"]/area
    vx, _, vz = v["position"]["value"]
    yaw = (vx-cg[0])/SPAN
    coeff = aero["coefficients"]
    surfaces["wing_body_cl_beta"] = q(-.034*cl, "1/rad", "derived", AERO + ", 22 m/s reference")
    clq, cyr = 2*ah*arm, -2*cy*yaw
    cmq, cnr = rate_moments_at_arp(
        cmq_cg=-2*ah*arm**2, cnr_cg=2*cy*yaw**2-.03, clq=clq, cyr=cyr,
        cg_aft_of_arp=cg[0]-ref["aero_reference_point"]["value"][0], chord=chord, span=SPAN)
    # FWU-38/39: the fin's rate side force uses wet-CG arms (CYp, CYr); its moments act about the ARP. The donor's
    # wing and stabiliser roll damping are ratios of geometry and survive similarity; its strip-drag and fin terms
    # are replaced by this airplane's own (loading at 22 m/s, wet CG).
    arp = ref["aero_reference_point"]["value"]
    cyp = 2*cy*(vz-cg[2])/SPAN
    # FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fin already does.
    angle = level_angle(cl, coeff["CL0"]["value"], coeff["CLa"]["value"])
    factors, cd0 = wing_yaw_factors(donor), coeff["CD0"]["value"]
    wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(
        angle, cl, factors, clp=lifting_roll+strip_drag_roll(donor, cl), cnr=-cd0/4)
    clda_body, cnda_body = aileron_moments(angle, cl, factors, clda=clda)
    cnr += wing_cnr+cd0/4  # the lumped -0.03 above holds the wing's share in stability axes
    clp = wing_clp+cyp*(vz-arp[2])/SPAN
    clr, cnp = wing_clr+cyr*(vz-arp[2])/SPAN, wing_cnp-cyp*(vx-arp[0])/SPAN
    changes = dict(CLq=clq, Cmq=cmq, CYp=cyp, Clp=clp,
                   CYr=cyr, Cnr=cnr, Clr=clr, Cnp=cnp,
                   Clb=cy*(vz-ref["aero_reference_point"]["value"][2])/SPAN-.034*cl,
                   Clda_right=clda_body, Clda_left=-clda_body, Cnda_right=cnda_body, Cnda_left=-cnda_body)
    for key, value in changes.items():
        coeff[key] = q(value, coeff[key]["unit"], "derived", AERO + ", wet CG and 22 m/s reference")
        if key in ("Cmq", "Cnr"):
            coeff[key]["source"] += "; CG damping transferred to ARP by research/aero/rate_moments.py"
        if key in ROLL_NOTE:
            coeff[key]["source"] += ROLL_NOTE[key]
    # The force point is near quarter MAC. Allow separated pressure to
    # shift halfway toward mid-chord without changing the attached oracle.
    surfaces["wing_separated_force_offset"] = q(
        .125, "1", "estimated", "BG-05b: half EX-14i separated-wing estimate in local chords from the modeled force point, no measured Big Gasser polar")
    # BG-14: whole-airframe terms measured on NASA's FASER (Ultra Stick 120), absent from the strips. The change of Clb
    # from attached (-0.05) to separated flow (-0.22 at 22-30 deg) is carried without FASER's own dihedral and high wing.
    surfaces["wing_separated_cl_beta"] = q(
        -.19, "1/rad", "borrowed", "BG-14: Owens et al., AIAA 2006-3306 fig. 2b, separated less attached Clb")
    surfaces["separated_rotation_cm"] = q(
        -1.5, "1", "borrowed", "BG-14: Denham and Owens 2016 fig. 25, rotary balance at 25-50 deg, reduced rate to 0.5")
    surfaces["wing_separated_aileron"] = q(
        .28, "1", "derived", "BG-14: TU Delft wing 10.4121/16620226 keeps about 0.55 cos(alpha) of its attached flap normal "
        "force at 15-80 deg; times 0.51, this wing's attached aileron roll over the strips' own section slope")
    fit = json.loads(Path(__file__).with_name("vlm_ground_effect.json").read_text(encoding="utf-8"))
    aero["ground_effect"] = {
        f"{term}_{key}": q(fit[term][key], "1", "derived",
                            "BG-05b: research/big-gasser/fit_ground_effect.py, image VLM at 4 deg, "
                            + ("induced drag at equal lift" if term == "induced" else "tail downwash per unit wing lift"))
        for term in ("induced", "downwash") for key in ("coefficient", "exponent")
    }
    return ref, aero


def wake(surfaces):
    # Area-equivalent trapezoids. Each half-tail integrates to half the
    # horizontal reference area. Fit neither wake width nor swirl to handling.
    def piece(key, span, direction, root_z):
        x = surfaces[key]["position"]["value"][0]
        area = surfaces[key]["area"]["value"] / (2 if key == "horizontal" else 1)
        return dict(surface=key, area=q(area, "m2", "derived", GEO),
                    root=q([x, 0., root_z], "m"), span_dir=q(direction, "1"), span=q(span, "m"),
                    chords=q([1.25*area/span, .75*area/span], "m", "derived", GEO + ", assumed 0.6 taper"))

    pieces = [piece("vertical", .201*SCALE, [0., 0., 1.], -.02075*SCALE)]
    pieces += [piece("horizontal", .212*SCALE, [0., sign, 0.], .02765*SCALE) for sign in (-1., 1.)]
    source = "BG-05: borrowed P51-12/26 tail wash estimates, unmeasured in hover"
    # Exposed wing, start and end of moving film, then the inboard hinge x aft of LE.
    wing = [WING_ROOT, .1155*SCALE, .5135*SCALE, (.1225494 + .05982472)*SCALE]
    return dict(hub=q(HUB, "m", "derived", GEO), pieces=pieces,
                wing_stations=q(wing, "m", "derived", GEO + ", BG-05c wing film and aileron hinge"),
                wash_factor=q([.8, 1.8], "1", "borrowed", source), swirl_factor=q(.6, "1", "borrowed", source),
                vertical_drift=q(.56, "1", "borrowed", source), propeller_sidewash=q(1., "1", "borrowed", source))


def disc_loads(planform, ct):
    """McCormick normal force and P-factor as in P51-05, using this blade's solidity."""
    pi = math.pi
    solidity = sum((b[0]-a[0])*(a[1]+b[1]) for a, b in zip(planform, planform[1:])) / pi
    normal, moment = [[0., 0.]], [[0., 0.]]
    for j, thrust in ct[1:]:
        log = math.log1p((pi/j)**2)
        lift = 3*j/(2*pi) * (16*thrust/(solidity*pi*pi*j)+.02)
        n = solidity*pi*j*j/16 * (lift+.9*j*log+pi/j*.02)
        m = solidity*pi*j*j/32 * (2*pi/(3*j)*lift+.9*pi*(1-(j/pi)**2*log)-pi/j*.02)
        normal.append([j, round(max(0., n), 6)])
        moment.append([j, round(max(0., m), 6)])
    return normal, moment


def propulsion(cg, surfaces):
    # Two blades, dimensionless stations r/R and chord/R. Effective pitch is
    # provisional. Keep braking knots past zero thrust and zero power.
    blade = [[.2, .11], [.4, .16], [.6, .15], [.8, .12], [1., .045]]
    ct, cp = bem_tables(DIAMETER, .254, 2, blade, pitch_factor=1.16)
    normal, moment = disc_loads(blade, ct)
    # Estimate an installed peak near the static operating point. A peak at
    # the catalog speed ceiling exhausted the shared admission range by 76%
    # stick. Preserve low-speed torque and check the entire throttle sweep.
    curve = [[1000., 700.], [1500., 1100.], [2000., 1550.], [3000., 2440.],
             [4000., 3500.], [5000., 4620.], [6000., 5760.], [6700., 6470.],
             [7000., 6350.], [7600., 6010.], [8200., 5180.], [8900., 2950.], [9600., 820.]]

    def friction(rpm):
        return (.5+.14*rpm/1000)*math.tau*rpm/60

    def static_load(rpm):
        return cp[0][1]*RHO*(rpm/60)**3*DIAMETER**5

    low, high = curve[0][0], curve[-1][0]
    for _ in range(50):
        r = (low+high)/2
        brake = next(p+(r-a)*(t-p)/(b-a) for (a, p), (b, t) in zip(curve, curve[1:]) if a <= r <= b)
        if brake > static_load(r):
            low = r
        else:
            high = r
    idle = 1500.
    peak_rpm, peak_w = max(curve, key=lambda pair: pair[1])
    shaft = dict(power_curve=q(curve, "rpm, W", source=SHAFT),
                 friction_torque=q([.5, .14], "N·m, N·m/krpm", "borrowed", "P51-05 gasoline twin surrogate"),
                 idle_power=q(friction(idle)+static_load(idle), "W", "derived", SHAFT + ", static idle equilibrium"),
                 peak_indicated_power=q(max(w+friction(rpm) for rpm, w in curve), "W", "derived", SHAFT + ", brake plus friction"))
    engine = dict(name="Big Gasser 123 cc twin (GP123 class)", shaft=shaft,
                  peak_power=q(peak_w, "W", source=SHAFT), peak_power_rpm=q(peak_rpm, "rpm", source=SHAFT),
                  max_rpm_static=q(round(low, 5), "rpm", "derived", PROP + ", WOT torque balance at 1.225 kg/m3"),
                  idle_rpm=q(idle, "rpm", source=SHAFT), lag_time_constant=q(.4, "s", source=EST + ", fallback only"))
    mc = PROP + ", P51-05 McCormick estimate"
    prop = dict(name="28x10 carbon two-blade (estimated)", diameter=q(DIAMETER, "m", "derived", PROP),
                rotation="clockwise_from_rear", ct_table=q(ct, "1", "derived", PROP), cp_table=q(cp, "1", "derived", PROP),
                rotating_inertia=q(.165*DIAMETER**2/12+.001, "kg·m2", "derived", EST + ", 165 g slender blade pair plus spinner and crank"),
                thrust_angles=q([0., 0.], "deg", source=GEO), thrust_line_offset=q([a-b for a, b in zip(HUB, cg)], "m", "derived", GEO + ", wet CG"),
                normal_force=q(normal, "1", "derived", mc), pfactor_moment=q(moment, "1", "derived", mc),
                hover_h_force=q(.012, "1", "borrowed", "BG-03: Gill and D'Andrea 2019 table A5, grc-10x4 k4, "
                                "nearby pitch ratio, isolated propeller estimate for 28x10"),
                slipstream=wake(surfaces))
    fuel = dict(law="gasoline_bsfc_v1", tank_id="main_tank", bsfc=q(.50, "kg/kWh", "borrowed", "P51 FUEL-05c"),
                idle_flow=q(.00008, "kg/s", "borrowed", "P51 FUEL-05c"))
    return dict(id="propulsion_main", kind="glow_prop", engine=engine, propeller=prop, fuel_consumption=fuel,
                description="Single axial gasoline twin with shaft balance, normal force, P-factor, low-speed wing wash and tail wash.")


def ground(mass, cg):
    main = [(.05982472-.0574)*SCALE, .0988*SCALE, -.171385*SCALE]
    tail = [(.05982472+.567)*SCALE, 0., -.06215*SCALE]
    pitch = math.atan2(tail[2]-main[2], tail[0]-main[0])

    def arm(p):
        return math.cos(pitch)*(cg[0]-p[0]) + math.sin(pitch)*(cg[2]-p[2])

    share = arm(main)/(arm(main)-arm(tail))
    total = mass*(.36*240)**2
    contacts, wheels = [], {}
    for name in ("main_left", "main_right", "tail"):
        aft = name == "tail"
        point = tail if aft else [main[0], main[1]*(-1 if name == "main_left" else 1), main[2]]
        k = total*(share if aft else (1-share)/2)
        radius = (.010 if aft else .026335)*SCALE
        inertia = .5*(.025 if aft else .090)*radius**2
        contacts.append(dict(id="contact_"+name, name=name, position=q(point, "m", "derived", GEO + ", tire bottom"),
                             stiffness=q(k, "N/m", source=EST + ", EP frequency with static load split"),
                             damping=q(.6*math.sqrt(k*mass/3), "N·s/m", source=EST + ", 0.3 damping ratio with mass/3 proxy per support"),
                             max_compression=q(.025 if aft else .040, "m"),
                             max_steering=q(-35. if aft else 0., "deg")))
        wheels[name] = dict(wheel_radius=q(radius, "m", "derived", GEO),
                            wheel_inertia=q(inertia, "kg·m2", source=EST + ", disk, main 90 g or tail 25 g"),
                            spin_relaxation=q(.03, "s", "borrowed", "GP-02 shared tire relaxation"),
                            brake_torque=q(0., "N·m"), brake_availability="unspecified")
    gear = dict(description="Fixed gear with rudder-linked tailwheel, estimated compliance", contacts=contacts,
                rolling_resistance=q(.04, "1"), side_friction=q(.8, "1"), peak_slip_angle=q(6., "deg"),
                breakaway_factor=q(1.25, "1"))
    profile = dict(description="Big Gasser estimated wheel inertia and friction", contacts=wheels)
    return gear, dict(format="openrc-wheel-profiles v1", description="Big Gasser 123 wheels", profiles={ID: profile})


def build():
    donor = json.loads((DATA / "aircraft/extra_300_electric.json").read_text(encoding="utf-8"))
    items = inventory(donor["reference"])
    mass = sum(item["mass"]["value"] for item in items)
    cg = [sum(i["mass"]["value"]*i["position"]["value"][k] for i in items)/mass for k in range(3)]
    ref, aero = geometry(donor, mass, cg)
    gear, wheels = ground(mass, cg)
    axes = ("aileron", "elevator", "rudder")
    # Re-gear the ailerons at the same shaft stroke. The tail keeps its donor stops.
    throws = dict(aileron=q(35., "deg", source=EST + ", BG-04 revised linkage, 46 deg shaft stroke, "
                            "see docs/research/big-gasser/2026-12-27-3d-controls.md"),
                  elevator=q(35., "deg", source=GEO + ", audited linkage limit"),
                  rudder=q(35., "deg", source=GEO + ", audited linkage limit"))
    rates = {k: q(low/throws[k]["value"], "1", source=EST + ", BG-04 precision travel")
             for k, low in zip(axes, (20., 11., 20.))}
    rates.update({k+"_expo": q(e, "1", source=EST + ", BG-04 precision curve") for k, e in zip(axes, (.20, .20, .55))})
    # Match neutral slope d(delta)/dx = travel * (1 - expo) when selecting full roll travel.
    sport = dict(aileron_expo=q(1. - rates["aileron"]["value"] * (1. - rates["aileron_expo"]["value"]),
                               "1", "derived", EST + ", BG-04 Sport matches Normal centre slope"))
    controls = dict(surface_ids=donor["controls"]["surface_ids"], rates=dict(normal=rates, sport=sport),
                    max_throw=throws,
                    servo_full_throw_time=q(.100, "s", source=EST + ", BG-04 46 deg shaft travel at 0.13 s/60 deg, unloaded"))
    tank = dict(id="main_tank", fuel="gasoline_premix_40_1", liquid_inventory_id="fuel_flight",
                shell_inventory_id="fuel_tank", capacity=q(CAPACITY, "l"), unusable=q(.01, "l"),
                pickup="felt_clunk", feed="pumped_diaphragm")
    probes = [[v*SCALE for v in p] for p in donor["crash_hull"]["value"]]
    ids, components = donor["crash_hull_ids"], donor["crash_hull_components"]
    probes[ids.index("probe_propeller_bottom")] = [HUB[0], 0., -DIAMETER/2]
    for sign, side in ((-1, "left"), (1, "right")):
        r = DIAMETER/math.sqrt(8)
        probes.append([HUB[0], sign*r, -r])
        ids.append("probe_propeller_" + side)
        components.append("propeller")
    data = dict(format="openrc-aircraft v2", physical_identity_version=1, id=ID,
                description="EXPERIMENTAL Big Gasser 123. Fictional 104-inch aerobat, estimated mass, power and control response.",
                convention_id="openrc-le-frd-v1",
                frames=dict(le_frame="Root LE at thrust-line height, aft/right/up in metres",
                            body="FRD about inventory CG"),
                capabilities=dict(controls="conventional", gear="fixed_taildragger", propulsion_layout="single_tractor",
                                  energy="finite_liquid_fuel", damage="terminal_hull", flaps="not_simulated"),
                reference=ref, start=dict(level_speed=q(SPEED, "m/s")),
                balance=dict(plan_cg=q(cg, "m", "derived", EST + ", full tank first moments"),
                             firewall=q([-.175, 0., 0.], "m"), configuration="estimated-full-tank-v1",
                             cg_tolerance=q(.001, "m")),
                inventory=items, fuel_system=dict(tanks=[tank]),
                plausibility=dict(mass_range=q([11., 15.], "kg"), inertia_reference=donor["plausibility"]["inertia_reference"]),
                crash_hull=q(probes, "m", "derived", GEO + ", scaled stations and 28 inch prop disk"),
                crash_hull_ids=ids, crash_hull_components=components, controls=controls, aero=aero,
                propulsion=propulsion(cg, aero["surfaces"]), landing_gear=gear)
    validate_physical_identity(data)
    return data, wheels


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    aircraft, registry = build()
    for path, obj, eol in ((DATA / "aircraft/big_gasser_123.json", aircraft, "\r\n"),
                           (DATA / "ground/big_gasser_123/wheel_profiles.json", registry, "\n")):
        blob = (json.dumps(obj, indent=2, ensure_ascii=False, allow_nan=False)+"\n").replace("\n", eol).encode()
        if args.check:
            if not path.exists() or path.read_bytes() != blob:
                raise SystemExit("stale: " + str(path))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(blob)
        print(hashlib.sha256(blob).hexdigest(), path)
