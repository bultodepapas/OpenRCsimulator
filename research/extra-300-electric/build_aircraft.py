#!/usr/bin/env python3
"""Generate the Extra 300 EP's ideal-bus and finite-pack physical candidates.

The inputs below transcribe the owner's EXTRA 300 Electric delivery, especially
Auditoria_Extra300.md and Extra300_scripts.zip/{ex_shape,ex_lib,ex_build,
ex_audit,ex_helice}.py. The delivery is a CAD/audit estimate, not a weighed or
flight-tested aircraft. The aerodynamic, mass distribution, motor, gear and
pack approximations below are explicitly provisional. Run --check to compare
the generated files byte for byte. --draft-dir writes both outside app.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "research/aero"))
sys.path.insert(0, str(ROOT / "research/aircraft-standardization"))
from aileron_effectiveness import derive_effectiveness
from rate_moments import rate_moments_at_arp
from roll_damping import refer_to_wing, surface_roll_damping
from antisymmetric_loading import antisymmetric_factor
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates
from physical_identity import validate_physical_identity
import stopped_propeller

SCRIPT = "research/extra-300-electric/build_aircraft.py"
DELIVERY = "EXTRA 300 Electric/Auditoria_Extra300.md and Extra300_scripts.zip"
SOURCE = DELIVERY + ": modeled Roger Hardie 1030 mm Extra 300 EP, not a physical measurement"
EST = SCRIPT + ": unmeasured estimate based on " + SOURCE
DONOR = ROOT / "app/data/aircraft/gp_extra_300s_60.json"
POWER = ROOT / "app/data/creator/power-electric-3s-1250kv-9x6-estimated-v1.json"
PACK_ID = "lipo-3s1p-2200-25c-class"
PACK = ROOT / "app/data/batteries/packs" / (PACK_ID + ".json")
IDEAL = ROOT / "app/data/aircraft/extra_300_electric.json"
FINITE = ROOT / "app/data/aircraft/battery/extra_300_electric_pack.json"

# UIUC Volume 1, APC 9x6 Thin Electric: static 6717 rpm and selected measured
# tunnel knots. The 6701-rpm run covers the low-J side and 6015-rpm run the
# high-J side; linear bridge to static and the 0.450-0.477 transition are NOT
# measured. The installed motor's expected RPM/Re may exceed these tests.
# Brandt, Deters, Ananda, Dantsker, Selig, UIUC Propeller Database, retrieved
# 2026-11-30: https://m-selig.web.engr.illinois.edu/props/volume-1/propDB-volume-1.html
PROP_ROWS = [
    (0.000, .1169, .0516), (0.095, .1129, .0527), (0.146, .1101, .0535),
    (0.192, .1063, .0538), (0.242, .1022, .0541), (0.287, .0965, .0535),
    (0.335, .0922, .0539), (0.382, .0859, .0535), (0.428, .0771, .0511),
    (0.450, .0713, .0489), (0.477, .0607, .0442), (0.529, .0497, .0390),
    (0.583, .0395, .0337), (0.636, .0303, .0289), (0.689, .0210, .0238),
    (0.745, .0105, .0173), (0.799, .0007, .0105), (0.825, -.0046, .0069),
]
PROP_SRC = ("UIUC Propeller Database Volume 1 APC 9x6 Thin Electric: "
    "https://m-selig.web.engr.illinois.edu/props/volume-1/data/apce_9x6_static_rd0987.txt "
    "(6717 rpm); https://m-selig.web.engr.illinois.edu/props/volume-1/data/apce_9x6_rd0993_6701.txt "
    "(6701 rpm, J 0.095-0.450); https://m-selig.web.engr.illinois.edu/props/volume-1/data/"
    "apce_9x6_rd0992_6015.txt (6015 rpm, J 0.477-0.825). Selected knots, "
    "unmeasured interpolation to static and between runs; outside this J range saturated; "
    "RPM/Reynolds scaling to this installation not measured.")
ROLL_NOTE = {
    "Clp": "; FWU-38: kappa-Weissinger wing and stabiliser roll damping (research/aero/roll_damping.py), wing strip drag and fin at the CG, transferred to ARP; FWU-48: body axes, research/aero/wing_axes.py",
    "Clr": "; FWU-39: CL_ref/4 and fin at the CG, transferred to ARP; FWU-48: body axes, research/aero/wing_axes.py",
    "Cnp": "; FWU-48: tilted lift and induced drag of the wing in body axes (research/aero/wing_axes.py) and fin at the CG, transferred to ARP",
    "Cnda_right": "; FWU-48: induced drag K CL_ref Clda, K from the lattice, in body axes (research/aero/wing_axes.py)",
    "Cnda_left": "; FWU-48: induced drag K CL_ref Clda, K from the lattice, in body axes (research/aero/wing_axes.py)",
    "Clda_right": "; FWU-38 step 3: strip integral x the antisymmetric lattice factor (research/aero/antisymmetric_loading.py)",
    "Clda_left": "; FWU-38 step 3: strip integral x the antisymmetric lattice factor (research/aero/antisymmetric_loading.py)"}
# FWU-31/32/33/34 (docs/research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md): ground effect, Normal rates,
# split elevator camber, propeller normal force and P-factor, tail wake. A scratch driver may build a subset to
# qualify one mechanism at a time; the installed files carry MECHANISMS with SWIRL.
RECORD = "docs/research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md"
MECHANISMS = ("GE", "RT", "CAM", "NF", "WAKE", "OFF")
SWIRL = 0.6
# "OFF": aft displacement of the separated wing force, docs/research/extra-300-electric/2026-12-25-post-stall.md.
SEPARATED_FORCE_RECORD = "docs/research/extra-300-electric/2026-12-25-post-stall.md"
SEPARATED_FORCE_OFFSET = 0.25
GE_FIT = Path(__file__).with_name("vlm_ground_effect.json")
# APC's own 9x6E station/chord table (PE0-FILES_WEB-202306.zipx member 9x6E-PERF.PE0, v2022-0915; archive URL, date
# and sha256 in docs/research/extra-300-realism/EX-14/propeller-sources.json). The ignored local extract is checked
# when present.
APC_PE0 = ROOT / "references/rc-propellers-12x6/pe0-extract/9x6E-PERF.PE0"
APC_PE0_SHA256 = "9d675139ccb65bd27e5dfe64f0c9b607a5fbf66826677959c14be9c071422ea4"
APC_9X6E_BLADE = [  # [station in, chord in] root -> tip, airfoil summary table
    [1.0, .8667], [1.05, .8902], [1.1, .9105], [1.15, .9278], [1.2, .9435], [1.25, .9577], [1.3, .9706],
    [1.3551, .9833], [1.4492, 1.0014], [1.5483, 1.0157], [1.6475, 1.0254], [1.7467, 1.0306], [1.8458, 1.0317],
    [1.945, 1.0289], [2.0442, 1.0223], [2.1433, 1.0123], [2.2425, .9991], [2.3417, .9829], [2.4408, .9639],
    [2.54, .9424], [2.6392, .9185], [2.7383, .8927], [2.8375, .8649], [2.9367, .8356], [3.0358, .805], [3.135, .7732],
    [3.2342, .7405], [3.3333, .7072], [3.4325, .6734], [3.5317, .6395], [3.6308, .6056], [3.73, .572], [3.8292, .5388],
    [3.9283, .5065], [4.0275, .4751], [4.1267, .4449], [4.2258, .4162], [4.3235, .3712], [4.4105, .285], [4.5, .0088]]


def q(value, unit, kind="estimated", source=EST):
    return {"value": value, "unit": unit, "kind": kind, "source": source}


# Source plan X grows toward the nose, s grows left, and Z grows up (mm).
# ex_shape LEw(0) = 727.82472. The wing chord plane is Z = -35.9;
# the frame's height origin is the source thrust axis, Z = -1.75.
LE0 = 727.82472


def le(x, s=0.0, z=-35.9):
    return [(LE0 - x) / 1000.0, -s / 1000.0, (z + 1.75) / 1000.0]


# Coarse plan polygons (mm): one stabilizer/elevator half (X, s from the centreline) and the fin and rudder (X, Z).
STAB = [(211,0),(185,212),(88,212),(68,49.5),(116,5.3),(136.5,0)]
FIN = [(136.5,28),(136.5,136.5),(178,136.5),(214.4,56),(219,49),(226,46.2),(234,44.4),(242,43.4),(242,28)]
RUDDER = [(135.5,-22.5),(40,-12.5),(77,178.5),(159,178.5),(178,137.5),(135.5,137.5)]


def polygon_area(points):
    return abs(sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1)
                   in zip(points, points[1:] + points[:1]))) / 2.0e6


def helmbold(ar):
    return 2.0 * math.pi * ar / (2.0 + math.sqrt((ar / 0.9) ** 2 + 4.0))


def flap_tau(chord_fraction):
    theta = math.acos(2.0 * chord_fraction - 1.0)
    return 0.8 * (1.0 - (theta - math.sin(theta)) / math.pi)


def item(identity, name, mass, station, size, mass_source=EST):
    return {"id": identity, "name": name,
            "mass": q(mass, "kg", "estimated", mass_source),
            "position": q(le(*station), "m", "estimated", EST + "; component centroid"),
            "size": q(size, "m", "estimated", EST + "; aligned inertia envelope")}


def apc_blade_rows():
    rows, start = [], False
    for line in APC_PE0.read_text(encoding="latin-1").splitlines():
        if "STATION" in line and "CHORD" in line:
            start = True
            continue
        if not start:
            continue
        try:
            values = [float(x) for x in line.split()]
        except ValueError:
            values = []
        if len(values) < 9:
            if rows:
                break
            continue
        rows.append(values[:2])
    return rows


def propeller_tables():
    """FWU-34: McCormick blade-element normal force and P-factor per radian of disc angle of attack (Selig, AIAA
    2010-7938; the Extra 300S, P-51, X8 and Stik-family form) from this propeller's own UIUC Ct(J) and APC's 9x6E
    blade: sigma = blade area / disc area, section slope 0.9*2pi and mean Cd 0.02 estimated as the P-51 and X8."""
    if APC_PE0.exists():
        if hashlib.sha256(APC_PE0.read_bytes()).hexdigest() != APC_PE0_SHA256:
            raise SystemExit("FWU-34: local APC 9x6E PE0 copy differs from the pinned bytes")
        if apc_blade_rows() != APC_9X6E_BLADE:
            raise SystemExit("FWU-34: carried APC 9x6E blade rows differ from the local PE0 copy")
    radius = APC_9X6E_BLADE[-1][0]
    blade = sum(.5*(a[1]+b[1])*(b[0]-a[0]) for a, b in zip(APC_9X6E_BLADE, APC_9X6E_BLADE[1:]))
    sigma = 2*blade/(math.pi*radius*radius)
    a_bl, cd_bl = .9*2*math.pi, .02
    nf, pm = [[0.0, 0.0]], [[0.0, 0.0]]
    for k in range(1, 17):  # J 0.05-0.80, inside the measured Ct table
        j = .05*k
        ct = next(c0+(c1-c0)*(j-j0)/(j1-j0) for (j0, c0, _), (j1, c1, _) in zip(PROP_ROWS, PROP_ROWS[1:]) if j0 <= j <= j1)
        lg = math.log(1+(math.pi/j)**2)
        clb = 3*j/(2*math.pi)*(16*ct/(sigma*math.pi**2*j)+cd_bl)
        cn = sigma*math.pi*j**2/16*(clb+a_bl*j/(2*math.pi)*lg+math.pi/j*cd_bl)
        cm = sigma*math.pi*j**2/32*(2*math.pi/(3*j)*clb+a_bl/2*(1-(j/math.pi)**2*lg)-math.pi/j*cd_bl)
        nf.append([round(j, 2), round(max(cn, 0.0), 6)])
        pm.append([round(j, 2), round(max(cm, 0.0), 6)])
    return nf, pm, sigma


def linear_chords(polygons, span):
    """Linear chord [root, tip] (m) with plan polygons' own area and spanwise centroid; points (chordwise, spanwise
    distance from the root) in mm, as research/glow-engines/stik_witness.py fits the Stik's footprints."""
    area = moment = 0.0
    for points in polygons:
        edges = list(zip(points, points[1:]+points[:1]))
        signed = sum(x0*y1-x1*y0 for (x0, y0), (x1, y1) in edges)/2
        area += abs(signed)
        moment += abs(signed)*sum((y0+y1)*(x0*y1-x1*y0) for (x0, y0), (x1, y1) in edges)/(6*signed)
    centroid = moment/area
    k = 2*area/span
    c0 = 2*k-6*area*centroid/span**2
    return [c0/1000, (k-c0)/1000], area/1e6, centroid/1000


def rates_from_donor(donor, coeff, throws, cg, arp, c, b):
    """FWU-32: Normal travel fractions with the same linear response as the donor's manual low rate: steady roll
    helix 2 Clda da/|Clp|, static angle of attack Cmde de/Cma and sideslip Cndr dr/Cnb, moments about each CG."""
    dc = {k: v["value"] for k, v in donor["aero"]["coefficients"].items()}
    dref = donor["reference"]
    inv = donor["inventory"]
    dmass = sum(x["mass"]["value"] for x in inv)
    dcg = [sum(x["mass"]["value"]*x["position"]["value"][i] for x in inv)/dmass for i in range(3)]

    def response(k, thr, cgx, arpx, chord, span):
        dx = cgx-arpx
        return (2*abs(k["Clda_right"])*thr["aileron"]/abs(k["Clp"]),
                abs(k["Cmde"]+k["CLde"]*dx/chord)*thr["elevator"]/abs(k["Cma"]+k["CLa"]*dx/chord),
                abs(k["Cndr"]+k["CYdr"]*dx/span)*thr["rudder"]/(k["Cnb"]+k["CYb"]*dx/span))
    rad = lambda node: {k: math.radians(v["value"]) for k, v in node.items()}
    normal = donor["controls"]["rates"]["normal"]
    full = response(dc, rad(donor["controls"]["max_throw"]), dcg[0], dref["aero_reference_point"]["value"][0],
                    dref["mean_chord"]["value"], dref["wing_span"]["value"])
    target = [f*normal[axis]["value"] for f, axis in zip(full, ("aileron", "elevator", "rudder"))]
    own = response(coeff, rad(throws), cg[0], arp[0], c, b)
    return [t/o for t, o in zip(target, own)], target


def build(mechanisms=MECHANISMS, swirl=SWIRL):
    donor = json.loads(DONOR.read_text(encoding="utf-8"))
    power = json.loads(POWER.read_text(encoding="utf-8"))
    pack_bytes = PACK.read_bytes()
    pack = json.loads(pack_bytes)
    d = copy.deepcopy(donor)
    d["id"] = "extra-300-electric"
    d["description"] = ("EXPERIMENTAL Roger Hardie Extra 300 EP: owner's modeled 1.029 m aircraft, "
        "estimated inventory and 2830-class motor, UIUC APC 9x6E propeller map. "
        "3S nominal ideal bus; not weighed or flight validated.")
    d["frames"] = {"le_frame": "LE0 at plan X=727.82472 mm on thrust line Z=-1.75 mm: "
        "[(727.82472-X)/1000,-s/1000,(Z+1.75)/1000], aft/right/up; "
        "Blender [0,-0.05982472,0] m; source glTF [0,0,+0.05982472] m",
        "body": "FRD about inventory CG; wing chord is z=-0.03415 m below thrust line"}
    d["capabilities"] = {"controls": "conventional", "gear": "fixed_taildragger",
                         "propulsion_layout": "single_tractor", "energy": "fixed_voltage",
                         "damage": "terminal_hull", "flaps": "not_simulated"}
    d.pop("fuel_system", None)

    # ex_shape.py linear plan-view edges extrapolated across the centreline;
    # the 0.204 m² audit is skin area/2 plus a carry-through approximation,
    # not the integral below. These disagree ~7%; neither is a flight measure.
    b = 1.029
    cr = (727.82472 - (495.0 - 0.2 * 46.7)) / 1000.0
    ct = ((726.6 - 0.0216 * (514.5 - 56.7)) -
          (495.0 + 0.2 * (514.5 - 46.7))) / 1000.0
    S = b * (cr + ct) / 2.0
    c = S / b
    mac = 0.191
    arp = le(722.8 - 0.25 * 191.0)
    refsrc = SOURCE + "; ex_shape.py linear LE/TE integral, not the audit's 0.204 m2 skin-area approximation"
    d["reference"] = {"wing_area": q(S, "m2", "derived", refsrc),
        "wing_span": q(b, "m", "derived", SOURCE + "; audit modeled span 1029 mm"),
        "mean_chord": q(c, "m", "derived", refsrc + "; S/span, not MAC"),
        "root_chord": q(cr, "m", "derived", refsrc), "tip_chord": q(ct, "m", "derived", refsrc),
        "aero_reference_point": q(arp, "m", "estimated", SOURCE + "; 25% of 191 mm MAC at X=722.8 mm; body correction omitted"),
        "planform": "tapered"}

    # Individual component masses and centroids are rough partitions, except the
    # named audit figures. The fuselage is the *aggregate remainder* of the
    # 812 g audit, positioned to reproduce its rounded 35.4% MAC. It includes
    # covering, glue, cockpit, cabling and unmodeled pieces, not ballast. The
    # delivery's 180 g battery is replaced by the selected 170.156 g class pack.
    audit = SOURCE + "; ex_audit.py estimated component masses, not a scale reading"
    rows = [
        item("item_wing_main", "wing and ailerons", .150, (635, 0, -35.9), [.20, b, .028]),
        item("item_horizontal_tail", "stabilizer and elevator", .025, (135, 0, 25.9), [.143, .424, .005]),
        item("item_vertical_tail", "fin and rudder", .020, (140, 0, 90), [.20, .005, .20]),
        item("item_motor_main", "2830 class outrunner", .058, (845, 0, -1.75), [.030, .028, .028], audit),
        item("item_propeller_main", "APC 9x6E propeller", .01786, (878, 0, -1.75), [.0099, .2286, .020], audit),
        item("item_spinner_main", "spinner and propeller adapter", .0132, (886, 0, -1.75), [.035, .0386, .0386], audit),
        item("item_esc_main", "30 A ESC", .028, (819, 0, -31.5), [.042, .020, .009], audit),
        item("item_receiver_main", "receiver", .008, (626, -14, -16), [.028, .020, .008], audit),
        item("item_servos_main", "five servos and control equipment", .037, (603, 0, -22), [.15, .40, .025], audit),
        item("item_gear_main", "main gear and wheels", .044, (725.4, 0, -105), [.065, .1966, .13], audit),
        item("item_gear_tail", "tail wheel", .003, (101, 0, -53.9), [.02, .01, .02], audit),
    ]
    # Average CG in the source is reported only as 35.4% of a 191 mm MAC.
    # For Z use the earlier 100 kg/m3 audit's -18.3 mm as an explicit proxy;
    # the v14 delivered CG height is not reported in the accompanying audit.
    audit_pack = item("item_battery_main", "3S 2200 mAh LiPo", .180, (731, 0, -7.95), [.106, .035, .0239], audit)
    fixed = rows + [audit_pack]
    remainder = .812 - sum(x["mass"]["value"] for x in fixed)
    target = le(722.8 - .354 * 191.0, 0, -18.3)
    rem_pos = [(target[i] * .812 - sum(x["mass"]["value"] * x["position"]["value"][i] for x in fixed)) / remainder for i in range(3)]
    fus = item("item_fuselage_main", "fuselage, covering, glue, pilot and remaining hardware", remainder,
               (LE0 - rem_pos[0]*1000, -rem_pos[1]*1000, rem_pos[2]*1000 - 1.75), [.68, .12, .14],
               audit + "; residual 812 g audit after named partitions; not ballast")
    fus["position"]["source"] += "; aggregate centroid closes rounded audit x and earlier audit z proxy"
    rows.insert(1, fus)
    battery = copy.deepcopy(audit_pack)
    battery["mass"] = copy.deepcopy(pack["mass_kg"])
    battery["size"] = copy.deepcopy(pack["dimensions_m"])
    battery["name"] = pack["display_name"]
    battery["energy_source"] = "lipo"
    battery["position"]["source"] += "; delivered 180 g 106 mm pack replaced by 123.6 mm class pack; bay fit unverified"
    rows.append(battery)
    mass = sum(x["mass"]["value"] for x in rows)
    cg = [sum(x["mass"]["value"] * x["position"]["value"][i] for x in rows) / mass for i in range(3)]
    d["inventory"] = rows
    d["balance"] = {"plan_cg": q(cg, "m", "derived", EST + "; inventory CG after substituting the class pack; rounded delivered audit x and earlier z proxy"),
        "firewall": q(le(861.5, 0, -1.75), "m", "derived", SOURCE + "; motor plate"),
        "configuration": "estimated-delivery-and-class-pack-v1", "cg_tolerance": q(.001, "m")}
    d["plausibility"] = {"mass_range": q([.70, .95], "kg", "estimated", SOURCE + "; 750 g drawing and 812 g modeled build; deliberately broad range"),
        # AircraftData scales this 1.959 kg, 1.27 m reference by mass and span.
        # The simulated Extra inertia itself comes from the component inventory.
        "inertia_reference": copy.deepcopy(donor["plausibility"]["inertia_reference"])}
    d["start"] = {"level_speed": q(14.0, "m/s", "estimated", EST + "; initial trim speed, not tested flight data")}

    ctrl = d["controls"]
    ctrl["max_throw"] = {k:q(v, "deg", "derived", SOURCE + "; v11 linkage audit after elevator relief: ±30 aileron, ±35 elevator/rudder; no flight acceptance")
                         for k,v in (("aileron",30.0),("elevator",35.0),("rudder",35.0))}
    ctrl["servo_full_throw_time"] = q(.14, "s", "estimated", EST + "; assumed installed neutral-to-stop servo time")
    if "RT" not in mechanisms:  # FWU-32 replaces the donor's rates in place below
        ctrl.pop("rates", None)

    # Aerodynamics use the EX-05 geometry methods with only the source's
    # linear wing and a coarse tail polygon. They are not identified polars.
    Sh = polygon_area(STAB) * 2
    Sv = polygon_area(FIN) + polygon_area(RUDDER)
    hpos = le(172,0,25.9)
    vpos = le(142,0,85)
    ar = b*b/S
    aw = helmbold(ar)
    downwash = 2*aw/(math.pi*ar)
    ah = helmbold(.424*.424/Sh)
    slope_h = ah*.9*(1-downwash)
    cf_e = .45
    ce_h = flap_tau(cf_e)/(1-downwash)
    av = helmbold(1.55*.201*.201/Sv)*.85
    ce_v = flap_tau(.55)/.85
    CL_a = aw + slope_h*Sh/S
    arm_h, arm_v = hpos[0]-arp[0], vpos[0]-arp[0]
    CLde = slope_h*Sh/S*ce_h
    y1,y2 = .1155,b/2
    samples = [y1+(y2-y1)*(i+.5)/400 for i in range(400)]
    chords = [cr+(ct-cr)*y/(b/2) for y in samples]
    int_c = sum(chords)*(y2-y1)/400
    int_cy = sum(ch*y for ch,y in zip(chords,samples))*(y2-y1)/400
    tau_a = flap_tau(.0372*(y2-y1)/int_c)
    # FWU-38 step 3: opposite incidence on the two halves induces more downwash than the symmetric loading behind
    # aw, so the strip integral carries the same lattice's factor as Clp, for the aileron's own incidence shape.
    f_aileron = antisymmetric_factor(b, [(0.0, cr), (b/2, ct)], lambda y: float(y1 <= y <= y2), kappa=.9)
    Clda = -f_aileron*aw*tau_a*int_cy/(S*b)
    CLda = aw*tau_a*int_c/S
    clref = mass*9.80665/(.5*1.225*14.0**2*S)
    a = d["aero"]
    a["source"] = EST + "; Helmbold, flap and tail-volume approximations, not flight identified"
    for key in ("ground_effect", "wing_polar", "reference_coefficients"):
        a.pop(key, None)
    a["reference_coefficients"] = {"CLadot": q(2*ah*.9*Sh/S*arm_h/c*downwash,
        "1/rad", "derived", EST + "; tail slope, arm and downwash estimate")}
    a["envelope"]["CL_max"] = q(1.05,"1")
    a["envelope"]["CL_min"] = q(-1.05,"1")
    a["envelope"]["CD90"] = q(1.11+.018*ar,"1","derived",EST + "; Viterna aspect-ratio estimate")
    surf = a["surfaces"]
    # A donor body_crossflow_position (FWU-25; the Extra's waits for FWU-41) would be the donor's own side-area centroid;
    # this airplane authors its own. Its horizontal tail, with the donor's FWU-33 elevator_camber_fraction, is replaced below.
    for key in ("wing_separated_force_offset", "body_crossflow_position"):
        surf.pop(key, None)
    surf["horizontal"] = {"area":q(Sh,"m2","derived",SOURCE + "; coarse stab/elevator plan polygon"),
        "position":q(hpos,"m"),"lift_slope":q(slope_h,"1/rad","derived",EST + "; Helmbold times 0.9 and downwash"),
        "control_effectiveness":q(ce_h,"1","derived",EST + "; estimated 45% elevator chord and flap effectiveness"),
        "incidence":q(0.0,"rad"),"downwash_gradient":q(downwash,"1","derived",EST + "; 2 a_w/(pi AR)")}
    if "CAM" in mechanisms:
        surf["horizontal"]["elevator_camber_fraction"] = q(.5, "1", "estimated", "FWU-33 (" + SCRIPT + "; " + RECORD +
            "): the first tenth with positive small-signal elevator authority past the tail stall in the BG-05d isolated "
            "tail normal-force scan of this tail (research/fixed-wing-unification/tail_camber_scan.gd, 35 deg: +0.107/rad "
            "at 0.5, -0.258 at 0.4); no measured tail polar")
    surf["vertical"] = {"area":q(Sv,"m2","derived",SOURCE + "; simplified fin/rudder polygons"),
        "position":q(vpos,"m"), "lift_slope":q(av,"1/rad","derived",EST + "; end-plated Helmbold and assumed sidewash"),
        "control_effectiveness":q(ce_v,"1","derived",EST + "; assumed rudder fraction"), "incidence":q(0.0,"rad")}
    surf["wing_aileron_effectiveness"] = q(derive_effectiveness(S,b,CL_a,slope_h*Sh/S,Clda,(cr,ct)),"1","derived",EST + "; six-strip induced-map calibration (FWU-38 step 2 antisymmetric map) to strip-theory roll derivative")
    surf["body_cy_beta"] = q(-2*1.3*.8*.12*.14/S,"1/rad","derived",EST + "; assumed body cross-section, DATCOM")
    surf["body_crossflow_area"] = q(.65*1.4*.68*.11,"m2","derived",EST + "; assumed body side area, crossflow coefficient")
    surf["wing_body_cl_beta"] = q(-.034*clref,"1/rad","derived",EST + "; borrowed wing dihedral-effect estimate")
    for key in ("attached_limit","tail_local_limit","tail_stall_end","tail_CD0","tail_k","tail_CD90"):
        surf[key]["kind"] = "borrowed"
        surf[key]["source"] = "Borrowed generic Extra 300S .60 local-model setting; no Extra EP measurement"
    if "OFF" in mechanisms:
        surf["wing_separated_force_offset"] = q(SEPARATED_FORCE_OFFSET, "1", "estimated", "Aft displacement of the separated wing "
            "force in strip chords at 90 deg (" + SEPARATED_FORCE_RECORD + "): quarter chord to the mid chord of a plate across the flow. "
            "The law gives 0.083 chord at 30 deg; the tapered aspect-ratio-4 flat-plate wing of Ananda, Sukumar and Selig (2015, Fig. "
            "7b, Re 0.8-1.2e5) measures 0.088. Not an Extra EP measurement")
    cy_v = -av*Sv/S
    cy_dr = -cy_v*ce_v
    delta_z = vpos[2]-arp[2]
    clq = 2*ah*.9*Sh/S*(hpos[0]-cg[0])/c
    cyr = -2*cy_v*(vpos[0]-cg[0])/b
    cmq, cnr = rate_moments_at_arp(
        cmq_cg=-2*ah*.9*Sh/S*((hpos[0]-cg[0])/c)**2,
        cnr_cg=2*cy_v*((vpos[0]-cg[0])/b)**2-.03, clq=clq, cyr=cyr,
        cg_aft_of_arp=cg[0]-arp[0], chord=c, span=b)
    # FWU-38/39: the wing and stabiliser roll damping come from the kappa-Weissinger lattice of
    # research/aero/roll_damping.py on their own lift slopes (the wing strip form overstated it by 45 %), plus the
    # wing strip drag. The fin's rate side force uses CG arms (CYp, CYr); its moments are formed about the CG and
    # transferred once to the ARP, from which app/physics/aero.gd moves the whole wrench back to the CG.
    lam = ct/cr
    stab_chords = [(s/1000, (211-26*s/212-te)/1000) for s, te in ((0,136.5),(5.3,116),(49.5,68),(212,88))]
    clp_wing = surface_roll_damping(aw, b, S, lam, kappa=.9)
    clp_tail = refer_to_wing(surface_roll_damping(ah, .424, None, None, kappa=.9, chords=stab_chords),
        surface_area=Sh, surface_span=.424, wing_area=S, wing_span=b, dynamic_pressure_ratio=.9)
    clp_drag = -(.045+clref**2/(math.pi*.78*ar))*(1+3*lam)/(12*(1+lam))
    lv, zv = vpos[0]-cg[0], vpos[2]-cg[2]
    cyp = 2*cy_v*zv/b
    dx, dz = cg[0]-arp[0], cg[2]-arp[2]  # body FRD vector from the CG to the ARP
    # FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fin already does.
    angle = level_angle(clref, 0.0, CL_a)
    factors = induced_yaw(b, [(0.0, cr), (b/2, ct)], lambda y: float(y1 <= y <= y2), kappa=.9)
    wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(angle, clref, factors, clp=clp_wing+clp_tail+clp_drag, cnr=-.045/4)
    clda_body, cnda_body = aileron_moments(angle, clref, factors, clda=Clda)
    cnr += wing_cnr+.045/4  # the lumped -0.03 above holds the wing's share in stability axes
    fin_pr = -2*cy_v*lv*zv/b**2  # fin roll moment per yaw rate, and yaw moment per roll rate, about the CG
    clp = wing_clp+2*cy_v*(zv/b)**2+dz*cyp/b
    clr = wing_clr+fin_pr+dz*cyr/b
    cnp = wing_cnp+fin_pr-dx*cyp/b
    coeff = {
        "CL0":0.0, "CLa":CL_a, "CLq":clq,
        "CLde":CLde,"CLda_each":CLda,"CD0":.045,"CL_minD":0.0,
        "k_induced":1/(math.pi*.78*ar),"CYb":cy_v+surf["body_cy_beta"]["value"],
        "CYp":2*cy_v*(vpos[2]-cg[2])/b,"CYr":cyr,
        "CYdr":cy_dr,"Clb":cy_v*delta_z/b+surf["wing_body_cl_beta"]["value"],
        "Clp":clp,"Clr":clr,
        "Clda_right":clda_body,"Clda_left":-clda_body,"Cldr":cy_dr*delta_z/b,
        "Cm0":0.0,"Cma":-slope_h*Sh/S*arm_h/c,
        "Cmq":cmq,
        "Cmde":-CLde*arm_h/c,"Cmda_each":-CLda*.12,
        "Cnb":-cy_v*arm_v/b,"Cnp":cnp,"Cnr":cnr,
        "Cnda_right":cnda_body,"Cnda_left":-cnda_body,
        "Cndr":-cy_dr*arm_v/b}
    for key,value in coeff.items():
        a["coefficients"][key] = q(value, a["coefficients"][key]["unit"], "derived" if key not in ("CD0","CL_minD") else "estimated", EST + "; simple wing/tail estimate")
        if key in ("Cmq", "Cnr"):
            a["coefficients"][key]["source"] += "; CG damping transferred to ARP by research/aero/rate_moments.py"
        if key in ROLL_NOTE:
            a["coefficients"][key]["source"] += ROLL_NOTE[key]
    for key in ("CDda_each","CDdr","CDde"):
        a["coefficients"][key]["kind"] = "borrowed"
        a["coefficients"][key]["source"] = "Borrowed generic UltraStick control-drag coefficient; no Extra EP measurement"
    if "GE" in mechanisms:
        fit = json.loads(GE_FIT.read_text(encoding="utf-8"))
        a["ground_effect"] = {f"{term}_{key}": q(fit[term][key], "1", "derived",
            "FWU-31 (" + RECORD + "): research/extra-300-electric/fit_ground_effect.py, image Weissinger VLM of this wing and "
            "stabilizer at 4 deg (research/p51/p51-20/ground_effect_vlm.py), x = ARP height/span 0.06-1.5; "
            + ("induced drag at equal lift" if term == "induced" else "tail downwash per unit wing lift")
            + "; equal to the Big Gasser's fit of the same planform scaled 2.567 (the lattice is scale-free); no fuselage")
            for term in ("induced", "downwash") for key in ("coefficient", "exponent")}
    if "RT" in mechanisms:
        fractions, target = rates_from_donor(donor, {k: v["value"] for k, v in a["coefficients"].items()},
                                             ctrl["max_throw"], cg, arp, c, b)
        how = ("FWU-32 (" + SCRIPT + "; " + RECORD + "): no manual for this airframe; the Great Planes Extra 300S .60 "
               "manual EXT6P03 p43 low rate of app/data/aircraft/gp_extra_300s_60.json carried through this airplane's own "
               "linear oracle at equal %s; a derived estimate, not a builder's setting")
        ctrl["rates"] = {"normal": {axis: q(f, "1", "derived", how % what) for axis, f, what in zip(
            ("aileron", "elevator", "rudder"), fractions,
            ("steady roll helix pb/2V = 2 Clda da/|Clp| (%.4f)" % target[0],
             "static angle of attack Cmde de/Cma about the CG (%.2f deg)" % math.degrees(target[1]),
             "steady sideslip Cndr dr/Cnb about the CG (%.2f deg)" % math.degrees(target[2])))}}
        ctrl["rates"]["normal"].update({axis + "_expo": q(0.0, "1", "estimated", "FWU-32: the Extra 300S manual lists no "
            "expo; 0 until a transmitter setup is documented") for axis in ("aileron", "elevator", "rudder")})

    motor = power["motor"]
    motor_source = "Borrowed X2212-10 1250 Kv II class from " + str(POWER.relative_to(ROOT)).replace('\\','/') + "; actual modeled 2830 motor Kv and resistance unknown"
    hub = le(878,0,-1.75)
    d["propulsion"] = {"id":"propulsion_main","kind":"electric_prop",
        "motor":{"kv_rpm_per_volt":q(motor["kv_rpm_per_volt"]["value"],"rpm/V","borrowed",motor_source),
                 "resistance_scope":"motor_winding_equivalent","resistance_ohm":q(motor["resistance_ohm"]["value"],"ohm","borrowed",motor_source),
                 "no_load_current_a":q(motor["no_load_current_a"]["value"],"A","borrowed",motor_source),
                 "no_load_context":{"voltage_v":q(11.1,"V","borrowed",motor_source),
                                    "rpm":q((11.1-.079*.9)*1250,"rpm","derived",motor_source + "; model implied"),
                                    "temperature_c":q(25.0,"°C")}},
        "battery":{"kind":"fixed_voltage","voltage_v":q(11.1,"V","derived",SOURCE + "; 3S nominal, fixed ideal bus")},
        "esc":{"kind":"ideal_motoring","command_mapping":"identity"},
        "propeller":{"name":"APC 9x6E (UIUC measured propeller coefficients)","diameter":q(.2286,"m","derived",SOURCE + "; 9 in propeller"),
                     "ct_table":q([[r[0],r[1]] for r in PROP_ROWS],"1","borrowed",PROP_SRC),
                     "cp_table":q([[r[0],r[2]] for r in PROP_ROWS],"1","borrowed",PROP_SRC),
                     "rotating_inertia":q(.01786*.2286**2/12+.000008,"kg·m2","estimated",EST + "; slender prop rod plus assumed motor rotor"),
                     "thrust_angles":q([0.0,0.0],"deg","estimated",SOURCE + "; modeled axis, no down/right thrust established"),
                     "thrust_line_offset":q([hub[i]-cg[i] for i in range(3)],"m","derived",SOURCE + "; prop hub X=878, Z=-1.75; minus inventory CG")}}
    prop = d["propulsion"]["propeller"]
    prop["stopped_drag"] = stopped_propeller.stopped_drag(
        stopped_propeller.solidity(APC_9X6E_BLADE, 2), stopped_propeller.blade_angle(9.0, 6.0))
    if "NF" in mechanisms:
        nf, pm, sigma = propeller_tables()
        mc = ("FWU-34 (" + SCRIPT + "; " + RECORD + "): McCormick blade-element %s per rad of disc angle of attack (Selig, "
              "AIAA 2010-7938), x rho n2 D%d; Ct(J) of this propeller's UIUC ct_table, solidity %.5f from APC's 9x6E "
              "station/chord table (9x6E-PERF.PE0 sha256 %s), section slope 0.9*2pi and mean Cd 0.02 estimated as the "
              "P-51 and X8; not measured")
        prop["normal_force"] = q(nf, "1", "derived", mc % ("normal force", 4, sigma, APC_PE0_SHA256[:12]))
        prop["pfactor_moment"] = q(pm, "1", "derived", mc % ("P-factor yawing moment", 5, sigma, APC_PE0_SHA256[:12]))
    if "WAKE" in mechanisms:
        how = "FWU-34 (" + SCRIPT + "; " + RECORD + "): "
        h_chords, h_area, h_centroid = linear_chords([[(x, s) for x, s in STAB]], 212.0)
        v_chords, v_area, v_centroid = linear_chords([[(x, z+22.5) for x, z in FIN], [(x, z+22.5) for x, z in RUDDER]], 201.0)

        def piece(surface, area, root, direction, span, chords, footprint, centroid):
            return {"surface": surface,
                    "area": q(area, "m2", "derived", how + "the aero surface's own area, so the per-area tail law is unchanged; "
                              "plan footprint %.6f m2" % footprint),
                    "root": q(root, "m", "derived", how + "x at the aero surface position; height of the " +
                              ("stabilizer plane" if surface == "horizontal" else "rudder bottom edge")),
                    "span_dir": q(direction, "1", "derived", how + "outward from the root"),
                    "span": q(span, "m", "derived", how + "plan polygon span"),
                    "chords": q(chords, "m", "derived", how + "linear chord with the plan polygon's area and spanwise "
                                "centroid (%.4f m from the root)" % centroid)}
        pieces = [piece("vertical", Sv, [vpos[0], 0.0, le(0, 0, -22.5)[2]], [0.0, 0.0, 1.0], .201, v_chords, v_area, v_centroid)]
        pieces += [piece("horizontal", Sh/2, [hpos[0], 0.0, hpos[2]], [0.0, side, 0.0], .212, h_chords, h_area, h_centroid)
                   for side in (1.0, -1.0)]
        prop["slipstream"] = {
            "hub": q(hub, "m", "derived", how + "the propeller disc centre, prop hub X=878, Z=-1.75"),
            "wash_factor": q([0.8, 1.8], "1", "borrowed", "velocity added at the tail per disc induced velocity w (Selig, "
                             "AIAA 2010-7938, eqs. 17-19, m = V/(V + w)): 0.8 at m = 0 and 1.8 at m >= 0.75 (Fig. 5); the fleet "
                             "value (P-51, Extra 300S, Stik). No Extra EP wake measurement"),
            "swirl_factor": q(swirl, "1", "estimated", how + ("part of the propeller's angular momentum that reaches the tail: "
                              "research synthesis 0.5-0.8, the fleet value; physics/slipstream.gd warns that the torque-scaled "
                              "swirl has no measurement behind it" if swirl == .6 else "swirl left out; see the record")),
            "vertical_drift": q(1-downwash, "1", "derived", how + "1 - d(eps)/d(alpha) of aero.surfaces.horizontal."
                                "downwash_gradient: the wake drifts with the downwashed flow"),
            "propeller_sidewash": q(1.0, "1", "borrowed", "Ribner, NACA ARR L4I12a (1944) eq. 8: far-wake crossflow of a "
                                    "propeller at incidence, applied as published (1); also selects the piecewise swirl quadrature"),
            "pieces": pieces}

    main, tail = le(725.4,-98.3,-173.4), le(101,0,-63.9)
    pitch = math.atan2(tail[2]-main[2],tail[0]-main[0])
    ground_arm = lambda p: math.cos(pitch)*(cg[0]-p[0])+math.sin(pitch)*(cg[2]-p[2])
    main_arm,tail_arm = ground_arm(main),ground_arm(tail)
    share = main_arm/(main_arm-tail_arm)
    # A stiffer RC leg/tire surrogate uses four ground substeps. The lower
    # frequency surrogate allowed the propeller to reach the ground during its
    # 90.6 mm reserve-drop compression. Stiffness itself remains unmeasured.
    ktot = mass*(.36*240)**2
    def contact(identity,name,p,k,travel,steer):
        return {"id":identity,"name":name,"position":q(p,"m","derived",SOURCE + "; axle minus wheel radius"),
                "stiffness":q(k,"N/m","estimated",EST + "; stiffer RC leg/tire surrogate, .36 per 240 Hz tick split by static load share and integrated in four substeps; not measured"),
                "damping":q(2*.3*math.sqrt(k*mass/3),"N·s/m","estimated",EST + "; assumed 0.3 damping ratio"),
                "max_compression":q(travel,"m","estimated",EST + "; lumped terminal-collapse allowance from GP-06c 2.56 m/s reserve drop: 21.7 mm main and 17.6 mm tail peaks, multiplied by 1.05 and rounded up to 5 mm. Borrowed full-size certification convention, not measured RC wheel or leg travel"),
                "max_steering":q(steer,"deg","estimated",EST + "; rudder-linked tailwheel, unmeasured steering ratio")}
    km,kt = ktot*(1-share)/2,ktot*share
    d["landing_gear"] = {"description":"Modeled fixed wheels; estimated spring, tyre and steering behavior, no physical validation.",
        "contacts":[contact("contact_main_left","main_left",le(725.4,98.3,-173.4),km,.025,0.0),
                    contact("contact_main_right","main_right",main,km,.025,0.0),contact("contact_tail","tail",tail,kt,.020,-35.0)],
        "rolling_resistance":q(.04,"1"),"side_friction":q(.8,"1"),"peak_slip_angle":q(6.0,"deg"),"breakaway_factor":q(1.25,"1")}
    probes = [("probe_wing_left_tip","left_wing_tip",le(716.7115,514.5,-35.9)),
        ("probe_wing_right_tip","right_wing_tip",le(716.7115,-514.5,-35.9)),
        ("probe_spinner_tip","spinner",le(904.5,0,-1.75)),
        ("probe_tail_rudder_edge","tail_end",le(40,0,-12.5)),
        ("probe_stabilizer_left_tip","left_stab_tip",le(88,212,25.9)),
        ("probe_stabilizer_right_tip","right_stab_tip",le(88,-212,25.9)),
        ("probe_fin_top","fin_top",le(77,0,178.5)),
        ("probe_propeller_bottom","propeller",le(878,0,-116.05)),
        ("probe_belly_cowl","belly",le(798.9,0,-68.0)),
        ("probe_belly_wing","belly",le(690,0,-74.05)),
        ("probe_belly_cabin","belly",le(550,0,-61.1)),
        ("probe_belly_rear","belly",le(400,0,-47.22)),
        ("probe_belly_tail","belly",le(250,0,-33.34))]
    d["crash_hull"] = q([p[2] for p in probes],"m","derived",SOURCE + "; outer model points, wheel bottoms in landing_gear")
    d["crash_hull_ids"] = [p[0] for p in probes]
    d["crash_hull_components"] = [p[1] for p in probes]
    validate_physical_identity(d)
    finite = copy.deepcopy(d)
    finite["description"] = finite["description"].replace("3S nominal ideal bus", "3S 2200 mAh finite class pack with estimated sag and cutoff")
    finite["capabilities"]["energy"] = "pack_ecm"
    finite["propulsion"]["battery"] = {"kind":"pack_ecm", "pack":{"id":PACK_ID,"sha256":hashlib.sha256(pack_bytes).hexdigest()},
        "mount_inventory_id":"item_battery_main","initial_soc":q(1.0,"1"),"auxiliary_current_a":q(.1,"A"),
        "cooling_airflow_fraction":q(.1,"1"),"weak_cell":{"capacity_factor":q(1.0,"1"),"resistance_factor":q(1.0,"1"),"soc_offset":q(0.0,"1")}}
    lvc = EST + "; generic soft cutoff assumption, actual ESC firmware unknown"
    finite["propulsion"]["esc"]["low_voltage_cutoff"] = {"mode":"soft","cell_detection":"fixed",
        "fixed_cells":q(3,"1","derived",SOURCE + "; specified 3S"),"cutoff_per_cell_v":q(3.2,"V","estimated",lvc),
        "soft_limit":q(.5,"1","estimated",lvc),"soft_ramp_s":q(3.0,"s","estimated",lvc),
        "debounce_s":q(.5,"s","estimated",lvc),"recovery":"throttle_reset", "reset_throttle_max":q(.05,"1","estimated",lvc),
        "voltage_filter_s":q(.1,"s","estimated",lvc)}
    validate_physical_identity(finite)
    return d, finite


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--draft-dir", type=Path)
    args = parser.parse_args()
    if args.check and args.draft_dir:
        parser.error("--check and --draft-dir are mutually exclusive")
    results = build()
    paths = (IDEAL, FINITE) if args.draft_dir is None else (args.draft_dir / IDEAL.name, args.draft_dir / FINITE.name)
    for path, result in zip(paths, results):
        data = (json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False) + "\n").replace("\n", "\r\n").encode("utf-8")
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit("stale: " + str(path))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        print(hashlib.sha256(data).hexdigest(), path)


if __name__ == "__main__":
    main()
