"""Offline checks for the optional Windows spotting inset trial."""

from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.vr import windows_candidate, windows_cold as cold, windows_simulator as simulator


class SpotterTests(unittest.TestCase):
    def test_keyboard_toggle_holds_the_clock_and_returns_to_start(self):
        for enable, tick in [(True, 0), (False, 72)]:
            keys = []
            flight = {"tick": tick, "paused": True}

            def call(command, **args):
                if command == "key":
                    keys.append(args["name"])
                if command == "state":
                    return {"flight": flight}
                if command == "eval":
                    return False

            cold.toggle_spotter(call, enable=enable, tick=tick)
            self.assertEqual(keys, ["Down"] * 3 + ["Enter"] + (["Up"] * 3 if enable else []))
            flight["tick"] += 1
            with self.assertRaisesRegex(RuntimeError, "advanced"):
                cold.toggle_spotter(call, enable=enable, tick=tick)

    def test_stale_screen_or_running_viewport_fails(self):
        for visible in (True, False):
            for bad in (None, ".shown", ".screen", "update_mode"):
                def evaluate(command, *, expr):
                    self.assertEqual(command, "eval")
                    return not visible if bad and bad in expr else visible

                if bad:
                    with self.assertRaisesRegex(RuntimeError, "Expected"):
                        cold.check_spotter_visible(evaluate, visible)
                else:
                    cold.check_spotter_visible(evaluate, visible)

    def test_only_development_receipts_can_opt_in(self):
        for development, option, enabled in [(False, True, False), (True, None, False),
                                              (True, True, True), (True, "yes", None)]:
            identity = {"format": windows_candidate.DEVELOPMENT_FORMAT} if development else {}
            if option is not None:
                identity["check_spotter"] = option
            with tempfile.TemporaryDirectory() as tmp, patch.object(simulator, "require_attempt"), \
                    patch.object(windows_candidate, "verify", return_value=(Path("demo.exe"), identity, {})), \
                    patch.object(simulator, "unpack"), patch.object(simulator, "_check_eyes"), \
                    patch.object(cold, "drive", return_value={"arrival": {"aligned": True}}) as drive:
                if enabled is None:
                    with self.assertRaisesRegex(ValueError, "boolean"):
                        simulator.run_candidate(Path(tmp))
                    drive.assert_not_called()
                else:
                    simulator.run_candidate(Path(tmp))
                    self.assertIs(drive.call_args.kwargs["check_spotter"], enabled)
