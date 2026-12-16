#!/usr/bin/env python3
"""FWU-31: wing and tail ground effect of the Turbo Lumber Evolution from the P-51's image-method Weissinger VLM.

Reuses research/p51/p51-20/ground_effect_vlm.py (horseshoes with ground images, solve, the runtime law and its
least-squares fit) on this airplane's planform, read from assets/aircraft/turbo-lumber-evolution/geometry.json:
a rectangular high wing of the flight model's span and area (chord S/b, rounded tips squared off), 2 deg incidence,
the measured dihedral, no washout, its root chord plane at the aero reference point's height (the generator's
centreline extrapolation); the stabilizer quarter-chord line from the measured swept planform, 0.032 m below the
thrust line. No fuselage, no rolled-up wake, as for the P-51. x = (height of the aero reference point above the
ground) / span. derive_physics.py reads the output.

    python3 research/timber/tt07/ground_effect_vlm.py           # prints the table and writes vlm_ground_effect.json
    python3 research/timber/tt07/ground_effect_vlm.py --check   # fails if vlm_ground_effect.json is stale
"""
import importlib.util
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
VLM = ROOT / "research/p51/p51-20/ground_effect_vlm.py"
GEOMETRY = ROOT / "assets/aircraft/turbo-lumber-evolution/geometry.json"
OUT = Path(__file__).resolve().with_name("vlm_ground_effect.json")

spec = importlib.util.spec_from_file_location("p51_ground_effect_vlm", VLM)
vlm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vlm)


def planform():
    g = json.loads(GEOMETRY.read_text(encoding="utf-8"))
    W, T = g["wing"], g["tail"]
    val = lambda node, key: node[key]["value"] if isinstance(node[key], dict) else node[key]
    span, area = g["manual"]["span_m"]["value"], val(W, "area")
    root = W["stations"][0]  # [x_right, le_z, te_z, le_y, te_y]
    dihedral = val(W, "dihedral_deg")
    # The same centreline reference height as derive_physics.py (aero_reference_point z).
    arp_up = root[3] + 0.25 * (root[4] - root[3]) - root[0] * math.tan(math.radians(dihedral))
    chord = area / span
    wing = dict(span=span, root_chord=chord, tip_chord=chord, le_z_root=val(W, "le_z"), le_z_tip=val(W, "le_z"),
                chord_plane_y=arp_up, incidence_deg=val(W, "incidence_deg"), dihedral_deg=dihedral, washout_deg=0.0)
    half = val(T, "span") / 2
    le0 = val(T, "le_z_centreline")
    tail = dict(stab_half_span=half, stab_y=val(T, "y"), stab_root_le_z=le0,
                stab_tip_le_z=le0 + half * math.tan(math.radians(val(T, "le_sweep_deg"))),
                stab_root_chord=val(T, "root_chord"), stab_tip_chord=val(T, "tip_chord"))
    return wing, tail, area


# Lowest height ratio fitted. The stabilizer sits 0.130 m below the reference point, so it meets the ground plane at
# x 0.084, where the VLM's tail ratio passes through zero (negative rows below it are a tail under the ground). On its
# wheels the airplane rests at x 0.22 in the three-point attitude and about 0.16 on fully compressed main gear
# (0.10 m travel); 0.12 keeps one grid row of margin below that and the stabilizer 0.057 m clear of the ground.
FIT_FROM = 0.12


def estimate():
    wing, tail, area = planform()
    free, rows, _, _ = vlm.fit_planform(wing, tail)
    if abs(free["area"] - area) > 1e-9 * area:
        raise ValueError("FWU-31: VLM wing area differs from the flight model's reference area")
    fitted = [r for r in rows if FIT_FROM <= r["x"] <= 1.5]
    c_i, e_i, rms_i = vlm.fit([(r["x"], r["cdi_ratio_same_cl"]) for r in fitted])
    c_t, e_t, rms_t = vlm.fit([(r["x"], r["tail_downwash_ratio_per_lift"]) for r in fitted])
    return {
        "generator": "research/timber/tt07/ground_effect_vlm.py",
        "solver": "research/p51/p51-20/ground_effect_vlm.py",
        "geometry": "assets/aircraft/turbo-lumber-evolution/geometry.json",
        "method": f"image-method Weissinger VLM, {2 * vlm.N_SIDE} cosine-spaced panels, alpha {math.degrees(vlm.ALPHA):.1f} deg, ground plane parallel to the free stream, x = aero-reference-point height / span; no fuselage",
        "wing": wing,
        "tail": tail,
        "free_air": {"CL": free["CL"], "CLa_per_rad": free["CL"] / vlm.ALPHA,
                     "e_trefftz": free["CL"] ** 2 / (math.pi * wing["span"] ** 2 / free["area"] * free["CDi"]),
                     "tail_downwash_per_CL": free["eps"] / free["CL"]},
        "rows": rows,
        "fit_induced": {"coefficient": c_i, "exponent": e_i, "rms": rms_i, "range": f"x {FIT_FROM}-1.5, faded runtime law"},
        "fit_tail": {"coefficient": c_t, "exponent": e_t, "rms": rms_t, "range": f"x {FIT_FROM}-1.5, faded runtime law"},
    }


def main():
    out = estimate()
    if "--check" in sys.argv:
        if not OUT.exists() or not vlm.same(json.loads(OUT.read_text(encoding="utf-8")), out):
            print(f"stale: {OUT}")
            return 1
        print("current")
        return 0
    OUT.write_text(json.dumps(out, indent=2) + "\n", encoding="utf-8", newline="\n")
    f = out["free_air"]
    print(f"free air CL {f['CL']:.4f} (CLa {f['CLa_per_rad']:.3f}/rad), e {f['e_trefftz']:.3f}, tail eps/CL {f['tail_downwash_per_CL']:.4f} rad")
    print("   x    CL/CLinf  CDi/CDinf(CL)  eps/eps_inf per lift")
    for r in out["rows"]:
        print(f"{r['x']:5.2f}   {r['cl_ratio_same_alpha']:.4f}    {r['cdi_ratio_same_cl']:.4f}        {r['tail_downwash_ratio_per_lift']:.4f}")
    for name in ("fit_induced", "fit_tail"):
        print(f"{name}: c {out[name]['coefficient']:.6f} e {out[name]['exponent']:.6f} rms {out[name]['rms']:.4f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
