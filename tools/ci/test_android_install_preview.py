"""Exercise the installed APK contract without an SDK, emulator or network."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.android import install_preview as installer
from tools.android import preview
from tools.ci.test_android import shared_object

ENGINE = "lib/arm64-v8a/libgodot_android.so"


class InstallPreviewTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.out = self.root / "output"
        self.out.mkdir()
        self.serial = "emulator-5554"
        self.commit = "a" * 40
        self.report = preview.identity(dict(source=self.commit, tag=None, tag_object=None,
                                            project_version="0.9.0"), 42, "date", None)
        self.report.update(application_id=preview.PACKAGE, packages=[])
        for name, prefix in (("game.apk", ""), ("game.aab", "assetPackInstallTime/")):
            path = self.root / name
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr(prefix + "assets/build_info.json", json.dumps(self.report["build"]))
                archive.writestr(("base/" if prefix else "") + ENGINE, shared_object())
            with zipfile.ZipFile(path) as archive:
                libraries = preview.native.inventory(archive, bool(prefix))
            self.report["packages"].append({"file": name, "bytes": path.stat().st_size, "libraries": libraries,
                                            "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
        self.packages = "package:android\n"
        self.description = "  versionCode=42 minSdk=30 targetSdk=36\n  primaryCpuAbi=arm64-v8a\n  versionName=0.9.0\n"
        self.badging = (f"package: name='{preview.PACKAGE}' versionCode='42' versionName='0.9.0'\n"
                        "sdkVersion:'30'\ntargetSdkVersion:'36'\n")
        self.abis = ["x86_64", "arm64-v8a"]
        self.installed = {}
        self.fault = None
        self.enterContext(patch.dict(os.environ, {"JAVA_HOME": "/jdk", "ANDROID_HOME": "/sdk"}))
        self.enterContext(patch.object(preview, "android_tools", return_value=Path("/sdk/tools")))
        self.enterContext(patch.object(preview, "bundletool", return_value="checked.jar"))
        self.key = self.enterContext(patch.object(preview, "trial_key", side_effect=self._key))
        self.enterContext(patch.object(preview, "build_apks", side_effect=self._build))
        self.run = self.enterContext(patch.object(subprocess, "run", side_effect=self._command))

    @staticmethod
    def _key(work, env):
        key = work / "trial.keystore"
        key.touch()
        env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"] = str(key)

    def _build(self, env, aab, dest, spec):
        self.assertTrue(Path(env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"]).is_file())
        self.assertEqual(aab, self.root / "game.aab")
        self.assertEqual(json.loads(spec.read_text())["supportedAbis"], self.abis)
        (dest / "splits").mkdir(parents=True)
        (dest / "asset-slices").mkdir()
        (dest / "splits/base-master.apk").write_bytes(b"base")
        with zipfile.ZipFile(dest / "splits/base-arm64_v8a.apk", "w") as archive:
            archive.writestr(ENGINE, shared_object(relro=0 if self.fault == "engine" else 0x3f00))
        if self.fault != "missing assets":
            with zipfile.ZipFile(dest / "asset-slices/assetPackInstallTime-master.apk", "w") as archive:
                archive.writestr("assets/build_info.json", json.dumps(self.report["build"]))

    def _command(self, command, *, timeout, **kwargs):
        self.assertGreater(timeout, 0)
        tool = Path(command[0]).name
        if tool == "adb":
            self.assertEqual(command[1:3], ["-s", self.serial])
            output = self._adb(command[3:])
        elif tool == "java":
            self.assertEqual(command[1:4], ["-jar", "checked.jar", "get-device-spec"])
            self.assertIn("--device-id=" + self.serial, command)
            self.assertIn("--adb=/sdk/platform-tools/adb", command)
            Path(command[-1].removeprefix("--output=")).write_text(
                json.dumps({"supportedAbis": self.abis, "sdkVersion": 36}))
            output = ""
        elif tool == "aapt":
            output = self.badging
        elif tool == "apksigner":
            self.assertEqual(command[1:3], ["verify", "--print-certs"])
            cert = "f" if self.fault == "signer" and command[-1].name == "base-master.apk" else "b"
            output = "Signer #1 certificate SHA-256 digest: " + cert * 64 + "\n"
        elif tool == "zipalign":
            self.assertEqual(command[1:-1], ["-c", "-P", "16", "4"])
            output = ""
        else:
            self.fail(command)
        return subprocess.CompletedProcess(command, 0, output, "")

    def _adb(self, args):
        if args == ["shell", "pm", "list", "packages", "-u"]:
            return self.packages
        if args[0] in ("install", "install-multiple"):
            self.assertEqual(args[1], "-R")
            self.assertEqual(args[0], "install" if len(args) == 3 else "install-multiple")
            for i, apk in enumerate(args[2:]):
                name = f"split_{i}.apk" if i else "base.apk"
                self.installed["/data/app/~~PW==/app-AB==/" + name] = hashlib.sha256(apk.read_bytes()).hexdigest()
            if self.fault == "install":
                return "Failure [INSTALL_FAILED_NO_MATCHING_ABIS]\n"
            if self.fault == "dropped":
                self.installed.popitem()
            if self.fault == "substitution":
                self.installed[next(iter(self.installed))] = "e" * 64
            return "Performing Streamed Install\nSuccess\n"
        if args == ["shell", "dumpsys", "package", preview.PACKAGE]:
            return self.description
        if args == ["shell", "pm", "path", preview.PACKAGE]:
            return "".join(f"package:{path}\n" for path in reversed(self.installed))
        if args[:2] == ["shell", "sha256sum"]:
            return "".join(f"{self.installed[path]}  {path}\n" for path in args[2:])
        self.fail(args)

    def install(self, mode="apk"):
        (self.root / "preview.json").write_text(json.dumps(self.report))
        return installer.install(self.root, self.commit, self.serial, mode, self.out)

    def test_universal(self):
        (self.root / "game.aab").unlink()
        result = self.install()
        self.assertEqual(list(result["artifacts"]), ["game.apk"])
        self.key.assert_not_called()
        self.assertEqual(result["package"], preview.PACKAGE)
        self.assertEqual(result["commit"], self.commit)
        self.assertEqual(result["installed"][0]["sha256"], self.report["packages"][0]["sha256"])
        self.assertEqual(result["signer_sha256"], "b" * 64)
        self.assertEqual(json.loads(json.dumps(result)), result)

    def test_diagnostic_reports_are_restricted_to_local_runs(self):
        self.report["diagnostic_no_audio"] = True
        with patch.dict(os.environ, GITHUB_ACTIONS="true"), self.assertRaisesRegex(ValueError, "audio diagnostic"):
            self.install()
        self.run.assert_not_called()
        with patch.dict(os.environ, GITHUB_ACTIONS="false"):
            self.assertTrue(self.install()["diagnostic_no_audio"])

    def test_x86_apk_requires_explicit_local_target_and_matching_elf(self):
        self.report["emulator_x86_64"] = True
        with self.assertRaisesRegex(ValueError, "target ABI"):
            self.install()
        args = (self.root, self.commit, self.serial, "apk", self.out)
        with patch.dict(os.environ, GITHUB_ACTIONS="true"), self.assertRaisesRegex(ValueError, "only for a local"):
            installer.install(*args, abi="x86_64")
        self.run.assert_not_called()
        path = self.root / "game.apk"
        with patch.dict(os.environ, GITHUB_ACTIONS="false"):
            with self.assertRaisesRegex(ValueError, "unexpected Android ABI"):
                installer.install(*args, abi="x86_64")
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("assets/build_info.json", json.dumps(self.report["build"]))
                archive.writestr("lib/x86_64/libgodot_android.so", shared_object(machine=62))
            with zipfile.ZipFile(path) as archive:
                libraries = preview.native.inventory(archive, False, "x86_64")
            for item in self.report["packages"]:
                item["libraries"] = libraries
            self.report["packages"][0].update(bytes=path.stat().st_size,
                                               sha256=hashlib.sha256(path.read_bytes()).hexdigest())
            (self.root / "preview.json").write_text(json.dumps(self.report))
            self.description = self.description.replace("arm64-v8a", "x86_64")
            self.assertEqual(installer.install(*args, abi="x86_64")["abi"], "x86_64")

    def test_targeted_splits_and_ephemeral_key(self):
        (self.root / "game.apk").unlink()
        old_env = dict(os.environ)
        self.badging = self.badging.replace("sdkVersion:'30'", "sdkVersion:'32'")
        result = self.install("splits")
        self.assertEqual(list(result["artifacts"]), ["game.aab"])
        self.assertEqual(result["device_spec"]["supportedAbis"], self.abis)
        self.assertCountEqual([item["file"] for item in result["installed"]],
                              ["base-master.apk", "assetPackInstallTime-master.apk", "base-arm64_v8a.apk"])
        self.key.assert_called_once()
        self.assertEqual(list(self.out.iterdir()), [])
        self.assertEqual(dict(os.environ), old_env)

    def test_reject_before_contacting_adb(self):
        for serial in ("1234", "localhost:5555", "emulator-5554;"):
            with self.subTest(serial=serial), self.assertRaisesRegex(ValueError, "serial"):
                installer.install(self.root, self.commit, serial, "apk", self.out)
        with self.assertRaisesRegex(ValueError, "mode"):
            self.install("update")
        with self.assertRaisesRegex(ValueError, "commit"):
            installer.install(self.root, "f" * 40, self.serial, "apk", self.out)
        self.report["build"]["describe"] = "different"
        with self.assertRaisesRegex(ValueError, "identity"):
            self.install()
        self.run.assert_not_called()

    def test_refuse_missing_or_modified_selected_payload_before_adb(self):
        for mode, name in (("apk", "game.apk"), ("splits", "game.aab")):
            path = self.root / name
            original = path.read_bytes()
            path.unlink()
            with self.assertRaisesRegex(ValueError, "missing regular preview"):
                self.install(mode)
            path.write_bytes(b"x" * len(original))
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                self.install(mode)
            path.write_bytes(original)
        self.run.assert_not_called()

    def test_require_both_receipts_and_refuse_traversal(self):
        self.report["packages"][1]["file"] = "../game.aab"
        with self.assertRaisesRegex(ValueError, "regular preview"):
            self.install()
        self.report["packages"].pop()
        with self.assertRaisesRegex(ValueError, "both"):
            self.install()
        self.run.assert_not_called()

    def test_reject_divergent_library_reports_or_missing_metadata(self):
        self.report["packages"][1]["libraries"] = {}
        with self.assertRaisesRegex(ValueError, "library reports"):
            self.install()
        self.report["packages"][1].pop("libraries")
        with self.assertRaisesRegex(ValueError, "invalid preview artifact"):
            self.install()
        self.run.assert_not_called()

    def test_clean_device_required(self):
        for packages, message in (("", "unavailable"), ("package:android\npackage:" + preview.PACKAGE, "already")):
            self.packages = packages
            with self.assertRaisesRegex(ValueError, message):
                self.install()
        self.assertFalse(self.installed)

    def test_malformed_splits_fail_before_install(self):
        for self.fault, message in (("missing assets", "missing base"), ("signer", "signer mismatch"),
                                    ("engine", "library inventory")):
            with self.assertRaisesRegex(ValueError, message):
                self.install("splits")
            self.assertEqual(list(self.out.iterdir()), [])
        self.abis = ["x86_64"]
        with self.assertRaisesRegex(ValueError, "ARM64"):
            self.install("splits")
        self.assertFalse(self.installed)

    def test_failure_or_changed_installed_files(self):
        for self.fault, message in (("install", "NO_MATCHING_ABIS"), ("dropped", "inventory"),
                                    ("substitution", "hash mismatch")):
            with self.assertRaisesRegex(ValueError, message):
                self.install("splits")
            self.assertEqual(list(self.out.iterdir()), [])

    def test_manifest_and_installed_identity(self):
        details = self.description
        for value, field in (("0.9.0", "versionName"), ("42", "versionCode"), ("arm64-v8a", "primaryCpuAbi")):
            self.description = details.replace(value, "wrong")
            with self.assertRaisesRegex(ValueError, field):
                self.install()
        self.badging += "uses-permission: name='android.permission.INTERNET'\n"
        with self.assertRaisesRegex(ValueError, "Internet"):
            self.install()


if __name__ == "__main__":
    unittest.main()
