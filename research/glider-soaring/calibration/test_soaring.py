"""Independent SG-03 checks on the generated airframes and propeller map."""

import json
import math
import unittest
from pathlib import Path

import compare

ROOT = Path(__file__).resolve().parents[3]
DATA = ROOT / "app/data/aircraft/glider"
MINUET = json.loads((DATA / "minuet_e.json").read_text())
MODEL = json.loads((ROOT / "assets/aircraft/minuet-e/dimensions.json").read_text())


class Soaring(unittest.TestCase):
    def test_projected_areas(self):
        for part, surface in (
            ("wing", None),
            ("tail", "horizontal"),
            ("fin", "vertical"),
        ):
            rows = MODEL[part]
            # Polygon shoelace, reflecting the two flying surfaces across the centre.
            outline = [(r[0], r[1]) for r in rows] + [
                (r[0], r[2]) for r in reversed(rows)
            ]
            if surface:
                expected = MINUET["aero"]["surfaces"][surface]["area"]["value"]
            else:
                expected = MINUET["reference"]["wing_area"]["value"]
            if part != "fin":
                # Walk the full leading edge, then the trailing edge in reverse.
                leading = [(-r[0], r[1]) for r in reversed(rows)] + [
                    (r[0], r[1]) for r in rows
                ]
                trailing = [(r[0], r[2]) for r in reversed(rows)] + [
                    (-r[0], r[2]) for r in rows
                ]
                outline = leading + trailing
            twice_area = sum(
                x * outline[i - 1][1] - y * outline[i - 1][0]
                for i, (x, y) in enumerate(outline)
            )
            self.assertAlmostEqual(expected, abs(twice_area) * 0.5e-6)

    def test_balance_and_drive(self):
        mass, cg, inertia, _ = compare.integrate(MINUET["inventory"])
        self.assertAlmostEqual(mass, 5.5)
        for a, b in zip(cg, MINUET["balance"]["plan_cg"]["value"], strict=True):
            self.assertAlmostEqual(a, b)
        self.assertTrue(all(x > 0 for x in inertia[:3]))
        prop = MINUET["propulsion"]["propeller"]
        origin = MODEL["wing"][0][1]
        offset = prop["thrust_line_offset"]["value"]
        self.assertAlmostEqual(offset[0] + cg[0], (MODEL["pin_aft"] - origin) * 1e-3)
        self.assertAlmostEqual(offset[2] + cg[2], 0)
        self.assertAlmostEqual(
            prop["diameter"]["value"], MODEL["propeller_radius"] * 0.002
        )

    def test_actuator_disk_bound(self):
        # Ideal axial disk. CT = pi/2 * vi * (J + vi), vi in units of nD.
        prop = MINUET["propulsion"]["propeller"]
        rows = zip(prop["ct_table"]["value"], prop["cp_table"]["value"], strict=True)
        for (j, ct), (advance, cp) in rows:
            self.assertEqual(j, advance)
            self.assertGreater(cp, 0)
            if ct > 0:
                vi = (math.sqrt(j * j + 8 * ct / math.pi) - j) / 2
                self.assertGreaterEqual(cp, ct * (j + vi))

    def test_zero_motor_inventory(self):
        trainer = json.loads((DATA / "glider_trainer.json").read_text())
        self.assertEqual(trainer["propulsion"], {"kind": "absent"})
        receiver = trainer["receiver_supply"]["inventory_id"]
        self.assertTrue(
            any(
                p["id"] == receiver and p["mass"]["value"] > 0
                for p in trainer["inventory"]
            )
        )
