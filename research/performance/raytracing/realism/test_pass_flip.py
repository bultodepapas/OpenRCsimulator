"""Input gates for optional V1d display FLIP, without the external evaluator."""
from copy import deepcopy
import unittest
from unittest.mock import patch

from pass_flip import bounds, matched


class PassInputs(unittest.TestCase):
    def setUp(self):
        base = {"flags": 3389128, "path": "level", "camera": "locked", "centre": "origin", "fov": 50,
                "hits": {"changed": [], "ordered_sha256": "equal"}, "pilot": {"changed": []},
                "args": ["--rt_quality=high"]}
        self.rows = [deepcopy(base) for _ in range(3)]
        for row, arm in zip(self.rows, ["combined", "reduced", "reduced"]):
            row["args"].append("--rt_realism=" + arm)
        self.rows[-1]["args"].append("--rt_ambient=3")

    def evaluate(self, balanced=False):
        with patch("pass_flip.measure", side_effect=self.rows):
            return matched(range(3), balanced)

    def test_matched(self):
        self.assertEqual(self.evaluate(), self.rows)
        self.assertEqual(bounds("(960, 540)"), (slice(68, 212), slice(352, 544)))

    def test_paired_budget(self):
        for row in self.rows[1:]:
            row["args"] = ["--rt_quality=high", "--rt_realism=balanced"]
        self.assertEqual(self.evaluate(True), self.rows)
        with self.assertRaises(ValueError):
            self.evaluate()
        self.rows[-1]["args"].append("--rt_samples=8")
        with self.assertRaises(ValueError):
            self.evaluate(True)

    def test_window_clipping(self):
        with self.assertRaises(ValueError):
            bounds("(520, 540)")

    def test_mixed_camera(self):
        self.rows[1]["camera"] = "other"
        with self.assertRaises(ValueError):
            self.evaluate()

    def test_hit_change(self):
        self.rows[-1]["hits"]["ordered_sha256"] = "different"
        with self.assertRaises(ValueError):
            self.evaluate()

    def test_repeated_override(self):
        self.rows[2]["args"].append("--rt_ambient=3")
        with self.assertRaises(ValueError):
            self.evaluate()

    def test_unstable_pass(self):
        self.rows[1]["pilot"]["changed"] = ["1_0"]
        with self.assertRaises(ValueError):
            self.evaluate()
