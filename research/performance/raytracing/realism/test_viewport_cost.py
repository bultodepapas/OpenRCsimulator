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

    def club_inputs(self):
        for root in self.runs:
            metadata = root / "receipt.json"
            receipt = json.loads(metadata.read_text())
            receipt["script"] = "/test/v2_club_probe.gd"
            metadata.write_text(json.dumps(receipt))
            path = root / "result.json"
            trial = json.loads(path.read_text())
            trial["scene"].update(output=[1920, 1080], scale=1.0, msaa=4, seed="VQ-RTL", time=1.5,
                                  model="stik", camera="pilot")
            full = bool(trial["flags"])
            flags = 3389128 if full else 0
            state = dict(active=full, controller=full, pending_builds=0, debug_flags=flags, samples=16,
                         ambient_samples=4, specular_samples=1, specular_range=100, textured_instances=5,
                         lit_instances=10, tlas_instances=15 if full else 0, surface_table_bytes=0,
                         video_memory_estimate_peak=1234)
            trial.update(before=state, after=state, flags=flags)
            path.write_text(json.dumps(trial))
            tape = root / "timings.csv"
            tape.write_text(tape.read_text().replace("r0b-v1-1080", "club-stik-14m-1080").replace(
                ",1736,", ",3389128,"))
            (root / "memory.csv").write_text("time,512,35,50\n" * 160)

    def test_water_ownership(self):
        self.club_inputs()
        for root in self.runs:
            metadata = root / "receipt.json"
            metadata.write_text(metadata.read_text().replace("v2_club_probe", "v2_lake_probe"))
            path = root / "result.json"
            trial = json.loads(path.read_text())
            args = ("--capture --scripted --t=1.5 --aircraft=jensen-das-ugly-stik-60 --lake_target=level "
                    "--rt=full --rt_field=on --rt_specular_range=100 --rt_apertures=on --engine_shadows "
                    "--time-of-day=08:00 --rt_quality=high").split()
            trial["scene"]["lighting"] = dict(arguments=args, sun="abc", color="def", energy=2, shadows=True, wind="0")
            traced = bool(trial["flags"])
            flags = 3389128 if traced else 3389128 & ~32768
            for key in ("before", "after"):
                water = dict(requested="" if traced else "planar", mode="probe" if traced else "planar",
                             capture_size_at_report=[0, 0] if traced else [960, 540], planar_active_at_report=not traced)
                trial[key].update(active=True, controller=True, debug_flags=flags, frame_index=0,
                                  tlas_instances=15, water=water)
            tape = root / "timings.csv"
            tape.write_text(tape.read_text().replace("club-stik-14m", "club-stik-water-owner")
                            .replace(f"vulkan-4x,{trial['flags']},", f"vulkan-4x,{flags},"))
            trial["flags"] = flags
            path.write_text(json.dumps(trial))
        self.assertEqual(len(pair(self.runs, 2, water_owner=True)["runs"]), 6)
        for directory in self.runs[:2]:
            path = directory / "result.json"
            original = path.read_text()
            trial = json.loads(original)
            changed = original.replace("08:00", "09:00")
            path.write_text(changed)
            with self.assertRaisesRegex(ValueError, "lighting|mixed inputs"):
                pair(self.runs, 2, water_owner=True)
            path.write_text(original.replace("abc", "xyz"))
            with self.assertRaisesRegex(ValueError, "mixed inputs"):
                pair(self.runs, 2, water_owner=True)
            water = trial["after"]["water"]
            water["planar_active_at_report"] = not water["planar_active_at_report"]
            path.write_text(json.dumps(trial))
            with self.assertRaisesRegex(ValueError, "owner"):
                pair(self.runs, 2, water_owner=True)
            path.write_text(original)

    def test_field_budget(self):
        self.club_inputs()
        with self.assertRaisesRegex(ValueError, "field budget"):
            pair(self.runs, 2, field_budget="sun")
        for root in self.runs:
            path = root / "result.json"
            trial = json.loads(path.read_text())
            for key in ("before", "after"):
                trial[key].update(field_budget="both", frame_index=0)
            path.write_text(json.dumps(trial))
            tape = root / "timings.csv"
            tape.write_text(tape.read_text().replace("vulkan-4x,", "vulkan-4x-field-both,"))
        result = pair(self.runs, 2, field_budget="both")
        self.assertEqual(result["inputs"]["routes"]["candidate"]["field_budget"], "both")
        with self.assertRaisesRegex(ValueError, "field budget"):
            pair(self.runs, 2, club=True)
        with self.assertRaisesRegex(ValueError, "combined High"):
            pair(self.runs, 2, field_budget="both", reduced=True)
        for value in [1, None]:
            trial["after"]["frame_index"] = value
            path.write_text(json.dumps(trial))
            with self.assertRaisesRegex(ValueError, "sample frame"):
                pair(self.runs, 2, field_budget="both")
        trial["after"]["frame_index"] = 0
        trial["after"]["field_budget"] = "sun"
        path.write_text(json.dumps(trial))
        with self.assertRaisesRegex(ValueError, "field budget"):
            pair(self.runs, 2, field_budget="both")

    def test_club_tapes(self):
        self.club_inputs()
        self.assertEqual(pair(self.runs, 2, club=True)["runs"][0]["device_peak_mib"], 512)
        with self.assertRaisesRegex(ValueError, "Club scene"):
            pair(self.runs, 2, lake=True)
        with self.assertRaisesRegex(ValueError, "unexpected frame"):
            pair(self.runs, 2, reduced=True)
        with self.assertRaisesRegex(ValueError, "require reduced"):
            pair(self.runs, 2, club=True, ambient=3)
        path = self.runs[0] / "result.json"
        trial = json.loads(path.read_text())
        trial["after"]["tlas_instances"] = 1
        path.write_text(json.dumps(trial))
        with self.assertRaisesRegex(ValueError, "Off retained"):
            pair(self.runs, 2, club=True)

    def check_reduced_club(self, ambient, other):
        self.club_inputs()
        for root in self.runs:
            path = root / "result.json"
            trial = json.loads(path.read_text())
            if trial["flags"]:
                for stage in ("before", "after"):
                    trial[stage].update(samples=4, ambient_samples=ambient)
                path.write_text(json.dumps(trial))
            tape = root / "timings.csv"
            tape.write_text(tape.read_text().replace("vulkan-4x,", f"vulkan-4x-reduced-ambient{ambient},"))
        result = pair(self.runs, 2, reduced=True, ambient=ambient)
        self.assertEqual(result["inputs"]["routes"]["candidate"]["ambient_samples"], ambient)
        with self.assertRaisesRegex(ValueError, "unexpected frame"):
            pair(self.runs, 2, reduced=True, ambient=other)
        path = self.runs[1] / "result.json"
        trial = json.loads(path.read_text())
        trial["after"]["ambient_samples"] = other
        path.write_text(json.dumps(trial))
        with self.assertRaisesRegex(ValueError, "Unexpected Club lighting"):
            pair(self.runs, 2, reduced=True, ambient=ambient)

    def test_two_ambient_rays(self):
        self.check_reduced_club(2, 3)

    def test_three_ambient_rays(self):
        self.check_reduced_club(3, 2)
