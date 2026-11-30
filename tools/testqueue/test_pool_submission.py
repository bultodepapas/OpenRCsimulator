"""Batch call boundaries distinguish safe retries from ambiguous dispatch."""
from contextlib import ExitStack
import errno
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.testqueue._test_support import drain_observability_after_test
from tools.testqueue.test_pool import verified_fixture

from tools.testqueue import pool as transport, snapshots
from tools.testqueue.common import write_json
from tools.testqueue.collection import FORMAT as COLLECTION_FORMAT
from tools.testqueue.pool_batch import run_batch


PASS = {"state": "FINISHED", "outcome": "PASSED", "cleanup": "CONFIRMED", "evidence": "COMPLETE"}


class SubmissionBoundaryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="openrc-submission-boundary-")
        self.addCleanup(temporary.cleanup)
        drain_observability_after_test(self)
        self.root = Path(temporary.name)
        self.config = self.root / "config.json"
        write_json(self.config, {"state_root": str(self.root / "pool"),
                                 "hosts": [{"id": "windows", "local": True}]})
        self.pool = transport.Pool(self.config)
        self.snapshot = self.root / "snapshot"
        write_json(self.snapshot / "manifest.json", {"source_root": str(self.root),
                   "source_digest": "fixture", "files": {}})
        self.manifest = self.root / "batch.json"
        write_json(self.manifest, {"snapshot": str(self.snapshot),
                                  "jobs": [{"script": "res://tests/test_fixture.gd"}]})
        self.state = self.root / "batch-state.json"

    def run_case(self, timeout=1):
        return run_batch(self.pool, self.config, self.manifest, self.state,
                         timeout=timeout, poll_interval=0.005)

    def admitted(self):
        stack = ExitStack()
        stack.enter_context(patch("tools.testqueue.pool.verify", side_effect=verified_fixture))
        stack.enter_context(patch.object(self.pool, "probe", return_value=[]))
        stack.enter_context(patch("tools.testqueue.pool.plan", return_value={"selected": "windows"}))
        rpc = stack.enter_context(patch("tools.testqueue.pool.rpc", return_value={"job": "original"}))
        stack.enter_context(patch.object(self.pool, "status", return_value=PASS))
        stack.enter_context(patch.object(self.pool, "collect", side_effect=lambda identifier:
                           {"pool_job": identifier, "pool_outcome": "PASSED",
                            "collection_format": COLLECTION_FORMAT, "diagnostic_only": False}))
        stack.enter_context(patch.object(self.pool, "verify_collection", side_effect=lambda identifier, result: result))
        return stack, rpc

    def test_transient_lock_failure_retries_same_id_with_backoff(self):
        original = transport.acquire_lock
        calls = []
        def acquire(path, *args, **kwargs):
            if path.name == "dispatch.lock":
                calls.append(path)
                if len(calls) == 1:
                    raise transport.PoolLockTimeout("injected transient dispatch contention")
            return original(path, *args, **kwargs)
        stack, rpc = self.admitted()
        with stack, patch.object(transport, "acquire_lock", side_effect=acquire), \
                patch("tools.testqueue.pool_batch.RETRY_INITIAL_SECONDS", 0.5):
            first = self.run_case(timeout=0.1)
            row = first["jobs"][0]
            self.assertEqual(row["phase"], "RETRY_WAIT")
            self.assertEqual(row["submission_attempts"], 1)
            rpc.assert_not_called()
            result = self.run_case(timeout=2)
        self.assertEqual(result["result"], "PASSED")
        self.assertEqual(result["jobs"][0]["request_id"], row["request_id"])
        self.assertEqual(result["jobs"][0]["submission_attempts"], 2)
        self.assertIn("transient dispatch", result["jobs"][0]["first_error"])
        self.assertEqual(rpc.call_count, 1)

    def test_preflight_io_failure_can_recover_without_execution_retry(self):
        with patch.object(snapshots, "_file_stat", side_effect=OSError(errno.EIO, "injected read failure")):
            failure = snapshots.verify(self.snapshot)
        self.assertEqual(failure["failure_kind"], "IO")
        stack, rpc = self.admitted()
        with stack, patch.object(transport, "verify", side_effect=[failure, verified_fixture(self.snapshot)]), \
                patch("tools.testqueue.pool_batch.RETRY_INITIAL_SECONDS", 0.01):
            result = self.run_case()
        self.assertEqual(result["result"], "PASSED")
        self.assertEqual(result["jobs"][0]["submission_attempts"], 2)
        self.assertEqual(rpc.call_count, 1)

    def test_invalid_input_rejects_call_without_claiming_global_cleanup(self):
        with patch.object(self.pool, "probe") as probe, patch.object(transport, "rpc") as rpc:
            result = self.run_case()
        row = result["jobs"][0]
        self.assertEqual(result["result"], "FAILED")
        self.assertEqual(row["phase"], "REJECTED")
        self.assertEqual(row["status"]["state"], "REJECTED")
        self.assertNotIn("cleanup", row["status"])
        self.assertFalse((self.pool.root / "jobs" / (row["request_id"] + ".json")).exists())
        probe.assert_not_called()
        rpc.assert_not_called()
        with patch.object(self.pool, "submit") as submit:
            repeated = self.run_case()
        submit.assert_not_called()
        self.assertEqual(repeated["jobs"][0]["first_error"], row["first_error"])

    def test_crash_at_call_boundary_with_missing_receipt_never_resubmits(self):
        def crash_after_dispatch_boundary(*args, before_dispatch, **kwargs):
            before_dispatch()
            raise SystemExit("receipt lost after possible dispatch")
        with patch.object(self.pool, "submit", side_effect=crash_after_dispatch_boundary):
            with self.assertRaises(SystemExit):
                self.run_case()
        saved = json.loads(self.state.read_text())
        self.assertEqual(saved["version"], 2)
        self.assertEqual(saved["jobs"][0]["phase"], "SUBMITTING")
        (self.snapshot / "manifest.json").unlink()
        with patch.object(self.pool, "submit") as submit, patch.object(transport, "rpc") as rpc:
            result = self.run_case()
        submit.assert_not_called()
        rpc.assert_not_called()
        self.assertEqual(result["jobs"][0]["phase"], "BLOCKED")
        self.assertEqual(result["jobs"][0]["status"]["reason_code"], "MISSING_RECEIPT")
        self.assertEqual(result["jobs"][0]["request_id"], saved["jobs"][0]["request_id"])

    def authority(self, rpc, *, submit, recover=None):
        calls = []

        def call(operation, **payload):
            calls.append(operation)
            if operation == "submit":
                raise submit
            if operation == "recover":
                return recover
            if operation == "cancel_submission":
                return {"canceled": True}
            raise AssertionError("unexpected authority call " + operation)
        rpc.side_effect = call
        return calls

    def test_explicit_local_refusal_is_fenced_and_releases_the_host(self):
        # 2026-11-25: a disposable source worktree deleted after freezing made the
        # Windows authority refuse every later submit, and each refusal reserved
        # the host until an operator reconciled it.
        from tools.testqueue import agent_view
        stack, rpc = self.admitted()
        calls = self.authority(rpc, submit=ValueError("source must be an OpenRC checkout with the admitted adapter"))
        with stack:
            result = self.run_case()
        row = result["jobs"][0]
        self.assertEqual(calls, ["submit", "recover", "cancel_submission"])
        self.assertEqual((result["result"], row["phase"]), ("FAILED", "REJECTED"))
        self.assertEqual((row["status"]["reason_code"], row["status"]["pool_host"]), ("LOCAL_SUBMIT_REFUSED", "windows"))
        self.assertIn("admitted adapter", row["status"]["error"])
        receipt = json.loads((self.pool.root / "jobs" / (row["request_id"] + ".json")).read_text())
        self.assertEqual((receipt["state"], receipt["last_status"]["outcome"]), ("CANCELED_BEFORE_DISPATCH", "NOT_DISPATCHED"))
        self.assertFalse(self.pool._reserve([{"id": "windows", "busy": False}])[0]["busy"])
        item = agent_view.compact_row(row)
        self.assertEqual((item["stage"], item["cause"]), ("dispatch", "LOCAL_SUBMIT_REFUSED"))
        self.assertIn("never ran", item["hint"])

    def test_refusal_after_a_lost_acceptance_or_a_transport_failure_is_never_fenced(self):
        for error, recovered, expected in (
                (ValueError("SNAPSHOT_MISMATCH: replay"), {"job": "original", "handle": "original:x"},
                 ["submit", "recover"]),
                (RuntimeError("testqueue worker unavailable"), None, ["submit"])):
            with self.subTest(error=error):
                if self.state.exists():
                    self.state.unlink()
                stack, rpc = self.admitted()
                calls = self.authority(rpc, submit=error, recover=recovered)
                with stack:
                    result = self.run_case()
                row = result["jobs"][0]
                self.assertEqual(calls, expected)
                receipt = json.loads((self.pool.root / "jobs" / (row["request_id"] + ".json")).read_text())
                self.assertEqual(receipt["state"], "SUBMISSION_UNCONFIRMED")
                self.assertNotEqual(row["phase"], "REJECTED")  # observed through status instead

    def test_proved_nondispatch_observed_later_rejects_the_row_without_collection(self):
        nondispatched = {"state": "FINISHED", "outcome": "NOT_DISPATCHED", "cleanup": "CONFIRMED",
                         "evidence": "INCOMPLETE", "reason_code": "LOCAL_SUBMIT_REFUSED", "error": "refused"}
        with patch.object(self.pool, "submit", side_effect=lambda *args, request_id, **kwargs:
                          {"job": request_id, "state": "SUBMISSION_UNCONFIRMED"}), \
                patch.object(self.pool, "status", return_value=nondispatched), \
                patch.object(self.pool, "collect") as collect:
            result = self.run_case()
        collect.assert_not_called()
        self.assertEqual((result["result"], result["jobs"][0]["phase"]), ("FAILED", "REJECTED"))

    def test_generic_submit_error_is_not_safe_retry_or_rejection(self):
        with patch.object(self.pool, "submit", side_effect=ValueError("possibly accepted before this error")) as submit:
            first = self.run_case()
            second = self.run_case()
        submit.assert_called_once()
        self.assertEqual(first["jobs"][0]["phase"], "BLOCKED")
        self.assertEqual(second["jobs"][0]["phase"], "BLOCKED")
        self.assertIn("possibly accepted", second["jobs"][0]["first_error"])

    def test_legacy_waiting_row_is_observed_without_fresh_submission(self):
        with patch.object(self.pool, "submit", return_value={"state": "WAITING"}):
            state = self.run_case(timeout=0.02)
        state["version"] = 1
        write_json(self.state, state)
        with patch.object(self.pool, "submit") as submit:
            result = self.run_case()
        submit.assert_not_called()
        self.assertEqual(result["version"], 2)
        self.assertEqual(result["migrated_from_version"], 1)
        self.assertEqual(result["jobs"][0]["phase"], "BLOCKED")

    def test_interrupted_preflight_is_revalidated_with_original_id(self):
        original = self.pool.submit
        def reject_then_crash(*args, **kwargs):
            try:
                original(*args, **kwargs)
            except transport.SubmissionRejected:
                raise SystemExit("lost preflight refusal") from None
        with patch.object(self.pool, "submit", side_effect=reject_then_crash):
            with self.assertRaises(SystemExit):
                self.run_case()
        saved = json.loads(self.state.read_text())["jobs"][0]
        self.assertEqual(saved["phase"], "WAITING")
        with patch.object(self.pool, "submit", wraps=original) as submit, patch.object(transport, "rpc") as rpc:
            result = self.run_case()
        submit.assert_called_once()
        rpc.assert_not_called()
        self.assertEqual(submit.call_args.kwargs["request_id"], saved["request_id"])
        self.assertEqual(result["jobs"][0]["status"]["state"], "REJECTED")

    def test_restart_during_placement_keeps_one_request_and_one_dispatch(self):
        stack, rpc = self.admitted()
        with stack:
            with patch.object(self.pool, "probe", side_effect=SystemExit), self.assertRaises(SystemExit):
                self.run_case()
            row = json.loads(self.state.read_text())["jobs"][0]
            self.assertEqual(row["phase"], "WAITING")
            rpc.assert_not_called()
            result = self.run_case(timeout=15)
        self.assertEqual(result["result"], "PASSED")
        self.assertEqual(result["jobs"][0]["request_id"], row["request_id"])
        rpc.assert_called_once()


if __name__ == "__main__":
    unittest.main()
