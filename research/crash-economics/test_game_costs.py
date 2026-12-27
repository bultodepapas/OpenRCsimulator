"""Cross-check the offline game cost audit against independent fixtures."""
import copy
import tempfile
import unittest
from pathlib import Path

import audit_game_costs as audit


class GameCostAuditTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.live, cls.offers = audit.load_inputs()
        cls.data = audit.tables(cls.live, cls.offers)

    def test_fleet_and_quantity(self):
        parts = self.data["component-costs.csv"]
        self.assertEqual(len(parts), len({(p["aircraft_id"], p["component_id"]) for p in parts}))
        servo = next(r for r in parts if r["aircraft_id"] == "jensen-das-ugly-stik-60"
                     and r["component_id"] == "fuselage_servos")
        self.assertEqual(3, servo["installed_qty"])
        self.assertEqual(servo["unit_usd_cents"] * 3, servo["installed_usd_cents"])
        self.assertEqual("none", servo["direct_paths"])

    def test_strike_does_not_use_nominal_depth_service(self):
        profile = self.live["aircraft"]["jensen-das-ugly-stik-60"]
        targets, services = audit.service_prices(profile)
        self.assertEqual({"strike"}, targets["propeller"])
        self.assertFalse(services["propeller"])
        self.assertIn("followup", targets["engine_mount"])

    def test_override_and_full_group_comparison(self):
        profile = copy.deepcopy(self.live["aircraft"]["jensen-das-ugly-stik-60"])
        zone = next(z for z in profile["zones"] if z["probe_id"] == "probe_spinner_tip")
        zone["component_responses"]["spinner"] = copy.deepcopy(zone["response"])
        charges = zone["component_responses"]["spinner"]["service_minor_by_component"]
        part = next(p for p in profile["components"] if p["id"] == "spinner")
        part.update(quantity=2, unit_minor=1000)

        def flagged():
            rows = audit.tables({"aircraft": {"fixture": profile}}, self.offers)["service-review.csv"]
            return [r for r in rows if r["component_id"] == "spinner" and r["source"] == "probe_spinner_tip"]

        charges["spinner"] = 2000
        self.assertEqual([], flagged())
        charges["spinner"] = 2001
        self.assertEqual(1, flagged()[0]["difference_cents"])

    def test_mismatched_offer_refused(self):
        offers = copy.deepcopy(self.offers)
        offers["apc-lp12060"]["amount_minor"] += 1
        with self.assertRaisesRegex(ValueError, "Unreconciled"):
            audit.tables(self.live, offers)

    def test_price_unknown_and_stale_scope(self):
        path = Path(__file__).with_name("market-review-20261213.csv")
        sample = path.read_text(encoding="utf8").splitlines()
        # Use the historical input only as a format fixture, independent of future fleet changes.
        live = {"aircraft": {"jensen-das-ugly-stik-60": {"components": [{"id": "propeller"}], "packages": []}}}
        with tempfile.TemporaryDirectory() as tmp:
            csv = Path(tmp) / "sample.csv"
            row = sample[1]

            def validate(*rows):
                csv.write_text("\n".join([sample[0], *rows]), encoding="utf8")
                return audit.validate_market(csv, live)

            self.assertEqual(1, validate(row))
            for invalid in (row.replace(",539,", ",0,"), row.replace(",539,", ",3.2,"),
                            row.replace(",propeller,", ",unknown,"), row.replace(",product,", ",unpriced,")):
                with self.assertRaises(ValueError):
                    validate(invalid)
            with self.assertRaises(ValueError):
                validate(row, row)
