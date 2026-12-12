import io
import json
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
import multiprocessing
import os
import sqlite3
import threading
import time
import unittest
from contextlib import closing, redirect_stderr, redirect_stdout
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest.mock import patch

from openrc_telemetry import report
from openrc_telemetry.cli import main
from openrc_telemetry.contract import ContractError, load_contracts
from openrc_telemetry.publisher import GitHub, Target, canonical_repository, publish
from openrc_telemetry.storage import AggStore

from .support import RELEASE, SCHEMA_DIR, TempDir, unix

WEEK = "2027-W02"
NOW = unix("2027-01-19T00:00:00Z")  # after Sunday 2027-01-17 + 47 h
REPO = "Owner/telemetry-ops"
BOT = "openrc-bot[bot]"
REPOSITORY_ID, ACTOR_ID, LABEL_ID = "R_test", "BOT_test", "LA_test"
TARGET = Target(REPO.lower(), REPOSITORY_ID, BOT.lower(), ACTOR_ID)
TOKEN = "ghp_FAKE_TOKEN_for_tests_0123456789"
contracts = load_contracts(SCHEMA_DIR)


class FakeGitHub:
    """Local GitHub issues API double with injectable failure modes."""

    def __init__(self):
        self.issues = []
        self.requests = []
        self.repo = {"id": REPOSITORY_ID, "nameWithOwner": REPO, "visibility": "PRIVATE", "label": {"id": LABEL_ID}}
        self.viewer = {"login": BOT, "id": ACTOR_ID}
        self.post_mode = "ok"       # ok | drop_after | drop_before | slow_after | 500_after | 422 | wrong_body
        self.list_mode = "ok"       # ok | 500 | redirect
        self.on_post = None
        self.on_list = None
        owner = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def _send(self, status, payload=None, headers=None):
                data = json.dumps(payload).encode() if payload is not None else b""
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                for name, value in (headers or {}).items():
                    self.send_header(name, value)
                self.end_headers()
                try:
                    self.wfile.write(data)
                except BrokenPipeError:
                    pass  # the read-timeout fixture has already closed the client socket

            def do_POST(self):
                if self.path != "/graphql" or self.headers.get("Authorization") != f"Bearer {TOKEN}":
                    return self._send(401, {})
                message = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                variables, query = message["variables"], message["query"]
                operation = query.split()[1].split("(")[0]
                owner.requests.append((operation, variables))
                if operation == "Target":
                    return self._send(200, {"data": {"viewer": owner.viewer, "node": owner.repo}})
                if operation == "Issues":
                    if owner.list_mode == "500":
                        return self._send(500, {})
                    if owner.list_mode == "redirect":
                        return self._send(302, {}, {"Location": "http://127.0.0.1:9/elsewhere"})
                    start, page_size = int(variables["after"] or 0), variables["limit"]
                    issues = [issue for issue in owner.issues if "pull_request" not in issue]
                    end = start + page_size
                    result = issues[start:end]
                    listing_visibility = owner.repo["visibility"]
                    if owner.on_list:
                        owner.on_list()
                    return self._send(200, {"data": {"node": {"visibility": listing_visibility, "issues": {
                        "nodes": result, "pageInfo": {"hasNextPage": end < len(issues), "endCursor": str(end)}}}}})
                if operation != "Create":
                    return self._send(400, {})
                payload = variables["input"]
                if owner.on_post:
                    owner.on_post(payload)
                mode = owner.post_mode
                if mode == "drop_before":
                    self.connection.close()
                    return
                if mode == "422":
                    return self._send(422, {"message": "Validation Failed"})
                issue = owner.add_issue(payload["title"], payload["body"])
                if mode == "drop_after":
                    self.connection.close()
                    return
                if mode == "slow_after":
                    time.sleep(1.0)
                if mode == "500_after":
                    return self._send(500, {})
                if mode == "wrong_body":
                    issue = {**issue, "body": "tampered"}
                issue = {**issue, "repository": {"id": owner.repo["id"], "visibility": owner.repo["visibility"]}}
                self._send(200, {"data": {"createIssue": {"issue": issue}}})

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.server.daemon_threads = True
        self.thread = threading.Thread(target=lambda: self.server.serve_forever(poll_interval=0.02), daemon=True)
        self.thread.start()
        self.url = f"http://127.0.0.1:{self.server.server_address[1]}"

    def add_issue(self, title, body, login=BOT, **extra):
        issue = {"number": len(self.issues) + 1, "title": title, "body": body, "user": {"login": login, "id": ACTOR_ID if login == BOT else "other"},
                 "state": "open", **extra}
        self.issues.append(issue)
        return issue

    def count(self, method):
        return sum(1 for m, _ in self.requests if m == method)

    def close(self):
        self.server.shutdown()
        self.server.server_close()


class PublisherCase(unittest.TestCase):
    def setUp(self):
        self._tmp = TempDir()
        self.dir = self._tmp.__enter__()
        self.agg = AggStore(self.dir / "aggregates.sqlite")
        self.fake = FakeGitHub()
        self.github = GitHub(self.fake.url, TOKEN, timeout=0.4)
        self.agg.put_day("2027-01-11", RELEASE, "gpu", "ready",
                         [{"gpu_family": "nvidia_rtx", "session_observations": 20,
                           "interval_sum_us": 20 * 600_000_000, "rendered_frames": 20 * 600 * 60,
                           "interval_histogram": [0, 20 * 600 * 60, 0, 0, 0, 0, 0, 0], "excluded_gap_count": 0}], NOW)
        self.title, self.body, self.digest = report.material(contracts, self.agg, WEEK, RELEASE)
        self.key = report.report_key(WEEK, RELEASE)

    def tearDown(self):
        self.fake.close()
        self.agg.close()
        self._tmp.__exit__()

    def go(self, *, execute=True, digest=None, now=NOW, github="default", bot=BOT,
           releases=frozenset({RELEASE}), agg=None, reconcile_only=False):
        return publish(self.agg if agg is None else agg, contracts, week=WEEK, release=RELEASE, repository=REPO,
                       approved_digest=digest or self.digest, execute=execute, now=now, releases=releases,
                       bot_author=bot, github=self.github if github == "default" else github,
                       repository_id=REPOSITORY_ID, actor_id=ACTOR_ID, reconcile_only=reconcile_only,
                       reviewed_target=TARGET.approval_digest(digest or self.digest, self.github.endpoint))

    def intent(self):
        return self.agg.get_publication(canonical_repository(REPO), self.key)


class GuardTests(PublisherCase):
    def test_unknown_or_changed_actor_and_visibility_block_creation(self):
        for field, value in (("visibility", "PUBLIC"), ("visibility", "INTERNAL"),
                             ("id", "R_new"), ("nameWithOwner", "another/project")):
            with self.subTest(field=field, value=value), patch.dict(self.fake.repo, {field: value}):
                with self.agg.transaction() as conn:
                    conn.execute("DELETE FROM publications")
                self.assertEqual(self.go().outcome, "review_required")
                self.assertEqual(self.fake.count("Create"), 0)
        with self.agg.transaction() as conn:
            conn.execute("DELETE FROM publications")
        with patch.dict(self.fake.viewer, {"id": "same_name_different_principal"}):
            self.assertEqual(self.go().outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_visibility_checked_again_after_discovery(self):
        self.fake.on_list = lambda: self.fake.repo.update(visibility="PUBLIC")
        self.assertEqual(self.go().outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_restore_first_reconciliation_can_never_blindly_create(self):
        # An old backup can omit the durable claim. The operator selects recovery mode before resuming writers.
        self.assertEqual(self.go(reconcile_only=True).outcome, "unknown")
        self.assertEqual(self.go().outcome, "unknown")
        self.assertEqual(self.fake.count("Create"), 0)
        self.fake.add_issue(self.title, self.body)
        self.assertEqual(self.go(reconcile_only=True).outcome, "published")
        self.fake.issues.clear()
        self.assertEqual(self.go(reconcile_only=True).outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_review_binds_both_repository_and_publisher_ids(self):
        for target in (Target(REPO.lower(), "other-repository", BOT, ACTOR_ID),
                       Target(REPO.lower(), REPOSITORY_ID, BOT, "other-actor")):
            result = publish(self.agg, contracts, week=WEEK, release=RELEASE, repository=REPO,
                             approved_digest=self.digest, execute=True, now=NOW, releases={RELEASE}, bot_author=BOT,
                             github=self.github, repository_id=target.repository_id, actor_id=target.actor_id,
                             reviewed_target=TARGET.approval_digest(self.digest, self.github.endpoint))
            self.assertEqual(result.outcome, "digest_mismatch")
        self.assertEqual(self.fake.requests, [])

    def test_a_legacy_intent_without_a_pinned_target_never_creates(self):
        self.agg.create_publication(REPO.lower(), self.key, self.digest, self.title, self.body, BOT, NOW)
        self.assertEqual(self.go().outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_repository_rename_cannot_bypass_an_unknown_prior_attempt(self):
        self.fake.post_mode = "drop_before"
        self.assertEqual(self.go().outcome, "unknown")
        renamed = Target("owner/renamed", REPOSITORY_ID, BOT.lower(), ACTOR_ID)
        self.fake.repo["nameWithOwner"] = renamed.repository
        second = publish(self.agg, contracts, week=WEEK, release=RELEASE, repository=renamed.repository,
                         approved_digest=self.digest, execute=True, now=NOW, releases={RELEASE}, bot_author=BOT,
                         github=self.github, repository_id=REPOSITORY_ID, actor_id=ACTOR_ID,
                         reviewed_target=renamed.approval_digest(self.digest, self.github.endpoint))
        self.assertEqual(second.outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 1)

    def test_same_login_with_a_different_node_id_is_a_conflict(self):
        self.fake.add_issue(self.title, self.body, user={"id": "BOT_other", "login": BOT})
        self.assertEqual(self.go().outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_reviewed_week_fences_a_reducer_started_before_cutoff(self):
        prepared, resume = threading.Event(), threading.Event()
        sunday = "2027-01-17"
        start = unix("2027-01-18T22:59:59Z")
        def late_writer():
            with closing(AggStore(self.agg.path)) as writer:
                prepared.set()
                self.assertTrue(resume.wait(4))
                writer.put_rollup(sunday, {}, start)
        with ThreadPoolExecutor(max_workers=1) as pool:
            flight = pool.submit(late_writer)
            try:
                self.assertTrue(prepared.wait(4))
                self.assertEqual(self.go().outcome, "published")
            finally:
                resume.set()
            with self.assertRaisesRegex(ContractError, "week_frozen"):
                flight.result()
        self.assertNotIn(sunday, self.agg.rollup_commits())
        self.assertEqual(report.material(contracts, self.agg, WEEK, RELEASE)[2], self.digest)

    def test_changed_digest_during_freeze_requires_a_new_review(self):
        freeze = self.agg.freeze_week
        with closing(AggStore(self.agg.path)) as writer:
            def finish_pending_reducer(days):
                writer.put_day(days[-1], RELEASE, "gpu", "no_data", [], NOW)
                freeze(days)
            with patch.object(self.agg, "freeze_week", side_effect=finish_pending_reducer):
                self.assertEqual(self.go().outcome, "digest_mismatch")
        self.assertIsNone(self.intent())
        self.assertEqual(self.fake.requests, [])

    def test_expiry_redacts_frozen_report_and_keeps_claim_state(self):
        self.fake.post_mode = "drop_before"
        self.assertEqual(self.go().outcome, "unknown")
        before = self.intent()
        cutoff = unix("2027-01-11T00:00:00Z") + 180 * 86400
        self.agg.purge(cutoff - 1)
        self.assertEqual(self.intent()["body"], self.body)
        self.agg.purge(cutoff)
        after = self.intent()
        self.assertEqual((after["title"], after["body"]), ("", ""))
        for k in ("digest", "state", "create_attempts", "issue_number", "review_digest"):
            self.assertEqual(after[k], before[k])
        self.assertEqual(self.go(now=cutoff).outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 1)

    def test_dry_run_prints_plan_without_side_effects(self):
        result = self.go(execute=False, github=None)
        self.assertEqual((result.outcome, result.exit_code), ("dry_run", 0))
        self.assertIn(self.digest, result.message)
        self.assertIn(REPO.lower(), result.message)
        self.assertIsNone(self.intent())
        self.assertEqual(self.fake.requests, [])

    def test_digest_mismatch_refuses_before_any_write(self):
        for digest in ("0" * 64, self.digest.upper(), ""):
            result = self.go(digest=digest or "x")
            self.assertEqual((result.outcome, result.exit_code), ("digest_mismatch", 2))
        self.assertIsNone(self.intent())
        self.assertEqual(self.fake.requests, [])

    def test_open_week_refused(self):
        result = self.go(now=unix("2027-01-18T22:59:59Z"))
        self.assertEqual(result.outcome, "not_closed")
        self.assertEqual(self.fake.requests, [])

    def test_unapproved_release_and_bad_inputs(self):
        with self.assertRaises(ContractError):
            self.go(releases=frozenset({"v9.9.9"}))
        with self.assertRaises(ContractError):
            publish(self.agg, contracts, week=WEEK, release=RELEASE, repository="not a repo",
                    approved_digest=self.digest, execute=False, now=NOW, releases=frozenset())
        with self.assertRaises(ContractError):  # an empty allowlist publishes nothing
            publish(self.agg, contracts, week=WEEK, release=RELEASE, repository=REPO,
                    approved_digest=self.digest, execute=False, now=NOW, releases=frozenset())
        self.assertEqual(self.go(bot="", github=self.github).outcome, "config_error")
        self.assertEqual(self.go(github=None).outcome, "config_error")

    def test_github_base_url_must_be_https_or_loopback(self):
        for url in ("http://example.com", "ftp://x", "file:///etc", "https://"):
            with self.assertRaises(ContractError):
                GitHub(url, TOKEN)
        GitHub("https://api.github.com", TOKEN)


class CreateTests(PublisherCase):
    def test_creates_once_records_intent_first_and_is_idempotent(self):
        seen = {}
        self.fake.on_post = lambda payload: seen.update(intent=self.intent(), payload=payload)
        result = self.go()
        self.assertEqual((result.outcome, result.issue_number, result.exit_code), ("published", 1, 0))
        # The durable intent existed, with the attempt flagged, before the POST arrived.
        self.assertEqual((seen["intent"]["state"], seen["intent"]["create_attempts"]), ("creating", 1))
        self.assertEqual(seen["payload"], {"title": self.title, "body": self.body, "repositoryId": REPOSITORY_ID, "labelIds": [LABEL_ID]})
        self.assertEqual(self.intent()["state"], "published")
        self.assertEqual(self.intent()["issue_number"], 1)
        before = list(self.fake.requests)
        again = self.go()
        self.assertEqual((again.outcome, again.issue_number), ("noop", 1))
        self.assertEqual(self.fake.requests, before)
        self.assertEqual(len(self.fake.issues), 1)

    def test_changed_report_after_intent_needs_review(self):
        self.fake.list_mode = "500"
        self.assertEqual(self.go().outcome, "pending")
        # Simulate a restored/edited archive. Ordinary reducers are fenced after finalization.
        with self.agg.transaction() as conn:
            conn.execute("UPDATE daily_status SET status='suppressed'")
        _, _, new_digest = report.material(contracts, self.agg, WEEK, RELEASE)
        result = self.go(digest=new_digest)
        self.assertEqual((result.outcome, result.exit_code), ("review_required", 3))
        self.assertEqual(self.go(digest=new_digest).outcome, "review_required")  # sticky
        self.assertEqual(self.fake.count("Create"), 0)

    def test_pagination_finds_issue_on_a_later_page(self):
        for n in range(250):
            self.fake.add_issue(f"unrelated {n}", "x", login="someone")
        self.fake.add_issue(self.title, self.body)
        result = self.go()
        self.assertEqual((result.outcome, result.issue_number), ("published", 251))
        self.assertEqual(self.fake.count("Create"), 0)
        self.assertEqual(self.fake.count("Issues"), 3)

    def test_pull_requests_and_other_authors_do_not_block_or_bind(self):
        self.fake.add_issue(self.title, self.body, pull_request={"url": "x"})
        self.fake.add_issue(self.title, self.body, login="intruder")
        result = self.go()
        self.assertEqual((result.outcome, result.issue_number), ("published", 3))
        self.assertEqual(self.fake.count("Create"), 1)

    def test_crlf_and_trailing_newline_normalisation_still_matches(self):
        self.fake.add_issue(self.title, self.body.replace("\n", "\r\n").rstrip() )
        result = self.go()
        self.assertEqual((result.outcome, self.fake.count("Create")), ("published", 0))


class ReconcileTests(PublisherCase):
    def test_exact_existing_issue_is_bound_without_creating(self):
        self.fake.add_issue(self.title, self.body)
        result = self.go()
        self.assertEqual((result.outcome, result.issue_number), ("published", 1))
        self.assertEqual(self.fake.count("Create"), 0)

    def test_altered_same_key_issue_requires_review_and_is_sticky(self):
        for title, body in ((self.title, "edited body"),
                            ("different title", self.body),
                            ("another", f"hello <!-- openrc-telemetry:{self.key} --> world")):
            self.setUp_clean()
            self.fake.add_issue(title, body)
            result = self.go()
            self.assertEqual((result.outcome, result.exit_code), ("review_required", 3), title)
            self.assertEqual(self.go().outcome, "review_required")
            self.assertEqual(self.fake.count("Create"), 0)

    def setUp_clean(self):
        self.fake.issues.clear()
        self.fake.requests.clear()
        with self.agg.transaction() as conn:
            conn.execute("DELETE FROM publications")

    def test_exact_plus_altered_or_duplicate_exact_requires_review(self):
        self.fake.add_issue(self.title, self.body)
        self.fake.add_issue(self.title, "altered")
        self.assertEqual(self.go().outcome, "review_required")
        self.setUp_clean()
        self.fake.add_issue(self.title, self.body)
        self.fake.add_issue(self.title, self.body)
        self.assertEqual(self.go().outcome, "review_required")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_incomplete_discovery_never_creates(self):
        self.fake.list_mode = "500"
        result = self.go()
        self.assertEqual((result.outcome, result.exit_code), ("pending", 4))
        self.assertEqual(self.fake.count("Create"), 0)
        self.fake.list_mode = "redirect"   # redirects are never followed
        self.assertEqual(self.go().outcome, "pending")
        self.assertEqual(self.fake.count("Issues"), 2)
        self.assertEqual(self.fake.count("Create"), 0)
        self.fake.list_mode = "ok"
        self.assertEqual(self.go().outcome, "published")

    def test_definitive_refusal_allows_a_clean_retry(self):
        self.fake.post_mode = "422"
        result = self.go()
        self.assertEqual((result.outcome, result.exit_code), ("rejected", 5))
        self.assertEqual((self.intent()["state"], self.intent()["create_attempts"]), ("creating", 0))
        self.fake.post_mode = "ok"
        self.assertEqual(self.go().outcome, "published")
        self.assertEqual(len(self.fake.issues), 1)

    def test_created_issue_that_differs_from_the_report_needs_review(self):
        self.fake.post_mode = "wrong_body"
        self.assertEqual(self.go().outcome, "review_required")


def _publish_in_process(db_path, github_url, digest):
    with closing(AggStore(db_path)) as store:
        result = publish(store, contracts, week=WEEK, release=RELEASE, repository=REPO,
                         approved_digest=digest, execute=True, now=NOW, releases={RELEASE},
                         bot_author=BOT, github=GitHub(github_url, TOKEN, timeout=10), repository_id=REPOSITORY_ID,
                         actor_id=ACTOR_ID, reviewed_target=TARGET.approval_digest(digest, github_url + "/graphql"))
        return result.outcome


class ConcurrentPublisherTests(PublisherCase):
    def test_independent_processes_share_the_durable_claim(self):
        discovery = threading.Barrier(2, timeout=10)
        self.fake.on_list = discovery.wait
        with ProcessPoolExecutor(max_workers=2, mp_context=multiprocessing.get_context("spawn")) as processes:
            workers = [processes.submit(_publish_in_process, str(self.agg.path), self.fake.url, self.digest)
                       for _ in range(2)]
            outcomes = [worker.result(timeout=20) for worker in workers]
        self.assertIn("published", outcomes)
        self.assertTrue(set(outcomes) <= {"published", "pending", "noop"})
        self.assertEqual(self.fake.count("Create"), 1)
        self.assertEqual((self.intent()["state"], self.intent()["issue_number"]), ("published", 1))

    def test_initial_and_parked_intents_allow_only_one_create(self):
        for preexisting in (False, True):
            with self.subTest(preexisting=preexisting):
                with self.agg.transaction() as conn:
                    conn.execute("DELETE FROM publications")
                self.fake.issues.clear()
                self.fake.requests.clear()
                if preexisting:
                    self.fake.list_mode = "500"
                    self.assertEqual(self.go().outcome, "pending")
                    self.fake.list_mode = "ok"
                initial_read = threading.Barrier(2, timeout=5)
                discovery = threading.Barrier(2, timeout=5)

                class Store(AggStore):
                    def get_publication(self, repository, key):
                        result = super().get_publication(repository, key)
                        if result is None:
                            initial_read.wait()
                        return result

                class Client(GitHub):
                    def list_issues(self, repo):
                        result = super().list_issues(repo)
                        discovery.wait()
                        return result

                def run():
                    with closing(Store(self.agg.path)) as store:
                        return self.go(agg=store, github=Client(self.fake.url, TOKEN, timeout=5)).outcome

                with ThreadPoolExecutor(max_workers=2) as pool:
                    outcomes = list(pool.map(lambda _: run(), range(2)))
                self.assertIn("published", outcomes)
                self.assertTrue(set(outcomes) <= {"published", "pending", "noop"})
                self.assertEqual(self.fake.count("Create"), 1)
                self.assertEqual((self.intent()["state"], self.intent()["issue_number"]), ("published", 1))

    def test_inflight_success_cannot_overwrite_sticky_review(self):
        dispatch = threading.Event()
        reply = threading.Event()

        def wait_for_reviewer(_payload):
            dispatch.set()
            reply.wait(5)

        self.fake.on_post = wait_for_reviewer
        with closing(AggStore(self.agg.path)) as store, ThreadPoolExecutor(max_workers=1) as pool:
            flight = pool.submit(self.go, agg=store, github=GitHub(self.fake.url, TOKEN, timeout=5))
            try:
                self.assertTrue(dispatch.wait(5))
                self.fake.add_issue(self.title, "changed report")
                self.assertEqual(self.go().outcome, "review_required")
            finally:
                reply.set()
            self.assertEqual(flight.result().outcome, "review_required")
        self.assertEqual(self.intent()["state"], "review_required")
        self.assertEqual(self.fake.count("Create"), 1)

    def test_late_positive_conflict_evidence_still_requires_review(self):
        for post_mode in ("ok", "wrong_body"):
            with self.subTest(post_mode=post_mode):
                with self.agg.transaction() as conn:
                    conn.execute("DELETE FROM publications")
                self.fake.issues.clear()
                self.fake.requests.clear()
                self.fake.post_mode = post_mode
                dispatch = threading.Event()
                reply = threading.Event()

                def wait_for_reconciliation(_payload):
                    dispatch.set()
                    reply.wait(5)

                self.fake.on_post = wait_for_reconciliation
                with closing(AggStore(self.agg.path)) as store, ThreadPoolExecutor(max_workers=1) as pool:
                    flight = pool.submit(self.go, agg=store, github=GitHub(self.fake.url, TOKEN, timeout=5))
                    try:
                        self.assertTrue(dispatch.wait(5))
                        issue = self.fake.add_issue(self.title, self.body)
                        reconciled = self.go()
                        self.assertEqual((reconciled.outcome, reconciled.issue_number), ("published", issue["number"]))
                    finally:
                        reply.set()
                    self.assertEqual(flight.result().outcome, "review_required")
                self.assertEqual(self.intent()["state"], "review_required")
                self.assertEqual(self.fake.count("Create"), 1)

    def test_revision_fences_claims_against_a_refusal_and_later_retry(self):
        self.fake.list_mode = "500"
        self.assertEqual(self.go().outcome, "pending")
        original = self.intent()
        self.assertTrue(self.agg.update_publication(original, NOW, create_attempts=1))
        claim = self.intent()
        self.assertTrue(self.agg.update_publication(claim, NOW, create_attempts=0))
        self.assertFalse(self.agg.update_publication(original, NOW, create_attempts=1))
        self.assertTrue(self.agg.update_publication(self.intent(), NOW, create_attempts=1))
        self.assertFalse(self.agg.update_publication(claim, NOW, create_attempts=0))
        self.assertEqual(self.intent()["create_attempts"], 1)

    def test_writer_upgrades_a_legacy_intent_without_resetting_uncertainty(self):
        self.fake.list_mode = "500"
        self.assertEqual(self.go().outcome, "pending")
        self.agg.update_publication(self.intent(), NOW, create_attempts=1)
        self.agg.close()
        with closing(sqlite3.connect(self.agg.path)) as conn:
            conn.execute("ALTER TABLE publications DROP COLUMN revision")
        with closing(AggStore(self.agg.path, read_only=True)) as reader:
            self.assertEqual(self.go(agg=reader, execute=False).outcome, "dry_run")
        self.fake.list_mode = "ok"
        self.assertEqual(self.go().outcome, "unknown")
        self.assertEqual(self.intent()["create_attempts"], 1)
        self.assertEqual(self.fake.count("Create"), 0)


class UnknownOutcomeTests(PublisherCase):
    def assert_unknown_then_reconciled(self, mode, create_visible=True):
        self.fake.post_mode = mode
        first = self.go()
        self.assertEqual((first.outcome, first.exit_code), ("unknown", 4), mode)
        self.assertEqual(self.intent()["state"], "unknown")
        self.assertEqual(self.fake.count("Create"), 1)
        self.fake.post_mode = "ok"
        second = self.go()
        self.assertEqual(self.fake.count("Create"), 1, "must reconcile instead of creating again")
        if create_visible:
            self.assertEqual((second.outcome, second.issue_number), ("published", 1))
            self.assertEqual(self.intent()["state"], "published")
        else:
            self.assertEqual(second.outcome, "unknown")
            self.assertEqual(self.go().outcome, "unknown")
            self.assertEqual(self.fake.count("Create"), 1)

    def test_connection_dropped_after_server_created_issue(self):
        self.assert_unknown_then_reconciled("drop_after")

    def test_read_timeout_after_server_created_issue(self):
        self.assert_unknown_then_reconciled("slow_after")

    def test_gateway_error_after_server_created_issue(self):
        self.assert_unknown_then_reconciled("500_after")

    def test_dropped_before_creation_stays_unknown_and_never_recreates(self):
        self.assert_unknown_then_reconciled("drop_before", create_visible=False)
        self.assertEqual(len(self.fake.issues), 0)

    def test_crash_between_attempt_mark_and_result_is_treated_as_unknown(self):
        self.agg.create_publication(canonical_repository(REPO), self.key, self.digest, self.title, self.body,
                                    BOT.lower(), NOW, TARGET.approval_digest(self.digest, self.github.endpoint))
        self.assertTrue(self.agg.update_publication(self.intent(), NOW, create_attempts=1))
        result = self.go()
        self.assertEqual(result.outcome, "unknown")
        self.assertEqual(self.fake.count("Create"), 0)

    def test_token_is_sent_only_as_bearer_and_never_printed(self):
        self.fake.post_mode = "drop_after"
        result = self.go()
        self.assertNotIn(TOKEN, result.message)


class CliTests(PublisherCase):
    def run_cli(self, *argv, token=TOKEN):
        env = {"OPENRC_TELEMETRY_DATA_DIR": str(self.dir), "OPENRC_TELEMETRY_SCHEMA_DIR": str(SCHEMA_DIR),
               "OPENRC_TELEMETRY_RELEASES": RELEASE, "OPENRC_TELEMETRY_GITHUB_API": self.fake.url,
               "OPENRC_TELEMETRY_BOT_AUTHOR": BOT, "GITHUB_TOKEN": token}
        saved = {k: os.environ.get(k) for k in env}
        os.environ.update(env)
        out, err = io.StringIO(), io.StringIO()
        try:
            with redirect_stdout(out), redirect_stderr(err), patch("openrc_telemetry.cli.time.time", return_value=NOW):
                code = main(list(argv))
        finally:
            for key, value in saved.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value
        return code, out.getvalue() + err.getvalue()

    PAST_WEEK = "2026-W40"   # 2026-09-28 .. 2026-10-04, closed in real time

    def past_digest(self):
        self.agg.put_day("2026-09-29", RELEASE, "gpu", "ready",
                         [{"gpu_family": "nvidia_rtx", "session_observations": 20,
                           "interval_sum_us": 20 * 600_000_000, "rendered_frames": 20 * 600 * 60,
                           "interval_histogram": [0, 20 * 600 * 60, 0, 0, 0, 0, 0, 0], "excluded_gap_count": 0}], NOW)
        return report.material(contracts, self.agg, self.PAST_WEEK, RELEASE)

    def test_default_dry_run_then_execute_posts_once(self):
        title, body, digest = self.past_digest()
        base = ["publish", "--week", self.PAST_WEEK, "--release", RELEASE, "--repo", REPO,
                "--repository-id", REPOSITORY_ID, "--actor-id", ACTOR_ID, "--reviewed-target", TARGET.approval_digest(digest, self.github.endpoint)]
        code, output = self.run_cli(*base, "--approved-digest", digest)
        self.assertEqual((code, self.fake.requests), (0, []))
        self.assertIn("dry_run: dry-run: would post", output)
        code, output = self.run_cli(*base, "--approved-digest", "0" * 64, "--execute")
        self.assertEqual((code, self.fake.requests), (2, []))
        self.assertIn("digest_mismatch", output)
        code, output = self.run_cli(*base, "--approved-digest", digest, "--execute")
        self.assertEqual(code, 0)
        self.assertIn("published: created issue #1", output)
        self.assertNotIn(TOKEN, output)
        self.assertEqual(self.fake.issues[0]["title"], title)
        code, output = self.run_cli(*base, "--approved-digest", digest, "--execute")
        self.assertEqual((code, self.fake.count("Create")), (0, 1))
        self.assertIn("noop", output)

    def test_execute_without_token_is_a_config_error(self):
        _, _, digest = self.past_digest()
        code, output = self.run_cli("publish", "--week", self.PAST_WEEK, "--release", RELEASE, "--repo", REPO,
                                    "--approved-digest", digest, "--execute", token="")
        self.assertEqual(code, 2)
        self.assertIn("config_error", output)

    def test_cli_rejects_both_flags(self):
        with self.assertRaises(SystemExit), redirect_stderr(io.StringIO()):
            main(["publish", "--week", WEEK, "--release", RELEASE, "--repo", REPO, "--approved-digest", "x",
                  "--dry-run", "--execute"])


if __name__ == "__main__":
    unittest.main()
