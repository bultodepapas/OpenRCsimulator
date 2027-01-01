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
from tools.vr.windows_edition import EXE, FEATURE


DIGEST = "a" * 64
PAIRED = "".join(f"VR={flag} backend=native ticks=1200 final NED=[]\nVR_FLIGHT numeric_sha256={DIGEST}\n"
                 for flag in ("false", "true"))
EDGES = [[281, 523], [115, 357]]
COLD = {"backend": "native", "arrival": {"aligned": True, "capture": "arrival"},
        "projections": [{"capture": "pilot"}, {"capture": "turn"}]}
STEREO = {"arrival": EDGES, "pilot": EDGES, "both_eyes_changed": True}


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
                args = self.attempt / EXE, self.attempt / str(i), {}
                if change or error:
                    with self.assertRaises(RuntimeError):
                        windows_cold.drive(*args)
                else:
                    result = windows_cold.drive(*args)
                    self.assertEqual((result["xr_focus_hold_tick"], result["paused_tick"]), (24, 58))
                    self.assertEqual(run.call_args.args[0], vr.standard_command(args[0]) +
                                     ["--audio-driver", "Dummy", "--resolution", "1920x1080"])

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
        exe = self.attempt / "kits" / DIGEST / EXE
        expected = exe, {"inputs_sha256": DIGEST}, {exe.name: DIGEST}
        request = dict(preset="suite", options=presets.validate("suite", {}),
                       environment={"OPENRC_TEST_PART": "vr-cold"})
        with patch.object(adapter, "inherited", return_value=True), patch.object(vr, "require_attempt"), \
                patch.object(windows_candidate, "verify", return_value=expected) as verify, \
                patch.object(vr.check_stereo, "verify_cold", return_value=STEREO) as stereo, \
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
            self.assertEqual(evidence["pilot"], expected[1])
            self.assertEqual(evidence["export"]["stereo"], STEREO)
            self.assertNotIn("replay", evidence)
            self.assertNotIn("motion", evidence)
            cold = self.attempt / "vr-cold/cold"
            stereo.assert_called_once_with(cold, captures=[COLD["arrival"], *COLD["projections"]])
            self.assertEqual(drive.call_args.args[:2], (exe, cold))
            env = drive.call_args.args[2]
            self.assertEqual(Path(env["XR_RUNTIME_JSON"]), cold.parent / "runtime/openxr_simulator.json")
            self.assertEqual(Path(env["APPDATA"]), cold)
            self.assertEqual(Path(env["SIMXR_DATA_DIR"]), cold / "OpenRC Simulator VR/simulator")
            self.assertTrue((Path(env["SIMXR_DATA_DIR"]) / "settings.json").is_file())
            self.assertEqual(env["OPENRC_TELEMETRY_DISABLE"], "1")
            self.assertNotIn("OPENRC_DEBUG_BRIDGE", env)
            self.assertEqual(env["SIMXR_AUTOMATION_ONLY"], "1")
            self.assertEqual(os.environ["XR_RUNTIME_JSON"], "wrong")
            vr._check_child(self.attempt, [str(exe), *vr.COLD_ARGS])
            for cmd in ([str(exe), "--script", "other.gd"], ["other.exe", *vr.COLD_ARGS]):
                with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                    vr._check_child(self.attempt, cmd)

    def test_simulator_profiles_require_the_requested_optics(self):
        for name, (ipd, left, right) in vr.PROFILES.items():
            eyes = []
            for bounds in (left, right):
                lo, hi = [math.tan(math.radians(v)) for v in bounds]
                eyes.append(dict(args=[2 / (hi - lo)] + [0] * 7 + [(hi + lo) / (hi - lo)]))
            xr = dict(eye_separation_m=ipd / 1000, projections=dict(args=eyes))
            result = vr._verify_profile(name, xr)
            self.assertAlmostEqual(result["horizontal_degrees"][1][1], right[1])
            if name != "quest3":
                with self.assertRaises(ValueError):
                    vr._verify_profile("quest3", xr)
            with self.assertRaisesRegex(ValueError, "separation"):
                vr._verify_profile(name, dict(xr, eye_separation_m=.07))
            eyes[1]["args"][0] *= 1.1
            with self.assertRaisesRegex(ValueError, "projection"):
                vr._verify_profile(name, xr)

    def test_cold_profiles_use_separate_settings_and_captures(self):
        profiles = self.root / "tools/vr/pilot-profiles.json"
        profiles.parent.mkdir(parents=True)
        profiles.write_text('["index", "pico4"]')
        exe = self.attempt / EXE
        with patch.object(vr, "require_attempt"), \
                patch.object(windows_candidate, "verify", return_value=(exe, {}, {})), \
                patch.object(windows_cold, "drive", side_effect=lambda *a, **k: dict(COLD, log="log")) as drive, \
                patch.object(vr.check_stereo, "diagnostics", return_value=({}, "")), \
                patch.object(vr, "_verify_profile", return_value={}), \
                patch.object(vr.check_stereo, "verify_cold", return_value=STEREO) as stereo:
            result = vr.run_candidate(self.attempt)
        self.assertEqual(list(result["profiles"]), ["quest3", "index", "pico4"])
        self.assertEqual(stereo.call_count, 3)
        for name, launch, check in zip(result["profiles"], drive.call_args_list, stereo.call_args_list):
            cold = launch.args[1]
            self.assertEqual(cold.parent.name, "vr-cold" if name == "quest3" else name)
            self.assertEqual(check.args[0], cold)
            sim = Path(launch.args[2]["SIMXR_DATA_DIR"])
            self.assertEqual(sim, cold / vr.COLD_SIMULATOR)
            self.assertEqual(json.loads((sim / "settings.json").read_text())["headset_profile"], name)

    def test_development_replay_is_bound_to_the_attempt_and_the_recording(self):
        identity = dict(format=windows_candidate.DEVELOPMENT_FORMAT, compare_replay=True)
        exe = self.attempt / "kits" / DIGEST / EXE
        out = self.attempt / "vr-cold"
        recording = out / "recording" / "flight.orfl"
        source = dict(backend="native", rows=1201)
        request = dict(preset="suite", environment={"OPENRC_TEST_PART": "vr-cold"})
        (self.attempt / "request.json").write_text(json.dumps(request))

        def check(command, directory, *, label, **kwargs):
            self.assertEqual(os.environ["OPENRC_TELEMETRY_DISABLE"], "1")
            self.assertNotIn("XR_RUNTIME_JSON", os.environ)
            self.assertIn("--headless", command)
            expected = recording.parent if label == "paired" else out / label
            for key in ("APPDATA", "LOCALAPPDATA"):
                self.assertEqual(Path(os.environ[key]), expected)
            if label == "paired":
                recording.touch()
            if label == "export-replay":
                self.assertEqual(command, [str(exe), *vr.replay_args(recording, out / label)])
                vr._check_child(self.attempt, command)
            else:
                self.assertEqual(command[:3], ["editor", "--main-pack", str(exe)])
            log = out / (label + ".log")
            log.write_text(PAIRED)
            return {"complete": True, "ok": True, "log": str(log)}

        with patch.object(vr, "require_attempt"), patch.object(vr, "run_checked", side_effect=check), \
                patch.object(vr, "standard_command", return_value=[str(exe)]), \
                patch.object(windows_candidate, "verify", return_value=(exe, identity, {})), \
                patch.object(vr, "verify_replay", return_value=source) as editor, \
                patch.object(vr, "verify_export_replay", return_value=source) as export, \
                patch.object(vr, "_cold", return_value=COLD), patch.object(vr, "_check_eyes"), \
                patch.dict(os.environ, OPENRC_GODOT="editor", XR_RUNTIME_JSON="wrong"):
            result = vr.run_candidate(self.attempt)
            self.assertEqual(result["replay"]["numeric_sha256"], DIGEST)
            editor.assert_called_once_with(out / "editor-replay/replay.json", recording, "native")
            export.assert_called_once_with(out / "export-replay", recording, source)
            command = [str(exe), *vr.replay_args(recording, out / "export-replay")]
            for invalid in [command + ["--extra"], [str(exe), *vr.replay_args(recording, out)]]:
                with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                    vr._check_child(self.attempt, invalid)
            identity.pop("compare_replay")
            with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                vr._check_child(self.attempt, command)

    def test_silhouette_only_allows_the_two_registered_editor_launches(self):
        from tools.vr import windows_silhouette as roll
        identity = dict(format=windows_candidate.DEVELOPMENT_FORMAT, compare_replay=True, compare_msaa=True)
        exe = self.attempt / "kits" / DIGEST / EXE
        out = self.attempt / "vr-cold"
        request = dict(preset="suite", environment={"OPENRC_TEST_PART": "vr-cold"})
        (self.attempt / "request.json").write_text(json.dumps(request))
        with patch.object(vr, "require_attempt"), patch.dict(os.environ, OPENRC_GODOT="editor"), \
                patch.object(windows_candidate, "verify", return_value=(exe, identity, {})):
            for label in ("roll-default", "roll-8x"):
                command = roll.command(exe, out / label)
                vr._check_child(self.attempt, command)
                with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                    vr._check_child(self.attempt, command + ["--extra"])
            identity.pop("compare_msaa")
            with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                vr._check_child(self.attempt, command)

    def test_spotter_timing_uses_only_its_registered_command_and_no_readbacks(self):
        from tools.vr import windows_silhouette as roll
        identity = dict(format=windows_candidate.DEVELOPMENT_FORMAT, compare_replay=True, time_spotter=True)
        exe = self.attempt / "kits" / DIGEST / EXE
        out = self.attempt / "vr-cold"
        request = dict(preset="suite", environment={"OPENRC_TEST_PART": "vr-cold"})
        (self.attempt / "request.json").write_text(json.dumps(request))
        replay = dict(editor={"backend": "native"}, numeric_sha256=DIGEST)
        pins = {EXE: DIGEST, "openrc_vr_exit.dll": DIGEST}
        for name in roll.SCRIPTS:
            script = self.root / name
            script.parent.mkdir(parents=True, exist_ok=True)
            script.touch()

        def check(command, directory, *, required, **kwargs):
            self.assertEqual(os.environ["OPENRC_VR_VISIBILITY"], "spotter-timing")
            self.assertEqual(os.environ["OPENRC_VR_MOTION"], "1")
            self.assertNotIn("OPENRC_VR_CAPTURE_EYES", os.environ)
            self.assertNotIn("OPENRC_VR_CAPTURE_LEAN", os.environ)
            self.assertNotIn("OPENRC_VR_PROBE_MSAA", os.environ)
            self.assertEqual(set(required), {m for m in vr.MARKERS if "eye=" not in m} | {"VR_PROBE timing "})
            self.assertEqual(command, roll.command(exe, out / roll.TIMING))
            vr._check_child(self.attempt, command)
            diagnostics = dict(renderer="mobile", driver="vulkan", view_count=2, use_xr=True,
                               system={"XRRuntimeName": "OpenXR Simulator Runtime"}, backend="native",
                               window_focused=True, space=4, session=5, eye_size=roll.EYE_SIZE,
                               eye_separation_m=0.064, gpu="fixture")
            flight = dict(backend="native", backend_ok=True, accepted_ticks=1200, native_ticks=1200,
                          numeric_sha256=DIGEST, aircraft_out_of_view=True, aircraft_reacquired=True)
            log = out / "timing.log"
            log.write_text("VR_PILOT diagnostics " + json.dumps(diagnostics) + "\nVR_PROBE flight "
                           + json.dumps(flight) + "\nVR_PROBE timing " + json.dumps(self.timing_blocks()))
            return dict(ok=True, complete=True, log=log)

        with patch.object(vr, "require_attempt"), patch.object(vr, "_candidate_replay", return_value=replay), \
                patch.object(windows_candidate, "verify", return_value=(exe, identity, pins)), \
                patch.object(vr, "_cold", return_value=dict(COLD)), patch.object(vr, "_check_eyes"), \
                patch.object(vr, "standard_command", return_value=["editor"]), patch.object(vr, "drive_motion") as move, \
                patch.object(vr, "run_checked", side_effect=check), patch.object(roll.debugctl, "free_port", return_value=1), \
                patch.dict(os.environ, OPENRC_GODOT="editor", OPENRC_VR_CAPTURE_EYES="1", OPENRC_VR_CAPTURE_LEAN="1"):
            result = vr.run_candidate(self.attempt)
            self.assertEqual(result["spotter_timing"]["modes"]["off"], dict(
                count=180, median_us=45.5, p95_us=86, draws=[10, 10], primitives=[100, 100]))
            self.assertNotIn("silhouette", result)
            move.assert_called_once()
            with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                vr._check_child(self.attempt, roll.command(exe, out / "roll-default"))
            identity.pop("time_spotter")
            with self.assertRaisesRegex(ValueError, "pinned VR candidate"):
                vr._check_child(self.attempt, roll.command(exe, out / roll.TIMING))

    @staticmethod
    def timing_blocks():
        return [dict(mode=mode, frame_us=list(range(1, 91)), draws=10 + (mode == "visible"), primitives=100)
                for mode in ("off", "visible", "hidden", "hidden", "visible", "off")]

    def test_timing_rejects_reordered_or_invalid_blocks_and_missing_draw_cost(self):
        from tools.vr import windows_silhouette as roll
        for change in (dict(mode="hidden"), dict(frame_us=[1]*89), dict(frame_us=[0]*90),
                       dict(frame_us=[True]*90), dict(draws=10), dict(primitives=False)):
            blocks = self.timing_blocks()
            blocks[1].update(change)
            with self.assertRaises(ValueError, msg=change):
                roll.timing_summary("VR_PROBE timing " + json.dumps(blocks))

    def test_development_trial_never_reports_a_pilot_receipt(self):
        identity = dict(format=windows_candidate.DEVELOPMENT_FORMAT, snapshot_sha256=DIGEST)
        expected = self.attempt / EXE, identity, {EXE: DIGEST}
        with patch.object(vr, "require_attempt"), patch.object(vr, "_cold", return_value=dict(COLD)), \
                patch.object(vr.check_stereo, "verify_cold", side_effect=ValueError("Frozen right eye")), \
                patch.object(windows_candidate, "verify", return_value=expected):
            result = vr.run_candidate(self.attempt)
        self.assertEqual(result["development"], identity)
        self.assertEqual(result["failed"], ["export stereo: Frozen right eye"])
        self.assertNotIn("pilot", result)

    def test_missing_image_dependency_fails_source_verification(self):
        evidence = {"failed": []}
        with patch.object(vr.check_stereo, "verify", side_effect=ImportError("No module named PIL")):
            vr._check_eyes(self.attempt, evidence)
        self.assertEqual(evidence, {"failed": ["source stereo: No module named PIL"]})

    def test_cold_partition_rechecks_immutable_inputs_after_exit(self):
        exe = self.attempt / "kits" / DIGEST / EXE
        pins = {exe.name: DIGEST}
        with patch.object(vr, "require_attempt"), patch.object(windows_cold, "drive"), \
                patch.object(windows_candidate, "verify", side_effect=[(exe, {}, pins), (exe, {}, {})]), \
                self.assertRaisesRegex(ValueError, "changed during"):
            vr.run_candidate(self.attempt)

    def test_full_partition_uses_only_vr_edition_defaults_for_cold_launch(self):
        folder = self.attempt / vr.PART / "windows"
        request = dict(preset="suite", environment={"OPENRC_TEST_PART": vr.PART})
        (self.attempt / "request.json").write_text(json.dumps(request))
        with patch.object(vr, "require_attempt"), patch.dict(os.environ, OPENRC_GODOT="godot.exe"):
            vr._check_child(self.attempt, ["godot.exe", "--xr-mode", "on"])
            vr._check_child(self.attempt, [str(folder / EXE), *vr.COLD_ARGS])
            recording = folder.parent / "profile/flight.orfl"
            recording.parent.mkdir(parents=True)
            recording.touch()
            replay = [str(folder / EXE), *vr.replay_args(recording, folder.parent / "export-replay")]
            vr._check_child(self.attempt, replay)
            for command in ([*replay, "--script", "unexpected.gd"], replay[:-1],
                            [str(folder / "OpenRC Simulator.exe"), *vr.COLD_ARGS],
                            [str(folder / EXE), *vr.COLD_ARGS, "--", "--vr-pilot"]):
                with self.assertRaisesRegex(ValueError, "Windows VR debug export"):
                    vr._check_child(self.attempt, command)

    def test_debug_export_binds_companion_and_excludes_probe_and_telemetry(self):
        exe = self.attempt / EXE
        dll = exe.with_name("openrc_vr_exit.dll")
        dll.write_bytes(b"fixture")
        license_file = exe.with_name("LICENSE.godot-cpp.md")
        license_file.write_bytes(b"notice")
        entries = [(b"native/vr_exit/vr_exit.gdextension", b'res://openrc_vr_exit.dll'),
                   (b"native/vr_exit/openrc_vr_exit.dll.sha256", sha256(b"fixture").hexdigest().encode()),
                   (b"native/vr_exit/LICENSE.godot-cpp.md", b"notice"),
                   (b"build_info.json", json.dumps(dict(dirty=True, variant=FEATURE)).encode())]
        exe.write_bytes(embedded(entries))
        windows_export.validate(exe)
        license_file.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            windows_export.validate(exe)
        license_file.write_bytes(b"notice")
        exe.write_bytes(embedded(entries[:-1] + [(b"build_info.json", b'{"dirty":true}')]))
        with self.assertRaises(ValueError):
            windows_export.validate(exe)
        exe.write_bytes(embedded(entries))
        dll.write_bytes(b"changed")
        with self.assertRaises(ValueError):
            windows_export.validate(exe)
        dll.write_bytes(b"fixture")
        for unexpected in (b"telemetry_release.json", b"tests/probe_vr_runtime.gd", b"tests/probe_vr_runtime.gd.remap"):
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
    csv_differs = False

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
            if label in ("replay", "export-replay"):
                if label == "replay":
                    self.assertIn("res://tools/flight_log_cli.gd", command)
                else:
                    self.assertIn(str(self.attempt / vr.PART / "windows" / EXE), command)
                    self.assertNotIn("--script", command)
                    self.assertIn("--flight-log-cli", command)
                    self.assertIn(vr.REPLAY_MARKER, required)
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
                path.with_name("flight.csv").write_bytes(b"different" if label == "export-replay" and
                                                          self.csv_differs else b"identical")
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
                patch.object(vr.check_stereo, "verify", return_value={"vr": EDGES}) as source, \
                patch.object(vr.check_stereo, "verify_cold", return_value=STEREO), \
                patch("tools.vr.windows_exit.build"), patch.object(vr, "drive_motion", return_value=[]), \
                patch.dict(os.environ, OPENRC_GODOT="godot.exe", XR_RUNTIME_JSON="other", OPENRC_VR_MOTION="1"):
            evidence = vr.run_partition(self.attempt, part=part)
            if not self.shutdown_error:
                source.assert_called_once_with(self.attempt / part)
                self.assertEqual(evidence["stereo"]["vr"], EDGES)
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
            return out / "windows" / EXE

        with patch.object(windows_export, "export", export), \
                patch.object(windows_cold, "drive", return_value=dict(COLD)):
            evidence = self.run_fixture()
        self.assertEqual(evidence["failed"], [])
        self.assertEqual(evidence["pilot"], pilot)
        self.assertEqual(evidence["export"]["stereo"], STEREO)

    def test_preserves_existing_simulator_override(self):
        override = self.root / "app/override.cfg"
        override.write_bytes(b"existing")
        with self.assertRaises(FileExistsError):
            self.run_fixture()
        self.assertEqual(override.read_bytes(), b"existing")

    def test_preserves_changed_override_before_export(self):
        self.shutdown_error = ""
        override = self.root / "app/override.cfg"

        def changed(*args):
            override.write_bytes(b"changed")
            return {}

        with patch.object(vr, "verify_replay", changed), patch.object(windows_export, "export") as export:
            with self.assertRaisesRegex(ValueError, "override changed"):
                self.run_fixture()
        export.assert_not_called()
        self.assertEqual(override.read_bytes(), b"changed")

    def test_failed_executable_comparison_blocks_cold_launch(self):
        self.shutdown_error = ""
        self.csv_differs = True
        with patch.object(windows_export, "export", return_value=self.attempt / vr.PART / "windows" / EXE), \
                patch.object(windows_cold, "drive") as drive, self.assertRaisesRegex(ValueError, "source CSV"):
            self.run_fixture()
        drive.assert_not_called()

    def test_exact_replay_before_interactive_cold_launch(self):
        self.shutdown_error = ""

        def export(root, templates, out, env, receipt, missing_uids):
            self.assertIsNone(receipt)
            self.assertFalse((root / "app/override.cfg").exists())
            return out / "windows" / EXE

        with patch.object(windows_export, "export", export), \
                patch.object(windows_cold, "drive", return_value=dict(COLD)) as drive:
            evidence = self.run_fixture()
        self.assertEqual(evidence["failed"], [])
        self.assertEqual(evidence["replay"]["rows"], 1201)
        self.assertEqual(evidence["export_replay"]["rows"], 1201)
        self.assertNotEqual(evidence["replay"]["report"], evidence["export_replay"]["report"])
        self.assertNotIn("OPENRC_VR_MOTION", drive.call_args.args[2])
        self.assertEqual(Path(drive.call_args.args[2]["SIMXR_DATA_DIR"]),
                         self.attempt / vr.PART / "cold/OpenRC Simulator VR/simulator")
        path = Path(evidence["replay"]["report"])
        report = json.loads(path.read_text())
        for change in ({"mode": "candidate"}, {"current_solver_sha256": "b" * 64},
                       {"current_stage_backend": {"backend": "gdscript_reference"}}, {"rows": 1200, "final_tick": 1199}):
            path.write_text(json.dumps({**report, **change}))
            with self.assertRaises((ValueError, vr.flight_log.FlightLogError)):
                vr.verify_replay(path, Path(report["source"]), "native")


if __name__ == "__main__":
    unittest.main()
