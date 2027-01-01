"""AND-01. Check the desktop/Android contract without an SDK or a signing service."""
import configparser
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.android import preview


class AndroidPreviewTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.selection = dict(tag="v0.10.0-rc.2", tag_object="a" * 40, source="b" * 40,
                              project_version="0.10.0")
        self.release = preview.identity(self.selection, 234, "2027-01-01T00:00:00+00:00", "a" * 40)

    def test_pc_identity_and_code(self):
        self.assertEqual(self.release["version_name"], "0.10.0-rc.2")
        self.assertEqual(self.release["build"]["describe"], self.selection["tag"])
        self.assertEqual(self.release["build"]["commit"], self.selection["source"])
        for obj in (None, "c" * 40):
            with self.assertRaisesRegex(ValueError, "tag object"):
                preview.identity(self.selection, 234, "date", obj)
        for code in (0, 2_100_000_001):
            with self.assertRaisesRegex(ValueError, "version code"):
                preview.identity(self.selection, code, "date", "a" * 40)
        branch = preview.identity(dict(self.selection, tag=None, tag_object=None), 1, "date", None)
        self.assertEqual(branch["version_name"], "0.10.0")
        self.assertEqual(branch["build"]["describe"], self.selection["source"])

    def test_disposable_project_follows_desktop_without_ignored_binaries(self):
        app = self.root / "app"
        app.mkdir()
        source = (ROOT / "app/export_presets.cfg").read_text(encoding="utf-8")
        source = source.replace('include_filter="', 'include_filter="data/future/*.json, ')
        (app / "export_presets.cfg").write_text(source, encoding="utf-8")
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)
        subprocess.run(["git", "add", "app"], cwd=self.root, check=True)
        (app / "unknown.so").write_bytes(b"desktop")
        binding = self.root / preview.source_guards.BINDING
        binding.parent.mkdir(parents=True)
        binding.write_bytes(b"qualified")
        staged = self.root / "scratch"
        preview.stage_project(self.root, staged, self.release)
        self.assertFalse((staged / "unknown.so").exists())
        self.assertEqual((staged / binding.relative_to(app)).read_bytes(), b"qualified")
        self.assertEqual((app / "export_presets.cfg").read_text(encoding="utf-8"), source)
        config = configparser.ConfigParser(interpolation=None)
        config.read(staged / "export_presets.cfg", encoding="utf-8")
        cfg, opts = config["preset.0"], config["preset.0.options"]
        self.assertEqual(cfg["platform"], '"Android"')
        self.assertIn("data/future/*.json", cfg["include_filter"])
        self.assertIn("data/gpu/capability.json", cfg["include_filter"])
        self.assertNotIn("native/", cfg["include_filter"])
        self.assertIn("native/*", cfg["exclude_filter"])
        self.assertEqual(opts["version/name"], '"0.10.0-rc.2"')
        self.assertEqual(opts["version/code"], "234")
        self.assertEqual(opts["gradle_build/export_format"], "1")
        self.assertEqual([k for k in opts if k.startswith("architectures/") and opts.getboolean(k)],
                         ["architectures/arm64-v8a"])
        self.assertFalse(opts.getboolean("permissions/internet"))

    def make_package(self, kind, fault=""):
        path = self.root / ("game." + kind)
        assets, libs = ("assetPackInstallTime/assets/", "base/lib/") if kind == "aab" else ("assets/", "lib/")
        build = self.release["build"].copy()
        if fault == "identity":
            build["commit"] = "c" * 40
        with zipfile.ZipFile(path, "w") as z:
            z.writestr(libs + "arm64-v8a/libgodot_android.so", b"engine")
            z.writestr(assets + "assets.sparsepck", b"index")
            z.writestr(assets + "build_info.json", json.dumps(build))
            z.writestr(assets + preview.STIK, b"modified" if fault == "aircraft" else b"stik")
            z.writestr(assets + "data/aircraft_customization_package.json", b"presentation")
            if fault != "proof":
                z.writestr(assets + "data/aircraft_models/package_proofs.json", b"model")
            if fault == "telemetry":
                z.writestr(assets + "telemetry_release.json", b"unexpected")
            if fault == "abi":
                z.writestr(libs + "x86_64/desktop.so", b"desktop")
        return path

    def test_package_checks_both_layouts_and_declines_wrong_payloads(self):
        for kind in ("aab", "apk"):
            path = self.make_package(kind)
            report = preview.inspect_package(path, self.release, b"stik")
            self.assertEqual(report["bytes"], path.stat().st_size)
            self.assertEqual(len(report["sha256"]), 64)
            for fault, text in (("proof", "missing Android"), ("identity", "identity"),
                                ("abi", "ABI"), ("telemetry", "telemetry"), ("aircraft", "aircraft")):
                with self.subTest(kind=kind, fault=fault), self.assertRaisesRegex(ValueError, text):
                    preview.inspect_package(self.make_package(kind, fault), self.release, b"stik")

    def test_manifest_matches_shared_version_offline_and_sdk(self):
        good = ("package: name='org.openrcsimulator.preview' versionCode='234' versionName='0.10.0-rc.2'\n"
                "sdkVersion:'30'\ntargetSdkVersion:'36'\n")
        preview.verify_manifest(good, self.release)
        for bad in ("", good.replace("rc.2", "rc.1"), good.replace("234", "123"),
                    good.replace("36", "35"), good.replace(".preview", ".production"),
                    good + "uses-permission: name='android.permission.INTERNET'"):
            with self.assertRaises(ValueError):
                preview.verify_manifest(bad, self.release)

    def test_bundletool_rejects_unverified_cache(self):
        tools = self.root / ".tools"
        tools.mkdir()
        (tools / f"bundletool-all-{preview.BUNDLETOOL}.jar").write_bytes(b"wrong tool")
        with patch.object(preview, "ROOT", self.root), self.assertRaisesRegex(ValueError, "cached bundletool"):
            preview.bundletool()

    def test_android_template_and_editor_settings_stay_in_scratch(self):
        sdk, java, work = self.root / "sdk", self.root / "jdk", self.root / "scratch"
        tools = sdk / "build-tools" / preview.BUILD_TOOLS
        env = dict(JAVA_HOME=str(java), ANDROID_HOME=str(sdk))
        for path in (java / "bin/java", java / "bin/keytool", tools / "aapt", tools / "apksigner", tools / "zipalign",
                     sdk / f"platforms/android-{preview.TARGET_SDK}/android.jar"):
            path.parent.mkdir(parents=True, exist_ok=True)
            path.touch()
        archive = self.root / "templates.tpz"
        with zipfile.ZipFile(archive, "w") as z:
            z.writestr("templates/version.txt", "4.8.beta2\n")
            z.writestr("templates/android_source.zip", b"gradle")
            z.writestr("templates/macos.zip", b"desktop")
        with (patch.object(preview.subprocess, "check_output", side_effect=["editor", str(archive)]) as getter,
              patch.object(preview.subprocess, "run") as keytool):
            self.assertEqual(preview.prepare_tools(work, env), ("editor", tools, "4.8.beta2"))
            self.assertEqual(getter.call_args.args[0], ["app/get-templates.sh", "--archive"])
            self.assertIn(work / "trial.keystore", keytool.call_args.args[0])
        dest = Path(env["XDG_DATA_HOME"]) / "godot/export_templates/4.8.beta2"
        self.assertEqual((dest / "android_source.zip").read_bytes(), b"gradle")
        self.assertFalse((dest / "macos.zip").exists())
        settings = Path(env["XDG_CONFIG_HOME"]) / "godot/editor_settings-4.8.tres"
        self.assertIn(str(sdk), settings.read_text())
        self.assertEqual(env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"], str(work / "trial.keystore"))

    def test_local_qualification_must_match_this_revision(self):
        binding = self.root / preview.source_guards.BINDING
        binding.parent.mkdir(parents=True)
        with patch.object(preview.qualify, "plan", return_value=({"solver": "expected"}, [])):
            with self.assertRaisesRegex(ValueError, "companion binding"):
                preview.check_local_binding(self.root)
            binding.write_bytes(preview.qualify.encode({"solver": "expected"}))
            preview.check_local_binding(self.root)
        with patch.object(preview.qualify, "plan", return_value=({}, [])):
            with self.assertRaisesRegex(ValueError, "companion binding"):
                preview.check_local_binding(self.root)

    def test_one_import_one_bundle_and_only_report_a_verified_pair(self):
        stik = self.root / "app" / preview.STIK
        stik.parent.mkdir(parents=True)
        stik.write_bytes(b"stik")
        exported = []

        def run(command, *, env, **kwargs):
            self.assertEqual(env["OPENRC_BUILD_COMMIT"], self.selection["source"])
            self.assertNotIn("OPENRC_TELEMETRY_RELEASE_TAG", env)
            self.assertNotIn("OPENRC_CLUB_DIRECTORY", env)
            self.assertEqual(env["OPENRC_TELEMETRY_DISABLE"], "1")
            if "--export-release" in command:
                exported.append(self.make_package("aab").replace(command[-1]))
            else:
                self.assertEqual(command[-1], "--import")

        def derive(work, env, aab, apk, tools, release):
            self.assertEqual(aab, exported[-1])
            self.make_package("apk", fault).replace(apk)

        with (patch.object(preview, "ROOT", self.root),
              patch.dict(preview.os.environ, OPENRC_TELEMETRY_RELEASE_TAG="v1", OPENRC_CLUB_DIRECTORY="runtime"),
              patch.object(preview, "prepare_tools", return_value=("editor", "tools", "4.8.beta2")),
              patch.object(preview, "stage_project"), patch.object(preview, "make_apk", side_effect=derive),
              patch.object(preview.subprocess, "run", side_effect=run) as checked,
              patch("builtins.print")):
            fault = ""
            out = self.root / "good"
            preview.build(out, self.release)
            self.assertEqual(checked.call_count, 2)
            self.assertEqual(len(exported), 1)
            report = json.loads((out / "preview.json").read_text())
            self.assertFalse(report["device_tested"])
            self.assertEqual([Path(p["file"]).suffix for p in report["packages"]], [".aab", ".apk"])
            self.assertEqual(set(report["seconds"]), {"android-import", "android-bundle", "derive-and-check-apk"})
            fault = "identity"
            with self.assertRaisesRegex(ValueError, "identity"):
                preview.build(self.root / "bad", self.release)
            self.assertFalse((self.root / "bad/preview.json").exists())

    def test_ci_builds_from_qualified_source_without_publication(self):
        ci = (ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        jobs = dict(re.findall(r"^  ([\w-]+):\n(.*?)(?=^  [\w-]+:|\Z)", ci, re.M | re.S))
        job = jobs["android-preview"]
        self.assertRegex(ci, r"android_trial:\n +description:[^\n]*\n +type: boolean\n +default: false")
        self.assertIn("needs: scope", job)
        self.assertIn("if: inputs.android_trial || (github.event_name == 'push' && "
                      "startsWith(github.ref, 'refs/tags/v') && needs.scope.outputs.tag_object != '')", job)
        self.assertIn("OPENRC_EXPECTED_TAG_OBJECT: ${{ needs.scope.outputs.tag_object }}", job)
        self.assertIn("needs.scope.outputs.companion_binding", job)
        self.assertLess(job.index("qualify.py --receive"), job.index("tools/android/preview.py"))
        self.assertIn("fetch-depth: 0", job)
        self.assertIn("github.ref_type == 'tag' && github.sha", job)
        self.assertNotIn("secrets.", job)
        self.assertNotIn("contents: write", job)
        self.assertNotIn("android-preview", jobs["release"])


if __name__ == "__main__":
    unittest.main()
