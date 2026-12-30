#!/usr/bin/env python3
"""Generate the SG-03 experimental electric Minuet. SI, stations aft of root LE."""

import argparse
import itertools
import json
from pathlib import Path

from soaring_aero import configure

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "app/data/aircraft/glider/minuet_e.json"
REF = "SG-03 Minuet estimate, research/glider-soaring/build_minuet.py and calibration/README.md"
GEO = "assets/aircraft/minuet-e/dimensions.json integrated by research/glider-soaring/build_minuet.py"
CAM = (
    "Estimated CAM 15x8 proxy from UIUC volume 3 runs 0975, 0980, 0981. Different diameter and yoke. "
    + REF
)


def q(value, unit, source=REF, derived=False):
    return {
        "value": value,
        "unit": unit,
        "kind": "derived" if derived else "estimated",
        "source": source,
    }


def geometry(rows, mirrored=True):
    """Area and quarter-chord centroid from piecewise linear edges, including centre."""
    if mirrored and rows[0][0] > 0:
        rows = [[0, *rows[0][1:]], *rows]
    area = aft = height = 0.0
    for a, b in itertools.pairwise(rows):
        for t, weight in ((0, 1), (0.5, 4), (1, 1)):
            y, le, te, z, _ = [x + t * (u - x) for x, u in zip(a, b)]
            da = (b[0] - a[0]) * (te - le) * weight / 6
            area += da
            aft += da * (0.75 * le + 0.25 * te)
            height += da * (z if mirrored else y)
    return area * (2 if mirrored else 1) * 1e-6, aft / area, height / area


def inventory():
    # Equivalent boxes. Absolute longitudinal stations in mm from the spinner.
    rows = [
        ("wing", 2.35, 678, 176, [300, 3350, 130]),
        ("forward_pod", 1.20, 430, 22, [574, 153, 153]),
        ("tail_boom", 0.45, 1026, 38, [888, 68, 90]),
        ("empennage", 0.27, 1609, 109, [245, 650, 167]),
        ("motor", 0.18, 109, 0, [46, 38, 38]),
        ("folding_drive", 0.065, 40, 0, [49, 254, 25]),
        ("esc", 0.080, 190, -18, [68, 32, 19]),
        ("flight_pack", 0.26, 447, -43, [134, 44, 25]),
        ("cockpit", 0.19, 400, 49, [185, 131, 98]),
        ("wing_servos", 0.15, 750, 201, [58, 2730, 16]),
        ("receiver_servos", 0.12, 760, 26, [134, 65, 42]),
        ("wheel_skid", 0.115, 680, -72, [332, 30, 84]),
        ("nose_weight", 0.07, 158, 19, [38, 34, 12]),
    ]
    return [
        {
            "id": name,
            "name": name.replace("_", " "),
            "mass": q(m, "kg"),
            "position": q([(x - 529) / 1000, 0, z / 1000], "m"),
            "size": q([v / 1000 for v in dims], "m"),
        }
        for name, m, x, z, dims in rows
    ]


def drive(g, cg):
    # Rounded joint CT/CP fit near 5000 rpm. Positive motoring range only.
    # Last point extends the wind tunnel sweep to a small negative thrust.
    table = [
        (0, 0.0981, 0.0320),
        (0.103, 0.0936, 0.0328),
        (0.20, 0.0842, 0.0335),
        (0.30, 0.0712, 0.0327),
        (0.36, 0.0626, 0.0313),
        (0.415, 0.0536, 0.0291),
        (0.49, 0.0406, 0.0251),
        (0.55, 0.0300, 0.0211),
        (0.607, 0.0192, 0.0166),
        (0.647, 0.0120, 0.0129),
        (0.683, 0.0026, 0.00784),
        (0.715, -0.005, 0.005),
    ]
    prop = {
        "diameter": q(g["propeller_radius"] * 0.002, "m", GEO, True),
        "ct_table": q([[j, ct] for j, ct, _ in table], "1", CAM),
        "cp_table": q([[j, cp] for j, _, cp in table], "1", CAM),
        "rotating_inertia": q(0.00047, "kg·m2"),
        "thrust_line_offset": q(
            [(g["pin_aft"] - 529) * 0.001 - cg[0], 0, -cg[2]], "m", REF, True
        ),
    }
    motor = {
        "kv_rpm_per_volt": q(780.0, "rpm/V"),
        "resistance_ohm": q(0.070, "ohm"),
        "resistance_scope": "motor_winding_equivalent",
        "no_load_current_a": q(1.4, "A"),
        "no_load_context": {
            "voltage_v": q(11.1, "V"),
            "rpm": q(8581.56, "rpm", REF, True),
            "temperature_c": q(25, "°C"),
        },
    }
    pack = {
        "kind": "ocv_resistance",
        "capacity_ah": q(3.3, "Ah"),
        "resistance_ohm": q(0.024, "ohm"),
        "auxiliary_current_a": q(0.32, "A"),
        "initial_soc": q(0.95, "1"),
        "ocv_points": [
            {"soc": q(soc, "1"), "voltage": q(v, "V")}
            for soc, v in [(0, 9.6), (0.1, 10.65), (0.5, 11.4), (0.9, 12.18), (1, 12.6)]
        ],
    }
    return {
        "kind": "electric_prop",
        "id": "propulsion_main",
        "motor": motor,
        "battery": pack,
        "propeller": prop,
        "esc": {"kind": "ideal_motoring", "command_mapping": "identity"},
    }


def build():
    g = json.loads((ROOT / "assets/aircraft/minuet-e/dimensions.json").read_text())
    data = json.loads(
        (
            ROOT
            / "research/aircraft-standardization/template/openrc-aircraft-v2.template.json"
        ).read_text()
    )
    del data["fuel_system"], data["landing_gear"]
    parts = inventory()
    mass = sum(p["mass"]["value"] for p in parts)
    cg = [
        sum(p["mass"]["value"] * p["position"]["value"][i] for p in parts) / mass
        for i in range(3)
    ]
    area, _, height = geometry(g["wing"])
    span = g["wing"][-1][0] * 0.002
    root = (g["wing"][0][2] - g["wing"][0][1]) * 0.001
    # Equivalent straight taper with actual root chord, projected area and span.
    data.update(
        id="minuet_e",
        description="Minuet 42 experimental RC electric sustainer, airborne only",
        capabilities={
            "controls": "conventional",
            "gear": "locked_up",
            "energy": "ocv_resistance",
            "propulsion_layout": "single_tractor",
            "damage": "terminal_hull",
            "flaps": "not_simulated",
        },
        start={"level_speed": q(12.0, "m/s")},
        inventory=parts,
        propulsion=drive(g, cg),
        balance={
            "plan_cg": q(cg, "m", REF, True),
            "configuration": "minuet-e-v1",
            "cg_tolerance": q(0.001, "m"),
            "firewall": q([-0.453, 0, 0], "m"),
        },
        reference={
            "wing_area": q(area, "m2", GEO, True),
            "wing_span": q(span, "m", GEO, True),
            "mean_chord": q(area / span, "m", GEO, True),
            "aero_reference_point": q([cg[0], 0, height * 0.001], "m", REF, True),
            "planform": "tapered",
            "root_chord": q(root, "m", GEO, True),
            "tip_chord": q(2 * area / span - root, "m", GEO, True),
        },
    )
    data["plausibility"]["mass_range"] = q([4.5, 6.5], "kg")
    data["controls"].update(
        max_throw={
            k: q(x, "deg")
            for k, x in (("aileron", 18), ("elevator", 17), ("rudder", 25))
        },
        servo_full_throw_time=q(0.19, "s"),
    )
    surfaces = data["aero"]["surfaces"]
    surfaces.update(
        body_cn_beta=q(-0.012, "1/rad"),
        wing_body_cl_beta=q(-0.085, "1/rad"),
        body_cy_beta=q(-0.095, "1/rad"),
        body_crossflow_area=q(0.15, "m2"),
        body_crossflow_position=q([0.115, 0, 0.04], "m"),
        attached_limit=q(5, "deg"),
    )
    for surface, key in (("horizontal", "tail"), ("vertical", "fin")):
        s, aft, z = geometry(g[key], surface == "horizontal")
        surfaces[surface].update(
            area=q(s, "m2", GEO, True),
            position=q([(aft - 529) * 0.001, 0, z * 0.001], "m", GEO, True),
            incidence=q(0.0, "rad"),
        )
    aileron = (g["aileron_start"] * 0.001, g["aileron_end"] * 0.001)
    configure(data, large=True, aileron=aileron)
    hull = [
        ("nose", [-0.530, 0, 0]),
        ("canopy", [-0.059, 0, 0.143]),
        ("belly", [0.15, 0, -0.133]),
        ("belly", [-0.2, 0, -0.101]),
        ("left_wing_tip", [0.26, -2.1, 0.204]),
        ("right_wing_tip", [0.26, 2.1, 0.204]),
        ("left_stab_tip", [1.08, -0.466, 0.072]),
        ("right_stab_tip", [1.08, 0.466, 0.072]),
        ("fin_top", [1.23, 0, 0.356]),
        ("tail_end", [1.37, 0, 0.036]),
    ]
    data.update(
        crash_hull=q([point for _, point in hull], "m"),
        crash_hull_components=[k for k, _ in hull],
        crash_hull_ids=["probe_" + str(i) for i in range(len(hull))],
    )
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    raw = (json.dumps(build(), ensure_ascii=False, indent=2) + "\n").encode()
    if parser.parse_args().check:
        if OUTPUT.read_bytes() != raw:
            raise SystemExit(f"Stale aircraft: regenerate {OUTPUT}")
    else:
        OUTPUT.write_bytes(raw)
