"""UI-34c / DT-11a. Reduce existing fixed-wing loading_probe.gd receipts offline.

Pass one role and configuration per invocation. This is a diagnostic, not an
acceptance verdict. Visibility, actual backend, user input and host identity
need independent evidence. Files are read only, with no engine or GPU required.
"""

import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
from statistics import median


def require(ok, message):
    if not ok:
        raise ValueError(message)


def count(value, name, minimum=0):
    require(type(value) is int and minimum <= value <= 2**63 - 1, f"invalid {name}")
    return value


def name(value, label):
    require(isinstance(value, str) and value.strip(), f"missing {label}")
    return value


def signature(report):
    require(report["format"] == "openrc-loading-probe v1" and report["complete"] is True,
            "expected a complete v1 loading probe")
    require(report["camera_observation_enabled"] is False, "exclude camera readbacks")
    require(report["display_server"].lower() != "headless", "expected a rendered run")
    shutdown = report["shutdown"]
    for key in ("audio_released", "preparation_drained", "settings_removed"):
        require(shutdown[key] is True, f"shutdown incomplete: {key}")
    require(count(shutdown["remaining_playbacks"], "remaining playbacks") == 0, "audio pending")
    cycles = report["cycles"]
    require(isinstance(cycles, list) and 1 <= len(cycles) <= 50, "expected 1..50 cycles")
    size = report["viewport_size"]
    require(isinstance(size, list) and len(size) == 2, "invalid viewport_size")
    for dimension in size:
        count(dimension, "dimension", 1)
    fields = ("aircraft_id", "start_choice", "renderer", "display_server", "adapter",
              "input_mode", "prefetch_mode", "cache_state")
    key = {k: name(report[k], k) for k in fields}
    for k in ("home_dwell_requested_msec", "prefetch_delay_msec", "max_fps", "vsync_mode"):
        key[k] = count(report[k], k)
    key.update(engine=name(report["engine"]["string"], "engine"),
               engine_hash=name(report["engine"]["hash"], "engine hash"),
               viewport_size=size, cycles_per_file=len(cycles),
               landscape=name(cycles[0]["loading"]["landscape"], "landscape"))
    return key


def check_cycle(cycle, number, key):
    require(count(cycle["cycle"], "cycle") == number, "out-of-order cycle")
    require(cycle["paused_at_first_draw"] is False and cycle["holds_at_first_draw"] == {},
            "paused or held first draw; inspect this run separately")
    require("camera_handoff" not in cycle, "camera observation in timing sample")
    require(count(cycle["home_dwell"]["requested_msec"], "dwell") == key["home_dwell_requested_msec"],
            "inconsistent dwell")
    loading = cycle["loading"]
    require(loading["status"] == "ready" and loading["aircraft"] == key["aircraft_id"]
            and loading["landscape"] == key["landscape"], "unexpected launch route or status")
    feedback, ready, draw, active, _ = [
        count(cycle[k + "_usec"], k, 1) for k in
        ("loading_first_draw", "fly_ready", "fly_first_draw", "active_at_first_draw", "return_first_draw")
    ]
    require(feedback <= ready <= draw == active, "inconsistent click timestamps")
    intervals = cycle["handoff_frames_usec"]
    require(isinstance(intervals, list) and intervals, "no handoff intervals")
    for gap in intervals:
        count(gap, "handoff interval")
    dispatch = count(cycle["fly_sync_usec"], "Fly dispatch")
    require(dispatch + sum(intervals) <= ready, "handoff exceeds readiness interval")
    require(type(cycle["return_staged"]) is bool, "invalid return path")
    phases = loading["phases"]
    require(isinstance(phases, list) and phases, "missing loading phases")
    formats = set()
    for phase in phases:
        name(phase["stage"], "stage")
        count(phase["work_usec"], "stage time")
        split = "checkpoint_wait_usec" in phase
        if split:
            count(phase["checkpoint_wait_usec"], "checkpoint wait")
        formats.add(split)
    require(len(formats) == 1, "mixed phase fields")
    return formats.pop()


def milliseconds(us):
    return round(us / 1000, 4)


def reduce_group(cycles):
    # Median of per-cycle nearest-rank p95s. Pool only exceedance counts.
    windows = [sorted(c["handoff_frames_usec"]) for c in cycles]
    p95 = [w[(95 * len(w) - 1) // 100] for w in windows]
    result = {
        "cycles": len(cycles),
        "intervals": sum(map(len, windows)),
        "median_cycle_p95_ms": milliseconds(median(p95)),
        "worst_gap_ms": milliseconds(max(w[-1] for w in windows)),
        "intervals_over_ms": {str(t): sum(g > 1000 * t for w in windows for g in w)
                              for t in (33, 50, 100)},
    }
    for metric in ("fly_sync", "loading_first_draw", "fly_ready", "fly_first_draw", "return_first_draw"):
        values = [c[metric + "_usec"] for c in cycles]
        result[metric + "_ms"] = {"median": milliseconds(median(values)),
                                  "worst": milliseconds(max(values))}
    # Repeated labels are common. Aggregate within a cycle before ranking across cycles.
    stages = defaultdict(list)
    for cycle in cycles:
        totals = defaultdict(int)
        for phase in cycle["loading"]["phases"]:
            totals[phase["stage"]] += phase["work_usec"]
        for stage, total in totals.items():
            stages[stage].append(total)
    result["stage_work_ms"] = [
        {"stage": stage, "cycles_present": len(values), "median_when_present": milliseconds(median(values)),
         "worst": milliseconds(max(values))}
        for stage, values in sorted(stages.items(), key=lambda item: -median(item[1]))
    ]
    return result


def summarize(paths):
    signature_ref = None
    seen = set()
    groups = defaultdict(list)
    inputs = []
    for path in paths:
        try:
            report = json.loads(path.read_bytes())
            digest = hashlib.sha256(json.dumps(report, sort_keys=True, allow_nan=False).encode()).hexdigest()
            require(digest not in seen, "duplicate receipt")
            seen.add(digest)
            key = signature(report)
            for i, cycle in enumerate(report["cycles"], 1):
                key["has_checkpoint_wait"] = check_cycle(cycle, i, key)
                key["return_staged"] = cycle["return_staged"]
                if signature_ref is None:
                    signature_ref = key.copy()
                mismatch = [field for field in key if key[field] != signature_ref[field]]
                require(not mismatch, f"mixed configurations: {mismatch}")
                groups["first" if i == 1 else "repeat"].append(cycle)
            inputs.append(str(path))
        except (OSError, ValueError, KeyError, IndexError, AttributeError, TypeError) as exc:
            raise ValueError(f"{path}: {exc}") from exc
    require(inputs, "no reports")
    return {"inputs": inputs, "configuration": signature_ref,
            "scope": "Gaps exclude synchronous Fly dispatch. Stage work is elapsed time. No presentation or control verdict.",
            **{group: reduce_group(cycles) for group, cycles in groups.items()}}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", type=Path, nargs="+")
    args = parser.parse_args()
    try:
        print(json.dumps(summarize(args.reports), indent=2))
    except ValueError as error:
        parser.error(str(error))
