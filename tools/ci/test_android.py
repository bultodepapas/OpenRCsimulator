"""AND-01. Check the desktop/Android contract without an SDK or a signing service."""
import configparser
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.android import preview


def shared_object(*, machine=183, alignment=16384, address=0x4100, relro=0x3f00):
    """Two LOAD segments. RELRO normally ends at 0x8000, before writable data."""
    header = struct.pack("<16sHHIQQQIHHHHHH", b"\x7fELF\x02\x01\x01", 3, machine, 1,
                         0, 64, 0, 0, 64, 56, 3 if relro else 2, 0, 0, 0)
    code = struct.pack("<IIQQQQQQ", 1, 5, 0, 0, 0, 256, 256, 16384)
    data = struct.pack("<IIQQQQQQ", 1, 6, 256, address, 0, 256, 0x4000, alignment)
    protected = struct.pack("<IIQQQQQQ", 0x6474e552, 4, 256, address, 0, 256, relro, 1) if relro else b""
    return (header + code + data + protected).ljust(512, b"\0")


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
        (self.root / "site").mkdir()
        shutil.copyfile(ROOT / "site/favicon.svg", self.root / "site/favicon.svg")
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
        feature = json.loads(cfg["custom_features"])
        self.assertEqual(feature, "openrc_android_preview")
        self.assertIn(f'OS.has_feature("{feature}")', (ROOT / "app/app_root.gd").read_text(encoding="utf-8"))
        self.assertIn(f"config/quit_on_go_back.{feature}=false",
                      (ROOT / "app/project.godot").read_text(encoding="utf-8"))
        self.assertIn("data/future/*.json", cfg["include_filter"])
        self.assertIn("data/gpu/capability.json", cfg["include_filter"])
        self.assertNotIn("native/", cfg["include_filter"])
        self.assertIn("native/*", cfg["exclude_filter"])
        self.assertEqual(opts["version/name"], '"0.10.0-rc.2"')
        self.assertEqual(opts["version/code"], "234")
        self.assertEqual(opts["gradle_build/export_format"], "1")
        icon = json.loads(opts["launcher_icons/main_192x192"]).removeprefix("res://")
        self.assertEqual((staged / icon).read_bytes(), (ROOT / "site/favicon.svg").read_bytes())
        self.assertFalse(opts.getboolean("gradle_build/compress_native_libraries"))
        self.assertEqual([k for k in opts if k.startswith("architectures/") and opts.getboolean(k)],
                         ["architectures/arm64-v8a"])
        self.assertFalse(opts.getboolean("permissions/internet"))
        self.assertEqual(json.loads(opts["command_line/extra_args"]), "")
        diagnostic = preview.preset(source, dict(self.release, diagnostic_no_audio=True))
        self.assertIn('command_line/extra_args="--audio-driver Dummy"', diagnostic)
        emulator = preview.preset(source, dict(self.release, emulator_x86_64=True))
        self.assertIn("architectures/arm64-v8a=false", emulator)
        self.assertIn("architectures/x86_64=true", emulator)
        self.assertIn('command_line/extra_args=""', emulator)

    def test_local_import_seed_is_isolated_and_excludes_editor_configuration(self):
        cache = self.root / "app/.godot/imported"
        cache.mkdir(parents=True)
        (cache.parent / "local.cfg").write_text("editor state")
        resource = cache / "sky.ctex"
        resource.write_bytes(b"texture")
        project = self.root / "copy"
        preview.seed_imports(self.root, project)
        self.assertFalse((project / ".godot/local.cfg").exists())
        copy = project / ".godot/imported/sky.ctex"
        self.assertEqual(copy.read_bytes(), resource.read_bytes())
        copy.write_bytes(b"reimported")
        self.assertEqual(resource.read_bytes(), b"texture")
        (cache / "nested").mkdir()
        with self.assertRaisesRegex(ValueError, "unexpected import"):
            preview.seed_imports(self.root, self.root / "next")

    def make_package(self, kind, fault=""):
        path = self.root / ("game." + kind)
        assets, libs = ("assetPackInstallTime/assets/", "base/lib/") if kind == "aab" else ("assets/", "lib/")
        build = self.release["build"].copy()
        if fault == "identity":
            build["commit"] = "c" * 40
        with zipfile.ZipFile(path, "w") as z:
            z.writestr(libs + "arm64-v8a/libgodot_android.so", shared_object() + (b"x" if fault == "engine" else b""),
                       compress_type=zipfile.ZIP_DEFLATED if kind == "aab" else zipfile.ZIP_STORED)
            z.writestr(assets + "assets.sparsepck", b"index")
            z.writestr(assets + "project.binary", b"project")
            z.writestr(assets + "input/touch_sticks.gd", b"sticks")
            if fault != "touch":
                z.writestr(assets + "ui/touch_flight.gdc", b"controls")
            z.writestr(assets + "ui/touch_flight.gd.remap", b'path="res://ui/touch_flight.gdc"'
                       if fault != "remap" else b'path="res://wrong.gdc"')
            if fault != "observer":
                z.writestr(assets + "ui/android_preview_observer.gdc", b"observer")
            target = "res://ui/android_preview_observer.gdc"
            if fault == "observer_remap":
                target += ".old"
            z.writestr(assets + "ui/android_preview_observer.gd.remap", f'[remap]\n\npath="{target}"\n')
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
            engine = report["libraries"]["libgodot_android.so"]
            self.assertEqual((engine["min_alignment"], engine["load_segments"]), (16384, 2))
            self.assertEqual(engine["bytes"], 512)
            for fault, text in (("proof", "missing Android"), ("identity", "identity"),
                                ("touch", "touch_flight"), ("remap", "touch_flight"),
                                ("observer", "android_preview_observer"), ("observer_remap", "android_preview_observer"),
                                ("abi", "ABI"), ("telemetry", "telemetry"), ("aircraft", "aircraft")):
                with self.subTest(kind=kind, fault=fault), self.assertRaisesRegex(ValueError, text):
                    preview.inspect_package(self.make_package(kind, fault), self.release, b"stik")

    def test_checks_every_elf_in_both_packages(self):
        for kind in ("aab", "apk"):
            prefix = "base/lib/" if kind == "aab" else "lib/"
            for data, error in ((b"invalid", "header"), (shared_object(machine=62), "ARM64"),
                                (shared_object()[:80], "program table"), (shared_object()[:-1], "bounds"),
                                (shared_object(alignment=4096), "PT_LOAD"),
                                (shared_object(alignment=24576), "PT_LOAD"),
                                (shared_object(address=0x4101), "PT_LOAD"),
                                (shared_object(relro=0x1000), "GNU_RELRO")):
                with self.subTest(kind=kind, error=error):
                    path = self.make_package(kind)
                    with zipfile.ZipFile(path, "a") as z:
                        z.writestr(prefix + "arm64-v8a/libextra.so", data)
                    with self.assertRaisesRegex(ValueError, "libextra.so.*" + error):
                        preview.inspect_package(path, self.release, b"stik")

    def test_relro_can_be_absent_or_reach_end_of_load(self):
        path = self.make_package("apk")
        with zipfile.ZipFile(path, "a") as z:
            z.writestr("lib/arm64-v8a/libone.so", shared_object(relro=0))
            z.writestr("lib/arm64-v8a/libtwo.so", shared_object(relro=0x4000))
        self.assertEqual(len(preview.inspect_package(path, self.release, b"stik")["libraries"]), 3)

    def test_rejects_hidden_abi_and_compressed_apk_libraries(self):
        for kind, name, error in (("aab", "feature/lib/x86/libextra.so", "ABI"),
                                  ("apk", "lib/arm64-v8a/libextra.so", "compressed")):
            path = self.make_package(kind)
            with zipfile.ZipFile(path, "a") as z:
                z.writestr(name, shared_object(), compress_type=zipfile.ZIP_DEFLATED)
            with self.assertRaisesRegex(ValueError, error):
                preview.inspect_package(path, self.release, b"stik")

    def test_bundletool_alignment_is_checked_before_building_apks(self):
        good = '{"optimizations":{"uncompressNativeLibraries":{"enabled":true,"alignment":"PAGE_ALIGNMENT_16K"}}}'
        self.assertEqual(preview.verify_bundle_config(good), "PAGE_ALIGNMENT_16K")
        env = {"JAVA_HOME": "/jdk"}
        for output in ("{}", good.replace("16K", "4K"), good.replace("true", "false")):
            with (patch.object(preview, "bundletool", return_value="tool.jar"),
                  patch.object(preview.subprocess, "check_output", return_value=output) as dump,
                  patch.object(preview.subprocess, "run") as run, self.assertRaisesRegex(ValueError, "16 KB")):
                preview.make_apk(self.root, env, "app.aab", "app.apk", self.root, self.release)
            self.assertEqual(dump.call_args.args[0][-3:], ["dump", "config", "--bundle=app.aab"])
            run.assert_not_called()

    def test_manifest_matches_shared_version_offline_and_sdk(self):
        good = ("package: name='org.openrcsimulator.preview' versionCode='234' versionName='0.10.0-rc.2'\n"
                "sdkVersion:'30'\ntargetSdkVersion:'36'\n")
        preview.verify_manifest(good, self.release)
        for bad in ("", good.replace("rc.2", "rc.1"), good.replace("234", "123"),
                    good.replace("36", "35"), good.replace(".preview", ".production"),
                    good + "uses-permission: name='android.permission.INTERNET'"):
            with self.assertRaises(ValueError):
                preview.verify_manifest(bad, self.release)

        split = good.replace("sdkVersion:'30'", "sdkVersion:'32'")
        preview.verify_manifest(split, self.release, device_sdk=36)
        for bad, sdk in ((split, None), (split, 31), (split.replace("32", "29"), 36),
                         (split.replace("36", "35"), 36), (split + "sdkVersion:'30'\n", 36)):
            with self.assertRaisesRegex(ValueError, "SDK mismatch"):
                preview.verify_manifest(bad, self.release, device_sdk=sdk)

    def test_bundletool_rejects_unverified_cache(self):
        tools = self.root / ".tools"
        tools.mkdir()
        (tools / f"bundletool-all-{preview.BUNDLETOOL}.jar").write_bytes(b"wrong tool")
        with patch.object(preview, "ROOT", self.root), self.assertRaisesRegex(ValueError, "cached bundletool"):
            preview.bundletool()

    def test_asset_compression_requires_the_same_pack_and_16k_instructions(self):
        aab = self.make_package("aab")
        self.assertFalse(preview.compact_bundle(self.root, {}, aab))
        env = {"JAVA_HOME": "/jdk", "GODOT_ANDROID_KEYSTORE_RELEASE_PATH": "key"}
        config = dict(optimizations=dict(uncompressNativeLibraries=dict(enabled=True, alignment="PAGE_ALIGNMENT_16K")),
                      compression=dict(installTimeAssetModuleDefaultCompression="COMPRESSED"))
        signed = self.root / "compact.aab"
        shutil.copyfile(aab, signed)
        with zipfile.ZipFile(signed, "a") as archive:
            archive.writestr("assetPackInstallTime/assets/extra.txt", b"wrong")
        with patch.object(preview, "bundletool", return_value="bundletool"), \
                patch.object(preview.subprocess, "run"), \
                patch.object(preview.subprocess, "check_output", return_value=json.dumps(config)) as dump:
            with self.assertRaisesRegex(ValueError, "assets changed"):
                preview.sign_compact_bundle(self.root, env, aab, "unsigned")
            config["compression"] = {}
            dump.return_value = json.dumps(config)
            with self.assertRaisesRegex(ValueError, "compression"):
                preview.sign_compact_bundle(self.root, env, aab, "unsigned")

    def test_android_template_and_editor_settings_stay_in_scratch(self):
        sdk, java, work = self.root / "sdk", self.root / "jdk", self.root / "scratch"
        tools = sdk / "build-tools" / preview.BUILD_TOOLS
        env = dict(JAVA_HOME=str(java), ANDROID_HOME=str(sdk), PATH="other-tools")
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
            self.assertEqual(env["PATH"].split(os.pathsep), [str(java / "bin"), "other-tools"])
            self.assertEqual(getter.call_args.args[0], ["app/get-templates.sh", "--archive"])
            self.assertIn(work / "trial.keystore", keytool.call_args.args[0])
        dest = Path(env["XDG_DATA_HOME"]) / "godot/export_templates/4.8.beta2"
        self.assertEqual((dest / "android_source.zip").read_bytes(), b"gradle")
        self.assertFalse((dest / "macos.zip").exists())
        settings = Path(env["XDG_CONFIG_HOME"]) / "godot/editor_settings-4.8.tres"
        self.assertIn(str(sdk), settings.read_text())
        self.assertEqual(env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"], str(work / "trial.keystore"))

    @unittest.skipUnless(os.getenv("OPENRC_ANDROID_TEST_AAR"), "optional Android SDK and Godot AAR test")
    def test_sdk_packaging(self):
        """Exercise the real post-export tools without importing the simulator or installing an app."""
        env = os.environ.copy()
        tools = preview.android_tools(env)
        preview.trial_key(self.root, env)
        platform = Path(env["ANDROID_HOME"]) / f"platforms/android-{preview.TARGET_SDK}/android.jar"

        def module(name, attributes, children):
            manifest = self.root / "AndroidManifest.xml"
            manifest.write_text(
                '<manifest xmlns:dist="http://schemas.android.com/apk/distribution" '
                'xmlns:android="http://schemas.android.com/apk/res/android" '
                f'package="{preview.PACKAGE}" {attributes}>{children}</manifest>', encoding="utf-8")
            compiled = self.root / "compiled.zip"
            subprocess.run([tools / "aapt2", "link", "--proto-format", "-I", platform, "--manifest", manifest,
                            "-o", compiled], check=True, env=env)
            with zipfile.ZipFile(compiled) as src, zipfile.ZipFile(self.root / name, "w") as dst:
                dst.writestr("manifest/AndroidManifest.xml", src.read("AndroidManifest.xml"))
                if name == "base.zip":
                    dst.writestr("resources.pb", src.read("resources.pb"))

        module("base.zip", f'android:versionCode="{self.release["version_code"]}" '
               f'android:versionName="{self.release["version_name"]}"',
               f'<uses-sdk android:minSdkVersion="{preview.MIN_SDK}" android:targetSdkVersion="{preview.TARGET_SDK}"/>'
               '<application android:extractNativeLibs="false" android:hasCode="false"/>')
        with (zipfile.ZipFile(env["OPENRC_ANDROID_TEST_AAR"]) as aar,
              zipfile.ZipFile(self.root / "base.zip", "a") as base):
            for name in aar.namelist():
                if name.startswith("jni/arm64-v8a/") and name.endswith(".so"):
                    with aar.open(name) as src, base.open("lib/" + name[4:], "w") as dst:
                        shutil.copyfileobj(src, dst)
        module("assetPackInstallTime.zip", 'split="assetPackInstallTime"',
               '<dist:module dist:type="asset-pack"><dist:delivery><dist:install-time/></dist:delivery>'
               '<dist:fusing dist:include="true"/></dist:module>')
        with (zipfile.ZipFile(self.make_package("aab")) as fixture,
              zipfile.ZipFile(self.root / "assetPackInstallTime.zip", "a") as pack):
            for name in fixture.namelist():
                if name.startswith("assetPackInstallTime/"):
                    pack.writestr(name.removeprefix("assetPackInstallTime/"), fixture.read(name))

        config = self.root / "config.json"
        config.write_text('{"optimizations":{"uncompressNativeLibraries":'
                          '{"enabled":true,"alignment":"PAGE_ALIGNMENT_16K"}}}', encoding="utf-8")
        aab, apk = self.root / "sdk.aab", self.root / "sdk.apk"
        subprocess.run([Path(env["JAVA_HOME"]) / "bin/java", "-jar", preview.bundletool(), "build-bundle",
                        "--modules=base.zip,assetPackInstallTime.zip", f"--config={config}", f"--output={aab}"],
                       check=True, cwd=self.root, env=env)
        if (Path(env["JAVA_HOME"]) / "bin/jarsigner").is_file():
            with patch.object(preview, "COMPACT_ASSETS_AT", 1):
                self.assertTrue(preview.compact_bundle(self.root, env, aab))
        bundle = preview.inspect_package(aab, self.release, b"stik")
        self.assertEqual(preview.make_apk(self.root, env, aab, apk, tools, self.release), "PAGE_ALIGNMENT_16K")
        universal = preview.inspect_package(apk, self.release, b"stik")
        self.assertEqual(bundle["libraries"], universal["libraries"])

        # Also exercise the store-style layout without an emulator or device.
        spec = self.root / "device.json"
        spec.write_text(json.dumps(dict(supportedAbis=["arm64-v8a"], supportedLocales=["en"],
                                        screenDensity=420, sdkVersion=preview.TARGET_SDK)), encoding="utf-8")
        dest = self.root / "device"
        preview.build_apks(env, aab, dest, spec)
        for split in dest.rglob("*.apk"):
            preview.verify_apk(tools, env, split)
        base = dest / "splits/base-master.apk"
        badging = subprocess.check_output([tools / "aapt", "dump", "badging", base], text=True, env=env)
        preview.verify_manifest(badging, self.release, device_sdk=preview.TARGET_SDK)
        with zipfile.ZipFile(dest / "splits/base-arm64_v8a.apk") as abi:
            self.assertEqual(preview.native.inventory(abi, bundle=False), bundle["libraries"])
        with zipfile.ZipFile(dest / "asset-slices/assetPackInstallTime-master.apk") as assets:
            self.assertEqual(json.loads(assets.read("assets/build_info.json")), self.release["build"])
            self.assertEqual(assets.read("assets/" + preview.STIK), b"stik")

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
            return "PAGE_ALIGNMENT_16K"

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
            self.assertEqual(report["bundle_alignment"], "PAGE_ALIGNMENT_16K")
            self.assertEqual(report["packages"][0]["libraries"], report["packages"][1]["libraries"])
            self.assertEqual([Path(p["file"]).suffix for p in report["packages"]], [".aab", ".apk"])
            self.assertEqual(set(report["seconds"]), {"android-import", "android-bundle", "derive-and-check-apk"})
            for fault, error in (("identity", "identity"), ("engine", "native libraries differ")):
                with self.assertRaisesRegex(ValueError, error):
                    preview.build(self.root / fault, self.release)
                self.assertFalse((self.root / fault / "preview.json").exists())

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
