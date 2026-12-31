#!/usr/bin/env python3
"""F4U-07: physics data of the 1/4.5 F4U-1D Corsair (CARF-Models class, Moki S250 radial), derived and reproducible.

Reads the provisional 1/4.5 geometry measured on the author's R59 master (assets/aircraft/f4u-corsair-250/geometry-r59.json),
the authored inputs in source.json, the gull-wing ground-effect fit (vlm_ground_effect.json beside this script), the
Mejzlik 32x18 table and the propeller calibration beside this script (mejzlik_32x18.json; prop_calibration.json from
fit_propeller.py), the P51-06 blade-element model and the Ugly Stik data file for shared conventions and provisional
local-surface limits. Writes an openrc-aircraft v2 file natively (the v1 upgrader is ID-gated to the eight reviewed
aircraft) and derivation.md.

The method follows the P-51 generator (research/p51/p51-05/derive_physics.py): Helmbold/DATCOM lift slopes, tail
volume, strip theory, Schrenk/Reynolds spanwise stall, drag build-up, component inventory, BEM propeller and a shaft
model. Corsair-specific: the measured inverted-gull planform and dihedral (strip integral, carried by
aero.surfaces.wing_body_cl_beta), NACA 230-series sections (XFOIL with stated corrections), the VLM tail downwash and
ground effect of that planform, and retraction paths taken from R59's own gear rig. The body side force and body yaw
are calibrated to the full-size F4U-4's steady sideslips (F4U-22, NACA RM A7C05); its rolls,
elevator angles and trim are reported as checks. Nothing here validates the RC airplane.

Writes app/data/aircraft/f4u_corsair_250.json (catalog aircraft f4u-corsair-250, F4U-09).

    python research/f4u-corsair/F4U-07/derive_physics.py           # writes the JSON and the report
    python research/f4u-corsair/F4U-07/derive_physics.py --check   # fails if either file is stale
    python research/f4u-corsair/F4U-07/derive_physics.py --dry     # prints the intermediate quantities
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
from roll_damping import refer_to_wing, roll_damping_factor, strip_roll_damping_ratio, surface_roll_damping  # noqa: E402
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates  # noqa: E402
HERE = Path(__file__).resolve().parent
for extra in ("research/aircraft-standardization", "research/fuel-systems", "research/p51/p51-06"):
    if str(ROOT / extra) not in sys.path:
        sys.path.insert(0, str(ROOT / extra))
from physical_identity import validate_physical_identity  # noqa: E402
import fuel_registry  # noqa: E402
from bem import bem_tables  # noqa: E402

GEOMETRY = ROOT / "assets/aircraft/f4u-corsair-250/geometry-r59.json"
MODEL_GEOMETRY = ROOT / "assets/aircraft/f4u-corsair-250/model-geometry.json"
CRASH_GEOMETRY = ROOT / "assets/aircraft/f4u-corsair-250/crash-geometry.json"
SOURCE = ROOT / "assets/aircraft/f4u-corsair-250/source.json"
STIK = ROOT / "app/data/aircraft/jensen_ugly_stik_60.json"
GE_FILE = HERE / "vlm_ground_effect.json"
MEJZ = HERE / "mejzlik_32x18.json"
CALIB = HERE / "prop_calibration.json"
OUT_DIR = Path(os.environ.get("OPENRC_AIRCRAFT_OUTPUT_DIR", ROOT / "app/data/aircraft")).resolve()
REPORT_DIR = Path(os.environ.get("OPENRC_AIRCRAFT_REPORT_DIR", HERE)).resolve()
OUT = OUT_DIR / "f4u_corsair_250.json"
REPORT = REPORT_DIR / "derivation.md"
SCRIPT = "research/f4u-corsair/F4U-07/derive_physics.py"
GEO_SRC = "assets/aircraft/f4u-corsair-250/geometry-r59.json (F4U-06: R59 visual master measured at 1/4.5; provisional until g1)"
IN, FT2, LB = 0.0254, 0.09290304, 0.45359237
RHO, G0, NU = 1.225, 9.80665, 1.46e-5


def load_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


g = load_json(GEOMETRY)
src = load_json(SOURCE)
KIT, FULL, SEC = src["kit"], src["full_size"], src["sections"]
SETUPS = KIT["reference_setups"]
KS = KIT["kit_setup"]
SLOT = src["slotted_flap"]
SCALE = KIT["scale"]
AREA_SCALE = SCALE * SCALE
SCALE_TXT = f"1/{1 / SCALE:g}"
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


D = lambda how: f"{SCRIPT}: {how}"


def helmbold(aspect, kappa, half_chord_sweep=0.0):
    t = math.tan(half_chord_sweep)
    return 2 * math.pi * aspect / (2 + math.sqrt(aspect ** 2 / kappa ** 2 * (1 + t * t) + 4))


def flap_tau(cf):
    th = math.acos(2 * cf - 1)
    return 1 - (th - math.sin(th)) / math.pi


def lerp_table(tab, x):
    if x <= tab[0][0]:
        return tab[0][1]
    for (x0, y0), (x1, y1) in zip(tab, tab[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return tab[-1][1]


def median_filter(values, half=3):
    out = []
    for i in range(len(values)):
        window = sorted(values[max(0, i - half):i + half + 1])
        out.append(window[len(window) // 2])
    return out


# --- Wing planform (measured right half, mirrored) ---------------------------------------------------------------
WS = g["wing_sections"]
semi = g["hull"]["wing_tip"][1]
b = note("reference", "b (m)", 2 * semi, f"R59 x {SCALE_TXT}; {KIT['name']} quotes {KIT['span_m']} m")
ys = [r["station"] for r in WS] + [semi]
cs = [r["chord"] for r in WS] + [0.0]
les = [r["le"][0] for r in WS] + [g["hull"]["wing_tip"][0]]
zs = [r["mid"][2] for r in WS] + [WS[-1]["mid"][2]]
tcs = [r["thickness_ratio"] for r in WS] + [WS[-1]["thickness_ratio"]]
incs = median_filter([math.radians(r["incidence_deg"]) for r in WS]) + [math.radians(WS[-1]["incidence_deg"])]


def at(y, values):
    y = abs(y)
    if y <= ys[0]:
        return values[0]
    for k in range(len(ys) - 1):
        if ys[k] <= y <= ys[k + 1]:
            return values[k] + (values[k + 1] - values[k]) * (y - ys[k]) / (ys[k + 1] - ys[k])
    return values[-1]


chord = lambda y: at(y, cs)
N_INT = 2000
grid = [semi * (k + 0.5) / N_INT for k in range(N_INT)]
dy_int = semi / N_INT
integral = lambda f, lo=0.0, hi=None: sum(f(y) for y in grid if lo <= y <= (semi if hi is None else hi)) * dy_int
S_r59 = 2 * integral(chord)
S = note("reference", "S (m2)", FULL["wing_area_ft2"] * FT2 * AREA_SCALE, f"published 314 sq ft x ({SCALE_TXT})2 (F4U-01); the measured R59 planform integrates to {S_r59:.4f} m2 ({100 * (S_r59 / (FULL['wing_area_ft2'] * FT2 * AREA_SCALE) - 1):+.1f} %); {KIT['name']} quotes {KIT['wing_area_m2']} m2")
c_ref = note("reference", "c_ref = S/b (m)", S / b, "v1 coefficient reference length (not the MAC)")
AR = note("reference", "AR = b2/S", b * b / S, "")
mac = note("reference", "MAC (m)", 2 / S_r59 * integral(lambda y: chord(y) ** 2), f"measured planform, (2/S) int c2 dy; NACA RM A7C05 94.00 in x {SCALE_TXT} = {FULL['mac_in'] * IN * SCALE:.4f} m")
y_mac = note("reference", "MAC span station (m)", 2 / S_r59 * integral(lambda y: chord(y) * y), "")
mac_le_x = note("reference", "MAC leading edge (x_aft m)", 2 / S_r59 * integral(lambda y: chord(y) * at(y, les)), "chord-weighted leading edge")
# Equivalent trapezoid of the same area and MAC: the loader's planform fields and equal-area strips use it.
ratio = mac / c_ref
aq, bq = 1 - 0.75 * ratio, 1 - 1.5 * ratio
lam = (-bq - math.sqrt(bq * bq - 4 * aq * aq)) / (2 * aq)
cr = 2 * c_ref / (1 + lam)
ct = lam * cr
note("reference", "equivalent trapezoid root, tip (m), taper", [cr, ct, lam], "same S and MAC as the measured planform; measured root chord " + f"{WS[0]['chord']:.4f} m (NACA 105 in x {SCALE_TXT} = {FULL['root_chord_in'] * IN * SCALE:.4f})")
qc = lambda y: at(y, les) + 0.25 * chord(y)
hc = lambda y: at(y, les) + 0.5 * chord(y)
sweep_hc = note("reference", "half-chord sweep (deg)", math.degrees(math.atan2(hc(0.8 * semi) - hc(0.2 * semi), 0.6 * semi)), "measured, 20-80 % semi-span")
sweep_hc = math.radians(sweep_hc)
# The R59 visual master models the wing at about 0 deg to the thrust line; the pilot's handbook gives the incidence.
# R59's station-to-station twist stays in the strip offsets (zero mean).
i_w_r59 = math.degrees(2 / S_r59 * integral(lambda y: chord(y) * at(y, incs)))
i_w = note("aero", "mean wing incidence (deg)", FULL["wing_incidence_deg"], f"AN 01-45HA-1 Appendix I p. 64: +2 deg, thrust line to wing chord line; the R59 visual master's chord-weighted station incidence is {i_w_r59:.3f} deg")
i_w = math.radians(i_w)
tc_mean = 2 / S_r59 * integral(lambda y: chord(y) * at(y, tcs))
note("aero", "chord-weighted thickness ratio", tc_mean, "measured sections (NACA 23018 root to 23009 tip)")

# Gull dihedral: chord-plane slope, smoothed over +-0.04 m; area-weighted cos2 for the projected lift slope.
def dihedral(y):
    h = 0.04
    y0, y1 = max(0.0, y - h), min(semi - 0.02, y + h)
    return math.atan2(at(y1, zs) - at(y0, zs), y1 - y0)


cos2_gamma = note("aero", "area-weighted cos2(dihedral)", 2 / S_r59 * integral(lambda y: chord(y) * math.cos(dihedral(y)) ** 2), "projected lift of the gull panels")
gamma_inner = math.degrees(dihedral(0.2))
gamma_outer = math.degrees(dihedral(0.8))
note("aero", "local dihedral at y 0.20 / 0.80 m (deg)", [gamma_inner, gamma_outer], "inverted gull: anhedral inboard, dihedral outboard (F4U-06)")

# --- Sections: measured NACA 23012 data (TR 586) set the level; XFOIL supplies only the thickness trend -------------
POL = SEC["xfoil"]["polars"]
MEAS = SEC["measured"]
M12, M15 = MEAS["naca_23012"], MEAS["naca_23015"]
TC_OF = {"NACA 23012": 0.12, "NACA 23015": 0.15, "NACA 23018": 0.18}
FINISH = SEC["finish_clmax_decrement"]


def xfoil(key, tc, re):
    """XFOIL value interpolated in thickness (clamped 12-18 %) and log Reynolds number (clamped 0.5-1 million)."""
    tc = min(max(tc, 0.12), 0.18)
    lre = math.log10(min(max(re, 5e5), 1e6))
    by_tc = {}
    for p in POL:
        by_tc.setdefault(TC_OF[p["airfoil"]], {})[math.log10(p["reynolds"])] = p[key]
    rows = []
    for t in sorted(by_tc):
        lo, hi = by_tc[t][math.log10(5e5)], by_tc[t][math.log10(1e6)]
        rows.append((t, lo + (hi - lo) * (lre - math.log10(5e5)) / (math.log10(1e6) - math.log10(5e5))))
    return lerp_table(rows, tc)


def clmax_23012(re):
    """TR 586 measured 23012 maximum lift, interpolated in log effective Reynolds number."""
    return lerp_table([(math.log10(r), c) for r, c in zip(M12["reynolds_effective"], M12["clmax"])], math.log10(re))


def section(key, tc, re):
    """Measured 23012 level x XFOIL thickness ratio (lift slope, clmax); measured angle and moment with the XFOIL
    thickness increment for sections thicker than the measured 23015."""
    if key == "clmax":
        return clmax_23012(re) * xfoil("clmax", tc, re) / xfoil("clmax", 0.12, re) - FINISH
    if key == "cl_alpha_per_rad":
        return math.degrees(M12["cl_alpha_per_deg"]) * xfoil("cl_alpha_per_rad", tc, re) / xfoil("cl_alpha_per_rad", 0.12, re)
    if key == "alpha0_deg":
        return lerp_table([(0.12, M12["alpha0_deg"]), (0.15, M15["alpha0_deg"])], tc)
    if key == "cm":
        return M15["cm_ac"] + (xfoil("cm", tc, re) - xfoil("cm", 0.15, re) if tc > 0.15 else 0.0)
    raise KeyError(key)


V_cruise_guess = 25.0
cla_sec = 2 / S_r59 * integral(lambda y: chord(y) * section("cl_alpha_per_rad", at(y, tcs), V_cruise_guess * chord(y) / NU))
kappa = note("aero", "section lift slope / 2pi", cla_sec / (2 * math.pi), f"chord-weighted {cla_sec:.3f}/rad at 25 m/s: NACA TR 586 23012 {M12['cl_alpha_per_deg']}/deg x the XFOIL thickness trend (XFOIL alone gives {2 / S_r59 * integral(lambda y: chord(y) * xfoil('cl_alpha_per_rad', at(y, tcs), V_cruise_guess * chord(y) / NU)):.2f}/rad)")
alpha0 = note("aero", "wing zero-lift angle (deg)", 2 / S_r59 * integral(lambda y: chord(y) * section("alpha0_deg", at(y, tcs), V_cruise_guess * chord(y) / NU)), "NACA TR 586: 23012 -1.2, 23015 -1.1 deg, chord-weighted")
cm_ac = note("aero", "section Cm_ac", 2 / S_r59 * integral(lambda y: chord(y) * section("cm", at(y, tcs), V_cruise_guess * chord(y) / NU)), "NACA TR 586 23015 -0.008 plus the XFOIL thickness increment beyond 15 %, chord-weighted")
note("aero", "measured / XFOIL clmax at Re 0.5 and 1.0 million (23012)", [clmax_23012(5e5) / xfoil("clmax", 0.12, 5e5), clmax_23012(1e6) / xfoil("clmax", 0.12, 1e6)], "NACA TR 586 against XFOIL: XFOIL's free-transition clmax runs about 16 % high at model Reynolds numbers")

# --- Fuselage ------------------------------------------------------------------------------------------------------
FS = g["fuselage_stations"]
nose_x = g["nose"]["spinner_tip"][0]
tail_x = g["hull"]["tail_end"][0]
fus_len = note("fuselage", "length, spinner tip to tail cone (m)", tail_x - nose_x, f"R59 x {SCALE_TXT}; {KIT['name']} length {KIT['length_m']} m; full-size 33.3 ft x {SCALE_TXT} = {33.3 * 12 * IN * SCALE:.4f} m")
fus_w = 2 * max(s["half_width"] for s in FS)
fus_d = max(s["top"] - s["bottom"] for s in FS)
note("fuselage", "max width, depth (m)", [fus_w, fus_d], "fuselage and cowl stations")
side_area = sum((s1["x"] - s0["x"]) * 0.5 * ((s0["top"] - s0["bottom"]) + (s1["top"] - s1["bottom"])) for s0, s1 in zip(FS, FS[1:]))
note("fuselage", "side area (m2)", side_area, "integrated stations")


def shoelace(points):
    a = cu = cv = 0.0
    for (u0, v0), (u1, v1) in zip(points, points[1:] + points[:1]):
        cross = u0 * v1 - u1 * v0
        a += cross
        cu += (u0 + u1) * cross
        cv += (v0 + v1) * cross
    a *= 0.5
    return abs(a), cu / (6 * a), cv / (6 * a)


# FWU-25: the crossflow force acts at the centroid of the same side profile (uniform eta c_d along the body): the
# closed polygon out along the station top line and back along the bottom line, whose area is the strip integral above.
_side_a, side_cx, side_cz = shoelace([(s_["x"], s_["top"]) for s_ in FS] + [(s_["x"], s_["bottom"]) for s_ in reversed(FS)])
assert abs(_side_a - side_area) < 1e-12
note("fuselage", "side-area centroid (x_aft, z_up m)", [side_cx, side_cz], "polygon through the station top and bottom lines; same area as the strip integral")


def fus_top(x):
    for s0, s1 in zip(FS, FS[1:]):
        if s0["x"] <= x <= s1["x"]:
            return s0["top"] + (s1["top"] - s0["top"]) * (x - s0["x"]) / (s1["x"] - s0["x"])
    return FS[-1]["top"]


# --- Horizontal tail: NACA areas, measured layout ------------------------------------------------------------------
SS = g["stabilizer_sections"]
hs = g["hull"]["stab_tip"][1]
Sh = note("tail", "Sh (m2)", FULL["horizontal_tail_area_ft2"] * FT2 * AREA_SCALE, f"NACA RM A7C05 55.9 sq ft x ({SCALE_TXT})2; R59 measures {2 * sum(0.5 * (a['chord'] + c['chord']) * (c['station'] - a['station']) for a, c in zip(SS, SS[1:])):.4f} m2")
bh = 2 * hs
AR_h = bh * bh / Sh
mach_h = sum(r["chord"] ** 2 for r in SS) / sum(r["chord"] for r in SS)
xh_ac = sum((r["le"][0] + 0.25 * r["chord"]) * r["chord"] for r in SS) / sum(r["chord"] for r in SS)
zh = sum(r["mid"][2] * r["chord"] for r in SS) / sum(r["chord"] for r in SS)
note("tail", "horizontal ac (x_aft, z_up m)", [xh_ac, zh], "chord-weighted quarter chord of the measured stabilizer")
cf_e = note("tail", "elevator chord fraction (aft of hinge)", FULL["elevator_area_aft_of_hinge_ft2"] / FULL["horizontal_tail_area_ft2"], f"NACA area ratio 21.9/55.9; {FULL['elevator_balance_area_ft2']} sq ft balance ahead of the hinge")
crh = SS[0]["chord"]

# --- Vertical tail: NACA area, measured fin above the fuselage ------------------------------------------------------
FN = g["fin_sections"]
fin_exposed = [r for r in FN if r["station"] >= fus_top(r["le"][0] + 0.5 * r["chord"])]
Sv = note("tail", "Sv (m2)", FULL["vertical_tail_area_ft2"] * FT2 * AREA_SCALE, f"NACA RM A7C05 22.0 sq ft x ({SCALE_TXT})2 (measured fin agrees when cut at the fuselage top, F4U-06)")
fin_root_z = fin_exposed[0]["station"]
fin_top_z = g["hull"]["fin_top"][2]
h_v = note("tail", "fin height above the fuselage (m)", fin_top_z - fin_root_z, "")
fin_cz = sum(r["station"] * r["chord"] for r in fin_exposed) / sum(r["chord"] for r in fin_exposed)
xv_ac = sum((r["le"][0] + 0.25 * r["chord"]) * r["chord"] for r in fin_exposed) / sum(r["chord"] for r in fin_exposed)
note("tail", "fin ac (x_aft, z_up m)", [xv_ac, fin_cz], "chord-weighted quarter chord of the exposed fin")
cf_r = note("tail", "rudder chord fraction (aft of hinge)", FULL["rudder_area_aft_of_hinge_ft2"] / FULL["vertical_tail_area_ft2"], "NACA area ratio 13.0/22.0")

# --- CG from the reference setup -----------------------------------------------------------------------------------
setup_cg = [s_["cg_aft_of_wing_le_at_fuselage_mm"] / 1000 * b / s_["span_m"] for s_ in SETUPS]
x_cg_target = note("balance", "CG (x_aft m)", sum(setup_cg) / len(setup_cg), f"mean of the three Corsair manuals scaled to {b:.3f} m (" + ", ".join(f"{s_['name'].split(' (')[0]} {s_['cg_aft_of_wing_le_at_fuselage_mm']:.0f} mm -> {1000 * c_:.1f} mm" for s_, c_ in zip(SETUPS, setup_cg)) + "); the leading edge is straight inboard (x 0 at the root)")
cg_mac = note("balance", "CG (% MAC)", 100 * (x_cg_target - mac_le_x) / mac, "")
cg_mac /= 100
spar_cg = [100 * (f_ * WS[0]["chord"] - 0.011 * b / KS["span_m"] - mac_le_x) / mac for f_ in (0.25, 0.30, 0.33)]
note("balance", "CARF cross-check: CG for a main spar at 25 / 30 / 33 % root chord (% MAC)", spar_cg, "CARF manual: 10-12 mm ahead of the main spar, station not given; the 230 series is thickest at 30 % chord")

# --- Lift slopes, downwash, neutral point --------------------------------------------------------------------------
GE = load_json(GE_FILE)
CLa_w = note("aero", "CLa wing (1/rad)", helmbold(AR, kappa, sweep_hc) * cos2_gamma, "Helmbold/DATCOM x area-weighted cos2(gull dihedral)")
CLa_h = note("aero", "CLa horizontal (1/rad)", helmbold(AR_h, 0.9), f"Helmbold, AR {AR_h:.2f}")
eta_h = note("aero", "tail dynamic pressure ratio", 0.9, "estimated baseline; the runtime adds the propeller slipstream separately")
deps = note("aero", "d(eps)/d(alpha)", GE["free_air"]["tail_downwash_per_CL"] * CLa_w, f"F4U-07 VLM tail downwash per unit wing CL {GE['free_air']['tail_downwash_per_CL']:.4f} rad x CLa_w; the elliptic estimate 2 CLa_w/(pi AR) gives {2 * CLa_w / (math.pi * AR):.3f}")
slope_h = note("aero", "effective tail slope (1/rad)", CLa_h * eta_h * (1 - deps), "CLa_h eta (1 - deps/dalpha)")
CLa = note("aero", "CLa airplane (1/rad)", CLa_w + slope_h * Sh / S, "wing + tail")
x_ac_w = mac_le_x + 0.25 * mac
x_qc_root = (qc(0.0) - nose_x) / fus_len
# Neutral-point target, stick-fixed and power-off like the simulator's static stability: the NACA F4U-4 stick-free,
# power-on point plus the XP-51's measured power shift (glide 34.2 vs cruise 30.8 % MAC, both stick-fixed) plus the
# middle of a 2-5 % MAC stick-free allowance.
NP_POWER_SHIFT, NP_FREE_SHIFT = 0.034, 0.035
NP_TARGET = FULL["neutral_point_stick_free_power_on_mac"]["flaps_gear_up"] + NP_POWER_SHIFT + NP_FREE_SHIFT


def neutral_point(k_f):
    dx = k_f * fus_w ** 2 * fus_len / (mac * S) * 180 / math.pi / CLa_w * mac
    x_a = x_ac_w - dx
    cma = -slope_h * Sh / S * (xh_ac - x_a) / c_ref
    return x_a - cma / CLa * c_ref, x_a, dx


lo_k, hi_k = 0.0, 0.1
for _ in range(80):
    mid_k = 0.5 * (lo_k + hi_k)
    lo_k, hi_k = (mid_k, hi_k) if neutral_point(mid_k)[0] > mac_le_x + NP_TARGET * mac else (lo_k, mid_k)
K_FUS = note("aero", "K_fus (per deg)", 0.5 * (lo_k + hi_k), f"CALIBRATED hypothesis: puts the stick-fixed power-off neutral point at {100 * NP_TARGET:.1f} % MAC = NACA RM A7C05 30 % (stick-free, power on, F4U-4) + {100 * NP_POWER_SHIFT:.1f} % power shift (XP-51, NACA 19930092575, as the P-51 calibration) + {100 * NP_FREE_SHIFT:.1f} % stick-free allowance (estimated, 2-5 %). Raymer Fig. 16.14 gives about 0.007 for a wing root quarter chord at {100 * x_qc_root:.0f} % of the body; the P-51's calibration also needed several times Raymer (0.033)")
_, x_arp, dx_f = neutral_point(K_FUS)
x_arp = note("aero", "wing-body ac = ARP (x_aft m)", x_arp, f"wing ac at 25 % MAC {x_ac_w:.4f} moved {dx_f * 1000:.1f} mm forward by the calibrated fuselage, cowl and propeller term")
arp_z = WS[0]["mid"][2]
l_h = xh_ac - x_arp
Cma = note("aero", "Cma about ARP (1/rad, c_ref)", -slope_h * Sh / S * l_h / c_ref, "tail only: the ARP is the wing-body ac")
x_np = x_arp - Cma / CLa * c_ref
np_mac = note("aero", "stick-fixed power-off neutral point (% MAC)", 100 * (x_np - mac_le_x) / mac, f"the calibration target; uncalibrated Raymer K_fus 0.007 gives {100 * (neutral_point(0.007)[0] - mac_le_x) / mac:.1f} %")
sm = note("aero", "static margin at the CG (% MAC)", np_mac - 100 * cg_mac, "")
CL0_w = CLa_w * (i_w - math.radians(alpha0))
eps0 = GE["free_air"]["tail_downwash_per_CL"] * CL0_w
i_h = math.radians(1.25)
inc_eff = note("aero", "tail effective incidence (rad)", (i_h - eps0) / (1 - deps), "(i_h - eps0)/(1 - deps/dalpha), stabilizer 1.25 deg (NACA RM A7C05; reference line taken as the thrust line); R59 models 0 deg. Not calibrated to trim data")
CL0 = note("aero", "CL0", CL0_w + slope_h * Sh / S * inc_eff, "wing at its mean incidence with camber + tail at zero body alpha")
Cm0 = note("aero", "Cm0 about ARP", cm_ac * mac / c_ref - slope_h * Sh / S * l_h / c_ref * inc_eff, "section Cm_ac + tail at zero body alpha")

# --- Controls: Phoenix reference throws on this airframe's surface chords -------------------------------------------
SURF = g["surfaces"]
ail = SURF["aileron_right"]
y1a, y2a = ail["span"]
A_ail = FULL["aileron_area_aft_of_hinge_both_ft2"] / 2 * FT2 * AREA_SCALE
cf_a = note("controls", "aileron chord fraction (aft of hinge)", A_ail / integral(chord, y1a, y2a), f"NACA 18.1 sq ft (both) x ({SCALE_TXT})2 over the wing area of the measured aileron span {y1a:.3f}-{y2a:.3f} m")
flap_spans = [SURF[k]["span"] for k in ("flap_right_1", "flap_right_2", "flap_right_3")]
y1f, y2f = flap_spans[0][0], flap_spans[-1][1]
A_flap = FULL["flap_area_total_ft2"] / 2 * FT2 * AREA_SCALE
cf_f = note("controls", "flap chord fraction", A_flap / integral(chord, y1f, y2f), f"NACA 36.4 sq ft (both) x ({SCALE_TXT})2 over the measured flap span {y1f:.3f}-{y2f:.3f} m (three panels)")
def throw_deg(mm, model_span, surface_chord):
    return math.degrees(math.asin(min(1.0, mm / 1000 * b / model_span / surface_chord)))


def median(values):
    v = sorted(values)
    return v[len(v) // 2] if len(v) % 2 else 0.5 * (v[len(v) // 2 - 1] + v[len(v) // 2])


# Widest surface chords aft of the hinge (NACA area fractions on the measured planform): the Black Horse manual
# measures throws there; the others do not say.
chord_ail = cf_a * chord(y1a)
chord_elev = cf_e * crh
chord_rud = cf_r * max(r["chord"] for r in fin_exposed)
chord_flap = cf_f * chord(y1f)
SURFACE_CHORD = {"aileron": chord_ail, "elevator": chord_elev, "rudder": chord_rud, "flaps": chord_flap}
per_setup = {s_["name"]: {axis: {rate: throw_deg(mm, s_["span_m"], SURFACE_CHORD[axis]) for rate, mm in rates.items()}
                          for axis, rates in s_["throws_mm"].items()} for s_ in SETUPS}
KT = KS["throws_mm"]
kit_mm = {"aileron": KT["aileron"]["up"], "elevator": KT["elevator"]["up"], "rudder": KT["rudder"]["each_side"]}
# The CARF manual gives one recommended set: the throws a pilot flies by the manual, i.e. the normal rate. The maximum
# (high-rate) throw adds the other Corsair manuals' median high/low ratio; the elevator's stays inside CARF's
# 35 mm take-off allowance.
normal_deg = {k: throw_deg(mm, KS["span_m"], SURFACE_CHORD[k]) for k, mm in kit_mm.items()}
low_fraction = {k: median([per_setup[n][k]["low"] / per_setup[n][k]["high"] for n in per_setup]) for k in normal_deg}
throws = {k: normal_deg[k] / low_fraction[k] for k in normal_deg}
# FWU-32: the CARF differential (less down than up) on the same chord and the same normal/high ratio, so the normal rate
# moves each aileron exactly the manual's millimetres.
normal_aileron_down = throw_deg(KT["aileron"]["down"], KS["span_m"], chord_ail)
aileron_down = normal_aileron_down / low_fraction["aileron"]
assert throws["elevator"] <= throw_deg(KT["elevator"]["up_take_off"], KS["span_m"], chord_elev)
EXPO = next(s_["expo"] for s_ in SETUPS if "expo" in s_)
THROW_SRC = (f"high rate = the CARF manual's recommended normal-rate throw / the median low/high ratio of three Corsair manuals. CARF manual ({KS['url']}): aileron {KT['aileron']['up']:.0f} mm up / {KT['aileron']['down']:.0f} mm down (differential), elevator {KT['elevator']['up']:.0f} mm, "
             f"rudder {KT['rudder']['each_side']:.0f} mm, converted on this airframe's widest surface chords (aileron {chord_ail:.3f}, elevator {chord_elev:.3f}, rudder {chord_rud:.3f} m; NACA area fractions)")
for k in throws:
    note("controls", f"{k} high (deg), normal (deg), normal fraction", [throws[k], normal_deg[k], low_fraction[k]], "normal = the CARF manual's recommended throw; high = normal / the median low/high of three Corsair manuals (" + ", ".join(f"{per_setup[n][k]['low'] / per_setup[n][k]['high']:.2f}" for n in per_setup) + "); their high rates on this airframe: " + ", ".join(f"{per_setup[n][k]['high']:.1f}" for n in per_setup))
note("controls", "aileron down high (deg), normal (deg)", [aileron_down, normal_aileron_down], f"FWU-32: CARF {KT['aileron']['down']:.0f} mm down against {KT['aileron']['up']:.0f} mm up, the same normal fraction as the up throw")
note("controls", "elevator take-off up throw (deg)", throw_deg(KT["elevator"]["up_take_off"], KS["span_m"], chord_elev), f"CARF: up to {KT['elevator']['up_take_off']:.0f} mm for take-off only; the elevator high rate stays below it")
flap_settings = {k: KS["flaps_deg"][k] for k in ("take_off", "landing")}
note("controls", "flap take-off / landing (deg)", [flap_settings["take_off"], flap_settings["landing"]], f"CARF manual: no flap for take-off, at most 30 deg on approach (useful {KS['flaps_deg']['useful_max']:.0f}, mechanical {KS['flaps_deg']['max']:.0f}); the three smaller manuals' landing settings on this flap chord ({chord_flap:.3f} m): " + ", ".join(f"{per_setup[n]['flaps']['landing']:.1f}" for n in per_setup))
k_flap = note("controls", "flap effectiveness correction", 0.8, "estimated (DATCOM range 0.6-0.9), as the P-51")
tau_e = flap_tau(cf_e) * k_flap
ELEVATOR_CAMBER_FRACTION = note("tail", "elevator camber fraction", 0.6, "FWU-33: split-camber elevator (BG-05d); chosen by the tail normal-force scan in docs/research/fixed-wing-unification/FWU-f4u-landing.md (0.5 leaves -0.02/rad at 20 deg incidence)")
ce_h = note("controls", "elevator effectiveness (local)", tau_e / (1 - deps), f"tau {tau_e:.3f} / (1 - deps/dalpha)")
CLde = note("aero", "CLde (1/rad)", slope_h * ce_h * Sh / S, "")
Cmde = note("aero", "CMde (1/rad)", -CLde * l_h / c_ref, "")
tau_a = flap_tau(cf_a) * k_flap
CLda_each = CLa_w * tau_a * integral(chord, y1a, y2a) / S
# F4U-22: opposite incidence on the two halves induces more downwash than the symmetric loading behind CLa_w. FWU-38 put
# that into Clp; the aileron and gull-dihedral strip integrals need the same lattice's factor for their own shapes.
_wing_planform = list(zip(ys, cs))
f_aileron = note("aero", "antisymmetric factor, aileron", antisymmetric_factor(b, _wing_planform, lambda y: float(y1a <= y <= y2a), kappa=kappa), "F4U-22: kappa-Weissinger lattice over strip, incidence step on the aileron span")
Clda = -f_aileron * CLa_w * tau_a * integral(lambda y: chord(y) * y, y1a, y2a) / (S * b)
note("aero", "Clda_right (1/rad)", Clda, "strip theory over the measured aileron span and chord x the antisymmetric factor (F4U-22)")

# --- Inventory (le frame) ------------------------------------------------------------------------------------------
NOSE = g["nose"]
# F4U-08: contacts from the delivered GearRetract (compiled by F4U-05).
# Downlocked contacts remain in the wheel plane, radius below the centre. Unlocked
# paths follow the tyre mesh's lowest support as it rotates (F4U-08-R1).
# Model frame [x right, y up, z aft] -> le [x_aft, y_right, z_up].
MG = load_json(MODEL_GEOMETRY)
WHEEL_ROLE = {"main_left": "left", "main_right": "right", "tail": "tail"}
to_le = lambda p: [p[2], p[0], p[1]]
GW = {key: {"path": [to_le(p) for p in MG["gear"]["wheels"][role]["contact_model"]],
            "centre_down": to_le(MG["gear"]["wheels"][role]["center_model"][-1]),
            "radius": MG["gear"]["wheels"][role]["radius_m"]} for key, role in WHEEL_ROLE.items()}
for wheel in GW.values():
    wheel["contact_down"] = wheel["path"][-1]
spinner_back = NOSE["spinner_back_x"]
prop_x = NOSE["propeller_plane"][0]
rc_fw = prop_x + 0.24  # Moki S250 from propeller flange to the back of its cast radial mount (estimated)
cp_z = arp_z
FUEL_BLEND = "gasoline_premix_40_1"
TANK_L = KIT["fuel_tank_l"]
FUEL_KG = TANK_L * 1e-3 * fuel_registry.blend_density(FUEL_BLEND) * 0.5
anc_rec = load_json(MEJZ)["props"][KIT["engine"]["anchor"]["table"]]
PR = KIT["propeller"]
PROP_D = PR["diameter_in"] * IN
PROP_P = PR["pitch_in"] * IN
prop_inertia = PR["mass_kg"] * PROP_D ** 2 * PR["blades"] / 24
aileron_mid = 0.5 * (y1a + y2a)
flap_mid = 0.5 * (y1f + y2f)
wing_z_mac = at(y_mac, zs)
ENERGY_SOURCES = {"fuel (half tank)": "gasoline"}
E = KIT["engine"]


def full(*v):
    """Airframe stations laid out in full-size metres from the R59 root (le frame), scaled to the model. Component
    offsets from measured features (tank behind the firewall, wheel above its contact) stay hardware-sized."""
    return [x * SCALE for x in v]


items = [
    # The loader caps one inventory item at 5 kg; the 5.4 kg engine is split into its core and its mount and exhaust.
    ("engine Moki S250: crankcase, cylinders, heads, carburettor", E["mass_engine_kg"] - 0.65, "manual", E["sources"] + "; less 0.65 kg for the mount and collector ring (estimated split)", [prop_x + 0.11, 0.0, 0.0], [0.20, 0.33, 0.33], "estimated", "crankcase on the thrust line, cylinders just inside the cowl lip (CARF: the engine is barely smaller than the cowl)", "engine_main"),
    ("engine Moki S250: cast radial mount and collector ring", 0.65, "estimated", "share of the manual's 5.4 kg (estimated split)", [prop_x + 0.19, 0.0, 0.0], [0.08, 0.30, 0.30], "estimated", "behind the cylinders, ahead of the firewall", "engine_mount_exhaust"),
    ("ignition module, sensor lead and switch", 0.18, "estimated", "Moki manual: separate screened ignition cylinder, mounted away from the engine", [rc_fw + 0.05, 0.0, 0.05], None, "estimated", "behind the firewall", "ignition_module"),
    (f"propeller {PR['name']}", PR["mass_kg"], "estimated", PR["mass_source"], [prop_x, 0.0, 0.0], [0.03, PROP_D, PROP_D], "measured", "propeller plane of the R59 nose (geometry-r59.json)", "propeller_main"),
    ("spinner and hub", 0.15, "estimated", "small aluminium hub cap, as the F4U-1D's", [spinner_back - 0.04, 0.0, 0.0], [0.10, 0.09, 0.09], "measured", "R59 spinner", "spinner_main"),
    ("firewall bolts, blind nuts and thrust spacers", 0.10, "estimated", "M5 bolts and large spacers for 2.5 deg right thrust (CARF manual); the cast radial mount is in the engine mass", [rc_fw, 0.0, 0.0], None, "estimated", "the model's firewall: propeller plane + 0.24 m", "engine_mount"),
    ("cowl (composite, about 335 mm)", 0.60, "estimated", "CARF composite cowl; R59 cowl width x 1/4.5", [0.5 * (NOSE["cowl_front_x"] + NOSE["cowl_rear_x"]), 0.0, 0.0], [NOSE["cowl_rear_x"] - NOSE["cowl_front_x"], 2 * NOSE["cowl_half_width"], 2 * NOSE["cowl_half_width"]], "measured", "R59 cowl", "cowl_main"),
    ("fuel tank 1 l (empty) with lines", 0.20, "estimated", "gasoline tank with clunk and lines", [rc_fw + 0.10, 0.0, -0.02], None, "estimated", "behind the firewall", "fuel_tank"),
    ("fuel (half tank)", FUEL_KG, "derived", f"half of the {TANK_L:.1f} l tank x {fuel_registry.blend_source(FUEL_BLEND)} (registry 40:1 premix; Moki asks for 50:1, a negligible density difference)", [rc_fw + 0.10, 0.0, -0.02], [0.16, 0.10, 0.0625], "estimated", "uniform liquid box in the tank", "fuel_flight"),
    ("ignition battery 2S LiPo", 0.15, "estimated", "Moki manual: 2S LiPo or LiFe, 6-9 V", [rc_fw + 0.03, 0.0, -0.08], None, "estimated", "below the tank", "ignition_battery"),
    ("receiver batteries 2S LiFe (2)", 0.30, "estimated", "two 2100 mAh LiFe packs (redundant)", [rc_fw + 0.06, 0.0, -0.09], None, "estimated", "forward fuselage floor", "receiver_batteries"),
    ("receiver, switches, power distribution", 0.12, "estimated", "receiver, two switches, harnesses", full(1.50, 0.0, -0.25), None, "estimated", "under the cockpit floor", "receiver_radio"),
    ("retract and gear-door air system", 0.25, "estimated", "Sierra retracts and Robart door cylinders need an air tank, valves and lines", full(1.25, 0.0, -0.40), None, "estimated", "fuselage floor near the wing", "retract_air"),
    ("aileron servo left", 0.08, "estimated", "20-25 kg cm class servo", [0.5 * chord(aileron_mid), -aileron_mid, at(aileron_mid, zs)], [0.03, 0.04, 0.02], "estimated", "aileron span midpoint", "servo_aileron_left"),
    ("aileron servo right", 0.08, "estimated", "20-25 kg cm class servo", [0.5 * chord(aileron_mid), aileron_mid, at(aileron_mid, zs)], [0.03, 0.04, 0.02], "estimated", "aileron span midpoint", "servo_aileron_right"),
    ("flap servos left (inner and outer)", 0.16, "estimated", "CARF manual: an inner and an outer flap servo per side", [0.6 * chord(flap_mid), -flap_mid, at(flap_mid, zs)], [0.03, 0.04, 0.02], "estimated", "flap span midpoint", "servo_flap_left"),
    ("flap servos right (inner and outer)", 0.16, "estimated", "as the left side", [0.6 * chord(flap_mid), flap_mid, at(flap_mid, zs)], [0.03, 0.04, 0.02], "estimated", "flap span midpoint", "servo_flap_right"),
    ("elevator servos (2)", 0.16, "estimated", "two tail servos", [xh_ac - 0.5 * SCALE, 0.0, zh], [0.05, 0.25, 0.03], "estimated", "stabilizer root", "servo_elevator"),
    ("rudder servo and pull-pull", 0.10, "estimated", "one servo with cables", full(3.0, 0.0, -0.10), None, "estimated", "aft of the cockpit", "servo_rudder"),
    ("tail-wheel steering servo and pull wires", 0.06, "estimated", "CARF manual: a separate steering servo right behind the wing", full(3.2, 0.0, -0.20), None, "estimated", "right behind the wing", "servo_tail_steering"),
    ("throttle, choke servos and linkage", 0.08, "estimated", "two small servos", [rc_fw + 0.05, 0.0, 0.02], None, "estimated", "behind the firewall", "servo_throttle_choke"),
    ("main gear assembly left", 0.95, "estimated", "Sierra Giant Scale rotating retract, strut, wheel and door (estimated)", [GW["main_left"]["centre_down"][0], GW["main_left"]["centre_down"][1], 0.5 * (GW["main_left"]["centre_down"][2] + at(abs(GW["main_left"]["centre_down"][1]), zs))], [0.10, 0.08, 0.30], "measured", "g1.3 main wheel centre and wing chord plane", "gear_main_left"),
    ("main gear assembly right", 0.95, "estimated", "Sierra Giant Scale rotating retract, strut, wheel and door (estimated)", [GW["main_right"]["centre_down"][0], GW["main_right"]["centre_down"][1], 0.5 * (GW["main_right"]["centre_down"][2] + at(abs(GW["main_right"]["centre_down"][1]), zs))], [0.10, 0.08, 0.30], "measured", "g1.3 main wheel centre and wing chord plane", "gear_main_right"),
    ("tail wheel assembly (retractable, with doors)", 0.30, "estimated", "CARF retractable tail wheel with doors", [GW["tail"]["centre_down"][0], 0.0, GW["tail"]["centre_down"][2] + 0.04], None, "measured", "g1.3 tail wheel", "gear_tail"),
    ("wing panel, left, with flaps and aileron", 2.70, "estimated", "CARF composite sandwich wing half with retract bays", [mac_le_x + 0.42 * mac, -y_mac, wing_z_mac], [mac, semi, 0.07], "derived", "42 % MAC at the MAC station", "wing_left"),
    ("wing panel, right, with flaps and aileron", 2.70, "estimated", "same as the left panel", [mac_le_x + 0.42 * mac, y_mac, wing_z_mac], [mac, semi, 0.07], "derived", "42 % MAC at the MAC station", "wing_right"),
    ("wing tubes and bolts", 0.45, "estimated", "CARF plug-in wing: aluminium wing tubes", [1.0 * SCALE, 0.0, arp_z], full(0.2, 3.0, 0.2), "estimated", "main spar", "wing_joiner"),
    ("fuselage front (firewall to cockpit rear)", 2.10, "estimated", "CARF composite sandwich fuselage with ply formers", full(1.25, 0.0, 0.0), [5.0 * SCALE, fus_w, fus_d], "estimated", "from the stations", "fuselage_front"),
    ("fuselage rear, turtle deck and tail cone", 1.20, "estimated", "composite shell", full(5.5, 0.0, 0.10), full(4.5, 0.9, 1.0), "estimated", "from the stations", "fuselage_rear"),
    ("canopy, frame and pilot", 0.35, "estimated", "Lexan canopy, composite frame, pilot bust", list(g["canopy_top"][:2]) + [g["canopy_top"][2] - 0.05], None, "measured", "R59 canopy", "canopy_pilot"),
    ("stabilizer and elevator, covered", 0.60, "estimated", "sheeted built-up stab", [xh_ac + 0.15 * mach_h, 0.0, zh], [crh, bh, 0.025], "measured", "R59 stabilizer", "horizontal_tail"),
    ("fin and rudder, covered", 0.30, "estimated", "sheeted built-up fin", [xv_ac + 0.1, 0.0, fin_cz], [0.3, 0.02, h_v], "derived", "exposed fin centroid", "vertical_tail"),
    ("pushrods, horns, cowl fasteners, hardware", 0.40, "estimated", "rough sum", full(3.0, 0.0, 0.0), None, "estimated", "spread along the fuselage", "control_hardware"),
]
FM = KIT["flying_mass"]
mass_anchors = [(a_["name"], (a_["mass_kg"] + (FUEL_KG if a_["basis"] == "dry" else 0.0)) * (b / a_["span_m"]) ** 2) for a_ in FM["anchors"]]
FLIGHT_MASS = round(2 * sum(m_ for _, m_ in mass_anchors) / len(mass_anchors)) / 2
note("balance", "flight mass target (kg)", FLIGHT_MASS, f"constant wing loading to {b:.3f} m, a dry anchor plus half the tank: " + ", ".join(f"{n_.split(',')[0]} {m_:.1f}" for n_, m_ in mass_anchors) + " kg; mean, rounded to 0.5 kg")
STRUCTURE = ("wing panel", "wing tube", "fuselage", "canopy", "stabilizer", "fin and rudder", "cowl", "pushrods")
is_structure = lambda it: any(it[0].startswith(s) for s in STRUCTURE)
is_fuel = lambda it: it[0] == "fuel (half tank)"
k_total_struct = 1.0
nose_ballast_x, tail_ballast_x = spinner_back - 0.02, xh_ac - 0.05
for _ in range(40):
    base = sum(i[1] for i in items if not is_fuel(i))
    m_cg = sum(i[1] * i[4][0] for i in items if not is_fuel(i)) / base
    xb_ = nose_ballast_x if m_cg > x_cg_target else tail_ballast_x
    total = base + base * (x_cg_target - m_cg) / (xb_ - x_cg_target) + FUEL_KG
    k_struct = 1 + (FLIGHT_MASS - total) / sum(i[1] for i in items if is_structure(i))
    items = [(i[0], i[1] * k_struct) + i[2:] if is_structure(i) else i for i in items]
    k_total_struct *= k_struct
    if abs(FLIGHT_MASS - total) < 1e-7:
        break
note("balance", "airframe scale factor", k_total_struct, f"airframe items scaled so the flight mass is {FLIGHT_MASS} kg")
mass0 = sum(i[1] for i in items if not is_fuel(i))
x_cg0 = sum(i[1] * i[4][0] for i in items if not is_fuel(i)) / mass0
nose = x_cg0 > x_cg_target
xb = nose_ballast_x if nose else tail_ballast_x
mb = mass0 * (x_cg_target - x_cg0) / (xb - x_cg_target)
note("balance", "balancing mass (kg)", mb, ("nose" if nose else "tail") + " weight of the virtual reference build")
items.append(("virtual reference-build balancing mass", mb, "derived", D("m = M (x_CG - x0) / (x_ballast - x_CG) for the reference balance point; a virtual reference build, NOT measured hardware or a ballast recommendation"),
              [xb, 0.0, 0.0], [0.04, 0.04, 0.04], "estimated", "behind the spinner backplate" if nose else "tail post", "ballast_reference"))
dry_mass = mass0 + mb
dry_cg = [sum(i[1] * i[4][k] for i in items if not is_fuel(i)) / dry_mass for k in range(3)]
dry_cg[1] = 0.0
mass = sum(i[1] for i in items)
cg = [sum(i[1] * i[4][k] for i in items) / mass for k in range(3)]
cg[1] = 0.0
note("balance", "flight mass (kg), CG (le m)", [mass] + cg, f"dry {dry_mass:.3f} kg; range {FM['range_kg']}")


def inertia(pt):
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


note("balance", "Jxx Jyy Jzz Jxy Jxz Jyz (kg m2)", inertia(cg), "component envelopes + parallel axis")

# --- Spanwise stall: equal-area strips of the equivalent trapezoid, measured chord/thickness/Re in each -------------
n_strips = 3  # physics/aero.gd WING_STATIONS_PER_SIDE
edges_eta = [0.0]
for k in range(1, n_strips):
    target = (cr + ct) / 2 * k / n_strips
    a2 = (ct - cr) / 2
    edges_eta.append((-cr + math.sqrt(cr * cr + 4 * a2 * target)) / (2 * a2))
edges_eta.append(1.0)
schrenk = lambda y: 0.5 * (chord(y) + 4 * S_r59 / (math.pi * b) * math.sqrt(max(1 - (y / semi) ** 2, 0.0))) / max(chord(y), 1e-6)
strips = []
V_stall_guess = 14.0
for _ in range(5):
    strips = []
    for e0, e1 in zip(edges_eta, edges_eta[1:]):
        lo_y, hi_y = e0 * semi, e1 * semi
        w = integral(chord, lo_y, hi_y)
        y_c = integral(lambda y: chord(y) * y, lo_y, hi_y) / w
        c_c = w / (hi_y - lo_y)
        tc_c = integral(lambda y: chord(y) * at(y, tcs), lo_y, hi_y) / w
        re_c = V_stall_guess * c_c / NU
        clmax_c = section("clmax", tc_c, re_c)
        load = integral(lambda y: chord(y) * schrenk(y), lo_y, hi_y) / w
        twist_c = integral(lambda y: chord(y) * at(y, incs), lo_y, hi_y) / w
        strips.append({"y": y_c, "chord": c_c, "tc": tc_c, "re": re_c, "clmax": clmax_c, "load": load, "twist": twist_c, "cl_star": clmax_c / load})
    CL_max = sum(s_["cl_star"] for s_ in strips) / n_strips
    V_stall_guess = math.sqrt(2 * mass * G0 / (RHO * S * CL_max))
twist_mean = sum(s_["twist"] for s_ in strips) / n_strips
strip_inc = [(s_["twist"] - twist_mean) + (CL_max - s_["cl_star"]) / CLa_w for s_ in strips]
for i, s_ in enumerate(strips):
    note("stall", f"strip {i + 1}: y, chord, t/c, Re, clmax, cl/CL, CL*", [s_["y"], s_["chord"], s_["tc"], s_["re"], s_["clmax"], s_["load"], s_["cl_star"]], "")
note("stall", "strip incidence offsets root to tip (deg)", [math.degrees(x) for x in strip_inc], "measured twist + Schrenk/Re stall order; the most positive strip stalls first")
CL_max = note("aero", "CL_max", CL_max, "mean of three equal-area strip limits: Schrenk loading on the measured chord; section clmax = NACA TR 586 23012 clmax(Re) x the XFOIL thickness trend, less 0.05 for a painted finish")
Vs = note("aero", "1-g stall (m/s)", math.sqrt(2 * mass * G0 / (RHO * S * CL_max)), "flight mass, CL_max")
V_start = note("aero", "start speed (m/s)", round(1.6 * Vs), "1.6 x the 1-g stall, rounded")
CL_ref = note("aero", "CL_ref", mass * G0 / (0.5 * RHO * V_start ** 2 * S), "level flight at the start speed")

# --- Lateral-directional --------------------------------------------------------------------------------------------
l_v = xv_ac - cg[0]
z_v = fin_cz - cg[2]
AR_v = note("lateral", "fin effective AR", 1.55 * h_v * h_v / Sv, "geometric x 1.55 end-plate factor (DATCOM 1.4-1.7)")
fus_mid = next(s_ for s_ in FS if s_["x"] >= 0.3 * cr)
z_w = arp_z - 0.5 * (fus_mid["top"] + fus_mid["bottom"])
sidewash = note("lateral", "(1 + dsigma/dbeta) eta_v", 0.724 + 3.06 * (Sv / S) / 2 + 0.4 * (-z_w) / fus_d + 0.009 * AR, "Nelson/DATCOM; z_w down positive (low wing root)")
slope_v = note("lateral", "effective fin slope (1/rad)", helmbold(AR_v, 0.9) * sidewash, "")
tau_r = flap_tau(cf_r) * k_flap
ce_v = note("lateral", "rudder effectiveness (local)", tau_r / sidewash, f"tau {tau_r:.3f} / sidewash")
CYb_v = -slope_v * Sv / S
CYb_B_datcom = note("lateral", "CYb body, DATCOM (1/rad)", -2 * 1.3 * 0.8 * fus_w * fus_d / S, "-2 K_i S0/S, K_i 1.3 low wing (DATCOM), S0 0.8 w d: reported only since F4U-22")
CYb_B = note("lateral", "CYb body (1/rad)", -0.37, "F4U-22 CALIBRATED: bank per sideslip of the full-size F4U-4 in the glide, 0.67 deg/deg over +-11 deg (NACA RM A7C05 fig. 22(a)); lumps the windmilling propeller")
crossflow = note("lateral", "body crossflow drag area (m2)", 0.65 * 1.4 * side_area, "Allen-Perkins eta 0.65 x c_d 1.4 x side area, as the Extra (EX-14d)")
note("lateral", "crossflow centroid from the flight CG: aft, up (m)", [side_cx - cg[0], side_cz - cg[2]], "FWU-25: aero.surfaces.body_crossflow_position; the attached body side-force slope stays at the ARP")
arm_v_arp = xv_ac - x_arp
CYdr = slope_v * Sv / S * ce_v
Cnb_fin = slope_v * Sv / S * arm_v_arp / b
Cnb_body_datcom = note("lateral", "Cnb body, DATCOM (1/rad)", -0.001 * 1.4 * 57.3 * (side_area / S) * (fus_len / b), "DATCOM -K_N K_Rl (S_side/S)(L/b), K_N 0.001/deg, K_Rl 1.4: reported only since F4U-22")
Cnb_body = note("lateral", "Cnb body (1/rad)", -0.0263, "F4U-22 CALIBRATED with CYb body: rudder per sideslip of the full-size F4U-4 in the glide, 0.78 deg/deg over +-11 deg (NACA RM A7C05 fig. 22(a)); about the ARP, with the side force above acting there. Fitted again for the aileron yaw of FWU-48 (-0.0225 before)")
note("lateral", "Cnb of the body side force at the ARP about the CG (1/rad)", CYb_B * (cg[0] - x_arp) / b, "the runtime carries body_cy_beta from the ARP to the CG; the calibrated body yaw above already allows for it")
Cndr = -CYdr * arm_v_arp / b
Cldr = CYdr * (fin_cz - arp_z) / b
f_dihedral = note("lateral", "antisymmetric factor, gull dihedral", antisymmetric_factor(b, _wing_planform, lambda y: math.sin(dihedral(y)), kappa=kappa), "F4U-22: kappa-Weissinger lattice over strip, incidence sin(local dihedral)")
Clb_dihedral = note("lateral", "Clb gull dihedral (1/rad)", -2 * f_dihedral * CLa_w / (S * b) * integral(lambda y: chord(y) * math.sin(dihedral(y)) * y), "strip integral over the measured local dihedral (anhedral inboard, dihedral outboard) x the antisymmetric factor (F4U-22)")
dihedral_low = note("lateral", "Clb low-wing interference (1/rad)", 1.2 * math.sqrt(AR) * (-z_w / b) * (2 * fus_d / b), "DATCOM, destabilizing for a low wing root")
Clb_wing = note("lateral", "Clb wing at CL_ref (1/rad)", -0.03 * CL_ref, "DATCOM Clb/CL for an unswept AR 5.4 wing (estimated, as the P-51)")
wing_body_cl = note("lateral", "wing-body Clb (1/rad)", Clb_dihedral + dihedral_low + Clb_wing, "carried by aero.surfaces.wing_body_cl_beta (D10-R5)")
Clb_fin = CYb_v * (fin_cz - arp_z) / b
# Rotational inflow uses the half-tank reference-inventory CG. Form complete
# moments there, then transfer their associated rate forces once to the ARP at
# alpha=beta=0; the runtime separately transfers from ARP to the live CG.
# FWU-38 step 1: the wing's strip integral is multiplied by f3D, the kappa-Weissinger lattice ratio over the strip ratio on
# the same measured stations and chords, with this generator's own kappa. The lattice is planar and unswept: the gull
# dihedral (-> Clb, not Clp) and the measured sweep are not modelled. The stabiliser is the same lattice on its measured
# section chords at the free slope CLa_h, referred with eta_h (S_h/S)(b_h/b)^2; before, it had no taper factor. The wing's
# strip drag term needs CD0 and is added where the drag is built up below.
Clp_strip = -4 * CLa_w / (S * b * b) * integral(lambda y: chord(y) * y * y)
f3D = roll_damping_factor(b, None, None, kappa=kappa, chords=_wing_planform)
Clp_wing = note("lateral", "Clp wing (1/rad)", f3D * Clp_strip, f"FWU-38 step 1: measured-chord strip integral {Clp_strip:.4f} x f3D {f3D:.4f} (kappa-Weissinger ratio over the strip ratio, kappa {kappa:.4f}); gull dihedral and sweep not modelled")
Clp_stab = note("lateral", "Clp stabilizer (1/rad)", refer_to_wing(surface_roll_damping(CLa_h, bh, None, None, kappa=0.9, chords=[(r["station"], r["chord"]) for r in SS]),
                surface_area=Sh, surface_span=bh, wing_area=S, wing_span=b, dynamic_pressure_ratio=eta_h), "FWU-38 step 1: lattice on the measured stabilizer chords, kappa 0.9, free slope CLa_h, eta_h (S_h/S)(b_h/b)2")
CYp = 2 * CYb_v * z_v / b
CYr = -2 * CYb_v * l_v / b
dx_arp_cg, dz_arp_cg = cg[0] - x_arp, cg[2] - arp_z  # body FRD ARP minus reference CG
# FWU-48: wing theory works in stability axes, the coefficient table in body axes. The fin and fuselage terms already do.
alpha_ref = note("lateral", "body angle at CL_ref (rad)", level_angle(CL_ref, CL0, CLa), "turns the wing's roll and yaw terms from stability to body axes (research/aero/wing_axes.py)")
yaw_factors = induced_yaw(b, _wing_planform, lambda y: float(y1a <= y <= y2a), kappa=kappa)
note("lateral", "Cnp per CL, adverse-yaw factor K (stability axes)", list(yaw_factors), "tilted lift and induced drag on the kappa-Weissinger lattice; charts in NASA TN D-6800 figs. 6.4.1-1 and 4.4.2-1")
Clda_body, Cnda = aileron_moments(alpha_ref, CL_ref, yaw_factors, clda=Clda)
tail_q = CLa_h * eta_h * Sh / S
CLq = 2 * tail_q * (xh_ac - cg[0]) / c_ref + (0.5 + 2 * (cg[0] - x_ac_w) / mac) * CLa_w * mac / c_ref
Cmq_cg = -2 * tail_q * (xh_ac - cg[0]) ** 2 / c_ref ** 2 * 1.1
Cmq = Cmq_cg - dx_arp_cg * CLq / c_ref
CLadot = 2 * tail_q * l_h / c_ref * deps
th_a = math.acos(2 * cf_a - 1)
cp_frac = 0.25 + 0.5 * math.sin(th_a) * (1 - math.cos(th_a)) / (2 * (math.pi - th_a + math.sin(th_a)))
x_cp_ail = integral(lambda y: (at(y, les) + cp_frac * chord(y)) * chord(y), y1a, y2a) / integral(chord, y1a, y2a)
Cmda = -CLda_each * (x_cp_ail - x_arp) / c_ref
# D11-R1: match the authored roll derivative through the current induced-flow map.
wing_ail_eff = derive_effectiveness(S, b, CLa, slope_h * Sh / S, Clda, (cr, ct))

# --- Drag build-up --------------------------------------------------------------------------------------------------
V = V_start
cf_mix = lambda L, lam_frac: lam_frac * 1.328 / math.sqrt(V * L / NU) + (1 - lam_frac) * 0.455 / math.log10(V * L / NU) ** 2.58
exposed_wing = S - fus_w * cr
parts = {
    "wing": cf_mix(mac, 0.3) * (1 + 0.6 / 0.4 * tc_mean + 100 * tc_mean ** 4) * 2.04 * exposed_wing,
    "tails": cf_mix(0.25, 0.3) * 1.10 * 2.03 * (Sh + Sv),
    "fuselage and radial cowl": cf_mix(fus_len, 0.1) * (1 + 60 / (fus_len / fus_d) ** 3 + (fus_len / fus_d) / 400) * (0.85 * 2 * (fus_w + fus_d) * fus_len) * 1.15,
    "gear down: wheels, struts, doors": 0.016,
    "engine cooling through the open cowl, exhausts": 0.008,
}
GEAR_CDA = note("drag", "gear drag area (m2)", 1.1 * parts["gear down: wheels, struts, doors"], "gear-down item x1.1, carried by the retractable-gear module, not CD0")
CD0 = note("drag", "CD0", (sum(parts.values()) - parts["gear down: wheels, struts, doors"]) * 1.1 / S, "gear UP; skin friction (30 % laminar on surfaces) x Raymer form factors, radial-cowl fuselage x1.15, cooling flow, x1.1 excrescences: " + ", ".join(f"{k} {v:.4f} m2" for k, v in parts.items()))
e_osw = note("drag", "Oswald e", 0.75, f"estimated as the P-51; the inviscid VLM of the gull planform gives {GE['free_air']['e_trefftz']:.3f}")
k_ind = 1 / (math.pi * e_osw * AR)
CL_minD = round(CL0_w * 0.5, 6)
# FWU-38 step 1: wing strip drag term -CD_ref x (measured-chord strip ratio), CD_ref the polar at the reference CL.
CD_ref = note("drag", "CD_ref at CL_ref", CD0 + k_ind * (CL_ref - CL_minD) ** 2, "CD0 + k (CL_ref - CL_minD)2 at the start-speed level-flight CL")
Clp_drag = note("lateral", "Clp wing strip drag (1/rad)", CD_ref * strip_roll_damping_ratio(chords=_wing_planform), "FWU-38 step 1: -CD_ref (1 + 3 lambda)/(12 (1 + lambda)) for the measured chord")
wing_clp, wing_clr, wing_cnp, wing_cnr = wing_rates(alpha_ref, CL_ref, yaw_factors, clp=Clp_wing + Clp_stab + Clp_drag, cnr=-0.25 * 0.03)
Clp_cg = wing_clp + 2 * CYb_v * (z_v / b) ** 2
Clr_cg = wing_clr - 2 * l_v * z_v / b ** 2 * CYb_v
Cnp_cg = wing_cnp - 2 * l_v * z_v / b ** 2 * CYb_v
Cnr_cg = wing_cnr + 2 * (l_v / b) ** 2 * CYb_v - 0.02
Clp = Clp_cg + dz_arp_cg * CYp / b
Clr = Clr_cg + dz_arp_cg * CYr / b
Cnp = Cnp_cg - dx_arp_cg * CYp / b
Cnr = Cnr_cg - dx_arp_cg * CYr / b
pb2v = note("lateral", "steady pb/2V at full aileron (rad)", abs(Clda_body * math.radians(throws["aileron"] + aileron_down) / Clp), f"check: NACA RM A7C05 full-size 0.064 at 18.5 deg up / 13.5 deg down; this is the RC high-rate throw of {throws['aileron']:.1f} deg up / {aileron_down:.1f} deg down")

# --- Propeller: BEM calibrated on the Mejzlik 32x18 2-blade and the P-51's 26x12 pair (fit_propeller.py) ----------
calib = load_json(CALIB)
# The calibration was fitted with the P-51 blade planform; reuse it so the fitted factors stay valid.
PLANFORM = load_json(ROOT / "assets/aircraft/p51d-mustang-120/geometry.json")["propeller"]["blade"]["chord_fraction_of_radius"]
ct_table, cp_table = bem_tables(PROP_D, PROP_P, PR["blades"], PLANFORM,
                                pitch_factor=calib["pitch_factor"], chord_factor=calib["chord_factor"], j_max=1.6)
Ct0, Cp0 = ct_table[0][1], cp_table[0][1]
note("propulsion", "30x18 3-blade static Ct, Cp (calibrated BEM)", [Ct0, Cp0],
     f"{calib['source']}: pitch x {calib['pitch_factor']}, chord x {calib['chord_factor']}, rms " + ", ".join(f"{k} {100 * v:.1f} %" for k, v in calib["rms_per_table"].items()) + "; no 30x18 three-blade table exists")

# --- Engine: four-stroke radial shape, level from the Moki manual's two static operating points ----------------------
# Torque relative to its peak against rpm / peak-power rpm, flatter than the two-stroke twins' (estimated: no Moki dyno
# curve is published). Above limit_rpm the ignition cuts: brake power falls to 2 % within 150 rpm (the loader needs
# positive samples).
TORQUE_SHAPE = [(0.0, 0.72), (0.2, 0.78), (0.4, 0.88), (0.6, 0.97), (0.75, 1.0), (0.9, 0.98), (1.0, 0.95), (1.2, 0.88)]
N_REF = E["power_rpm"]
shape = lambda rpm: lerp_table(TORQUE_SHAPE, rpm / N_REF)
P_rated = E["power_hp"] * 745.7
ANC = E["anchor"]
CHK = ANC["check_three_blade"]
q_static = lambda cp0, rpm, dia: cp0 * RHO * (rpm / 60) ** 2 * dia ** 5 / (2 * math.pi)
Q_2b = q_static(anc_rec["Cp"][0], ANC["static_rpm"], anc_rec["diameter_in"] * IN) / shape(ANC["static_rpm"])
Q_3b = q_static(Cp0, CHK["static_rpm"], PROP_D) / shape(CHK["static_rpm"])
Q0 = note("propulsion", "full-throttle peak brake torque (N m)", 0.5 * (Q_2b + Q_3b),
          f"mean of the Moki manual's static points: {ANC['propeller']} at {ANC['static_rpm']:.0f} rpm on the Mejzlik 32x18 table (Cp {anc_rec['Cp'][0]}) -> {Q_2b:.2f}; {CHK['propeller']} at {CHK['static_rpm']:.0f} rpm on the calibrated BEM (Cp {Cp0:.4f}) -> {Q_3b:.2f}")
note("propulsion", "brake mean effective pressure at peak torque (bar)", 4 * math.pi * Q0 / 250e-6 / 1e5, "250 cc four-stroke: 4 pi Q / V_d")
LIMIT = E["limit_rpm"]
power_curve = [[float(r), Q0 * shape(r) * 2 * math.pi * r / 60] for r in range(500, int(LIMIT) + 1, 250)]
power_curve.append([LIMIT + 150.0, 0.02 * power_curve[-1][1]])
P_peak = note("propulsion", "installed peak power (W)", max(p_[1] for p_ in power_curve), f"{100 * max(p_[1] for p_ in power_curve) / P_rated:.0f} % of the {E['power_hp']} hp ({P_rated:.0f} W) rating, reached at the {LIMIT:.0f} rpm ignition limit")
FRICTION = [0.5 * 250 / 120, 0.14 * 250 / 120]
q_fric = lambda rpm: FRICTION[0] + FRICTION[1] * rpm / 1000
IDLE_RPM = E["idle_rpm"]
q_prop_static = lambda rpm: Cp0 * RHO * (rpm / 60) ** 2 * PROP_D ** 5 / (2 * math.pi)
idle_power = (q_prop_static(IDLE_RPM) + q_fric(IDLE_RPM)) * 2 * math.pi * IDLE_RPM / 60
peak_ind = max(p_[1] + q_fric(p_[0]) * 2 * math.pi * p_[0] / 60 for p_ in power_curve)
lo, hi = 500.0, LIMIT
for _ in range(80):
    mid = 0.5 * (lo + hi)
    lo, hi = (mid, hi) if Q0 * shape(mid) > q_prop_static(mid) else (lo, mid)
rpm_static = note("propulsion", "static rpm", 0.5 * (lo + hi), f"full-throttle torque meets the 3-blade's static torque; Moki manual: {CHK['static_rpm']:.0f} rpm on a {CHK['propeller']}")
thrust_static = Ct0 * RHO * (rpm_static / 60) ** 2 * PROP_D ** 4
TC = E["thrust_check"]
tc_kgf = anc_rec["Ct"][0] * RHO * (TC["static_rpm"] / 60) ** 2 * (TC["diameter_in"] * IN) ** 4 / G0
note("propulsion", "static thrust (N, kgf), thrust/weight", [thrust_static, thrust_static / G0, thrust_static / (mass * G0)],
     f"check: the Mejzlik 32x18 static Ct gives {tc_kgf:.1f} kgf for a {TC['engine']} on a {TC['propeller']} at {TC['static_rpm']:.0f} rpm, measured {TC['thrust_kgf']} kgf ({TC['source']})")
rotor_j = note("propulsion", "rotating inertia (kg m2)", prop_inertia + 0.15 * 0.045 ** 2 / 2 + 0.004, f"{PR['name']}: Mejzlik's estimate mass D2 blades / 24 on the estimated mass + hub cap + radial crank, master rod and cam ring 0.004 (estimated)")
plan_ = PLANFORM
sigma = PR["blades"] * calib["chord_factor"] * sum(0.5 * (a[1] + c_[1]) * (c_[0] - a[0]) for a, c_ in zip(plan_, plan_[1:])) / math.pi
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
THRUST_ANGLES = [-KS["thrust_angles_deg"]["up"], KS["thrust_angles_deg"]["right"]]
hub = NOSE["propeller_plane"]

# --- Slipstream pieces -----------------------------------------------------------------------------------------------
fin_le_root = fin_exposed[0]["le"][0]
slip_pieces = [
    {"surface": "vertical", "area": Sv, "root": [xv_ac, 0.0, fin_root_z], "span_dir": [0.0, 0.0, 1.0], "span": h_v,
     "chords": [fin_exposed[0]["chord"], fin_exposed[-1]["chord"]]},
    {"surface": "horizontal", "area": Sh / 2, "root": [xh_ac, 0.0, zh], "span_dir": [0.0, 1.0, 0.0], "span": hs, "chords": [crh, SS[-1]["chord"]]},
    {"surface": "horizontal", "area": Sh / 2, "root": [xh_ac, 0.0, zh], "span_dir": [0.0, -1.0, 0.0], "span": hs, "chords": [crh, SS[-1]["chord"]]},
]

# --- Landing gear: delivered contacts and retraction paths --------------------------------------------------------
main_pos = [GW["main_left"]["contact_down"], GW["main_right"]["contact_down"]]
tail_pos = GW["tail"]["contact_down"]
three_point = note("gear", "three-point attitude (deg)", math.degrees(math.atan2(tail_pos[2] - main_pos[0][2], tail_pos[0] - main_pos[0][0])), "thrust line to the ground, all wheels down, uncompressed")
x_m, x_t = main_pos[0][0], tail_pos[0]
tail_share = (cg[0] - x_m) / (x_t - x_m)
k_total = (0.09 * 240) ** 2 * mass
k_main, k_tail = k_total * (1 - tail_share) / 2, k_total * tail_share
damp = lambda k_: 2 * 0.3 * math.sqrt(k_ * mass / 3)
note("gear", "tail share, sum k (N/m), static sag (mm)", [tail_share, k_total, 1000 * mass * G0 / k_total], "")
GEAR_SRC = "g2.2 wheel centre minus its radius in the wheel plane, gear down (model-geometry.json, F4U-05; unchanged downlocked contact)"
PATH_SRC = D(f"{len(GW['tail']['path'])} uniform extension samples of the g2.2 tyre mesh's lowest support through GearRetract, preserving the downlocked wheel-plane contact (model-geometry.json, F4U-05, F4U-08-R1): 86 deg aft fold with 90 deg wheel twist, sequenced doors")


def contact(identity, name, key, k_, travel, steer, how):
    return dict({
        "id": identity, "name": name,
        "position": q([float(v) for v in GW[key]["contact_down"]], "m", "measured", GEAR_SRC),
        "stiffness": q(k_, "N/m", "estimated", f"E1 rule: heave w dt 0.09 at 240 Hz (sum k {k_total:.0f} N/m for {mass:.2f} kg), split by the static load ({100 * tail_share:.1f} % on the tail wheel)"),
        "damping": q(damp(k_), "N·s/m", "estimated", "damping ratio 0.3 of the loader's m/3 share"),
        "max_compression": q(travel, "m", "estimated", how),
        "max_steering": q(steer, "deg", "estimated", "steerable tail wheel linked to the rudder, as the P-51; negative: against the rudder trailing edge" if steer else "fixed main wheel"),
        "retraction_path": q([v for pt in GW[key]["path"] for v in pt], "m", "derived", PATH_SRC),
    })


GT = KIT["gear_travel"]
TRAVEL_SRC = f"{GT['method']}: reserve-drop peaks {GT['reserve_drop_peak_mm']['main']} mm (mains), {GT['reserve_drop_peak_mm']['tail']} mm (tail); {GT['source']}"
landing_gear = {
    "description": "F4U-08-R1: retractable taildragger: two main wheels and a steerable tail wheel (E1 spring-dampers, E2 tyre friction, E3 field surfaces) on the shared retractable-point-gear-v1 law. Kinematics and unlocked tyre support points from the delivered g2.2 GearRetract rig; timing, travel and drag are estimates.",
    "contacts": [
        contact("contact_main_left", "main_left", "main_left", k_main, GT["main_m"], 0.0, TRAVEL_SRC),
        contact("contact_main_right", "main_right", "main_right", k_main, GT["main_m"], 0.0, TRAVEL_SRC),
        contact("contact_tail", "tail", "tail", k_tail, GT["tail_m"], -25.0, TRAVEL_SRC),
    ],
    "rolling_resistance": q(0.03, "1", "estimated", "as the P-51 (similar wheel size)"),
    "breakaway_factor": q(1.25, "1", "estimated", "shared E3b1 value, as the P-51, Stik and Timber"),
    "side_friction": q(0.8, "1", "borrowed", "JSBSim c172x static_friction 0.8 (as the Stik, E2)"),
    "peak_slip_angle": q(6.0, "deg", "borrowed", "JSBSim FGLGear default Pacejka initial slope (as the Stik, E2)"),
    "retraction": {
        "extension_time": q(KIT["retracts"]["cycle_s"], "s", "estimated", KIT["retracts"]["source"]),
        "retraction_time": q(KIT["retracts"]["cycle_s"], "s", "estimated", "as extension"),
        "drag_area": q(GEAR_CDA, "m²", "derived", D("gear-down item of the drag build-up x1.1, removed from CD0")),
        "drag_center": q([0.45 * main_pos[0][i] + 0.45 * main_pos[1][i] + 0.10 * tail_pos[i] for i in range(3)], "m", "estimated", D("contacts weighted 0.45/0.45/0.10")),
    },
}

# --- Flaps: three slotted panels per side under the shared hinged-trailing-edge law ----------------------------------
# Single-slotted flap (Roskam Part VI, FAST-GA digitization): the shift law gain*L*tanh(tau*delta/L) is fitted to the
# slotted lift effectiveness alpha_delta*delta (Fig. 8.17); slotted flaps fall below Glauert's tau at small deflection
# and hold it better at large ones, which needs the gain as well as the limit. The profile-drag parameter is divided
# by the gain so the runtime's product stays Raymer's value.
AD = SLOT["alpha_delta"]


def alpha_delta(cf, delta):
    rows = [lerp_table(list(zip(AD["deflections_deg"], vals)), delta) for vals in AD["values"]]
    return lerp_table(list(zip(AD["chord_ratios"], rows)), cf)


def slotted_dclmax(tc_pct, cf, delta):
    return (lerp_table(SLOT["base_increment"], tc_pct) * lerp_table(SLOT["k1"], 100 * cf)
            * lerp_table(SLOT["k2"], delta) * lerp_table(SLOT["k3"], delta / 45.0))


tau_f = note("flaps", "flap thin-airfoil effectiveness tau", flap_tau(cf_f), f"Glauert, c_f/c {cf_f:.3f}")
FIT_DELTAS = [5, 10, 15, 20, 25, 30, 35, 40, 45]
target_shift = {d: alpha_delta(cf_f, d) * d for d in FIT_DELTAS}
best = None
for gi in range(500, 1001):
    gain_ = gi / 1000
    for li in range(500, 3001, 5):
        L_ = li / 100
        err = sum((gain_ * L_ * math.tanh(tau_f * d / L_) - target_shift[d]) ** 2 for d in FIT_DELTAS)
        if best is None or err < best[0]:
            best = (err, gain_, L_)
_, flap_gain, flap_limit = best
note("flaps", "slotted fit: gain, effective angle limit (deg), rms (deg)", [flap_gain, flap_limit, math.sqrt(best[0] / len(FIT_DELTAS))],
     f"least squares of gain*L*tanh(tau*delta/L) to Roskam Fig. 8.17 alpha_delta*delta at c_f/c {cf_f:.3f}, 5-45 deg")
flap_cd = note("flaps", "profile drag coefficient (runtime parameter)", 0.9 * cf_f ** 1.38 / flap_gain, f"Raymer eq. 12.61 (after Hoerner) 0.9 (c_f/c)^1.38 = {0.9 * cf_f ** 1.38:.4f}, divided by the gain the runtime multiplies in")
tc_flap = integral(lambda y: chord(y) * at(y, tcs), y1f, y2f) / integral(chord, y1f, y2f)
a_sec = cla_sec
_ratios = [slotted_dclmax(100 * tc_flap, cf_f, d) / (a_sec * math.radians(flap_gain * flap_limit * math.tanh(tau_f * d / flap_limit))) for d in [15, 20, 25, 30, 35, 40, 45]]
flap_kappa = note("flaps", "stall shift fraction", min(1.0, max(0.0, 1 - sum(_ratios) / len(_ratios))),
                  f"1 - dClmax/dCl0 of a single-slotted flap, mean over 15-45 deg (range {1 - max(_ratios):.2f} to {1 - min(_ratios):.2f}); dClmax = Roskam base(t/c {100 * tc_flap:.1f} %) k1 k2 k3, dCl0 = section slope {a_sec:.2f}/rad x the fitted shift")
tr664 = slotted_dclmax(12.0, 0.2566, 40.0)
note("flaps", "method check: Roskam slotted dClmax for TR 664's flap (t/c 12 %, c_f/c 0.2566, 40 deg)", tr664,
     f"NACA TR 664 measured about 1.1 (2.86 against a plain 23012 near 1.75); difference {100 * (tr664 / 1.11 - 1):+.0f} %")
# Advisory only (HUD), as the P-51: the full-size flaps-down restricted speed at the model's landing setting, mapped at
# equal lift coefficient; the same aerodynamic operating point, not a structural limit of the model.
_rs = FULL["flap_restricted_speed_kt"]
_flap_kt = _rs["at_50_deg"] + (_rs["at_20_deg"] - _rs["at_50_deg"]) * (50.0 - flap_settings["landing"]) / 30.0
_cl_placard = FULL["chart_light_gross_weight_lb"] * LB * G0 / (0.5 * RHO * (_flap_kt * 0.514444) ** 2 * FULL["wing_area_ft2"] * FT2)
flap_vmax = note("flaps", "flap speed advisory (m/s EAS)", math.sqrt(2 * mass * G0 / (RHO * S * _cl_placard)),
                 f"{_flap_kt:.0f} kt restricted speed at {flap_settings['landing']:.0f} deg, CL {_cl_placard:.3f} at 10,000 lb")
flaps = {
    "max_angle_deg": q(flap_settings["landing"], "deg", "manual", f"CARF manual: at most 30 deg on approach (useful {KS['flaps_deg']['useful_max']:.0f}, mechanical {KS['flaps_deg']['max']:.0f}); full-size slotted flap 50 deg (NACA WR L-440)"),
    "takeoff_angle_deg": q(flap_settings["take_off"], "deg", "manual", "CARF manual: do not take off with flaps deployed"),
    "inner_span_m": q(y1f, "m", "measured", "R59 inner flap panel inboard end"),
    "outer_span_m": q(y2f, "m", "measured", "R59 outer flap panel outboard end"),
    "hinge_fraction": q(1 - cf_f, "1", "derived", D("1 - flap chord fraction from the NACA flap area")),
    "extension_time": q(2.5, "s", "estimated", "slowed RC flap servo, as the P-51"),
    "retraction_time": q(2.5, "s", "estimated", "as extension"),
    "max_speed_mps": q(flap_vmax, "m/s", "derived", D(f"advisory: AN 01-45HA-1's flaps-down restricted speed at the model's {flap_settings['landing']:.0f} deg ({_flap_kt:.0f} kt IAS, linear between 130 kt at 50 deg and 200 kt at 20 deg) at equal CL {_cl_placard:.3f}, at the handbook's lightest charted gross weight (10,000 lb); not a simulation clamp")),
    "elevator_mix_per_flap_fraction": q(0.0, "1", "estimated", "neither the CARF manual nor the three smaller Corsair manuals list a flap-elevator mix"),
    "effective_angle_limit_deg": q(flap_limit, "deg", "derived", D("single-slotted fit to Roskam Part VI Fig. 8.17 (FAST-GA digitization), with aerodynamic_gain")),
    "profile_drag_coefficient": q(flap_cd, "1", "derived", D("Raymer eq. 12.61 divided by aerodynamic_gain")),
    "aerodynamic_gain": q(flap_gain, "1", "derived", D("single-slotted lift effectiveness below Glauert's tau at small deflection (Roskam Fig. 8.17), fitted with the limit")),
    "stall_shift_fraction": q(flap_kappa, "1", "derived", D("single-slotted maximum-lift increment, Roskam Part VI Figs. 8.31-8.34 (FAST-GA digitization); method within 8 % of NACA TR 664")),
    "lift_reference_offset_m": q(x_ac_w - x_arp, "m", "derived", D("wing 25 % MAC aft of the wing-body ARP")),
}

# --- Assemble -------------------------------------------------------------------------------------------------------
stik = load_json(STIK)
surf = stik["aero"]["surfaces"]
same = lambda key: dict(surf[key], source="same provisional value as the Ugly Stik surface model (" + surf[key]["source"].split(";")[-1].strip() + ")", kind=surf[key]["kind"] if surf[key]["kind"] != "derived" else "estimated")
H = g["hull"]
mirror = lambda p: [p[0], -p[1], p[2]]
R_vis = PROP_D / 2  # render/airplane.gd draws a shaft propeller at its physical diameter
hull_probes = [
    ("probe_wing_left_le", mirror(H["wing_tip_le"]), "left_wing_tip"), ("probe_wing_right_le", H["wing_tip_le"], "right_wing_tip"),
    ("probe_wing_left_te", mirror(H["wing_tip_te"]), "left_wing_tip"), ("probe_wing_right_te", H["wing_tip_te"], "right_wing_tip"),
    ("probe_spinner_tip", NOSE["spinner_tip"], "spinner"),
    ("probe_propeller_bottom", [hub[0], 0.0, -R_vis], "propeller"),
    ("probe_propeller_lower_left", [hub[0], -0.7071 * R_vis, -0.7071 * R_vis], "propeller"),
    ("probe_propeller_lower_right", [hub[0], 0.7071 * R_vis, -0.7071 * R_vis], "propeller"),
    ("probe_rudder_bottom", H["rudder_bottom_te"], "tail_end"),
    ("probe_stabilizer_left_tip", mirror(H["stab_tip"]), "left_stab_tip"), ("probe_stabilizer_right_tip", H["stab_tip"], "right_stab_tip"),
    ("probe_fin_top", H["fin_top"], "fin_top"), ("probe_canopy_top", g["canopy_top"], "canopy"),
    ("probe_cowl_bottom", H["cowl_bottom"], "belly"),
]
# F4U-11-R1: keep the original IDs/order and add bounded support for the real
# tips, gull underside and rear fuselage. No triangle collision in the solver.
crash_geometry = load_json(CRASH_GEOMETRY)
assert crash_geometry["source_sha256"] == MG["inputs"]["glb_sha256"]
hull_probes.extend((p["id"], p["position_le"], p["component"]) for p in crash_geometry["probes"])
coeff = lambda v, unit, how: q(float(v), unit, "derived", D(how))
coefficients = {
    "CL0": coeff(CL0, "1", "cambered wing at its mean incidence + tail at zero body alpha (no trim calibration)"),
    "CLa": coeff(CLa, "1/rad", "Helmbold x cos2(gull) + downwashed tail (VLM downwash)"),
    "CLq": coeff(CLq, "1/rad", "tail rotational inflow about half-tank reference CG + DATCOM wing term"),
    "CLde": coeff(CLde, "1/rad", "tail slope x elevator effectiveness"),
    "CLda_each": coeff(CLda_each, "1/rad", "strip theory over the measured aileron span"),
    "CD0": coeff(CD0, "1", f"component drag build-up at {V_start} m/s, gear up"),
    "CL_minD": q(CL_minD, "1", "estimated", "minimum drag near half the zero-alpha wing lift"),
    "k_induced": coeff(k_ind, "1", "1/(pi e AR), e 0.75 estimated"),
    "CDda_each": q(stik["aero"]["coefficients"]["CDda_each"]["value"], "1/rad", "borrowed", "OpenFlightSim UltraStick25e (via the Stik data file)"),
    "CDdr": q(stik["aero"]["coefficients"]["CDdr"]["value"], "1/rad", "borrowed", "OpenFlightSim UltraStick25e (via the Stik data file)"),
    "CDde": q(stik["aero"]["coefficients"]["CDde"]["value"], "1/rad", "borrowed", "OpenFlightSim UltraStick25e (via the Stik data file)"),
    "CYb": coeff(CYb_v + CYb_B, "1/rad", "fin + body calibrated to F4U-4 sideslips (F4U-22; rule: fin + body_cy_beta)"),
    "CYp": coeff(CYp, "1/rad", "fin above the CG"),
    "CYr": coeff(CYr, "1/rad", "fin behind the CG"),
    "CYdr": coeff(CYdr, "1/rad", "fin slope x Sv/S x rudder effectiveness"),
    "Clb": coeff(Clb_fin + wing_body_cl, "1/rad", "fin + wing-body (gull strip dihedral, low-wing interference, CL term; rule: fin + wing_body_cl_beta)"),
    "Clp": coeff(Clp, "1/rad", "FWU-38 step 1: kappa-Weissinger ratio on the measured wing chord (research/aero/roll_damping.py, f3D x the strip integral) + stabilizer lattice + wing strip drag at CL_ref + fin at reference CG, transferred with CYp to ARP"),
    "Clr": coeff(Clr, "1/rad", "wing CL_ref/4 in body axes (FWU-48) + fin at reference CG, transferred with CYr to ARP"),
    "Clda_right": coeff(Clda_body, "1/rad", "strip theory x antisymmetric lattice factor (F4U-22), body axes (FWU-48)"),
    "Clda_left": coeff(-Clda_body, "1/rad", "mirror of the right aileron"),
    "Cldr": coeff(Cldr, "1/rad", "rudder side force x fin height above the ARP"),
    "Cm0": coeff(Cm0, "1", "230-series Cm_ac + tail at zero body alpha"),
    "Cma": coeff(Cma, "1/rad", "tail about the wing-body ac"),
    "Cmq": coeff(Cmq, "1/rad", "tail damping about half-tank reference CG x1.1, transferred with CLq to ARP"),
    "Cmde": coeff(Cmde, "1/rad", "elevator lift x tail arm from the ARP"),
    "Cmda_each": coeff(Cmda, "1/rad", "aileron lift at its thin-airfoil centre"),
    "Cnb": coeff(Cnb_fin + Cnb_body, "1/rad", "fin + body calibrated to F4U-4 sideslips (F4U-22; rule: fin + body_cn_beta)"),
    "Cnp": coeff(Cnp, "1/rad", "wing tilted lift and induced drag in body axes (FWU-48) + fin at reference CG, transferred with CYp to ARP"),
    "Cnr": coeff(Cnr, "1/rad", "fin + wing profile drag + fuselage at reference CG, transferred with CYr to ARP"),
    "Cnda_right": coeff(Cnda, "1/rad", "wing induced drag K CL_ref Clda, K from the lattice, in body axes (FWU-48)"),
    "Cnda_left": coeff(-Cnda, "1/rad", "mirror of the right aileron"),
    "Cndr": coeff(Cndr, "1/rad", "rudder side force x fin arm from the ARP"),
}
data = {
    "format": "openrc-aircraft v2",
    "physical_identity_version": 1,
    "id": "f4u-corsair-250",
    "description": f"{KIT['name']} class: {b:.3f} m span F4U-1D Corsair, Moki S250 radial with a 30x18 three-blade, retractable taildragger, slotted flaps. PROVISIONAL physics derived by {SCRIPT} (F4U-07) from the R59 visual master measured at {SCALE_TXT} (F4U-06), NACA F4U data, the CARF manual and the Moki manual's operating points. Experimental catalog aircraft; not flight-identified.",
    "frames": {
        "le_frame": "positions in metres from the wing leading edge at the centreline: [x_aft, y_right, z_up]; z = 0 on the thrust line (spinner axis)",
        "body": "simulation body axes FRD about the CG: x forward = -x_aft, y right, z down = -z_up",
    },
    "reference": {
        "wing_area": q(S, "m2", "derived", D(f"published 314 sq ft x ({SCALE_TXT})2")),
        "wing_span": q(b, "m", "derived", D(f"R59 span x {SCALE_TXT}; {KIT['name']} quotes {KIT['span_m']} m ({KIT['url']})")),
        "mean_chord": q(c_ref, "m", "derived", f"S / b (not the MAC, {mac:.4f} m)"),
        "root_chord": q(cr, "m", "derived", D("equivalent trapezoid with the measured planform's area and MAC")),
        "tip_chord": q(ct, "m", "derived", D("equivalent trapezoid with the measured planform's area and MAC")),
        "aero_reference_point": q([x_arp, 0.0, arp_z], "m", "derived", D("wing-body ac (Raymer K_fus estimate) on the root chord plane")),
        "planform": "tapered",
    },
    "start": {"level_speed": q(float(V_start), "m/s", "derived", D("1.6 x the 1-g stall at the flight mass and CL_max, rounded"))},
    "balance": {
        "plan_cg": q(dry_cg, "m", "estimated", f"reference balance point {x_cg_target:.4f} m aft of the root LE ({100 * cg_mac:.1f} % MAC): mean of three Corsair manuals scaled to {b:.3f} m; tank empty"),
        "firewall": q([rc_fw, 0.0, 0.0], "m", "estimated", "propeller plane + 0.24 m: a Moki S250 on its cast radial mount (estimated length)"),
        "configuration": "virtual-balanced-reference-v2-empty-tank",
        "cg_tolerance": q(0.001, "m", "estimated", D("virtual reference build balanced to the reference point with the tank empty")),
        "fuel_state": "empty_tanks",
    },
    "fuel_system": {"tanks": [{
        "id": "main_tank", "fuel": FUEL_BLEND, "liquid_inventory_id": "fuel_flight", "shell_inventory_id": "fuel_tank",
        "capacity": q(TANK_L, "l", "estimated", "Moki manual: 26-40 oz tank; 1 l (34 oz) chosen"),
        "unusable": q(0.01, "l", "estimated", "FUEL-05c felt-clunk residue estimate"),
        "pickup": "felt_clunk", "feed": "pumped_diaphragm"}]},
    "inventory": [
        dict({"id": it[8], "name": it[0],
              "mass": q(float(it[1]), "kg", it[2], it[3] + (f"; x{k_total_struct:.3f}: airframe scaled to the target flight mass" if is_structure(it) else "")),
              "position": q([float(v) for v in it[4]], "m", it[6], it[7]),
              "size": q([float(v) for v in (it[5] or [0, 0, 0])], "m", "estimated", "rough envelope for intrinsic inertia" if it[5] else "point mass")},
             **({"energy_source": ENERGY_SOURCES[it[0]]} if it[0] in ENERGY_SOURCES else {}))
        for it in items
    ],
    "crash_hull": q([p_ for _, p_, _ in hull_probes], "m", "derived", "LE-frame probes from " + GEO_SRC + "; additional neutral-mesh support points from assets/aircraft/f4u-corsair-250/crash-geometry.json (F4U-11-R1); the propeller probes use the physical 30 in propeller, the diameter the renderer draws"),
    "crash_hull_ids": [i_ for i_, _, _ in hull_probes],
    "crash_hull_components": [c_ for _, _, c_ in hull_probes],
    "plausibility": {
        "mass_range": q(FM["range_kg"], "kg", "estimated", FM["method"] + "; anchors: " + "; ".join(f"{a_['name']}: {a_['source']}" for a_ in FM["anchors"])),
        "inertia_reference": stik["plausibility"]["inertia_reference"],
    },
    "controls": {
        "surface_ids": {"aileron_left": "surface_aileron_left", "aileron_right": "surface_aileron_right", "elevator": "surface_elevator", "rudder": "surface_rudder"},
        "max_throw": {
            "aileron": q(float(throws["aileron"]), "deg", "derived", "up-going aileron; " + THROW_SRC),
            "aileron_down": q(float(aileron_down), "deg", "derived", f"FWU-32 down-going aileron: CARF {KT['aileron']['down']:.0f} mm down on the {chord_ail:.3f} m aileron chord / the same median low/high ratio as the up throw"),
            "elevator": q(float(throws["elevator"]), "deg", "derived", THROW_SRC),
            "rudder": q(float(throws["rudder"]), "deg", "derived", THROW_SRC),
        },
        "rates": {"normal": {
            **{k: q(low_fraction[k], "1", "estimated", "normal rate = the CARF manual's recommended throw, as a fraction of the high rate (the median low/high of three Corsair manuals: " + "; ".join(SETUPS[i]["name"] for i in range(len(SETUPS))) + ")") for k in throws},
            **{k + "_expo": q(EXPO[k], "1", "estimated", "Phoenix Model F4U 1.8 m manual expo (the only manual that lists one)") for k in throws},
        }},
        "servo_full_throw_time": q(0.18, "s", "estimated", "placeholder, as the P-51"),
    },
    "aero": {
        "source": f"Derived from the measured planform by {SCRIPT} (Helmbold/DATCOM, VLM downwash and ground effect, strip theory, Schrenk/Reynolds stall, drag build-up); report research/f4u-corsair/F4U-07/derivation.md. Not calibrated or flight-identified.",
        "envelope": {
            "CL_max": q(CL_max, "1", "estimated", "three equal-area strips: Schrenk on the measured chord, NACA TR 586 23012 clmax(Re) x XFOIL thickness trend, less 0.05 finish; flaps up"),
            "CL_min": q(-0.85, "1", "estimated", "cambered section: inverted stall earlier than upright, as the P-51"),
            "stall_blend_width": q(4.0, "deg", "estimated", "230-series sections stall more abruptly than the P-51's laminar section (full-size F4U stall warning inadequate, NACA RM A7C05)"),
            "CD90": q(1.11 + 0.018 * AR, "1", "derived", "Viterna CDmax = 1.11 + 0.018 AR"),
            "sideslip_blend": stik["aero"]["envelope"]["sideslip_blend"],
        },
        "conventions": stik["aero"]["conventions"],
        "coefficients": coefficients,
        "surfaces": {
            "wing_aileron_effectiveness": q(wing_ail_eff, "1", "derived", D("D11-R1: research/aero/aileron_effectiveness.py; Clda_right matched through the calibrated section slope and FWU-38 step 2 antisymmetric induced-flow map (48-strip rolling response); model consistency, not flight calibration")),
            "wing_station_incidence": q([float(x) for x in strip_inc], "rad", "derived", D("per-strip offsets root -> tip, zero mean: measured twist + Schrenk/Re stall order")),
            "wing_section_cm_ac": q(cm_ac, "1", "derived", D("XFOIL 230-series section moment, chord-weighted")),
            "attached_limit": same("attached_limit"), "tail_local_limit": same("tail_local_limit"), "tail_stall_end": same("tail_stall_end"),
            "tail_CD0": same("tail_CD0"), "tail_k": same("tail_k"), "tail_CD90": same("tail_CD90"),
            "horizontal": {
                "area": q(Sh, "m2", "derived", D(f"NACA area x ({SCALE_TXT})2")),
                "position": q([xh_ac, 0.0, zh], "m", "derived", D("measured stabilizer quarter chord")),
                "lift_slope": q(slope_h, "1/rad", "derived", D("Helmbold x eta 0.9 x (1 - deps/dalpha)")),
                "control_effectiveness": q(ce_h, "1", "derived", D("thin-airfoil tau x 0.8 / (1 - deps/dalpha)")),
                "incidence": q(inc_eff, "rad", "derived", D("(1.25 deg stabilizer - eps0)/(1 - deps/dalpha)")),
                "downwash_gradient": q(deps, "1", "derived", D("F4U-07 VLM tail downwash")),
                "elevator_camber_fraction": q(ELEVATOR_CAMBER_FRACTION, "1", "estimated", "FWU-33 (BG-05d law): the first tenth whose isolated-tail normal-force derivative to elevator stays positive from 0 to 33 deg incidence at neutral and across this throw, on this tail's tau, slope and provisional stall limits (docs/research/fixed-wing-unification/FWU-f4u-landing.md); removes the installed up-elevator reversal at 16-30 deg alpha. No measured Corsair tail polar"),
            },
            "vertical": {
                "area": q(Sv, "m2", "derived", D(f"NACA area x ({SCALE_TXT})2")),
                "position": q([xv_ac, 0.0, fin_cz], "m", "derived", D("exposed fin quarter chord at its centroid height")),
                "lift_slope": q(slope_v, "1/rad", "derived", D("Helmbold (end-plated AR) x sidewash")),
                "control_effectiveness": q(ce_v, "1", "derived", D("thin-airfoil tau x 0.8 / sidewash")),
                "incidence": q(0.0, "rad", "estimated", "the RC fin and the visual model have no offset; the full-size 2 deg left fin offset is replaced by RC right thrust (propulsion.thrust_angles)"),
            },
            "body_cn_beta": q(Cnb_body, "1/rad", "estimated", D("CALIBRATED (F4U-22) to the full-size F4U-4's rudder per sideslip in the glide, NACA RM A7C05 fig. 22(a); geometric scaling does not establish it for the RC model")),
            "wing_body_cl_beta": q(wing_body_cl, "1/rad", "derived", D("gull strip dihedral x antisymmetric factor (F4U-22) + low-wing interference + wing CL term (D10-R5)")),
            "body_cy_beta": q(CYb_B, "1/rad", "estimated", D("CALIBRATED (F4U-22) to the full-size F4U-4's bank per sideslip in the glide, NACA RM A7C05 fig. 22(a); lumps the windmilling propeller; geometric scaling does not establish it for the RC model")),
            "body_crossflow_area": q(crossflow, "m2", "derived", D("Allen-Perkins eta 0.65 x c_d 1.4 x side area (D10-R3)")),
            "body_crossflow_position": q([side_cx, 0.0, side_cz], "m", "derived", D(f"FWU-25: centroid of the side profile behind body_crossflow_area ({side_area:.6f} m2 over the fuselage stations from the cowl front to the tail cone), where a crossflow load uniform in eta c_d along the body acts; {1000 * (side_cx - cg[0]):.0f} mm aft of and {1000 * (side_cz - cg[2]):+.0f} mm above the flight CG; canopy, gear and fin left out as in the area; not flight identified")),
        },
        "ground_effect": {
            "induced_coefficient": q(GE["fit_induced"]["coefficient"], "1", "derived", f"{GE['generator']}: faded runtime law fitted to the gull-planform VLM induced-drag ratio, rms {GE['fit_induced']['rms']:.4f}"),
            "induced_exponent": q(GE["fit_induced"]["exponent"], "1", "derived", f"{GE['generator']}"),
            "downwash_coefficient": q(GE["fit_tail"]["coefficient"], "1", "derived", f"{GE['generator']}: tail downwash ratio per unit lift, rms {GE['fit_tail']['rms']:.4f}"),
            "downwash_exponent": q(GE["fit_tail"]["exponent"], "1", "derived", f"{GE['generator']}"),
        },
        "reference_coefficients": {"CLadot": coeff(CLadot, "1/rad", "2 eta CLa_h Sh/S l_h/c deps/dalpha")},
    },
    "propulsion": {
        "id": "propulsion_main",
        "description": f"Moki S250 five-cylinder four-stroke radial turning a 30x18 three-blade. Shaft balance with an ignition limit, calibrated blade-element tables, up and right thrust, propeller normal force and P-factor, tail slipstream with swirl ({SCRIPT}).",
        "engine": {
            "name": E["name"],
            "peak_power": q(P_rated, "W", "manual", f"{E['power_hp']} hp: {E['sources']}"),
            "peak_power_rpm": q(E["power_rpm"], "rpm", "estimated", f"no rated rpm published; estimated below the {LIMIT:.0f} rpm ignition limit"),
            "max_rpm_static": q(rpm_static, "rpm", "derived", D("full-throttle shaft balance at rest")),
            "idle_rpm": q(IDLE_RPM, "rpm", "manual", "Seidel: Moki 250 low ground idle 900 rpm"),
            "lag_time_constant": q(0.6, "s", "estimated", "D5 lag model, unused while the shaft model is present"),
            "shaft": {
                "power_curve": {"value": [[r, round(w_, 1)] for r, w_ in power_curve], "unit": "rpm, W", "kind": "derived",
                                "source": D(f"installed full-throttle brake power: estimated four-stroke radial torque shape (peak-power rpm {N_REF:.0f} estimated) at the Moki manual's static points ({ANC['propeller']} {ANC['static_rpm']:.0f} rpm, {CHK['propeller']} {CHK['static_rpm']:.0f} rpm -> {Q0:.2f} N m peak torque); ignition cut above {LIMIT:.0f} rpm; no dyno curve is published")},
                "friction_torque": q(FRICTION, "N·m, N·m/krpm", "estimated", "the P-51 twin's value x 250/120 displacement (equal friction mean effective pressure)"),
                "idle_power": q(idle_power, "W", "derived", D(f"closed throttle holds {IDLE_RPM:.0f} rpm static")),
                "peak_indicated_power": q(peak_ind, "W", "derived", D("brake + friction power at the curve's peak")),
            },
        },
        "propeller": {
            "name": f"{PR['name']} (Moki S250 manual three-blade; three blades as the F4U-1D)",
            "diameter": q(PROP_D, "m", "manual", "30 in (Moki S250 manual)"),
            "rotation": "clockwise_from_rear",
            "ct_table": q(ct_table, "1", "derived", D(f"blade-element model calibrated by fit_propeller.py ({calib['source']}); no manufacturer table exists for a 30x18 three-blade")),
            "cp_table": q(cp_table, "1", "derived", D("same model as ct_table")),
            "rotating_inertia": q(rotor_j, "kg·m2", "estimated", "estimated propeller mass with Mejzlik's inertia rule + hub + radial crank"),
            "thrust_line_offset": q([hub[0] - cg[0], 0.0, hub[2] - cg[2]], "m", "derived", D("propeller disc centre relative to the inventory CG")),
            "thrust_angles": q(THRUST_ANGLES, "deg", "manual", f"[down, right]: CARF manual {KS['thrust_angles_deg']['right']} deg right and {KS['thrust_angles_deg']['up']} deg up; the right thrust also stands in for the full-size 2 deg left fin offset"),
            "normal_force": q(nf_rows, "1", "derived", D(f"McCormick normal force per rad (Selig, AIAA 2010-7938), solidity {sigma:.3f}")),
            "pfactor_moment": q(pm_rows, "1", "derived", D("McCormick P-factor per rad (Selig, AIAA 2010-7938)")),
            "slipstream": {
                "hub": q(hub, "m", "derived", D("propeller disc centre")),
                "wash_factor": q([0.8, 1.8], "1", "borrowed", "Selig, AIAA 2010-7938, Fig. 5 (as the P-51)"),
                "swirl_factor": q(0.6, "1", "estimated", "as the P-51"),
                "vertical_drift": q(1 - deps, "1", "derived", D("1 - d(eps)/d(alpha)")),
                "propeller_sidewash": q(1.0, "1", "borrowed", "Ribner, NACA ARR L4I12a eq. 8 (as the P-51)"),
                "pieces": [{k: (q(v, "m2" if k == "area" else ("1" if k == "span_dir" else "m"), "derived", D("tail piece from the measured geometry")) if k != "surface" else v) for k, v in pc.items()} for pc in slip_pieces],
            },
        },
        "kind": "glow_prop",
        "fuel_consumption": {
            "law": "gasoline_bsfc_v1", "tank_id": "main_tank",
            "bsfc": q(0.500, "kg/kWh", "estimated", "FUEL-08 500 g/kWh proxy (as the P-51); not measured on the Moki S250, a four-stroke that likely uses less"),
            "idle_flow": q(0.000080, "kg/s", "estimated", "FUEL-08 4.8 g/min idle baseline (as the P-51)"),
        },
    },
    "landing_gear": landing_gear,
    "convention_id": "openrc-le-frd-v1",
    "capabilities": {"controls": "conventional", "gear": "retractable_taildragger", "propulsion_layout": "single_tractor",
                     "energy": "finite_liquid_fuel", "damage": "terminal_hull", "flaps": "simulated"},
    "flaps": flaps,
}


def check_consistency(d):
    fin_ = d["aero"]["surfaces"]["vertical"]
    arp = d["reference"]["aero_reference_point"]["value"]
    S_, b_ = d["reference"]["wing_area"]["value"], d["reference"]["wing_span"]["value"]
    s_ = d["aero"]["surfaces"]
    cy = fin_["lift_slope"]["value"] * fin_["area"]["value"] / S_ * fin_["control_effectiveness"]["value"]
    arm = fin_["position"]["value"][0] - arp[0]
    fin_force = fin_["lift_slope"]["value"] * fin_["area"]["value"] / S_
    exp = {"CYdr": cy, "Cndr": -cy * arm / b_, "Cldr": cy * (fin_["position"]["value"][2] - arp[2]) / b_,
           "Cnb": fin_force * arm / b_ + s_["body_cn_beta"]["value"],
           "Clb": -fin_force * (fin_["position"]["value"][2] - arp[2]) / b_ + s_["wing_body_cl_beta"]["value"],
           "CYb": -fin_force + s_["body_cy_beta"]["value"]}
    for k, v in exp.items():
        d["aero"]["coefficients"][k]["value"] = v
    rc, tc_ = d["reference"]["root_chord"]["value"], d["reference"]["tip_chord"]["value"]
    assert abs(b_ * (rc + tc_) / 2 - S_) / S_ < 0.01 and abs(b_ * d["reference"]["mean_chord"]["value"] - S_) / S_ < 0.01


check_consistency(data)
validate_physical_identity(data)
text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
# Aircraft data is hash-bound by Workshop and crash economics. Match the
# repository's eol=crlf checkout on every host, including Linux.
aircraft_bytes = text.replace("\n", "\r\n").encode("utf-8")
rows = ["| Section | Quantity | Value | How |", "| --- | --- | --- | --- |"]
for sec, name, val, how in log:
    v = ", ".join(f"{x:.4g}" for x in val) if isinstance(val, list) else f"{val:.4g}"
    rows.append(f"| {sec} | {name} | {v} | {how} |")
coef_rows = ["| Coefficient | Value | Kind |", "| --- | --- | --- |"] + [f"| {k} | {v['value']:.5g} | {v['kind']} |" for k, v in data["aero"]["coefficients"].items()]
prop_rows = ["| J | Ct | Cp |", "| --- | --- | --- |"] + [f"| {c_[0]:.2f} | {c_[1]:.4f} | {p_[1]:.4f} |" for c_, p_ in zip(ct_table, cp_table)]
report = f"""# F4U-07: F4U Corsair {SCALE_TXT} physics derivation

Generated by `{SCRIPT}` from `{GEOMETRY.relative_to(ROOT).as_posix()}`, `source.json` and `vlm_ground_effect.json`; do not edit (regenerate). Output: `{OUT.relative_to(ROOT).as_posix() if OUT.is_relative_to(ROOT) else OUT.name}`, the catalog aircraft's data (F4U-09). PROVISIONAL: geometry from the R59 visual master at {SCALE_TXT}; D1/D4/D5 as in source.json ({KIT['name']}, {E['name'].split(' (')[0]}, {PR['name']}). Software derivation, not physical validation.

Flight mass {mass:.3f} kg, CG {100 * cg_mac:.1f} % MAC, stick-fixed power-off neutral point {np_mac:.1f} % MAC (static margin {sm:.1f} % MAC), CL_max {CL_max:.3f}, 1-g stall {Vs:.1f} m/s, start {V_start} m/s.
Throws (CARF manual as the normal rate on this airframe's surface chords): aileron {normal_deg['aileron']:.1f}° up / {normal_aileron_down:.1f}° down, elevator {normal_deg['elevator']:.1f}°, rudder {normal_deg['rudder']:.1f}° normal; {throws['aileron']:.1f}° / {aileron_down:.1f}°, {throws['elevator']:.1f}°, {throws['rudder']:.1f}° high rate; slotted flaps {flap_settings['take_off']:.1f}° / {flap_settings['landing']:.1f}°.
Engine and propeller: peak torque {Q0:.2f} N·m from the Moki manual's static points, installed peak {P_peak:.0f} W ({100 * P_peak / P_rated:.0f} % of the 15 hp rating) at the {LIMIT:.0f} rpm ignition limit; static {rpm_static:.0f} rpm on the 30x18 three-blade (manual {CHK['static_rpm']:.0f}), static thrust {thrust_static:.0f} N ({thrust_static / G0:.1f} kgf), thrust/weight {thrust_static / (mass * G0):.2f}.

## Checks against independent data (not calibrations)

| Quantity | This model | Reference | Note |
| --- | --- | --- | --- |
| Neutral point | {np_mac:.1f} % MAC stick-fixed, power off | NACA RM A7C05: 30 % (up) / 27 % (down) stick-free, power on | The calibration target adds the XP-51 power shift and a stick-free allowance |
| CG | {100 * cg_mac:.1f} % MAC | NACA: 26.5-32.5 % MAC tested; CARF {spar_cg[1]:.1f} % MAC if its spar sits at 30 % chord ({spar_cg[0]:.1f}-{spar_cg[2]:.1f} for 25-33 %) | Mean of three Corsair manuals |
| Static rpm, 30x18 three-blade | {rpm_static:.0f} | Moki manual: {CHK['static_rpm']:.0f} | Half of the torque anchor comes from this point |
| Static thrust, Moki S300 on a SEP 34x18 at {TC['static_rpm']:.0f} rpm | {tc_kgf:.1f} kgf (Mejzlik 32x18 Ct) | {TC['thrust_kgf']} kgf, forum measurement | Supports the two-blade table as a stand-in for wooden propellers |
| Roll response | pb/2V {pb2v:.3f} at {throws['aileron']:.1f}° up / {aileron_down:.1f}° down | NACA: 0.064 clean, 0.06-0.076 flaps and gear down | Full-size throw 18.5° up / 13.5° down. Flown like for like at that throw: F4U-22 README |
| Slotted-flap method | {tr664:.2f} | NACA TR 664: about 1.1 | Roskam chain on TR 664's own flap |
| Section clmax at Re 1 million | {section('clmax', 0.12, 1e6) + FINISH:.2f} (23012, before finish) | NACA TR 586: {clmax_23012(1e6):.2f} | The anchor itself; XFOIL gives {xfoil('clmax', 0.12, 1e6):.2f} |
| Wing area | {S_r59:.4f} m² measured | {S:.4f} m² published | CARF quotes {KIT['wing_area_m2']} m² |

## Intermediate quantities

{chr(10).join(rows)}

## Coefficients written (c_ref = S/b; moments about the ARP = wing-body ac)

{chr(10).join(coef_rows)}

## Propeller tables (30x18 three-blade, calibrated BEM)

{chr(10).join(prop_rows)}

## Known simplifications

- Geometry is the R59 visual master scaled {SCALE_TXT}; g1 metrology replaces it (F4U-05/06). Wing incidence and stabilizer setting lack a primary source.
- Sections: NACA TR 586 23012 measurements set lift slope and maximum lift; XFOIL supplies only the thickness trend, clamped at 12 %, so the thin outer sections (9-11 %) may stall earlier than modelled (TR 610: maximum lift falls below 12 %).
- The neutral point is calibrated to a target built from NACA F4U and XP-51 data with an estimated stick-free allowance; the F4U-4's own glide data give 35.4-35.7 % with its propeller windmilling (F4U-22). Body side force and yaw reproduce the full-size F4U-4's glide sideslips, windmilling propeller included; the RC airplane has no such data.
- Gear travel follows the GP-06c reserve-drop rule on the g1.3 contacts; wheel stiffness is the shared E1 numerical rule, not RC data.
- Engine level rests on the Moki manual's two static points with a simulated Mejzlik table and a calibrated BEM standing in for the wooden Menz and SEP propellers (single forum reports span 4,200-5,200 rpm on 32x18 two-blades); torque shape and peak-power rpm are estimated. Slotted flaps follow Roskam's digitized method.
- The CARF manual's handling notes (full power on take-off lifts the tail beyond the low-rate elevator; land tail-up; never noticeably exceed 200 km/h) are targets for F4U-08/12, not checked here.
- The fin carries no offset; RC right thrust stands in for the full-size 2° left fin offset. The full-size airplane's left roll-off in the power-on stall is not modelled as an asymmetry.
- CL-dependent cross terms are frozen at CL_ref = {CL_ref:.2f}.
- Roll damping Clp (FWU-38 step 1) is the kappa-Weissinger value on the measured chords, planar and unswept: the gull dihedral and the measured sweep are not in the lattice, and the stabilizer's rounded tip is part of its measured chords. The aileron and gull-dihedral moments use the same lattice (F4U-22), and the full-size F4U-4's measured rolls check them; the RC airplane has no roll datum.
"""

if "--dry" in sys.argv:
    print("\n".join(rows))
elif "--check" in sys.argv:
    stale = []
    if not OUT.exists() or OUT.read_bytes() != aircraft_bytes:
        stale.append(OUT)
    if not REPORT.exists() or REPORT.read_text(encoding="utf-8") != report:
        stale.append(REPORT)
    if stale:
        sys.exit("stale: " + ", ".join(p.name for p in stale) + f" (run {SCRIPT})")
    print("f4u_corsair_250.json and derivation.md are up to date")
else:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(aircraft_bytes)
    REPORT.write_text(report, encoding="utf-8")
    print(f"wrote {OUT.name} and {REPORT.name}")
    print(f"mass {mass:.3f} kg, CG {100 * cg_mac:.1f} % MAC, NP {np_mac:.1f} % MAC, SM {sm:.1f}, CLmax {CL_max:.3f}, stall {Vs:.1f} m/s, start {V_start} m/s, static {rpm_static:.0f} rpm, thrust {thrust_static / G0:.1f} kgf")
