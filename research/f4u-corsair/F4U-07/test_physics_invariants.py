"""Independent reference-inventory force/moment checks on generated F4U data."""

import contextlib
import io
import json
import math
from pathlib import Path
import runpy
import sys
import unittest

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "research/aero"))
from antisymmetric_loading import antisymmetric_factor  # noqa: E402
from roll_damping import refer_to_wing, roll_damping_factor, strip_roll_damping_ratio, surface_roll_damping  # noqa: E402
SCRIPT = Path(__file__).with_name("derive_physics.py")
AIRCRAFT = ROOT / "app/data/aircraft/f4u_corsair_250.json"


class PhysicsInvariants(unittest.TestCase):
    def test_reference_inventory_rate_wrench(self):
        previous = sys.argv
        try:
            sys.argv = [str(SCRIPT), "--check"]
            with contextlib.redirect_stdout(io.StringIO()):
                g = runpy.run_path(str(SCRIPT))
        finally:
            sys.argv = previous
        data = json.loads(AIRCRAFT.read_text(encoding="utf-8"))
        a = {key: entry["value"] for key, entry in data["aero"]["coefficients"].items()}
        b, c = g["b"], g["c_ref"]
        xg, zg = g["cg"][0], g["cg"][2]
        xa, za = g["x_arp"], g["arp_z"]
        lv, zv = g["xv_ac"] - xg, g["fin_cz"] - zg
        cyb = -g["slope_v"] * g["Sv"] / g["S"]
        dx, dz = xg - xa, zg - za  # body FRD vector from reference CG to ARP

        self.assertAlmostEqual(a["CYp"], 2 * cyb * zv / b, delta=5.1e-7)
        self.assertAlmostEqual(a["CYr"], -2 * cyb * lv / b, delta=5.1e-7)
        tail_arm = g["xh_ac"] - xg
        wing_lift = (0.5 + 2 * (xg - g["x_ac_w"]) / g["mac"]) * g["CLa_w"] * g["mac"] / c
        self.assertAlmostEqual(a["CLq"], 2 * g["tail_q"] * tail_arm / c + wing_lift, delta=5.1e-7)

        # qbar*S=1; rate hats=1. Apply r_ARP/CG x F in dimensional units.
        integral = g["integral"]
        # FWU-38 step 1: wing = strip integral x f3D (measured chords), stabilizer lattice on its measured chords, strip drag.
        planform = list(zip(g["ys"], g["cs"]))
        wing = (-4 * g["CLa_w"] / (g["S"] * b * b) * integral(lambda y: g["chord"](y) * y * y)
                * roll_damping_factor(b, None, None, kappa=g["kappa"], chords=planform))
        stab = refer_to_wing(surface_roll_damping(g["CLa_h"], g["bh"], None, None, kappa=0.9,
                                                  chords=[(r["station"], r["chord"]) for r in g["SS"]]),
                             surface_area=g["Sh"], surface_span=g["bh"], wing_area=g["S"], wing_span=b,
                             dynamic_pressure_ratio=g["eta_h"])
        drag = (g["CD0"] + g["k_ind"] * (g["CL_ref"] - round(g["CL0_w"] * 0.5, 6)) ** 2) * strip_roll_damping_ratio(chords=planform)
        roll_other = wing + stab + drag
        # FWU-48: that is wing theory, in stability axes. Turn the body rate into them and the moments back, one vector at a time.
        angle = (g["CL_ref"] - g["CL0"]) / g["CLa"]
        cos, sin = math.cos(angle), math.sin(angle)

        def wing_moments(p, r):
            ps, rs = p * cos + r * sin, r * cos - p * sin
            roll = roll_other * ps + g["CL_ref"] / 4 * rs
            yaw = g["yaw_factors"].cnp_per_cl * g["CL_ref"] * ps - 0.25 * 0.03 * rs
            return roll * cos - yaw * sin, roll * sin + yaw * cos

        roll_p, yaw_p = wing_moments(1.0, 0.0)
        roll_r, yaw_r = wing_moments(0.0, 1.0)
        self.assertAlmostEqual((a["Clp"] * b - dz * a["CYp"]) / b,
                               roll_p + zv / b * a["CYp"], delta=1e-6)
        self.assertAlmostEqual((a["Clr"] * b - dz * a["CYr"]) / b,
                               roll_r + zv / b * a["CYr"], delta=1e-6)
        self.assertAlmostEqual((a["Cnp"] * b + dx * a["CYp"]) / b,
                               yaw_p - lv / b * a["CYp"], delta=1e-6)
        self.assertAlmostEqual((a["Cnr"] * b + dx * a["CYr"]) / b,
                               yaw_r - 0.02 - lv / b * a["CYr"], delta=1e-6)
        self.assertAlmostEqual((a["Cmq"] * c + dx * a["CLq"]) / c,
                               -2 * g["tail_q"] * (tail_arm / c) ** 2 * 1.1, delta=1e-6)

        # F4U-22: aileron power and gull dihedral carry the lattice's antisymmetric factor for their own incidence shape,
        # so they stay consistent with Clp.
        aileron = antisymmetric_factor(b, planform, lambda y: float(g["y1a"] <= y <= g["y2a"]), kappa=g["kappa"])
        strip = -g["CLa_w"] * g["tau_a"] * integral(lambda y: g["chord"](y) * y, g["y1a"], g["y2a"]) / (g["S"] * b)
        yaw = -g["yaw_factors"].adverse_yaw * g["CL_ref"] * aileron * strip
        self.assertAlmostEqual(a["Clda_right"], aileron * strip * cos - yaw * sin, delta=1e-6)
        self.assertAlmostEqual(a["Cnda_right"], aileron * strip * sin + yaw * cos, delta=1e-6)
        gull = antisymmetric_factor(b, planform, lambda y: math.sin(g["dihedral"](y)), kappa=g["kappa"])
        gull_strip = -2 * g["CLa_w"] / (g["S"] * b) * integral(lambda y: g["chord"](y) * math.sin(g["dihedral"](y)) * y)
        self.assertAlmostEqual(g["Clb_dihedral"], gull * gull_strip, delta=1e-6)
        self.assertTrue(0.6 < aileron < 0.75 and 0.6 < gull < 0.75)


if __name__ == "__main__":
    unittest.main()
