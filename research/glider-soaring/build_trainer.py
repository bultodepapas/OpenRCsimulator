#!/usr/bin/env python3
"""SG-02A internal estimation fixture. Run with --check to detect stale data."""
import argparse
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GEOMETRY = ROOT / "assets/aircraft/glider-trainer/geometry.json"
TEMPLATE = ROOT / "research/aircraft-standardization/template/openrc-aircraft-v2.template.json"
OUTPUT = ROOT / "app/data/aircraft/glider/glider_trainer.json"
SOURCE = "OpenRC SG-02A engineering estimate, research/glider-soaring/build_trainer.py"
DERIVED = "SG-02A geometric or force derivation from assets/aircraft/glider-trainer/geometry.json and build_trainer.py"


def q(value, unit, derived=False):
    return dict(value=value, unit=unit, kind="derived" if derived else "estimated",
                source=DERIVED if derived else SOURCE)


def inventory(cg):
    # Equivalent boxes for distributed aggregates. Balance the ideal receiver pack
    # by first moments. Its mass is real in the model even though energy is ideal.
    rows = [
        ("wing", .300, [.108, 0, .019], [.19, 1.56, .02]),
        ("fuselage", .200, [.042, 0, -.045], [.59, .075, .068]),
        ("empennage", .055, [.75, 0, .035], [.15, .44, .08]),
        ("servos", .060, [.060, 0, -.029], [.085, .65, .028]),
        ("receiver_and_wiring", .035, [.025, 0, -.05], [.1, .09, .02]),
    ]
    pack_mass = .250
    station = [round(c - sum(m * (p[i] - c) for _, m, p, _ in rows) / pack_mass, 8)
               for i, c in enumerate(cg)]
    rows.append(("receiver_pack", pack_mass, station, [.086, .042, .026]))
    return [dict(id=name, name=name.replace("_", " "), mass=q(m, "kg"),
                 position=q(p, "m", name == "receiver_pack"), size=q(size, "m"))
            for name, m, p, size in rows]


def build():
    geometry = json.loads(GEOMETRY.read_text(encoding="utf-8"))
    w, h, f = (geometry[key] for key in ("wing", "tail", "fin"))
    b = w["span"]
    c = (w["root_chord"] + w["tip_chord"]) / 2
    area = b * c
    cg = geometry["cg"]
    arp = [cg[0], 0, 0]
    # Keep the standard template's explicit donor provenance for uncalibrated
    # stability derivatives, stall envelope, tail polar and inertia comparator.
    data = json.loads(TEMPLATE.read_text(encoding="utf-8"))
    del data["fuel_system"], data["landing_gear"]
    data.update(id="glider_trainer", description="SG-02A internal estimated unpowered engineering trainer",
                capabilities=dict(controls="conventional", gear="locked_up", energy="receiver_ideal",
                                  propulsion_layout="none", damage="terminal_hull", flaps="not_simulated",
                                  landing_support="authored_hull_v1"),
                propulsion={"kind": "absent"}, receiver_supply={"inventory_id": "receiver_pack"},
                start=dict(glide_speed=q(10, "m/s")), inventory=inventory(cg),
                balance=dict(plan_cg=q(cg, "m"), configuration="engineering-trainer-v1",
                             cg_tolerance=q(.001, "m")),
                reference=dict(wing_area=q(area, "m2", True), wing_span=q(b, "m"),
                               mean_chord=q(c, "m", True), aero_reference_point=q(arp, "m"),
                               planform="tapered", root_chord=q(w["root_chord"], "m"),
                               tip_chord=q(w["tip_chord"], "m")))
    data["frames"]["le_frame"] = "Wing root leading edge, metres, [x_aft, y_right, z_up]"
    data["plausibility"]["mass_range"] = q([.75, 1.05], "kg")
    controls = data["controls"]
    controls["max_throw"] = dict(aileron=q(w["aileron_deg"], "deg"), elevator=q(h["elevator_deg"], "deg"),
                                 rudder=q(f["rudder_deg"], "deg"))
    controls["servo_full_throw_time"] = q(.14, "s")
    aero = data["aero"]
    aero["source"] = SOURCE + ". Remaining coefficients borrowed from the AS template for software tests only."
    surfaces = aero["surfaces"]
    surfaces.update(body_cn_beta=q(-.024, "1/rad"), wing_body_cl_beta=q(-.055, "1/rad"),
                    body_cy_beta=q(-.105, "1/rad"), body_crossflow_area=q(.045, "m2"),
                    body_crossflow_position=q([.18, 0, -.03], "m"), attached_limit=q(5, "deg"))
    surfaces["horizontal"].update(area=q(h["span"] * h["chord"], "m2", True),
                                  position=q([h["le"] + h["chord"]/4, 0, h["z"]], "m", True),
                                  incidence=q(0, "rad"))
    # Trapezoid area, representative quarter-chord at half height.
    tip = f["tip_z"]
    root = f["root_z"]
    le = (f["root_le"] + f["tip_le"]) / 2
    chord = f["hinge_x"] + f["rudder_chord"] - le
    fin_area = (tip - root) * chord
    x, z = le + chord/4, (root + tip)/2
    fin = surfaces["vertical"]
    fin.update(area=q(fin_area, "m2", True), position=q([x, 0, z], "m", True))
    slope = fin["lift_slope"]["value"] * fin_area / area
    cy = slope * fin["control_effectiveness"]["value"]
    ax, az = (x - arp[0])/b, (z - arp[2])/b
    coeff = aero["coefficients"]
    coeff.update(CD0=q(.024, "1"), k_induced=q(area / (math.pi * .8 * b*b), "1", True))
    for key, value in dict(CYdr=cy, Cndr=-cy*ax, Cldr=cy*az, Cnb=slope*ax + surfaces["body_cn_beta"]["value"],
                           Clb=-slope*az + surfaces["wing_body_cl_beta"]["value"],
                           CYb=-slope + surfaces["body_cy_beta"]["value"]).items():
        coeff[key] = q(value, "1/rad", True)
    supports = list(geometry["supports"])
    # The authored rest pose is level. Require the skid references to be
    # coplanar, below the incidental probes and bracketing the estimated CG.
    skid = geometry["supports"]
    if len({p[2] for p in skid.values()}) != 1 or min(p[2] for p in geometry["hull"].values()) <= skid["front_left"][2]:
        raise ValueError("Reference contact plane disagrees with the authored rest pose")
    for axis in (0, 1):
        coords = [p[axis] for p in skid.values()]
        if not min(coords) < cg[axis] < max(coords):
            raise ValueError("Unsupported center of gravity")
    points = geometry["hull"] | skid
    labels = dict(wing_left="left_wing_tip", wing_right="right_wing_tip", tail_left="left_stab_tip",
                  tail_right="right_stab_tip", fin_tip="fin_top", nose="nose", canopy="canopy", tail_skid="tail_end")
    data.update(crash_hull=q(list(points.values()), "m"), crash_hull_ids=list(points),
                crash_hull_components=[labels[k] if k not in supports else "belly" for k in points],
                intended_hull_support=dict(
                    format="openrc-intended-hull-support v1", role="belly", contact_law="soft_hull_spring_friction_v2",
                    evidence=dict(kind="estimated", source=SOURCE), allowed_contact_ids=supports,
                    stop_groups=[["front_left", "front_right"], ["rear_left", "rear_right"]],
                    rest_pose=dict(roll=q(0, "rad"), pitch=q(0, "rad")),
                    control_envelope=dict(roll_tolerance=q(.2, "rad"), pitch_tolerance=q(.15, "rad"),
                                          max_angular_speed=q(.5, "rad/s"))))
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    serialized = json.dumps(build(), ensure_ascii=False, indent=2) + "\n"
    if parser.parse_args().check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != serialized:
            raise SystemExit(f"Stale trainer fixture: regenerate {OUTPUT}")
    else:
        OUTPUT.write_bytes(serialized.encode("utf-8"))
