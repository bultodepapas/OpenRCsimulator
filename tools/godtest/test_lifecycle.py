"""GOD-14b: owned-process lifecycle, cancellation identity and receipts that survive faults."""
from __future__ import annotations

import contextlib
import io
import json
import os
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

import catalog
import godtest
import runner


class CallCaptureTests(unittest.TestCase):
    def test_refusal_text_on_stderr_is_retained(self):
        def refuse(arguments):
            print("debugctl: no display and no xvfb-run", file=sys.stderr)
            return 2
        status, result = runner._call(refuse, [])
        self.assertEqual(status, 2)
        self.assertIn("no display and no xvfb-run", result["stderr"])
        self.assertEqual(result["detail"], "")

    def test_json_result_still_wins_and_keeps_stderr_notes(self):
        def answer(arguments):
            print("note", file=sys.stderr)
            print(json.dumps({"ok": True, "port": 1}))
            return 0
        status, result = runner._call(answer, [])
        self.assertEqual((status, result["ok"], result["port"]), (0, True, 1))
        self.assertEqual(result["stderr"].strip(), "note")


class RunLifecycleTests(unittest.TestCase):
    def _run(self, root: Path, *, launch, stop, alive=lambda pid: False, expect=None):
        engine = root / "engine.bin"
        engine.write_bytes(b"engine")
        output = root / "run"
        bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine), alive=alive,
                                 session_for=lambda port: dict(command=[str(engine)]))
        identity = dict(files={}, digest="same", commit="fixture")
        frozen = dict(root=str(root / "source"), files={}, imports={})
        printed = io.StringIO()
        with contextlib.ExitStack() as stack:
            for target, value in (("platform", "linux"),):
                stack.enter_context(mock.patch.object(runner.sys, target, value))
            stack.enter_context(mock.patch.object(runner, "ROOT", root))
            stack.enter_context(mock.patch.object(runner, "source_identity", return_value=identity))
            stack.enter_context(mock.patch.object(runner, "acquire_snapshot", return_value=(frozen, {"reused": False})))
            stack.enter_context(mock.patch.object(runner, "check_frozen", return_value=[]))
            stack.enter_context(mock.patch.object(runner, "_bridge", return_value=bridge))
            stack.enter_context(contextlib.redirect_stdout(printed))
            if expect is not None:
                with self.assertRaises(expect):
                    runner.run(catalog.scenario("smoke", {"headless": True}), output)
                return output, None, printed.getvalue()
            path, result = runner.run(catalog.scenario("smoke", {"headless": True}), output)
        return path, result, printed.getvalue()

    def test_crash_report_from_the_first_stop_survives(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            calls = []
            def launch(arguments):
                print(json.dumps(dict(ok=True, port=49010, pid=10010)))
                return 0
            def stop(arguments):
                calls.append(list(arguments))
                print(json.dumps(dict(stopped=True, pid=10010, forced=False, launcher_exit_code=3,
                                      crash=dict(reason="Program crashed with signal 11", script_stack=["res://x.gd:1"]))))
                return 1
            path, result, printed = self._run(root, launch=launch, stop=stop)
            self.assertEqual(calls, [[]])  # no forced retry: the process had already stopped
            self.assertEqual(result["shutdown"]["crash"]["reason"], "Program crashed with signal 11")
            self.assertEqual(result["shutdown"]["launcher_exit_code"], 3)
            self.assertEqual(result["shutdown"]["command_status"], 1)
            self.assertIn("engine crashed: Program crashed with signal 11", printed)
            self.assertEqual(json.loads((path / "execution.json").read_text())["shutdown"]["crash"]["reason"], "Program crashed with signal 11")

    def test_force_is_used_only_when_the_process_is_still_running_and_keeps_the_first_attempt(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            calls = []
            def launch(arguments):
                print(json.dumps(dict(ok=True, port=49011, pid=10011)))
                return 0
            def stop(arguments):
                calls.append(list(arguments))
                if arguments:
                    print(json.dumps(dict(stopped=True, pid=10011, forced=True, launcher_exit_code=None)))
                    return 0
                print("debugctl: pid 10011 still running; use stop --force", file=sys.stderr)
                return 1
            _, result, _ = self._run(root, launch=launch, stop=stop)
            self.assertEqual(calls, [[], ["--force"]])
            self.assertTrue(result["shutdown"]["forced"])
            self.assertEqual(result["shutdown"]["first_attempt"]["command_status"], 1)
            self.assertIn("still running", result["shutdown"]["first_attempt"]["stderr"])

    def test_cancelled_launch_keeps_its_identity_and_writes_the_receipt(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            stops = []
            def launch(arguments):
                print("interrupted; the launched app was stopped", file=sys.stderr)
                return 130
            def stop(arguments):
                stops.append(arguments)
                return 0
            output, _, _ = self._run(root, launch=launch, stop=stop, expect=KeyboardInterrupt)
            self.assertEqual(stops, [])  # the launcher already cleaned its own process
            receipt = json.loads((output / "execution.json").read_text())
            self.assertEqual(receipt["state"], "cancelled")
            self.assertIn("KeyboardInterrupt", receipt["failure"])

    def test_final_verification_fault_still_writes_a_failed_receipt(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            output = root / "run"
            def launch(arguments):
                runner.write_json(output / "runtime.json", {"complete": True})
                print(json.dumps(dict(ok=True, port=49012, pid=10012)))
                return 0
            def stop(arguments):
                print(json.dumps(dict(stopped=True, forced=False, launcher_exit_code=0)))
                return 0
            with mock.patch.object(runner, "check_frozen", side_effect=RuntimeError("hash backend unavailable")):
                engine = root / "engine.bin"
                engine.write_bytes(b"engine")
                bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine), alive=lambda pid: False,
                                         session_for=lambda port: dict(command=[str(engine)]))
                identity = dict(files={}, digest="same", commit="fixture")
                frozen = dict(root=str(root / "source"), files={}, imports={})
                with mock.patch.object(runner.sys, "platform", "linux"), mock.patch.object(runner, "ROOT", root), \
                        mock.patch.object(runner, "source_identity", return_value=identity), \
                        mock.patch.object(runner, "acquire_snapshot", return_value=(frozen, {"reused": False})), \
                        mock.patch.object(runner, "_bridge", return_value=bridge), contextlib.redirect_stdout(io.StringIO()):
                    path, result = runner.run(catalog.scenario("smoke", {"headless": True}), output)
            self.assertTrue((path / "execution.json").is_file())
            self.assertIn("hash backend unavailable", result["final_verification_error"])
            self.assertIn("verification failed", result["failure"])
            self.assertEqual(result["state"], "failed")
            self.assertIsNone(result["source_changed"])


class CommandTests(unittest.TestCase):
    def test_prior_engine_prefers_the_hashed_engine_over_a_display_wrapper(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            engine = root / "godot"
            engine.write_bytes(b"e")
            wrapper = root / "xvfb-run"
            wrapper.write_bytes(b"w")
            self.assertEqual(godtest._prior_engine({"command": [str(wrapper), str(engine)], "engine_files": {str(engine): "h"}}), str(engine))
            with self.assertRaisesRegex(ValueError, "prior engine"):
                godtest._prior_engine({"command": [str(wrapper)]})
            self.assertEqual(godtest._prior_engine({"command": [str(engine)]}), str(engine))

    def test_internal_faults_exit_2_and_cancellation_exits_130(self):
        with mock.patch.object(godtest, "_install_cancellation_handlers"), \
                mock.patch("tools.testqueue.common.enabled", return_value=False), \
                mock.patch.object(godtest, "plan", side_effect=AttributeError("broken reducer")), \
                contextlib.redirect_stderr(io.StringIO()) as errors:
            self.assertEqual(godtest.main(["run", "smoke", "--headless"]), 2)
        self.assertIn("internal error AttributeError: broken reducer", errors.getvalue())
        with mock.patch.object(godtest, "_install_cancellation_handlers"), \
                mock.patch("tools.testqueue.common.enabled", return_value=False), \
                mock.patch.object(godtest, "plan", side_effect=KeyboardInterrupt()), \
                contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(godtest.main(["run", "smoke", "--headless"]), 130)

    def test_fail_fast_is_a_manifest_override_and_a_boolean(self):
        args = godtest.parser().parse_args(["run", "smoke", "--headless", "--fail-fast", "--dry-run"])
        case = godtest.plan(args)[0]
        self.assertTrue(case["fail_fast"])
        self.assertNotIn("fail_fast", godtest.plan(godtest.parser().parse_args(["run", "smoke", "--headless"]))[0])
        with self.assertRaisesRegex(ValueError, "fail_fast must be boolean"):
            catalog.validate(catalog.scenario("smoke", {"headless": True, "fail_fast": 1}))

    def test_help_documents_exit_codes(self):
        text = io.StringIO()
        with contextlib.redirect_stdout(text):
            godtest.parser().print_help()
        self.assertIn("130 cancelled", text.getvalue())


if __name__ == "__main__":
    unittest.main()
