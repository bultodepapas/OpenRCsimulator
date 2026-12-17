#!/usr/bin/env python3
"""FWU-31. Fit the shared image-vortex law to the Twin Porter's own high wing and stabilizer.

Solver and fit: research/p51/p51-20/ground_effect_vlm.py (Weissinger horseshoes with ground images, 80 cosine-spaced
panels, alpha 4 deg, x = aero-reference-point height / span), as the Extra 300 EP, Big Gasser and Turbo Lumber fits.
Geometry from build_aircraft.py's planform: 1.6 m span, straight taper (root 0.20163 m, tip 2S/b - root), 0.0105 m
leading-edge sweep at the tip, chord plane at the aero reference point's height (the visual wing plane), no incidence,
dihedral or washout (none is measured); the stabilizer quarter-chord line at the flight model's horizontal-tail point,
0.5264 m span, the 0.6 taper the roll-damping estimate assumes. The stabilizer sits 0.049 m below the wing chord plane
and meets the ground plane at x 0.030, below the fitted range. No fuselage, nacelles or propeller wake.

    python3 research/guaro3d-twin-porter/fit_ground_effect.py           # writes vlm_ground_effect.json
    python3 research/guaro3d-twin-porter/fit_ground_effect.py --check   # fails if it is stale
"""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "research/p51/p51-20"))
import ground_effect_vlm as vlm

OUT = Path(__file__).with_name("vlm_ground_effect.json")
SCALE = 1.6 / 339.224412
LE_RAW_Z = 43.180963
THRUST_RAW_Y = 54.0736181667
SPAN, AREA, ROOT_CHORD = 1.6, .31944, .20163
STAB_SPAN, STAB_AREA, STAB_TAPER = .5264, .0712944047295767, .6


def estimate():
    wing = dict(span=SPAN, root_chord=ROOT_CHORD, tip_chord=2 * AREA / SPAN - ROOT_CHORD, le_z_root=0.0,
                le_z_tip=.0105, chord_plane_y=SCALE * (55 - THRUST_RAW_Y),
                incidence_deg=0., dihedral_deg=0., washout_deg=0.)
    x_tail, y_tail = SCALE * (LE_RAW_Z + 97.444), SCALE * (44.7 - THRUST_RAW_Y)
    root = 2 * STAB_AREA / (STAB_SPAN * (1 + STAB_TAPER))
    tail = dict(stab_half_span=STAB_SPAN / 2, stab_y=y_tail,
                stab_root_le_z=x_tail - .25 * root, stab_tip_le_z=x_tail - .25 * STAB_TAPER * root,
                stab_root_chord=root, stab_tip_chord=STAB_TAPER * root)
    free, rows, induced, downwash = vlm.fit_planform(wing, tail)
    if abs(free["area"] - AREA) > 1e-12:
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
