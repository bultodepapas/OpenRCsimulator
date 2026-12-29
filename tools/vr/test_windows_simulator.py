"""Offline fixtures for the queue-owned Windows OpenXR probe."""

from hashlib import sha256
import json
import os
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.graphics.raytracing.test_package_windows import embedded
from tools.testqueue import adapter, presets
from tools.vr import windows_export, windows_simulator as vr


DIGEST = "a" * 64
PAIRED = "".join(f"VR={flag} backend=native ticks=1200 final NED=[]\nVR_FLIGHT numeric_sha256={DIGEST}\n"
                 for flag in ("false", "true"))


class WindowsSimulatorTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.attempt = Path(temp.name).resolve()
        self.root = self.attempt / "source"
        (self.root / "app").mkdir(parents=True)
        self.archive = self.attempt / "fixture.zip"
        with ZipFile(self.archive, "x") as archive:
            for name in ("openxr_simulator.dll", "openxr_simulator.json", "LICENSE", "Activate Simulator.cmd"):
                archive.writestr(name, "fixture")
        self.digest = sha256(self.archive.read_bytes()).hexdigest()
        overrides = patch.multiple(vr, ARCHIVE=self.archive, ROOT=self.root, SHA256=self.digest)
        overrides.start()
        self.addCleanup(overrides.stop)

    def test_refuses_unowned_launch_and_changed_archive(self):
        with self.assertRaises(ValueError):
            vr.run_partition(self.attempt)
        self.archive.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "digest"):
            vr.unpack(self.attempt / "runtime")
        self.assertFalse((self.attempt / "runtime").exists())

    def test_missing_export_inputs_block_the_partition(self):
        with patch.object(vr, "require_attempt"):
            for name in ("exit", "templates"):
                with self.assertRaisesRegex(ValueError, f"inputs at .*{name}"):
                    vr.run_partition(self.attempt)
                (self.attempt / name).mkdir()
        self.assertFalse((self.attempt / vr.PART).exists())

    def test_exclusive_partition_only_accepts_the_fixed_suite(self):
        options = presets.validate("suite", {})
        self.assertEqual(presets.claims("suite", options)["exclusive"], 1)
        request = {"preset": "suite", "options": options, "environment": {"OPENRC_TEST_PART": vr.PART}}
        with patch.object(adapter, "inherited", return_value=True) as admitted, \
                patch.object(vr, "run_partition", return_value={"failed": []}) as run:
            for extra, want in [({}, 0), ({"argv": ["--script"]}, 2), ({"headless": True}, 2)]:
                request["options"] = {**options, **extra}
                (self.attempt / "request.json").write_text(json.dumps(request))
                self.assertEqual(adapter.main(self.attempt), want)
                self.assertEqual(json.loads((self.attempt / "verdict.json").read_text())["ok"], want == 0)
            run.assert_called_once_with(self.attempt)
            self.assertEqual(admitted.call_args_list[0].args, ("rendered",))

    def test_debug_export_binds_companion_and_excludes_probe_and_telemetry(self):
        exe = self.attempt / "OpenRC Simulator.exe"
        dll = exe.with_name("openrc_vr_exit.dll")
        dll.write_bytes(b"fixture")
        entries = [(b"native/vr_exit/vr_exit.gdextension", b'res://openrc_vr_exit.dll'),
                   (b"native/vr_exit/openrc_vr_exit.dll.sha256", sha256(b"fixture").hexdigest().encode()),
                   (b"build_info.json", b'{"dirty":true}')]
        exe.write_bytes(embedded(entries))
        windows_export.validate(exe)
        dll.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            windows_export.validate(exe)
        dll.write_bytes(b"fixture")
        for unexpected in (b"telemetry_release.json", b"tests/probe_vr_runtime.gd.remap"):
            exe.write_bytes(embedded(entries + [(unexpected, b"fixture")]))
            with self.assertRaises(ValueError):
                windows_export.validate(exe)

    def test_baseline_requires_both_matching_runs(self):
        self.assertEqual(vr.baseline(PAIRED), ("native", DIGEST))
        for bad in ("", PAIRED.replace(DIGEST, "b" * 64, 1), PAIRED.replace("native", "gdscript_reference", 1)):
            with self.assertRaises(ValueError):
                vr.baseline(bad)

    def fake_check(self, command, out, *, timeout, label, required):
        self.assertEqual(os.environ["OPENRC_TELEMETRY_DISABLE"], "1")
        self.assertNotIn("OPENRC_VR_MOTION", os.environ)
        log = self.attempt / f"{label}.log"
        if label != "flight":
            self.assertIn("--headless", command)
            self.assertNotIn("XR_RUNTIME_JSON", os.environ)
            log.write_text(PAIRED if label == "paired" else "")
        else:
            self.assertEqual(os.environ["SIMXR_AUTOMATION_ONLY"], "1")
            manifest = Path(os.environ["XR_RUNTIME_JSON"])
            self.assertTrue(manifest.is_file())
            self.assertFalse((manifest.parent / "Activate Simulator.cmd").exists())
            self.assertEqual(command[command.index("--xr-mode"):], [
                "--xr-mode", "on", "--rendering-method", "mobile", "--rendering-driver", "vulkan",
                "--script", "res://tests/probe_vr_runtime.gd", "--", "--vr-pilot", "--quick-flight", "--start=runway"])
            self.assertEqual(required, vr.MARKERS)
            for index in (0, 1):
                path = Path(os.environ["APPDATA"]) / f"vr-901-{index}.png"
                path.write_bytes(b"\x89PNG\r\n\x1a\n" + bytes(8) + struct.pack(">II", *vr.EYE_SIZE))
            diagnostics = dict(renderer="mobile", driver="vulkan", view_count=2, use_xr=True,
                               system={"XRRuntimeName": "OpenXR Simulator Runtime"}, backend="native",
                               window_focused=True, space=4, session=5, eye_size=vr.EYE_SIZE,
                               eye_separation_m=0.064, gpu="fixture")
            flight = dict(backend="native", backend_ok=True, accepted_ticks=1200,
                          native_ticks=1200, numeric_sha256=DIGEST)
            log.write_text("VR_PILOT diagnostics " + json.dumps(diagnostics) +
                           "\nVR_PROBE flight " + json.dumps(flight) + "\nXR_ERROR_SESSION_NOT_STOPPING\n")
        return dict(ok=True, complete=True, reason="fixture", log=str(log))

    def test_partition_isolation_and_shutdown_error(self):
        (self.attempt / "exit").mkdir()
        (self.attempt / "templates").mkdir()
        with patch.object(vr, "require_attempt"), patch.object(vr, "run_checked", self.fake_check), \
                patch("tools.vr.windows_exit.build"), \
                patch.dict(os.environ, OPENRC_GODOT="godot.exe", XR_RUNTIME_JSON="other", OPENRC_VR_MOTION="1"):
            evidence = vr.run_partition(self.attempt)
            self.assertEqual(os.environ["XR_RUNTIME_JSON"], "other")
        self.assertEqual(evidence["failed"], ["OpenXR"])
        self.assertEqual(evidence["digest"], DIGEST)
        self.assertEqual(len(evidence["eyes"]), 2)
        with self.assertRaisesRegex(ValueError, "eye captures"):
            vr.verify_flight((self.attempt / "flight.log").read_text(), self.root, "native", DIGEST)


if __name__ == "__main__":
    unittest.main()
