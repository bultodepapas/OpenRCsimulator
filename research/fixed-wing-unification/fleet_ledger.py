#!/usr/bin/env python3
"""FWU fleet ledger: check the inputs for the fixed-wing baseline.

Reads every `openrc-aircraft v2` airplane file under app/data/aircraft and app/data/floatplanes and prints
the mechanism matrix and a table of fleet numbers and lateral derivatives.
It reads authored data only. Presence of a key is not proof of a consumer.

    python3 research/fixed-wing-unification/fleet_ledger.py [--json out.json]
    python3 research/fixed-wing-unification/fleet_ledger.py --check [PROFILE] [--report-only]
    python3 research/fixed-wing-unification/fleet_ledger.py --write-profile PROFILE

FWU-50: `--check` compares all installations against fleet_profile.json. Every
missing tier-0 mechanism needs a reviewed exception. Open gaps fail the check.
Exit 0 = clean (or --report-only), 1 = findings, 2 = unreadable data or profile.
"""
import argparse
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "app" / "data" / "aircraft"
FLOATPLANES = ROOT / "app" / "data" / "floatplanes"
PROFILE = Path(__file__).resolve().parent / "fleet_profile.json"
PROFILE_FORMAT = "openrc-fleet-profile v1"
RHO = 1.225
G = 9.80665


def node(data, dotted):
    for key in dotted.split("."):
        if not isinstance(data, dict) or key not in data:
            return None
        data = data[key]
    return data


def val(data, dotted):
    found = node(data, dotted)
    return found["value"] if isinstance(found, dict) and "value" in found else found


def finite_fuel(data):
    energy = node(data, "capabilities.energy")
    return bool(node(data, "fuel_system.tanks")) and (
        (energy == "finite_glow_fuel" and bool(node(data, "propulsion.engine.glow_installation")))
        or (energy == "finite_liquid_fuel" and bool(node(data, "propulsion.fuel_consumption"))))


def loaded_shaft(data):
    """Installed inputs for the default coupled propeller route (FWU-36)."""
    inertia = val(data, "propulsion.propeller.rotating_inertia")
    if type(inertia) not in (int, float) or not math.isfinite(inertia) or inertia <= 0:
        return False
    kind = node(data, "propulsion.kind")
    if kind == "electric_prop":
        return bool(node(data, "propulsion.motor"))
    return kind == "glow_prop" and finite_fuel(data) and (
        node(data, "capabilities.energy") == "finite_glow_fuel"
        or bool(node(data, "propulsion.engine.shaft")))


# (code, legend, dotted input path or installation predicate).
MECHANISMS = [
    ("IND", "coefficients.k_induced", "aero.coefficients.k_induced"),
    ("STALL", "envelope.stall_blend_width", "aero.envelope.stall_blend_width"),
    ("FIN", "surfaces.vertical.area", "aero.surfaces.vertical.area"),
    ("GE", "ground_effect.induced_coefficient", "aero.ground_effect.induced_coefficient"),
    ("POL", "aero.wing_polar", "aero.wing_polar"),
    ("PRG", "wing_polar.spanwise_progression", "aero.wing_polar.spanwise_progression"),
    ("CMA", "surfaces.wing_section_cm_ac", "aero.surfaces.wing_section_cm_ac"),
    ("SEP", "surfaces.wing_separated_force_offset", "aero.surfaces.wing_separated_force_offset"),
    ("PST", "surfaces.wing_separated_cl_beta", "aero.surfaces.wing_separated_cl_beta"),
    ("TW", "surfaces.wing_station_incidence", "aero.surfaces.wing_station_incidence"),
    ("DW", "horizontal.downwash_gradient", "aero.surfaces.horizontal.downwash_gradient"),
    ("CAM", "horizontal.elevator_camber_fraction", "aero.surfaces.horizontal.elevator_camber_fraction"),
    ("BCN", "surfaces.body_cn_beta", "aero.surfaces.body_cn_beta"),
    ("BCY", "surfaces.body_cy_beta", "aero.surfaces.body_cy_beta"),
    ("XF", "surfaces.body_crossflow_area", "aero.surfaces.body_crossflow_area"),
    ("WBL", "surfaces.wing_body_cl_beta", "aero.surfaces.wing_body_cl_beta"),
    ("FLP", "flaps", "flaps"),
    ("TA", "propeller.thrust_angles", "propulsion.propeller.thrust_angles"),
    ("NF", "propeller.normal_force", "propulsion.propeller.normal_force"),
    ("PF", "propeller.pfactor_moment", "propulsion.propeller.pfactor_moment"),
    ("HH", "propeller.hover_h_force", "propulsion.propeller.hover_h_force"),
    ("SD", "propeller.stopped_drag", "propulsion.propeller.stopped_drag"),
    ("SS", "slipstream.wash_factor", "propulsion.propeller.slipstream.wash_factor"),
    ("WS", "slipstream.wing_stations", "propulsion.propeller.slipstream.wing_stations"),
    ("SH", "engine.shaft", "propulsion.engine.shaft"),
    ("GI", "engine.glow_installation", "propulsion.engine.glow_installation"),
    ("FC", "propulsion.fuel_consumption", "propulsion.fuel_consumption"),
    ("FUEL", "finite fuel and tank inputs", finite_fuel),
    ("SPIN", "load-responsive shaft inputs", loaded_shaft),
    ("RT", "controls.rates.normal", "controls.rates.normal"),
    ("CGR", "balance.cg_range", "balance.cg_range"),
]


class LedgerError(Exception):
    """Unreadable aircraft file or profile; the message names the file."""


# Recorded, never required: the installed-engine routes, and the BG-14 post-stall terms, tried on one airplane so far.
DESCRIPTIVE = ("SH", "GI", "FC", "PST")
# applies_to vocabulary, derived from the aircraft file itself.
APPLIES = {
    "all": lambda data: True,
    "propeller": lambda data: node(data, "propulsion.kind") in ("electric_prop", "glow_prop"),
    "combustion": lambda data: node(data, "propulsion.kind") in ("glow_prop", "turbine"),
    "conventional_tail": lambda data: node(data, "capabilities.airframe_layout") != "tailless",
}
TIER0 = {"IND": "all", "STALL": "all", "FIN": "all", "FUEL": "combustion", "SPIN": "propeller",
         "GE": "all", "DW": "conventional_tail", "BCY": "all", "XF": "all", "WBL": "all", "RT": "all",
         "TA": "propeller", "NF": "propeller", "PF": "propeller", "SS": "propeller"}
TIER1 = {"POL": "all", "PRG": "all", "SEP": "all", "CAM": "conventional_tail", "CMA": "all", "TW": "all",
         "FLP": "all", "HH": "propeller", "SD": "propeller", "WS": "propeller", "BCN": "all", "CGR": "all"}
REVIEWED = ("waived", "not_applicable")
GAP_REASON = "Pending adoption or review"


def load_fleet(data_dir=None):
    """Every airplane as (name, data). Floatplanes keep their folder in the name: floatplanes/heron_110_g30."""
    if data_dir is None:
        return load_fleet(DATA) + [("floatplanes/" + stem, data) for stem, data in load_fleet(FLOATPLANES)]
    fleet = []
    root = Path(data_dir)
    for path in sorted(root.rglob("*.json")):
        relative = path.relative_to(root)
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as err:
            raise LedgerError(f"{relative}: cannot read aircraft file ({err})") from err
        if not isinstance(data, dict):
            raise LedgerError(f"{relative}: top level is not an object")
        # The trainer visual stores its Blender verification receipt beside the aircraft.
        if (relative.as_posix() == "glider/model-geometry.json" and "format" not in data
                and {"source_sha256", "sha256", "blender", "triangles"} <= data.keys()):
            continue
        if data.get("vehicle") == "rotorcraft":
            continue
        if data.get("format") != "openrc-aircraft v2" or "aero" not in data or "reference" not in data:
            raise LedgerError(f"{relative}: expected an openrc-aircraft v2 airplane")
        kind = node(data, "propulsion.kind")
        if kind == "absent":
            if (data["propulsion"] != {"kind": "absent"}
                    or node(data, "capabilities.propulsion_layout") != "none"
                    or node(data, "capabilities.energy") != "receiver_ideal"):
                raise LedgerError(f"{relative}: inconsistent unpowered installation")
        elif kind not in ("glow_prop", "electric_prop", "turbine"):
            raise LedgerError(f"{relative}: missing or unsupported propulsion kind")
        fleet.append((relative.with_suffix("").as_posix(), data))
    if not fleet:
        raise LedgerError(f"{root}: no airplanes found")
    return fleet


def static_point(data):
    """Static rpm, thrust and diameter from the authored tables, where they govern.

    A glow installation flies on its own blade model and a finite pack has no fixed
    bus, so neither has a table-defined static point: thrust and rpm stay None.
    """
    if node(data, "propulsion.kind") == "absent":
        return None, None, None
    prop = node(data, "propulsion.propeller")
    if prop and node(data, "propulsion.engine.glow_installation") is not None:
        return None, None, val(prop, "diameter")
    if not prop:
        table = val(data, "propulsion.engine.static_thrust")
        thrust = table[-1][1] * val(data, "propulsion.engine.installed_factor")
        return None, thrust, None
    diameter = val(prop, "diameter")
    ct0 = val(prop, "ct_table")[0][1]
    cp0 = val(prop, "cp_table")[0][1]
    rpm = val(data, "propulsion.engine.max_rpm_static")
    if rpm is None:  # BLDC torque balance on a fixed bus
        kv = val(data, "propulsion.motor.kv_rpm_per_volt")
        volts = val(data, "propulsion.battery.voltage_v")
        if volts is None:
            return None, None, diameter
        ohm = val(data, "propulsion.motor.resistance_ohm")
        i0 = val(data, "propulsion.motor.no_load_current_a")
        kt = 60.0 / (2.0 * math.pi * kv)
        low, high = 10.0, kv * volts
        for _ in range(80):
            mid = 0.5 * (low + high)
            load = cp0 * RHO * (mid / 60.0) ** 2 * diameter ** 5 / (2.0 * math.pi)
            if kt * ((volts - mid / kv) / ohm - i0) > load:
                low = mid
            else:
                high = mid
        rpm = low
    thrust = ct0 * RHO * (rpm / 60.0) ** 2 * diameter ** 4
    return rpm, thrust, diameter


def numbers(data, stem="aircraft"):
    try:
        return _numbers(data)
    except (KeyError, IndexError, TypeError, ValueError, ZeroDivisionError) as err:
        raise LedgerError(f"{stem}.json: missing or malformed key for the fleet numbers "
                          f"({type(err).__name__}: {err})") from err


def _numbers(data):
    inventory = data["inventory"]
    items = inventory if isinstance(inventory, list) else inventory.get("items", [])
    mass = sum(val(item, "mass") or 0.0 for item in items)
    area = val(data, "reference.wing_area")
    span = val(data, "reference.wing_span")
    chord = val(data, "reference.mean_chord")
    arp = val(data, "reference.aero_reference_point")
    cg = val(data, "balance.plan_cg")
    coeff = lambda key: val(data, "aero.coefficients." + key)
    cl_max = val(data, "aero.envelope.CL_max")
    stall = math.sqrt(2.0 * mass * G / (RHO * area * cl_max))
    neutral = arp[0] - coeff("Cma") / coeff("CLa") * chord
    rpm, thrust, diameter = static_point(data)
    wake = None
    if diameter and thrust is not None:
        induced = math.sqrt(thrust / (2.0 * RHO * math.pi * diameter ** 2 / 4.0))
        wake = (2.0 * induced / stall) ** 2
    surfaces = data["aero"]["surfaces"]
    fin = surfaces["vertical"]
    fin_cy = -val(fin, "lift_slope") * val(fin, "area") / area
    fin_cl = fin_cy * (val(fin, "position")[2] - arp[2]) / span
    local_cy = fin_cy + (val(surfaces, "body_cy_beta") or 0.0)
    local_cl = fin_cl + (val(surfaces, "wing_body_cl_beta") or 0.0)
    return {
        "mass_kg": mass,
        "loading_kg_m2": mass / area,
        "aspect_ratio": span * span / area,
        "stall_mps": stall,
        "margin_pct_chord": 100.0 * (neutral - cg[0]) / chord,
        "static_thrust_n": thrust,
        "thrust_to_weight": None if thrust is None else thrust / (mass * G),
        "static_rpm": rpm,
        "wake_q_ratio": wake,
        "cy_beta_local_over_oracle": local_cy / coeff("CYb"),
        "cl_beta_local_over_oracle": local_cl / coeff("Clb"),
        "evidence": evidence(data),
    }


def evidence(data, counts=None):
    counts = {} if counts is None else counts
    if isinstance(data, dict):
        if {"value", "unit", "kind", "source"} <= set(data):
            counts[data["kind"]] = counts.get(data["kind"], 0) + 1
            return counts
        for child in data.values():
            evidence(child, counts)
    elif isinstance(data, list):
        for child in data:
            evidence(child, counts)
    return counts


def fmt(value, digits=3):
    return "–" if value is None else f"{value:.{digits}g}"


def present_codes(data):
    def enabled(code, source):
        if callable(source):
            return source(data)
        value = val(data, source)
        # An authored zero axis is valid. A zero force slope, area or gain
        # disables a term, even when the loader permits it as an option.
        if code in ("IND", "STALL", "FIN", "GE", "DW", "XF"):
            return type(value) in (int, float) and value > 0
        if code in ("BCY", "WBL"):
            return type(value) in (int, float) and value != 0
        if code in ("NF", "PF"):
            return isinstance(value, list) and any(
                isinstance(row, list) and len(row) == 2 and row[1] != 0 for row in value)
        if code == "SS":
            return isinstance(value, list) and any(value)
        return bool(value) if code in TIER0 else value is not None

    return sorted(code for code, _, source in MECHANISMS if enabled(code, source))


def default_mechanisms():
    out = {}
    for code, _, _ in MECHANISMS:
        if code in DESCRIPTIVE:
            continue
        if code in TIER0:
            out[code] = {"tier": 0, "applies_to": TIER0[code]}
        else:
            out[code] = {"tier": 1, "applies_to": TIER1[code]}
    return out


def read_profile(path):
    try:
        profile = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as err:
        raise LedgerError(f"{path}: cannot read profile ({err})") from err
    if not isinstance(profile, dict) or profile.get("format") != PROFILE_FORMAT:
        raise LedgerError(f"{path}: not an {PROFILE_FORMAT} file")
    for key, kind in (("mechanisms", dict), ("aircraft", dict), ("descriptive", list)):
        if not isinstance(profile.get(key), kind):
            raise LedgerError(f"{path}: '{key}' missing or malformed")
    for stem, entry in profile["aircraft"].items():
        if (not isinstance(entry, dict) or not isinstance(entry.get("waivers"), dict)
                or not isinstance(entry.get("waiver_scope", {}), dict)
                or not isinstance(entry.get("present"), list)
                or not all(isinstance(code, str) for code in entry["present"])):
            raise LedgerError(f"{path}: malformed profile entry for {stem}")
    return profile


def required_absent(data, present, mechanisms):
    """Tier-0 mechanisms that apply to this airplane and are absent from its file."""
    return [code for code, spec in mechanisms.items()
            if spec["tier"] == 0 and code not in present and APPLIES[spec["applies_to"]](data)]


def waiver_scope(data, waivers):
    """A changed installation needs a new decision, even at the same path."""
    keys = [
        "id", "capabilities.airframe_layout", "capabilities.propulsion_layout",
        "capabilities.energy", "propulsion.id", "propulsion.kind"]
    if {"SS", "NF", "PF"}.intersection(waivers):
        keys.extend(("propulsion.propeller.thrust_line_offset", "propulsion.propeller.diameter",
                     "propulsion.propeller.thrust_angles"))
    if "SS" in waivers and node(data, "capabilities.airframe_layout") == "tailless":
        keys.extend(("reference.wing_span", "reference.root_chord", "reference.tip_chord",
                     "reference.aero_reference_point", "balance.plan_cg",
                     "aero.surfaces.tailless.station_x", "aero.surfaces.tailless.elevon_coverage"))
    return {key: val(data, key) for key in keys}


def build_profile(fleet, old=None):
    """Preserve decisions only for the same installation and missing mechanism."""
    mechanisms = default_mechanisms()
    aircraft = {}
    for stem, data in fleet:
        present = present_codes(data)
        previous = (old or {}).get("aircraft", {}).get(stem, {})
        old_scope = previous.get("waiver_scope", {})
        waivers = {}
        for code in required_absent(data, present, mechanisms):
            scope = waiver_scope(data, [code])
            decision = previous.get("waivers", {}).get(code)
            if decision and all(key in old_scope and old_scope[key] == value for key, value in scope.items()):
                waivers[code] = decision
            else:
                waivers[code] = {"status": "gap", "reason": GAP_REASON}
        aircraft[stem] = {"present": present, "waivers": waivers}
        if waivers:
            aircraft[stem]["waiver_scope"] = waiver_scope(data, waivers)
    return {"format": PROFILE_FORMAT, "mechanisms": mechanisms, "descriptive": list(DESCRIPTIVE),
            "aircraft": aircraft}


def check_fleet(fleet, profile):
    """Returns (findings, counts). Each finding is one line for the developer."""
    findings = []
    # A profile refresh cannot change which mechanisms are required.
    mechanisms = default_mechanisms()
    for code in sorted(set(mechanisms) | set(profile["mechanisms"])):
        if code not in mechanisms or profile["mechanisms"].get(code) != mechanisms[code]:
            findings.append(f"profile tier or applicability differs from ledger for {code}")
    if profile["descriptive"] != list(DESCRIPTIVE):
        findings.append("profile descriptive codes differ from ledger")
    files = dict(fleet)
    for stem in sorted(set(files) - set(profile["aircraft"])):
        findings.append(f"{stem}: new aircraft file not in the profile; update the profile in the same change "
                        f"(--write-profile, then review its gaps)")
    for stem in sorted(set(profile["aircraft"]) - set(files)):
        findings.append(f"{stem}: profile lists an aircraft file that no longer exists; update the profile "
                        f"in the same change")
    counts = {"aircraft": 0, "gap": 0, "waived": 0, "not_applicable": 0}
    for stem, data in fleet:
        entry = profile["aircraft"].get(stem)
        if entry is None:
            continue
        counts["aircraft"] += 1
        present = present_codes(data)
        listed = entry.get("present", [])
        added = sorted(set(present) - set(listed))
        removed = sorted(set(listed) - set(present))
        if added or removed:
            findings.append(f"{stem}: mechanisms changed (added: {', '.join(added) or '-'}; "
                            f"removed: {', '.join(removed) or '-'}); update the profile in the same change")
        waivers = entry.get("waivers", {})
        if waivers and entry.get("waiver_scope") != waiver_scope(data, waivers):
            findings.append(f"{stem}: installation changed; review the waiver scope")
        needed = required_absent(data, present, mechanisms)
        for code in needed:
            waiver = waivers.get(code)
            status = waiver.get("status") if isinstance(waiver, dict) else None
            reason = waiver.get("reason") if isinstance(waiver, dict) else None
            if status == "gap":
                counts["gap"] += 1
                findings.append(f"{stem}: open tier-0 gap {code}: {reason or GAP_REASON}")
            elif (status not in REVIEWED or not isinstance(reason, str)
                  or not reason.strip() or reason.strip() == GAP_REASON):
                findings.append(f"{stem}: tier-0 mechanism {code} ({mechanisms[code]['applies_to']}) is absent "
                                "without a valid waiver (waived/not_applicable plus a reason)")
            else:
                counts[status] += 1
        for code in sorted(set(waivers) - set(needed)):
            findings.append(f"{stem}: waiver for {code} is stale (mechanism present or not required); "
                            f"drop it in the same change")
    return findings, counts


def run_check(args, fleet):
    profile = read_profile(args.check)
    findings, counts = check_fleet(fleet, profile)
    for line in findings:
        print("FAIL " + line)
    gaps = counts["gap"]
    print(f"fleet check: {counts['aircraft']} aircraft, {gaps} open gap{'s' if gaps != 1 else ''}, "
          f"{counts['waived']} waived, {counts['not_applicable']} not applicable"
          + (f", {len(findings)} finding(s)" if findings else ", clean"))
    return 1 if findings and not args.report_only else 0


def run_write_profile(args, fleet):
    path = Path(args.write_profile)
    # Waivers and their reasons come from the target when it exists, else from the committed profile,
    # so a trial write to a scratch path shows the same result as writing in place.
    source = path if path.exists() else PROFILE
    old = read_profile(source) if source.exists() else None
    profile = build_profile(fleet, old)
    path.write_text(json.dumps(profile, indent=1) + "\n", encoding="utf-8")
    gaps = sum(1 for e in profile["aircraft"].values() for w in e["waivers"].values() if w["status"] == "gap")
    print(f"wrote {path}: {len(profile['aircraft'])} aircraft, {gaps} gap{'s' if gaps != 1 else ''}")
    return 0


def print_tables(args, fleet):
    report = {}
    print("| Aircraft file | " + " | ".join(code for code, _, _ in MECHANISMS) + " |")
    print("| --- |" + " :-: |" * len(MECHANISMS))
    for stem, data in fleet:
        codes = present_codes(data)
        present = [code in codes for code, _, _ in MECHANISMS]
        report[stem] = {"mechanisms": {code: flag for (code, _, _), flag in zip(MECHANISMS, present)}}
        print(f"| `{stem}` | " + " | ".join("●" if flag else "·" for flag in present) + " |")
    print()
    print("Legend: " + "; ".join(f"{code} = `{legend}`" for code, legend, _ in MECHANISMS) + ".")
    print()
    print("| Aircraft file | Mass kg | kg/m² | AR | Stall m/s | Margin % c | Static T N | T/W | Static rpm "
          "| Wake q / stall q | CYβ local/oracle | Clβ local/oracle | Evidence kinds |")
    print("| --- |" + " ---: |" * 11 + " --- |")
    for stem, data in fleet:
        n = numbers(data, stem)
        report[stem]["numbers"] = n
        kinds = ", ".join(f"{kind} {count}" for kind, count in sorted(n["evidence"].items()))
        print(f"| `{stem}` | {fmt(n['mass_kg'])} | {fmt(n['loading_kg_m2'])} | {fmt(n['aspect_ratio'])} "
              f"| {fmt(n['stall_mps'])} | {fmt(n['margin_pct_chord'])} | {fmt(n['static_thrust_n'])} "
              f"| {fmt(n['thrust_to_weight'])} | {fmt(n['static_rpm'], 5)} | {fmt(n['wake_q_ratio'])} "
              f"| {fmt(n['cy_beta_local_over_oracle'], 2)} | {fmt(n['cl_beta_local_over_oracle'], 2)} | {kinds} |")
    if args.json:
        args.json.write_text(json.dumps(report, indent=1, sort_keys=True) + "\n")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--json", type=Path, help="also write the tables as JSON")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", nargs="?", const=PROFILE, type=Path, metavar="PROFILE",
                      help="compare the files with the committed profile (default fleet_profile.json)")
    parser.add_argument("--report-only", action="store_true", help="with --check: print findings, exit 0")
    mode.add_argument("--write-profile", type=Path, metavar="PATH",
                      help="refresh PATH, retaining applicable waivers and marking new gaps for review")
    parser.add_argument("--data", type=Path, help="read one folder (default app/data/aircraft and app/data/floatplanes)")
    args = parser.parse_args(argv)
    if args.report_only and not args.check:
        parser.error("--report-only requires --check")
    try:
        fleet = load_fleet(args.data)
        if args.write_profile:
            return run_write_profile(args, fleet)
        if args.check:
            return run_check(args, fleet)
        print_tables(args, fleet)
    except LedgerError as err:
        print(f"error: {err}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
