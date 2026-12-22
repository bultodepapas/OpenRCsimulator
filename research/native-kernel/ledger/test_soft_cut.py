"""FWU-61. Exercise the supervisor witness independently of the engine."""
import copy
import hashlib
import json
import unittest
from unittest.mock import patch

import fwu_terms as fwu
import soft_cut
from test_reduce import pristine_pair


class SoftCut(unittest.TestCase):
    def setUp(self):
        self.stock = (fwu.ROOT / "app" / soft_cut.CATALOG).read_bytes()
        self.source = soft_cut.fixture(self.stock)

    def test_fixture_changes_only_initial_charge_and_its_provenance(self):
        data = json.loads(self.stock)
        data["propulsion"]["battery"]["initial_soc"].update(
            value=0.08, source="FWU-61 low-charge measurement fixture")
        self.assertEqual(json.loads(self.source), data)
        without = json.loads(fwu.without_terms(self.source, soft_cut.AIRCRAFT))
        for key in ("slipstream", "normal_force", "pfactor_moment"):
            del data["propulsion"]["propeller"][key]
        self.assertEqual(without, data)

    @staticmethod
    def trace():
        # First low reading at sample 481, cut at 600, full reduction at 1320.
        points = []
        for sample in range(1, 1441):
            duty = min(1.0, sample / 480)
            limit = min(1.0, max(0.5, 1.0 - (sample - 600) / 1440))
            phase = "normal" if sample <= 480 else "debounce" if sample < 600 else "soft_cut"
            points.append(dict(tick=2400 + sample, phase=phase, cutoff_v=6 * 3.2, limit=limit,
                               sensed_v=19.1 if 481 <= sample <= 600 else 20.0,
                               duty=duty, effective=min(duty, limit), shaft_w=500 * limit, motor_a=25 * limit))
        return dict(ticks=len(points), endpoints=points)

    def test_debounce_includes_first_low_reading_and_limit_is_held(self):
        result = soft_cut.check(self.trace(), self.source, 2400)
        self.assertEqual(result["crossing_tick"], 2881)
        self.assertEqual(result["cut_tick"], 3000)
        self.assertEqual(result["ramp_end_tick"], 3720)
        self.assertEqual(result["ramp_end_duty"], 0.5)

    def test_reject_incomplete_or_incorrect_supervision(self):
        for sample, change in (
            (1, dict(tick=2402)), (1, dict(cutoff_v=19.1)), (2, dict(duty=1.0)),
            (481, dict(sensed_v=float("nan"))), (502, dict(sensed_v=6 * 3.2)),
            (599, dict(phase="soft_cut")), (600, dict(limit=0.999)), (601, dict(effective=1.0)),
            (700, dict(phase="normal")), (1320, dict(shaft_w=500)), (1400, dict(limit=0.51)),
        ):
            trace = self.trace()
            trace["endpoints"][sample - 1].update(change)
            with self.subTest(sample=sample, change=change), self.assertRaises(ValueError):
                soft_cut.check(trace, self.source, 2400)
        trace = self.trace()
        for length in (480, 601, 1319, 1320):
            with self.subTest(length=length), self.assertRaises(ValueError):
                soft_cut.check(dict(ticks=length, endpoints=trace["endpoints"][:length]), self.source, 2400)
        with self.assertRaises(ValueError):
            soft_cut.check(dict(trace, ticks=1500), self.source, 2400)
        with self.assertRaises(ValueError):
            soft_cut.check(trace, self.stock, 2400)

    def test_timing_uses_both_timer_off_runs_at_the_accepted_tick(self):
        timed, first = pristine_pair()
        for report in (timed, first):
            report.update(case_id="soft_cut", trim_profile="production", trim_start={},
                          cost_observations_enabled=True, aircraft_sha256=hashlib.sha256(self.source).hexdigest())
            report["requested"]["warmup_ticks"] = 2400
        repeat = copy.deepcopy(first)
        witness = dict(first, soft_cut=dict(ticks=240), tick_usec=[999] * 240)
        first["tick_usec"][119:121] = [151, 152]
        repeat["tick_usec"][119:121] = [161, 162]
        with patch.object(soft_cut, "check", return_value=dict(cut_tick=2520)):
            result = fwu.summarize(first, repeat, timed, witness, source=self.source)
        self.assertEqual(result["cut_usec"], [151, 161])
        self.assertEqual(result["next_tick_usec"], [152, 162])


if __name__ == "__main__":
    unittest.main()
