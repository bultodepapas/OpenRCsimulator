"""Release-catalogue admission, receipt coverage and boundary regressions."""

from argparse import Namespace
import asyncio
from copy import deepcopy
import gc
from hashlib import sha256
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import threading
import unittest
from unittest.mock import patch
import weakref

from starlette.testclient import TestClient

from openrc_telemetry.cli import _rollup, check_release_tag, main, purge_once
from openrc_telemetry.config import Config
from openrc_telemetry.contract import ContractError
from openrc_telemetry.counters import CounterCoverage, IngestCounters
from openrc_telemetry.ingress import create_app
from openrc_telemetry.limits import RateLimiter
from openrc_telemetry.rollup import PackedPayloads, unique_events
from openrc_telemetry.storage import AggStore, RawStore, StorageUnavailable

from .support import FakeClock, FIXTURE, RELEASE, SCHEMA_DIR, batch, make_config, unix


class StalledBody(unittest.IsolatedAsyncioTestCase):
    async def test_stalled_body_is_released_and_counted(self):
        with TemporaryDirectory() as directory:
            counters = IngestCounters()
            app = create_app(make_config(directory), counters=counters)
            sent = []
            first = [{"type": "http.request", "body": b"{", "more_body": True}]

            async def receive():
                if first:
                    return first.pop()
                await asyncio.Event().wait()  # the client never sends the rest

            async def send(message):
                sent.append(message)

            scope = {"type": "http", "asgi": {"version": "3.0"}, "http_version": "1.1", "method": "POST",
                     "scheme": "http", "path": "/v1/batches", "raw_path": b"/v1/batches", "query_string": b"",
                     "headers": [(b"content-type", b"application/json"), (b"content-length", b"100")],
                     "client": ("192.0.2.1", 1), "server": ("127.0.0.1", 8787)}
            with patch("openrc_telemetry.ingress.BODY_TIMEOUT_S", 0.05):
                await asyncio.wait_for(app(scope, receive, send), 5)
            self.assertEqual(sent[0]["status"], 408)
            self.assertIn((b"connection", b"close"), sent[0]["headers"])
            self.assertEqual([(category, count) for _, category, count in counters.drain()], [("body_timeout", 1)])
            app.state.raw.close()
            app.state.aggregates.close()


class ReceiverRepairs(unittest.TestCase):
    def setUp(self):
        self.directory = TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)

    def test_missing_single_stock_id_blocks_catalogue_check_even_when_tag_is_admitted(self):
        client_bytes = (SCHEMA_DIR / "batch.schema.json").read_bytes()
        deployed = json.loads(client_bytes)
        for event in deployed["properties"]["events"]["items"]["oneOf"]:
            if event["properties"]["name"]["const"] == "performance_window":
                event["properties"]["vehicle_id"]["enum"].remove("guaro3d-twin-porter")
        (self.root / "batch.schema.json").write_text(json.dumps(deployed), encoding="utf-8")
        (self.root / "report.schema.json").write_bytes((SCHEMA_DIR / "report.schema.json").read_bytes())
        config = make_config(self.root, schema_dir=self.root)
        self.assertTrue(check_release_tag(config, RELEASE, FIXTURE)[0])
        ok, message = check_release_tag(config, RELEASE, FIXTURE, client_schema_bytes=client_bytes)
        self.assertFalse(ok)
        self.assertIn("guaro3d-twin-porter", message)
        ok, message = check_release_tag(make_config(self.root), RELEASE, FIXTURE, client_schema_bytes=client_bytes)
        self.assertTrue(ok, message)
        self.assertIn("receiver_schema_sha256=", message)

    def test_missing_pilot_milestone_blocks_catalogue_check(self):
        client_bytes = (SCHEMA_DIR / "batch.schema.json").read_bytes()
        deployed = json.loads(client_bytes)
        events = deployed["properties"]["events"]["items"]["oneOf"]
        pilot = next(e for e in events if e["properties"]["name"]["const"] == "pilot_progress")
        pilot["properties"]["milestone"]["enum"].remove("airborne_120")
        (self.root / "batch.schema.json").write_text(json.dumps(deployed), encoding="utf-8")
        (self.root / "report.schema.json").write_bytes((SCHEMA_DIR / "report.schema.json").read_bytes())
        config = make_config(self.root, schema_dir=self.root)
        ok, message = check_release_tag(config, RELEASE, FIXTURE, client_schema_bytes=client_bytes)
        self.assertFalse(ok)
        self.assertIn("airborne_120", message)

    def test_missing_audience_language_blocks_catalogue_check(self):
        client_bytes = (SCHEMA_DIR / "batch.schema.json").read_bytes()
        deployed = json.loads(client_bytes)
        events = deployed["properties"]["events"]["items"]["oneOf"]
        start = next(e for e in events if e["properties"]["name"]["const"] == "session_started")
        start["properties"]["audience"]["properties"]["ui_language"]["enum"].remove("zh")
        (self.root / "batch.schema.json").write_text(json.dumps(deployed), encoding="utf-8")
        (self.root / "report.schema.json").write_bytes((SCHEMA_DIR / "report.schema.json").read_bytes())
        config = make_config(self.root, schema_dir=self.root)
        ok, message = check_release_tag(config, RELEASE, FIXTURE, client_schema_bytes=client_bytes)
        self.assertFalse(ok)
        self.assertIn("session_started", message)

    def test_missing_gpu_code_blocks_catalogue_check(self):
        client_bytes = (SCHEMA_DIR / "batch.schema.json").read_bytes()
        deployed = json.loads(client_bytes)
        workload = deployed["properties"]["context"]["properties"]["workload"]["properties"]
        workload["gpu_model"]["enum"].remove("rtx_3060")
        (self.root / "batch.schema.json").write_text(json.dumps(deployed), encoding="utf-8")
        (self.root / "report.schema.json").write_bytes((SCHEMA_DIR / "report.schema.json").read_bytes())
        config = make_config(self.root, schema_dir=self.root)
        ok, message = check_release_tag(config, RELEASE, FIXTURE, client_schema_bytes=client_bytes)
        self.assertFalse(ok)
        self.assertIn("receiver refused schema 4", message)

    def test_public_compatibility_reports_only_requested_tag_and_active_schema(self):
        config = make_config(self.root)
        schema = json.loads((SCHEMA_DIR / "batch.schema.json").read_bytes())
        canonical = json.dumps(schema, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        client = TestClient(create_app(config))
        response = client.get(f"/v1/compatibility/{RELEASE}")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["Cache-Control"], "no-store")
        self.assertEqual(response.json(), {"format": 1, "release_id": RELEASE, "compatible": True,
                                          "schema_sha256": sha256(canonical).hexdigest()})
        self.assertFalse(client.get("/v1/compatibility/v0.0.1").json()["compatible"])
        self.assertEqual(client.get("/v1/compatibility/not-a-tag").status_code, 400)
        suspended = TestClient(create_app(make_config(self.root, suspend_all=True)))
        self.assertFalse(suspended.get(f"/v1/compatibility/{RELEASE}").json()["compatible"])
        self.assertFalse(config.raw_path.exists())

    def test_retry_rollup_checks_all_tables_and_never_recreates_expired_input(self):
        config = make_config(self.root)
        agg = AggStore(config.aggregates_path)
        self.addCleanup(agg.close)
        day = "2026-12-08"
        args = Namespace(day=day, if_missing=True)
        with patch("openrc_telemetry.cli.time.time", return_value=unix("2026-12-09T01:30:00Z")):
            self.assertEqual(_rollup(config, args), 0)
        with agg.transaction() as conn:
            conn.execute("DELETE FROM daily_status WHERE day=? AND tbl='vehicle'", (day,))
        with patch("openrc_telemetry.cli.time.time", return_value=unix("2026-12-09T22:59:59Z")):
            self.assertEqual(_rollup(config, args), 0)
        with patch("openrc_telemetry.cli.time.time", return_value=unix("2026-12-10T00:00:00Z")):
            with patch("openrc_telemetry.cli.run_rollup", side_effect=AssertionError("recomputed complete day")):
                self.assertEqual(_rollup(config, args), 0)
            with agg.transaction() as conn:
                conn.execute("DELETE FROM daily_status WHERE day=? AND tbl='vehicle'", (day,))
            self.assertEqual(_rollup(config, args), 2)

    def test_capacity_retries_conflicts_and_original_receipt(self):
        raw = RawStore(self.root / "raw.sqlite")
        self.addCleanup(raw.close)
        self.assertEqual(raw.ingest("a", "d", "s", [1], b"one", 10), "accepted")
        with raw.connection() as conn:
            raw.max_bytes = raw._size(conn)
        self.assertEqual(raw.ingest("a", "d", "s", [1], b"one", 20), "duplicate")
        self.assertEqual(raw.ingest("a", "e", "s", [1], b"two", 20), "conflict")
        self.assertEqual(raw.ingest("b", "e", "s", [1, 2], b"two", 20), "conflict")
        with self.assertRaises(StorageUnavailable):
            raw.ingest("b", "f", "s", [2], b"new", 20)
        self.assertEqual((raw.count(), raw.newest_receipt()), (1, 10))

    def test_independent_purge_during_suspension_keeps_the_rollup_window(self):
        now = unix("2026-12-12T12:00:00Z")
        config = Config(data_dir=self.root, suspend_all=True)
        raw = RawStore(config.raw_path)
        self.addCleanup(raw.close)
        raw.ingest("old", "digest1", "s1", [1], b"old", now - 48 * 3600 + 300)
        raw.ingest("eligible", "digest2", "s2", [1], b"eligible", now - 47 * 3600)
        with patch("openrc_telemetry.cli.Config.from_env", return_value=config), patch("openrc_telemetry.cli.time.time", return_value=now):
            self.assertEqual(main(["purge", "--scheduled"]), 0)
        self.assertEqual(raw.count(), 1)
        self.assertEqual(raw.oldest_receipt(), now - 47 * 3600)

    def test_aggregate_reader_prevents_reporting_purge_complete_until_its_old_view_closes(self):
        config = make_config(self.root)
        raw, agg = RawStore(config.raw_path), AggStore(config.aggregates_path)
        self.addCleanup(raw.close)
        self.addCleanup(agg.close)
        day = "2026-01-01"
        now = unix("2026-12-12T12:00:00Z")
        agg.add_ingest_counts([(day, "accepted", 42)])
        reader = AggStore(config.aggregates_path, read_only=True)
        self.addCleanup(reader.close)
        with agg.connection() as conn:
            self.assertEqual(conn.execute("PRAGMA secure_delete").fetchone()[0], 1)
            conn.execute("PRAGMA busy_timeout=0")
        with reader.read_snapshot():
            self.assertEqual(reader.ingest_counts(day)["accepted"], 42)
            result = purge_once(config, now, raw, agg)
            self.assertTrue(result["checkpoint_busy"])
            self.assertTrue(result["aggregate_checkpoint_busy"])
            self.assertFalse(result["raw_checkpoint_busy"])
            self.assertEqual(agg.ingest_counts(day), {})
        self.assertFalse(purge_once(config, now, raw, agg)["checkpoint_busy"])
        wal = config.aggregates_path.with_name("aggregates.sqlite-wal")
        self.assertFalse(wal.exists() and wal.stat().st_size)

    def test_config_requires_finite_rates_positive_capacities_and_bursts_at_least_one(self):
        for name, value in [("CLIENT_REFILL_PER_S", "inf"), ("GLOBAL_REFILL_PER_S", "nan"),
                            ("GLOBAL_BURST", "0.5"), ("CLIENT_BURST", "0"), ("MAX_CLIENTS", "0"),
                            ("MAX_RAW_BYTES", "-10")]:
            with self.subTest(name=name), self.assertRaises(SystemExit):
                Config.from_env({"OPENRC_TELEMETRY_" + name: value})
        self.assertEqual(Config.from_env({"OPENRC_TELEMETRY_GLOBAL_REFILL_PER_S": "0"}).global_refill_per_s, 0)
        self.assertEqual(RateLimiter._wait(1, 5e-324), 900)

    def test_key_rotation_runs_during_idle_lifespan(self):
        rotated = threading.Event()
        generations = 0

        def key():
            nonlocal generations
            generations += 1
            if generations >= 2:
                rotated.set()
            return bytes([generations % 256]) * 32

        clock = FakeClock(0)
        limiter = RateLimiter(2, 1, 10, 1, rotate_seconds=0.03, monotonic=clock, key_source=key)
        app = create_app(make_config(self.root), limiter=limiter)
        self.addCleanup(app.state.aggregates.close)
        with TestClient(app):
            limiter.check("fixture")
            clock.now += 0.03
            self.assertTrue(rotated.wait(2))
            self.assertEqual(limiter.tracked_clients(), 0)

    def test_coverage_does_not_turn_a_restart_gap_or_failed_flush_into_a_verified_day(self):
        now = FakeClock(unix("2026-12-11T23:59:00Z"))
        agg = AggStore(self.root / "agg.sqlite")
        self.addCleanup(agg.close)
        c = IngestCounters()
        monitor = CounterCoverage(c, agg, now, now, False)
        self.assertEqual(agg.ingress_coverage("2026-12-10"), "unknown")
        monitor.checkpoint()
        now.now += 120
        monitor.checkpoint()  # observe all of the first minute of the 12th across midnight
        self.assertEqual(agg.ingress_coverage("2026-12-11"), "partial")
        # Fast-forward over successful contiguous checkpoints. The real sixty-second interval is
        # restored for the clock jump and failed-write cases below.
        with patch.object(monitor, "INTERVAL", 86400):
            now.now += 1439 * 60
            monitor.checkpoint()
        self.assertEqual(agg.ingress_coverage("2026-12-12"), "verified")
        monitor.checkpoint()
        now.now += 60
        c.add("accepted", now())
        with patch.object(agg, "add_ingest_counts", side_effect=StorageUnavailable):
            with self.assertRaises(StorageUnavailable):
                monitor.checkpoint()
        monitor.checkpoint()
        self.assertEqual(agg.ingest_counts("2026-12-13"), {"accepted": 1})
        restarted = CounterCoverage(c, agg, now, now, False)
        restarted.checkpoint()
        self.assertEqual(agg.ingress_coverage("2026-12-13"), "partial")
        # Skipping an entire date or moving time backwards must never backfill it as covered.
        now.now += 3 * 86400
        restarted.checkpoint()
        self.assertEqual(agg.ingress_coverage("2026-12-15"), "unknown")
        now.now -= 4 * 86400
        restarted.checkpoint()
        self.assertEqual(agg.ingress_coverage("2026-12-12"), "partial")

    def test_overlapping_workers_and_refusals_do_not_certify_intake(self):
        agg = AggStore(self.root / "agg.sqlite")
        self.addCleanup(agg.close)
        day = "2026-12-12"
        agg.add_ingest_counts([], coverage=[(day, 0, 3600, False, False)])
        agg.add_ingest_counts([], coverage=[(day, 100, 86400, False, False)])
        self.assertEqual(agg.ingress_coverage(day), "partial")
        day = "2026-12-13"
        agg.add_ingest_counts([(day, "rejected:schema", 1)], coverage=[(day, 0, 86400, False, False)])
        self.assertEqual(agg.ingress_coverage(day), "partial")

    def test_refusal_flushed_before_next_days_first_heartbeat(self):
        agg = AggStore(self.root / "agg.sqlite")
        self.addCleanup(agg.close)
        day = "2026-12-13"
        agg.add_ingest_counts([(day, "storage_unavailable", 1)], coverage=[("2026-12-12", 86340, 86400, False, False)])
        agg.add_ingest_counts([], coverage=[(day, 0, 86400, False, False)])
        self.assertEqual(agg.ingress_coverage(day), "partial")
        self.assertEqual(agg.report_coverage(day), "partial")

    def test_rollup_collisions_keep_exact_identity_without_retaining_payloads(self):
        first = batch(1)

        class Payload(dict):  # a plain dict cannot be weakly referenced
            pass

        stream = unique_events(Payload(batch(session)) for session in (1, 2))
        released = weakref.ref(next(stream)[0])
        next(stream)
        gc.collect()
        self.assertIsNone(released())
        self.assertEqual(len(list(unique_events([first, deepcopy(first)]))), 1)
        alternate = deepcopy(first)
        alternate["events"][0]["interval_count"] = float(alternate["events"][0]["interval_count"])
        with self.assertRaisesRegex(ContractError, "conflicting_event"):
            list(unique_events([first, alternate]))

    def test_packed_payloads_can_be_read_by_several_reducers(self):
        packed = PackedPayloads()
        payloads = [batch(session) for session in range(1, 4)]
        for payload in payloads:
            packed.append(json.dumps(payload, indent=4).encode("utf-8"))
        self.assertEqual(list(packed), payloads)
        self.assertEqual(list(packed), payloads)

    def test_day_is_read_in_pages_without_loss_or_reordering(self):
        store = RawStore(self.root / "raw.sqlite")
        self.addCleanup(store.close)
        now = unix("2026-12-23T10:00:00Z")
        for number in range(1, 8):
            store.ingest(f"{number:032x}", "d", f"{number:032x}", [1], b"%d" % number, now + 86400 * (number == 4))
        expected = [("2026-12-23", b"%d" % number) for number in (1, 2, 3, 5, 6, 7)]
        for page in (1, 2, 3, 6, 100):
            self.assertEqual(list(store.iter_day("2026-12-23", page)), expected)
