"""Offline regression checks for GPU sensor summaries and main-loop attribution."""
from __future__ import annotations

import contextlib
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest

import analysis
import frame_phases
import hardware
from runner import write_json
import test_frame_phases
import test_godtest
import test_monitoring
import tour_report


class GpuSensorTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.path = Path(temporary.name)
        self.fixture = test_monitoring.MonitoringTests()
        self.fixture._resources(self.path)
        self.gpu = self.fixture._gpu(self.path)
        self.devices = [s["backends"][0]["devices"][0] for s in self.gpu["samples"]]
        self.recorded = self.gpu["summary_by_device"]["fixture:device"]["metrics"]

    def reduce(self, *, complete=True):
        write_json(self.path / "gpu.json", self.gpu)
        _, gpu, monitoring = analysis.hardware_report(self.path, self.fixture._receipt(self.path), True)
        self.assertEqual(monitoring["complete"], complete, monitoring["issues"])
        return gpu

    def html(self, gpu):
        return tour_report._html({"data": "valid", "coverage": "complete", "performance": "screen",
                                  "issues": [], "repeat_summaries": [], "cases": [{"number": 1, "gpu": gpu}]},
                                 self.path)

    def test_optional_sensors_are_recomputed_even_when_summaries_are_missing_or_wrong(self):
        for index, device in enumerate(self.devices):
            values = {"power_w": 0, "memory_used_bytes": (index+1) * 1048576,
                      "temperature_c": -5 if index == 0 else None, "graphics_clock_mhz": 300 + 100*index}
            device["metrics"].update(values)
            device["metric_status"].update({k: "available" if v is not None else "unsupported"
                                            for k, v in values.items()})
        self.recorded.update(temperature_c={"max": 999}, power_w=None, memory_used_bytes={"max": 7})
        gpu = self.reduce()
        summary = gpu["summary_by_device"]["fixture:device"]["metrics"]
        self.assertEqual(set(summary), set(hardware.METRICS))
        self.assertEqual(summary["power_w"]["max"], 0)
        self.assertEqual(summary["graphics_clock_mhz"]["mean"], 350)
        self.assertEqual(summary["memory_used_bytes"]["max"], 2097152)
        self.assertEqual(summary["temperature_c"], {"count": 1, "min": -5, "max": -5, "mean": -5,
                                                   "status_counts": {"available": 1, "unsupported": 1}})
        page = self.html(gpu)
        self.assertIn("-5.00 (1/2 samples)", page)
        self.assertNotIn("999.00", page)
        self.assertIn("<td>2.00</td>", page)

    def test_unbacked_and_invalid_optional_sensors_remain_unavailable(self):
        self.recorded.update(temperature_c=None, power_w={"max": 999}, memory_used_bytes={"max": True})
        for device in self.devices:
            invalid = {"memory_utilization_pct": 101, "graphics_clock_mhz": -1, "temperature_c": -274,
                       "renderer_utilization_pct": True, "memory_used_bytes": 1.5, "memory_total_bytes": 2**63}
            device["metrics"].update(invalid)
            device["metric_status"].update(dict.fromkeys(invalid, "available"))
            device["metric_status"]["tiler_utilization_pct"] = []
        gpu = self.reduce()
        summary = gpu["summary_by_device"]["fixture:device"]["metrics"]
        for name in hardware.METRICS:
            if name != "gpu_utilization_pct":
                self.assertEqual(summary[name]["count"], 0)
                self.assertIsNone(summary[name]["max"])
        self.assertEqual(summary["power_w"]["status_counts"], {"missing": 2})
        self.assertEqual(summary["temperature_c"]["status_counts"], {"invalid": 2})
        self.assertNotIn("999.00", self.html(gpu))

    def test_partial_or_malformed_summary_cannot_crash_html_or_publish_unchecked_fields(self):
        self.gpu["status"] = "partial"
        self.recorded.update(temperature_c=None, memory_used_bytes="malformed", power_w={"max": 999})
        self.assertIn("unavailable", self.html(self.gpu))
        self.assertEqual(self.reduce(complete=False)["summary_by_device"], {})


class PhaseDiagnosticTests(unittest.TestCase):
    @staticmethod
    def row(render, physics=0):
        row = test_frame_phases._row(render + physics, {"render": render, "physics": physics}, 1)
        row["wall_usec"] = row.pop("_wall")
        return row

    def test_no_contrast_ties_and_no_slow_frames_have_no_unique_leader(self):
        for rows, status, leaders in (([self.row(50000)] * 5, "no_contrast", []),
                                      ([self.row(5000, 5000), self.row(12000, 12000)], "tie", ["render", "physics"]),
                                      ([self.row(10000)], "no_slow_frames", [])):
            with self.subTest(status=status):
                result = frame_phases.summarize(rows)
                group = result["slow"][0]
                self.assertIsNone(group["largest_excess"])
                self.assertEqual(group["largest_excess_status"], status)
                self.assertEqual(group["largest_excess_phases"], leaders)
                page = frame_phases.render_text([dict(result, case="run", phase="flight", phase_index=3,
                                                      stream_integrity="verified")])
                self.assertNotIn("largest excess in tail_process", page)

    def test_invalid_subintervals_cannot_cancel_each_other(self):
        for bad in (-4, 0.1, True):
            with self.subTest(bad=bad):
                row = self.row(10000)
                row.update(phase_physics_usec=bad, phase_render_usec=10000-int(bad))
                with self.assertRaisesRegex(ValueError, "phase_physics_usec"):
                    frame_phases.summarize([row])

    def cli(self, root, *extra):
        stdout, stderr = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            code = frame_phases.main([str(root), "--json", *extra])
        return code, stdout.getvalue(), stderr.getvalue()

    def test_public_cli_requires_checked_stream_but_old_streams_can_lack_phase_channels(self):
        with tempfile.TemporaryDirectory() as folder:
            run = Path(folder) / "run"
            test_godtest.artifacts(run)
            code, out, err = self.cli(run)
            self.assertEqual(code, 0, err)
            [phase] = json.loads(out)
            self.assertEqual(phase["stream_integrity"], "verified")
            self.assertEqual(phase["phase_metrics"], "absent")
            (run / "frametimes.json").unlink()
            self.assertEqual(self.cli(run)[:2], (2, ""))
            [legacy] = frame_phases.analyse(run)
            self.assertEqual(legacy["stream_integrity"], "unverified_missing_receipt")

    def test_verified_stream_keeps_healthy_phase_values_and_strict_boundary(self):
        with tempfile.TemporaryDirectory() as folder:
            run = Path(folder) / "run"
            frames = test_godtest.artifacts(run)
            stream = run / frame_phases.STREAM_NAME
            records = [json.loads(line) for line in stream.read_text().splitlines()]
            for offset, wall in enumerate(records[1]["wall_usec"]):
                for key, value in self.row(wall - 1000, 1000).items():
                    if key in frame_phases.SPLIT_FIELDS or key == "phase_valid":
                        records[1]["metrics"].setdefault(key, []).append(value)
            raw = b"".join((json.dumps(record) + "\n").encode() for record in records)
            stream.write_bytes(raw)
            frames["stream"].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
            write_json(run / "frametimes.json", frames)
            code, out, err = self.cli(run, "--slow-ms", "16")
            self.assertEqual(code, 0, err)
            [result] = json.loads(out)
            self.assertEqual(result["valid"], 2)
            [group] = result["slow"]
            self.assertEqual(group["frames"], 1)
            self.assertEqual(group["largest_excess"], "render")
            self.assertEqual(group["largest_excess_status"], "unique")
            self.assertEqual(group["excess_mean_ms"]["render"], .5)

    def test_interrupted_or_altered_stream_cannot_emit_even_prior_suite_results(self):
        for fault in ("trailer", "hash", "sequence", "short_array"):
            with self.subTest(fault=fault), tempfile.TemporaryDirectory() as folder:
                suite = Path(folder)
                test_godtest.artifacts(suite / "a")
                run = suite / "b"
                frames = test_godtest.artifacts(run)
                stream = run / frame_phases.STREAM_NAME
                records = [json.loads(line) for line in stream.read_text().splitlines()]
                if fault == "trailer":
                    records.pop()
                elif fault == "hash":
                    frames["stream"]["sha256"] = "0" * 64
                    write_json(run / "frametimes.json", frames)
                elif fault == "sequence":
                    records[1]["sequence"] = 2
                elif fault == "short_array":
                    records[1]["metrics"]["phase_index"].pop()
                stream.write_bytes(b"".join((json.dumps(record) + "\n").encode() for record in records))
                code, out, err = self.cli(suite)
                self.assertEqual((code, out), (2, ""))
                self.assertIn("frame_phases:", err)

    def test_invalid_thresholds_have_a_controlled_failure(self):
        with tempfile.TemporaryDirectory() as folder:
            run = Path(folder) / "run"
            test_godtest.artifacts(run)
            for threshold in ("nan", "inf", "0", "-1"):
                self.assertEqual(self.cli(run, "--slow-ms", threshold)[:2], (2, ""))


if __name__ == "__main__":
    unittest.main()
