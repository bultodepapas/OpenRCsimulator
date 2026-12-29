"""The Windows qualification and timing partitions inherit one exclusive suite attempt."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from tools.testqueue import adapter, native_windows as native, presets


class WindowsNativeSuite(unittest.TestCase):
    def test_fixed_partitions_use_the_owned_suite(self):
        options = presets.validate("suite", {})
        self.assertEqual(presets.claims("suite", options)["exclusive"], 1)
        env = {"OPENRC_TEST_PART": "fwu61-hull"}
        request = dict(preset="suite", options=options, environment=env)
        attempt = Path("/owned")
        with patch.object(Path, "read_text", side_effect=lambda **kwargs: json.dumps(request)), \
                patch.object(adapter, "inherited", return_value=True), patch.object(adapter, "prepare_history") as history, \
                patch.object(adapter, "write_json") as save, patch.object(native, "run_partition") as run:
            run.return_value = {"reports": {"hull": {"rows": 8}}}
            self.assertEqual(adapter.main(attempt), 0)
            history.assert_not_called()
            run.assert_called_once_with(attempt, "fwu61-hull")
            self.assertEqual(save.call_args.args[1]["evidence"], run.return_value)
            env["OPENRC_TEST_PART"] = "rcv-qualify"
            self.assertEqual(adapter.main(attempt), 0)
            run.assert_called_with(attempt, "rcv-qualify")
            history.assert_not_called()
            env["OPENRC_TEST_PART"] = "nk4-qualify"
            run.side_effect = subprocess.CalledProcessError(1, "oracle")
            self.assertNotEqual(adapter.main(attempt), 0)
            history.assert_called_once()
            self.assertFalse(save.call_args.args[1]["complete"])
            env["OPENRC_UNIT_SHARDS"] = "2"
            self.assertNotEqual(adapter.main(attempt), 0)
            self.assertEqual(run.call_count, 3)

    def test_rejects_missing_scope_or_wrong_attempt(self):
        attempt = Path("D:/owned" if os.name == "nt" else "/owned").resolve()
        with patch.object(native.sys, "platform", "win32"), patch.object(native, "ROOT", attempt / "source"), \
                patch.dict(os.environ, OPENRC_TESTQUEUE_ATTEMPT_DIR=str(attempt)), \
                patch.object(native, "inherited") as inherited, patch.object(native, "campaign") as run:
            for missing in ("headless", "performance"):
                inherited.side_effect = lambda scope: scope != missing
                with self.assertRaisesRegex(ValueError, "exclusive headless admission"):
                    native.run_partition(attempt, "fwu61-hull")
            inherited.side_effect = None
            with self.assertRaisesRegex(ValueError, "owned attempt"):
                native.run_partition(attempt.parent, "fwu61-hull")
            run.assert_not_called()

    def test_failed_import_stops_before_native_checks_and_flights(self):
        with tempfile.TemporaryDirectory() as tmp:
            attempt = Path(tmp)
            root = attempt / "source"
            kernel = root / "app/native/kernel"
            kernel.mkdir(parents=True)
            (attempt / "manifest.json").write_text('{"import_files":[]}')
            engine = attempt / "Godot.exe"
            engine.write_bytes(b"engine")
            receipt = {"engine_sha256": hashlib.sha256(b"engine").hexdigest()}
            (kernel / "build-receipt-windows.json").write_text(json.dumps({"platforms": {"windows": receipt}}))
            with patch.object(native, "ROOT", root), patch.object(native.subprocess, "run") as run:
                run.side_effect = subprocess.CalledProcessError(1, "import")
                with self.assertRaises(subprocess.CalledProcessError):
                    native.campaign(attempt, engine, {}, native.REGIMES)
                run.assert_called_once()
                self.assertIn("--import", run.call_args.args[0])
                self.assertTrue(run.call_args.kwargs["check"])
                self.assertFalse((attempt / "fwu61").exists())

    def test_campaign_uses_pinned_executable_and_requires_complete_csv(self):
        with tempfile.TemporaryDirectory() as tmp:
            attempt = Path(tmp)
            root = attempt / "source"
            kernel = root / "app/native/kernel"
            kernel.mkdir(parents=True)
            (attempt / "manifest.json").write_text('{"import_files":["cached"]}')
            engine = attempt / "Godot_console.exe"
            engine.write_bytes(b"wrapper")
            direct = attempt / "Godot.exe"
            direct.write_bytes(b"engine")
            receipt = {"engine_sha256": hashlib.sha256(b"engine").hexdigest(), "binary_sha256": "a" * 64}
            (kernel / "build-receipt-windows.json").write_text(json.dumps({"platforms": {"windows": receipt}}))

            def execute(command, **kwargs):
                self.assertTrue(kwargs["check"])
                if "--collect-with" in command:
                    self.assertEqual(command[command.index("--collect-with") + 1], str(direct))
                    Path(command[command.index("--out") + 1]).write_text("regime\nhull\n")
                else:
                    self.assertIn("--require-text", command)

            with patch.object(native, "ROOT", root), patch.object(native.subprocess, "run", side_effect=execute) as run:
                with self.assertRaisesRegex(ValueError, "incomplete"):
                    native.campaign(attempt, engine, {}, ("hull",))
                self.assertEqual(run.call_count, 4)
                direct.write_bytes(b"changed")
                with self.assertRaisesRegex(ValueError, "engine differs"):
                    native.campaign(attempt, engine, {}, ("hull",))
                self.assertEqual(run.call_count, 4)
