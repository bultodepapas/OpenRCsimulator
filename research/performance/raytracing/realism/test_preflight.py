import unittest

from preflight import bc7_bytes, dielectric, lambert_cap, ledger, strip_coverage, water


class FixtureTests(unittest.TestCase):
    def test_water(self):
        self.assertAlmostEqual(dielectric(0), (0.333 / 2.333) ** 2)
        self.assertAlmostEqual(dielectric(90), 1.0)
        self.assertAlmostEqual(dielectric(60), 0.05969, places=4)
        self.assertAlmostEqual(water(0.76)["f0"], 0.092416)
        self.assertLess(water((0.02 / 0.16) ** 0.5)["f90"], 1.0)

    def test_disc(self):
        self.assertAlmostEqual(strip_coverage(), 0.2452, places=4)
        self.assertAlmostEqual(strip_coverage(left=-1, right=1), 1.0)
        self.assertAlmostEqual(strip_coverage(left=1, right=2), 0.0)

    def test_sky(self):
        self.assertAlmostEqual(lambert_cap(45), 0.09)
        self.assertAlmostEqual(lambert_cap(90), 0.0)
        self.assertAlmostEqual(lambert_cap(60, cap=1.0), 0.18)

    def test_full_mips_include_small_blocks(self):
        self.assertEqual(bc7_bytes(4), 48)
        self.assertEqual(bc7_bytes(512), 349552)
        self.assertEqual(bc7_bytes(256), 87408)

    def test_odd_dimensions_and_overflow(self):
        result = ledger(5, 3, 0, 0, 2, 4)
        self.assertEqual(result["half_extent_rgba16f_bytes"], 96)
        self.assertEqual(result["primary_queries_if_all_half_extent_pixels_trace"], 24)
        result = ledger(3840, 2160, 0, 0, 40, 1)
        self.assertLess(result["remaining_mib_before_other_allocations"]["512"], 0)


if __name__ == "__main__":
    unittest.main()
