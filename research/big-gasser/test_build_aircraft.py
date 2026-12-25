"""FWU-35. Qualify the Gasser wing independently of the EP donor."""
import json
import unittest

import build_aircraft as gasser


class WingLineage(unittest.TestCase):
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
