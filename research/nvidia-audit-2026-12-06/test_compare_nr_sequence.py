"""Synthetic CPU tests. No models, game frames, or GPU drivers required."""
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest

import numpy as np
from PIL import Image
from PIL.PngImagePlugin import PngInfo

from compare_nr_sequence import compare


class SequenceTests(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.off, self.on, self.repeat, self.mask = [Path(tmp.name, p) for p in ("off", "on", "repeat", "mask")]
        for folder in (self.off, self.on, self.repeat, self.mask):
            folder.mkdir()
        for i in (9, 10, 11):
            for folder in (self.off, self.on, self.repeat):
                Image.new("RGB", (4, 3), ((i - 9) * 100, 0, 0)).save(folder / f"frame{i}.png")
            mask = Image.new("L", (4, 3))
            mask.putpixel((i - 9, 0), 255)
            mask.save(self.mask / f"frame{i}.png")

    def test_identical_and_numeric_sort(self):
        report = compare(self.off, self.on, self.repeat, self.mask)
        self.assertEqual(report["unchanged_frames"], ["frame9.png", "frame10.png", "frame11.png"])
        self.assertEqual(report["frames"][1]["edit_change_mean_abs_rgb"], 0)
        self.assertFalse(report["repeat_candidates"])
        self.assertIsNone(report["largest_edit_change"])

    def test_constant_edit_has_no_peak(self):
        for i in (9, 10, 11):
            Image.new("RGB", (4, 3), ((i - 9) * 100, 10, 0)).save(self.on / f"frame{i}.png")
        report = compare(self.off, self.on)
        self.assertIsNone(report["largest_edit_change"])
        self.assertFalse(report["unchanged_frames"])

    def test_color_tag_mismatch(self):
        tag = PngInfo()
        tag.add(b"gAMA", struct.pack(">I", 45455))
        Image.new("RGB", (4, 3)).save(self.on / "frame9.png", pnginfo=tag)
        with self.assertRaisesRegex(ValueError, "color metadata"):
            compare(self.off, self.on)

    def test_same_file(self):
        target = self.repeat / "frame10.png"
        target.unlink()
        try:
            target.hardlink_to(self.on / target.name)
        except OSError as exc:
            self.skipTest(str(exc))
        with self.assertRaisesRegex(ValueError, "reused input"):
            compare(self.off, self.on, self.repeat)

    def test_local_change_and_independent_repeat(self):
        frame = self.on / "frame10.png"
        with Image.open(frame) as source:
            image = source.copy()
        image.putpixel((1, 0), (0, 0, 255))
        image.save(frame)
        row = compare(self.off, self.on, self.repeat, self.mask)["frames"][1]
        self.assertEqual(row["protected"]["pixels"], 1)
        self.assertEqual(row["protected"]["max_channel"], 255)
        self.assertEqual(row["repeat_difference"]["changed_pixels"], 1)
        self.assertAlmostEqual(row["edit_change_mean_abs_rgb"], 355 / 36)

    def test_repeated_result(self):
        (self.on / "frame11.png").write_bytes((self.on / "frame10.png").read_bytes())
        report = compare(self.off, self.on)
        self.assertEqual(report["repeat_candidates"], ["frame11.png"])
        self.assertEqual(report["largest_edit_change"], "frame11.png")

    def test_missing_and_misaligned(self):
        (self.on / "frame10.png").unlink()
        with self.assertRaises(ValueError):
            compare(self.off, self.on)
        Image.new("RGB", (3, 4)).save(self.on / "frame10.png")
        with self.assertRaises(ValueError):
            compare(self.off, self.on)

    def test_bad_mask(self):
        for value in (0, 128):
            Image.new("L", (4, 3), value).save(self.mask / "frame9.png")
            with self.assertRaises(ValueError):
                compare(self.off, self.on, masks=self.mask)

    def test_invalid_input_and_reused_directory(self):
        with self.assertRaises(ValueError):
            compare(self.off, self.off)
        for image in (Image.new("RGBA", (4, 3), (0, 0, 0, 128)),
                      Image.fromarray(np.zeros((3, 4), dtype=np.uint16))):
            image.save(self.on / "frame9.png")
            with self.assertRaises(ValueError):
                compare(self.off, self.on)


if __name__ == "__main__":
    unittest.main()
