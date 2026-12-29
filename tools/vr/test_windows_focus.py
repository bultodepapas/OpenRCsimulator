"""Exercise the managed preview handoff without touching a real Windows desktop."""

from concurrent.futures import Future
import ctypes
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

from tools.vr import windows_focus as focus, windows_simulator as vr


class StartupFocusTests(unittest.TestCase):
    def test_handoff_requires_two_verified_windows_and_a_current_startup_hold(self):
        game, preview = 0x100000042, 0x100000043
        for case in ("null", "foreign", "other_class", "changed", "ready", "wrong_game", "hidden",
                     "minimized", "denied", "accepted"):
            user = Mock()
            user.GetForegroundWindow.side_effect = [None if case == "null" else preview,
                                                    14 if case == "changed" else preview]
            user.IsWindowVisible.return_value = case != "hidden"
            user.IsIconic.return_value = case == "minimized"
            user.SetForegroundWindow.return_value = case == "accepted"

            def identify(window, pointer):
                foreign = case == "foreign" or (case == "wrong_game" and window == game)
                ctypes.cast(pointer, ctypes.POINTER(focus.wintypes.DWORD)).contents.value = 72 if foreign else 71
                return 1

            def name(window, buffer, length):
                buffer.value = "Engine" if window == game or case == "other_class" else "OpenXR Simulator"
                return len(buffer.value)

            user.GetWindowThreadProcessId.side_effect = identify
            user.GetClassNameW.side_effect = name
            call = Mock(return_value=[game, case != "ready"])
            with self.subTest(case=case), patch.object(focus.sys, "platform", "win32"), \
                    patch.object(ctypes, "WinDLL", create=True, return_value=user):
                result = focus.request_focus(71, call)
                if case in ("null", "foreign", "other_class"):
                    call.assert_not_called()
                else:
                    self.assertEqual(call.call_count, 1)
                    self.assertIn("not app._vr_pilot._ready_reported", call.call_args.kwargs["expr"])
                    self.assertNotIn("grab_focus", call.call_args.kwargs["expr"])
                if case in ("accepted", "denied"):
                    user.SetForegroundWindow.assert_called_once_with(game)
                    self.assertIn("requested" if case == "accepted" else "declined", result)
                else:
                    user.SetForegroundWindow.assert_not_called()
                if case == "foreign":
                    user.GetClassNameW.assert_not_called()

    def test_source_waits_for_its_listener_and_verifies_profile_and_pid(self):
        profile = Path("profile")
        text = "debug bridge: listening on 127.0.0.1:1234 (pid 71)"
        with patch.object(focus.debugctl, "result_of") as send, patch.object(focus, "request_focus") as request:
            focus.source_focus(text, profile, 4321)
            send.assert_not_called()
            for pid, folder in ((72, profile), (71, "other")):
                send.return_value = dict(pid=pid, out_dir=str(folder))
                with self.assertRaisesRegex(RuntimeError, "owner"):
                    focus.source_focus(text, profile, 1234)
            request.assert_not_called()
            send.return_value = dict(pid=71, out_dir=str(profile))
            focus.source_focus(text, profile, 1234)
            self.assertEqual(request.call_args.args[0], 71)

    def test_hold_does_not_send_poses_or_retry_a_declined_request(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "motion.log"
            hold = "VR_PILOT hold tick=0 reason=Return to the OpenRC window\n"
            for prefix, requests in [("", 1), ("VR_PILOT ready tick=0\n", 0)]:
                log.write_text(prefix + hold)
                attempt = Mock(return_value="no owned preview in front")
                with patch.object(vr.time, "monotonic", side_effect=[0, 1, 2, 301]), \
                        patch.object(vr.time, "sleep"), patch("builtins.print"), \
                        self.assertRaisesRegex(RuntimeError, "held at tick zero"):
                    vr.drive_motion(Future(), log, root, focus=attempt)
                self.assertEqual(attempt.call_count, requests)
                self.assertFalse((root / "head_pose_command.json").exists())


if __name__ == "__main__":
    unittest.main()
