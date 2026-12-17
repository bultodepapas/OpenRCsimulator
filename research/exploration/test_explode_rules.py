"""XPL-09b: explode_rules.py on small synthetic airframes.

    python3 research/exploration/test_explode_rules.py
"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import explode_rules as R  # noqa: E402


def part(id, section, system, centre, extent, group=""):
    return {"id": id, "section": section, "system": system, "group": group, "centre": centre, "extent": extent}


FUSELAGE = [
    part("side_left", "core", "structure", (-0.07, 0.0, -0.07), (0.01, 0.7, 0.15)),
    part("side_right", "core", "structure", (0.07, 0.0, -0.07), (0.01, 0.7, 0.15)),
    part("bottom", "core", "structure", (0.0, 0.0, -0.145), (0.14, 0.7, 0.007)),
    part("former", "core", "structure", (0.0, 0.1, -0.07), (0.13, 0.006, 0.14)),
    part("longeron", "core", "structure", (0.05, 0.0, -0.02), (0.04, 1.1, 0.04)),
    part("tank", "core", "fuel", (0.0, 0.15, -0.08), (0.07, 0.18, 0.08)),
    part("hatch", "core", "structure", (0.0, 0.15, 0.0), (0.14, 0.3, 0.005)),
]
WING = [
    part("rib", "wing_left", "structure", (-0.5, -0.15, 0.0), (0.004, 0.29, 0.06)),
    part("le_strip", "core", "structure", (-0.47, 0.0, 0.0), (0.92, 0.013, 0.03)),  # left in the fuselage by the Low tier
    part("servo", "wing_left", "controls", (-0.6, -0.2, 0.0), (0.04, 0.02, 0.035)),
    part("servo_screw", "wing_left", "controls", (-0.6, -0.209, 0.0), (0.003, 0.003, 0.012)),
    part("servo_cover", "wing_left", "controls", (-0.6, -0.2, 0.019), (0.02, 0.025, 0.002)),
    part("loose_nut", "wing_left", "controls", (-0.3, -0.45, 0.0), (0.005, 0.005, 0.003)),
    part("film", "wing_left", "covering", (-0.5, -0.15, 0.031), (0.92, 0.29, 0.002)),
    part("gear_leg", "gear", "gear", (-0.3, -0.1, -0.06), (0.05, 0.05, 0.12)),  # a low wing's wing-mounted leg
    part("wing_panel", "core", "structure", (-0.3, -0.1, 0.0), (0.4, 0.3, 0.003)),  # touches the leg
    part("stab", "horizontal_tail", "structure", (-0.2, -1.0, 0.0), (0.4, 0.2, 0.01)),
    part("elevator_hinge", "core", "controls", (-0.2, -1.1, 0.0), (0.02, 0.003, 0.02)),
]


class ExplodeRules(unittest.TestCase):
    def setUp(self):
        self.result = R.layout(FUSELAGE + WING)

    def offset(self, id):
        return self.result[id][1]

    def test_outboard_fuselage_part_joins_its_wing(self):
        self.assertEqual(self.result["le_strip"][0], "wing_left")
        self.assertEqual(self.result["tank"][0], "core")

    def test_outboard_part_never_joins_the_gear(self):
        self.assertEqual(self.result["wing_panel"][0], "wing_left")
        self.assertEqual(self.result["elevator_hinge"][0], "horizontal_tail")

    def test_fuselage_opens_as_a_shell(self):
        self.assertLess(self.offset("side_left")[0], -0.2)
        self.assertGreater(self.offset("side_right")[0], 0.2)
        self.assertLess(self.offset("bottom")[2], -0.2)
        self.assertEqual(self.offset("former"), (0.0, 0.0, 0.0))
        lx, _, lz = self.offset("longeron")
        self.assertGreater(lx, 0.1)
        self.assertGreater(lz, 0.1)
        self.assertGreater(self.offset("hatch")[2], 0.2)

    def test_equipment_lifts_out(self):
        self.assertGreater(self.offset("tank")[2], 0.3)

    def test_small_parts_stay_with_what_they_touch(self):
        servo = self.offset("servo")
        for small in ("servo_screw", "servo_cover"):
            delta = [a - b for a, b in zip(self.offset(small), servo)]
            self.assertLess(max(abs(d) for d in delta), 0.02, small)

    def test_unattached_small_part_keeps_its_own_offset(self):
        roots = R.clusters(FUSELAGE + WING, {p["id"]: R.section_of(p, FUSELAGE + WING) for p in FUSELAGE + WING})
        self.assertEqual(roots["loose_nut"], "loose_nut")
        self.assertEqual(roots["servo_screw"], "servo")

    def test_films_never_host(self):
        roots = R.clusters(FUSELAGE + WING, {p["id"]: R.section_of(p, FUSELAGE + WING) for p in FUSELAGE + WING})
        self.assertNotIn("film", set(roots.values()) - {"film"})

    def test_measured_offsets_are_kept_and_never_clustered(self):
        measured = {"servo_screw": (0.0, 1.0, 0.0)}
        result = R.layout(FUSELAGE + WING, measured=measured)
        self.assertEqual(result["servo_screw"][1], (0.0, 1.0, 0.0))

    def test_given_offsets_still_host(self):
        given = {"servo": (-1.0, 0.0, 0.5)}
        result = R.layout(FUSELAGE + WING, given=given)
        self.assertEqual(result["servo"][1], (-1.0, 0.0, 0.5))
        self.assertLess(abs(result["servo_screw"][1][0] + 1.0), 0.02)


if __name__ == "__main__":
    unittest.main()
