"""FWU-61 data and measurement controls. No engine or native library needed."""
import copy
import json
from pathlib import Path
import tempfile
import unittest

import fwu_terms as fwu
from test_reduce import pristine_pair


class AircraftTerms(unittest.TestCase):
    def test_requires_a_disposable_project_and_separate_output(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            # Path policy tests need no files on an actual Windows scratch drive.
            if root.drive.lower() == "c:":
                with self.assertRaises(ValueError):
                    fwu.check_paths(root / "app", root / "out")
                return
            fwu.check_paths(root / "app", root / "out")
            with self.assertRaises(ValueError):
                fwu.check_paths(root / "app", root / "app/out")
            (root / ".git").touch()
            with self.assertRaises(ValueError):
                fwu.check_paths(root / "app", root / "out")

    def test_stik_deletes_only_campaign_terms(self):
        path = fwu.ROOT / "app/data/aircraft/jensen_ugly_stik_60.json"
        expected = json.loads(path.read_bytes())
        for key in ("slipstream", "normal_force", "pfactor_moment"):
            del expected["propulsion"]["propeller"][key]
        actual = json.loads(fwu.without_terms(path.read_bytes(), fwu.STIK))
        self.assertEqual(actual, expected)
        self.assertIn("ground_effect", actual["aero"])

    def test_extra_keeps_tail_stations_and_normal_force(self):
        path = fwu.ROOT / "app/data/aircraft/gp_extra_300s_60.json"
        expected = json.loads(path.read_bytes())
        prop = expected["propulsion"]["propeller"]
        del prop["hover_h_force"], prop["slipstream"]["wing_stations"]
        self.assertEqual(json.loads(fwu.without_terms(path.read_bytes(), expected["id"])), expected)

    def test_control_mismatch_and_missing_term_fail(self):
        path = fwu.ROOT / "app/data/aircraft/jensen_ugly_stik_60.json"
        stock = path.read_bytes()
        reduced = fwu.without_terms(stock, fwu.STIK)
        with self.assertRaises(ValueError):
            fwu.without_terms(reduced, fwu.STIK)
        with self.assertRaises(ValueError):
            fwu.without_terms(stock, "stik-electric-6s")
        with self.assertRaises(ValueError):
            fwu.without_terms(b'{"id":"p51d-mustang-120"}', "p51d-mustang-120")


class Timing(unittest.TestCase):
    def setUp(self):
        self.timed, self.first = pristine_pair()
        self.first["aircraft_sha256"] = self.timed["aircraft_sha256"] = "a" * 64
        self.repeat = copy.deepcopy(self.first)

    def test_gate_uses_whole_untimed_ticks_and_reports_each_crossing(self):
        self.first["tick_usec"] = [500] * 240
        self.repeat["tick_usec"] = [500] * 239 + [740]
        result = fwu.summarize(self.first, self.repeat, self.timed)
        self.assertEqual(result["individual_ticks"][1]["p95_usec"], 500)
        self.assertEqual(result["batches"][1]["p95_batch_mean_usec"], 502)
        self.assertEqual(result["median_of_run_p95_usec"], 501)
        self.assertEqual(result["runs_over_budget"], 1)

    def test_receipt_must_match_the_running_platform_build_and_engine(self):
        actual = dict(binary_sha256="a" * 64, source_sha256="b" * 64, lock_sha256="c" * 64,
                      backend_version="stage-v2", abi_version=2)
        for os_name in ("Linux", "Windows", "macOS"):
            with self.subTest(os_name=os_name):
                row = dict(actual, engine_sha256="d" * 64)
                receipt = {"platforms": {os_name.lower(): row}}
                report = {"machine": {"os": os_name}, "backend": {"actual": actual}}
                fwu.check_receipt(receipt, "d" * 64, report)
                with self.assertRaises(ValueError):
                    fwu.check_receipt(receipt, "e" * 64, report)
                row["binary_sha256"] = "f" * 64
                with self.assertRaises(ValueError):
                    fwu.check_receipt(receipt, "d" * 64, report)

    def test_repeat_must_match_the_same_flight(self):
        for key in ("fingerprint", "aircraft_sha256"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                fwu.summarize(self.first, dict(self.repeat, **{key: "f" * 64}), self.timed)

    def test_bad_timer_or_partial_batch_cannot_price_a_row(self):
        stats = self.timed["kernel_method_stats"]
        for changes in ({"enabled": False}, {"overflow": 1}, {"calls": [0] * len(stats["calls"])}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                fwu.summarize(self.first, self.repeat, dict(self.timed, kernel_method_stats=stats | changes))
        self.repeat["tick_usec"].pop()
        with self.assertRaises(ValueError):
            fwu.summarize(self.first, self.repeat, self.timed)


if __name__ == "__main__":
    unittest.main()
