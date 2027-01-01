"""Exercising an unknown future desktop payload needs no editor or headset."""

from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile, ZipInfo

from tools.graphics.raytracing.test_package_windows import embedded
from tools.release import legal_notices
from tools.vr import ci_bridge, desktop_kit as vr, pilot_kit, portable_kit as kit, windows_exit, windows_simulator


class WindowsBridgeTests(unittest.TestCase):
    def test_compile_in_prepared_directory_preserves_sdk_license(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            cpp = root / "godot-cpp"
            cpp.mkdir()
            (cpp / "LICENSE.md").write_bytes(b"bindings")
            out = root / "output"

            def fetch(remote, target, _digest):
                target.write_bytes(remote.encode())

            def compiler(command, **kwargs):
                self.assertIn(str(cpp / "bin/libgodot-cpp.windows.template_release.x86_64.a"), command)
                Path(command[-1]).write_bytes(b"DLL")

            with patch.dict(os.environ, OPENRC_NK_TOOL_ROOT=folder), patch.object(ci_bridge, "fetch", fetch), \
                    patch.object(windows_exit, "require"), patch.object(shutil, "which", return_value="g++.exe"), \
                    patch.object(subprocess, "run", compiler):
                library = ci_bridge.build(out, windows=True)
            self.assertEqual(library.read_bytes(), b"DLL")
            self.assertEqual((out / "LICENSE.OpenXR-SDK").read_bytes(), b"LICENSE")
            self.assertEqual((out / "LICENSE.godot-cpp.md").read_bytes(), b"bindings")


@unittest.skipUnless(os.name == "posix" and shutil.which("zipnote"), "Info-ZIP build host")
class DesktopKitTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="desktop & XR ")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.source = dict(version="v2.1.3", tag="v2.1.3", dirty=False, commit="a" * 40,
                           worktree_sha256=sha256(b"").hexdigest(), commit_date="2027-01-01T10:00:00Z")
        for name in legal_notices.DOCUMENTS:
            (self.root / name).write_text("Notice " + name)
        with patch.object(legal_notices, "tracked_sources", return_value=legal_notices.DOCUMENTS):
            legal_notices.stage(self.root, self.root / "legal", self.source)
        runtime = self.root / (windows_simulator.RUNTIME + ".zip")
        with ZipFile(runtime, "x") as addon:
            for name in ("openxr_simulator.dll", "openxr_simulator.json", "LICENSE"):
                addon.writestr(name, b"sim")
            addon.writestr("Simulated VR.cmd", b"obsolete")
        for change in (patch.object(windows_simulator, "SHA256", kit.digest(runtime)),
                       patch.dict(pilot_kit.NOTICES, {"LICENSE.OpenXR-SDK": sha256(b"SDK").hexdigest()})):
            change.start()
            self.addCleanup(change.stop)

    def desktop(self, platform, *, scene=True, receipt=None):
        bridge = self.root / platform
        bridge.mkdir()
        library = vr.LIBRARIES[platform]
        (bridge / library).write_bytes(b"bridge")
        (bridge / "LICENSE.OpenXR-SDK").write_bytes(b"SDK")
        (bridge / "LICENSE.godot-cpp.md").write_bytes(b"CPP")
        info = dict(format="openrc-build v1", commit=self.source["commit"], dirty=False,
                    describe=self.source["version"], commit_date=self.source["commit_date"],
                    vr_bridge_sha256=kit.digest(bridge / library))
        entries = [(b"build_info.json", json.dumps(info).encode()),
                   (b"native/vr_exit/vr_exit.gdextension", b"res://" + library.encode()),
                   (b"data/new-aircraft.json", b"unknown model"), (b"render/new.gdshader", b"next shader")]
        if scene:
            entries.append((b"app_state/vr_hangar.tscn.remap", b"scene"))
        game = embedded(entries)
        path = self.root / f"openrc-simulator-v2.1.3-{platform}-x86_64.zip"
        with ZipFile(path, "x") as package:
            exe = ZipInfo(kit.DESKTOP[platform])
            exe.external_attr = 0o100755 << 16
            with package.open(exe, "w", force_zip64=True) as stream:
                stream.write(game)
            package.writestr("native/", b"")
            package.writestr("native/kernel/package-receipt.json", json.dumps(
                dict(executable_sha256=receipt or sha256(game).hexdigest())))
            package.writestr("native/future-component", b"new sidecar")
            legal_notices.append_to_zip(package, self.root / "legal")
        return path

    def test_both_platforms_preserve_entire_desktop_payload(self):
        for platform in vr.LIBRARIES:
            original = self.desktop(platform)
            before = kit.digest(original)
            target = self.root / vr.filename(self.source["version"], platform)
            vr.assemble(original, target, self.root, self.source, platform)
            self.assertEqual(before, kit.digest(original))
            with ZipFile(target) as package, ZipFile(original) as source:
                for entry in source.namelist():
                    self.assertEqual(package.read(kit.program_path(entry)), source.read(entry))
                self.assertEqual(json.loads(package.read("VR-BUILD.json"))["desktop_sha256"], before)
                self.assertFalse(any(name.startswith("OpenRC/app_state/") for name in package.namelist()))
                self.assertIn(b'_custom_features="openrc_vr_experimental"', package.read("OpenRC/override.cfg"))
                for entry in package.namelist():
                    if entry.endswith((".sh", ".cmd")) or entry == "Quick Start.txt":
                        data = package.read(entry)
                        for stale in (b"Hangar 04", b"Pilot 01", b"@VERSION@", b"@LOOSE@", b"@GAME@",
                                      b"vr_hangar.gd", kit.EXE.encode(), kit.LINUX_EXE.encode(),
                                      b"Experimental VR.cmd", b"README.txt", b"README-Linux.txt"):
                            self.assertNotIn(stale, data)
                self.assertIn(b"v2.1.3", package.read(kit.START[platform]))
                self.assertIn(b"v2.1.3", package.read("Quick Start.txt"))
                if platform == "windows":
                    self.assertIn(b"OpenRC Simulator.exe", package.read("OpenRC/VR Hangar.cmd"))
                    self.assertIn("OpenRC/OpenXR-Simulator-v1.7.1-windows/LICENSE", package.namelist())
                    self.assertNotIn("OpenRC/Simulated VR.cmd", package.namelist())
                else:
                    folder = self.root / "unpacked"
                    package.extractall(folder)
                    subprocess.run(["sh", kit.START[platform], "check"], cwd=folder, check=True, capture_output=True)
                    self.assertTrue(os.access(folder / "OpenRC" / kit.DESKTOP[platform], os.X_OK))

    def test_wrong_source_or_changed_library_is_rejected(self):
        path = self.desktop("linux")
        target = self.root / "wrong.zip"
        for key in ("version", "commit", "commit_date"):
            with self.assertRaisesRegex(ValueError, "Wrong desktop"):
                vr.assemble(path, target, self.root, dict(self.source, **{key: "wrong"}), "linux")
        (self.root / "linux" / vr.LIBRARIES["linux"]).write_bytes(b"wrong")
        with self.assertRaisesRegex(ValueError, "export pin"):
            vr.assemble(path, target, self.root, self.source, "linux")
        self.assertFalse(target.exists())

    def test_missing_scene_and_mismatched_native_receipt(self):
        for platform, options, reason in [("linux", dict(scene=False), "embedded Hangar"),
                                           ("windows", dict(receipt="wrong"), "receipt differ")]:
            path = self.desktop(platform, **options)
            with self.assertRaisesRegex(ValueError, reason):
                vr.assemble(path, self.root / "bad.zip", self.root, self.source, platform)

    def test_only_clean_same_run_inputs(self):
        env = dict(GITHUB_REF_NAME="v2.1.3", GITHUB_REF_TYPE="tag", GITHUB_SHA="a" * 40,
                   GITHUB_RUN_ID="123", GITHUB_REPOSITORY="owner/repo")
        with patch.dict(os.environ, env), patch.object(vr.manifest, "verify", return_value={
                "source": dict(self.source, dirty=True)}) as verify:
            with self.assertRaisesRegex(ValueError, "clean same-run"):
                vr.build(self.root, self.root, self.root / "output")
            verify.assert_called_once_with(self.root, expected_tag="v2.1.3", expected_commit="a" * 40,
                                           expected_run_id="123", expected_repository="owner/repo",
                                           expected_format=vr.manifest.FORMAT)
