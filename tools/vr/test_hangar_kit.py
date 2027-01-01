"""Portable add-on boundaries, including the Windows shortcuts on Linux."""

import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest
from zipfile import ZipFile

from tools.vr import hangar_kit as kit


class HangarKitTest(unittest.TestCase):
    def test_inventory_and_launchers(self):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "hangar.zip"
            self.assertEqual(kit.build(target), hashlib.sha256(target.read_bytes()).hexdigest())
            with self.assertRaises(FileExistsError):
                kit.build(target)
            with ZipFile(target) as archive:
                self.assertEqual(set(archive.namelist()), {
                    "override.cfg", "controllers/override.cfg", "README-Hangar.txt", "openrc-vr-hangar.sh",
                    "VR Hangar.cmd", "Simulated Hangar.cmd",
                    "app_state/vr_hangar.gd", "app_state/vr_hangar.tscn",
                    "app_state/vr_hangar_actions.tres",
                })
                default = archive.read("override.cfg")
                optional = archive.read("controllers/override.cfg")
                self.assertIn(b'app_state/vr_hangar.tscn', default)
                self.assertNotIn(b'openxr/default_action_map', default)
                self.assertTrue(optional.startswith(default))
                self.assertIn(b'openxr/default_action_map="res://app_state/vr_hangar_actions.tres"', optional)
                for name in ("VR Hangar.cmd", "Simulated Hangar.cmd"):
                    command = archive.read(name).decode("ascii")
                    self.assertNotIn("\v", command)
                    self.assertNotIn("\n", command.replace("\r\n", ""))
                    for expected in (kit.FLAGS, "OPENRC_TELEMETRY_DISABLE=1", "OPENRC_VR_HANGAR=1",
                                     "whoami.exe", r"app_state\vr_hangar.gd", "S-1-16-8192"):
                        self.assertIn(expected, command)
                self.assertNotIn(b"openxr_simulator.json", archive.read("VR Hangar.cmd"))
                self.assertNotIn(b"Experimental VR.cmd", archive.read("VR Hangar.cmd"))
                self.assertIn(b"Shift-wheel to lean", archive.read("Simulated Hangar.cmd"))
                self.assertIn(b"openxr_simulator.json", archive.read("Simulated Hangar.cmd"))
                self.assertNotIn(b"OPENRC_SCENERY=off", archive.read("Simulated Hangar.cmd"))
                self.assertEqual(archive.getinfo("openrc-vr-hangar.sh").external_attr >> 16, 0o100755)
                self.assertIn(b"Headset behavior is unverified.", archive.read("README-Hangar.txt"))

    def test_linux_check(self):
        import os
        if os.name == "nt":
            self.skipTest("POSIX launcher")
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            package = root / "test.zip"
            kit.build(package)
            with ZipFile(package) as archive:
                archive.extractall(root)
            script = kit.HERE / "pilot/openrc-vr.sh"
            for path in (root / script.name, root / "openrc-vr-hangar.sh", root / "openrc-simulator-vr.x86_64"):
                if path.name == script.name:
                    path.write_bytes(script.read_bytes())
                elif not path.exists():
                    path.write_text("#!/bin/sh\nexit 9\n")
                path.chmod(0o700)
            command = [str(root / "openrc-vr-hangar.sh"), "check"]
            self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)
            (root / "libopenrc_vr_exit.so").touch()
            self.assertEqual(subprocess.run(command, capture_output=True).returncode, 0)
            self.assertEqual(subprocess.run(command + ["extra"], capture_output=True).returncode, 2)
