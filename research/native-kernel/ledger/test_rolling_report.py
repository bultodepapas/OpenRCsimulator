"""The FWU-61 host comparison admits hardware changes, never different flights."""
import copy
import unittest

import rolling_report as rolling


class MatchingCampaigns(unittest.TestCase):
    def test_production_workloads(self):
        for case in ("hull", "rolling", "airborne"):
            rows = list(rolling.workloads(case))
            self.assertEqual([row[:3] for row in rows], [row[:3] for row in rolling.CASES])
            self.assertEqual([r[3] for r in rows], [10, 4, 25, 6, 15] if case == "rolling" else [None] * 5)
            self.assertEqual([r[4] for r in rows], [2400, 2400, 2400, 1440 if case == "airborne" else 2400, 2400])
        self.assertEqual(list(rolling.workloads("soft_cut")), [("electric", "stik-electric-6s", "pack", None, 4800)])

    def setUp(self):
        machine = dict(processor="host A", logical_cpu_count=6, os="Linux", architecture="x86_64")
        self.arm = ("basic", "without")
        self.first = dict(context=dict(machine=machine, solver_sha256="a" * 64, world={"proxies": 6214}),
                          arms={self.arm: dict(fingerprint="b" * 64, aircraft_sha256="c" * 64,
                                               rolling={"min_thrust_n": 4.5})})
        self.other = copy.deepcopy(self.first)
        self.other["context"]["machine"].update(processor="host B", logical_cpu_count=12)

    def test_hardware_can_differ_on_the_same_platform(self):
        rolling.match(self.first, self.other)
        self.other["context"]["machine"]["os"] = "Windows"
        with self.assertRaisesRegex(ValueError, "machine"):
            rolling.match(self.first, self.other)

    def test_reject_mismatched_workload(self):
        for key in ("world", "solver_sha256"):
            other = copy.deepcopy(self.other)
            other["context"][key] = None
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, key):
                rolling.match(self.first, other)

    def test_profile_and_solved_start_are_separate_comparison_inputs(self):
        self.first["context"]["trim_profile"] = "production"
        self.other["context"]["trim_profile"] = "reference"
        with self.assertRaisesRegex(ValueError, "trim_profile"):
            rolling.match(self.first, self.other)
        self.other["context"]["trim_profile"] = "production"
        self.first["arms"][self.arm]["trim_start"] = {"start_sha256": "a" * 64}
        self.other["arms"][self.arm]["trim_start"] = {"start_sha256": "b" * 64}
        with self.assertRaisesRegex(ValueError, "without"):
            rolling.match(self.first, self.other)

    def test_airborne_comparison_uses_raw_wake_even_when_csv_rounds_it(self):
        for proof in (self.first, self.other):
            proof["context"]["regime"] = "airborne"
            proof["arms"][self.arm].pop("rolling")
            proof["arms"][self.arm]["airborne"] = {"min_disc_w_m_s": 1.0}
        self.other["arms"][self.arm]["airborne"]["min_disc_w_m_s"] += 1e-9
        with self.assertRaisesRegex(ValueError, "without"):
            rolling.match(self.first, self.other)
        self.other["context"]["regime"] = "rolling"
        with self.assertRaisesRegex(ValueError, "regime"):
            rolling.match(self.first, self.other)

    def test_reject_missing_or_changed_reduced_flight(self):
        for change in (dict(aircraft_sha256="d" * 64), dict(fingerprint="e" * 64),
                       dict(rolling={"min_thrust_n": 4.50000001}), None):
            other = copy.deepcopy(self.other)
            if change:
                other["arms"][self.arm].update(change)
            else:
                other["arms"].clear()
            with self.subTest(change=change), self.assertRaisesRegex(ValueError, "without"):
                rolling.match(self.first, other)


if __name__ == "__main__":
    unittest.main()
