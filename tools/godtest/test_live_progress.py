from __future__ import annotations

import contextlib
import hashlib
import io
import itertools
import json
import os
from pathlib import Path, PureWindowsPath
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

import catalog
import runner


class LiveLogTests(unittest.TestCase):
    def test_incremental_reads_handle_partial_utf8_ansi_and_error_prefix(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "engine.log"
            live = runner._LiveLog(path)
            self.assertIsNone(live.poll())
            path.write_bytes(b"ordinary\nWARNING: ignored\n\x1b[31mSCRIPT ERR")
            self.assertIsNone(live.poll())
            previous = live.offset
            with path.open("ab") as stream:
                stream.write(b"OR: bad \xc3")
            error = live.poll()
            self.assertGreater(live.offset, previous)
            self.assertEqual(error, {"kind": "SCRIPT ERROR", "line": 3, "message": "bad"})

    def test_reads_only_new_bytes_and_ignores_diagnostics_inside_long_lines(self):
        with tempfile.TemporaryDirectory() as temporary, mock.patch.object(runner, "LIVE_LOG_READ_BYTES", 4096):
            path = Path(temporary) / "engine.log"
            path.write_bytes(b"x" * 70000 + b"ERROR: not a new line\nERROR: actual error\n")
            live = runner._LiveLog(path)
            error = None
            while live.offset < path.stat().st_size and error is None:
                old_offset = live.offset
                error = live.poll()
                self.assertLessEqual(live.offset - old_offset, 4096)
                self.assertLessEqual(len(live.prefix), runner.LIVE_LINE_CHARS)
            self.assertEqual(error, {"kind": "ERROR", "line": 2, "message": "actual error"})

    def test_fragmented_utf8_does_not_corrupt_following_error(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "engine.log"
            path.write_bytes(b"flight \xc3")
            live = runner._LiveLog(path)
            self.assertIsNone(live.poll())
            with path.open("ab") as stream:
                stream.write(b"\xa9\nSHADER ERROR: compile failed")
            self.assertEqual(live.poll(), {"kind": "SHADER ERROR", "line": 2, "message": "compile failed"})

    def test_split_crlf_and_bare_cr_match_final_scan_lines(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "engine.log"
            path.write_bytes(b"first\r")
            live = runner._LiveLog(path)
            self.assertIsNone(live.poll())
            with path.open("ab") as stream:
                stream.write(b"\nsecond\rERROR: failed")
            self.assertEqual(live.poll(), {"kind": "ERROR", "line": 3, "message": "failed"})
            self.assertEqual(runner.inspect_log(path, [])["counts"]["error"], 1)

    def test_truncated_log_fails_closed(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "engine.log"
            path.write_text("initial output\n", encoding="utf-8")
            live = runner._LiveLog(path)
            self.assertIsNone(live.poll())
            path.write_text("new", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "truncated"):
                live.poll()


class RunnerProgressTests(unittest.TestCase):
    def test_default_output_root_honors_environment(self):
        with mock.patch.dict(os.environ, {}, clear=False), mock.patch.object(runner, "_windows_output_root", return_value=None):
            os.environ.pop("OPENRC_GODTEST_OUTPUT_ROOT", None)
            self.assertEqual(runner.default_output_root(), runner.ROOT / "tmp/godtest")
            os.environ["OPENRC_GODTEST_OUTPUT_ROOT"] = "relative-godtest"
            self.assertEqual(runner.default_output_root(), Path("relative-godtest").resolve())

    def test_windows_system_drive_selects_first_available_scratch_root(self):
        with tempfile.TemporaryDirectory() as temporary:
            roots = [Path(temporary) / drive / "OpenRC" for drive in ("F", "U", "D")]
            for root in roots[1:]:
                root.mkdir(parents=True)
            checkout = PureWindowsPath("C:/Development/OpenRCsimulator")
            self.assertEqual(runner._windows_output_root(checkout, "c:", roots), roots[1] / "godtest")
            roots[0].mkdir(parents=True)
            self.assertEqual(runner._windows_output_root(checkout, "C:\\", roots), roots[0] / "godtest")
            self.assertIsNone(runner._windows_output_root(PureWindowsPath("D:/checkout"), "C:", roots))

    def test_missing_engine_is_rejected_before_freezing(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity = dict(files={}, digest="same", commit="fixture")
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "source_identity", return_value=identity), \
                    mock.patch("tools.testqueue.common.enabled", return_value=False), \
                    mock.patch.object(runner, "_bridge"), mock.patch.object(runner, "acquire_snapshot") as freeze:
                with self.assertRaisesRegex(ValueError, "engine not found"):
                    runner.run(catalog.scenario("smoke", {"headless": True}), root / "run", godot=str(root / "absent"))
            freeze.assert_not_called()

    def _run(self, root: Path, launch_action, sleep_action=None, overrides=None, alive=True):
        engine = root / "engine.bin"
        engine.write_bytes(b"fixture engine")
        output = root / "run"
        stopped = []

        def launch(arguments):
            launch_action(output)
            print(json.dumps(dict(ok=True, port=49002, pid=10002)))
            return 0

        def stop(arguments):
            stopped.append(arguments)
            print(json.dumps(dict(stopped=True, forced=False, launcher_exit_code=0)))
            return 0

        bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine),
                                 alive=lambda pid: alive, session_for=lambda port: dict(command=[str(engine)]))
        identity = dict(files={}, digest="same", commit="fixture")
        frozen = dict(root=str(root / "source"), files={}, imports={})
        ticks = itertools.count()
        printed = io.StringIO()
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(runner.sys, "platform", "linux"))
            stack.enter_context(mock.patch.object(runner, "ROOT", root))
            stack.enter_context(mock.patch.object(runner, "source_identity", return_value=identity))
            stack.enter_context(mock.patch.object(runner, "acquire_snapshot", return_value=(frozen, {"reused": False})))
            stack.enter_context(mock.patch.object(runner, "check_frozen", return_value=[]))
            stack.enter_context(mock.patch.object(runner, "_bridge", return_value=bridge))
            stack.enter_context(mock.patch.object(runner.time, "monotonic", side_effect=lambda: float(next(ticks))))
            if sleep_action is not None:
                stack.enter_context(mock.patch.object(runner.time, "sleep", side_effect=lambda seconds: sleep_action(output)))
            stack.enter_context(contextlib.redirect_stdout(printed))
            path, result = runner.run(catalog.scenario("smoke", {"headless": True, **(overrides or {})}), output)
        return path, result, stopped, printed.getvalue()

    def test_partial_progress_retries_then_prints_phase_and_paths(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "progress.json").write_text('{"phase":', encoding="utf-8")

            steps = itertools.count()

            def sleep(output):
                if next(steps) == 0:
                    runner.write_json(output / "progress.json", {"cycle": 1, "phase": "loading", "state": "running"})
                else:
                    runner.write_json(output / "runtime.json", {"complete": True})

            path, result, stopped, printed = self._run(Path(temporary).resolve(), launch, sleep)
            self.assertEqual(result["state"], "runtime_finished")
            self.assertEqual(result["progress_read_retries"], 1)
            self.assertEqual(stopped, [[]])
            self.assertIn("phase loading", printed)
            self.assertIn(str(path / "bridge/engine.log"), printed)

    def test_live_error_is_recorded_with_its_phase_and_the_scenario_continues(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("hello\nSCRIPT ERROR: useful detail\nERROR: second\n", encoding="utf-8")
                runner.write_json(output / "progress.json", {"cycle": 0, "phase": "recover", "state": "running", "elapsed_s": 3.0})

            steps = itertools.count()

            def sleep(output):
                if next(steps) == 1:
                    runner.write_json(output / "runtime.json", {"complete": True})

            path, result, stopped, printed = self._run(Path(temporary).resolve(), launch, sleep)
            self.assertEqual(result["state"], "runtime_finished")
            live = result["engine_errors_live"]
            self.assertEqual(live["count"], 2)
            self.assertEqual(live["first"]["message"], "useful detail")
            self.assertEqual(live["first"]["line"], 2)
            self.assertEqual(live["first"]["phase"], "recover")
            self.assertEqual([record["line"] for record in live["records"]], [2, 3])
            self.assertIn("useful detail", printed)
            self.assertIn("continuing (fail_fast off)", printed)
            self.assertEqual(stopped, [[]])
            self.assertEqual(result["log"]["counts"]["error"], 2)
            self.assertTrue((path / "execution.json").is_file())

    def test_fail_fast_stops_at_the_first_live_error(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("hello\nSCRIPT ERROR: useful detail\n", encoding="utf-8")

            path, result, stopped, printed = self._run(Path(temporary).resolve(), launch, overrides={"fail_fast": True})
            self.assertEqual(result["state"], "failed")
            self.assertIn("SCRIPT ERROR at log line 2: useful detail", result["failure"])
            self.assertEqual(result["engine_errors_live"]["first"]["message"], "useful detail")
            self.assertIn("useful detail", printed)
            self.assertEqual(stopped, [[]])
            self.assertEqual(result["log"]["counts"]["error"], 1)
            self.assertTrue((path / "execution.json").is_file())

    def test_stalled_heartbeat_ends_the_wait_before_the_scenario_deadline(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("hello\n", encoding="utf-8")
                runner.write_json(output / "progress.json", {"cycle": 0, "phase": "loading", "state": "running", "elapsed_s": 9.0})

            path, result, stopped, printed = self._run(Path(temporary).resolve(), launch, overrides={"timeout_s": 3600})
            self.assertEqual(result["state"], "failed")
            self.assertIn("heartbeat stalled", result["failure"])
            self.assertIn("loading", result["failure"])
            self.assertEqual(stopped, [[]])

    def test_missing_first_heartbeat_is_reported_as_an_observer_that_never_started(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("hello\n", encoding="utf-8")

            _, result, stopped, _ = self._run(Path(temporary).resolve(), launch, overrides={"timeout_s": 3600})
            self.assertEqual(result["state"], "failed")
            self.assertIn("no driver progress", result["failure"])
            self.assertEqual(stopped, [[]])

    def test_final_scan_failure_still_writes_failure_receipt(self):
        with tempfile.TemporaryDirectory() as temporary, mock.patch.object(runner, "LOG_SCAN_LIMIT", 20):
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("x" * 100, encoding="utf-8")
                runner.write_json(output / "runtime.json", {"complete": True})

            path, result, stopped, printed = self._run(Path(temporary).resolve(), launch)
            self.assertEqual(result["state"], "failed")
            self.assertIn("bounded scan size", result["failure"])
            self.assertEqual(stopped, [[]])
            self.assertEqual(json.loads((path / "execution.json").read_text(encoding="utf-8"))["failure"], result["failure"])
            self.assertIn("final engine log inspection failed", printed)

    def test_final_error_after_warning_sample_limit_is_still_announced(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("WARNING: noise\n" * 20 + "ERROR: late failure\n", encoding="utf-8")
                runner.write_json(output / "runtime.json", {"complete": True})

            _, result, _, printed = self._run(Path(temporary).resolve(), launch)
            self.assertEqual(result["log"]["counts"]["error"], 1)
            self.assertIn("engine reported 1 error(s)", printed)

    def test_lost_x11_display_is_recorded_as_an_infrastructure_fault(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text(
                    "Godot Engine v4.8\nX connection to :0 broken (explicit kill or server shutdown).\n"
                    "ERROR: X11 Display is not available\n", encoding="utf-8")

            path, result, stopped, printed = self._run(Path(temporary).resolve(), launch, overrides={"timeout_s": 3600}, alive=False)
            self.assertEqual(result["state"], "failed")
            self.assertIn("application exited before final runtime report", result["failure"])
            self.assertEqual(result["infrastructure"], {"kind": "display_lost", "line": 2,
                                                        "evidence": "X connection to :0 broken (explicit kill or server shutdown)."})
            self.assertEqual(json.loads((path / "execution.json").read_text(encoding="utf-8"))["infrastructure"], result["infrastructure"])
            self.assertIn("display server lost at log line 2", printed)
            self.assertEqual(stopped, [[]])

    def test_display_words_from_a_running_process_are_not_a_display_loss(self):
        # A driver fallback logs the same words and keeps running; a stalled heartbeat is then not a display loss.
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("ERROR: X11 Display is not available\nfalling back\n", encoding="utf-8")

            path, result, _, _ = self._run(Path(temporary).resolve(), launch, overrides={"timeout_s": 3600})
            self.assertEqual(result["state"], "failed")
            self.assertNotIn("application exited", result["failure"])
            self.assertNotIn("infrastructure", result)
            self.assertNotIn("infrastructure", json.loads((path / "execution.json").read_text(encoding="utf-8")))

    def test_normally_completed_run_never_records_display_loss(self):
        with tempfile.TemporaryDirectory() as temporary:
            def launch(output):
                (output / "bridge").mkdir()
                (output / "bridge/engine.log").write_text("X connection to :0 broken (explicit kill or server shutdown).\n", encoding="utf-8")
                runner.write_json(output / "runtime.json", {"complete": True})

            path, result, _, _ = self._run(Path(temporary).resolve(), launch)
            self.assertEqual(result["state"], "runtime_finished")
            self.assertNotIn("infrastructure", result)
            self.assertNotIn("infrastructure", json.loads((path / "execution.json").read_text(encoding="utf-8")))

    def test_display_loss_signatures_are_exact_and_case_sensitive(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "engine.log"
            for text, line in (("ok\n\x1b[31mERROR: Can't connect to a Wayland display.\x1b[0m\n", 2),
                               ("ERROR: Unable to create DisplayServer, all display drivers failed.\n", 1),
                               ('XIO:  fatal IO error 11 (Resource temporarily unavailable) on X server ":0"\n', 1),
                               ("x" * 70000 + "\nX connection to :1 broken\n", 2),
                               ("x11 display is not available\nX connection to :0 restored\n", None)):
                with self.subTest(text=text[:40]):
                    path.write_text(text, encoding="utf-8")
                    lost = runner.display_loss(path)
                    self.assertEqual(lost and lost["line"], line)
                    if lost:
                        self.assertLessEqual(len(lost["evidence"]), 200)
                        self.assertNotIn("\x1b", lost["evidence"])


class PrivateImportTests(unittest.TestCase):
    def _fixture(self, root: Path):
        files = {"app/project.godot": b'[application]\nconfig/name="OpenRC Simulator"\n',
                 "app/code.gd": b"extends Node\n"}
        for relative, content in files.items():
            item = root / relative
            item.parent.mkdir(parents=True, exist_ok=True)
            item.write_bytes(content)
        output = root / "run"
        output.mkdir()
        engine = root / "godot.exe"
        engine.write_bytes(b"engine")
        return output, engine, {"files": {name: hashlib.sha256(content).hexdigest() for name, content in files.items()}}

    def test_missing_cache_imports_frozen_source_and_records_generated_files(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            output, engine, identity = self._fixture(root)
            (root / "app/.godot").mkdir()
            (root / "app/.godot/uid_cache.bin").write_bytes(b"stale partial cache")
            old_cwd = Path.cwd()
            original_appdata = os.environ.get("APPDATA")

            def imported(command, report_root, *, timeout, label):
                app = output / "source/app"
                self.assertEqual(Path.cwd(), output / "source")
                self.assertEqual(command, [str(engine), "--headless", "--path", str(app), "--audio-driver", "Dummy", "--import"])
                self.assertEqual(timeout, 600)
                self.assertEqual(label, "godtest-import")
                self.assertEqual(Path(os.environ["APPDATA"]), output / "import-profile")
                self.assertEqual(Path(os.environ["LOCALAPPDATA"]), output / "import-profile")
                self.assertEqual(Path(os.environ["XDG_DATA_HOME"]), output / "import-profile")
                self.assertEqual(Path(os.environ["TEMP"]), output / "import-temp")
                self.assertNotIn("OPENRC_GODTEST_CONFIG", os.environ)
                self.assertNotIn("OPENRC_DEBUG_BRIDGE", os.environ)
                cache = app / ".godot"
                (cache / "imported").mkdir(parents=True)
                (cache / "imported/model.ctex").write_bytes(b"texture")
                (cache / "uid_cache.bin").write_bytes(b"uids")
                (cache / ".gdignore").touch()
                (cache / "editor").mkdir()
                (cache / "editor/folding.cfg").write_bytes(b"layout")
                (app / "code.gd.uid").write_bytes(b"uid://generated")
                (output / "source/generated-note").write_bytes(b"generated outside app")
                return {"ok": True, "complete": True, "report": str(report_root / "report.json")}

            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", "linux"), \
                    mock.patch("tools.testqueue.common.enabled", return_value=False), \
                    mock.patch.dict(os.environ, {"OPENRC_GODTEST_CONFIG": "outside", "OPENRC_DEBUG_BRIDGE": "123"}), \
                    mock.patch.object(runner, "run_checked", side_effect=imported) as checked:
                receipt = runner.freeze_inputs(output, identity, engine=engine)
                self.assertEqual(os.environ["OPENRC_GODTEST_CONFIG"], "outside")
                self.assertEqual(os.environ["OPENRC_DEBUG_BRIDGE"], "123")
            self.assertEqual(Path.cwd(), old_cwd)
            self.assertEqual(os.environ.get("APPDATA"), original_appdata)
            checked.assert_called_once()
            self.assertEqual(receipt["import_preparation"]["method"], "checked_import")
            self.assertEqual(receipt["import_preparation"]["generated_files"], ["app/code.gd.uid", "generated-note"])
            self.assertEqual(set(receipt["imports"]), {"app/.godot/imported/model.ctex", "app/.godot/uid_cache.bin", "app/code.gd.uid", "generated-note"})
            self.assertEqual(runner.check_frozen(receipt), [])
            runner.write_json(runner.stats_path(receipt), runner.snapshot_stats(receipt))
            self.assertEqual(runner.verify_frozen(receipt)["changed"], [])
            self.assertEqual((output / "import-editor/editor/folding.cfg").read_bytes(), b"layout")
            self.assertEqual((root / "app/.godot/uid_cache.bin").read_bytes(), b"stale partial cache")
            self.assertFalse((root / "app/.godot/imported").exists())
            self.assertFalse((root / "app/code.gd.uid").exists())

    def test_failed_incomplete_or_mutating_import_cannot_publish_snapshot(self):
        for failure in ("diagnostic", "incomplete", "source", "engine", "empty_cache"):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary).resolve()
                output, engine, identity = self._fixture(root)

                def imported(command, report_root, *, timeout, label):
                    app = output / "source/app"
                    if failure != "empty_cache":
                        (app / ".godot/imported").mkdir(parents=True)
                        (app / ".godot/imported/fixture.res").write_bytes(b"cache")
                    if failure == "source":
                        (app / "code.gd").write_bytes(b"modified")
                    if failure == "engine":
                        engine.write_bytes(b"modified")
                    return {"ok": failure != "diagnostic", "complete": failure != "incomplete",
                            "reason": "engine_error", "report": str(report_root / "report.json")}

                with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", "linux"), \
                        mock.patch("tools.testqueue.common.enabled", return_value=False), \
                        mock.patch.object(runner, "run_checked", side_effect=imported):
                    with self.assertRaises(ValueError):
                        runner.freeze_inputs(output, identity, engine=engine)
                self.assertFalse((output / "snapshot.json").exists())

    def test_unsafe_profile_settings_are_refused_before_import(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            output, engine, identity = self._fixture(root)
            project = root / "app/project.godot"
            project.write_bytes(project.read_bytes() + b"config/use_custom_user_dir=true\n")
            identity["files"]["app/project.godot"] = hashlib.sha256(project.read_bytes()).hexdigest()
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", "linux"), \
                    mock.patch("tools.testqueue.common.enabled", return_value=False), mock.patch.object(runner, "run_checked") as checked:
                with self.assertRaisesRegex(ValueError, "cannot isolate"):
                    runner.freeze_inputs(output, identity, engine=engine)
            checked.assert_not_called()

    def test_tracked_descriptor_line_endings_restore_verified_original_and_quiet_stdout(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            output, engine, identity = self._fixture(root)
            relative = "app/model.glb.import"
            original = b"[remap]\r\nsource=somewhere\r\n"
            (root / relative).write_bytes(original)
            identity["files"][relative] = hashlib.sha256(original).hexdigest()

            def imported(command, report_root, *, timeout, label):
                app = output / "source/app"
                (app / ".godot/imported").mkdir(parents=True)
                (app / ".godot/imported/model.res").write_bytes(b"cache")
                (app / "model.glb.import").write_bytes(original.replace(b"\r\n", b"\n"))
                print("this ordinary import output should be quiet")
                return {"ok": True, "complete": True, "report": str(report_root / "report.json")}

            printed = io.StringIO()
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", "linux"), \
                    mock.patch("tools.testqueue.common.enabled", return_value=False), \
                    mock.patch.object(runner, "_tracked_imports", return_value={relative}), \
                    mock.patch.object(runner, "run_checked", side_effect=imported), contextlib.redirect_stdout(printed):
                receipt = runner.freeze_inputs(output, identity, engine=engine)
            self.assertEqual((output / "source" / relative).read_bytes(), original)
            self.assertEqual((root / relative).read_bytes(), original)
            self.assertEqual(receipt["import_preparation"]["line_endings_restored"], [relative])
            self.assertEqual(runner.check_frozen(receipt), [])
            self.assertIn("restored 1 tracked import descriptor", printed.getvalue())
            self.assertNotIn("ordinary import output", printed.getvalue())

    def test_changed_or_untracked_descriptor_is_never_restored(self):
        for failure in ("semantic", "untracked", "original_changed", "bare_cr"):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary).resolve()
                output, engine, identity = self._fixture(root)
                relative = "app/model.glb.import"
                original = b"[remap]\r\nsource=original\r\n"
                source = root / relative
                source.write_bytes(original)
                identity["files"][relative] = hashlib.sha256(original).hexdigest()

                def imported(command, report_root, *, timeout, label):
                    app = output / "source/app"
                    (app / ".godot/imported").mkdir(parents=True)
                    (app / ".godot/imported/model.res").write_bytes(b"cache")
                    content = original.replace(b"\r\n", b"\n")
                    if failure == "semantic":
                        content = content.replace(b"original", b"different")
                    elif failure == "original_changed":
                        source.write_bytes(b"changed checkout")
                    elif failure == "bare_cr":
                        content = original.replace(b"\r\n", b"\r")
                    (app / "model.glb.import").write_bytes(content)
                    return {"ok": True, "complete": True, "report": str(report_root / "report.json")}

                tracked = set() if failure == "untracked" else {relative}
                with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", "linux"), \
                        mock.patch("tools.testqueue.common.enabled", return_value=False), \
                        mock.patch.object(runner, "_tracked_imports", return_value=tracked), \
                        mock.patch.object(runner, "run_checked", side_effect=imported):
                    with self.assertRaisesRegex(ValueError, "changed frozen inputs"):
                        runner.freeze_inputs(output, identity, engine=engine)
                self.assertFalse((output / "snapshot.json").exists())

    def test_managed_and_macos_missing_cache_require_preparation(self):
        for managed, host in ((True, "linux"), (False, "darwin")):
            with self.subTest(managed=managed, host=host), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary).resolve()
                output, engine, identity = self._fixture(root)
                with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", host), \
                        mock.patch("tools.testqueue.common.enabled", return_value=managed), mock.patch.object(runner, "run_checked") as checked:
                    with self.assertRaisesRegex(ValueError, "prepared import cache"):
                        runner.freeze_inputs(output, identity, engine=engine)
                checked.assert_not_called()
                self.assertFalse((output / "snapshot.json").exists())


if __name__ == "__main__":
    unittest.main()
