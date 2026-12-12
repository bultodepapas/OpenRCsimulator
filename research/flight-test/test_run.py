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


class InputIdentityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        (ROOT / "tmp").mkdir(exist_ok=True)

    def run_card(self, change_file=False, omit_identity=False):
        with tempfile.TemporaryDirectory(prefix="ft-input-", dir=ROOT / "tmp") as folder:
            directory = Path(folder).resolve()
            self.assertEqual(directory.parent, (ROOT / "tmp").resolve())
            source = directory / "candidate.json"
            source.write_text('{"id":"plane","version":1}', encoding="utf-8")
            loaded_hash = hashlib.sha256(source.read_bytes()).hexdigest()
            output = directory / "out"

            def engine(_binary, _args, _timeout):
                target = output / "plane"
                target.mkdir(parents=True)
                profile = {"results": {"probe": {"valid": True}}}
                if not omit_identity:
                    profile["aircraft_input_sha256"] = loaded_hash
                (target / "profile.json").write_text(json.dumps(profile), encoding="utf-8")
                if change_file:
                    source.write_text('{"id":"plane","version":2}', encoding="utf-8")
                return subprocess.CompletedProcess([], 0, "probe completed\n", "")

            summarizer = types.SimpleNamespace(main_with=lambda *_: None)
            args = ["run.py", "--out", str(output), "--aircraft", "plane", "--data", str(source)]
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
    def exercise(self, fault=None):
        # The last aircraft is a fresh child after the shared process, including on failure.
        aircraft = ["alpha", "bravo", "charlie"]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            output = root / "out"
            paths = {a: root / (a + ".json") for a in aircraft}
            for a, path in paths.items():
                path.write_bytes(a.encode())
            summarize = mock.Mock()

            def engine(_binary, args, _timeout):
                selection, dest = args[:2]
                batch = selection.startswith("--batch=")
                ids = selection.split("=", 1)[1].split(",")
                receipts = []
                for a in ids:
                    folder = Path(dest.removeprefix("--out=")) / a
                    folder.mkdir(parents=True)
                    digest = hashlib.sha256(paths[a].read_bytes()).hexdigest()
                    report = {"aircraft": a, "aircraft_input_sha256": digest, "results": {"probe": {"valid": True}}}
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
                error = "SCRIPT ERROR: interrupted card\n" if batch and fault == "diagnostic" else ""
                return subprocess.CompletedProcess([], 0, "\n".join(receipts) + "\n", error)

            args = ["run.py", "--out", str(output), "--aircraft", ",".join(aircraft), "--batch-size", "2", "--jobs", "1"]
            with mock.patch.object(sys, "argv", args), \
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
            self.assertEqual([p["aircraft"] for p in record["processes"]], [aircraft[:2], aircraft[2:]])
            self.assertEqual(result.exception.code, int(fault is not None))
            expected = ["charlie"]
            if fault is None:
                expected = aircraft
            elif fault in ("identity", "truncated"):
                expected = ["alpha", "charlie"]
            summarize.main_with.assert_called_once_with(output, expected)
            self.assertEqual([a for a in aircraft if (output / a / "profile.json").is_file()], expected)
            self.assertEqual(record["aircraft"]["charlie"]["exit"], 0)
            if fault:
                rejected = "bravo" if "alpha" in expected else "alpha"
                self.assertTrue((output / ".batch-alpha" / rejected / "profile.json").exists())
                self.assertIn("Rejected artifacts", (output / rejected / "run.log").read_text())
            else:
                self.assertFalse((output / ".batch-alpha").exists())
            if fault == "timeout":
                self.assertIn("timed out", (output / "batch-alpha.log").read_text())

    def test_shared_process_and_singleton_merge_in_request_order(self):
        self.exercise()

    def test_invalid_receipts_and_partial_outputs(self):
        for fault in ("missing", "duplicate", "reordered", "timeout", "diagnostic", "identity", "truncated"):
            with self.subTest(fault=fault):
                self.exercise(fault)


if __name__ == "__main__":
    unittest.main()
