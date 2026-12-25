import unittest

import akron_tail as akron


class AkronTail(unittest.TestCase):
    def test_plate_slope_reaches_both_limits(self):
        self.assertAlmostEqual(akron.slope(0.01) / (akron.math.pi * 0.01 / 2), 1.0, delta=0.01)
        self.assertAlmostEqual(akron.slope(1e6) / akron.math.tau, 1.0, delta=0.01)

    def test_the_tail_never_fully_cancels_the_hull(self):
        for hull, one, two in zip(akron.BARE, akron.MARK_I, akron.MARK_II):
            self.assertGreater(hull, one)
            self.assertGreater(one, two)
            self.assertGreater(two, 0.0)

    def test_an_isolated_plate_understates_the_tail(self):
        for i, angle in enumerate(akron.ANGLES):
            self.assertGreater(akron.measured_normal(i), 1.4 * akron.fin_normal(angle, akron.akron_aspect(), 0.85, 1.15))


if __name__ == "__main__":
    unittest.main()
