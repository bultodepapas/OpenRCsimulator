"""MGS-17: linkage_followers.py on a synthetic rod whose ends move.

    python3 research/exploration/test_linkage_followers.py
"""

import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import linkage_followers as L  # noqa: E402

ROD, SERVO, HORN = "v40_varilla_continua_timon", "v34_keeper_servo_timon", "v34_clevis_cuerpo_timon"


def pack(horn_moves):
    return {"parts": [{"id": ROD, "seat": [0.0, 0.0, 0.5]}, {"id": SERVO, "seat": [0.0, 0.0, 0.0]},
                      {"id": HORN, "seat": [0.0, 0.0, 1.0]}],
            "mechanisms": [{"id": "rudder", "values": [-1, 0, 1],
                            "parts": {SERVO: [[0.01, 0, 0, 0, 0, 0, 1], [0, 0, 0, 0, 0, 0, 1], [-0.01, 0, 0, 0, 0, 0, 1]],
                                      HORN: [[d, 0, 0, 0, 0, 0, 1] for d in horn_moves]}}]}


class Followers(unittest.TestCase):
    def test_swept_axis_stays_fixed_on_both_wings(self):
        turn = math.radians(20)
        for variant, angle in (("forward", -5), ("aft", 7.5)):
            for side in (-1, 1):
                z = (0.90 - 0.0721) * math.tan(math.radians(angle))
                # A seat exactly on the final hinge. The original track rotated
                # it about a straight line at z = 0, pulling the tip away.
                sample = [0, -z * math.sin(turn), z * (math.cos(turn) - 1),
                          math.sin(turn / 2), 0, 0, math.cos(turn / 2)]
                track = [sample]
                L.align_swept_controls({
                    "id": f"mega-stick-{variant}-sweep",
                    "parts": [{"id": "tip", "seat": [side * 0.90, 0, z]}],
                    "mechanisms": [{"id": "ailerons", "source": "test", "parts": {"tip": track}}],
                })
                self.assertEqual(track[0][:3], [0, 0, 0])
                axis = [side, 0, math.tan(math.radians(angle))]
                self.assertLess(math.dist(axis, L.rotate(track[0][3:], axis)), 1e-6)

    def test_rod_ends_stay_on_their_anchors(self):
        p = pack([0.03, 0.0, -0.03])
        self.assertEqual(L.follow(p), [ROD])
        track = p["mechanisms"][0]["parts"][ROD]
        for k, (servo, horn) in enumerate(zip(p["mechanisms"][0]["parts"][SERVO], p["mechanisms"][0]["parts"][HORN])):
            centre = [0.0 + track[k][0], track[k][1], 0.5 + track[k][2]]
            q = track[k][3:]
            servo_end = L._add(centre, L.rotate(q, [0, 0, -0.5]))
            horn_end = L._add(centre, L.rotate(q, [0, 0, 0.5]))
            self.assertLess(math.dist(servo_end, [servo[0], 0, 0]), 1e-6)
            self.assertLess(math.dist(horn_end, [horn[0], 0, 1.0]), 2e-3)  # rigid rod: the horn end may differ by
            # the change in end distance

    def test_rest_sample_is_identity(self):
        p = pack([0.03, 0.0, -0.03])
        L.follow(p)
        self.assertEqual(p["mechanisms"][0]["parts"][ROD][1], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0])

    def test_missing_parts_are_skipped(self):
        p = pack([0.0, 0.0, 0.0])
        p["parts"] = p["parts"][1:]
        self.assertEqual(L.follow(p), [])


if __name__ == "__main__":
    unittest.main()
