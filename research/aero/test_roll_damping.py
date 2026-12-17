"""FWU-38 roll-damping helper checks; run: python3 research/aero/test_roll_damping.py

Frozen references come from docs/research/fixed-wing-unification/FWU-38-roll-damping.md
and the numpy prototype it was computed with (scratch vlm.py/fleet.py/final2.py,
2026-12-17; not kept in the repository). Lattice values here are pure Python.
"""

import math
import unittest

from roll_damping import (
    KAPPA_FIT_BRACKET, fit_kappa, refer_to_wing, roll_damping_factor, strip_roll_damping_ratio,
    surface_roll_damping, weissinger_derivatives, weissinger_roll_damping_ratio,
)

# Extra 300S wing as the record and its prototype used it: app/data/aircraft/gp_extra_300s_60.json
# reference span, area, root/tip taper; quarter-chord sweep from ex05/derivation.md.
EXTRA = (1.6256, 0.479999, 0.5235521235521235, -0.56, 0.0)
# Ugly Stik wing, rectangular AR 5.
STIK = (1.524, 0.4645, 1.0)

# Record fleet table (prototype fleet.json / final2.json): span, area, taper, quarter-chord sweep, dihedral,
# generator kappa, generator wing CLa (STIK and X99: the CLa minus tail share; they have no generator term),
# generator wing strip term as the record inferred it, record f3D, record "best" wing term.
FLEET = {
    "STIK": (1.524, 0.464515, 1.0, 0.0, 0.0, 0.9, 4.219839402387437, None, 0.6102968852158112, -0.4292258072313337),
    "EXG": (1.6256, 0.479999, 0.5235521235521235, -0.56, 0.0, 0.9, 4.094, -0.576226151504676, 0.690518991759457, -0.397895101162441),
    "EXE": (1.029, 0.19052770548000003, 0.5291915354144079, 0.0, 0.0, 0.9, 4.112520368654122, -0.579, 0.6907540817733068, -0.3999466133467446),
    "BG": (2.6416, 1.2556294683717664, 0.5291915354144078, 0.0, 0.0, 0.9, 4.112520368654122, -0.579, 0.6907540817675558, -0.3999466133434148),
    "GTP": (1.6, 0.31944, 0.9803600654664484, 0.0, 0.0, 0.8775, 4.412490873739455, -0.733, 0.6969921048431803, -0.5108952128500511),
    "P51": (2.82, 1.372494, 0.4606842737094838, 0.09, 5.0, 0.86, 3.996, -0.5405002633006962, 0.7308593340795578, -0.39502966250577254),
    "F4U": (2.777778, 1.440571, 0.4949108424566319, 0.0, 0.0, 0.835, 3.672, -0.5354818140438925, 0.7043365100365038, -0.37715939209169136),
    "AV": (2.0, 0.702275, 0.5298309131387592, 14.94, 1.33, 0.95, 4.236, -0.5756000440447688, 0.6895280315746266, -0.3968923653444578),
    "TL": (1.555, 0.327007, 1.0, 0.0, 1.977, 0.9, 4.32856403844933, -0.7210357326845768, 0.6792217184062914, -0.4897431293863576),
    "X99": (2.1, 0.75, 0.3123359580050854, 21.612020405144687, 1.5, 0.9, 4.3993, None, 0.7655763861402645, -0.414264024052211),
}
# The record's generator wing term differs from -CLa_w * R_strip(reference taper) here, so its best value
# (generator term x f3D) differs from CLa_w * R_kappa by exactly that ratio:
# F4U integrates the measured chord; the Avanti generator's strip term uses its geometric taper 0.4609.
GENERATOR_TERM_DIFFERS = ("F4U", "AV")


def elliptic_chords(aspect_ratio, span=1.0, points=400):
    """Piecewise-linear elliptic chord on sine-spaced breakpoints, zero at the tip."""
    half = span / 2.0
    root = 4.0 * span / (math.pi * aspect_ratio)
    out = []
    for k in range(points + 1):
        eta = math.sin(0.5 * math.pi * k / points)
        out.append((half * eta, root * math.sqrt(max(0.0, 1.0 - eta * eta))))
    out[-1] = (half, 0.0)
    return out


def relative(a, b):
    return abs(a / b - 1.0)


class StripLimitTests(unittest.TestCase):
    def test_strip_ratio_closed_form(self):
        self.assertEqual(strip_roll_damping_ratio(1.0), -1.0 / 6.0)
        self.assertAlmostEqual(strip_roll_damping_ratio(0.5), -2.5 / 18.0, places=15)
        for taper in (0.2, 0.5, 1.0):
            chords = [(0.0, 1.0), (3.0, taper)]
            self.assertAlmostEqual(strip_roll_damping_ratio(chords=chords), strip_roll_damping_ratio(taper), places=14)

    def test_lattice_reaches_the_strip_limit_at_high_aspect_ratio(self):
        # AR 20000 (unit chord), 80 sine-spaced panels per side: Clp -> -a0 (1+3 lambda)/(12 (1+lambda)), a0 = 2 pi kappa.
        # Measured error at AR 20000 <= 0.08 % (CLa <= 0.03 %); at AR 2000 0.4-0.65 %; it decays roughly as 1/AR.
        for taper in (1.0, 0.5):
            for kappa in (1.0, 0.9):
                with self.subTest(taper=taper, kappa=kappa):
                    a0 = 2.0 * math.pi * kappa
                    limit = a0 * strip_roll_damping_ratio(taper)
                    cla, clp = weissinger_derivatives(20000.0, 20000.0, taper, kappa=kappa)
                    self.assertLess(relative(clp, limit), 0.001)
                    self.assertLess(relative(cla, a0), 0.0005)
                    _, clp_2000 = weissinger_derivatives(2000.0, 2000.0, taper, kappa=kappa)
                    self.assertLess(relative(clp_2000, limit), 0.007)
                    self.assertGreater(relative(clp_2000, limit), 5.0 * relative(clp, limit))


class RecordAnchorTests(unittest.TestCase):
    def test_extra_300s_convergence_anchors(self):
        # Record: single panel, kappa 0.9, 20/40/80/160 per side -> -0.09765/-0.09729/-0.09709/-0.09699.
        for panels, expected in ((20, -0.09765), (40, -0.09729), (80, -0.09709), (160, -0.09699)):
            with self.subTest(panels=panels):
                ratio = weissinger_roll_damping_ratio(*EXTRA, kappa=0.9, panels_per_side=panels)
                self.assertEqual(round(ratio, 5), expected)

    def test_rectangular_ar5_refinement(self):
        # Record: rectangular AR 5, kappa 1 (prototype default), 10 -> 160 per side: Clp -0.404 -> -0.387.
        # Prototype outputs.txt to five digits: -0.40434 -0.39556 -0.39080 -0.38834 -0.38709.
        values = [weissinger_derivatives(*STIK, kappa=1.0, panels_per_side=n)[1] for n in (10, 20, 40, 80, 160)]
        for value, expected in zip(values, (-0.40434, -0.39556, -0.39080, -0.38834, -0.38709)):
            self.assertEqual(round(value, 5), expected)
        self.assertEqual(round(values[0], 3), -0.404)
        self.assertEqual(round(values[-1], 3), -0.387)
        self.assertTrue(all(a < b for a, b in zip(values, values[1:])))
        self.assertLess(relative(values[-1], values[-2]), 0.004)

    def test_lifting_surface_anchors_for_the_lift_slope(self):
        # Prototype multi-chordwise lattice (8 chordwise x 80 per side, a0 = 2 pi), record lines
        # "Rectangular AR 5" and "elliptic AR 5 ... 4.124 / -0.3700": single panel within 1 % / 2 %.
        cla, clp = weissinger_derivatives(*STIK, kappa=1.0)
        self.assertLess(relative(cla, 3.9696), 0.010)   # measured -0.92 %
        self.assertLess(relative(clp, -0.39474), 0.020)  # measured -1.62 %
        cla, clp = weissinger_derivatives(1.0, None, None, kappa=1.0, chords=elliptic_chords(5.0))
        self.assertLess(relative(cla, 4.1245), 0.006)   # measured -0.49 %
        self.assertLess(relative(clp, -0.37003), 0.010)  # measured -0.78 %
        # Kinner's exact circular wing (AR 4/pi): CLa 1.790 per rad (record, literature). Measured -1.03 %.
        cla, _ = weissinger_derivatives(1.0, None, None, kappa=1.0, chords=elliptic_chords(4.0 / math.pi))
        self.assertLess(relative(cla, 1.790), 0.015)
        # Helmbold/DATCOM 2 pi A / (2 + sqrt(A^2/kappa^2 + 4)) ignores the planform shape. The inviscid lattice
        # lies 7.1-7.5 % below it on rectangular AR 5 and 6 (record: "Helmbold against an inviscid VLM 5-9 %
        # lower"), and 3.5 % below on the elliptic AR 5 wing. The ratio method keeps each generator's CLa.
        for aspect in (5.0, 6.0):
            for kappa in (1.0, 0.9):
                helmbold = 2 * math.pi * aspect / (2 + math.sqrt((aspect / kappa) ** 2 + 4))
                cla, _ = weissinger_derivatives(aspect, 1.0 * aspect, 1.0, kappa=kappa)
                with self.subTest(aspect=aspect, kappa=kappa):
                    self.assertTrue(0.91 < cla / helmbold < 0.94, cla / helmbold)


class InvariantTests(unittest.TestCase):
    def test_scale_independence_and_sign(self):
        base = weissinger_roll_damping_ratio(1.6256, 0.479999, 0.52, 10.0, 3.0, kappa=0.9)
        scaled = weissinger_roll_damping_ratio(1.6256 * 7.3, 0.479999 * 7.3 ** 2, 0.52, 10.0, 3.0, kappa=0.9)
        self.assertLess(base, 0.0)
        self.assertAlmostEqual(base, scaled, delta=1e-13)
        cla, clp = weissinger_derivatives(1.6256, 0.479999, 0.52, kappa=0.9)
        self.assertGreater(cla, 0.0)
        self.assertLess(clp, 0.0)

    def test_monotone_in_aspect_ratio(self):
        for taper in (1.0, 0.4):
            values = [weissinger_roll_damping_ratio(a, a, taper, kappa=0.9, panels_per_side=40)
                      for a in (2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 15.0, 30.0)]
            with self.subTest(taper=taper):
                self.assertTrue(all(b < a for a, b in zip(values, values[1:])), values)
                # R tends to the strip ratio from above as AR grows.
                self.assertGreater(values[-1], strip_roll_damping_ratio(taper))

    def test_sweep_is_not_sign_symmetric(self):
        # Forward and aft sweep differ (the control points sit aft of the bound vortex). On the Extra
        # planform both +-15 and +-30 deg raise |Clp/CLa| slightly over the unswept wing (lattice property).
        span, area, taper = EXTRA[:3]
        straight = weissinger_roll_damping_ratio(span, area, taper, kappa=0.9)
        for sweep in (15.0, 30.0):
            aft = weissinger_roll_damping_ratio(span, area, taper, sweep, kappa=0.9)
            forward = weissinger_roll_damping_ratio(span, area, taper, -sweep, kappa=0.9)
            with self.subTest(sweep=sweep):
                self.assertGreater(relative(forward, aft), 1e-3)
                self.assertLess(aft, straight)
                self.assertLess(forward, straight)
                self.assertLess(relative(aft, straight), 0.04)
                self.assertLess(relative(forward, straight), 0.04)

    def test_dihedral_small_even_and_damping(self):
        # Fixed projected span: dihedral tilts the roll onset and the arms, so |Clp/CLa| grows about as
        # 1/cos^4: +1.5 % at 5 deg. Anhedral gives the same value.
        span, area, taper = EXTRA[:3]
        flat = weissinger_roll_damping_ratio(span, area, taper, kappa=0.9)
        up = weissinger_roll_damping_ratio(span, area, taper, 0.0, 5.0, kappa=0.9)
        down = weissinger_roll_damping_ratio(span, area, taper, 0.0, -5.0, kappa=0.9)
        self.assertAlmostEqual(up, down, delta=1e-15)
        self.assertLess(up, flat)
        self.assertLess(relative(up, flat), 0.02)

    def test_determinism(self):
        first = surface_roll_damping(4.094, *EXTRA, kappa=0.9)
        self.assertEqual(first, surface_roll_damping(4.094, *EXTRA, kappa=0.9))
        fitted = surface_roll_damping(4.094, *EXTRA, kappa=None)
        self.assertEqual(fitted, surface_roll_damping(4.094, *EXTRA, kappa=None))


class ChordDistributionTests(unittest.TestCase):
    def test_linear_chords_reduce_to_the_tapered_case(self):
        span, area, taper, sweep, dihedral = 1.6, 0.48, 0.5, 8.0, 2.0
        root = 2.0 * area / (span * (1.0 + taper))
        tapered = weissinger_derivatives(span, area, taper, sweep, dihedral, kappa=0.9)
        two = weissinger_derivatives(span, None, None, sweep, dihedral, kappa=0.9,
                                     chords=[(0.0, root), (span / 2, taper * root)])
        three = weissinger_derivatives(span, None, None, sweep, dihedral, kappa=0.9,
                                       chords=[(0.0, root), (0.3, root + (taper * root - root) * 0.3 / 0.8),
                                               (span / 2, taper * root)])
        for value in (two, three):
            self.assertLess(relative(value[0], tapered[0]), 1e-13)
            self.assertLess(relative(value[1], tapered[1]), 1e-13)
        self.assertLess(relative(roll_damping_factor(span, None, None, sweep, dihedral, kappa=0.9,
                                                     chords=[(0.0, root), (span / 2, taper * root)]),
                                 roll_damping_factor(span, area, taper, sweep, dihedral, kappa=0.9)), 1e-13)

    def test_constant_extension_beyond_the_stations(self):
        # Stations that start outboard of the root or stop inboard of the tip keep their end chords.
        rect = weissinger_roll_damping_ratio(1.5, 0.45, 1.0, kappa=0.9)
        partial = weissinger_roll_damping_ratio(1.5, None, None, kappa=0.9, chords=[(0.1, 0.3), (0.6, 0.3)])
        self.assertLess(relative(partial, rect), 1e-13)


class FleetTests(unittest.TestCase):
    def test_fleet_f3d_matches_the_record(self):
        for name, (span, area, taper, sweep, dihedral, kappa, _, _, f3d, _) in FLEET.items():
            with self.subTest(name=name):
                value = roll_damping_factor(span, area, taper, sweep, dihedral, kappa=kappa)
                self.assertLess(relative(value, f3d), 1e-9)

    def test_fleet_wing_terms_with_the_generator_kappa(self):
        # surface_roll_damping(CLa_w, ...) = CLa_w R_kappa. The record's best wing term is the generator's
        # strip term x f3D; where that strip term equals -CLa_w R_strip both agree within 0.5 %
        # (the record inferred EXE/BG/GTP's term from the measured oracle, rounded to 3 digits).
        for name, (span, area, taper, sweep, dihedral, kappa, cla, generator, f3d, best) in FLEET.items():
            with self.subTest(name=name):
                value = surface_roll_damping(cla, span, area, taper, sweep, dihedral, kappa=kappa)
                if generator is not None:
                    self.assertLess(relative(best, generator * f3d), 1e-12)
                    strip = cla * strip_roll_damping_ratio(taper)  # the generators' strip wing term
                    self.assertLess(relative(value / best, strip / generator), 1e-9)
                if name in GENERATOR_TERM_DIFFERS:
                    self.assertGreater(relative(value, best), 0.03)
                else:
                    self.assertLess(relative(value, best), 0.005)

    def test_fleet_fitted_kappa(self):
        # kappa=None fits the lattice CLa to the generator CLa_w (Helmbold, 4-8 % above the lattice), which
        # raises kappa and lowers |R|: the fitted wing term sits 1.0-1.9 % below the explicit-kappa one for
        # the generator airplanes (F4U 0.2 % above: its CLa_w carries the gull cos^2 factor). Stik and X99
        # (no generator kappa) fit kappa 1.12 and 1.06.
        for name, (span, area, taper, sweep, dihedral, kappa, cla, generator, _, _) in FLEET.items():
            with self.subTest(name=name):
                fitted_kappa = fit_kappa(cla, span, area, taper, sweep, dihedral)
                self.assertTrue(KAPPA_FIT_BRACKET[0] <= fitted_kappa <= KAPPA_FIT_BRACKET[1])
                lattice_cla, lattice_clp = weissinger_derivatives(span, area, taper, sweep, dihedral, kappa=fitted_kappa)
                self.assertLess(relative(lattice_cla, cla), 1e-10)
                fitted = surface_roll_damping(cla, span, area, taper, sweep, dihedral, kappa=None)
                self.assertLess(relative(fitted, lattice_clp), 1e-10)
                if generator is not None:
                    explicit = surface_roll_damping(cla, span, area, taper, sweep, dihedral, kappa=kappa)
                    self.assertLess(relative(fitted, explicit), 0.025)

    def test_kappa_sensitivity(self):
        # Extra 300S: R at kappa 0.85 / 0.90 / 1.00 = -0.09838 / -0.09709 / -0.09472 (-1.3 % per 0.05 kappa
        # below 0.9, -2.4 % from 0.9 to 1.0). Rectangular AR 5: -0.10335 / -0.10172 / -0.09874 (-2.9 %).
        for planform, expected in ((EXTRA, (-0.09838, -0.09709, -0.09472)), (STIK, (-0.10335, -0.10172, -0.09874))):
            values = [weissinger_roll_damping_ratio(*planform, kappa=k) for k in (0.85, 0.9, 1.0)]
            self.assertEqual(tuple(round(v, 5) for v in values), expected)
            self.assertTrue(values[0] < values[1] < values[2])
            self.assertTrue(0.02 < relative(values[2], values[1]) < 0.03)

    def test_stabiliser_referred_to_the_wing(self):
        # Record (final2.py): stab_best = eta CLa_h R_kappa(AR_h, taper 0.6 assumed, 30 per side, kappa 0.9)
        # (Sh/S)(bh/b)^2, eta 0.9; the geometry factor is recovered from the record's strip stabiliser term.
        cases = {"EXG": (3.629, 3.93, True, -0.014593796520160286, -0.009092658667473262),
                 "P51": (3.651, 3.99, True, -0.011316451796408793, -0.007077833792806753),
                 "F4U": (3.976, 5.01, False, -0.008839915861344421, -0.010244783168356775),
                 "AV": (3.782, 4.49, False, -0.012307376761951372, -0.013878528691101165)}
        for name, (cla_h, aspect_h, tapered, stab_strip, stab_best) in cases.items():
            with self.subTest(name=name):
                taper_factor = (1 + 3 * 0.6) / (1 + 0.6) if tapered else 1.0
                geometry = stab_strip / (-0.9 * cla_h / 12 * taper_factor)
                own = surface_roll_damping(cla_h, math.sqrt(aspect_h), 1.0, 0.6, kappa=0.9, panels_per_side=30)
                # Unit stabiliser area, span bh = sqrt(AR_h); a wing of span bh and area 1/geometry has the
                # record's (Sh/S)(bh/b)^2.
                referred = refer_to_wing(own, surface_area=1.0, surface_span=math.sqrt(aspect_h),
                                         wing_area=1.0 / geometry, wing_span=math.sqrt(aspect_h),
                                         dynamic_pressure_ratio=0.9)
                self.assertLess(relative(referred, stab_best), 1e-9)
                fine = surface_roll_damping(cla_h, math.sqrt(aspect_h), 1.0, 0.6, kappa=0.9)
                self.assertLess(relative(fine, own), 0.01)

    def test_refer_to_wing_algebra(self):
        self.assertAlmostEqual(refer_to_wing(-0.4, surface_area=0.1, surface_span=0.6, wing_area=0.5,
                                             wing_span=1.5, dynamic_pressure_ratio=0.9),
                               -0.4 * 0.9 * 0.2 * 0.16, places=15)


class ValidationTests(unittest.TestCase):
    def test_rejects_invalid_inputs(self):
        good = dict(span=1.6, area=0.48, taper=0.5, quarter_chord_sweep_deg=0.0, dihedral_deg=0.0, kappa=0.9)
        bad = [dict(span=0), dict(span=-1), dict(area=0), dict(taper=0), dict(taper=1.01), dict(taper=-0.5),
               dict(quarter_chord_sweep_deg=60), dict(quarter_chord_sweep_deg=-61), dict(dihedral_deg=30),
               dict(dihedral_deg=-30), dict(kappa=0), dict(kappa=1.21), dict(kappa=-0.9),
               dict(panels_per_side=3), dict(panels_per_side=321), dict(panels_per_side=80.0),
               dict(panels_per_side=True), dict(area=None), dict(taper=None)]
        for key in ("span", "area", "taper", "quarter_chord_sweep_deg", "dihedral_deg", "kappa"):
            for value in (float("nan"), float("inf"), True, "1", 10 ** 400):
                bad.append({key: value})
        for changes in bad:
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                weissinger_roll_damping_ratio(**dict(good, **changes))

    def test_rejects_invalid_chords(self):
        for chords in [0.3, "ab", (), [(0.0, 0.3)], [(0.0, 0.3, 1)], [(0.0, 0.3), (0.0, 0.2)],
                       [(0.5, 0.3), (0.2, 0.2)], [(0.0, 0.3), (0.9, 0.2)], [(-0.1, 0.3), (0.8, 0.2)],
                       [(0.0, 0.0), (0.8, 0.2)], [(0.0, 0.3), (0.4, 0.0), (0.8, 0.0)], [(0.0, -0.3), (0.8, 0.2)],
                       [(0.0, float("nan")), (0.8, 0.2)], ["ab", "cd"]]:
            with self.subTest(chords=chords), self.assertRaises(ValueError):
                weissinger_roll_damping_ratio(1.6, None, None, kappa=0.9, chords=chords)
        with self.assertRaises(ValueError):
            weissinger_roll_damping_ratio(1.6, 0.48, None, kappa=0.9, chords=[(0.0, 0.3), (0.8, 0.2)])
        with self.assertRaises(ValueError):
            weissinger_roll_damping_ratio(1.6, None, 0.5, kappa=0.9, chords=[(0.0, 0.3), (0.8, 0.2)])
        for args, kwargs in [((), {}), ((0.5,), dict(chords=[(0.0, 1.0), (1.0, 0.5)])), ((0.0,), {}),
                             ((), dict(chords=[(0.0, 1.0)])), ((), dict(chords=[(0.0, 1.0), (0.0, 0.5)]))]:
            with self.subTest(args=args, kwargs=kwargs), self.assertRaises(ValueError):
                strip_roll_damping_ratio(*args, **kwargs)

    def test_rejects_unreachable_lift_slope_and_bad_reference(self):
        for lift_slope in (6.0, 0.5, 0.0, -4.0, float("nan")):
            with self.subTest(lift_slope=lift_slope), self.assertRaises(ValueError):
                surface_roll_damping(lift_slope, *EXTRA, kappa=None)
        with self.assertRaises(TypeError):
            surface_roll_damping(4.0, *EXTRA)  # kappa is a required keyword
        for changes in [dict(surface_clp=0.1), dict(surface_area=0), dict(wing_span=-1),
                        dict(dynamic_pressure_ratio=0), dict(surface_span=float("inf"))]:
            arguments = dict(surface_clp=-0.4, surface_area=0.1, surface_span=0.6, wing_area=0.5, wing_span=1.5)
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                refer_to_wing(**dict(arguments, **changes))


if __name__ == "__main__":
    unittest.main()
