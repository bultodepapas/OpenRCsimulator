#!/usr/bin/env python3
"""Generate Big Gasser's unpriced inventory and provisional game allowances.

Review the installation, inspection scopes and allowances before rebinding the
exact physical source bytes. No allowance is a price observation or a damage law.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AIRCRAFT_ID = "big-gasser-123"
SOURCE = ROOT / "app/data/aircraft/big_gasser_123.json"
COSTING = ROOT / "research/crash-economics/aircraft-costing.json"
PROFILES = ROOT / "research/crash-economics/cost-profiles.json"

# One physical inventory row per group. These USD-cent amounts are invented
# game allowances, not prices, claims about actual equipment or purchase offers.
# The propeller/spinner share one physical row but have separate game children.
ALLOWANCES = {
    "engine": 175000, "muffler_left": 22000, "muffler_right": 22000,
    "ignition": 26000, "propeller_blade": 18000, "spinner": 7000,
    "cowl": 22000, "wing_left": 50000, "wing_right": 50000,
    "fuselage": 95000, "horizontal_tail": 14000, "vertical_tail": 11000,
    "gear_left": 7500, "gear_right": 7500, "tailwheel": 6000,
    "aileron_inner_left": 13500, "aileron_inner_right": 13500,
    "aileron_outer_left": 13500, "aileron_outer_right": 13500,
    "elevator_left": 13500, "elevator_right": 13500, "rudder": 15000,
    "throttle": 5000, "pack_left": 8500, "pack_right": 8500,
    "fuel_tank": 7500, "canopy": 9000, "radio": 22000, "fuel_flight": 1000,
}
PARENTS = {key: key for key in ALLOWANCES}
PARENTS.update({"propeller_blade": "propeller", "spinner": "propeller"})
EXPECTED_NAMES = {
    "engine": "123 cc opposed twin", "ignition": "Ignition",
    "propeller": "28x10 two-blade and spinner", "cowl": "Mount and cowl",
    "muffler_left": "left muffler", "muffler_right": "right muffler",
    "wing_left": "left wing, tube and aileron", "wing_right": "right wing, tube and aileron",
    "gear_left": "left main gear and wheel", "gear_right": "right main gear and wheel",
    "aileron_inner_left": "left inner aileron servo", "aileron_inner_right": "right inner aileron servo",
    "aileron_outer_left": "left outer aileron servo", "aileron_outer_right": "right outer aileron servo",
    "elevator_left": "left elevator servo", "elevator_right": "right elevator servo",
    "pack_left": "left avionics battery", "pack_right": "right avionics battery",
    "fuselage": "Fuselage structure", "horizontal_tail": "Stabilizer and elevator",
    "vertical_tail": "Fin and rudder", "tailwheel": "Tailwheel assembly",
    "rudder": "Rudder servo", "throttle": "Throttle servo",
    "fuel_tank": "Tank, plumbing and mounts", "canopy": "Pilot and canopy",
    "radio": "Receiver, switches, wiring and linkages", "fuel_flight": "40:1 premix, full",
}

# These are explicit game inspection scopes, not claims that contact caused
# damage. The legacy record has only the combined physical propeller group;
# the separate game scope selects the spinner at the hub and blades at the disk.
CONTACTS = {
    "probe_wing_left_tip": ["wing_left", "aileron_inner_left", "aileron_outer_left"],
    "probe_wing_right_tip": ["wing_right", "aileron_inner_right", "aileron_outer_right"],
    "probe_spinner_tip": ["spinner", "engine", "cowl", "fuselage"],
    "probe_tail_rudder_edge": ["vertical_tail", "rudder", "fuselage"],
    "probe_stabilizer_left_tip": ["horizontal_tail", "elevator_left"],
    "probe_stabilizer_right_tip": ["horizontal_tail", "elevator_right"],
    "probe_fin_top": ["vertical_tail", "rudder"],
    "probe_propeller_bottom": ["propeller_blade"],
    "probe_propeller_left": ["propeller_blade"],
    "probe_propeller_right": ["propeller_blade"],
    "probe_belly_cowl": ["cowl", "engine", "fuselage"],
    "probe_belly_wing": ["wing_left", "wing_right", "fuselage"],
    "probe_belly_cabin": ["fuselage", "canopy", "radio", "pack_left", "pack_right"],
    "probe_belly_rear": ["fuselage"],
    "probe_belly_tail": ["fuselage", "tailwheel"],
    "contact_main_left": ["gear_left", "fuselage"],
    "contact_main_right": ["gear_right", "fuselage"],
    "contact_tail": ["tailwheel", "fuselage"],
    "propeller/propulsion_main": ["propeller_blade"],
}
INSPECTIONS = ["engine", "spinner", "cowl", "fuselage"]


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def reviewed_source() -> tuple[dict, bytes]:
    raw = SOURCE.read_bytes()
    source = json.loads(raw)
    if source.get("id") != AIRCRAFT_ID or source.get("format") != "openrc-aircraft v2":
        raise ValueError("unexpected physical source identity")
    inventory = source.get("inventory", [])
    if (set(EXPECTED_NAMES) != set(PARENTS.values()) or len(inventory) != len(EXPECTED_NAMES)
            or {row.get("id"): row.get("name") for row in inventory} != EXPECTED_NAMES):
        raise ValueError("inventory identity changed; review the economic groups")
    contacts = list(source.get("crash_hull_ids", []))
    contacts.extend(row["id"] for row in source["landing_gear"]["contacts"])
    contacts.append("propeller/" + source["propulsion"]["id"])
    if len(contacts) != len(set(contacts)) or set(contacts) != set(CONTACTS):
        raise ValueError("contact IDs changed; review every inspection scope")
    capabilities = source["capabilities"]
    if (capabilities.get("gear") != "fixed_taildragger"
            or capabilities.get("propulsion_layout") != "single_tractor"
            or capabilities.get("energy") != "finite_liquid_fuel"
            or source["propulsion"].get("kind") != "glow_prop"):
        raise ValueError("propulsion, energy or gear changed; review the installation")
    tanks = source.get("fuel_system", {}).get("tanks", [])
    fuel = next(row for row in inventory if row["id"] == "fuel_flight")
    propeller = source["propulsion"]["propeller"]
    if (abs(source["reference"]["wing_span"]["value"] - 2.6416) > 1e-8
            or abs(sum(row["mass"]["value"] for row in inventory) - 12.973068292682926) > 1e-7
            or propeller.get("name") != "28x10 carbon two-blade (estimated)"
            or abs(propeller["diameter"]["value"] - 0.7112) > 1e-8
            or len(tanks) != 1 or tanks[0].get("fuel") != "gasoline_premix_40_1"
            or tanks[0].get("liquid_inventory_id") != "fuel_flight"
            or tanks[0].get("shell_inventory_id") != "fuel_tank"
            or tanks[0]["capacity"]["value"] != 0.9
            or tanks[0]["capacity"]["unit"] != "l" or fuel.get("energy_source") != "gasoline"):
        raise ValueError("size, fuel or propeller identity changed; review the installation")
    return source, raw


def costing_entry(source: dict, raw: bytes) -> dict:
    lines = [{"id": item["id"], "quantity": 1, "physical_inventory_ids": [item["id"]],
              "evidence_kind": "estimated", "notes": "Unpriced installed group: " + item["name"] +
              ". No matched current replacement offer is asserted."} for item in source["inventory"]]
    lines.append({"id": "final_assembly_and_commissioning", "quantity": 1,
                  "physical_inventory_ids": [], "evidence_kind": "estimated",
                  "notes": "Unpriced assembly and commissioning labor; not onboard salvage."})
    legacy_contacts = {probe: list(dict.fromkeys(PARENTS[item] for item in ids))
                       for probe, ids in CONTACTS.items()}
    return {
        "aircraft_id": AIRCRAFT_ID, "status": "independent_partial_inventory_costing",
        "price_observations": [], "replacement_total_minor": None,
        "missing": ["No matched replacement offers or complete assembly cost have been reviewed; every component remains unpriced.",
                    "The estimated hardware, installation and fit require physical verification."],
        "notes": "Independent unpriced gasoline inventory. Contact identifies inspection scope, not confirmed damage. The combined propeller/spinner is not an automatic propeller-only replacement.",
        "dossier": {"expected_source_sha256": sha(raw), "lines": lines,
                    "contact_components": legacy_contacts, "propeller_component_id": "",
                    "propeller_inspection_ids": ["engine", "propeller", "cowl", "fuselage"]},
    }


def response(channel: str, components: list[str]) -> dict:
    gear = channel == "compression_ratio"
    return {"kind": "channel_bands", "channel": channel,
            "clear_below": 0.8 if gear else 0.003,
            "replace_at": 1.0 if gear else 0.025,
            "terminal_replace": True, "middle_action": "repair",
            "service_minor_by_component": {
                item: min(700 if gear else 1200, max(100, ALLOWANCES[item] // 3))
                for item in components}}


def profile(raw: bytes) -> dict:
    components = [{"id": ident, "quantity": 1, "unit_minor": amount,
                   "low_unit_minor": amount, "high_unit_minor": amount,
                   "physical_inventory_ids": [PARENTS[ident]], "price_basis": "estimated",
                   "offer_id": None,
                   "notes": "Authored game allowance, 2026-12-16, for " + ident +
                   "; no matched offer, installation fit or real replacement price is established."}
                  for ident, amount in ALLOWANCES.items()]
    zones = []
    for probe, ids in CONTACTS.items():
        kind = "propeller" if probe.startswith("propeller/") else ("gear" if probe.startswith("contact_") else "hull")
        channel = "compression_ratio" if kind == "gear" else "depth_m"
        zones.append({"source": kind, "probe_id": probe, "component_ids": ids,
                      "response": response(channel, ids),
                      "component_responses": {item: response(channel, [item]) for item in ids} if len(ids) > 1 else {}})
    followups = [{"component_id": ident, "kind": "powered_envelope_bands",
                  "clear_speed_mps": 12.0, "clear_rpm": 6000.0,
                  "replace_speed_mps": 45.0, "replace_rpm": 10000.0,
                  "middle_action": "repair", "service_minor": min(1200, ALLOWANCES[ident] // 3)}
                 for ident in INSPECTIONS]
    return {
        "components": components, "zones": zones, "propeller_component_id": "propeller_blade",
        "propeller_inspection_ids": INSPECTIONS,
        "assumptions": [
            "The propeller and spinner share one physical inventory row. The two financial children are distinct purchase assumptions, not independent simulated parts.",
            "Amounts, contact targets and thresholds are provisional game assumptions, not observations or real damage predictions.",
            "The fuel allowance assumes the reference fill rather than an incident's remaining fuel. Service cash excludes labor and does not certify serviceability.",
        ],
        "shared_parent_children": {"propeller": ["propeller_blade", "spinner"]},
        "source_hashes": [sha(raw)], "construction_class": "wood",
        "propeller_followups": followups, "packages": [],
        "labor_policy": {"format": "openrc-game-labor-policy v1", "currency": "USD",
                         "paid_rate_minor_per_hour": 4500,
                         "minutes_by_component": {ident: 20 if ident in ("wing_left", "wing_right", "fuselage") else 10 for ident in ALLOWANCES},
                         "shared_setup_minutes": 5, "basis": "authored_game_policy",
                         "evidence": "Authored game scenario, 2026-12-16: $45/hour, ten or twenty minutes per affected group and one shared five-minute setup; not a repair quote or measured duration."},
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    source, raw = reviewed_source()
    costing = json.loads(COSTING.read_text(encoding="utf-8"))
    profiles = json.loads(PROFILES.read_text(encoding="utf-8"))
    matches = [i for i, row in enumerate(costing["fleet"]) if row["aircraft_id"] == AIRCRAFT_ID]
    if len(matches) > 1:
        raise ValueError("duplicate Big Gasser costing entries")
    candidate, game = costing_entry(source, raw), profile(raw)
    if args.check:
        if not matches or costing["fleet"][matches[0]] != candidate or profiles["aircraft"].get(AIRCRAFT_ID) != game:
            raise SystemExit("stale Big Gasser costing entry or game profile")
        print("Big Gasser costing and game allowances current")
        return
    if matches:
        costing["fleet"][matches[0]] = candidate
    else:
        costing["fleet"].append(candidate)
    profiles["aircraft"][AIRCRAFT_ID] = game
    for path, document in ((COSTING, costing), (PROFILES, profiles)):
        path.write_text(json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("Big Gasser costing and game allowances generated")


if __name__ == "__main__":
    main()
