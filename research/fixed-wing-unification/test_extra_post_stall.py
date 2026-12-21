"""Independent synthetic traces for the FWU-35 flight screens."""
import math
import unittest

from extra_post_stall import screen


class SpinScreen(unittest.TestCase):
    def setUp(self):
        self.evidence = dict(stall_start_deg=14, negative_start_deg=12, chord_m=0.3)
        self.flight = dict(test="spin", entry_tick=0, ticks=1561, floor_stop=False, rejection="")
        self.card = dict(entered="spin", turns_in_6_s=3, recovered=True)
        self.rows = [dict(tick=t, roll_deg=0, pitch_deg=0, p_radps=0, q_radps=0,
                          r_radps=3 if t < 1440 else 0,
                          u_mps=10, v_mps=0, w_mps=4 if t < 1440 else 0)
                     for t in range(0, 1562, 12)]

    def result(self):
        return screen(self.rows, self.flight, self.evidence, self.card)

    def test_stalled_and_rotating_then_arrested(self):
        result = self.result()
        self.assertEqual((result["held_spin"], result["pullout"]), (1, 1))
        self.assertAlmostEqual(result["mean_yaw_dps"], math.degrees(3))
        self.assertEqual(result["mean_re"], round(math.hypot(10, 4) * 0.3 / 1.5e-5))

    def test_inverted_sign_and_earth_axis(self):
        self.flight["test"] = "spin_inverted"
        self.assertFalse(self.result()["held_spin"])
        for row in self.rows[:120]:
            row.update(roll_deg=180, w_mps=-4)
        self.assertTrue(self.result()["held_spin"])
        self.assertLess(self.result()["mean_yaw_dps"], 0)

    def test_early_maximum_is_insufficient(self):
        for row in self.rows[80:100]:
            row["w_mps"] = 0
        self.assertTrue(self.result()["card_spin"])
        self.assertFalse(self.result()["held_spin"])

    def test_slow_or_reversing_rotation(self):
        for rate in (1, -3):
            for row in self.rows[100:120]:
                row["r_radps"] = rate
            self.assertFalse(self.result()["held_spin"])

    def test_brief_bursts_are_not_sustained_rotation(self):
        for row in self.rows[80:120]:
            row["r_radps"] = 50 if row["tick"] % 240 == 0 else 0
        self.assertFalse(self.result()["held_spin"])

    def test_recovery_requires_arrest_and_no_floor(self):
        self.flight["floor_stop"] = True
        self.assertFalse(self.result()["pullout"])
        self.flight["floor_stop"] = False
        self.rows[-6]["r_radps"] = 0.6
        self.assertFalse(self.result()["pullout"])
        self.rows[-6].update(r_radps=0, p_radps=3)
        self.assertFalse(self.result()["pullout"])
        self.assertFalse(self.result()["arrest"])

    def test_pitch_during_pullout_is_distinct_from_rotation_arrest(self):
        self.rows[-1]["q_radps"] = 1.0
        self.assertTrue(self.result()["arrest"])
        self.assertFalse(self.result()["pullout"])

    def test_rejected_step_is_not_a_completed_recovery_trial(self):
        self.flight.update(test="spin_inverted", rejection="step rejected")
        self.card["recovered"] = False
        result = self.result()
        self.assertIsNone(result["pullout"])
        self.assertEqual(result["accepted_ticks"], 1561)
        self.assertEqual(result["rejection"], "step rejected")

    def test_reject_truncation_and_duplicate_ticks(self):
        last = self.rows.pop()
        with self.assertRaises(ValueError):
            self.result()
        self.rows.append(last)
        self.rows[80]["tick"] = self.rows[79]["tick"]
        with self.assertRaises(ValueError):
            self.result()


if __name__ == "__main__":
    unittest.main()
