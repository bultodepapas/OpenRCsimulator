"""Flight-card input identity and publication of shared process results."""
import hashlib
import contextlib
import io
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import types
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SPEC = importlib.util.spec_from_file_location("flight_card_runner", HERE / "run.py")
RUNNER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RUNNER)


def profile_for(aircraft, args):
    names = next((arg[7:].split(",") for arg in args if arg.startswith("--only=")), RUNNER.card_tests())
    backend = next((arg.split("=", 1)[1] for arg in args if arg.startswith("--physics-backend=")), "gdscript_reference")
    actual = {"backend": backend}
    if backend == "native":
        actual.update(backend_version="test", abi_version=2,
                      binary_sha256="a" * 64, source_sha256="b" * 64, lock_sha256="c" * 64)
    return {"format": RUNNER.card_version(), "aircraft": aircraft,
            "results": {name: {"valid": True, "accepted_ticks": 1} for name in names},
            "backend": {"requested": backend, "actual": actual, "accepted_ticks": len(names),
                        "native_ticks": len(names) if backend == "native" else 0}}


class InputIdentityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        (ROOT / "tmp").mkdir(exist_ok=True)

    def run_card(self, change_file=False, omit_identity=False, options=(), mutate=None):
        with tempfile.TemporaryDirectory(prefix="ft-input-", dir=ROOT / "tmp") as folder:
            directory = Path(folder).resolve()
            self.assertEqual(directory.parent, (ROOT / "tmp").resolve())
            source = directory / "candidate.json"
            source.write_text('{"id":"plane","version":1}', encoding="utf-8")
            loaded_hash = hashlib.sha256(source.read_bytes()).hexdigest()
            output = directory / "out"

            def engine(_binary, _args, _timeout):
                if "--physics-backend" in options:
                    self.assertIn("--physics-backend=" + options[options.index("--physics-backend") + 1], _args)
                else:
                    self.assertFalse(any(arg.startswith("--physics-backend=") for arg in _args))
                target = output / "plane"
                target.mkdir(parents=True)
                profile = profile_for("plane", _args)
                if mutate:
                    mutate(profile)
                if not omit_identity:
                    profile["aircraft_input_sha256"] = loaded_hash
                (target / "profile.json").write_text(json.dumps(profile), encoding="utf-8")
                if change_file:
                    source.write_text('{"id":"plane","version":2}', encoding="utf-8")
                return subprocess.CompletedProcess([], 0, "probe completed\n", "")

            summarizer = types.SimpleNamespace(main_with=lambda *_: None)
            args = ["run.py", "--out", str(output), "--aircraft", "plane", "--data", str(source), *options]
            with mock.patch.object(sys, "argv", args), \
                    mock.patch.object(RUNNER, "find_godot", return_value="test-engine"), \
                    mock.patch.object(RUNNER, "data_paths", return_value={"plane": source}), \
                    mock.patch.object(RUNNER, "godot", side_effect=engine), \
                    mock.patch.object(RUNNER, "git", return_value="source-snapshot"), \
                    mock.patch.object(RUNNER.subprocess, "run", return_value=types.SimpleNamespace(stdout="test-engine")), \
                    mock.patch.dict(sys.modules, {"summarize": summarizer}), \
                    contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit) as result:
                    RUNNER.main()
            report = json.loads((output / "run.json").read_text())["aircraft"]["plane"]
            log = (output / "plane/run.log").read_text()
            return result.exception.code, report, loaded_hash, log

    def test_unchanged_input_is_reported_as_loaded(self):
        code, report, digest, _ = self.run_card()
        self.assertEqual(code, 0)
        self.assertEqual(report["data_sha256"], digest)
        self.assertTrue(report["data_identity_matches"])
        self.assertEqual(self.run_card(options=["--physics-backend", "gdscript_reference"])[0], 0)

    def test_rewrite_during_child_run_cannot_claim_the_new_bytes(self):
        code, report, digest, log = self.run_card(change_file=True)
        self.assertEqual(code, 1)
        self.assertEqual(report["exit"], "data_identity_mismatch")
        self.assertEqual(report["data_sha256"], digest)
        self.assertNotEqual(report["data_file_sha256_after"], digest)
        self.assertIn("loaded input identity", log)

    def test_missing_loaded_identity_is_not_credited(self):
        code, report, _, _ = self.run_card(omit_identity=True)
        self.assertEqual(code, 1)
        self.assertFalse(report["data_identity_matches"])

    def test_duplicate_ids_are_refused_before_launch(self):
        with mock.patch.object(sys, "argv", ["run.py", "--out", "unused", "--aircraft", "plane,plane"]), \
                mock.patch.object(RUNNER, "godot") as engine, \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as result:
            RUNNER.main()
        self.assertEqual(result.exception.code, 2)
        engine.assert_not_called()

    def test_native_data_override_requires_the_full_requested_coverage(self):
        options = ["--physics-backend", "native", "--only", "roll_rate"]
        code, report, _, _ = self.run_card(options=options)
        self.assertEqual(code, 0)
        self.assertEqual(report["backend"]["native_ticks"], 1)
        for change in (lambda p: p["backend"]["actual"].update(backend="gdscript_reference"),
                       lambda p: p["backend"]["actual"].pop("binary_sha256"),
                       lambda p: p["backend"]["actual"].pop("abi_version"),
                       lambda p: p["backend"].update(native_ticks=0),
                       lambda p: p["backend"].update(accepted_ticks=True),
                       lambda p: p.update(aircraft="different"),
                       lambda p: p["results"].clear()):
            self.assertEqual(self.run_card(options=options, mutate=change)[0], 1)

    def test_only_static_or_unsuccessful_cases_can_report_no_flight(self):
        def no_steps(profile):
            profile["backend"].update(native_ticks=0, accepted_ticks=0)
            for result in profile["results"].values():
                result["accepted_ticks"] = 0

        for name, expected in (("trim_sweep,modes,aero_sweep", 0), ("rudder_step", 1)):
            options = ["--physics-backend", "native", "--only", name]
            self.assertEqual(self.run_card(options=options, mutate=no_steps)[0], expected)

        def skipped(profile):
            no_steps(profile)
            profile["results"]["takeoff"].update(valid=False, skipped=True)

        self.assertEqual(self.run_card(options=["--only", "takeoff"], mutate=skipped)[0], 0)

    def test_battery_choice_names_the_pack_data_and_never_replaces_a_candidate(self):
        ideal, pack = RUNNER.data_paths(), RUNNER.data_paths("pack")
        self.assertEqual(ideal.keys(), pack.keys())
        moved = {a for a in ideal if ideal[a] != pack[a]}
        self.assertIn("extra-300-electric", moved)
        self.assertNotIn("jensen-das-ugly-stik-60", moved)
        for aircraft in moved:
            data = json.loads(pack[aircraft].read_text(encoding="utf-8"))
            self.assertTrue(pack[aircraft].is_file() and data["id"] == aircraft, aircraft)
        with mock.patch.object(sys, "argv", ["run.py", "--out", "unused", "--aircraft", "plane", "--data", "x.json", "--battery", "pack"]), \
                mock.patch.object(RUNNER, "godot") as engine, contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as result:
            RUNNER.main()
        self.assertEqual(result.exception.code, 2)
        engine.assert_not_called()

    def test_source_commit_is_refused_where_git_knows_better(self):
        with mock.patch.object(sys, "argv", ["run.py", "--out", "unused", "--source-commit", "abc"]), \
                mock.patch.object(RUNNER, "git", return_value="real"), mock.patch.object(RUNNER, "godot") as engine, \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as result:
            RUNNER.main()
        self.assertEqual(result.exception.code, 2)
        engine.assert_not_called()

    def test_unknown_test_and_partial_listing_cannot_start_a_card(self):
        with tempfile.TemporaryDirectory() as folder:
            for extra in (["--only", "rudder_typo"], []):
                listing = subprocess.CompletedProcess([], 0, "FT-AIRCRAFT plane\n", "SCRIPT ERROR: failed\n")
                with mock.patch.object(sys, "argv", ["run.py", "--out", folder, *extra]), \
                        mock.patch.object(RUNNER, "find_godot", return_value="test-engine"), \
                        mock.patch.object(RUNNER, "godot", return_value=listing) as engine, \
                        contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                    RUNNER.main()
                self.assertEqual(engine.call_count, 0 if extra else 1)

    def test_old_profile_is_preserved_and_never_summarized(self):
        with tempfile.TemporaryDirectory(prefix="ft-stale-", dir=ROOT / "tmp") as folder:
            directory = Path(folder).resolve()
            self.assertEqual(directory.parent, (ROOT / "tmp").resolve())
            profile = directory / "plane/profile.json"
            profile.parent.mkdir()
            profile.write_text('{"old":true}', encoding="utf-8")
            with mock.patch.object(sys, "argv", ["run.py", "--out", folder, "--aircraft", "plane"]), \
                    mock.patch.object(RUNNER, "find_godot", return_value="test-engine"), \
                    mock.patch.object(RUNNER, "godot") as engine, \
                    contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as result:
                RUNNER.main()
            self.assertEqual(result.exception.code, 2)
            engine.assert_not_called()
            self.assertEqual(profile.read_text(), '{"old":true}')
            self.assertFalse((directory / "summary.md").exists())


class BatchTests(unittest.TestCase):
    def exercise(self, fault=None, options=None, expected_size=2, catalog=False):
        # The last aircraft is a fresh child after the shared process, including on failure.
        aircraft = ["alpha", "bravo", "charlie"]
        if catalog:
            aircraft += ["delta", "echo", "foxtrot", "golf", "hotel", "india"]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            output = root / "out"
            paths = {a: root / (a + ".json") for a in aircraft}
            for a, path in paths.items():
                path.write_bytes(a.encode())
            summarize = mock.Mock()

            def engine(_binary, args, _timeout):
                if args == ["--list"]:
                    listing = "".join(f"FT-AIRCRAFT {a}\n" for a in aircraft)
                    return subprocess.CompletedProcess([], 0, listing, "")
                selection, dest = args[:2]
                batch = selection.startswith("--batch=")
                ids = selection.split("=", 1)[1].split(",")
                receipts = []
                for a in ids:
                    folder = Path(dest.removeprefix("--out=")) / a
                    folder.mkdir(parents=True, exist_ok=True)
                    digest = hashlib.sha256(paths[a].read_bytes()).hexdigest()
                    report = profile_for(a, args)
                    report["aircraft_input_sha256"] = digest
                    profile = folder / "profile.json"
                    profile.write_text(json.dumps(report))
                    receipts.append(f"FT-BATCH-DONE {a} 1000")
                    if batch and fault == "timeout":
                        raise subprocess.TimeoutExpired("godot", 1, output=receipts[0].encode(), stderr=b"timed out")
                    if a == "bravo" and fault == "identity":
                        paths[a].write_bytes(b"changed")
                    if a == "bravo" and fault == "truncated":
                        profile.write_text("{")
                if batch and fault == "missing":
                    receipts.pop()
                if batch and fault == "duplicate":
                    receipts.append(receipts[-1])
                if batch and fault == "reordered":
                    receipts.reverse()
                error = ""
                if "alpha" in ids and (fault == "retry_fails" or (fault == "diagnostic" and batch)):
                    error = "SCRIPT ERROR: interrupted card\n"
                return subprocess.CompletedProcess([], 0, "\n".join(receipts) + "\n", error)

            args = ["run.py", "--out", str(output), "--aircraft", "all" if catalog else ",".join(aircraft),
                    "--jobs", "4" if catalog else "1"]
            args += options if options is not None else ["--batch-size", "2"]
            with mock.patch.object(sys, "argv", args), mock.patch.object(RUNNER, "APP", RUNNER.APP), \
                    mock.patch.object(RUNNER, "find_godot", return_value="test-engine"), \
                    mock.patch.object(RUNNER, "data_paths", return_value=paths), \
                    mock.patch.object(RUNNER, "godot", side_effect=engine), \
                    mock.patch.object(RUNNER, "git", return_value=""), \
                    mock.patch.object(RUNNER.subprocess, "run", return_value=types.SimpleNamespace(stdout="test-engine")), \
                    mock.patch.dict(sys.modules, {"summarize": summarize}), \
                    contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as result:
                RUNNER.main()
            record = json.loads((output / "run.json").read_text())
            self.assertEqual(list(record["aircraft"]), aircraft)
            self.assertEqual(record["batch_size"], expected_size)
            groups = [aircraft[i:i + expected_size] for i in range(0, len(aircraft), expected_size)]
            retried = catalog and fault in ("diagnostic", "retry_fails")
            if retried:
                groups += [["alpha"], ["bravo"]]
            self.assertEqual([p["aircraft"] for p in record["processes"]], groups)
            self.assertEqual(result.exception.code, int(fault is not None))
            expected = ["charlie"]
            if fault == "retry_fails":
                expected = aircraft[1:]
            elif fault is None or retried:
                expected = aircraft
            elif fault in ("identity", "truncated"):
                expected = [a for a in aircraft if a != "bravo"]
            summarize.main_with.assert_called_once_with(output, expected)
            self.assertEqual([a for a in aircraft if (output / a / "profile.json").is_file()], expected)
            self.assertEqual(record["aircraft"]["charlie"]["exit"], 0)
            if retried:
                self.assertGreater(record["processes"][0]["script_errors"], 0)
                self.assertTrue((output / ".batch-alpha" / "alpha" / "profile.json").is_file())
                if fault == "retry_fails":
                    self.assertTrue((output / ".retry-alpha" / "alpha" / "profile.json").is_file())
                    self.assertIn("Rejected artifacts", (output / "alpha/run.log").read_text())
            elif fault:
                rejected = "bravo" if "alpha" in expected else "alpha"
                self.assertTrue((output / ".batch-alpha" / rejected / "profile.json").exists())
                self.assertIn("Rejected artifacts", (output / rejected / "run.log").read_text())
            else:
                self.assertFalse((output / ".batch-alpha").exists())
            if fault == "timeout":
                self.assertIn("timed out", (output / "batch-alpha.log").read_text())

    def test_shared_process_and_singleton_merge_in_request_order(self):
        self.exercise()

    def test_default_only_groups_the_qualified_short_card(self):
        options = ["--only", "rudder_step"]
        self.exercise(options=options, catalog=True)
        self.exercise(options=options, expected_size=1)
        for extra in (["--batch-size", "1"], ["--jobs", "2"], ["--timeout", "3600"], ["--diagnostics"], ["--full-traces"], ["--app", "."]):
            with self.subTest(extra=extra):
                self.exercise(options=options + extra, expected_size=1, catalog=True)
        self.exercise(options=["--only", "rudder_step,vmax"], expected_size=1, catalog=True)
        self.exercise(options=[], expected_size=1, catalog=True)

    def test_automatic_batch_failure_recovers_individual_profiles_and_reports_failure(self):
        for fault in ("diagnostic", "retry_fails"):
            with self.subTest(fault=fault):
                self.exercise(fault=fault, options=["--only", "rudder_step"], catalog=True)

    def test_invalid_individual_profile_stays_rejected_in_auto_mode(self):
        for fault in ("identity", "truncated"):
            with self.subTest(fault=fault):
                self.exercise(fault=fault, options=["--only", "rudder_step"], catalog=True)

    def test_invalid_receipts_and_partial_outputs(self):
        for fault in ("missing", "duplicate", "reordered", "timeout", "diagnostic", "identity", "truncated"):
            with self.subTest(fault=fault):
                self.exercise(fault)


if __name__ == "__main__":
    unittest.main()
