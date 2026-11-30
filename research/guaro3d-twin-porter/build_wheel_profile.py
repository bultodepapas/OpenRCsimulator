#!/usr/bin/env python3
"""Generate the experimental Twin Porter's dedicated wheel profile registry."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT = ROOT / "app/data/ground/guaro3d_twin_porter/wheel_profiles.json"
ID = "guaro3d-twin-porter"
SCALE = 1.6/339.224412
SOURCE = ("Guaro3d Twin Porter mesh SHA256 d4834593e89a067e459ec12b512456618d99a2aa576e61f5214853ed564b5135; "
          "unknown source units scaled to 1.6 m span; modeled geometry, not physical wheels")


def q(value,unit,kind,source):
    return {"value":value,"unit":unit,"kind":kind,"source":source}


def wheel(raw_radius,mass,location):
    radius = raw_radius*SCALE
    return {"wheel_radius":q(radius,"m","derived",SOURCE + "; " + location),
        "wheel_inertia":q(.5*mass*radius*radius,"kg·m2","estimated",SOURCE + f"; uniform disk with assumed {mass:g} kg wheel mass"),
        "spin_relaxation":q(.03,"s","borrowed","GP-02 generic tire spin-slip relaxation; unmeasured for this aircraft"),
        "brake_torque":q(0.,"N·m","estimated","No brake modeled; actual installation unknown"),
        "brake_availability":"unspecified"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check",action="store_true")
    parser.add_argument("--registry",type=Path,default=DEFAULT)
    parser.add_argument("--draft-dir",type=Path)
    args = parser.parse_args()
    if args.check and args.draft_dir:
        parser.error("--check and --draft-dir are mutually exclusive")
    path = args.registry if args.draft_dir is None else args.draft_dir/DEFAULT.name
    root = {"format":"openrc-wheel-profiles v1", "description":"Experimental Twin Porter dedicated wheel profile; shared registry unchanged.",
        "profiles":{ID:{"description":"Estimated fixed taildragger; wheel inertia, slip and brakes unverified.","contacts":{
            "main_left":wheel(7.043861,.020,"main tire outer radius 7.043861 source units"),
            "main_right":wheel(7.043861,.020,"main tire outer radius 7.043861 source units"),
            "tail":wheel(3.3497126,.004,"tail tire fitted outer radius 3.3497126 source units")}}}}
    data = (json.dumps(root,ensure_ascii=False,indent=2,allow_nan=False)+"\n").encode("utf-8")
    if args.check:
        if not path.exists() or path.read_bytes()!=data:
            raise SystemExit("stale or missing wheel profile: " + str(path))
    else:
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_bytes(data)
    print("current:" if args.check else "generated:",ID,path)


if __name__ == "__main__":
    main()
