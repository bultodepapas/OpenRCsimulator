"""VQ-07h: the shipped GPU capability table matches its generator and stays well formed."""
import json
import re
import unittest
from pathlib import Path

try:
    from . import build_gpu_capability as build
except ImportError:  # Also support `python tools/graphics/test_build_gpu_capability.py`.
    import build_gpu_capability as build  # type: ignore[no-redef]

TABLE = Path(__file__).resolve().parents[2] / "app" / "data" / "gpu" / "capability.json"


class GpuCapabilityTableTests(unittest.TestCase):
    def test_table_is_current(self) -> None:
        self.assertEqual(TABLE.read_text(encoding="utf-8"), build.render(),
                         "run python tools/graphics/build_gpu_capability.py")

    def test_rows_are_unique_and_valid(self) -> None:
        rows = json.loads(TABLE.read_text(encoding="utf-8"))["rows"]
        ids = [row["id"] for row in rows]
        self.assertEqual(len(ids), len(set(ids)))
        for row in rows:
            re.compile(row["match"])
            self.assertIn(row["class"], {"discrete", "laptop", "integrated", "software"})
            self.assertGreaterEqual(row["rel"], 0.0)

    def test_every_row_states_provenance_and_correction(self) -> None:
        document = json.loads(TABLE.read_text(encoding="utf-8"))
        levels = set(document["provenance_levels"])
        for row in document["rows"]:
            self.assertIn(row["provenance"].split(":")[0], levels, row["id"])
            self.assertGreater(row["correction"], 0.0, row["id"])
        by_id = {row["id"]: row for row in document["rows"]}
        self.assertTrue(by_id["rtx_3090"]["provenance"].startswith("measured:"))
        self.assertTrue(by_id["apple_m1"]["provenance"].startswith("measured:"))
        self.assertEqual(by_id["radeon_890m"]["provenance"], "benchmark-derived")
        for row in document["rows"]:
            if row["correction"] != 1.0:
                self.assertTrue(row["provenance"].startswith("measured:"), row["id"])

    def test_m1_correction_reproduces_its_measurements(self) -> None:
        # In-sample calibration consistency (not validation): with its correction, the M1 row reproduces both
        # measured 1080p renderers within 5%; without it (correction 1.0) the error is 7-12%.
        document = json.loads(TABLE.read_text(encoding="utf-8"))
        m1 = next(row for row in document["rows"] if row["id"] == "apple_m1")
        rel = m1["rel"] * m1["correction"]
        checks = [check for check in document["cross_checks"]
                  if check["gpu"] == "Apple M1" and check["pixels"] == [1920, 1080]]
        self.assertEqual(sorted(check["renderer"] for check in checks), ["forward_plus/metal", "mobile/metal"])
        for check in checks:
            self.assertLess(abs(check["anchor_ms"] / rel / check["frame_ms"] - 1.0), 0.05, check["renderer"])
            self.assertGreater(abs(check["anchor_ms"] / m1["rel"] / check["frame_ms"] - 1.0), 0.05, check["renderer"])
        self.assertEqual(next(row for row in document["rows"] if row["id"] == "apple_m2")["correction"], 1.0)

    def test_high_cost_reproduces_its_measurements(self) -> None:
        # In-sample consistency (not validation): one GPU at three output sizes, within 3%.
        document = json.loads(TABLE.read_text(encoding="utf-8"))
        cost = document["high_cost"]
        row = next(row for row in document["rows"] if row["id"] == "rtx_3060_ti")
        self.assertEqual(cost["rel"], row["rel"] * row["correction"], "refit high_cost when this card's rel changes")
        self.assertEqual(len(cost["measured_gpu_ms"]), 3)
        for size, measured in cost["measured_gpu_ms"].items():
            width, height = map(int, size.split("x"))
            predicted = (cost["fixed_ms"] + cost["ms_per_megapixel"] * width * height / 1e6) / cost["rel"]
            self.assertLess(abs(predicted / measured - 1.0), 0.03, size)


if __name__ == "__main__":
    unittest.main()
