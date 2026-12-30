"""FWU-48 checks: axis signs, closed-form lifting line and published charts."""

import math
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import wing_axes as wa  # noqa: E402


def elliptic(span, root, stations=81):
    half = span / 2
    ys = [half * math.sin(0.5 * math.pi * i / (stations - 1)) for i in range(stations)]
    return [(y, max(root * math.sqrt(max(1 - (y / half) ** 2, 0.0)), 1e-4)) for y in ys]


class Axes(unittest.TestCase):
    STABILITY = dict(clp=-.45, clr=.10, cnp=-.02, cnr=-.01)

    def test_matches_turning_the_vectors(self):
        """Independent route: body rate -> stability rate -> stability moment -> body moment, one unit rate at a time."""
        alpha = math.radians(7)
        # Stability x is the wind direction: body x turned nose-down by alpha, so it has a +z (down) part.
        x, z = (math.cos(alpha), math.sin(alpha)), (-math.sin(alpha), math.cos(alpha))
        d = self.STABILITY
        got = wa.rates_in_body_axes(alpha, **d)
        for column, (p, r) in enumerate(((1., 0.), (0., 1.))):
            ps, rs = p*x[0] + r*x[1], p*z[0] + r*z[1]
            roll, yaw = d["clp"]*ps + d["clr"]*rs, d["cnp"]*ps + d["cnr"]*rs
            self.assertAlmostEqual(got[column], roll*x[0] + yaw*z[0], places=14)
            self.assertAlmostEqual(got[2 + column], roll*x[1] + yaw*z[1], places=14)

    def test_turning_back_restores_the_input(self):
        clp, clr, cnp, cnr = wa.rates_in_body_axes(.1, **self.STABILITY)
        back = wa.rates_in_body_axes(-.1, clp=clp, clr=clr, cnp=cnp, cnr=cnr)
        for got, want in zip(back, (self.STABILITY[k] for k in ("clp", "clr", "cnp", "cnr"))):
            self.assertAlmostEqual(got, want, places=14)

    def test_signs_a_pilot_would_recognise(self):
        """Roll damping of a wing at positive angle of attack drags the nose away from the roll; pure damping, no lift."""
        _, clr, cnp, _ = wa.rates_in_body_axes(.1, clp=-.45, clr=0., cnp=0., cnr=0.)
        self.assertLess(cnp, 0.)
        self.assertAlmostEqual(clr, cnp)
        # Right aileron down lifts the right wing: roll left. About body z its lift pulls the nose left as well.
        roll, yaw = wa.moments_in_body_axes(.1, roll=-.1, yaw=0.)
        self.assertLess(roll, 0.)
        self.assertLess(yaw, 0.)

    def test_steady_roll_about_the_wind_is_axis_free(self):
        """The aileron that holds a roll about the wind direction must be the same in both axis systems."""
        alpha, clda, cnda = .08, -.12, .01
        clp, clr, cnp, cnr = wa.rates_in_body_axes(alpha, **self.STABILITY)
        roll, yaw = wa.moments_in_body_axes(alpha, roll=clda, yaw=cnda)
        p, r, aileron = .1*math.cos(alpha), .1*math.sin(alpha), -self.STABILITY["clp"]*.1/clda
        cl, cn = clp*p + clr*r + roll*aileron, cnp*p + cnr*r + yaw*aileron
        self.assertAlmostEqual(cl*math.cos(alpha) + cn*math.sin(alpha), 0., places=14)
        self.assertAlmostEqual(cn*math.cos(alpha) - cl*math.sin(alpha), self.STABILITY["cnp"]*.1 + cnda*aileron, places=14)


class InducedYaw(unittest.TestCase):
    def test_published_charts(self):
        for ar, want in wa.CHART_CNP.items():
            got = wa.induced_yaw(2.0, wa.tapered(ar, .5), lambda y: float(y >= .6), kappa=1.0)
            self.assertAlmostEqual(got.cnp_per_cl/want, 1., delta=.30)
            if ar in wa.CHART_K:
                self.assertAlmostEqual(got.adverse_yaw/wa.CHART_K[ar], 1., delta=.12)

    def test_slender_elliptic_wing_tends_to_lifting_line(self):
        """Glauert's series: a linear twist gives K = 3/(pi A), and Cnp/CL = -(A-2)/(8(A+4))."""
        gaps = []
        for span in (10., 20., 40.):
            ar = 4*span/math.pi
            got = wa.induced_yaw(span, elliptic(span, 1.0), lambda y: y, kappa=1.0)
            gaps.append((abs(got.adverse_yaw*math.pi*ar/3 - 1), abs(got.cnp_per_cl + (ar-2)/(8*(ar+4)))))
        self.assertLess(gaps[2][0], .02)
        self.assertLess(gaps[2][1], .002)
        self.assertLess(gaps[2][1], gaps[0][1])

    def test_scale_amplitude_and_panels_do_not_matter(self):
        chords = wa.tapered(5.5, .5)
        base = wa.induced_yaw(2.0, chords, lambda y: float(y >= .3), kappa=.9)
        big = wa.induced_yaw(20.0, [(10*y, 10*c) for y, c in chords], lambda y: 7.*float(y >= 3.), kappa=.9)
        fine = wa.induced_yaw(2.0, chords, lambda y: float(y >= .3), kappa=.9, panels_per_side=160)
        for a, b, c in zip(base, big, fine):
            self.assertAlmostEqual(a, b, delta=1e-9)
            self.assertLess(abs(a/c - 1), .01)

    def test_zero_aileron_refuses(self):
        with self.assertRaises(ValueError):
            wa.induced_yaw(2.0, wa.tapered(6, .5), lambda y: 0., kappa=.9)


if __name__ == "__main__":
    unittest.main()
