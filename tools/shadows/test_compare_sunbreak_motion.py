"""S09 range controls. Run with python3 -m unittest tools.shadows.test_compare_sunbreak_motion."""
import math
import unittest

from PIL import Image

from tools.shadows.compare_sunbreak_motion import RANGES, center_counts, geometry, validate_ranges


def trial():
    run = {"sky": {"seed": 1254}, "msaa": 2, "graphics": {"active": "high", "renderer": "forward_plus"},
           "frames": {}}
    for route, ticks in RANGES.items():
        mode, distance, side = route.split("_")
        length = float(distance)
        north = math.cos(math.radians(8)) * length / math.sqrt(2)
        sign = -1 if side == "left" else 1
        run[route] = {"backend": {"backend": "native"}, "ticks": 3120, "first_contact": -1,
                      "trace_sha256": "a" * 64}
        zoomed = mode == "auto" and length > 50
        for tick in ticks:
            run["frames"][f"{route}_{tick}"] = {
                "camera": {"position": [0, 1.7, 0]}, "auto_zoom": mode == "auto", "magnifier": False,
                "fov": 25 if zoomed else 50, "tip_px": 21 if zoomed else 12, "analytic_at_vertex": 0.86,
                "state": [north, -north, -1.7 - length * math.sin(math.radians(8))], "gear": [-1],
                "heading_deg": 90, "pitch_deg": 7, "bank_deg": sign * 14, "right_drop_m": sign * 0.36}
    return run


class RangeTest(unittest.TestCase):
    def test_eye_to_cg_uses_ned_and_includes_height(self):
        view = geometry({"state": [7, -6, -7], "camera": {"position": [-3, 3, -7]},
                         "model": {"position": [0, 0, 0]}, "fov": 50, "tip_px": 20})
        self.assertAlmostEqual(view["range"], 5)
        self.assertAlmostEqual(view["bearing"], -90)
        self.assertAlmostEqual(view["elevation"], math.degrees(math.atan2(4, 3)))

    def test_rejects_changed_flight_and_unusable_bank_pairs(self):
        validate_ranges(trial())
        for field, value in (("auto_zoom", False), ("fov", 50), ("right_drop_m", -0.35),
                             ("state", [0, 0, -4]), ("bank_deg", 5), ("analytic_at_vertex", 1)):
            with self.subTest(field=field), self.assertRaises(ValueError):
                run = trial()
                run["frames"]["auto_200_right_2640"][field] = value
                validate_ranges(run)
        run = trial()
        run["fixed_100_left"]["trace_sha256"] = "b" * 64
        with self.assertRaisesRegex(ValueError, "Zoom changed"):
            validate_ranges(run)

    def test_shade_must_exceed_both_controls_with_stable_darkening(self):
        stock = Image.new("RGB", (480, 480), "white")
        shaded = stock.copy()
        shaded.putpixel((240, 240), (250, 255, 255))
        shaded.putpixel((240, 242), (251, 255, 255))  # Exactly four levels.
        shaded.putpixel((207, 240), (0, 0, 0))  # Outside the center.
        self.assertEqual(center_counts(stock, shaded, stock, stock),
                         dict(stock_repeat=0, material=0, shade=1, darker=1, above_controls=True))
        self.assertFalse(center_counts(stock, shaded, stock, shaded)["above_controls"])
        self.assertFalse(center_counts(shaded, shaded, stock, shaded)["above_controls"])
        self.assertFalse(center_counts(stock, stock, stock, stock)["above_controls"])
