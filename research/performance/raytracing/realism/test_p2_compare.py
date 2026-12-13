import unittest
from pathlib import Path
import json

from p2_compare import compare


class ComparisonTests(unittest.TestCase):
    def setUp(self):
        directory = Path(__file__).resolve().parents[4] / "docs/research/ray-tracing/VQ-RTL-P2"
        self.reference = json.loads((directory / "cycles.json").read_text(encoding="utf-8"))
        self.film = json.loads((directory / "film.json").read_text(encoding="utf-8"))

    def test_stored_batches(self):
        result = compare(self.reference, self.film)
        self.assertLess(result["cycles_between_seeds"]["rmse"], 0.001)
        self.assertLess(result["p2_between_seeds"]["rmse"], result["p2_pilot_to_final"]["rmse"])
        self.assertAlmostEqual(result["p2_vs_cycles"]["rmse"], 0.0011356631)

    def test_corrupt_inputs(self):
        for field, value in [("seed", self.film["captures"][1]["seed"]),
                             ("samples", 128), ("patches", [])]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                bad = dict(self.film["captures"][2])
                bad[field] = value
                compare(self.reference, dict(self.film, captures=self.film["captures"][:2]+[bad]))

    def test_clipped_film(self):
        self.film["captures"][2]["patches"][-1][0] = 1.0
        with self.assertRaises(ValueError):
            compare(self.reference, self.film)

    def test_nonfinite_film(self):
        self.film["captures"][2]["patches"][0][1] = float("nan")
        with self.assertRaises(ValueError):
            compare(self.reference, self.film)
