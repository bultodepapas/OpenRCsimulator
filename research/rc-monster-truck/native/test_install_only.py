"""Exercise install-only through its CLI using disposable staged artifacts."""

import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


REPO = Path(__file__).resolve().parents[3]
NATIVE = Path("research/rc-monster-truck/native")


class InstallOnly(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="openrc-install-only-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for path in (NATIVE / "build.py", NATIVE / "toolchain-lock.json",
                     Path("research/native-slipstream/build.py"),
                     Path("research/native-slipstream/sources.json")):
            destination = self.root / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / path, destination)
        shutil.copytree(REPO / NATIVE / "src", self.root / NATIVE / "src")
        builder_path = self.root / NATIVE / "build.py"
        spec = importlib.util.spec_from_file_location("install_only_fixture_builder", builder_path)
        self.builder = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.builder)
        self.lock = self.builder.locked.load_lock()
        self.cache = self.builder.locked.TOOL_ROOT
        self.cache.mkdir(parents=True)
        self.inputs = []
        for platform in ("linux", "windows"):
            binary = self.cache / self.builder.expected_library_name(platform)
            binary.write_bytes((platform + " qualified binary").encode())
            self.builder.refresh_receipt(platform, binary, self.lock[platform], self.lock)
            self.inputs.extend((binary, self.cache / f"build-receipt.{platform}.json"))
        license_path = self.cache / "LICENSE.godot-cpp.md"
        shutil.copyfile(REPO / "research/rc-monster-truck/handling_probe/baseline_sources/app/native/ground_vehicle/LICENSE.godot-cpp.md", license_path)
        self.inputs.append(license_path)

    def invoke(self, *args):
        env = os.environ.copy()
        # The CLI must succeed without git, compilers, SCons or an engine on PATH.
        env["PATH"] = ""
        return subprocess.run([sys.executable, "-B", str(self.root / NATIVE / "build.py"), *args],
                              cwd=self.root, env=env, text=True, capture_output=True, timeout=30)

    def supported_host(self):
        host = self.builder.locked.host_platform_name()
        if host not in ("linux", "windows") or self.builder.locked.host_arch_name() != "x86_64":
            self.skipTest("host installation supports Windows/Linux x86_64")
        return host

    def test_mingw_development_requires_matching_parity_and_preserves_release_pins(self):
        lock = self.builder.mingw_development_lock(self.lock)
        dev = self.cache / "mingw"
        dev.mkdir()
        shutil.copyfile(self.inputs[-1], dev / self.inputs[-1].name)
        library = dev / self.builder.expected_library_name("windows")
        library.write_bytes(b"development DLL")
        with patch.object(self.builder.locked, "TOOL_ROOT", dev):
            row = self.builder.refresh_receipt("windows", library, lock["windows"], lock)
        with self.assertRaises(SystemExit):
            self.builder.validate_platform_receipt("windows", row, self.lock, self.builder.source_digest())
        args = ("--mingw-dev", "--install-only")
        log = dev / "parity-windows-latest.log"
        header = dict(row, extension_target="template_release", godot_version=lock["godot"]["version"])
        ok = "OPENRC_NATIVE_PARITY_OK checks=1\n"
        destination = self.root / "app/native/ground_vehicle"
        for changes, output in (({}, None), ({"binary_sha256": "0" * 64}, ok), ({"platform": "linux"}, ok),
                                ({}, ""), ({}, "SCRIPT ERROR: failure\n" + ok)):
            with self.subTest(changes=changes, output=output):
                if output is not None:
                    log.write_text(json.dumps({**header, **changes}) + "\n\n" + output)
                self.assertNotEqual(self.invoke(*args).returncode, 0)
                self.assertFalse(destination.exists())
        log.write_text(json.dumps(header) + "\n\n" + ok)
        result = self.invoke(*args)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        receipt = json.loads((destination / "build-receipt.json").read_text())
        self.assertTrue(receipt["development_host_only"])
        self.assertEqual(receipt["platforms"]["windows"], row)
        self.assertEqual(receipt["platforms"]["linux"], json.loads((self.cache / "build-receipt.linux.json").read_text()))
        self.assertEqual((destination / library.name).read_bytes(), library.read_bytes())

    def test_installs_exact_qualified_inputs_without_building(self):
        before = {path: path.read_bytes() for path in self.inputs}
        result = self.invoke("--install-only")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(before, {path: path.read_bytes() for path in self.inputs})
        destination = self.root / "app/native/ground_vehicle"
        for platform in ("linux", "windows"):
            name = self.builder.expected_library_name(platform)
            self.assertEqual((destination / name).read_bytes(), before[self.cache / name])
        self.assertEqual((destination / "LICENSE.godot-cpp.md").read_bytes(), before[self.inputs[-1]])
        receipt = json.loads((destination / "build-receipt.json").read_text())
        for platform in ("linux", "windows"):
            self.assertEqual(receipt["platforms"][platform], json.loads(
                before[self.cache / f"build-receipt.{platform}.json"]))
        self.assertTrue((destination / "openrc_ground_vehicle.gdextension").is_file())

    def test_missing_or_corrupt_inputs_fail_before_staging(self):
        for case in ("missing_binary", "binary_hash", "missing_receipt", "source_hash", "missing_license", "license_hash"):
            with self.subTest(case=case):
                before = {path: path.read_bytes() for path in self.inputs}
                if case == "missing_binary":
                    self.inputs[0].unlink()
                elif case == "binary_hash":
                    self.inputs[0].write_bytes(b"altered")
                elif case == "missing_receipt":
                    self.inputs[3].unlink()
                elif case == "source_hash":
                    receipt = json.loads(self.inputs[3].read_text())
                    receipt["source_sha256"] = "0" * 64
                    self.inputs[3].write_text(json.dumps(receipt))
                elif case == "missing_license":
                    self.inputs[-1].unlink()
                else:
                    self.inputs[-1].write_bytes(b"altered license")
                result = self.invoke("--install-only")
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertFalse((self.root / "app/native/ground_vehicle").exists())
                for path, contents in before.items():
                    path.write_bytes(contents)

    def test_build_options_cannot_be_combined_with_install_only(self):
        for options in (("--install-app",), ("--jobs", "2"), ("--output", "other"),
                        ("--godot", "other"), ("--skip-smoke",), ("--skip-parity",)):
            with self.subTest(options=options):
                result = self.invoke("--install-only", *options)
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertFalse((self.root / "app/native/ground_vehicle").exists())

    def test_host_only_stages_one_row_and_full_install_still_requires_both(self):
        host = self.supported_host()
        other = "windows" if host == "linux" else "linux"
        # Existing foreign files are preserved but never claimed by the host-only receipt.
        self.assertEqual(self.invoke("--install-only").returncode, 0)
        destination = self.root / "app/native/ground_vehicle"
        foreign = destination / self.builder.expected_library_name(other)
        foreign_bytes = foreign.read_bytes()
        (self.cache / self.builder.expected_library_name(other)).unlink()
        (self.cache / f"build-receipt.{other}.json").unlink()
        result = self.invoke("--install-host-only")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        receipt = json.loads((destination / "build-receipt.json").read_text())
        self.assertEqual(list(receipt["platforms"]), [host])
        self.assertIs(receipt["development_host_only"], True)
        self.assertEqual(foreign.read_bytes(), foreign_bytes)
        before = {p.name: p.read_bytes() for p in destination.iterdir()}
        self.assertNotEqual(self.invoke("--install-only").returncode, 0)
        self.assertEqual({p.name: p.read_bytes() for p in destination.iterdir()}, before)

    def test_host_only_refuses_corrupt_inputs_before_staging(self):
        host = self.supported_host()
        binary = self.cache / self.builder.expected_library_name(host)
        record = self.cache / f"build-receipt.{host}.json"
        license_path = self.cache / "LICENSE.godot-cpp.md"
        for case in ("binary", "source", "license"):
            with self.subTest(case=case):
                before = {p: p.read_bytes() for p in (binary, record, license_path)}
                if case == "binary":
                    binary.write_bytes(b"corrupt")
                elif case == "source":
                    row = json.loads(record.read_text())
                    row["source_sha256"] = "0" * 64
                    record.write_text(json.dumps(row))
                else:
                    license_path.write_bytes(b"corrupt")
                result = self.invoke("--install-host-only")
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertFalse((self.root / "app/native/ground_vehicle").exists())
                for path, contents in before.items(): path.write_bytes(contents)

    def test_host_only_refuses_build_flags_and_other_install_modes(self):
        for options in (("--install-only",), ("--install-app",), ("--jobs", "2"),
                        ("--output", "other"), ("--godot", "other"), ("--skip-smoke",), ("--skip-parity",)):
            with self.subTest(options=options):
                result = self.invoke("--install-host-only", *options)
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertFalse((self.root / "app/native/ground_vehicle").exists())

    def test_atomic_staging_preserves_old_bytes_on_locked_destination(self):
        destination = self.root / "installed-library"
        source = self.root / "new-library"
        destination.write_bytes(b"old mapped bytes")
        source.write_bytes(b"new bytes")
        with patch.object(self.builder.os, "replace", side_effect=PermissionError("locked library")):
            with self.assertRaises(PermissionError):
                self.builder.atomic_install(destination, source=source)
        self.assertEqual(destination.read_bytes(), b"old mapped bytes")
        self.assertEqual(list(self.root.glob(".openrc-native-*")), [])
        if os.name != "nt":
            old_inode = self.root / "mapped-inode"
            os.link(destination, old_inode)
            self.builder.atomic_install(destination, source=source)
            self.assertEqual(destination.read_bytes(), b"new bytes")
            self.assertEqual(old_inode.read_bytes(), b"old mapped bytes")

    def test_unsupported_host_installation_refuses_before_staging(self):
        for host, arch in (("macos", "arm64"), ("linux", "arm64"), ("windows", "arm64")):
            with self.subTest(host=host, arch=arch), \
                    patch.object(self.builder.locked, "host_platform_name", return_value=host), \
                    patch.object(self.builder.locked, "host_arch_name", return_value=arch):
                with self.assertRaises(SystemExit):
                    self.builder.stage_app_native(self.lock, self.inputs[-1], host_only=True)
                self.assertFalse((self.root / "app/native/ground_vehicle").exists())

    def test_late_install_failure_requires_and_allows_successful_reinstall(self):
        self.builder.stage_app_native(self.lock, self.inputs[-1])
        destination = self.root / "app/native/ground_vehicle"
        old_receipt = (destination / "build-receipt.json").read_bytes()
        library = self.cache / self.builder.expected_library_name("linux")
        library.write_bytes(b"replacement")
        self.builder.refresh_receipt("linux", library, self.lock["linux"], self.lock)
        replace = self.builder.os.replace

        def fail_late(source, target):
            if target.name == "LICENSE.godot-cpp.md": raise PermissionError("locked license")
            return replace(source, target)

        with patch.object(self.builder.locked, "host_platform_name", return_value="linux"), \
                patch.object(self.builder.locked, "host_arch_name", return_value="x86_64"):
            with patch.object(self.builder.os, "replace", side_effect=fail_late):
                with self.assertRaises(PermissionError):
                    self.builder.stage_app_native(self.lock, self.inputs[-1], host_only=True)
            self.assertEqual((destination / "build-receipt.json").read_bytes(), old_receipt)
            self.assertEqual((destination / library.name).read_bytes(), b"replacement")
            self.assertEqual(list(destination.glob(".openrc-native-*")), [])
            self.builder.stage_app_native(self.lock, self.inputs[-1], host_only=True)
        receipt = json.loads((destination / "build-receipt.json").read_text())
        self.assertEqual(list(receipt["platforms"]), ["linux"])
        self.assertEqual(receipt["platforms"]["linux"], json.loads(
            (self.cache / "build-receipt.linux.json").read_text()))


if __name__ == "__main__":
    unittest.main()
