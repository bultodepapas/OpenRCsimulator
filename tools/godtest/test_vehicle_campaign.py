"""Exercise family selection and mixed campaigns through the public CLI."""
import io
import json
from pathlib import Path
import tempfile
import unittest
from contextlib import redirect_stdout

import catalog
import godtest


class VehicleCampaignTests(unittest.TestCase):
    def test_campaign_index_refuses_duplicated_evidence_even_for_a_repeat(self):
        with tempfile.TemporaryDirectory() as work:
            manifest = catalog.scenario("nitro-drive")
            cases = []
            for position in (1, 2):
                path = Path(work) / f"{position:03d}-nitro-drive"
                path.mkdir()
                (path / "manifest.requested.json").write_text(json.dumps(manifest))
                cases.append(dict(run_dir=str(path), scenario=manifest["id"], aircraft=manifest["aircraft"]))
            suite = dict(format="openrc-godtest-suite-v1", suite="campaign", planned_cases=[manifest] * 2, cases=cases)
            godtest.verify_campaign_roster(suite)
            with self.assertRaises(ValueError):
                godtest.verify_campaign_roster(dict(suite, cases=[cases[0], cases[0]]))
            with self.assertRaises(ValueError):
                godtest.verify_campaign_roster(dict(suite, cases=cases[:1]))

    def test_mixed_plan_preserves_order_per_repeat_and_vehicle_defaults(self):
        output = io.StringIO()
        names = ["nitro-drive", "porter-pass", "blimp-cruise", "bisonte-drive", "mustang-pass"]
        with redirect_stdout(output):
            self.assertEqual(godtest.main(["campaign", *names, "--dry-run", "--repeats", "2"]), 0)
        cases = json.loads(output.getvalue())["cases"]
        self.assertEqual([case["id"] for case in cases], names * 2)
        self.assertEqual([(case["aircraft"], case["start"]) for case in cases[:3]], [
            (catalog.CARS[1], "runway"), ("guaro3d-twin-porter", "airborne"), (catalog.AIRSHIP, "airborne")])

    def test_all_cars_share_the_track_campaign(self):
        args = godtest.parser().parse_args(["campaign", "bisonte-drive", "nitro-drive", "sendero-drive", "neve-drive",
                                           "--start", "track", "--headless"])
        cases = godtest.plan(args)
        self.assertEqual([case["aircraft"] for case in cases], list(catalog.CARS))
        self.assertTrue(all(case["start"] == "track" and "car_drive" in case["phases"] for case in cases))

    def test_family_discovery_and_vehicle_alias(self):
        output = io.StringIO()
        with redirect_stdout(output):
            self.assertEqual(godtest.main(["list", "--family", "car"]), 0)
        family = json.loads(output.getvalue())
        self.assertEqual(family["vehicles"], list(catalog.CARS))
        self.assertEqual(set(family["scenarios"]), {"nitro-drive", "sendero-drive", "neve-drive", "bisonte-drive", "bisonte-ramp", "bisonte-ramp-full"})
        for alias in ("--vehicle", "--aircraft"):
            args = godtest.parser().parse_args(["run", "bisonte-drive", alias, catalog.CARS[1], "--sample-s", "8"])
            self.assertEqual(godtest.plan(args)[0]["aircraft"], catalog.CARS[1])

    def test_boat_discovery_and_lake_routes(self):
        output = io.StringIO()
        with redirect_stdout(output):
            self.assertEqual(godtest.main(["list", "--family", "boat"]), 0)
        family = json.loads(output.getvalue())
        self.assertEqual(family["vehicles"], [catalog.BOAT, catalog.MANTA_ELECTRIC, catalog.MANTA_NITRO])
        self.assertEqual(set(family["scenarios"]), {"sprint-oval", "sprint-waves",
                                                  "manta-electric-oval", "manta-electric-waves",
                                                  "manta-nitro-oval", "manta-nitro-waves"})
        for camera in ("pilot", "chase", "fpv"):
            args = godtest.parser().parse_args(["campaign", *catalog.BOAT_ROUTES, "--camera", camera])
            cases = godtest.plan(args)
            self.assertEqual([item["id"] for item in cases], list(catalog.BOAT_ROUTES))
            for item in cases:
                self.assertEqual((item["aircraft"], item["camera"], item["start"]), (catalog.BOAT_ROUTES[item["id"]], camera, "lake"))
                self.assertIn("boat_oval", item["phases"])

    def test_big_gasser_discovery_and_experimental_pass(self):
        output = io.StringIO()
        with redirect_stdout(output):
            self.assertEqual(godtest.main(["list", "--family", "plane"]), 0)
        family = json.loads(output.getvalue())
        aircraft = "big-gasser-123"
        self.assertIn(aircraft, family["vehicles"])
        self.assertIn("Experimental", family["vehicle_notes"][aircraft])
        self.assertEqual(family["scenarios"]["big-gasser-pass"]["aircraft"], aircraft)
        for args in (["run", "big-gasser-pass"], ["run", "smoke", "--vehicle", aircraft]):
            case, = godtest.plan(godtest.parser().parse_args(args + ["--headless", "--dry-run"]))
            self.assertEqual((case["aircraft"], case["start"]), (aircraft, "airborne"))
            self.assertIn("recover", case["phases"])
        fleet = godtest.plan(godtest.parser().parse_args(["fleet", "--dry-run"]))
        self.assertEqual(sum(case["aircraft"] == aircraft for case in fleet), 1)
        with self.assertRaisesRegex(ValueError, "profile"):
            catalog.scenario("ugly-standard", {"aircraft": aircraft})

    def test_invalid_combinations_are_refused_before_launch(self):
        for name, override in [
                ("sprint-waves", {"camera": "orbit"}), ("sprint-oval", {"start": "runway"}),
                ("manta-nitro-oval", {"aircraft": catalog.MANTA_ELECTRIC}),
                ("manta-electric-waves", {"aircraft": catalog.BOAT}),
                ("sprint-oval", {"aircraft": catalog.CARS[0]}), ("smoke", {"start": "lake"}),
                ("sprint-oval", {"phases": ["airship_cruise"]}), ("sprint-waves", {"sample_s": 9}),
                ("nitro-drive", {"aircraft": catalog.AIRSHIP}), ("blimp-cruise", {"start": "track"}),
                ("smoke", {"start": "track"}), ("bisonte-drive", {"sample_s": 9}),
                ("bisonte-drive", {"phases": ["loading"], "sample_s": 10}),
                ("blimp-cruise", {"entry": "isolated"}), ("blimp-cruise", {"require_native": True}),
                ("bisonte-drive", {"camera": "flyby"}), ("nitro-drive", {"phases": ["car_drive", "car_drive"]})]:
            with self.subTest(name=name, override=override), self.assertRaises(ValueError):
                catalog.scenario(name, override)
