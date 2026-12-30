"""Synthetic Club draws and guarded receipts. No GPU required."""
from copy import deepcopy
from datetime import datetime, timedelta
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import club_compare as club
import club_cost as cost
import club_pass_cost as passes
import club_sustained_cost as sustained
from test_club_compare import fixture


def flights():
    reports = fixture(approach=True)[2:]
    for i, r in enumerate(reports):
        r["arguments"].extend(["--physics-backend=native", "--time-of-day=12:00", "--weather=calm"])
        r.update(samples=[], holds=[], tape_sha256=hashlib.sha256(r["arm"].encode()).hexdigest())
        if i:
            r["admission"]["profile"] = club.PROFILE.copy()
        timing = dict(warmup_us=10_000_000, submission_span_us=14_000_000,
                      cache_deferred_first=True, cache_deferred_last=True, intervals=[])
        r["timing"] = timing
        for j, draw in enumerate(r["draws"]):
            draw["terms"] = dict(enabled=bool(i), active=bool(i), engine_scene=bool(i),
                                 engine_shadow_ownership=bool(i), pending_builds=0, debug_flags=0, frame_index=0,
                                 tlas_instances=i, light_count=0, lights_matched=0)
            draw["terms"].update(club.FULL if i else club.OFF)
            start = 1 + 16_666_667 * j
            # Alternating slow frames give a nonzero paired p95 even though
            # subtracting the two independent p95s would give zero.
            duration = 4_000_000 if j % 2 == i else 6_000_000
            timing["intervals"].append(dict(tick=draw["tick"], frame=100 + i + j,
                                             begin_ns=start, end_ns=start + duration))
    return reports


def ambient_flights():
    off, high = flights()
    off.update(matched=0, source_sha256="")
    high.update(source_sha256=off["tape_sha256"])
    half = deepcopy(high)
    for draw, stamp in zip(half["draws"], half["timing"]["intervals"]):
        draw["terms"]["ambient_strength"] = 0.5
        stamp["end_ns"] = stamp["begin_ns"] + 5_000_000
    reports = [off, high, half]
    for label, report in zip(club.LIGHT_TRIALS, reports):
        report.update(light_trial=label, directional_fill=False, sky_reflections=True)
    return reports


def write_runs(tmp, reports):
    folders = []
    for i, r in enumerate(reports):
        folder = Path(tmp) / str(i)
        folder.mkdir()
        folders.append(folder)
        (folder / "flight.orfl").write_bytes(r["arm"].encode())
        (folder / "result.json").write_text(json.dumps(r))
        receipt = dict(engine_sha256=r["engine_sha256"], engine_exit=0, stop_reason="completed",
                       started_utc=f"2026-12-20T00:0{i}:00Z", duration_s=30, gpu_temp_peak_c=70,
                       driver="driver", gpu="GPU", script="/dir/club_flight_probe.gd",
                       extra_arguments="--single-window --disable-vsync --max-fps 60")
        (folder / "receipt.json").write_text(json.dumps(receipt))
    return folders


class SustainedCost(unittest.TestCase):
    def setUp(self):
        self.identity = dict(exe=dict(sha256="a" * 64), dll=dict(sha256="b" * 64))
        self.off, self.full = flights()
        for i, r in enumerate((self.off, self.full)):
            r.update(arguments=sustained.ARGS.copy(), ticks=14400, frames=3601, pilot_seed=20261021,
                     engine_sha256="a" * 64, distance_m=1100, clearance_m=25,
                     inputs_sha256="1" * 64, states_sha256="2" * 64, poses_sha256="3" * 64)
            r["backend"]["identity"]["binary_sha256"] = "b" * 64
            r["draws"] = [r["draws"][0], r["draws"][-1]]
            for tick, draw in zip((0, 14400), r["draws"], strict=True):
                draw.update(tick=tick, view="chase", clock=tick / 240, support=False)
            if i:
                r["draws"][1]["count"] = r["draws"][0]["count"] + 3601
            stamps = []
            for j, tick in enumerate(sustained.DRAWS):
                start = 1 + j * 16_666_667
                duration = 4_000_000 if j % 2 == i else 6_000_000
                stamps.append(dict(tick=tick, frame=100 + j, begin_ns=start, end_ns=start + duration))
            r["timing"].update(intervals=stamps, submission_span_us=60_000_000)

    def test_pair(self):
        result = sustained.compare(self.off, self.full, self.identity)
        self.assertEqual(result["pairs"], 3601)
        self.assertEqual(result["full_minus_off_ms"]["p95"], 2)
        self.assertEqual(result["over_2_5_ms_windows"], [])
        self.assertEqual(result["preset_decision"], "inconclusive")

    def test_120_cap_keeps_the_complete_circuit(self):
        for arm in (self.off, self.full):
            arm.update(frames=7201, step_ticks=2)
            arm["timing"]["intervals"] = [
                dict(tick=tick, frame=100 + j, begin_ns=1 + j * 8_333_333,
                     end_ns=4_000_001 + j * 8_333_333 + (j if arm is self.full else 0))
                for j, tick in enumerate(range(0, 14401, 2))]
        self.full["draws"][1]["count"] += 3600
        pair = sustained.compare(self.off, self.full, self.identity, cap=120)
        self.assertEqual(pair["pairs"], 7201)
        self.assertEqual(pair["full_minus_off_ms"]["max_tick"], 14400)
        with self.assertRaises(ValueError):
            sustained.compare(self.off, self.full, self.identity)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name, report in (("off", self.off), ("full", self.full)):
                (root / name).mkdir()
                (root / name / "result.json").write_text(json.dumps(report))
            (root / "identity.json").write_text(json.dumps(self.identity))
            with patch.object(sys, "argv", ["reader", tmp, "--cap", "120", "--live", tmp]), \
                    patch.object(sustained, "gpu_receipts", return_value={}), \
                    patch.object(sustained, "live", side_effect=[{"arm": "off"}, {"arm": "full"}]), \
                    patch.object(sustained, "check_live_group") as check, patch("builtins.print"):
                sustained.main()
                check.assert_called_once_with({"arm": "off"}, {"arm": "full"}, None)
        self.full["timing"]["submission_span_us"] = 30_000_000
        with self.assertRaises(ValueError):
            sustained.compare(self.off, self.full, self.identity, cap=120)

    def test_medium_requires_the_actual_preset_on_both_arms(self):
        for arm in (self.off, self.full):
            arm["admission"]["requested"]["ray_tracing_quality"] = "medium"
        self.full["admission"].update(effective_quality="medium",
                                      profile=dict(sustained.PROFILE, samples=8, ambient_range_m=3))
        for draw in self.full["draws"]:
            draw.update(rays=[8, 4, 1], terms=dict(draw["terms"], ambient_range=3))
        pair = sustained.compare(self.off, self.full, self.identity, quality="medium")
        self.assertEqual(pair["pairs"], 3601)
        with self.assertRaises(ValueError):
            sustained.compare(self.off, self.full, self.identity)
        for obj, changes in [(self.off["admission"]["requested"], {"ray_tracing_quality": "high"}),
                             (self.full["draws"][0], {"rays": [16, 4, 1]}),
                             (self.full["draws"][-1]["terms"], {"ambient_range": 5})]:
            with patch.dict(obj, changes), self.assertRaises(ValueError):
                sustained.compare(self.off, self.full, self.identity, quality="medium")

    def test_pass_profile_requires_matching_gpu_boundaries_and_actual_rays(self):
        stages = [dict(tick=s["tick"], frame=s["frame"], club_pre=s["begin_ns"] + 1_000_000,
                       club_post=s["end_ns"] - 500_000) for s in self.full["timing"]["intervals"]]
        for mark in stages:
            start = mark["club_pre"] - 1_000_000
            mark[passes.SCENE] = start + 200_000
            mark["Render 3D Scene"] = start + 500_000
            mark["Render Opaque Pass"] = start + 1_500_000
        self.full["passes"] = dict(arm="no_ambient", stages=stages)
        with self.assertRaisesRegex(ValueError, "instrumented"):
            sustained.compare(self.off, self.full, self.identity)
        with self.assertRaisesRegex(ValueError, "engine status"):
            passes.stages(self.full, "fast_ambient", self.identity)
        for draw in self.full["draws"]:
            draw["rays"] = [16, 0, 1]
            draw["terms"]["ambient_samples"] = 0
        parts = passes.stages(self.full, "fast_ambient", self.identity)
        self.assertEqual(parts["opaque"][0], 4_000_000)
        self.assertEqual(sum(parts[k][0] for k in passes.INTERVALS), parts["root"][0])
        self.assertEqual(passes.summary(parts)["scene"]["burst"], .5)
        self.assertEqual(passes.compare(parts, parts)["root"]["p95"], 0)
        for invalid in (dict(tick=1), dict(frame=4), dict(club_pre=0), dict(club_post=6_000_001),
                        dict(club_post=100), {passes.SCENE: 0}, dict(duplicate_mark=True)):
            with patch.dict(stages[0], invalid), self.assertRaisesRegex(ValueError, "boundaries"):
                passes.stages(self.full, "fast_ambient", self.identity)

    def test_alternating_pairs_check_each_p95_order_and_shared_tape(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(sustained, "gpu_receipts"), \
                patch.object(sustained, "clock_context", return_value={"driver": "621.40"}):
            root = Path(tmp)
            identity = dict(self.identity, build=dict(dirty=False), omitted=[])
            for index, name in enumerate(("one", "two", "three")):
                folder = root / name
                folder.mkdir()
                (folder / "identity.json").write_text(json.dumps(identity))
                for j, (mode, source) in enumerate((("full", self.full), ("off", self.off))):
                    (folder / mode).mkdir()
                    start = 1 + 200 * index + 90 * (j if index != 1 else 1 - j)
                    report = dict(source, start=start, end=start + 60)
                    (folder / mode / "result.json").write_text(json.dumps(report))
            self.assertTrue(sustained.alternating_pairs(root, 0)["within_gpu_budget"])
            (root / "one").rename(root / "replacement")
            self.assertEqual(sustained.alternating_pairs(root, 0)["pairs"][0]["name"], "replacement")
            with patch.object(sustained, "clock_context", return_value={
                    "driver": "621.40", "power": {"display_flags": ["Disabled", "Enabled"]}}):
                with self.assertRaisesRegex(ValueError, "inactive display"):
                    sustained.alternating_pairs(root, 0, power=True)
            path = root / "three/full/result.json"
            last = json.loads(path.read_text())
            for draw in last["timing"]["intervals"]:
                draw["end_ns"] += 600_000
            path.write_text(json.dumps(last))
            result = sustained.alternating_pairs(root, 0)
            self.assertEqual(result["paired_p95_ms"], [2, 2, 2.6])
            self.assertFalse(result["within_gpu_budget"])
            self.assertEqual(result["adjacent_absolute_change_ms"]["off"]["p95"], 0)
            self.assertEqual(result["adjacent_absolute_change_ms"]["full"]["p95"], .6)
            path.write_text(json.dumps(dict(last, start=601, end=661)))
            with self.assertRaisesRegex(ValueError, "alternating"):
                sustained.alternating_pairs(root, 0)
            path.write_text(json.dumps(last))
            for mode in ("off", "full"):
                path = root / "three" / mode / "result.json"
                arm = json.loads(path.read_text())
                path.write_text(json.dumps(dict(arm, poses_sha256="f" * 64)))
            with self.assertRaisesRegex(ValueError, "poses_sha256"):
                sustained.alternating_pairs(root, 0)

    def test_unchanged_off_repeat_measures_both_directions(self):
        identity = dict(self.identity, build=dict(dirty=False), omitted=[])
        self.off.update(start=10, end=70)
        repeat = deepcopy(self.off)
        repeat.update(start=80, end=140)
        self.full.update(start=150, end=210)
        # A faster second Off run can inflate the measured Full delta.
        for stamp in repeat["timing"]["intervals"]:
            stamp["end_ns"] -= 500_000
        result = sustained.repeat_control(self.off, repeat, self.full, identity)
        self.assertEqual(result["pairs"], 3601)
        self.assertEqual(result["repeat_minus_off_ms"]["p95"], -.5)
        self.assertEqual(result["absolute_change_ms"]["p95"], .5)
        self.assertEqual(result["full_minus_repeat_ms"]["p95"], 2.5)
        self.assertEqual(result["over_2_5_ms_against_both"], [])
        self.full["timing"]["intervals"][0]["end_ns"] += 1_000_000
        self.full["timing"]["intervals"][2]["end_ns"] += 250_000
        shared = sustained.repeat_control(self.off, repeat, self.full, identity)["over_2_5_ms_against_both"]
        self.assertEqual(shared, [dict(first_tick=0, last_tick=0, draws=1, peak_tick=0, peak_ms=3)])
        for broken in (dict(repeat, start=69), dict(repeat, poses_sha256="f" * 64)):
            with self.assertRaises(ValueError):
                sustained.repeat_control(self.off, broken, self.full, identity)
        with self.assertRaisesRegex(ValueError, "complete"):
            sustained.repeat_control(self.off, repeat, self.full, dict(identity, omitted=["art"]))

    def test_official_off_requires_a_distinct_build_and_the_same_flight(self):
        with patch.object(sys, "path", [str(Path(__file__).resolve().parents[4]), *sys.path]):
            from tools.graphics.raytracing import package_windows as windows
        pins = (windows.HERE / "patches.sha256").read_text().splitlines()
        pair = dict(variant="windows-rt", schema=1, godot_commit=windows.PIN, scons_args=windows.OPTIONS,
                    patches=[dict(sha256=h, name=n) for h, n in (row.split("  ") for row in pins)],
                    editor=dict(sha256="4" * 64), template_release=dict(sha256="5" * 64))
        identity = dict(self.identity, build=dict(commit="1" * 40, dirty=False), omitted=[], pair=pair)
        reference = dict(identity, exe=dict(sha256="c" * 64), editor=dict(sha256=sustained.OFFICIAL["editor"]),
                         template=dict(sha256=sustained.OFFICIAL["template"]))
        official = deepcopy(self.off)
        official.update(arm="official_off", engine_sha256=reference["exe"]["sha256"])
        for draw in official["draws"]:
            draw["terms"] = None
        result = sustained.official_control(official, self.off, reference, identity)
        self.assertEqual(result["pairs"], 3601)
        self.assertEqual(result["allowance_ms"], .1)
        self.assertEqual(result["patched_minus_official_ms"]["p95"], 0)
        for key in ("editor", "template"):
            with self.assertRaisesRegex(ValueError, "pins"):
                sustained.check_engine_receipts(dict(reference, **{key: dict(sha256="0" * 64)}), pair)
        for change in (dict(patches=[]), dict(godot_commit="b" * 40), dict(variant="other")):
            with self.assertRaisesRegex(ValueError, "pair"):
                sustained.check_engine_receipts(reference, dict(pair, **change))
        for changed in (dict(reference, exe=identity["exe"]), dict(reference, omitted=["tree"]),
                        dict(reference, build=dict(commit="2" * 40, dirty=False))):
            with self.assertRaises(ValueError):
                sustained.official_control(official, self.off, changed, identity)
        with self.assertRaises(ValueError):
            sustained.official_control(dict(official, poses_sha256="f" * 64), self.off, reference, identity)
        official["draws"][0]["terms"] = self.off["draws"][0]["terms"]
        with self.assertRaises(ValueError):
            sustained.official_control(official, self.off, reference, identity)

    def test_excess_windows_split_at_budget_and_include_last_draw(self):
        for index, ns in [(0, 3_000_000), (1, 4_000_000), (2, 2_500_000), (3, 3_000_000), (-1, 3_500_000)]:
            stamp = self.full["timing"]["intervals"][index]
            stamp["end_ns"] = self.off["timing"]["intervals"][index]["end_ns"] + ns
        result = sustained.compare(self.off, self.full, self.identity)
        self.assertEqual(result["full_minus_off_ms"]["p95"], 2)
        self.assertEqual(result["over_2_5_ms_windows"], [
            dict(first_tick=0, last_tick=4, draws=2, peak_tick=4, peak_ms=4),
            dict(first_tick=12, last_tick=12, draws=1, peak_tick=12, peak_ms=3),
            dict(first_tick=14400, last_tick=14400, draws=1, peak_tick=14400, peak_ms=3.5),
        ])

    def test_gpu_clock_context_preserves_ticks_and_uses_relative_time(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for arm, report, mhz in [("off", self.off, 900), ("full", self.full, 750)]:
                report.update(start=3600, end=3660)
                folder = root / arm
                folder.mkdir()
                rows = []
                for i in range(-1, 242):
                    t = datetime(1970, 1, 1, 2) + timedelta(seconds=i / 4)
                    rows.append(f"{t:%Y/%m/%d %H:%M:%S.%f}, 621.40, {report['device']}, 0, 0, 40, {mhz}, 0\n")
                (folder / "gpu.csv").write_text("".join(rows))
            observed = sustained.clock_context(root, self.off, self.full, 60)
            self.assertEqual(observed["sampled_ranges"]["off_higher"]["draws"], 3601)
            self.assertEqual(observed["peak_neighborhood"][0]["tick"], 0)
            for arm in ("off", "full"):
                rows8 = (root / arm / "gpu.csv").read_text().splitlines()
                extended = [row + (", Disabled, 810, P5" if arm == "full" and 154 <= i <= 157
                                   else ", Disabled, 5001, P3") for i, row in enumerate(rows8)]
                raw = root / arm / "gpu-raw.csv"
                raw.write_text("\n".join(extended))
            context = sustained.clock_context(root, self.off, self.full, 60, power=True)
            power = context.pop("power")
            self.assertEqual(context, observed)
            self.assertEqual(sum(g["draws"] for g in power["by_memory_and_state"].values()), 3601)
            self.assertEqual(power["display_flags"], ["Disabled"])
            self.assertIn("5001 MHz P3 / 810 MHz P5", [w["modes"] for w in power["tick_window"]])
            self.assertIn("5001 MHz P3 / mixed", power["by_memory_and_state"])
            for change, message in [("750", "mismatched GPU polls"), ("P5", "invalid NVIDIA power state")]:
                raw.write_text("\n".join(extended).replace(change, "bad"))
                with self.assertRaisesRegex(ValueError, message):
                    sustained.clock_context(root, self.off, self.full, 60, power=True)
            with self.assertRaisesRegex(ValueError, "cover"):
                sustained.clock_context(root, self.off, self.full, 0)
            (folder / "gpu.csv").write_text("".join(rows[:5] + rows[7:]))
            with self.assertRaisesRegex(ValueError, "gap"):
                sustained.clock_context(root, self.off, self.full, 60)

    def test_wait_control_requires_complete_drawn_intervals(self):
        with patch.object(sys, "path", [str(Path(__file__).resolve().parents[4]), *sys.path]):
            from tools.godtest.frame_phases import DURATIONS

            metrics = {f"phase_{k}_usec": [1000] for k in DURATIONS}
            metrics.update(phase_valid=[1], phase_drawn=[1], phase_ticks=[2],
                           phase_tick_scripts_usec=[600], phase_tick_max_usec=[400])
            report = dict(raw_metrics=metrics, frame_wall_usec=[8000],
                          frame_diagnostics=dict(format="openrc-frame-phases v1", enabled=True,
                                                 started=True, separate_render_thread=False))
            self.assertEqual(sustained.phase_summary(report)["typical"]["phases_ms"]["render"], 1)
            for key, value in (("phase_render_usec", 900), ("phase_valid", 0), ("phase_drawn", 0)):
                with self.subTest(key=key), self.assertRaises(ValueError):
                    sustained.phase_summary(dict(report, raw_metrics=dict(metrics, **{key: [value]})))

    def test_gpu_receipts_reject_reuse_and_wrong_build_or_result(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            arms, receipts = {}, {}
            for index, name in enumerate(("off", "repeat/off", "full")):
                launch = datetime.fromisoformat("2026-12-29T12:00:00+00:00") + timedelta(minutes=2 * index)
                folder = root / name
                folder.mkdir(parents=True)
                args = [*sustained.ARGS, f"--out=D:/flight/{name}/result.json"]
                report = dict(capture_id=name, arguments=args, executable="D:/test.exe",
                              start=launch.timestamp() + 40, end=launch.timestamp() + 100)
                content = json.dumps(report).encode()
                (folder / "result.json").write_bytes(content)
                lines = ["Godot Engine v4.8.beta.custom_build.cafc17a19 (test)",
                         "Club result SHA256 " + hashlib.sha256(content).hexdigest(),
                         "Club circuit 14400 ticks, 3601 draws"]
                receipt = dict(capture_id=name, command=["D:/test.exe", "--", *args],
                               started_utc=launch.isoformat(), elapsed_seconds=105)
                receipts[folder] = (lines, receipt)
                arms[name] = report
            with patch.object(sustained, "checked_log", side_effect=lambda path, _: receipts[path]):
                def check():
                    return sustained.gpu_receipts(root, arms)

                self.assertIn("logged digest", check()["off"])
                second = root / "repeat/off"
                # Flight windows remain separate even when another launch starts too soon.
                with patch.dict(receipts[second][1], elapsed_seconds=125), self.assertRaisesRegex(
                        ValueError, "overlap"):
                    check()
                with patch.dict(receipts[second][1], elapsed_seconds=95), self.assertRaisesRegex(
                        ValueError, "outside"):
                    check()
                with patch.dict(receipts, {second: receipts[root / "off"]}), self.assertRaises(ValueError):
                    check()
                with patch.dict(arms, {"repeat/off": dict(arguments=arms["repeat/off"]["arguments"])}), \
                        patch.dict(receipts, {second: ([lines[0], lines[-1]], receipts[second][1])}), \
                        self.assertRaisesRegex(ValueError, "capture IDs"):
                    check()
                for bad in (receipts[root / "off"], (lines, dict(receipt, capture_id="off")),
                            (lines, dict(receipt, command=["other.exe", "--", *args])),
                            (["Godot Engine v4.8.beta2.official.cafc17a19 (test)", *lines[1:]], receipt)):
                    receipts[folder] = bad
                    with self.assertRaises(ValueError):
                        check()
                receipts[folder] = (lines, receipt)
                (folder / "result.json").write_bytes(b"{}")
                with self.assertRaisesRegex(ValueError, "checked process"):
                    check()

    def test_live_capture_belongs_to_checked_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            check = Path(tmp) / "checked"
            check.mkdir()
            (check / "engine.log").touch()
            (check / "report.json").write_text(json.dumps({"capture_id": "full-run"}))
            for capture_id in ("off-run", ""):
                with self.subTest(capture_id=capture_id), self.assertRaisesRegex(ValueError, "capture ID"):
                    sustained.checked_log(Path(tmp), 120, automatic=True, capture_id=capture_id)

    def test_vsync_control_requires_a_distinct_invocation(self):
        with tempfile.TemporaryDirectory() as tmp:
            check = Path(tmp) / "checked"
            check.mkdir()
            (check / "engine.log").write_bytes(b"test")
            command = ["game", "--audio-driver", "Dummy", "--rendering-method", "forward_plus",
                       "--rendering-driver", "vulkan", "--windowed", "--resolution", "1920x1080",
                       "--single-window", "--max-fps", "120", "--", *sustained.ARGS[:-2],
                       "--warmup=10", "--t=60", "--frametimes=frames.json"]
            receipt = dict(command=command, capture_id="off", ok=True, complete=True, process_exit=0,
                           log_sha256=hashlib.sha256(b"test").hexdigest())
            (check / "report.json").write_text(json.dumps(receipt))
            self.assertEqual(sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off", vsync=True),
                             (["test"], receipt))
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off")
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 60, automatic=True, capture_id="off", vsync=True)
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off", vsync=True, phases=True)
            command[-2] = "--t=10"
            (check / "report.json").write_text(json.dumps(receipt))
            self.assertEqual(sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off",
                                                   vsync=True, phases=True), (["test"], receipt))
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off", vsync=True)

    def test_vulkan_memory_and_presents_share_the_desktop_clock(self):
        events = ["device,1,52,1000", "chain,2,1,1920,1080,0", "alloc,3,1048576,1048576",
                  "alloc,4,0,1048576", "free,5,0,1048576"]
        events.extend(f"present,{i},{i+1},1,0,0" for i in range(10, 15011, 10))
        events.extend(["free,15015,1048576,0", "end,15016,1048576,2,2,0"])
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "vulkan.csv"
            content = "\n".join(events)
            path.write_text(content)
            summary = sustained.vulkan_summary(path, 52, 1000, 10, 15010, 1500)
            self.assertEqual(summary["allocations"], 2)
            self.assertEqual(summary["device_local_allocations"], 1)
            self.assertEqual(summary["device_local_peak_mib"], 1)
            self.assertEqual(summary["intervals_ms"]["p95"], 10)
            self.assertEqual(summary["present_calls"], 1501)
            for old, new in (("52,1000", "51,1000"), ("52,1000", "52,1200"), ("1080", "720"),
                             ("\n".join(events[100:110]) + "\n", ""),
                             ("present,10,11,", "present,10,16000,"),
                             ("15015,1048576", "15015,0"),
                             ("15016,1048576", "15016,0"), ("1048576,2,2,0", "1048576,2,2,1"),
                             ("present,10,11,1,0,0", "present,10,11,1,0,-1")):
                path.write_text(content.replace(old, new, 1))
                with self.assertRaises(ValueError):
                    sustained.vulkan_summary(path, 52, 1000, 10, 15010, 1500)

    def test_swapchain_output_needs_one_report_per_present(self):
        events = ["device,1,52,1000", "chain,2,1,1920,1080,0", "alloc,3,1024,1024"]
        for i in range(1, 1502):
            events += [f"present,{10*i},{10*i+1},1,0,0,{i}", f"output,{10*i+2},1,{i},3,1,{10**7*i},1"]
        events += ["free,15015,1024,0", "end,15016,1024,1,1,0,1501"]
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "vulkan.csv"
            def read(rows):
                path.write_text("\n".join(rows))
                return sustained.vulkan_summary(path, 52, 1000, 10, 15010, 1500)["first_pixel_out"]
            result = read(events)
            self.assertEqual(result["dropped"], 0)
            self.assertEqual(result["intervals_ms"]["p95"], 10)
            for index in (5, 6):
                with self.assertRaises(ValueError):
                    read(events[:index] + events[index + 1:])
            events[6] = "output,22,1,2,3,1,10000000,1"
            with self.assertRaisesRegex(ValueError, "1 repeated first-pixel output timestamp"):
                read(events)
            events[6] = "output,22,1,2,3,1,0,1"
            self.assertIsNone(read(events)["dropped"])

    def test_desktop_observations_separate_missing_draws_from_observer_loss(self):
        capture = "abcde123-62c9-426d-878a-879aa1acf404"
        tag = int(capture[:8], 16)
        marker = dict(pid=52, draws=1801, tag=tag, gaps=0)
        rows = [f"52,60000,{1+i*1000},1,{tag},{1+2*i}\n" for i in range(901)]
        header = "pid,hz,qpc,updates,tag,draw\n"
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "desktop.csv"
            path.write_text(header + "".join(rows))
            result = sustained.desktop_summary(path, marker, capture)
            self.assertEqual((result["changes_per_second"], result["unobserved_draws"]), (60, 900))
            self.assertEqual(result["coalesced_updates"], 0)
            for invalid in (dict(marker, gaps=1), dict(marker, draws=1800),
                            dict(marker, pid=53), dict(marker, tag=1)):
                with self.assertRaises(ValueError):
                    sustained.desktop_summary(path, invalid, capture)
            for broken in (rows[:300], rows + rows[-1:], rows + ["0,0\n"], rows + [f"52,60000,901001,1,{tag},1\n"]):
                path.write_text(header + "".join(broken))
                with self.assertRaises(ValueError):
                    sustained.desktop_summary(path, marker, capture)
            rows[1] = f"52,60000,1001,2,{tag},1\n"
            path.write_text(header + "".join(rows))
            result = sustained.desktop_summary(path, marker, capture)
            self.assertEqual((result["repeated_updates"], result["coalesced_updates"]), (1, 1))
            self.assertEqual(result["unobserved_draws"], 901)

    def test_live_controls_share_cap_display_and_executable(self):
        runs = [dict(capture_id=arm, fps_cap=120, screen_index=0, display_hz=59.951, executable="game", controls={})
                for arm in ("off", "full", "sync")]
        sustained.check_live_group(*runs)
        for key, value in (("capture_id", "off"), ("screen_index", 1), ("display_hz", 30),
                           ("fps_cap", 60), ("executable", "other")):
            with self.subTest(key=key), self.assertRaises(ValueError):
                sustained.check_live_group(*runs[:2], dict(runs[2], **{key: value}))
        with self.assertRaises(ValueError):
            sustained.check_live_group(*(dict(r, display_hz=-1) for r in runs))

    def test_sync_control_rejects_changed_off_workload(self):
        frames = dict(scene_at_report=dict(installed_scenery_quality="high", mesh_lod_threshold_px=1,
                                           field_tree_detail_instances=127, runway_meadow={"present": True}),
                      shadows=dict(effective={"native": True}),
                      render_settings=dict(screen_space_aa=0, scaling_3d_mode=0, reconstruction={"effective": "native"},
                                           lake_reflections={"mode": "probe"}))
        off = dict(capture_id="off", fps_cap=120, screen_index=0, display_hz=60, executable="game",
                   controls=sustained.render_controls(frames))
        for group, key, value in (("scene_at_report", "installed_scenery_quality", "low"),
                                  ("shadows", "effective", {"native": False}),
                                  ("render_settings", "screen_space_aa", 1)):
            other = deepcopy(frames)
            other[group][key] = value
            sync = dict(off, capture_id="sync", controls=sustained.render_controls(other))
            with self.subTest(group=group), self.assertRaisesRegex(ValueError, "rendering settings"):
                sustained.check_live_group(off, dict(off, capture_id="full"), sync)

    def test_incomplete_or_mismatched_circuit(self):
        for key in sustained.DIGESTS:
            with self.subTest(key=key), self.assertRaises(ValueError):
                sustained.compare(self.off, dict(self.full, **{key: "f" * 64}), self.identity)
        for target, key, wrong in [(self.identity["dll"], "sha256", "f" * 64),
                                   (self.full["timing"], "submission_span_us", 14_000_000),
                                   (self.off["timing"]["intervals"][123], "tick", 488),
                                   (self.full["draws"][1], "owns_aircraft", False),
                                   (self.full["draws"][1], "count", self.full["draws"][0]["count"] + 3600),
                                   (self.off["draws"][0]["terms"], "tlas_instances", 1)]:
            original = target[key]
            target[key] = wrong
            with self.subTest(key=key), self.assertRaises(ValueError):
                sustained.compare(self.off, self.full, self.identity)
            target[key] = original


class MovingCost(unittest.TestCase):
    def test_paired(self):
        result = cost.compare(*flights())
        self.assertEqual(result["pairs"], 841)
        self.assertEqual(result["full_minus_off_ms"]["p95"], 2.0)
        self.assertEqual(result["off_ms"]["p95"], result["full_ms"]["p95"])

    def test_missing_duplicate_or_shifted_timestamp(self):
        for field, value in (("frame", 101), ("frame", 103), ("begin_ns", 1), ("end_ns", 0),
                             ("tick", 0), ("tick", 8), ("begin_ns", 17_000_000.5)):
            with self.subTest(field=field, value=value):
                off, full = flights()
                full["timing"]["intervals"][1][field] = value
                with self.assertRaisesRegex(ValueError, "timestamp at tick 4"):
                    cost.compare(off, full)
        off, full = flights()
        off["timing"]["intervals"].pop()
        with self.assertRaisesRegex(ValueError, "Incomplete timing"):
            cost.compare(off, full)

    def test_wrong_terms_and_route(self):
        for i, key, value in ((0, "active", True), (0, "ambient_samples", 1), (1, "frame_index", 1),
                              (1, "engine_shadow_ownership", False), (1, "specular_range", 100),
                              (1, "ambient_strength", 0), (1, "debug_flags", 3389128), (1, "pending_builds", 2)):
            with self.subTest(arm=i, key=key):
                reports = flights()
                reports[i]["draws"][4]["terms"][key] = value
                with self.assertRaisesRegex(ValueError, "terms at tick 16"):
                    cost.compare(*reports)
        off, full = flights()
        full["admission"]["profile"]["vegetation_reach_m"] = 150
        with self.assertRaisesRegex(ValueError, "profile"):
            cost.compare(off, full)

    def test_wrong_flight(self):
        for path, value in ((["timing", "warmup_us"], 9999), (["timing", "submission_span_us"], 1),
                            (["timing", "cache_deferred_last"], False),
                            (["source_sha256"], "other"), (["draws", 4, "camera"], "other"),
                            (["draws", 6, "clock"], 0), (["draws", 5, "active"], False),
                            (["samples"], [{"tick": 0}]), (["engine_sha256"], "other")):
            with self.subTest(path=path):
                off, full = flights()
                obj = full
                for key in path[:-1]:
                    obj = obj[key]
                obj[path[-1]] = value
                with self.assertRaises(ValueError):
                    cost.compare(off, full)

    def test_launch_order_and_diagnostic(self):
        with tempfile.TemporaryDirectory() as tmp:
            off, full = flights()
            folders = write_runs(tmp, (off, full, full, off))
            result = cost.pair(folders)
            self.assertEqual(result["preset_decision"], "inconclusive")
            self.assertEqual(len(result["rounds"]), 2)
            with self.assertRaises(ValueError):
                cost.pair(folders[:2] * 2)
            last = folders[-1] / "result.json"
            valid = last.read_bytes()
            for stamp in off["timing"]["intervals"]:
                stamp["begin_ns"] *= 1000
                stamp["end_ns"] *= 1000
            last.write_text(json.dumps(off))
            with self.assertRaises(ValueError):
                cost.pair(folders)
            last.write_bytes(valid)
            (folders[0] / "0.png").touch()
            with self.assertRaises(ValueError):
                cost.pair(folders)

    def test_ambient_deltas_by_tick(self):
        with tempfile.TemporaryDirectory() as tmp:
            reports = ambient_flights()
            folders = write_runs(tmp, reports)
            result = cost.pair(folders, ambient=True)
            self.assertEqual(result["preset_decision"], "inconclusive")
            self.assertEqual(result["tape"], reports[0]["tape_sha256"])
            self.assertEqual([r["light_trial"] for r in result["runs"]], list(club.LIGHT_TRIALS[:3]))
            stats, = result["rounds"]
            self.assertEqual(stats["pairs"], 841)
            self.assertEqual([stats[k + "_ms"]["p95"] for k in ("off", "high", "half")], [6, 6, 5])
            self.assertEqual(stats["high_minus_off_ms"]["p95"], 2)
            self.assertEqual(stats["half_minus_off_ms"]["p95"], 1)
            self.assertEqual(stats["half_minus_high_ms"]["p95"], 1)
            self.assertEqual(stats["half_minus_high_ms"]["max_tick"], 4)
            with self.assertRaises(ValueError):
                cost.pair(folders[:2], ambient=True)
            (folders[2] / "flight.orfl").write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "flight log"):
                cost.pair(folders, ambient=True)

    def test_ambient_rejects_substitutions(self):
        for index, path, value in ((0, ["matched"], 3361), (1, ["source_sha256"], "other"),
                                   (2, ["source_sha256"], "other"), (2, ["light_trial"], "directional_half"),
                                   (2, ["draws", 4, "terms", "ambient_strength"], 1),
                                   (2, ["timing", "intervals", 4, "tick"], 20)):
            with self.subTest(index=index, path=path):
                reports = ambient_flights()
                obj = reports[index]
                for key in path[:-1]:
                    obj = obj[key]
                obj[path[-1]] = value
                with self.assertRaises(ValueError):
                    cost.compare(*reports)
        off, high, half = ambient_flights()
        with self.assertRaises(ValueError):
            cost.compare(off, half, high)


if __name__ == "__main__":
    unittest.main()
