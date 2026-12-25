import unittest

import propeller_speed_loss as loss


class PropellerSpeedLoss(unittest.TestCase):
    def test_zero_thrust_lies_near_the_pitch(self):
        self.assertAlmostEqual(loss.zero_thrust(loss.THREE_BLADE_375), 0.735, delta=0.005)
        self.assertAlmostEqual(loss.zero_thrust(loss.TWO_BLADE_492), 1.142, delta=0.005)

    def test_the_static_law_ignores_speed(self):
        quad = loss.Quad()
        self.assertEqual(quad.thrust(0.0), quad.thrust(60.0))

    def test_the_loss_leaves_hover_alone_and_grows_with_speed(self):
        static = loss.Quad().thrust(0.0)[1]
        for table in (loss.THREE_BLADE_375, loss.TWO_BLADE_492):
            quad = loss.Quad(table)
            self.assertAlmostEqual(quad.thrust(0.0)[1], static, places=9)
            thrusts = [quad.thrust(v)[1] for v in (0.0, 20.0, 40.0, 60.0)]
            self.assertEqual(thrusts, sorted(thrusts, reverse=True))
            self.assertLess(thrusts[-1], 0.65 * static)


if __name__ == "__main__":
    unittest.main()
