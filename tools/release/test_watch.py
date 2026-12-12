"""Offline release watcher tests. No test contacts GitHub or sleeps in real time."""
import copy
from datetime import datetime, timezone
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

if __package__:
    from . import watch
else:
    import watch


COMMIT = "a" * 40
TAG_OBJECT = "b" * 40
REPO = "owner/project"
TAG = "v1.2.3"
RUN_ID = 123


def options(**changes):
    values = dict(run_id=RUN_ID, repository=REPO, expected_commit=COMMIT, expected_tag=TAG,
                  once=False, wait_terminal=False, poll_seconds=10, max_poll_seconds=30, timeout_seconds=1000)
    values.update(changes)
    return SimpleNamespace(**values)


def run(status="in_progress", conclusion=None):
    return dict(id=RUN_ID, repository={"full_name": REPO}, head_sha=COMMIT, head_branch=TAG,
                event="push", path=".github/workflows/ci.yml", run_attempt=1,
                status=status, conclusion=conclusion)


def job(number, name, status="in_progress", conclusion=None, steps=None):
    return dict(id=number, run_id=RUN_ID, name=name, status=status, conclusion=conclusion,
                steps=[] if steps is None else steps)


def gates():
    return [job(number, name, "completed", "success") for number, name in enumerate(sorted(watch.GATES), 1)]


class Clock:
    def __init__(self):
        self.now = 0
        self.sleeps = []

    def __call__(self):
        return self.now

    def sleep(self, seconds):
        self.sleeps.append(seconds)
        self.now += seconds


class GitHub:
    def __init__(self, snapshots):
        self.snapshots = snapshots
        self.index = 0
        self.in_snapshot = False
        self.requests = []
        self.fail_at = set()
        self.ref = {"ref": f"refs/tags/{TAG}", "object": {"type": "tag", "sha": TAG_OBJECT}}
        self.tag = {"sha": TAG_OBJECT, "tag": TAG, "object": {"type": "commit", "sha": COMMIT}}

    def __call__(self, endpoint, timeout):
        self.requests.append((endpoint, timeout))
        if len(self.requests) in self.fail_at:
            raise watch.TransportError("simulated outage")
        if "/git/ref/tags/" in endpoint:
            return copy.deepcopy(self.ref)
        if "/git/tags/" in endpoint:
            return copy.deepcopy(self.tag)
        snapshot = self.snapshots[min(self.index, len(self.snapshots) - 1)]
        if "/jobs?" in endpoint:
            page = int(endpoint.rsplit("page=", 1)[1])
            jobs = snapshot[1]
            return {"total_count": len(jobs), "jobs": copy.deepcopy(jobs[(page - 1) * 100:page * 100])}
        data = copy.deepcopy(snapshot[0])
        if self.in_snapshot:
            self.index += 1
        self.in_snapshot = not self.in_snapshot
        return data


class WatchTests(unittest.TestCase):
    def observe(self, github, **kwargs):
        clock, output, errors = Clock(), io.StringIO(), io.StringIO()
        result = watch.watch(options(**kwargs), api=github, clock=clock, sleep=clock.sleep,
                             out=output, err=errors)
        return result, clock.sleeps, output.getvalue(), errors.getvalue()

    def test_once_pending_and_terminal_success(self):
        pending = GitHub([(run(), [])])
        result, sleeps, output, _ = self.observe(pending, once=True)
        self.assertEqual(result, 7)
        self.assertEqual(sleeps, [])
        self.assertIn("PENDING", output)
        self.assertIn("does not prove ref type", output)
        complete = GitHub([(run("completed", "success"), gates())])
        result, sleeps, output, _ = self.observe(complete, once=True)
        self.assertEqual((result, sleeps), (0, []))
        self.assertIn("overall workflow conclusion: success", output)
        self.assertIn("bytes are not verified", output)
        self.assertEqual(sum("/git/ref/tags/" in url for url, _ in complete.requests), 2)

    def test_non_gate_alert_does_not_stop_and_overall_failure_is_explicit(self):
        failed = job(40, "NK-4 native kernel qualification (Windows)", "completed", "failure",
                     [{"number": 5, "name": "Build", "conclusion": "failure"}])
        github = GitHub([(run(), [failed]), (run(), [failed]),
                         (run("completed", "failure"), [failed, *gates()])])
        result, sleeps, output, errors = self.observe(github)
        self.assertEqual((result, sleeps), (0, [10, 15]))
        self.assertIn("overall workflow conclusion: failure", output)
        self.assertIn("ALERT [other job]", errors)
        self.assertEqual(errors.count("step 5: Build"), 1)
        self.assertEqual(errors.count("job conclusion: failure"), 1)
        self.assertIn("gh run view 123 --repo owner/project --job 40 --log", errors)

    def test_gate_step_alerts_then_fails_fast_on_job_conclusion(self):
        failed_step = [{"number": 4, "name": "Reject failures", "conclusion": "failure"}]
        active = job(41, "CI required", steps=failed_step)
        failed = job(41, "CI required", "completed", "failure", failed_step)
        result, sleeps, _, errors = self.observe(GitHub([(run(), [active]), (run(), [failed])]))
        self.assertEqual((result, sleeps), (1, [10]))
        self.assertIn("step 4: Reject failures", errors)
        self.assertIn("ALERT [publication gate]", errors)
        self.assertEqual(errors.count("step 4: Reject failures"), 1)
        self.assertIn("/actions/runs/123/job/41", errors)

    def test_cancel_skip_missing_and_failure_are_distinct(self):
        skipped = gates()
        skipped[0]["conclusion"] = "skipped"
        for snapshot, expected in [((run("completed", "cancelled"), []), 3),
                                   ((run("completed", "skipped"), []), 4),
                                   ((run("completed", "success"), skipped), 4),
                                   ((run("completed", "failure"), []), 1),
                                   ((run("completed", "success"), []), 8)]:
            with self.subTest(snapshot=snapshot):
                result, _, _, _ = self.observe(GitHub([snapshot]), once=True)
                self.assertEqual(result, expected)

    def test_job_timeout_and_cancelled_gate_fail_fast(self):
        for conclusion, code in [("timed_out", 1), ("cancelled", 3), ("skipped", 4)]:
            with self.subTest(conclusion=conclusion):
                gate = job(50, "Release builds (Windows, Linux, macOS)", "completed", conclusion)
                result, sleeps, _, _ = self.observe(GitHub([(run(), [gate])]))
                self.assertEqual((result, sleeps), (code, []))

    def test_terminal_wait_observes_the_whole_run_without_masking_blocked_gates(self):
        for conclusion, code in [("failure", 1), ("timed_out", 1), ("cancelled", 3), ("skipped", 4)]:
            with self.subTest(conclusion=conclusion):
                gate = job(50, "Release builds (Windows, Linux, macOS)", "completed", conclusion)
                github = GitHub([(run(), [gate]), (run(), [gate]),
                                 (run("completed", "failure"), [gate])])
                result, sleeps, output, errors = self.observe(github, wait_terminal=True)
                self.assertEqual((result, sleeps), (code, [10, 15]))
                self.assertNotIn("SUCCESS", output)
                if conclusion in ("cancelled", "skipped"):
                    self.assertEqual(errors.count("waiting for workflow completion"), 1)
                else:
                    self.assertEqual(errors.count("job conclusion: " + conclusion), 1)

    def test_terminal_wait_remembers_a_previously_blocked_gate(self):
        failed = job(1, sorted(watch.GATES)[0], "completed", "failure")
        github = GitHub([(run(), [failed]), (run("completed", "success"), gates())])
        result, _, output, errors = self.observe(github, wait_terminal=True)
        self.assertEqual(result, 1)
        self.assertNotIn("SUCCESS", output)
        self.assertIn("blocked during this observation", errors)

    def test_terminal_wait_once_timeout_and_changed_attempt_remain_inconclusive(self):
        failed = job(50, "CI required", "completed", "failure")
        self.assertEqual(self.observe(GitHub([(run(), [failed])]), wait_terminal=True, once=True)[0], 7)
        result, sleeps, _, errors = self.observe(GitHub([(run(), [failed])]),
                                                wait_terminal=True, timeout_seconds=25)
        self.assertEqual((result, sleeps), (5, [10, 15]))
        self.assertIn("TIMEOUT", errors)
        changed = run()
        changed["run_attempt"] = 2
        result, _, output, _ = self.observe(GitHub([(run(), [failed]), (changed, [failed])]),
                                            wait_terminal=True)
        self.assertEqual(result, 2)
        self.assertNotIn("SUCCESS", output)

    def test_step_transitions_do_not_change_backoff_requests_or_repeat_output(self):
        first = job(60, "Visual captures", steps=[
            {"number": 1, "name": "Import\nresources", "conclusion": None, "status": "in_progress"}])
        second = copy.deepcopy(first)
        second["steps"][0].update(number=2, name="Capture scenes")
        snapshots = [(run(), [first]), (run(), [second]), (run(), [second]),
                     (run("completed", "success"), gates())]
        github = GitHub(snapshots)
        result, sleeps, output, _ = self.observe(github)
        plain = GitHub([(state, [dict(j, steps=[]) for j in jobs]) for state, jobs in snapshots])
        baseline = self.observe(plain)
        self.assertEqual(result, 0)
        self.assertEqual(sleeps, [10, 15, 22.5])
        self.assertEqual(sleeps, baseline[1])
        self.assertEqual(github.requests, plain.requests)
        self.assertEqual(output.count("Active Visual captures"), 2)
        self.assertIn("Import resources", output)
        self.assertEqual(output.count("Capture scenes"), 1)

    def test_run_identity_rejected(self):
        for field, value in [("id", 124), ("head_sha", "c" * 40), ("head_branch", "main"),
                             ("event", "workflow_dispatch"), ("path", ".github/workflows/other.yml"),
                             ("repository", {"full_name": "other/repo"})]:
            with self.subTest(field=field):
                bad = run()
                bad[field] = value
                result, sleeps, _, errors = self.observe(GitHub([(bad, [])]), once=True)
                self.assertEqual((result, sleeps), (2, []))
                self.assertIn("ERROR", errors)

    def test_ref_and_annotated_tag_are_bound_to_expected_commit(self):
        for mutation in ("lightweight", "wrong_ref", "wrong_commit", "wrong_name"):
            with self.subTest(mutation=mutation):
                github = GitHub([(run(), [])])
                if mutation == "lightweight":
                    github.ref["object"]["type"] = "commit"
                elif mutation == "wrong_ref":
                    github.ref["ref"] = "refs/tags/v9.9.9"
                elif mutation == "wrong_commit":
                    github.tag["object"]["sha"] = "c" * 40
                else:
                    github.tag["tag"] = "v9.9.9"
                result, sleeps, _, errors = self.observe(github, once=True)
                self.assertEqual((result, sleeps), (2, []))
                self.assertIn("ERROR", errors)

    def test_tag_move_before_completed_result_is_rejected(self):
        class MovingTag(GitHub):
            def __call__(self, endpoint, timeout):
                if "/git/tags/" in endpoint and self.index == 1:
                    self.tag["object"]["sha"] = "c" * 40
                return super().__call__(endpoint, timeout)

        result, _, output, errors = self.observe(MovingTag([(run("completed", "success"), gates())]), once=True)
        self.assertEqual(result, 2)
        self.assertNotIn("SUCCESS", output)
        self.assertIn("tag does not point to expected commit", errors)

    def test_attempt_change_is_rejected(self):
        changed = run()
        changed["run_attempt"] = 2
        github = GitHub([(run(), []), (changed, [])])
        result, sleeps, _, errors = self.observe(github)
        self.assertEqual((result, sleeps), (2, [10]))
        self.assertIn("run attempt changed", errors)

    def test_run_completing_during_job_fetch_retries_coherently(self):
        class TransitionGitHub(GitHub):
            def __call__(self, endpoint, timeout):
                result = super().__call__(endpoint, timeout)
                if endpoint.endswith(f"/runs/{RUN_ID}") and self.index == 1 and not self.in_snapshot:
                    result["status"], result["conclusion"] = "completed", "success"
                return result

        github = TransitionGitHub([(run(), []), (run("completed", "success"), gates())])
        result, sleeps, output, errors = self.observe(github)
        self.assertEqual((result, sleeps), (0, [5]))
        self.assertEqual(output.count("Run 123 attempt"), 1)
        self.assertIn("run changed while reading jobs", errors)

    def test_unchanged_backoff_is_bounded_and_sleeps_to_deadline(self):
        github = GitHub([(run(), [])])
        result, sleeps, output, errors = self.observe(github, timeout_seconds=90)
        self.assertEqual((result, sleeps), (5, [10, 15, 22.5, 30, 12.5]))
        self.assertEqual(output.count("Run 123 attempt"), 1)
        self.assertIn("TIMEOUT", errors)
        self.assertTrue(all(0 < timeout <= 30 for _, timeout in github.requests))

    def test_transport_errors_back_off_and_exhaust_or_recover_without_losing_snapshot(self):
        outage = GitHub([(run(), [])])
        outage.fail_at = {1, 2, 3}
        result, sleeps, _, errors = self.observe(outage)
        self.assertEqual((result, sleeps), (6, [5, 10]))
        self.assertIn("observation unavailable", errors)
        one = GitHub([(run(), [])])
        one.fail_at = {1}
        self.assertEqual(self.observe(one, once=True)[:2], (6, []))
        recovery = GitHub([(run(), []), (run(), []), (run("completed", "success"), gates())])
        recovery.fail_at = {6}
        result, sleeps, output, errors = self.observe(recovery)
        self.assertEqual((result, sleeps), (0, [10, 5, 15]))
        self.assertEqual(output.count("Run 123 attempt"), 2)
        self.assertIn("observation recovered", output)
        self.assertIn("ALERT", errors)

    def test_paginated_jobs_are_all_checked(self):
        jobs = [job(number, f"job {number}", "completed", "success") for number in range(1, 102)]
        jobs.append(job(102, "CI required", "completed", "failure",
                        [{"number": 1, "name": "fail", "conclusion": "failure"}]))
        github = GitHub([(run(), jobs)])
        result, _, _, errors = self.observe(github, once=True)
        self.assertEqual(result, 1)
        self.assertIn("step 1: fail", errors)
        self.assertTrue(any("page=2" in url for url, _ in github.requests))

    def test_subprocess_is_get_only_bounded_and_does_not_expose_stderr(self):
        result = subprocess.CompletedProcess([], 0,
                    stdout=b'HTTP/2.0 200 OK\nContent-Type: application/json\r\n\r\n{"ok": true}', stderr=b"")
        with mock.patch.dict(watch.os.environ, {"GH_FORCE_TTY": "100%", "FORCE_COLOR": "1", "CLICOLOR_FORCE": "1"}):
            with mock.patch.object(watch.subprocess, "run", return_value=result) as process:
                self.assertEqual(watch.gh_json("repos/a/b/actions/runs/1", 12), {"ok": True})
            self.assertEqual(watch.os.environ["GH_FORCE_TTY"], "100%")
        args, kwargs = process.call_args
        self.assertEqual(args[0], ["gh", "api", "--include", "--hostname", "github.com", "--method", "GET",
                                   "repos/a/b/actions/runs/1"])
        self.assertEqual(kwargs["timeout"], 12)
        self.assertNotIn("GH_DEBUG", kwargs["env"])
        self.assertEqual((kwargs["env"]["NO_COLOR"], kwargs["env"]["CLICOLOR"]), ("1", "0"))
        for name in ("GH_FORCE_TTY", "CLICOLOR_FORCE", "FORCE_COLOR"):
            self.assertNotIn(name, kwargs["env"])
        self.assertNotIn("shell", kwargs)
        result.returncode, result.stderr = 1, b"credential-secret"
        with mock.patch.object(watch.subprocess, "run", return_value=result):
            with self.assertRaises(watch.TransportError) as error:
                watch.gh_json("repos/a/b/actions/runs/1", 12)
        self.assertNotIn("credential-secret", str(error.exception))

    def test_http_headers_control_rate_limit_wait_without_exposing_body(self):
        for status, headers, delay in [
                (429, b"Retry-After: 75", 75),
                (403, b"X-RateLimit-Remaining: 0\r\nX-RateLimit-Reset: 1090", 90),
                (403, b"X-RateLimit-Remaining: 100", 0),
                (429, b"Retry-After: nonsense", 60),
                (503, b"Retry-After: 80", 80)]:
            with self.subTest(status=status, headers=headers):
                raw = f"HTTP/2.0 {status} Error\r\n".encode() + headers + b'\r\n\r\n{"message":"private"}'
                result = subprocess.CompletedProcess([], 1, stdout=raw, stderr=b"credential-secret")
                with mock.patch.object(watch.subprocess, "run", return_value=result), mock.patch.object(watch.time, "time", return_value=1000):
                    with self.assertRaises(watch.TransportError) as error:
                        watch.gh_json("repos/a/b/actions/runs/1", 12)
                self.assertEqual(error.exception.retry_after, delay)
                self.assertNotIn("private", str(error.exception))
                self.assertNotIn("credential-secret", str(error.exception))

    def test_secondary_limit_fallback_and_authorization_failure_are_distinct(self):
        for message, retryable, delay in [("You have exceeded a secondary rate limit", True, 60),
                                          ("Resource not accessible by integration", False, 0)]:
            result = subprocess.CompletedProcess([], 1,
                stdout=b"HTTP/2.0 403 Forbidden\nX-RateLimit-Remaining: 100\n\n" + json.dumps({"message": message}).encode(),
                stderr=b"")
            with mock.patch.object(watch.subprocess, "run", return_value=result):
                with self.assertRaises(watch.TransportError) as error:
                    watch.gh_json("repos/a/b/actions/runs/1", 12)
            self.assertEqual((error.exception.retryable, error.exception.retry_after), (retryable, delay))
        failed = mock.Mock(side_effect=watch.TransportError("HTTP 401", retryable=False))
        result, sleeps, _, _ = self.observe(failed)
        self.assertEqual((result, sleeps, failed.call_count), (6, [], 1))

    def test_retry_after_http_date_and_malformed_dates(self):
        self.assertEqual(watch.retry_delay(429, {"retry-after": "Thu, 01 Jan 1970 00:18:20 GMT"}, 1000), 100)
        self.assertEqual(watch.retry_delay(429, {"retry-after": "10", "x-ratelimit-remaining": "0",
                                               "x-ratelimit-reset": "1090"}, 1000), 90)
        for value in ("NaN", "inf", "-3", "-0.0", "0.5", "1e-3", "invalid date"):
            self.assertEqual(watch.retry_delay(429, {"retry-after": value}, 1000), 60)

    def test_exhausted_quota_without_a_safe_reset_stops_without_retry(self):
        for reset in (None, "invalid", "NaN"):
            headers = b"X-RateLimit-Remaining: 0\n" + (f"X-RateLimit-Reset: {reset}\n".encode() if reset is not None else b"")
            result = subprocess.CompletedProcess([], 1,
                stdout=b"HTTP/2.0 403 Forbidden\n" + headers + b'\n{"message":"limit"}', stderr=b"")
            with mock.patch.object(watch.subprocess, "run", return_value=result):
                code, sleeps, _, errors = self.observe(watch.gh_json)
            self.assertEqual((code, sleeps), (6, []))
            self.assertIn("quota exhausted without a usable reset", errors)
            self.assertNotIn("retrying", errors)

    def test_server_waits_back_off_and_cannot_exceed_observation_deadline(self):
        class LimitedGitHub(GitHub):
            def __call__(self, endpoint, timeout):
                if len(self.requests) < 2:
                    self.requests.append((endpoint, timeout))
                    raise watch.TransportError("HTTP 429", retry_after=60)
                return super().__call__(endpoint, timeout)

        result, sleeps, _, _ = self.observe(LimitedGitHub([(run("completed", "success"), gates())]))
        self.assertEqual((result, sleeps), (0, [60, 120]))
        limited = LimitedGitHub([(run(), [])])
        result, sleeps, _, errors = self.observe(limited, timeout_seconds=35)
        self.assertEqual((result, sleeps), (5, [35]))
        self.assertEqual(len(limited.requests), 1)
        self.assertIn("TIMEOUT", errors)
        for value in ("99999", "9" * 5000):
            delay = watch.retry_delay(429, {"retry-after": value}, 1000)
            self.assertGreater(delay, watch.MAX_OBSERVATION_SECONDS)
            huge = mock.Mock(side_effect=watch.TransportError("HTTP 429", retry_after=delay))
            result, sleeps, _, _ = self.observe(huge, timeout_seconds=35)
            self.assertEqual((result, sleeps, huge.call_count), (5, [35], 1))
        self.assertEqual(watch.retry_delay(429, {"retry-after": "0" * 5000 + "75"}, 1000), 75)

    def test_http_redirect_prefix_and_incomplete_headers(self):
        raw = b'HTTP/2.0 301 Redirect\r\nLocation: /new\r\n\r\nHTTP/2.0 200 OK\nEtag: abc\n\n{"ok": true}'
        self.assertEqual(watch.response_parts(raw), (200, {"etag": "abc"}, b'{"ok": true}'))
        for malformed in (b"", b"HTTP/2.0 200 OK\r\nContent-Type: application/json", b"HTTP/2.0 999 Invalid\n\n{}"):
            with self.assertRaises(watch.InvalidData):
                watch.response_parts(malformed)

    def test_invalid_cli_arguments_are_rejected_before_api_access(self):
        with mock.patch.object(watch, "watch") as monitor, mock.patch("sys.stderr", new_callable=io.StringIO):
            with self.assertRaises(SystemExit) as error:
                watch.main(["--run-id", "123", "--repository", REPO, "--expected-tag", TAG,
                            "--expected-commit", "short"])
        self.assertEqual(error.exception.code, 2)
        monitor.assert_not_called()


class StatusFileTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="openrc-observation-")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.path = self.root / "status.json"
        self.now = lambda: datetime(2026, 12, 11, 12, 2, tzinfo=timezone.utc)

    def read(self):
        return json.loads(self.path.read_text(encoding="utf-8"))

    def test_fresh_file_keeps_identity_timing_and_an_explicit_terminal_verdict(self):
        status = watch.StatusFile(self.path, options(), now=self.now)
        self.assertFalse(self.read()["publication_gates_succeeded"])
        completed = gates()
        completed[0].update(started_at="2026-12-11T12:00:00Z", completed_at="2026-12-11T12:01:00Z")
        status.observe(run("completed", "success"), completed)
        pending_verdict = self.read()
        self.assertFalse(pending_verdict["publication_gates_succeeded"])
        self.assertEqual(pending_verdict["identity"]["commit"], COMMIT)
        self.assertEqual(pending_verdict["observation"]["run_attempt"], 1)
        self.assertEqual(pending_verdict["observation"]["jobs"][0]["elapsed_seconds"], 60)
        status.finish(0)
        self.assertTrue(self.read()["publication_gates_succeeded"])
        self.assertEqual(self.read()["observer"]["exit_code"], 0)
        self.assertFalse(list(self.root.glob(".release-observation-*")))

    def test_existing_state_is_not_overwritten_or_used_to_bless_a_new_run(self):
        self.path.write_text("old evidence", encoding="utf-8")
        with self.assertRaises(FileExistsError):
            watch.StatusFile(self.path, options(), now=self.now)
        self.assertEqual(self.path.read_text(), "old evidence")

    def test_optional_times_are_omitted_and_live_steps_are_sanitized(self):
        status = watch.StatusFile(self.path, options(), now=self.now)
        active = job(9, "Visual\ncaptures", steps=[
            {"number": 3, "name": "Render\x1b scene", "status": "in_progress", "conclusion": None}])
        active.update(started_at="not a date", completed_at=123)
        status.observe(run(), [active])
        observed = self.read()["observation"]["jobs"][0]
        self.assertIsNone(observed["started_at"])
        self.assertIsNone(observed["elapsed_seconds"])
        self.assertEqual(observed["name"], "Visual captures")
        self.assertEqual(observed["active_steps"][0]["name"], "Render  scene")
        for value in [None, "", "2026-12-11T12:00:00", "9999-12-31T23:59:59-01:00"]:
            self.assertIsNone(watch.timestamp(value))
        status.finish(7)
        self.assertFalse(self.read()["publication_gates_succeeded"])

    def test_zero_exit_alone_and_a_failed_local_write_cannot_bless_observation(self):
        status = watch.StatusFile(self.path, options(), now=self.now)
        status.finish(0)
        self.assertFalse(self.read()["publication_gates_succeeded"])
        previous = self.path.read_bytes()
        with mock.patch.object(watch.os, "replace", side_effect=OSError("disk error")):
            with self.assertRaises(OSError):
                status.observe(run(), [])
        self.assertEqual(self.path.read_bytes(), previous)
        self.assertFalse(list(self.root.glob(".release-observation-*")))

    def test_completed_or_queued_jobs_do_not_accrue_time_without_a_valid_end(self):
        status = watch.StatusFile(self.path, options(), now=self.now)
        jobs = [job(10, "done without end", "completed", "success"),
                job(11, "done with bad end", "completed", "success"),
                job(12, "queued with start", "queued"), job(13, "active")]
        for entry in jobs:
            entry["started_at"] = "2026-12-11T12:00:00Z"
        jobs[1]["completed_at"] = "bad timestamp"
        status.observe(run(), jobs)
        elapsed = [entry["elapsed_seconds"] for entry in self.read()["observation"]["jobs"]]
        self.assertEqual(elapsed, [None, None, None, 120])

    def test_reused_job_attempts_are_distinct_from_the_observed_run_attempt(self):
        status = watch.StatusFile(self.path, options(), now=self.now)
        current = run()
        current["run_attempt"] = 2
        jobs = [dict(job(10, "retained export", "completed", "success"), run_attempt=1),
                dict(job(11, "current integration"), run_attempt=2),
                dict(job(12, "unavailable attempt"), run_attempt=True)]
        status.observe(current, jobs)
        observation = self.read()["observation"]
        self.assertEqual(observation["run_attempt"], 2)
        self.assertEqual([entry["run_attempt"] for entry in observation["jobs"]], [1, 2, None])

    def test_cli_status_collision_stops_before_observing_github(self):
        self.path.write_text("retain", encoding="utf-8")
        with mock.patch.object(watch, "watch") as monitor, mock.patch("sys.stderr", new_callable=io.StringIO):
            code = watch.main(["--run-id", str(RUN_ID), "--repository", REPO, "--expected-tag", TAG,
                               "--expected-commit", COMMIT, "--status-file", str(self.path)])
        self.assertEqual(code, 6)
        monitor.assert_not_called()
        self.assertEqual(self.path.read_text(), "retain")

    def test_cli_writes_terminal_or_pending_status_from_the_real_watch_path(self):
        original = watch.watch
        for terminal, expected in [(True, 0), (False, 7)]:
            with self.subTest(terminal=terminal):
                path = self.root / f"cli-{terminal}.json"
                github = GitHub([(run("completed", "success"), gates())] if terminal else [(run(), [])])
                def observe(args, status_file=None):
                    self.assertTrue(args.wait_terminal)
                    clock = Clock()
                    return original(args, api=github, clock=clock, sleep=clock.sleep,
                                    out=io.StringIO(), err=io.StringIO(), status_file=status_file)
                with mock.patch.object(watch, "watch", side_effect=observe):
                    code = watch.main(["--run-id", str(RUN_ID), "--repository", REPO,
                                       "--expected-tag", TAG, "--expected-commit", COMMIT,
                                       "--wait-terminal", "--once", "--status-file", str(path)])
                result = json.loads(path.read_text(encoding="utf-8"))
                self.assertEqual(code, expected)
                self.assertEqual(result["observer"]["exit_code"], expected)
                self.assertEqual(result["publication_gates_succeeded"], terminal)


if __name__ == "__main__":
    unittest.main()
