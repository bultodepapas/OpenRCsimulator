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
import phrases

ORDER = bench.card_order()
SPECS = {"dive": {"altitude_m": {"value": 1200.0}, "throttles": {"value": [0.0, 1.0]}}, "roll_feel": {"sticks": {"value": [1.0]}}}


def options(**given):
    return argparse.Namespace(**{"tests": None, "set": None, "aircraft": None, "flaps": None, "battery": None, **given})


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
        declared = []
        for card in ("card_character.gd", "card_practical.gd"):
            source = (HERE / card).read_text(encoding="utf-8")
            table = source[source.index("const PARAMS"):source.index("\n}\n", source.index("const PARAMS"))]
            declared += re.findall(r"^\t(\w+) = \{$", table, re.M)
        self.assertGreater(len(declared), 12)
        self.assertEqual(len(declared), len(set(declared)))
        self.assertLessEqual(set(declared), set(ORDER))

    def test_battery_is_what_a_player_gets_unless_chosen(self):
        for plan, given, wanted in (({}, None, "default"), ({"battery": "ideal"}, None, "ideal"), ({"battery": "ideal"}, "pack", "pack")):
            self.assertEqual(bench.resolve({"tests": ["dive"], **plan}, options(battery=given), SPECS, ORDER)["battery"], wanted)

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
    def write(self, results, lang="en", baseline=None):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        out = Path(folder.name)
        (out / "plane").mkdir()
        (out / "plane/profile.json").write_text(json.dumps(profile(results)))
        (out / "run.json").write_text(json.dumps({"card": "card", "commit": "abc", "aircraft": {"plane": {}}}))
        character.write(out, lang, baseline)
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

    def test_every_sentence_has_a_place_in_the_report(self):
        source = (HERE / "phrases.py").read_text(encoding="utf-8")
        said = set(re.findall(r'\bsay\("([^"]+)", "', source))
        self.assertEqual(said, {topic for group in phrases.GROUPS for topic in group[3]})

    def test_rudder_bank_does_not_jump_at_180_degrees(self):
        # Right rudder rolled it right through 210 degrees; the recorded bank reads -150.
        table = [{"case": side, "direction": side, "bank_after_2_75_s_deg": -bank, "peak_roll_rate_dps": rate, "max_sideslip_deg": 20.0}
                 for side, bank, rate in (("right", 150.0, 90.0), ("left", -150.0, -90.0))]
        _, facts = self.write({"rudder_step": {"valid": True, "table": table}})
        self.assertAlmostEqual(facts["rudder"]["bank"], 210.0)
        table[0].update(bank_after_2_75_s_deg=-20.0, peak_roll_rate_dps=8.0) # a small adverse bank keeps its sign
        table[1].update(bank_after_2_75_s_deg=20.0, peak_roll_rate_dps=-8.0)
        _, facts = self.write({"rudder_step": {"valid": True, "table": table}})
        self.assertAlmostEqual(facts["rudder"]["bank"], -20.0)

    def test_endurance_uses_the_reserve_that_was_flown(self):
        rows = [{"case": case, "speed_mps": v, "minutes": m, "range_km": v * m * 0.06, "use_per_minute": u} for case, v, m, u in (("1.3Vs", 10.0, 60.0, 30.0), ("full_throttle", 30.0, 5.0, 360.0))]
        out, facts = self.write({"endurance": {"valid": True, "metrics": {"source": "battery"}, "params": {"reserve": 0.3}, "table": rows}})
        self.assertEqual((facts["endurance_min"], facts["full_min"], facts["endurance"]["ratio"]), (60.0, 5.0, 12.0))
        self.assertIn("30 % in reserve", (out / "report.md").read_text())

    def test_hover_keeps_the_torque_rate_only_with_a_wake_over_the_wing(self):
        for wake in (True, False):
            metrics = {"held": True, "throttle": 0.5, "aileron_stick": 0.4, "time_held_s": 15.0, "torque_roll_dps": -200.0, "wake_over_wing": wake}
            out, _ = self.write({"hover": {"valid": True, "metrics": metrics}})
            self.assertEqual("200°" in (out / "report.md").read_text(), wake)

    def test_an_elevator_that_runs_out_is_not_called_the_wings_limit(self):
        for kind, title in (("elevator limit (mush)", "What sets its slowest speed"), ("wing drop or sink", "Why it stalls there")):
            out, _ = self.write({"stall_power_off": {"valid": True, "metrics": {"stall_speed_mps": 10.0, "break_kind": kind, "bank_in_first_second_deg": 1.0, "altitude_lost_m": 5.0}}})
            self.assertIn(title, (out / "report.md").read_text())

    def test_the_tight_turn_names_only_what_was_measured(self):
        def turn(bank, held, speed, load):
            return {"case": f"{bank}deg", "bank_deg": bank, "held": held, "speed_mps": speed, "load_factor_g": load, "bank_held_deg": bank, "radius_m": 30.0 - bank / 10.0}
        stall = {"valid": True, "metrics": {"stall_speed_mps": 10.0, "bank_in_first_second_deg": 5.0, "altitude_lost_m": 10.0}}
        for steeper_held, speed, word in ((True, 30.0, "may turn tighter"), (False, 30.0, "does not tell power from control"), (False, 20.0, "close to its limit")):
            # 75 degrees needs 3.86 g; the wing can give (V/Vs) squared.
            rows = [turn(75.0, True, speed, 3.86)] + ([] if steeper_held else [turn(80.0, False, speed, 5.0)])
            out, _ = self.write({"stall_power_off": stall, "turn_envelope": {"valid": True, "metrics": {}, "table": rows}})
            self.assertIn(word, (out / "report.md").read_text())

    def test_changes_against_an_earlier_run(self):
        def stall(speed):
            return {"stall_power_off": {"valid": True, "metrics": {"stall_speed_mps": speed, "bank_in_first_second_deg": 5.0, "altitude_lost_m": 10.0}}}
        before, _ = self.write(stall(10.0))
        after, facts = self.write(stall(11.0), baseline=before)
        moved = {row[0]: row[1:] for row in facts["changes"]}
        self.assertEqual(moved["Stall, power off"][:2], ["36.0 km/h", "39.6 km/h"])
        self.assertAlmostEqual(moved["Stall, power off"][2], 10.0)
        self.assertNotIn("Mass", moved)
        character.write(after, "es") # --report finds the baseline again
        self.assertIn("Qué cambió", (after / "report.md").read_text())

    def test_numbers_in_both_languages(self):
        self.assertEqual(character.num(1234.5, 1), "1,234.5")
        self.assertEqual(character.num(1234.5, 1, "es"), "1\u202f234,5")
        self.assertEqual(character.num(-0.01, 1), "0.0")
        self.assertEqual(character.num(float("nan")), "–")


class CompareTests(unittest.TestCase):
    def test_shared_aircraft_leaves_the_others_out(self):
        with tempfile.TemporaryDirectory() as folder:
            for name, planes in (("a", ("plane", "other")), ("b", ("plane",)), ("c", ("third",))):
                for plane in planes:
                    target = Path(folder) / name / plane
                    target.mkdir(parents=True)
                    (target / "profile.json").write_text(json.dumps(profile({"dive": {"valid": True, "metrics": {}}})))
            for candidate, extra, code in (("b", [], 1), ("b", ["--shared-aircraft"], 0), ("c", ["--shared-aircraft"], "the two runs share no aircraft")):
                args = ["compare.py", f"{folder}/a", f"{folder}/{candidate}", "--fail-on-change", *extra]
                with self.subTest(candidate=candidate, extra=extra), mock.patch.object(sys, "argv", args), contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as result:
                    compare.main()
                self.assertEqual(result.exception.code, code)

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
