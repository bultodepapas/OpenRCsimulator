"""VQ-07d. Summarize all tagged motion intervals, including phase entries, from GOD TEST."""

import argparse
import csv
import itertools
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools/godtest"))
from analysis import validate_stream
from frame_phases import DURATIONS


def pacing(rows):
    times = [wall for wall, _, _ in rows]
    ordered = sorted(times)
    worst, tick, render = max(rows, key=lambda row: row[0])
    stats = dict(frames=len(rows), fps=round(len(rows) * 1e6 / sum(times), 2))
    for p in (50, 95, 99):
        stats[f"p{p}_ms"] = ordered[math.ceil(len(rows) * p / 100) - 1] / 1000
    stats.update(max_ms=worst / 1000, worst_tick=int(tick), worst_render_ms=render / 1000)
    for limit in (50, 100, 250):
        stats[f"over_{limit}ms"] = sum(t > limit * 1000 for t in times)
    for hz in (30, 60):
        late = [t * hz > 1_050_000 for t in times]
        streaks = (sum(group) for flag, group in itertools.groupby(late) if flag)
        stats[f"late_{hz}_pct"] = round(100 * sum(late) / len(rows), 2)
        stats[f"longest_{hz}"] = max(streaks, default=0)
        stats[f"excess_{hz}_ms"] = round(sum(max(0, t - 1e6 / hz) for t in times) / 1000, 1)
    return stats


def summarize(path):
    def read(name):
        return json.loads((path / f"{name}.json").read_text(encoding="utf-8"))

    runtime, summary, execution = read("runtime"), read("summary"), read("execution")
    if (not runtime["complete"] or summary["engine"]["errors"] or execution["source_changed"]
            or execution["engine_files_changed"] or not execution["engine_command_verified"]):
        raise ValueError(f"{path}: incomplete run or unverified inputs")
    phases = [p for p in runtime["phases"] if p["name"] in ("recover", "runway_circuit", "airship_cruise")]
    rows = {p["index"]: [] for p in phases}
    if not rows or len(rows) != len(phases):
        raise ValueError(f"{path}: missing or ambiguous motion phases")

    def collect(chunk):
        metrics = chunk["metrics"]
        for i, wall in enumerate(chunk["wall_usec"]):
            index = metrics["phase_index"][i]
            if index not in rows:
                continue
            if not metrics["phase_valid"][i] or sum(metrics[f"phase_{k}_usec"][i] for k in DURATIONS) != wall:
                raise ValueError(f"{path}: missing or inconsistent frame breakdown")
            rows[index].append((wall, metrics["sim_tick"][i], metrics["phase_render_usec"][i]))

    stream = validate_stream(path, read("frametimes"), on_chunk=collect)
    if not stream["valid"]:
        raise ValueError(f"{path}: invalid frame stream")
    source = read("snapshot")["source_digest"]
    for phase in phases:
        intervals = rows[phase["index"]]
        if not intervals or len(intervals) != phase["frames"]:
            raise ValueError(f"{path}: frame count mismatch at {phase['id']}")
        prefs = phase["graphics_preferences"]
        yield dict(case=path.name, phase=phase["id"], data=summary["data"], screen=summary["performance"],
                   backend=summary["setup"]["backend"], ceiling=prefs["render_scale"],
                   target=prefs["dynamic_resolution_fps"], cap=prefs["max_fps"], vsync=prefs["vsync_mode"],
                   sim_wall=round(phase["sim_seconds"] / phase["wall_seconds"], 5), **pacing(intervals),
                   source_sha256=source, stream_sha256=stream["stream_sha256"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", nargs="+", type=Path)
    results = [row for path in parser.parse_args().runs for row in summarize(path)]
    writer = csv.DictWriter(sys.stdout, fieldnames=results[0].keys(), lineterminator="\n")
    writer.writeheader()
    writer.writerows(results)
