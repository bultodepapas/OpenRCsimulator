"""Independent read-only HTTP and evidence-boundary tests for the local console."""

from copy import deepcopy
import http.client
import json
import os
from pathlib import Path
import tempfile
import threading
import time
import unittest
from unittest import mock

from tools.testqueue import agent_view, console_server, pool


class ConsoleServerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-console-test-",
                                                 dir=None if os.name == "nt" else "/tmp")
        self.addCleanup(self.temp.cleanup)
        # Production readers receive canonical roots. Windows temporary paths
        # may contain an 8.3 alias that differs from Reader.root.resolve().
        self.base = Path(self.temp.name).resolve()
        self.root = self.base / "pool"
        self.logs = self.base / "logs"
        self.config = self.base / "config.json"
        self.root.mkdir()
        self.logs.mkdir()
        self.write_json(self.config, {
            "state_root": str(self.root),
            "hosts": [{"id": "linux", "platform": "linux", "ssh": "example-host"}],
        })
        self.server = console_server.ConsoleServer(0, self.config, self.logs)
        self.port = self.server.server_port
        self.thread = threading.Thread(target=self.server.serve_forever,
                                       kwargs={"poll_interval": 0.01}, daemon=True)
        self.thread.start()
        self.addCleanup(self.stop_server)

    def stop_server(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=2)
        self.assertFalse(self.thread.is_alive(), "owned HTTP server did not stop")

    @staticmethod
    def write_json(path, value):
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value), encoding="utf-8")

    def call(self, path, *, method="GET", headers=None, body=None):
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=3)
        try:
            connection.request(method, path, body=body, headers=headers or {})
            response = connection.getresponse()
            return response.status, dict(response.getheaders()), response.read()
        finally:
            connection.close()

    def observation(self):
        """Wait only for this owned server's first asynchronous disk refresh."""
        deadline = time.monotonic() + 2
        while True:
            status, _, body = self.call("/api/snapshot")
            self.assertEqual(status, 200, body)
            value = json.loads(body)
            if value.get("refreshing") is not True and "sources" in value:
                return value
            if time.monotonic() >= deadline:
                self.fail(f"console did not complete its first refresh: {value}")
            time.sleep(0.01)

    def event(self, number, **extra):
        return {"schema_version": 1, "event": "mcp.call.finished", "event_id": f"e{number}",
                "ts": f"2026-11-29T00:00:{number:02d}Z", **extra}

    def write_events(self, *records):
        (self.logs / "mcp-events.jsonl").write_text(
            "".join(json.dumps(item) + "\n" for item in records), encoding="utf-8")

    def write_request(self, *, receipt=None, collection=None, status=None, result="PASSED"):
        identifier = "job123"
        done = {"state": "FINISHED", "outcome": "PASSED", "evidence": "COMPLETE", "cleanup": "CONFIRMED"}
        collection = collection if collection is not None else {
            "pool_job": identifier, "pool_outcome": "PASSED", "diagnostic_only": False,
            "collection_format": console_server.COLLECTION_FORMAT,
        }
        row = {"request_id": identifier, "phase": "DONE",
               "input": {"script": "res://tests/test_math3d.gd", "platform": "linux"},
               "status": status if status is not None else done, "collection": collection}
        request_dir = self.root / "mcp" / "request123"
        self.write_json(request_dir / "request.json", {"jobs": [row["input"]]})
        self.write_json(request_dir / "supervisor.json", {"state": "FINISHED", "result": result})
        self.write_json(request_dir / "batch.json", {"result": result, "jobs": [row]})
        if receipt is not None:
            self.write_json(self.root / "jobs" / f"{identifier}.json", receipt)
        return request_dir, row

    def valid_receipt(self):
        return {"request_id": "job123", "state": "SUBMITTED", "host": "linux",
                "last_status": {"state": "FINISHED", "outcome": "PASSED", "evidence": "COMPLETE",
                                "cleanup": "CONFIRMED"}}

    def test_binds_only_loopback_on_ephemeral_port(self):
        self.assertEqual(self.server.server_address[0], "127.0.0.1")
        self.assertGreater(self.port, 0)
        self.assertEqual(self.call("/")[0], 200)

    def test_static_allowlist_and_traversal_refusal(self):
        for path in ("/", "/index.html", "/app.js", "/style.css"):
            with self.subTest(path=path):
                status, _, body = self.call(path)
                self.assertEqual(status, 200)
                self.assertTrue(body)
        for path in ("/console_server.py", "/.git/config", "/../console_server.py",
                     "/%2e%2e/console_server.py", "/%2e%2e%2fconsole_server.py",
                     "/api/snapshot/../config.json", "/favicon.ico"):
            with self.subTest(path=path):
                status, _, body = self.call(path)
                self.assertEqual(status, 404)
                self.assertNotIn(b"state_root", body)

    def test_rejects_untrusted_host_origin_and_fetch_site(self):
        good = f"127.0.0.1:{self.port}"
        hostile = [
            {"Host": "attacker.example"},
            {"Host": f"127.0.0.1:{self.port}.attacker.example"},
            {"Host": good, "Origin": "https://attacker.example"},
            {"Host": good, "Origin": f"http://127.0.0.1:{self.port + 1}"},
            {"Host": good, "Origin": "null"},
            {"Host": good, "Sec-Fetch-Site": "cross-site"},
            {"Host": good, "Sec-Fetch-Site": "same-site"},
        ]
        for headers in hostile:
            with self.subTest(headers=headers):
                self.assertEqual(self.call("/api/snapshot", headers=headers)[0], 403)
        self.assertEqual(self.call("/", headers={"Host": good, "Origin": f"http://{good}",
                                                "Sec-Fetch-Site": "same-origin"})[0], 200)

    def test_security_headers_and_head_have_no_body(self):
        for path, expected in (("/", 200), ("/api/snapshot", 200), ("/missing", 404)):
            with self.subTest(path=path):
                status, headers, _ = self.call(path)
                self.assertEqual(status, expected)
                normalized = {key.lower(): value for key, value in headers.items()}
                self.assertEqual(normalized.get("cache-control"), "no-store")
                self.assertEqual(normalized.get("x-content-type-options"), "nosniff")
                self.assertEqual(normalized.get("x-frame-options"), "DENY")
                self.assertIn("default-src 'self'", normalized.get("content-security-policy", ""))
                self.assertIn("object-src 'none'", normalized.get("content-security-policy", ""))
                self.assertNotIn("access-control-allow-origin", normalized)
        status, headers, body = self.call("/", method="HEAD")
        self.assertEqual(status, 200)
        self.assertEqual(body, b"")
        self.assertGreater(int(headers["Content-Length"]), 0)

    def test_mutating_methods_are_refused_without_touching_inputs(self):
        self.write_request(receipt=self.valid_receipt())
        self.write_events(self.event(1))
        self.observation()

        def contents():
            return {str(path.relative_to(self.base)): path.read_bytes()
                    for path in self.base.rglob("*") if path.is_file()}

        before = contents()
        for method in ("POST", "PUT", "PATCH", "DELETE", "OPTIONS"):
            for path in ("/api/snapshot", "/api/events.jsonl", "/"):
                with self.subTest(method=method, path=path):
                    status, headers, _ = self.call(path, method=method, body=b'{"delete":true}')
                    self.assertEqual(status, 405)
                    self.assertNotIn("Access-Control-Allow-Origin", headers)
        self.assertEqual(contents(), before)

    def test_download_returns_redacted_valid_jsonl(self):
        self.write_events(self.event(1, detail={"owner_handle": "HANDLE_PRIVATE_314",
                                               "password": "PASSWORD_PRIVATE_314",
                                               "message": "token=TOKEN_PRIVATE_314"},
                                     authorization="Bearer BEARER_PRIVATE_314"))
        self.observation()
        status, headers, body = self.call("/api/events.jsonl")
        self.assertEqual(status, 200)
        self.assertIn("ndjson", headers["Content-Type"])
        self.assertIn("attachment", headers["Content-Disposition"])
        for secret in (b"HANDLE_PRIVATE_314", b"PASSWORD_PRIVATE_314", b"TOKEN_PRIVATE_314",
                       b"BEARER_PRIVATE_314"):
            self.assertNotIn(secret, body)
        records = [json.loads(line) for line in body.splitlines()]
        self.assertEqual(len(records), 1)
        self.assertEqual(records[0]["event_id"], "e1")
        self.assertEqual(records[0]["detail"]["password"], "[redacted]")

    def test_absent_and_corrupt_sources_are_visible_without_creating_them(self):
        self.config.unlink()
        self.logs.rmdir()
        value = self.observation()
        self.assertFalse(value["sources"]["pool"]["available"])
        self.assertFalse(value["sources"]["logs"]["available"])
        self.assertTrue(value["warnings"])
        self.assertFalse(self.config.exists())
        self.assertFalse(self.logs.exists())
        self.config.write_text('{"state_root":', encoding="utf-8")
        _, _, info = console_server.read_pool(self.config)
        self.assertFalse(info["available"])
        self.assertTrue(info["error"])

    def test_partial_corrupt_and_torn_log_lines_are_skipped_and_reported(self):
        good1 = json.dumps(self.event(1)).encode()
        good2 = json.dumps(self.event(2)).encode()
        (self.logs / "mcp-events.jsonl").write_bytes(good1 + b'\n{"torn":\n' + good2 +
                                                      b'\n\xff\n{"schema_version":1')
        value = self.observation()
        self.assertEqual({item["event_id"] for item in value["events"]}, {"e1", "e2"})
        self.assertEqual(value["sources"]["logs"]["malformed_lines"], 3)
        self.assertTrue(any("malformed" in warning.lower() for warning in value["warnings"]))
        status, _, body = self.call("/api/events.jsonl")
        self.assertEqual(status, 200)
        self.assertEqual(len([json.loads(line) for line in body.splitlines()]), 2)

    def test_event_count_and_byte_limits_are_reported(self):
        self.write_events(*(self.event(i) for i in range(1, 7)))
        with mock.patch.object(console_server, "MAX_EVENTS", 3):
            value = self.observation()
        self.assertEqual(len(value["events"]), 3)
        self.assertTrue(value["sources"]["logs"]["truncated"])
        self.assertEqual({event["event_id"] for event in value["events"]}, {"e4", "e5", "e6"})

        # A bounded tail cannot make an oversized or partial record appear valid.
        (self.logs / "mcp-events.jsonl").write_bytes(b"x" * 1024 + b"\n" + json.dumps(self.event(7)).encode() + b"\n")
        with mock.patch.object(console_server, "LOG_BUDGET", 256):
            events, info = console_server.read_events(self.logs)
        self.assertTrue(info["truncated"])
        self.assertLessEqual(len(events), 1)
        self.assertTrue(all(item["event_id"] == "e7" for item in events))

    def test_scan_and_receipt_read_limits_refuse_partial_json(self):
        entries = self.base / "many"
        entries.mkdir()
        for number in range(6):
            (entries / str(number)).write_text("x", encoding="utf-8")
        reader = console_server.Reader(entries, budget=128)
        with mock.patch.object(console_server, "SCAN_LIMIT", 2):
            found = reader.entries(entries)
        self.assertEqual(len(found), 2)
        self.assertTrue(reader.truncated)
        large = entries / "large.json"
        large.write_text(json.dumps({"value": "x" * 1000}), encoding="utf-8")
        bounded = console_server.Reader(entries, budget=64)
        self.assertEqual(bounded.json(large, limit=64), {})
        self.assertTrue(bounded.truncated)
        self.assertGreaterEqual(bounded.remaining, 0)

    def test_stale_fleet_cache_is_not_reported_as_live_idle(self):
        self.write_json(self.root / "fleet-cache.json", {
            "observed_at": time.time() - 600,
            "hosts": [{"id": "linux", "online": True, "busy": False, "pool_jobs_active": 0}],
        })
        value = self.observation()
        self.assertEqual(len(value["fleet"]), 1)
        host = value["fleet"][0]
        self.assertEqual(host["state"], "STALE")
        self.assertGreaterEqual(host["age_seconds"], 590)
        self.assertEqual(host["evidence_observation"], "CACHED_METADATA")

    def test_observation_never_constructs_pool_or_probes_hosts(self):
        self.write_events(self.event(1))
        with mock.patch.object(pool.Pool, "__init__", side_effect=AssertionError("constructed Pool")), \
             mock.patch.object(pool.Pool, "probe", side_effect=AssertionError("probed fleet")), \
             mock.patch.object(pool.Pool, "remote", side_effect=AssertionError("remote RPC")), \
             mock.patch.object(agent_view, "fleet", side_effect=AssertionError("live fleet view")):
            value = self.observation()
        self.assertEqual(value["summary"]["events"], 1)

    def test_receipt_secrets_handles_and_unknown_fields_are_not_returned(self):
        sentinel = "OPAQUE_PRIVATE_RECEIPT_CONTENT_314"
        receipt = self.valid_receipt()
        receipt.update(owner_handle=sentinel, arbitrary_field=sentinel)
        receipt["last_status"]["unknown_payload"] = sentinel
        request_dir, row = self.write_request(receipt=receipt)
        row["input"]["unknown_payload"] = sentinel
        row["status"]["unknown_payload"] = sentinel
        row["collection"]["unknown_payload"] = sentinel
        self.write_json(request_dir / "batch.json", {"result": "PASSED", "jobs": [row], "unknown": sentinel})
        self.write_json(request_dir / "request.json", {"jobs": [row["input"]], "credential": sentinel})
        value = self.observation()
        self.assertNotIn(sentinel, json.dumps(value))
        status, _, body = self.call("/api/snapshot")
        self.assertEqual(status, 200)
        self.assertNotIn(sentinel.encode(), body)

    def test_linked_receipt_is_not_followed_or_used_to_certify_a_pass(self):
        self.write_request(receipt=self.valid_receipt())
        outside = self.base / "other-owner.json"
        outside.write_text(json.dumps({**self.valid_receipt(), "private_payload": "LINKED_PRIVATE_314"}),
                           encoding="utf-8")
        path = self.root / "jobs" / "job123.json"
        path.unlink()
        try:
            path.symlink_to(outside)
        except (NotImplementedError, OSError) as error:
            self.skipTest(f"creating symlinks is unavailable: {error}")
        value = self.observation()
        request = value["requests"][0]
        self.assertNotEqual(request["state"], "PASSED")
        self.assertTrue(request["recovery_required"])
        self.assertNotIn("LINKED_PRIVATE_314", json.dumps(value))
        self.assertTrue(outside.exists())

    @unittest.skipUnless(hasattr(os, "mkfifo"), "FIFO support is required")
    def test_nonregular_receipt_does_not_block_the_console(self):
        self.write_request()
        path = self.root / "jobs" / "job123.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        os.mkfifo(path)
        value = self.observation()
        self.assertNotEqual(value["requests"][0]["state"], "PASSED")
        self.assertTrue(value["requests"][0]["recovery_required"])
        self.assertTrue(value["sources"]["pool"]["error"])

    def test_missing_and_legacy_receipts_cannot_certify_a_pass(self):
        self.write_request()
        _, requests, _ = console_server.read_pool(self.config)
        self.assertEqual(len(requests), 1)
        self.assertNotEqual(requests[0]["state"], "PASSED")
        self.assertTrue(requests[0]["recovery_required"])
        self.assertNotEqual(requests[0]["jobs"][0]["outcome"], "PASSED")

        legacy = {"state": "SUBMITTED", "host": "linux",
                  "last_status": {"state": "FINISHED", "outcome": "NOT_DISPATCHED"}}
        self.write_json(self.root / "jobs" / "job123.json", legacy)
        _, requests, _ = console_server.read_pool(self.config)
        self.assertNotEqual(requests[0]["state"], "PASSED")
        self.assertTrue(requests[0]["recovery_required"])

    def test_waiting_before_first_dispatch_needs_no_receipt(self):
        directory, row = self.write_request(result="INCOMPLETE")
        row["phase"] = "WAITING"
        row["status"] = {"state": "WAITING", "reason_code": "NO_ELIGIBLE_HOST"}
        row.pop("collection")
        self.write_json(directory / "batch.json", {"result": "INCOMPLETE", "jobs": [row]})
        _, requests, info = console_server.read_pool(self.config)
        self.assertEqual(requests[0]["jobs"][0]["phase"], "WAITING")
        self.assertIsNone(info["error"], info)

    def test_missing_or_wrong_collection_never_certifies_a_pass(self):
        for collection in ({}, {"pool_job": "another", "pool_outcome": "PASSED",
                                 "collection_format": console_server.COLLECTION_FORMAT, "diagnostic_only": False},
                           {"pool_job": "job123", "pool_outcome": "PASSED", "diagnostic_only": False}):
            with self.subTest(collection=collection):
                self.write_request(receipt=self.valid_receipt(), collection=collection)
                _, requests, _ = console_server.read_pool(self.config)
                self.assertNotEqual(requests[0]["state"], "PASSED")
                self.assertNotEqual(requests[0]["jobs"][0]["outcome"], "PASSED")

    def test_inconsistent_receipt_cannot_be_displayed_as_passed_over_http(self):
        self.write_request(receipt={"request_id": "job123", "state": "PREPARING", "host": "linux",
                                    "last_status": {"state": "RUNNING"}})
        value = self.observation()
        self.assertEqual(len(value["requests"]), 1)
        request = value["requests"][0]
        self.assertNotEqual(request["state"], "PASSED")
        self.assertTrue(request["recovery_required"])
        self.assertNotEqual(request["jobs"][0]["outcome"], "PASSED")

    def test_failed_or_wrong_identity_receipt_cannot_certify_pass(self):
        for receipt in (
            {**self.valid_receipt(), "request_id": "other"},
            {**self.valid_receipt(), "last_status": {"state": "FINISHED", "outcome": "TEST_FAILED",
                                                     "cleanup": "CONFIRMED", "evidence": "COMPLETE"}},
            {**self.valid_receipt(), "last_status": {"state": "FINISHED", "outcome": "PASSED",
                                                     "cleanup": "UNCONFIRMED", "evidence": "COMPLETE"}},
            {**self.valid_receipt(), "last_status": {"state": "FINISHED", "outcome": "TEST_FAILED",
                                                     "cleanup": "CONFIRMED", "evidence": "COMPLETE"},
             "terminal_observation": {"outcome": "PASSED", "cleanup": "CONFIRMED", "at": time.time()}},
        ):
            with self.subTest(receipt=receipt):
                self.write_request(receipt=receipt)
                _, requests, _ = console_server.read_pool(self.config)
                self.assertNotEqual(requests[0]["state"], "PASSED")
                self.assertTrue(requests[0]["recovery_required"])

    def test_matching_terminal_receipt_is_shown_only_as_cached_metadata(self):
        self.write_request(receipt=self.valid_receipt())
        value = self.observation()
        request = value["requests"][0]
        self.assertEqual(request["state"], "PASSED")
        self.assertFalse(request["recovery_required"])
        self.assertEqual(request["evidence_observation"], "CACHED_METADATA")

    def test_retained_terminal_observation_survives_later_unknown_status(self):
        receipt = self.valid_receipt()
        receipt["last_status"] = {"state": "UNKNOWN", "cleanup": "UNCONFIRMED"}
        receipt["terminal_observation"] = {"outcome": "PASSED", "cleanup": "CONFIRMED", "at": time.time()}
        self.write_request(receipt=receipt)
        _, requests, _ = console_server.read_pool(self.config)
        self.assertEqual(requests[0]["state"], "PASSED")
        self.assertFalse(requests[0]["recovery_required"])
        self.assertEqual(requests[0]["evidence_observation"], "CACHED_METADATA")

    def test_over_limit_batch_never_hides_invalid_row_behind_a_pass(self):
        directory, first = self.write_request(receipt=self.valid_receipt())
        rows = []
        for index in range(65):
            row = deepcopy(first)
            identifier = f"job{index}"
            row["request_id"] = identifier
            row["collection"]["pool_job"] = identifier
            if index < 64:
                receipt = self.valid_receipt()
                receipt["request_id"] = identifier
                self.write_json(self.root / "jobs" / f"{identifier}.json", receipt)
            else:
                row["status"] = {"state": "FINISHED", "outcome": "TEST_FAILED"}
            rows.append(row)
        self.write_json(directory / "batch.json", {"result": "PASSED", "jobs": rows})
        _, requests, info = console_server.read_pool(self.config)
        self.assertNotEqual(requests[0]["state"], "PASSED")
        self.assertTrue(info.get("truncated") or requests[0].get("recovery_required"))

    def test_hung_refresh_serves_previous_observation_promptly_as_stale(self):
        previous = console_server.snapshot(self.config, self.logs)
        with self.server._snapshot_lock:
            self.server._cached = deepcopy(previous)
            self.server._cached_at = time.monotonic() - 10
        entered, release, returned = threading.Event(), threading.Event(), threading.Event()
        reply = []

        def slow_snapshot(*_args):
            entered.set()
            release.wait(3)
            return previous

        def request():
            try:
                reply.append(self.call("/api/snapshot"))
            finally:
                returned.set()

        with mock.patch.object(console_server, "snapshot", side_effect=slow_snapshot):
            client = threading.Thread(target=request, daemon=True)
            client.start()
            try:
                self.assertTrue(entered.wait(2), "refresh did not start")
                self.assertTrue(returned.wait(1), "HTTP response blocked on slow observation")
                status, _, body = reply[0]
                self.assertEqual(status, 200)
                value = json.loads(body)
                self.assertTrue(value.get("stale"), value)
            finally:
                release.set()
                client.join(timeout=3)


if __name__ == "__main__":
    unittest.main()
