#!/usr/bin/env python3
"""X8-06: fit the shared image-vortex ground-effect law to the MoonRunner X99 (Skywalker X8) flying wing.

Uses the P51-20 image-method Weissinger lattice (research/p51/p51-20/ground_effect_vlm.py: horseshoe, solve, heights,
faded runtime law and least-squares fit) on the author's parametric planform as derive_physics.py reads it (LE_S/LE_X,
TE_S/TE_X tables to s = 1000 mm, the delivery's 0.742 m2 witness): chord plane at z0 8 mm, flat centre body to the root
rib, then path_A's 1.5 deg dihedral with its 100 mm entry ramp (x8_skywalker_blender.py), continued planar to the table
end; washout -2.5 deg linear from s_joint to s_tip about the quarter chord (twist_of), root section at the lattice's
free-stream angle. As FWU-31 (research/avanti-s/av06/fit_ground_effect.py), the induced drag is taken in the Trefftz
plane on trailing legs moved to one common station: P51-20's bound-midpoint drag is only valid on an unswept bound line.
A tailless aircraft needs only the induced pair; there is no tail fit (vlm.solve's tail downwash is evaluated at a
dummy station and discarded).

x = (aero-reference-point height above the ground) / B_REF 2.10 m, the runtime's reference.b, although the lattice spans
the drawn 2.0 m. The X99 lands on its belly (the drawn model touches at x 0.024-0.039 for 0-8 deg pitch), so the heights run
below P51-20's 0.06; a "validity" object records where the lattice stops supporting the fit: the h/c limit of one
chordwise panel, a chordwise (4 panels) and a spanwise (N_SIDE doubled) refinement, the geometric clearance of the
lattice and of the physical root trailing edge with the wing pitched to the free-stream angle over a ground parallel
to the free stream, that pitched lattice's ratios, and the monotonicity of the rows.

Left out: the winglets (vertical surfaces), the centre-body thickness and camber (thin flat-plate lattice), the
propeller and its slipstream, elevon deflection, a rolled-up or ground-deflected wake. Standard library for the shared
lattice; numpy (already a derive_physics.py dependency) for the refinement lattices, asserted equal to the shared
solver on the base lattice.

    python3 research/skywalker-x8/X8-06/fit_ground_effect.py           # writes vlm_ground_effect.json
    python3 research/skywalker-x8/X8-06/fit_ground_effect.py --check   # fails if it is stale
"""
import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "research/p51/p51-20"))
sys.path.insert(0, str(ROOT / "research/skywalker-x8/X8-06"))
import ground_effect_vlm as vlm  # noqa: E402
import derive_physics as dp  # noqa: E402  (module constants and helpers only; build() is not called)

OUT = Path(__file__).with_name("vlm_ground_effect.json")
SEMI_MM = float(dp.LE_S[-1])            # 1000 mm: the planform tables' end (projected area witness)
LOW_HEIGHTS = [0.01, 0.015, 0.02, 0.025, 0.03, 0.04, 0.05]
HEIGHTS = sorted(LOW_HEIGHTS + list(vlm.HEIGHTS) + [0.9])  # 0.9: one of the reported law points
N_CHORD_REFINED = 4
HC_LIMIT = 0.3                          # one chordwise panel: h/c below this is extrapolation
RUNTIME_BOUNDS = {"induced_coefficient": [1.0, 1000.0], "induced_exponent": [0.5, 4.0]}  # AircraftData loader
CONTACT_PITCH_DEG = [0.0, 2.0, 4.0, 6.0, 8.0]
ORACLE_CLA = 4.3993                     # S05 CL_alpha in derive_physics.build() (flight value: body and winglets included)
REPORT_X = [0.02, 0.03, 0.04, 0.05, 0.06, 0.1, 0.2, 0.5, 0.9, 1.0]
# vlm.solve() always evaluates a stabilizer downwash; a tailless wing has none, so it is evaluated here and discarded.
DUMMY_TAIL = dict(stab_half_span=0.1, stab_y=0.0, stab_root_le_z=2.0, stab_tip_le_z=2.0, stab_root_chord=0.1, stab_tip_chord=0.1)


# --- Planform (author's master coordinates, mm; LE frame in metres) -----------------------------------------------
def le_mm(s):
    return dp.edge_x(dp.LE_S, dp.LE_X, abs(s))


def chord_mm(s):
    return dp.edge_x(dp.TE_S, dp.TE_X, abs(s)) - le_mm(s)


def z_mm(s):
    """x8_skywalker_blender.py path_A: flat to the rib, quadratic 100 mm entry ramp, then the 1.5 deg dihedral."""
    td = math.tan(math.radians(dp.PLAN["dihedral"]))
    d = abs(s) - (dp.PLAN["s_joint"] + dp.PLAN["rib_w"] / 2.0)
    ramp = 100.0
    if d <= 0.0:
        return dp.PLAN["z0"]
    return dp.PLAN["z0"] + (td * d * d / (2.0 * ramp) if d < ramp else td * (d - ramp / 2.0))


def twist(s):
    """twist_of(): washout linear from the joint to the tip, positive = leading edge up (radians)."""
    t = min(max((abs(s) - dp.PLAN["s_joint"]) / (dp.PLAN["s_tip"] - dp.PLAN["s_joint"]), 0.0), 1.0)
    return math.radians(dp.PLAN["washout"]) * t


def frame(x_nose_mm, s_mm, z_master_mm):
    return [dp.le_x(x_nose_mm), s_mm / 1000.0, (z_master_mm - dp.Z_D0_MM) / 1000.0]


def wing_panels(n_side, n_chord=1):
    """vlm.wing_panels' layout (cosine spanwise cuts, bound line at 1/4 and control point at 3/4 of each chordwise
    panel) on the author's planform; with n_chord > 1 every strip carries n_chord flat panels (strip index "k")."""
    semi = SEMI_MM
    cuts = [-semi * math.cos(math.pi * k / (2 * n_side)) for k in range(n_side + 1)]
    cuts = cuts + [-e for e in reversed(cuts[:-1])]
    panels = []
    for k, (s0, s1) in enumerate(zip(cuts, cuts[1:])):
        sm = 0.5 * (s0 + s1)
        side = 1.0 if sm > 0 else -1.0
        th = twist(sm)
        za, zb, zm = z_mm(s0), z_mm(s1), z_mm(sm)
        dih = math.atan2(side * (zb - za), abs(s1 - s0))  # local dihedral of this strip
        normal = [math.sin(th), -side * math.cos(th) * math.sin(dih), math.cos(th) * math.cos(dih)]
        for j in range(n_chord):
            fa, fc = (j + 0.25) / n_chord, (j + 0.75) / n_chord
            a = frame(le_mm(s0) + fa * chord_mm(s0), s0, za)
            b = frame(le_mm(s1) + fa * chord_mm(s1), s1, zb)
            cp = frame(le_mm(sm) + fc * chord_mm(sm), sm, zm)
            a_te = frame(le_mm(s0) + chord_mm(s0), s0, za)  # used only by the pitched lattice's bent legs
            b_te = frame(le_mm(s1) + chord_mm(s1), s1, zb)
            panels.append({"a": a, "b": b, "cp": cp, "n": normal, "dy": b[1] - a[1], "dz": b[2] - a[2], "k": k,
                           "a_te": a_te, "b_te": b_te})
    area = sum(0.5 * (chord_mm(c0) + chord_mm(c1)) * abs(c1 - c0) for c0, c1 in zip(cuts, cuts[1:])) * 1e-6
    return panels, area


def arp():
    return [dp.le_x(dp.ARP_MM), 0.0, (dp.PLAN["z0"] - dp.Z_D0_MM) / 1000.0]


# --- Shared solver with the swept-wing drag (FWU-31) ------------------------------------------------------------
def solve(ground, panels, area, far):
    """vlm.solve() with the Trefftz-plane drag taken on trailing legs moved to one common station (FWU-31): the
    bound-midpoint wash equals half the far wake's only on an unswept bound line. Circulation and lift are vlm.solve()'s."""
    result = vlm.solve(ground, panels, area, far, DUMMY_TAIL)
    n = len(panels)
    U = [math.cos(vlm.ALPHA), 0.0, math.sin(vlm.ALPHA)]
    A = [[sum(v[k] * pi["n"][k] for k in range(3)) for v in (vlm.horseshoe(pi["cp"], pj, ground, far) for pj in panels)] for pi in panels]
    m = [A[i] + [-sum(U[k] * panels[i]["n"][k] for k in range(3))] for i in range(n)]
    for p in range(n):
        piv = max(range(p, n), key=lambda i: abs(m[i][p]))
        m[p], m[piv] = m[piv], m[p]
        for i in range(p + 1, n):
            f = m[i][p] / m[p][p]
            if f:
                row_p = m[p]
                m[i] = [m[i][j] - f * row_p[j] for j in range(n + 1)]
    gam = [0.0] * n
    for i in reversed(range(n)):
        gam[i] = (m[i][n] - sum(m[i][j] * gam[j] for j in range(i + 1, n))) / m[i][i]
    if abs(2 * sum(gam[i] * p["dy"] for i, p in enumerate(panels)) / area - result["CL"]) > 1e-12 * max(1.0, abs(result["CL"])):
        raise ValueError("circulation differs from vlm.solve()")
    x0 = 0.0
    flat = [dict(p, a=[x0] + p["a"][1:], b=[x0] + p["b"][1:]) for p in panels]
    drag = 0.0
    for i, pi in enumerate(flat):
        mid = [x0, 0.5 * (pi["a"][1] + pi["b"][1]), 0.5 * (pi["a"][2] + pi["b"][2])]
        w = [0.0, 0.0, 0.0]
        for j, pj in enumerate(flat):
            v = vlm.horseshoe(mid, pj, ground, far, bound=False)
            w = [w[k] + gam[j] * v[k] for k in range(3)]
        drag -= gam[i] * sum(w[k] * pi["n"][k] for k in range(3)) * math.hypot(pi["dy"], pi["dz"])
    return {"CL": result["CL"], "CDi": 2 * drag / area}


# --- numpy lattice for the refinement and attitude checks (same kernel as vlm.segment/horseshoe) ------------------
def _segments(p, s, e):
    """Velocity at points p (M,3) of unit vortices s -> e (N,3): (M,N,3), with vlm.segment's cut-offs."""
    r1 = p[:, None, :] - s[None, :, :]
    r2 = p[:, None, :] - e[None, :, :]
    cx = np.cross(r1, r2)
    c2 = (cx * cx).sum(-1)
    n1, n2 = np.sqrt((r1 * r1).sum(-1)), np.sqrt((r2 * r2).sum(-1))
    r0 = (e - s)[None, :, :]
    bad = (c2 < 1e-14) | (n1 < 1e-10) | (n2 < 1e-10)
    with np.errstate(divide="ignore", invalid="ignore"):
        k = ((r0 * r1).sum(-1) / n1 - (r0 * r2).sum(-1) / n2) / (4 * math.pi * c2)
    k = np.where(bad, 0.0, k)
    return k[..., None] * cx


def _horseshoes(p, a, b, ground, far, bound=True, a_te=None, b_te=None):
    """Straight trailing legs along +x (vlm.horseshoe), or bent: along the chord to the trailing edge, then +x."""
    off = np.array([far, 0.0, 0.0])
    if a_te is None:
        legs = [(a + off, a), (b, b + off)]
    else:
        legs = [(a_te + off, a_te), (a_te, a), (b, b_te), (b_te, b_te + off)]
    legs += [(a, b)] if bound else []
    v = np.zeros((len(p), len(a), 3))
    for s, e in legs:
        v += _segments(p, s, e)
        if ground is not None:
            mirror = np.array([1.0, 1.0, -1.0])
            v -= _segments(p, s * mirror + [0, 0, 2 * ground], e * mirror + [0, 0, 2 * ground])
    return v


def solve_np(ground, panels, area, far, U=None):
    """The same lattice in numpy, strip circulations summed over chordwise panels for the moved-legs drag.
    U defaults to vlm.solve's free stream (planar small-angle model); the attitude check passes [1, 0, 0]."""
    U = np.array([math.cos(vlm.ALPHA), 0.0, math.sin(vlm.ALPHA)] if U is None else U)
    a = np.array([p["a"] for p in panels])
    b = np.array([p["b"] for p in panels])
    cp = np.array([p["cp"] for p in panels])
    n = np.array([p["n"] for p in panels])
    bent = panels[0].get("bent", False)
    te = (np.array([p["a_te"] for p in panels]), np.array([p["b_te"] for p in panels])) if bent else (None, None)
    A = (_horseshoes(cp, a, b, ground, far, True, *te) * n[:, None, :]).sum(-1)
    gam = np.linalg.solve(A, -(n @ U))
    CL = 2 * float((gam * np.array([p["dy"] for p in panels])).sum()) / area
    strips = sorted({p["k"] for p in panels})
    first = {}
    gs = np.zeros(len(strips))
    for i, p in enumerate(panels):
        first.setdefault(p["k"], p)
        gs[p["k"]] += gam[i]
    wa, wb = ("a_te", "b_te") if bent else ("a", "b")  # where the trailing legs run downstream
    fa = np.array([[0.0] + first[k][wa][1:] for k in strips])
    fb = np.array([[0.0] + first[k][wb][1:] for k in strips])
    fn = np.array([first[k]["n"] for k in strips])
    mid = 0.5 * (fa + fb)
    w = (_horseshoes(mid, fa, fb, ground, far, bound=False) * gs[None, :, None]).sum(1)
    length = np.hypot(fb[:, 1] - fa[:, 1], fb[:, 2] - fa[:, 2])
    drag = -float((gs * (w * fn).sum(-1) * length).sum())
    return {"CL": CL, "CDi": 2 * drag / area}


def pitched(panels, ref, angle):
    """Rotate the lattice nose-up by angle about ref (x aft, z up): aft points go down. Normals rotate with it; the
    trailing legs bend at the trailing edge (along the chord, then downstream), so each control point keeps its own
    strip's legs in its plane (straight +x legs from the quarter chord would pass beside the narrow tip strips)."""
    c, s = math.cos(angle), math.sin(angle)
    rot = lambda v, o: [o[0] + (v[0] - o[0]) * c + (v[2] - o[2]) * s, v[1], o[2] - (v[0] - o[0]) * s + (v[2] - o[2]) * c]
    zero = [0.0, 0.0, 0.0]
    out = []
    for p in panels:
        q = dict(p, a=rot(p["a"], ref), b=rot(p["b"], ref), cp=rot(p["cp"], ref), n=rot(p["n"], zero),
                 a_te=rot(p["a_te"], ref), b_te=rot(p["b_te"], ref), bent=True)
        q["dz"] = q["b"][2] - q["a"][2]
        out.append(q)
    return out


def ground_contact(ref):
    """x at which the drawn model's lowest vertex touches the ground, pitched nose-up about the ARP."""
    parts, _ = dp.drawn_parts()
    pts = np.concatenate([v for k, v in sorted(parts.items()) if k not in dp.HULL_EXCLUDED])
    out = []
    for deg in CONTACT_PITCH_DEG:
        s, c = math.sin(math.radians(deg)), math.cos(math.radians(deg))
        depth = float(np.max((pts[:, 0] - ref[0]) * s - (pts[:, 2] - ref[2]) * c))
        out.append({"pitch_deg": deg, "h_m": depth, "x": depth / dp.B_REF})
    return out


def ratios(free, r):
    return r["CL"] / free["CL"], (r["CDi"] / r["CL"] ** 2) / (free["CDi"] / free["CL"] ** 2)


# --- Fit and validity -----------------------------------------------------------------------------------------------
def estimate():
    ref = arp()
    b_ref = dp.B_REF
    panels, area = wing_panels(vlm.N_SIDE)
    witness = dp.planform_check()
    if abs(area - witness) > 0.005 * witness:
        raise ValueError(f"lattice area {area:.6f} differs from the planform witness {witness:.6f}")
    span = 2 * SEMI_MM / 1000.0
    far = vlm.FAR * span
    if abs(z_mm(0.0) - dp.Z_D0_MM - 1000.0 * ref[2]) > 1e-12:
        raise ValueError("the ARP must lie on the root chord plane")
    free = solve(None, panels, area, far)
    free_np = solve_np(None, panels, area, far)
    cl_zero = solve_np(None, panels, area, far, U=[1.0, 0.0, 0.0])["CL"]  # root at zero angle: the washout's CL
    contact = ground_contact(ref)
    span2, area2 = wing_panels(2 * vlm.N_SIDE)
    chord4, area4 = wing_panels(vlm.N_SIDE, N_CHORD_REFINED)
    free2, free4 = solve_np(None, span2, area2, far), solve_np(None, chord4, area4, far)
    att = pitched(panels, ref, vlm.ALPHA)
    free_att = solve_np(None, att, area, far, U=[1.0, 0.0, 0.0])
    for ground in (None, ref[2] - 0.05 * b_ref):  # bent legs on the unpitched lattice reproduce the straight ones
        flat_bent, flat = solve_np(ground, pitched(panels, ref, 0.0), area, far), solve_np(ground, panels, area, far)
        if not (vlm.same(flat_bent["CL"], flat["CL"], 1e-9) and vlm.same(flat_bent["CDi"], flat["CDi"], 1e-9)):
            raise ValueError("bent trailing legs differ from straight ones at zero pitch")

    # Lowest points below the ARP with the wing pitched to the free-stream angle (ground parallel to the free stream).
    rotated = [pt for p in att for pt in (p["a"], p["b"], p["cp"], p["a_te"], p["b_te"])]
    lattice_drop = ref[2] - min(pt[2] for pt in rotated)
    s_grid = [SEMI_MM * i / 400 for i in range(401)]
    te_pts = [frame(dp.edge_x(dp.TE_S, dp.TE_X, s), s, z_mm(s)) for s in s_grid]
    c, sn = math.cos(vlm.ALPHA), math.sin(vlm.ALPHA)
    te_drop = max(ref[2] - (ref[2] - (p[0] - ref[0]) * sn + (p[2] - ref[2]) * c) for p in te_pts)
    c_centre = chord_mm(0.0) / 1000.0
    c_mean = area / span
    c_mac = sum(chord_mm(s) ** 2 for s in s_grid) / sum(chord_mm(s) for s in s_grid) / 1000.0
    trapezoid_root = 2.0 * dp.S_REF / dp.B_REF - 0.17

    out_rows, checks = [], []
    for x in HEIGHTS:
        h = x * b_ref
        ground = ref[2] - h
        r = solve(ground, panels, area, far)
        cl, cdi = ratios(free, r)
        r_np = solve_np(ground, panels, area, far)
        if not (vlm.same(r_np["CL"], r["CL"], 1e-9) and vlm.same(r_np["CDi"], r["CDi"], 1e-9)):
            raise ValueError(f"numpy lattice differs from the shared solver at x {x}")
        cl2, cdi2 = ratios(free2, solve_np(ground, span2, area2, far))
        cl4, cdi4 = ratios(free4, solve_np(ground, chord4, area4, far))
        row = {"x": x, "cl_ratio_same_alpha": cl, "cdi_ratio_same_cl": cdi}
        out_rows.append(row)
        check = {"x": x, "h_m": h, "h_over_mean_chord": h / c_mean, "h_over_centreline_chord": h / c_centre,
                 "spanwise_doubled": {"cl_ratio_same_alpha": cl2, "cdi_ratio_same_cl": cdi2},
                 f"chordwise_{N_CHORD_REFINED}": {"cl_ratio_same_alpha": cl4, "cdi_ratio_same_cl": cdi4},
                 "pitched_lattice_clearance_m": h - lattice_drop, "pitched_trailing_edge_clearance_m": h - te_drop}
        if h - lattice_drop > 0:
            cla, cdia = ratios(free_att, solve_np(ground, att, area, far, U=[1.0, 0.0, 0.0]))
            check["pitched"] = {"cl_ratio_same_alpha": cla, "cdi_ratio_same_cl": cdia}
        checks.append(check)

    # Fit range: h/c_mean >= HC_LIMIT (one chordwise panel), and no lower than the chordwise refinement agrees.
    x_hc = HC_LIMIT * c_mean / b_ref
    fit_rows = [r for r in out_rows if r["x"] >= x_hc - 1e-12 and r["x"] <= 1.5]
    excluded = [r["x"] for r in out_rows if r not in fit_rows]
    x_lo = fit_rows[0]["x"]
    c_i, e_i, rms_i = vlm.fit([(r["x"], r["cdi_ratio_same_cl"]) for r in fit_rows])
    low_fit = [r for r in out_rows if 0.02 - 1e-12 <= r["x"] <= 1.5]
    c_x, e_x, rms_x = vlm.fit([(r["x"], r["cdi_ratio_same_cl"]) for r in low_fit])
    for key, value in (("induced_coefficient", c_i), ("induced_exponent", e_i)):
        lo, hi = RUNTIME_BOUNDS[key]
        if not lo <= value <= hi:
            raise ValueError(f"{key} {value} outside the loader's bounds {RUNTIME_BOUNDS[key]}")
    by_x = {r["x"]: r for r in out_rows}
    check_x = {c["x"]: c for c in checks}
    cdis = [r["cdi_ratio_same_cl"] for r in out_rows]
    cls = [r["cl_ratio_same_alpha"] for r in out_rows]
    monotonic = all(0 < v <= 1 for v in cdis) and all(a < b for a, b in zip(cdis, cdis[1:])) \
        and all(v > 1 for v in cls) and all(a > b for a, b in zip(cls, cls[1:]))
    chord_dev = lambda chk: abs(chk[f"chordwise_{N_CHORD_REFINED}"]["cdi_ratio_same_cl"] - by_x[chk["x"]]["cdi_ratio_same_cl"])
    span_dev = lambda chk: abs(chk["spanwise_doubled"]["cdi_ratio_same_cl"] - by_x[chk["x"]]["cdi_ratio_same_cl"])
    return {
        "generator": "research/skywalker-x8/X8-06/fit_ground_effect.py",
        "geometry": "research/skywalker-x8/X8-06/derive_physics.py LE_S/LE_X/TE_S/TE_X/PLAN (" + dp.AUTHOR + ")",
        "method": f"P51-20 image-method Weissinger VLM, {2 * vlm.N_SIDE} cosine-spaced panels on the author's planform to s {SEMI_MM:.0f} mm "
                  f"(path_A dihedral, washout -2.5 deg joint to tip, root at alpha {math.degrees(vlm.ALPHA):.1f} deg), ground plane parallel to "
                  "the free stream, Trefftz drag on trailing legs moved to one station (FWU-31), x = aero-reference-point height / "
                  f"B_REF {b_ref:.2f} m (runtime reference.b); no winglets, centre-body thickness, propeller or elevon deflection",
        "wing": {"span": span, "reference_span": b_ref, "lattice_area": area, "polyline_area": witness, "reference_area": dp.S_REF,
                 "aero_reference_point": ref, "centreline_chord": c_centre, "mean_chord": c_mean, "mean_aerodynamic_chord": c_mac,
                 "trapezoid_root_chord": trapezoid_root, "washout_deg": dp.PLAN["washout"], "dihedral_deg": dp.PLAN["dihedral"]},
        "free_air": {"CL": free["CL"], "CLa_per_rad": free["CL"] / vlm.ALPHA, "CL_root_at_zero_angle": cl_zero,
                     "CLa_slope_per_rad": (free["CL"] - cl_zero) / vlm.ALPHA,
                     "e_trefftz": free["CL"] ** 2 / (math.pi * span ** 2 / area * free["CDi"]),
                     "oracle_CLa_per_rad": ORACLE_CLA, "numpy_lattice_CL": free_np["CL"],
                     "spanwise_doubled_CL": free2["CL"], f"chordwise_{N_CHORD_REFINED}_CL": free4["CL"],
                     "spanwise_doubled_e": free2["CL"] ** 2 / (math.pi * span ** 2 / area2 * free2["CDi"]),
                     f"chordwise_{N_CHORD_REFINED}_e": free4["CL"] ** 2 / (math.pi * span ** 2 / area4 * free4["CDi"])},
        "rows": out_rows,
        "fit_induced": {"coefficient": c_i, "exponent": e_i, "rms": rms_i,
                        "range": f"x {x_lo:g}-1.5 (h/c_mean >= {HC_LIMIT:g}), faded runtime law"},
        "fit_vs_lattice": [{"x": x, "law": vlm.law(x, c_i, e_i), "lattice_cdi_ratio_same_cl": by_x[x]["cdi_ratio_same_cl"],
                            "pitched_cdi_ratio_same_cl": check_x[x]["pitched"]["cdi_ratio_same_cl"]} for x in REPORT_X],
        "validity": {
            "lowest_supported_x": x_lo,
            "rule": f"one chordwise panel: rows with h below {HC_LIMIT:g} mean chords (x < {x_hc:.4f}) are extrapolation evidence, not fit input",
            "x_at_h_over_c_0.3": {"mean_chord": x_hc, "mean_aerodynamic_chord": HC_LIMIT * c_mac / b_ref,
                                   "trapezoid_root_chord": HC_LIMIT * trapezoid_root / b_ref, "centreline_chord": HC_LIMIT * c_centre / b_ref},
            "below_supported_range": (
                f"below x {x_lo:g} the law extrapolates. The drawn hull stops the ARP at x {min(c['x'] for c in contact):.3f}-"
                f"{max(c['x'] for c in contact):.3f} (0-8 deg pitch); at x 0.025 the law gives {vlm.law(0.025, c_i, e_i):.3f}, between "
                f"the planar lattice's {by_x[0.025]['cdi_ratio_same_cl']:.3f} (weaker ground effect) and the {math.degrees(vlm.ALPHA):g} deg "
                f"pitched lattice's {check_x[0.025]['pitched']['cdi_ratio_same_cl']:.3f} (stronger), so at touchdown it is neither the "
                "most conservative nor the most aggressive reading. The runtime limit sigma -> 0 at x -> 0 (full cancellation) "
                "lies below ground contact, where the lattice still gives finite ratios: it is aggressive there but unreachable "
                "in a landing (only a wing sinking through the ground in a crash reaches it)"),
            "ground_contact_x": contact,
            "ground_contact_note": "x when the lowest vertex of the drawn r4 model (dp.drawn_parts(), propeller excluded) touches "
                                   "the ground at each nose-up pitch (deg): the X99's belly-landing heights",
            "extended_fit_comparison": {"coefficient": c_x, "exponent": e_x, "rms": rms_x, "range": "x 0.02-1.5 incl. the extrapolation rows; not used"},
            "geometry": "the shared lattice is planar (small angle): its points lie on the chord surface, the mirror plane is "
                        "parallel to the body axis and alpha enters only the boundary condition, so its lowest point is the root "
                        "chord at the ARP height and no image crosses the wing for any x > 0. Pitched to alpha about the ARP "
                        "over a ground parallel to the free stream, the lattice's lowest point and the physical trailing edge "
                        "drop below the ARP by the depths below (the pitched lattice's legs bend at the trailing edge, so they "
                        "coincide); checks[].pitched gives that lattice's ratios where it clears the ground",
            "pitched_lattice_drop_m": lattice_drop,
            "pitched_trailing_edge_drop_m": te_drop,
            "x_pitched_lattice_touches": lattice_drop / b_ref,
            "x_pitched_trailing_edge_touches": te_drop / b_ref,
            "rows_monotonic_and_bounded": monotonic,
            "excluded_from_fit": excluded,
            "max_cdi_change_chordwise_in_fit": max(chord_dev(c) for c in checks if c["x"] >= x_lo),
            "max_cdi_change_spanwise_in_fit": max(span_dev(c) for c in checks if c["x"] >= x_lo),
            "checks": checks,
        },
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = estimate()
    if args.check:
        # libm may differ by an ulp between platforms: numbers compare to 1e-9 relative, structure exactly.
        if not OUT.exists() or not vlm.same(json.loads(OUT.read_text(encoding="utf-8")), result):
            raise SystemExit("stale: " + str(OUT))
        print("current")
    else:
        with OUT.open("w", encoding="utf-8", newline="\n") as f:
            f.write(json.dumps(result, indent=2) + "\n")
        fa, v = result["free_air"], result["validity"]
        print(f"free air CL {fa['CL']:.4f} (CL/alpha {fa['CLa_per_rad']:.3f}, slope {fa['CLa_slope_per_rad']:.3f}/rad, oracle {ORACLE_CLA}), e {fa['e_trefftz']:.3f}; "
              f"area {result['wing']['lattice_area']:.4f} (witness {result['wing']['polyline_area']:.4f}, S_REF {dp.S_REF})")
        print("    x     CL/CLinf  CDi(CL)   span2 CDi  chord4 CDi  pitched CDi  clear_lat  clear_TE")
        for r, chk in zip(result["rows"], v["checks"]):
            p = chk.get("pitched", {}).get("cdi_ratio_same_cl", float("nan"))
            print(f"{r['x']:6.3f}   {r['cl_ratio_same_alpha']:.4f}   {r['cdi_ratio_same_cl']:.4f}   {chk['spanwise_doubled']['cdi_ratio_same_cl']:.4f}"
                  f"     {chk['chordwise_4']['cdi_ratio_same_cl']:.4f}      {p:.4f}      {chk['pitched_lattice_clearance_m']:+.4f}   {chk['pitched_trailing_edge_clearance_m']:+.4f}")
        print("induced", result["fit_induced"])
        for row in result["fit_vs_lattice"]:
            print(f"  sigma({row['x']}) = {row['law']:.4f}  lattice {row['lattice_cdi_ratio_same_cl']:.4f}  pitched {row['pitched_cdi_ratio_same_cl']:.4f}")
        print({k: v[k] for k in v if k != "checks"})
