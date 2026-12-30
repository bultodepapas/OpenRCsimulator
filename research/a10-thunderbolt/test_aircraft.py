"""Independent geometric and mass checks of the stock A-10 installation."""

import json
import math
import re
import unittest
from pathlib import Path

import build_aircraft

ROOT = Path(__file__).resolve().parents[2]


def load(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


def mass_and_cg(parts):
    mass = sum(part["mass"]["value"] for part in parts)
    return mass, [sum(part["mass"]["value"] * part["position"]["value"][axis] for part in parts) / mass
                  for axis in range(3)]


class InstallationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = load("app/data/aircraft/a10_thunderbolt.json")
        cls.geometry = load("assets/aircraft/a10-thunderbolt/geometry.json")
        cls.mass, cls.cg = mass_and_cg(cls.data["inventory"])

    def test_manual_balance_and_reference_load(self):
        inventory = {item["id"]: item for item in self.data["inventory"]}
        tank, = self.data["fuel_system"]["tanks"]
        fuel = inventory.pop(tank["liquid_inventory_id"])
        dry_mass, dry_cg = mass_and_cg(inventory.values())
        self.assertAlmostEqual(dry_mass, 21.5)
        self.assertAlmostEqual(dry_cg[0], .1525)
        self.assertAlmostEqual(dry_cg[1], 0.)
        self.assertEqual(self.data["balance"]["fuel_state"], "empty_tanks")
        for actual, plan in zip(dry_cg, self.data["balance"]["plan_cg"]["value"]):
            self.assertAlmostEqual(actual, plan)
        self.assertEqual(tank["capacity"]["value"], 8.)
        self.assertAlmostEqual(fuel["mass"]["value"], 4 * .810175)
        self.assertGreater(self.cg[0], .150)
        self.assertLess(self.cg[0], dry_cg[0])

    def test_two_equal_engines_and_installed_moment(self):
        prop = self.data["propulsion"]
        single = load("app/data/aircraft/sebart_avanti_s_a200.json")["propulsion"]["engine"]
        pair = prop["engine"]
        for key in ("static_thrust", "mass_flow", "fuel_flow"):
            rows = pair[key]["value"]
            self.assertEqual(len(rows), len(single[key]["value"]))
            for (n, output), (rpm, value) in zip(rows, single[key]["value"]):
                self.assertEqual(n, rpm)
                self.assertAlmostEqual(output, 2 * value)
        self.assertEqual(pair["throttle_map"]["value"], single["throttle_map"]["value"])
        self.assertAlmostEqual(pair["rotor_inertia"]["value"], 2 * single["rotor_inertia"]["value"])
        parts = {i["id"]: i for i in self.data["inventory"]}
        left, right = (parts["turbine_" + side]["position"]["value"] for side in ("left", "right"))
        self.assertLess(left[1], -.2)
        self.assertEqual(left, [right[0], -right[1], right[2]])
        down, yaw = map(math.radians, prop["thrust_angles"]["value"])
        self.assertAlmostEqual(math.degrees(down), 5.)
        self.assertAlmostEqual(yaw, 0.)
        x, y, z = prop["thrust_line_offset"]["value"]
        self.assertAlmostEqual(y, 0.)
        thrust = pair["installed_factor"]["value"] * pair["static_thrust"]["value"][-1][1]
        # Forward thrust at positive structural height produces a negative FRD pitch moment.
        self.assertAlmostEqual(thrust, 184.)
        pitch_moment = thrust * (x * math.sin(down) - z * math.cos(down))
        self.assertLess(pitch_moment, 0.)
        self.assertGreater(pitch_moment, -thrust * z)
        for exhaust in self.geometry["exhausts"]:
            self.assertAlmostEqual(abs(exhaust["position"][0]), right[1])
            self.assertAlmostEqual(exhaust["position"][1], self.cg[2] + z)
            self.assertAlmostEqual(exhaust["position"][2], self.cg[0] + x)
            self.assertAlmostEqual(exhaust["direction"][1], math.sin(down), places=5)
            self.assertAlmostEqual(exhaust["direction"][2], math.cos(down), places=5)

    def test_offset_muzzle_matches_the_terminal_probe(self):
        right, up, aft = self.geometry["landmarks"]["nose_tip"]["model_m"]
        index = self.data["crash_hull_ids"].index("probe_nose")
        self.assertEqual(self.data["crash_hull_components"][index], "nose")
        for actual, visual in zip(self.data["crash_hull"]["value"][index], (aft, right, up)):
            self.assertAlmostEqual(actual, visual)

    def test_control_travel_and_flap_schedule(self):
        # Root arm lengths from the R3 drawing. The actual pitch, roll and yaw
        # commands are angular, while the kit setup is in millimetres at the root.
        throws = self.data["controls"]["max_throw"]
        for name, arm, travel_mm in (("aileron", 69.351, 37.5), ("elevator", 42., 42.5), ("rudder", 42.255, 35.)):
            degrees = throws[name]["value"]
            self.assertAlmostEqual(arm * 2552 / 1078 * math.sin(math.radians(degrees)), travel_mm)
            for side in ("left", "right"):
                hinge = self.geometry["articulations"][f"{name}_{side}_hinge"]
                self.assertLessEqual(degrees, min(-hinge["range_deg"][0], hinge["range_deg"][1]))
        flaps = self.data["flaps"]
        self.assertEqual(flaps["takeoff_angle_deg"]["value"], .5 * flaps["max_angle_deg"]["value"])
        self.assertAlmostEqual(flaps["max_speed_mps"]["value"], 90 * .44704)

    def test_dihedral_effect_follows_the_drawn_wing(self):
        # The generator repeats two numbers of the Blender source, which cannot be imported without Blender.
        source = (ROOT / "assets/aircraft/a10-thunderbolt/surfaces.py").read_text(encoding="utf-8")
        rise = float(re.search(r"dihedral = ([\d.]+)", source)[1])
        flat = float(re.search(r"r = max\(0, t - (\d+)\)", source)[1])
        self.assertEqual(build_aircraft.PANEL_RISE, rise)
        self.assertAlmostEqual(build_aircraft.PANEL_BREAK, flat * 2.552 / 1078)
        half = 1.392
        # Untapered strip theory over the outer panels, for the wing's own lift slope of 4.32 per radian.
        strip = -4.32 * math.atan(rise) * (1 - (build_aircraft.PANEL_BREAK / half)**2) / 4
        dihedral = self.data["aero"]["surfaces"]["wing_body_cl_beta"]["value"]
        # Taper and the antisymmetric downwash remove about a third, the low wing a little more.
        self.assertLess(dihedral, .5 * strip)
        self.assertGreater(dihedral, .7 * strip)

    def test_stowed_main_tires_are_the_lowest_hull_points(self):
        hull = dict(zip(self.data["crash_hull_ids"], self.data["crash_hull"]["value"]))
        for contact in self.data["landing_gear"]["contacts"]:
            stowed = contact["retraction_path"]["value"][:3]
            if contact["name"] == "nose":
                self.assertGreater(stowed[2], min(point[2] for point in hull.values()))
            else:
                self.assertEqual(hull["probe_tire_" + contact["name"]], stowed)
                self.assertEqual(stowed[2], min(point[2] for point in hull.values()))

    def test_retraction_and_static_support(self):
        contacts = self.data["landing_gear"]["contacts"]
        wheels = self.geometry["gear_rig"]["wheels"]
        self.assertEqual({c["name"] for c in contacts}, {"left", "right", "nose"})
        for contact in contacts:
            samples = wheels[contact["name"]]["contact_model"]
            path = contact["retraction_path"]["value"]
            self.assertEqual(len(path), 3 * len(samples))
            for index, (right, up, aft) in enumerate(samples):
                for a, b in zip(path[3*index:3*index+3], (aft, right, up)):
                    self.assertAlmostEqual(a, b)
            self.assertEqual(contact["position"]["value"], path[-3:])
        total = sum(c["stiffness"]["value"] for c in contacts)
        for axis in (0, 1):
            center = sum(c["stiffness"]["value"] * c["position"]["value"][axis] for c in contacts) / total
            self.assertAlmostEqual(center, self.cg[axis])
        self.assertAlmostEqual(self.mass * 9.80665 / total, .021, places=4)


if __name__ == "__main__":
    unittest.main()
