"""GOD-16. Synthetic clocks only. No engine or GPU required."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import analysis
import brief
import frame_pacing as pacing
import godtest
import test_tour_report
import tour_report
from runner import read_json, write_json
from test_diagnose import synthetic_case
from test_godtest import artifacts


class FramePacingTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.run = self.root / "case"

    def test_nearest_rank_and_tail_are_different(self):
        rates = pacing.rates([5000]*11 + [10000]*979 + [20000]*9 + [100000])
        self.assertEqual(rates["fps_min"], 10)
        self.assertEqual(rates["fps_max"], 200)
        self.assertEqual(rates["fps_p99"], 200)
        self.assertEqual(rates["fps_99_floor"], 100)
        self.assertAlmostEqual(rates["fps_mean"], 1000 / 10.125)
        self.assertAlmostEqual(rates["fps_1pct_low"], 1000 / 28)
        self.assertEqual(rates["fps_01pct_low"], 10)
        self.assertEqual(rates["low_01pct_status"], "available")
        self.assertEqual(pacing.rates([5000]*999)["low_01pct_status"], "short_sample")

    def test_consecutive_peaks_across_chunks_and_attribution(self):
        synthetic_case(self.run, [10000]*36 + [30000, 60000, 20000] + [10000]*100)
        result = analysis.report(self.run)
        data = result["frame_pacing"]
        row, = data["phases"]
        self.assertEqual([row[k] for k in pacing.COUNTS], [1, 3, 1, 1])
        event, = row["peaks"]
        self.assertEqual((event["first_frame"], event["peak_frame"], event["last_frame"]), (36, 37, 38))
        self.assertEqual(event["at_s"], .45)
        self.assertEqual(event["baseline_ms"], 10)
        self.assertEqual(event["split"]["component"], "render")
        self.assertEqual(event["split"]["increase_ms"], 50)
        self.assertIn([37, 60], row["timeline"])
        self.assertLessEqual(len(row["timeline"]), pacing.BINS)
        self.assertIn("render +50.00 ms", (self.run / "report.html").read_text())
        summary = brief.summarize(result)
        self.assertIn("ACTIVE", brief.render(summary, compact=True))
        self.assertIn("EPISODE", brief.render(summary))
        self.assertNotIn("timeline", json.dumps(summary["frame_pacing"]))

    def test_constant_over_budget_and_exact_thresholds(self):
        synthetic_case(self.run, [40000]*100)
        result = analysis.report(self.run, write=False)
        row = result["frame_pacing"]["active"]
        self.assertEqual([row[k] for k in pacing.COUNTS], [100, 0, 0, 0])
        self.assertNotIn("HITCHES", brief.render(brief.summarize(result)))
        collector = pacing.Collector()
        for i, wall in enumerate([6000]*8 + [10000, 10001]):
            collector.add(0, i, wall, 0, {}, 0)
        self.assertEqual(collector.phases[0]["stutter_frames"], 1)

    def test_pooled_pilot_samples_reset_history_and_exclude_loading(self):
        collector = pacing.Collector()
        phases = []
        t = frame = 0
        for i, (name, walls) in enumerate([("takeoff", [10000]*8 + [15000, 50000]),
                                           ("recover", [60000, 30000]), ("loading", [900000])]):
            start = t
            for wall in walls:
                t += wall
                collector.add(i, frame, wall, t, {}, 0)
                frame += 1
            collector.before_sort(i, walls)
            phases.append(dict(index=i, id=str(i), name=name, requested=True, status="complete",
                               start_usec=start, end_usec=t, pacing=dict(pacing.rates(sorted(walls)),
                               first_end_usec=start+walls[0], last_end_usec=t)))
        data = collector.summary(dict(data="valid", rendered=True, phases=phases))
        self.assertAlmostEqual(data["active"]["fps_mean"], 12000 / 235)
        self.assertEqual([data["active"][k] for k in pacing.COUNTS], [2, 1, 1, 2])
        self.assertIsNone(data["phases"][1]["peaks"][0]["baseline_ms"])
        self.assertEqual(data["phases"][1]["peaks"][0]["split"]["status"], "unavailable")

    def test_inconsistent_split_never_attributes_peak(self):
        synthetic_case(self.run, [10000, 10000, 60000] + [10000]*100, invalid_partition=True)
        phase, = analysis.report(self.run, write=False)["frame_pacing"]["phases"]
        self.assertEqual(phase["peaks"][0]["split"], {"status": "unavailable"})

    def test_bound_retained_peaks_and_escape_html(self):
        synthetic_case(self.run, ([10000]*10 + [30000])*30)
        data = analysis.report(self.run, write=False)["frame_pacing"]
        phase, = data["phases"]
        self.assertEqual(phase["episodes"], 30)
        self.assertEqual(len(phase["peaks"]), pacing.MAX_PEAKS)
        phase["phase"] = "<script>"
        self.assertNotIn("<script>", pacing.section(data))

    def test_capture_costs_survive_without_a_draw_match(self):
        samples = [dict(capture=dict(method=method, start_usec=10000, ready_usec=15000, submit_usec=submit,
                                     bytes=1024, encode_usec=33000, store_usec=2000))
                   for method, submit in (("rd_worker", 100), ("image_worker", 5100))]
        row = {}
        pacing._match_captures(row, samples, None)
        self.assertNotIn("after_capture_peaks", row)
        costs = row["captures"]
        self.assertEqual(costs["bytes"], 2048)
        self.assertEqual(costs["submit"], {"median_ms": 2.6, "max_ms": 5.1})
        self.assertEqual(costs["ready"]["max_ms"], 5)
        self.assertIn("2 JPEGs · 1 async", pacing._capture_cost(costs))

        for i, sample in enumerate(samples):
            sample.update(frame=i+1, shot="bank" if i == 0 else "club")
        event = dict(render_frames_drawn=5, render_interval_draws=1, end_usec=17000,
                     peak_ms=5, split={"status": "measured"})
        row["peaks"] = [event, dict(event, end_usec=20000)]
        pacing._match_captures(row, samples, dict(render_thread_source="rendering_server_main_thread",
                                                separate_render_thread=False))
        self.assertEqual(event["readback_ready"], ["bank"])
        self.assertNotIn("after_capture", event)
        self.assertNotIn("readback_ready", row["peaks"][1])

    def test_match_only_the_next_single_engine_draw(self):
        row = dict(peaks=[dict(render_frames_drawn=501, render_interval_draws=1, peak_frame=43),
                          dict(render_frames_drawn=502, render_interval_draws=2, peak_frame=44),
                          dict(render_frames_drawn=500, render_interval_draws=1, peak_frame=501)])
        for event in row["peaks"]:
            event["split"] = {"status": "measured"}
        samples = [dict(frame=500, shot="bank"), dict(frame=501, shot="left")]
        probe = dict(render_thread_source="rendering_server_main_thread", separate_render_thread=False)
        for unsupported in (None, {}, dict(probe, separate_render_thread=True)):
            pacing._match_captures(row, samples, unsupported)
            self.assertNotIn("after_capture_peaks", row)
        pacing._match_captures(row, samples, probe)
        self.assertEqual(row["peaks"][0]["after_capture"], "bank")
        self.assertEqual(row["after_capture_peaks"], 1)

    def test_transition_does_not_pollute_active_or_remove_endpoint_evidence(self):
        synthetic_case(self.run, [150000] + [10000]*100)
        runtime = read_json(self.run / "runtime.json")
        runtime["phases"][0]["start_usec"] += 140000
        runtime["phases"][0]["wall_seconds"] -= .14
        write_json(self.run / "runtime.json", runtime)
        result = analysis.report(self.run, write=False)
        data = result["frame_pacing"]
        self.assertEqual(result["phases"][0]["frame_ms"]["max"], 150)
        self.assertEqual(data["transitions"][0]["ms"], 150)
        transition = data["pilot_transition"]
        self.assertEqual(transition["after_start_ms"], 10)
        self.assertEqual(transition["ticks"], 3)
        self.assertEqual(transition["parts_ms"]["physics"], 3)
        self.assertEqual(transition["parts_ms"]["render"], 147)
        self.assertEqual(pacing.compact(data)["pilot_transition"], transition)
        self.assertIn("PILOT IN 150.00 ms", brief.render(brief.summarize(result)))
        self.assertIn("10.00 ms after phase start", pacing.section(data))
        self.assertEqual(data["active"]["max_ms"], 10)
        self.assertEqual(data["active"]["episodes"], 0)
        self.assertEqual(data["phases"][0]["timeline"][0], [1, 10])

    def test_only_pilot_transitions_qualify_even_without_a_partition(self):
        phases = [dict(index=i, requested=True, name=name, status="complete",
                       start_usec=1000000, end_usec=1020000,
                       pacing=dict(first_end_usec=1010000, last_end_usec=1020000))
                  for i, name in enumerate(("loading", "recover", "roll"))]
        collector = pacing.Collector(phases)
        for i, wall in enumerate((200000, 53000, 22000)):
            collector.add(i, 2*i, wall, 1010000, {}, 0)
            collector.add(i, 2*i+1, 10000, 1020000, {}, 0)
            collector.before_sort(i, [wall, 10000])
            collector.samples[i].sort()
        data = collector.summary(dict(data="valid", rendered=True, phases=phases))
        self.assertEqual(data["pilot_transition"]["phase"], "recover")
        self.assertNotIn("parts_ms", data["pilot_transition"])
        self.assertNotIn("physics", next(pacing.lines(data)))
        self.assertEqual(data["active"]["frames"], 2)
        self.assertEqual(data["active"]["stall_frames"], 0)
        data["pilot_transition"] = data["transitions"][-1]
        self.assertFalse(any("PILOT IN" in line for line in pacing.lines(data)))
        self.assertTrue(any("PILOT IN" in line for line in pacing.lines(data, detailed=True)))

    def test_startup_peak_remains_visible_in_brief(self):
        synthetic_case(self.run, [10000]*10 + [80000])
        case = analysis.report(self.run, write=False)
        data = case["frame_pacing"]
        data["phases"][0].update(active=False, phase="startup")
        for active in (None, dict(data["active"], episodes=0, stutter_frames=0, stall_frames=0)):
            data["active"] = active
            self.assertIn("OTHER    startup  stutter + stall #10", brief.render(brief.summarize(case)))

    def test_headless_corrupt_and_unbound(self):
        artifacts(self.run, rendered=False)
        self.assertEqual(analysis.report(self.run, write=False)["frame_pacing"]["status"], "unavailable")
        self.run = self.root / "rendered"
        synthetic_case(self.run)
        runtime = read_json(self.run / "runtime.json")
        runtime["phases"][0]["start_usec"] += 100000
        runtime["phases"][0]["wall_seconds"] -= .1
        write_json(self.run / "runtime.json", runtime)
        data = analysis.report(self.run, write=False)["frame_pacing"]
        self.assertIsNone(data["active"])
        self.assertEqual(data["status"], "partial")
        with (self.run / "frametimes.json.frames.jsonl").open("ab") as handle:
            handle.write(b" ")
        self.assertEqual(analysis.report(self.run, write=False)["frame_pacing"], {"status": "unavailable"})

    def test_tour_keeps_offline_and_live_detector_separate(self):
        suite, _ = test_tour_report.fixture(self.root)
        case = tour_report.report_tour(suite)["cases"][0]
        self.assertEqual(case["phases"][0]["fps_min"], 50)
        self.assertEqual(case["frame_pacing"]["active"]["episodes"], 0)
        self.assertEqual(case["watch"]["stall_frames"], 1)
        self.assertIn("99% floor", (suite / "report.html").read_text())

    def test_latest_fps_cli_and_standalone_html(self):
        synthetic_case(self.run)
        dest = self.root / "review"
        output = io.StringIO()
        with patch.object(godtest, "list_runs", return_value=[{"path": str(self.run)}]), redirect_stdout(output):
            code = godtest.main(["fps", "--latest", "--fps", "120", "--json", "--out", str(dest)])
        self.assertEqual(code, 0)
        value = json.loads(output.getvalue())
        self.assertEqual(value, read_json(dest / "diagnosis.json"))
        self.assertEqual(value["fps"], 120)
        self.assertEqual(value["cases"][0]["frame_pacing"]["active"]["episodes"], 8)
        self.assertIn("99% floor", (dest / "diagnosis.html").read_text())
        self.assertFalse((self.run / "report.json").exists())


if __name__ == "__main__":
    unittest.main()
