"""Offline checks for the private OpenXR motion and position-loss tests."""

import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from tools.vr import check_monado, monado_motion


TRIAL = """VR_PROBE position=I flags=7 tick=72 engine_tracking=true
VR_PROBE position_resumed=I held=72 tick=73
VR_PROBE position=L flags=5 tick=84 engine_tracking=true
VR_PROBE position_resumed=L held=84 tick=85
"""


class EditionTests(unittest.TestCase):
    def test_segment_ends_at_the_first_scripted_pause(self):
        row = dict(ended="pause", backend="native", backend_ok=True, start_tick=2, accepted_ticks=1198,
                   native_ticks=1198, elapsed_usec=5_000_000, interval_ms={"samples": 480}, skipped_samples=0,
                   gpu_freshness="unknown", compositor_misses=None, dropped_frames=None, synthesized_frames=None)

        def line(**updates):
            return "VR_PILOT timing " + json.dumps(dict(row, **updates)) + "\n"

        check_monado.verify_pilot_timing(line() + "VR_PROBE flight {}\n" + line(ended="stop"), "native")
        for bad in ("", line() * 2, line(start_tick=0), line(ended="capacity"), line(backend_ok=False),
                    line(native_ticks=1200), line(backend="gdscript_reference"), line(elapsed_usec=0),
                    line(interval_ms={"samples": 0}), line(skipped_samples=2), line(gpu_freshness="fresh"),
                    line(dropped_frames=0), line(compositor_misses=1), line(synthesized_frames=2)):
            with self.subTest(bad=bad), self.assertRaises(RuntimeError):
                check_monado.verify_pilot_timing(bad, "native")

    def test_timing_requires_pack_and_excludes_capture(self):
        for flags in ([], ["--pack", "kit.exe", "--spotter-pass"]):
            args = ["check_monado", "--godot", "godot", "--time-spotter", "--backend", "gdscript_reference", *flags]
            with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                check_monado.main()
            self.assertEqual(error.exception.code, 2)

    def test_honeybee_requires_moving_capture(self):
        args = ["check_monado", "--godot", "godot", "--pack", "private.exe",
                "--compare-honeybee", "--backend", "gdscript_reference"]
        with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
            check_monado.main()
        self.assertEqual(error.exception.code, 2)

    def test_msaa_is_limited_to_silhouette_capture(self):
        args = ["check_monado", "--godot", "godot", "--pack", "private.exe", "--moving",
                "--msaa", "8", "--backend", "gdscript_reference"]
        with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
            check_monado.main()
        self.assertEqual(error.exception.code, 2)

    def test_silhouette_requires_its_own_moving_capture(self):
        for extra in ([], ["--moving", "--compare-honeybee"]):
            args = ["check_monado", "--godot", "godot", "--pack", "private.exe", "--silhouette",
                    "--backend", "gdscript_reference", *extra]
            with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                check_monado.main()
            self.assertEqual(error.exception.code, 2)

    def test_moving_needs_the_pack_and_a_separate_run(self):
        for extra in ([], ["--visibility", "--pack", "private.exe"]):
            args = ["check_monado", "--godot", "godot", "--moving", "--backend", "gdscript_reference", *extra]
            with patch("sys.argv", args), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                check_monado.main()
            self.assertEqual(error.exception.code, 2)

    def test_edition_uses_project_defaults_and_private_log(self):
        out = Path("scratch")
        args = SimpleNamespace(godot="godot", pack=None, package=None, edition=True)
        command, log = check_monado.flight_command(args, out)
        self.assertEqual(log, out / "profile/OpenRC Simulator VR/logs/godot.log")
        self.assertIn("res://tests/probe_vr_runtime.gd", command)
        for option in ("--xr-mode", "--rendering-method", "--rendering-driver"):
            self.assertNotIn(option, command)
        args.edition = False
        command, log = check_monado.flight_command(args, out)
        self.assertEqual(command[command.index("--xr-mode") + 1], "on")
        self.assertEqual(log, out / "profile/godot/app_userdata/OpenRC Simulator/logs/godot.log")
        args.package = "Linux debug"
        command, _ = check_monado.flight_command(args, out)
        self.assertEqual(command[0], args.package)
        self.assertNotIn("--script", command)
        self.assertIn("--vr-pilot", command)
        args.edition = True
        command, log = check_monado.flight_command(args, out)
        self.assertEqual(log, out / "profile/OpenRC Simulator VR/logs/godot.log")
        self.assertEqual(command, [args.package, "--audio-driver", "Dummy", "--display-driver", "x11",
                                   "--resolution", "1920x1080"])

    def test_packed_flight_uses_default_graphics_and_an_external_probe(self):
        args = SimpleNamespace(pack=Path("Windows VR.exe"), edition=False, godot="editor", package=None)
        command, log = check_monado.flight_command(args, Path("trial"))
        self.assertEqual(command[:3], [args.godot, "--main-pack", args.pack])
        self.assertEqual(Path(command[command.index("--script") + 1]), check_monado.ROOT / "tools/vr/probe_edition_pack.gd")
        self.assertEqual(log, Path("trial/profile/OpenRC Simulator VR/logs/godot.log"))
        for option in ("--path", "--xr-mode", "--rendering-method", "--rendering-driver"):
            self.assertNotIn(option, command)

    def test_pack_inputs_reject_replacement_and_helper_edits(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(check_monado, "ROOT", Path(tmp).resolve()):
            out = check_monado.ROOT
            pack = out / "VR.exe"
            pack.write_bytes(b"game")
            for name in check_monado.PACK_HELPERS:
                path = out / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"fixture")
            receipt = out / "inputs.json"
            with self.assertRaisesRegex(ValueError, "changed"):
                with check_monado.pack_inputs(pack, out):
                    copy = out / "replacement"
                    copy.write_bytes(pack.read_bytes())
                    copy.replace(pack)
            with self.assertRaisesRegex(ValueError, "changed"):
                with check_monado.pack_inputs(pack, out):
                    (out / "app/native/vr_exit/libopenrc_vr_exit.so").write_bytes(b"changed")
            self.assertFalse(receipt.exists())
            with check_monado.pack_inputs(pack, out):
                pass
            self.assertEqual(set(json.loads(receipt.read_text())), {"pack", *check_monado.PACK_HELPERS})
            camera = out / "app/render/camera"
            camera.mkdir(parents=True)
            for script in ("magnifier.gd", "vr_spotter.gd"):
                (camera / script).write_bytes(b"fixture")
            with self.assertRaisesRegex(ValueError, "changed"):
                with check_monado.pack_inputs(pack, out, spotter=True):
                    (camera / "vr_spotter.gd").write_bytes(b"edited")

    def test_pack_baseline_requires_a_clean_pair_from_the_selected_backend(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            args = SimpleNamespace(pack=out / "VR.exe", godot="editor", backend="gdscript_reference", digest=None)
            args.pack.write_bytes(b"")
            log = out / "paired/flight/engine.log"
            log.parent.mkdir(parents=True)
            log.write_text("".join(f"VR={v} backend=gdscript_reference ticks=1200 final NED=[]\n"
                                   f"VR_FLIGHT numeric_sha256={'a' * 64}\n" for v in ("false", "true")))
            with patch.object(check_monado.subprocess, "run") as check:
                self.assertEqual(check_monado.pack_baseline(args, out, {}), "a" * 64)
                cmd = check.call_args.args[0]
                self.assertEqual(cmd[cmd.index("--main-pack") + 1], args.pack)
                self.assertIn("VR_EDITION verified", cmd)
                self.assertTrue(check.call_args.kwargs["check"])
                for args.backend, args.digest in (("native", None), ("gdscript_reference", "b" * 64)):
                    with self.assertRaisesRegex(RuntimeError, "backend or digest"):
                        check_monado.pack_baseline(args, out, {})
                args.digest = None
                profile = Path(check.call_args.kwargs["env"]["XDG_DATA_HOME"])
                self.assertEqual(profile, out / "paired/profile")
                self.assertFalse((out / "profile").exists())
                (profile / "other.orfl").touch()
                with self.assertRaisesRegex(RuntimeError, "Unexpected recording"):
                    check_monado.pack_baseline(args, out, {})

    def test_recording_must_come_from_the_edition_profile(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            log = out / "check/flight/engine.log"
            log.parent.mkdir(parents=True)
            args = SimpleNamespace(edition=True, pack=None, package=None, position_layer=None, pilot_timing=False, expect_space="stage",
                                   backend="gdscript_reference", digest="a" * 64, godot="godot")
            flight = dict(backend=args.backend, backend_ok=True, accepted_ticks=1200, native_ticks=0,
                          numeric_sha256=args.digest, aircraft_out_of_view=True, aircraft_reacquired=True)
            xr = dict(template=False, debug=True, backend=args.backend, renderer="mobile", driver="vulkan",
                      use_xr=True, view_count=2, system={"XRRuntimeName": "Monado"})
            log.write_text("VR_PROBE flight " + json.dumps(flight))
            record = out / "profile/OpenRC Simulator/flight.orfl"
            record.parent.mkdir(parents=True)
            record.touch()
            with patch.object(check_monado, "verify_space", return_value=xr), \
                    patch.object(check_monado.subprocess, "run") as replay:
                with self.assertRaisesRegex(RuntimeError, "edition profile"):
                    check_monado.verify(args, out, {})
                replay.assert_not_called()
                record.parent.rename(out / "profile/OpenRC Simulator VR")
                with patch.object(check_monado, "verify_replay") as verify:
                    check_monado.verify(args, out, {})
                    verify.assert_called_once_with(out / "replay/replay.json",
                                                   out / "profile/OpenRC Simulator VR/flight.orfl", args.backend)
                replay.assert_called_once()
                self.assertIn(out / "profile/OpenRC Simulator VR/flight.orfl", replay.call_args.args[0])
                args.edition, args.pack = False, out / "VR.exe"
                with patch.object(check_monado, "verify_replay"):
                    check_monado.verify(args, out, {})
                cmd = replay.call_args.args[0]
                self.assertEqual(cmd[cmd.index("--main-pack") + 1], args.pack)
                self.assertIn(check_monado.REPLAY_MARKER, cmd)
                self.assertIn("--flight-log-cli", cmd)
                self.assertNotIn("--script", cmd)
                self.assertNotIn("--path", cmd)


class PoseStreamTests(unittest.TestCase):
    def test_initial_pose_accepts_short_reads_and_preserves_other_bytes(self):
        pose = bytearray(b"x" * monado_motion.PACKET)
        start = monado_motion.CENTER
        pose[start:start + len(monado_motion.HOME)] = monado_motion.HOME
        pair = pose * 2
        chunks = iter([pair[:17], pair[17:400], pair[400:]])
        stream = SimpleNamespace(recv=lambda count: next(chunks))
        self.assertEqual(monado_motion.initial_frame(stream), pose)
        for first, second, message in ((pose, b"", "closed"), (pose, bytes(len(pose)), "differ"),
                                       (bytes(len(pose)), bytes(len(pose)), "default pose")):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                chunks = iter([first, second])
                monado_motion.initial_frame(stream)


class PositionLossTests(unittest.TestCase):
    def test_actual_space_controls_the_recenter_contract(self):
        moves = "".join(f"VR_PROBE observed={step} delta=[]\n" for step in ("lean", "away", "return"))
        local = 'VR_PILOT diagnostics {"space":2}\n' + moves
        stage = 'VR_PILOT diagnostics {"space":4}\n' + moves + "VR_PROBE recenter before=[]\n" * 2
        for space, log in (("local", local), ("stage", stage)):
            check_monado.verify_space(log, space, False)
            check_monado.verify_space(log.splitlines()[0], space, True)
        for log, requested in ((local, "stage"), (stage, "local"), (local + "VR_PROBE recenter before=[]", None),
                               (stage.replace("before=", "missing="), "stage"), (local.replace(":2", ":3"), None),
                               (local.replace("away", "lean"), "local")):
            with self.subTest(log=log), self.assertRaises(RuntimeError):
                check_monado.verify_space(log, requested, False)

    def test_private_layer_only_changes_the_probe_environment(self):
        env = {"XR_RUNTIME_JSON": "/private/monado.json"}
        with tempfile.TemporaryDirectory() as tmp:
            runtime = Path(tmp)
            log = runtime / "profile" / "logs" / "godot.log"
            library = runtime / "position test.so"
            child = check_monado.with_position_layer(env, runtime, log, library)
            manifest = Path(child["XR_API_LAYER_PATH"]) / "position.json"
            layer = json.loads(manifest.read_text())["api_layer"]
            self.assertEqual(env, {"XR_RUNTIME_JSON": "/private/monado.json"})
            self.assertEqual(child["XR_RUNTIME_JSON"], env["XR_RUNTIME_JSON"])
            self.assertEqual(layer["name"], child["XR_ENABLE_API_LAYERS"])
            self.assertEqual(layer["library_path"], str(library))
            self.assertEqual(Path(child["OPENRC_VR_POSITION_TEST"]), log.parent.parent / "vr-position-test")

    def test_both_modes_must_keep_engine_tracking_and_resume_after_the_hold(self):
        check_monado.verify_position_loss(TRIAL)
        for invalid in (TRIAL.replace("engine_tracking=true", "engine_tracking=false", 1),
                        TRIAL.replace("flags=5", "flags=7"), TRIAL.replace("held=84", "held=85"),
                        TRIAL.replace("tick=73", "tick=72"), TRIAL.replace("=72", "=0"),
                        TRIAL.split("VR_PROBE position=L")[0], TRIAL + TRIAL):
            with self.subTest(log=invalid), self.assertRaises(RuntimeError):
                check_monado.verify_position_loss(invalid)
