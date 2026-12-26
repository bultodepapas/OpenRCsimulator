#!/usr/bin/env python3
"""TT-07: provenance-complete, provisional Timber configuration. Standard library only."""
import argparse
import copy
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "research/aero"))
from aileron_effectiveness import derive_effectiveness  # noqa: E402
from rate_moments import rate_moments_at_arp  # noqa: E402
from antisymmetric_loading import antisymmetric_factor  # noqa: E402
from roll_damping import refer_to_wing, strip_roll_damping_ratio, surface_roll_damping  # noqa: E402
IDENTITY_DIR = ROOT / "research/aircraft-standardization"
if str(IDENTITY_DIR) not in sys.path:
    sys.path.insert(0, str(IDENTITY_DIR))
from physical_identity import validate_physical_identity  # noqa: E402
import stopped_propeller  # noqa: E402

HERE = Path(__file__).resolve().parent
GEOMETRY = ROOT / "assets/aircraft/turbo-lumber-evolution/geometry.json"
OUTPUT = ROOT / "app/data/aircraft/turbo_lumber_evolution.json"
# BAT-13: the same airframe and inventory with the finite pack_ecm battery (catalog battery mode "pack").
# Battery-mode data lives in a subfolder: fleet sweeps of app/data/aircraft/ expect one file per aircraft id.
PACK_OUTPUT = ROOT / "app/data/aircraft/battery/turbo_lumber_evolution_4s_pack.json"
PACK_ID = "lipo-4s1p-3200-30c-class"
PACK_FILE = ROOT / "app/data/batteries/packs" / (PACK_ID + ".json")
PACK_SOURCE = "research/timber/tt07/derive_physics.py BAT-13 pack variant"
SOURCE = "research/timber/tt07/derive_physics.py"
BELLY_PROBE_IDS_BY_STATION = {
    -0.22: "probe_belly_nose",
    -0.10: "probe_belly_forward_fuselage",
    0.02: "probe_belly_wing_front",
    0.14: "probe_belly_wing_center",
    0.26: "probe_belly_wing_aft",
    0.38: "probe_belly_cabin_aft",
    0.50: "probe_belly_tail_forward",
    0.62: "probe_belly_tail_center",
    0.74: "probe_belly_tail_end",
}

# FWU-34/FWU-33 mechanisms. `derive(terms=..., swirl=..., camber=...)` selects them so each can be qualified alone on a scratch
# copy (docs/research/fixed-wing-unification/FWU-33-34-turbo-lumber.md); the defaults are the landed set.
ALL_TERMS = ("NF", "PF", "SS")
LANDED_TERMS = ALL_TERMS
# Swirl 0: the fleet's 0.6 turns the airplane left on a rudder-free takeoff (-15.5 deg in 3 s instead of +15.3 deg) and lets the
# propeller windmill on after a 3 s full-power climb (app/tests/test_timber_handling.gd, source-off check: 515 rpm against the
# 100 rpm bound), a physics criterion; see docs/research/fixed-wing-unification/FWU-33-34-turbo-lumber.md.
LANDED_SWIRL = 0.0
LANDED_CAMBER = 0.5
FLEET_SWIRL = 0.6
# Blade planform of the propeller whose Ct(J) this airplane flies: UIUC propeller database Vol. 1, APC Sport 11x7 (two blades)
# geometry file, r/R, c/R (the beta column is not needed). The EFL5962 11x7.3 three-blade has no published planform, so the
# borrowed table's own blade stands in (kind estimated). The local copy under references/ is ignored by git; its pinned bytes
# are checked when present.
APC_GEOM = ROOT / "references/rc-propellers-12x6/uiuc/apcsp_11x7_geom.txt"
APC_GEOM_SHA256 = "8aa96682a952698b1ef6d921166a24e1cf9052b82aa324090687f8355f1c0fb0"
APC_GEOM_URL = "https://m-selig.ae.illinois.edu/props/volume-1/data/apcsp_11x7_geom.txt"
APC_SP_11X7_BLADE = [[0.15, 0.167], [0.20, 0.166], [0.25, 0.167], [0.30, 0.164], [0.35, 0.162], [0.40, 0.161], [0.45, 0.162],
                     [0.50, 0.163], [0.55, 0.163], [0.60, 0.162], [0.65, 0.159], [0.70, 0.153], [0.75, 0.143], [0.80, 0.129],
                     [0.85, 0.110], [0.90, 0.084], [0.95, 0.051], [1.00, 0.017]]
APC_SP_11X7_BLADES = 2


def q(value, unit, kind="derived", source=""):
    return dict(value=value, unit=unit, kind=kind, source=source or SOURCE + ": estimated geometry/textbook derivation; not flight identified")


def slope(ar, kappa=0.9):
    return 2 * math.pi * kappa * ar / (2 + math.sqrt(4 + ar * ar))


def flap_tau(fraction):
    theta = math.acos(2 * fraction - 1)
    return 1 - (theta - math.sin(theta)) / math.pi


# TT-14 plain-flap tables, as read for the P-51 (research/p51/p51-05/derive_physics.py, P51-11a): Roskam, Airplane Design
# Part VI, Fig. 8.13 K' at c_f/c 0.21 and Figs. 8.31-8.33, FAST-GA digitization. Full-size sections: at this airplane's
# Reynolds number (about 1.2e5 on approach) they are an estimate.
FLAP_KPRIME = [(5, 1.000), (10, 0.999), (15, 0.979), (20, 0.868), (25, 0.728), (30, 0.662), (35, 0.620), (40, 0.588)]
FLAP_CLMAX_BASE = [(11, 0.861), (12, 0.920)]
FLAP_CLMAX_K1 = 1.007  # c_f/c 0.25, the last digitized value (this flap: 0.259)
FLAP_CLMAX_K2 = [(15, 0.457), (20, 0.571), (25, 0.672), (30, 0.759), (35, 0.821), (40, 0.873)]
# Stall shift of the flapped strips. The section value (1 - dClmax/dCl0, about 0.49) stalls them well before the outer wing
# and leaves only 0.12 of wing CLmax at full flap. 0.25 instead reproduces the wing-level estimate printed in the field's
# source at both settings in the runtime law (peaks scanned in 0.5 deg steps; app/tests/test_timber_flaps.gd holds them).
FLAP_STALL_SHIFT = 0.25


def flap_wing_clmax(g, degrees):
    """Raymer eq. 12.21 for an unswept wing: dCLmax = 0.9 dClmax S_flapped/S, dClmax = base(t/c) k1(c_f/c) k2(delta)."""
    wing = g["wing"]
    (t0, b0), (t1, b1) = FLAP_CLMAX_BASE
    base = b0+(b1-b0)*(100*wing["thickness_ratio_upper_bound"]["value"]-t0)/(t1-t0)
    k2 = next(y0+(y1-y0)*(degrees-x0)/(x1-x0) for (x0, y0), (x1, y1) in zip(FLAP_CLMAX_K2, FLAP_CLMAX_K2[1:]) if x0 <= degrees <= x1)
    flapped = 2*(wing["flap_x"][1]-wing["flap_x"][0])*wing["chord"]["value"]/wing["area"]["value"]
    return 0.9*base*FLAP_CLMAX_K1*k2*flapped


def derive_flaps(g, stall_speed):
    """TT-14: both wing flaps with the manual's half/full travel and down-elevator mix, on the shared hinged-flap law."""
    wing, control, travel = g["wing"], g["controls"]["flap"], g["controls"]["manual_mm"]["flap"]
    full = throw_degrees(travel["full"], control["r"]["value"])
    half = throw_degrees(travel["half"], control["r"]["value"])
    cf = 1 - wing["hinge_fraction"]["value"]
    tau = flap_tau(cf)
    kprime = dict(FLAP_KPRIME)
    # The runtime bounds the thin-airfoil shift as L tanh(tau delta/L); fit L to the empirical K' tau delta.
    error = lambda limit: _sequential_float_sum((limit*math.tanh(tau*d/limit)-k*tau*d)**2 for d, k in FLAP_KPRIME)
    limit = min((x/100 for x in range(600, 3000)), key=error)
    source = SOURCE+": TT-14: "
    manual = "EFL105250B manual p.14 (assets/aircraft/turbo-lumber-evolution/manual.json throws_mm): "
    return dict(
        max_angle_deg=q(full,"deg",source=source+manual+f"full flap {travel['full']} mm as 2 asin(d/(2r)) at the measured hinge radius; TT-02 assumed measurement station"),
        takeoff_angle_deg=q(half,"deg",source=source+manual+f"half flap {travel['half']} mm, converted the same way"),
        inner_span_m=q(wing["flap_x"][0],"m",source=source+"measured r2 flap inner end from the centreline (geometry.json wing.flap_x)"),
        outer_span_m=q(wing["flap_x"][1],"m",source=source+"measured r2 flap outer end from the centreline (geometry.json wing.flap_x)"),
        hinge_fraction=q(wing["hinge_fraction"]["value"],"1",source=source+"measured hinge line over the measured chord (geometry.json wing.hinge_fraction)"),
        extension_time=q(2.0,"s","estimated","TT-14: slowed flap channel, a common radio setting for this class; the manual gives no time; not measured"),
        retraction_time=q(2.0,"s","estimated","TT-14: as extension"),
        max_speed_mps=q(1.8*stall_speed,"m/s","estimated",source+"advisory only, not a simulation clamp: 1.8 times the clean 1-g stall speed; the manual gives no flap speed"),
        elevator_mix_per_flap_fraction=q(0.30,"1","manual","TT-14: "+manual+"30 % down elevator at full flap; the linear mix gives 17 % at half flap against the manual's 16 %"),
        effective_angle_limit_deg=q(limit,"deg","estimated",source+f"fit of the runtime tanh bound to Roskam Part VI Fig. 8.13 K' (c_f/c 0.21 curve, FAST-GA digitization), tau {tau:.3f}"),
        profile_drag_coefficient=q(0.9*cf**1.38,"1",source=source+"Raymer eq. 12.61 (after Hoerner), plain flap: 0.9 (c_f/c)^1.38"),
        aerodynamic_gain=q(1.0,"1",source="TT-14: full shared flap law (no sensitivity variant)"),
        stall_shift_fraction=q(FLAP_STALL_SHIFT,"1","estimated",source+f"set so the runtime wing CLmax gain follows Raymer eq. 12.21 with Roskam Part VI Figs. 8.31-8.33: +{flap_wing_clmax(g,half):.2f} at half and +{flap_wing_clmax(g,full):.2f} at full flap; full-size section data, not flight identified"))


def throw_degrees(displacement_mm, radius):
    if radius <= 0 or not 0 <= displacement_mm / 1000 <= 2 * radius:
        raise ValueError("Trailing-edge displacement outside the hinge circle")
    return math.degrees(2 * math.asin(displacement_mm / 2000 / radius))


def _sequential_float_sum(values):
    # Python 3.12 changed sum(float) to compensated accumulation. Keep the
    # generated result rounding stable with explicit left-to-right accumulation.
    total = 0.0
    for value in values:
        total += value
    return total


def tensor(items, cg):
    j = [0.0] * 6
    for it in items:
        m, p, s = it["mass"]["value"], it["position"]["value"], it["size"]["value"]
        x, y, z = -(p[0] - cg[0]), p[1] - cg[1], -(p[2] - cg[2])
        j[0] += m * (y*y + z*z + (s[1]**2 + s[2]**2)/12)
        j[1] += m * (x*x + z*z + (s[0]**2 + s[2]**2)/12)
        j[2] += m * (x*x + y*y + (s[0]**2 + s[1]**2)/12)
        j[3] -= m*x*y
        j[4] -= m*x*z
        j[5] -= m*y*z
    return j


def apc_blade_check():
    """The carried r/R, c/R rows must equal the pinned local copy of the UIUC file when it is present."""
    if not APC_GEOM.exists():
        return
    data = APC_GEOM.read_bytes()
    import hashlib
    if hashlib.sha256(data).hexdigest() != APC_GEOM_SHA256:
        raise SystemExit("FWU-34: local APC Sport 11x7 geometry differs from the pinned bytes")
    rows = [[float(x) for x in line.split()[:2]] for line in data.decode("ascii").splitlines()[1:] if line.strip()]
    if rows != APC_SP_11X7_BLADE:
        raise SystemExit("FWU-34: carried APC Sport 11x7 blade rows differ from the local copy")


def blade_solidity():
    """sigma = blades x blade area / disc area = N/pi x integral of (c/R) d(r/R), trapezoid rule over the carried rows."""
    area = _sequential_float_sum(0.5 * (a[1] + b[1]) * (b[0] - a[0]) for a, b in zip(APC_SP_11X7_BLADE, APC_SP_11X7_BLADE[1:]))
    return APC_SP_11X7_BLADES * area / math.pi


# FWU-44a: frontal blade area over disc area of the drawn EFL5962 three-blade propeller (research/aero/blade_frontal_area.py).
# A stopped propeller's drag follows blade area; the borrowed thrust map belongs to a two-blade propeller (solidity 0.076).
DRAWN_BLADE_FRONTAL = 0.1215


def table_ct(table):
    """Ct(J) of the propeller's own ct_table, linear between rows."""
    def ct(j):
        for (j0, c0), (j1, c1) in zip(table, table[1:]):
            if j0 <= j <= j1:
                return c0 + (c1 - c0) * (j - j0) / (j1 - j0)
        raise ValueError("J outside the Ct table")
    return ct


def mccormick_tables(ct_of_j, sigma, j_max, lift_slope=0.9 * 2 * math.pi, cd_blade=0.02):
    """EX-14c / X8-06 method: McCormick blade-element normal force and P-factor per radian of disc angle of attack
    (Selig, AIAA 2010-7938), x rho n2 D4 and rho n2 D5, from Ct(J), the solidity, a section slope and a mean blade cd."""
    nf, pm = [], []
    for k in range(int(round(j_max / 0.05)) + 1):
        j = 0.05 * k
        if k == 0:
            nf.append([0.0, 0.0])
            pm.append([0.0, 0.0])
            continue
        ct = ct_of_j(j)
        lg = math.log(1 + (math.pi / j) ** 2)
        clb = 3 * j / (2 * math.pi) * (16 * ct / (sigma * math.pi ** 2 * j) + cd_blade)
        cn = sigma * math.pi * j ** 2 / 16 * (clb + lift_slope * j / (2 * math.pi) * lg + math.pi / j * cd_blade)
        cm = sigma * math.pi * j ** 2 / 32 * (2 * math.pi / (3 * j) * clb + lift_slope / 2 * (1 - (j / math.pi) ** 2 * lg)
                                             - math.pi / j * cd_blade)
        nf.append([round(j, 2), round(max(cn, 0.0), 6)])
        pm.append([round(j, 2), round(max(cm, 0.0), 6)])
    return nf, pm


def derive(inputs=None, terms=None, swirl=None, camber=None):
    terms = LANDED_TERMS if terms is None else tuple(terms)
    swirl = LANDED_SWIRL if swirl is None else swirl
    camber = LANDED_CAMBER if camber is None else camber
    if not camber:
        camber = None
    i = copy.deepcopy(inputs if inputs is not None else json.loads((HERE / "inputs.json").read_text()))
    g = json.loads(GEOMETRY.read_text())
    v = lambda name: i["estimates"][name]["value"]
    eq = lambda name, unit: q(v(name), unit, "estimated", i["estimates"][name]["source"])
    gv = lambda section, name: g[section][name]["value"]
    b, s = g["manual"]["span_m"]["value"], gv("wing", "area")
    c, ar = s/b, b*b/s
    cg_x = g["manual"]["cg_aft_of_root_le_m"]["value"]
    items = []
    for it in i["inventory"]:
        p = list(it["position"])
        # A recorded discrepancy experiment moves only nose-mounted components.
        if it.get("nose_mounted"):
            p[0] += v("nose_station_offset")
        items.append(dict(id=it["id"], name=it["name"], mass=q(it["mass_kg"] * v("component_mass_scale"), "kg", "estimated", it["source"]),
                          position=q(p, "m", "estimated", it["source"] + "; D0 structural frame"),
                          size=q(it["size"], "m", "estimated", it["source"] + "; aligned box inertia envelope")))
    # CR-22b: the flight pack carries energy (crash smoke presentation only).
    for item in items:
        if item["name"] == "4S 3200 mAh battery":
            item["energy_source"] = "lipo"
    mass = g["manual"]["mass_flying_kg"]["value"]
    residue = mass - _sequential_float_sum(it["mass"]["value"] for it in items)
    if residue < 0.001:
        raise ValueError("Inventory leaves no positive balancing mass")
    xb = (mass*cg_x - _sequential_float_sum(it["mass"]["value"]*it["position"]["value"][0] for it in items))/residue
    if not -0.2835 <= xb <= 0.8331:
        raise ValueError("Virtual balancing station outside the airframe")
    items.append(dict(id="ballast_reference", name="virtual reference-build balancing mass", mass=q(residue,"kg", source=SOURCE+": residual of manual 2.190 kg minus estimated component inventory; NOT measured hardware"),
                      position=q([xb,0,0],"m",source=SOURCE+": residual moment needed for manual 60 mm CG; NOT measured ballast"),
                      size=q([0.04,0.04,0.04],"m","estimated","TT-07 virtual ballast envelope")))
    cg = [_sequential_float_sum(it["mass"]["value"]*it["position"]["value"][k] for it in items)/mass for k in range(3)]
    j = tensor(items,cg)
    sh, bh = gv("tail","area"), gv("tail","span")
    sv = gv("fin","area_above_fuselage")
    xarp = gv("wing","le_z") + 0.25*gv("wing","mac")
    root_station = g["wing"]["stations"][0]
    arp_up = (root_station[3] + 0.25*(root_station[4]-root_station[3])
              - root_station[0]*math.tan(math.radians(gv("wing","dihedral_deg"))))
    xh = xarp + gv("tail","tail_arm_quarter_chords")
    zh = gv("tail","y")
    hv = gv("fin","top_y") - gv("fin","root_y")
    zv = gv("fin","root_y") + 0.45*hv
    xv = gv("fin","le_z_at_root") + 0.25*gv("fin","root_chord") + 0.5*hv*math.tan(math.radians(gv("fin","le_sweep_deg")))
    aw = slope(ar,v("section_slope_factor"))
    ah_free = slope(bh*bh/sh)*v("tail_pressure_ratio")
    deps = 2*aw/(math.pi*ar)
    ah = ah_free*(1-deps)
    av = slope(v("fin_endplate_factor")*hv*hv/sv)*v("fin_pressure_ratio")
    tau_e = flap_tau(gv("tail","elevator_chord_aft_of_hinge_root")/gv("tail","root_chord"))*v("control_efficiency")
    tau_a = flap_tau(1-gv("wing","hinge_fraction"))*v("control_efficiency")
    tau_r = flap_tau(gv("fin","rudder_chord_aft_of_hinge")/gv("fin","root_chord"))*v("control_efficiency")
    ceh, cev = tau_e/(1-deps), tau_r/v("fin_pressure_ratio")
    iw = math.radians(gv("wing","incidence_deg"))-v("wing_zero_lift_angle")
    ih = (v("tail_incidence") - 2*aw*iw/(math.pi*ar))/(1-deps)
    cla = aw+ah*sh/s
    cl0 = aw*iw+ah*sh/s*ih
    clde = ah*sh/s*ceh
    lh, lv = xh-xarp, xv-xarp
    ain,aout = g["wing"]["aileron_x"]
    clda_each = aw*tau_a*gv("wing","chord")*(aout-ain)/s
    # FWU-38 step 3: opposite incidence on the two halves induces more downwash than the symmetric loading behind
    # aw, so the aileron and dihedral strip integrals carry the same lattice's factor as Clp, each for its own shape.
    rectangle = [(0.0, c), (b/2, c)]
    f_aileron = antisymmetric_factor(b, rectangle, lambda y: float(ain <= y <= aout), kappa=v("section_slope_factor"))
    f_dihedral = antisymmetric_factor(b, rectangle, lambda y: 1.0, kappa=v("section_slope_factor"))
    clda = -f_aileron*aw*tau_a*gv("wing","chord")*(aout*aout-ain*ain)/(2*s*b)
    cyb_v, cydr = -av*sv/s, av*sv/s*cev
    cm0 = v("wing_section_moment")-ah*sh/s*lh/c*ih
    cd0 = v("skin_drag_coefficient") + v("gear_drag_area")/s + v("excrescence_drag_area")/s
    k = 1/(math.pi*v("span_efficiency")*ar)
    vs = math.sqrt(2*mass*9.80665/(1.225*s*v("CL_max")))
    speed = 1.6*vs
    clref = mass*9.80665/(0.5*1.225*speed*speed*s)
    gamma = math.radians(gv("wing","dihedral_deg"))
    # FWU-39: the runtime treats every moment derivative as taken about the aero reference point and adds the moment of
    # the force (aero.gd: M_cg = M_arp + r x F). Build each fin and tail moment term about the inventory CG, then transfer
    # it once with those signs: Cl_arp = Cl_cg + CY (z_cg - z_ARP)/b, Cn_arp = Cn_cg - CY (x_cg - x_ARP)/b and, through
    # research/aero/rate_moments.py, Cm_arp = Cm_cg - CL (x_cg - x_ARP)/c. Force derivatives (CLq, CYp, CYr) keep CG arms:
    # they set the incidence a surface sees when the airplane rotates about its CG. The fin enters Clp and Cnp in the
    # kinematic body-axis form of the P-51 and Extra 300S generators. The body side force has no roll or yaw arm here:
    # both laws apply it at the ARP (body_cy_beta).
    lv_cg, zv_cg = xv-cg_x, zv-cg[2]
    dx_cg_arp, dz_cg_arp = cg_x-xarp, cg[2]-arp_up
    cyp_fin, cyr_fin = 2*cyb_v*(zv-cg[2])/b, -2*cyb_v*(xv-cg_x)/b
    clb_cg = -f_dihedral*aw*gamma/4+cyb_v*zv_cg/b-v("high_wing_dihedral_effect")
    # FWU-38 step 1: the wing term is the kappa-Weissinger lattice value (kappa = the generator's section factor, rectangular
    # wing, dihedral from the geometry) instead of the strip form -a_w/6, which overstates it by 32 % (f3D 0.679). The
    # stabiliser (none before) is the same lattice at its own free slope without the pressure ratio, its measured tip/root
    # taper and the slope() section factor 0.9, referred to the wing with eta_h = tail_pressure_ratio; its sweep is not
    # modelled. The wing's strip drag term is -CD_ref (1+3 lambda)/(12 (1+lambda)) with CD_ref the polar at the reference CL.
    cd_ref = cd0+k*(clref-v("minimum_drag_lift"))**2
    clp_wing = surface_roll_damping(aw, b, s, 1.0, 0.0, gv("wing","dihedral_deg"), kappa=v("section_slope_factor"))
    clp_stab = refer_to_wing(surface_roll_damping(slope(bh*bh/sh), bh, sh, gv("tail","tip_chord")/gv("tail","root_chord"), kappa=0.9),
                             surface_area=sh, surface_span=bh, wing_area=s, wing_span=b, dynamic_pressure_ratio=v("tail_pressure_ratio"))
    clp_drag = cd_ref*strip_roll_damping_ratio(1.0)
    clp_cg = clp_wing+clp_stab+clp_drag+2*cyb_v*(zv_cg/b)**2
    clr_cg = clref/4-2*lv_cg*zv_cg/b**2*cyb_v
    cnp_cg = -clref/8-2*lv_cg*zv_cg/b**2*cyb_v
    cnr_cg = 2*(lv_cg/b)**2*cyb_v-cd0/3
    cmq_cg = -2*ah_free*sh/s*((xh-cg_x)/c)**2
    cmq_arp, cnr_arp = rate_moments_at_arp(cmq_cg=cmq_cg, cnr_cg=cnr_cg, clq=2*ah_free*sh/s*(xh-cg_x)/c, cyr=cyr_fin,
                                           cg_aft_of_arp=dx_cg_arp, chord=c, span=b)
    values = dict(CL0=cl0,CLa=cla,CLq=2*ah_free*sh/s*(xh-cg_x)/c,
        CLde=clde,CLda_each=clda_each,CD0=cd0,CL_minD=v("minimum_drag_lift"),k_induced=k,
        CDda_each=v("control_drag_aileron"),CDdr=v("control_drag_rudder"),CDde=v("control_drag_elevator"),
        CYb=cyb_v-v("body_side_slope"),CYp=2*cyb_v*(zv-cg[2])/b,CYr=-2*cyb_v*(xv-cg_x)/b,CYdr=cydr,
        Clb=clb_cg+cyb_v*dz_cg_arp/b,
        Clp=clp_cg+cyp_fin*dz_cg_arp/b,Clr=clr_cg+cyr_fin*dz_cg_arp/b,
        Clda_right=clda,Clda_left=-clda,Cldr=cydr*(zv-arp_up)/b,
        Cm0=cm0,Cma=-ah*sh/s*lh/c,Cmq=cmq_arp,
        Cmde=-clde*lh/c,Cmda_each=-clda_each*(gv("wing","le_z")+0.4*c-xarp)/c,
        Cnb=av*sv/s*lv/b,Cnp=cnp_cg-cyp_fin*dx_cg_arp/b,Cnr=cnr_arp,
        Cnda_right=-v("adverse_yaw_factor")*clref*clda,Cnda_left=v("adverse_yaw_factor")*clref*clda,Cndr=-cydr*lv/b)
    coefficients={name:q(val,"1" if name in ["CL0","CD0","CL_minD","k_induced","Cm0"] else "1/rad",source=SOURCE+": Helmbold finite wing/tails, thin-airfoil flap effectiveness, strip and tail-volume derivatives; see derivation.md") for name,val in values.items()}
    for name in ("Clda_right","Clda_left","Clb"):
        coefficients[name]["source"]+="; FWU-38 step 3: aileron and dihedral strip terms x the antisymmetric lattice factor (research/aero/antisymmetric_loading.py)"
    coefficients["Clp"]["source"]=SOURCE+": FWU-38 step 1: kappa-Weissinger wing term (research/aero/roll_damping.py, lattice Clp/CLa instead of the strip -1/6, f3D 0.679) plus the referred stabiliser term, the wing strip drag term -CD_ref/6 at the reference CL and the fin's kinematic term, transferred once to the ARP; model estimate, not flight identified; see derivation.md"
    # The local strip adapter's uniform effectiveness reproduces the integrated roll derivative.
    effectiveness=derive_effectiveness(s, b, cla, ah*sh/s, clda)
    # FWU-30/FWU-37: the local law's wing-body rolling couple and fuselage side force. Each is the exact residual of the
    # oracle coefficient above minus the fin term as the loader recomputes it (aircraft_data.gd: fin force at its own
    # position, roll arm from the aerodynamic reference point), so the loader identity closes and Clb/CYb keep their bytes.
    fin_cyb=-av*sv/s
    wing_body_clb=values["Clb"]-fin_cyb*(zv-arp_up)/b
    body_cyb=-v("body_side_slope")
    # EX-14d method: Allen-Perkins crossflow drag area eta*c_d*S_side, side area from the spinner tip through the fuselage
    # skin slices (wing carry-through and fin/stabilizer roots included as the slices record them; glazing excluded).
    col={name:k for k,name in enumerate(g["fuselage"]["stations_columns"])}
    side=[(g["landmarks"]["nose_spinner_tip"]["measured"][2],0.0)]+[(row[col["z"]],row[col["y_top"]]-row[col["y_bottom"]]) for row in g["fuselage"]["stations"]]
    side_area=_sequential_float_sum(0.5*(h0+h1)*(z1-z0) for (z0,h0),(z1,h1) in zip(side,side[1:]))
    body_cda=v("body_crossflow_eta")*v("body_crossflow_cd")*side_area
    # FWU-25: where the crossflow force acts, the centroid of that same side profile. Each trapezoid between stations has
    # its top and bottom skin lines; the spinner tip closes the profile at a point (zero height, its measured height).
    tip=g["landmarks"]["nose_spinner_tip"]["measured"]
    outline=[(tip[2],tip[1],tip[1])]+[(row[col["z"]],row[col["y_bottom"]],row[col["y_top"]]) for row in g["fuselage"]["stations"]]
    moment_x=moment_z=0.0
    for (x0,lo0,hi0),(x1,lo1,hi1) in zip(outline,outline[1:]):
        h0,h1=hi0-lo0,hi1-lo1
        strip=0.5*(h0+h1)*(x1-x0)
        if strip==0.0:continue
        # Trapezoid centroid along x, and the area-weighted mean of the mid-height line (linear in x) across it.
        moment_x+=strip*(x0+(x1-x0)*(h0+2*h1)/(3*(h0+h1)))
        m0,m1=0.5*(lo0+hi0),0.5*(lo1+hi1)
        moment_z+=(x1-x0)*(h0*(2*m0+m1)+h1*(m0+2*m1))/6
    side_centroid=[moment_x/side_area,0.0,moment_z/side_area]
    surfaces={"wing_aileron_effectiveness":q(effectiveness,"1",source=SOURCE+": D11-R1 research/aero/aileron_effectiveness.py; match Clda_right through calibrated section slope and the FWU-38 step 2 antisymmetric induced-flow map (48-strip rolling response); model consistency, not flight calibration"),"wing_section_cm_ac":eq("wing_section_moment","1"),
        "wing_body_cl_beta":q(wing_body_clb,"1/rad","estimated",SOURCE+": FWU-30: exact residual of the oracle Clb minus the fin term -a_v S_v/S (z_fin - z_ARP)/b; since FWU-39 builds Clb about the CG and transfers the fin's side force once to the ARP, it equals the Helmbold wing dihedral term -a_w Gamma/4 plus the estimated high_wing_dihedral_effect up to rounding; not flight identified"),
        "body_cy_beta":q(body_cyb,"1/rad","estimated",SOURCE+": FWU-37: the oracle CYb minus the fin term -a_v S_v/S, i.e. the estimated body_side_slope; not flight identified"),
        "body_crossflow_area":q(body_cda,"m2","estimated",SOURCE+f": FWU-37 (EX-14d method): Allen-Perkins eta {v('body_crossflow_eta')} x crossflow c_d {v('body_crossflow_cd')} (both estimated, inputs.json) x fuselage side area {side_area:.6f} m2 integrated from the spinner tip over geometry.json fuselage stations"),
        "body_crossflow_position":q(side_centroid,"m","derived",SOURCE+": FWU-25: centroid of the same fuselage side profile as body_crossflow_area (spinner tip, then the geometry.json station skin lines y_bottom..y_top, trapezoids in x with a linear mid-height line); the crossflow term acts here, the attached body slope stays at the ARP; uniform crossflow loading along the profile assumed, not measured"),
        "attached_limit":eq("attached_limit","deg"),"tail_local_limit":eq("tail_local_limit","deg"),"tail_stall_end":eq("tail_stall_end","deg"),
        "tail_CD0":eq("tail_CD0","1"),"tail_k":eq("tail_k","1"),"tail_CD90":q(1.11+0.018*ar,"1"),
        "horizontal":dict(area=g["tail"]["area"],position=q([xh,0,zh],"m"),lift_slope=q(ah,"1/rad"),control_effectiveness=q(ceh,"1"),incidence=q(ih,"rad"),downwash_gradient=q(deps,"1")),
        "vertical":dict(area=g["fin"]["area_above_fuselage"],position=q([xv,0,zv],"m"),lift_slope=q(av,"1/rad"),control_effectiveness=q(cev,"1"),incidence=q(0.0,"rad"))}
    if camber is not None:
        surfaces["horizontal"]["elevator_camber_fraction"]=q(camber,"1","estimated",SOURCE+f": FWU-33: split elevator camber, fraction {camber} chosen by research/fixed-wing-unification/tail_camber_scan.gd on this airplane's own free tail "
            f"(free slope {ah_free:.4f} /rad, elevator tau {tau_e:.4f}, throw {throw_degrees(g['controls']['manual_mm']['elevator']['high'],g['controls']['elevator']['r']['value']):.3f} deg): the first tenth whose small-signal elevator authority stays positive past the tail stall; "
            "the Big Gasser's 0.5 and the F4U's 0.6 do not transfer (rule 3); not flight identified")
    # FWU-31: image-VLM ground effect, fitted by ground_effect_vlm.py on this planform (rectangular high wing, measured
    # dihedral, stabilizer 0.130 m below the reference point); x = reference-point height / span.
    vlm=json.loads((HERE/"vlm_ground_effect.json").read_text(encoding="utf-8"))
    vlm_rows={r["x"]:r for r in vlm["rows"]}
    ge_source=(SOURCE+": FWU-31: research/timber/tt07/ground_effect_vlm.py, the P-51's image-method Weissinger VLM (research/p51/p51-20) "
        f"on this rectangular high wing ({vlm['wing']['dihedral_deg']} deg dihedral, 2 deg incidence, span and area of the flight model) at "
        f"4 deg; least-squares fit of the faded runtime law over x = ARP height/span {vlm['fit_induced']['range'].split(',')[0][2:]}")
    ground_effect=dict(
        induced_coefficient=q(vlm["fit_induced"]["coefficient"],"1",source=ge_source+f", induced drag at equal lift, rms {vlm['fit_induced']['rms']:.4f}; ratio {vlm_rows[0.2]['cdi_ratio_same_cl']:.3f} at x 0.20 (on its wheels about 0.22). No fuselage; not measured"),
        induced_exponent=q(vlm["fit_induced"]["exponent"],"1",source=ge_source+", induced drag at equal lift. No fuselage; not measured"),
        downwash_coefficient=q(vlm["fit_tail"]["coefficient"],"1",source=ge_source+f", tail downwash per unit wing lift over the stabilizer quarter-chord line, rms {vlm['fit_tail']['rms']:.4f}; ratio {vlm_rows[0.2]['tail_downwash_ratio_per_lift']:.3f} at x 0.20; rows below 0.12 left out (the stabilizer reaches the ground plane at x 0.084). No fuselage; not measured"),
        downwash_exponent=q(vlm["fit_tail"]["exponent"],"1",source=ge_source+", tail downwash per unit wing lift; rows below 0.12 left out. No fuselage; not measured"))
    # Static support shares from the actual tilted contact plane (not horizontal body geometry).
    contacts=g["landing_gear"]["contacts_neutral"]
    points={name:[p[2],p[0],p[1]] for name,p in contacts.items()}
    theta=math.atan2(points["tail"][2]-points["main_left"][2],points["tail"][0]-points["main_left"][0])
    horizontal=lambda p:p[0]*math.cos(theta)+p[2]*math.sin(theta)
    tail_share=(horizontal(cg)-horizontal(points["main_left"]))/(horizontal(points["tail"])-horizontal(points["main_left"]))
    shares={"main_left":(1-tail_share)/2,"main_right":(1-tail_share)/2,"tail":tail_share}
    ktot=mass*(v("heave_omega_dt")*240)**2
    gc=[]
    contact_sources=i["landing_gear_contact_identity"]
    if {record["source_name"] for record in contact_sources} != set(points):
        raise ValueError("TT-07 contact identity source does not match the authored gear contacts")
    for contact_source in contact_sources:
        name=contact_source["source_name"]
        p=points[name]
        stiffness=ktot*shares[name]
        gc.append(dict(id=contact_source["id"],
            name=name,position=q(p,"m","measured","TT-19 imported r2 wheel centre minus radius; D0 frame"),
            stiffness=q(stiffness,"N/m",source=SOURCE+": E1 heave omega*dt rule, split by three-point static load share; assumed compliance"),
            damping=q(2*v("gear_damping_ratio")*math.sqrt(stiffness*mass/3),"N·s/m"),
            max_compression=eq("gear_travel","m"),max_steering=q(-v("tail_steering") if name=="tail" else 0.0,"deg","estimated","TT-07 tailwheel opposite rudder angle for positive right taxi yaw; mains unsteered")))
    hub=gv("thrust","origin")
    propulsion=copy.deepcopy(i["propulsion"])
    propulsion["id"] = "propulsion_main"
    motor=propulsion["motor"]
    for field,estimate,unit in [("resistance_ohm","motor_resistance","ohm"),("no_load_current_a","motor_no_load_current","A")]:motor[field]=eq(estimate,unit)
    voltage=v("bus_voltage")
    propulsion["battery"]["voltage_v"]=eq("bus_voltage","V")
    motor["no_load_context"]=dict(voltage_v=eq("bus_voltage","V"),rpm=q((voltage-v("motor_resistance")*v("motor_no_load_current"))*800,"rpm"),temperature_c=eq("winding_temperature","°C"))
    prop=propulsion["propeller"]
    prop["rotating_inertia"]=eq("rotor_inertia","kg·m2")
    prop["thrust_angles"]=q([gv("thrust","downthrust_deg"),gv("thrust","right_thrust_deg")],"deg","measured","TT-02 imported thrust_frame; authored angles estimated, hardware not measured")
    prop["thrust_line_offset"]=q([hub[2]-cg[0],hub[0]-cg[1],hub[1]-cg[2]],"m",source=SOURCE+": imported propeller hub minus inventory CG, structural axes")
    for field,estimate in [("ct_table","ct_scale"),("cp_table","cp_scale")]:
        prop[field]["value"]=[[x,y*v(estimate)] for x,y in prop[field]["value"]]
        prop[field]["source"]+=f"; explicit estimated mismatch multiplier {v(estimate)}; saturation outside J endpoints, unmeasured static-to-tunnel bridge"
    angle=stopped_propeller.blade_angle(11.0,7.3)
    prop["stopped_drag"]=stopped_propeller.stopped_drag(DRAWN_BLADE_FRONTAL/math.cos(math.radians(angle)),angle)
    if terms:
        apc_blade_check()
        sigma=blade_solidity()
        ct_of_j=table_ct(prop["ct_table"]["value"])
        j_top=0.85  # last 0.05 step inside the Ct table (0.876): the tables saturate beyond it like the thrust table
        nf_rows,pm_rows=mccormick_tables(ct_of_j,sigma,j_top)
        method=(f"FWU-34 (EX-14c method, Selig AIAA 2010-7938): Ct(J) of this propeller's own ct_table, solidity {sigma:.4f} = {APC_SP_11X7_BLADES} blades x blade area / disc area from the "
                f"UIUC Vol. 1 APC Sport 11x7 blade planform of the borrowed table's propeller ({APC_GEOM_URL}, sha256 {APC_GEOM_SHA256}), the EFL5962 11x7.3 three-blade having no published planform; "
                f"section slope 0.9*2pi and mean blade cd 0.02 estimated as the Extra, P-51 and MoonRunner; J 0-{j_top}")
        if "NF" in terms:
            prop["normal_force"]=q(nf_rows,"1","estimated",SOURCE+": "+method+"; McCormick normal force per rad of disc angle of attack x rho n2 D4; not measured")
        if "PF" in terms:
            prop["pfactor_moment"]=q(pm_rows,"1","estimated",SOURCE+": "+method+"; McCormick P-factor yawing moment per rad of disc angle of attack x rho n2 D5; not measured")
        if "SS" in terms:
            hub_le=[c+o for c,o in zip(cg,prop["thrust_line_offset"]["value"])]
            tail_site=SOURCE+": FWU-34: "
            half_span=bh/2
            def piece(surface,area,root,direction,span,chords,what):
                return dict(surface=surface,area=q(area,"m2","derived",tail_site+what+"; the aero surface's own area, so the per-area tail law is unchanged"),
                            root=q(root,"m","derived",tail_site+what+"; axial station of the aero surface position, "+("neutral stabilizer plane height" if surface=="horizontal" else "fin root height above the fuselage")),
                            span_dir=q(direction,"1","derived",tail_site+what+"; outward from the root"),
                            span=q(span,"m","derived",tail_site+what+"; "+("half the stabilizer span" if surface=="horizontal" else "fin height above the fuselage")+" (geometry.json)"),
                            chords=q(chords,"m","derived",tail_site+what+"; linear chord, root and tip from geometry.json"))
            stab_chords=[gv("tail","root_chord"),gv("tail","tip_chord")]
            fin_chords=[gv("fin","root_chord"),gv("fin","tip_chord")]
            pieces=[piece("vertical",sv,[xv,0.0,gv("fin","root_y")],[0.0,0.0,1.0],hv,fin_chords,"fin (area above the fuselage, root_y to top_y)"),
                    piece("horizontal",sh/2,[xh,0.0,zh],[0.0,1.0,0.0],half_span,stab_chords,"right stabilizer half"),
                    piece("horizontal",sh/2,[xh,0.0,zh],[0.0,-1.0,0.0],half_span,stab_chords,"left stabilizer half")]
            prop["slipstream"]=dict(
                hub=q(hub_le,"m","derived",tail_site+"this propeller's disc centre (inventory CG plus thrust_line_offset, geometry.json thrust origin)"),
                wash_factor=q([0.8,1.8],"1","borrowed","velocity added at the tail per disc induced velocity w (Selig, AIAA 2010-7938, eqs. 17-19, m = V/(V + w)): 0.8 at m = 0 and 1.8 at m >= 0.75 (Fig. 5); the fleet value (P-51, Extra, Stik). No Timber wake measurement"),
                swirl_factor=q(swirl,"1","estimated",(SOURCE+": FWU-34: part of the propeller's angular momentum that reaches the tail: research synthesis 0.5-0.8, the fleet value (Extra 300S, P-51D); physics/slipstream.gd warns that the torque-scaled swirl has no measurement behind it; qualified on this airplane's rudder-free takeoff and hands-off segments (FWU-33-34-turbo-lumber.md)") if swirl else
                    (SOURCE+": FWU-34: swirl left out; the fleet's 0.6 failed a criterion on this airplane (docs/research/fixed-wing-unification/FWU-33-34-turbo-lumber.md); the torque-scaled swirl has no measurement (physics/slipstream.gd)")),
                vertical_drift=q(1-deps,"1","derived",tail_site+"1 - d(eps)/d(alpha) of aero.surfaces.horizontal.downwash_gradient: the wake drifts with the downwashed flow"),
                propeller_sidewash=q(1.0,"1","borrowed","Ribner, NACA ARR L4I12a (1944) eq. 8: far-wake crossflow of a propeller at incidence, applied as published (1); also selects the piecewise swirl quadrature (P51-26). The quasi-static segmented wake is the one the electric route supports (FWU-21)"),
                pieces=pieces)
    landmarks=g["landmarks"]
    # R1's tip landmark selected a navigation lens, while r2's max-span cap selects an aft vertex.
    # Use a stable leading-skin sample for collision: outermost measured right-wing station, mirrored left.
    # This is 2.752 mm inboard of the r2 cap; it avoids a spurious 155 mm aft probe shift from landmark semantics.
    tip=g["wing"]["stations"][-1]  # [x_right, le_z, te_z, le_y, te_y]
    hull_probes = [
        ("probe_wing_left_tip", [tip[1],-tip[0],tip[3]]),
        ("probe_wing_right_tip", [tip[1],tip[0],tip[3]]),
    ]
    for key, identity in [("nose_spinner_tip", "probe_spinner_tip"),
                          ("tail_rudder_trailing_edge", "probe_tail_rudder_edge")]:
        p=landmarks[key]["measured"];hull_probes.append((identity,[p[2],p[0],p[1]]))
    hull_probes += [
        ("probe_stabilizer_left_tip", [gv("tail","te_z_centreline"),-bh/2,zh]),
        ("probe_stabilizer_right_tip", [gv("tail","te_z_centreline"),bh/2,zh]),
        ("probe_fin_top", [gv("fin","rudder_te_z"),0,gv("fin","top_y")]),
        ("probe_propeller_bottom", [-0.2515,0,-gv("thrust","propeller_radius")]),
    ]
    # Fuselage skin excludes wheels; retain several lower-envelope stations for belly strikes.
    sampled_belly_stations = [row[0] for row in g["fuselage"]["stations"][::max(1,len(g["fuselage"]["stations"])//8)]]
    if set(sampled_belly_stations) != set(BELLY_PROBE_IDS_BY_STATION):
        raise ValueError("TT-07 belly-probe identity source does not match the authored station set")
    hull_probes.extend(
        (BELLY_PROBE_IDS_BY_STATION[row[0]], [row[0],0,row[2]])
        for row in g["fuselage"]["stations"][::max(1,len(g["fuselage"]["stations"])//8)]
    )
    hull = [point for _, point in hull_probes]
    hull_ids = [identity for identity, _ in hull_probes]
    # CR-01d: one semantic name per hull point, in the order built above (crash presentation only).
    hull_names=["left_wing_tip","right_wing_tip","spinner","tail_end","left_stab_tip","right_stab_tip","fin_top","propeller"]
    hull_names+=["belly"]*(len(hull)-len(hull_names))
    # FWU-32: Normal rates are the manual's LOW throws as a fraction of the HIGH throws that set max_throw, both converted to
    # hinge angles with the same measured radius and assumed station. The manual and the committed notes state no expo.
    throws={key:{rate:throw_degrees(g["controls"]["manual_mm"][key][rate],g["controls"][key]["r"]["value"]) for rate in ["high","low"]} for key in ["aileron","elevator","rudder"]}
    rate_source=lambda key:(SOURCE+f": FWU-32: EFL105250B manual p.14 low/high rate {g['controls']['manual_mm'][key]['low']}/{g['controls']['manual_mm'][key]['high']} mm "
        f"(assets/aircraft/turbo-lumber-evolution/manual.json throws_mm), each converted by 2 asin(d/(2r)) at the measured hinge radius: "
        f"{throws[key]['low']:.3f}/{throws[key]['high']:.3f} deg; TT-02 assumed measurement station")
    expo_source=(SOURCE+": FWU-32: neither the EFL105250B manual entries recorded in docs/research/timber-integration/TT-00/sources.md nor "
        "assets/aircraft/turbo-lumber-evolution/manual.json state an expo; 0 keeps the linear stick response this airplane flew before; the owner's radio values replace it")
    rates=dict(normal={**{key:q(throws[key]["low"]/throws[key]["high"],"1","derived",rate_source(key)) for key in ["aileron","elevator","rudder"]},
                       **{key+"_expo":q(0.0,"1","estimated",expo_source) for key in ["aileron","elevator","rudder"]}})
    model=dict(format="openrc-aircraft v2",physical_identity_version=1,id="turbo-lumber-evolution",
      description="EXPERIMENTAL TT-07: photograph-inspired r2 mesh (r2-d75ae605aa3a), B-reference 800 Kv/70 A/4S 3200 mAh/11x7.3 three-blade loadout. Estimated inventory, motor losses and borrowed two-blade propeller map. Wheels fixed, estimated plain-flap aerodynamics, slats absent, assists off; prescribed bus, no battery depletion. Not physical validation.",
      convention_id="openrc-le-frd-v1",capabilities=dict(controls="conventional",gear="fixed_taildragger",propulsion_layout="single_tractor",energy="fixed_voltage",damage="terminal_hull",flaps="simulated"),
      frames=dict(le_frame="D0: [x_aft,y_right,z_up] = [model Z,model X,model Y], metres",body="FRD about inventory CG"),
      reference=dict(wing_area=g["wing"]["area"],wing_span=g["manual"]["span_m"],mean_chord=q(c,"m"),aero_reference_point=q([xarp,0,arp_up],"m",source=SOURCE+": quarter chord at measured wing height, dihedral extrapolated to centreline D0"),planform="rectangular"),
      balance=dict(plan_cg=q(cg,"m",source=SOURCE+": manual longitudinal CG, inventory-derived vertical CG"),firewall=q([-0.19,0,0],"m","estimated","TT-07 assumed motor mount station retained inside r2 cowl"),configuration="virtual-balanced-reference-v1",cg_tolerance=q(0.001,"m","estimated","TT-07 reference build tolerance")),
      inventory=items,start=dict(level_speed=q(speed,"m/s",source=SOURCE+": 1.6 times clean 1-g stall from manual mass, measured model area and estimated CL_max")),
      controls=dict(surface_ids={"aileron_left":"surface_aileron_left","aileron_right":"surface_aileron_right","elevator":"surface_elevator","rudder":"surface_rudder"},max_throw={key:q(throw_degrees(g["controls"]["manual_mm"][key]["high"],g["controls"][key]["r"]["value"]),"deg",source=SOURCE+": 2 asin(manual displacement/(2 measured hinge radius)); TT-02 assumed measurement station") for key in ["aileron","elevator","rudder"]},servo_full_throw_time=eq("servo_full_throw_time","s"),rates=rates),
      aero=dict(source=SOURCE+": geometry/textbook estimate, no identified Timber aerodynamics",conventions=i["conventions"],coefficients=coefficients,surfaces=surfaces,reference_coefficients=dict(CLadot=q(2*ah_free*sh/s*(xh-cg_x)/c*deps,"1/rad")),
          envelope=dict(CL_max=eq("CL_max","1"),CL_min=eq("CL_min","1"),stall_blend_width=eq("stall_blend_width","deg"),CD90=q(1.11+0.018*ar,"1"),sideslip_blend=q([15,25],"deg","estimated","TT-07 linear-to-sine sideslip blend")),
          ground_effect=ground_effect),
      propulsion=propulsion,landing_gear=dict(contacts=gc,rolling_resistance=eq("rolling_resistance","1"),side_friction=eq("side_friction","1"),peak_slip_angle=eq("peak_slip_angle","deg"),breakaway_factor=eq("breakaway_factor","1")),
      crash_hull=q(hull,"m",source=SOURCE+": TT-19 outermost measured wing leading-skin station mirrored left/right (not max-span cap or nav lens), imported nose/tail extrema, tail tips, fuselage skin bottoms and rotor lower envelope; wheels excluded"),
      crash_hull_ids=hull_ids,
      crash_hull_components=hull_names,
      plausibility=dict(mass_range=q([1.86,2.4],"kg","estimated","Manual 1.860 kg empty/2.190 kg with pack; widened upper reference-build limit"),inertia_reference=q(j[:3],"kg·m2",source=SOURCE+": same inventory box estimate; self-reference is no independent plausibility evidence")))
    model["flaps"]=derive_flaps(g,vs)
    validate_physical_identity(model)
    return model,dict(mass=mass,cg=cg,inertia=j,stall_speed=vs,start_speed=speed,static_margin=(xarp-values["Cma"]/cla*c-cg_x)/c,CD0=cd0,tail_load_share=tail_share,virtual_mass=residue,virtual_station=xb,body_crossflow_area=body_cda)


def derive_pack_variant(model):
    """BAT-13: replace only the energy model; airframe, inventory and identity stay those of TT-07."""
    import hashlib
    pack_bytes = PACK_FILE.read_bytes()
    pack = json.loads(pack_bytes.decode("utf-8"))
    battery_item = next(item for item in model["inventory"] if item["id"] == "battery_main")
    if pack["mass_kg"]["value"] != battery_item["mass"]["value"]:
        raise ValueError("BAT-13: pack mass must equal the TT-07 battery_main inventory mass")
    variant = copy.deepcopy(model)
    variant["description"] = ("EXPERIMENTAL TT-07 + BAT-13: the TT-07 airframe and inventory with a finite 4S 3200 mAh LiPo "
        "class pack (pack_ecm: dataset-derived cell curve, estimated class resistance, lumped temperature) and an "
        "estimated soft low-voltage cutoff. Not physical validation.")
    variant["capabilities"]["energy"] = "pack_ecm"
    est = lambda value, unit, source: q(value, unit, "estimated", source)
    variant["propulsion"]["battery"] = dict(
        kind="pack_ecm",
        pack=dict(id=PACK_ID, sha256=hashlib.sha256(pack_bytes).hexdigest()),
        mount_inventory_id="battery_main",
        initial_soc=est(1.0, "1", PACK_SOURCE + ": freshly charged pack at rest (CC-CV to 4.2 V/cell); the session may override it"),
        auxiliary_current_a=est(0.3, "A", PACK_SOURCE + ": receiver, six micro servos and navigation LEDs, about 3.3 W at the BEC rail through an assumed 80 % BEC, referred to a 15 V pack; not measured"),
        cooling_airflow_fraction=est(0.1, "1", PACK_SOURCE + ": enclosed foam battery bay behind the hatch; ram airflow past the pack assumed 10 % of airspeed"),
        weak_cell=dict(
            capacity_factor=q(1.0, "1", "derived", PACK_SOURCE + ": new balanced pack; a pack record may lower it"),
            resistance_factor=q(1.0, "1", "derived", PACK_SOURCE + ": new balanced pack; a pack record may raise it"),
            soc_offset=q(0.0, "1", "derived", PACK_SOURCE + ": balanced charge")))
    avian = "Spektrum Avian ESC family manual pp. 9-13 (EL1a-R1/02-battery.md)"
    variant["propulsion"]["esc"] = dict(kind="ideal_motoring", command_mapping="identity", low_voltage_cutoff=dict(
        mode="soft", cell_detection="auto",
        detection_max_cell_v=est(4.3, "V", "Avian auto cell count rule undocumented; Betaflight-style 4.30 V/cell maximum assumed (BAT-00 F7)"),
        cutoff_per_cell_v=est(3.2, "V", avian + ": selectable 2.8-3.8 V/cell; installed default not identified; 3.2 V/cell assumed"),
        soft_limit=q(0.5, "1", "manual", avian + ": soft cutoff reduces output to 50 %; the troubleshooting section says 60 %"),
        soft_ramp_s=q(3.0, "s", "manual", avian + ": soft cutoff applied over 3 s"),
        debounce_s=est(0.5, "s", "ESC low-voltage debounce undocumented; 0.5 s assumed so brief punch-out sag does not trip"),
        recovery="throttle_reset",
        reset_throttle_max=q(0.05, "1", "derived", "app/input/rc_input.gd ARM_THROTTLE 0.05: the same idle-stick threshold"),
        voltage_filter_s=est(0.1, "s", "ESC voltage measurement filtering undocumented; 0.1 s low-pass assumed")))
    validate_physical_identity(variant)
    return variant


def _encode(model):
    return (json.dumps(model,indent=2,ensure_ascii=False,allow_nan=False)+"\n").replace("\n","\r\n").encode("utf-8")


def main():
    parser=argparse.ArgumentParser();parser.add_argument("--check",action="store_true");args=parser.parse_args()
    model,summary=derive()
    outputs=[(OUTPUT,_encode(model)),(PACK_OUTPUT,_encode(derive_pack_variant(model)))]
    if args.check:
        for path,data in outputs:
            if not path.exists() or path.read_bytes()!=data:raise SystemExit("Timber physics data stale: regenerate with "+SOURCE)
        print("TT-07 Timber physics current")
    else:
        for path,data in outputs:
            path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(data)
        print(json.dumps(summary,indent=2))


if __name__=="__main__":main()
