#!/usr/bin/env python3
"""Independent algebra for the 29 November implementation handoff.

Uses committed stock parameters. Does not call or repair a production evaluator,
integrate a flight, or qualify a native package. Guard logic is a source-level
witness; the proposed typed-geometry boundary must later be executed natively.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import platform
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def q(obj, key):
    return obj[key]["value"]


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0])


def interior_interpolate(table, x):
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * ((x - x0) / (x1 - x0))
    raise ValueError("This witness does not establish any extrapolation law")


def propeller_case(prop, rpm, datum, rates):
    d = q(prop, "diameter")
    down, yaw = (math.radians(x) for x in q(prop, "thrust_angles"))
    axis = (math.cos(down) * math.cos(yaw), math.cos(down) * math.sin(yaw), math.sin(down))
    aft, right, up = q(prop, "thrust_line_offset")
    shift = cross(rates, (-aft, right, -up))
    u0, uh = dot(axis, datum), dot(axis, tuple(x + y for x, y in zip(datum, shift)))
    n, rho = rpm / 60.0, 1.225

    def loads(u):
        j = u / (n * d)
        ct = interior_interpolate(q(prop, "ct_table"), j)
        cp = interior_interpolate(q(prop, "cp_table"), j)
        return ct * rho * n * n * d**4, cp * rho * n * n * d**5 / math.tau

    t0, q0 = loads(u0)
    th, qh = loads(uh)

    def wake(t, u):
        return (math.sqrt(u * u + 2.0 * t / (rho * math.pi * (d / 2.0)**2)) - u) / 2.0

    return {"datum_axial_m_s": u0, "hub_axial_m_s": uh,
            "datum_thrust_N": t0, "hub_thrust_N": th, "datum_torque_Nm": q0, "hub_torque_Nm": qh,
            "datum_smoke_w_m_s": wake(t0, u0),
            "proposed_physical_w_m_s": wake(th, u0),
            "negative_control_hub_convection_w_m_s": wake(th, uh)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("--out must be new")
    paths = ["app/data/aircraft/xcell_60_research.json", "app/data/aircraft/p51d_mustang_120.json",
             "app/data/aircraft/f4u_corsair_250.json", "research/native-kernel/src/nk_helicopter_stage.hpp",
             "research/native-kernel/src/nk_helicopter_inflow.hpp", "app/physics/rotorcraft/flight_dynamics.gd"]
    h = json.loads((ROOT / paths[0]).read_text())["main_rotor"]
    radius = q(h, "rotor_radius_m")
    hub_z = q(h, "hub_position_body_frd_m")[2]
    down = radius - hub_z
    ds = [math.nextafter(down, -math.inf), down, math.nextafter(down, math.inf)]
    ratios = [(-value - hub_z) / radius for value in ds]
    # Check the exact branch exists, but do not call this a native stage test.
    assert "height < 0.0 && height != -1.0" in (ROOT / paths[3]).read_text()
    guard = [x < 0.0 and x != -1.0 for x in ratios]
    assert guard == [True, False, True]
    assert all(x < 0.0 for x in ratios)
    props = {name: json.loads((ROOT / ("app/data/aircraft/" + name + ".json")).read_text())["propulsion"]["propeller"]
             for name in ("p51d_mustang_120", "f4u_corsair_250")}
    wakes = {name: propeller_case(p, 4500.0, (25.0, 0.0, 0.0), (0.0, 2.0, 0.0)) for name, p in props.items()}
    expected = {"p51d_mustang_120": (3.7179802743336534, 3.7582323746436668, 3.7797898756745454),
                "f4u_corsair_250": (6.780908546031075, 6.7958729322073275, 6.816052426799638)}
    for name, values in wakes.items():
        for key, value in zip(("datum_smoke_w_m_s", "proposed_physical_w_m_s", "negative_control_hub_convection_w_m_s"), expected[name]):
            assert math.isclose(values[key], value, rel_tol=2e-14, abs_tol=2e-13)
    stopped = propeller_case(props["p51d_mustang_120"], 1.0, (0.0, 0.0, 0.0), (0.0, -0.05, 0.0))
    required = -0.5000004005571566
    drives = [-stopped["datum_torque_Nm"] - required, -stopped["hub_torque_Nm"] - required]
    assert drives[0] < 0.5 < drives[1]
    loss = 0.3 * 1200.0 * math.tau / 60.0
    brake = min(240.0, 100.0 + loss) - loss
    assert math.isclose(brake, 100.0, abs_tol=1e-13)
    result = {"schema": "openrc-audit-handoff-algebra-v1", "python": platform.python_version(),
              "script_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
              "input_sha256": {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in paths},
              "evidence_level": "Independent binary64 algebra and source-guard inspection; zero native/engine assertions",
              "helicopter_sentinel": {"cg_down_m": ds, "h_over_R": ratios, "old_source_guard_refuses": guard,
                                      "proposed_measured_plane_refuses": [True, True, True],
                                      "explicit_no_ground_OGE": "Separate tagged input; legacy component correction exactly 1"},
              "propeller_4500rpm_rho1_225_pitch2rad_s": wakes,
              "stopped_1rpm_manufactured_carrier": {"required_Nm": required, "drive_minus_required_Nm": drives,
                                                    "static_friction_threshold_Nm": 0.5,
                                                    "limit": "Branch discriminator only; no accepted coupled-body tick executed"},
              "idle_cap_control": {"correct_brake_idle_W": brake, "incorrect_uncapped_subtraction_W": 240.0 - loss},
              "physical_validation": False}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"ok": True, "out": str(args.out), "groups": 4, "native_engine_assertions": 0}))


if __name__ == "__main__":
    main()
