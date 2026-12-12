"""Offline coverage, disclosure and calendar checks for the private cohort gate."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cohort_readiness as cohort


def fixture():
    monday = cohort.parse_week("2026-W52")[0]
    data = {"snapshot_version": 2, "generated_unix": int(datetime(2027, 2, 1, tzinfo=timezone.utc).timestamp()),
            "floor": 20, "insights": [], "ingest": [], "rollup_days": {}}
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
            "week": f"{year}-W{week:02d}", "release_id": "v1.0.0", "week_closed": True, "floor": 20,
            "insights_version": 2, "days": days, "tables": {"mix_gpu": {"published": [], "combined": {
                "dims": ["combined small cells"], "metrics": {}, "sessions": 20, "sessions_lower_bound": True}}}})
    return data


class ReadinessTests(unittest.TestCase):
    def run_gate(self, data, weeks=4, release="v1.0.0"):
        return cohort.evaluate(data, release, "2026-W52", weeks)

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
        week = self.run_gate(data, 1)["weeks"][0]
        self.assertIn("week_open_at_snapshot", week["gaps"])
        self.assertEqual(week["available_private_tables"], [])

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
        metrics["hist1"] = 1800
        tables["flight_pacing"] = {"published": [{"dims": ["unlimited"], "metrics": metrics, "sessions": 20}],
                                   "combined": None}
        row = self.run_gate(data, 1)["weeks"][0]["flight_measurements"]["flight_pacing"][0]
        self.assertEqual((row["eligible_windows"], row["observed_minutes"], row["excluded_gaps"]), (20, 1, 2))
        self.assertEqual(row["context"], ["unlimited"])
        self.assertFalse(row["combined"])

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


if __name__ == "__main__":
    unittest.main()
