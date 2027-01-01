#!/usr/bin/env python3
"""AND-02. Check the evidence and control paths without a connected emulator."""
import base64
from copy import deepcopy
import hashlib
import json
from pathlib import Path
from types import SimpleNamespace
import tempfile
import unittest
from unittest.mock import Mock, patch
import zipfile

import android_probe as probe


class AndroidProbeTests(unittest.TestCase):
    def setUp(self):
        self.receipt = {
            "research": {"mutant": False, "godot": probe.locked.load_lock()["godot"]},
            "token": "a" * 32, "descriptor": "b" * 64,
            "references": {f"data/aircraft/{plane}.json": plane for plane in probe.PLANES},
        }
        self.event = {
            "token": self.receipt["token"], "descriptor": self.receipt["descriptor"],
            "os": "Android", "arch": "arm64", "engine": "4.8-beta2 (official)",
            "revision": "cafc17a192acf67903910a68aeb3c076c0907a4b", "preloaded": False, "tick_hz": 240,
            "identity": dict(backend="native", backend_version=probe.BACKEND_VERSION, abi=2, abi_version=2),
            "seed": 20261027, "aircraft": {plane: plane for plane in probe.PLANES},
            "before": dict(available=True, fpcr=0), "after": dict(available=True, fpcr=0),
            "counts": dict(scalar=13, packed=13, literals=248, surface=78),
            "examples": [], "mismatches": {},
        }
        self.event["counts"].update({f"math_{i}": 2777 for i in range(14)})
        for plane in probe.PLANES:
            self.event["counts"].update({f"{plane}_{part}": 256 for part in ("air", "global", "loads")})

    def test_reject_wrong_identity_fallback_partial_run_and_byte_differences(self):
        probe.validate(self.event, self.receipt)
        for field, value in (("arch", "x86_64"), ("os", "Linux"), ("engine", "4.7"),
                             ("revision", "a" * 40), ("tick_hz", 60), ("preloaded", True),
                             ("descriptor", "a" * 64), ("token", "stale"), ("seed", 0),
                             ("identity", dict(self.event["identity"], abi_version=1)),
                             ("identity", {"backend": "gdscript_reference"}),
                             ("aircraft", {}), ("before", {"available": False}),
                             ("after", dict(available=True, fpcr=1)),
                             ("counts", dict(self.event["counts"], math_8=2776)),
                             ("mismatches", {"math_0": 1})):
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                probe.validate(dict(self.event, **{field: value}), self.receipt)

    def test_mutation_must_fail_in_the_expected_component(self):
        receipt = deepcopy(self.receipt)
        receipt["research"]["mutant"] = True
        with self.assertRaisesRegex(ValueError, "control variant"):
            probe.validate(self.event, receipt)
        with self.assertRaisesRegex(ValueError, "control variant"):
            probe.validate(self.event, self.receipt, mutant=True)
        with self.assertRaisesRegex(ValueError, "negative control"):
            probe.validate(self.event, receipt, mutant=True)
        group = probe.PLANES[0] + "_global"
        event = dict(self.event, mismatches={group: 1}, examples=[[group, 0, "00", "01"]])
        probe.validate(event, receipt, mutant=True)
        with self.assertRaisesRegex(ValueError, "byte differences"):
            probe.validate(event, self.receipt)
        event["mismatches"]["math_1"] = 1
        with self.assertRaisesRegex(ValueError, "negative control"):
            probe.validate(event, receipt, mutant=True)

    def test_never_mutate_unowned_or_reused_emulator(self):
        device, adb = Mock(), Mock(return_value="openrc_other\r\nOK\r\n")
        with self.assertRaisesRegex(ValueError, "disposable"):
            probe.prepare(device, adb, "openrc_ours")
        adb.assert_called_once_with("emu", "avd", "name")
        self.assertEqual(device.mock_calls, [])
        adb.return_value = "openrc_ours\r\nOK\r\n"
        device.shell.return_value = "package:" + probe.PACKAGE
        with self.assertRaisesRegex(ValueError, "already installed"):
            probe.prepare(device, adb, "openrc_ours")
        device.prepare_device.assert_not_called()

    def test_reject_wrong_build_or_descriptor_before_export(self):
        lock = probe.locked.load_lock()
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            receipt = dict(format="openrc-android-kernel-research v1", qualified=False, mutant=False,
                           abi=probe.ABI_VERSION, backend=probe.BACKEND_VERSION, godot=lock["godot"],
                           android=lock["android"], godot_cpp=lock["godot_cpp"]["commit"],
                           scons=lock["scons"]["version"], sources_sha256=probe.source_digest(),
                           lock_sha256=probe.sha256_file(probe.locked.LOCK_PATH), library={"sha256": "a" * 64})
            path = root / "research.json"
            for variant in ({"abi": 1}, {"qualified": True}, {"mutant": 0}, {"sources_sha256": "stale"}):
                path.write_text(json.dumps(dict(receipt, **variant)))
                with self.subTest(variant=variant), self.assertRaisesRegex(ValueError, "research build"):
                    probe.inputs(root, {})
            path.write_text(json.dumps(receipt))
            descriptor = root / probe.EXTENSION
            descriptor.write_bytes(b"unexpected")
            with self.assertRaisesRegex(ValueError, "descriptor"):
                probe.inputs(root, {})
            descriptor.write_bytes(probe.android.descriptor(lock))
            with patch.object(probe.android, "toolchain"), patch.object(probe.android, "inspect", return_value={}):
                with self.assertRaisesRegex(ValueError, "library changed"):
                    probe.inputs(root, {"ANDROID_HOME": "/fixture"})

    def test_stripped_kernel_and_split_assets_must_match(self):
        with tempfile.TemporaryDirectory() as temp:
            package = Path(temp) / "fixture.apk"
            key = "data/aircraft/plane.json"
            refs = {key: hashlib.sha256(b"plane").hexdigest()}
            with zipfile.ZipFile(package, "w") as archive:
                archive.writestr("assets/" + probe.EXTENSION, probe.android.descriptor(probe.locked.load_lock()))
                archive.writestr("assets/" + key, b"plane")
            libraries = {"libc++_shared.so": {}, probe.LIB: {"sha256": "a" * 64}}
            with patch.object(probe.native, "inventory", return_value=libraries):
                self.assertEqual(probe.inventory(package, libraries[probe.LIB], refs), libraries)
                with self.assertRaisesRegex(ValueError, "packaged kernel"):
                    probe.inventory(package, {"sha256": "b" * 64}, refs)
            with zipfile.ZipFile(package) as archive, self.assertRaisesRegex(ValueError, "changed"):
                probe.check_assets(archive, "assets/", {key: "stale"})

    @patch.dict("os.environ", ANDROID_HOME="/fixture")
    def test_fatal_log_after_marker_invalidates_live_pid(self):
        device = probe.virtual.Journey(SimpleNamespace(serial="emulator-5554", width=1920), {})
        device.pid = "81"
        prefix = "01-01 12:00:00.000    81    83 "
        payload = b'{"ok":true}'
        encoded = base64.b64encode(payload).decode()
        first = prefix + "I godot   : OPENRC_ANDROID_KERNEL_PART 0 " + encoded[:8] + "\n"
        second = prefix + "I godot   : OPENRC_ANDROID_KERNEL_PART 8 " + encoded[8:] + "\n"
        end = prefix + "I godot   : OPENRC_ANDROID_KERNEL_END " + hashlib.sha256(payload).hexdigest() + "\n"
        marker = first + second + end
        self.assertEqual(probe.read_event(device, marker), {"ok": True})
        self.assertIsNone(probe.read_event(device, marker.replace(" 81 ", " 80 ")))
        self.assertIsNone(probe.read_event(device, first + second))
        for bad in (first + end, second + first + end, marker + marker, marker + first,
                    marker + prefix + "F libc    : Fatal signal 11",
                    marker + prefix + "E godot   : SCRIPT ERROR: bad call",
                    marker + prefix + "E AndroidRuntime: FATAL EXCEPTION: main"):
            with self.subTest(log=bad), self.assertRaises(ValueError):
                probe.read_event(device, bad)

    def test_project_keeps_240_hz_and_uses_only_the_probe_package(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "lib").mkdir()
            (root / "lib" / probe.LIB).write_bytes(b"fixture")
            (root / probe.EXTENSION).write_bytes(probe.android.descriptor(probe.locked.load_lock()))
            (root / "LICENSE.godot-cpp.md").touch()
            project = root / "project"
            hashes = probe.stage(project, root, "a" * 32)
            self.assertIn("common/physics_ticks_per_second=240", (project / "project.godot").read_text())
            preset = (project / "export_presets.cfg").read_text()
            self.assertIn('package/unique_name="' + probe.PACKAGE + '"', preset)
            self.assertNotIn(probe.preview.PACKAGE, preset)
            self.assertIn("permissions/internet=false", preset)
            self.assertFalse(list(project.rglob("*.gdextension")))
            self.assertTrue((project / "native/.gdignore").exists())
            for plane in probe.PLANES:
                name = f"data/aircraft/{plane}.json"
                self.assertEqual(hashes[name], probe.sha256_file(probe.ROOT / "app" / name))


if __name__ == "__main__":
    unittest.main()
