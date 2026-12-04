#!/usr/bin/env python3
"""Admission rule 4 A/B harness: the reducer on synthetic switch_ab.gd outputs."""
from __future__ import annotations

import copy
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("nk_switch_ab", HERE / "switch_ab.py")
ab = importlib.util.module_from_spec(spec)
sys.modules["nk_switch_ab"] = ab
spec.loader.exec_module(ab)


def kernel_rows(ticks: int, total_us: float, callback_us: float) -> dict:
    return {"enabled": True, "names": ["integrate_tick", "pre_step"], "calls": [ticks, ticks],
            "total_ns": [int(total_us * 1000 * ticks), 1000 * ticks], "max_ns": [0, 0],
            "callback_ns": [int(callback_us * 1000 * ticks), 0], "engine_ns": [0, 0], "nested_ns": [0, 0],
            "overflow": 0}


def flight(schedule: str = "abba", blocks: int = 12, ticks: int = 10, a: float = 100.0, b: float = 110.0,
           noise=None, a_value=True, b_value=False, fingerprint: str = "f" * 64, served: int | None = None,
           kernel: bool = False) -> dict:
    """noise(block, arm) -> added to every tick of that window. served: answers per A window (default all ticks)."""
    windows = []
    for block in range(blocks):
        order = "AB" if block % 4 in (0, 3) else "BA"
        arms = list(order) if schedule == "abba" else [schedule, schedule]
        for position, arm in enumerate(arms):
            value = (a if arm == "A" else b) + (noise(block, arm) if noise else 0.0)
            window = {"block": block, "position": position, "order": "".join(arms), "arm": arm,
                      "value": a_value if arm == "A" else b_value, "first_tick": 0, "tick_usec": [value] * ticks,
                      "counters": {"native_x_answers": (ticks if served is None else served) if arm == "A" else 0,
                                   "native_x_calls": ticks}}
            if kernel:
                window["kernel"] = kernel_rows(ticks, 40.0 if arm == "A" else 30.0, 10.0)
            windows.append(window)
    return {"format": ab.FORMAT, "complete": True, "failure": "", "aircraft_id": "f4u-corsair-250", "case_id": "trim",
            "battery": None, "trim_profile": None, "backend": {"requested": "native", "actual": {"backend": "native"}},
            "schedule": schedule, "switches": ["native_x_enabled"], "a_value": a_value, "b_value": b_value,
            "counters": ["native_x_answers", "native_x_calls"], "blocks": blocks, "block_ticks": ticks,
            "kernel_timers": kernel, "windows": windows, "fingerprint": fingerprint, "final_tick": 1000,
            "clock": "test"}


def wobble(block: int, arm: str) -> float:
    return [0.4, -0.3, 0.1, -0.2, 0.3, -0.1][block % 6] * (1 if arm == "A" else -1)


class Statistics(unittest.TestCase):
    def test_median_and_mad(self):
        self.assertEqual(ab.median([3, 1, 2]), 2.0)
        self.assertEqual(ab.median([4, 1, 2, 3]), 2.5)
        self.assertEqual(ab.mad([1, 2, 3, 4, 100]), 1.0)


class Rule4(unittest.TestCase):
    def test_clear_effect_passes(self):
        alternating = flight(noise=wobble)
        row = ab.reduce(alternating, flight("A"), flight("B"), eligible="native_x_calls")
        v = row["rule4"]
        self.assertTrue(row["rule4_verdict"], row["errors"])
        self.assertEqual(v["blocks"], 12)
        self.assertEqual(v["orders"], {"AB": 6, "BA": 6})
        self.assertEqual(v["same_sign_blocks"], 12)
        self.assertGreater(v["median_delta_usec"], 9.0)
        self.assertGreaterEqual(v["ratio"], 3)
        self.assertAlmostEqual(v["effect_ms_per_s_of_flight"], v["median_delta_usec"] * 0.24)
        self.assertTrue(row["identity"]["exact"])
        self.assertEqual(row["mode"], "in-process")
        self.assertIn("**Rule 4: PASS.**", ab.markdown(row))

    def test_block_deltas_are_b_minus_a_per_block(self):
        row = ab.reduce(flight(a=100.0, b=90.0), flight("A"), flight("B"))
        self.assertTrue(all(b["delta_usec"] == -10.0 for b in row["blocks"]))
        self.assertTrue(row["rule4_verdict"])

    def test_too_few_blocks_one_order_large_spread_and_sign_rule_fail(self):
        row = ab.reduce(flight(blocks=8), flight("A", blocks=8), flight("B", blocks=8))
        self.assertFalse(row["rule4_verdict"])
        self.assertIn("8 blocks < 12", row["rule4"]["reasons"][0])
        one_order = flight()
        for w in one_order["windows"]:
            w["order"] = "AB"
        self.assertTrue(any("both AB and BA" in r for r in ab.rule4(ab.blocks_in_process(one_order))["reasons"]))
        noisy = flight(noise=lambda block, arm: (-12.0 if block % 2 else 12.0) if arm == "B" else 0.0)
        verdict = ab.rule4(ab.blocks_in_process(noisy))
        self.assertFalse(verdict["verdict"])
        self.assertTrue(any("MAD" in r for r in verdict["reasons"]))
        # 9 of 12 blocks positive: the median is positive and well above 3 x MAD, but the sign rule fails.
        signs = flight(noise=lambda block, arm: -20.0 if arm == "B" and block in (1, 5, 9) else 0.0)
        verdict = ab.rule4(ab.blocks_in_process(signs))
        self.assertEqual(verdict["same_sign_blocks"], 9)
        self.assertFalse(verdict["verdict"])
        self.assertTrue(any("share the median's sign" in r for r in verdict["reasons"]))

    def test_sign_rule_scales_with_block_count(self):
        verdict = ab.rule4(ab.blocks_in_process(flight(blocks=24)))
        self.assertEqual(verdict["same_sign_required"], 20)
        self.assertEqual(verdict["same_sign_required_literal"], 10)

    def test_window_means_are_reported_beside_the_median_rule(self):
        alternating = flight()
        for w in alternating["windows"]:
            w["tick_usec"] = [100.0] * 10 if w["arm"] == "A" else [100.0] * 9 + [105.0]  # median 100, mean 100.5
        row = ab.reduce(alternating, flight("A"), flight("B"))
        self.assertEqual(row["rule4"]["median_delta_usec"], 0.0)
        self.assertFalse(row["rule4_verdict"])
        self.assertAlmostEqual(row["window_means"]["median_delta_usec"], 0.5)
        self.assertEqual(row["window_means"]["same_sign_blocks"], 12)
        self.assertAlmostEqual(row["blocks"][0]["mean_delta_usec"], 0.5)
        self.assertIn("Window means (informational)", ab.markdown(row))

    def test_null_run_reports_its_resolution(self):
        null = flight(a=100.0, b=100.0, b_value=True, noise=wobble)
        row = ab.reduce(null, flight("A", a=100.0, b=100.0, b_value=True), flight("B", a=100.0, b=100.0, b_value=True))
        self.assertTrue(row["null_run"])
        self.assertFalse(row["rule4_verdict"])
        n = row["null"]
        self.assertAlmostEqual(n["smallest_resolvable_delta_usec"], max(3 * n["mad_usec"], ab.CLOCK_QUANTUM_USEC))
        self.assertGreater(n["abs_delta_max_usec"], 0)
        self.assertIn("Null distribution", ab.markdown(row))
        quiet = flight(a=100.0, b=100.0, b_value=True)  # MAD 0: the 1 us clock still bounds the resolution
        row = ab.reduce(quiet, flight("A", b_value=True), flight("B", b_value=True))
        self.assertEqual(row["null"]["mad_usec"], 0.0)
        self.assertEqual(row["null"]["smallest_resolvable_delta_usec"], ab.CLOCK_QUANTUM_USEC)
        self.assertEqual(row["null"]["window_means_three_mad_usec"], 0.0)
        biased = flight(a=100.0, b=105.0, b_value=True)
        row = ab.reduce(biased, flight("A", b_value=True), flight("B", b_value=True))
        self.assertFalse(row["rule4_verdict"])
        self.assertTrue(any("false positive" in e for e in row["errors"]))


class Identity(unittest.TestCase):
    def test_mid_flight_toggling_that_is_not_exact_is_reported(self):
        row = ab.reduce(flight(fingerprint="1" * 64), flight("A"), flight("B"))
        self.assertFalse(row["identity"]["exact"])
        self.assertIn("toggling mid-flight is not exact", row["identity"]["note"])
        self.assertFalse(row["rule4_verdict"])
        row = ab.reduce(flight(), flight("A"), flight("B", fingerprint="2" * 64))
        self.assertIn("changes the simulation", row["identity"]["note"])

    def test_without_identity_flights_exactness_is_unverified(self):
        row = ab.reduce(flight())
        self.assertFalse(row["identity"]["exact"])
        self.assertFalse(row["rule4_verdict"])

    def test_mismatched_flights_are_refused(self):
        other = flight("A")
        other["case_id"] = "runway"
        row = ab.reduce(flight(), other, flight("B"))
        self.assertTrue(any("case_id differs" in e for e in row["errors"]))
        incomplete = flight()
        incomplete["complete"] = False
        incomplete["failure"] = "fixture crashed"
        self.assertTrue(any("incomplete" in e for e in ab.reduce(incomplete, flight("A"), flight("B"))["errors"]))
        with self.assertRaises(ab.ABError):
            ab.reduce(flight("A"))


class CountersAndKernel(unittest.TestCase):
    def test_rule5_served_fraction(self):
        row = ab.reduce(flight(), flight("A"), flight("B"), eligible="native_x_calls")
        c = row["counters"]
        self.assertEqual(c["a"]["per_tick"]["native_x_answers"], 1.0)
        self.assertEqual(c["b"]["per_tick"]["native_x_answers"], 0.0)
        self.assertTrue(c["rule5"]["verdict_arm_a"])
        row = ab.reduce(flight(ticks=100, served=98), flight("A", ticks=100), flight("B", ticks=100),
                        eligible="native_x_calls")
        self.assertAlmostEqual(row["counters"]["served_fraction"]["a"]["native_x_answers"], 0.98)
        self.assertFalse(row["counters"]["rule5"]["verdict_arm_a"])

    def test_kernel_timers_per_arm(self):
        row = ab.reduce(flight(kernel=True), flight("A"), flight("B"))
        k = row["kernel"]
        self.assertAlmostEqual(k["integrate_tick_total_usec_per_tick"]["median_delta"], -10.0)
        self.assertAlmostEqual(k["integrate_tick_callbacks_gdscript_usec_per_tick"]["a_median"], 10.0)
        self.assertIn("Kernel timer", ab.markdown(row))


class ProcessMode(unittest.TestCase):
    def test_whole_processes_pair_in_run_order(self):
        processes = []
        for block in range(12):
            order = "AB" if block % 4 in (0, 3) else "BA"
            for arm in order:
                processes.append(flight(arm, blocks=1, a=100.0 + block, b=108.0 + block))
        row = ab.reduce(processes=processes)
        self.assertEqual(row["mode"], "process")
        self.assertEqual(row["rule4"]["orders"], {"AB": 6, "BA": 6})
        self.assertTrue(all(b["delta_usec"] == 8.0 for b in row["blocks"]))
        self.assertTrue(row["identity"]["exact"])
        self.assertTrue(row["identity"]["process_fingerprints_consistent"])
        self.assertTrue(row["rule4_verdict"])
        with self.assertRaises(ab.ABError):
            ab.reduce(processes=[flight("A", blocks=1), flight("A", blocks=1)])


class MacOptIn(unittest.TestCase):
    def probe(self, extra: list[str]) -> list[str]:
        seen = []
        original = ab.run
        ab.run = lambda args: seen.append(ab.probe_arguments(args)) or 0
        try:
            self.assertEqual(ab.main(["run", "--godot", "g", "--out", "o", "--aircraft", "f4u-corsair-250",
                                      "--switch", "native_x_enabled", *extra]), 0)
        finally:
            ab.run = original
        return seen[0]

    def test_opt_in_reaches_every_flight_only_when_asked(self):
        self.assertEqual(self.probe(["--experimental-native-macos"]).count("--experimental-native-macos=true"), 1)
        self.assertFalse(any("experimental-native-macos" in a for a in self.probe([])))


class Cli(unittest.TestCase):
    def test_reduce_command(self):
        with tempfile.TemporaryDirectory(dir=os.environ.get("OPENRC_LEDGER_SCRATCH") or None) as directory:
            base = Path(directory)
            for name, data in (("abba", flight()), ("a", flight("A")), ("b", flight("B")),
                               ("bad", flight(fingerprint="1" * 64))):
                (base / f"{name}.json").write_text(json.dumps(data))
            args = ["reduce", "--all-a", str(base / "a.json"), "--all-b", str(base / "b.json")]
            self.assertEqual(ab.main(args + ["--alternating", str(base / "abba.json"), "--json", str(base / "r.json")]), 0)
            self.assertTrue(json.loads((base / "r.json").read_text())["rule4_verdict"])
            self.assertEqual(ab.main(args + ["--alternating", str(base / "bad.json")]), 1)
            (base / "x.json").write_text(json.dumps({"format": "other"}))
            self.assertEqual(ab.main(["reduce", "--alternating", str(base / "x.json")]), 2)
            self.assertEqual(ab.main(["run", "--godot", "x", "--out", str(base / "o"), "--aircraft", "a", "--switch",
                                      "s", "--eligible", "native_x_calls"]), 2)


if __name__ == "__main__":
    unittest.main()
