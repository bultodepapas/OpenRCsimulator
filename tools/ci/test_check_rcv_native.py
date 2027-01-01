"""Exercise native-check orchestration with a disposable fake Godot process."""
from __future__ import annotations

import hashlib
import contextlib
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

import check_rcv_native


class NativeImportPolicy(unittest.TestCase):
    def test_cold_import_budget_does_not_change_native_checks(self):
        for host, timeout in (("linux", 600), ("win32", 1800)):
            with self.subTest(host=host), tempfile.TemporaryDirectory(prefix="openrc-rcv-policy-") as directory:
                root = Path(directory)
                calls = []

                def record(command, out, *, label, timeout, required=None):
                    calls.append((label, command, timeout, required))
                    log = root / f"{label}.log"
                    log.write_text("fixture.version\n", encoding="utf-8")
                    return {"ok": True, "log": str(log)}

                with mock.patch.object(check_rcv_native, "check_editor", return_value="fixture.version") as identity, \
                     mock.patch.object(check_rcv_native, "_check", side_effect=record):
                    self.assertTrue(check_rcv_native.run(root, root / "engine", root / "checks",
                                                        host=host, import_timeout=timeout))
                by_label = {label: (command, budget, required) for label, command, budget, required in calls}
                self.assertEqual(identity.call_count, 2)
                self.assertEqual(by_label["rcv-editor-version"][1:], (30, ["fixture.version"]))
                self.assertEqual(by_label["rcv-native-import"][1], timeout)
                self.assertEqual("--verbose" in by_label["rcv-native-import"][0], host == "win32")
                self.assertEqual(by_label["rcv-native-transport"][0][-2:], ["--", "--require-native"])
                for label, _, *markers in check_rcv_native.CASES:
                    self.assertEqual(by_label[label][1:], (600, markers))
                    self.assertNotIn("--verbose", by_label[label][0])

    def test_failed_import_still_prevents_native_checks(self):
        with tempfile.TemporaryDirectory(prefix="openrc-rcv-policy-") as directory:
            root = Path(directory)
            labels = []

            def record(command, out, *, label, timeout, required=None):
                labels.append(label)
                log = root / f"{label}.log"
                log.write_text("fixture.version\n", encoding="utf-8")
                return {"ok": label != "rcv-native-import", "log": str(log)}

            with mock.patch.object(check_rcv_native, "check_editor", return_value="fixture.version"), \
                 mock.patch.object(check_rcv_native, "_check", side_effect=record):
                self.assertFalse(check_rcv_native.run(root, root / "engine", root / "checks",
                                                     host="win32", import_timeout=1800))
            self.assertEqual(labels, ["rcv-editor-version", "rcv-native-import"])

    def test_import_budget_is_bounded_and_cli_forwards_it(self):
        with tempfile.TemporaryDirectory(prefix="openrc-rcv-policy-") as directory:
            root = Path(directory)
            for invalid in (0, -1, 1801, True, 1.5):
                with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                    check_rcv_native.run(root, root / "engine", root / "checks", import_timeout=invalid)
                self.assertFalse((root / "checks").exists())
            with mock.patch.object(sys, "argv", ["check_rcv_native.py", "--godot", "engine", "--out-dir", "out",
                                                   "--import-timeout", "1800"]), \
                 mock.patch.object(check_rcv_native, "run", return_value=True) as run:
                self.assertEqual(check_rcv_native.main(), 0)
                self.assertEqual(run.call_args.kwargs["import_timeout"], 1800)


@unittest.skipIf(os.name == "nt", "executable fixture uses a POSIX shebang")
class NativeChecks(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-rcv-native-check-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / "app").mkdir()
        lock = self.root / "research/rc-monster-truck/native/toolchain-lock.json"
        lock.parent.mkdir(parents=True)
        lock.write_text(json.dumps({"godot": {"version": "4.8.beta2.official.fixture"}}))
        self.engine = self.root / "fake-godot"
        self.engine.write_text(
            "#!/usr/bin/env python3\n"
            "import os, sys\n"
            "mode = os.environ.get('RCV_FIXTURE_MODE', '')\n"
            "if '--version' in sys.argv:\n"
            "    print('wrong.version' if mode == 'wrong_version' else '4.8.beta2.official.fixture')\n"
            "elif '--import' in sys.argv:\n"
            "    print('SCRIPT ERROR: import failed' if mode == 'bad_import' else 'import complete')\n"
            "elif 'res://tests/test_rcv_native_steps.gd' in sys.argv:\n"
            "    print('RCV_NEVE_NATIVE verdict=' + ('legacy_reference' if mode == 'legacy_tracks' else 'pass'))\n"
            "    print('SKIP native steps' if mode == 'skip_steps' else 'RCV_NATIVE_STEPS verdict=pass')\n"
            "elif 'res://tests/test_rcv_session.gd' in sys.argv:\n"
            "    print('SKIP native Session backend-switch guard' if mode == 'skip_session' else 'RCV_NATIVE_SESSION_GUARDS verdict=pass')\n"
            "    if mode == 'session_error': print('SCRIPT ERROR: failed assertion')\n"
            "elif 'res://tests/test_rcv_vehicle_dynamics.gd' in sys.argv:\n"
            "    print('SKIP native/reference trajectory comparison' if mode == 'skip_trajectory' else 'RCV_NATIVE_TRAJECTORY verdict=pass')\n"
            "    if mode == 'trajectory_exit': sys.exit(3)\n"
            "    if mode == 'mutate_editor':\n"
            "        with open(__file__, 'a', encoding='utf-8') as file: file.write('# changed during run\\n')\n"
            "elif 'res://tests/test_rcv_surface_transport.gd' in sys.argv:\n"
            "    if sys.argv[-2:] != ['--', '--require-native']: sys.exit(2)\n"
            "    print('RCV-33 transport failures=0 native steps=' + ('0' if mode == 'reference_transport' else '960'))\n"
            "else:\n"
            "    sys.exit(2)\n",
            encoding="utf-8",
        )
        self.engine.chmod(0o755)
        digest = hashlib.sha512(self.engine.read_bytes()).hexdigest()
        (self.root / "app/get-godot.sh").write_text(
            "VERSION=4.8-beta2\nENGINE_VERSION=4.8.beta2.official.fixture\n"
            f"    BINARY_SHA512=({digest})\n"
            f"    BINARY_SHA512=({digest} {digest})\n",
            encoding="utf-8",
        )
        self.out = self.root / "checks"

    def run_case(self, mode: str = "") -> bool:
        with mock.patch.dict(os.environ, {"RCV_FIXTURE_MODE": mode}), \
             contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return check_rcv_native.run(self.root, self.engine, self.out, host="linux")

    def reports(self) -> dict:
        result = {}
        for path in self.out.glob("*/report.json"):
            report = json.loads(path.read_text(encoding="utf-8"))
            result[report["label"]] = report
        return result

    def test_success_requires_all_markers_and_retains_each_report(self):
        self.assertTrue(self.run_case())
        reports = self.reports()
        self.assertEqual(set(reports), {"rcv-editor-version", "rcv-native-import", "rcv-native-steps",
                                        "rcv-native-session", "rcv-native-trajectory", "rcv-native-transport"})
        self.assertTrue(all(report["ok"] and Path(report["log"]).is_file() for report in reports.values()))
        self.assertEqual(reports["rcv-native-steps"]["required_text"],
                         ["RCV_NATIVE_STEPS verdict=pass", "RCV_NEVE_NATIVE verdict=pass"])
        self.assertEqual(reports["rcv-native-session"]["required_text"], ["RCV_NATIVE_SESSION_GUARDS verdict=pass"])
        self.assertEqual(reports["rcv-native-trajectory"]["required_text"], ["RCV_NATIVE_TRAJECTORY verdict=pass"])
        self.assertEqual(reports["rcv-native-transport"]["required_text"], ["RCV-33 transport failures=0 native steps=960"])

    def test_any_native_skip_fails_despite_zero_exit(self):
        for mode, label in (("skip_steps", "rcv-native-steps"), ("legacy_tracks", "rcv-native-steps"),
                            ("skip_session", "rcv-native-session"), ("skip_trajectory", "rcv-native-trajectory"),
                            ("reference_transport", "rcv-native-transport")):
            with self.subTest(mode=mode):
                self.out = self.root / mode
                self.assertFalse(self.run_case(mode))
                report = self.reports()[label]
                self.assertEqual(report["reason"], "missing_required_text")
                self.assertEqual(report["process_exit"], 0)

    def test_diagnostic_and_nonzero_exit_fail_even_with_marker(self):
        for mode, label, reason in (("session_error", "rcv-native-session", "engine_error"),
                                    ("trajectory_exit", "rcv-native-trajectory", "process_exit")):
            with self.subTest(mode=mode):
                self.out = self.root / mode
                self.assertFalse(self.run_case(mode))
                self.assertEqual(self.reports()[label]["reason"], reason)

    def test_import_diagnostic_stops_test_launches(self):
        self.assertFalse(self.run_case("bad_import"))
        reports = self.reports()
        self.assertEqual(set(reports), {"rcv-editor-version", "rcv-native-import"})
        self.assertEqual(reports["rcv-native-import"]["reason"], "engine_error")

    def test_wrong_version_and_changed_editor_are_rejected(self):
        self.assertFalse(self.run_case("wrong_version"))
        self.assertEqual(self.reports()["rcv-editor-version"]["reason"], "missing_required_text")
        self.out = self.root / "changed-editor"
        self.engine.write_text(self.engine.read_text() + "# changed\n")
        self.assertFalse(self.run_case())
        self.assertIn("differs from the pinned editor", (self.out / "failure.txt").read_text())
        self.assertEqual(self.reports(), {})

    def test_editor_change_during_checks_fails_after_all_cases(self):
        self.assertFalse(self.run_case("mutate_editor"))
        self.assertTrue(self.reports()["rcv-native-session"]["ok"])
        self.assertTrue(self.reports()["rcv-native-trajectory"]["ok"])
        self.assertIn("differs from the pinned editor", (self.out / "failure.txt").read_text())

    def test_existing_evidence_directory_is_not_reused(self):
        self.out.mkdir()
        retained = self.out / "retained.txt"
        retained.write_text("earlier result")
        with self.assertRaises(FileExistsError):
            self.run_case()
        self.assertEqual(retained.read_text(), "earlier result")

    def test_windows_console_and_gui_are_both_checked(self):
        gui = self.root / "Godot_v4.8-beta2_win64.exe"
        gui.write_bytes(self.engine.read_bytes())
        self.assertEqual(check_rcv_native.check_editor(self.root, self.engine, "win32"), "4.8.beta2.official.fixture")
        gui.write_bytes(b"changed GUI binary")
        with self.assertRaisesRegex(ValueError, "differs from the pinned editor"):
            check_rcv_native.check_editor(self.root, self.engine, "win32")


if __name__ == "__main__":
    unittest.main()
