"""Use the shadow owner's schedule and admission rules, without a live renderer."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import godtest
sys.path.insert(0, str(godtest.ROOT))
from tools.shadows import native_pairs
from tools.shadows.test_native_pairs import fixture


class ShadowReportTests(unittest.TestCase):
    def test_recheck(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            plan, runs = fixture([3] * 3, [2] * 3)
            (root / "plan.json").write_bytes(plan)
            saved = root / "report.json"
            saved.write_text("previous report")
            observations = root / "runs.json"
            observations.write_text(json.dumps(runs))
            stats = Path(sys.executable)
            def reduce_pairs(_, pairs, scratch):
                return [[3, 2, -1] * 5 for _ in pairs], [-1] * 5
            with patch.object(native_pairs, "reduce_pairs", reduce_pairs):
                result = godtest.shadow_report(root, stats)
                self.assertEqual(result["status"], "exploratory")
                self.assertEqual(result["arms"]["A"]["mode"], "off")
                self.assertFalse(result["hardware_qualified"])
            with patch.object(native_pairs, "reduce_pairs", side_effect=AssertionError("invalid pairs admitted")):
                for key, value in (("fallback", True), ("plan_sha256", ""), ("session", runs[1]["session"])):
                    observations.write_text(json.dumps([dict(runs[0], **{key: value}), *runs[1:]]))
                    self.assertEqual(godtest.shadow_report(root, stats)["status"], "rejected")
                observations.write_text(json.dumps(runs[:-1]))
                self.assertEqual(godtest.shadow_report(root, stats)["status"], "rejected")
            self.assertEqual(saved.read_text(), "previous report")
