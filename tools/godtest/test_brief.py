"""GOD-14c: the one-screen summary names the earliest decisive failure and never rewrites retained evidence by itself."""
from __future__ import annotations

from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import brief
import godtest
from runner import write_json
from test_godtest import artifacts


def _case(**overrides) -> dict:
    case = dict(run_dir="", scenario="smoke", aircraft="jensen-das-ugly-stik-60", execution="completed", data="valid",
                coverage="complete", flight="completed", performance="not_qualified", requested_headless=True, rendered=False,
                rendering={"status": "not_requested"}, physics_backend={"backend": "native"}, issues=[], metrics={"wall_seconds": 10.0, "frames": 100},
                phases=[{"id": "0-0-startup", "name": "startup", "index": 0, "status": "complete", "reason": "", "wall_seconds": 2.0, "sim_seconds": 0.0,
                         "start_usec": 1000000, "frame_ms": {"p50": 5, "p95": 8, "p99": 9, "max": 300}, "pacing": {"fps_mean": 120.0, "fps_1pct_low": 40.0},
                         "hitches": {"33.333": {"frames": 1}}, "engine_counters_at_last_sample": {"memory_static_bytes": 100 * 1048576, "resource_count": 10, "orphan_node_count": 0}},
                        {"id": "0-1-recover", "name": "recover", "index": 1, "status": "complete", "reason": "", "wall_seconds": 8.0, "sim_seconds": 8.0,
                         "start_usec": 3000000, "frame_ms": {"p50": 6, "p95": 12, "p99": 18, "max": 70}, "pacing": {"fps_mean": 140.0, "fps_1pct_low": 45.0},
                         "hitches": {"33.333": {"frames": 2}}, "engine_counters_at_last_sample": {"memory_static_bytes": 150 * 1048576, "resource_count": 12, "orphan_node_count": 0}}],
                integrity={"slowest_frames": [{"wall_ms": 300.0, "frame": 0, "phase_index": 0, "end_usec": 1300000}, {"wall_ms": 70.0, "frame": 50, "phase_index": 1, "end_usec": 9000000}]},
                loading=[{"phase_id": "0-0-startup", "seconds": 2.0, "target_seconds": 5, "scope": "internal startup to Home"}],
                shutdown={"stopped": True, "forced": False, "launcher_exit_code": 0, "crash": None}, monitoring={"required": False, "complete": False})
    case.update(overrides)
    return case


class RootCauseTests(unittest.TestCase):
    def test_passed_case_has_no_cause_and_shows_insight_lines(self):
        summary = brief.summarize(_case())
        self.assertTrue(summary["passed"])
        self.assertIsNone(summary["root_cause"])
        text = brief.render(summary)
        self.assertIn("RESULT   PASS", text)
        self.assertIn("0-1-recover", text)
        self.assertIn("1.000", text)  # sim/wall of the flight phase
        self.assertIn("HITCHES  300 ms @ 0.3 s in startup (frame 0); 70 ms @ 8.0 s in recover (frame 50)", text)
        self.assertIn("MEMORY   static 100 MB → 150 MB (+50 MB)  resources=12  orphans=0", text)
        self.assertIn("LOADING  0-0-startup 2.0 s (target 5 s)", text)

    def test_cause_order_supervisor_crash_driver_phase_engine_issue(self):
        failed = _case(data="ineligible", coverage="partial", flight="partial", issues=["engine errors recorded", "runtime/data incomplete"],
                       phases=[dict(_case()["phases"][0]), dict(_case()["phases"][1], status="failed", reason="benchmark pilot failed: deadline")])
        runtime = {"execution": "failed", "reason": "simulation fault: nan", "engine_errors": {"first": {"level": "script_error", "phase": "recover", "message": "null instance", "file": "res://x.gd", "line": 7}}}
        execution = {"state": "failed", "failure": "TimeoutError: scenario wall deadline expired", "shutdown": {"crash": {"reason": "signal 11", "script_stack": ["res://a.gd:3"]}}}
        self.assertEqual(brief.root_cause(failed, execution, runtime)["kind"], "supervisor")
        execution["state"] = "runtime_finished"
        cause = brief.root_cause(failed, execution, runtime)
        self.assertEqual(cause["kind"], "crash")
        self.assertIn("signal 11; first frame res://a.gd:3", cause["text"])
        execution["shutdown"]["crash"] = None
        self.assertEqual(brief.root_cause(failed, execution, runtime), {"kind": "driver", "text": "simulation fault: nan", "where": "runtime.json failure_snapshot, events.jsonl"})
        runtime["execution"] = "completed"
        cause = brief.root_cause(failed, execution, runtime)
        self.assertEqual(cause["kind"], "phase")
        self.assertIn("0-1-recover failed: benchmark pilot failed: deadline", cause["text"])
        failed["phases"][1]["status"] = "complete"
        cause = brief.root_cause(failed, execution, runtime)
        self.assertEqual(cause["kind"], "engine_error")
        self.assertIn("script_error during recover: null instance (res://x.gd:7)", cause["text"])
        runtime["engine_errors"] = {}
        self.assertEqual(brief.root_cause(failed, execution, runtime)["text"], "engine errors recorded")

    def test_summary_reads_runtime_snapshot_and_engine_records_from_the_run_directory(self):
        with tempfile.TemporaryDirectory() as work:
            run = Path(work)
            write_json(run / "runtime.json", {"execution": "completed", "failure_snapshot": {"phase": "recover", "tick": 4800, "sim_s": 20.0, "state": [1.0, 2.0, -30.0], "paused": False, "holds": [], "top_screen": ""},
                                              "engine_errors": {"count": 2, "by_level": {"error": 1, "warning": 1}, "first": {"level": "error", "phase": "loading", "message": "missing texture", "file": "res://t.gd", "line": 3},
                                                                "records": [{"level": "error", "phase": "loading", "message": "missing texture", "file": "res://t.gd", "line": 3}]}})
            write_json(run / "execution.json", {"state": "runtime_finished", "launch_to_bridge_s": 12.5, "log": {"counts": {"error": 1, "warning": 1}}, "shutdown": {"crash": None}})
            summary = brief.summarize(_case(run_dir=str(run), data="ineligible", issues=["engine errors recorded"]), run)
            text = brief.render(summary)
            self.assertFalse(summary["passed"])
            self.assertEqual(summary["root_cause"]["kind"], "engine_error")
            self.assertIn("ENGINE   errors=1 warnings=1", text)
            self.assertIn("error in loading: missing texture (res://t.gd:3)", text)
            self.assertIn("AT FAIL  recover tick=4800 sim=20.00 s ned=(1.0,2.0,-30.0) m", text)
            self.assertIn("bridge_ready=12.5 s", text)
            self.assertIn("ISSUES   engine errors recorded", text)  # distinct from the engine-error cause line


class CommandTests(unittest.TestCase):
    def test_report_does_not_rewrite_retained_artifacts_unless_asked(self):
        with tempfile.TemporaryDirectory() as work:
            run = Path(work) / "startup"
            artifacts(run, rendered=False)
            output = io.StringIO()
            with redirect_stdout(output):
                self.assertEqual(godtest.main(["report", "--brief", str(run)]), 0)
            self.assertFalse((run / "report.json").exists())
            self.assertFalse((run / "summary.json").exists())
            self.assertIn("RESULT   PASS", output.getvalue())
            with redirect_stdout(io.StringIO()):
                self.assertEqual(godtest.main(["report", "--rebuild", "--json", str(run)]), 0)
            self.assertTrue((run / "report.json").exists())
            self.assertEqual(json.loads((run / "summary.json").read_text())["format"], "openrc-godtest-summary-v1")

    def test_runs_lists_newest_first_with_verdicts_and_latest_reports_it(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            older, newer = root / "a-run", root / "b-run"
            artifacts(older, rendered=False)
            artifacts(newer, rendered=False)
            write_json(newer / "summary.json", {"scenario": "smoke", "aircraft": "stik", "passed": False, "execution": "failed", "root_cause": {"text": "engine crashed"}})
            import os, time
            os.utime(older, (time.time() - 100, time.time() - 100))
            (root / "stray.txt").write_text("x")
            entries = godtest.list_runs(root)
            self.assertEqual([entry["path"] for entry in entries], [str(newer), str(older)])
            self.assertEqual(entries[0]["root_cause"], "engine crashed")
            self.assertIsNone(entries[1]["passed"])  # never reduced: no report.json or summary.json
            self.assertEqual(entries[1]["scenario"], "startup")
            output = io.StringIO()
            with redirect_stdout(output):
                self.assertEqual(godtest.main(["runs", "--root", str(root)]), 0)
            self.assertIn("FAIL", output.getvalue().splitlines()[0])
            self.assertIn("cause: engine crashed", output.getvalue().splitlines()[0])
            self.assertIn("unreported", output.getvalue().splitlines()[1])
            latest = io.StringIO()
            with mock.patch.object(godtest.runner, "default_output_root", return_value=root), redirect_stdout(latest):
                self.assertEqual(godtest.main(["report", "--latest", "--brief"]), 0)  # reduced again from the retained artifacts
            self.assertIn(str(newer), latest.getvalue())
            with redirect_stdout(io.StringIO()):
                self.assertEqual(godtest.main(["runs", "--root", str(root / "missing")]), 0)


if __name__ == "__main__":
    unittest.main()
