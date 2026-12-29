"""Offline checks for the private OpenXR motion and position-loss tests."""

import json
from pathlib import Path
import tempfile
import unittest

from tools.vr import check_monado


TRIAL = """VR_PROBE position=I flags=7 tick=72 engine_tracking=true
VR_PROBE position_resumed=I held=72 tick=73
VR_PROBE position=L flags=5 tick=84 engine_tracking=true
VR_PROBE position_resumed=L held=84 tick=85
"""


class PositionLossTests(unittest.TestCase):
    def test_actual_space_controls_the_recenter_contract(self):
        moves = "".join(f"VR_PROBE observed={step} delta=[]\n" for step in ("lean", "away", "return"))
        local = 'VR_PILOT diagnostics {"space":2}\n' + moves
        stage = 'VR_PILOT diagnostics {"space":4}\n' + moves + "VR_PROBE recenter before=[]\n" * 2
        for space, log in (("local", local), ("stage", stage)):
            check_monado.verify_space(log, space, False)
            check_monado.verify_space(log.splitlines()[0], space, True)
        for log, requested in ((local, "stage"), (stage, "local"), (local + "VR_PROBE recenter before=[]", None),
                               (stage.replace("before=", "missing="), "stage"), (local.replace(":2", ":3"), None),
                               (local.replace("away", "lean"), "local")):
            with self.subTest(log=log), self.assertRaises(RuntimeError):
                check_monado.verify_space(log, requested, False)

    def test_private_layer_only_changes_the_probe_environment(self):
        env = {"XR_RUNTIME_JSON": "/private/monado.json"}
        with tempfile.TemporaryDirectory() as tmp:
            runtime = Path(tmp)
            log = runtime / "profile" / "logs" / "godot.log"
            library = runtime / "position test.so"
            child = check_monado.with_position_layer(env, runtime, log, library)
            manifest = Path(child["XR_API_LAYER_PATH"]) / "position.json"
            layer = json.loads(manifest.read_text())["api_layer"]
            self.assertEqual(env, {"XR_RUNTIME_JSON": "/private/monado.json"})
            self.assertEqual(child["XR_RUNTIME_JSON"], env["XR_RUNTIME_JSON"])
            self.assertEqual(layer["name"], child["XR_ENABLE_API_LAYERS"])
            self.assertEqual(layer["library_path"], str(library))
            self.assertEqual(Path(child["OPENRC_VR_POSITION_TEST"]), log.parent.parent / "vr-position-test")

    def test_both_modes_must_keep_engine_tracking_and_resume_after_the_hold(self):
        check_monado.verify_position_loss(TRIAL)
        for invalid in (TRIAL.replace("engine_tracking=true", "engine_tracking=false", 1),
                        TRIAL.replace("flags=5", "flags=7"), TRIAL.replace("held=84", "held=85"),
                        TRIAL.replace("tick=73", "tick=72"), TRIAL.replace("=72", "=0"),
                        TRIAL.split("VR_PROBE position=L")[0], TRIAL + TRIAL):
            with self.subTest(log=invalid), self.assertRaises(RuntimeError):
                check_monado.verify_position_loss(invalid)
