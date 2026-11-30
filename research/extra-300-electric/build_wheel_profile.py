#!/usr/bin/env python3
"""Generate the Extra 300 EP's separately bundled wheel-profile registry.

Dimensions come from the owner's model, not measured physical wheels.
The historical shared registry remains byte-identical.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT = ROOT / "app/data/ground/extra_300_electric/wheel_profiles.json"
ID = "extra-300-electric"
SOURCE = "EXTRA 300 Electric/Extra300_scripts.zip ex_build.py and ex_audit.py"


def q(value, unit, kind, source):
    return {"value": value, "unit": unit, "kind": kind, "source": source}


def wheel(radius, mass, geometry):
    return {
        "wheel_radius": q(radius, "m", "derived", SOURCE + "; " + geometry + "; modeled, not measured hardware"),
        "wheel_inertia": q(.5 * mass * radius * radius, "kg·m2", "estimated",
            SOURCE + f"; uniform disk from audit's assumed {mass:g} kg wheel mass and modeled radius; not measured inertia"),
        "spin_relaxation": q(.03, "s", "estimated", "GP-02 shared tire spin-slip relaxation; not measured for this model"),
        "brake_torque": q(0.0, "N·m", "estimated", "No brake installed in the modeled delivery; hardware and torque unverified"),
        "brake_availability": "unspecified",
    }


def profile():
    return {"description": "Extra 300 EP modeled fixed taildragger; wheel inertia, slip relaxation and brakes unverified.",
        "contacts": {
            "main_left": wheel(.0266, .008, "53.2 mm main wheel diameter / 2"),
            "main_right": wheel(.0266, .008, "53.2 mm main wheel diameter / 2"),
            "tail": wheel(.010, .003, "tail torus major radius 7 mm plus minor radius 3 mm"),
        }}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--registry", type=Path, default=DEFAULT)
    args = parser.parse_args()
    root = {"format": "openrc-wheel-profiles v1",
            "description": "Extra 300 EP wheel profile; the shared legacy registry remains unchanged.",
            "profiles": {ID: profile()}}
    data = (json.dumps(root, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    if args.check:
        if not args.registry.exists() or args.registry.read_bytes() != data:
            raise SystemExit("stale or missing wheel profile: " + str(args.registry))
        print("current:", ID, args.registry)
        return
    args.registry.parent.mkdir(parents=True, exist_ok=True)
    args.registry.write_bytes(data)
    print("generated:", ID, args.registry)


if __name__ == "__main__":
    main()
