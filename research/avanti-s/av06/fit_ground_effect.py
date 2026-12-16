#!/usr/bin/env python3
"""FWU-31: fit the shared image-vortex ground-effect law to the Avanti S wing and stabilizer.

Uses the P51-20 image-method Weissinger lattice (research/p51/p51-20/ground_effect_vlm.py: solver, heights, faded
runtime law and least-squares fit) on this airplane's own planform from assets/aircraft/avanti-s-a200/geometry.json:
the polyline wing stations (swept, tapered, kinked trailing edge, dihedral from the station heights), extended to the
centreline as derive_physics.py does, with the inputs' per-side wing_station_incidence over three equal-area strips.
The stabilizer is the straight quarter-chord line from its root station to its tip at the height of its root station
(the serialized horizontal-surface position). No fuselage, no flaps. derive_physics.py reads the JSON written here.

    python3 research/avanti-s/av06/fit_ground_effect.py           # writes vlm_ground_effect.json
    python3 research/avanti-s/av06/fit_ground_effect.py --check   # fails if it is stale
"""
import argparse
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "research/p51/p51-20"))
import ground_effect_vlm as vlm  # noqa: E402

GEOMETRY = ROOT / "assets/aircraft/avanti-s-a200/geometry.json"
INPUTS = ROOT / "research/avanti-s/av06/inputs.json"
OUT = Path(__file__).with_name("vlm_ground_effect.json")


def interp(rows, y, k):
    for a, b in zip(rows, rows[1:]):
        if a[0] <= y <= b[0]:
            return a[k] + (b[k] - a[k]) * (y - a[0]) / (b[0] - a[0])
    raise ValueError(f"y {y} outside the wing stations")


def planform(g, inputs):
    rows = [list(r) for r in g["wing"]["stations"]]
    if rows[0][0] > 0:
        rows = [[0.0] + rows[0][1:]] + rows  # through the fuselage to the centreline, as derive_physics.strips()
    if inputs["airframe"].get("wing_area"):
        raise ValueError("a published wing area rescales the chords in derive_physics.py; mirror it here first")
    semi = rows[-1][0]
    area_semi = sum(0.5 * ((a[2] - a[1]) + (b[2] - b[1])) * (b[0] - a[0]) for a, b in zip(rows, rows[1:]))
    # Equal-area thirds of the semi-span carry the per-side root-to-tip strip incidences (the mean is in CL0).
    stations = inputs["aero"]["wing_station_incidence"]["value"]
    base = math.radians(inputs["aero"]["wing_incidence_deg"]["value"])
    edges, acc = [], 0.0
    for a, b in zip(rows, rows[1:]):
        ca, cb, dy = a[2] - a[1], b[2] - b[1], b[0] - a[0]
        for k in range(200):
            y0 = a[0] + dy * k / 200
            c0, c1 = ca + (cb - ca) * k / 200, ca + (cb - ca) * (k + 1) / 200
            acc += 0.5 * (c0 + c1) * dy / 200
            while len(edges) < len(stations) - 1 and acc >= area_semi * (len(edges) + 1) / len(stations):
                edges.append(y0 + dy / 200)
    return rows, semi, area_semi, stations, base, edges


def wing_panels(rows, semi, stations, base, edges):
    """Same panel layout as vlm.wing_panels, on the polyline planform (x aft, y right, z up in the LE frame)."""
    chord = lambda y: interp(rows, abs(y), 2) - interp(rows, abs(y), 1)
    le_x = lambda y: interp(rows, abs(y), 1)
    z_of = lambda y: interp(rows, abs(y), 3)
    twist = lambda y: base + stations[sum(1 for e in edges if abs(y) > e)]
    cuts = [-semi * math.cos(math.pi * k / (2 * vlm.N_SIDE)) for k in range(vlm.N_SIDE + 1)]
    cuts = cuts + [-e for e in reversed(cuts[:-1])]
    panels = []
    for y0, y1 in zip(cuts, cuts[1:]):
        ym = 0.5 * (y0 + y1)
        a = [le_x(y0) + 0.25 * chord(y0), y0, z_of(y0)]
        b = [le_x(y1) + 0.25 * chord(y1), y1, z_of(y1)]
        cp = [le_x(ym) + 0.75 * chord(ym), ym, z_of(ym)]
        side = 1.0 if ym > 0 else -1.0
        th = twist(ym)
        dih = math.atan2(side * (b[2] - a[2]), abs(y1 - y0))  # local dihedral of this panel
        normal = [math.sin(th), -side * math.cos(th) * math.sin(dih), math.cos(th) * math.cos(dih)]
        panels.append({"a": a, "b": b, "cp": cp, "n": normal, "dy": y1 - y0, "dz": b[2] - a[2]})
    area = sum(0.5 * (chord(p["a"][1]) + chord(p["b"][1])) * abs(p["dy"]) for p in panels)
    return panels, area


def solve(ground, panels, area, far, tail):
    """vlm.solve() with the Trefftz-plane drag taken on trailing legs moved to one common station. P51-20 evaluates the
    trailing-leg wash at each bound-vortex midpoint, which equals half the far wake's only on an unswept bound line;
    on this 15-degree quarter-chord sweep it gives e above 1.7. Circulation, lift and tail downwash are vlm.solve()'s."""
    result = vlm.solve(ground, panels, area, far, tail)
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
    return dict(result, CDi=2 * drag / area)


def estimate():
    g = json.loads(GEOMETRY.read_text(encoding="utf-8"))
    inputs = json.loads(INPUTS.read_text(encoding="utf-8"))
    dz = inputs["airframe"]["wing_forward_shift"]["value"]  # fuselage-attached parts move aft by this (derive_physics.py)
    scale = inputs["airframe"]["stab_chord_scale"]["value"]
    rows, semi, area_semi, stations, base, edges = planform(g, inputs)
    panels, area = wing_panels(rows, semi, stations, base, edges)
    if abs(area - 2 * area_semi) > 0.005 * 2 * area_semi:
        raise ValueError(f"lattice area {area:.6f} differs from the polyline planform {2 * area_semi:.6f}")
    t = g["tail"]["stations"]
    tail = dict(stab_half_span=t[-1][0], stab_y=t[0][3], stab_root_le_z=t[0][1] + dz, stab_tip_le_z=t[-1][1] + dz,
                stab_root_chord=(t[0][2] - t[0][1]) * scale, stab_tip_chord=(t[-1][2] - t[-1][1]) * scale)
    span = 2 * semi
    far = vlm.FAR * span
    free = solve(None, panels, area, far, tail)
    out_rows = []
    for x in vlm.HEIGHTS:
        r = solve(0.0 - x * span, panels, area, far, tail)  # the ARP lies on the root wing plane, z 0
        out_rows.append({"x": x, "cl_ratio_same_alpha": r["CL"] / free["CL"],
                         "cdi_ratio_same_cl": (r["CDi"] / r["CL"] ** 2) / (free["CDi"] / free["CL"] ** 2),
                         "tail_downwash_ratio_per_lift": (r["eps"] / r["CL"]) / (free["eps"] / free["CL"])})
    induced = vlm.fit([(r["x"], r["cdi_ratio_same_cl"]) for r in out_rows])
    downwash = vlm.fit([(r["x"], r["tail_downwash_ratio_per_lift"]) for r in out_rows])
    return {
        "generator": "research/avanti-s/av06/fit_ground_effect.py",
        "geometry": "assets/aircraft/avanti-s-a200/geometry.json",
        "method": f"P51-20 image-method Weissinger VLM, {2 * vlm.N_SIDE} cosine-spaced panels on the polyline wing, alpha {math.degrees(vlm.ALPHA):.1f} deg, "
                  "ground plane parallel to the free stream, x = aero-reference-point height / span; no fuselage, flaps up",
        "wing": {"span": span, "lattice_area": area, "polyline_area": 2 * area_semi, "incidence_edges_y": edges},
        "tail": tail,
        "free_air": {"CL": free["CL"], "CLa_per_rad": free["CL"] / vlm.ALPHA,
                     "e_trefftz": free["CL"] ** 2 / (math.pi * span ** 2 / area * free["CDi"]),
                     "tail_downwash_per_CL": free["eps"] / free["CL"]},
        "rows": out_rows,
        "fit_induced": {"coefficient": induced[0], "exponent": induced[1], "rms": induced[2], "range": "x 0.06-1.5, faded runtime law"},
        "fit_tail": {"coefficient": downwash[0], "exponent": downwash[1], "rms": downwash[2], "range": "x 0.06-1.5, faded runtime law"},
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
        OUT.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8", newline="\n")
        print(f"free air CL {result['free_air']['CL']:.4f}, e {result['free_air']['e_trefftz']:.3f}, tail eps/CL {result['free_air']['tail_downwash_per_CL']:.4f}")
        for r in result["rows"]:
            print(f"x {r['x']:5.2f}  CL {r['cl_ratio_same_alpha']:.4f}  CDi(CL) {r['cdi_ratio_same_cl']:.4f}  tail/lift {r['tail_downwash_ratio_per_lift']:.4f}")
        print("induced", result["fit_induced"], "\ntail", result["fit_tail"])
