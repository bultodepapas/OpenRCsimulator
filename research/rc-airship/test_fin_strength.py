import json
import math
import unittest

import akron_tables as ak
import fin_strength as fs


class FinStrength(unittest.TestCase):
    def test_slender_body_factors_match_naca_1307(self):
        # r/s, K_W(B), K_B(W) of the slender-body table in Report 1307.
        for k, wing, body in ((0.1, 1.077, 0.133), (0.2, 1.162, 0.278), (0.4, 1.349, 0.611), (0.6, 1.555, 1.005)):
            self.assertAlmostEqual(fs.carry_deflection(k), wing, delta=0.001)
            self.assertAlmostEqual(fs.carry_incidence(k) - fs.carry_deflection(k), body, delta=0.001)

    def test_four_fins_reduce_to_the_wing_body_formula(self):
        for k in (0.0, 0.3, 0.6):
            self.assertAlmostEqual(fs.potential_area(4, 1.0, k), math.tau * (1 - k) ** 2 * fs.carry_incidence(k))

    def test_three_fins_without_a_hull_match_the_known_added_mass(self):
        # m = 2 pi rho s^2 / 4^(2/3) for a three-armed star, 0.794 pi rho s^2.
        self.assertAlmostEqual(fs.potential_area(3, 1.0, 0.0) / math.tau, 0.794, delta=0.001)

    def test_tables_agree_between_lift_and_moment(self):
        # Every tail force acts between the fin's leading edge and the end of the hull.
        for mark in ak.FINS:
            for pitch, force, moment in fs.measured_neutral(mark):
                if pitch >= 6:
                    self.assertTrue(6.0 < moment / force < 8.0, (mark, pitch, moment / force))

    def test_one_loss_and_one_vortex_value_fit_the_other_tail(self):
        tails = {m: fs.akron(m) for m in ak.FINS}
        for mark, other in (("Mark I", "Mark II"), ("Mark II", "Mark I")):
            kept, vortex = fs.best({other: tails[other]}, True)
            self.assertAlmostEqual(kept, 0.70, delta=0.03)
            moment, _, size = fs.score(mark, tails[mark], kept, vortex, True)
            self.assertLess(moment, 0.05 * size)
            moment, _, size = fs.score(mark, tails[mark], kept, vortex, False)
            self.assertLess(moment, 0.07 * size)
            # A stronger slope alone misses by two to three times as much.
            slope_only = fs.best({other: tails[other]}, False)
            self.assertGreater(fs.score(mark, tails[mark], *slope_only, False)[0], 2 * moment)

    def test_the_blimp_uses_the_transferred_values(self):
        tails = {m: fs.akron(m) for m in ak.FINS}
        scale, vortex = fs.recommend(tails, fs.blimp(), *fs.best(tails, True))
        fin = json.loads(fs.BLIMP.read_text())["fins"][0]
        self.assertAlmostEqual(fin["lift_slope_scale"]["value"], scale, delta=0.05)
        self.assertAlmostEqual(fin["vortex_lift_coefficient"]["value"], vortex, delta=0.1)


if __name__ == "__main__":
    unittest.main()
