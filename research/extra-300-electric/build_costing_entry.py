#!/usr/bin/env python3
"""Generate the Extra's unpriced inventory and separately labeled game allowances.

Review the physical build, contact mapping and assumptions before regenerating: both
output records pin the current physical source bytes, including the finite pack.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AIRCRAFT_ID = "extra-300-electric"
SOURCE = ROOT / "app/data/aircraft/extra_300_electric.json"
PACK = ROOT / "app/data/aircraft/battery/extra_300_electric_pack.json"
COSTING = ROOT / "research/crash-economics/aircraft-costing.json"
PROFILES = ROOT / "research/crash-economics/cost-profiles.json"

# Whole groups, except five grouped servos allocated as 2 aileron and 3 other.
# Minor-unit amounts are invented game allowances, not retail observations.
ALLOWANCES = {
    "item_wing_main": 7500, "item_fuselage_main": 7500,
    "item_horizontal_tail": 1800, "item_vertical_tail": 1500,
    "item_motor_main": 3500, "item_propeller_main": 600,
    "item_spinner_main": 700, "item_esc_main": 2500,
    "item_receiver_main": 2500, "servo_aileron": 800,
    "servo_tail_aux": 1000, "control_equipment": 800, "item_gear_main": 2000,
    "item_gear_tail": 800, "item_battery_main": 3000,
}
PARENTS = {key: key for key in ALLOWANCES}
PARENTS.update({"servo_aileron": "item_servos_main", "servo_tail_aux": "item_servos_main",
                "control_equipment": "item_servos_main"})
QUANTITIES = {"servo_aileron": 2, "servo_tail_aux": 3}

# Inspection scope is a game authoring judgment, not evidence of damage.
CONTACTS = {
    "probe_wing_left_tip": ["item_wing_main"],
    "probe_wing_right_tip": ["item_wing_main"],
    "probe_spinner_tip": ["item_spinner_main", "item_motor_main", "item_fuselage_main"],
    "probe_tail_rudder_edge": ["item_vertical_tail", "item_fuselage_main"],
    "probe_stabilizer_left_tip": ["item_horizontal_tail"],
    "probe_stabilizer_right_tip": ["item_horizontal_tail"],
    "probe_fin_top": ["item_vertical_tail"],
    "probe_propeller_bottom": ["item_propeller_main"],
    "probe_belly_cowl": ["item_fuselage_main"],
    "probe_belly_wing": ["item_fuselage_main"],
    "probe_belly_cabin": ["item_fuselage_main"],
    "probe_belly_rear": ["item_fuselage_main"],
    "probe_belly_tail": ["item_fuselage_main"],
    "contact_main_left": ["item_gear_main", "item_fuselage_main"],
    "contact_main_right": ["item_gear_main", "item_fuselage_main"],
    "contact_tail": ["item_gear_tail", "item_fuselage_main"],
    "propeller/propulsion_main": ["item_propeller_main"],
}
INSPECTIONS = ["item_motor_main", "item_spinner_main", "item_fuselage_main"]


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def reviewed_sources() -> tuple[dict, bytes, bytes]:
    raw, pack_raw = SOURCE.read_bytes(), PACK.read_bytes()
    source, pack = json.loads(raw), json.loads(pack_raw)
    for candidate in (source, pack):
        if candidate.get("id") != AIRCRAFT_ID or candidate.get("format") != "openrc-aircraft v2":
            raise ValueError("unexpected physical source identity")
        if {row["id"] for row in candidate["inventory"]} != set(PARENTS.values()):
            raise ValueError("inventory changed; review the economic groups")
        contacts = set(candidate["crash_hull_ids"])
        contacts.update(row["id"] for row in candidate["landing_gear"]["contacts"])
        contacts.add("propeller/" + candidate["propulsion"]["id"])
        if contacts != set(CONTACTS):
            raise ValueError("contact IDs changed; review every inspection scope")
    if any(source[key] != pack[key] for key in ("inventory", "landing_gear", "crash_hull", "crash_hull_ids")):
        raise ValueError("pack and ideal inventory/geometry differ; review each installation")
    for key in ("id", "kind", "propeller"):
        if source["propulsion"].get(key) != pack["propulsion"].get(key):
            raise ValueError("pack and ideal propulsion identity differ")
    return source, raw, pack_raw


def costing_entry(source: dict, raw: bytes) -> dict:
    lines = []
    for item in source["inventory"]:
        detail = " Five grouped servos: two aileron and three elevator/rudder/auxiliary, plus control equipment." if item["id"] == "item_servos_main" else ""
        lines.append({"id": item["id"], "quantity": 1,
                      "physical_inventory_ids": [item["id"]], "evidence_kind": "estimated",
                      "notes": "Unpriced installed component group: " + item["name"] +
                      "." + detail + " No matched current USD replacement offer is asserted."})
    lines.append({"id": "final_assembly_and_commissioning", "quantity": 1,
                  "physical_inventory_ids": [], "evidence_kind": "estimated",
                  "notes": "Unpriced assembly and commissioning labor; not an onboard salvage item."})
    return {
        "aircraft_id": AIRCRAFT_ID, "status": "independent_partial_inventory_costing",
        "price_observations": [], "replacement_total_minor": None,
        "missing": ["No matched USD replacement offers or complete assembly cost have been reviewed; every component remains unpriced.",
                    "The estimated hardware, installation and fit require physical verification."],
        "notes": "Independent unpriced electric inventory. Contact maps identify inspection scope, not confirmed damage or replacement.",
        "dossier": {"expected_source_sha256": sha(raw), "lines": lines,
                    "contact_components": CONTACTS, "propeller_component_id": "item_propeller_main",
                    "propeller_inspection_ids": INSPECTIONS},
    }


def response(channel: str, components: list[str]) -> dict:
    gear = channel == "compression_ratio"
    return {"kind": "channel_bands", "channel": channel,
            "clear_below": 0.8 if gear else 0.003,
            "replace_at": 1.0 if gear else 0.025,
            "terminal_replace": True, "middle_action": "repair",
            "service_minor_by_component": {
                component: min(700 if gear else 1200, max(100, ALLOWANCES[component] // 3))
                for component in components}}


def profile(source: dict, raw: bytes, pack_raw: bytes) -> dict:
    components = []
    for ident, amount in ALLOWANCES.items():
        quantity = QUANTITIES.get(ident, 1)
        components.append({"id": ident, "quantity": quantity, "unit_minor": amount,
                           "low_unit_minor": amount, "high_unit_minor": amount,
                           "physical_inventory_ids": [PARENTS[ident]], "price_basis": "estimated",
                           "offer_id": None,
                           "notes": "Authored game allowance, 2026-11-30, per " + ident +
                           "; no matched offer, installed product identity, fit or real replacement price is established."})
    zones = []
    for contact, ids in CONTACTS.items():
        kind = "propeller" if contact.startswith("propeller/") else ("gear" if contact.startswith("contact_") else "hull")
        channel = "compression_ratio" if kind == "gear" else "depth_m"
        rules = {ident: response(channel, [ident]) for ident in ids}
        zones.append({"source": kind, "probe_id": contact, "component_ids": ids,
                      "response": response(channel, ids),
                      "component_responses": rules if len(ids) > 1 else {}})
    followups = [{"component_id": ident, "kind": "powered_envelope_bands", "clear_speed_mps": 12.0,
                  "clear_rpm": 6000.0, "replace_speed_mps": 45.0, "replace_rpm": 20000.0,
                  "middle_action": "repair", "service_minor": min(1200, ALLOWANCES[ident] // 3)}
                 for ident in INSPECTIONS]
    return {
        "components": components, "zones": zones, "propeller_component_id": "item_propeller_main",
        "propeller_inspection_ids": INSPECTIONS,
        "assumptions": [
            "The physical source groups five servos and control equipment: two aileron and three elevator, rudder and auxiliary. Financial groups do not create independent physical state.",
            "All amounts, contact targets and thresholds are provisional game assumptions, not observations or real damage predictions.",
            "Service cash excludes labor and does not certify a part serviceable. DIY excludes owner time and assembly.",
        ],
        "shared_parent_children": {"item_servos_main": ["servo_aileron", "servo_tail_aux", "control_equipment"]},
        "source_hashes": sorted({sha(raw), sha(pack_raw)}), "construction_class": "wood",
        "propeller_followups": followups, "packages": [],
        "labor_policy": {"format": "openrc-game-labor-policy v1", "currency": "USD",
                         "paid_rate_minor_per_hour": 4500,
                         "minutes_by_component": {ident: 20 if ident in ("item_wing_main", "item_fuselage_main") else 10 for ident in ALLOWANCES},
                         "shared_setup_minutes": 5, "basis": "authored_game_policy",
                         "evidence": "Authored 2026-11-30 game scenario: $45/hour, ten or twenty minutes per affected group and one shared five-minute setup. Not a repair quote or measured work duration."},
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    source, raw, pack_raw = reviewed_sources()
    costing = json.loads(COSTING.read_text(encoding="utf-8"))
    profiles = json.loads(PROFILES.read_text(encoding="utf-8"))
    matches = [i for i, row in enumerate(costing["fleet"]) if row["aircraft_id"] == AIRCRAFT_ID]
    if len(matches) > 1:
        raise ValueError("duplicate electric Extra costing entries")
    candidate, game = costing_entry(source, raw), profile(source, raw, pack_raw)
    if args.check:
        if not matches or costing["fleet"][matches[0]] != candidate or profiles["aircraft"].get(AIRCRAFT_ID) != game:
            raise SystemExit("stale electric Extra costing entry or game profile")
        print("electric Extra costing and game allowances current")
        return
    if matches:
        costing["fleet"][matches[0]] = candidate
    else:
        costing["fleet"].append(candidate)
    profiles["aircraft"][AIRCRAFT_ID] = game
    for path, document in ((COSTING, costing), (PROFILES, profiles)):
        path.write_text(json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("electric Extra costing and game allowances generated")


if __name__ == "__main__":
    main()
