#!/usr/bin/env python3
"""P51-05: physics data of the giant-scale P-51D Mustang (120 cc class), derived and reproducible.

Reads the scaled visual geometry (assets/aircraft/p51d-mustang-120/geometry.json), the kit values in source.json and the
Ugly Stik data file (shared conventions and the provisional local-surface limits). Writes
app/data/aircraft/p51d_mustang_120.json (openrc-aircraft v2) and research/p51/p51-05/derivation.md.

Methods are textbook estimates, not flight identification: Helmbold/DATCOM lift slopes, tail-volume static and damping
derivatives, strip theory with the lattice's antisymmetric factor for ailerons and dihedral, lattice roll damping, a skin-friction drag build-up, a component inventory,
and a blade-element/momentum propeller model for the selected 4-blade 26x12 (no measured table exists for that propeller).
Every number written carries its unit, evidence kind and source. Nothing here validates the airplane.

    python3 research/p51/p51-05/derive_physics.py           # writes the JSON and the report
    python3 research/p51/p51-05/derive_physics.py --check   # fails if either file is stale
    python3 research/p51/p51-05/derive_physics.py --dry     # prints the intermediate quantities, writes nothing
"""
import json
import math
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "research/aero"))
from aileron_effectiveness import derive_effectiveness  # noqa: E402
from antisymmetric_loading import antisymmetric_factor  # noqa: E402
from roll_damping import refer_to_wing, surface_roll_damping  # noqa: E402
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates  # noqa: E402
from rate_moments import rate_moments_at_arp  # noqa: E402
MIGRATOR_DIR = ROOT / "research/aircraft-standardization"
if str(MIGRATOR_DIR) not in sys.path:
    sys.path.insert(0, str(MIGRATOR_DIR))
from migrate import legacy_input, numeric_parity, upgrade  # noqa: E402
from physical_identity import validate_physical_identity  # noqa: E402
FUEL_DIR = ROOT / "research" / "fuel-systems"
if str(FUEL_DIR) not in sys.path:
    sys.path.insert(0, str(FUEL_DIR))
import fuel_registry  # noqa: E402

# FUEL-05c/08: a 1 l gasoline tank (DA-120 manual: 32 oz or larger), registry 40:1 premix, authored half-tank
# reference fill for finite consumption, balanced with the tank empty as the Top Flite Giant P-51D manual does.
TANK_L = 1.0
GAS_BLEND = "gasoline_premix_40_1"
FIXED_FILL = 0.5
FUEL_KG = TANK_L * 1e-3 * fuel_registry.blend_density(GAS_BLEND) * FIXED_FILL

GEOMETRY = ROOT / "assets/aircraft/p51d-mustang-120/geometry.json"
SOURCE = ROOT / "assets/aircraft/p51d-mustang-120/source.json"
STIK = ROOT / "app/data/aircraft/jensen_ugly_stik_60.json"
OUT_DIR = Path(os.environ.get("OPENRC_AIRCRAFT_OUTPUT_DIR", ROOT / "app/data/aircraft")).resolve()
REPORT_DIR = Path(os.environ.get("OPENRC_AIRCRAFT_REPORT_DIR", ROOT / "research/p51/p51-05")).resolve()
OUT = OUT_DIR / "p51d_mustang_120.json"
REPORT = REPORT_DIR / "derivation.md"
SECTION = ROOT / "research/p51/p51-13/section.json"  # real-section camber analysis (P51-13)
IN = 0.0254
LB = 0.45359237
RHO = 1.225
G0 = 9.80665
NU = 1.46e-5
GEO_SRC = "assets/aircraft/p51d-mustang-120/geometry.json (P51-01: full-size P-51D dimensions scaled to the kit span)"
SCRIPT = "research/p51/p51-05/derive_physics.py"

g = json.load(open(GEOMETRY))
src = json.load(open(SOURCE))
KIT = src["kit"]
KIT_NAME = KIT["name"]
W, T, GEAR, PROP = g["wing"], g["tail"], g["gear"], g["propeller"]
log = []


def note(section, name, value, how):
    log.append((section, name, value, how))
    return value


def q(value, unit, kind, source):
    if isinstance(value, float):
        value = round(value, 6)
    elif isinstance(value, list):
        value = [[round(x, 6) for x in v] if isinstance(v, list) else round(v, 6) for v in value]
    return {"value": value, "unit": unit, "kind": kind, "source": source}


def shoelace(points):
    a = cu = cv = 0.0
    for (u0, v0), (u1, v1) in zip(points, points[1:] + points[:1]):
        cross = u0 * v1 - u1 * v0
        a += cross
        cu += (u0 + u1) * cross
        cv += (v0 + v1) * cross
    a *= 0.5
    return abs(a), cu / (6 * a), cv / (6 * a)


def helmbold(aspect, kappa, half_chord_sweep=0.0):
    t = math.tan(half_chord_sweep)
    return 2 * math.pi * aspect / (2 + math.sqrt(aspect ** 2 / kappa ** 2 * (1 + t * t) + 4))


def flap_tau(cf):
    th = math.acos(2 * cf - 1)
    return 1 - (th - math.sin(th)) / math.pi


# --- Frames -----------------------------------------------------------------------------------------------------
# Model axes: +X right, +Y up, -Z nose; z = 0 at the root LE, y = 0 on the thrust line. The physics le frame
# [x_aft, y_right, z_up] measures from the same point, so x_aft = model z and z_up = model y.
LE0 = W["le_z_root"]
assert LE0 == 0.0


def le(model_z, model_y=0.0, model_x=0.0):
    return [model_z - LE0, model_x, model_y]


# --- Reference geometry -----------------------------------------------------------------------------------------
cr, ct = W["root_chord"], W["tip_chord"]
b = note("reference", "b (m)", W["span"], f"kit span ({KIT_NAME})")
semi = b / 2
S = note("reference", "S (m2)", b * (cr + ct) / 2, "trapezoid to the centreline (the kit's published area is checked in the report when known)")
c_ref = note("reference", "c_ref = S/b (m)", S / b, "v1 coefficient reference length (not the MAC)")
lam = ct / cr
AR = note("reference", "AR = b2/S", b * b / S, "")
mac = 2 / 3 * cr * (1 + lam + lam * lam) / (1 + lam)
y_mac = semi / 3 * (1 + 2 * lam) / (1 + lam)
le_slope = (W["le_z_tip"] - W["le_z_root"]) / semi
mac_le_z = W["le_z_root"] + le_slope * y_mac
note("reference", "MAC (m)", mac, f"trapezoid; geometry.json says {W['reference']['mac']}")
note("reference", "MAC LE (model z)", mac_le_z, f"at y = {y_mac:.4f} m")
qc = lambda y: W["le_z_root"] + le_slope * y + 0.25 * (cr + (ct - cr) * y / semi)
hc = lambda y: W["le_z_root"] + le_slope * y + 0.5 * (cr + (ct - cr) * y / semi)
sweep_qc = math.atan2(qc(semi) - qc(0), semi)
sweep_hc = math.atan2(hc(semi) - hc(0), semi)
note("reference", "quarter-chord sweep (deg)", math.degrees(sweep_qc), "unswept by construction (source.json)")
note("reference", "half-chord sweep (deg)", math.degrees(sweep_hc), "forward: the TE sweeps forward")
dihedral = math.radians(W["dihedral_deg"])
washout = math.radians(W["washout_deg"])
sec = json.load(open(SECTION))
# Chord-weighted means over the semi-span (linear twist and linear root -> tip section blend): what the whole wing
# sees at zero body alpha. eta = y / semi.
n_eta = 400
etas = [(k + 0.5) / n_eta for k in range(n_eta)]
cw = [cr + (ct - cr) * e for e in etas]
cmean = lambda f: sum(c * f(e) for c, e in zip(cw, etas)) / sum(cw)
i_root = math.radians(W["incidence_deg"])
i_w = note("aero", "mean wing incidence (deg)", math.degrees(cmean(lambda e: i_root - washout * e)), f"root {W['incidence_deg']:+.2f} deg, washout {W['washout_deg']:.2f} deg linear to the tip (NACA P-51B dimension table, source.json), chord-weighted")
i_w = math.radians(i_w)

cg_mac = KIT["cg_fraction_of_mac"]
cg_z_model = mac_le_z + cg_mac * mac
note("balance", "CG (% MAC)", 100 * cg_mac, "kit placeholder balance point (source.json); model z " + f"{cg_z_model:.4f}")

st = g["fuselage_stations"]
fus_w = 2 * max(r[1] for r in st)
fus_d = max(r[2] - r[3] for r in st)
scoop_d = max(-row[2] for row in g["scoop_stations"]) - min(r[3] for r in st)  # extra depth of the belly scoop below the fuselage
fus_len = st[-1][0] - g["spinner"]["tip_z"]
note("fuselage", "max width / depth / length (m)", [fus_w, fus_d, fus_len], f"spinner tip to tail post; scoop adds {scoop_d:.3f} m of depth")

# Horizontal tail: trapezoid, elevator aft of the hinge fraction.
hs = T["stab_half_span"]
crh, cth = T["stab_root_chord"], T["stab_tip_chord"]
Sh = note("tail", "Sh (m2)", 2 * hs * (crh + cth) / 2, "stab + elevators trapezoid through the fuselage")
bh = 2 * hs
lh_ = cth / crh
y_mach = hs / 3 * (1 + 2 * lh_) / (1 + lh_)
mach = 2 / 3 * crh * (1 + lh_ + lh_ * lh_) / (1 + lh_)
xh_ac = T["stab_root_le_z"] + (T["stab_tip_le_z"] - T["stab_root_le_z"]) * y_mach / hs + 0.25 * mach
note("tail", "horizontal ac (model z)", xh_ac, "quarter chord of the stab MAC")
cf_e = note("tail", "elevator chord fraction", 1 - T["elevator_hinge_fraction"], "hinge at a constant chord fraction")

# Vertical tail: fin + rudder side polygon (z, y) above the fuselage top line, dorsal fillet included.
fus_top = lambda z: next(r0[2] + (r1[2] - r0[2]) * (z - r0[0]) / (r1[0] - r0[0]) for r0, r1 in zip(st, st[1:]) if r0[0] <= z <= r1[0])
z_post = T["tail_post_z"]  # the side polygon keeps the earlier tail-post corner (P51-24 values unchanged; P51-V14)
fin_top_te = T["fin_top_le_z"] + T["fin_top_chord"]
fin = [(T["dorsal_start_z"], fus_top(T["dorsal_start_z"])), (T["fin_root_le_z"], fus_top(T["fin_root_le_z"]) + 0.06),
       (T["fin_top_le_z"], T["fin_top_y"]), (fin_top_te, T["fin_top_y"]), tuple(T["rudder_te_bottom"]), (z_post, T["rudder_te_bottom"][1])]
Sv, fin_cz, fin_cy = shoelace(fin)
note("tail", "Sv (m2)", Sv, "fin (with dorsal fillet) + rudder side polygon")
# P51-24: the rudder's aerodynamic hinge. The earlier tail post (geometry tail_post_z) is an unmeasured
# constant that leaves 7.2 ft2 of rudder; the production P-51D rudder is 10.41 ft2 of the 20.02 ft2 vertical tail (fin 9.61,
# NACA RM L6J25 / MR L-566 dimension tables). Solve the hinge so the measured full-size tail silhouette aft of it has that
# area; it then reproduces the published 26 in maximum chord and 74 in span within about 1 in and 3 in.
RUDDER_AREA_FT2 = 10.41
_up, _lo = src["full_size"]["tail"]["upper_outline"], src["full_size"]["tail"]["lower_outline"]


def _outline_y(pts, z):
    if z <= pts[0][0]:
        return pts[0][1]
    for (z0, y0), (z1, y1) in zip(pts, pts[1:]):
        if z0 <= z <= z1:
            return y0 + (y1 - y0) * (z - z0) / (z1 - z0)
    return pts[-1][1]


def _area_aft(zh, n=4000):
    z_end = min(_up[-1][0], _lo[-1][0])
    h = (z_end - zh) / n
    return sum(max(0.0, _outline_y(_up, zh + (i + 0.5) * h) - _outline_y(_lo, zh + (i + 0.5) * h)) * h for i in range(n))


_lo_h, _hi_h = 6.0, 6.8
for _ in range(60):
    _mid = 0.5 * (_lo_h + _hi_h)
    _lo_h, _hi_h = (_mid, _hi_h) if _area_aft(_mid) > RUDDER_AREA_FT2 * (12 * IN) ** 2 else (_lo_h, _mid)
z_rudder_aero = note("tail", "rudder aerodynamic hinge (model z)", 0.5 * (_lo_h + _hi_h) * g["scale"]["factor"],
                     f"full-size {0.5 * (_lo_h + _hi_h):.3f} m: the measured silhouette aft of it is the NACA production rudder area {RUDDER_AREA_FT2} ft2; the visual model hinges its rudder here (P51-V14); the earlier tail post {z_post:.4f} (unmeasured) left {_area_aft(z_post / g['scale']['factor']) / (12 * IN) ** 2:.1f} ft2")
# P51-V14: the visual hinge (source.json, written by apply_metrology.py) must be this solved hinge.
assert abs(T["rudder_hinge_z"] - z_rudder_aero) < 5e-4, f"visual rudder hinge {T['rudder_hinge_z']} differs from the aerodynamic hinge {z_rudder_aero:.4f}"
rud = [(z_rudder_aero, T["fin_top_y"]), (fin_top_te, T["fin_top_y"]), tuple(T["rudder_te_bottom"]), (z_rudder_aero, T["rudder_te_bottom"][1])]
Sr, _, _ = shoelace(rud)
cf_r = note("tail", "rudder area fraction", Sr / Sv, "exposed side polygon aft of the aerodynamic hinge (P51-24); used as its chord fraction")
h_v = T["fin_top_y"] - T["rudder_te_bottom"][1]
fin_le_at = lambda y: T["fin_root_le_z"] + (T["fin_top_le_z"] - T["fin_root_le_z"]) * (y - fin[1][1]) / (T["fin_top_y"] - fin[1][1])
xv_ac = fin_le_at(fin_cy) + 0.25 * (Sv / h_v)
note("tail", "fin ac (model z, y)", [xv_ac, fin_cy], "LE at the area-centroid height + 1/4 of the mean chord")

# --- Lift slopes, downwash, neutral point ----------------------------------------------------------------------
kappa = note("aero", "section lift slope / 2pi", 0.86, "NACA 66(2)-415 at Re 0.7-1.0e6: 0.093-0.095 /deg (Loftin & Smith, NACA TN 1945, ntrs.nasa.gov/citations/19930082618); the NAA 45-100 is a 6-series-type laminar section; the full-size section measured 0.111 /deg at Re 13e6 (NACA MR 1943), the low Re lowers it")
CLa_w = note("aero", "CLa wing (1/rad)", helmbold(AR, kappa, sweep_hc) * math.cos(dihedral) ** 2, "Helmbold/DATCOM x cos2(dihedral)")
AR_h = bh * bh / Sh
CLa_h = note("aero", "CLa horizontal (1/rad)", helmbold(AR_h, 0.9), f"Helmbold, AR {AR_h:.2f}")
eta_h = note("aero", "tail dynamic pressure ratio", 0.9, "estimated baseline free-stream ratio for coefficient derivation; runtime adds a separate propeller tail-slipstream increment (P51-12)")
deps = note("aero", "d(eps)/d(alpha)", 2 * CLa_w / (math.pi * AR), "elliptic-wing downwash estimate")
slope_h = note("aero", "effective tail slope (1/rad)", CLa_h * eta_h * (1 - deps), "CLa_h eta (1 - deps/dalpha)")
CLa = note("aero", "CLa airplane (1/rad)", CLa_w + slope_h * Sh / S, "wing + tail (wing-body interference ~1 for d/b 0.08)")
# FWU-33: split elevator camber (BG-05d law). The fraction of the elevator's effect that acts as camber and so keeps
# working past the tail's stall; chosen by research/fixed-wing-unification/tail_camber_scan.gd on this tail's own free
# slope, tau, limits and 15 deg throw (docs/research/fixed-wing-unification/FWU-33-p51-jet.md).
ELEVATOR_CAMBER_FRACTION = note("tail", "elevator camber fraction", 0.6, "FWU-33: split-camber elevator (BG-05d); 0.5 is the first tenth with positive small-signal dCN/ddelta from 0 to 33 deg incidence on this tail (+0.063 /rad), 0.6 the first with no installed reversal in either direction (the installed grid of 48 states shows 0 reversals at 0.6 against 2 down-elevator at 0.5 and 19 up and 23 down at 0), docs/research/fixed-wing-unification/FWU-33-p51-jet.md")

x_qc_root = (qc(0) - g["spinner"]["tip_z"]) / fus_len
x_ac_w = mac_le_z + 0.25 * mac
arp_y = W["chord_plane_y"]
NP_GLIDE = 0.342  # stick-fixed, power-off glide neutral point (% MAC / 100)


def neutral_point(k_f):
    """Neutral point (model z) for a fuselage + nacelle term k_f (Raymer's K_fus, per deg)."""
    dx = k_f * fus_w ** 2 * fus_len / (mac * S) * 180 / math.pi / CLa_w * mac
    x_a = x_ac_w - dx
    cma = -slope_h * Sh / S * (xh_ac - x_a) / c_ref
    return x_a - cma / CLa * c_ref, x_a, dx


lo_k, hi_k = 0.0, 0.1
for _ in range(80):
    mid_k = 0.5 * (lo_k + hi_k)
    lo_k, hi_k = (mid_k, hi_k) if neutral_point(mid_k)[0] > mac_le_z + NP_GLIDE * mac else (lo_k, mid_k)
K_f = note("aero", "K_fus (per deg)", 0.5 * (lo_k + hi_k),
           f"CALIBRATED hypothesis: the fuselage, belly scoop and windmilling-propeller term puts the power-off neutral point at the full-size airplane's measured stick-fixed glide value, {100 * NP_GLIDE:.1f} % MAC (NACA XP-51 flying-qualities report 1942, Table II, ntrs.nasa.gov/citations/19930092575; cruise 30.8, climb 30.6 % with power). Raymer Fig. 16.14 gives 0.005-0.015 for a wing at {100 * x_qc_root:.0f} % of the body. Geometric scaling does not establish Reynolds similarity or the RC neutral point; model-scale stability measurements are missing")
_, x_arp, dx_f = neutral_point(K_f)
note("aero", "wing-body ac = ARP (model z)", x_arp, f"wing ac at 25 % MAC {x_ac_w:.4f}, fuselage moves it {dx_f * 1000:.1f} mm forward")
l_h = xh_ac - x_arp
Cma = note("aero", "Cma about ARP (1/rad, c_ref)", -slope_h * Sh / S * l_h / c_ref, "tail only: the ARP is the wing-body ac")
Cma_cg = Cma + CLa * (cg_z_model - x_arp) / c_ref
x_np = x_arp - Cma / CLa * c_ref
sm = note("aero", "static margin at the kit CG (% MAC)", 100 * (x_np - cg_z_model) / mac, f"neutral point at model z {x_np:.4f} ({100 * (x_np - mac_le_z) / mac:.1f} % MAC)")
note("aero", "Cma about the CG (1/rad, c_ref)", Cma_cg, "what the pilot feels")

# Camber: thin-airfoil integrals over the REAL root and tip camber lines (research/p51/p51-13/section.json), blended
# linearly root -> tip and chord-weighted. Thin-airfoil Cm_ac overestimates measured values of aft-loaded 6-series
# sections by ~20 % (66(2)-415: -0.065 measured at Re 0.7-1e6 in NACA TN 1945 vs -0.083 for its a = 1.0, cli 0.4 mean
# line), so x 0.8.
rs_, ts_ = sec["root"], sec["tip"]
alpha0 = note("aero", "wing zero-lift angle (deg)", cmean(lambda e: rs_["alpha0_deg"] + (ts_["alpha0_deg"] - rs_["alpha0_deg"]) * e),
              f"thin-airfoil over the UIUC NAA 45-100 camber lines: root {rs_['alpha0_deg']:.2f}, tip {ts_['alpha0_deg']:.2f} deg (section.json)")
cm_ac = note("aero", "section Cm_ac", 0.8 * cmean(lambda e: rs_["cm_ac"] + (ts_["cm_ac"] - rs_["cm_ac"]) * e),
             f"thin-airfoil root {rs_['cm_ac']:.4f}, tip {ts_['cm_ac']:.4f} (aft-loaded camber) x 0.8 (theory/measured, NACA TN 1945)")
CL0_w = CLa_w * (i_w - math.radians(alpha0))
eps0 = 2 * CL0_w / (math.pi * AR)
i_h = math.radians(T["stab_incidence_deg"])
inc_geo = note("aero", "tail geometric effective incidence (rad)", (i_h - eps0) / (1 - deps), "(i_h - eps0) / (1 - deps/dalpha) with the +2 deg leading-edge-up stabilizer setting: the local tail model sees body alpha; P51-19 adds a calibrated local-flow correction below")


def zero_alpha_terms(inc):
    """CL0 and Cm0 about the ARP for an effective tail incidence inc (rad)."""
    return CL0_w + slope_h * Sh / S * inc, cm_ac * mac / c_ref - slope_h * Sh / S * l_h / c_ref * inc


note("aero", "CL0, Cm0 geometric (before P51-19)", list(zero_alpha_terms(inc_geo)), "wing at its mean incidence with camber + tail at zero body alpha; the geometric tail trims 4-5 deg of up elevator away from the full-size flight data")

# Controls (kit placeholder throws, degrees).
# Throws (P51-09): degrees, high rate, from the Hangar 9 Mustang 1.50 manual (80 in; astramodel.cz/manualy/hangar9/
# hangar9_mustang_150.pdf, read 2026-10-06): aileron 18, elevator 15, rudder 30 deg; full-size P-51D rudder +-30 deg (NACA
# RM L6J25). The millimetre throws of the 60cc and Top Flite manuals convert to the same range on our chords.
THROWS_DEG = {"aileron": 18.0, "elevator": 15.0, "rudder": 30.0}
LOW_THROWS_DEG = {"aileron": 14.0, "elevator": 12.0, "rudder": 20.0}  # the same manual's low rates (D6e)
THROWS_SRC = "Hangar 9 Mustang 1.50 (80 in) manual, high rate (low: aileron 14, elevator 12, rudder 20 deg); full-size P-51D rudder +-30 deg (NACA RM L6J25, ntrs.nasa.gov/citations/20050019329)"
throws = {k: note("controls", f"{k} (deg)", v, THROWS_SRC) for k, v in THROWS_DEG.items()}
k_flap = note("controls", "flap effectiveness correction", 0.8, "estimated: real/thin-airfoil effectiveness with gap and large throws (DATCOM range 0.6-0.9)")
tau_e = flap_tau(cf_e) * k_flap
ce_h = note("controls", "elevator effectiveness (local)", tau_e / (1 - deps), f"tau {tau_e:.3f} / (1 - deps/dalpha)")
CLde = note("aero", "CLde (1/rad)", slope_h * ce_h * Sh / S, "")
Cmde = note("aero", "Cmde (1/rad)", -CLde * l_h / c_ref, "")

chord = lambda y: cr + (ct - cr) * y / semi
cf_a = W["aileron_chord_fraction"]
y1, y2 = W["aileron_inner"], min(W["aileron_outer"], semi)
n_int = 400
ys = [y1 + (y2 - y1) * (k + 0.5) / n_int for k in range(n_int)]
dy = (y2 - y1) / n_int
int_c = sum(chord(y) for y in ys) * dy
int_cy = sum(chord(y) * y for y in ys) * dy
tau_a = note("controls", "aileron tau", flap_tau(cf_a) * k_flap, f"chord fraction {cf_a:.3f}")
CLda_each = CLa_w * tau_a * int_c / S
# P51-27: opposite incidence on the two halves induces more downwash than the symmetric loading behind CLa_w. FWU-38 put
# that into Clp; the aileron and dihedral strip integrals need the same lattice's factor for their own incidence shapes.
_wing_planform = [(0.0, cr), (semi, ct)]
f_aileron = note("aero", "antisymmetric factor, aileron", antisymmetric_factor(b, _wing_planform, lambda y: float(y1 <= y <= y2), kappa=kappa), "P51-27: kappa-Weissinger lattice over strip, incidence step on the aileron span")
Clda = -f_aileron * CLa_w * tau_a * int_cy / (S * b)
note("aero", "Clda_right (1/rad)", Clda, "strip theory x the antisymmetric factor (P51-27); rudder-fixed rolls against the XP-51 and P-51H in P51-27")

# --- Inventory (le frame) ---------------------------------------------------------------------------------------
fw = g["firewall_z"]  # scaled full-size firewall: cowl/fuselage split only
rc_fw = g["spinner"]["back_z"] + 0.25  # the model's engine box: a 120 cc twin on standoffs is ~0.25 m long from the spinner back
cp_y = W["chord_plane_y"]
aileron_mid = (W["aileron_inner"] + W["aileron_outer"]) / 2
flap_mid = (W["flap_inner"] + W["flap_outer"]) / 2
elevator_half_spacing = 0.30 / 2  # retain the former paired-box half-width; root mounting is inferred, not measured
gear_half_track = GEAR["track"] / 2
spinner_d_in = 2 * g["spinner"]["radius"] / IN
# CR-22b: which inventory items carry energy (crash fire/smoke presentation only).
ENERGY_SOURCES = {"fuel (half tank)": "gasoline"}
items = [
    ("engine DA-120 with ignition module", 2.45, "manual", "DA-120: 2300 g engine, 2445 g with ignition (toni-clark.com/en/da-120); DLE-120 2.78-2.90 kg complete", le(g["spinner"]["back_z"] + 0.13), [0.16, 0.30, 0.16], "estimated", "crankshaft on the thrust line, crankcase ~0.13 m behind the spinner back", "engine_main"),
    ("mufflers / canisters (2)", 0.60, "estimated", "two in-cowl canister mufflers for a 120 cc twin", le(g["spinner"]["back_z"] + 0.20, -0.07), [0.25, 0.20, 0.08], "estimated", "under the cylinders inside the cowl", "muffler_pair"),
    (f"propeller 4-blade {KIT['propeller']['diameter_in']:.0f}x{KIT['propeller']['pitch_in']:.0f}", 0.43, "manual", "Biela 26x12 4-blade CFK semi-scale: 428 g (pp-rc.de product page, read 2026-10-06)", le(PROP["z"]), [0.02, PROP["diameter"], PROP["diameter"]], "measured", "propeller plane from geometry.json", "propeller_main"),
    (f"spinner {spinner_d_in:.1f} in aluminium with backplate", 0.35, "estimated", "machined aluminium spinner of this diameter", le(g["spinner"]["back_z"] - 0.06), [0.17, 0.15, 0.15], "measured", "spinner from geometry.json", "spinner_main"),
    ("engine standoffs / mount and bolts", 0.25, "estimated", "aluminium standoffs on a plywood firewall", le(rc_fw - 0.03), None, "estimated", "on the model's firewall", "engine_mount"),
    ("cowl (fiberglass) with dummy exhausts", 0.60, "estimated", "fiberglass cowl of a 2.5 m warbird", le((g["spinner"]["back_z"] + g["cowl_rear_z"]) / 2, 0.0), [g["cowl_rear_z"] - g["spinner"]["back_z"], fus_w, fus_d], "measured", "between the spinner back and the cowl rear (geometry.json)", "cowl_main"),
    ("fuel tank 1 l (empty) with lines", 0.20, "estimated", "gasoline tank with clunk and lines", le(rc_fw + 0.10, -0.02), None, "estimated", "behind the model's firewall", "fuel_tank"),
    ("fuel (half tank)", FUEL_KG, "derived", f"FUEL-05c: half of the 1 l tank x {fuel_registry.blend_source(GAS_BLEND)}; authored reference fuel for finite gasoline_bsfc_v1 consumption", le(rc_fw + 0.10, -0.02), [0.16, 0.10, 0.0625], "estimated", "same as the tank; uniform liquid box holding the 1 l capacity", "fuel_flight"),
    ("ignition battery 2S LiFe", 0.15, "estimated", "1500-2100 mAh LiFe pack", le(rc_fw + 0.03, -0.08), None, "estimated", "below the tank, as far forward as the cowl allows", "ignition_battery"),
    ("receiver batteries 2S LiFe (2)", 0.30, "estimated", "two 2100 mAh LiFe packs (redundant)", le(rc_fw + 0.06, -0.09), None, "estimated", "forward fuselage floor, next to the ignition pack (warbird practice: everything heavy forward)", "receiver_batteries"),
    ("receiver, switches, power distribution", 0.12, "estimated", "receiver, two switches, harnesses", le(0.25, -0.05), None, "estimated", "under the cockpit floor", "receiver_radio"),
    ("aileron servo left", 0.08, "estimated", "one of two estimated 20-25 kg·cm servos (~80 g each)", le(0.12, cp_y, -aileron_mid), [0.03, 0.02, 0.04], "estimated", f"one servo at the aileron span midpoint y = -({W['aileron_inner']:.4f} + {W['aileron_outer']:.4f})/2 m; individual servo envelope estimated", "servo_aileron_left"),
    ("aileron servo right", 0.08, "estimated", "one of two estimated 20-25 kg·cm servos (~80 g each)", le(0.12, cp_y, aileron_mid), [0.03, 0.02, 0.04], "estimated", f"one servo at the aileron span midpoint y = +({W['aileron_inner']:.4f} + {W['aileron_outer']:.4f})/2 m; individual servo envelope estimated", "servo_aileron_right"),
    ("flap servo left", 0.08, "estimated", "one of two estimated 20-25 kg·cm servos (~80 g each)", le(0.30, cp_y, -flap_mid), [0.03, 0.02, 0.04], "estimated", f"one servo at the flap span midpoint y = -({W['flap_inner']:.4f} + {W['flap_outer']:.4f})/2 m; individual servo envelope estimated", "servo_flap_left"),
    ("flap servo right", 0.08, "estimated", "one of two estimated 20-25 kg·cm servos (~80 g each)", le(0.30, cp_y, flap_mid), [0.03, 0.02, 0.04], "estimated", f"one servo at the flap span midpoint y = +({W['flap_inner']:.4f} + {W['flap_outer']:.4f})/2 m; individual servo envelope estimated", "servo_flap_right"),
    ("elevator servo left", 0.08, "estimated", "one of two estimated tail servos (~80 g each)", le(T["stab_root_le_z"] - 0.05, T["stab_y"], -elevator_half_spacing), [0.04, 0.02, 0.04], "estimated", "one servo near the left stabilizer root; ±0.15 m retains the former 0.30 m paired-box half-width; mounting station is inferred, not measured", "servo_elevator_left"),
    ("elevator servo right", 0.08, "estimated", "one of two estimated tail servos (~80 g each)", le(T["stab_root_le_z"] - 0.05, T["stab_y"], elevator_half_spacing), [0.04, 0.02, 0.04], "estimated", "one servo near the right stabilizer root; ±0.15 m retains the former 0.30 m paired-box half-width; mounting station is inferred, not measured", "servo_elevator_right"),
    ("rudder servo and pull-pull", 0.10, "estimated", "one servo with cables", le(0.55, -0.02), None, "estimated", "aft of the cockpit", "servo_rudder"),
    ("throttle, choke servos and linkage", 0.08, "estimated", "two small servos", le(rc_fw + 0.05, 0.02), None, "estimated", "behind the model's firewall", "servo_throttle_choke"),
    ("main gear assembly left", 1.00, "estimated", "half of estimated 2.00 kg paired retract/strut/wheel/door inventory", le(GEAR["main_axle"][0], (GEAR["main_axle"][1] + cp_y) / 2, -gear_half_track), [0.12, 0.10, cp_y - GEAR["main_axle"][1]], "estimated", f"left assembly lateral center -track/2 = -{gear_half_track:.4f} m from geometry.json; x/z retain the estimated combined mid-strut center; individual envelope estimated", "gear_main_left"),
    ("main gear assembly right", 1.00, "estimated", "half of estimated 2.00 kg paired retract/strut/wheel/door inventory", le(GEAR["main_axle"][0], (GEAR["main_axle"][1] + cp_y) / 2, gear_half_track), [0.12, 0.10, cp_y - GEAR["main_axle"][1]], "estimated", f"right assembly lateral center +track/2 = +{gear_half_track:.4f} m from geometry.json; x/z retain the estimated combined mid-strut center; individual envelope estimated", "gear_main_right"),
    ("tail wheel assembly (retractable)", 0.20, "estimated", "retractable tail wheel unit", le(GEAR["tail_axle"][0], GEAR["tail_axle"][1] + 0.04), None, "measured", "geometry.json tail axle", "gear_tail"),
    ("wing panel, left, sheeted, with flap and aileron", 2.00, "estimated", "built-up sheeted/glassed 1.25 m panel of a 2.5 m warbird ARF (wings 4-5 kg a pair)", le(mac_le_z + 0.42 * mac, cp_y, -y_mac), [mac, semi, 0.07], "derived", "42 % MAC at the MAC span station", "wing_left"),
    ("wing panel, right, sheeted, with flap and aileron", 2.00, "estimated", "same as the left panel", le(mac_le_z + 0.42 * mac, cp_y, y_mac), [mac, semi, 0.07], "derived", "42 % MAC at the MAC span station", "wing_right"),
    ("wing tube and bolts", 0.35, "estimated", "aluminium or carbon wing joiner", le(0.17, cp_y), [0.04, 0.6, 0.04], "estimated", "main spar", "wing_joiner"),
    ("fuselage front (engine box to cockpit rear), covered", 1.80, "estimated", "lite-ply/balsa box with doublers, glassed", le(0.20, -0.02), [1.0, fus_w, fus_d], "estimated", "from the stations in geometry.json", "fuselage_front"),
    ("belly scoop (fiberglass)", 0.35, "estimated", "moulded scoop", le(0.70, -0.18), [0.5, 0.15, 0.12], "measured", "scoop stations in geometry.json", "belly_scoop"),
    ("fuselage rear and turtle deck, covered", 1.00, "estimated", "balsa sides and stringered deck", le(1.05, 0.02), [0.9, 0.18, 0.2], "estimated", "from the stations in geometry.json", "fuselage_rear"),
    ("canopy, frame and pilot", 0.35, "estimated", "blown canopy with frame; 1/4.5 WWII pilot bust", le(0.62, 0.17), None, "measured", "pilot block in geometry.json", "canopy_pilot"),
    ("stabilizer and elevators, covered", 0.65, "estimated", "sheeted built-up stab", le(T["stab_root_le_z"] + 0.45 * crh, T["stab_y"]), [crh, bh, 0.025], "measured", "stab from geometry.json", "horizontal_tail"),
    ("fin and rudder, covered", 0.35, "estimated", "sheeted built-up fin", le(fin_cz, fin_cy), [0.3, 0.02, h_v], "derived", "area centroid of the fin polygon", "vertical_tail"),
    ("pushrods, horns, cowl fasteners, hardware", 0.35, "estimated", "clevises, horns, ball links, screws, bolts: rough sum", le(0.6), None, "estimated", "spread along the fuselage", "control_hardware"),
]
# Built weight (P51-09): plan weights (Veich 18-27 kg, Don Smith 112 in 35-40 lb) understate real 1/4-scale P-51s with
# retracts and a 120 cc twin: "easy 50-55 lb" (giantscalenews.com/threads/don-smith-p-51-mustang.10787), Bates "50 lb+";
# the CARF 2.54 m's 15-17 kg dry scaled by span^3 gives 20.5-23 kg. Target 21.5 kg in flight: the airframe items
# (wings, fuselage, tails, cowl, scoop, canopy, hardware) are scaled by one factor; engine, propeller, radio, fuel and
# gear stay as listed. The balancing mass is then solved again.
FLIGHT_MASS = 21.5
STRUCTURE = ("wing panel", "wing tube", "fuselage", "belly scoop", "canopy", "stabilizer", "fin and rudder", "cowl", "pushrods")
is_structure = lambda it: any(it[0].startswith(s) for s in STRUCTURE)
k_total_struct = 1.0
is_fuel = lambda it: it[0] == "fuel (half tank)"
for _ in range(30):
    # FUEL-05c: the kit balance point is met with the tank empty; the fuel still counts toward the flight mass.
    base = sum(i[1] for i in items if not is_fuel(i))
    m_cg = sum(i[1] * i[4][0] for i in items if not is_fuel(i)) / base
    nose_ = m_cg > cg_z_model - LE0
    xb_ = le(g["spinner"]["back_z"] - 0.02)[0] if nose_ else le(T["stab_root_le_z"])[0]
    total = base + base * (cg_z_model - LE0 - m_cg) / (xb_ - (cg_z_model - LE0)) + FUEL_KG
    k_struct = 1 + (FLIGHT_MASS - total) / sum(i[1] for i in items if is_structure(i))
    items = [(i[0], i[1] * k_struct) + i[2:] if is_structure(i) else i for i in items]
    k_total_struct *= k_struct
    if abs(FLIGHT_MASS - total) < 1e-6:
        break
note("balance", "airframe mass (kg)", sum(i[1] for i in items if is_structure(i)), f"airframe items scaled so the flight mass is {FLIGHT_MASS} kg (built 1/4-scale P-51s: 50-55 lb with retracts and 120 cc)")
mass0 = sum(i[1] for i in items if not is_fuel(i))
mom0 = [sum(i[1] * i[4][k] for i in items if not is_fuel(i)) for k in range(3)]
x_target = cg_z_model - LE0
x_cg0 = mom0[0] / mass0
nose = x_cg0 > x_target
xb = le(g["spinner"]["back_z"] - 0.02)[0] if nose else le(T["stab_root_le_z"])[0]
mb = mass0 * (x_target - x_cg0) / (xb - x_target)
ballast_pos = [xb, 0.0, 0.0 if nose else 0.03]
note("balance", "inventory without balancing mass (kg, CG x_aft m)", [mass0, x_cg0], f"target CG x_aft {x_target:.4f}")
note("balance", "balancing mass (kg)", mb, ("nose weight" if nose else "tail weight") + " that puts the CG on the kit's balance point")
items.append(("virtual reference-build balancing mass", mb, "derived",
              f"{SCRIPT}: m = M (x_CG - x0) / (x_ballast - x_CG) for the kit balance point; a virtual reference build, NOT measured hardware or a ballast recommendation",
              ballast_pos, [0.04, 0.04, 0.04], "estimated", "behind the spinner backplate" if nose else "tail post", "ballast_reference"))
dry_mass = mass0 + mb
dry_cg = [sum(i[1] * i[4][k] for i in items if not is_fuel(i)) / dry_mass for k in range(3)]
dry_cg[1] = 0.0  # symmetric build
note("balance", "empty-tank CG (le frame)", dry_cg, "kit balance point with the tank empty (FUEL-05c)")
mass = sum(i[1] for i in items)
cg = [sum(i[1] * i[4][k] for i in items) / mass for k in range(3)]
cg[1] = 0.0  # symmetric build
lo_m, hi_m = KIT["flying_mass_kg"]
note("balance", "flight mass (kg)", mass, f"dry {mass - FUEL_KG:.3f} kg = {(mass - FUEL_KG) / LB:.1f} lb vs kit range {lo_m}-{hi_m} kg")
note("balance", "flight CG (le frame)", cg, "z: below the thrust line by the inventory")


def inertia(pt):
    # Body FRD tensor [Jxx, Jyy, Jzz, Jxy, Jxz, Jyz], matching AircraftData.inertia_about().
    j = [0.0] * 6
    for it in items:
        m, p, s = it[1], it[4], it[5] or [0, 0, 0]
        x, y, z = -(p[0] - pt[0]), p[1] - pt[1], -(p[2] - pt[2])
        j[0] += m * (y * y + z * z) + m * (s[1] ** 2 + s[2] ** 2) / 12
        j[1] += m * (x * x + z * z) + m * (s[0] ** 2 + s[2] ** 2) / 12
        j[2] += m * (x * x + y * y) + m * (s[0] ** 2 + s[1] ** 2) / 12
        j[3] -= m * x * y
        j[4] -= m * x * z
        j[5] -= m * y * z
    return j


note("balance", "Jxx Jyy Jzz Jxy Jxz Jyz (kg m2)", inertia(cg), "estimated component envelopes + parallel axis; full symmetric body FRD tensor")

# --- Spanwise stall (P51-13) ----------------------------------------------------------------------------------------
# Each of the simulation's equal-area strips stalls when its section reaches its own clmax. Additional loading by
# Schrenk (NACA TM 948): c·cl/CL = ½[c + (4S/πb)·sqrt(1 − η²)] (a 40-term lifting line gives the same 1.05 peak at
# η 0.5, research/p51/p51-13/README.md); section clmax from the Reynolds number (NACA TN 1945, 66(2)-415 smooth:
# 3e5 1.00 (extrapolated), 7e5 1.14, 1e6 1.16, 2e6 1.27), minus 0.05 for a painted model's finish (TN 1945: rough
# is ~0.1 lower). The washout adds its basic loading geometrically (strip incidence). Strip i stalls at the wing CL
# CL*_i = clmax_i / (cl/CL)_i; the strips' angle offsets are the twist plus (mean CL* − CL*_i)/CLa_w, zero-mean.
CLMAX_RE = [(3e5, 1.00), (7e5, 1.14), (1e6, 1.16), (2e6, 1.27)]
FINISH = 0.05
clmax_re = lambda re: CLMAX_RE[0][1] if re <= CLMAX_RE[0][0] else next((a[1] + (b_[1] - a[1]) * (re - a[0]) / (b_[0] - a[0]) for a, b_ in zip(CLMAX_RE, CLMAX_RE[1:]) if a[0] <= re <= b_[0]), CLMAX_RE[-1][1])
schrenk = lambda e: 0.5 * ((cr + (ct - cr) * e) + 4 * S / (math.pi * b) * math.sqrt(max(1 - e * e, 0.0))) / (cr + (ct - cr) * e)
n_strips = 3  # physics/aero.gd WING_STATIONS_PER_SIDE
edges = [0.0]
area_h = (cr + ct) / 2  # semi-span area / semi, in eta units
for k in range(1, n_strips):
    target = area_h * k / n_strips  # cr e + (ct - cr) e^2 / 2 = target
    a2 = (ct - cr) / 2
    edges.append((-cr + math.sqrt(cr * cr + 4 * a2 * target)) / (2 * a2))
edges.append(1.0)
strip_eta = []
for e0, e1 in zip(edges, edges[1:]):
    es = [e0 + (e1 - e0) * (k + 0.5) / 200 for k in range(200)]
    strip_eta.append(sum(e * (cr + (ct - cr) * e) for e in es) / sum(cr + (ct - cr) * e for e in es))
V_stall_guess = 14.0
for _ in range(4):
    cl_star = [(clmax_re(V_stall_guess * (cr + (ct - cr) * e) / NU) - FINISH) / schrenk(e) for e in strip_eta]
    CL_max = sum(cl_star) / n_strips
    V_stall_guess = math.sqrt(2 * mass * G0 / (RHO * S * CL_max))
eta_bar = sum(strip_eta) / n_strips
strip_inc = [-washout * (e - eta_bar) + (CL_max - c_) / CLa_w for e, c_ in zip(strip_eta, cl_star)]
for i, (e, c_) in enumerate(zip(strip_eta, cl_star)):
    note("stall", f"strip {i + 1} (root to tip): eta, Re, cl/CL, CL*", [e, V_stall_guess * (cr + (ct - cr) * e) / NU, schrenk(e), c_], "")
note("stall", "strip incidence offsets root to tip (deg)", [math.degrees(x) for x in strip_inc], f"washout part {[round(-W['washout_deg'] * (e - eta_bar), 2) for e in strip_eta]} deg; the most positive strip stalls first")
CL_max = note("aero", "CL_max", CL_max, "mean of three equal-area strip limits from Schrenk loading and the NACA TN 1945 66(2)-415 clmax(Re) table, with a painted-finish decrement; no P-51 model polar")
Vs = note("aero", "1-g stall (m/s)", math.sqrt(2 * mass * G0 / (RHO * S * CL_max)), "flight mass, CL_max")
V_start = note("aero", "start speed (m/s)", round(1.6 * Vs), "1.6 x the 1-g stall, rounded: the trimmed in-air start")
CL_ref = note("aero", "CL_ref", mass * G0 / (0.5 * RHO * V_start ** 2 * S), "level flight at the start speed; CL-dependent cross terms are frozen there")

# --- Lateral-directional ----------------------------------------------------------------------------------------
cg_model_z, cg_model_y = cg[0] + LE0, cg[2]
l_v = xv_ac - cg_model_z
z_v = fin_cy - cg_model_y
AR_v = note("lateral", "fin effective AR", 1.55 * h_v * h_v / Sv, "geometric h2/Sv x 1.55 end-plate factor (fuselage + stab, DATCOM range 1.4-1.7)")
mid_station = next(r for r in st if r[0] >= 0.3 * cr)
z_w = cp_y - (mid_station[2] + mid_station[3]) / 2
sidewash = note("lateral", "(1 + dsigma/dbeta) eta_v", 0.724 + 3.06 * (Sv / S) / 2 + 0.4 * (-z_w) / fus_d + 0.009 * AR,
                "Nelson/DATCOM: 0.724 + 3.06 (Sv/S)/(1 + cos sweep) + 0.4 z_w/d + 0.009 AR (low wing: z_w down positive)")
slope_v = note("lateral", "effective fin slope (1/rad)", helmbold(AR_v, 0.9) * sidewash, "")
tau_r = flap_tau(cf_r) * k_flap
ce_v = note("lateral", "rudder effectiveness (local)", tau_r / sidewash, f"tau {tau_r:.3f} / sidewash factor")
CYb_v = -slope_v * Sv / S
fus_x0_area = 0.8 * fus_w * fus_d
CYb_B = note("lateral", "CYb body (1/rad)", -2 * 1.3 * fus_x0_area / S, "-2 K_i S0/S, K_i 1.3 low wing (DATCOM), S0 0.8 w d")
# FWU-37 (EX-14d method, research/extra-300/ex05): the local model's fuselage crossflow drag area eta c_d S_side, applied
# at the ARP. Side area: the station heights (top to bottom line) from the spinner tip to the tail post, plus the belly
# scoop's depth below the fuselage bottom line over its stations (the inlet lip is a step). Canopy above the station top
# line, gear and the fin (the vertical surface) are left out.
fus_bottom = lambda z: next(r0[3] + (r1[3] - r0[3]) * (z - r0[0]) / (r1[0] - r0[0]) for r0, r1 in zip(st, st[1:]) if r0[0] <= z <= r1[0])
trapezoid = lambda pts: sum(0.5 * (h0 + h1) * (z1 - z0) for (z0, h0), (z1, h1) in zip(pts, pts[1:]))
S_side_fus = trapezoid([(g["spinner"]["tip_z"], 0.0)] + [(r_[0], r_[2] - r_[3]) for r_ in st])
S_side_scoop = trapezoid([(r_[0], max(0.0, fus_bottom(r_[0]) - r_[2])) for r_ in g["scoop_stations"]])
S_side = note("lateral", "fuselage side area, stations / belly scoop (m2)", [S_side_fus + S_side_scoop, S_side_fus, S_side_scoop],
              f"spinner tip to tail post over the station heights; scoop depth below the fuselage bottom line; canopy, gear and fin left out; L/h {fus_len / fus_d:.1f} ({fus_len / max(fus_top(r_[0]) - r_[2] for r_ in g['scoop_stations']):.1f} on the depth through the scoop)")[0]
eta_ap = note("lateral", "crossflow finite-length factor eta", 0.65, "estimated: the Extra's EX-14d Allen-Perkins value at fineness L/h 6.7 (literature value, not in the local files)")
cd_cross = note("lateral", "fuselage crossflow drag coefficient", 1.4, "estimated: Polhamus NASA TR R-29 Fig. 7(a), rounded rectangle r/b 0.2, subcritical, as EX-14d; a circular section gives about 1.2, sharp corners about 1.6")
body_cda = note("lateral", "body crossflow drag area eta c_d S_side (m2)", eta_ap * cd_cross * S_side, "Allen-Perkins: CY_cross = -(eta c_d S_side / S) |sin beta| sin beta at zero alpha (FWU-37)")
# FWU-25: the crossflow force acts at the centroid of the same side profile (uniform eta c_d along the body), as closed
# polygons whose areas equal the strip integrals above: the station top line out and the bottom line back from the
# spinner tip on the thrust line, and the scoop between the fuselage bottom line and its own bottom over its stations.
_fus_poly = [(g["spinner"]["tip_z"], 0.0)] + [(r_[0], r_[2]) for r_ in st] + [(r_[0], r_[3]) for r_ in reversed(st)]
_scoop_poly = [(r_[0], fus_bottom(r_[0])) for r_ in g["scoop_stations"]] + [(r_[0], min(r_[2], fus_bottom(r_[0]))) for r_ in reversed(g["scoop_stations"])]
(_a_f, _zc_f, _yc_f), (_a_s, _zc_s, _yc_s) = shoelace(_fus_poly), shoelace(_scoop_poly)
assert abs(_a_f - S_side_fus) < 1e-12 and abs(_a_s - S_side_scoop) < 1e-12
side_c = note("lateral", "side-area centroid (model z, y)", [(_a_f * _zc_f + _a_s * _zc_s) / S_side, (_a_f * _yc_f + _a_s * _yc_s) / S_side],
              f"area-weighted: stations {S_side_fus:.4f} m2 at ({_zc_f:.4f}, {_yc_f:.4f}), scoop {S_side_scoop:.4f} m2 at ({_zc_s:.4f}, {_yc_s:.4f})")
arm_v_arp = xv_ac - x_arp
CYdr = slope_v * Sv / S * ce_v
Cnb = slope_v * Sv / S * arm_v_arp / b
Cndr = -CYdr * arm_v_arp / b
Cldr = CYdr * (fin_cy - arp_y) / b
Cnb_body_datcom = note("lateral", "Cnb body, DATCOM estimate (1/rad)", -0.001 * 1.4 * 57.3 * (0.6 * fus_len * fus_d / S) * (fus_len / b),
     "estimated DATCOM -K_N K_Rl (S_side/S)(L/b), fuselage only: comparison for the flight-calibrated body term below (P51-25)")
f_dihedral = note("lateral", "antisymmetric factor, dihedral", antisymmetric_factor(b, _wing_planform, lambda y: 1.0, kappa=kappa), "P51-27: kappa-Weissinger lattice over strip, uniform opposite incidence")
Clb_dihedral = note("lateral", "Clb dihedral (1/rad)", -f_dihedral * CLa_w * dihedral * (1 + 2 * lam) / (6 * (1 + lam)), "strip theory -CLa_w Gamma (1 + 2 lambda) / (6 (1 + lambda)) x the antisymmetric factor (P51-27); 5 deg geometric dihedral")
dihedral_low = note("lateral", "Clb low-wing interference (1/rad)", 1.2 * math.sqrt(AR) * (-z_w / b) * (2 * fus_d / b),
                    "DATCOM: 1.2 sqrt(AR) (z_w/b)(2d/b), destabilizing for a low wing")
Clb_wing = note("lateral", "Clb wing sweep/taper at CL_ref (1/rad)", -0.03 * CL_ref, "DATCOM Clb/CL ~ -0.0005/deg for an unswept AR 5.8 taper 0.48 wing (estimated)")
# FWU-39: the runtime takes every authored moment derivative about the ARP and adds r x F of the force derivatives
# (Aero._global_loads). The fin's side force in Clb therefore takes its roll arm from the ARP, as the loader's fin term
# does (research/extra-300/ex05). The rate moments are formed about the flight CG, where the rotation sets each surface's
# incidence, and transferred once to the ARP with the runtime's signs; the force derivatives keep their CG arms.
dx_arp_cg, dz_arp_cg = cg_model_z - x_arp, cg_model_y - arp_y  # body FRD position of the ARP relative to the CG
Clb = Clb_wing + Clb_dihedral + dihedral_low + CYb_v * (fin_cy - arp_y) / b
# FWU-38: the wing and stabiliser roll damping come from the kappa-Weissinger lattice of research/aero/roll_damping.py
# (own lift slope and kappa; the 5 deg dihedral tilts the lattice); the strip form overstated them by 37-47 %.
# The wing strip-drag term follows CD0, below.
Clp_wing = surface_roll_damping(CLa_w, b, S, lam, math.degrees(sweep_qc), math.degrees(dihedral), kappa=kappa)
Clp_tail = refer_to_wing(surface_roll_damping(CLa_h, bh, Sh, lh_, kappa=0.9), surface_area=Sh, surface_span=bh,
                         wing_area=S, wing_span=b, dynamic_pressure_ratio=eta_h)
Clp_fin = 2 * CYb_v * (z_v / b) ** 2
CYp = 2 * CYb_v * z_v / b
CYr = -2 * CYb_v * l_v / b
# FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fin and fuselage terms already do.
alpha_ref = note("lateral", "body angle at CL_ref (rad)", level_angle(CL_ref, CL0_w, CLa_w), "wing alone, because the tail lift is calibrated further down and carries little of the weight; turns the wing's roll and yaw terms from stability to body axes (research/aero/wing_axes.py)")
yaw_factors = induced_yaw(b, _wing_planform, lambda y: float(y1 <= y <= y2), kappa=kappa)
note("lateral", "Cnp per CL, adverse-yaw factor K (stability axes)", list(yaw_factors), "tilted lift and induced drag on the kappa-Weissinger lattice; charts in NASA TN D-6800 figs. 6.4.1-1 and 4.4.2-1")
Clda_body, Cnda = aileron_moments(alpha_ref, CL_ref, yaw_factors, clda=Clda)
tail_q = CLa_h * eta_h * Sh / S
CLq = 2 * tail_q * l_h / c_ref + (0.5 + 2 * (cg_model_z - x_ac_w) / mac) * CLa_w * mac / c_ref
Cmq_cg = -2 * tail_q * (xh_ac - cg_model_z) ** 2 / c_ref ** 2 * 1.1
CLadot = 2 * tail_q * l_h / c_ref * deps
th_a = math.acos(2 * cf_a - 1)
cp_frac = 0.25 + 0.5 * math.sin(th_a) * (1 - math.cos(th_a)) / (2 * (math.pi - th_a + math.sin(th_a)))
x_cp_ail = sum((W["le_z_root"] + le_slope * y + cp_frac * chord(y)) * chord(y) for y in ys) / sum(chord(y) for y in ys)
Cmda = -CLda_each * (x_cp_ail - x_arp) / c_ref

# --- Drag build-up ---------------------------------------------------------------------------------------------
V = V_start
cf_mix = lambda L, lam_frac: lam_frac * 1.328 / math.sqrt(V * L / NU) + (1 - lam_frac) * 0.455 / math.log10(V * L / NU) ** 2.58
exposed_wing = S - fus_w * cr
tc = W["root_thickness_ratio"] * 0.6 + W["tip_thickness_ratio"] * 0.4
scoop_side = sum((r1[0] - r0[0]) * (-(r0[2] + r1[2]) / 2 - 0.1) for r0, r1 in zip(g["scoop_stations"], g["scoop_stations"][1:]))
parts = {
    "wing": cf_mix(mac, 0.3) * (1 + 0.6 / 0.4 * tc + 100 * tc ** 4) * 2.04 * exposed_wing,
    "tails": cf_mix(0.22, 0.3) * 1.10 * 2.03 * (Sh + Sv),
    "fuselage": cf_mix(fus_len, 0.1) * (1 + 60 / (fus_len / fus_d) ** 3 + (fus_len / fus_d) / 400) * (0.85 * 2 * (fus_w + fus_d) * fus_len),
    "belly scoop (wetted + inlet spill)": cf_mix(1.0, 0.1) * 1.3 * (2.5 * scoop_side) + 0.004,
    "gear down: wheels, struts, doors": 0.020,
    "cooling flow, exhausts, cowl leaks": 0.006,
}
GEAR_CDA = note("drag", "gear drag area (m2)", 1.1 * parts["gear down: wheels, struts, doors"], "gear-down item x1.1 excrescences: carried by the retractable-gear module (P51-11b), not CD0")
D_q = (sum(parts.values()) - parts["gear down: wheels, struts, doors"]) * 1.1
CD0 = note("drag", "CD0", D_q / S, f"gear UP (P51-11b: the gear drag area is the retraction module's); skin friction (30 % laminar on surfaces) x form factors (Raymer ch. 12) + scoop + cooling, x1.1 excrescences: " + ", ".join(f"{k} {v:.4f} m2" for k, v in parts.items()))
e_osw = note("drag", "Oswald e", 0.75, "full-size P-51D 0.70-0.75 (Loftin, NASA SP-468: L/D max 14.6 with CD0 0.0163); no measured value")
k_ind = 1 / (math.pi * e_osw * AR)

# FWU-38: wing strip drag turning with the roll flow, -CD_ref (1 + 3 lambda) / (12 (1 + lambda)), at the reference-CG
# trim drag. A couple about the roll axis, so the CG-to-ARP transfer leaves it unchanged.
CD_ref = note("drag", "CD_ref at CL_ref", CD0 + k_ind * (CL_ref - 0.5 * CL0_w) ** 2, "CD0 + k_induced (CL_ref - CL0_w/2)^2, level flight at the start speed, gear up; sets the wing strip-drag term of Clp")
Clp_drag = -CD_ref * (1 + 3 * lam) / (12 * (1 + lam))
wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(alpha_ref, CL_ref, yaw_factors, clp=Clp_wing + Clp_tail + Clp_drag, cnr=-0.25 * 0.03)
Clp_cg = wing_clp + Clp_fin
Clr_cg = wing_clr - 2 * l_v * z_v / b ** 2 * CYb_v
Cnp_cg = wing_cnp - 2 * l_v * z_v / b ** 2 * CYb_v
Cnr_cg = wing_cnr + 2 * (l_v / b) ** 2 * CYb_v - 0.02
# research/aero/rate_moments.py transfers pitch and yaw damping; the roll-rate and roll-axis terms are transferred here.
Clp = Clp_cg + dz_arp_cg * CYp / b
Clr = Clr_cg + dz_arp_cg * CYr / b
Cnp = Cnp_cg - dx_arp_cg * CYp / b
Cmq, Cnr = rate_moments_at_arp(cmq_cg=Cmq_cg, cnr_cg=Cnr_cg, clq=CLq, cyr=CYr, cg_aft_of_arp=dx_arp_cg, chord=c_ref, span=b)

# P51-25: the destabilizing body (fuselage, spinner, canopy, propeller) yaw, calibrated to the P-51D's steady sideslips.
# NACA RM L6J25 Table I (production tail, clean, +-1 deg): rudder per sideslip 0.46 / 0.55 / 0.31 at 103 / 200 / 350 mph.
# The 200 mph value is used (closest to the model's flight CL; the report notes that its slopes are approximate). The
# coefficients are about the ARP; the airplane balances moments about its CG, where the runtime adds r x F (Aero.
# _global_loads): side force dFy/dbeta = qS (CYb - CD) and dFy/ddr = qS CYdr act at rx = CG - ARP (aft) and rz (CG above
# the ARP is negative). Aileron side force is zero. The attached steady sideslip [Clda Cldr; Cnda Cndr]_cg [da; dr] =
# -beta [Clb; Cnb]_cg is linear in Cnb, so one solve fixes the total; rudder (P51-24) and aileron power (P51-25 roll
# check) are already validated against flight data.
RUDDER_PER_SIDESLIP = 0.55
Cnb_fin = Cnb
_rx = cg_model_z - x_arp  # CG aft of the ARP (m), body x forward is -le z
_rz = -(arp_y - cg[2])  # body z (down) of the ARP relative to the CG
_CD_ref = CD_ref
_CY_beta = CYb_v + CYb_B - _CD_ref  # wind-axis side force and drag rotated into body y
_Clb_cg, _Cldr_cg = Clb - _rz / b * _CY_beta, Cldr - _rz / b * CYdr
_Cndr_cg = Cndr + _rx / b * CYdr
_cl_da, _cn_da = 2 * Clda_body, 2 * Cnda  # per unit antisymmetric aileron (right +x, left -x), as in the data
_det = _cl_da * _Cndr_cg - _Cldr_cg * _cn_da
_rudder_per_beta = lambda cnb: (_cl_da * (cnb + _rx / b * _CY_beta) - _cn_da * _Clb_cg) / _det
note("lateral", "rudder per sideslip, fin-only Cnb (deg/deg)", abs(_rudder_per_beta(Cnb_fin)), f"attached-oracle steady sideslip about the CG (ARP {_rx * 1000:.0f} mm ahead, {_rz * 1000:.0f} mm below; CD {_CD_ref:.4f} at CL_ref); XP-51 cruise about 0.85 (NACA MR L-566 Fig. 39), P-51D 0.31-0.55 (RM L6J25 Table I)")
Cnb = (math.copysign(RUDDER_PER_SIDESLIP, _rudder_per_beta(Cnb_fin)) * _det + _cn_da * _Clb_cg) / _cl_da - _rx / b * _CY_beta
Cnb_body = note("lateral", "Cnb body, flight-calibrated (1/rad)", Cnb - Cnb_fin,
                f"CALIBRATED (P51-25): total Cnb {Cnb:.4f} about the ARP ({Cnb + _rx / b * _CY_beta:.4f} about the CG) gives {RUDDER_PER_SIDESLIP} deg rudder per deg sideslip (P-51D, RM L6J25, 200 mph); fin {Cnb_fin:.4f}; the DATCOM fuselage estimate {Cnb_body_datcom:.4f} supplies {Cnb_body_datcom / (Cnb - Cnb_fin):.0%}, the rest lumps spinner, bubble canopy and propeller-in-yaw. Munk-type couple in the local model, faded over the declared sideslip blend")


# D11-R1: match the authored roll derivative through the current induced-flow map.
wing_ail_eff = derive_effectiveness(S, b, CLa, slope_h * Sh / S, Clda, (cr, ct))


# --- Propeller: blade-element / momentum model (research/p51/p51-06/bem.py), calibrated on Mejzlik tables -------
sys.path.insert(0, str(ROOT / "research/p51/p51-06"))
from bem import bem_tables  # noqa: E402


calib = json.load(open(ROOT / "research/p51/p51-06/calibration.json"))
mejz = json.load(open(ROOT / "research/p51/p51-06/mejzlik_26x12.json"))
ct_table, cp_table = bem_tables(PROP["diameter"], PROP["pitch"], PROP["blades"], PROP["blade"]["chord_fraction_of_radius"],
                                pitch_factor=calib["pitch_factor"], chord_factor=calib["chord_factor"], j_max=1.6)
Ct0, Cp0 = ct_table[0][1], cp_table[0][1]
note("propulsion", "BEM calibration (pitch x, chord x, rms)", [calib["pitch_factor"], calib["chord_factor"], calib["rms_relative_error"]],
     "fitted to Mejzlik's manufacturer-simulated 26x12 2-blade and 3-blade tables together (research/p51/p51-06/fit_mejzlik.py); the 4-blade is the calibrated model's prediction (no 4-blade gas datasheet exists)")
note("propulsion", "BEM Ct0 / Cp0 / J at zero thrust", [Ct0, Cp0, next(r[0] for r in ct_table if r[1] <= 0)], f"4-blade {KIT['propeller']['diameter_in']:.0f}x{KIT['propeller']['pitch_in']:.0f}")

# --- Engine (shaft balance, P51-06) -----------------------------------------------------------------------------------
# Full-throttle torque shape of a carburetted two-stroke twin (x = rpm / 6900): estimated, no DA-120 dyno curve is
# published (desertaircraft.com gives 11.7 hp and 1300-6900 rpm only; UST magazine: the DA family has a flat, high
# torque curve). Level set by a secondary reported anchor: a 28x10 turns 6550 rpm static on a DA-120 (Falcon spec;
# Mejzlik 28x10 6400-6850, DLE-120 6350-6450), where Mejzlik's 28x10 static Cp 0.0238 absorbs the engine's power.
TORQUE_SHAPE = [(0.0, 0.70), (0.2, 0.75), (0.4, 0.85), (0.6, 0.95), (0.75, 1.0), (0.9, 0.97), (1.0, 0.92), (1.1, 0.80), (1.25, 0.55), (1.4, 0.25)]
N_REF = 6900.0
shape = lambda rpm: next((a[1] + (b_[1] - a[1]) * (rpm / N_REF - a[0]) / (b_[0] - a[0]) for a, b_ in zip(TORQUE_SHAPE, TORQUE_SHAPE[1:]) if a[0] <= rpm / N_REF <= b_[0]), TORQUE_SHAPE[-1][1])
anc = mejz["anchor_28x10_2B"]
n_anchor = anc["static_rpm_on_DA120"] / 60
P_anchor = note("propulsion", "installed power at 6550 rpm (W)", anc["static_Cp"] * RHO * n_anchor ** 3 * anc["diameter_m"] ** 5,
                "Mejzlik 28x10 static Cp 0.0238 at a secondary reported 6550 rpm static on a DA-120; no retained instrumented test record (" + anc["static_rpm_source"] + ")")
Q0 = P_anchor / (shape(anc["static_rpm_on_DA120"]) * 2 * math.pi * n_anchor)
power_curve = [[float(r), Q0 * shape(r) * 2 * math.pi * r / 60] for r in range(1000, 9001, 500)]
P_peak = note("propulsion", "installed peak power (W)", max(p_[1] for p_ in power_curve),
              f"at {max(power_curve, key=lambda p_: p_[1])[0]:.0f} rpm; the catalogue's 11.7 hp ({11.7 * 745.7:.0f} W) is {100 * (11.7 * 745.7 / max(p_[1] for p_ in power_curve) - 1):.0f} % higher (stock mufflers and cowl installation vs the maker's rating)")
FRICTION = [0.5, 0.14]  # N·m, N·m per 1000 rpm: ~12 % of the brake torque at 6900 rpm (YASim uses 8 %, research synthesis 10-15 %)
q_fric = lambda rpm: FRICTION[0] + FRICTION[1] * rpm / 1000
IDLE_RPM = 1400.0  # static idle (DA-120 range starts at 1300; a reliable idle with a large propeller sits a little above)
q_prop_static = lambda rpm: Cp0 * RHO * (rpm / 60) ** 2 * PROP["diameter"] ** 5 / (2 * math.pi)
idle_power = note("propulsion", "idle admitted power (W)", (q_prop_static(IDLE_RPM) + q_fric(IDLE_RPM)) * 2 * math.pi * IDLE_RPM / 60,
                  f"closed throttle: holds the propeller at {IDLE_RPM:.0f} rpm static against its torque plus friction")
peak_ind = max(p_[1] + q_fric(p_[0]) * 2 * math.pi * p_[0] / 60 for p_ in power_curve)
# Static full-throttle rpm: brake torque = propeller torque.
lo, hi = 1000.0, 8000.0
for _ in range(80):
    mid = 0.5 * (lo + hi)
    lo, hi = (mid, hi) if Q0 * shape(mid) > q_prop_static(mid) else (lo, mid)
rpm_static = note("propulsion", "static rpm", 0.5 * (lo + hi), "full-throttle torque meets the 4-blade's static torque")
n_static = rpm_static / 60
thrust_static = Ct0 * RHO * n_static ** 2 * PROP["diameter"] ** 4
note("propulsion", "static thrust (N, kgf) and thrust/weight", [thrust_static, thrust_static / G0, thrust_static / (mass * G0)],
     "research estimate for a 4-blade 26x12 on a DA-120: 5000-5400 rpm, ~25 kgf (P51-09)")
# Rotating inertia: Mejzlik's per-blade estimates (26x12 2B 7.16e-3, 3B 1.42e-2 kg m2) x 4, the spinner shell and the
# crankshaft with the ignition flywheel.
blade_j = (mejz["props"]["26x12 2B GAS"]["inertia_kgm2"] / 2 + mejz["props"]["26x12 3B GAS N"]["inertia_kgm2"] / 3) / 2
rotor_j = note("propulsion", "rotating inertia (kg m2)", 4 * blade_j + 0.35 * (g["spinner"]["radius"] * 0.8) ** 2 / 2 + 0.002,
               "4 x Mejzlik's mean per-blade inertia (26x12 2B/3B datasheets) + aluminium spinner shell + crank and flywheel 0.002 (estimated)")

# --- Slipstream on the tail (E0b first slice, P51-12) -------------------------------------------------------------
# Geometry only here; the wake itself (momentum theory, swirl) is computed in the simulation (physics/slipstream.gd).
hub = le(PROP["z"])  # propeller disc centre on the thrust line
x_fin = xv_ac
fin_root_y = fus_top(x_fin)  # the fuselage blocks the wash below its top line
fin_te_at = lambda y: T["rudder_te_bottom"][0] + (fin_top_te - T["rudder_te_bottom"][0]) * (y - T["rudder_te_bottom"][1]) / (T["fin_top_y"] - T["rudder_te_bottom"][1])
fin_chords = [fin_te_at(fin_root_y) - fin_le_at(fin_root_y), fin_te_at(T["fin_top_y"]) - fin_le_at(T["fin_top_y"])]
note("slipstream", "fin piece: root height, span, chords (m)", [fin_root_y, T["fin_top_y"] - fin_root_y] + fin_chords, "from the fuselage top at the fin ac to the fin tip; LE/TE lines of the fin polygon")
slip_pieces = [
    {"surface": "vertical", "area": Sv, "root": le(x_fin, fin_root_y), "span_dir": [0.0, 0.0, 1.0], "span": T["fin_top_y"] - fin_root_y, "chords": fin_chords},
    {"surface": "horizontal", "area": Sh / 2, "root": le(xh_ac, T["stab_y"]), "span_dir": [0.0, 1.0, 0.0], "span": hs, "chords": [crh, cth]},
    {"surface": "horizontal", "area": Sh / 2, "root": le(xh_ac, T["stab_y"]), "span_dir": [0.0, -1.0, 0.0], "span": hs, "chords": [crh, cth]},
]

# --- Landing gear (E1/E2 contacts, P51-12): taildragger, wheel bottoms from geometry.json ------------------------------
main_r = GEAR["main_wheel_diameter"] / 2
tail_r = GEAR["tail_wheel_diameter"] / 2
main_pos = [le(GEAR["main_axle"][0], GEAR["main_axle"][1] - main_r, s * GEAR["track"] / 2) for s in (-1, 1)]
tail_pos = le(GEAR["tail_axle"][0], GEAR["tail_axle"][1] - tail_r)
three_point = math.degrees(math.atan2(tail_pos[2] - main_pos[0][2], tail_pos[0] - main_pos[0][0]))
note("gear", "three-point attitude (deg)", three_point, "thrust line to the ground with all three wheels down (static, uncompressed)")

# --- Propeller in a crossflow (P51-06): normal force and P-factor -------------------------------------------------
# McCormick's blade-element result as used by Selig (AIAA 2010-7938, eqs. for P_N and N_P; Ribner NACA TR 819 agrees
# within ~20 %), per radian of disc angle of attack, with the free-stream q = ½ρV², V = JnD, A = πD²/4:
#   C̄l = (3J/2π)·[16·Ct/(σπ²J) + C̄d]                         (mean blade lift coefficient from the thrust)
#   C_N = σπJ²/16 · [C̄l + (aJ/2π)·ln(1 + (π/J)²) + (π/J)·C̄d]   (× ρn²D⁴)
#   C_M = σπJ²/32 · [(2π/3J)·C̄l + (a/2)·(1 − (J/π)²·ln(1 + (π/J)²)) − (π/J)·C̄d]   (× ρn²D⁵, nose-left for α > 0)
# σ = blade area / disc area of the calibrated planform, a = 0.9·2π (the BEM section), C̄d 0.02 (research synthesis).
# Not included: the near-static jet ("ram drag") normal force (Selig: for 3D/hover flight).
plan_ = PROP["blade"]["chord_fraction_of_radius"]
sigma = PROP["blades"] * calib["chord_factor"] * sum(0.5 * (a[1] + b_[1]) * (b_[0] - a[0]) for a, b_ in zip(plan_, plan_[1:])) / math.pi
a_bl, cd_bl = 0.9 * 2 * math.pi, 0.02
nf_rows, pm_rows = [], []
for J_, ct_ in ct_table:
    if J_ <= 0.0:
        nf_rows.append([0.0, 0.0])
        pm_rows.append([0.0, 0.0])
        continue
    lg = math.log(1 + (math.pi / J_) ** 2)
    clb = 3 * J_ / (2 * math.pi) * (16 * ct_ / (sigma * math.pi ** 2 * J_) + cd_bl)
    cn = sigma * math.pi * J_ ** 2 / 16 * (clb + a_bl * J_ / (2 * math.pi) * lg + math.pi / J_ * cd_bl)
    cm = sigma * math.pi * J_ ** 2 / 32 * (2 * math.pi / (3 * J_) * clb + a_bl / 2 * (1 - (J_ / math.pi) ** 2 * lg) - math.pi / J_ * cd_bl)
    nf_rows.append([J_, round(max(cn, 0.0), 6)])
    pm_rows.append([J_, round(max(cm, 0.0), 6)])
note("propulsion", "solidity; C_N, C_M at J 0.3 and 0.5", [sigma, next(r[1] for r in nf_rows if r[0] >= 0.3), next(r[1] for r in pm_rows if r[0] >= 0.3), next(r[1] for r in nf_rows if r[0] >= 0.5), next(r[1] for r in pm_rows if r[0] >= 0.5)], "per rad; x rho n2 D4 and x rho n2 D5")
THRUST_ANGLES = [1.75, 1.0]  # deg down, right
note("propulsion", "thrust angles down, right (deg)", THRUST_ANGLES, "down 1.75 deg: Top Flite Giant P-51D manual (geometry.json visual down thrust); right 1 deg: Ziroli 98 in plans (ziroligiantscaleplans.com, 1 deg right and 1 deg down); the full-size thrust line angles are not published")

# Gear (E1/E2 contacts): stiffness from the E1 rule (heave ω·dt = 0.09 at 240 Hz), split by static load so the
# airplane sits at its three-point attitude; ζ 0.3 (sprung oleo legs, little damping); tyres as the Stik's E2 values
# with a lower rolling resistance for the 6.75 in wheels.
x_m, x_t = main_pos[0][0], tail_pos[0]
tail_share = (cg[0] - x_m) / (x_t - x_m)
k_total = (0.09 * 240) ** 2 * mass
k_main, k_tail = k_total * (1 - tail_share) / 2, k_total * tail_share
damp = lambda k_: 2 * 0.3 * math.sqrt(k_ * mass / 3)
note("gear", "tail-wheel load share, sum k (N/m), static sag (mm)", [tail_share, k_total, 1000 * mass * G0 / k_total], "")
GEAR_SRC = "wheel bottom from geometry.json (axle station and height measured on the AN 01-60-3 three-view, track 142 in full size per NACA, wheel 6.75 in)"
gear_contact = lambda identity, name, pos, k_, travel, steer, how: dict({
    "id": identity,
    "name": name,
    "position": q([float(v) for v in pos], "m", "measured", GEAR_SRC),
    "stiffness": q(k_, "N/m", "estimated", f"E1 rule: heave ω·dt 0.09 at 240 Hz (Σk = {k_total:.0f} N/m for {mass:.2f} kg), split by the static load ({100 * tail_share:.1f} % on the tail wheel) so all three wheels sag alike ({1000 * mass * G0 / k_total:.0f} mm); softer than a real oleo, which a 240 Hz explicit tick cannot resolve"),
    "damping": q(damp(k_), "N·s/m", "estimated", "damping ratio 0.3 of the loader's m/3 share: sprung oleo legs and tyres, little hydraulic damping in RC retract struts"),
    "max_compression": q(travel, "m", "estimated", how),
}, **({"max_steering": q(steer, "deg", "estimated", "steerable tail wheel linked to the rudder, +-25 deg typical for giant-scale retract tail wheels; negative: the tail wheel turns against the rudder trailing edge")} if steer else {}))
landing_gear = {
    "description": "P51-12: taildragger, two main wheels and a steerable tail wheel (E1 spring-dampers, E2 tyre friction, E3 field surfaces). Retracts are not simulated: the gear stays down.",
    "contacts": [
        gear_contact("contact_main_left", "main_left", main_pos[0], k_main, 0.12, 0, "breaking travel: a level touchdown at about 2.5 m/s sink reaches it (½mv² against the springs with the static sag); RC practice, not measured"),
        gear_contact("contact_main_right", "main_right", main_pos[1], k_main, 0.12, 0, "breaking travel: a level touchdown at about 2.5 m/s sink reaches it (½mv² against the springs with the static sag); RC practice, not measured"),
        gear_contact("contact_tail", "tail", tail_pos, k_tail, 0.105, -25.0, "GP-06c reserve-energy travel: the peak tail compression of a three-point free drop at the former 14 CFR 23.727 reserve velocity, 1.2 x 7 ft/s = 2.56 m/s with wing lift 2/3 W through the CG (23.473(d)/(e)), x1.05 rounded up to 5 mm (research/ground-physics/gp06/reserve_drop.gd: 96 mm). Replaces the estimated 0.08 m, which collapsed in the 7 ft/s limit drop. A full-size certification convention borrowed for RC; not measured strut travel or strength"),
    ],
    "rolling_resistance": q(0.03, "1", "estimated", "between a full-size tyre on concrete (JSBSim c172x 0.022) and the Stik's 76 mm wheel (0.04): the 171 mm wheels deform less; per-surface factors (grass) come from the field"),
    # P51-21: stiction (shared E3b1 law), required by the qualified runway start. No P-51-specific measurement exists.
    "breakaway_factor": q(1.25, "1", "estimated", "P51-21, as the Stik and Timber (E3b1): static / rolling resistance of a wheel at rest (bearing and axle friction, tyre flat spot, the small mound in front of a wheel parked on grass); the ground knowledge base (docs/research/roadmap-investigations/04, section 3) brackets it at 1.0-1.5 without a measurement and 1.25 is the middle. A luggage-scale pull on a built model (breakaway force, then the steady rolling force) would measure it"),
    "side_friction": q(0.8, "1", "borrowed", "JSBSim c172x static_friction 0.8 (as the Stik, E2)"),
    "peak_slip_angle": q(6.0, "deg", "borrowed", "JSBSim FGLGear default Pacejka initial slope (as the Stik, E2)"),
}

# --- P51-11b: retractable taildragger gear (shared retractable-point-gear-v1 law) ----------------------------------------
# Kinematics from geometry.json gear.retraction, the same numbers the builder animates (app/aircraft/p51d_model.gd): each
# main leg swings about its inclined trunnion axis through main_stow_deg, the tail wheel forward about the lateral axis
# through tail_stow_deg; the sequenced doors take door_phase of the travel at each end, so the legs move only in between
# (smoothstep, as Godot's). Each contact path is the deployed wheel-bottom point carried rigidly by its leg, sampled
# uniformly in extension from stowed (0) to down and locked (1).
RT = GEAR["retraction"]
_D = lambda how: f"{SCRIPT}: {how}"
N_PATH = 129


def _smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def _rotate(point, origin, axis, angle):
    """Rodrigues rotation of a model-frame point about the axis through origin."""
    n = math.sqrt(sum(c * c for c in axis))
    k_ = [c / n for c in axis]
    v = [point[i] - origin[i] for i in range(3)]
    c, s_ = math.cos(angle), math.sin(angle)
    dot = sum(k_[i] * v[i] for i in range(3))
    cross = [k_[1] * v[2] - k_[2] * v[1], k_[2] * v[0] - k_[0] * v[2], k_[0] * v[1] - k_[1] * v[0]]
    return [origin[i] + v[i] * c + cross[i] * s_ + k_[i] * dot * (1 - c) for i in range(3)]


def _legs(e):
    p_ = RT["door_phase"]
    return _smooth(p_, 1 - p_, e)


def _gear_path(deployed, origin, axis, stow_deg):
    pts = []
    for i in range(N_PATH):
        e = i / (N_PATH - 1)
        m = _rotate(deployed, origin, axis, math.radians(stow_deg) * (1 - _legs(e)))
        pts.append(le(m[2], m[1], m[0]))
    pts[-1] = le(deployed[2], deployed[1], deployed[0])  # exactly the deployed contact
    return pts


_ax_r = RT["main_hinge_axis_right"]
gear_paths = {}
for s_ in (-1, 1):
    deployed = [s_ * GEAR["track"] / 2, GEAR["main_axle"][1] - main_r, GEAR["main_axle"][0]]
    trunnion = [s_ * RT["main_trunnion"][0], RT["main_trunnion"][1], RT["main_trunnion"][2]]
    axis = _ax_r if s_ > 0 else [_ax_r[0], -_ax_r[1], -_ax_r[2]]
    gear_paths["main_right" if s_ > 0 else "main_left"] = _gear_path(deployed, trunnion, axis, RT["main_stow_deg"])
gear_paths["tail"] = _gear_path([0.0, GEAR["tail_axle"][1] - tail_r, GEAR["tail_axle"][0]], [0.0, RT["tail_pivot"][0], RT["tail_pivot"][1]], [1.0, 0.0, 0.0], RT["tail_stow_deg"])
for c_ in landing_gear["contacts"]:
    path = gear_paths[c_["name"]]
    assert max(abs(a - b) for a, b in zip(path[-1], c_["position"]["value"])) < 1e-12, c_["name"]
    stowed = path[0]
    note("gear", f"{c_['name']} stowed contact point (le m)", stowed, "rigid leg rotation of the deployed wheel bottom")
    c_["retraction_path"] = q([v for pt in path for v in pt], "m", "derived",
                              _D(f"{N_PATH} uniform extension samples of the wheel-bottom point: the geometry.json gear.retraction kinematics (inclined main trunnion axis, forward tail swing) with sequenced doors (door_phase {RT['door_phase']}); the builder animates the same numbers"))
_wts = {"main_left": 0.45, "main_right": 0.45, "tail": 0.10}
gear_drag_center = [sum(_wts[c_["name"]] * c_["position"]["value"][i] for c_ in landing_gear["contacts"]) for i in range(3)]
landing_gear["description"] = ("P51-11b: retractable taildragger: two main wheels and a steerable tail wheel (E1 spring-dampers, E2 tyre friction, "
                               "E3 field surfaces) on the shared retractable-point-gear-v1 law. Pneumatic RC retracts with sequenced air-cylinder doors "
                               "(CARF 1:4.3 manual); kinematics, timing and drag are estimates, not measured on a built model.")
landing_gear["retraction"] = {
    "extension_time": q(4.0, "s", "estimated", "pneumatic RC retracts with a sequencer valve (CARF manual: Ultra Precision UP-2/UP-4): doors, about 2 s of leg travel, doors; the full-size gear took 10-15 s"),
    "retraction_time": q(4.0, "s", "estimated", "as extension"),
    "drag_area": q(GEAR_CDA, "m²", "derived", _D("the gear-down item of the drag build-up (wheels, struts, doors 0.020 m2) x1.1 excrescences, removed from CD0")),
    "drag_center": q(gear_drag_center, "m", "estimated", _D("deployed wheel-bottom points weighted 0.45/0.45/0.10 (main legs and wheels dominate the frontal area); an estimated drag moment arm")),
}

# --- Assemble -----------------------------------------------------------------------------------------------------
stik = legacy_input(json.load(open(STIK)))

# --- P51-19: tail local-flow correction calibrated to the full-size trim curves -------------------------------------
# The geometric tail (+2 deg stabilizer, elliptic downwash) trims with 4-5 deg more up elevator than the XP-51 flew at
# the same CL and CG (NACA MR L-566 Fig. 10, tab 0) while the trim gradient agrees. One effective tail flow angle, the
# same lumped-calibration method as K_fus, is fitted to the glide points inside the attached oracle (CL <= 0.75), with
# the gear-down drag removed because the XP-51 flew gear up. The glide equilibrium below is the runtime's attached
# oracle (Aero._global_loads about the ARP, r x F to the CG, no propulsion): research/p51/p51-19/README.md.
FIG10 = json.load(open(ROOT / "research/p51/p51-19/naca_xp51_fig10.json"))
FIT_CL_MAX = 0.75
CDde_ = stik["aero"]["coefficients"]["CDde"]["value"]
CD0_clean = CD0  # gear up since P51-11b (the XP-51 flew gear up)
mac_le_x = mac_le_z - LE0


def glide_elevator_up(inc, cg_frac, cl_nominal):
    """Up elevator (deg) of a steady wings-level glide at the nominal CL W/(qS), XP-51 gear-up drag."""
    cl0_, cm0_ = zero_alpha_terms(inc)
    cg_x, cg_z = mac_le_x + cg_frac * mac, cg[2]
    rx, rz = -(x_arp - LE0 - cg_x), -(arp_y - cg_z)
    V_ = math.sqrt(2 * mass * G0 / (RHO * S * cl_nominal))
    qS = 0.5 * RHO * V_ * V_ * S

    def res(x):
        al, de, gam = x
        cl = cl0_ + CLa * al + CLde * de
        cd = CD0_clean + k_ind * (cl - 0.5 * CL0_w) ** 2 + abs(CDde_ * de)
        fx = -math.cos(al) * qS * cd + math.sin(al) * qS * cl
        fz = -math.sin(al) * qS * cd - math.cos(al) * qS * cl
        my = qS * c_ref * (cm0_ + Cma * al + Cmde * de) + rz * fx - rx * fz
        return [fx - mass * G0 * math.sin(gam + al), fz + mass * G0 * math.cos(gam + al), my]

    x = [0.05, -0.05, -0.1]
    for _ in range(50):
        r = res(x)
        jac = [[(res([x[j] + (1e-7 if j == k else 0.0) for j in range(3)])[i] - r[i]) / 1e-7 for k in range(3)] for i in range(3)]
        m = [jac[i] + [-r[i]] for i in range(3)]
        for p in range(3):
            piv = max(range(p, 3), key=lambda i: abs(m[i][p]))
            m[p], m[piv] = m[piv], m[p]
            for i in range(3):
                if i != p:
                    m[i] = [m[i][j] - m[i][p] / m[p][p] * m[p][j] for j in range(4)]
        x = [x[i] + m[i][3] / m[i][i] for i in range(3)]
        if max(abs(m[i][3] / m[i][i]) for i in range(3)) < 1e-13:
            break
    return -math.degrees(x[1])


fig10 = []
for series in FIG10["series"]:
    for ias_mph, up_deg in series["points"]:
        cl_n = 2 * series["weight"] * LB * G0 / (RHO * (ias_mph * 0.44704) ** 2 * FIG10["airplane"]["wing_area_ft2"] * (12 * IN) ** 2)
        fig10.append((series["condition"], series["cg"], cl_n, up_deg))
fit_pts = [p for p in fig10 if p[0] == "glide" and p[2] <= FIT_CL_MAX]
sse = lambda dinc: sum((glide_elevator_up(inc_geo + dinc, p[1], p[2]) - p[3]) ** 2 for p in fit_pts)
lo_d, hi_d = -0.2, 0.1
for _ in range(90):
    m1, m2 = lo_d + (hi_d - lo_d) / 3, hi_d - (hi_d - lo_d) / 3
    lo_d, hi_d = (lo_d, m2) if sse(m1) < sse(m2) else (m1, hi_d)
d_inc = 0.5 * (lo_d + hi_d)
rms_geo, rms_cal = (math.sqrt(sse(x) / len(fit_pts)) for x in (0.0, d_inc))
note("aero", "tail local-flow correction (deg at the tail)", math.degrees(d_inc * (1 - deps)),
     f"CALIBRATED (P51-19): least squares over {len(fit_pts)} XP-51 glide trim points at CL <= {FIT_CL_MAX} and CG 24.5/29.2 % MAC (NACA MR L-566 Fig. 10, ntrs.nasa.gov/citations/19930092575); elevator rms {rms_geo:.2f} -> {rms_cal:.2f} deg. Lumps fuselage/wing-root flow at the tail and any airframe zero-lift moment the textbook terms miss; geometric scaling does not establish it for the RC model")
inc_eff = note("aero", "tail effective incidence (rad)", inc_geo + d_inc, "geometric (i_h - eps0)/(1 - deps/dalpha) + the calibrated local-flow correction")
CL0, Cm0 = zero_alpha_terms(inc_eff)
note("aero", "CL0", CL0, "wing at its mean incidence with camber + calibrated tail at zero body alpha")
note("aero", "Cm0 about ARP", Cm0, "UIUC NAA 45-100 camber-line thin-airfoil wing Cm_ac x0.8 correction + calibrated tail at zero body alpha")
# --- P51-20: ground effect constants of this planform (research/p51/p51-20/ground_effect_vlm.py writes the table) ---
GE = json.load(open(ROOT / "research/p51/p51-20/vlm_ground_effect.json"))
_ge_row = lambda x, key: next(r[key] for r in GE["rows"] if abs(r["x"] - x) < 1e-9)
GE_SRC_I = (f"research/p51/p51-20/ground_effect_vlm.py: least-squares fit of the faded runtime law to the same-CL induced-drag ratio of an "
            f"image-method Weissinger VLM of this wing (taper, 5 deg dihedral, washout), x = ARP height / span 0.06-1.5, rms {GE['fit_induced']['rms']:.3f}; "
            f"ratio {_ge_row(0.12, 'cdi_ratio_same_cl'):.2f} at x 0.12 (wheels) where Raymer's 33x^1.5 gives 0.58. No fuselage; not measured")
GE_SRC_T = (f"research/p51/p51-20/ground_effect_vlm.py: least-squares fit of the faded runtime law to the VLM's tail downwash ratio per unit wing lift "
            f"over the stabilizer quarter-chord line (0.26 m above and 1.28 m behind the ARP), rms {GE['fit_tail']['rms']:.3f}; "
            f"ratio {_ge_row(0.12, 'tail_downwash_ratio_per_lift'):.2f} at x 0.12, where the Stik's low-tail fit 25x^2 gives 0.27. No fuselage; not measured")
note("ground effect", "induced c, e; tail c, e (VLM fit)", [GE["fit_induced"]["coefficient"], GE["fit_induced"]["exponent"], GE["fit_tail"]["coefficient"], GE["fit_tail"]["exponent"]],
     "P51-20 image-method VLM of this planform, faded runtime law; ARP 0.34 m above the main-wheel contact in a level attitude (x 0.12)")
fig10_rows = [f"| {p[0]} | {100 * p[1]:.1f} | {p[2]:.3f} | {p[3]:.2f} | {glide_elevator_up(inc_geo, p[1], p[2]):.2f} | {glide_elevator_up(inc_eff, p[1], p[2]):.2f} | {'fit' if p in fit_pts else ''} |"
              for p in fig10 if p[0] == "glide"]
D = lambda how: f"{SCRIPT}: {how}"
coeff = lambda v, unit, kind, how: q(float(v), unit, kind, D(how) if kind == "derived" else how)
coefficients = {
    "CL0": coeff(CL0, "1", "derived", "cambered wing at +1 deg incidence + tail at zero body alpha, tail flow angle calibrated to the XP-51 trim curves (P51-19)"),
    "CLa": coeff(CLa, "1/rad", "derived", "Helmbold wing x cos2(dihedral) + downwashed tail"),
    "CLadot": coeff(CLadot, "1/rad", "derived", "2 eta CLa_h Sh/S l_h/c deps/dalpha"),
    "CLq": coeff(CLq, "1/rad", "derived", "tail volume + DATCOM wing term"),
    "CLde": coeff(CLde, "1/rad", "derived", "tail slope x elevator effectiveness"),
    "CLda_each": coeff(CLda_each, "1/rad", "derived", "strip theory over the aileron span"),
    "CD0": coeff(CD0, "1", "derived", f"component drag build-up at {V_start} m/s with the gear UP; the gear-down drag area is landing_gear.retraction (P51-11b), see derivation.md"),
    "CL_minD": coeff(CL0_w * 0.5, "1", "estimated", "cambered laminar section: minimum drag near half the zero-alpha wing lift"),
    "k_induced": coeff(k_ind, "1", "derived", "1/(pi e AR), e 0.75 estimated"),
    "CDda_each": q(stik["aero"]["coefficients"]["CDda_each"]["value"], "1/rad", "borrowed", "OpenFlightSim UltraStick25e (via the Stik data file); second-order control drag"),
    "CDdr": q(stik["aero"]["coefficients"]["CDdr"]["value"], "1/rad", "borrowed", "OpenFlightSim UltraStick25e (via the Stik data file); second-order control drag"),
    "CDde": q(stik["aero"]["coefficients"]["CDde"]["value"], "1/rad", "borrowed", "OpenFlightSim UltraStick25e (via the Stik data file); second-order control drag"),
    "CYb": coeff(CYb_v + CYb_B, "1/rad", "derived", "fin + DATCOM body"),
    "CYp": coeff(CYp, "1/rad", "derived", "fin above the CG"),
    "CYr": coeff(CYr, "1/rad", "derived", "fin behind the CG"),
    "CYdr": coeff(CYdr, "1/rad", "derived", "fin slope x Sv/S x rudder effectiveness (must equal the vertical surface)"),
    "Clb": coeff(Clb, "1/rad", "derived", "5 deg dihedral (strip theory x antisymmetric lattice factor, P51-27) + wing at CL_ref + low-wing interference + fin (roll arm from the ARP, FWU-39)"),
    "Clp": coeff(Clp, "1/rad", "derived", "FWU-38: kappa-Weissinger wing (5 deg dihedral) and stabiliser roll damping on the generator's own lift slopes and kappa (research/aero/roll_damping.py) + wing strip drag + fin about the CG, transferred to the ARP (FWU-39)"),
    "Clr": coeff(Clr, "1/rad", "derived", "wing CL_ref/4 in body axes (FWU-48) + fin about the CG, transferred to the ARP (FWU-39)"),
    "Clda_right": coeff(Clda_body, "1/rad", "derived", "strip theory x antisymmetric lattice factor (P51-27), body axes (FWU-48)"),
    "Clda_left": coeff(-Clda_body, "1/rad", "derived", "strip theory x antisymmetric lattice factor (P51-27), body axes (FWU-48)"),
    "Cldr": coeff(Cldr, "1/rad", "derived", "rudder side force x fin height above the ARP"),
    "Cm0": coeff(Cm0, "1", "derived", "wing Cm_ac from the UIUC NAA 45-100 camber lines using thin-airfoil theory x0.8 correction, plus tail at zero body alpha with its flow angle CALIBRATED to the XP-51 glide trim curves (NACA MR L-566 Fig. 10; P51-19), about the ARP"),
    "Cma": coeff(Cma, "1/rad", "derived", "tail about the wing-body ac; the CG transfer gives the static margin"),
    "Cmq": coeff(Cmq, "1/rad", "derived", "tail damping about the CG (undownwashed tail slope) x1.1 for wing/fuselage, transferred to the ARP with CLq (FWU-39)"),
    "Cmde": coeff(Cmde, "1/rad", "derived", "elevator lift x tail arm from the ARP"),
    "Cmda_each": coeff(Cmda, "1/rad", "derived", "aileron lift increment at its thin-airfoil centre, arm from the ARP"),
    "Cnb": coeff(Cnb, "1/rad", "derived", "vertical-fin contribution plus the flight-calibrated body term aero.surfaces.body_cn_beta (P51-25); the shared rule requires Cnb = fin + body"),
    "Cnp": coeff(Cnp, "1/rad", "derived", "wing tilted lift and induced drag in body axes (FWU-48) + fin about the CG, transferred to the ARP (FWU-39)"),
    "Cnr": coeff(Cnr, "1/rad", "derived", "fin + wing profile drag + fuselage (-0.02 estimated) about the CG, transferred to the ARP (FWU-39)"),
    "Cnda_right": coeff(Cnda, "1/rad", "derived", "wing induced drag K CL_ref Clda, K from the lattice, in body axes (FWU-48)"),
    "Cnda_left": coeff(-Cnda, "1/rad", "derived", "adverse yaw"),
    "Cndr": coeff(Cndr, "1/rad", "derived", "rudder side force x fin arm from the ARP (must equal the vertical surface)"),
}
surf = stik["aero"]["surfaces"]
same = lambda key: dict(surf[key], source="same provisional value as the Ugly Stik surface model (" + surf[key]["source"].split(";")[-1].strip() + ")", kind=surf[key]["kind"] if surf[key]["kind"] != "derived" else "estimated")
canopy_top = max(g["canopy"]["top"], key=lambda p: p[1])
crash_hull_probes = [
    ("probe_wing_left_le", le(W["le_z_tip"], cp_y + semi * math.tan(dihedral), -semi)),
    ("probe_wing_right_le", le(W["le_z_tip"], cp_y + semi * math.tan(dihedral), semi)),
    ("probe_wing_left_te", le(W["le_z_tip"] + ct, cp_y + semi * math.tan(dihedral), -semi)),
    ("probe_wing_right_te", le(W["le_z_tip"] + ct, cp_y + semi * math.tan(dihedral), semi)),
    ("probe_spinner_tip", le(g["spinner"]["tip_z"])),
    ("probe_propeller_bottom", le(PROP["z"], -PROP["diameter"] / 2)),
    ("probe_propeller_lower_left", le(PROP["z"], -PROP["diameter"] / 2 * 0.7071, -PROP["diameter"] / 2 * 0.7071)),
    ("probe_propeller_lower_right", le(PROP["z"], -PROP["diameter"] / 2 * 0.7071, PROP["diameter"] / 2 * 0.7071)),
    ("probe_rudder_bottom", le(T["rudder_te_bottom"][0], T["rudder_te_bottom"][1])),
    ("probe_stabilizer_left_tip", le(T["stab_tip_le_z"] + cth, T["stab_y"], -hs)),
    ("probe_stabilizer_right_tip", le(T["stab_tip_le_z"] + cth, T["stab_y"], hs)),
    ("probe_fin_top", le(fin_top_te, T["fin_top_y"])),
    ("probe_canopy_top", le(canopy_top[0], canopy_top[1])),
    ("probe_scoop_bottom", le(g["scoop_stations"][2][0], g["scoop_stations"][2][2])),
]
data = {
    "format": "openrc-aircraft v1",
    "physical_identity_version": 1,
    "id": "p51d-mustang-120",
    "description": f"{KIT_NAME}: {b:.3f} m span giant-scale P-51D Mustang, 120 cc gasoline. Physics derived by {SCRIPT} (P51-05, realism pass P51-06/09/12/13) from the full-size airplane scaled 1/4 and documented NACA/RC-class sources; exercised by scripted tests/test_p51_envelope.gd and test_p51_ground.gd. Not flight-identified on a real model. Flaps are simulated; retractable gear is modeled, with airborne starts stowed. Visual geometry lives in assets/aircraft/p51d-mustang-120/geometry.json.",
    "frames": {
        "le_frame": "positions in metres from the wing leading edge at the centreline (model z 0): [x_aft, y_right, z_up]; z = 0 on the thrust line (spinner axis)",
        "body": "simulation body axes FRD about the CG: x forward = -x_aft, y right, z down = -z_up",
    },
    "reference": {
        "wing_area": q(S, "m2", "derived", D("trapezoid span x (root + tip) / 2 from " + GEO_SRC)),
        "wing_span": q(b, "m", "estimated", f"kit span, {KIT_NAME} (source.json)"),
        "mean_chord": q(c_ref, "m", "derived", f"S / b: the v1 coefficient reference length. NOT the MAC ({mac:.4f} m at {y_mac:.4f} m span)"),
        "root_chord": q(cr, "m", "derived", "104 in full-size root chord x scale, " + GEO_SRC),
        "tip_chord": q(ct, "m", "derived", "50 in full-size tip chord x scale, " + GEO_SRC),
        "aero_reference_point": q(le(x_arp, arp_y), "m", "derived", D("wing-body aerodynamic centre: 25 % MAC moved forward by the fuselage (Raymer K_fus); on the wing chord plane")),
        "planform": "tapered",
    },
    "start": {"level_speed": q(float(V_start), "m/s", "derived", D("1.6 x the 1-g stall at the flight mass and CL_max, rounded"))},
    "balance": {
        "plan_cg": q(dry_cg, "m", "estimated", f"{100 * cg_mac:.0f} % MAC (kit placeholder, source.json) = model z {cg_z_model:.4f} with the tank empty (FUEL-05c, as the Top Flite Giant P-51D manual balances); z from the dry inventory (derived)"),
        "firewall": q(le(rc_fw), "m", "estimated", "the model's engine-box firewall: spinner back + 0.25 m (a 120 cc twin on standoffs); the scaled full-size firewall is only the cowl split"),
        "configuration": "virtual-balanced-reference-v2-empty-tank",
        "cg_tolerance": q(0.001, "m", "estimated", D("virtual reference build balanced to the kit's point with the tank empty, NOT a measured airplane")),
        "fuel_state": "empty_tanks",
    },
    "fuel_system": {"tanks": [{
        "id": "main_tank", "fuel": GAS_BLEND, "liquid_inventory_id": "fuel_flight", "shell_inventory_id": "fuel_tank",
        "capacity": q(TANK_L, "l", "estimated", "1 l tank; the DA-120 manual asks for 32 oz (0.946 l) or larger"),
        "unusable": q(0.01, "l", "estimated", "FUEL-05c: felt-clunk residue estimate; no published value (docs/research/fuel-systems/FUEL-00 section 6.3)"),
        "pickup": "felt_clunk", "feed": "pumped_diaphragm"}]},
    "inventory": [
        dict({"id": it[8], "name": it[0], "mass": q(float(it[1]), "kg", it[2], it[3] + (f"; x{k_total_struct:.3f}: airframe scaled to the built weight (P51-09)" if is_structure(it) else "")), "position": q([float(v) for v in it[4]], "m", it[6], it[7])},
             **({"size": q([float(v) for v in it[5]], "m", "estimated", "rough envelope for intrinsic inertia")} if it[5] else {}),
             **({"energy_source": ENERGY_SOURCES[it[0]]} if it[0] in ENERGY_SOURCES else {}))
        for it in items
    ],
    "crash_hull": q([point for _, point in crash_hull_probes], "m", "derived", "Points that hit the ground first (le frame) from " + GEO_SRC + ": wing tip LE/TE (with dihedral), spinner tip, propeller disc bottom and lower quarters (a prop strike), rudder bottom TE, stab tips, fin top, canopy top, scoop bottom. The wheels are landing-gear contacts (P51-12)"),
    "crash_hull_ids": [identity for identity, _ in crash_hull_probes],
    # CR-01d: one semantic name per crash_hull point above, in the same order (crash presentation only).
    "crash_hull_components": ["left_wing_tip", "right_wing_tip", "left_wing_tip", "right_wing_tip", "spinner", "propeller", "propeller", "propeller", "tail_end", "left_stab_tip", "right_stab_tip", "fin_top", "canopy", "belly"],
    "plausibility": {
        "mass_range": q([float(lo_m) - 1.5, float(hi_m) + 2.0], "kg", "estimated", f"kit flying mass range {lo_m}-{hi_m} kg (source.json; CARF 2.54 m: 15-17 kg dry), widened for fuel and the virtual balancing mass of the reference build"),
        "inertia_reference": stik["plausibility"]["inertia_reference"],
    },
    "controls": {
        "surface_ids": {"aileron_left": "surface_aileron_left", "aileron_right": "surface_aileron_right", "elevator": "surface_elevator", "rudder": "surface_rudder"},
        "max_throw": {k: q(float(v), "deg", "estimated", THROWS_SRC) for k, v in throws.items()},
        # D6e: the manual's low rates as travel fractions of the high rates above, applied by the session to the
        # keyboard sticks as a radio would (controls.rates.normal); the manual lists no expo.
        "rates": {
            "normal": {
                **{k: q(LOW_THROWS_DEG[k] / THROWS_DEG[k], "1", "estimated", THROWS_SRC + "; low rate as the fraction of the high-rate throw") for k in ["aileron", "elevator", "rudder"]},
                **{k + "_expo": q(0.0, "1", "estimated", "the Hangar 9 Mustang 1.50 manual lists no expo; 0 until a transmitter setup is documented") for k in ["aileron", "elevator", "rudder"]},
            },
        },
        "servo_full_throw_time": q(0.18, "s", "estimated", "placeholder: one normalized command from neutral to this aircraft's full modeled throw in 0.18 s; actual servo speed, voltage/load, horn geometry and linkage ratio are unknown, so a published no-load rate per 60 deg cannot determine surface rate"),
    },
    "aero": {
        "source": f"Derived from the scaled geometry by {SCRIPT} (Helmbold/DATCOM, tail volume calibrated to the NACA glide neutral point, strip theory, Schrenk/Reynolds spanwise stall, drag build-up); report research/p51/p51-05/derivation.md. Not flight-identified on a real model.",
        "envelope": {
            "CL_max": q(CL_max, "1", "estimated", "three equal-area strips: Schrenk loading and NACA TN 1945 66(2)-415 clmax(Re), including extrapolated 3e5 endpoint and 0.05 painted-finish decrement; flaps up; no P-51 model polar"),
            "CL_min": q(-0.85, "1", "estimated", "cambered section: inverted stall earlier than upright"),
            "stall_blend_width": q(6.0, "deg", "estimated", "NACA TN 1945: at Re 0.7-1e6 the 15 % 6-series stall is rounded (cl flat over ~4 deg, mild drop); which part of the span stalls first comes from the strip offsets (aero.surfaces.wing_station_incidence)"),
            "CD90": q(1.11 + 0.018 * AR, "1", "derived", "Viterna CDmax = 1.11 + 0.018 AR (NASA CR-1983)"),
            "sideslip_blend": stik["aero"]["envelope"]["sideslip_blend"],
        },
        "conventions": stik["aero"]["conventions"],
        "coefficients": coefficients,
        "surfaces": {
            "wing_aileron_effectiveness": q(wing_ail_eff, "1", "derived", D("D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and induced-flow map (FWU-38 step 2 antisymmetric map, 48-strip rolling response); model consistency, not flight calibration")),
            "wing_station_incidence": q([float(x) for x in strip_inc], "rad", "derived", D("per-strip angle offsets root -> tip, zero mean: linear washout + Schrenk loading + Re-dependent section clmax (NACA TN 1945); see derivation.md 'stall'")),
            # D11j: the cambered section's pitching moment about its aerodynamic centre, carried by every strip of the
            # local wing as a pure couple; the oracle's Cm0 already contains cm_ac x MAC / c_ref, so the two regimes
            # agree statically (docs/research/flight-dynamics/elevator-repair-2026-10-13.md).
            "wing_section_cm_ac": q(cm_ac, "1", "derived", D("section Cm_ac: thin-airfoil over the UIUC NAA 45-100 root and tip camber lines (research/p51/p51-13/section.json), blended root -> tip and chord-weighted, x 0.8 (theory/measured, NACA TN 1945)")),
            "attached_limit": same("attached_limit"),
            "tail_local_limit": same("tail_local_limit"),
            "tail_stall_end": same("tail_stall_end"),
            "tail_CD0": same("tail_CD0"),
            "tail_k": same("tail_k"),
            "tail_CD90": same("tail_CD90"),
            "horizontal": {
                "area": q(Sh, "m2", "derived", D("stab + elevator trapezoid from " + GEO_SRC)),
                "position": q(le(xh_ac, T["stab_y"]), "m", "derived", D("quarter chord of the stab MAC")),
                "lift_slope": q(slope_h, "1/rad", "derived", D("Helmbold x eta 0.9 x (1 - deps/dalpha)")),
                "control_effectiveness": q(ce_h, "1", "derived", D("thin-airfoil tau x 0.8 / (1 - deps/dalpha)")),
                "incidence": q(inc_eff, "rad", "derived", D(f"(stab incidence - eps0) / (1 - deps/dalpha) with the +2 deg leading-edge-up setting, plus a {math.degrees(d_inc * (1 - deps)):+.2f} deg local-flow correction CALIBRATED to the XP-51 glide trim curves (NACA MR L-566 Fig. 10, elevator rms {rms_geo:.2f} -> {rms_cal:.2f} deg; P51-19)")),
                # E0a2c: the loader derives the free tail law from this (free slope CLa_h eta, physical elevator tau,
                # downwash as the lagged wing lift); without it the local tail would use the downwashed slope for pitch
                # rate and the inflated tau for its stall (docs/research/flight-dynamics/elevator-repair-2026-10-13.md).
                "downwash_gradient": q(deps, "1", "derived", D("d(eps)/d(alpha) at the tail: elliptic-wing estimate 2 CLa_w / (pi AR), the same value folded into lift_slope, control_effectiveness and incidence")),
                "elevator_camber_fraction": q(ELEVATOR_CAMBER_FRACTION, "1", "estimated", D("FWU-33 (BG-05d law): the first tenth that leaves no installed pitch-moment reversal in either elevator direction (0.5 is the first with positive small-signal isolated-tail authority, with thin margin), on this tail's tau, slope and provisional stall limits (docs/research/fixed-wing-unification/FWU-33-p51-jet.md); removes the installed up- and down-elevator reversals past the tail stall. No measured P-51 tail polar")),
            },
            "vertical": {
                "area": q(Sv, "m2", "derived", D("fin + rudder side polygon from " + GEO_SRC)),
                "position": q(le(xv_ac, fin_cy), "m", "derived", D("fin ac: quarter chord at the area-centroid height")),
                "lift_slope": q(slope_v, "1/rad", "derived", D("Helmbold (end-plated AR) x DATCOM sidewash/eta")),
                "control_effectiveness": q(ce_v, "1", "derived", D("thin-airfoil tau x 0.8 / sidewash factor")),
                "incidence": q(0.0, "rad", "estimated", "symmetric fin; engine side thrust not modelled"),
            },
            "body_cn_beta": q(Cnb_body, "1/rad", "derived", D(f"CALIBRATED (P51-25): destabilizing body yaw about the ARP so the oracle steady sideslip, balanced about the CG, needs {RUDDER_PER_SIDESLIP} deg rudder per deg sideslip, the production P-51D value at 200 mph (NACA RM L6J25 Table I, ntrs.nasa.gov/citations/20050019329; approximate slopes over +-1 deg, climb power); DATCOM fuselage alone {Cnb_body_datcom:.4f}. Lumps fuselage, spinner, canopy and propeller in yaw; geometric scaling does not establish it for the RC model")),
            # FWU-30/FWU-37: exact residuals of the serialized oracle Clb and CYb minus the loader's fin terms, closed in
            # check_consistency below (unrounded), so the oracle coefficients keep their bytes.
            "wing_body_cl_beta": q(0.0, "1/rad", "derived", D(f"FWU-30: exact residual of the oracle Clb minus the loader's fin term -a_v S_v/S (z_fin - z_ARP)/b. Carries the dihedral {Clb_dihedral:.4f} (strip theory x antisymmetric factor, P51-27), the DATCOM low-wing interference {dihedral_low:+.4f} and the wing at CL_ref {Clb_wing:.4f}, all estimates; the oracle Clb takes the fin's roll arm from the ARP (FWU-39), so the residual is the wing-body part alone; not flight identified")),
            "body_cy_beta": q(0.0, "1/rad", "derived", D("FWU-37: exact residual of the oracle CYb minus the loader's fin term -a_v S_v/S, i.e. the estimated DATCOM body slope -2 K_i S0/S (K_i 1.3 low wing); not flight identified")),
            "body_crossflow_area": q(body_cda, "m2", "estimated", D(f"FWU-37 (EX-14d method): Allen-Perkins eta {eta_ap} x crossflow c_d {cd_cross} (both estimated) x fuselage side area {S_side:.6f} m2 ({S_side_fus:.6f} over the fuselage stations from the spinner tip, {S_side_scoop:.6f} belly scoop below the bottom line; canopy, gear and fin left out) from " + GEO_SRC + "; not flight identified")),
            # FWU-25: where the crossflow part of the body side force acts; the attached slope stays at the ARP.
            "body_crossflow_position": q(le(*side_c), "m", "derived", D(f"FWU-25: centroid of the side profile behind body_crossflow_area ({S_side_fus:.6f} m2 of fuselage stations from the spinner tip on the thrust line, {S_side_scoop:.6f} m2 of belly scoop below the bottom line), where a crossflow load uniform in eta c_d along the body acts; {1000 * (side_c[0] - cg_model_z):.0f} mm aft of and {1000 * (side_c[1] - cg_model_y):+.0f} mm above the flight CG, from " + GEO_SRC + "; the canopy, gear and fin are left out as in the area; not flight identified")),
        },
        # P51-20: the shared M5-GE-1 module with constants fitted to this planform and tail (image-method VLM).
        "ground_effect": {
            "induced_coefficient": q(GE["fit_induced"]["coefficient"], "1", "derived", GE_SRC_I),
            "induced_exponent": q(GE["fit_induced"]["exponent"], "1", "derived", GE_SRC_I),
            "downwash_coefficient": q(GE["fit_tail"]["coefficient"], "1", "derived", GE_SRC_T),
            "downwash_exponent": q(GE["fit_tail"]["exponent"], "1", "derived", GE_SRC_T),
        },
    },
    "propulsion": {
        "id": "propulsion_main",
        "description": f"120 cc gasoline twin turning a 4-blade {KIT['propeller']['diameter_in']:.0f}x{KIT['propeller']['pitch_in']:.0f}. Shaft balance (rpm from engine torque against propeller torque), blade-element tables calibrated on Mejzlik's 26x12 2- and 3-blade data, down and right thrust, propeller normal force and P-factor, tail slipstream with swirl ({SCRIPT}, P51-06/P51-12).",
        "engine": {
            "name": "Desert Aircraft DA-120 (121 cc twin, 2.45 kg with ignition) or DLE-120",
            "peak_power": q(11.7 * 745.7, "W", "manual", "DA-120 11.7 hp, desertaircraft.com/products/da-120 (2026-10-06): the maker's rating; the installed curve below is lower"),
            "peak_power_rpm": q(6900.0, "rpm", "manual", "DA-120 top of the 1300-6900 rpm range (desertaircraft.com)"),
            "max_rpm_static": q(rpm_static, "rpm", "derived", D("full-throttle shaft balance at rest (shaft model)")),
            "idle_rpm": q(IDLE_RPM, "rpm", "estimated", "static idle: DA-120 range starts at 1300 rpm (desertaircraft.com); set a little above for a large propeller"),
            "lag_time_constant": q(0.6, "s", "estimated", "D5 lag model, unused while the shaft model is present (kept for the format)"),
            "shaft": {
                "power_curve": {"value": [[r, round(w_, 1)] for r, w_ in power_curve], "unit": "rpm, W", "kind": "derived",
                                "source": D("installed full-throttle brake power: generic two-stroke torque shape (estimated; no DA-120 dyno curve published) scaled to a secondary reported anchor, a 28x10 at 6550 rpm static; no retained instrumented test record (Mejzlik 28x10 Cp 0.0238 -> %.0f W)" % P_anchor)},
                "friction_torque": q(FRICTION, "N·m, N·m/krpm", "estimated", "friction and pumping ~12 % of the brake torque at 6900 rpm (YASim 8 %; research synthesis 10-15 %)"),
                "idle_power": q(idle_power, "W", "derived", D(f"closed-throttle admitted power: holds {IDLE_RPM:.0f} rpm static")),
                "peak_indicated_power": q(peak_ind, "W", "derived", D("brake + friction power at the curve's peak: the open throttle never limits")),
            },
        },
        "propeller": {
            "name": f"4-blade {KIT['propeller']['diameter_in']:.0f}x{KIT['propeller']['pitch_in']:.0f} (scale look; heavy for a 120 cc: Biela rates its 26x12 4-blade for 150-160 cc, the DA-120 list gives 3-blade 26x12 / 27x12)",
            "diameter": q(PROP["diameter"], "m", "estimated", f"{KIT['propeller']['diameter_in']:.0f} in (source.json)"),
            "rotation": "clockwise seen from behind (standard tractor): the reaction torque rolls the airplane left",
            "ct_table": q(ct_table, "1", "derived", D("blade-element/momentum (research/p51/p51-06/bem.py), pitch x%.3f and chord x%.3f fitted to Mejzlik 26x12 2B/3B tables (rms %.1f %%); tabulated into the windmilling branch" % (calib["pitch_factor"], calib["chord_factor"], 100 * calib["rms_relative_error"]))),
            "cp_table": q(cp_table, "1", "derived", D("same calibrated blade-element model; Cp < 0 = windmilling")),
            "rotating_inertia": q(rotor_j, "kg·m2", "estimated", "4 x Mejzlik's mean per-blade inertia (26x12 2B/3B datasheets) + spinner shell + crank and flywheel 0.002"),
            "thrust_line_offset": q([hub[0] - cg[0], 0.0, hub[2] - cg[2]], "m", "derived", D("propeller disc centre (thrust line) relative to the inventory CG; [x_aft, y_right, z_up]")),
            "thrust_angles": q(THRUST_ANGLES, "deg", "estimated", "down 1.75 deg (Top Flite Giant P-51D manual), right 1 deg (Ziroli 98 in plans); no published full-size or 1/4-scale value"),
            "normal_force": q(nf_rows, "1", "derived", D(f"McCormick blade-element normal force per rad of disc angle of attack (Selig, AIAA 2010-7938), x rho n2 D4; solidity {sigma:.3f}")),
            "pfactor_moment": q(pm_rows, "1", "derived", D("McCormick P-factor yawing moment per rad of disc angle of attack (Selig, AIAA 2010-7938), x rho n2 D5")),
            "slipstream": {
                "hub": q(hub, "m", "derived", D("propeller disc centre on the thrust line (le frame)")),
                "wash_factor": q([0.8, 1.8], "1", "borrowed", "velocity added at the tail per disc induced velocity w (Selig, AIAA 2010-7938, eqs. 17-19, m = V/(V + w)): 0.8 at m = 0 and 1.8 at m >= 0.75, read off the plot of Fig. 5 (approximate); the text gives ~1 at static thrust (free-jet theory) and 'approaches but does not reach 2' (ideal) away from it because of the fuselage"),
                "swirl_factor": q(0.6, "1", "estimated", "part of the propeller's angular momentum that reaches the tail (wing and fuselage straighten the rest): research synthesis 0.5-0.8; Selig: the swirl offsets ~40 % of the torque roll"),
                "vertical_drift": q(1 - deps, "1", "derived", D("1 - d(eps)/d(alpha): the wake drifts with the downwashed flow")),
                "propeller_sidewash": q(1.0, "1", "borrowed", "Ribner, NACA ARR L4I12a (1944) eq. 8: far-wake crossflow of a propeller at incidence, h(a)*v_c + g(a)*N/(2*mdot), applied as published (1); also selects the piecewise swirl quadrature of the legacy pieces (P51-26: the single-centroid swirl was off by up to x2.15 against 1024-strip integration)"),
                "pieces": [{k: (q(v, "m2" if k == "area" else ("1" if k == "span_dir" else "m"), "derived", D("tail piece from geometry.json")) if k != "surface" else v) for k, v in pc.items()} for pc in slip_pieces],
            },
        },
    },
    "landing_gear": landing_gear,
}


def check_consistency(d):
    fin_ = d["aero"]["surfaces"]["vertical"]
    arp = d["reference"]["aero_reference_point"]["value"]
    S_, b_ = d["reference"]["wing_area"]["value"], d["reference"]["wing_span"]["value"]
    cy = fin_["lift_slope"]["value"] * fin_["area"]["value"] / S_ * fin_["control_effectiveness"]["value"]
    arm = fin_["position"]["value"][0] - arp[0]
    exp = {"CYdr": cy, "Cndr": -cy * arm / b_, "Cldr": cy * (fin_["position"]["value"][2] - arp[2]) / b_,
           "Cnb": fin_["lift_slope"]["value"] * fin_["area"]["value"] / S_ * arm / b_ + d["aero"]["surfaces"].get("body_cn_beta", {}).get("value", 0.0)}
    for k, v in exp.items():
        d["aero"]["coefficients"][k]["value"] = v
    # FWU-30/FWU-37: the loader also checks Clb and CYb against fin + wing-body/body keys to 1e-8. Keep the serialized
    # oracle values and close each identity with the unrounded residual (fin roll arm from the ARP, as the loader does).
    surf_, coef_ = d["aero"]["surfaces"], d["aero"]["coefficients"]
    fin_force = fin_["lift_slope"]["value"] * fin_["area"]["value"] / S_
    surf_["wing_body_cl_beta"]["value"] = coef_["Clb"]["value"] - (-fin_force * (fin_["position"]["value"][2] - arp[2]) / b_)
    surf_["body_cy_beta"]["value"] = coef_["CYb"]["value"] + fin_force
    # The loader's trapezoid/area rule (1 %) must hold on the rounded values.
    rc, tc_ = d["reference"]["root_chord"]["value"], d["reference"]["tip_chord"]["value"]
    assert abs(b_ * (rc + tc_) / 2 - S_) / S_ < 0.01 and abs(b_ * d["reference"]["mean_chord"]["value"] - S_) / S_ < 0.01


check_consistency(data)

legacy_data = data
data = upgrade(legacy_data)

# FUEL-08: finite gasoline use. BSFC is a disclosed gasoline-class estimate within the
# 406-580 g/kWh evidence band in docs/research/fuel-systems/FUEL-00/README.md; it is not
# a DA-120 measurement. FUEL-00 found no gasoline idle-flow source, so the 4.8 g/min
# baseline is explicitly estimated rather than inferred from the BSFC proxy.
data["capabilities"]["energy"] = "finite_liquid_fuel"
data["propulsion"]["fuel_consumption"] = {
    "law": "gasoline_bsfc_v1",
    "tank_id": "main_tank",
    "bsfc": q(0.500, "kg/kWh", "estimated", "FUEL-08: 500 g/kWh proxy within the documented 406-580 g/kWh small gasoline-engine evidence band (FUEL-00; Moulton 2007 and Horn 2015); not measured on the DA-120"),
    "idle_flow": q(0.000080, "kg/s", "estimated", "FUEL-08: explicit 4.8 g/min idle baseline; no published DA-120/gasoline idle flow found in FUEL-00"),
}

# --- P51-11a: hinged trailing-edge flaps (shared law controls.flaps.hinged_trailing_edge.v1, as the Vantage Jet) ----------
# Plain flaps (XP-51: plain, 32.22 sq ft, landing 50 deg, take-off/combat 20 deg; NACA MR L-566 dimension table and
# Tables III/IV). The kit settings are used: 15 deg take-off and 45 deg landing (source.json kit.flaps_deg, CARF manual).
# Span and chord fraction are the scaled full-size flap of the visual geometry. The runtime bounds the thin-airfoil shift
# as L*tanh(tau*delta/L); L is fitted here to Roskam's empirical plain-flap correction K' (Airplane Design Part VI,
# Fig. 8.13, read at c_f/c = 0.21 from the FAST-GA digitization) so the bounded shift follows K'*tau*delta.
FLAP_KPRIME = [(5, 1.000), (10, 0.999), (15, 0.979), (20, 0.868), (25, 0.728), (30, 0.662), (35, 0.620), (40, 0.588), (45, 0.562)]
cf_f = W["flap_chord_fraction"]
_th_f = math.acos(2 * cf_f - 1)
tau_f = note("flaps", "plain-flap thin-airfoil effectiveness tau", 1 - (_th_f - math.sin(_th_f)) / math.pi, f"Glauert, c_f/c {cf_f:.2f}")
_flap_err = lambda L: sum((L * math.tanh(tau_f * d / L) - k * tau_f * d) ** 2 for d, k in FLAP_KPRIME)
flap_limit = note("flaps", "effective angle limit L (deg)", min((x / 100 for x in range(600, 3000)), key=_flap_err),
                  f"least squares of L*tanh(tau*delta/L) to K'*tau*delta, 5-45 deg (rms {math.sqrt(_flap_err(min((x / 100 for x in range(600, 3000)), key=_flap_err)) / len(FLAP_KPRIME)):.2f} deg)")
flap_cd = note("flaps", "profile drag coefficient", 0.9 * cf_f ** 1.38, "Raymer eq. 12.61 (after Hoerner), plain/split flap: 0.9 (c_f/c)^1.38 x flapped-area ratio x sin^2(delta)")
# Advisory only (HUD): the full-size 165 mph IAS full-flap placard mapped to the model at equal lift coefficient
# (P-51D landing weight 9,000 lb, 233.19 sq ft): the same aerodynamic operating point, not a structural limit of the model.
_cl_placard = 9000 * 4.4482216 / (0.5 * RHO * (165 * 0.44704) ** 2 * 233.19 * 0.09290304)
flap_vmax = note("flaps", "flap speed advisory (m/s EAS)", math.sqrt(2 * mass * G0 / (RHO * S * _cl_placard)), f"165 mph placard at CL {_cl_placard:.3f}")
# P51-11a law refinements (shared optional fields, absent = the Vantage Jet law):
# - Stall onset: Roskam's plain-flap maximum-lift increment (Airplane Design Part VI, Figs. 8.31-8.33, FAST-GA
#   digitization; k3 = 1 for plain flaps) is about 0.6-0.7 of the camber increment, so a flapped section stalls at an
#   angle only kappa = 1 - dClmax/dCl0 of its camber shift earlier. With kappa = 1 (the default) 15 deg of flap lowered
#   this wing's trimmed CLmax by 10 % (research/p51/p51-11).
# - Lift reference: flap camber lift acts at the wing section's quarter chord, not at the wing-body ARP that the
#   fuselage term moved forward.
ROSKAM_BASE = [(11, 0.861), (12, 0.920), (13, 0.988), (14, 1.080), (15, 1.186), (16, 1.313), (17, 1.431), (18, 1.514)]
ROSKAM_K1_CF = [(15, 0.810), (20, 0.926), (25, 1.007)]
ROSKAM_K2 = [(15, 0.457), (20, 0.571), (25, 0.672), (30, 0.759), (35, 0.821), (40, 0.873), (45, 0.912)]
CL_ALPHA_SECTION = 6.0  # per rad, NACA 66(2)-415 about 0.105/deg (Abbott & von Doenhoff, Theory of Wing Sections)
_lerp = lambda tab, x: next(y0 + (y1 - y0) * (x - x0) / (x1 - x0) for (x0, y0), (x1, y1) in zip(tab, tab[1:]) if x0 <= x <= x1)
_ys = [W["flap_inner"] + (W["flap_outer"] - W["flap_inner"]) * (k + 0.5) / 40 for k in range(40)]
_tc = lambda y: W["root_thickness_ratio"] + (W["tip_thickness_ratio"] - W["root_thickness_ratio"]) * y / (b / 2)
tc_flap = note("flaps", "flap-span thickness ratio (chord-weighted)", sum(_tc(y) * chord(y) for y in _ys) / sum(chord(y) for y in _ys), "linear root/tip t/c over the flap span")
_k1 = _lerp(ROSKAM_K1_CF, 100 * cf_f)
_ratios = [_lerp(ROSKAM_BASE, 100 * tc_flap) * _k1 * k2 / (CL_ALPHA_SECTION * tau_f * dict(FLAP_KPRIME)[d] * math.radians(d)) for d, k2 in ROSKAM_K2]
flap_kappa = note("flaps", "stall shift fraction kappa", 1 - sum(_ratios) / len(_ratios),
                  f"mean of 1 - dClmax/dCl0 over 15-45 deg (range {1 - max(_ratios):.2f}-{1 - min(_ratios):.2f}); dClmax = base(t/c) k1(c_f/c) k2(delta), dCl0 = cl_a tau K' delta")
flap_offset = note("flaps", "flap lift reference offset (m)", x_ac_w - x_arp, "wing 25 % MAC aft of the wing-body ARP (fuselage term)")
data["capabilities"]["flaps"] = "simulated"
data["capabilities"]["gear"] = "retractable_taildragger"  # P51-11b
data["flaps"] = {
    "max_angle_deg": q(float(KIT["flaps_deg"]["landing"]), "deg", "manual", "landing setting, CARF P-51 1:4.3 manual p. 28 (source.json kit.flaps_deg); full-size P-51 50 deg (NACA MR L-566)"),
    "takeoff_angle_deg": q(float(KIT["flaps_deg"]["take_off"]), "deg", "manual", "take-off setting, CARF manual p. 28; full-size XP-51 20 deg (NACA MR L-566 Table III)"),
    "inner_span_m": q(W["flap_inner"], "m", "derived", D("flap inner end from the centreline: full-size 0.5 m x 1/4 (source.json full_size.flap)")),
    "outer_span_m": q(W["flap_outer"], "m", "derived", D("flap outer end from the centreline: full-size 3.2 m x 1/4; XP-51 flap 32.22 sq ft, chord 23/17 in (NACA MR L-566) agrees")),
    "hinge_fraction": q(1 - cf_f, "1", "derived", D(f"1 - flap chord fraction {cf_f:.2f} (scaled full-size flap)")),
    "extension_time": q(2.5, "s", "estimated", "slowed RC flap servo (typical 2-4 s radio setting); the full-size flap took about 15 s"),
    "retraction_time": q(2.5, "s", "estimated", "as extension"),
    "max_speed_mps": q(flap_vmax, "m/s", "derived", D(f"advisory: full-size 165 mph IAS full-flap placard (secondary sources) at equal CL {_cl_placard:.3f}, landing weight 9,000 lb; not a simulation clamp")),
    "elevator_mix_per_flap_fraction": q(0.0, "1", "estimated", "no radio mix: the CARF manual (flap-angle source) specifies none; Hangar 9's 7 %/14 % up mix belongs to a different airframe. The flap pitch response is left to the coupled wing/tail aerodynamics"),
    "effective_angle_limit_deg": q(flap_limit, "deg", "derived", D(f"fit of the runtime tanh bound to Roskam Part VI Fig. 8.13 K' at c_f/c {cf_f:.2f} (FAST-GA digitization), tau {tau_f:.3f}")),
    "profile_drag_coefficient": q(flap_cd, "1", "derived", D("Raymer eq. 12.61 (after Hoerner): 0.9 (c_f/c)^1.38")),
    "aerodynamic_gain": q(1.0, "1", "derived", "full shared flap law (no sensitivity variant)"),
    "stall_shift_fraction": q(flap_kappa, "1", "derived", D(f"1 - dClmax/dCl0 of a plain flap, Roskam Part VI Figs. 8.31-8.33 (FAST-GA digitization) at t/c {tc_flap:.3f}, c_f/c {cf_f:.2f}, mean over 15-45 deg; section lift slope 6.0/rad")),
    "lift_reference_offset_m": q(flap_offset, "m", "derived", D("flap camber lift at the wing's 25 % MAC: its distance aft of the wing-body ARP, which the calibrated fuselage term moved forward")),
}
validate_physical_identity(data)
parity = numeric_parity(legacy_data, data)
text = (json.dumps(data, indent=2, ensure_ascii=False) + "\n").replace("\n", "\r\n")
rows = ["| Section | Quantity | Value | How |", "| --- | --- | --- | --- |"]
for sec, name, val, how in log:
    v = ", ".join(f"{x:.4g}" for x in val) if isinstance(val, list) else f"{val:.4g}"
    rows.append(f"| {sec} | {name} | {v} | {how} |")
coef_rows = ["| Coefficient | Value | Kind |", "| --- | --- | --- |"] + [f"| {k} | {v['value']:.5g} | {v['kind']} |" for k, v in data["aero"]["coefficients"].items()]
prop_rows = ["| J | Ct | Cp |", "| --- | --- | --- |"] + [f"| {ct[0]:.2f} | {ct[1]:.4f} | {cp[1]:.4f} |" for ct, cp in zip(ct_table, cp_table)]
fwu39_rows = [f"| {n} | {c_:.6f} | {a_:.6f} | {c_ - a_:+.6f} |" for n, c_, a_ in [
    ("Clb (fin part)", CYb_v * z_v / b, CYb_v * (fin_cy - arp_y) / b), ("Clp", Clp_cg, Clp), ("Clr", Clr_cg, Clr), ("Cnp", Cnp_cg, Cnp),
    ("Cnr", Cnr_cg, Cnr), ("Cmq", Cmq_cg, Cmq)]]
report = f"""# P51-05: P-51D Mustang 120 cc physics derivation

Generated by `{SCRIPT}` from `{GEOMETRY.relative_to(ROOT).as_posix()}` and `source.json`; do not edit (regenerate). Output:
`app/data/aircraft/{OUT.name}`. Textbook methods on the scaled full-size geometry, cross-checked and calibrated against NACA flight
data and RC-class data (research: docs/research/p51-flight-realism.md); not identified on a real model. Flaps use the shared hinged
trailing-edge law (P51-11a); the gear retracts (P51-11b; its drag area is the retraction module's, CD0 is gear up).

The final JSON is upgraded to `openrc-aircraft v2` by the ID-gated standardizer. Migration numeric parity: {parity['preserved_numeric_leaves']} original leaves preserved, {parity['relocated_cladot_numeric_leaves']} relocated CLadot leaves, {parity['added_numeric_leaves']} explicit compatibility-default leaves added, {parity['numeric_differences']} differences.

Fuel uses a finite `gasoline_bsfc_v1` estimate bound to `main_tank`: BSFC 500 g/kWh is a proxy inside the 406-580 g/kWh evidence band in FUEL-00, not a DA-120 measurement. The explicit 4.8 g/min idle baseline is estimated because no gasoline idle-flow measurement was found. The generated half-tank inventory is the authored reference fill; it is distinct from the 1 l tank capacity.

Flight mass {mass:.3f} kg, CG {100 * cg_mac:.1f} % MAC, static margin {sm:.1f} % MAC, 1-g stall {Vs:.1f} m/s, start {V_start} m/s.
Throws (Hangar 9 Mustang 1.50 manual, high rate): aileron {throws['aileron']:.1f}°, elevator {throws['elevator']:.1f}°, rudder {throws['rudder']:.1f}°.
Propeller: static {rpm_static:.0f} rpm, static thrust {thrust_static:.0f} N ({thrust_static / G0:.1f} kgf), thrust/weight {thrust_static / (mass * G0):.2f}; scripted envelope and ground tests exercise modeled speed, climb, glide, takeoff and landing against literature/RC-class bands. These are not physical measurements.

## Intermediate quantities

{chr(10).join(rows)}

## Coefficients written (c_ref = S/b; moments about the ARP = wing-body ac)

{chr(10).join(coef_rows)}

## P51-19: trim against the full-size XP-51 (NACA MR L-566 Fig. 10, glide, tab 0, gear up)

Up elevator (deg) at the same nominal CL = W/(qS) and CG; the model columns are this generator's attached-oracle glide equilibrium with the
gear-down drag removed. Fitted points lie inside the attached oracle (CL <= {FIT_CL_MAX}); the others are reported only (the full-size
CL_max at Re 13e6 exceeds the model's {CL_max:.2f}). Correction {math.degrees(d_inc * (1 - deps)):+.3f} deg at the tail, Cm0 {zero_alpha_terms(inc_geo)[1]:.5f} -> {Cm0:.5f}, CL0 {zero_alpha_terms(inc_geo)[0]:.5f} -> {CL0:.5f}.

| Condition | CG (% MAC) | CL | NACA | Geometric tail | Calibrated tail | Use |
| --- | --- | --- | --- | --- | --- | --- |
{chr(10).join(fig10_rows)}

## FWU-30 and FWU-37: lateral terms of the local law

The local strip/tail law gains the roll due to sideslip and the fuselage side force that the fin does not carry, so it agrees with the
attached oracle at small sideslip without changing the oracle coefficients. `wing_body_cl_beta` {data['aero']['surfaces']['wing_body_cl_beta']['value']:.6f} /rad is the exact residual of
the oracle Clb minus the loader's fin term `-a_v S_v/S (z_fin - z_ARP)/b`: dihedral {Clb_dihedral:.4f}, low-wing interference {dihedral_low:+.4f} and wing at CL_ref
{Clb_wing:.4f}; since FWU-39 the oracle's fin term takes the same roll arm from the ARP, so nothing else remains in it. `body_cy_beta` {data['aero']['surfaces']['body_cy_beta']['value']:.6f} /rad is the oracle CYb minus the fin, the DATCOM
body slope. `body_crossflow_area` {body_cda:.6f} m2 follows the Extra's EX-14d method: Allen-Perkins eta {eta_ap} x crossflow c_d {cd_cross} x side
area {S_side:.6f} m2 ({S_side_fus:.6f} over the fuselage stations from the spinner tip, {S_side_scoop:.6f} of belly scoop below the bottom line;
canopy, gear and fin left out). Both factors are estimates; nothing here is flight identified.

## FWU-39 and FWU-25: moment references and the crossflow position

The runtime takes every authored moment derivative about the ARP and adds the moment of the authored forces about the live CG
(`Aero._global_loads`). The ARP lies {1000 * dx_arp_cg:.0f} mm ahead of and {1000 * dz_arp_cg:.0f} mm below the flight CG. The rate moments are formed about the
CG, where the rotation sets each surface's incidence, and transferred once to the ARP (`research/aero/rate_moments.py` for Cmq and Cnr, the
same signs locally for the roll terms); the force derivatives CLq, CYp and CYr keep their arms. Clb takes the fin's roll arm from the ARP.
Until FWU-39 the generator authored the about-CG values, which the runtime then transferred a second time. The last column is that second
transfer, removed here: the runtime's about-CG value changes by minus that amount.

| Derivative | Formed about the CG | Authored about the ARP | Second transfer removed |
| --- | --- | --- | --- |
{chr(10).join(fwu39_rows)}

The P51-25 rudder-per-sideslip solve uses the corrected Clb, so it re-derives the body yaw term: `body_cn_beta` {Cnb_body:.4f} /rad, total Cnb
{Cnb:.4f} /rad about the ARP, still {RUDDER_PER_SIDESLIP} deg of rudder per deg of sideslip.

`body_crossflow_position` (FWU-25) puts the crossflow part of the body side force, `-1/2 rho A sqrt(v2 + w2) v`, at the centroid of the
side profile that gives `body_crossflow_area`: model (z, y) ({side_c[0]:.4f}, {side_c[1]:.4f}) m, {1000 * (side_c[0] - cg_model_z):.0f} mm aft of and {1000 * (side_c[1] - cg_model_y):.0f} mm above the
flight CG ({S_side_fus:.6f} m2 of fuselage stations at ({_zc_f:.4f}, {_yc_f:.4f}), {S_side_scoop:.6f} m2 of belly scoop at ({_zc_s:.4f}, {_yc_s:.4f})). A crossflow
load uniform in eta c_d along the body acts there. The attached slope `body_cy_beta` stays at the ARP, where the oracle's CYb puts it.

## Propeller tables (blade-element/momentum, 4-blade {KIT['propeller']['diameter_in']:.0f}x{KIT['propeller']['pitch_in']:.0f})

{chr(10).join(prop_rows)}

## Known simplifications

- Propeller tables: blade-element model calibrated on Mejzlik's manufacturer-SIMULATED 26x12 2/3-blade tables (rms 6.5 %); the 4-blade is a prediction. The windmilling branch is the uncalibrated BEM (Mejzlik keeps Cp slightly positive past zero thrust).
- Engine: generic two-stroke torque shape scaled to one static-rpm anchor; carburettor lag and idle instability are not modelled. Fuel flow uses the finite BSFC-plus-idle estimate described above; DA-120-specific consumption remains unmeasured.
- Slipstream: tail only (fin, stab halves), no lag, no wing wash; wash factors borrowed from Selig 2010 (an RC 3D airplane), swirl factor estimated.
- Propeller normal force and P-factor: McCormick's formulas (via Selig 2010); the near-static jet normal force is omitted.
- Flaps: shared hinged-trailing-edge law (P51-11a), kit 15/45 deg settings; retractable gear (P51-11b), airborne starts stowed. Main-wheel brakes from the GP-03 wheel profile (P51-11c; limited by the shared tyre-slip law). Tail-wheel spring softer than a real one (240 Hz explicit tick rule).
- A full-size report notes 1 deg left fin offset on P-51B/D. This model has no fixed fin-incidence/yaw-bias term; a rudder control trim does not represent that geometry, so the effect is omitted.
- The neutral point is calibrated to the full-size glide value through one lumped fuselage/scoop/propeller term (K_fus {K_f:.3f}/deg, above Raymer's 0.005-0.015).
- The tail's zero-alpha flow angle is calibrated to the full-size glide trim curves through one lumped term ({math.degrees(d_inc * (1 - deps)):+.2f} deg at the tail, P51-19); the stabilizer stays at its +2 deg leading-edge-up setting (NACA ACR 4K02 confirms the sign). Reynolds similarity for the RC model is not established.
- Body directional destabilization (P51-25) is one lumped term calibrated to the P-51D steady-sideslip rudder slope (RM L6J25), applied as a Munk-type couple that fades out over the declared sideslip blend (15-25 deg) because its evidence is small-sideslip attached flow; it is not separated into fuselage, canopy and propeller parts and has no damping contribution.
- The FWU-37 body side force does not fade with sideslip, while the body yaw couple does. Its attached slope acts at the ARP,
  {1000 * (cg_model_z - x_arp):.0f} mm ahead of the flight CG, and its crossflow part at the side-area centroid (FWU-25). Past the sideslip blend these two set the
  body's yawing moment about the CG; no measured large-sideslip yaw exists for this airframe.
- The induced-flow strip map calibrates section slope and offsets so integrated wing-plus-horizontal-tail lift slope and
  zero-alpha lift reproduce aircraft-level CLa and CL0. This is a consistency calibration, not independent section data;
  Clp and detailed spanwise attached/post-stall loading remain model predictions at the current strip resolution.
- CL-dependent cross terms (Clb wing part, Clr, Cnp, adverse yaw) are frozen at CL_ref = {CL_ref:.2f}.
- Ground effect (P51-20): the shared M5-GE-1 law with constants fitted to an image-method VLM of this wing and tail; no fuselage or
  bound-vortex image in the runtime law, separated flow unchanged, not measured on a model.
"""

if "--dry" in sys.argv:  # print the intermediate table, write nothing
    print("\n".join(rows))
elif "--check" in sys.argv:
    stale = []
    if not OUT.exists() or OUT.read_bytes() != text.encode("utf-8"):
        stale.append(OUT)
    if not REPORT.exists() or REPORT.read_text() != report:
        stale.append(REPORT)
    if stale:
        sys.exit("stale: " + ", ".join(str(p.relative_to(ROOT) if p.is_relative_to(ROOT) else p) for p in stale) + f" (run {SCRIPT})")
    print("p51d_mustang_120.json and derivation.md are up to date")
else:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(text.encode("utf-8"))
    REPORT.write_text(report)
    print(f"wrote {OUT} and {REPORT}")
    print(f"mass {mass:.3f} kg, CG {100 * cg_mac:.1f} % MAC, SM {sm:.1f} % MAC, stall {Vs:.1f} m/s, start {V_start} m/s, static {rpm_static:.0f} rpm, thrust {thrust_static / G0:.1f} kgf")
