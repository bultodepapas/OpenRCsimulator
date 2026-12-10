"""Regression and end-to-end probes with generated receipts, never benchmark data."""
from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
import hashlib
import io
import json
import os
from pathlib import Path
import tempfile
import unittest

import analysis
import diagnose
import godtest
import test_cpu_loading
import test_local_pace_report
import test_tour_report
from frame_drops import SPLITS, _cadence
from runner import read_json, write_json
from test_godtest import artifacts, replace_stream


def synthetic_case(path, walls=None, *, invalid_partition=False, split=37):
    """Make the documented synthetic periodic example, with an actual v1 stream."""
    walls = walls or ([10_000]*95 + [50_000]) * 8
    test_local_pace_report.flight_artifacts(path, list(range(len(walls))))
    manifest = read_json(path / "manifest.requested.json")
    manifest["id"] = "smoke"
    write_json(path / "manifest.requested.json", manifest)
    write_json(path / "manifest.resolved.json", dict(manifest, output_dir=str(path)))
    frames = read_json(path / "frametimes.json")
    replace_stream(path, frames, walls, [0]*len(walls), split=split)
    stream = path / frames["stream"]["file"]
    rows = [json.loads(line) for line in stream.read_text().splitlines()]
    for row in rows[1:-1]:
        metrics, count = row["metrics"], row["frames"]
        ticks = [round((t-1_000_000)*240/1e6) for t in row["end_usec"]]
        metrics.update(phase_valid=[1]*count, sim_tick=ticks, sim_time_s=[t/240 for t in ticks],
                       paused=[0]*count, crashed=[0]*count)
        metrics.update({key: [0]*count for key in SPLITS})
        metrics["phase_physics_usec"] = [3000]*count
        metrics["phase_ticks"] = [3]*count
        metrics["phase_render_usec"] = [wall-3000 for wall in row["wall_usec"]]
    if invalid_partition:
        rows[1]["metrics"]["phase_render_usec"][2] += 1
    raw = b"".join((json.dumps(item) + "\n").encode() for item in rows)
    stream.write_bytes(raw)
    frames["stream"].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
    write_json(path / "frametimes.json", frames)
    runtime = read_json(path / "runtime.json")
    runtime["phases"][0].update(start_usec=1_000_000, end_usec=1_000_000+sum(walls),
                                wall_seconds=sum(walls)/1e6, start_tick=0, end_tick=ticks[-1], sim_seconds=ticks[-1]/240)
    write_json(path / "runtime.json", runtime)


def invoke(path, *extra):
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        status = godtest.main(["diagnose", str(path), *map(str, extra)])
    return status, out.getvalue(), err.getvalue()


class DiagnoseTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.case = self.root / "synthetic-periodic-hitches"

    def inspect(self, fps=60):
        return diagnose.diagnose(self.case, fps)["cases"][0]

    def test_periodic_hitches_hidden_by_mean_and_no_input_writes(self):
        synthetic_case(self.case)
        (self.case / "report.json").write_text("stale")
        snapshot = {p.name: p.read_bytes() for p in self.case.iterdir()}
        dest = self.root / "review"
        status, out, err = invoke(self.case, "--json", "--out", dest)
        self.assertEqual((status, err), (0, ""), out)
        self.assertEqual(json.loads(out), read_json(dest / "diagnosis.json"))
        value = json.loads(out)["cases"][0]
        self.assertEqual([x["code"] for x in value["findings"]], ["frames.periodic", "frames.over_budget"])
        row = value["hotspots"][0]
        self.assertEqual((row["callback_fps"], row["bursts"], row["over_budget"]), (96, 8, 8))
        self.assertEqual(row["contrast"]["leader"], "render")
        self.assertAlmostEqual(row["excess_ms"], 266.666667)
        self.assertEqual(row["cadence"]["matching_gaps"], 7)
        self.assertEqual(row["worst_burst"]["peak_frame"], 95)
        self.assertIn("render recording", (dest / "diagnosis.html").read_text())
        self.assertEqual(snapshot, {p.name: p.read_bytes() for p in self.case.iterdir()})

    def test_microsecond_quantization_cannot_create_a_false_burst(self):
        for fps in (60, 120, 144):
            ends = [round(i * 1e6 / fps) for i in range(601)]
            path = self.root / str(fps)
            synthetic_case(path, [b-a for a, b in zip(ends, ends[1:])])
            value = diagnose.diagnose(path, fps)["cases"][0]
            self.assertEqual(value["callback_budget"], "observed")
            self.assertEqual(value["hotspots"], [])

    def test_cross_chunk_burst_tie_and_invalid_partition(self):
        synthetic_case(self.case, [10_000]*4 + [35_000, 55_000, 40_000] + [10_000]*6, split=5,
                       invalid_partition=True)
        row = self.inspect()["hotspots"][0]
        self.assertEqual(row["contrast"]["status"], "invalid_partition")
        self.assertIsNone(row["contrast"]["leader"])
        self.assertEqual(row["bursts"], 1)
        self.assertEqual(row["worst_burst"]["last_frame"], 6)
        self.assertEqual(row["worst_burst"]["peak_frame"], 5)
        self.assertEqual(row["worst_burst"]["excess_ms"], 80)
        self.assertEqual(self.inspect(10)["hotspots"], [])

    def test_sustained_overrun_has_no_fake_component_or_cadence(self):
        synthetic_case(self.case, [60_000]*32)
        row = self.inspect()["hotspots"][0]
        self.assertIsNone(row["contrast"]["leader"])
        self.assertEqual(row["contrast"]["slow_mean_ms"]["render"], 57)
        self.assertEqual(row["contrast"]["physics_ms_per_tick"], 1)
        self.assertIsNone(row["cadence"])
        self.assertEqual(row["bursts"], 1)
        self.assertIsNone(_cadence([0, 100_000, 600_000, 1_100_000, 2_500_000, 2_990_000], 6))

    def test_watch_requires_same_engine_time_and_same_phase(self):
        synthetic_case(self.case)
        rows = self.inspect()["hotspots"]
        burst = rows[0]["worst_burst"]
        trigger = dict(end_usec=burst["end_usec"], phase_at_interval_end=rows[0]["phase_id"], kind="stall")
        watch = {"incidents": [{"triggers": [dict(trigger, phase_at_interval_end="other")]},
                               {"triggers": [dict(trigger, end_usec=burst["start_usec"])]},
                               {"triggers": [trigger]}]}
        diagnose._watch_context(watch, rows)
        self.assertEqual([item["incident_position"] for item in rows[0]["watch_overlap"]], [3])

    def test_focus_wait_before_phase_is_unowned(self):
        synthetic_case(self.case)
        runtime = read_json(self.case / "runtime.json")
        runtime["phases"][0]["start_usec"] += 100_000
        write_json(self.case / "runtime.json", runtime)
        result = self.inspect()
        self.assertEqual(result["hotspots"], [])
        self.assertEqual(result["findings"][0]["code"], "phase.unbound")
        self.assertTrue(result["needs_attention"])

    def test_local_slowdown_despite_total_recovery(self):
        ticks = [round(i*1.2) if i <= 500 else 600+round((i-500)*3.6) for i in range(1001)]
        test_local_pace_report.flight_artifacts(self.case, ticks)
        result = self.inspect()
        self.assertEqual(result["findings"][0]["code"], "simulation.pace")
        self.assertEqual(result["hotspots"], [])

    def test_partial_or_corrupt_input_has_no_trusted_hotspots(self):
        synthetic_case(self.case)
        with (self.case / "frametimes.json.frames.jsonl").open("ab") as handle:
            handle.write(b"{}\n")
        result = self.inspect()
        self.assertTrue(result["needs_attention"])
        self.assertEqual(result["hotspots"], [])
        self.assertIsNone(result["stream_sha256"])
        self.assertEqual(invoke(self.case)[0], 1)

    def test_missing_engine_provenance_and_bad_exit_refuse_comparison(self):
        artifacts(self.case)
        path = self.case / "execution.json"
        original = read_json(path)
        for key in ("source_changed", "changed_frozen_files", "engine_command_verified", "engine_files", "engine_files_changed", "shutdown"):
            value = original.copy()
            value.pop(key)
            write_json(path, value)
            self.assertEqual(self.inspect()["data"], "ineligible")
            self.assertFalse(analysis.compare(self.case, self.case, "startup")["eligible"], key)
        for fields in (dict(changed_frozen_files=["app.gd"]), dict(engine_files={}), dict(engine_files={"godot": "bad"})):
            write_json(path, dict(original, **fields))
            self.assertIn("identity.", analysis.compare(self.case, self.case, "startup")["reasons"][0])
        for bad in (None, dict(original["shutdown"], launcher_exit_code=False)):
            write_json(path, dict(original, shutdown=bad))
            self.assertEqual(self.inspect()["data"], "ineligible")

    def test_unknown_and_reentered_phase_ids_disqualify(self):
        frames = artifacts(self.case)
        for ids in ([0, 0, 1, 1], [0, 1, 0, 0]):
            replace_stream(self.case, frames, [8_000]*4, ids, split=2)
            result = analysis.report(self.case, write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertTrue(any("unknown phase" in issue for issue in result["issues"]))
            if ids[-1] == 0:
                self.assertTrue(any("regressed" in issue for issue in result["issues"]))

    def test_headless_and_engine_error_are_not_performance_findings(self):
        artifacts(self.case, rendered=False)
        self.assertEqual(self.inspect()["callback_budget"], "unavailable")
        saved = read_json(self.case / "execution.json")
        saved["log"].update(counts={"error": 1}, diagnostics=[
            dict(severity="error", line=98, message="<script>root()</script>")])
        write_json(self.case / "execution.json", saved)
        dest = self.root / "review"
        status, out, err = invoke(self.case, "--out", dest)
        self.assertEqual(status, 1, err)
        self.assertIn("line 98", out)
        self.assertIn("&lt;script&gt;", (dest / "diagnosis.html").read_text())
        self.assertNotIn("<script>", (dest / "diagnosis.html").read_text())

    def test_loading_receipt_mismatch_separate_from_historical_absence(self):
        test_cpu_loading._loading_case(self.case)
        self.assertEqual(self.inspect()["loading"][1]["product"]["status"], "available")
        (self.case / "events.jsonl").write_bytes(b"")
        self.assertEqual(invoke(self.case)[0], 1)
        execution = read_json(self.case / "execution.json")
        execution.pop("events_sha256")
        write_json(self.case / "execution.json", execution)
        self.assertEqual(invoke(self.case)[0], 0)

    def test_home_growth_excludes_first_visit_warmup_and_missing_cycles(self):
        phases = [dict(name=name, cycle=k, status="complete",
                       engine_counters_at_last_sample={"resource_count": count})
                  for k in range(4) for name, count in (("home", 1), ("loading", 1), ("home", k+2 if k else 9))]
        growth = diagnose._home_growth(phases)
        self.assertEqual(growth[0]["post_warmup"], [3, 4, 5])
        self.assertEqual(diagnose._home_growth(phases[:-1]), [])
        self.assertEqual(diagnose._home_growth(phases[:3]+phases[6:]), [])

    def test_activity_ready_draw_is_nested_in_handoff(self):
        events = test_cpu_loading._loading_case(self.case)[:6]
        phase = events[-1]["data"]
        events[2]["data"] = {}
        events.insert(3, dict(event="activity_ready_draw_observed", data={"drawn": 20},
                              monotonic_usec=events[2]["monotonic_usec"] + 800))
        value = analysis._product_loading(events, phase, {"aircraft": "mt8-bisonte"})
        self.assertEqual(value["ready_to_menu_draw_usec"], 800)
        self.assertEqual(value["menu_draw_to_interactive_usec"], 200)
        self.assertEqual(value["ready_to_interactive_usec"], 1000)
        with self.assertRaises(ValueError):
            analysis._product_loading(events, phase, {"aircraft": "openrc-fpv5-x1"})

    def test_suite_rollup_checks_local_slots_and_keeps_other_cases(self):
        suite, index = test_tour_report.fixture(self.root)
        test_tour_report.add_monitors(suite, index)
        result = diagnose.diagnose(suite)
        self.assertFalse(result["needs_attention"], result["cases"][0]["findings"])
        self.assertEqual(len(result["cases"]), 3)
        self.assertTrue(result["cases"][0]["hardware"]["complete"])
        index["cases"][0]["run_dir"] = index["cases"][1]["run_dir"]
        index["cases"].pop()
        write_json(suite / "suite.json", index)
        result = diagnose.diagnose(suite)
        self.assertTrue(result["needs_attention"])
        self.assertEqual([case["data"] for case in result["cases"]], ["unreadable", "valid", "unreadable"])

    def test_refuse_overwrite_or_output_inside_run_and_bad_fps(self):
        artifacts(self.case)
        for args in (("--out", self.root), ("--out", self.case / "child"), ("--fps", "0"), ("--fps", "1001")):
            self.assertEqual(invoke(self.case, *args)[0], 2)
        self.assertFalse((self.case / "child").exists())

    @unittest.skipUnless(hasattr(os, "mkfifo"), "requires POSIX FIFO")
    def test_non_file_frame_input(self):
        frames = artifacts(self.case)
        frames["stream"]["file"] = "pipe"
        os.mkfifo(self.case / "pipe")
        with self.assertRaises(ValueError):
            analysis.validate_stream(self.case, frames)
