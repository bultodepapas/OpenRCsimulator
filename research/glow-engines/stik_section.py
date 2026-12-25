"""FWU-36: generate the MAX-61FX Stik section trial outside the catalog."""
import argparse
import json
from pathlib import Path

import build_installations as build


def stock():
    # The 61FX Stik installation as it was at FWU-36: symmetric section, maker-rated engine.
    return build.installation(True, 12, 6, fx61=True)


def trial(fixed_linkage=False):
    # Borrow only the fitted blade section. Retain the Stik's profile, feed geometry,
    # inventory and hub. Recompute barrel travel, normal force, P-factor and wake.
    data = build.ROOT / "app/data"
    extra = json.loads((data / "glow/extra_61fx_2t.json").read_bytes())["propeller"]
    section = {"chord_m": extra["chord_m"]["value"],
               "zero_lift_angle_rad": extra["zero_lift_angle_rad"]["value"],
               "source": extra["zero_lift_angle_rad"]["source"]}
    install = build.installation(True, 12, 6, fx61=True, section=section)
    if install["propeller"] != extra:
        raise ValueError("The Extra and trial must use the same APC Sport 12x6")
    suffix = "_cambered"
    if fixed_linkage:
        suffix += "_fixed"
        original = stock()
        travel = original["settings"]["throttle_travel_exponent"]
        travel["kind"] = "borrowed"
        travel["source"] = ("FWU-36 control, unchanged linkage from the symmetric 61FX Stik. "
                            "Original calibration on that propeller only. " + travel["source"])
        install["settings"]["throttle_travel_exponent"] = travel
    plane = build.aircraft(True, install, suffix, fx61=True)
    return install, plane


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="new scratch output directory")
    parser.add_argument("--fixed-linkage", action="store_true", help="retain the stock barrel travel exponent")
    args = parser.parse_args()
    install, plane = trial(args.fixed_linkage)
    args.out.mkdir()
    name = Path(plane["propulsion"]["engine"]["glow_installation"]).name
    build.write_generated_json(args.out / name, install)
    build.write_generated_json(args.out / name.replace("stik_", "stik_glow_"), plane)
