#!/usr/bin/env python3
"""Compact per-case summaries of a retained performance-tour suite, and a Markdown comparison of two of them.

    python tools/godtest/tour_compact.py summarize SUITE_DIR [--host NAME] [--label LABEL] [--source SHA] [--out FILE]
    python tools/godtest/tour_compact.py compare OLD.json NEW.json [--phase runway_circuit]

Read-only: summaries come from each case's `report.json`, `runtime.json` and frame stream; nothing in the suite is rewritten.
`write(suite)` is the runner's entry point: it saves `SUITE_DIR/tour-compact.json` (the only file it creates) with the host from
`platform.node()`, the suite directory name as label and the source from the retained `identity.before.json`/`identity.after.json`.

`physics_per_tick_ms` and `tick_max_ms` are per-frame medians (median of physics time / ticks and of the slowest tick over valid
frames). The 10 December baseline files used a different statistic for those two fields; the compare tables derive per-tick cost
as `physics_ms / ticks_per_frame`, which matches the baselines.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import platform
import statistics
import sys

import frame_phases

MIB = 1048576
ORDER = ("jensen-das-ugly-stik-60", "sebart-avanti-s-a200-p100rx", "f4u-corsair-250")
NAMES = {"jensen-das-ugly-stik-60": "Stik", "sebart-avanti-s-a200-p100rx": "Avanti", "f4u-corsair-250": "Corsair"}
OVERALL = ("fps_mean", "fps_1pct_low", "p50_ms", "p95_ms", "p99_ms", "max_ms", "frames", "hitch_frames", "stall_frames")


def read(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def mib(value):
    return None if value is None else value / MIB


def phase_rows(case: Path) -> dict[int, list[dict]]:
    try:
        name = read(case / "frametimes.json")["stream"]["file"]
        rows = frame_phases.load_rows(case / Path(str(name)).name)
    except (OSError, KeyError, TypeError, ValueError):
        return {}
    grouped: dict[int, list[dict]] = {}
    for row in rows:
        index = row.get("phase_index")
        if isinstance(index, (int, float)):
            grouped.setdefault(int(index), []).append(row)
    return grouped


def stream_figures(rows: list[dict]) -> dict:
    """Typical-frame figures from `frame_phases.summarize`; tick maximum and per-tick cost are per-frame medians."""
    empty = dict.fromkeys(("render_ms", "physics_ms", "physics_per_tick_ms", "process_ms", "ticks_per_frame", "tick_max_ms", "tick_scripts_ms"))
    try:
        typical = frame_phases.summarize(rows).get("typical")
    except ValueError:
        typical = None
    if not typical:
        return empty
    valid = [row for row in rows if row.get("phase_valid") == 1]
    ticked = [row["phase_physics_usec"] / row["phase_ticks"] / 1000 for row in valid if row["phase_ticks"] > 0]
    return {"render_ms": typical["phases_ms"]["render"], "physics_ms": typical["phases_ms"]["physics"],
            "physics_per_tick_ms": round(statistics.median(ticked), 3) if ticked else None,
            "process_ms": typical["phases_ms"]["process"], "ticks_per_frame": typical["ticks"],
            "tick_max_ms": round(statistics.median(row["phase_tick_max_usec"] for row in valid) / 1000, 3),
            "tick_scripts_ms": typical["tick_scripts_ms"]}


def phase_entry(phase: dict, rows: list[dict]) -> dict:
    pacing, frame, pace = phase.get("pacing") or {}, phase.get("frame_ms") or {}, phase.get("simulation_pace") or {}
    counters = phase.get("engine_counters_at_last_sample") or {}
    return {"phase": phase.get("id"), "wall_s": phase.get("wall_seconds"), "frames": pacing.get("frames"),
            "fps_mean": pacing.get("fps_mean"), "fps_1pct_low": pacing.get("fps_1pct_low"),
            "p50_ms": frame.get("p50"), "p95_ms": frame.get("p95"), "p99_ms": frame.get("p99"), "max_ms": frame.get("max"),
            **stream_figures(rows), "sim_pace_status": pace.get("status"), "sim_worst_window": pace.get("worst_window"),
            "sim_max_lag_s": pace.get("maximum_lag_seconds"), "resources": counters.get("resource_count"),
            "static_mem_mib": mib(counters.get("memory_static_bytes")),
            "texture_mem_mib": mib(counters.get("render_texture_memory_bytes"))}


def summarize_case(case: Path) -> dict:
    report = read(case / "report.json")
    grouped = phase_rows(case)
    resources, watch = report.get("resources") or {}, (report.get("frame_watch") or {}).get("overall") or {}
    return {"aircraft": report.get("aircraft"), "backend": (report.get("physics_backend") or {}).get("backend"),
            "case": case.name, "coverage": report.get("coverage"), "data": report.get("data"),
            "performance": report.get("performance"),
            "overall": {key: watch.get(key) for key in OVERALL},
            "phases": [phase_entry(phase, grouped.get(phase.get("index"), [])) for phase in report.get("phases", [])],
            "loading": [{"phase": row.get("phase_id"), "seconds": row.get("seconds"), "target": row.get("target_seconds")}
                        for row in report.get("loading", [])],
            "cpu_percent_mean": resources.get("cpu_percent_mean"), "cpu_percent_peak": resources.get("cpu_percent_peak"),
            "cpu_seconds": resources.get("cpu_seconds"), "rss_peak_mib": mib(resources.get("rss_peak_bytes")),
            "threads_peak": resources.get("threads_peak"),
            "observer_usec": (report.get("metrics") or {}).get("observer_usec")}


def summarize(suite: Path, host: str, label: str, source: str) -> dict:
    cases = sorted(path.parent for path in suite.glob("*/report.json"))
    if not cases:
        raise ValueError(f"no case report.json under {suite}")
    return {"host": host, "label": label, "source": source, "cases": [summarize_case(case) for case in cases]}


def source_of(suite: Path) -> str:
    """Short commit of the first case's retained source identity (suffixed with the file-set digest when the tree was dirty)."""
    for name in ("identity.before.json", "identity.after.json"):
        for path in sorted(suite.glob(f"*/{name}")):
            try:
                identity = read(path)
                commit, digest = identity.get("commit"), identity.get("digest")
            except (OSError, ValueError, AttributeError):
                continue
            if isinstance(commit, str) and commit:
                dirty = identity.get("status") and isinstance(digest, str) and digest
                return f"{commit[:9]}+{digest[:8]}" if dirty else commit[:9]
            if isinstance(digest, str) and digest:
                return digest
    return "unknown"


def write(suite: Path, *, label: str | None = None) -> dict:
    """Save `tour-compact.json` beside the case folders and return it; raises ValueError without any case report."""
    data = summarize(suite, platform.node(), label or suite.resolve().name, source_of(suite))
    (suite / "tour-compact.json").write_text(json.dumps(data, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    return data


def fmt(value, digits=1):
    return "-" if value is None else f"{value:.{digits}f}"


def pair(a, b, digits=1):
    return f"{fmt(a, digits)} / {fmt(b, digits)}"


def phase_of(case: dict, name: str) -> dict:
    return next((p for p in case["phases"] if str(p["phase"]).split("-", 2)[-1] == name), {})


def loading_of(case: dict, name: str):
    return next((row["seconds"] for row in case["loading"] if str(row["phase"]).split("-", 2)[-1] == name), None)


def delta(new, old):
    if new is None or old is None:
        return "-"
    change = round(new - old, 1)
    return "0.0" if change == 0 else f"{change:+.1f}"


def rows_of(old: dict, new: dict):
    """(label, case, previous case of the same aircraft or None) in aircraft order, old file first."""
    for aircraft in ORDER:
        for position, data in enumerate((old, new)):
            for case in data["cases"]:
                if case["aircraft"] == aircraft:
                    before = next((c for c in old["cases"] if c["aircraft"] == aircraft), None) if position else None
                    yield f"{data['host']} {data['label']}", NAMES[aircraft], case, before


def tables(old: dict, new: dict, phase: str) -> str:
    flight = ["| Source | Aircraft | Mean FPS | Δ FPS | 1% low | p50 / p95 / p99 ms | Δ p50 ms | Render ms | Physics ms/tick | Ticks/frame | Worst sim/wall | Max lag s |",
              "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    whole = ["| Source | Aircraft | Startup s | Loading s | Recover FPS / 1% | Pause FPS / 1% | CPU mean / peak % | RSS peak MiB | Threads | Texture MiB |",
             "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for source, name, case, before in rows_of(old, new):
        p = phase_of(case, phase)
        b = phase_of(before, phase) if before else {}
        ticks, physics = p.get("ticks_per_frame"), p.get("physics_ms")
        per_tick = physics / ticks if physics is not None and ticks else None
        window = p.get("sim_worst_window") or {}
        flight.append(f"| {source} | {name} | {fmt(p.get('fps_mean'))} | {delta(p.get('fps_mean'), b.get('fps_mean'))} | {fmt(p.get('fps_1pct_low'))} | "
                      f"{fmt(p.get('p50_ms'))} / {fmt(p.get('p95_ms'))} / {fmt(p.get('p99_ms'))} | {delta(p.get('p50_ms'), b.get('p50_ms'))} | "
                      f"{fmt(p.get('render_ms'))} | {fmt(per_tick, 2)} | {fmt(ticks, 0)} | {fmt(window.get('simulation_wall_ratio'), 2)} | {fmt(p.get('sim_max_lag_s'), 3)} |")
        rec, pause = phase_of(case, "recover"), phase_of(case, "pause")
        whole.append(f"| {source} | {name} | {fmt(loading_of(case, 'startup'))} | {fmt(loading_of(case, 'loading'))} | "
                     f"{pair(rec.get('fps_mean'), rec.get('fps_1pct_low'))} | {pair(pause.get('fps_mean'), pause.get('fps_1pct_low'))} | "
                     f"{pair(case['cpu_percent_mean'], case['cpu_percent_peak'], 0)} | {fmt(case['rss_peak_mib'], 0)} | {fmt(case['threads_peak'], 0)} | {fmt(p.get('texture_mem_mib'), 0)} |")
    return f"## Flight circuit ({phase})\n\n" + "\n".join(flight) + "\n\n## Whole case\n\n" + "\n".join(whole) + "\n"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0], allow_abbrev=False)
    sub = parser.add_subparsers(dest="command", required=True)
    one = sub.add_parser("summarize")
    one.add_argument("suite", type=Path)
    one.add_argument("--host", help="default: this machine's name")
    one.add_argument("--label", help="default: the suite directory name")
    one.add_argument("--source", help="default: the commit in the retained source identity")
    one.add_argument("--out", type=Path)
    two = sub.add_parser("compare")
    two.add_argument("old", type=Path)
    two.add_argument("new", type=Path)
    two.add_argument("--phase", default="runway_circuit")
    args = parser.parse_args(argv)
    try:
        if args.command == "summarize":
            data = summarize(args.suite, args.host or platform.node(), args.label or args.suite.resolve().name, args.source or source_of(args.suite))
            text = json.dumps(data, indent=1, sort_keys=True) + "\n"
            if args.out:
                args.out.write_text(text, encoding="utf-8")
            else:
                sys.stdout.write(text)
        else:
            sys.stdout.write(tables(read(args.old), read(args.new), args.phase))
    except (OSError, ValueError, KeyError) as error:
        print(f"tour_compact: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
