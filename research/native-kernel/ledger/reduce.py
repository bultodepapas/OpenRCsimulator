#!/usr/bin/env python3
"""NK-10 cost ledger: reduce one ledger_probe.gd output to a ledger row (JSON and Markdown).

Per bucket: calls, exclusive and inclusive microseconds per sampled tick. Per group: totals. A checked partition of
the ledger's exclusive time into kernel time by calling group (from the kernel's method_stats), the callback
transition around Simulation.step's direct kernel calls, crossing and marshalling, and the GDScript remainders.
Tick p50/p95/p99 and the Gate P statistic (p95 of 120-tick batch means), closure and whole-tick coverage checks,
and, given the matching control runs, three separate overheads.

With --pristine-timed alone it reduces a pristine kernel row instead: the uninstrumented app's whole tick split by
the kernel's own timers into kernel self, engine reads, the GDScript the kernel called back (exact, since that
GDScript ran uninstrumented) and the rest, with the untimed run (--pristine) as the identity and timer-cost check.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import sys
from typing import Any

ROW_FORMAT = "openrc-nk10-ledger-row v2"
PROBE_FORMAT = "openrc-nk10-ledger-probe v1"
LEDGER_FORMAT = "openrc-nk10-ledger v1"
GROUPS = ("transaction", "session", "crossing", "callback", "observer")
BATCH_TICKS = 120
CLOSURE_LIMIT = 0.05
# The tick root's own inline GDScript (step's body, after its timed children, its direct kernel calls and the callback
# transition are removed) above this share of the whole tick means the buckets do not explain the tick.
ROOT_SELF_SHARE_LIMIT = 0.15
METHOD_COLUMNS = ("calls", "total_ns", "max_ns", "callback_ns", "engine_ns", "nested_ns")
NOT_COVERED = [
    "Headless detached session (session_probe): no rendering, audio, OS input, real-time pacing or frame cost.",
    "Presentation observers are not connected; observer buckets show only what this workload connects "
    "(normally FlightSession._on_sim_stepped).",
    "Time.get_ticks_usec has 1 microsecond resolution: buckets of a few microseconds per call carry rounding, and "
    "wrapper bookkeeping between clock reads is charged to the parent bucket.",
    "Argument marshalling of a call into the kernel happens before the kernel's timer starts and is not measured "
    "on its own: it stays in the calling bucket's GDScript residual (an upper bound).",
    "One aircraft, case and backend per row; the backend is the one the probe observed.",
    "A measurement for the NK-10 record, not a qualification or a Gate P verdict on the accepted host.",
]
KERNEL_SELF_DEFINITION = ("per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped "
                          "engine property reads; nested (kernel methods re-entered from this method's callbacks) is "
                          "already inside callback or engine. A bucket that calls a method is charged self + engine; "
                          "its GDScript callbacks are timed in their own buckets")
PARTITION_DEFINITIONS = {
    "kernel_from_transaction": "measured: kernel self + engine reads of methods only Simulation transaction buckets "
                               "call directly (integrate_tick, arrays_finite, inertia_cached, ...)",
    "step_callback_transition": "residual, upper bound: callback_ns of those methods minus the inclusive time of "
                                "callback buckets entered directly under the tick root; the kernel-to-GDScript "
                                "transition around each callback, wrapper entry bookkeeping and any unwrapped "
                                "callback body",
    "kernel_from_crossing": "measured: kernel self + engine reads of methods only crossing buckets call",
    "kernel_from_other": "measured: kernel self + engine reads of methods only session, callback or observer buckets "
                         "call",
    "crossing_and_marshalling": "residual: crossing-group exclusive time minus its kernel time; GDScript wrapper "
                                "work, argument marshalling and kernel-to-GDScript transitions of the crossing calls",
    "transaction_gdscript_upper_bound": "residual, upper bound: Simulation transaction exclusive time minus its "
                                        "direct kernel time and the callback transition; Simulation's own GDScript "
                                        "(guards, dispatch, commit, remember, publication) plus the argument "
                                        "marshalling of step's direct kernel calls, which cannot be separated here",
    "session_gdscript": "residual: session-group exclusive time minus its kernel time",
    "callback_gdscript": "residual: callback-group exclusive time minus its kernel time",
    "observer_gdscript": "residual: observer-group exclusive time minus its kernel time",
}
PARTITION_LABELS = {
    "kernel_from_transaction": "Kernel, called directly from Simulation transaction (measured)",
    "step_callback_transition": "Callback transition around step's direct kernel calls (upper bound)",
    "kernel_from_crossing": "Kernel, called from crossing wrappers (measured)",
    "kernel_from_other": "Kernel, called from session/callback/observer buckets (measured)",
    "crossing_and_marshalling": "Crossing and marshalling (residual)",
    "transaction_gdscript_upper_bound": "Simulation transaction GDScript + step's direct-call marshalling (upper bound)",
    "session_gdscript": "Session GDScript (residual)",
    "callback_gdscript": "Kernel callbacks, GDScript (residual)",
    "observer_gdscript": "Observers (residual)",
}
RUN_SET = {
    "probe": "timed: OPENRC_LEDGER=1, OPENRC_LEDGER_KERNEL=1",
    "kernel_off": "OPENRC_LEDGER=1, OPENRC_LEDGER_KERNEL=0",
    "off": "OPENRC_LEDGER=0, OPENRC_LEDGER_KERNEL=0 (wrappers present, all timing off)",
    "pristine": "session_probe.gd on the pristine app",
}


class ReduceError(ValueError):
    pass


def percentile(values: list[float], p: float) -> float:
    """Nearest rank, as research/performance/session_baseline.py."""
    if not values:
        raise ReduceError("percentile of no samples")
    ordered = sorted(values)
    return ordered[max(1, math.ceil(p / 100.0 * len(ordered))) - 1]


def tick_stats(samples: list[float]) -> dict | None:
    if not samples:
        return None
    return {"count": len(samples), "mean_usec": sum(samples) / len(samples), "p50_usec": percentile(samples, 50),
            "p95_usec": percentile(samples, 95), "p99_usec": percentile(samples, 99), "max_usec": max(samples)}


def gate_p(samples: list[float], batch: int = BATCH_TICKS) -> dict | None:
    """p95 of consecutive, non-overlapping batch means; an incomplete trailing batch is dropped."""
    means = [sum(samples[i:i + batch]) / batch for i in range(0, len(samples) - batch + 1, batch)]
    if not means:
        return None
    return {"batch_ticks": batch, "batches": len(means), "dropped_ticks": len(samples) - len(means) * batch,
            "p95_batch_mean_usec": percentile(means, 95), "max_batch_mean_usec": max(means),
            "median_batch_mean_usec": percentile(means, 50)}


def _ints(value: Any, size: int, label: str) -> list[int]:
    if not isinstance(value, list) or len(value) != size or not all(
            isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) for v in value):
        raise ReduceError(f"{label} must be {size} finite numbers")
    return [int(v) for v in value]


def _floats(report: dict, key: str) -> list[float]:
    return [float(v) for v in report.get(key) or []]


def load(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise ReduceError(f"{path}: {error}") from error
    if not isinstance(data, dict) or not isinstance(data.get("nk10_ledger"), dict):
        raise ReduceError(f"{path}: not a ledger_probe.gd output (no nk10_ledger)")
    if data["nk10_ledger"].get("format") != PROBE_FORMAT:
        raise ReduceError(f"{path}: expected {PROBE_FORMAT}")
    return data


def run_state(report: dict) -> tuple[bool | None, str]:
    """(GDScript ledger timing on, kernel timing 'on' | 'off' | 'unavailable' | 'unknown') of one probe output."""
    extra = report.get("nk10_ledger")
    if not isinstance(extra, dict):
        return None, "none"
    return extra.get("ledger", {}).get("enabled"), str(extra.get("kernel_timing", "unknown"))


def method_table(stats: Any, kernel_timing: str, warnings: list[str]) -> dict[str, dict] | None:
    if kernel_timing != "on":
        warnings.append(f"kernel method timing was {kernel_timing} in this run; kernel time stays inside the calling "
                        "buckets")
        return None
    if stats is None or stats == {}:
        warnings.append("kernel method_stats unavailable (library or helper without NK-10 timing)")
        return None
    if not isinstance(stats, dict) or not isinstance(stats.get("names"), list):
        raise ReduceError("method_stats must be a dictionary with a names column")
    names = stats["names"]
    columns = {key: _ints(stats.get(key), len(names), f"method_stats.{key}") for key in METHOD_COLUMNS}
    if stats.get("overflow"):
        warnings.append(f"kernel method_stats overflow: {stats.get('overflow')}")
    if stats.get("enabled") is False:
        warnings.append("kernel method_stats report timing disabled although the probe enabled it")
    table = {}
    for i, name in enumerate(names):
        row = {key: columns[key][i] for key in METHOD_COLUMNS}
        row["self_ns"] = row["total_ns"] - row["callback_ns"] - row["engine_ns"]
        row["inside_ns"] = row["total_ns"] - row["callback_ns"]
        table[str(name)] = row
    return table


def reduce(probe: dict, off: dict | None = None, pristine: dict | None = None,
           kernel_off: dict | None = None) -> dict:
    extra = probe["nk10_ledger"]
    ledger = extra.get("ledger")
    if not isinstance(ledger, dict) or ledger.get("format") != LEDGER_FORMAT:
        raise ReduceError(f"ledger must be {LEDGER_FORMAT}")
    if ledger.get("enabled") is not True:
        raise ReduceError("the ledger was disabled (OPENRC_LEDGER=0); reduce the timed run and pass this one as --off")
    errors: list[str] = []
    warnings: list[str] = []
    if probe.get("complete") is not True or extra.get("complete") is not True:
        errors.append(f"incomplete probe: {probe.get('failure') or 'ledger window not captured'}")
    ticks = int(probe.get("completed", {}).get("sample_ticks", 0))
    if ticks < 1:
        raise ReduceError("no completed sample ticks")
    names = ledger.get("names")
    buckets = ledger.get("buckets")
    if not isinstance(names, list) or not isinstance(buckets, list) or len(names) != len(buckets):
        raise ReduceError("ledger names and buckets differ")
    n = len(names)
    root = ledger.get("root")
    if not isinstance(root, int) or not 0 <= root < n:
        raise ReduceError("ledger root is not a bucket index")
    entries = ledger.get("tick_entries", [])
    if not isinstance(entries, list) or any(not isinstance(e, int) or not 0 <= e < n or e == root for e in entries):
        raise ReduceError("ledger tick_entries must be non-root bucket indices")
    col = {key: _ints(ledger.get(key), n, key) for key in (
        "calls", "inclusive_usec", "exclusive_usec", "max_inclusive_usec", "root_calls", "root_inclusive_usec",
        "root_exclusive_usec", "root_child_calls", "root_child_inclusive_usec")}
    samples = [float(v) for v in _ints(ledger.get("root_samples_usec"), len(ledger.get("root_samples_usec") or []),
                                       "root_samples_usec")]
    for key, label in (("unbalanced", "unbalanced ledger frames"), ("root_samples_dropped", "dropped root samples"),
                       ("reset_open_depth", "frames open at reset"), ("open_depth", "frames open at capture")):
        if ledger.get(key):
            errors.append(f"{label}: {ledger.get(key)}")
    if ledger.get("off_thread_calls"):
        warnings.append(f"{ledger['off_thread_calls']} calls to wrapped functions ran off the main thread untimed")
    if col["calls"][root] != ticks:
        errors.append(f"tick root completed {col['calls'][root]} times in {ticks} sample ticks")
    if len(samples) != col["calls"][root] and not ledger.get("root_samples_dropped"):
        warnings.append(f"{len(samples)} root samples for {col['calls'][root]} root calls (nested roots?)")

    # Kernel time, charged (self + engine) to the one group whose buckets declare the method.
    stats = method_table(extra.get("method_stats"), str(extra.get("kernel_timing", "unknown")), warnings)
    method_buckets: dict[str, list[int]] = {}
    for b in buckets:
        for method in b.get("kernel_methods", []):
            method_buckets.setdefault(method, []).append(int(b["index"]))
    charged = {g: {"self": 0.0, "engine": 0.0, "callback": 0.0} for g in GROUPS}
    charged_bucket: dict[int, float] = {}
    ambiguous, unmapped = [], []
    kernel = None
    if stats is not None:
        for method, row in stats.items():
            if row["calls"] == 0:
                continue
            owners = method_buckets.get(method, [])
            groups = {buckets[i]["group"] for i in owners}
            if not owners:
                unmapped.append(method)
            elif len(groups) > 1:
                ambiguous.append(method)
            else:
                group = groups.pop()
                charged[group]["self"] += row["self_ns"] / 1000.0
                charged[group]["engine"] += row["engine_ns"] / 1000.0
                charged[group]["callback"] += row["callback_ns"] / 1000.0
                if len(owners) == 1:
                    charged_bucket[owners[0]] = charged_bucket.get(owners[0], 0.0) + row["inside_ns"] / 1000.0
        per = lambda key: sum(r[key] for r in stats.values()) / 1000.0 / ticks  # noqa: E731
        kernel = {
            "source": extra.get("method_stats_source"), "definition": KERNEL_SELF_DEFINITION,
            "self_usec_per_tick": per("self_ns"), "total_usec_per_tick": per("total_ns"),
            "callback_usec_per_tick": per("callback_ns"), "engine_usec_per_tick": per("engine_ns"),
            "nested_usec_per_tick": per("nested_ns"),
            "methods": {m: {"calls_per_tick": r["calls"] / ticks, "self_usec_per_tick": r["self_ns"] / 1000.0 / ticks,
                            "total_usec_per_tick": r["total_ns"] / 1000.0 / ticks,
                            "callback_usec_per_tick": r["callback_ns"] / 1000.0 / ticks,
                            "engine_usec_per_tick": r["engine_ns"] / 1000.0 / ticks,
                            "nested_usec_per_tick": r["nested_ns"] / 1000.0 / ticks,
                            "max_usec": r["max_ns"] / 1000.0,
                            "buckets": [buckets[i]["id"] for i in method_buckets.get(m, [])]}
                        for m, r in sorted(stats.items()) if r["calls"]},
            "ambiguous_methods": sorted(ambiguous), "unmapped_methods": sorted(unmapped),
            "note": "self_usec_per_tick here sums every method; the partition below charges only methods with one "
                    "declaring group, so ambiguous and unmapped methods stay inside the residuals",
        }
        if ambiguous:
            warnings.append("kernel methods called from buckets of several groups stay inside those buckets' "
                            "residuals: " + ", ".join(sorted(ambiguous)))
        if unmapped:
            warnings.append("kernel methods with no declaring bucket stay inside their caller's residual: "
                            + ", ".join(sorted(unmapped)))

    rows = []
    for b in buckets:
        i = int(b["index"])
        rows.append({
            "id": b["id"], "group": b["group"], "file": b["file"], "function": b["function"],
            "calls_per_tick": col["calls"][i] / ticks,
            "exclusive_usec_per_tick": col["exclusive_usec"][i] / ticks,
            "inclusive_usec_per_tick": col["inclusive_usec"][i] / ticks,
            "in_root_exclusive_usec_per_tick": col["root_exclusive_usec"][i] / ticks,
            "root_child_inclusive_usec_per_tick": col["root_child_inclusive_usec"][i] / ticks,
            "max_inclusive_usec": col["max_inclusive_usec"][i],
            "kernel_usec_per_tick": charged_bucket.get(i, 0.0) / ticks if stats is not None else None,
        })
    groups = {}
    for g in GROUPS:
        members = [r for r in rows if r["group"] == g]
        exclusive = sum(r["exclusive_usec_per_tick"] for r in members)
        in_root = sum(r["in_root_exclusive_usec_per_tick"] for r in members)
        kernel_us = (charged[g]["self"] + charged[g]["engine"]) / ticks if stats is not None else None
        groups[g] = {"buckets": len(members), "called_buckets": sum(1 for r in members if r["calls_per_tick"]),
                     "exclusive_usec_per_tick": exclusive, "in_root_exclusive_usec_per_tick": in_root,
                     "outside_root_exclusive_usec_per_tick": exclusive - in_root,
                     "kernel_usec_per_tick": kernel_us}

    split = partition(groups, rows, charged, ticks, stats is not None, errors, warnings)

    root_inclusive = col["root_inclusive_usec"][root]
    sum_under_root = sum(col["root_exclusive_usec"])
    within = {"root_inclusive_usec": root_inclusive, "sum_exclusive_under_root_usec": sum_under_root,
              "relative_difference": (sum_under_root - root_inclusive) / root_inclusive if root_inclusive else None}
    within["flag"] = within["relative_difference"] is None or abs(within["relative_difference"]) > CLOSURE_LIMIT
    simulation = _floats(probe, "simulation_usec")
    tick_usec = _floats(probe, "tick_usec")
    independent = None
    if len(simulation) == ticks:
        total = sum(simulation)
        independent = {"stopwatch": "session_probe simulation_usec (Simulation._physics_process around step)",
                       "stopwatch_usec": total, "root_inclusive_usec": root_inclusive,
                       "relative_difference": (root_inclusive - total) / total if total else None}
        independent["flag"] = independent["relative_difference"] is None \
            or abs(independent["relative_difference"]) > CLOSURE_LIMIT
    else:
        warnings.append("no per-tick stopwatch in this run (observer=off?); independent and coverage checks skipped")
    coverage = None
    root_self = col["root_exclusive_usec"][root] / ticks
    root_kernel = charged_bucket.get(root, 0.0) / ticks if stats is not None else None
    transition = split["lines"]["step_callback_transition"]["usec_per_tick"]
    root_inline = root_self - (root_kernel or 0.0) - (transition or 0.0)
    if len(tick_usec) == ticks:
        whole = sum(tick_usec) / ticks
        covered = (root_inclusive + sum(col["inclusive_usec"][e] for e in entries)) / ticks
        uncovered = whole - covered
        coverage = {
            "stopwatch": "session_probe tick_usec (FlightSession._physics_process + Simulation._physics_process)",
            "tick_entries": [names[e] for e in entries],
            "whole_tick_usec_per_tick": whole, "covered_usec_per_tick": covered,
            "uncovered_usec_per_tick": uncovered, "uncovered_share": uncovered / whole if whole else None,
            "root_inline_self_usec_per_tick": root_inline,
            "root_inline_self_share": root_inline / whole if whole else None,
            "root_inline_self_share_limit": ROOT_SELF_SHARE_LIMIT,
        }
        if not entries:
            warnings.append("the bucket table names no tick entries outside the root; coverage counts the root only")
        if uncovered < 0:
            errors.append(f"ledger coverage exceeds the whole-tick stopwatch by {-uncovered:.2f} us/tick: a tick entry "
                          "ran outside the stopwatch")
        coverage["uncovered_flag"] = coverage["uncovered_share"] is None \
            or abs(coverage["uncovered_share"]) > CLOSURE_LIMIT
        coverage["root_inline_flag"] = coverage["root_inline_self_share"] is None \
            or coverage["root_inline_self_share"] > ROOT_SELF_SHARE_LIMIT
    closure = {
        "limit": CLOSURE_LIMIT,
        "root_self_share_limit": ROOT_SELF_SHARE_LIMIT,
        "within_root": within,
        "independent": independent,
        "coverage": coverage,
        "root_self": {"usec_per_tick": root_self, "kernel_usec_per_tick": root_kernel,
                      "callback_transition_usec_per_tick": transition,
                      "inline_gdscript_upper_bound_usec_per_tick": root_inline,
                      "note": "the tick root's own body after its timed children: direct kernel calls, the callback "
                              "transition and inline guards/dispatch with their argument marshalling"},
        "flag": within["flag"] or bool(independent and independent["flag"])
        or bool(coverage and (coverage["uncovered_flag"] or coverage["root_inline_flag"])),
        "definitions": "within_root sums every bucket's exclusive time while the root is open (root self included) "
                       "against the root's inclusive time; it closes by construction and catches ledger faults. "
                       "independent compares the root's inclusive time with the stopwatch around the same call. "
                       "coverage compares root inclusive + tick-entry inclusive time with the whole-tick stopwatch "
                       "and flags an uncovered remainder above the limit or a root inline self share above "
                       f"{ROOT_SELF_SHARE_LIMIT:.0%} of the tick",
    }

    tick_section = {
        "root": names[root], "samples": len(samples), "root_ledger": tick_stats(samples),
        "gate_p_root": gate_p(samples),
        "probe_simulation": tick_stats(simulation), "gate_p_probe_simulation": gate_p(simulation),
        "probe_tick": tick_stats(tick_usec), "gate_p_probe_tick": gate_p(tick_usec),
        "gate_p_definition": f"p95 (nearest rank) of consecutive {BATCH_TICKS}-tick batch means; the trailing "
                             "incomplete batch is dropped",
    }
    if pristine is not None:
        tick_section.update({
            "pristine_simulation": tick_stats(_floats(pristine, "simulation_usec")),
            "gate_p_pristine_simulation": gate_p(_floats(pristine, "simulation_usec")),
            "pristine_tick": tick_stats(_floats(pristine, "tick_usec")),
            "gate_p_pristine_tick": gate_p(_floats(pristine, "tick_usec"))})
    overhead = overhead_section(probe, off, pristine, kernel_off) if off or pristine or kernel_off else None
    return {
        "format": ROW_FORMAT,
        "identity": {key: probe.get(key) for key in ("aircraft_id", "case_id", "observer", "fingerprint",
                                                       "solver_sha256", "aircraft_sha256", "trim_profile")},
        "backend": probe.get("backend", {}).get("actual"), "machine": probe.get("machine"),
        "sample_ticks": ticks, "warmup_ticks": probe.get("completed", {}).get("warmup_ticks"),
        "kernel_timing": extra.get("kernel_timing"),
        "buckets": rows, "groups": groups, "split": split, "kernel": kernel, "tick": tick_section,
        "closure": closure, "overhead": overhead, "errors": errors, "warnings": warnings,
        "valid_for_record": not errors and not closure["flag"],
        "not_covered": NOT_COVERED,
    }


def partition(groups: dict, rows: list[dict], charged: dict, ticks: int, have_kernel: bool,
              errors: list[str], warnings: list[str]) -> dict:
    """Split the ledger's exclusive time into lines that sum back to it exactly. Nothing is clamped."""
    exclusive = {g: groups[g]["exclusive_usec_per_tick"] for g in GROUPS}
    lines: dict[str, dict] = {}

    def line(key: str, value: float | None, kind: str, detail: dict | None = None) -> None:
        lines[key] = {"label": PARTITION_LABELS[key], "kind": kind, "usec_per_tick": value,
                      "definition": PARTITION_DEFINITIONS[key], **(detail or {})}
        if value is not None and value < 0:
            errors.append(f"negative {kind} line '{PARTITION_LABELS[key]}': {value:.3f} us/tick")

    if have_kernel:
        k = {g: (charged[g]["self"] + charged[g]["engine"]) / ticks for g in GROUPS}
        callback_ns_tx = charged["transaction"]["callback"] / ticks
        entered = sum(r["root_child_inclusive_usec_per_tick"] for r in rows if r["group"] == "callback")
        transition = callback_ns_tx - entered
        line("kernel_from_transaction", k["transaction"], "measured",
             {"self_usec_per_tick": charged["transaction"]["self"] / ticks,
              "engine_usec_per_tick": charged["transaction"]["engine"] / ticks})
        line("step_callback_transition", transition, "upper bound",
             {"kernel_callback_usec_per_tick": callback_ns_tx, "callback_buckets_entered_usec_per_tick": entered})
        line("kernel_from_crossing", k["crossing"], "measured",
             {"self_usec_per_tick": charged["crossing"]["self"] / ticks,
              "engine_usec_per_tick": charged["crossing"]["engine"] / ticks})
        other = sum(k[g] for g in ("session", "callback", "observer"))
        line("kernel_from_other", other, "measured")
        line("crossing_and_marshalling", exclusive["crossing"] - k["crossing"], "residual")
        line("transaction_gdscript_upper_bound", exclusive["transaction"] - k["transaction"] - transition,
             "upper bound")
        line("session_gdscript", exclusive["session"] - k["session"], "residual")
        line("callback_gdscript", exclusive["callback"] - k["callback"], "residual")
        line("observer_gdscript", exclusive["observer"] - k["observer"], "residual")
        direct = {"usec_per_tick": k["transaction"] + transition, "measured_kernel_usec_per_tick": k["transaction"],
                  "transition_upper_bound_usec_per_tick": transition,
                  "note": "kernel time measured; the transition is an upper bound; the argument marshalling of these "
                          "calls is not separable and stays in the transaction upper bound. Not additive with "
                          "the partition (both lines are already in it)"}
    else:
        for key in ("kernel_from_transaction", "step_callback_transition", "kernel_from_crossing", "kernel_from_other"):
            line(key, None, "unavailable")
        line("crossing_and_marshalling", exclusive["crossing"], "residual including kernel time")
        line("transaction_gdscript_upper_bound", exclusive["transaction"], "upper bound including kernel time")
        line("session_gdscript", exclusive["session"], "residual including kernel time")
        line("callback_gdscript", exclusive["callback"], "residual including kernel time")
        line("observer_gdscript", exclusive["observer"], "residual including kernel time")
        direct = {"usec_per_tick": None, "note": "kernel method_stats unavailable: step's direct kernel crossings "
                                                 "stay inside the transaction line"}
    total = sum(exclusive.values())
    summed = sum(v["usec_per_tick"] for v in lines.values() if v["usec_per_tick"] is not None)
    if abs(summed - total) > 1e-6 * max(1.0, abs(total)):
        errors.append(f"partition does not sum to the ledger's exclusive time: {summed:.6f} vs {total:.6f} us/tick")
    return {"lines": lines, "ledger_exclusive_usec_per_tick": total, "partition_sum_usec_per_tick": summed,
            "direct_kernel_crossings_from_step": direct,
            "note": "the lines partition the ledger's exclusive time exactly; 'measured' lines come from kernel timers, "
                    "'residual' and 'upper bound' lines are what remains and are reported, never clamped"}


def _comparable(a: dict, b: dict) -> list[str]:
    reasons = []
    for key in ("aircraft_id", "case_id", "observer", "fingerprint", "final_tick", "completed"):
        if a.get(key) != b.get(key):
            reasons.append(f"{key}: {a.get(key)!r} != {b.get(key)!r}")
    if a.get("backend", {}).get("actual") != b.get("backend", {}).get("actual"):
        reasons.append("backend identity differs")
    return reasons


def overhead_section(probe: dict, off: dict | None, pristine: dict | None, kernel_off: dict | None) -> dict:
    def means(report: dict) -> dict:
        sim, tick = _floats(report, "simulation_usec"), _floats(report, "tick_usec")
        return {"simulation_mean_usec": sum(sim) / len(sim) if sim else None,
                "simulation_p50_usec": percentile(sim, 50) if sim else None,
                "tick_mean_usec": sum(tick) / len(tick) if tick else None,
                "tick_p50_usec": percentile(tick, 50) if tick else None}
    probe_ledger, probe_kernel = run_state(probe)
    expected = {"kernel_off": (True, ("off", "unavailable")), "off": (False, ("off", "unavailable")), "pristine": (None, ("none",))}
    out: dict[str, Any] = {"runs": {"probe": {"state": RUN_SET["probe"], "kernel_timing": probe_kernel,
                                              **means(probe)}},
                           "note": "single-run differences between separate processes; host noise is not removed, so a "
                                   "difference of a microsecond or two, or a negative one, is not resolved"}
    for label, other in (("kernel_off", kernel_off), ("off", off), ("pristine", pristine)):
        if other is None:
            continue
        reasons = _comparable(probe, other)
        ledger_on, kernel_state = run_state(other)
        want_ledger, want_kernel = expected[label]
        if ledger_on is not want_ledger or kernel_state not in want_kernel:
            reasons.append(f"run state is ledger={ledger_on}, kernel={kernel_state}; expected {RUN_SET[label]}")
        if reasons:
            raise ReduceError(f"--{label.replace('_', '-')} run does not match: " + "; ".join(reasons))
        out["runs"][label] = {"state": RUN_SET[label], "kernel_timing": kernel_state, **means(other)}

    def diff(a: str, b: str, definition: str, require: bool = True) -> dict:
        x, y = out["runs"].get(a), out["runs"].get(b)
        values = {key: (x[f"{key}_usec"] - y[f"{key}_usec"]) if require and x and y
                  and x.get(f"{key}_usec") is not None and y.get(f"{key}_usec") is not None else None
                  for key in ("simulation_mean", "tick_mean")}
        return {**values, "definition": definition}
    out["gdscript_wrappers_usec_per_tick"] = diff("off", "pristine", "--off minus --pristine: wrappers present, all "
                                                  "timing off, versus the pristine app")
    out["gdscript_timing_usec_per_tick"] = diff("kernel_off", "off", "--kernel-off minus --off: GDScript ledger "
                                                "timing on versus off, kernel timers off in both")
    out["kernel_timers_usec_per_tick"] = diff("probe", "kernel_off", "--probe minus --kernel-off: kernel timers on "
                                              "versus off, GDScript ledger on in both", probe_kernel == "on")
    out["total_usec_per_tick"] = diff("probe", "pristine", "--probe minus --pristine")
    return out


def _f(value: Any, digits: int = 2) -> str:
    if value is None:
        return "–"
    if isinstance(value, float):
        return f"{value:.{digits}f}"
    return str(value)


def markdown(row: dict) -> str:
    ident = row["identity"]
    backend = row.get("backend") or {}
    lines = [f"# NK-10 ledger row: {ident.get('aircraft_id')} / {ident.get('case_id')} / "
             f"{backend.get('backend', 'unknown')}", "",
             f"{row['sample_ticks']} sampled ticks after {row['warmup_ticks']} warmup; kernel timing "
             f"{row.get('kernel_timing')}; fingerprint `{str(ident.get('fingerprint'))[:16]}…`; valid for record: "
             f"**{row['valid_for_record']}**.", ""]
    tick = row["tick"]
    lines += ["## Tick", "", "| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |",
              "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for label, stats_key, gate_key in (("Ledger root (`" + tick["root"] + "`)", "root_ledger", "gate_p_root"),
                                       ("Probe Simulation stopwatch", "probe_simulation", "gate_p_probe_simulation"),
                                       ("Probe session + simulation", "probe_tick", "gate_p_probe_tick"),
                                       ("Pristine Simulation stopwatch", "pristine_simulation",
                                        "gate_p_pristine_simulation"),
                                       ("Pristine session + simulation", "pristine_tick", "gate_p_pristine_tick")):
        s, g = tick.get(stats_key), tick.get(gate_key)
        if s:
            lines.append(f"| {label} | {_f(s['mean_usec'])} | {_f(s['p50_usec'], 0)} | {_f(s['p95_usec'], 0)} | "
                         f"{_f(s['p99_usec'], 0)} | {_f(s['max_usec'], 0)} | "
                         f"{_f(g['p95_batch_mean_usec']) if g else '–'} |")
    split = row["split"]
    lines += ["", "## Split of the ledger's exclusive time (µs per tick)", "", "| Part | kind | µs/tick |",
              "| --- | --- | ---: |"]
    for item in split["lines"].values():
        lines.append(f"| {item['label']} | {item['kind']} | {_f(item['usec_per_tick'])} |")
    lines.append(f"| **Sum (ledger exclusive time)** | check | {_f(split['partition_sum_usec_per_tick'])} |")
    direct = split["direct_kernel_crossings_from_step"]
    lines += ["", f"Direct kernel crossings from `Simulation.step`: {_f(direct['usec_per_tick'])} µs/tick "
                  f"({direct['note']}).", "", "Definitions:", ""]
    lines += [f"- {item['label']}: {item['definition']}." for item in split["lines"].values()]
    lines += ["", "## Groups (µs per tick)", "",
              "| Group | buckets called | exclusive | under root | outside root | kernel |",
              "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for g, v in row["groups"].items():
        lines.append(f"| {g} | {v['called_buckets']}/{v['buckets']} | {_f(v['exclusive_usec_per_tick'])} | "
                     f"{_f(v['in_root_exclusive_usec_per_tick'])} | {_f(v['outside_root_exclusive_usec_per_tick'])} | "
                     f"{_f(v['kernel_usec_per_tick'])} |")
    lines += ["", "## Buckets called in the window", "",
              "| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |",
              "| --- | --- | ---: | ---: | ---: | ---: | ---: |"]
    for r in sorted((r for r in row["buckets"] if r["calls_per_tick"]),
                    key=lambda r: (GROUPS.index(r["group"]), -r["exclusive_usec_per_tick"])):
        lines.append(f"| `{r['id']}` | {r['group']} | {_f(r['calls_per_tick'], 3)} | "
                     f"{_f(r['exclusive_usec_per_tick'])} | {_f(r['inclusive_usec_per_tick'])} | "
                     f"{_f(r['kernel_usec_per_tick'])} | {r['max_inclusive_usec']} |")
    kernel = row.get("kernel")
    if kernel:
        lines += ["", f"## Kernel methods ({kernel['source']})", "", kernel["definition"] + ".", "",
                  "| Method | calls/tick | self | callback | engine | nested | max µs | buckets |",
                  "| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |"]
        for name, m in kernel["methods"].items():
            lines.append(f"| `{name}` | {_f(m['calls_per_tick'], 3)} | {_f(m['self_usec_per_tick'])} | "
                         f"{_f(m['callback_usec_per_tick'])} | {_f(m['engine_usec_per_tick'])} | "
                         f"{_f(m['nested_usec_per_tick'])} | {_f(m['max_usec'], 1)} | "
                         f"{', '.join(m['buckets']) or 'none'} |")
    c = row["closure"]
    lines += ["", "## Closure and coverage", "",
              f"- Within root: sum of exclusive {c['within_root']['sum_exclusive_under_root_usec']} µs vs root inclusive "
              f"{c['within_root']['root_inclusive_usec']} µs; flag {c['within_root']['flag']}."]
    if c["independent"]:
        rel = c["independent"]["relative_difference"]
        lines.append(f"- Independent: root inclusive vs the stopwatch around the same call differ by "
                     f"{_f(rel * 100 if rel is not None else None)}%; flag {c['independent']['flag']}.")
    cov = c["coverage"]
    if cov:
        lines.append(f"- Whole tick: {_f(cov['whole_tick_usec_per_tick'])} µs/tick; covered (root + "
                     f"{', '.join(cov['tick_entries']) or 'no tick entries'}) {_f(cov['covered_usec_per_tick'])}; "
                     f"uncovered {_f(cov['uncovered_usec_per_tick'])} µs/tick; flag {cov['uncovered_flag']} "
                     f"(limit {c['limit']:.0%}).")
        lines.append(f"- Root inline self (upper bound): {_f(cov['root_inline_self_usec_per_tick'])} µs/tick = "
                     f"{_f(cov['root_inline_self_share'] * 100 if cov['root_inline_self_share'] is not None else None)}% "
                     f"of the tick; limit {cov['root_inline_self_share_limit']:.0%}; flag {cov['root_inline_flag']}.")
    rs = c["root_self"]
    lines.append(f"- Root self {_f(rs['usec_per_tick'])} µs/tick = kernel {_f(rs['kernel_usec_per_tick'])} + callback "
                 f"transition {_f(rs['callback_transition_usec_per_tick'])} + inline GDScript "
                 f"{_f(rs['inline_gdscript_upper_bound_usec_per_tick'])} (upper bound).")
    if row.get("overhead"):
        o = row["overhead"]
        lines += ["", "## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)", ""]
        for key, label in (("gdscript_wrappers_usec_per_tick", "GDScript wrappers"),
                           ("gdscript_timing_usec_per_tick", "GDScript timing"),
                           ("kernel_timers_usec_per_tick", "Kernel timers"),
                           ("total_usec_per_tick", "Total")):
            v = o[key]
            lines.append(f"- {label}: {_f(v['simulation_mean'])} / {_f(v['tick_mean'])} ({v['definition']}).")
        lines.append(f"- Runs supplied: {', '.join(o['runs'])}. {o['note']}.")
    if row["errors"] or row["warnings"]:
        lines += ["", "## Errors and warnings", ""] + [f"- Error: {e}" for e in row["errors"]] + \
                 [f"- Warning: {w}" for w in row["warnings"]]
    lines += ["", "## Not covered", ""] + [f"- {item}" for item in row["not_covered"]]
    return "\n".join(lines) + "\n"


KERNEL_ROW_FORMAT = "openrc-nk10-kernel-row v1"
KERNEL_ROW_DEFINITIONS = {
    "kernel_self": "measured: sum over timed kernel methods of total - callback - engine",
    "kernel_engine_reads": "measured: sum of engine_ns, the kernel's wrapped engine property reads",
    "gdscript_in_kernel_callbacks": "measured: sum of callback_ns - nested_ns, the GDScript (uninstrumented) the kernel "
                                    "called back, less timed kernel methods re-entered from it",
    "rest": "residual: the probe's whole-tick stopwatch less the three lines above; GDScript outside the kernel "
            "(session, Simulation, observers), argument marshalling into the kernel and the stopwatch itself",
}
KERNEL_ROW_NOT_COVERED = [
    "Headless detached session (session_probe) on the pristine app: no rendering, audio, OS input or frame cost.",
    "Kernel timers read QueryPerformanceCounter on Windows; their cost is measured only as the single-run "
    "difference against the matching untimed run.",
    "Methods outside the kernel's timed list, and kernel work done inside timed helpers called directly in C++, are "
    "in their caller's self time.",
    "One aircraft, case and backend per row; a measurement for the NK-10 record, not a qualification.",
]


def kernel_row(timed: dict, untimed: dict | None = None) -> dict:
    """The pristine app's tick split by the kernel's own timers: kernel self, engine reads, GDScript inside kernel
    callbacks (exact: that GDScript ran uninstrumented) and the rest."""
    if "nk10_ledger" in timed:
        raise ReduceError("--pristine-timed must be a session_probe output from the pristine app")
    if timed.get("kernel_timing") != "on":
        raise ReduceError("--pristine-timed run did not have --kernel-timing=on")
    errors: list[str] = []
    warnings: list[str] = []
    if timed.get("complete") is not True:
        errors.append(f"incomplete probe: {timed.get('failure')}")
    ticks = int(timed.get("completed", {}).get("sample_ticks", 0))
    if ticks < 1:
        raise ReduceError("no completed sample ticks")
    stats = method_table(timed.get("kernel_method_stats"), "on", warnings)
    if stats is None:
        raise ReduceError("the timed run holds no kernel method rows")
    tick = _floats(timed, "tick_usec")
    simulation = _floats(timed, "simulation_usec")
    if len(tick) != ticks:
        raise ReduceError("the timed run has no per-tick stopwatch (observer=off?)")

    def total(key: str) -> float:
        return sum(r[key] for r in stats.values()) / 1000.0 / ticks
    whole = sum(tick) / ticks
    self_us, engine_us = total("self_ns"), total("engine_ns")
    gdscript_us = total("callback_ns") - total("nested_ns")
    rest = whole - self_us - engine_us - gdscript_us
    lines = {
        "kernel_self": {"kind": "measured", "usec_per_tick": self_us},
        "kernel_engine_reads": {"kind": "measured", "usec_per_tick": engine_us},
        "gdscript_in_kernel_callbacks": {"kind": "measured", "usec_per_tick": gdscript_us},
        "rest": {"kind": "residual", "usec_per_tick": rest},
    }
    for key, line in lines.items():
        line["definition"] = KERNEL_ROW_DEFINITIONS[key]
        if line["usec_per_tick"] < 0:
            errors.append(f"negative {line['kind']} line {key}: {line['usec_per_tick']:.3f} us/tick")
    integrate = stats.get("integrate_tick")
    integrate_row = None
    if integrate and integrate["calls"]:
        integrate_row = {"calls_per_tick": integrate["calls"] / ticks,
                         "total_usec_per_tick": integrate["total_ns"] / 1000.0 / ticks,
                         "self_usec_per_tick": integrate["self_ns"] / 1000.0 / ticks,
                         "engine_usec_per_tick": integrate["engine_ns"] / 1000.0 / ticks,
                         "callbacks_gdscript_usec_per_tick": (integrate["callback_ns"] - integrate["nested_ns"]) / 1000.0
                         / ticks,
                         "callbacks_nested_kernel_usec_per_tick": integrate["nested_ns"] / 1000.0 / ticks}
    else:
        warnings.append("integrate_tick was not called in the window (reference backend or a refused tick path?)")
    methods = {m: {"calls_per_tick": r["calls"] / ticks, "total_usec_per_tick": r["total_ns"] / 1000.0 / ticks,
                   "self_usec_per_tick": r["self_ns"] / 1000.0 / ticks,
                   "callback_usec_per_tick": r["callback_ns"] / 1000.0 / ticks,
                   "engine_usec_per_tick": r["engine_ns"] / 1000.0 / ticks,
                   "nested_usec_per_tick": r["nested_ns"] / 1000.0 / ticks, "max_usec": r["max_ns"] / 1000.0}
               for m, r in sorted(stats.items(), key=lambda item: -item[1]["total_ns"]) if r["calls"]}
    tick_section = {"timed_tick": tick_stats(tick), "gate_p_timed_tick": gate_p(tick),
                    "timed_simulation": tick_stats(simulation), "gate_p_timed_simulation": gate_p(simulation)}
    timer_cost = None
    if untimed is not None:
        if "nk10_ledger" in untimed or untimed.get("kernel_timing", "off") != "off":
            raise ReduceError("--pristine must be a pristine session_probe output with the kernel timers off")
        reasons = _comparable(timed, untimed)
        if reasons:
            errors.append("timers on and off are not the same flight: " + "; ".join(reasons))
        untimed_tick, untimed_sim = _floats(untimed, "tick_usec"), _floats(untimed, "simulation_usec")
        tick_section.update({"untimed_tick": tick_stats(untimed_tick), "gate_p_untimed_tick": gate_p(untimed_tick),
                             "untimed_simulation": tick_stats(untimed_sim),
                             "gate_p_untimed_simulation": gate_p(untimed_sim)})
        if untimed_tick:
            timer_cost = {"tick_mean_usec": whole - sum(untimed_tick) / len(untimed_tick),
                          "tick_p50_usec": percentile(tick, 50) - percentile(untimed_tick, 50),
                          "definition": "timed run minus untimed run, single processes; host noise is not removed"}
    else:
        warnings.append("no untimed pristine run: fingerprint identity and timer cost not checked")
    return {
        "format": KERNEL_ROW_FORMAT,
        "identity": {key: timed.get(key) for key in ("aircraft_id", "case_id", "observer", "fingerprint",
                                                       "solver_sha256", "aircraft_sha256", "trim_profile")},
        "backend": timed.get("backend", {}).get("actual"), "machine": timed.get("machine"),
        "sample_ticks": ticks, "warmup_ticks": timed.get("completed", {}).get("warmup_ticks"),
        "whole_tick_usec_per_tick": whole, "lines": lines, "integrate_tick": integrate_row, "methods": methods,
        "kernel_definition": KERNEL_SELF_DEFINITION, "tick": tick_section, "timer_cost": timer_cost,
        "identical_to_untimed": None if untimed is None else not any("same flight" in e for e in errors),
        "errors": errors, "warnings": warnings, "valid_for_record": not errors and untimed is not None,
        "not_covered": KERNEL_ROW_NOT_COVERED,
    }


def kernel_markdown(row: dict, heading: str = "#") -> str:
    ident = row["identity"]
    backend = row.get("backend") or {}
    lines = [f"{heading} NK-10 kernel row (pristine app): {ident.get('aircraft_id')} / {ident.get('case_id')} / "
             f"{backend.get('backend', 'unknown')}", "",
             f"{row['sample_ticks']} sampled ticks after {row['warmup_ticks']} warmup; fingerprint "
             f"`{str(ident.get('fingerprint'))[:16]}…`; identical with timers off: {row['identical_to_untimed']}; "
             f"valid for record: **{row['valid_for_record']}**.", "",
             "| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |",
             "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"]
    tick = row["tick"]
    for label, stats_key, gate_key in (("Whole tick, timers on", "timed_tick", "gate_p_timed_tick"),
                                       ("Simulation, timers on", "timed_simulation", "gate_p_timed_simulation"),
                                       ("Whole tick, timers off", "untimed_tick", "gate_p_untimed_tick"),
                                       ("Simulation, timers off", "untimed_simulation", "gate_p_untimed_simulation")):
        s, g = tick.get(stats_key), tick.get(gate_key)
        if s:
            lines.append(f"| {label} | {_f(s['mean_usec'])} | {_f(s['p50_usec'], 0)} | {_f(s['p95_usec'], 0)} | "
                         f"{_f(s['p99_usec'], 0)} | {_f(s['max_usec'], 0)} | "
                         f"{_f(g['p95_batch_mean_usec']) if g else '–'} |")
    lines += ["", "| Part of the whole tick | kind | µs/tick |", "| --- | --- | ---: |"]
    for key, line in row["lines"].items():
        lines.append(f"| {key.replace('_', ' ')} | {line['kind']} | {_f(line['usec_per_tick'])} |")
    lines.append(f"| **whole tick (stopwatch mean)** | measured | {_f(row['whole_tick_usec_per_tick'])} |")
    it = row.get("integrate_tick")
    if it:
        lines += ["", f"`integrate_tick`: total {_f(it['total_usec_per_tick'])} µs/tick = self "
                      f"{_f(it['self_usec_per_tick'])} + engine {_f(it['engine_usec_per_tick'])} + GDScript callbacks "
                      f"{_f(it['callbacks_gdscript_usec_per_tick'])} + nested kernel "
                      f"{_f(it['callbacks_nested_kernel_usec_per_tick'])}."]
    lines += ["", "| Method | calls/tick | total | self | callback | engine | nested | max µs |",
              "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for name, m in list(row["methods"].items())[:12]:
        lines.append(f"| `{name}` | {_f(m['calls_per_tick'], 3)} | {_f(m['total_usec_per_tick'])} | "
                     f"{_f(m['self_usec_per_tick'])} | {_f(m['callback_usec_per_tick'])} | "
                     f"{_f(m['engine_usec_per_tick'])} | {_f(m['nested_usec_per_tick'])} | {_f(m['max_usec'], 1)} |")
    if row["timer_cost"]:
        c = row["timer_cost"]
        lines += ["", f"Timer cost: {_f(c['tick_mean_usec'])} µs/tick mean, {_f(c['tick_p50_usec'], 0)} µs p50 "
                      f"({c['definition']})."]
    lines += ["", "Definitions:", ""] + [f"- {k.replace('_', ' ')}: {v['definition']}." for k, v in row["lines"].items()]
    if row["errors"] or row["warnings"]:
        lines += ["", "Errors and warnings:", ""] + [f"- Error: {e}" for e in row["errors"]] + \
                 [f"- Warning: {w}" for w in row["warnings"]]
    lines += ["", "Not covered:", ""] + [f"- {item}" for item in row["not_covered"]]
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--probe", type=Path, help=f"ledger_probe.gd output, {RUN_SET['probe']}")
    parser.add_argument("--kernel-off", type=Path, help=f"matching ledger_probe.gd output, {RUN_SET['kernel_off']}")
    parser.add_argument("--off", type=Path, help=f"matching ledger_probe.gd output, {RUN_SET['off']}")
    parser.add_argument("--pristine", type=Path, help=f"matching output, {RUN_SET['pristine']} (kernel timers off)")
    parser.add_argument("--pristine-timed", type=Path,
                        help="matching session_probe.gd output on the pristine app with --kernel-timing=on; alone "
                             "(without --probe) it gives the pristine kernel row")
    parser.add_argument("--json", type=Path, help="write the row here (new file)")
    parser.add_argument("--markdown", type=Path, help="write the Markdown table here (new file); default stdout")
    args = parser.parse_args(argv)
    sys.stdout.reconfigure(errors="replace")
    try:
        if args.probe is None and args.pristine_timed is None:
            raise ReduceError("give --probe (ledger row) or --pristine-timed (pristine kernel row)")
        for path in (args.json, args.markdown):
            if path is not None and path.exists():
                raise ReduceError(f"output exists: {path}")
        pristine = json.loads(args.pristine.read_text(encoding="utf-8")) if args.pristine else None
        timed = json.loads(args.pristine_timed.read_text(encoding="utf-8")) if args.pristine_timed else None
        if args.probe is None:
            if args.off or args.kernel_off:
                raise ReduceError("--off and --kernel-off belong to a ledger row (--probe)")
            row = kernel_row(timed, pristine)
            text = kernel_markdown(row)
        else:
            row = reduce(load(args.probe), load(args.off) if args.off else None, pristine,
                         load(args.kernel_off) if args.kernel_off else None)
            text = markdown(row)
            if timed is not None:
                row["pristine_kernel"] = kernel_row(timed, pristine)
                text += "\n" + kernel_markdown(row["pristine_kernel"], "##")
    except (ReduceError, OSError, ValueError) as error:
        print(f"NK-10 reduce: {error}", file=sys.stderr)
        return 1
    if args.json:
        args.json.write_text(json.dumps(row, indent=2, allow_nan=False) + "\n", encoding="utf-8", newline="\n")
    if args.markdown:
        args.markdown.write_text(text, encoding="utf-8", newline="\n")
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
