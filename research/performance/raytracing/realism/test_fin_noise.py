import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image

from fin_noise import COUNTS, PATTERNS, compare, compare_four_ray, metrics


class FinNoise(unittest.TestCase):
    @staticmethod
    def _capture(root, engine):
        folder = root / "fin"
        folder.mkdir(parents=True)
        (root / "engine.json").write_text(json.dumps(dict(sha256=engine)))
        Image.new("RGB", (1920, 1080), "white").save(folder / "baseline_0.png")
        png = (folder / "baseline_0.png").read_bytes()
        report = dict(step="F.1", stable=True, field="club_field", engine=engine, device="GPU",
                      lighting=dict(mode="astronomical", local_seconds=43200), frames={},
                      admission=dict(route="settings", effective_mode="full", effective_quality="high",
                                     self_test=dict(passed=True)))
        for arm, (ambient, specular) in COUNTS.items():
            for pattern in PATTERNS:
                name = f"{arm}_{pattern}"
                (folder / (name + ".png")).write_bytes(png)
                report["frames"][name] = dict(samples=16, ambient_samples=ambient, specular_samples=specular,
                                              frame_index=pattern, debug_flags=0, tlas_instances=10,
                                              traced_instances=8, pose="fixed", sha256=hashlib.sha256(png).hexdigest())
        checked = folder / "launch"
        checked.mkdir()
        (checked / "engine.log").write_bytes(b"F.1 fin noise 21 frames")
        (checked / "report.json").write_text(json.dumps(dict(
            format="openrc-godot-check v1", ok=True, complete=True, process_exit=0, exit_code=0,
            required_text=["F.1 fin noise 21 frames"], log_sha256=hashlib.sha256(b"F.1 fin noise 21 frames").hexdigest())))
        path = folder / "result.json"
        path.write_text(json.dumps(report))
        return folder, report

    def test_four_ray_trial_requires_identical_controls(self):
        with tempfile.TemporaryDirectory() as temp:
            control, _ = self._capture(Path(temp) / "a", "editor")
            trial, report = self._capture(Path(temp) / "b", "other")
            receipt = trial / "receipt.json"
            run = dict(engine_exit=0, stop_reason="completed", engine_sha256="wrong")
            receipt.write_text(json.dumps(run))
            with self.assertRaisesRegex(ValueError, "runner mismatch"):
                compare_four_ray(control, trial)
            run["engine_sha256"] = "other"
            receipt.write_text(json.dumps(run))
            self.assertEqual(compare_four_ray(control, trial)["luma_shift"], 0)
            with self.assertRaisesRegex(ValueError, "separate"):
                compare_four_ray(control, control)
            for row in report["frames"].values():
                row["pose"] = "moved"
            (trial / "result.json").write_text(json.dumps(report))
            with self.assertRaisesRegex(ValueError, "Changed pose"):
                compare_four_ray(control, trial)
            for row in report["frames"].values():
                row["pose"] = "fixed"
            path = trial / "ambient8_7.png"
            Image.new("RGB", (1920, 1080), "gray").save(path)
            report["frames"]["ambient8_7"]["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
            (trial / "result.json").write_text(json.dumps(report))
            with self.assertRaisesRegex(ValueError, "ambient8_7"):
                compare_four_ray(control, trial)

    def test_four_ray_requires_checked_windows_launch(self):
        with tempfile.TemporaryDirectory() as temp:
            a, _ = self._capture(Path(temp) / "control", "editor")
            b, _ = self._capture(Path(temp) / "trial", "trial")
            (a / "launch/engine.log").write_bytes(b"truncated")
            with self.assertRaisesRegex(ValueError, "checked run mismatch"):
                compare_four_ray(a, b)
            (a / "launch/report.json").unlink()
            with self.assertRaisesRegex(ValueError, "expected one checked launch"):
                compare_four_ray(a, b)

    def test_capture_must_match_the_recorded_setup_and_files(self):
        with tempfile.TemporaryDirectory() as temp:
            folder, report = self._capture(Path(temp), "editor")
            path = folder / "result.json"
            self.assertEqual(compare(folder)["baseline"]["mean_range"], 0)
            for target, key, wrong in [(report, "engine", "other"), (report["admission"], "route", "explicit"),
                                       (report["frames"]["baseline_7"], "pose", "moved"),
                                       (report["frames"]["ambient8_0"], "ambient_samples", 4)]:
                old, target[key] = target[key], wrong
                path.write_text(json.dumps(report))
                with self.assertRaises(ValueError):
                    compare(folder)
                target[key] = old
            path.write_text(json.dumps(report))
            (folder / "baseline_0.png").write_bytes(b"changed")
            with self.assertRaises(ValueError):
                compare(folder)

    def test_static_detail_and_outside_changes_do_not_count(self):
        image = Image.new("RGB", (21, 1), "white")
        image.putpixel((1, 0), (0, 0, 0))
        mask = Image.new("L", image.size, 255)
        mask.putpixel((20, 0), 0)
        changed = image.copy()
        changed.putpixel((20, 0), (0, 0, 0))
        self.assertEqual(metrics([image, changed, image], mask)["mean_range"], 0)
        changed.putpixel((1, 0), (0, 0, 90))
        one = metrics([image, changed, image], mask)
        self.assertEqual((one["pixels"], one["p95_range"], one["above_8"], one["mean_range"]), (20, 0, 1, 4.5))
        third = image.copy()
        third.putpixel((3, 0), (247, 250, 255))
        two = metrics([image, changed, third], mask)
        self.assertEqual((two["p95_range"], two["above_8"]), (8, 1))
