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
    require(isinstance(value, str) and value and value == value.strip(), f"invalid {label}")
    return value


def unique_fields(pairs):
    result = {}
    for field, value in pairs:
        require(field not in result, f"duplicate JSON key: {field}")
        result[field] = value
    return result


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
    require(key["start_choice"] in ("runway", "airborne") and key["input_mode"] in ("auto", "keyboard")
            and key["prefetch_mode"] in ("scene", "trim", "scene_trim", "off")
            and key["home_dwell_requested_msec"] <= 30000 and key["prefetch_delay_msec"] <= 10000,
            "unsupported probe options")
    key.update(engine=name(report["engine"]["string"], "engine"),
               engine_hash=name(report["engine"]["hash"], "engine hash"),
               viewport_size=size, cycles_per_file=len(cycles),
               landscape=name(cycles[0]["loading"]["landscape"], "landscape"))
    return key


def check_phases(loading, accepted, total, feedback):
    # Legacy receipts only record work. Current checkpoints partition the
    # interval from the first checkpoint to _finish_flight_loading exactly.
    phases = loading["phases"]
    require(isinstance(phases, list) and phases, "missing loading phases")
    split = "checkpoint_wait_usec" in phases[0]
    elapsed = 0
    end = None
    for phase in phases:
        name(phase["stage"], "stage")
        require(("checkpoint_wait_usec" in phase) == ("started_usec" in phase) == split,
                "mixed phase fields")
        work = count(phase["work_usec"], "stage time")
        if split:
            start = count(phase["started_usec"], "phase start", 1)
            wait = count(phase["checkpoint_wait_usec"], "checkpoint wait")
            if end is None:
                require(accepted <= start <= accepted + feedback <= start + wait,
                        "first checkpoint misses feedback")
            else:
                require(start == end, "gap or overlap between phases")
            end = start + wait + work
            elapsed += wait
        elapsed += work
    require(elapsed <= total, "stage times exceed loading")
    require(not split or end == accepted + total, "phase end differs from completion")
    return split


def check_cycle(cycle, number, key, earliest_home, first_home):
    require(count(cycle["cycle"], "cycle") == number, "out-of-order cycle")
    require(cycle["paused_at_first_draw"] is False and cycle["holds_at_first_draw"] == {},
            "paused or held first draw; inspect this run separately")
    require("camera_handoff" not in cycle, "camera observation in timing sample")
    require(count(cycle["home_dwell"]["requested_msec"], "dwell") == key["home_dwell_requested_msec"],
            "inconsistent dwell")
    loading = cycle["loading"]
    require("sound_preparation_stamps" not in loading, "exclude sound tracing")
    require(loading["status"] == "ready" and loading["aircraft"] == key["aircraft_id"]
            and loading["landscape"] == key["landscape"], "unexpected launch route or status")
    feedback, ready, draw, active, returned = [
        count(cycle[k + "_usec"], k, 1) for k in
        ("loading_first_draw", "fly_ready", "fly_first_draw", "active_at_first_draw", "return_first_draw")
    ]
    require(feedback <= ready <= draw == active, "inconsistent click timestamps")
    require(count(cycle["return_sync_usec"], "return dispatch") <= returned, "return predates dispatch")
    dwell = count(cycle["home_dwell"]["elapsed_usec"], "elapsed dwell")
    require(dwell >= key["home_dwell_requested_msec"] * 1000
            and dwell + ready <= count(cycle["home_to_ready_usec"], "Home to ready"), "invalid Home dwell")
    accepted = count(loading["accepted_usec"], "launch timestamp", 1)
    internal = count(loading["feedback_usec"], "feedback", 1)
    total = count(loading["total_usec"], "total", 1)
    # The probe starts the click clock before the app accepts the launch.
    offset = feedback - internal
    require(0 <= offset <= accepted and internal <= total and offset + total <= ready,
            "loading outside click interval")
    intervals = cycle["handoff_frames_usec"]
    require(isinstance(intervals, list) and 1 <= len(intervals) <= 7200, "invalid gap count")
    for gap in intervals:
        count(gap, "handoff interval")
    dispatch = count(cycle["fly_sync_usec"], "Fly dispatch")
    require(0 < sum(intervals) <= 60000000, "invalid handoff duration")
    require(dispatch + sum(intervals) <= ready, "handoff exceeds readiness interval")
    require(type(cycle["return_staged"]) is bool, "invalid return path")
    split = check_phases(loading, accepted, total, internal)
    begin = accepted - offset
    if split:
        # The first checkpoint starts in the synchronous signal handler.
        first = loading["phases"][0]["started_usec"] - begin
        require(first <= dispatch <= feedback, "dispatch outside first checkpoint")
    home = begin + ready - cycle["home_to_ready_usec"]
    require(home >= earliest_home, "invalid or overlapping Home clock")
    if number == 1 and first_home is not None:
        require(home == count(first_home, "first Home timestamp"), "first Home clock mismatch")
    # A further process frame and then end_flight() precede the next Home.
    return split, begin + draw + cycle["return_sync_usec"]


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
    observed = set()
    groups = defaultdict(list)
    inputs = []
    for path in paths:
        try:
            report = json.loads(path.read_bytes(), object_pairs_hook=unique_fields)
            digest = hashlib.sha256(json.dumps(report, sort_keys=True, allow_nan=False).encode()).hexdigest()
            require(digest not in seen, "duplicate receipt")
            seen.add(digest)
            key = signature(report)
            earliest_home = 0
            for i, cycle in enumerate(report["cycles"], 1):
                key["has_checkpoint_wait"], earliest_home = check_cycle(
                    cycle, i, key, earliest_home, report.get("home_first_draw_engine_elapsed_usec"))
                key["return_staged"] = cycle["return_staged"]
                if signature_ref is None:
                    signature_ref = key.copy()
                mismatch = [field for field in key if key[field] != signature_ref[field]]
                require(not mismatch, f"mixed configurations: {mismatch}")
                # A relabelled copy can change the file digest or cycle number.
                identity = (cycle["loading"]["accepted_usec"], cycle["fly_ready_usec"],
                            cycle["fly_sync_usec"], tuple(cycle["handoff_frames_usec"]))
                require(identity not in observed, f"suspected duplicate cycle {i}")
                observed.add(identity)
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
