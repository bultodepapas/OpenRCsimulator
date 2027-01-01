"""Exercise the portable releases with tiny, disposable game and runtime fixtures."""

from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from tools.release import legal_notices
from tools.vr import hangar_kit, portable_kit as kit


@unittest.skipUnless(shutil.which("zipnote") and os.name == "posix", "Packaging requires Info-ZIP on POSIX")
class PortableKitTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="OpenRC VR & tests ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.target = self.root / "kit.zip"
        self.pins = {}
        mocks = patch.object(kit, "PINS", self.pins)
        mocks.start()
        self.addCleanup(mocks.stop)
        for name in legal_notices.DOCUMENTS:
            (self.root / name).write_text("Notice for " + name)
        source = dict(commit="a" * 40, worktree_sha256=sha256(b"").hexdigest())
        with patch.object(legal_notices, "tracked_sources", return_value=legal_notices.DOCUMENTS):
            legal_notices.stage(self.root, self.root / "legal", source)
        with ZipFile(self.root / kit.SIMULATOR, "x") as addon:
            for name in ("openxr_simulator.json", "openxr_simulator.dll", "LICENSE"):
                addon.writestr("OpenXR-Simulator-v1.7.1-windows/" + name, b"fixture")
        self.pins[kit.SIMULATOR] = kit.digest(self.root / kit.SIMULATOR)

    def pilot(self, platform):
        name = kit.BASE[platform]
        if platform == "windows":
            exe = kit.EXE
            payload = {exe: b"exe", "openrc_vr_exit.dll": b"dll", "Experimental VR.cmd": b"rem fixture",
                       "VR Setup.cmd": b"rem fixture"}
        else:
            exe = kit.LINUX_EXE
            payload = {exe: b'#!/bin/sh\necho "$OPENRC_TELEMETRY_DISABLE/${OPENRC_VR_HANGAR-off} $*"\n',
                       "libopenrc_vr_exit.so": b"library",
                       "openrc-vr.sh": (hangar_kit.HERE / "pilot/openrc-vr.sh").read_bytes()}
        with ZipFile(self.root / name, "x") as package:
            # The real embedded game uses a ZIP64 local header.
            for file, data in payload.items():
                info = ZipInfo(file)
                info.external_attr = 0o100755 << 16
                info.compress_type = ZIP_DEFLATED
                with package.open(info, "w", force_zip64=file == exe) as stream:
                    stream.write(data)
            package.writestr("BUILD.json", json.dumps(dict(
                executable=exe, sha256={k: sha256(v).hexdigest() for k, v in payload.items()})))
            legal_notices.append_to_zip(package, self.root / "legal")
        self.pins[name] = kit.digest(self.root / name)

    def test_windows_one_menu_and_local_runtime(self):
        self.pilot("windows")
        result = kit.build(self.root, self.target, "windows")
        self.assertEqual(result, kit.digest(self.target))
        self.assertEqual(self.pins[kit.BASE["windows"]], kit.digest(self.root / kit.BASE["windows"]))
        with self.assertRaises(ValueError):
            kit.build(self.root, self.target, "windows")
        with ZipFile(self.target) as package:
            self.assertIn("OpenRC/OpenXR-Simulator-v1.7.1-windows/LICENSE", package.namelist())
            self.assertFalse(any(name.endswith(".sh") for name in package.namelist()))
            self.assertEqual([n for n in package.namelist() if "/" not in n and n.endswith(".cmd")],
                             ["Start OpenRC VR.cmd"])
            launch = package.read(kit.START["windows"]).decode("ascii")
            self.assertNotIn("\n", launch.replace("\r\n", ""))
            self.assertIn("VR HANGAR 04", launch)
            self.assertLess(launch.index("goto menu"), launch.index('call ".\\Simulated Hangar.cmd" check'))
            self.assertIn(b"Hangar 04", package.read("Quick Start.txt"))
            self.assertEqual(package.read("OpenRC/app_state/vr_hangar.gd"),
                             (hangar_kit.APP / "app_state/vr_hangar.gd").read_bytes())
            self.assertNotIn("XR_RUNTIME_JSON", launch)
            for shortcut in ("VR Hangar.cmd", "VR Setup.cmd", "Simulated Hangar.cmd"):
                self.assertIn("OpenRC/" + shortcut, package.namelist())
                self.assertIn(f'call ".\\{shortcut}"', launch)
            self.assertIn(b"XR_RUNTIME_JSON=%RUNTIME%", package.read("OpenRC/Simulated Hangar.cmd"))
            self.assertNotIn(b"openxr_simulator.json", package.read("OpenRC/VR Hangar.cmd"))

    def test_linux_recovery_routing_and_partial_extraction(self):
        self.pilot("linux")
        kit.build(self.root, self.target, "linux")
        folder = self.root / "New folder"
        with ZipFile(self.target) as package:
            self.assertFalse(any(n.endswith((".cmd", ".dll", ".exe")) for n in package.namelist()))
            package.extractall(folder)  # Deliberately drops executable bits.

        def run(*args):
            return subprocess.run(["sh", folder / kit.START["linux"], *args], cwd=self.root, capture_output=True,
                                  text=True, env=dict(os.environ, HOME=str(self.root), XDG_DATA_HOME=str(self.root),
                                                      OPENRC_VR_HANGAR="1", OPENRC_TELEMETRY_DISABLE="0"), timeout=10)

        self.assertEqual(run("check").returncode, 0)
        self.assertIn("1/off --xr-mode off", run("desktop").stdout)
        self.assertIn("--vr-setup", run("desktop").stdout)
        self.assertIn("1/1 --log-file", run("headset").stdout)
        self.assertEqual(run().returncode, 2)
        self.assertEqual(run("--bad").returncode, 2)
        # Drive the interactive path through a terminal, as a player would.
        import pty
        for key, expected in [(b"1", b"--xr-mode on"), (b"2", b"--vr-setup"), (b"0", None)]:
            master, slave = pty.openpty()
            try:
                os.write(master, key + b"\n")
                subprocess.run(["sh", folder / kit.START["linux"]], stdin=slave, stdout=slave, check=True,
                               env=dict(os.environ, HOME=str(self.root), XDG_DATA_HOME=str(self.root)), timeout=10)
                menu = os.read(master, 4096)
                self.assertIn(b"Choose 1, 2 or 0", menu)
                if expected:
                    self.assertIn(expected, menu)
                else:
                    self.assertNotIn(b"--xr-mode", menu)
            finally:
                os.close(slave)
                os.close(master)
        (folder / "OpenRC/libopenrc_vr_exit.so").unlink()
        self.assertNotEqual(run("headset").returncode, 0)
        self.assertIn("--vr-setup", run("desktop").stdout)
        (folder / "OpenRC/libopenrc_vr_exit.so").write_bytes(b"library")
        (folder / "OpenRC/override.cfg").unlink()
        self.assertNotEqual(run("headset").returncode, 0)
        self.assertNotEqual(run("check").returncode, 0)

    def test_reject_changed_download_before_publishing(self):
        self.pilot("windows")
        for name in (kit.SIMULATOR, kit.BASE["windows"]):
            with self.subTest(name=name), patch.dict(self.pins, {name: "0" * 64}):
                with self.assertRaisesRegex(ValueError, "changed download"):
                    kit.build(self.root, self.target, "windows")
                self.assertFalse(self.target.exists())
