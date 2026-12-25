import json
import unittest
from pathlib import Path

import post_stall_wings as wings

AIRCRAFT = Path(__file__).resolve().parents[2] / "app/data/aircraft"


def coefficient(name: str, key: str) -> float:
    return json.loads((AIRCRAFT / f"{name}.json").read_text())["aero"]["coefficients"][key]["value"]


class PostStallWings(unittest.TestCase):
    def test_the_two_tunnels_agree(self):
        for angle in (30, 45, 60, 75, 90):
            plate = wings.resultant(wings.FLAT_PLATE[angle])
            self.assertAlmostEqual(wings.resultant(wings.CLARK_Y[angle]) / plate, 1.0, delta=0.06)
            self.assertAlmostEqual(wings.resultant(wings.DELFT[angle]) / plate, 1.0, delta=0.08)

    def test_the_separated_force_acts_across_the_chord(self):
        import math
        for angle in (30, 45, 60, 75, 90):
            cd, cl = wings.DELFT[angle]
            self.assertAlmostEqual(math.degrees(math.atan2(cd, cl)), angle, delta=6.0)

    def test_the_biplane_lift_slope_matches_the_mega_stick(self):
        ours = coefficient("mega_stick_biplane", "CLa") / coefficient("mega_stick", "CLa")
        measured = wings.lift_slope(wings.BIPLANE_STAGGERED) / wings.lift_slope(wings.CLARK_Y)
        self.assertAlmostEqual(ours, measured, delta=0.02)


if __name__ == "__main__":
    unittest.main()
