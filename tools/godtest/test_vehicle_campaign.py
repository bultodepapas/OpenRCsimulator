"""Exercise family selection and mixed campaigns through the public CLI."""
import io
import json
import re
from pathlib import Path
import tempfile
import unittest
from contextlib import redirect_stdout

import analysis
import brief
import catalog
import godtest


APP = Path(__file__).resolve().parents[2] / "app"


def home_vehicles() -> set:
    """Every id a player can choose in Home, read from the app's own two catalogs."""
    aircraft = (APP / "app_state/aircraft_catalog.gd").read_text(encoding="utf-8")
    entries = re.findall(r'^\tid = "([^"]+)"|^\t\tid = "([^"]+)"|(player_selectable = false)', aircraft, re.M)
    ids = []
    for outer, inner, hidden in entries:
        if hidden:
            ids.pop()
        else:
            ids.append(outer or inner)
    roster = (APP / "app_state/vehicle_roster.gd").read_text(encoding="utf-8")
    activities = roster[roster.index("const ACTIVITIES"):roster.index("\n]\n")]
    constants = {}
    for name, path in (("Glider", "vehicles/glider/glider_visual.gd"), ("Manta", "data/boats/manta_720.gd")):
        for key, value in re.findall(r'^const (\w+) := "([^"]+)"', (APP / path).read_text(encoding="utf-8"), re.M):
            constants[f"{name}.{key}"] = value
    constants["BOAT_ID"] = constants["Manta.SPRINT"]
    for value in re.findall(r"^\t\tid = ([^,]+),", activities, re.M):
        ids.append(value.strip('"') if value.startswith('"') else constants[value])
    if len(ids) != len(set(ids)):
        raise AssertionError("repeated vehicle id")
    return set(ids)


class VehicleCampaignTests(unittest.TestCase):
    def test_catalog_knows_every_vehicle_a_player_can_choose(self):
        self.assertEqual(home_vehicles(), set(catalog.VEHICLES))
        driver = (APP / "debug/godtest_driver.gd").read_text(encoding="utf-8")
        for vehicle in catalog.FLIGHT_ACTIVITIES:
            self.assertIn(f'"{vehicle}"', driver)

    def test_every_vehicle_has_a_scenario_that_moves_it(self):
        for family, vehicles in catalog.FAMILIES.items():
            for vehicle in vehicles:
                flown = [name for name, item in catalog.SCENARIOS.items()
                         if set(item["phases"]) & catalog.PILOT_PHASES and self.accepts(name, vehicle)]
                self.assertTrue(flown, f"{family} {vehicle}")

    @staticmethod
    def accepts(name, vehicle):
        try:
            catalog.scenario(name, {"aircraft": vehicle})
        except ValueError:
            return False
        return True

    def test_glider_and_floatplane_refuse_settings_they_ignore(self):
        self.assertEqual(catalog.scenario("heron-taxi", {"aircraft": "heron-110-e6s", "camera": "pilot"})["start"], "lake")
        self.assertEqual(catalog.scenario("glider-glide", {"camera": "closeup"})["start"], "airborne")
        for name, change in (("heron-taxi", {"camera": "closeup"}), ("glider-glide", {"camera": "chase"}),
                             ("heron-taxi", {"start": "airborne"}), ("glider-glide", {"start": "runway"}),
                             ("glider-glide", {"time": "night"}), ("heron-taxi", {"weather": "gusty"}),
                             ("heron-taxi", {"require_native": True}), ("glider-glide", {"phases": ["recover"]}),
                             ("heron-taxi", {"aircraft": catalog.GLIDER}), ("glider-glide", {"sample_s": 9})):
            with self.subTest(name=name, change=change), self.assertRaises(ValueError):
                catalog.scenario(name, change)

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

    def test_vehicles_runs_every_vehicle_newest_first(self):
        def plan(*args):
            return godtest.plan(godtest.parser().parse_args(["vehicles", *args]))
        cases = plan()
        self.assertEqual(sorted(catalog.VEHICLES_NEWEST_FIRST), sorted(catalog.VEHICLES))
        self.assertEqual(list(dict.fromkeys(case["aircraft"] for case in cases)), list(catalog.VEHICLES_NEWEST_FIRST))
        self.assertEqual(len({case["id"] for case in cases}), len(cases))
        for case in cases:
            self.assertTrue(set(case["phases"]) & catalog.PILOT_PHASES, case["id"])
            if case["aircraft"] in catalog.FAMILIES["plane"]:
                self.assertTrue(set(catalog.WORKOUT_PHASES) <= set(case["phases"]) and case["require_native"])
                self.assertEqual((case["time"], case["weather"], case["sky"]), ("day", "calm", "clear"))
        varied = [case for case in plan("--vary") if case["id"].startswith("workout-")]
        self.assertEqual(len({(case["time"], case["sky"]) for case in varied}), len(catalog.WORKOUT_CONDITIONS))
        self.assertEqual({case["time"] for case in plan("a10-thunderbolt", "impulso-xl", "--vary", "--time", "night")}, {"night"})
        self.assertEqual([case["id"] for case in plan("neve-360", "a10-thunderbolt")], ["neve-drive", "workout-a10-thunderbolt"])
        for refused in (["hang-glider"], ["--phase", "stunts"], ["--vehicle", catalog.STIK]):
            with self.subTest(refused=refused), self.assertRaises(ValueError):
                plan(*refused)
        for change in ({"aircraft": catalog.DRONE}, {"aircraft": catalog.GLIDER}, {"start": "runway"}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                catalog.scenario(catalog.WORKOUT, change)

    def test_workout_phases_need_their_evidence(self):
        workout = (APP.parent / "research/performance/godtest/workout.gd").read_text(encoding="utf-8")
        driver = (APP / "debug/godtest_driver.gd").read_text(encoding="utf-8")
        self.assertEqual(tuple(re.findall(r'^\t\{id = "(\w+)"', workout, re.M)), analysis.WORKOUT_STUNTS)
        self.assertEqual(tuple(re.findall(r'"(\w+)"', re.search(r"^const PHASES := (.*)$", workout, re.M)[1])), catalog.WORKOUT_PHASES)
        for phase in catalog.WORKOUT_PHASES:
            self.assertIn(f'"{phase}"', driver)
        base = dict(reached=True, elapsed_sim_s=9.0, peak_speed_mps=30.0, min_speed_mps=12.0, peak_agl_m=250.0, min_agl_m=60.0, stunts=[])
        climb = dict(name="high_climb", id="c", status="complete", pilot=dict(workout=dict(base, kind="high_climb", reached=False)))
        stunts = [dict(id=name, completed=name != "loop", recovery_s=2.0) for name in analysis.WORKOUT_STUNTS]
        show = dict(name="stunts", id="s", status="complete", pilot=dict(workout=dict(base, kind="stunts", stunts=stunts)))
        self.assertTrue(analysis.workout_receipt_valid(climb) and analysis.workout_receipt_valid(show))
        for broken in (dict(base, kind="stunts", stunts=stunts[:-1]), dict(base, kind="high_climb", stunts=stunts),
                       dict(base, kind="stunts", stunts=stunts, peak_agl_m=float("nan")), None):
            self.assertFalse(analysis.workout_receipt_valid(dict(show, pilot=dict(workout=broken))))
        lines = brief.flight_lines(dict(data="valid", coverage="complete", phases=[climb, show]))
        self.assertIn("target NOT reached", lines[0])
        self.assertIn("6 of 7 stunts completed (not loop)", lines[1])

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
