#!/usr/bin/env python3
"""Compare the glow candidates with published bench tests of O.S. sport two-strokes.

The data are transcribed in reference/published_bench_tests.json. This script only reads
profiles and installations; it changes no aircraft data.
"""
import json
import math
from pathlib import Path

import build_installations as build
import calibration_report as report

ROOT = Path(__file__).resolve().parents[2]
DATA = json.loads((Path(__file__).parent / "reference/published_bench_tests.json").read_bytes())
OZ_IN, LB, HP = 0.00706155, 4.4482216, 745.7
RHO = 1.225


def sample(table, x):
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    raise ValueError(f"{x} is outside the measured range")


def dynamometer_torque(engine, rpm):
    """Torque in N m, corrected to standard air by the test's own factor."""
    test = DATA["dynamometer"][engine]
    return sample(test["torque_oz_in"], rpm) * OZ_IN * test["bhp_correction"]


def profile_torque(name, rpm):
    profile = json.loads((ROOT / "app/data/glow" / f"{name}.json").read_bytes())
    return report.evaluate(profile, rpm)["brake_shaft_torque_nm"]


def propeller_power(prop, rpm, rho):
    """Shaft power in W from the UIUC static power coefficient."""
    diameter = float(prop.split()[-1].split("x")[0]) * 0.0254
    return DATA["uiuc_static_cp"][prop] * rho * (rpm / 60) ** 3 * diameter ** 5


def installation(name):
    raw = json.loads((ROOT / "app/data/glow" / f"{name}.json").read_bytes())
    prop = {key: value["value"] for key, value in raw["propeller"].items()}
    settings = {key: value["value"] for key, value in raw["settings"].items() if "value" in value}
    profile = json.loads((ROOT / "app" / raw["profile"].removeprefix("res://")).read_bytes())
    return profile, prop, settings


def static_point(name, stick):
    profile, prop, s = installation(name)
    rpm = build.static_rpm(profile, prop, s["throttle_effective_area_m2"], s["idle_opening"],
                           s["throttle_travel_exponent"], stick)
    section = {"lift_slope_per_rad": prop["lift_slope"], "cd0": prop["cd0"], "induced_drag": prop["induced_drag"],
               "blades": prop["blades"], "zero_lift_angle_rad": prop.get("zero_lift_angle_rad", 0.0)}
    load = report.annular_prop_performance(rpm, 0.0, prop["diameter_m"], prop["pitch_m"], prop["chord_m"], RHO, section)
    return rpm, load["thrust_n"], prop["diameter_m"]


def coefficient(thrust, rpm, diameter, rho=RHO):
    return thrust / (rho * (rpm / 60) ** 2 * diameter ** 4)


def main():
    print("Two published methods agree: 46AX dynamometer against its propellers (W, uncorrected, rho 1.158)")
    test = DATA["dynamometer"]["os_46ax"]
    for prop, rpm in DATA["propeller_rpm"]["os_46ax"]["man-2004-10"].items():
        if prop in DATA["uiuc_static_cp"]:
            dyno = sample(test["torque_oz_in"], rpm) * OZ_IN * rpm * math.tau / 60
            print(f"  {prop:9} {rpm:6}  dynamometer {dyno:5.0f}  propeller {propeller_power(prop, rpm, 1.158):5.0f}")
    print("Other engines from their propellers (W, rho 1.19)")
    for engine, tests in DATA["propeller_rpm"].items():
        for source, rows in tests.items():
            for prop, rpm in rows.items():
                if prop in DATA["uiuc_static_cp"] and source != "man-2004-10":
                    print(f"  {engine} {prop:16} {rpm:6} {propeller_power(prop, rpm, 1.19):5.0f}")
    print("61FX torque, N m: rpm, measured, installed candidate, bare candidate")
    for rpm in (9250, 9900, 10450, 10950, 11750, 12250, 13000):
        measured = dynamometer_torque("os_61fx", rpm)
        a, b = (profile_torque(name, rpm) for name in ("os_max_61fx_installed_candidate", "os_max_61fx_candidate"))
        print(f"  {rpm:6} {measured:.3f}  {a:.3f} ({a / measured - 1:+.0%})  {b:.3f} ({b / measured - 1:+.0%})")
    print("Torque per cm3, N m: rpm, 46AX measured, 55AX candidate")
    for rpm in (8000, 9800, 11000, 13000, 14000, 15000, 16000, 17000):
        measured, ours = dynamometer_torque("os_46ax", rpm) / 7.45, profile_torque("os_max_55ax_candidate", rpm) / 8.93
        print(f"  {rpm:6} {measured:.4f}  {ours:.4f} ({ours / measured - 1:+.0%})")
    print("Full-throttle static thrust: rpm, N, thrust coefficient")
    stand = DATA["thrust_stand"]["os_65ax"]
    for prop, (rpm, thrust) in stand["full_throttle_rpm_thrust_lb"].items():
        diameter = float(prop.split()[1].split("x")[0]) * 0.0254
        print(f"  65AX measured, {prop:9} {rpm:6} {thrust * LB:5.1f} {coefficient(thrust * LB, rpm, diameter):.3f}")
    for name in ("stik_55ax_2t", "stik_55ax_2t_apc_13x6", "stik_61fx_2t", "extra_61fx_2t"):
        rpm, thrust, diameter = static_point(name, 1.0)
        print(f"  model {name:22} {rpm:6.0f} {thrust:5.1f} {coefficient(thrust, rpm, diameter):.3f}")
    rig = DATA["propeller_rig"]["os_fx_10cc_12x6"]["30_mps"]
    print("O.S. FX 10 cc with a 12x6 at 30 m/s: %d rpm, %.1f N on the Glassock rig (reads high)" % (rig["rpm"], rig["thrust_n"]))
    print("Stick: rpm and thrust as a share of full throttle, 65AX with APC 12x7 measured, 55AX Stik with 12x7 model")
    full = stand["apc_12x7_by_stick"][-1]
    top = static_point("stik_55ax_2t", 1.0)
    for stick, rpm, thrust in stand["apc_12x7_by_stick"]:
        ours = static_point("stik_55ax_2t", stick)
        print(f"  {stick:.1f}  rpm {rpm / full[1]:.2f} / {ours[0] / top[0]:.2f}   thrust {thrust / full[2]:.2f} / {ours[1] / top[1]:.2f}")


if __name__ == "__main__":
    main()
