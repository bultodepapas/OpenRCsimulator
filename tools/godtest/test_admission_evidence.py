"""GOD-14e: reducer admission repairs for the external audit's counterexamples (GDT-01/02/03/09/10/18/20, R15)."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

import catalog
from analysis import compare, report
import frame_phases
import godtest
from runner import read_json, write_json
from test_godtest import artifacts, replace_stream


class EvidenceAdmissionTests(unittest.TestCase):
    def test_missing_identity_evidence_is_ineligible_for_reports_and_comparisons(self):
        with tempfile.TemporaryDirectory() as work:
            runs = []
            for name in ("a", "b"):
                path = Path(work) / name
                artifacts(path)
                runs.append(path)
            self.assertEqual(report(runs[0], write=False)["data"], "valid")
            for path in runs:
                execution = read_json(path / "execution.json")
                for key in ("source_changed", "engine_command_verified", "engine_files", "engine_files_changed"):
                    execution.pop(key, None)
                write_json(path / "execution.json", execution)
            result = report(runs[0], write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertIn("source identity evidence is missing", result["issues"])
            self.assertTrue(any(issue.startswith("engine identity evidence is missing") for issue in result["issues"]))
            comparison = compare(runs[0], runs[1], "startup")
            self.assertFalse(comparison["eligible"])
            self.assertIn("baseline: ineligible artifacts", comparison["reasons"])
            self.assertIn("engine executable identity differs or is unavailable", comparison["reasons"])

    def test_stream_phases_without_runtime_records_or_with_regressions_are_ineligible(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "run"
            frames = artifacts(path)
            replace_stream(path, frames, [50_000] * 6, [0, 0, 1, 1, 0, 0])
            runtime = read_json(path / "runtime.json")
            runtime["phases"][0].update(end_usec=1_300_000, wall_seconds=0.3)
            write_json(path / "runtime.json", runtime)
            result = report(path, write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertTrue(any(issue.startswith("frame phase chronology is inconsistent") for issue in result["issues"]))
            self.assertIn("frame samples are assigned to phases without a runtime record: 1", result["issues"])
            self.assertFalse(compare(path, path, "startup")["eligible"])

    def test_phase_duration_must_agree_with_its_event_bounds(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "run"
            artifacts(path)
            runtime = read_json(path / "runtime.json")
            runtime["phases"][0]["wall_seconds"] = 6.0  # bounds span 33 ms
            write_json(path / "runtime.json", runtime)
            result = report(path, write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertIn("phase duration disagrees with its event bounds: 0-0-startup", result["issues"])
            runtime["phases"][0].update(wall_seconds=0.033, end_usec="late")
            write_json(path / "runtime.json", runtime)
            self.assertIn("invalid phase event bounds: 0-0-startup", report(path, write=False)["issues"])

    def test_malformed_phase_records_yield_an_ineligible_report_instead_of_a_crash(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "run"
            artifacts(path)
            self.assertEqual(report(path)["data"], "valid")
            runtime = read_json(path / "runtime.json")
            runtime["phases"] = [None]
            write_json(path / "runtime.json", runtime)
            result = report(path, write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertIn("invalid phase result", result["issues"])
            with contextlib.redirect_stdout(io.StringIO()) as out, contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(godtest.main(["report", str(path)]), 1)
            self.assertEqual(json.loads(out.getvalue())["data"], "ineligible")
            self.assertEqual(read_json(path / "report.json")["data"], "valid")  # retained files untouched without --rebuild

    def test_software_renderer_keeps_valid_data_and_prints_the_qualification_gap(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "run"
            artifacts(path)
            runtime = read_json(path / "runtime.json")
            runtime["identity"]["diagnostics"]["adapter_name"] = "llvmpipe (LLVM 15.0.7, 256 bits)"
            write_json(path / "runtime.json", runtime)
            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(godtest.main(["report", "--brief", str(path)]), 0)
            self.assertIn("RESULT   PASS", out.getvalue())
            self.assertIn("PERF     not qualified: software renderer cannot qualify target-GPU performance: llvmpipe", out.getvalue())
            summary = read_json(path / "summary.json") if (path / "summary.json").is_file() else None
            self.assertIsNone(summary)  # report never writes without --rebuild

    def test_fixed_wing_flight_requires_a_matching_loaded_aircraft_identity(self):
        with tempfile.TemporaryDirectory() as work:
            for damage in ("missing", "model", "requested"):
                path = Path(work) / damage
                artifacts(path)
                runtime = read_json(path / "runtime.json")
                runtime["phases"][0].update(name="loading", id="0-0-loading")
                if damage == "missing":
                    del runtime["identity"]["flight_aircraft"]
                else:
                    runtime["identity"]["flight_aircraft"][damage] = "extra-300-electric"
                write_json(path / "runtime.json", runtime)
                result = report(path, write=False)
                self.assertIn("flight aircraft identity differs from the selected vehicle or is missing", result["issues"], damage)
                self.assertEqual(result["coverage"], "partial")
            path = Path(work) / "startup-only"
            artifacts(path)
            runtime = read_json(path / "runtime.json")
            del runtime["identity"]["flight_aircraft"]
            write_json(path / "runtime.json", runtime)
            self.assertEqual(report(path, write=False)["data"], "valid")  # no flight was loaded

    def test_every_suite_report_checks_its_roster(self):
        with tempfile.TemporaryDirectory() as work:
            suite = Path(work)
            manifest = catalog.scenario("startup", {"headless": True})
            run = suite / "001-startup"
            artifacts(run, rendered=False)
            case = {"run_dir": str(run), "scenario": "startup", "aircraft": manifest["aircraft"]}
            index = {"format": "openrc-godtest-suite-v1", "suite": "quick", "complete": True,
                     "planned_cases": [manifest], "cases": [case]}
            write_json(suite / "suite.json", index)
            with contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(godtest.main(["report", "--brief", str(suite)]), 0)
            self.assertIn("SUITE    PASS", out.getvalue())
            for damage in ("duplicate", "extra_plan", "other_aircraft"):
                broken = dict(index)
                if damage == "duplicate":
                    broken["cases"] = [case, case]
                    broken["planned_cases"] = [manifest, manifest]
                elif damage == "extra_plan":
                    broken["planned_cases"] = [manifest, manifest]
                else:
                    broken["cases"] = [dict(case, aircraft="extra-300-electric")]
                write_json(suite / "suite.json", broken)
                with contextlib.redirect_stdout(io.StringIO()) as out:
                    self.assertEqual(godtest.main(["report", "--brief", str(suite)]), 1, damage)
                self.assertIn("SUITE    FAIL", out.getvalue())
                self.assertIn("ROSTER   quick", out.getvalue())
                with contextlib.redirect_stdout(io.StringIO()) as out:
                    self.assertEqual(godtest.main(["report", "--json", str(suite)]), 1, damage)
                self.assertTrue(json.loads(out.getvalue())["roster_problem"])

    def test_frame_phase_diagnostic_marks_an_interrupted_stream(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "run"
            artifacts(path)
            stream = path / frame_phases.STREAM_NAME
            with contextlib.redirect_stdout(io.StringIO()) as out, contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(frame_phases.main([str(path)]), 0)
            self.assertNotIn("UNVERIFIED", out.getvalue())
            lines = stream.read_bytes().splitlines(keepends=True)
            stream.write_bytes(b"".join(lines[:-1]))  # drop the trailer
            with contextlib.redirect_stdout(io.StringIO()) as out, contextlib.redirect_stderr(io.StringIO()) as err:
                self.assertEqual(frame_phases.main([str(path)]), 1)
            self.assertIn("UNVERIFIED stream: frame stream is an interrupted prefix", out.getvalue())
            self.assertIn("integrity checks", err.getvalue())
            with contextlib.redirect_stdout(io.StringIO()) as out, contextlib.redirect_stderr(io.StringIO()):
                frame_phases.main([str(path), "--json"])
            self.assertFalse(json.loads(out.getvalue())[0]["stream_verified"])


if __name__ == "__main__":
    unittest.main()
