"""NK-15b reducer and admission checks on synthetic flights. No engine or native library needed."""
import copy
import unittest

import circuit_rows as rows


def flight(regime="low-pass", arm="on", backend="gdscript_reference", tick=1000, clearance=3.8):
    return {"complete": True, "failure": "", "aircraft_id": "plane", "fingerprint": "f" * 64, "tick_usec": [tick] * 240,
            "backend": {"requested": "native", "actual": {"backend": backend}},
            "circuit": {"arm": arm, "regime": regime, "installed": "course:1" if arm == "on" else "",
                        "backend_reason": "refused" if arm == "on" else "", "ticks_over_circuit": 240,
                        "min_clearance_m": clearance, "ends_on_dirt": True}}


class CircuitRows(unittest.TestCase):
    def test_arms_alternate_and_cover_every_row(self):
        plan = rows.schedule(["a", "b"], ["cruise"], 2)
        self.assertEqual([item[2] for item in plan], ["off", "on", "off", "on", "on", "off", "on", "off"])
        self.assertEqual(len(set(plan)), 8)

    def test_the_flown_row_must_be_the_requested_one(self):
        rows.check(flight(), "plane", "low-pass", "on", 240)
        rows.check(flight("cruise", "off", "native", clearance=29.8), "plane", "cruise", "off", 240)
        rows.check(flight("parked", clearance=0.2), "plane", "parked", "on", 240)
        for path, value in ((("complete",), False), (("aircraft_id",), "other"), (("circuit", "arm"), "off"),
                            (("circuit", "installed"), ""), (("circuit", "ticks_over_circuit"), 200),
                            (("circuit", "min_clearance_m"), 12.0), (("tick_usec",), [1] * 100)):
            damaged = copy.deepcopy(flight())
            target = damaged
            for key in path[:-1]:
                target = target[key]
            target[path[-1]] = value
            with self.subTest(path=path), self.assertRaises(rows.RowError):
                rows.check(damaged, "plane", "low-pass", "on", 240)
        moved = flight("parked", clearance=0.2)
        moved["circuit"]["ends_on_dirt"] = False
        with self.assertRaises(rows.RowError):
            rows.check(moved, "plane", "parked", "on", 240)

    def test_row_reports_the_backend_that_flew(self):
        value = rows.row([flight(tick=900), flight(tick=1000), flight(tick=1100)])
        self.assertEqual((value["backend_requested"], value["backend"], value["backend_reason"]),
                         ("native", "gdscript_reference", "refused"))
        self.assertEqual((value["p50_usec"], value["max_usec"], value["within_gate_p_budget"]), (1000, 1100, False))
        self.assertTrue(rows.row([flight("cruise", "off", "native", tick=150)])["within_gate_p_budget"])
        self.assertIn("| gdscript_reference | 1000 |", rows.markdown([value]))

    def test_repeats_must_agree(self):
        for key, value in (("fingerprint", "0" * 64), ("backend", {"requested": "native", "actual": {"backend": "native"}})):
            with self.subTest(key=key), self.assertRaises(rows.RowError):
                rows.row([flight(), dict(flight(), **{key: value})])


if __name__ == "__main__":
    unittest.main()
