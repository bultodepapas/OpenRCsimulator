"""Independent BG-09 roll reduction checks. Run from research/big-gasser."""
import json
import unittest
from copy import deepcopy

from review_roll import GEOMETRY, exposure, passage


def history(sign):
    rows = []
    trim = .004
    for i in range(16):
        t = i * .05
        bank = max(i - 5, 0) * sign * 40.
        rows.append(dict(t_s=t, pitch_deg=-10., roll_deg=(bank + 180.) % 360. - 180.,
                         cmd_roll=trim if i <= 5 else min(1., trim + sign), alt_m=50. - 2. * t))
    return rows


class RollReview(unittest.TestCase):
    def test_unwrap_in_both_directions_and_interpolate(self):
        for sign in (1, -1):
            rows = history(sign)
            for row in rows:
                row['roll_deg'] *= .98
            # Preserve the wrap and change the endpoint to straddle the crossing.
            rows[14]['roll_deg'] = -sign * 10.
            rows[15]['roll_deg'] = sign * 30.
            result = passage(rows, sign)
            self.assertAlmostEqual(result['elapsed_s'], .4625)
            self.assertAlmostEqual(result['height_lost_m'], 1.425)

    def test_missing_sample_wrong_control_and_vertical_attitude(self):
        good = history(-1)
        for field, value in [('cmd_roll', .5), ('pitch_deg', 89.), ('t_s', .95)]:
            bad = deepcopy(good)
            bad[9][field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                passage(bad, -1)
        with self.assertRaises(ValueError):
            passage(good[:10], -1)

    def test_exposure_includes_only_the_moving_span(self):
        geometry = json.loads(GEOMETRY.read_bytes())
        ideal, disk, wide = exposure(geometry)
        self.assertEqual(ideal[2], 0.)
        self.assertAlmostEqual(disk[2], .0481, delta=.0001)
        self.assertTrue(0. < disk[3] < wide[3] < .1)
        geometry['thrust']['propeller_diameter']['value'] = 5.
        self.assertEqual(list(exposure(geometry))[1][3], 1.)


if __name__ == '__main__':
    unittest.main()
