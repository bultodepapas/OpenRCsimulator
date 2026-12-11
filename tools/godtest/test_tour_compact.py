"""Offline tests for the compact tour summaries, built on the generated tour-suite fixture."""
from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
import hashlib
import io
import json
from pathlib import Path
import platform
import tempfile
import unittest

from analysis import report
from frame_drops import SPLITS
from runner import read_json, write_json
import test_tour_report
import tour_compact


def add_phase_metrics(case: Path):
    frames = read_json(case / "frametimes.json")
    stream = case / frames["stream"]["file"]
    rows = [json.loads(line) for line in stream.read_text().splitlines()]
    for row in rows[1:-1]:
        count, metrics = row["frames"], row["metrics"]
        metrics.update(phase_valid=[1] * count, phase_physics_usec=[3000] * count, phase_ticks=[3] * count,
                       phase_render_usec=[wall - 3000 for wall in row["wall_usec"]], phase_tick_max_usec=[500] * count,
                       phase_tick_scripts_usec=[100] * count, phase_drawn=[1] * count,
                       memory_static_bytes=[2 * 1048576] * count, resource_count=[7] * count,
                       render_texture_memory_bytes=[3 * 1048576] * count)
        metrics.update({f"phase_{key}_usec": [0] * count for key in tour_compact.frame_phases.DURATIONS
                        if key not in ("physics", "render")})
    raw = b"".join((json.dumps(item) + "\n").encode() for item in rows)
    stream.write_bytes(raw)
    frames["stream"].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
    write_json(case / "frametimes.json", frames)


def run(*args):
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        status = tour_compact.main([str(arg) for arg in args])
    return status, out.getvalue(), err.getvalue()


class TourCompactTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.suite, index = test_tour_report.fixture(self.root)
        test_tour_report.add_monitors(self.suite, index)
        self.cases = [Path(entry["run_dir"]) for entry in index["cases"]]
        add_phase_metrics(self.cases[0])
        for case in self.cases:
            write_json(case / "report.json", report(case, write=False))

    def summary(self):
        return tour_compact.summarize(self.suite, "host", "label", "abc")

    def test_summary_keys_and_values(self):
        before = {p: p.read_bytes() for p in self.suite.rglob("*") if p.is_file()}
        data = self.summary()
        self.assertEqual(list(data), ["host", "label", "source", "cases"])
        self.assertEqual(len(data["cases"]), 3)
        self.assertEqual([c["aircraft"] for c in data["cases"]], list(tour_compact.ORDER))
        case = data["cases"][0]
        self.assertEqual(sorted(case), sorted(["aircraft", "backend", "case", "coverage", "data", "performance", "overall", "phases",
            "loading", "cpu_percent_mean", "cpu_percent_peak", "cpu_seconds", "rss_peak_mib", "threads_peak", "observer_usec"]))
        self.assertEqual((case["backend"], case["data"], case["cpu_percent_peak"], case["threads_peak"]), ("native", "valid", 48, 4))
        self.assertAlmostEqual(case["rss_peak_mib"], 150 / 1048576)
        self.assertEqual(case["overall"]["frames"], 33)
        self.assertEqual([row["phase"] for row in case["loading"]][0], "0-0-startup")
        phase = case["phases"][5]
        self.assertEqual(phase["phase"], "0-5-runway_circuit")
        self.assertEqual((phase["frames"], phase["p50_ms"], phase["max_ms"]), (3, 16.0, 20.0))
        self.assertEqual((phase["render_ms"], phase["physics_ms"], phase["physics_per_tick_ms"], phase["ticks_per_frame"]),
                         (phase["render_ms"], 3.0, 1.0, 3))
        self.assertEqual((phase["tick_max_ms"], phase["tick_scripts_ms"], phase["resources"]), (0.5, 0.1, 7))
        self.assertEqual((phase["static_mem_mib"], phase["texture_mem_mib"]), (2.0, 3.0))
        self.assertEqual(before, {p: p.read_bytes() for p in self.suite.rglob("*") if p.is_file()})

    def test_missing_stream_figures_are_null(self):
        phase = self.summary()["cases"][1]["phases"][5]
        for key in ("render_ms", "physics_ms", "physics_per_tick_ms", "process_ms", "ticks_per_frame", "tick_max_ms",
                    "tick_scripts_ms", "resources", "static_mem_mib", "texture_mem_mib", "sim_max_lag_s", "sim_worst_window"):
            self.assertIsNone(phase[key], key)
        self.assertEqual(phase["frames"], 3)
        (self.cases[1] / "frametimes.json").unlink()
        self.assertIsNone(self.summary()["cases"][1]["phases"][5]["render_ms"])

    def test_cli_summarize_and_compare(self):
        out = self.root / "summary.json"
        self.assertEqual(run("summarize", self.suite, "--host", "h", "--label", "l", "--source", "s", "--out", out)[0], 0)
        first = json.loads(out.read_text())
        self.assertEqual(first["source"], "s")
        second = json.loads(json.dumps(first))
        second.update(host="h2", label="l2")
        second["cases"][0]["phases"][5]["fps_mean"] = 10.0
        first["cases"][0]["phases"][5]["fps_mean"] = 8.0
        old, new = self.root / "old.json", self.root / "new.json"
        write_json(old, first)
        write_json(new, second)
        status, text, err = run("compare", old, new, "--phase", "runway_circuit")
        self.assertEqual((status, err), (0, ""))
        flight, whole = text.split("## Whole case")
        self.assertEqual(sum(line.startswith("| h") for line in flight.splitlines()), 6)
        self.assertEqual(sum(line.startswith("| h") for line in whole.splitlines()), 6)
        rows = [line for line in flight.splitlines() if line.startswith("| h")]
        self.assertTrue(rows[0].startswith("| h l | Stik | 8.0 | - |"))
        self.assertTrue(rows[1].startswith("| h2 l2 | Stik | 10.0 | +2.0 |"))
        self.assertIn("Avanti", rows[2])
        self.assertEqual(run("summarize", self.root / "nothing", "--host", "h", "--label", "l", "--source", "s")[0], 2)

    def identity(self, case: Path, name="identity.before.json", **fields):
        write_json(case / name, {"commit": "0123456789abcdef" * 2 + "01234567", "status": [], "digest": "d" * 64, "files": {}, **fields})

    def test_write_defaults_and_retained_files(self):
        self.identity(self.cases[0])
        before = {p: p.read_bytes() for p in self.suite.rglob("*") if p.is_file()}
        data = tour_compact.write(self.suite)
        target = self.suite / "tour-compact.json"
        self.assertEqual(sorted(set(p for p in self.suite.rglob("*") if p.is_file()) - set(before)), [target])
        self.assertEqual(before, {p: p.read_bytes() for p in before})
        text = target.read_text()
        self.assertTrue(text.endswith("}\n"))
        self.assertEqual(text, json.dumps(data, indent=1, sort_keys=True) + "\n")
        self.assertEqual((data["host"], data["label"], data["source"]), (platform.node(), "tour", "012345678"))
        self.assertEqual(len(data["cases"]), 3)
        self.assertEqual(tour_compact.write(self.suite, label="other")["label"], "other")

    def test_source_falls_back_and_marks_dirty_trees(self):
        self.assertEqual(tour_compact.write(self.suite)["source"], "unknown")
        self.identity(self.cases[1], "identity.after.json", status=[" M app/x.gd"])
        self.assertEqual(tour_compact.write(self.suite)["source"], "012345678+" + "d" * 8)
        self.identity(self.cases[2], commit=None)
        self.assertEqual(tour_compact.write(self.suite)["source"], "d" * 64)
        self.identity(self.cases[0], commit="abcdef0123456789")
        self.assertEqual(tour_compact.write(self.suite)["source"], "abcdef012")

    def test_cli_defaults_match_write(self):
        self.identity(self.cases[0])
        status, text, err = run("summarize", self.suite)
        self.assertEqual((status, err), (0, ""))
        data = json.loads(text)
        self.assertEqual((data["host"], data["label"], data["source"]), (platform.node(), "tour", "012345678"))
        status, text, _ = run("summarize", self.suite, "--host", "h", "--label", "l", "--source", "s")
        self.assertEqual([json.loads(text)[key] for key in ("host", "label", "source")], ["h", "l", "s"])

    def test_zero_delta_has_no_sign(self):
        self.assertEqual(tour_compact.delta(5.0, 5.0), "0.0")
        self.assertEqual(tour_compact.delta(5.04, 5.0), "0.0")
        self.assertEqual(tour_compact.delta(4.96, 5.0), "0.0")
        self.assertEqual((tour_compact.delta(6.0, 5.0), tour_compact.delta(4.0, 5.0), tour_compact.delta(None, 5.0)), ("+1.0", "-1.0", "-"))

    def test_write_without_reports_raises(self):
        empty = self.root / "empty"
        empty.mkdir()
        with self.assertRaises(ValueError):
            tour_compact.write(empty)
        self.assertEqual(list(empty.iterdir()), [])


if __name__ == "__main__":
    unittest.main()
