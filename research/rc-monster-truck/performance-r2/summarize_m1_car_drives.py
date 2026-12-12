"""Summarize car_drive from sealed God Test attempts; pass one or more case directories."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import median


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def checksum(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def timing(rows):
    walls = sorted(row["wall_ms"] for row in rows)
    if not walls:
        return {"frames": 0}
    n = len(walls)
    tail = max(1, n // 100)
    return {
        "frames": n, "fps": round(n * 1000 / sum(walls), 3),
        "low_1pct_fps": round(tail * 1000 / sum(walls[-tail:]), 3),
        "p50_ms": round(median(walls), 3),
        "p95_ms": walls[math.ceil(0.95 * n) - 1], "p99_ms": walls[math.ceil(0.99 * n) - 1],
        "max_ms": walls[-1], "over_50_ms": sum(w > 50 for w in walls),
    }


def median_counters(rows):
    valid = [r for r in rows if r["phase_valid"] == 1]
    result = {"valid_phase_frames": len(valid)}
    for key in ("phase_physics_usec", "phase_process_usec", "phase_render_usec",
                "phase_ticks", "draw_calls", "primitives", "render_cpu_ms", "render_gpu_ms"):
        sampled = [r[key] for r in valid if key != "render_gpu_ms" or r["render_gpu_status"] == 2]
        result[key] = round(median(sampled), 3) if sampled else None
    ticks = sum(r["phase_ticks"] for r in valid)
    result["callback_us_per_tick"] = round(sum(r["phase_tick_scripts_usec"] for r in valid) / ticks, 3) if ticks else None
    return result


def summarize(case):
    retention = read(case / "retention.json")
    for name, item in retention["files"].items():
        path = case / name
        if path.stat().st_size != item["bytes"] or checksum(path) != item["sha256"]:
            raise ValueError(f"Changed capture {path}")
    manifest = read(case / "manifest.requested.json")
    report = read(case / "report.json")
    execution = read(case / "execution.json")
    summary = read(case / "summary.json")
    phase = next(p for p in report["phases"] if p["name"] == "car_drive")
    rows = []
    for line in (case / "frametimes.json.frames.jsonl").read_text(encoding="utf-8").splitlines():
        chunk = json.loads(line)
        for i, elapsed in enumerate(chunk.get("wall_usec", [])):
            metrics = chunk["metrics"]
            if metrics["phase_index"][i] != phase["index"]:
                continue
            end = chunk["end_usec"][i] - phase["start_usec"]
            rows.append({
                "wall_ms": elapsed / 1000, "end_ms": end / 1000,
                "start_ms": (end - elapsed) / 1000,
                **{key: values[i] for key, values in metrics.items()},
            })
    all_times = timing(rows)
    if len(rows) != phase["frames"] or abs(all_times["fps"] - phase["pacing"]["fps_mean"]) > .001:
        raise ValueError(f"Frame reduction differs from official report for {case}")
    # God Test assigns each interval to the phase at its end. Isolate transitions for attribution.
    onset = [r for r in rows if 0 <= r["start_ms"] and r["end_ms"] <= 1000]
    steady = [r for r in rows if r["start_ms"] >= 1000]
    interior = [r for r in rows if r["start_ms"] >= 0 and r["phase_valid"] == 1]
    slow = max(interior, key=lambda r: r["wall_ms"]) if interior else {}
    pilot = phase["pilot"]
    solver = read(case / "runtime.json")["identity"]["physics"]["solver"]
    setup = summary["setup"]
    return {
        "case": case.name, "manifest_sha256": checksum(case / "manifest.requested.json"),
        "stream_sha256": retention["files"]["frametimes.json.frames.jsonl"]["sha256"],
        "commit": read(case / "identity.before.json")["commit"], "verdict": summary["verdict"],
        "source_unchanged": execution["working_tree_changed"] is False and execution["changed_frozen_files"] == [],
        "shutdown": execution["shutdown"], "data": report["data"], "motion_status": phase["status"],
        "engine_verified": execution["engine_command_verified"],
        "engine_sha256": list(execution["engine_files"].values()),
        "rendering": {k: setup.get(k) for k in ("rendering_driver", "rendering_method", "adapter", "resolution")},
        "physics": {k: solver.get(k) for k in ("solver_version", "fixed_hz", "substeps_per_tick")},
        "whole_process": {k: report["resources"].get(k) for k in ("cpu_percent_mean", "rss_peak_bytes")},
        "backend": report["physics_backend"], "config": manifest, "start_scale": phase.get("start_flight_3d_scaling"),
        "end_scale": phase.get("end_flight_3d_scaling"), "display": phase["runtime_display"],
        "pilot": {k: pilot.get(k) for k in ("done","forward_displacement_m","speed_mps","motion_ticks","brake_ticks")},
        "pace": {k: phase["simulation_pace"].get(k) for k in ("active_wall_seconds","active_sim_seconds","maximum_lag_seconds","worst_window")},
        "full": all_times, "onset": timing(onset), "steady": timing(steady),
        "steady_medians": median_counters(steady),
        "slowest_interior": {k: slow.get(k) for k in ("wall_ms","start_ms","end_ms","sim_tick","phase_ticks",
            "phase_tick_scripts_usec","phase_tick_max_usec","phase_physics_usec","phase_process_usec",
            "phase_render_usec","render_gpu_ms","render_gpu_status","draw_calls","primitives")},
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("cases", type=Path, nargs="+")
    args = parser.parse_args()
    output = {"schema": "m1-car-drive-budget-v1", "cases": [summarize(c) for c in args.cases]}
    args.out.write_text(json.dumps(output, indent=2, allow_nan=False) + "\n", encoding="utf-8")
