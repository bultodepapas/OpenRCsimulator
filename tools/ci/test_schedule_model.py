import unittest

from schedule_model import estimate, replay


class ScheduleTests(unittest.TestCase):
    def test_new_cases_support_work_and_duplicates(self):
        brake = "app/tests/test_fixed_gear_brake_input.gd"
        row = dict(ok=True, complete=True, category="unit_script", test=brake, elapsed_seconds=1)
        rows = [row, dict(row, test="b"), dict(row, category="fixed_brake_support", elapsed_seconds=9)]
        history = dict(unit_script_count=2, run_id=123, rows=rows)
        model = estimate(history, ["b", brake, "new"], 2)
        self.assertEqual(model["unmeasured"], ["new"])
        self.assertEqual(model["weighted_seconds"], [10, 6.5])
        self.assertCountEqual(sum(model["proposed_shards"], []), [brake, "b", "new"])
        rows.append(row)
        with self.assertRaises(ValueError):
            estimate(history, ["b", brake, "new"], 2)

    def test_replay_keeps_latest_tip_and_excludes_tags(self):
        rows = [dict(ref=ref, created_utc=f"2026-01-01T00:00:0{i}Z", run_id=i, elapsed_s=3)
                for i, ref in enumerate(["main", "main", "main", "main", "v0.7", "main"])]
        result = replay(reversed(rows))
        self.assertEqual(result["modeled_starts"], [0, 2, 5])
        self.assertEqual(result["would_lose_per_push_qualification"], [1, 3])
