"""Benchmark plans, parameter choices and the passport report (no Godot needed)."""
import argparse
import contextlib
import io
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import bench
import character
import compare

ORDER = bench.card_order()
SPECS = {"dive": {"altitude_m": {"value": 1200.0}, "throttles": {"value": [0.0, 1.0]}}, "roll_feel": {"sticks": {"value": [1.0]}}}


def options(**given):
    return argparse.Namespace(**{"tests": None, "set": None, "aircraft": None, "flaps": None, **given})


class PlanTests(unittest.TestCase):
    def test_every_shipped_plan_loads_and_names_card_tests(self):
        plans = sorted(bench.PLANS.glob("*.json"))
        self.assertGreaterEqual(len(plans), 8)
        for path in plans:
            plan = bench.load_plan(path.stem)
            chosen = bench.resolve(plan, options(), SPECS, ORDER)
            self.assertEqual(chosen["tests"][:3], list(bench.PLACING), path.name)
            for text in (plan["title"], plan["what"]):
                self.assertEqual(set(text), {"en", "es"})

    def test_parameters_in_the_card_source_belong_to_card_tests(self):
        source = (HERE / "card_character.gd").read_text(encoding="utf-8")
        table = source[source.index("const PARAMS"):source.index("\n}\n", source.index("const PARAMS"))]
        self.assertLessEqual(set(re.findall(r"^\t(\w+) = \{$", table, re.M)), set(ORDER))

    def test_command_line_wins_and_keeps_card_order(self):
        plan = {"tests": ["dive"], "params": {"dive": {"altitude_m": 900.0}}, "aircraft": ["a", "b"]}
        chosen = bench.resolve(plan, options(set=["dive.altitude_m=1500", "dive.throttles=0,0.5"]), SPECS, ORDER)
        self.assertEqual(chosen["params"], {"dive": {"altitude_m": 1500.0, "throttles": [0.0, 0.5]}})
        self.assertEqual(plan["params"]["dive"]["altitude_m"], 900.0)
        self.assertEqual(chosen["aircraft"], "a,b")
        self.assertEqual(chosen["tests"], [t for t in ORDER if t in {"trim_sweep", "stall_power_off", "vmax", "dive"}])

    def test_wrong_choices_are_refused(self):
        plan = {"tests": ["dive"]}
        for given in ({"tests": "dvie"}, {"set": ["dive.altitude_m"]}, {"set": ["dive.nope=1"]}, {"set": ["dive.altitude_m=1,2"]},
                      {"set": ["dive.altitude_m=high"]}, {"set": ["roll_feel.sticks=1"]}):
            with self.subTest(given=given), self.assertRaises(SystemExit):
                bench.resolve(plan, options(**given), SPECS, ORDER)
        with tempfile.TemporaryDirectory() as folder:
            for text in ("{", "[]", '{"format": "other"}', json.dumps({"format": bench.FORMAT, "test": []})):
                path = Path(folder) / "plan.json"
                path.write_text(text)
                with self.subTest(text=text), self.assertRaises(SystemExit):
                    bench.load_plan(str(path))


def profile(results):
    return {"format": "card", "aircraft": "plane", "name": "A <b>Plane</b>", "mass_kg": 2.0, "wing_area_m2": 0.4, "span_m": 1.5,
            "backend": {"actual": {"backend": "native"}}, "results": results}


def edge(direction, aileron, rudder):
    return {"case": direction, "direction": direction, "throttle": 1.0, "sustained": True, "vertical_speed_mps": 0.0,
            "aileron_stick": aileron, "rudder_stick": rudder, "elevator_stick": 0.05}


class ReportTests(unittest.TestCase):
    def write(self, results, lang="en"):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        out = Path(folder.name)
        (out / "plane").mkdir()
        (out / "plane/profile.json").write_text(json.dumps(profile(results)))
        (out / "run.json").write_text(json.dumps({"card": "card", "commit": "abc", "aircraft": {"plane": {}}}))
        character.write(out, lang)
        return out, json.loads((out / "report.json").read_text())["aircraft"][0]

    def test_invalid_results_are_absent_and_listed(self):
        for lang in ("en", "es"):
            out, facts = self.write({"stall_power_off": {"valid": True, "metrics": {"stall_speed_mps": 10.0, "break_kind": "wing drop or sink", "wing_drop": "left",
                                     "bank_in_first_second_deg": -60.0, "altitude_lost_m": 20.0}},
                                     "vmax": {"valid": False, "metrics": {"max_level_speed_kmh": 999.0}, "notes": ["still <accelerating>"]}}, lang)
            self.assertEqual(facts["stall_kmh"], 36.0)
            self.assertIsNone(facts["top_kmh"])
            self.assertEqual(facts["missing"][0]["test"], "vmax")
            page = (out / "report.html").read_text()
            self.assertNotIn("{{", page)
            self.assertNotIn("<b>Plane", page)
            self.assertNotIn("<accelerating>", page)
            self.assertNotIn("999", page)
            self.assertIn("60°", (out / "report.md").read_text())

    def test_knife_edge_mix_removes_what_both_sides_share(self):
        # Torque asks for +0.2 of aileron on both sides; the rudder asks for 0.1 against each side.
        _, facts = self.write({"knife_edge": {"valid": True, "table": [edge("right", 0.3, -0.5), edge("left", 0.1, 0.5)]}})
        self.assertAlmostEqual(facts["knife_roll_mix"], -20.0)
        self.assertAlmostEqual(facts["knife_pitch_mix"], 10.0)

    def test_numbers_in_both_languages(self):
        self.assertEqual(character.num(1234.5, 1), "1,234.5")
        self.assertEqual(character.num(1234.5, 1, "es"), "1\u202f234,5")
        self.assertEqual(character.num(-0.01, 1), "0.0")
        self.assertEqual(character.num(float("nan")), "–")


class CompareTests(unittest.TestCase):
    def test_other_parameters_are_refused_unless_allowed(self):
        with tempfile.TemporaryDirectory() as folder:
            for name, height in (("a", 1200.0), ("b", 900.0)):
                target = Path(folder) / name / "plane"
                target.mkdir(parents=True)
                (target / "profile.json").write_text(json.dumps(profile({"dive": {"valid": True, "metrics": {}, "params": {"altitude_m": height}}})))
            args = ["compare.py", f"{folder}/a", f"{folder}/b"]
            for extra, code in (([], "plane: dive flew"), (["--allow-parameter-change"], 0)):
                with mock.patch.object(sys, "argv", args + extra), contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as result:
                    compare.main()
                self.assertTrue(result.exception.code == code or str(result.exception.code).startswith(str(code)))


if __name__ == "__main__":
    unittest.main()
