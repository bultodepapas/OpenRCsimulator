"""Check the transcribed bench tests against their own printed values."""
import math
import unittest

import bench_tests as bench


class BenchTests(unittest.TestCase):
    def test_torque_reproduces_the_printed_power(self):
        # The two curves of one test must agree, so a misread digit shows up here.
        for engine, limit in (("os_61fx", 0.012), ("os_46ax", 0.045)):
            test = bench.DATA["dynamometer"][engine]
            for rpm, bhp in test["corrected_bhp"]:
                if test["torque_oz_in"][0][0] <= rpm <= test["torque_oz_in"][-1][0]:
                    power = bench.dynamometer_torque(engine, rpm) * rpm * math.tau / 60 / bench.HP
                    self.assertLess(abs(power / bhp - 1), limit, (engine, rpm))

    def test_propellers_agree_with_the_dynamometer(self):
        test = bench.DATA["dynamometer"]["os_46ax"]
        for prop, rpm in bench.DATA["propeller_rpm"]["os_46ax"]["man-2004-10"].items():
            if prop in bench.DATA["uiuc_static_cp"]:
                dyno = bench.sample(test["torque_oz_in"], rpm) * bench.OZ_IN * rpm * math.tau / 60
                self.assertLess(abs(bench.propeller_power(prop, rpm, 1.158) / dyno - 1), 0.13, prop)

    def test_every_row_names_a_source(self):
        named = set(bench.DATA["sources"])
        self.assertTrue(all(row["source"] in named for group in ("dynamometer", "thrust_stand")
                            for row in bench.DATA[group].values()))
        self.assertTrue(all(source in named for tests in bench.DATA["propeller_rpm"].values() for source in tests))


if __name__ == "__main__":
    unittest.main()
