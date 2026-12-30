"""Offline fixtures for the queue-owned Windows OpenXR probe."""

from concurrent.futures import Future
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import struct
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.graphics.raytracing.test_package_windows import embedded
from tools.testqueue import adapter, presets
from tools.vr import windows_candidate, windows_cold, windows_export, windows_simulator as vr


DIGEST = "a" * 64
PAIRED = "".join(f"VR={flag} backend=native ticks=1200 final NED=[]\nVR_FLIGHT numeric_sha256={DIGEST}\n"
                 for flag in ("false", "true"))
COLD = {"backend": "native", "arrival": {"aligned": True}}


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

    def test_cold_launch_checks_owner_before_driving_menu(self):
        path = self.attempt / "bridge.jsonl"
        path.write_text("debug bridge: listening on 127.0.0.1:12345 (pid 99)\n")
        ping = {"pid": 42, "out_dir": str(self.attempt)}
        with patch.object(windows_cold.debugctl, "result_of", return_value=ping) as send:
            with self.assertRaisesRegex(RuntimeError, "owner"):
                windows_cold._exercise(Future(), path, 12345)
            send.assert_called_once_with("ping", {}, timeout=15, to_port=12345)

    def test_unfocused_export_reports_hold_without_sending_input(self):
        log = self.attempt / "bridge.jsonl"
        hold = "VR_PILOT hold tick=0 reason=Return to the OpenRC window"
        records = [
            dict(level="info", text="debug bridge: listening on 127.0.0.1:12345 (pid 42)"),
            dict(level="info", text=hold),
            dict(level="event", text="VR_PILOT recovered tick=0 paused=true"),
        ]
        text = "".join(json.dumps(row) + "\n" for row in records)
        recovered = json.dumps(dict(level="info", text="VR_PILOT recovered tick=0 paused=true"))
        self.assertEqual(vr.startup_hold(text + recovered), "")
        log.write_text(text + recovered[:-2])
        ping = {"pid": 42, "out_dir": str(self.attempt)}
        with patch.object(windows_cold.debugctl, "result_of", return_value=ping) as send, \
                patch.object(windows_cold.windows_focus, "request_focus", return_value="declined") as request, \
                patch.object(windows_cold.time, "monotonic", side_effect=[0, 1, 2, 3, 4, 103]), \
                patch.object(windows_cold.time, "sleep"), patch("builtins.print") as status:
            with self.assertRaisesRegex(TimeoutError, "held at tick zero: Return to the OpenRC window"):
                windows_cold._exercise(Future(), log, 12345)
            status.assert_called_once()
            request.assert_called_once()
            self.assertEqual([c.args[0] for c in send.call_args_list], ["ping", "quit"])

    def test_overlay_stops_the_aircraft_until_a_second_enter(self):
        def run(advance_on):
            focus = []
            enters = []
            target = self.attempt / "session_focus_command.json"

            def wait(pattern):
                if target.exists():
                    focus.append(json.loads(target.read_text())["focused"])
                    target.unlink()
                lines = ["VR_PILOT hold tick=42 reason=Waiting for headset focus",
                         "VR_PILOT focus tick=42 session=4 window=true"]
                if focus[-1]:
                    lines.append("VR_PILOT recovered tick=42 paused=true")
                    if enters == [False, True]:
                        lines.append("VR_PILOT resumed tick=42 paused=false")
                found = re.search(pattern, "\n".join(lines))
                self.assertIsNotNone(found, pattern)
                return found

            def call(command, **args):
                if command == "key":
                    self.assertEqual(args["name"], "Enter")
                    enters.append(focus[-1])
                if command == "state":
                    return {"flight": {"tick": 43 if focus[-1] is advance_on else 42, "paused": True}}
                if command == "wait" and "until" in args:
                    self.assertEqual(enters, [False, True])

            tick = windows_cold.exercise_focus(call, wait, self.attempt)
            self.assertEqual((tick, focus, enters), (42, [False, True], [False, True]))

        run(None)
        for early in (True, False):
            with self.assertRaisesRegex(RuntimeError, "advanced"):
                run(early)

    def test_recenter_does_not_hide_a_clipped_start_panel(self):
        for initial, after in [(0.001, 0.0), (1.7, 0.001), (1.7, 1.7)]:
            offsets = iter((initial, after))
            keys = []

            def call(command, **args):
                if command == "key":
                    keys.append(args["name"])
                if command == "eval":
                    return next(offsets)

            with patch.object(windows_cold, "projection", return_value={"frame": 5}), patch("builtins.print"):
                if after > 0.02:
                    with self.assertRaisesRegex(RuntimeError, "misplaced"):
                        windows_cold.exercise_panel(call, self.attempt)
                else:
                    entry = windows_cold.exercise_panel(call, self.attempt)
                    self.assertEqual(entry["aligned"], initial < 0.02)
                    self.assertEqual(entry["after_recenter_m"], after)
                self.assertEqual(keys, ["Down", "Enter", "Up"])

    def test_look_check_rejects_flight_before_explicit_start(self):
        def call(command, **args):
            if command == "state":
                return {"flight": {"tick": 1, "paused": False}}

        views = [{"frame": 21, "sha256": "a"}, {"frame": 38, "sha256": "b"}]
        with patch.object(windows_cold, "projection", side_effect=views), \
                self.assertRaisesRegex(RuntimeError, "started the flight"):
            windows_cold.exercise_look(call, self.attempt)
        with patch.object(windows_cold, "projection", return_value=views[0]), \
                self.assertRaisesRegex(RuntimeError, "new view"):
            windows_cold.exercise_look(call, self.attempt)

    def test_projection_requires_a_new_native_stereo_frame(self):
        for index, change in enumerate([{}, {"layer": "projection"}, {"width": 2}, {"capturedFrame": 6},
                                        {"capture_id": "other"}]):
            folder = self.attempt / str(index)
            folder.mkdir()

            def respond():
                request = json.loads((folder / "screenshot_request.json").read_text())
                status = {**request, "width": 4, "height": 2, "requestFrame": 7, "capturedFrame": 8, **change}
                bmp = b"BM" + bytes(16) + struct.pack("<IIHH", 4, 2, 1, 24) + bytes(24 + 24)
                (folder / "screenshot.pilot.bmp").write_bytes(bmp)
                (folder / "screenshot_status.pilot.json").write_text(json.dumps(status))

            with patch.object(windows_cold, "EYE_SIZE", (2, 2)), \
                    patch.object(windows_cold.time, "sleep", lambda _: respond()):
                if change:
                    with self.assertRaisesRegex(RuntimeError, "status"):
                        windows_cold.projection(folder, "pilot")
                else:
                    self.assertEqual(windows_cold.projection(folder, "pilot")["frame"], 8)
                    with self.assertRaisesRegex(RuntimeError, "fresh"):
                        windows_cold.projection(folder, "pilot")

    def test_cold_launch_accepts_only_a_focused_debug_export_and_clean_quit(self):
        xr = dict(system={"XRRuntimeName": "OpenXR Simulator Runtime"}, renderer="mobile", driver="vulkan",
                  template=True, debug=True, view_count=2, session=5, space=4, window_focused=True,
                  use_xr=True, backend="gdscript_reference", gpu="fixture")
        log = self.attempt / "cold.log"
        check = dict(ok=True, complete=True, report="fixture", log=str(log))
        with patch.object(windows_cold, "_exercise", return_value=(24, 58, [], COLD["arrival"])), \
                patch.object(windows_cold, "run_checked", return_value=check) as run, \
                patch.object(windows_cold.debugctl, "free_port", return_value=12345):
            for i, (change, error) in enumerate([({}, ""), ({"template": False}, ""), ({"session": 4}, ""),
                                                 ({}, "XR_ERROR_SESSION_NOT_STOPPING")]):
                log.write_text("\n".join(["VR_PILOT diagnostics " + json.dumps({**xr, **change}),
                                          windows_cold.READY, windows_cold.START,
                                          "VR_PILOT hold tick=24 reason=Waiting for headset focus",
                                          "VR_PILOT paused tick=24", "VR_PILOT resumed tick=24 paused=false",
                                          "VR_PILOT paused tick=58",
                                          windows_cold.STOP, windows_cold.EXIT, error]))
                args = self.attempt / "OpenRC Simulator.exe", self.attempt / str(i), {}
                if change or error:
                    with self.assertRaises(RuntimeError):
                        windows_cold.drive(*args)
                else:
                    result = windows_cold.drive(*args)
                    self.assertEqual((result["xr_focus_hold_tick"], result["paused_tick"]), (24, 58))
                    self.assertNotIn("--script", run.call_args.args[0])
                    self.assertNotIn("--path", run.call_args.args[0])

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
            run.assert_called_once_with(self.attempt, part="vr-simulator")
            self.assertEqual(admitted.call_args_list[0].args, ("rendered",))

    def test_cold_partition_uses_the_pinned_executable_without_source_or_replay_claims(self):
        exe = self.attempt / "kits" / DIGEST / "OpenRC Simulator.exe"
        expected = exe, {"inputs_sha256": DIGEST}, {exe.name: DIGEST}
        request = dict(preset="suite", options=presets.validate("suite", {}),
                       environment={"OPENRC_TEST_PART": "vr-cold"})
        with patch.object(adapter, "inherited", return_value=True), patch.object(vr, "require_attempt"), \
                patch.object(windows_candidate, "verify", return_value=expected) as verify, \
                patch.object(windows_cold, "drive", return_value={**COLD, "backend": "gdscript_reference"}) as drive, \
                patch.dict(os.environ, XR_RUNTIME_JSON="wrong", SIMXR_DATA_DIR="wrong", OPENRC_DEBUG_BRIDGE="1"):
            for invalid in [dict(OPENRC_UNIT_SHARDS="2"), {}]:
                to_run = {**request, "environment": {**request["environment"], **invalid}}
                (self.attempt / "request.json").write_text(json.dumps(to_run))
                self.assertEqual(adapter.main(self.attempt), 2 if invalid else 0)
                if invalid:
                    verify.assert_not_called()
                    drive.assert_not_called()
            self.assertEqual(verify.call_count, 2)
            evidence = json.loads((self.attempt / "verdict.json").read_text())["evidence"]
            self.assertEqual(evidence["partition"], "vr-cold")
            self.assertEqual(evidence["binaries"], expected[2])
            self.assertNotIn("replay", evidence)
            self.assertNotIn("motion", evidence)
            cold = self.attempt / "vr-cold/cold"
            self.assertEqual(drive.call_args.args[:2], (exe, cold))
            env = drive.call_args.args[2]
            self.assertEqual(Path(env["XR_RUNTIME_JSON"]), cold.parent / "runtime/openxr_simulator.json")
            self.assertEqual(Path(env["SIMXR_DATA_DIR"]), cold / "simulator")
            self.assertEqual(env["OPENRC_TELEMETRY_DISABLE"], "1")
            self.assertNotIn("OPENRC_DEBUG_BRIDGE", env)
            self.assertEqual(env["SIMXR_AUTOMATION_ONLY"], "1")
            self.assertEqual(os.environ["XR_RUNTIME_JSON"], "wrong")
            vr._check_child(self.attempt, [str(exe), *vr.COLD_ARGS])
            for cmd in ([str(exe), "--script", "other.gd"], ["other.exe", *vr.COLD_ARGS]):
                with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                    vr._check_child(self.attempt, cmd)

    def test_cold_partition_rechecks_immutable_inputs_after_exit(self):
        exe = self.attempt / "kits" / DIGEST / "OpenRC Simulator.exe"
        pins = {exe.name: DIGEST}
        with patch.object(vr, "require_attempt"), patch.object(windows_cold, "drive"), \
                patch.object(windows_candidate, "verify", side_effect=[(exe, {}, pins), (exe, {}, {})]), \
                self.assertRaisesRegex(ValueError, "changed during"):
            vr.run_candidate(self.attempt)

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

    def test_first_pose_timeout_reports_only_a_current_startup_hold(self):
        log = self.attempt / "motion.log"
        held = ("VR_PILOT focus tick=0 session=5 window=false\n"
                "VR_PILOT hold tick=0 reason=Return to the OpenRC window\n")
        log.write_text(held)
        with patch.object(vr.time, "monotonic", side_effect=[0, 1, 301]), patch.object(vr.time, "sleep"), \
                patch("builtins.print") as status:
            with self.assertRaisesRegex(RuntimeError, "held at tick zero: Return to the OpenRC window"):
                vr.drive_motion(Future(), log, self.attempt)
            status.assert_called_once()
        self.assertFalse((self.attempt / "head_pose_command.json").exists())
        self.assertEqual(vr.startup_hold(held + "VR_PILOT recovered tick=0 paused=true\n"), "")
        self.assertEqual(vr.startup_hold(held + "VR_PILOT hold tick=0 reason=Waiting for headset focus\n"),
                         "Waiting for headset focus")

    def test_motion_waits_for_private_simulator_consumption(self):
        log = self.attempt / "motion.log"
        log.write_text("".join("VR_PROBE " + cue + "\n" for cue, _, _ in vr.MOVES))
        command = self.attempt / "head_pose_command.json"
        poses = []

        def consume(_):
            if len(poses) >= len(vr.MOVES):
                self.fail("Unexpected extra pose")
            poses.append(json.loads(command.read_text()))
            command.unlink()

        with patch.object(vr.time, "sleep", consume):
            cues = vr.drive_motion(Future(), log, self.attempt)
        self.assertEqual(cues, ["move=lean", "move=away", "move=return", "tick=480", "tick=720", "tick=960"])
        self.assertEqual([p["x"] for p in poses], [0.2, 0.2, 0, 0, 0, 0])
        self.assertEqual([round(math.degrees(p["yaw"])) for p in poses], [0, 130, 0, 95, -30, -115])
        self.assertTrue(all(p["y"] == 1.7 and p["pitch"] == p["roll"] == p["z"] == 0 for p in poses))
        command.write_text("pending")
        with patch.object(vr.time, "monotonic", side_effect=[0, 1, 301]), patch.object(vr.time, "sleep"):
            with self.assertRaisesRegex(RuntimeError, "stopped responding"):
                vr.drive_motion(Future(), log, self.attempt)
        self.assertEqual(command.read_text(), "pending")

    shutdown_error = "XR_ERROR_SESSION_NOT_STOPPING"

    def fake_check(self, command, out, *, timeout, label, required):
        self.assertEqual(os.environ["OPENRC_TELEMETRY_DISABLE"], "1")
        self.assertNotIn("OPENRC_VR_FOCUS", os.environ)
        recording = Path(os.environ["APPDATA"]) / "flight.orfl"
        log = self.attempt / f"{label}.log"
        if label != "flight":
            self.assertIn("--headless", command)
            self.assertNotIn("XR_RUNTIME_JSON", os.environ)
            self.assertNotIn("OPENRC_VR_MOTION", os.environ)
            if label == "import" and (self.root / "app/scenes/start.gd").is_file():
                self.assertTrue((self.root / "app/override.cfg").is_file())
                (self.root / "app/scenes/start.gd.uid").write_text("uid://ab17\n")
            log.write_text(PAIRED if label == "paired" else "")
            if label == "replay":
                self.assertIn("res://tools/flight_log_cli.gd", command)
                self.assertIn("--replay", command)
                self.assertIn(f"--log={recording}", command)
                report = dict(format="openrc-flight-log-report v1", status="ok", error="", mode="exact",
                              complete=True, solver_changed=False, source=str(recording),
                              source_sha256=sha256(recording.read_bytes()).hexdigest(),
                              baseline_solver_sha256=DIGEST, current_solver_sha256=DIGEST,
                              baseline_stage_backend=dict(backend="native"), current_stage_backend=dict(backend="native"),
                              first_tick=0, final_tick=1200, rows=1201, dt_s=1/240, metadata={}, events=[], events_omitted=0)
                path, = (Path(arg.split("=", 1)[1]) for arg in command if arg.startswith("--report="))
                path.write_text(json.dumps(report))
        else:
            self.assertEqual(os.environ["SIMXR_AUTOMATION_ONLY"], "1")
            self.assertEqual(os.environ["OPENRC_VR_MOTION"], "1")
            self.assertIn("VR_PILOT location tick=0 flags=15", required)
            self.assertIn("--log-file", command)
            recording.write_bytes(b"flight")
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
                          native_ticks=1200, numeric_sha256=DIGEST, aircraft_out_of_view=True, aircraft_reacquired=True)
            log.write_text("VR_PILOT diagnostics " + json.dumps(diagnostics) +
                           "\nVR_PROBE flight " + json.dumps(flight) + "\n" + self.shutdown_error + "\n")
        return dict(ok=True, complete=True, reason="fixture", log=str(log))

    def run_fixture(self, part=vr.PART):
        (self.attempt / "exit").mkdir()
        if part == vr.PART:
            (self.attempt / "templates").mkdir()
        with patch.object(vr, "require_attempt"), patch.object(vr, "run_checked", self.fake_check), \
                patch("tools.vr.windows_exit.build"), patch.object(vr, "drive_motion", return_value=[]), \
                patch.dict(os.environ, OPENRC_GODOT="godot.exe", XR_RUNTIME_JSON="other", OPENRC_VR_MOTION="1"):
            evidence = vr.run_partition(self.attempt, part=part)
            self.assertEqual(os.environ["XR_RUNTIME_JSON"], "other")
        return evidence

    def test_source_partition_requires_replay_and_stops_before_export(self):
        self.shutdown_error = ""
        with patch.object(windows_export, "export") as export:
            evidence = self.run_fixture("vr-source")
        export.assert_not_called()
        self.assertEqual(evidence["partition"], "vr-source")
        self.assertEqual(evidence["failed"], [])
        self.assertEqual(evidence["replay"]["rows"], 1201)
        self.assertNotIn("export", evidence)
        self.assertNotIn("pilot", evidence)

    def test_partition_isolation_and_shutdown_error(self):
        evidence = self.run_fixture()
        self.assertEqual(evidence["failed"], ["OpenXR"])
        self.assertNotIn("replay", evidence["checks"])
        self.assertEqual(evidence["digest"], DIGEST)
        self.assertEqual(len(evidence["eyes"]), 2)
        with self.assertRaisesRegex(ValueError, "eye captures"):
            vr.verify_flight((self.attempt / "flight.log").read_text(), self.root, "native", DIGEST)

    def test_pilot_receipt_survives_import_and_excludes_simulator_settings(self):
        from tools.vr import pilot_source
        from tools.vr.test_pilot_source import DIGEST as input_digest, FILES

        self.shutdown_error = ""
        for name, content in FILES.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
        pilot = dict(inputs_sha256=input_digest, source=dict(
            commit="c" * 40, commit_date="2026-12-29T12:00:00Z", version="v0.8.1-9-gccccccccc",
            dirty=False, worktree_sha256=sha256(b"").hexdigest()))
        (self.root / "tools/vr" / pilot_source.RECEIPT).write_text(json.dumps(pilot))

        def export(root, templates, out, env, receipt, missing_uids):
            self.assertFalse((root / "app/override.cfg").exists())
            self.assertEqual(receipt, pilot)
            self.assertEqual(missing_uids, {"app/scenes/start.gd.uid"})
            pilot_source.check_inputs(root, receipt, imported=True, missing_uids=missing_uids)
            return out / "windows/OpenRC Simulator.exe"

        with patch.object(windows_export, "export", export), \
                patch.object(windows_cold, "drive", return_value=COLD):
            evidence = self.run_fixture()
        self.assertEqual(evidence["failed"], [])
        self.assertEqual(evidence["pilot"], pilot)

    def test_exact_replay_before_interactive_cold_launch(self):
        self.shutdown_error = ""
        with patch.object(windows_export, "export"), \
                patch.object(windows_cold, "drive", return_value=COLD) as drive:
            evidence = self.run_fixture()
        self.assertEqual(evidence["failed"], [])
        self.assertEqual(evidence["replay"]["rows"], 1201)
        self.assertNotIn("OPENRC_VR_MOTION", drive.call_args.args[2])
        path = Path(evidence["replay"]["report"])
        report = json.loads(path.read_text())
        for change in ({"mode": "candidate"}, {"current_solver_sha256": "b" * 64},
                       {"current_stage_backend": {"backend": "gdscript_reference"}}, {"rows": 1200, "final_tick": 1199}):
            path.write_text(json.dumps({**report, **change}))
            with self.assertRaises((ValueError, vr.flight_log.FlightLogError)):
                vr.verify_replay(path, Path(report["source"]), "native")


if __name__ == "__main__":
    unittest.main()
