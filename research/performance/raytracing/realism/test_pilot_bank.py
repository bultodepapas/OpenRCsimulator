"""Synthetic controls for the pilot bank reader."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

import numpy as np

import pilot_bank as bank


class PilotBank(unittest.TestCase):
    def setUp(self):
        self.clear = np.full((96, 160, 3), 200, dtype=np.uint8)
        self.field = np.full_like(self.clear, (60, 90, 50))
        self.scene = self.field.copy()
        self.sky = self.clear.copy()
        for view in (self.sky, self.scene):
            view[48, 65:85] = (170, 50, 40)
            view[48, 85:95] = (220, 220, 220)

    def test_swapped_windows_receipt(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            runner = folder / "run"
            runner.mkdir()
            (runner / "engine.log").write_bytes(b"ok")
            (folder / "flight.orfl").write_bytes(b"tape")
            report = dict(arguments=["--capture"], pilot_bank={}, samples=[], engine_sha256="editor",
                          tape_sha256=hashlib.sha256(b"tape").hexdigest())
            checked = dict(format="openrc-godot-check v1", ok=True, complete=True, process_exit=0,
                           exit_code=0, capture_id="one", log_sha256=hashlib.sha256(b"ok").hexdigest(),
                           command=["godot", "--script", "pilot_bank_probe.gd", "--", "--capture"])
            (runner / "report.json").write_text(json.dumps(checked))
            receipt = dict(engine_exit=0, stop_reason="completed", engine_sha256="editor",
                           capture_id="one", script="pilot_bank_probe.gd")
            path = folder / "receipt.json"
            path.write_text(json.dumps(receipt))
            bank.verify_files(folder, report)
            for change in (dict(capture_id="two"), dict(script="other.gd")):
                path.write_text(json.dumps(receipt | change))
                with self.assertRaisesRegex(ValueError, "another capture or script"):
                    bank.verify_files(folder, report)

    def test_separate_red_and_bright_outer_pixels_on_the_same_mask(self):
        data = bank.measure(self.scene, self.field, self.sky, self.clear)
        self.assertEqual(data["width"], 30)
        self.assertEqual(data["red"], dict(pixels=20, trees=20, sky=20))
        self.assertEqual(data["tip"], dict(pixels=6, trees=6, sky=0))

    def test_pale_tip_still_counts_over_trees_when_it_matches_the_sky(self):
        self.sky[48, 85:95] = self.clear[48, 85:95]
        data = bank.measure(self.scene, self.field, self.sky, self.clear)
        self.assertEqual(data["width"], 30)
        self.assertEqual(data["tip"], dict(pixels=6, trees=6, sky=0))

    def test_reject_changed_background_or_clipped_aircraft(self):
        with self.assertRaisesRegex(ValueError, "different field"):
            bank.measure(self.scene, self.field // 2, self.sky, self.clear)
        self.sky[1, 65] = 0
        with self.assertRaisesRegex(ValueError, "clipped"):
            bank.measure(self.scene, self.field, self.sky, self.clear)
