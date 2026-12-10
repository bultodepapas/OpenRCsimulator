"""Offline tests for menu_loading_summary.py. Uses synthetic probe receipts."""

import copy
import json
import tempfile
import unittest
from pathlib import Path

from menu_loading_summary import summarize


def receipt():
    return {
        "format": "openrc-loading-probe v1", "complete": True, "camera_observation_enabled": False,
        "engine": {"string": "fixture", "hash": "fixture"}, "adapter": "card", "renderer": "mobile",
        "display_server": "Windows", "viewport_size": [1920, 1080], "max_fps": 0, "vsync_mode": 1,
        "cache_state": "fixture", "prefetch_mode": "scene_trim", "prefetch_delay_msec": 350,
        "home_dwell_requested_msec": 0, "aircraft_id": "plane", "input_mode": "keyboard",
        "start_choice": "airborne",
        "shutdown": {"settings_removed": True, "remaining_playbacks": 0, "audio_released": True,
                     "preparation_drained": True},
        "cycles": [{
            "cycle": 1, "fly_sync_usec": 3000, "return_staged": True,
            "home_dwell": {"requested_msec": 0, "elapsed_usec": 0}, "home_to_ready_usec": 900002,
            "return_sync_usec": 100, "paused_at_first_draw": False,
            "holds_at_first_draw": {}, "loading_first_draw_usec": 17000, "fly_ready_usec": 900000,
            "fly_first_draw_usec": 920000, "active_at_first_draw_usec": 920000,
            "return_first_draw_usec": 510000,
            "handoff_frames_usec": [10000] * 16 + [33000, 50000, 100000, 110000],
            "loading": {"status": "ready", "aircraft": "plane", "landscape": "club",
                        "accepted_usec": 800000, "feedback_usec": 16000, "total_usec": 147000,
                        "phases": [{"stage": "A", "started_usec": 801000, "work_usec": 1000, "checkpoint_wait_usec": 92000},
                                   {"stage": "B", "started_usec": 894000, "work_usec": 6000, "checkpoint_wait_usec": 15000},
                                   {"stage": "A", "started_usec": 915000, "work_usec": 2000, "checkpoint_wait_usec": 30000}]}
        }],
    }


def shift_clock(cycle, delta):
    loading = cycle["loading"]
    loading["accepted_usec"] += delta
    for phase in loading["phases"]:
        phase["started_usec"] += delta


class MenuSummaryTests(unittest.TestCase):
    def run_reports(self, *reports):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for i, data in enumerate(reports):
                path = Path(folder) / f"run{i}.json"
                path.write_text(json.dumps(data), encoding="utf-8")
                paths.append(path)
            return summarize(paths)

    def test_rank_strict_thresholds_and_repeated_labels(self):
        result = self.run_reports(receipt())
        self.assertNotIn("repeat", result)
        first = result["first"]
        self.assertEqual(first["median_cycle_p95_ms"], 100)
        self.assertEqual(first["worst_gap_ms"], 110)
        self.assertEqual(first["fly_sync_ms"]["worst"], 3)
        self.assertEqual(first["intervals_over_ms"], {"33": 3, "50": 2, "100": 1})
        self.assertEqual([s["median_when_present"] for s in first["stage_work_ms"]], [6, 3])

    def test_cycle_and_process_separation(self):
        a = receipt()
        cycle = copy.deepcopy(a["cycles"][0])
        cycle.update(cycle=2, handoff_frames_usec=[41000])
        shift_clock(cycle, 2000000)
        a["cycles"].append(cycle)
        b = copy.deepcopy(a)
        b["cycles"][0]["handoff_frames_usec"] = [20000]
        loading = b["cycles"][0]["loading"]
        loading["phases"].pop(1)
        loading["phases"][-1]["started_usec"] = 894000
        loading["total_usec"] = 126000
        b["cycles"][1]["fly_sync_usec"] += 1
        result = self.run_reports(a, b)
        self.assertEqual(result["first"]["median_cycle_p95_ms"], 60)
        self.assertEqual(result["first"]["stage_work_ms"][0]["cycles_present"], 1)
        self.assertEqual(result["repeat"]["intervals"], 2)
        self.assertEqual(result["repeat"]["median_cycle_p95_ms"], 41)

    def test_older_phase_evidence_stays_separate(self):
        old = receipt()
        for phase in old["cycles"][0]["loading"]["phases"]:
            del phase["checkpoint_wait_usec"]
            del phase["started_usec"]
        self.assertFalse(self.run_reports(old)["configuration"]["has_checkpoint_wait"])
        with self.assertRaisesRegex(ValueError, "has_checkpoint_wait"):
            self.run_reports(old, receipt())

    def test_reject_contaminated_or_incomplete_samples(self):
        for field, value in [("paused_at_first_draw", True), ("holds_at_first_draw", {"ui": True}),
                             ("camera_handoff", []), ("cycle", 2), ("handoff_frames_usec", []),
                             ("handoff_frames_usec", [True]), ("handoff_frames_usec", [-1]),
                             ("handoff_frames_usec", [float("nan")]), ("active_at_first_draw_usec", 1),
                             ("loading_first_draw_usec", 910000), ("fly_ready_usec", None)]:
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                data = receipt()
                data["cycles"][0][field] = value
                self.run_reports(data)
        for field, value in [("complete", False), ("camera_observation_enabled", True),
                             ("shutdown", {}), ("cycles", []), ("display_server", "headless")]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.run_reports({**receipt(), field: value})

    def test_reject_impossible_journeys(self):
        for field, value in [("return_first_draw_usec", 1), ("loading_first_draw_usec", 1),
                             ("home_to_ready_usec", 800000), ("handoff_frames_usec", [0] * 5),
                             ("handoff_frames_usec", [1] * 7201)]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                data = receipt()
                data["cycles"][0][field] = value
                self.run_reports(data)
        data = receipt()
        data["home_dwell_requested_msec"] = 5000
        cycle = data["cycles"][0]
        shift_clock(cycle, 5000000)
        cycle["home_to_ready_usec"] += 5000000
        cycle["home_dwell"]["requested_msec"] = 5000
        with self.assertRaisesRegex(ValueError, "invalid Home dwell"):
            self.run_reports(data)
        cycle["home_dwell"]["elapsed_usec"] = 5000000
        self.run_reports(data)

    def test_reject_impossible_loading_clocks(self):
        for field, value in [("accepted_usec", 0), ("feedback_usec", 20000),
                             ("total_usec", 150000), ("total_usec", 1000000)]:
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                data = receipt()
                data["cycles"][0]["loading"][field] = value
                self.run_reports(data)
        for index, field, value in [(0, "started_usec", 1), (1, "started_usec", 894001),
                                    (1, "started_usec", 893999), (2, "work_usec", 99999999),
                                    (0, "checkpoint_wait_usec", 1)]:
            with self.subTest(index=index, field=field, value=value), self.assertRaises(ValueError):
                data = receipt()
                data["cycles"][0]["loading"]["phases"][index][field] = value
                self.run_reports(data)
        data = receipt()
        phases = data["cycles"][0]["loading"]["phases"]
        del phases[0]["started_usec"]
        with self.assertRaisesRegex(ValueError, "mixed phase fields"):
            self.run_reports(data)
        phases[:] = [{"stage": "legacy", "work_usec": 99999999}]
        with self.assertRaisesRegex(ValueError, "stage times exceed"):
            self.run_reports(data)

    def test_bound_dispatch_and_process_clocks(self):
        for dispatch in (1500, 400000):
            with self.subTest(dispatch=dispatch), self.assertRaisesRegex(ValueError, "dispatch outside"):
                data = receipt()
                data["cycles"][0]["fly_sync_usec"] = dispatch
                self.run_reports(data)
        data = receipt()
        data["home_first_draw_engine_elapsed_usec"] = 1
        with self.assertRaisesRegex(ValueError, "first Home clock mismatch"):
            self.run_reports(data)
        data["home_first_draw_engine_elapsed_usec"] = 798998
        self.run_reports(data)
        clone = copy.deepcopy(data["cycles"][0])
        clone.update(cycle=2, handoff_frames_usec=[1])
        data["cycles"].append(clone)
        with self.assertRaisesRegex(ValueError, "overlapping Home"):
            self.run_reports(data)
        shift_clock(clone, 920099)
        with self.assertRaisesRegex(ValueError, "overlapping Home"):
            self.run_reports(data)

    def test_exclude_sound_tracing(self):
        data = receipt()
        data["cycles"][0]["loading"]["sound_preparation_stamps"] = {"flight_audio": 120000}
        with self.assertRaisesRegex(ValueError, "sound tracing"):
            self.run_reports(data)

    def test_reject_unknown_options(self):
        for field, value in [("display_server", " headless "), ("prefetch_mode", "phantom"),
                             ("start_choice", "water"), ("input_mode", "bot"),
                             ("home_dwell_requested_msec", 30001), ("prefetch_delay_msec", 10001)]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.run_reports({**receipt(), field: value})

    def test_reject_duplicate_keys(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "ambiguous.json"
            raw = json.dumps(receipt()).replace('"complete": true', '"complete": false, "complete": true')
            path.write_text(raw, encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "duplicate JSON key"):
                summarize([path])

    def test_reject_relabelled_cycles(self):
        a = receipt()
        b = copy.deepcopy(a)
        b["cycles"][0]["tick_at_first_draw"] = 7
        for altered in (b, {**a, "extra": 1}):
            with self.assertRaisesRegex(ValueError, "suspected duplicate cycle"):
                self.run_reports(a, altered)
        a["cycles"].append({**a["cycles"][0], "cycle": 2})
        with self.assertRaisesRegex(ValueError, "overlapping Home clock"):
            self.run_reports(a)

    def test_dispatch_is_outside_callback_gaps(self):
        data = receipt()
        data["cycles"][0].update(fly_sync_usec=500000, handoff_frames_usec=[10000], loading_first_draw_usec=510000)
        first = self.run_reports(data)["first"]
        self.assertEqual(first["fly_sync_ms"]["median"], 500)
        self.assertEqual(first["worst_gap_ms"], 10)
        data["cycles"][0]["handoff_frames_usec"] = [400001]
        with self.assertRaisesRegex(ValueError, "handoff exceeds"):
            self.run_reports(data)

    def test_mixed_returns(self):
        other = receipt()
        other["cycles"][0]["return_staged"] = False
        with self.assertRaisesRegex(ValueError, "return_staged"):
            self.run_reports(receipt(), other)

    def test_reject_mixed_or_duplicate_inputs(self):
        for field, value in [("viewport_size", [1280, 720]), ("renderer", "forward_plus"),
                             ("max_fps", 60), ("input_mode", "auto"), ("prefetch_mode", "off"),
                             ("prefetch_delay_msec", 0), ("engine", {"string": "other", "hash": "other"})]:
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "mixed configurations"):
                self.run_reports(receipt(), {**receipt(), field: value})
        with self.assertRaisesRegex(ValueError, "duplicate receipt"):
            self.run_reports(receipt(), receipt())


if __name__ == "__main__":
    unittest.main()
