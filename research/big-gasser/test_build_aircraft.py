"""Big Gasser wing mass properties and aerodynamic lineage."""
import json
import unittest

import build_aircraft as gasser


class WingLineage(unittest.TestCase):
    def test_equivalent_boxes_match_tapered_panels_and_joiner(self):
        stock, _ = gasser.build()
        parts = {item["id"]: item for item in stock["inventory"]}
        ref = stock["reference"]
        half_span = ref["wing_span"]["value"] / 2
        start = stock["propulsion"]["propeller"]["slipstream"]["wing_stations"]["value"][0]
        root, tip = (ref[key]["value"] for key in ("root_chord", "tip_chord"))
        # Independent midpoint integration of the exposed panel and the half tube.
        n = 4096
        fractions = [(i + .5) / n for i in range(n)]
        stations = [start + (half_span - start) * t for t in fractions]
        chords = [root + (tip - root) * y / half_span for y in stations]
        tube_mass = .394 * 1.180 / 1.220 / 2
        panel_scale = (1.210 - tube_mass) / sum(chords)
        strips = [(y, c * panel_scale) for y, c in zip(stations, chords)]
        strips.extend((.590 * t, tube_mass / n) for t in fractions)
        first = sum(m * y for y, m in strips)
        second = sum(m * y**2 for y, m in strips)
        for side, sign in (("left", -1), ("right", 1)):
            wing = parts["wing_" + side]
            mass = wing["mass"]["value"]
            center = wing["position"]["value"][1]
            width = wing["size"]["value"][1]
            self.assertEqual(mass, 1.210)
            self.assertAlmostEqual(mass * center, sign * first)
            self.assertAlmostEqual(mass * (center**2 + width**2 / 12), second)

    def test_donor_polar_does_not_change_gasser(self):
        aircraft = gasser.DATA / "aircraft"
        donor = json.loads((aircraft / "extra_300_electric.json").read_bytes())
        extra = json.loads((aircraft / "gp_extra_300s_60.json").read_bytes())
        stock, _ = gasser.build()
        donor["aero"]["wing_polar"] = extra["aero"]["wing_polar"]
        key = "wing_separated_force_offset"
        donor["aero"]["surfaces"] = {key: extra["aero"]["surfaces"][key], **donor["aero"]["surfaces"]}
        mass = sum(item["mass"]["value"] for item in stock["inventory"])
        _, aero = gasser.geometry(donor, mass, stock["balance"]["plan_cg"]["value"])
        self.assertIn("NACA Report 317", aero["wing_polar"]["positive"]["source"])
        self.assertEqual(aero["surfaces"][key]["value"], 0.125)
        self.assertEqual(json.dumps(aero), json.dumps(stock["aero"]))


if __name__ == "__main__":
    unittest.main()
