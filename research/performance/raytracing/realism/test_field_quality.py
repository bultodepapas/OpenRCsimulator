"""Coverage metadata gates without the optional display metric dependencies."""
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from field_quality import inputs


class FieldInputsTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        (self.root / "stik.png").write_bytes(b"fixture")
        self.receipt = dict(engine_exit=0, stop_reason="completed", engine_sha256="binary", gpu="gpu",
                            driver="driver", started_utc="start")
        self.status = dict(active=True, frame_index=0, quad_azimuth=False, field_budget="sun", debug_flags=3389128,
                           pending_builds=0, lit_instances=1, tlas_instances=2, textured_instances=1,
                           samples=16, ambient_samples=4, specular_samples=1)
        evidence = dict(camera={"viewport": [1920, 1080]}, seed={"requested": "VQ-RTL"},
                        render_settings={"msaa_3d": 2}, exposure=1, tonemapper=3, pose="fixed", simulation_tick=0)
        self.meta = dict(sha256=hashlib.sha256(b"fixture").hexdigest(), adapter="gpu",
                         args="--rt_realism=combined", visual_evidence=evidence)

    def read(self, extra=""):
        (self.root / "receipt.json").write_text(json.dumps(self.receipt))
        (self.root / "stik.json").write_text(json.dumps(self.meta))
        (self.root / "engine.log").write_text('Inserted device layer "VK_LAYER_KHRONOS_validation"\nray_tracing '
                                              + json.dumps({"engine_status": self.status}) + "\n" + extra)
        return inputs(self.root, "sun")

    def test_capture_identity(self):
        identity, capture = self.read()
        self.assertEqual(identity["engine_sha256"], "binary")
        self.assertEqual(capture["sha256"], self.meta["sha256"])
        self.meta["sha256"] = "stale"
        with self.assertRaises(ValueError):
            self.read()

    def test_renderer_guard(self):
        original = self.status
        for key, value in (("samples", 4), ("pending_builds", 1), ("quad_azimuth", True),
                           ("frame_index", 7), ("field_budget", "both"), ("active", False)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.status = {**original, key: value}
                self.read()

    def test_validation(self):
        with self.assertRaises(ValueError):
            self.read("SYNC-HAZARD-READ-AFTER-WRITE")
        self.receipt["stop_reason"] = "timeout"
        with self.assertRaises(ValueError):
            self.read()
