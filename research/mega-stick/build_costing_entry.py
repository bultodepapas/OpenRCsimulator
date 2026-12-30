#!/usr/bin/env python3
"""MGS-14: Mega Stick unpriced inventory dossiers and provisional game allowances.

One entry per Mega Stick configuration in research/crash-economics/aircraft-costing.json and
research/crash-economics/cost-profiles.json, following the Big Gasser pattern
(research/big-gasser/build_costing_entry.py). Amounts are authored game allowances, not prices.
Then run research/crash-economics/build_runtime.py.

    python3 research/mega-stick/build_costing_entry.py [--check]
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
COSTING = ROOT / "research/crash-economics/aircraft-costing.json"
PROFILES = ROOT / "research/crash-economics/cost-profiles.json"
# Every Mega Stick configuration shares one inventory layout (research/mega-stick/build_aircraft.py).
CONFIGURATIONS = {
    "mega-stick": ROOT / "app/data/aircraft/mega_stick.json",
    # MGS-16 shape variants: the same inventory layout and installation.
    "mega-stick-low-wing": ROOT / "app/data/aircraft/mega_stick_low_wing.json",
    "mega-stick-forward-sweep": ROOT / "app/data/aircraft/mega_stick_forward_sweep.json",
    "mega-stick-aft-sweep": ROOT / "app/data/aircraft/mega_stick_aft_sweep.json",
    "mega-stick-glider": ROOT / "app/data/aircraft/mega_stick_glider.json",
    "mega-stick-biplane": ROOT / "app/data/aircraft/mega_stick_biplane.json",
}
# USD-cent game allowances: invented, not prices or claims about equipment.
ALLOWANCES = {
    "engine": 160000, "ignition": 24000, "muffler_left": 9000, "muffler_right": 9000, "mount": 6000,
    "propeller_blade": 16000, "spinner": 6000,
    "wing_left": 42000, "wing_right": 42000, "fuselage": 70000, "horizontal_tail": 12000, "vertical_tail": 8000,
    "main_gear": 9000, "tailwheel": 3500, "tail_servo_left": 6500, "tail_servo_right": 6500,
    "rudder_servo": 6500, "throttle_servo": 5000, "radio": 20000, "ignition_pack": 5000,
    "fuel_tank": 4000, "tail_ballast": 1000, "fuel_flight": 800,
}
# The biplane adds its upper wing panels and the cabane that carries them.
BIPLANE_ALLOWANCES = {"upper_wing_left": 36000, "upper_wing_right": 36000, "cabane": 5000}
WING_NOTE = "Estimate, 2026-12-30, for one {side} wing half with aileron, flap, joiner share and servos: {why}. No matched offer."
RETRACT_NOTE = (
    "Estimate, 2026-12-30, for a pair of electric retract units with trailing-link legs and wheels. Market check that day: "
    "E-flite EFLG500 60-120 size 90-degree main retract $139.99 at Horizon Hobby "
    "(https://www.horizonhobby.com/product/60---120-90-degree-strut-ready-main-electric-retract/EFLG500.html), made for "
    "8-15 lb. This airplane weighs about 21 lb and needs legs and wheels, so the allowance is about double. Not a fit claim.")
RETRACT_WING = "standard $420 half plus $20 for the retract mounts it carries"
SWEPT_WING = "standard $420 half plus $20 for the retract mounts and $20 for skewed ribs and joiner"
LONG_WING = "extended panel: 1.49 times the area of the $420 standard half, same price per area"
# Versions whose wing or gear is not the standard one: the price of a wing half and why, and whether the gear retracts.
VERSIONS = {
    "mega-stick-low-wing": (44000, RETRACT_WING, True), "mega-stick-biplane": (44000, RETRACT_WING, True),
    "mega-stick-forward-sweep": (46000, SWEPT_WING, True), "mega-stick-aft-sweep": (46000, SWEPT_WING, True),
    "mega-stick-glider": (62500, LONG_WING, False),
}
PARENTS = {key: key for key in ALLOWANCES | BIPLANE_ALLOWANCES}
PARENTS.update({"propeller_blade": "propeller", "spinner": "propeller"})
WING = {"left": ["wing_left"], "right": ["wing_right"]}
UPPER_WING = {"left": ["upper_wing_left"], "right": ["upper_wing_right"]}


def allowances(aircraft_id: str) -> dict:
    """Economic groups of one airframe: the shared set, plus the upper wing for the biplane."""
    return ALLOWANCES | BIPLANE_ALLOWANCES if aircraft_id == "mega-stick-biplane" else dict(ALLOWANCES)


def price(aircraft_id: str, ident: str, amount: int) -> tuple[dict, str]:
    """Price range of one group and its note. Wing halves and gear follow the version."""
    wing, why, retracts = VERSIONS.get(aircraft_id, (0, "", False))
    low = high = amount
    note = ("Authored game allowance, 2026-12-17, for " + ident +
            "; no matched offer, installation fit or real replacement price is established.")
    if wing and ident in ("wing_left", "wing_right"):
        amount, low, high = wing, wing * 3 // 4, wing * 5 // 4
        note = WING_NOTE.format(side=ident.removeprefix("wing_"), why=why)
    elif retracts and ident == "main_gear":
        amount, low, high, note = 29000, 20000, 42000, RETRACT_NOTE
    return {"unit_minor": amount, "low_unit_minor": low, "high_unit_minor": high}, note


def scope(probe: str) -> list[str]:
    """Inspection scope for a contact ID: what a hit there obliges someone to look at."""
    for side in ("left", "right"):
        if probe.startswith("probe_upper_wing_" + side):
            return UPPER_WING[side]
        if probe.startswith("probe_wing_" + side):
            return WING[side]
        if probe == "probe_stabilizer_%s_tip" % side:
            return ["horizontal_tail", "tail_servo_" + side]
        if probe == "probe_propeller_" + side:
            return ["propeller_blade"]
        if probe == "contact_main_" + side:
            return ["main_gear", "fuselage"]
        if probe == "probe_nose_bottom_" + side:
            return ["mount", "engine", "fuselage"]
    table = {
        "probe_fin_top": ["vertical_tail", "rudder_servo"],
        "probe_rudder_top_te": ["vertical_tail", "rudder_servo"],
        "probe_rudder_te": ["vertical_tail", "rudder_servo"],
        "probe_tail_end": ["fuselage", "vertical_tail", "tail_ballast"],
        "probe_tail_skid": ["tailwheel", "fuselage"],
        "probe_engine_head": ["engine", "ignition", "muffler_left", "muffler_right"],
        "probe_engine_top": ["engine", "ignition"],
        "probe_engine_front_top": ["engine", "spinner"],
        "probe_engine_front_bottom": ["engine", "mount", "muffler_left", "muffler_right"],
        "probe_spinner_tip": ["spinner", "engine", "mount", "fuselage"],
        "probe_propeller_bottom": ["propeller_blade"],
        "contact_tail": ["tailwheel", "fuselage"],
        "propeller/propulsion_main": ["propeller_blade"],
    }
    if probe not in table:
        raise ValueError("unreviewed contact ID " + probe)
    return table[probe]


INSPECTIONS = ["engine", "spinner", "mount", "fuselage"]


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def reviewed_source(aircraft_id: str, path: Path) -> tuple[dict, bytes, list[str]]:
    raw = path.read_bytes()
    source = json.loads(raw)
    if source.get("id") != aircraft_id or source.get("format") != "openrc-aircraft v2":
        raise ValueError(aircraft_id + ": unexpected physical source identity")
    names = {row["id"] for row in source["inventory"]}
    expected = {PARENTS[key] for key in allowances(aircraft_id)}
    if names != expected:
        raise ValueError(aircraft_id + ": inventory groups changed; review the economic groups "
                         + str(sorted(names ^ expected)))
    contacts = list(source["crash_hull_ids"]) + [row["id"] for row in source["landing_gear"]["contacts"]]
    contacts.append("propeller/" + source["propulsion"]["id"])
    if len(contacts) != len(set(contacts)):
        raise ValueError(aircraft_id + ": duplicate contact IDs")
    capabilities = source["capabilities"]
    tanks = source.get("fuel_system", {}).get("tanks", [])
    if (capabilities.get("propulsion_layout") != "single_tractor" or capabilities.get("energy") != "finite_liquid_fuel"
            or source["propulsion"].get("kind") != "glow_prop" or len(tanks) != 1
            or tanks[0].get("fuel") != "gasoline_premix_40_1"):
        raise ValueError(aircraft_id + ": propulsion, energy or fuel changed; review the installation")
    return source, raw, contacts


def costing_entry(aircraft_id: str, source: dict, raw: bytes, contacts: list[str]) -> dict:
    lines = [{"id": item["id"], "quantity": 1, "physical_inventory_ids": [item["id"]],
              "evidence_kind": "estimated", "notes": "Unpriced installed group: " + item["name"] +
              ". No matched current replacement offer is asserted."} for item in source["inventory"]]
    lines.append({"id": "final_assembly_and_commissioning", "quantity": 1, "physical_inventory_ids": [],
                  "evidence_kind": "estimated",
                  "notes": "Unpriced assembly and commissioning labor; not onboard salvage."})
    legacy = {probe: list(dict.fromkeys(PARENTS[item] for item in scope(probe))) for probe in contacts}
    return {
        "aircraft_id": aircraft_id, "status": "independent_partial_inventory_costing",
        "price_observations": [], "replacement_total_minor": None,
        "missing": ["No matched replacement offers or complete assembly cost have been reviewed; every component remains unpriced.",
                    "The estimated GP123 conversion, ballast and fit require physical verification."],
        "notes": "Independent unpriced gasoline inventory for an experimental conversion. Contact identifies inspection scope, not confirmed damage. The combined propeller/spinner is not an automatic propeller-only replacement.",
        "dossier": {"expected_source_sha256": sha(raw), "lines": lines, "contact_components": legacy,
                    "propeller_component_id": "", "propeller_inspection_ids": ["engine", "propeller", "mount", "fuselage"]},
    }


def response(channel: str, components: list[str], table: dict) -> dict:
    gear = channel == "compression_ratio"
    return {"kind": "channel_bands", "channel": channel, "clear_below": 0.8 if gear else 0.003,
            "replace_at": 1.0 if gear else 0.025, "terminal_replace": True, "middle_action": "repair",
            "service_minor_by_component": {item: min(700 if gear else 1200, max(100, table[item] // 3))
                                           for item in components}}


def profile(aircraft_id: str, raw: bytes, contacts: list[str]) -> dict:
    table = allowances(aircraft_id)
    components = [{"id": ident, "quantity": 1, **price(aircraft_id, ident, amount)[0],
                   "physical_inventory_ids": [PARENTS[ident]], "price_basis": "estimated", "offer_id": None,
                   "notes": price(aircraft_id, ident, amount)[1]}
                  for ident, amount in table.items()]
    zones = []
    for probe in contacts:
        ids = scope(probe)
        kind = "propeller" if probe.startswith("propeller/") else ("gear" if probe.startswith("contact_") else "hull")
        channel = "compression_ratio" if kind == "gear" else "depth_m"
        zones.append({"source": kind, "probe_id": probe, "component_ids": ids, "response": response(channel, ids, table),
                      "component_responses": {item: response(channel, [item], table) for item in ids} if len(ids) > 1 else {}})
    followups = [{"component_id": ident, "kind": "powered_envelope_bands", "clear_speed_mps": 12.0, "clear_rpm": 6000.0,
                  "replace_speed_mps": 45.0, "replace_rpm": 10000.0, "middle_action": "repair",
                  "service_minor": min(1200, table[ident] // 3)} for ident in INSPECTIONS]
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
        "labor_policy": {"format": "openrc-game-labor-policy v1", "currency": "USD", "paid_rate_minor_per_hour": 4500,
                         "minutes_by_component": {ident: 20 if ident in ("wing_left", "wing_right", "upper_wing_left",
                                                                    "upper_wing_right", "fuselage") else 10
                                                  for ident in table},
                         "shared_setup_minutes": 5, "basis": "authored_game_policy",
                         "evidence": "Authored game scenario, 2026-12-17: $45/hour, ten or twenty minutes per affected group and one shared five-minute setup; not a repair quote or measured duration."},
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    costing = json.loads(COSTING.read_text(encoding="utf-8"))
    profiles = json.loads(PROFILES.read_text(encoding="utf-8"))
    stale = []
    for aircraft_id, path in CONFIGURATIONS.items():
        source, raw, contacts = reviewed_source(aircraft_id, path)
        candidate, game = costing_entry(aircraft_id, source, raw, contacts), profile(aircraft_id, raw, contacts)
        matches = [i for i, row in enumerate(costing["fleet"]) if row["aircraft_id"] == aircraft_id]
        if len(matches) > 1:
            raise ValueError("duplicate costing entries for " + aircraft_id)
        if args.check:
            if not matches or costing["fleet"][matches[0]] != candidate or profiles["aircraft"].get(aircraft_id) != game:
                stale.append(aircraft_id)
            continue
        if matches:
            costing["fleet"][matches[0]] = candidate
        else:
            costing["fleet"].append(candidate)
        profiles["aircraft"][aircraft_id] = game
    if args.check:
        if stale:
            raise SystemExit("stale Mega Stick costing entries: " + ", ".join(stale))
        print("Mega Stick costing and game allowances current")
        return
    for path, document in ((COSTING, costing), (PROFILES, profiles)):
        path.write_text(json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("Mega Stick costing and game allowances generated:", ", ".join(CONFIGURATIONS))


if __name__ == "__main__":
    main()
