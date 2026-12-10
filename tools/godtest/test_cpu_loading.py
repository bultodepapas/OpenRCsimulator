"""Resource and loading diagnostics must survive stale summaries and untrusted sidecars."""
from __future__ import annotations

from copy import deepcopy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from analysis import hardware_report, report
import catalog
from runner import read_json, write_json
from test_godtest import artifacts, replace_stream
import test_monitoring


class RawResourceTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name)
        self.fixture = test_monitoring.MonitoringTests()
        self.fixture._gpu(self.path)
        self.raw = self.fixture._resources(self.path)
        self.raw.update(include_threads=True, sample_count=3,
                        summary={"peaks": {"cpu_percent": 999, "num_threads": 999},
                                 "counter_deltas": {"io_read_bytes": 999}})
        self.raw["required_field_counts"] = dict.fromkeys(self.raw["required_field_counts"], 3)
        middle = deepcopy(self.raw["samples"][0])
        middle.update(elapsed_seconds=1.01, cpu_user_seconds=2.75, cpu_system_seconds=1.5,
                      virtual_memory_available_bytes=750_000)
        self.raw["samples"].insert(1, middle)
        for i, row in enumerate(self.raw["samples"]):
            row.update(cpu_percent=999, num_threads=4+i, io_read_bytes=100+i*4,
                       io_write_count=10+i, swap_used_bytes=i*1024)
            row["field_status"].update(num_threads="ok", io_read_bytes="ok", io_write_count="ok",
                                       swap_used_bytes="ok")

    def metrics(self, complete=True):
        write_json(self.path / "resources.json", self.raw)
        result, _, monitor = hardware_report(self.path, self.fixture._receipt(self.path), True)
        self.assertIs(monitor["complete"], complete, monitor["issues"])
        return result

    def test_rebuilds_peak_and_optional_counters_from_raw_observations(self):
        value = self.metrics()
        self.assertAlmostEqual(value["cpu_percent_mean"], 150)
        self.assertAlmostEqual(value["cpu_percent_peak"], 225)
        self.assertAlmostEqual(value["cpu_peak_window_seconds"], 1)
        self.assertEqual(value["threads_peak"], 6)
        self.assertEqual(value["virtual_memory_available_min_bytes"], 750_000)
        self.assertEqual(value["swap_used_peak_bytes"], 2048)
        self.assertEqual(value["io_counter_deltas"], {"io_read_bytes": 8, "io_write_count": 2,
                                                     "io_write_bytes": None, "io_read_count": None})

    def test_optional_gaps_resets_and_disabled_fields_do_not_invent_values(self):
        self.raw["samples"][1]["field_status"].update(num_threads="denied", swap_used_bytes="unsupported")
        self.raw["samples"][1]["io_read_bytes"] = 99
        self.raw["summary"]["counter_resets"] = ["io_write_count"]
        value = self.metrics()
        self.assertIsNone(value["threads_peak"])
        self.assertIsNone(value["swap_used_peak_bytes"])
        self.assertTrue(all(v is None for v in value["io_counter_deltas"].values()))
        self.raw["samples"][1].update(io_read_bytes=True)
        self.assertIsNone(self.metrics()["io_counter_deltas"]["io_read_bytes"])

    def test_denied_cpu_or_rss_cannot_appear_as_a_verified_peak(self):
        self.raw["samples"][1]["field_status"].update(cpu_user_seconds="denied", rss_bytes="unavailable")
        value = self.metrics(complete=False)
        for key in ("cpu_percent_mean", "cpu_percent_peak", "cpu_peak_window_seconds", "rss_peak_bytes", "rss_delta_bytes"):
            self.assertIsNone(value[key])
        self.assertEqual(value["threads_peak"], 6)


def _seal(path, events):
    data = b"".join((json.dumps(event) + "\n").encode() for event in events)
    (path / "events.jsonl").write_bytes(data)
    execution = read_json(path / "execution.json")
    execution["events_sha256"] = hashlib.sha256(data).hexdigest()
    write_json(path / "execution.json", execution)


def _loading_case(path):
    frames = artifacts(path)
    manifest = catalog.scenario("loading", {"cycles": 2, "phases": ["startup", "loading", "shutdown"]})
    write_json(path / "manifest.requested.json", manifest)
    write_json(path / "manifest.resolved.json", dict(manifest, output_dir=str(path)))
    runtime = read_json(path / "runtime.json")
    events = []
    for cycle in range(2):
        start = 1_033_000 + cycle * 33_000
        phase = dict(runtime["phases"][0], name="loading", id=f"{cycle}-{cycle+1}-loading", cycle=cycle,
                     index=cycle+1, start_usec=start, end_usec=start+33_000)
        runtime["phases"].append(phase)
        loading = dict(status="ready", aircraft=manifest["aircraft"], landscape=manifest["landscape"],
                       accepted_usec=start+100, total_usec=10_900+cycle*1000, feedback_usec=2000,
                       scene_prefetch_adopted=bool(cycle),
                       phases=[dict(stage="Preparing <scene>", started_usec=start+1000,
                                    checkpoint_wait_usec=2000, work_usec=5000+cycle*1000),
                               dict(stage="Finishing", started_usec=start+8000+cycle*1000,
                                    checkpoint_wait_usec=1000, work_usec=2000)])
        for name, offset, payload in (
            ("phase_start", 10, dict(id=phase["id"], name="loading", requested=True)),
            ("fly_requested", 20, {}), ("flight_ready", 14000, {"loading": loading}),
            ("flight_interactive", 15000, {}), ("flight_draw_observed", 32000, {"drawn": 4}),
            ("phase_end", 33000, phase),
        ):
            events.append(dict(event=name, monotonic_usec=start+offset, phase="loading", cycle=cycle, data=payload))
        events.append(dict(event="flight_ready", monotonic_usec=start+33000, phase="environment",
                           cycle=cycle, data={"loading": {}}))
    replace_stream(path, frames, [16000, 17000]*3, [0, 0, 1, 1, 2, 2])
    write_json(path / "runtime.json", runtime)
    _seal(path, events)
    return events


class LoadingTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "run"

    def test_verified_cycles_keep_stage_waits_separate_from_work_and_binding(self):
        _loading_case(self.path)
        result = report(self.path)
        self.assertEqual(result["data"], "valid", result["issues"])
        startup, first, second = result["loading"]
        self.assertTrue(startup["screen_target_met"])
        for i, row in enumerate((first, second)):
            self.assertEqual(row["cycle"], i)
            self.assertTrue(row["screen_target_met"])
            product = row["product"]
            self.assertEqual(product["status"], "available", product)
            self.assertEqual(product["pre_stage_usec"], 900)
            self.assertEqual(product["work_usec"], 7000 + i*1000)
            self.assertEqual(product["checkpoint_wait_usec"], 3000)
            self.assertEqual(product["feedback_usec"], 2000)
            self.assertEqual(product["total_usec"], 10900 + i*1000)
            self.assertEqual(product["fly_to_ready_usec"], 13980)
            self.assertEqual(product["ready_to_interactive_usec"], 1000)
            self.assertEqual(product["interactive_to_draw_callback_usec"], 17000)
            self.assertIs(product["scene_prefetch_adopted"], bool(i))
        page = (self.path / "report.html").read_text(encoding="utf-8")
        self.assertIn("Preparing &lt;scene&gt;", page)
        self.assertNotIn("Preparing <scene>", page)

    def test_old_missing_changed_or_unstaged_events_keep_frame_evidence_separate(self):
        events = _loading_case(self.path)
        execution = read_json(self.path / "execution.json")
        execution.pop("events_sha256")
        write_json(self.path / "execution.json", execution)
        legacy = report(self.path, write=False)
        self.assertEqual(legacy["loading"][1]["product"]["status"], "unavailable")
        self.assertEqual(legacy["data"], "valid")
        events[2]["data"].pop("loading")
        _seal(self.path, events)
        product = report(self.path, write=False)["loading"][1]["product"]
        self.assertEqual(product["status"], "unavailable")
        self.assertEqual(product["fly_to_ready_usec"], 13980)
        stream = self.path / "events.jsonl"
        stream.write_bytes(stream.read_bytes().replace(b"Finishing", b"Different"))
        result = report(self.path, write=False)
        self.assertEqual(result["data"], "valid")
        self.assertEqual(result["loading"][2]["product"]["status"], "invalid")

    def test_bound_but_contradictory_event_evidence_cannot_supply_stages(self):
        original = _loading_case(self.path)
        for fault in ("cycle", "identifier", "aircraft", "order", "duration", "gap", "feedback",
                      "negative", "boolean", "duplicate", "wrong_request", "wrong_end"):
            with self.subTest(fault=fault):
                events = deepcopy(original)
                product = events[2]["data"]["loading"]
                if fault == "cycle": events[2]["cycle"] = 1
                elif fault == "identifier": events[0]["data"]["id"] = "other"
                elif fault == "aircraft": product["aircraft"] = "other"
                elif fault == "order": events[1]["monotonic_usec"] += 15000
                elif fault == "duration": product["total_usec"] += 1
                elif fault == "gap": product["phases"][1]["started_usec"] += 1
                elif fault == "feedback": product["feedback_usec"] = 3000
                elif fault == "negative": product["phases"][0]["work_usec"] = -1
                elif fault == "boolean": product["phases"][0]["work_usec"] = True
                elif fault == "duplicate": events.insert(2, events[2])
                elif fault == "wrong_request": events[1]["monotonic_usec"] += 100
                elif fault == "wrong_end": events[5]["data"]["end_usec"] += 1
                _seal(self.path, events)
                result = report(self.path, write=False)["loading"][1]["product"]
                self.assertEqual(result["status"], "invalid")
                self.assertNotIn("stages", result)

    def test_missing_bad_or_failed_phases_do_not_pass_or_break_html(self):
        artifacts(self.path)
        runtime = read_json(self.path / "runtime.json")
        for wall in (None, "bad", True, -1, .0001, 5.1, 10**1000):
            with self.subTest(wall=wall):
                runtime["phases"][0]["wall_seconds"] = wall
                write_json(self.path / "runtime.json", runtime)
                result = report(self.path)
                self.assertEqual(result["data"], "ineligible")
                self.assertIsNone(result["loading"][0]["screen_target_met"])
        runtime["phases"][0].update(wall_seconds=.033, status="failed")
        write_json(self.path / "runtime.json", runtime)
        self.assertIsNone(report(self.path)["loading"][0]["screen_target_met"])

    def test_headless_evidence_is_functional_only(self):
        artifacts(self.path, rendered=False)
        result = report(self.path)
        self.assertEqual(result["data"], "valid")
        self.assertIsNone(result["loading"][0]["screen_target_met"])

    def test_valid_missed_screen_and_shifted_phase_bounds_are_distinct(self):
        frames = artifacts(self.path)
        replace_stream(self.path, frames, [2_500_000, 2_500_001], [0, 0])
        runtime = read_json(self.path / "runtime.json")
        runtime["phases"][0].update(end_usec=6_000_001, wall_seconds=5.000001)
        write_json(self.path / "runtime.json", runtime)
        self.assertIs(report(self.path)["loading"][0]["screen_target_met"], False)
        runtime["phases"][0].update(start_usec=4_000_000, end_usec=9_000_001)
        write_json(self.path / "runtime.json", runtime)
        result = report(self.path)
        self.assertEqual(result["data"], "ineligible")
        self.assertIsNone(result["loading"][0]["screen_target_met"])
