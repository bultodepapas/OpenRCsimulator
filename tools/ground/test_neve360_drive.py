"""Independent gearing, speed and optional transverse profile checks for RCV-53."""

import json
from math import pi, tan
import subprocess
import sys
import unittest

import neve360_drive as drive

try:
    from shapely.geometry import Polygon
    from shapely.affinity import rotate, translate
except ImportError:
    Polygon = None


class GearboxTests(unittest.TestCase):
    def test_shaft_speeds(self):
        self.assertEqual(drive.REDUCTION, 20.25)
        self.assertAlmostEqual(drive.ROLLOUT, 0.168)
        for rpm in [0, 361.607142857, 15000, 22200, 25200]:
            point = drive.operating_point(rpm)
            self.assertAlmostEqual(point["countershaft_rpm"] * 81, rpm * 16)
            self.assertAlmostEqual(
                point["sprocket_rpm"] * 72, point["countershaft_rpm"] * 18
            )
            self.assertAlmostEqual(
                point["belt_m_s"] * 60, point["sprocket_rpm"] * 0.168
            )
        self.assertAlmostEqual(
            drive.report()["target_without_slip"]["motor_rpm"], 14464.285714, places=5
        )
        self.assertAlmostEqual(drive.speeds(22200, 16)["ground_km_h"], 13.986)
        self.assertAlmostEqual(drive.speeds(15000, slip=0.1)["ground_km_h"], 6.72)

    def test_geometry(self):
        for stage in [drive.FAST, drive.FINAL]:
            self.assertAlmostEqual(
                stage.radius(stage.wheel) + stage.radius(stage.pinion), 31.5
            )
            for x in (-3.4, -1, 0, 1, 3.4):
                self.assertAlmostEqual(
                    sum(stage.twist(z, x) * z for z in (stage.pinion, stage.wheel)), 0
                )
        self.assertAlmostEqual(
            drive.FAST.describe()["total_per_band"], 2.09807, places=5
        )
        self.assertEqual(drive.FINAL.describe()["overlap_per_band"], 0)

    def test_timed_run(self):
        command = [sys.executable, drive.__file__, "--rpm", "15000"]
        self.assertNotIn("ground_km_h", json.loads(subprocess.check_output(command)))
        run = json.loads(subprocess.check_output(command + ["--run", "10", "5"]))
        self.assertAlmostEqual(run["ground_km_h"], 7.2)
        self.assertAlmostEqual(run["slip_fraction"], 1 / 28)
        for args in (
            ["--rpm", "0", "--run", "10", "5"],
            ["--rpm", "2", "--run", "1", "0"],
        ):
            self.assertNotEqual(
                subprocess.run(command[:2] + args, capture_output=True).returncode, 0
            )

    @unittest.skipIf(
        Polygon is None, "Install Shapely for the independent profile sweep"
    )
    def test_backlash_and_axial_error(self):
        for stage in (drive.FAST, drive.FINAL):
            self.assertTrue(sweep(stage, 0, 360))
        for offset in (-0.05, 0.05):
            self.assertTrue(sweep(drive.FAST, offset, 120))
        for offset in (-0.15, 0.15):
            self.assertFalse(
                sweep(drive.FAST, offset, 120),
                "Expected interference in fault injection",
            )


def sweep(stage, offset, steps):
    small, large = stage.pinion, stage.wheel
    p = Polygon(stage.profile(small))
    g = Polygon(stage.profile(large))
    assert p.is_valid and g.is_valid
    # A single transverse section is sufficient for the ideal conjugate
    # curves. A relative axial offset shifts one flank towards interference.
    phase = pi + pi / large
    gaps = []
    for i in range(steps + 1):
        angle = 2 * pi * i / (steps * small)
        a = rotate(
            p,
            angle + offset * tan(stage.beta) / stage.radius(small),
            origin=(0, 0),
            use_radians=True,
        )
        b = translate(
            rotate(g, phase - angle / stage.ratio, origin=(0, 0), use_radians=True),
            drive.CENTER,
            0,
        )
        if a.intersects(b):
            print(
                f"{small}/{large}  {offset:+.3f} mm relative axial offset  INTERFERENCE at phase {i}/{steps}"
            )
            return False
        gaps.append(a.distance(b))
    print(
        f"{small}/{large}  {offset:+.3f} mm relative axial offset  {len(gaps)} phases  closest transverse profile gaps {min(gaps):.5f} to {max(gaps):.5f} mm"
    )
    return True


if __name__ == "__main__":
    unittest.main()
