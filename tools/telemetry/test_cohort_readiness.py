"""Offline coverage, disclosure and calendar checks for the private cohort gate."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
import sys
import unittest
import unittest.mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cohort_readiness as cohort
import dashboard
import snapshot


def fixture():
    monday = cohort.parse_week("2026-W52")[0]
    data = {"snapshot_version": 2, "generated_unix": int(datetime(2027, 2, 1, tzinfo=timezone.utc).timestamp()),
            "floor": 22, "insights": [], "ingest": [], "rollup_days": {}}
    for offset in range(4):
        start = monday + timedelta(weeks=offset)
        year, week, _ = start.isocalendar()
        days = []
        for shift in range(7):
            date = (start + timedelta(days=shift)).isoformat()
            days.append({"day": date, "status": "ready" if shift == 0 else "no_data", "ingress_coverage": "verified"})
            data["ingest"].append({"day": date, "counts": {"accepted": 30, "forwarded_for_present": 30},
                                   "ingress_coverage": "verified"})
            data["rollup_days"][date] = "complete"
        data["insights"].append({
            "week": f"{year}-W{week:02d}", "release_id": "v1.0.0", "week_closed": True, "floor": 22,
            "insights_version": 2, "days": days, "tables": {"mix_gpu": {"published": [], "combined": {
                "dims": ["combined small cells"], "metrics": {}, "sessions": 22, "sessions_lower_bound": True}}}})
    return data


class ReadinessTests(unittest.TestCase):
    def run_gate(self, data, weeks=4, release="v1.0.0"):
        return cohort.evaluate(data, release, "2026-W52", weeks,
                               isolated_from="2026-12-21", isolated_through="2027-01-17")

    def test_four_consecutive_iso_weeks_include_year_boundary(self):
        result = self.run_gate(fixture())
        self.assertTrue(result["four_consecutive_usable_weeks"])
        self.assertEqual([week["week"] for week in result["weeks"]], ["2026-W52", "2026-W53", "2027-W01", "2027-W02"])
        week = result["weeks"][0]
        self.assertEqual(week["available_private_tables"], ["mix_gpu"])
        self.assertEqual(week["flight_measurements"], {})
        self.assertEqual(sum(week["days"][0]["all_release_outcomes"].values()), 30)
        self.assertIn("normal_traffic", result["requires_separate_evidence"])

    def test_skipped_week_other_release_and_open_week_cannot_qualify(self):
        data = fixture()
        data["insights"][2]["release_id"] = "v2.0.0"
        result = self.run_gate(data)
        self.assertFalse(result["four_consecutive_usable_weeks"])
        self.assertIn("no_floor_qualified_table", result["weeks"][2]["gaps"])
        data["generated_unix"] = int(datetime(2026, 12, 23, tzinfo=timezone.utc).timestamp())
        week = cohort.evaluate(data, "v1.0.0", "2026-W52", 1)["weeks"][0]
        self.assertIn("week_open_at_snapshot", week["gaps"])
        self.assertEqual(week["available_private_tables"], [])

    def test_unverified_lab_days_prevent_field_use_without_hiding_diagnostics(self):
        data = fixture()
        def gate(**kwargs):
            return cohort.evaluate(data, "v1.0.0", "2026-W52", 4, **kwargs)
        result = gate()
        self.assertFalse(result["four_consecutive_usable_weeks"])
        self.assertIn("lab_isolation_unverified", result["weeks"][0]["gaps"])
        result = gate(isolated_from="2026-12-22", isolated_through="2027-01-16")
        self.assertEqual([w["snapshot_evidence_usable"] for w in result["weeks"]], [False, True, True, False])
        for end in [None, "2026-12-20", "2027-02-01"]:
            with self.assertRaises(ValueError):
                gate(isolated_from="2026-12-21", isolated_through=end)
        data["floor"] = 20
        for report in data["insights"]:
            report["floor"] = 20
        result = gate(isolated_from="2026-12-21", isolated_through="2027-01-17", floor=20)
        self.assertIn("below_field_assessment_floor", result["weeks"][0]["gaps"])

    def test_insight_days_and_global_rollup_each_need_evidence(self):
        data = fixture()
        del data["ingest"][0]["ingress_coverage"]
        data["rollup_days"][data["ingest"][1]["day"]] = "legacy"
        data["insights"][0]["days"][2]["ingress_coverage"] = "partial"
        del data["ingest"][3]
        week = self.run_gate(data, 1)["weeks"][0]
        self.assertFalse(week["snapshot_evidence_usable"])
        self.assertFalse(any(d["verified"] for d in week["days"][:4]))
        self.assertIsNone(week["days"][3]["all_release_outcomes"])

    def test_named_cadence_exposure_and_combined_context(self):
        data = fixture()
        tables = data["insights"][0]["tables"]
        metrics = {"windows": 20, "interval_sum_us": 60_000_000, "rendered_frames": 1800,
                   "interval_count": 1800, "excluded_gap_count": 2, **{f"hist{i}": 0 for i in range(8)}}
        metrics.update(hist1=1794, hist3=3, hist4=2, hist5=1)
        tables["flight_pacing"] = {"published": [{"dims": ["unlimited"], "metrics": metrics, "sessions": 22}],
                                   "combined": None}
        row = self.run_gate(data, 1)["weeks"][0]["flight_measurements"]["flight_pacing"][0]
        self.assertEqual((row["eligible_windows"], row["observed_minutes"], row["excluded_gaps"]), (20, 1, 2))
        self.assertEqual(row["context"], ["unlimited"])
        self.assertFalse(row["combined"])
        self.assertEqual((row["interval_count"], row["over_33333_us"], row["over_50000_us"], row["over_100000_us"]),
                         (1800, 6, 3, 1))

    def test_refuses_repooling_under_floor_cells_and_duplicate_entries(self):
        data = fixture()
        data["insights"][0]["tables"]["mix_gpu"]["combined"]["sessions"] = 19
        with self.assertRaises(ValueError):
            self.run_gate(data)
        data["floor"] = 10
        with self.assertRaises(ValueError):
            self.run_gate(data)
        data = fixture()
        data["insights"].append(data["insights"][0])
        with self.assertRaises(ValueError):
            self.run_gate(data)


class OperationsTests(unittest.TestCase):
    def test_restart_and_purge_ages_use_same_monotonic_clock(self):
        output = ("ActiveState=active\nLoadState=loaded\nActiveEnterTimestampMonotonic=2000000\nNRestarts=2"
                  "\n\nLoadState=loaded\nResult=success\nExecMainExitTimestampMonotonic=3000000\n")
        with unittest.mock.patch.object(snapshot.subprocess, "check_output", return_value=output), \
                unittest.mock.patch.object(snapshot.time, "monotonic_ns", return_value=7_000_000_000):
            self.assertEqual(snapshot.service_health(), dict(observed=True, active=True, uptime_s=5,
                             automatic_restarts=2, purge_ok=True, purge_age_s=4))
        with unittest.mock.patch.object(snapshot.subprocess, "check_output", side_effect=OSError):
            self.assertEqual(snapshot.service_health(), {"observed": False})

    def test_monitor_flags_restarts_purge_partial_coverage_and_missing_quiet_rollups(self):
        data = fixture()
        data["generated_unix"] = int(datetime(2027, 1, 18, 5, tzinfo=timezone.utc).timestamp())
        data["status"] = dict(suspend_all=False, suspended_releases=[], retention_ok=True,
                              oldest_raw_age_h=None, last_accepted_age_s=None)
        data["coverage"] = []
        data["ingest"][-1]["counts"] = {}
        data["ingest"].append(dict(day="2027-01-18", counts={"accepted": 1}, ingress_coverage="pending"))
        def issues():
            return dashboard.health(data, data["generated_unix"], 7200, None, [])["receiver_issues"]
        self.assertEqual(issues(), [])
        data["service_health"] = dict(observed=True, active=True, uptime_s=8000,
                                      automatic_restarts=0, purge_ok=True, purge_age_s=301)
        self.assertEqual(issues(), [])
        data["service_health"].update(uptime_s=180, purge_age_s=901)
        self.assertIn("Recent receiver start", issues())
        self.assertIn("Purge failed or overdue", issues())
        data["service_health"] = {"observed": False}
        self.assertIn("Service state unavailable", issues())
        del data["rollup_days"]["2027-01-17"]
        self.assertIn("Missing rollup marker for 2027-01-17", issues())
        data["ingest"][-2]["ingress_coverage"] = "partial"
        self.assertIn("Partial receiver coverage for 2027-01-17", issues())


if __name__ == "__main__":
    unittest.main()
