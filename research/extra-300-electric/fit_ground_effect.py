#!/usr/bin/env python3
"""FWU-31. Fit the shared image-vortex law to the Extra 300 EP's own tapered wing and stabilizer.

The same solver and inputs as research/big-gasser/fit_ground_effect.py (research/p51/p51-20/ground_effect_vlm.py:
Weissinger horseshoes with ground images, 80 cosine-spaced panels, alpha 4 deg, x = aero-reference-point height / span),
on this airplane's unscaled geometry: the linear plan-view edges of build_aircraft.py (reference root and tip chord,
the 0.0216 leading-edge slope), the chord plane at the aero reference point's height, no incidence, dihedral or
washout, and the straight stabilizer/elevator outline. The Big Gasser is this geometry scaled by 2.6416/1.029; the
lattice is scale-free, so both fits agree to rounding. build_aircraft.py reads the output.

    python3 research/extra-300-electric/fit_ground_effect.py           # writes vlm_ground_effect.json
    python3 research/extra-300-electric/fit_ground_effect.py --check   # fails if it is stale
"""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "research/p51/p51-20"))
import ground_effect_vlm as vlm

DATA = ROOT / "app/data/aircraft/extra_300_electric.json"
OUT = Path(__file__).with_name("vlm_ground_effect.json")
SPAN = 1.029


def estimate():
    # Reference chords and ARP height from the generated aircraft (ground effect does not change them).
    ref = json.loads(DATA.read_text(encoding="utf-8"))["reference"]
    wing = dict(span=SPAN, root_chord=ref["root_chord"]["value"], tip_chord=ref["tip_chord"]["value"],
                le_z_root=0.0, le_z_tip=.0216 * SPAN / 2, chord_plane_y=ref["aero_reference_point"]["value"][2],
                incidence_deg=0., dihedral_deg=0., washout_deg=0.)
    # Plan stations in mm run forward from the tail; LE-frame x runs aft from the wing root LE (X = 727.82472 mm).
    tail = dict(stab_half_span=.212, stab_y=.02765,
                stab_root_le_z=.72782472 - .211, stab_tip_le_z=.72782472 - .185,
                stab_root_chord=.211 - .068, stab_tip_chord=.185 - .088)
    free, rows, induced, downwash = vlm.fit_planform(wing, tail)
    if abs(free["area"] - ref["wing_area"]["value"]) > 1e-12:
        raise ValueError("wing area differs from the flight model")
    return dict(panels=2 * vlm.N_SIDE, wing=wing, tail=tail, rows=rows,
                induced=dict(zip(("coefficient", "exponent", "rms"), induced)),
                downwash=dict(zip(("coefficient", "exponent", "rms"), downwash)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = estimate()
    if args.check:
        if not OUT.exists() or not vlm.same(json.loads(OUT.read_text(encoding="utf-8")), result):
            raise SystemExit("stale: " + str(OUT))
        print("current")
    else:
        OUT.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8", newline="\n")
        print(result["induced"], result["downwash"])
