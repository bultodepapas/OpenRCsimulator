#!/usr/bin/env python3
"""Generate the Twin Porter's unpriced inventory and provisional game allowances.

Review the independent build, contact mappings and assumptions before regenerating:
the records pin the exact ideal and registered finite-pack aircraft source bytes.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AIRCRAFT_ID = "guaro3d-twin-porter"
SOURCE = ROOT / "app/data/aircraft/guaro3d_twin_porter.json"
PACK = ROOT / "app/data/aircraft/battery/guaro3d_twin_porter_pack.json"
PACK_SPEC = ROOT / "app/data/batteries/packs/lipo-4s1p-3200-30c-class.json"
COSTING = ROOT / "research/crash-economics/aircraft-costing.json"
PROFILES = ROOT / "research/crash-economics/cost-profiles.json"

# IDs and names are independent of the donor aircraft. Every physical item occurs
# once. Paired rows give a per-unit allowance for each of two physical items.
# Amounts are authored game allowances in USD cents, not retail observations.
GROUPS = {
    "item_fuselage_main": (7500, ["item_fuselage_main"]),
    "item_wing_main": (7500, ["item_wing_main"]),
    "item_horizontal_tail": (1800, ["item_horizontal_tail"]),
    "item_vertical_tail": (1500, ["item_vertical_tail"]),
    "motor_pair": (3500, ["item_motor_left", "item_motor_right"]),
    "propeller_pair": (600, ["item_propeller_left", "item_propeller_right"]),
    "spinner_pair": (700, ["item_spinner_left", "item_spinner_right"]),
    "item_esc_left": (2500, ["item_esc_left"]),
    "item_esc_right": (2500, ["item_esc_right"]),
    "item_main_gear": (2000, ["item_main_gear"]),
    "item_tail_gear": (800, ["item_tail_gear"]),
    "item_servo_aileron_left": (800, ["item_servo_aileron_left"]),
    "item_servo_aileron_right": (800, ["item_servo_aileron_right"]),
    "item_servo_elevator": (800, ["item_servo_elevator"]),
    "item_servo_rudder": (800, ["item_servo_rudder"]),
    "item_receiver_main": (2500, ["item_receiver_main"]),
    "item_wiring_main": (800, ["item_wiring_main"]),
    "item_battery_main": (3000, ["item_battery_main"]),
}
EXPECTED_NAMES = {
    "item_fuselage_main": "fuselage, covering and structure",
    "item_wing_main": "wing and ailerons",
    "item_horizontal_tail": "horizontal stabilizer and elevator",
    "item_vertical_tail": "fin and rudder",
    "item_motor_left": "left motor class estimate",
    "item_motor_right": "right motor class estimate",
    "item_propeller_left": "left three-blade propeller",
    "item_propeller_right": "right three-blade propeller",
    "item_spinner_left": "left spinner and adapter",
    "item_spinner_right": "right spinner and adapter",
    "item_esc_left": "left ESC", "item_esc_right": "right ESC",
    "item_main_gear": "main wheels and fixed gear", "item_tail_gear": "tail wheel and gear",
    "item_servo_aileron_left": "left aileron servo", "item_servo_aileron_right": "right aileron servo",
    "item_servo_elevator": "elevator servo", "item_servo_rudder": "rudder servo",
    "item_receiver_main": "receiver", "item_wiring_main": "wiring and connectors",
    "item_battery_main": "4S 3200 mAh LiPo (30C class)",
}

# Local targets are provisional game inspection scope, not proof of damage.
# A paired economic group cannot identify a physical side or affected unit count.
CONTACTS = {
    "probe_wing_left_tip": ["item_wing_main", "item_servo_aileron_left"],
    "probe_wing_right_tip": ["item_wing_main", "item_servo_aileron_right"],
    "probe_nacelle_left_nose": ["motor_pair", "spinner_pair", "item_esc_left", "item_wing_main"],
    "probe_nacelle_right_nose": ["motor_pair", "spinner_pair", "item_esc_right", "item_wing_main"],
    "probe_propeller_left_bottom": ["propeller_pair", "spinner_pair"],
    "probe_propeller_right_bottom": ["propeller_pair", "spinner_pair"],
    "probe_tail_end": ["item_fuselage_main", "item_vertical_tail", "item_servo_rudder"],
    "probe_stabilizer_left_tip": ["item_horizontal_tail", "item_servo_elevator"],
    "probe_stabilizer_right_tip": ["item_horizontal_tail", "item_servo_elevator"],
    "probe_fin_top": ["item_vertical_tail", "item_servo_rudder"],
    "probe_belly_front": ["item_fuselage_main", "item_battery_main"],
    "probe_belly_mid": ["item_fuselage_main", "item_receiver_main", "item_wiring_main"],
    "probe_belly_tail": ["item_fuselage_main", "item_servo_elevator", "item_servo_rudder"],
    "contact_main_left": ["item_main_gear", "item_fuselage_main"],
    "contact_main_right": ["item_main_gear", "item_fuselage_main"],
    "contact_tail": ["item_tail_gear", "item_fuselage_main"],
    "propeller/propulsion_main": ["propeller_pair"],
}
INSPECTIONS = ["motor_pair", "spinner_pair"]


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def reviewed_sources() -> tuple[dict, bytes, bytes]:
    raw, pack_raw = SOURCE.read_bytes(), PACK.read_bytes()
    source, pack = json.loads(raw), json.loads(pack_raw)
    physical_ids = [item for _, ids in GROUPS.values() for item in ids]
    if len(physical_ids) != len(set(physical_ids)) or set(physical_ids) != set(EXPECTED_NAMES):
        raise ValueError("economic groups do not cover reviewed inventory exactly once")
    for candidate in (source, pack):
        if candidate.get("id") != AIRCRAFT_ID or candidate.get("format") != "openrc-aircraft v2":
            raise ValueError("unexpected physical source identity")
        inventory = candidate["inventory"]
        if len(inventory) != len(EXPECTED_NAMES) or {row["id"]: row["name"] for row in inventory} != EXPECTED_NAMES:
            raise ValueError("physical inventory identity changed; review the independent BOM")
        contacts = set(candidate["crash_hull_ids"])
        contacts.update(row["id"] for row in candidate["landing_gear"]["contacts"])
        contacts.add("propeller/" + candidate["propulsion"]["id"])
        if contacts != set(CONTACTS):
            raise ValueError("contact IDs changed; review every inspection scope")
        if candidate["capabilities"]["propulsion_layout"] != "single_tractor" or candidate["propulsion"]["kind"] != "electric_prop":
            raise ValueError("virtual propulsion layout changed; review strike semantics")
    for key in ("inventory", "landing_gear", "crash_hull", "crash_hull_ids", "crash_hull_components"):
        if source[key] != pack[key]:
            raise ValueError("ideal and pack inventory/contact geometry differ; review each installation")
    for key in ("id", "kind", "motor", "propeller"):
        if source["propulsion"].get(key) != pack["propulsion"].get(key):
            raise ValueError("ideal and pack propulsion identity differs")
    battery = pack["propulsion"]["battery"]
    battery_spec_raw = PACK_SPEC.read_bytes()
    battery_spec = json.loads(battery_spec_raw)
    if (source["propulsion"]["battery"]["kind"] != "fixed_voltage"
            or battery["kind"] != "pack_ecm"
            or battery["mount_inventory_id"] != "item_battery_main"
            or battery["pack"]["id"] != "lipo-4s1p-3200-30c-class"
            or battery["pack"]["sha256"] != sha(battery_spec_raw)
            or battery_spec["id"] != battery["pack"]["id"]
            or battery_spec["series"] != 4 or battery_spec["parallel"] != 1
            or battery_spec["rated_capacity_ah"]["value"] != 3.2):
        raise ValueError("shared battery installation changed; review both variants")
    return source, raw, pack_raw


def costing_entry(source: dict, raw: bytes) -> dict:
    names = {row["id"]: row["name"] for row in source["inventory"]}
    lines = []
    for ident, (_, physical_ids) in GROUPS.items():
        lines.append({
            "id": ident, "quantity": len(physical_ids), "physical_inventory_ids": physical_ids,
            "evidence_kind": "estimated",
            "notes": "Unpriced installed component(s): " + "; ".join(names[item] for item in physical_ids)
                     + ". No matched current USD replacement offer is asserted.",
        })
    lines.append({"id": "final_assembly_and_commissioning", "quantity": 1,
                  "physical_inventory_ids": [], "evidence_kind": "estimated",
                  "notes": "Unpriced assembly and commissioning labor; not an onboard salvage item."})
    return {
        "aircraft_id": AIRCRAFT_ID, "status": "independent_partial_inventory_costing",
        "price_observations": [], "replacement_total_minor": None,
        "missing": ["No matched USD replacement offers or complete assembly cost have been reviewed; every component remains unpriced.",
                    "The estimated hardware, installation, construction and fit require physical verification."],
        "notes": "Independent unpriced twin-electric inventory. Contact mappings are game inspection scopes, not confirmed damage. The centerline rotor is virtual and cannot identify either physical propeller.",
        "dossier": {"expected_source_sha256": sha(raw), "lines": lines,
                    "contact_components": CONTACTS, "propeller_component_id": "propeller_pair",
                    "propeller_inspection_ids": INSPECTIONS},
    }


def response(channel: str, components: list[str]) -> dict:
    gear = channel == "compression_ratio"
    return {"kind": "channel_bands", "channel": channel,
            "clear_below": 0.8 if gear else 0.003,
            "replace_at": 1.0 if gear else 0.025,
            "terminal_replace": True, "middle_action": "repair",
            "service_minor_by_component": {
                ident: min(700 if gear else 1200, max(100, GROUPS[ident][0] // 3))
                for ident in components}}


def profile(raw: bytes, pack_raw: bytes) -> dict:
    components = []
    for ident, (amount, physical_ids) in GROUPS.items():
        components.append({"id": ident, "quantity": len(physical_ids), "unit_minor": amount,
                           "low_unit_minor": amount, "high_unit_minor": amount,
                           "physical_inventory_ids": physical_ids, "price_basis": "estimated",
                           "offer_id": None,
                           "notes": "Authored provisional game allowance, 2026-11-30, per unit of " + ident
                                    + "; not a market price or identified compatible offer."})
    zones = []
    for contact, ids in CONTACTS.items():
        kind = "propeller" if contact.startswith("propeller/") else ("gear" if contact.startswith("contact_") else "hull")
        channel = "compression_ratio" if kind == "gear" else "depth_m"
        zones.append({"source": kind, "probe_id": contact, "component_ids": ids,
                      "response": response(channel, ids),
                      "component_responses": {ident: response(channel, [ident]) for ident in ids} if len(ids) > 1 else {}})
    followups = [{"component_id": ident, "kind": "powered_envelope_bands", "clear_speed_mps": 12.0,
                  "clear_rpm": 6000.0, "replace_speed_mps": 45.0, "replace_rpm": 20000.0,
                  "middle_action": "repair", "service_minor": min(1200, GROUPS[ident][0] // 3)}
                 for ident in INSPECTIONS]
    return {
        "components": components, "zones": zones, "propeller_component_id": "propeller_pair",
        "propeller_inspection_ids": INSPECTIONS,
        "assumptions": [
            "The aircraft has two installed propellers, motors, spinners and ESCs plus one shared 4S 3200 mAh pack. Paired financial groups do not create independent simulated rotor state.",
            "A strike on the virtual centerline rotor assumes replacement of one unidentified propeller from the pair and inspects the paired motors and spinners. It cannot identify which rotor was struck or establish actual damage; it is not an independent physical rotor strike.",
            "Outboard propeller-bottom probes are hull contacts, not powered rotor strikes. Paired-group damage may need quantity-specific inspection; these policies do not identify an affected side.",
            "All allowances, construction class, contact targets and thresholds are provisional game assumptions, not market prices, observations or real damage predictions.",
            "Service cash excludes labor and does not certify a part serviceable. DIY excludes owner time and assembly.",
        ],
        "shared_parent_children": {}, "source_hashes": sorted({sha(raw), sha(pack_raw)}),
        "construction_class": "wood", "propeller_followups": followups, "packages": [],
        "labor_policy": {"format": "openrc-game-labor-policy v1", "currency": "USD",
                         "paid_rate_minor_per_hour": 4500,
                         "minutes_by_component": {ident: 20 if ident in ("item_wing_main", "item_fuselage_main") else 10 for ident in GROUPS},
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
        raise ValueError("duplicate Twin Porter costing entries")
    candidate, game = costing_entry(source, raw), profile(raw, pack_raw)
    if args.check:
        if not matches or costing["fleet"][matches[0]] != candidate or profiles["aircraft"].get(AIRCRAFT_ID) != game:
            raise SystemExit("stale Twin Porter costing entry or game profile")
        print("Twin Porter costing and game allowances current")
        return
    if matches:
        costing["fleet"][matches[0]] = candidate
    else:
        costing["fleet"].append(candidate)
    profiles["aircraft"][AIRCRAFT_ID] = game
    for path, document in ((COSTING, costing), (PROFILES, profiles)):
        path.write_text(json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("Twin Porter costing and game allowances generated")


if __name__ == "__main__":
    main()
