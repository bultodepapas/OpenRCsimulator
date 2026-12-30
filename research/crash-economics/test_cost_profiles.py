"""Discriminating authoring checks; mutations are disposable in-memory copies."""
import copy
import json
import unittest
from pathlib import Path
from unittest.mock import patch

import build_profiles
import build_runtime


class CostProfileTests(unittest.TestCase):
    def test_noncanonical_source_cannot_emit_checkout_dependent_hashes(self):
        original = build_runtime._read_json

        def read(path):
            value, raw = original(path)
            if path == build_profiles.ROOT / build_profiles.SOURCE:
                raw = raw.replace(b"\n", b"\r\n")
            return value, raw

        with patch.object(build_runtime, "_read_json", read):
            with self.assertRaisesRegex(ValueError, "LF line endings"):
                build_profiles.build()

    def test_generated_and_registered_modes(self):
        document = build_profiles.build()
        self.assertEqual(build_profiles.render(document), (build_profiles.ROOT / build_profiles.OUTPUT).read_bytes())
        self.assertEqual(25, len(document["aircraft"]))
        for aircraft_id in ("extra-300-electric", "impulso-xl", "stik-electric-6s", "turbo-lumber-evolution", "moonrunner-x99"):
            self.assertEqual(2, len(document["aircraft"][aircraft_id]["source_hashes"]))

    def mutate_source(self, mutate, message):
        original = build_runtime._read_json

        def read(path):
            value, raw = original(path)
            if path == build_profiles.ROOT / build_profiles.SOURCE:
                value = copy.deepcopy(value)
                mutate(value)
            return value, raw

        with patch.object(build_runtime, "_read_json", read):
            with self.assertRaisesRegex(ValueError, message):
                build_profiles.build()

    def test_duplicate_wing_cannot_be_billed_as_new_child(self):
        def mutate(doc):
            profile = doc["aircraft"]["turbo-lumber-evolution"]
            duplicate = copy.deepcopy(profile["components"][0])
            duplicate["id"] = "second_whole_wing"
            profile["components"].append(duplicate)
        self.mutate_source(mutate, "shared parent")

    def test_electric_extra_allowances_are_not_vendor_prices(self):
        profile = build_profiles.build()["aircraft"]["extra-300-electric"]
        self.assertEqual(2, len(profile["source_hashes"]))
        self.assertTrue(profile["components"])
        for row in profile["components"]:
            self.assertEqual("estimated", row["price_basis"])
            self.assertIsNone(row["offer_id"])
            self.assertIn("game allowance", row["notes"])
        parts = {row["id"]: row for row in profile["components"]}
        self.assertEqual(2, parts["servo_aileron"]["quantity"])
        self.assertEqual(3, parts["servo_tail_aux"]["quantity"])
        self.assertEqual(["item_servos_main"], parts["control_equipment"]["physical_inventory_ids"])

    def test_arbitrary_offer_not_a_vendor_price(self):
        def mutate(doc):
            doc["aircraft"]["turbo-lumber-evolution"]["components"][0]["offer_id"] = "made-up-offer"
        self.mutate_source(mutate, "offer/price differs")

    def test_omitted_route_refused(self):
        self.mutate_source(lambda doc: doc["aircraft"].pop("gp-extra-300s-60"), "every fixed-wing")

    def test_missing_common_prop_followup_is_not_silent_pending(self):
        self.mutate_source(lambda doc: doc["aircraft"]["jensen-das-ugly-stik-60"]["propeller_followups"].pop(), "follow-up coverage")

    def test_legacy_multi_target_requires_independent_rules(self):
        def mutate(doc):
            profile = doc["aircraft"]["sebart-avanti-s-a200-p100rx"]
            zone = next(z for z in profile["zones"] if z["probe_id"] == "probe_belly_station_plus_six")
            zone["component_responses"].pop("engine_main")
        self.mutate_source(mutate, "per-component responses")

    def test_local_service_cannot_fall_back_to_free(self):
        def mutate(doc):
            profile = doc["aircraft"]["jensen-das-ugly-stik-60"]
            profile["zones"][0]["response"]["service_minor_by_component"] = {}
        self.mutate_source(mutate, "service allowance")

    def test_purchase_quantities_are_strict_integers(self):
        def mutate(doc):
            package = doc["aircraft"]["jensen-das-ugly-stik-60"]["packages"][0]
            package["component_quantities"]["airframe_wing"] = True
        self.mutate_source(mutate, "expected an integer")

    def test_labor_scope_is_explicit_for_every_part(self):
        self.mutate_source(lambda doc: doc["aircraft"]["jensen-das-ugly-stik-60"]["labor_policy"]["minutes_by_component"].pop("propeller"), "every financial component")

    def test_avanti_power_prices_have_disjoint_declared_coverage(self):
        profile = build_profiles.build()["aircraft"]["sebart-avanti-s-a200-p100rx"]
        rows = {c["id"]: c for c in profile["components"]}
        self.assertEqual(278000, rows["engine_main"]["unit_minor"])
        self.assertEqual(40000, rows["turbine_accessories"]["unit_minor"])
        self.assertEqual("price_proxy", rows["engine_main"]["price_basis"])
        self.assertIn("Excludes the standard turbine control", rows["turbine_accessories"]["notes"])
        self.assertEqual(["engine_main", "turbine_accessories"], profile["shared_parent_children"]["turbine_accessories"])

    def test_severe_grouped_followups_do_not_use_unreachable_thresholds(self):
        document = build_profiles.build()
        for aircraft, component in (("p51d-mustang-120", "muffler_pair"), ("f4u-corsair-250", "throttle_choke_servos")):
            follow = next(r for r in document["aircraft"][aircraft]["propeller_followups"] if r["component_id"] == component)
            self.assertEqual(45.0, follow["replace_speed_mps"])
            self.assertEqual(10000.0, follow["replace_rpm"])

    def test_service_dearer_than_a_new_part_is_refused(self):
        def zone_service(doc):
            profile = doc["aircraft"]["jensen-das-ugly-stik-60"]
            zone = next(z for z in profile["zones"] if z["probe_id"] == "probe_spinner_tip")
            zone["response"]["service_minor_by_component"]["spinner"] = 2299
        self.mutate_source(zone_service, "more than a new one")

        def followup_service(doc):
            doc["aircraft"]["jensen-das-ugly-stik-60"]["propeller_followups"][0]["service_minor"] = 10000000
        self.mutate_source(followup_service, "more than a new one")

    def test_depth_limits_follow_structure_and_not_size(self):
        """Depth measures vertical speed at any weight, so only the structure's own crash depth changes a limit."""
        self.assertEqual(1.0, build_profiles.depth_scale({}))
        self.assertEqual(1.5, build_profiles.depth_scale({"crash_tolerance": {"crash_depth": {"value": 0.12}}}))
        limits = {}
        for ident, profile in build_profiles.build()["aircraft"].items():
            limits[ident] = {z["response"]["replace_at"] for z in profile["zones"] if z["response"].get("channel") == "depth_m"}
        self.assertEqual({0.0375}, limits.pop("moonrunner-x99"))
        self.assertEqual({0.025}, set().union(*limits.values()))

    def test_moonrunner_adapter_and_mount_have_disjoint_declared_coverage(self):
        profile = build_profiles.build()["aircraft"]["moonrunner-x99"]
        rows = {c["id"]: c for c in profile["components"]}
        self.assertEqual(["motor_main", "propeller_main"], profile["shared_parent_children"]["propeller_main"])
        self.assertIn("propeller_main", rows["motor_main"]["physical_inventory_ids"])
        self.assertIn("blade only", rows["propeller_main"]["notes"])
        self.assertIn("excludes the metal X mount", rows["motor_mount"]["notes"])

    def test_geometry_change_requires_review_even_if_ids_match(self):
        original = Path.read_bytes
        target = build_profiles.ROOT / "app/data/aircraft/jensen_ugly_stik_60.json"

        def read(path):
            raw = original(path)
            if path == target:
                value = json.loads(raw)
                value["crash_hull"]["value"][0][0] += 0.001
                return (json.dumps(value) + "\n").encode()
            return raw

        with patch.object(Path, "read_bytes", read):
            with self.assertRaisesRegex(ValueError, "installation changed"):
                build_profiles.build()

    def test_every_report_assumption_is_translated(self):
        """The report prints these sentences, so each language needs its own."""
        document = build_profiles.build()
        sentences = set(document["assumptions"]).union(*(p["assumptions"] for p in document["aircraft"].values()))
        for path in sorted((build_profiles.ROOT / "app/i18n").glob("*.po")):
            entries, key, field = {}, "", ""
            for line in path.read_text(encoding="utf-8").splitlines():
                if line.startswith("msgid "):
                    key, field = json.loads(line[6:]), "msgid"
                elif line.startswith("msgstr "):
                    entries[key], field = json.loads(line[7:]), "msgstr"
                elif line.startswith('"') and field == "msgid":
                    key += json.loads(line)
                elif line.startswith('"'):
                    entries[key] += json.loads(line)
            with self.subTest(language=path.stem):
                self.assertEqual([], sorted(text for text in sentences if not entries.get(text)))

    def test_pack_change_requires_review(self):
        original = Path.read_bytes
        target = build_profiles.ROOT / "app/data/aircraft/battery/turbo_lumber_evolution_4s_pack.json"

        def read(path):
            raw = original(path)
            return raw + b"\n" if path == target else raw

        with patch.object(Path, "read_bytes", read):
            with self.assertRaisesRegex(ValueError, "installation changed"):
                build_profiles.build()


if __name__ == "__main__":
    unittest.main()
