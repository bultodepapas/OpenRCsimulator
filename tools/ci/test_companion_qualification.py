"""Regression coverage for automatic AFC-02 admission, without an engine or a write to the checkout."""
from __future__ import annotations

import contextlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.companions import qualify as afc
from tools.ci import source_guards as guard

MAIN = "app/main.gd"
APP_ROOT = "app/app_root.gd"


class AutomaticQualificationTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for path in (guard.MANIFEST, guard.PROFILE, afc.RECORD,
                     *(guard.safe_resource(name) for name in guard.owner_paths(ROOT))):
            (self.root / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / path, self.root / path)
        for directory in ("sim", "failures", "physics"):
            (self.root / "app" / directory).mkdir()
        self.write("app/sim/step.gd", "extends Node\n")
        self.write(MAIN, "extends Node\nfunc _start_companions():\n\treturn true\n")
        self.write(APP_ROOT, "extends Node\nfunc launch():\n\tstart_companions()\n")
        manifest = guard.load_json(self.root / guard.MANIFEST)
        for resource in manifest["sources"]:
            manifest["sources"][resource] = guard.actual_digest(self.root, guard.safe_resource(resource), afc=True)
        self.write(guard.MANIFEST, json.dumps(manifest))
        profile = guard.load_json(self.root / guard.PROFILE)
        profile["behavior_manifest"]["sha256"] = guard.actual_digest(self.root, guard.MANIFEST, afc=True)
        profile["solver"]["sha256"] = guard.solver_digest(self.root)
        self.write(guard.PROFILE, json.dumps(profile))
        self.record = guard.load_json(self.root / afc.RECORD)
        self.record["accepted"]["solver_sha256"] = profile["solver"]["sha256"]
        self.write(afc.RECORD, json.dumps(self.record))
        self.original = {p: (self.root / p).read_bytes() for p in (guard.MANIFEST, guard.PROFILE, afc.RECORD)}
        self.baseline = {p: (self.root / p).read_bytes() for p in (MAIN, APP_ROOT)}

    def write(self, path, value):
        (self.root / path).write_bytes(value.encode())

    def change(self, path):
        with (self.root / path).open("ab") as stream:
            stream.write(b"# unrelated change\n")

    def check_shell(self, changed):
        def show(command, cwd):
            self.assertEqual(cwd, self.root)
            if command[1] == "log":
                return b""
            self.assertEqual(command[:2], ["git", "show"])
            rev, path = command[2].split(":")
            self.assertEqual(rev, self.record["accepted"]["rev"])
            return self.baseline[path]
        with mock.patch.object(subprocess, "check_output", side_effect=show):
            afc.check_shell(self.root, self.record, changed)

    def receive(self, value):
        with mock.patch.object(afc, "ROOT", self.root), mock.patch.object(sys, "argv", ["qualify.py", "--receive"]), \
                mock.patch.dict(os.environ, OPENRC_COMPANION_BINDING=value), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return afc.main()

    def test_current_checkout_has_no_engine_or_history_dependency(self):
        with mock.patch.object(afc, "ROOT", self.root), mock.patch.object(sys, "argv", ["qualify.py"]), \
                mock.patch.dict(os.environ, GITHUB_OUTPUT=str(self.root / "output")), \
                mock.patch.object(afc.rebind, "default_godot", side_effect=AssertionError):
            self.assertEqual(afc.main(), 0)
        self.assertEqual((self.root / "output").read_text(), "binding=current\n")
        self.assertEqual(self.receive("current"), 0)
        self.assertNotEqual(self.receive(""), 0)
        self.assertFalse((self.root / guard.BINDING).exists())

    def test_both_shell_files_are_exactly_bound_and_rechecked_in_shallow_consumers(self):
        for path in (MAIN, APP_ROOT):
            self.change(path)
        pins, changed = afc.plan(self.root)
        self.assertCountEqual(changed, guard.SHELL)
        self.check_shell(changed)
        with mock.patch.object(afc, "check_shell"), mock.patch.object(afc.rebind, "validate_engine"), \
                mock.patch.object(afc, "check_solver", side_effect=AssertionError), \
                mock.patch.object(afc, "check_candidate") as candidate:
            afc.qualify(self.root, pins, changed, "editor", self.root)
            candidate.assert_called_once()
        self.assertEqual(guard.inspect_afc(self.root), ([], []))
        self.assertEqual(afc.plan(self.root), (pins, changed))
        self.assertEqual(self.original, {p: (self.root / p).read_bytes() for p in self.original})
        (self.root / guard.BINDING).unlink()
        value = afc.encode(pins).decode().strip()
        self.assertNotEqual(self.receive("current"), 0)
        self.assertNotEqual(self.receive(value + "x"), 0)
        self.assertEqual(self.receive(value), 0)
        self.change(MAIN)
        self.assertNotEqual(self.receive(value), 0)
        self.assertEqual([row.path for row in guard.inspect_afc(self.root)[0]], ["res://main.gd"])

    def test_separate_shell_renewal_uses_the_commit_that_introduced_the_pin(self):
        self.change(MAIN)
        _, changed = afc.plan(self.root)
        rev = "e" * 40
        with mock.patch.object(subprocess, "check_output", side_effect=[b"old", rev.encode(), self.baseline[MAIN]]) as git:
            afc.check_shell(self.root, self.record, changed)
        self.assertEqual(git.call_args_list[-2].args[0][1], "log")
        self.assertEqual(git.call_args.args[0], ["git", "show", f"{rev}:{MAIN}"])

    def test_direct_integration_changes_and_wrong_shell_history_require_review(self):
        for path, text in [(MAIN, "extends Node\nfunc _start_companions():\n\treturn false\n"),
                           (APP_ROOT, "extends Node\nfunc launch():\n\tpass\n")]:
            with self.subTest(path=path):
                self.write(path, text)
                with self.assertRaisesRegex(ValueError, "changed companion integration"):
                    self.check_shell(afc.plan(self.root)[1])
                (self.root / path).write_bytes(self.baseline[path])
        self.change(MAIN)
        self.baseline[MAIN] += b"# other baseline\n"
        with self.assertRaisesRegex(ValueError, "baseline"):
            self.check_shell(afc.plan(self.root)[1])

    def test_unreviewed_or_ambiguous_inputs_never_issue_a_binding(self):
        self.change(MAIN)
        for name in ("app/ai/companions/manager.gd", guard.LOADER, guard.PARSER, guard.MANIFEST, MAIN):
            path = self.root / name
            original = path.read_bytes()
            with self.subTest(name=name):
                path.write_bytes(b"\r" if name == MAIN else original + b"\n")
                with self.assertRaises(ValueError):
                    afc.plan(self.root)
                path.write_bytes(original)
        self.record["accepted"]["solver_sha256"] = "1" * 64
        self.write(afc.RECORD, json.dumps(self.record))
        with self.assertRaisesRegex(ValueError, "inconsistent"):
            afc.plan(self.root)

    def test_invalid_binding_shape_and_profile_mismatch_refuse(self):
        self.change(APP_ROOT)
        pins, _ = afc.plan(self.root)
        for invalid in ({**pins, "other": "0" * 64}, {**pins, "solver_sha256": "A" * 64},
                        {**pins, "profile_sha256": "0" * 64}, {}):
            self.write(guard.BINDING, json.dumps(invalid))
            findings, _ = guard.inspect_afc(self.root)
            self.assertTrue(any(item.path == guard.BINDING and item.proven for item in findings))
        afc.publish(self.root, pins)
        self.change("app/ai/companions/agent.gd")
        self.assertTrue(any(item.proven for item in guard.inspect_afc(self.root)[0]))

    def test_mixed_drift_requires_replay_then_checked_launch_then_an_unchanged_tree(self):
        self.change("app/sim/step.gd")
        self.change(MAIN)
        pins, changed = afc.plan(self.root)
        self.assertCountEqual(changed, [guard.SOLVER_PIN, "res://main.gd"])
        with mock.patch.object(afc, "check_shell"), mock.patch.object(afc.rebind, "validate_engine"), \
                mock.patch.object(afc, "check_solver") as solver, mock.patch.object(afc, "check_candidate") as candidate:
            for failure in (solver, candidate):
                failure.side_effect = subprocess.CalledProcessError(1, "probe")
                with self.assertRaises(subprocess.CalledProcessError):
                    afc.qualify(self.root, pins, changed, "editor", self.root)
                if failure is solver:
                    candidate.assert_not_called()
                failure.side_effect = None
                self.assertFalse((self.root / guard.BINDING).exists())
            candidate.side_effect = lambda *_: self.change(APP_ROOT)
            with self.assertRaisesRegex(ValueError, "inputs changed"):
                afc.qualify(self.root, pins, changed, "editor", self.root)
            self.assertFalse((self.root / guard.BINDING).exists())

    @unittest.skipUnless(os.name == "posix", "shared asset directories require POSIX")
    def test_disposable_app_only_shares_the_two_asset_directories(self):
        app = self.root / "app"
        for name in ("assets", ".godot/imported"):
            (app / name).mkdir(parents=True)
        self.write(guard.BINDING, "stale")
        candidate = self.root / "disposable"
        afc.rebind.copy_check_app(app, candidate)
        for name in ("assets", ".godot/imported"):
            self.assertTrue((candidate / name).samefile(app / name))
        self.assertFalse((candidate / "main.gd").samefile(app / "main.gd"))
        self.assertFalse((candidate / "data/ai/companions/source-binding.json").exists())
        with self.assertRaises(afc.rebind.SetupError):
            afc.rebind.build_baseline(candidate, "HEAD", [], "full", copy_mode="shared-assets")

    def test_solver_only_requires_every_recorded_replay(self):
        self.change("app/sim/step.gd")
        pins, changed = afc.plan(self.root)
        self.assertEqual(changed, [guard.SOLVER_PIN])
        rows = [dict(tape=tape, identical=True, rows=2881, base_csv_sha256="a"*64, head_csv_sha256="a"*64,
                     orfl_sha256=self.record.get("tape_identities", {}).get(tape, {}).get("orfl_sha256")
                     or afc.rebind.sha256_file(ROOT / tape)) for tape in self.record["tapes"]]
        report = dict(format=afc.rebind.RECEIPT_FORMAT, candidate_aircraft=self.record["candidate_aircraft"],
                      accepted_before=self.record["accepted"], current_solver_sha256=pins["solver_sha256"],
                      identical=True, tapes=rows)
        with mock.patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as replay:
            self.write("replay.json", json.dumps(report))
            afc.check_solver(self.root, self.record, pins, "engine", self.root)
            command = replay.call_args.args[0]
            self.assertNotIn("--accept", command)
            self.assertNotIn("full", command)
            for bad in (rows[:-1], [rows[0]] * len(rows), [dict(rows[0], head_csv_sha256="b"*64), *rows[1:]]):
                self.write("replay.json", json.dumps(dict(report, tapes=bad)))
                with self.assertRaises(ValueError):
                    afc.check_solver(self.root, self.record, pins, "engine", self.root)

    def test_only_an_incompatible_baseline_can_retry_with_the_full_app(self):
        self.change("app/sim/step.gd")
        pins, _ = afc.plan(self.root)
        self.write("new.orfl", "raw tape")
        record = dict(self.record, tapes=["new.orfl"], tape_identities={})
        row = dict(tape="new.orfl", identical=True, rows=10, base_csv_sha256="1"*64, head_csv_sha256="1"*64,
                   orfl_sha256=afc.rebind.sha256_file(self.root / "new.orfl"))
        report = dict(format=afc.rebind.RECEIPT_FORMAT, candidate_aircraft=record["candidate_aircraft"],
                      accepted_before=record["accepted"], current_solver_sha256=pins["solver_sha256"],
                      identical=True, tapes=[row])
        self.write("replay.json", json.dumps(report))
        with mock.patch.object(afc.rebind, "ROOT", self.root), contextlib.redirect_stderr(io.StringIO()):
            for code, error in [(1, "changed flight"), (2, "in head failed: Compilation failed"),
                                (2, "in base failed: missing tape"), (2, "in base failed: Compilation failed")]:
                with self.subTest(error=error), mock.patch.object(subprocess, "run") as replay:
                    replay.return_value = subprocess.CompletedProcess([], code, stderr=error)
                    if error == "in base failed: Compilation failed":
                        afc.check_solver(self.root, record, pins, "engine", self.root)
                        self.assertEqual(replay.call_args.args[0][-2:], ["--baseline", "full"])
                        self.assertTrue(replay.call_args.kwargs["check"])
                    else:
                        with self.assertRaises(subprocess.CalledProcessError):
                            afc.check_solver(self.root, record, pins, "engine", self.root)
                        replay.assert_called_once()

    def test_workflow_passes_checked_result_to_each_app_and_export_checkout(self):
        workflow = (ROOT / ".github/workflows/ci.yml").read_text()
        jobs = dict(re.findall(r"^  ([\w-]+):\n(.*?)(?=^  [\w-]+:|\Z)", workflow, re.M | re.S))
        scope = jobs["scope"]
        self.assertIn("fetch-depth: 0", scope)
        self.assertLess(scope.index("qualify.py --output"), scope.index("source_guards.py --enforce"))
        self.assertIn("steps.companions.outputs.binding", scope)
        for job in ("app", "visuals", "visual-groups", "vulkan-captures", "export"):
            self.assertIn("needs.scope.outputs.companion_binding", jobs[job])
            self.assertLess(jobs[job].index("actions/checkout"), jobs[job].index("qualify.py --receive"))
