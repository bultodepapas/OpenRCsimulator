"""Check the Windows RT partition boundary and editor provenance without running an engine."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.graphics.raytracing import windows_wing as wing
from tools.graphics.raytracing.test_package_windows import pe
from tools.testqueue import adapter


class WingTests(unittest.TestCase):
    def test_build_log_binds_pin_and_ordered_patches(self):
        files = sorted((wing.HERE / "patches").glob("*.patch"))
        files += [wing.REALISM / n for n in (wing.REALISM / "series").read_text().splitlines()]
        hashes = [p.name + ":" + wing.file_info(p)["sha256"] for p in files]
        log = (f"start now pin={wing.PIN} target=editor jobs=12\npatches: {' '.join(hashes)}\n"
               "options: platform=windows arch=x86_64 vulkan=yes module_openrc_fireflies_enabled=no\nexit=0 end now\n")
        with tempfile.TemporaryDirectory() as temp:
            engine = Path(temp) / wing.ENGINE
            engine.write_bytes(pe(b"editor"))
            receipt = wing.identity(engine, log)
            self.assertEqual(receipt["patches"], hashes)
            with patch.object(wing, "STAGE", Path(temp)):
                (wing.STAGE / "receipt.json").write_text(json.dumps({"log": log, "identity": receipt}))
                with ZipFile(wing.STAGE / "editor.zip", "x") as archive:
                    archive.write(engine, wing.ENGINE)
                self.assertEqual(wing.unpack_editor(Path(temp) / "verified.exe"), receipt)
                with self.assertRaises(FileExistsError):
                    wing.unpack_editor(engine)
                with ZipFile(wing.STAGE / "editor.zip", "w") as archive:
                    archive.writestr(wing.ENGINE, pe(b"different editor"))
                with self.assertRaisesRegex(ValueError, "editor or patches changed"):
                    wing.unpack_editor(Path(temp) / "different.exe")
                with ZipFile(wing.STAGE / "editor.zip", "a") as archive:
                    archive.writestr("unexpected", b"")
                with self.assertRaisesRegex(ValueError, "unexpected editor archive"):
                    wing.unpack_editor(Path(temp) / "unexpected.exe")
            for bad in (log.replace("exit=0", "exit=1"), log.replace(wing.PIN, "old"), log.replace(hashes[-1], ""),
                        log.replace("vulkan=yes", "vulkan=no"), log.replace(hashes[-1], hashes[0])):
                with self.assertRaises(ValueError):
                    wing.identity(engine, bad)
            engine.write_bytes(pe(b"other"))
            self.assertNotEqual(wing.identity(engine, log), receipt)

    def test_fails_closed_without_attempt(self):
        with self.assertRaises(ValueError), patch.object(wing, "run_checked") as check:
            wing.run_partition(Path.cwd())
        check.assert_not_called()

    def test_fixed_suite_dispatch(self):
        incoming = {"preset": "suite", "options": {"headless": False, "argv": []},
                    "environment": {"OPENRC_TEST_PART": wing.PART}}
        attempt = Path("owned")
        with patch.object(Path, "read_text", side_effect=lambda **kwargs: json.dumps(incoming)), \
                patch.object(adapter, "inherited", return_value=True), patch.object(adapter, "write_json") as save, \
                patch.object(wing, "run_partition", return_value={"editor": "test", "failed": []}) as runner:
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_once_with(attempt)
            self.assertEqual(save.call_args.args[1]["evidence"], runner.return_value)
            runner.return_value["failed"] = ["teleport"]
            self.assertEqual(adapter.main(attempt), 1)
            self.assertFalse(save.call_args.args[1]["ok"])
            incoming["environment"]["OPENRC_RT_ARM"] = "override"
            self.assertEqual(adapter.main(attempt), 2)
            incoming["environment"].pop("OPENRC_RT_ARM")
            incoming["options"]["argv"] = ["other.exe"]
            self.assertEqual(adapter.main(attempt), 2)
            self.assertEqual(runner.call_count, 2)


if __name__ == "__main__":
    unittest.main()
