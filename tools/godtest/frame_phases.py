#!/usr/bin/env python3
"""Split GOD TEST frame intervals into main-loop phases (PT1h-R15-S3, F0).

Checks GOD TEST streams against their frametimes.json receipts and reports where
typical and slow frames spent their wall time. Only the stream integrity is checked.
The phase labels come from runtime.json. This offline tool never launches Godot.

    python tools/godtest/frame_phases.py RUN_OR_SUITE_DIR [--phase runway_circuit] [--slow-ms 16.7] [--json]
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import statistics
import sys

STREAM_NAME = "frametimes.json.frames.jsonl"
DURATIONS = ("tail_process", "tail_engine", "render", "between", "physics", "after_physics", "pre_process", "process")
# Handlers and resumed awaits connected to `physics_frame`/`process_frame`/`frame_post_draw` before the probe land
# in the preceding phase (`after_physics` or `between`); see the probe's METADATA.
LABELS = {
    "tail_process": "late _process (after the observer)",
    "tail_engine": "deferred calls, timers, frees, navigation, render sync",
    "render": "render recording, acquire, submit, present and fence waits",
    "between": "audio, frame limiter, OS events, input, physics sync",
    "physics": "physics ticks",
    "after_physics": "last tick's deferred work and physics step",
    "pre_process": "process_frame handlers, coroutines, deferred calls",
    "process": "_process callbacks before the observer",
}
DEFAULT_SLOW_MS = (16.7, 33.3)
SPLIT_FIELDS = tuple(f"phase_{key}_usec" for key in DURATIONS) + (
    "phase_ticks", "phase_tick_scripts_usec", "phase_tick_max_usec", "phase_drawn")


def _load_rows(case_dir: Path, require_receipt: bool) -> tuple[list[dict], str]:
    """Collect only phase fields from the same chunks that enter the digest."""
    rows: list[dict] = []

    def collect(chunk: dict) -> None:
        channels = {key: chunk["metrics"][key] for key in ("phase_index", "phase_valid", *SPLIT_FIELDS)
                    if key in chunk["metrics"]}
        for offset, wall in enumerate(chunk["wall_usec"]):
            rows.append({"wall_usec": wall, **{key: values[offset] for key, values in channels.items()}})

    receipt = case_dir / "frametimes.json"
    stream = case_dir / STREAM_NAME
    if receipt.is_symlink() or stream.is_symlink():
        raise ValueError("frame evidence cannot be a symbolic link")
    if not receipt.is_file():
        if require_receipt:
            raise ValueError(f"missing frame receipt: {receipt}")
        # Programmatic diagnostics for historical loose streams. The public CLI
        # always requires the checked path, even when running on a suite.
        with stream.open(encoding="utf-8") as handle:
            for line in handle:
                chunk = json.loads(line)
                if chunk.get("type") == "chunk":
                    collect(chunk)
        return rows, "unverified_missing_receipt"

    # The reducer imports sibling modules by name. Match direct invocation for
    # python -m tools.godtest.frame_phases, without importing it just for LABELS.
    tool_dir = str(Path(__file__).resolve().parent)
    if tool_dir not in sys.path:
        sys.path.insert(0, tool_dir)
    from analysis import validate_stream
    from runner import read_json
    frames = read_json(receipt)
    if frames.get("format") != "openrc-godtest-frames-v1" or frames.get("completion_kind") != "scenario_event":
        raise ValueError("unsupported event frame format")
    if stream.exists() and frames.get("stream", {}).get("file") != STREAM_NAME:
        raise ValueError("frame receipt points to a different stream")
    validate_stream(case_dir, frames, on_chunk=collect)
    return rows, "verified"


def phase_names(case_dir: Path) -> dict[int, str]:
    runtime = case_dir / "runtime.json"
    if runtime.is_symlink() or (runtime.is_file() and runtime.stat().st_size > 32 * 1024 * 1024):
        raise ValueError("invalid runtime phase map")
    if not runtime.is_file():
        return {}
    phases = json.loads(runtime.read_text(encoding="utf-8")).get("phases", [])
    return {int(item["index"]): str(item["name"]) for item in phases if isinstance(item, dict) and "index" in item}


def _ms(values: list[float]) -> dict:
    if not values:
        return {"median": None, "mean": None}
    return {"median": round(statistics.median(values) / 1000.0, 3), "mean": round(statistics.fmean(values) / 1000.0, 3)}


def summarize(rows: list[dict], slow_ms: tuple[float, ...] = DEFAULT_SLOW_MS) -> dict:
    """Typical-frame phase medians and, for each slow threshold, the mean excess per phase."""
    if any(type(t) not in (int, float) or not math.isfinite(t) or t <= 0 for t in slow_ms):
        raise ValueError("slow thresholds must be positive finite milliseconds")
    if rows and not any("phase_valid" in row for row in rows):
        return {"frames": len(rows), "phase_metrics": "absent"}
    if any(type(row.get("phase_valid")) not in (int, float) or row["phase_valid"] not in (0, 1) for row in rows):
        raise ValueError("invalid phase_valid flag")
    valid = [row for row in rows if row.get("phase_valid") == 1]
    for row in valid:
        for key in SPLIT_FIELDS:
            value = row.get(key)
            if type(value) not in (int, float) or not 0 <= value <= 2**63 - 1 or value != int(value):
                raise ValueError(f"invalid or missing {key}")
        if row["phase_drawn"] > 1:
            raise ValueError("invalid phase_drawn flag")
        total = sum(int(row[f"phase_{key}_usec"]) for key in DURATIONS)
        if total != row["wall_usec"]:
            raise ValueError(f"phase durations sum to {total} us, interval is {row['wall_usec']} us")
    result = {"frames": len(rows), "valid": len(valid), "phase_metrics": "present"}
    if not valid:
        return result
    typical = {key: statistics.median(int(row[f"phase_{key}_usec"]) for row in valid) for key in DURATIONS}
    # Excess compares means with means, so it is unbiased for skewed phases and sums to the wall excess.
    typical_mean = {key: statistics.fmean(int(row[f"phase_{key}_usec"]) for row in valid) for key in DURATIONS}
    result["typical"] = {
        "wall_ms": _ms([row["wall_usec"] for row in valid])["median"],
        "ticks": statistics.median(int(row["phase_ticks"]) for row in valid),
        "phases_ms": {key: round(value / 1000.0, 3) for key, value in typical.items()},
        "tick_scripts_ms": _ms([int(row["phase_tick_scripts_usec"]) for row in valid])["median"],
        "drawn_fraction": round(sum(int(row["phase_drawn"]) for row in valid) / len(valid), 4),
    }
    groups = []
    for threshold in slow_ms:
        slow = [row for row in valid if row["wall_usec"] / 1000.0 > threshold]
        group = {"threshold_ms": threshold, "frames": len(slow), "largest_excess": None,
                 "largest_excess_status": "no_slow_frames", "largest_excess_phases": []}
        if slow:
            means = {key: statistics.fmean(int(row[f"phase_{key}_usec"]) for row in slow) for key in DURATIONS}
            excess = {key: round((means[key] - typical_mean[key]) / 1000.0, 3) for key in DURATIONS}
            # Rank at the precision we report. An all-slow population is its own
            # baseline, so the first dictionary entry cannot identify a culprit.
            peak = max(excess.values())
            leaders = [key for key in DURATIONS if excess[key] == peak and peak > 0]
            ticks = [int(row["phase_ticks"]) for row in slow]
            per_tick = [int(row["phase_physics_usec"]) / int(row["phase_ticks"]) for row in slow if int(row["phase_ticks"]) > 0]
            group.update({
                "wall_ms": _ms([row["wall_usec"] for row in slow]),
                "phases_mean_ms": {key: round(value / 1000.0, 3) for key, value in means.items()},
                "excess_mean_ms": excess,
                "largest_excess": leaders[0] if len(leaders) == 1 else None,
                "largest_excess_status": "unique" if len(leaders) == 1 else "tie" if leaders else "no_contrast",
                "largest_excess_phases": leaders,
                "ticks": {"median": statistics.median(ticks), "max": max(ticks)},
                "physics_per_tick_ms": _ms(per_tick)["median"],
                "tick_max_ms": _ms([int(row["phase_tick_max_usec"]) for row in slow])["median"],
                "drawn_fraction": round(sum(int(row["phase_drawn"]) for row in slow) / len(slow), 4),
            })
        groups.append(group)
    result["slow"] = groups
    return result


def analyse(directory: Path, phase: str | None = None, slow_ms: tuple[float, ...] = DEFAULT_SLOW_MS,
            *, require_receipt: bool = False) -> list[dict]:
    """Summarize each case phase. Loose historical streams are explicitly unverified."""
    cases = {item.parent for pattern in (STREAM_NAME, "frametimes.json") for item in directory.rglob(pattern)}
    if not cases:
        raise ValueError(f"no {STREAM_NAME} under {directory}")
    results = []
    for case in sorted(cases):
        names = phase_names(case)
        rows, integrity = _load_rows(case, require_receipt)
        by_phase: dict[int, list[dict]] = {}
        for row in rows:
            index = row.get("phase_index")
            if isinstance(index, (int, float)) and math.isfinite(index):
                by_phase.setdefault(int(index), []).append(row)
        for index in sorted(by_phase):
            name = names.get(index, f"phase-{index}")
            if phase is not None and name != phase:
                continue
            results.append({"case": str(case), "phase_index": index, "phase": name, "stream_integrity": integrity,
                            **summarize(by_phase[index], slow_ms)})
    return results


def render_text(results: list[dict]) -> str:
    lines = []
    for item in results:
        lines.append(f"{item['case']} :: {item['phase']} (#{item['phase_index']}) frames={item['frames']} "
                     f"valid={item.get('valid', 0)} stream={item['stream_integrity']}")
        if item.get("phase_metrics") != "present":
            lines.append("  no phase metrics in this stream")
            continue
        if "typical" not in item:
            lines.append("  no valid phase splits in this stream")
            continue
        typical = item["typical"]
        lines.append(f"  typical: wall {typical['wall_ms']} ms, ticks {typical['ticks']}, drawn {typical['drawn_fraction']}")
        lines.append("    " + ", ".join(f"{key} {value}" for key, value in typical["phases_ms"].items()))
        for group in item["slow"]:
            if not group["frames"]:
                lines.append(f"  > {group['threshold_ms']} ms: none")
                continue
            leaders = group["largest_excess_phases"]
            if not leaders:
                detail = "no positive excess at reported precision"
            elif len(leaders) > 1:
                detail = "largest excess tied across " + ", ".join(leaders)
            else:
                detail = f"largest excess in {leaders[0]} ({LABELS[leaders[0]]})"
            lines.append(f"  > {group['threshold_ms']} ms: {group['frames']} frames, wall median {group['wall_ms']['median']} ms, "
                         f"ticks median {group['ticks']['median']} (max {group['ticks']['max']}), "
                         f"physics/tick {group['physics_per_tick_ms']} ms, {detail}")
            lines.append("    mean excess over all valid frames (ms): " + ", ".join(
                f"{key} {value:+.3f}" for key, value in group["excess_mean_ms"].items()))
    return "\n".join(lines)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0], allow_abbrev=False)
    parser.add_argument("directory", type=Path, help="a GOD TEST run, case or suite directory")
    parser.add_argument("--phase", help="only this tour phase, e.g. runway_circuit")
    parser.add_argument("--slow-ms", type=float, action="append", help="slow-frame threshold; repeatable (default 16.7 and 33.3)")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)
    try:
        results = analyse(args.directory, args.phase, tuple(args.slow_ms) if args.slow_ms else DEFAULT_SLOW_MS,
                          require_receipt=True)
        if not results:
            raise ValueError("no matching phase rows")
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError, OverflowError, RecursionError) as error:
        print(f"frame_phases: {error}", file=sys.stderr)
        return 2
    print(json.dumps(results, indent=2) if args.json else render_text(results))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
