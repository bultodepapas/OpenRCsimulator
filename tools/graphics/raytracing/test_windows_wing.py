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
            with self.assertRaisesRegex(ValueError, "missing build digest"):
                wing.identity(engine, log)
            log += "editor_sha256=" + wing.file_info(engine)["sha256"] + "\n"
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
                with self.assertRaisesRegex(ValueError, "editor changed since build"):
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
            with self.assertRaisesRegex(ValueError, "editor changed since build"):
                wing.identity(engine, log)

    def test_fails_closed_without_attempt(self):
        with self.assertRaises(ValueError), patch.object(wing, "run_checked") as check:
            wing.run_partition(Path.cwd())
        check.assert_not_called()

    def test_heli_pair_needs_matching_poses_and_original_images(self):
        with tempfile.TemporaryDirectory() as temp:
            for enabled, arm in ((False, "helicopter-off"), (True, "helicopter-on")):
                folder = Path(temp) / arm
                folder.mkdir()
                photo = folder / "helicopter.png"
                photo.write_bytes(arm.encode())
                count = 7 if enabled else 0
                report = dict(ok=True, rt_lights=enabled, aircraft="hx", lighting={"hour": 21}, pose="A",
                              scene_live=True, lights={"count": count},
                              engine=dict(enabled=True, active=True, engine_scene=True, debug_flags=1,
                                          tlas_instances=318, lights_matched=count),
                              image_sha256=wing.file_info(photo)["sha256"])
                (folder / "result.json").write_text(json.dumps(report))
            self.assertTrue(wing.matched_helicopter_views(Path(temp)))
            control = Path(temp) / "helicopter-off/result.json"
            off = json.loads(control.read_text())
            for change in (dict(enabled=False), dict(active=False), dict(engine_scene=False), dict(debug_flags=0),
                           dict(tlas_instances=0), dict(tlas_instances=317), dict(lights_matched=1)):
                with self.subTest(change=change):
                    control.write_text(json.dumps(dict(off, engine={**off["engine"], **change})))
                    self.assertFalse(wing.matched_helicopter_views(Path(temp)))
            control.write_text(json.dumps(off))
            (folder / "result.json").write_text(json.dumps(dict(report, pose="B")))
            self.assertFalse(wing.matched_helicopter_views(Path(temp)))
            (folder / "result.json").write_text(json.dumps(report))
            photo.write_bytes(b"other")
            self.assertFalse(wing.matched_helicopter_views(Path(temp)))

    def test_fixed_suite_dispatch(self):
        incoming = {"preset": "suite", "options": {"headless": False, "argv": []},
                    "environment": {"OPENRC_TEST_PART": wing.PART}}
        attempt = Path("owned")
        with patch.object(Path, "read_text", side_effect=lambda **kwargs: json.dumps(incoming)), \
                patch.object(adapter, "inherited", return_value=True), patch.object(adapter, "write_json") as save, \
                patch.object(wing, "run_partition", return_value={"editor": "test", "failed": []}) as runner:
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_once_with(attempt, wing.PART)
            self.assertEqual(save.call_args.args[1]["evidence"], runner.return_value)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.VEHICLES
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.VEHICLES)
            runner.return_value["failed"] = ["strike"]
            self.assertEqual(adapter.main(attempt), 1)
            self.assertFalse(save.call_args.args[1]["ok"])
            incoming["environment"]["OPENRC_RT_ARM"] = "override"
            self.assertEqual(adapter.main(attempt), 2)
            incoming["environment"].pop("OPENRC_RT_ARM")
            incoming["options"]["argv"] = ["other.exe"]
            self.assertEqual(adapter.main(attempt), 2)
            self.assertEqual(runner.call_count, 3)


if __name__ == "__main__":
    unittest.main()
