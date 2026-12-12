"""The GA4 registration workflow against a paginated fake Admin API. No network or credentials."""
from __future__ import annotations

from contextlib import redirect_stderr, redirect_stdout
from copy import deepcopy
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ga4_setup as setup


PROPERTY = "123456789"


class Admin:
    def __init__(self):
        self.parent = "properties/" + PROPERTY
        self.rows = {c: [] for c in setup.DEFINITIONS}
        self.rows["dataStreams"] = [
            {"type": "WEB_DATA_STREAM", "webStreamData": {"measurementId": measurement},
             "name": f"{self.parent}/dataStreams/{i}"} for i, measurement in enumerate(
                 ["G-OTHER", setup.ga4.MEASUREMENT_ID], 1)]
        self.posts = []
        self.next_create = None

    def store(self, collection, body):
        row = {**body, "name": f"{self.parent}/{collection}/{len(self.rows[collection]) + 1}"}
        self.rows[collection].append(row)
        return row

    def __call__(self, method, url, body=None):
        u = urlsplit(url)
        assert u.scheme == "https" and u.netloc == "analyticsadmin.googleapis.com"
        assert u.path.startswith("/v1beta/" + self.parent + "/")
        collection = u.path.rsplit("/", 1)[1]
        if method == "GET":
            assert body is None
            start = int(parse_qs(u.query).get("pageToken", ["0"])[0])
            rows = self.rows[collection]
            return {collection: deepcopy(rows[start:start + 1]), **(
                {"nextPageToken": str(start + 1)} if start + 1 < len(rows) else {})}
        assert method == "POST" and collection in setup.DEFINITIONS and not u.query
        assert body in setup.DEFINITIONS[collection]
        self.posts.append((collection, body.copy()))
        failure, self.next_create = self.next_create, None
        if failure == "absent":
            raise setup.RequestError()
        if failure == "rejected":
            raise setup.RequestError(403)
        result = self.store(collection, body)
        if failure == "lost":
            raise setup.RequestError(503)
        return result


class Registration(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.state = Path(self.temp.name) / "operator"
        self.admin = Admin()

    def test_plan_lists_seven_dimensions_metric_key_event_without_writes(self):
        info = setup.run(PROPERTY, self.admin)
        self.assertEqual(info["measurementId"], "G-4Z11DSB2BV")
        self.assertEqual(info["mode"], "plan")
        self.assertEqual(info["definitions"], {k: "missing" for k in (
            "download_platform", "release_version", "download_source", "download_method", "handoff_action",
            "metric_name", "metric_rating", "metric_value", "download_request")})
        self.assertFalse(self.state.exists())
        self.assertEqual(self.admin.posts, [])

    def test_registered_exactly_once_with_units_scope_and_counting_method(self):
        self.admin.store("keyEvents", {"eventName": "purchase", "countingMethod": "ONCE_PER_EVENT"})
        result = setup.run(PROPERTY, self.admin, self.state)
        self.assertEqual(len(self.admin.posts), 9)
        self.assertEqual(set(result["definitions"].values()), {"confirmed"})
        metrics = self.admin.rows["customMetrics"]
        self.assertEqual([(m["scope"], m["measurementUnit"]) for m in metrics], [("EVENT", "STANDARD")])
        keys = self.admin.rows["keyEvents"]
        self.assertEqual([(k["eventName"], k["countingMethod"]) for k in keys],
                         [("purchase", "ONCE_PER_EVENT"), ("download_request", "ONCE_PER_EVENT")])
        self.admin.rows["customDimensions"][0]["displayName"] = "Operator label"
        self.assertEqual(set(setup.run(PROPERTY, self.admin, self.state)["definitions"].values()), {"present"})
        self.assertEqual(len(self.admin.posts), 9)

    def test_rejects_wrong_web_stream_unsafe_property_and_foreign_resources_before_apply(self):
        self.admin.rows["dataStreams"][1]["webStreamData"] = {"measurementId": "G-OTHER"}
        with self.assertRaisesRegex(setup.SetupError, "exactly one web stream"):
            setup.run(PROPERTY, self.admin, self.state)
        for bad in ("properties/1", "1/../x", "１０", "0"):
            with self.assertRaisesRegex(setup.SetupError, "numeric"):
                setup.run(bad, self.admin, self.state)
        self.admin.rows["dataStreams"][1]["name"] = "properties/99/dataStreams/1"
        with self.assertRaisesRegex(setup.SetupError, "resource"):
            setup.run(PROPERTY, self.admin, self.state)
        self.assertEqual(self.admin.posts, [])
        self.assertFalse(self.state.exists())

    def test_conflicts_are_found_before_any_writes(self):
        for collection, wrong in [
            ("customDimensions", {"parameterName": "download_source", "scope": "USER"}),
            ("customDimensions", {"parameterName": "other", "scope": "EVENT", "displayName": "Download platform"}),
            ("customMetrics", {"parameterName": "download_platform", "scope": "EVENT", "measurementUnit": "STANDARD"}),
            ("customMetrics", {"parameterName": "metric_value", "scope": "EVENT", "measurementUnit": "SECONDS"}),
            ("keyEvents", {"eventName": "download_request", "countingMethod": "ONCE_PER_SESSION"}),
            ("keyEvents", {"eventName": "download_request", "countingMethod": "ONCE_PER_EVENT",
                           "defaultValue": {"currencyCode": "USD", "numericValue": 5}}),
        ]:
            with self.subTest(collection=collection, wrong=wrong):
                admin = Admin()
                admin.store(collection, wrong)
                with self.assertRaisesRegex(setup.SetupError, "conflict|registered under"):
                    setup.run(PROPERTY, admin, self.state)
                self.assertEqual(admin.posts, [])
                self.assertFalse(self.state.exists())

    def test_duplicate_and_invalid_pagination_block_creation(self):
        for _ in range(2):
            self.admin.store("keyEvents", setup.DEFINITIONS["keyEvents"][0])
        with self.assertRaisesRegex(setup.SetupError, "conflicting"):
            setup.run(PROPERTY, self.admin, self.state)
        with self.assertRaisesRegex(setup.SetupError, "pagination"):
            setup.run(PROPERTY, lambda *args: {"nextPageToken": "repeat"}, self.state)
        with self.assertRaisesRegex(setup.SetupError, "unexpected"):
            setup.run(PROPERTY, lambda *args: {"error": {}}, self.state)
        self.assertEqual(self.admin.posts, [])

    def test_reconciles_a_lost_success_response(self):
        self.admin.next_create = "lost"
        result = setup.run(PROPERTY, self.admin, self.state)
        self.assertEqual(set(result["definitions"].values()), {"confirmed"})
        self.assertEqual(len(self.admin.posts), 9)

    def test_uncertain_restart_waits_for_visibility_without_reposting(self):
        self.admin.next_create = "absent"
        with self.assertRaisesRegex(setup.SetupError, "create unconfirmed"):
            setup.run(PROPERTY, self.admin, self.state)
        with self.assertRaisesRegex(setup.SetupError, "previous create"):
            setup.run(PROPERTY, self.admin, self.state)
        self.assertEqual(len(self.admin.posts), 1)
        self.admin.store(*self.admin.posts[0])
        result = setup.run(PROPERTY, self.admin, self.state)
        self.assertTrue(all(v in ("confirmed", "present") for v in result["definitions"].values()))
        self.assertEqual(len(self.admin.posts), 9)

    def test_definitive_rejection_allows_later_retry(self):
        self.admin.next_create = "rejected"
        with self.assertRaisesRegex(setup.RequestError, "403"):
            setup.run(PROPERTY, self.admin, self.state)
        self.assertEqual(len(self.admin.posts), 1)
        setup.run(PROPERTY, self.admin, self.state)
        self.assertEqual(len(self.admin.posts), 10)

    def test_concurrent_operator_on_same_journal_cannot_repost_inflight_create(self):
        checked = False
        def race(method, url, body=None):
            nonlocal checked
            if method == "POST" and not checked:
                checked = True
                with self.assertRaisesRegex(setup.SetupError, "previous create"):
                    setup.run(PROPERTY, self.admin, self.state)
            return self.admin(method, url, body)
        setup.run(PROPERTY, race, self.state)
        self.assertTrue(checked)
        self.assertEqual(len(self.admin.posts), 9)

    def test_operator_credential_is_explicit_and_separate_from_dashboard_login(self):
        with patch.dict(os.environ, {"OPENRC_GA4_ACCESS_TOKEN": "dashboard-secret"}, clear=True):
            self.assertEqual(setup.credentials(False), ("dashboard-secret", {}))
            with self.assertRaisesRegex(setup.SetupError, "separate"):
                setup.credentials(True)
        env = {setup.OPERATOR_TOKEN_ENV: "dedicated-token", "OPENRC_GA4_ACCESS_TOKEN": "dashboard-secret"}
        with patch.dict(os.environ, env, clear=True), patch.object(setup.ga4, "access_token") as dashboard:
            self.assertEqual(setup.credentials(True), ("dedicated-token", {}))
            dashboard.assert_not_called()
            os.environ[setup.OPERATOR_TOKEN_ENV] = "dashboard-secret"
            with self.assertRaisesRegex(setup.SetupError, "separate"):
                setup.credentials(True)

    def test_cli_plan_reports_only_names_and_status(self):
        stdout, stderr = io.StringIO(), io.StringIO()
        def http(method, url, token, headers, body=None):
            self.assertEqual(token, "setup-secret")
            return self.admin(method, url, body)
        with patch.dict(os.environ, {setup.OPERATOR_TOKEN_ENV: "setup-secret"}, clear=True), \
             patch.object(setup, "admin_request", side_effect=http), redirect_stdout(stdout), redirect_stderr(stderr):
            self.assertEqual(setup.main(["plan", "--property", PROPERTY, "--state-dir", str(self.state)]), 0)
        self.assertEqual(json.loads(stdout.getvalue())["mode"], "plan")
        self.assertNotIn("secret", stdout.getvalue() + stderr.getvalue())
        self.assertFalse(self.state.exists())

    def test_transport_refuses_redirects_and_hides_upstream_error_text(self):
        redirect = setup._NoRedirect()
        self.assertIsNone(redirect.redirect_request(None, None, 302, "", {}, "https://elsewhere.invalid"))
        exc = setup.urllib.error.HTTPError("https://unit.invalid", 403, "credential-secret", {},
                                           io.BytesIO(b"echo credential-secret"))
        with patch.object(setup.urllib.request, "build_opener") as opener:
            opener.return_value.open.side_effect = exc
            with self.assertRaisesRegex(setup.RequestError, "^Admin API returned HTTP 403$"):
                setup.admin_request("GET", setup.ga4.ADMIN_API + "/properties/1", "credential-secret", {})


if __name__ == "__main__":
    unittest.main()
