"""Reject partial, hidden and displaced tracks even with a valid sender."""
from contextlib import redirect_stdout
from io import StringIO
import json
import math
from pathlib import Path
import tempfile
import unittest

from impairment import (TRACE_FORMAT, capture, check_burst, check_circuit, check_crossing, check_dive, check_landing,
                        check_outage, check_roll, check_taxi, check_terminal, delivery_times, displayed_ticks,
                        compare_unshifted, regrade, report, series, rolls, rotation_report, save_motion, source_ages, start_report, timing_report,
                        admission_blackout, downlink_blackout, passing_radius, request_blackout, sensitivity_radius, timing_sensitivity)


class PathTests(unittest.TestCase):
    def test_admission_cut_follows_second_pilot_after_one_leg(self):
        log = "START 1 admitted 1 500000\nSTART 2 admitted 1 1000000\n"
        self.assertFalse(admission_blackout(.550, log))
        self.assertFalse(admission_blackout(1.049999, log))
        self.assertTrue(admission_blackout(1.050, log))
        self.assertTrue(admission_blackout(1.057999, log))
        self.assertFalse(admission_blackout(1.058, log))

    def test_outbound_loss_is_local_to_the_resuming_pilot(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            marker = directory / "pilot1" / "resume-start"
            marker.parent.mkdir()
            self.assertFalse(request_blackout(0, 1., directory))
            marker.write_text("1000000")
            self.assertFalse(request_blackout(2, 1., directory))
            self.assertFalse(request_blackout(0, .999999, directory))
            self.assertTrue(request_blackout(0, 1., directory))
            self.assertTrue(request_blackout(0, 1.007999, directory))
            self.assertFalse(request_blackout(0, 1.008, directory))

    def test_owner_outage_keeps_copy_and_other_downlink(self):
        log = "START 1 accepted 1 1000000\nSTART 1 copy 1 1010000\nSTART 2 accepted 1 1200000\n"
        self.assertFalse(downlink_blackout(1, .999999, log, "receipt-loss"))
        self.assertTrue(downlink_blackout(1, 1., log, "receipt-loss"))
        self.assertTrue(downlink_blackout(1, 1.007999, log, "receipt-loss"))
        self.assertFalse(downlink_blackout(1, 1.008, log, "receipt-loss"))
        self.assertFalse(downlink_blackout(1, 1.010, log, "receipt-loss"))
        self.assertFalse(downlink_blackout(3, 1., log, "receipt-loss"))
        self.assertTrue(downlink_blackout(3, 1.201, log, "receipt-loss"))

    def test_baseline_cut_follows_the_other_pilot(self):
        log = "START 1 accepted 1 1000000\nSTART 2 accepted 1 1200000\n"
        self.assertFalse(downlink_blackout(1, 1., log, "baseline-loss"))
        self.assertTrue(downlink_blackout(3, 1., log, "baseline-loss"))
        self.assertFalse(downlink_blackout(3, 1.008, log, "baseline-loss"))
        self.assertTrue(downlink_blackout(1, 1.201, log, "baseline-loss"))

    def test_opposing_asymmetry(self):
        for link, expected in enumerate((.070, .030, .030, .070)):
            self.assertAlmostEqual(delivery_times("asymmetric", link, 1, .050)[0], expected)

    def test_distinct_original_and_copy_schedules(self):
        for link in range(4):
            self.assertEqual(delivery_times("impaired", link, 5, .050), (.050,))
            self.assertEqual(delivery_times("duplicates", link, 5, .050), (.050, .125))
            self.assertGreater(delivery_times("duplicates", link, 9, .050)[0], .1)
            self.assertEqual(delivery_times("duplicates", link, 11, .050), (.050,))

    def test_burst_requires_new_samples_and_continuous_visibility(self):
        sender = dict(truth=[[950000], [1210000], [1260000]])
        viewer = dict(arrivals=[[1, 70000, 0, 0], [2, 330000, 0, 0], [3, 380000, 0, 0]],
                      view=[[now, 0, stamp, False, x, 0, 0, 0, 0, 0, 1, stamp, True]
                            for now, stamp, x in [(990000, 30000, 0), (1320000, 70000, 1),
                                                  (1500000, 330000, 2), (1550000, 380000, 3)]])
        self.assertEqual(check_burst(viewer, sender, 1000000), 500)
        viewer["view"][1][12] = False
        with self.assertRaisesRegex(RuntimeError, "Lost sight"):
            check_burst(viewer, sender, 1000000)
        viewer["view"][1][12] = True
        viewer["view"].pop()
        with self.assertRaisesRegex(RuntimeError, "Missing movement"):
            check_burst(viewer, sender, 1000000)


class CaptureTests(unittest.TestCase):
    def test_shared_origin_only_cancels_with_matching_worker_evidence(self):
        a = {"clock": dict(utc=True, stable_phase_us=0, max_mapping_error_us=210,
                           probe_radius_us=48000, slew_remaining_us=120),
             "view": [[1350, *([0]*12), 1000]]}
        b = {"clock": dict(utc=True, stable_phase_us=0, max_mapping_error_us=75,
                           probe_radius_us=52000, slew_remaining_us=175)}
        # Both client reads, larger of mapping error and slew on each end,
        # one presentation interval and one millisecond stamp rounding.
        self.assertEqual(sensitivity_radius(a, b, 200, 500), 2550 + 210 + 175 + 350)
        self.assertEqual(sensitivity_radius(a, b, 2000, 500), 2000 + 1525 + 175)
        self.assertEqual(sensitivity_radius(a, b, 400, 3000), 1025 + 210 + 350 + 3000)
        for phase in (-1, 1, 59999999):
            b["clock"]["stable_phase_us"] = phase
            self.assertEqual(sensitivity_radius(a, b, 0, 0), 5500 + 210 + 175 + 350)
        a["clock"]["stable_phase_us"] = -1
        b["clock"]["stable_phase_us"] = -1
        self.assertEqual(sensitivity_radius(a, b, 0, 0), 5500 + 210 + 175 + 350)
        del b["clock"]["stable_phase_us"], b["clock"]["max_mapping_error_us"]
        a["clock"]["stable_phase_us"] = 0
        self.assertEqual(sensitivity_radius(a, b, 0, 0), 5500 + 210 + 175 + 350)
        for update in (dict(stable_phase_us=0), dict(max_mapping_error_us=0),
                       dict(stable_phase_us=True, max_mapping_error_us=1),
                       dict(stable_phase_us=60000000, max_mapping_error_us=0),
                       dict(stable_phase_us=0, max_mapping_error_us=-1),
                       dict(stable_phase_us=0, max_mapping_error_us=0, utc=False)):
            with self.subTest(update=update), self.assertRaisesRegex(ValueError, "phase evidence"):
                sensitivity_radius(a, {"clock": {**b["clock"], **update}}, 0, 0)

    def test_sender_and_viewer_both_count_toward_uncertainty(self):
        self.assertEqual(sensitivity_radius({}, {}, 0, 22000), 22000)
        self.assertEqual(sensitivity_radius({}, {}, 12000, 21000), 33000)
        a = {"clock": dict(utc=True, probe_radius_us=48000, slew_remaining_us=125),
             "view": [[1350, *([0]*12), 1000]]}
        b = {"clock": dict(utc=True, probe_radius_us=52000, slew_remaining_us=175)}
        self.assertEqual(sensitivity_radius(a, b, 200, 500), 6150)
        self.assertEqual(sensitivity_radius(a, b, 8000, 2000), 11175)
        self.assertEqual(sensitivity_radius(a, b, 8000, 9000), 17000)
        for bad in [{}, {"clock": None}, {"clock": {**a["clock"], "utc": False}},
                    {"clock": {**a["clock"], "slew_remaining_us": -50}},
                    {"clock": {**a["clock"], "probe_radius_us": float("nan")}}]:
            with self.assertRaises(ValueError):
                sensitivity_radius(a, bad, 0, 0)

    def pair(self):
        def pilot():
            pose = [0, 0, 0, 0, 0, 0, 1]
            truth = [[1000000 + round(i*1e6/240), *pose, 0] for i in range(1, 241)]
            arrivals = [[i*12, i*50000, 1100000+i*50000, 1100000+i*50000] for i in range(1, 21)]
            view = []
            for t in range(0, 1100000, 10000):
                now = t + 1280000
                latest = min(1000000, (t+180000)//50000*50000)
                view.append([now, now-1000000, min(t, 1000000), False, *pose, latest, True, now, 0])
            return dict(truth=truth, arrivals=arrivals, view=view, initial=[0, 0], terminal=[240, 1000000, 2110000],
                        delay=280000, resume=1000000, confirmed_poll=1090000, first_sequence=2)

        events = [f"START {subject} {event}" for subject in (1, 2) for event in (
            "accepted 1 1040000", "applied 1 1080000", "incoming 2 1100000", "queued 2 1100000")]
        return dict(format=TRACE_FORMAT, mode="impaired", origin=1000000, relay=events,
                    blackout=None, pilots=[pilot(), pilot()])

    def test_series_regrades_every_pass_and_rejects_spliced_tracks(self):
        with tempfile.TemporaryDirectory() as tmp, redirect_stdout(StringIO()) as log:
            root = Path(tmp)
            trace = self.pair()
            events = ["ORIGIN 1000000"]
            for number in range(1, 4):
                delta = number * 2000000
                if number == 1:
                    for event in trace["relay"]:
                        prefix, stamp = event.rsplit(" ", 1)
                        events.append(f"{prefix} {int(stamp)+delta}")
                for i, pilot in enumerate(self.pair()["pilots"], 1):
                    pilot.update(epoch=2*number, private="exclude")
                    pilot["resume"] += delta
                    pilot["confirmed_poll"] += delta
                    pilot["terminal"][1] += delta
                    pilot["terminal"][2] += delta
                    pilot["initial"][1] += delta
                    for row in pilot["truth"]:
                        row[0] += delta
                    for row in pilot["view"]:
                        for j in (0, 1, 2, 11, 13):
                            row[j] += delta
                    for row in pilot["arrivals"]:
                        for j in (1, 2, 3):
                            row[j] += delta
                    folder = root / f"pilot{i}"
                    folder.mkdir(exist_ok=True)
                    (folder / f"motion-{number}.json").write_text(json.dumps(pilot))
            (root / "relay.log").write_text("\n".join(events))
            self.assertTrue(series("impaired", 3, root, save=root))
            saved, = root.glob("mp-series-*")
            self.assertTrue(regrade(saved))
            middle = saved / "pass-2.json"
            self.assertNotIn("exclude", middle.read_text())
            data = json.loads(middle.read_bytes())
            for row in data["pilots"][1]["view"][20:60]:
                row[4] += .51
            middle.write_text(json.dumps(data))
            self.assertFalse(regrade(saved))
            self.assertIn("failed=[2]", log.getvalue())
            self.assertIn("Q5 threshold missed viewer=2", log.getvalue())
            self.assertIn("worst maneuver=impaired pass=2 viewer=2 position_m=0.5100", log.getvalue())
            self.assertEqual(log.getvalue().count("hold viewer=2"), 9)
            for field, value in (("epoch", 2), ("resume", 3000000)):
                middle.write_text(json.dumps({**data, "pilots": [
                    {**data["pilots"][0], field: value}, data["pilots"][1]]}))
                with self.assertRaisesRegex(ValueError, "overlapping"):
                    regrade(saved)
            middle.write_text(json.dumps({**data, "origin": 123}))
            with self.assertRaisesRegex(ValueError, "Changed room"):
                regrade(saved)
            middle.unlink()
            with self.assertRaisesRegex(ValueError, "Club series"):
                regrade(saved)

    def test_regrade_checks_both_viewers_when_one_misses(self):
        trace = self.pair()
        with redirect_stdout(StringIO()):
            self.assertTrue(report(trace))
        for row in trace["pilots"][0]["view"][20:60]:
            row[4] += .51
        with redirect_stdout(StringIO()) as output:
            self.assertFalse(report(trace))
        self.assertEqual(output.getvalue().count("Q5 threshold missed"), 1)
        self.assertIn("hold viewer=2", output.getvalue())

    def test_half_step_counts_toward_age_and_does_not_move_the_deadline(self):
        trace = self.pair()
        viewer = trace["pilots"][0]
        for row in viewer["view"]:
            target = row[1] - viewer["delay"]
            row.append(target - 2083 if target < 1000000 else target)
            row[2] = min(1000000, max(0, row[15]))
        with redirect_stdout(StringIO()) as output:
            self.assertTrue(report(trace))
        self.assertIn("p95_age_ms=282.1", output.getvalue())
        self.assertIn("held_with_bracket=0.00%", output.getvalue())
        # The playhead has coverage but the next sample misses the intended
        # deadline. A shift cannot excuse this even if no frame was held.
        for row in viewer["view"][:41]:
            row[1] += 1000
            row[15] += 1000
            row[2] = max(0, row[15])
            row[11] = math.ceil(row[15] / 50000) * 50000
        with redirect_stdout(StringIO()) as output:
            self.assertFalse(report(trace))
        self.assertIn("bracket_miss=8.00%", output.getvalue())
        viewer["view"][15][15] -= 1
        with redirect_stdout(StringIO()), self.assertRaisesRegex(RuntimeError, "Invalid interpolation"):
            report(trace)

    def test_matched_replay_only_changes_pose(self):
        viewer, sender = self.pair()["pilots"]
        ticks = [row[0] for row in sender["truth"]]
        def compare():
            return compare_unshifted(viewer, sender["truth"], ticks, 1000)
        self.assertIsNone(compare())
        for row in viewer["view"]:
            row.extend([row[2], .3, .4, 0, 0, 0, 0, 1])
        self.assertEqual(compare(), (.5, 0., .5, 0.))
        self.assertEqual(viewer["view"][50][4:7], [0, 0, 0])
        viewer["view"][30].pop()
        with self.assertRaisesRegex(RuntimeError, "Incomplete unshifted"):
            compare()

    def test_sender_uncertainty_alone_can_change_the_verdict(self):
        trace = self.pair()
        viewer, sender = trace["pilots"]
        for row in sender["truth"]:
            row[1] = (row[0] - sender["resume"]) * 30 / 1e6
        for row in viewer["view"]:
            row[4] = row[2] * 30 / 1e6
        with redirect_stdout(StringIO()):
            self.assertTrue(report(trace))
        # Keep a perfect viewer clock and every displayed pose unchanged.
        # A 20 ms capture error at 30 m/s exceeds the half-metre limit.
        viewer["arrivals"][0][1] += 20000
        with redirect_stdout(StringIO()) as output:
            self.assertFalse(report(trace))
        self.assertIn("timing sensitivity viewer=1 radius_us=20000", output.getvalue())
        self.assertEqual(output.getvalue().count("Q5 pose verdict sensitive"), 1)

    def test_missing_departure_does_not_shorten_scoring_window(self):
        trace = self.pair()
        viewer = trace["pilots"][0]
        viewer["view"] = viewer["view"][4:]
        with redirect_stdout(StringIO()) as output:
            self.assertFalse(report(trace))
        self.assertIn("missing_start_us=35833", output.getvalue())

    def test_late_resume_includes_real_held_frames(self):
        trace = self.pair()
        viewer = trace["pilots"][0]
        viewer["initial"] = [0, 0, 1315000, 4]
        trace["relay"][5] = "START 2 applied 1 1350000"
        for row in viewer["view"][:4]:
            row[2] = row[11] = 0
        # Six lost or premature datagrams leave the viewer waiting for sequence 8.
        viewer["arrivals"] = viewer["arrivals"][6:]
        viewer["first_sequence"] = 8
        trace["relay"].extend(["START 2 incoming 8 1400000", "START 2 queued 8 1400000"])
        for row in viewer["view"][4:17]:
            row[2] = row[11] = 0
        with redirect_stdout(StringIO()) as output:
            self.assertFalse(report(trace))
        self.assertIn("awaiting_resume_frames=3 missing_start_us=0", output.getvalue())
        self.assertIn("ticks=240 frames=100", output.getvalue())
        self.assertIn("missing_start=16 missing_later=0 frames=100", output.getvalue())
        self.assertEqual(output.getvalue().count("bracket_miss=16.00%"), 2)

    def test_only_scripted_measurements_survive(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "relay.log").write_text("PORT 12345\nORIGIN 40\nSTART 1 applied 1 123\n")
            (root / "outage-start").write_text("787")
            for name in ("pilot1", "pilot2"):
                directory = root / name
                directory.mkdir()
                (directory / "pilot.key").write_text("private")
                raw = dict(truth=[], view=[], arrivals=[], initial=[0, 0], terminal=[], delay=280000,
                           resume=10, confirmed_poll=20, first_sequence=2, identity="private",
                           clock=dict(utc=True, probe_radius_us=50000, slew_remaining_us=10, debug="private"))
                (directory / "motion.json").write_text(json.dumps(raw))
            trace = capture("outage", root)
            path = save_motion(trace, root)
            self.assertEqual(path.stat().st_mode & 0o077, 0)
            self.assertEqual(json.loads(path.read_bytes()), trace)
            self.assertEqual(trace["relay"], ["START 1 applied 1 123"])
            self.assertNotIn("private", path.read_text())
            self.assertEqual(trace["pilots"][0]["clock"],
                             dict(utc=True, probe_radius_us=50000, slew_remaining_us=10))
            self.assertEqual(trace["blackout"], 787)
            self.assertIsNone(capture("roll", root)["blackout"])
            self.assertNotEqual(path, save_motion(trace, root))
            for update in (dict(format="old"), dict(mode="unknown"), dict(pilots=[]), dict(blackout=None)):
                with self.subTest(update=update), self.assertRaises(ValueError):
                    report({**trace, **update})


class ResumeTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"resume": 500, "confirmed_poll": 700}
        self.viewer = {"first_sequence": 4, "arrivals": [[25, 100, 950, 960]]}
        self.relay = ["START 1 accepted 1 580", "START 1 incoming 2 740",
                      "START 1 applied 1 750", "START 1 incoming 3 760",
                      "START 1 queued 3 770", "START 1 incoming 4 800", "START 1 queued 4 850"]

    def test_coalesced_then_lost(self):
        trace = start_report(self.viewer, self.sender, 1, self.relay)
        self.assertEqual(trace, dict(accepted_us=80, owner_poll_us=200, viewer_applied_us=250,
                                     incoming="2@240", queued="3@270", received="4@450"))

    def test_wrong_subject(self):
        with self.assertRaisesRegex(RuntimeError, "transaction"):
            start_report(self.viewer, self.sender, 2, self.relay)

    def test_admission_must_be_acknowledged_before_first_batch(self):
        self.relay.append("START 2 admitted 1 400")
        with self.assertRaisesRegex(RuntimeError, "admission receipt"):
            start_report(self.viewer, self.sender, 1, self.relay, "admission-loss")
        self.relay.append("START 2 ready 1 771")
        with self.assertRaisesRegex(RuntimeError, "admission receipt"):
            start_report(self.viewer, self.sender, 1, self.relay, "admission-loss")
        self.relay[-1] = "START 2 ready 1 760"
        with self.assertRaisesRegex(RuntimeError, "uplink cut"):
            start_report(self.viewer, self.sender, 1, self.relay, "admission-loss")
        trace = start_report(self.viewer, self.sender, 1, self.relay)
        self.assertEqual(trace["viewer_admitted_us"], -100)
        self.assertEqual(trace["viewer_ready_us"], 260)
        self.relay.append(self.relay[-1])
        with self.assertRaisesRegex(RuntimeError, "Unexpected viewer admission"):
            start_report(self.viewer, self.sender, 1, self.relay)

    def test_baseline_loss_requires_viewer_installation_time(self):
        with self.assertRaisesRegex(RuntimeError, "baseline installation"):
            start_report(self.viewer, self.sender, 1, self.relay, "baseline-loss")
        self.viewer["initial"] = [0, 80, 700]
        trace = start_report(self.viewer, self.sender, 1, self.relay, "baseline-loss")
        self.assertEqual(trace["viewer_installed_us"], 200)

    def test_request_loss_requires_copy_and_stream_match(self):
        self.viewer["delay"] = 450
        def review():
            return start_report(self.viewer, self.sender, 1, self.relay, "request-loss")
        with self.assertRaisesRegex(RuntimeError, "No early resume"):
            review()
        self.relay.append("START 1 request 1 570")
        with self.assertRaisesRegex(RuntimeError, "No early resume"):
            review()
        self.relay[-1] = "START 1 recovered 1 570"
        with self.assertRaisesRegex(RuntimeError, "ordered resume match"):
            review()
        self.relay.insert(0, "START 1 matched 1 579")
        with self.assertRaisesRegex(RuntimeError, "ordered resume match"):
            review()
        self.relay[0] = "START 1 matched 1 682"
        self.assertEqual(review()["matched_us"], 182)
        self.assertEqual(review()["request_us"], 70)
        self.sender["enqueued"] = 571
        with self.assertRaisesRegex(RuntimeError, "enqueue timing"):
            review()
        self.sender["enqueued"] = 510
        self.assertEqual(review()["enqueued_us"], 10)
        self.viewer["delay"] -= 1
        with self.assertRaisesRegex(RuntimeError, "playback"):
            review()
        self.relay[-1] = "START 1 recovered 1 590"
        with self.assertRaisesRegex(RuntimeError, "request timing"):
            review()
        self.relay.append("START 1 request 1 570")
        with self.assertRaisesRegex(RuntimeError, "request timing"):
            review()

    def test_owner_loss_needs_early_movement_and_on_time_display(self):
        self.viewer["delay"] = 450
        self.viewer["initial"] = [0, 80, 700]
        self.sender["confirmed_poll"] = 850
        with self.assertRaisesRegex(RuntimeError, "ordered owner"):
            start_report(self.viewer, self.sender, 1, self.relay, "receipt-loss")
        self.relay.insert(1, "START 1 copy 1 600")
        trace = start_report(self.viewer, self.sender, 1, self.relay, "receipt-loss")
        self.assertEqual(trace["copy_queued_us"], 100)
        self.viewer["delay"] -= 1
        with self.assertRaisesRegex(RuntimeError, "playback"):
            start_report(self.viewer, self.sender, 1, self.relay, "receipt-loss")
        self.sender["confirmed_poll"] = 740
        with self.assertRaisesRegex(RuntimeError, "ordered owner"):
            start_report(self.viewer, self.sender, 1, self.relay, "receipt-loss")
        self.relay.append("START 1 copy 1 750")
        with self.assertRaisesRegex(RuntimeError, "Invalid resume copy"):
            start_report(self.viewer, self.sender, 1, self.relay)

    def test_before_baseline_receipt(self):
        self.relay[2] = "START 1 applied 1 780"
        with self.assertRaisesRegex(RuntimeError, "before"):
            start_report(self.viewer, self.sender, 1, self.relay)

    def test_return_path_can_lag_motion(self):
        self.viewer["initial"] = [0, 80, 790]
        self.relay[2] = "START 1 applied 1 990"
        trace = start_report(self.viewer, self.sender, 1, self.relay)
        self.assertEqual(trace["viewer_installed_us"], 290)
        self.assertEqual(trace["viewer_applied_us"], 490)
        self.assertEqual(trace["received"], "4@450")

    def test_cannot_use_motion_before_installation(self):
        self.viewer["initial"] = [0, 80, 960]
        self.relay[2] = "START 1 applied 1 990"
        with self.assertRaisesRegex(RuntimeError, "timing"):
            start_report(self.viewer, self.sender, 1, self.relay)

    def test_early_queue_still_needs_accepted_movement(self):
        self.viewer["initial"] = [0, 80, 700]
        self.relay[4] = "START 1 queued 3 755"
        with self.assertRaisesRegex(RuntimeError, "before"):
            start_report(self.viewer, self.sender, 1, self.relay)

    def test_unsent_sequence(self):
        self.viewer["first_sequence"] = 2
        with self.assertRaisesRegex(RuntimeError, "sequence"):
            start_report(self.viewer, self.sender, 1, self.relay)

    def test_trace_exhausted(self):
        self.viewer["first_sequence"] = 11
        trace = start_report(self.viewer, self.sender, 1, [self.relay[0], self.relay[2]])
        self.assertEqual(trace["queued"], "none")


class TimingTests(unittest.TestCase):
    def test_receipt_and_presentation_use_separate_clocks(self):
        sender = {"truth": [[1000], [3000]]}
        viewer = {"arrivals": [[2, 2004, 9000, 9200]],
                  "view": [[9270, 8205, *([0]*11), 9200, 500]]}
        self.assertEqual(timing_report(viewer, sender, 1000), dict(
            updates=1, max_stamp_error_us=4, max_poll_error_us=5, max_probe_spread_us=500,
            p95_to_worker_us=6000, p95_worker_to_poll_us=200, p95_poll_to_model_us=70))
        for row in ([3, 0, 0, 0], [2, 0, 2999, 9200], [2, 0, 9201, 9200]):
            with self.assertRaises(RuntimeError):
                timing_report({**viewer, "arrivals": [row]}, sender, 1000)
        viewer["view"][0][0] = 9199
        with self.assertRaisesRegex(RuntimeError, "before poll"):
            timing_report(viewer, sender, 1000)

    def test_window_includes_previous_tick_and_interior_extreme(self):
        ticks = [10, 20, 30, 40]
        truth = [[t, x, 0, 0, 0, 0, 0, 1] for t, x in zip(ticks, [5, 0, 9, 1])]
        truth[2][4:8] = [0, 0, 1, 0]
        view = [[125, 0, 0, False, 0, 0, 0, 0, 0, 0, 1]]
        self.assertEqual(timing_sensitivity(view, truth, ticks, 100, 0), (0, 0))
        self.assertEqual(timing_sensitivity(view, truth, ticks, 100, 15), (9, 180))
        self.assertEqual(passing_radius(view, truth, ticks, 100, 15), 4)
        # At exactly 20 the previous tick has already been superseded.
        truth[2][1] = .5
        truth[2][4:8] = [0, 0, 0, 1]
        self.assertEqual(passing_radius(view, truth, ticks, 100, 15), 5)
        truth[2][4:8] = [0, 0, 1, 0]
        self.assertEqual(passing_radius(view, truth, ticks, 100, 15), 4)
        view[0][0] = 120
        self.assertEqual(timing_sensitivity(view, truth, ticks, 100, 1), (5, 0))
        self.assertEqual(passing_radius(view, truth, ticks, 100, 15), 0)


class TaxiTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"truth": []}
        self.viewer = {"delay": 280_000, "view": []}
        for tick in range(481):
            now = round(tick * 1e6 / 240)
            pose = [tick / 60, .2, 0, 0, 0, 0, 1]
            self.sender["truth"].append([now, *pose, 0, 3])
            self.viewer["view"].append([now + 280_000, now, now, False, *pose, now, tick >= 120])

    def test_separating_from_common_start(self):
        distance, shown, speed, grounded = check_taxi(self.viewer, self.sender)
        self.assertEqual((distance, shown, grounded), (8, 6, 1))
        self.assertAlmostEqual(speed, 4)

    def test_wheels_lifted(self):
        for row in self.sender["truth"][100:150]:
            row[9] = 1
        with self.assertRaisesRegex(RuntimeError, "on wheels"):
            check_taxi(self.viewer, self.sender)

    def test_fast_excursion(self):
        self.sender["truth"][300][1] += 1
        with self.assertRaisesRegex(RuntimeError, "m/s"):
            check_taxi(self.viewer, self.sender)

    def test_floating_replica(self):
        self.viewer["view"][260][5] += .15
        with self.assertRaisesRegex(RuntimeError, "runway"):
            check_taxi(self.viewer, self.sender)

    def test_hidden_distance(self):
        for row in self.viewer["view"][:400]:
            row[12] = False
        with self.assertRaisesRegex(RuntimeError, "Incomplete"):
            check_taxi(self.viewer, self.sender)


class LandingTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"truth": []}
        self.viewer = {"delay": 280_000, "view": []}
        for i in range(1441):
            now = round(i * 1e6 / 240)
            height = max(0, min((i - 240) / 120, (1200 - i) / 320))
            pose = [i / 20 - 35, height + .24, -15, 0, 0, 0, 1]
            self.sender["truth"].append([now, *pose, 0, 0 if height else 3])
            self.viewer["view"].append([now + 280_000, now, now, False, *pose, now, True])

    def test_visible_touchdown(self):
        tick, east, speed, sink, error = check_landing(self.viewer, self.sender)
        self.assertEqual((tick, east, error), (1201, 25, 0))
        self.assertAlmostEqual(sink, .75)
        self.assertAlmostEqual(speed, math.hypot(12, .75))

    def test_unfinished_landing(self):
        self.sender["truth"] = self.sender["truth"][:1210]
        with self.assertRaisesRegex(RuntimeError, "rollout"):
            check_landing(self.viewer, self.sender)

    def test_high_sink(self):
        self.sender["truth"][1176][2] += .15
        with self.assertRaisesRegex(RuntimeError, "slow touchdown"):
            check_landing(self.viewer, self.sender)

    def test_touchdown_off_runway(self):
        self.sender["truth"][1200][3] = -23
        with self.assertRaisesRegex(RuntimeError, "bounds"):
            check_landing(self.viewer, self.sender)

    def test_missing_or_floating_airplane(self):
        row = self.viewer["view"][1200]
        for field, value in [(12, False), (3, True), (5, .4)]:
            old, row[field] = row[field], value
            with self.assertRaises(RuntimeError):
                check_landing(self.viewer, self.sender)
            row[field] = old
        del self.viewer["view"][1160:1240]
        with self.assertRaisesRegex(RuntimeError, "Lost view"):
            check_landing(self.viewer, self.sender)


class CrossingTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"truth": []}
        self.viewer = {"delay": 280_000, "view": [], "truth": []}
        for i in range(601):
            now = 10_000 * i
            x = (i - 400) * .15
            self.sender["truth"].append([now, 0, 28, x])
            self.viewer["truth"].append([now, x, 32, 0])
            self.viewer["view"].append([now, now, now, False, 0, 28, x - 4.2, 0, 0, 0, 1, now, True])

    def test_delayed_pass(self):
        gap, shown, angle, observed, shift = check_crossing(self.viewer, self.sender)
        self.assertEqual((gap, angle, observed, shift), (4, 90, 90, 140))
        self.assertAlmostEqual(shown, math.sqrt(16 + 2 * 2.1**2))

    def test_common_start_closer_than_pass(self):
        for i in range(250):
            self.sender["truth"][i][1:4] = self.viewer["truth"][i][1:4]
            self.viewer["view"][i][4:7] = self.viewer["truth"][i][1:4]
        self.test_delayed_pass()

    def test_missing_visible_pass(self):
        for row in self.viewer["view"][400:430]:
            row[12] = False
        with self.assertRaisesRegex(RuntimeError, "continuous"):
            check_crossing(self.viewer, self.sender)

    def test_hidden_instant(self):
        self.viewer["view"][413][12] = False
        with self.assertRaisesRegex(RuntimeError, "Hidden"):
            check_crossing(self.viewer, self.sender)

    def test_far_replica(self):
        for row in self.viewer["view"]:
            row[5] = 15
        with self.assertRaisesRegex(RuntimeError, "close pass"):
            check_crossing(self.viewer, self.sender)

    def test_opposite_headings(self):
        for row in self.sender["truth"]:
            row[1], row[3] = -row[3], 0
        with self.assertRaisesRegex(RuntimeError, "transverse"):
            check_crossing(self.viewer, self.sender)


class DiveTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"truth": [[round(t*1e6/240), 0, 30 - t/8, 0, 0, 0, 0, 1]
                                 for t in range(241)]}
        self.viewer = {"terminal": [241, 1_000_000, 1_140_000], "delay": 280_000, "view": []}
        for now in range(1_150_000, 1_900_000, 10_000):
            shown = min(now - 280_000, 1_000_000)
            self.viewer["view"].append([now, now, shown, False, 0, 30 - shown * 3e-5, 0,
                                        0, 0, 0, 1, 1_000_000, True])

    def test_complete_approach(self):
        self.assertEqual(check_dive(self.viewer, self.sender), (30, 30, 0, 0))

    def test_hold_can_repeat_latest_stamp(self):
        self.viewer["view"][0][0] = 1_130_000
        self.viewer["view"] = self.viewer["view"][:14]
        self.assertEqual(check_terminal(self.viewer, self.sender), (0, 0))

    def test_missing_tail_after_hold(self):
        self.viewer["view"] = self.viewer["view"][:13]
        with self.assertRaisesRegex(RuntimeError, "end of delayed"):
            check_terminal(self.viewer, self.sender)

    def test_early_jump(self):
        self.viewer["view"][0][2] = 1_000_000
        with self.assertRaisesRegex(RuntimeError, "ahead"):
            check_dive(self.viewer, self.sender)

    def test_unreliable_terminal(self):
        for field, value in [(2, 990_000), (3, True), (4, .01), (12, False)]:
            row = self.viewer["view"][-1]
            old, row[field] = row[field], value
            with self.assertRaises(RuntimeError):
                check_dive(self.viewer, self.sender)
            row[field] = old

    def test_missed_impact_tick(self):
        self.viewer["terminal"][0] -= 1
        with self.assertRaisesRegex(RuntimeError, "tick"):
            check_dive(self.viewer, self.sender)


class PresentationTests(unittest.TestCase):
    def setUp(self):
        # Deliberately different tick and wall-clock intervals. The held
        # endpoint repeats an observation at the same timestamp.
        self.track = dict(initial=[0, 1000], arrivals=[[12, 51000], [30, 101000]],
                          terminal=[30, 101000, 140000],
                          view=[[0, 0, stamp, *([0] * 8), latest, True, 150000] for stamp, latest in (
                              (1000, 1000), (26000, 51000), (51000, 51000), (51000, 51000),
                              (63500, 101000), (101000, 101000))])

    def test_capture_time_drives_playback(self):
        self.assertEqual(displayed_ticks(self.track), [0, 6, 12, 12, 16.5, 30])

    def test_initial_hold_counts_as_missing_motion_after_departure(self):
        self.track["initial"] = [0, 1000, 900000, 1]
        held = [850000, 350000, 500, False, *([0] * 7), 500, True, 849900]
        self.track["view"].insert(0, held)
        self.track["delay"] = 280000
        sender = dict(resume=500000, truth=[[500000 + 5000*i] for i in range(1, 31)])
        self.assertEqual(displayed_ticks(self.track), [0, 0, 6, 12, 12, 16.5, 30])
        self.assertEqual(source_ages(self.track, sender), (350., 350., 1, 1, 0))
        held[11] = 51000
        with self.assertRaisesRegex(RuntimeError, "hold"):
            displayed_ticks(self.track)

    def test_source_clock_uses_bracket_endpoints(self):
        # Two packets 50 ms apart on the viewer clock were produced 60 ms
        # apart. The target falls after the right bracket on the sender.
        sender = dict(resume=500000, truth=[[500000 + 5000*i] for i in range(1, 31)])
        self.track["delay"] = 280000
        self.track["view"] = self.track["view"][1:2]
        self.track["view"][0][0:2] = [850000, 306000]
        self.assertEqual(source_ages(self.track, sender), (320., 290., 1, 0, 1))

    def test_final_state_replaces_same_stamp(self):
        self.track["terminal"][0] = 31
        # A later reliable hold may correct a stamp already displayed.
        for row in self.track["view"][:-1]:
            row[13] = 130000
        self.assertEqual(displayed_ticks(self.track)[-2:], [16.5, 31])

    def test_missing_right_bracket(self):
        self.track["view"][1][11] = 30000
        with self.assertRaisesRegex(RuntimeError, "right bracket"):
            displayed_ticks(self.track)

    def test_reversed_display(self):
        self.track["view"][3][2] -= 1000
        with self.assertRaisesRegex(RuntimeError, "backwards"):
            displayed_ticks(self.track)

    def test_unusable_history(self):
        for replacement in (dict(initial=[]), dict(initial=[14, 1000]), dict(terminal=[29, 101000]),
                            dict(arrivals=[[12, 1000]]), dict(terminal=[31, 99000])):
            with self.subTest(replacement=replacement), self.assertRaises(RuntimeError):
                displayed_ticks({**self.track, **replacement})


class RollTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"truth": []}
        self.viewer = {"view": [], "delay": 280_000, "initial": [0, 0], "arrivals": []}
        for i in range(481):
            angle = math.tau * i / 240
            q = [0, 0, -math.sin(angle/2), math.cos(angle/2)]
            stamp = round(i * 1_000_000 / 240)
            self.sender["truth"].append([stamp, 0, 0, 0, *q, math.tau])
            self.viewer["view"].append([stamp + 280_000, stamp + 280_000, stamp, False,
                                        0, 0, 0, *q, stamp, True])
            if i:
                self.viewer["arrivals"].append([i, stamp, stamp, stamp])

    def test_frozen_model_between_fresh_frames(self):
        # Keep every frame visible and the final rotation correct. At this
        # roll rate 64 ticks lose less than half a turn, but the trial ceiling
        # would allow a hidden half-turn in the same simulated interval.
        view = self.viewer["view"]
        for row in view[11:74]:
            row[2] = view[10][2]
            row[7:11] = view[10][7:11]
        report = rotation_report(self.viewer, self.sender)
        self.assertEqual((report["ambiguous_steps"], report["max_display_step_ticks"]), (1, 64))
        with self.assertRaisesRegex(RuntimeError, "Unobserved"):
            check_roll(self.viewer, self.sender, 1)

    def test_reported_rates_cannot_mask_a_turn(self):
        self.sender["truth"][64][4:8] = self.sender["truth"][70][4:8]
        with self.assertRaisesRegex(RuntimeError, "envelope"):
            check_roll(self.viewer, self.sender, 1)

    def test_sign_independent(self):
        for row in self.viewer["view"][::2]:
            row[7:11] = [-v for v in row[7:11]]
        flown, shown, speed = check_roll(self.viewer, self.sender, 1)
        self.assertAlmostEqual(flown, 2)
        self.assertAlmostEqual(shown, flown)
        self.assertAlmostEqual(speed, math.tau)

    def test_vertical_pitch(self):
        path = [[math.sin(i/100), 0, 0, math.cos(i/100)] for i in range(101)]
        self.assertEqual(rolls(path), [0.] * len(path))
        # Pitch 90 degrees followed by a full roll about the airplane's nose.
        c = math.sqrt(.5)
        vertical = [[c*math.cos(t), c*math.sin(t), -c*math.sin(t), c*math.cos(t)]
                    for t in (i * math.pi / 100 for i in range(101))]
        self.assertAlmostEqual(rolls(vertical)[-1], math.tau)

    def test_hidden_whole_turn_with_matching_endpoint(self):
        for row in self.viewer["view"][:240]:
            row[7:11] = [0, 0, 0, 1]
        with self.assertRaisesRegex(RuntimeError, "Lost roll"):
            check_roll(self.viewer, self.sender, 1)

    def test_hidden_inversion(self):
        for row in self.viewer["view"][:240]:
            row[12] = abs(row[9]) < .8
        with self.assertRaisesRegex(RuntimeError, "inverted"):
            check_roll(self.viewer, self.sender, 1)

    def test_sparse_view(self):
        # Keep a fresh upside-down frame in each turn but skip a whole turn
        # of simulated time between them (one truth record per 240 Hz tick).
        for row in self.viewer["view"][130:370]:
            row[3] = True
        with self.assertRaisesRegex(RuntimeError, "Unobserved"):
            check_roll(self.viewer, self.sender, 1)

    def test_wrong_direction(self):
        with self.assertRaisesRegex(RuntimeError, "Incomplete"):
            check_roll(self.viewer, self.sender, -1)

    def test_ambiguous_or_invalid(self):
        for q in ([0, 0, 1, 0], [0, 0, 0, 0], [0, math.nan, 0, 1]):
            with self.assertRaises(RuntimeError):
                rolls([[0, 0, 0, 1], q])
        self.sender["truth"][3][8] = 12.1
        with self.assertRaisesRegex(RuntimeError, "envelope"):
            check_roll(self.viewer, self.sender, 1)


class OutageTests(unittest.TestCase):
    def setUp(self):
        def sample(ms, shown, x, stale=False, visible=True):
            return [ms*1000, ms*1000, shown*1000, stale, x, 0, 0, 0, 0, 0, 1, shown*1000, visible]
        self.viewer = {"view": [sample(900, 620, 5), sample(1600, 950, 10, True),
                                sample(1950, 950, 10, True, False), sample(2320, 2040, 20),
                                sample(2550, 2270, 25)]}

    def test_recovers(self):
        self.assertEqual(check_outage(self.viewer, 1_000_000), (950, 1320))

    def test_never_hidden(self):
        self.viewer["view"][2][12] = True
        with self.assertRaises(RuntimeError):
            check_outage(self.viewer, 1_000_000)

    def test_moving_stale(self):
        self.viewer["view"][1][4] += .1
        with self.assertRaises(RuntimeError):
            check_outage(self.viewer, 1_000_000)

    def test_revived_without_new_motion(self):
        self.viewer["view"][-1][4] = 20
        with self.assertRaises(RuntimeError):
            check_outage(self.viewer, 1_000_000)


class CircuitTests(unittest.TestCase):
    def setUp(self):
        self.sender = {"truth": [[0, 0, 0, 0]]}
        self.viewer = {"view": [], "delay": 280_000}
        for i in range(211):
            timestamp = 7_000_000 + i * 100_000
            angle = math.tau * i / 190
            position = [40 * math.cos(angle), 30, -40 * math.sin(angle)]
            self.sender["truth"].append([timestamp, *position])
            self.viewer["view"].append([timestamp + 280_000, 0, 0, False, *position, 0, 0, 0, 1, 0, True])

    def test_complete(self):
        flown, shown, frames = check_circuit(self.viewer, self.sender)
        self.assertAlmostEqual(flown, 210 / 190)
        self.assertAlmostEqual(shown, flown)
        self.assertEqual(frames, 211)

    def test_incomplete(self):
        for row in self.viewer["view"][150:]:
            row[4:7] = self.viewer["view"][149][4:7]
        with self.assertRaises(RuntimeError):
            check_circuit(self.viewer, self.sender)

    def test_hidden_or_stale(self):
        for flag in (3, 12):
            with self.subTest(flag=flag):
                for row in self.viewer["view"][50:61]:
                    row[3], row[12] = flag == 3, flag != 12
                with self.assertRaises(RuntimeError):
                    check_circuit(self.viewer, self.sender)

    def test_shifted(self):
        for row in self.viewer["view"]:
            row[4] += 95
        with self.assertRaises(RuntimeError):
            check_circuit(self.viewer, self.sender)

    def test_reversed(self):
        for row in self.viewer["view"]:
            row[6] *= -1
        with self.assertRaises(RuntimeError):
            check_circuit(self.viewer, self.sender)

    def test_missing_departure(self):
        for row in self.viewer["view"]:
            row[5] = 0
        with self.assertRaises(RuntimeError):
            check_circuit(self.viewer, self.sender)


if __name__ == "__main__":
    unittest.main()
