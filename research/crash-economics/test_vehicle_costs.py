"""Check the hand-written repair costs of cars and boats (app/data/economy/vehicle-costs.json)."""
import json
import re
import unittest
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "app/data/economy/vehicle-costs.json"
GROUND = {"front", "rear", "left", "right", "bottom", "front_left", "front_right", "rear_left", "rear_right", "drive"}
CHANNELS = {"ground": GROUND, "boat": {"hull", "propeller", "rudder"}}


class VehicleCostTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.document = json.loads(SOURCE.read_text(encoding="utf-8"))

    def test_every_car_and_boat_has_costs(self):
        listed = {"ground": set(), "boat": set()}
        for ident, row in self.document["vehicles"].items():
            listed[row["family"]].add(ident)
        catalog = (ROOT / "app/vehicles/ground/vehicle_catalog.gd").read_text(encoding="utf-8")
        ground = {ident for ident in re.findall(r'^\t"([a-z0-9-]+)": \{', catalog, re.M)}
        self.assertEqual(ground, listed["ground"])
        boats = set()
        for name in ("sport_460", "manta_720"):
            boats |= set(re.findall(r'"(openrc-(?:speedboat|manta)-[a-z0-9-]+)"', (ROOT / f"app/data/boats/{name}.gd").read_text(encoding="utf-8")))
        self.assertEqual(boats, listed["boat"])

    def test_parts_are_priced_and_channels_exist(self):
        date.fromisoformat(self.document["price_date"])
        for ident, vehicle in self.document["vehicles"].items():
            seen = set()
            used = set()
            for part in vehicle["parts"]:
                with self.subTest(vehicle=ident, part=part["id"]):
                    self.assertNotIn(part["id"], seen)
                    seen.add(part["id"])
                    channels = [channel for group in part["groups"] for channel in group]
                    self.assertEqual(len(channels), len(set(channels)))
                    self.assertLessEqual(set(channels), CHANNELS[vehicle["family"]])
                    used |= set(channels)
                    self.assertTrue(0 < part["replace_at"] <= 1)
                    self.assertLessEqual(part["low_unit_minor"], part["unit_minor"])
                    self.assertLessEqual(part["unit_minor"], part["high_unit_minor"])
                    self.assertEqual(part["service_at"] is None, part["service_minor"] is None)
                    if part["service_at"] is not None:
                        self.assertTrue(0 < part["service_at"] < part["replace_at"])
                        self.assertLessEqual(part["service_minor"], part["unit_minor"], "service dearer than a new part")
                    self.assertTrue(part["notes"])
                    if part["price_basis"] == "price_proxy":
                        self.assertTrue(part["source"]["url"].startswith("https://"))
                        date.fromisoformat(part["source"]["observed_on"])
                    else:
                        self.assertEqual("estimated", part["price_basis"])
                        self.assertIsNone(part["source"])
            self.assertEqual(CHANNELS[vehicle["family"]], used, f"{ident} has damage that no part pays for")


if __name__ == "__main__":
    unittest.main()
