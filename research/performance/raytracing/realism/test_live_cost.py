import unittest
from pathlib import Path
from unittest.mock import patch

import live_cost


class LiveCost(unittest.TestCase):
    def test_frame_ends_exclude_first_interval(self):
        samples = {"first": {"cpu_ns": 5000000, "wall_us": 10005},
                   "last": {"cpu_ns": 9000000, "wall_us": 40005}}
        self.assertEqual(live_cost.main_thread([10000, 25000, 40000], samples),
                         {"scheduled_ms_per_frame": 2, "off_cpu_ms_per_frame": 13})
        for last in ({}, {"cpu_ns": 4999999, "wall_us": 40005},
                     {"cpu_ns": 40000000, "wall_us": 40005}, {"cpu_ns": 9000000, "wall_us": 50000}):
            with self.subTest(last=last), self.assertRaises(ValueError):
                live_cost.main_thread([10000, 25000, 40000], {**samples, "last": last})

    def test_cache_policy(self):
        self.assertEqual(live_cost.cache_policy({}), "unobserved")
        for enabled, mode in ((True, "flight_host"), (False, "standalone")):
            state = dict(installed=True, running=enabled, deferring=enabled)
            cache = dict(hosted=enabled, first=state, last=state)
            self.assertEqual(live_cost.cache_policy(dict(pipeline_cache=cache)), mode)
            for key in ("first", "last"):
                for field in state:
                    bad = {**cache, key: {**state, field: not state[field]}}
                    with self.assertRaises(ValueError):
                        live_cost.cache_policy(dict(pipeline_cache=bad))

    def test_reversed_second_pair(self):
        paths = [Path(str(i)) for i in range(4)]
        runs = [({"editor": 1}, {"frames_sha256": str(i), "scheduled_ms_per_frame": t})
                for i, t in enumerate((1, 1.5, 2.5, 2.25))]
        with patch.object(live_cost, "flight", side_effect=runs) as read:
            self.assertEqual(live_cost.analyze(paths)["scheduled_delta_ms_per_frame"], [0.5, 0.25])
            self.assertEqual([call.args[1] for call in read.call_args_list], [False, True, True, False])
        with self.assertRaises(ValueError):
            live_cost.analyze(paths[:3] + paths[:1])
        for changed in (runs[0], ({"editor": 2}, runs[-1][1])):
            with patch.object(live_cost, "flight", side_effect=runs[:3] + [changed]), self.assertRaises(ValueError):
                live_cost.analyze(paths)


if __name__ == "__main__":
    unittest.main()
