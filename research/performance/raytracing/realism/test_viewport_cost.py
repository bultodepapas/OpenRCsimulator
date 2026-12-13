"""Synthetic V2 receipts. No device measurements."""

import json
import tempfile
import unittest
from pathlib import Path

from viewport_cost import pair


class ViewportCostTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.runs = []
        for i in range(6):
            root = Path(scratch.name) / str(i)
            root.mkdir()
            self.runs.append(root)
            arm, flags = ("candidate", 1736) if i in (1, 2, 5) else ("control", 0)
            n = i // 2 + 1
            receipt = dict(engine_exit=0, stop_reason="completed", driver="test", engine_sha256="fixture",
                           script="/test/v2_viewport_probe.gd", gpu="test", extra_arguments="", gpu_temp_peak_c=40,
                           duration_s=80, started_utc=f"2026-01-01T0{i}:00:00Z")
            trial = dict(adapter="test", flags=flags, scene=dict(fixed_sample_frame=0),
                         samples=2, warmup_us=11_000_000, submission_span_us=61_000_000)
            trial["round"] = n
            (root / "receipt.json").write_text(json.dumps(receipt))
            (root / "result.json").write_text(json.dumps(trial))
            (root / "timings.csv").write_text(
                "round,arm,workload,variant,sample,sample_id,gpu_ms\n" + "".join(
                    f"{n},{arm},r0b-v1-1080-vulkan-4x,{flags},{k},frozen-{k},1.5\n" for k in (1, 2)))

    def test_alternating(self):
        result = pair(self.runs, 2)
        self.assertEqual(result["p95_range_across_rounds"]["candidate_minus_control_ms"], [0, 0])

    def test_diffuse_receiver(self):
        with self.assertRaisesRegex(ValueError, "unexpected receiver"):
            pair(self.runs, 2, strata=True)
        for root in self.runs:
            path = root / "result.json"
            trial = json.loads(path.read_text())
            trial["scene"]["floor_brdf"] = [0.0, 1.0]
            before = trial["flags"]
            trial["flags"] = 4196040 if before else 1736
            path.write_text(json.dumps(trial))
            tape = root / "timings.csv"
            tape.write_text(tape.read_text().replace(
                f"r0b-v1-1080-vulkan-4x,{before},",
                f"r0b-diffuse-1080-vulkan-4x,{trial['flags']},"))
        self.assertEqual(len(pair(self.runs, 2, strata=True)["runs"]), 6)
        with self.assertRaisesRegex(ValueError, "unexpected receiver"):
            pair(self.runs, 2)

    def test_swapped_runs(self):
        with self.assertRaises(ValueError):
            pair(self.runs[::-1], 2)

    def test_duplicate_frame(self):
        path = self.runs[2] / "timings.csv"
        path.write_text(path.read_text().replace("frozen-2", "frozen-1"))
        with self.assertRaisesRegex(ValueError, "unexpected frame"):
            pair(self.runs, 2)

    def test_bad_metadata(self):
        for filename, key, value in [
            ("result", "warmup_us", 9_999_999),
            ("result", "submission_span_us", 59_999_999),
            ("result", "scene", {"fixed_sample_frame": 1}),
            ("receipt", "driver", "other"),
            ("receipt", "stop_reason", "timeout"),
            ("receipt", "started_utc", "2026-01-01T00:00:05Z"),
        ]:
            with self.subTest(key=key):
                path = self.runs[1] / (filename + ".json")
                original = path.read_text()
                path.write_text(json.dumps({**json.loads(original), key: value}))
                with self.assertRaises(ValueError):
                    pair(self.runs, 2)
                path.write_text(original)
