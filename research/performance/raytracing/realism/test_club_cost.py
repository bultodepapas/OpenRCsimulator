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

    def test_official_off_requires_a_distinct_build_and_the_same_flight(self):
        identity = dict(self.identity, build=dict(commit="1" * 40, dirty=False), omitted=[])
        reference = dict(identity, exe=dict(sha256="c" * 64), editor=dict(sha256="d" * 64),
                         template=dict(sha256="e" * 64))
        official = deepcopy(self.off)
        official.update(arm="official_off", engine_sha256=reference["exe"]["sha256"])
        for draw in official["draws"]:
            draw["terms"] = None
        result = sustained.official_control(official, self.off, reference, identity)
        self.assertEqual(result["pairs"], 3601)
        self.assertEqual(result["allowance_ms"], .1)
        self.assertEqual(result["patched_minus_official_ms"]["p95"], 0)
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
                             (["test"], "game"))
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off")
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 60, automatic=True, capture_id="off", vsync=True)
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off", vsync=True, phases=True)
            command[-2] = "--t=10"
            (check / "report.json").write_text(json.dumps(receipt))
            self.assertEqual(sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off",
                                                   vsync=True, phases=True), (["test"], "game"))
            with self.assertRaises(ValueError):
                sustained.checked_log(Path(tmp), 120, automatic=True, capture_id="off", vsync=True)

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
