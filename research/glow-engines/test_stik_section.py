"""FWU-36 controls for the cambered APC Sport 12x6 installation trial."""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cycle_oracle  # noqa: E402
import stik_section  # noqa: E402

DATA = Path(__file__).resolve().parents[2] / "app/data"


class SectionTrialTests(unittest.TestCase):
    def test_torque_at_propeller_limit(self):
        # Near the speed reached in the throttle card, does a fully admitted engine
        # accelerate a shaft already at the propeller rating? At higher speed it still can.
        stock = json.loads((DATA / "glow/stik_61fx_2t.json").read_bytes())
        profile = json.loads((DATA / "glow/os_max_61fx_candidate.json").read_bytes())
        trial, _ = stik_section.trial()
        limit = stock["propeller"]["max_rpm"]["value"]
        self.assertEqual(trial["propeller"]["max_rpm"]["value"], limit)
        drive = cycle_oracle.family_inputs(profile, limit, admission=1.0,
                                           mixture=profile["operation"]["nominal_mixture"]["value"],
                                           rho=1.225)["candidate_mean_shaft_torque_nm"]

        def net_torque(install, speed):
            prop = {k: q["value"] for k, q in install["propeller"].items()}
            return drive - cycle_oracle.propeller_load(limit, speed, 1.225, prop)["torque_nm"]

        self.assertGreater(net_torque(stock, 37.0), 0)
        self.assertLess(net_torque(trial, 37.0), 0)
        self.assertGreater(net_torque(trial, 50.0), 0)

    def test_only_section_and_linkage_change(self):
        stock = json.loads((DATA / "glow/stik_61fx_2t.json").read_bytes())
        plane = json.loads((DATA / "aircraft/stik_glow_61fx_2t.json").read_bytes())
        extra = json.loads((DATA / "glow/extra_61fx_2t.json").read_bytes())
        for fixed in (False, True):
            with self.subTest(fixed=fixed):
                install, trial = stik_section.trial(fixed)
                self.assertEqual(install["propeller"], extra["propeller"])
                self.assertLess(install["propeller"]["zero_lift_angle_rad"]["value"], 0)
                key = "throttle_travel_exponent"
                self.assertEqual(install["settings"][key]["value"] == stock["settings"][key]["value"], fixed)
                install["settings"][key] = stock["settings"][key]
                install["propeller"] = stock["propeller"]
                self.assertEqual(install, stock)

                engine = trial["propulsion"]["engine"]
                suffix = "_fixed" if fixed else ""
                self.assertEqual(engine["glow_installation"], f"res://data/glow/stik_61fx_2t_cambered{suffix}.json")
                engine["glow_installation"] = plane["propulsion"]["engine"]["glow_installation"]
                for key in ("normal_force", "pfactor_moment"):
                    prop = trial["propulsion"]["propeller"]
                    original = plane["propulsion"]["propeller"][key]
                    self.assertNotEqual(prop[key]["value"], original["value"])
                    prop[key] = original
                self.assertEqual(trial, plane)


if __name__ == "__main__":
    unittest.main()
