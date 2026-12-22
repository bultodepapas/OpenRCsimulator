"""FWU-61 data and measurement controls. No engine or native library needed."""
import copy
import hashlib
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

    def test_native_stage_calls_alone_cannot_prove_native_integration(self):
        counts = dict(calls=240, answers=240, faults=0)
        fwu.check_native_window({"native_window": counts}, 240)
        for bad in (None, counts | {"calls": 241}, counts | {"answers": 239}, counts | {"faults": 1}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                fwu.check_native_window({"native_window": bad}, 240)

    def test_rolling_uses_runway_with_an_explicit_positive_command(self):
        self.assertEqual(fwu.case_options("rolling", 12), ["--case=runway", "--roll-percent=12"])
        self.assertEqual(fwu.case_options("runway", None), ["--case=runway"])
        for case, percent in [("runway", 12), ("rolling", None), ("rolling", 0), ("rolling", 101)]:
            with self.subTest(case=case, percent=percent), self.assertRaises(ValueError):
                fwu.case_options(case, percent)

    def test_hull_requires_matching_settled_flight_and_strike_history(self):
        self.assertEqual(fwu.case_options("hull", None), ["--case=runway", "--hull=on"])
        self.assertEqual(fwu.case_options("hull", None, True), ["--case=runway", "--hull=witness"])
        with self.assertRaises(ValueError):
            fwu.case_options("hull", 10)
        source = (fwu.ROOT / "app/data/aircraft/jensen_ugly_stik_60.json").read_bytes()
        flights = self.first, self.repeat, self.timed
        for report in flights:
            report.update(case_id="hull", trim_profile="production", trim_start={}, strike_tick=21,
                          cost_observations_enabled=True, aircraft_sha256=hashlib.sha256(source).hexdigest())
            report["requested"]["warmup_ticks"] = 2400
        points = [dict(tick=tick, loads_n={"wing": 19.0, "fin": 8.0}, speed_m_s=0.0,
                       rate_rad_s=0.01, depth_m=0.002) for tick in range(2401, 2641)]
        points[100]["loads_n"] = {"wing": 26.0}
        witness = dict(self.first, hull=dict(ticks=240, endpoints=points), tick_usec=[999] * 240)
        summary = fwu.summarize(*flights, witness, source=source)
        self.assertEqual(summary["hull"]["loaded_ids"], ["fin", "wing"])
        self.assertEqual(summary["hull"]["min_total_normal_n"], 26)
        self.assertEqual(summary["hull"]["max_total_normal_n"], 27)
        self.assertEqual(summary["hull"]["min_contacts"], 1)
        self.assertEqual(summary["runs_over_budget"], 0)
        for bad in (None, dict(witness, strike_tick=-1), dict(witness, fingerprint="b" * 64),
                    dict(witness, cost_observations_enabled=False)):
            with self.assertRaises(ValueError):
                fwu.summarize(*flights, bad, source=source)
        for report in (*flights, witness):
            report["strike_tick"] = 2401
        with self.assertRaisesRegex(ValueError, "strike"):
            fwu.summarize(*flights, witness, source=source)

    def test_hull_rejects_a_single_unloaded_stale_or_moving_endpoint(self):
        point = dict(tick=2401, loads_n={"wing": 3.0}, speed_m_s=0.0, rate_rad_s=0.0, depth_m=0.001)
        with self.assertRaises(ValueError):
            fwu.check_hull(dict(ticks=2, endpoints=[point]), 2400)
        for change in (dict(tick=2401), dict(loads_n={}), dict(loads_n={"wing": 0.0}),
                       dict(loads_n={"wing": float("nan")}), dict(loads_n={"wing": 2.0, "fin": -1.0}),
                       dict(depth_m=0), dict(speed_m_s=0.02), dict(rate_rad_s=0.05),
                       dict(speed_m_s=float("inf"))):
            bad = dict(point, tick=2402) | change
            with self.subTest(change=change), self.assertRaises(ValueError):
                fwu.check_hull(dict(ticks=3, endpoints=[point, bad, dict(point, tick=2403)]), 2400)

    def test_airborne_requires_matching_production_flight_and_installed_wake(self):
        self.assertEqual(fwu.case_options("airborne", None), ["--case=trim", "--airborne=on"])
        self.assertEqual(fwu.case_options("airborne", None, True), ["--case=trim", "--airborne=witness"])
        with self.assertRaises(ValueError):
            fwu.case_options("airborne", 10)
        source = (fwu.ROOT / "app/data/aircraft/jensen_ugly_stik_60.json").read_bytes()
        reduced = fwu.without_terms(source, fwu.STIK)
        flights = self.first, self.repeat, self.timed
        for report in flights:
            report.update(case_id="airborne", trim_profile="production", cost_observations_enabled=True,
                          trim_start=dict(selected_throttle=0.5, requested_throttle=0.5, start_sha256="7" * 64,
                                          backend_domain_guard=False, domain_guard_checks=5281),
                          aircraft_sha256=hashlib.sha256(source).hexdigest())
        row = dict(ticks=240, min_height_m=30, min_airspeed_m_s=21, min_disc_w_m_s=1.4)
        witness = dict(self.first, airborne=row, tick_usec=[900] * 240)
        summary = fwu.summarize(*flights, witness, source=source)
        self.assertEqual(summary["airborne"], row)
        self.assertEqual(summary["runs_over_budget"], 0)
        for bad in (None, self.first, dict(witness, fingerprint="b" * 64), dict(witness, trim_profile="reference"),
                    dict(witness, cost_observations_enabled=False)):
            with self.assertRaises(ValueError):
                fwu.summarize(*flights, bad, source=source)
        for changes in (dict(ticks=239), dict(min_height_m=5), dict(min_airspeed_m_s=0),
                        dict(min_height_m=float("inf")), dict(min_airspeed_m_s=float("nan")),
                        dict(min_disc_w_m_s=0), dict(min_disc_w_m_s=float("nan"))):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                fwu.summarize(*flights, dict(witness, airborne=row | changes), source=source)
        with self.assertRaisesRegex(ValueError, "matching aircraft"):
            fwu.summarize(*flights, witness)
        with self.assertRaisesRegex(ValueError, "matching aircraft"):
            fwu.summarize(*flights, witness, source=reduced)
        with self.assertRaisesRegex(ValueError, "disc wake"):
            fwu.check_airborne(row, reduced)
        fwu.check_airborne(dict(row, min_disc_w_m_s=0), reduced)

    def test_only_a_matched_full_window_can_establish_powered_rolling(self):
        for report in (self.first, self.repeat, self.timed):
            report.update(case_id="rolling", roll_percent=12, cost_observations_enabled=True)
        row = dict(ticks=240, min_speed_m_s=1, max_speed_m_s=4, min_load_n=0.5, min_rpm=3000,
                   max_slip_ratio=0.03, min_thrust_n=1.3, min_ground_speed_m_s=1.1, ground_distance_m=2.3)
        witness = dict(self.first, rolling=row, tick_usec=[900] * 240)
        flights = self.first, self.repeat, self.timed
        summary = fwu.summarize(*flights, witness)
        self.assertEqual(summary["rolling"], row)
        self.assertEqual(summary["runs_over_budget"], 0)
        for bad in (None, self.first, dict(witness, fingerprint="b" * 64), dict(witness, roll_percent=13),
                    dict(witness, cost_observations_enabled=False)):
            with self.assertRaises(ValueError):
                fwu.summarize(*flights, bad)
        for changes in (dict(ticks=239), dict(min_speed_m_s=0), dict(min_rpm=0), dict(min_ground_speed_m_s=0),
                        dict(min_load_n=0), dict(max_slip_ratio=0.11), dict(min_thrust_n=0),
                        dict(max_speed_m_s=float("nan")), dict(max_speed_m_s=0.1)):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                fwu.summarize(*flights, dict(witness, rolling=row | changes))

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

    def test_production_start_must_match_within_each_arm(self):
        start = dict(selected_throttle=0.5, requested_throttle=0.5, start_sha256="7" * 64,
                     backend_domain_guard=False, domain_guard_checks=5281)
        flights = self.first, self.repeat, self.timed
        for report in flights:
            report.update(trim_profile="production", trim_start=start.copy())
        self.assertEqual(fwu.summarize(*flights)["trim_start"], start)
        self.repeat["trim_start"]["start_sha256"] = "8" * 64
        with self.assertRaisesRegex(ValueError, "trim_start"):
            fwu.summarize(*flights)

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
