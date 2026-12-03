"""Terminal reports must preserve the normal offline evidence gates."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import catalog
import godtest
from runner import write_json
from test_godtest import artifacts
from test_tour_report import fixture


def cli(directory, *options):
    output = io.StringIO()
    with redirect_stdout(output):
        status = godtest.main(["report", *options, str(directory)])
    return status, output.getvalue()


class BriefReportTests(unittest.TestCase):
    def test_single_run_and_incomplete_suite(self):
        with tempfile.TemporaryDirectory() as work:
            suite = Path(work)
            run = suite / "startup"
            artifacts(run, rendered=False)
            status, brief = cli(run, "--brief")
            self.assertEqual(status, 0)
            self.assertIn("flight=not_run", brief)
            self.assertIn("backend=unavailable", brief)
            self.assertIn("rendering=not_requested", brief)
            status, raw = cli(run)
            self.assertEqual(status, 0)
            self.assertEqual(set(json.loads(raw)), {"run_dir", "execution", "data", "coverage",
                                                    "flight", "performance", "issues"})
            write_json(suite / "suite.json", {"suite": "quick", "complete": False,
                       "cases": [{"run_dir": str(run), "flight": "invented"}]})
            status, brief = cli(suite, "--brief")
            self.assertEqual(status, 1)
            self.assertEqual(cli(suite)[0], status)
            self.assertIn("collection_complete=False", brief)
            self.assertIn("flight=not_run", brief)
            self.assertNotIn("invented", brief)

    def test_hover_window_and_failure_reason(self):
        with tempfile.TemporaryDirectory() as work:
            case = dict(run_dir=work, aircraft=catalog.DRONE, scenario="drone-hover", flight="completed",
                        execution="completed", data="valid", coverage="complete", performance="not_qualified",
                        requested_headless=True, rendered=False, rendering={"status": "not_requested"},
                        physics_backend={"backend": "gdscript_reference"}, issues=[], phases=[{
                            "id": "hover", "name": "rotor_hover", "status": "complete",
                            "pilot": {"inside_hover_ticks": 1200, "hover_window_min_agl_m": 1.41,
                                      "hover_window_max_agl_m": 1.56, "hover_window_max_horizontal_m": 0.12,
                                      "hover_window_max_speed_mps": 0.15}}])
            with patch.object(godtest, "report", return_value=case):
                status, brief = cli(work, "--brief")
                self.assertEqual(status, 0)
                for field in ("backend=gdscript_reference", "held 5.00 sim s", "1.41-1.56 m AGL",
                              "max drift 0.12 m", "max speed 0.15 m/s"):
                    self.assertIn(field, brief)
                case.update(coverage="partial", issues=["missing hover evidence"])
                case["phases"].append({"id": "return", "status": "failed", "reason": "timeout"})
                status, brief = cli(work, "--brief")
                self.assertEqual(status, 1)
                self.assertNotIn("held ", brief)
                self.assertIn("return failed: timeout", brief)
                self.assertIn("missing hover evidence", brief)

    def test_tour_reduces_children_and_flags_stale_flight(self):
        with tempfile.TemporaryDirectory() as work:
            suite, index = fixture(Path(work), headless=True)
            status, brief = cli(suite, "--brief")
            self.assertEqual(status, 0)
            self.assertEqual(brief.count("flight=completed"), 3)
            for aircraft in catalog.TOUR_AIRCRAFT:
                self.assertIn(aircraft, brief)
            index["cases"][0]["flight"] = "invented"
            write_json(suite / "suite.json", index)
            status, brief = cli(suite, "--brief")
            self.assertEqual(status, 1)
            self.assertEqual(cli(suite)[0], status)
            self.assertIn("recorded flight is missing or stale", brief)
            self.assertNotIn("invented", brief)


if __name__ == "__main__":
    unittest.main()
