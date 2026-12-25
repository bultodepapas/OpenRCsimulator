"""Glow-Stik thrust trial 2026-12-25: the propeller section and the full-throttle curves against published data."""
import json
import math
import unittest

import bench_tests as bench
import build_installations as build
import build_profiles as profiles
import calibration_report as report

FIT = json.loads((build.ROOT / "research/glow-engines/section_fits.json").read_bytes())["apc_sport_11x6_uiuc"]
CAMBERED = (FIT["chord_over_diameter"], FIT["zero_lift_angle_rad"])
SYMMETRIC = (0.0211364169120926 / 0.3048, 0.0)  # the section both Stiks used until this trial


def coefficients(section, pitch_in, j, diameter_in=11.0, rpm=6000.0):
    d, n = diameter_in * 0.0254, rpm / 60.0
    load = report.annular_prop_performance(rpm, j * n * d, d, pitch_in * 0.0254, section[0] * d, 1.225, {
        "lift_slope_per_rad": 5.5, "cd0": 0.022, "induced_drag": 0.06, "blades": 2.0, "zero_lift_angle_rad": section[1]})
    return load["thrust_n"] / (1.225 * n * n * d ** 4), load["shaft_power_w"] / (1.225 * n ** 3 * d ** 5)


def merit(ct, cp):
    return ct ** 1.5 * math.sqrt(2.0 / math.pi) / cp


class GlowStikTrialTests(unittest.TestCase):
    def test_section_predicts_propellers_it_was_not_fitted_to(self):
        for name in ("APC 11x5", "APC 11x7", "APC 11x8"):
            pitch = float(name[-1])
            rows = [r for r in bench.DATA["uiuc_advance"][name] if r[0] > 0.0]
            for axis in (0, 1):
                def rms(section):
                    return math.sqrt(sum((coefficients(section, pitch, r[0])[axis] - r[axis + 1]) ** 2 for r in rows) / len(rows))
                with self.subTest(prop=name, axis=("CT", "CP")[axis]):
                    self.assertLess(rms(CAMBERED), 0.008)
                    self.assertGreater(rms(SYMMETRIC), 2.5 * rms(CAMBERED))

    def test_symmetric_section_turns_more_power_into_static_thrust_than_any_measured_propeller(self):
        measured = [merit(*bench.DATA["uiuc_advance"][name][0][1:]) for name in ("APC 11x5", "APC 11x6", "APC 11x7", "APC 11x8")]
        for diameter, pitch in ((12.0, 6.0), (12.0, 7.0)):
            self.assertGreater(merit(*coefficients(SYMMETRIC, pitch, 0.0, diameter)), 1.2 * max(measured))
            self.assertLess(merit(*coefficients(CAMBERED, pitch, 0.0, diameter)), max(measured))

    def test_55ax_turns_the_rpm_measured_on_its_own_propeller(self):
        rpm, _, diameter = bench.static_point("stik_55ax_2t", 1.0)
        self.assertAlmostEqual(diameter, 12 * 0.0254)
        self.assertAlmostEqual(rpm, 10330.0, delta=2.0)

    def test_61fx_follows_its_own_dynamometer_test(self):
        profile = profiles.measured("os_max_61fx_measured_candidate")
        for rpm in (9250, 9900, 10450, 10950, 11750, 12250, 13000):
            self.assertAlmostEqual(report.evaluate(profile, rpm)["brake_shaft_torque_nm"] / bench.dynamometer_torque("os_61fx", rpm),
                                   1.0, delta=0.02)

    def test_only_the_curve_changes(self):
        for engine, spec in profiles.MEASURED_CURVE.items():
            bare, trial = profiles.candidate(spec["base"]), profiles.measured(engine)
            self.assertEqual({k: bare[k] for k in ("fuel", "operation", "family")}, {k: trial[k] for k in ("fuel", "operation", "family")})
            for rpm in (2000, 3000, 4000, 24000, 32000):  # idle and windmill regions are the bare candidate's
                a, b = (report.evaluate(p, rpm) for p in (bare, trial))
                self.assertAlmostEqual(a["brake_shaft_torque_nm"], b["brake_shaft_torque_nm"], delta=0.004)
                self.assertAlmostEqual(a["delivered_premix_kg_s"], b["delivered_premix_kg_s"], delta=1e-12)


if __name__ == "__main__":
    unittest.main()
