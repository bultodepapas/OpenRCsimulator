import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from PIL import Image

from fin_noise import COUNTS, PATTERNS, compare, metrics


class FinNoise(unittest.TestCase):
    def test_capture_must_match_the_recorded_setup_and_files(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            folder = root / "fin"
            folder.mkdir()
            (root / "engine.json").write_text(json.dumps(dict(sha256="editor")))
            Image.new("RGB", (1920, 1080), "white").save(folder / "baseline_0.png")
            png = (folder / "baseline_0.png").read_bytes()
            report = dict(step="F.1", stable=True, field="club_field", engine="editor",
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
            path = folder / "result.json"
            path.write_text(json.dumps(report))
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
