"""F4U-22 checks of antisymmetric_loading.py against FWU-38's lattice and closed-form lifting-line results."""

import math
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from antisymmetric_loading import antisymmetric_factor  # noqa: E402
from roll_damping import roll_damping_factor  # noqa: E402

TAPERED = [(0.0, 0.7), (1.4, 0.35)]


def elliptic(span, root, stations=81):
    half = span / 2
    ys = [half * math.sin(0.5 * math.pi * i / (stations - 1)) for i in range(stations)]
    return [(y, max(root * math.sqrt(max(1 - (y / half) ** 2, 0.0)), 1e-4)) for y in ys]


class AntisymmetricLoading(unittest.TestCase):
    def test_linear_incidence_is_roll_damping(self):
        for chords, kappa in ((TAPERED, 0.9), ([(0.0, 0.3), (0.8, 0.3)], 1.0)):
            span = 2 * chords[-1][0]
            self.assertAlmostEqual(antisymmetric_factor(span, chords, lambda y: y, kappa=kappa),
                                   roll_damping_factor(span, None, None, kappa=kappa, chords=chords), delta=1e-6)

    def test_linear_incidence_is_roll_damping_on_a_swept_wing(self):
        factor = antisymmetric_factor(2.0, [(0.0, 0.43), (1.0, 0.2)], lambda y: y, kappa=0.95, quarter_chord_sweep_deg=15.0)
        reference = roll_damping_factor(2.0, None, None, 15.0, kappa=0.95, chords=[(0.0, 0.43), (1.0, 0.2)])
        self.assertAlmostEqual(factor, reference, delta=1e-6)

    def test_elliptic_high_aspect_ratio_tends_to_lifting_line(self):
        # Lifting line on an elliptic wing: every linear-incidence loading keeps a0/(1 + 2 a0/(pi AR)) against the
        # symmetric a0/(1 + a0/(pi AR)), so with a0 = 2 pi the ratio is (1 + 2/AR)/(1 + 4/AR).
        # A lattice also carries the finite-chord effect the lifting line lacks, so the gap must close as AR grows.
        gaps = []
        for span in (10.0, 20.0, 40.0):
            ar = 4 * span / math.pi  # elliptic wing with a 1 m root chord
            gaps.append(abs(antisymmetric_factor(span, elliptic(span, 1.0), lambda y: y, kappa=1.0) - (1 + 2 / ar) / (1 + 4 / ar)))
        self.assertLess(gaps[1], 0.6 * gaps[0])
        self.assertLess(gaps[2], 0.6 * gaps[1])
        self.assertLess(gaps[2], 0.006)

    def test_scale_and_amplitude_do_not_matter(self):
        step = lambda lo, hi: lambda y: float(lo <= y <= hi)
        one = antisymmetric_factor(2.8, TAPERED, step(0.84, 1.33), kappa=0.9)
        big = antisymmetric_factor(28.0, [(10 * y, 10 * c) for y, c in TAPERED], lambda y: 7.0 * step(8.4, 13.3)(y), kappa=0.9)
        self.assertAlmostEqual(one, big, delta=1e-9)

    def test_panel_count_converges(self):
        values = [antisymmetric_factor(2.8, TAPERED, lambda y: float(0.84 <= y <= 1.33), kappa=0.9, panels_per_side=n)
                  for n in (40, 80, 160)]
        self.assertLess(abs(values[2] - values[1]), 0.0015)
        self.assertLess(abs(values[2] - values[1]), abs(values[1] - values[0]))

    def test_shape_without_strip_moment_refuses(self):
        with self.assertRaises(ValueError):
            antisymmetric_factor(2.8, TAPERED, lambda y: 0.0, kappa=0.9)


if __name__ == "__main__":
    unittest.main()
