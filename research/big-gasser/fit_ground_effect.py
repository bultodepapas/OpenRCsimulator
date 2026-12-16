#!/usr/bin/env python3
"""BG-05. Fit the shared image-vortex law to the Big Gasser's tapered wing."""
import argparse
import json
import sys
from pathlib import Path

from build_aircraft import DATA, ROOT, SCALE, SPAN

sys.path.insert(0, str(ROOT / "research/p51/p51-20"))
import ground_effect_vlm as vlm

OUT = Path(__file__).with_name("vlm_ground_effect.json")


def estimate():
    # Linear projected edges from the electric donor. Use the same chord plane
    # and carry-through as the aircraft generator, independent of its output.
    donor = json.loads((DATA / "aircraft/extra_300_electric.json").read_text(encoding="utf-8"))
    ref = donor["reference"]
    wing = dict(span=SPAN, root_chord=ref["root_chord"]["value"] * SCALE,
                tip_chord=ref["tip_chord"]["value"] * SCALE, le_z_root=0.0,
                le_z_tip=.0216 * SPAN / 2, chord_plane_y=ref["aero_reference_point"]["value"][2] * SCALE,
                incidence_deg=0., dihedral_deg=0., washout_deg=0.)
    # Straight approximation to the donor stabilizer/elevator outline.
    # The donor stations in mm run forward from the tail, unlike LE-frame x.
    tail = dict(stab_half_span=.212 * SCALE, stab_y=.02765 * SCALE,
                stab_root_le_z=(.72782472 - .211) * SCALE, stab_tip_le_z=(.72782472 - .185) * SCALE,
                stab_root_chord=(.211 - .068) * SCALE, stab_tip_chord=(.185 - .088) * SCALE)
    free, rows, induced, downwash = vlm.fit_planform(wing, tail)
    if abs(free["area"] - ref["wing_area"]["value"] * SCALE**2) > 1e-10:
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
        if not vlm.same(json.loads(OUT.read_text(encoding="utf-8")), result):
            raise SystemExit("stale: " + str(OUT))
        print("current")
    else:
        OUT.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8", newline="\n")
        print(result["induced"], result["downwash"])
