"""Synthetic Club draws and guarded receipts. No GPU required."""
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

import club_compare as club
import club_cost as cost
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
