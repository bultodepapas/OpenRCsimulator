import math
import unittest

import stopped_propeller as sp


class StoppedPropeller(unittest.TestCase):
    def test_reproduces_the_report_drag_table(self):
        # TR 464: propeller 4412, 9 ft, 17 deg: 5.9, 23.6, 53.0 and 94.4 lb at 25, 50, 75 and 100 mph.
        c = sp.stopped_drag(sp.REFERENCE_SOLIDITY, 17.0)["value"]
        for mph, pounds in ((25, 5.9), (50, 23.6), (75, 53.0), (100, 94.4)):
            v = mph * 5280.0 / 3600.0
            self.assertAlmostEqual(c * 0.002378 * v * v * 81.0 / pounds, 1.0, delta=0.01)

    def test_is_a_plate_drag_on_the_blade_area(self):
        # Drag / (q x blade area) of a flat plate across the flow is about 1.1 to 1.2.
        cd = 2.0 * sp.locked_coefficient(0.0) / (sp.REFERENCE_SOLIDITY * math.pi / 4.0)
        self.assertTrue(1.0 < cd < 1.25, cd)

    def test_scales_with_solidity_and_count(self):
        one = sp.stopped_drag(0.08, 15.0)["value"]
        self.assertAlmostEqual(sp.stopped_drag(0.04, 15.0)["value"] / one, 0.5, delta=0.01)
        self.assertAlmostEqual(sp.stopped_drag(0.08, 15.0, 2)["value"] / one, 2.0, delta=0.01)

    def test_blade_angle_and_refusals(self):
        self.assertAlmostEqual(sp.blade_angle(12.0, 8.0), 15.79, delta=0.01)
        for args in ((0.08, 45.0), (0.08, -1.0), (0.0, 15.0), (float("nan"), 15.0)):
            with self.assertRaises(ValueError):
                sp.stopped_drag(*args)


if __name__ == "__main__":
    unittest.main()
