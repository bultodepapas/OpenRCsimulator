"""AND-01 / AND-03. Exercise the device verdict without a running SDK."""
import argparse
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.android import virtual


SHA = "7" * 40
TICK = dict(commit=SHA, aircraft="jensen-das-ugly-stik-60", field="club_field",
            backend="gdscript_reference", renderer="gl_compatibility", driver="opengl3", tick=1)


class AndroidVirtualTests(unittest.TestCase):
    def setUp(self):
        env = patch.dict(os.environ, ANDROID_HOME="/sdk")
        env.start()
        self.addCleanup(env.stop)
        self.report = {}
        self.runner = virtual.Journey(argparse.Namespace(serial="emulator-5554", commit=SHA, width=1920), self.report)
        self.runner.pid = "2198"

    def test_only_requested_image_and_a_real_arm64_path(self):
        props = {"ro.boot.qemu": "1", "sys.boot_completed": "1", "ro.build.version.sdk": "36",
                 "ro.product.cpu.abilist": "x86_64,arm64-v8a", "ro.dalvik.vm.native.bridge": "libndk_translation.so",
                 "page_size": "4096"}
        virtual.check_device(props, 36, 4096)
        x86 = {**props, "ro.product.cpu.abilist": "x86_64", "ro.dalvik.vm.native.bridge": "0"}
        virtual.check_device(x86, 36, 4096, "x86_64")
        with self.assertRaises(ValueError):
            virtual.check_device(x86, 36, 4096)
        for name, value in [("ro.boot.qemu", "0"), ("sys.boot_completed", "0"), ("ro.build.version.sdk", "35"),
                            ("ro.product.cpu.abilist", "x86_64"), ("ro.dalvik.vm.native.bridge", "0"),
                            ("page_size", "16384")]:
            with self.subTest(name=name), self.assertRaises(ValueError):
                virtual.check_device({**props, name: value}, 36, 4096)
        props.update({"ro.product.cpu.abilist": "arm64-v8a", "ro.dalvik.vm.native.bridge": "0", "page_size": "16384"})
        virtual.check_device(props, 36, 16384)

    def test_real_flight_identity_including_the_actual_solver(self):
        virtual.check_flight(TICK, SHA)
        for key, value in [("commit", ""), ("commit", "6" * 40), ("tick", 0), ("tick", True), ("tick", 1.5),
                           ("field", "lake"), ("aircraft", "other"), ("driver", "dummy"),
                           ("renderer", "forward_plus"), ("backend", "unknown")]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                virtual.check_flight({**TICK, key: value}, SHA)

    def test_logcat_scopes_markers_to_app_and_fails_on_late_errors(self):
        prefix = "01-01 19:32:47.006  2198  2295 "
        valid = prefix + "I godot   : ANDROID_FLIGHT " + json.dumps(TICK)
        self.runner.observe(valid.replace("2198", "3111"))
        self.runner.observe(valid.replace("godot", "else"))
        self.assertEqual(self.runner.events, [])
        self.runner.observe(prefix + "E godot   : WARNING: low memory")
        self.runner.observe(prefix + "E godot   :    at: test (source.cpp:92)")
        self.assertEqual(self.report["warnings"], ["WARNING: low memory\nat: test (source.cpp:92)"])
        self.runner.observe(valid)
        self.assertEqual(self.runner.events[0]["screen"], "first_tick")
        for line in ["E godot   : Invalid get", "I godot   : SCRIPT ERROR: missing script",
                     "E AndroidRuntime: FATAL EXCEPTION: main", "F libc    : Fatal signal 6",
                     "I godot   : ANDROID_UI {}", "I godot   : ANDROID_FLIGHT {"]:
            with self.subTest(line=line), self.assertRaises(ValueError):
                self.runner.observe(prefix + line)
        with self.assertRaises(ValueError):
            self.runner.observe(prefix.replace("2198", "197") + "E ActivityManager: ANR in " + virtual.PACKAGE)

    def test_warning_details_belong_to_one_thread_and_never_hide_errors(self):
        prefix = "01-01 19:32:47.006  2198  2295 E godot   : "
        self.runner.observe(prefix + "WARNING: low memory")
        with self.assertRaises(ValueError):
            self.runner.observe(prefix.replace("2295", "2296") + "at: unrelated (source.cpp:42)")
        self.runner.observe(prefix + "GDScript backtrace (most recent call first):")
        self.runner.observe(prefix + "[0] load (res://scene.gd:1)")
        self.assertIn("[0] load", self.report["warnings"][0])
        for message in ("[1] SCRIPT ERROR: invalid call", "SHADER ERROR: missing uniform", "unknown failure"):
            self.runner.observe(prefix + "WARNING: recoverable")
            with self.subTest(message=message), self.assertRaises(ValueError):
                self.runner.observe(prefix + message)

    def test_local_audio_diagnostic_cannot_masquerade_as_a_regular_flight(self):
        prefix = "01-01 20:41:32.590  2198  4077 I godot   : ANDROID_AUDIO "
        for diagnostic, expected, wrong in [(True, "Dummy", "OpenSL ES"), (False, "OpenSL ES", "Dummy")]:
            self.report["installation"] = {"diagnostic_no_audio": diagnostic}
            self.runner.observe(prefix + expected)
            self.assertEqual(self.report["audio_driver"], expected)
            with self.assertRaisesRegex(ValueError, "unexpected Android audio driver"):
                self.runner.observe(prefix + wrong)
        with self.assertRaisesRegex(ValueError, "SIGSEGV"):
            self.runner.observe("01-01 20:41:32.590  2198  4077 F libc    : Fatal signal 11 (SIGSEGV) in AudioTrack")

    def test_malformed_commands_and_impossible_telemetry_are_rejected(self):
        state = dict(screen="flight", tick=2, contacts=2, crossed=True, cut_held=False, taxi_m=0.3,
                     throttle=.7, idle=[240, 900])
        virtual.check_ui(state)
        for key, value in [("contacts", 3), ("idle", ["240", "900"]), ("throttle", 1.1),
                           ("taxi_m", float("inf")), ("crossed", 1), ("tick", -1)]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                virtual.check_ui({**state, key: value})

    def test_wait_for_two_new_presented_frames_on_the_game_surface(self):
        name = f"55e2c8 SurfaceView[{virtual.PACKAGE}/com.godot.game.GodotAppLauncher](BLAST)#147"
        layer = "RequestedLayerState{" + name + " parentId=146}"
        prior = "16666666\n0 0 0\n30 40 50\n31 9223372036854775807 51"
        with patch.object(self.runner, "shell", side_effect=[
            layer, prior, prior + "\n32 41 52\n32 41 52", "33 41 53\n34 42 54"
        ]) as shell, patch.object(self.runner, "drain"), patch.object(virtual.time, "sleep"):
            self.runner.wait_presented("home")
            self.assertEqual(shell.call_count, 4)
            self.assertEqual(shell.call_args.args[-1], "'" + name + "'")
            self.assertNotIn("unmeasured_presentation", self.report)
        with patch.object(self.runner, "shell", return_value=""), patch.object(virtual.time, "sleep"):
            self.runner.wait_presented("return")
            self.assertEqual(self.report["unmeasured_presentation"], ["return"])

    def test_lost_focus_or_pid_cannot_pass_with_a_stale_image(self):
        self.runner.args.out = Path("unused")
        with patch.object(self.runner, "wait_presented"), \
                patch.object(self.runner, "shell", return_value="mCurrentFocus=Window{123 u0 com.android.launcher/.Home}"), \
                patch.object(self.runner, "drain"), patch.object(virtual.time, "sleep"):
            with self.assertRaisesRegex(ValueError, "focus"):
                self.runner.capture("home")
        with patch.object(self.runner, "wait_presented"), \
                patch.object(self.runner, "shell", side_effect=[f"mCurrentFocus={virtual.PACKAGE}/.Home", "4412"]), \
                patch.object(self.runner, "drain"), patch.object(virtual.time, "sleep"):
            with self.assertRaisesRegex(ValueError, "process exited before capture"):
                self.runner.capture("home")
        with patch.object(self.runner, "shell", return_value=""), patch.object(self.runner, "drain"), \
                patch.object(virtual.time, "monotonic", side_effect=[0, 0, 0, 6]):
            with self.assertRaisesRegex(ValueError, "process exited"):
                self.runner.wait("home", 0)

    def test_interleaved_events_cannot_replay_a_previous_release(self):
        self.runner.events.extend([dict(screen="flight", contacts=n, pid="2198") for n in (0, 2, 1)])
        self.runner.events.append(dict(screen="flight", contacts=0, pid="3111"))
        with patch.object(self.runner, "drain"), patch.object(virtual.time, "sleep"):
            self.runner.wait("flight", 0, lambda e: e["contacts"] == 2)
            with self.assertRaises(TimeoutError):
                self.runner.wait("flight", 0, lambda e: e["contacts"] == 0, timeout=.001)
            self.runner.events.append(dict(screen="flight", contacts=0, pid="2198"))
            self.runner.wait("flight", 0, lambda e: e["contacts"] == 0)
            self.assertEqual(self.runner.cursor, 5)

    def test_extended_journey_backgrounds_powered_taxi_and_checks_first_resume_tick(self):
        runner = self.runner
        runner.case = 2
        runner.args.extended = True
        home = dict(screen="home", mode=1, fly=[1, 1])
        flight = dict(screen="flight", mode=1, tick=1, contacts=0, throttle=0, taxi_m=0,
                      cut_held=False, idle=[2, 2], full=[3, 3], cut=[4, 4])
        menu = dict(screen="pause", tick=12, resume=[5, 5], end=[6, 6])

        def emit(event):
            runner.events.append(dict(event, pid=runner.pid))

        def tap(point):
            if point == home["fly"]:
                emit(dict(screen="first_tick"))
                emit(flight)
            elif point == menu["resume"]:
                emit(dict(flight, tick=13, **resumed))
                emit(dict(flight, tick=14))  # A later idle tick must not mask a bad first tick.
            elif point == menu["end"]:
                emit(home)
            else:
                self.fail(f"unexpected tap before backgrounding: {point}")

        def shell(*args):
            if args[:2] == ("input", "swipe"):
                emit(dict(flight, throttle=.8, taxi_m=.5, tick=10))
            elif args == ("input", "keyevent", "HOME"):
                self.assertEqual(runner.events[-1]["throttle"], .8)
                emit(menu)
            elif args == ("input", "keyevent", "BACK"):
                emit(dict(menu, tick=15))
            else:
                self.fail(args)

        with (patch.object(runner, "tap", side_effect=tap), patch.object(runner, "shell", side_effect=shell),
              patch.object(runner, "launch", return_value=runner.pid) as launch, patch.object(runner, "drain"),
              patch.object(runner, "capture"), patch.object(runner, "multitouch")):
            for resumed in ({"throttle": .8}, {"contacts": 1}, {"cut_held": True}):
                with self.subTest(resumed=resumed), self.assertRaisesRegex(ValueError, "live controls"):
                    runner.run_case(home)
            resumed = {}
            self.assertEqual(runner.run_case(home)["screen"], "home")
            self.assertEqual(launch.call_count, 4)

    def test_airplane_mode_alone_does_not_prove_offline(self):
        with patch.object(self.runner, "shell", side_effect=["1", "Active default network: 100"]), \
                patch.object(virtual.time, "monotonic", side_effect=[0, 1, 17]), patch.object(virtual.time, "sleep"):
            with self.assertRaisesRegex(ValueError, "offline"):
                self.runner.check_offline()
        with patch.object(self.runner, "shell", side_effect=["1", "Active default network: none"]):
            self.runner.check_offline()
            self.assertEqual(len(self.report["offline_at_s"]), 1)

    def test_simultaneous_sticks_then_cut_in_each_mode(self):
        for mode in (1, 2):
            event = dict(mode=mode, left=(120, 500), right=(1800, 500), idle=(120 if mode == 2 else 1800, 700),
                         cut=(200, 100))
            left, right, cut = [p["actions"] for p in virtual.gesture(event)]
            self.assertEqual(len(left), len(right))
            self.assertEqual(len(left), len(cut))
            self.assertEqual((left if mode == 2 else right)[0]["y"], 700)
            self.assertGreater(left[3]["x"], right[3]["x"])
            self.assertEqual([i for i, step in enumerate(cut) if step["type"] == "pointerDown"], [5])
            for stick in (left, right):
                self.assertEqual(stick[1]["type"], "pointerDown")
                self.assertEqual(stick[-1]["type"], "pointerUp")
                self.assertFalse(any(step["type"] == "pointerUp" for step in stick[:8]))

    def test_blank_world_with_nonblank_system_bars_is_rejected(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("Pillow is installed in the emulator job")
        image = Image.new("RGB", (192, 108))
        image.paste("white", (0, 0, 192, 20))

        def png():
            buf = io.BytesIO()
            image.save(buf, format="PNG")
            return buf.getvalue()

        with self.assertRaisesRegex(ValueError, "blank"):
            virtual.check_frame(png(), image.size)
        image.paste("gray", (0, 45, 192, 108))
        virtual.check_frame(png(), image.size)
        with self.assertRaisesRegex(ValueError, "size"):
            virtual.check_frame(png(), (108, 192))

    def test_flight_requires_distributed_contrast_away_from_the_hud(self):
        try:
            from PIL import Image
        except ImportError:
            self.skipTest("Pillow is installed in the emulator job")

        for width in (1920, 2400):
            image = Image.new("L", (width, 1080))
            mid = width // 2

            def check():
                buf = io.BytesIO()
                image.save(buf, format="PNG")
                virtual.check_frame(buf.getvalue(), image.size, flight=True)

            image.paste(255, (mid, 540, mid + 10, 550))
            with self.assertRaisesRegex(ValueError, "blank"):
                check()
            image.paste(180, (0, 0, width, 190))
            image.paste(220, (0, 640, 440, 1080))
            image.paste(220, (width - 440, 640, width, 1080))
            image.paste(255, (mid - 100, 480, mid + 100, 600))
            with self.assertRaisesRegex(ValueError, "blank flight"):
                check()
            # A single high-contrast stripe across the whole screen is insufficient.
            image.paste(110, (0, 480, width, 570))
            with self.assertRaisesRegex(ValueError, "blank flight"):
                check()
            for y in (325, 715):
                image.paste(100, (0, y, width, y + 35))
            check()

    def test_missing_cycle_keeps_a_failure_report_and_refuses_overwrite(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "out"
            argv = ["virtual", "--artifact", tmp + "/preview", "--commit", SHA,
                    "--serial", "emulator-5554", "--out", str(target)]
            with patch("sys.argv", argv), patch.object(virtual.Journey, "run"), patch("sys.stderr", io.StringIO()):
                self.assertEqual(virtual.main(), 1)
                report = json.loads((target / "summary.json").read_text())
                self.assertFalse(report["ok"])
                self.assertIn("incomplete", report["error"])
                with self.assertRaises(FileExistsError):
                    virtual.main()
            argv[6] = "real-device"
            with patch("sys.argv", argv), patch("sys.stderr", io.StringIO()), self.assertRaises(SystemExit):
                virtual.main()


if __name__ == "__main__":
    unittest.main()
