"""TQ-07-G4: coordinator retention runs from the keeper on a schedule."""
from __future__ import annotations

from collections import namedtuple
from pathlib import Path
import unittest
from unittest import mock

from tools.testqueue import retention, watchdog

Usage = namedtuple("Usage", "total used free")
GB = 10**9


class FakePool:
    root = Path("pool-root")


class ScheduledRetentionTests(unittest.TestCase):
    def run_at(self, previous, now, *, free_gb=100, candidates=()):
        planned = {"candidates": list(candidates)}
        with mock.patch("shutil.disk_usage", return_value=Usage(0, 0, free_gb * GB)), \
                mock.patch.object(retention, "plan", return_value=planned) as plan, \
                mock.patch.object(retention, "execute", return_value={
                    "logical_bytes_removed": 3 * GB, "errors": [], "journal": "j.json"}) as execute:
            report, at = watchdog.scheduled_retention(FakePool(), Path("queue-root"), previous, now)
        return report, at, plan, execute

    def test_runs_every_hour_with_the_safe_defaults(self):
        # TQ-07-R1.4: hourly with a 2 h floor (was six-hourly with 24 h).
        report, at, plan, execute = self.run_at({}, 10_000.0)
        self.assertEqual((report["candidates"], at), (0, 10_000.0))
        self.assertEqual(plan.call_args.args[2], 2.0)  # the age floor
        self.assertEqual(plan.call_args.kwargs, {"sizes": False, "stale_request_hours": 72.0,
                                                 "pool_bulk": Path("pool-root")})  # no bulk volume: the root
        execute.assert_not_called()  # nothing to remove: no journal
        report, at, plan, _ = self.run_at({"retention_at": 10_000.0}, 10_000.0 + 50 * 60)
        self.assertEqual((report, at), (None, 10_000.0))
        plan.assert_not_called()
        report, at, plan, _ = self.run_at({"retention_at": 10_000.0}, 10_000.0 + 3600)
        self.assertIsNotNone(report)

    def test_every_fifteen_minutes_while_the_volume_is_short_of_space(self):
        report, _, plan, _ = self.run_at({"retention_at": 0.0}, 900.0, free_gb=12)
        self.assertIsNotNone(report)
        self.assertEqual(report["free_gb_before"], 12.0)
        report, _, plan, _ = self.run_at({"retention_at": 0.0}, 600.0, free_gb=12)
        self.assertIsNone(report)

    def test_a_full_bulk_volume_makes_it_urgent_too(self):
        pool = FakePool()
        pool.bulk = Path("bulk-volume")
        usage = lambda path: Usage(0, 0, (10 if Path(path) == pool.bulk else 100) * GB)
        with mock.patch("shutil.disk_usage", side_effect=usage), \
                mock.patch.object(retention, "plan", return_value={"candidates": []}) as plan:
            report, _ = watchdog.scheduled_retention(pool, Path("queue-root"), {"retention_at": 0.0}, 1800.0)
        plan.assert_called_once()  # inside the normal hour: only the short bulk volume makes it due
        self.assertEqual(report["free_gb_before"], 10.0)

    def test_removes_candidates_and_reports_what_went(self):
        report, _, _, execute = self.run_at({}, 1.0, candidates=[{"kind": "pool-snapshot", "path": "x"}])
        execute.assert_called_once()
        self.assertEqual((report["candidates"], report["logical_gb_removed"], report["errors"]), (1, 3.0, 0))

    def test_a_failure_is_reported_and_waits_for_the_next_interval(self):
        with mock.patch("shutil.disk_usage", return_value=Usage(0, 0, 100 * GB)), \
                mock.patch.object(retention, "plan", side_effect=OSError("unreadable receipt store")):
            report, at = watchdog.scheduled_retention(FakePool(), Path("queue-root"), {}, 50.0)
        self.assertIn("unreadable receipt store", report["error"])
        self.assertEqual(at, 50.0)  # not retried on every 60 s pass


if __name__ == "__main__":
    unittest.main()
