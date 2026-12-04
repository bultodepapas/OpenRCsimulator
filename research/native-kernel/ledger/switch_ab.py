#!/usr/bin/env python3
"""NK admission rule 4: interleaved A/B blocks of a session switch on one binary, and their verdict.

Rule 4: at least 12 interleaved A/B blocks through the batch's hook on one binary, both orders; the median block delta
is at least three times the median absolute deviation and has the same sign in at least 10 blocks; each regime
reported. Rule 5: the switch serves at least 99% of the calls that meet its conditions.

  run     fly one regime (aircraft + case) in switch_ab.gd: ABBA blocks in one process, plus an all-A and an all-B
          flight whose fingerprints must equal the alternating flight's (toggling mid-flight must be exact). With
          --mode process each block is a pair of whole processes instead.
  reduce  per regime: per-block medians, deltas (B - A, us per tick), median delta, MAD, sign count, the rule-4
          verdict, counters per arm, kernel timers per arm, fingerprint identity, and the null-run resolution when
          A and B are the same value.

Wrap every `run` in the host's exclusive lock: it is a timing measurement.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import math
import os
from pathlib import Path
import sys
from typing import Any

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FORMAT = "openrc-nk10-switch-ab v1"
ROW_FORMAT = "openrc-nk10-switch-ab-row v1"
MIN_BLOCKS = 12
MAD_FACTOR = 3.0
SIGN_BLOCKS = 10          # of MIN_BLOCKS; scaled up for longer runs
SERVED_FRACTION = 0.99
CLOCK_QUANTUM_USEC = 1.0  # Time.get_ticks_usec: window medians of integer ticks move in steps of 0.5-1 us
TICK_HZ = 240
MARKER = "switch A/B: complete"


class ABError(ValueError):
    pass


def median(values: list[float]) -> float:
    if not values:
        raise ABError("median of no values")
    ordered = sorted(values)
    mid = len(ordered) // 2
    return float(ordered[mid]) if len(ordered) % 2 else (ordered[mid - 1] + ordered[mid]) / 2.0


def mad(values: list[float]) -> float:
    centre = median(values)
    return median([abs(v - centre) for v in values])


def nearest_rank(values: list[float], p: float) -> float:
    ordered = sorted(values)
    return float(ordered[max(1, math.ceil(p / 100.0 * len(ordered))) - 1])


def load(path: Path) -> dict:
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise ABError(f"{path}: {error}") from error
    if not isinstance(data, dict) or data.get("format") != FORMAT:
        raise ABError(f"{path}: not a switch_ab.gd output ({FORMAT})")
    return data


def _arm_summary(windows: list[dict]) -> dict:
    ticks = [float(v) for w in windows for v in w["tick_usec"]]
    return {"windows": len(windows), "ticks": len(ticks), "median_usec": median(ticks) if ticks else None,
            "mean_usec": sum(ticks) / len(ticks) if ticks else None}


def _kernel_per_tick(window: dict) -> dict | None:
    stats = window.get("kernel")
    ticks = len(window["tick_usec"])
    if not isinstance(stats, dict) or not stats.get("names") or not ticks:
        return None
    names = stats["names"]
    col = {key: stats[key] for key in ("calls", "total_ns", "callback_ns", "engine_ns", "nested_ns")}
    kernel = sum(col["total_ns"][i] - col["callback_ns"][i] for i in range(len(names))) / 1000.0 / ticks
    out = {"kernel_self_and_engine_usec_per_tick": kernel}
    if "integrate_tick" in names:
        i = names.index("integrate_tick")
        out["integrate_tick_total_usec_per_tick"] = col["total_ns"][i] / 1000.0 / ticks
        out["integrate_tick_callbacks_gdscript_usec_per_tick"] = \
            (col["callback_ns"][i] - col["nested_ns"][i]) / 1000.0 / ticks
    return out


def blocks_in_process(report: dict) -> list[dict]:
    """One block per index: the median tick of its A window and of its B window, delta = B - A."""
    by_block: dict[int, dict[str, dict]] = {}
    for window in report["windows"]:
        by_block.setdefault(int(window["block"]), {})[window["arm"]] = window
    blocks = []
    for index in sorted(by_block):
        arms = by_block[index]
        if set(arms) != {"A", "B"} or not arms["A"]["tick_usec"] or not arms["B"]["tick_usec"]:
            continue  # an incomplete last block, or a single-arm schedule
        a, b = arms["A"], arms["B"]
        blocks.append({"block": index, "order": a["order"], "ticks": [len(a["tick_usec"]), len(b["tick_usec"])],
                       "a_median_usec": median([float(v) for v in a["tick_usec"]]),
                       "b_median_usec": median([float(v) for v in b["tick_usec"]]),
                       "a_counters": a.get("counters", {}), "b_counters": b.get("counters", {}),
                       "a_kernel": _kernel_per_tick(a), "b_kernel": _kernel_per_tick(b)})
        _deltas(blocks[-1], a["tick_usec"], b["tick_usec"])
    return blocks


def _deltas(block: dict, a: list, b: list) -> None:
    block["delta_usec"] = block["b_median_usec"] - block["a_median_usec"]
    block["a_mean_usec"] = sum(a) / len(a)
    block["b_mean_usec"] = sum(b) / len(b)
    block["mean_delta_usec"] = block["b_mean_usec"] - block["a_mean_usec"]


def blocks_from_processes(reports: list[dict]) -> list[dict]:
    """Whole processes in run order, paired (1st, 2nd), (3rd, 4th), ...; each process is one window."""
    blocks = []
    for index in range(0, len(reports) - 1, 2):
        first, second = reports[index], reports[index + 1]
        arms = {first["schedule"]: first, second["schedule"]: second}
        if set(arms) != {"A", "B"}:
            raise ABError(f"process pair {index // 2} is not one A and one B flight")
        summary = {arm: [float(v) for w in r["windows"] for v in w["tick_usec"]] for arm, r in arms.items()}
        blocks.append({"block": index // 2, "order": first["schedule"] + second["schedule"],
                       "ticks": [len(summary["A"]), len(summary["B"])],
                       "a_median_usec": median(summary["A"]), "b_median_usec": median(summary["B"]),
                       "a_counters": _sum_counters(arms["A"]["windows"]),
                       "b_counters": _sum_counters(arms["B"]["windows"]), "a_kernel": None, "b_kernel": None})
        _deltas(blocks[-1], summary["A"], summary["B"])
    return blocks


def _sum_counters(windows: list[dict]) -> dict:
    out: dict[str, Any] = {}
    for window in windows:
        for path, value in (window.get("counters") or {}).items():
            out[path] = None if value is None or out.get(path, 0) is None else out.get(path, 0) + value
    return out


def rule4(blocks: list[dict]) -> dict:
    deltas = [b["delta_usec"] for b in blocks]
    n = len(deltas)
    if not n:
        return {"blocks": 0, "verdict": False, "reasons": ["no complete blocks"]}
    centre, spread = median(deltas), mad(deltas)
    same = sum(1 for d in deltas if d != 0 and centre != 0 and (d > 0) == (centre > 0))
    need = max(SIGN_BLOCKS, math.ceil(n * SIGN_BLOCKS / MIN_BLOCKS))
    orders = {b["order"] for b in blocks}
    reasons = []
    if n < MIN_BLOCKS:
        reasons.append(f"{n} blocks < {MIN_BLOCKS}")
    if orders != {"AB", "BA"}:
        reasons.append(f"orders {sorted(orders)}: both AB and BA are required")
    if centre == 0 or abs(centre) < MAD_FACTOR * spread:
        reasons.append(f"|median delta| {abs(centre):.3f} < {MAD_FACTOR:g} x MAD {spread:.3f}")
    if same < need:
        reasons.append(f"{same} blocks share the median's sign < {need}")
    return {"blocks": n, "orders": {o: sum(1 for b in blocks if b["order"] == o) for o in sorted(orders)},
            "median_delta_usec": centre, "mad_usec": spread, "ratio": abs(centre) / spread if spread else None,
            "same_sign_blocks": same, "same_sign_required": need,
            "same_sign_required_literal": SIGN_BLOCKS, "mean_delta_usec": sum(deltas) / n,
            "effect_ms_per_s_of_flight": centre * TICK_HZ / 1000.0,
            "verdict": not reasons, "reasons": reasons,
            "definition": f"delta = median tick of the B window - median tick of the A window of one block (us); "
                          f"pass: >= {MIN_BLOCKS} blocks in both orders, |median| >= {MAD_FACTOR:g} x MAD, and at least "
                          f"{SIGN_BLOCKS} of {MIN_BLOCKS} blocks (scaled to the block count) with the median's sign"}


def window_means(blocks: list[dict]) -> dict | None:
    """Informational: the same rule applied to window means, which are not quantized to the 1 us clock."""
    deltas = [b["mean_delta_usec"] for b in blocks]
    if not deltas:
        return None
    centre, spread = median(deltas), mad(deltas)
    return {"median_delta_usec": centre, "mad_usec": spread, "ratio": abs(centre) / spread if spread else None,
            "same_sign_blocks": sum(1 for d in deltas if d != 0 and centre != 0 and (d > 0) == (centre > 0)),
            "three_mad_usec": MAD_FACTOR * spread,
            "note": "window means are not quantized to the 1 us clock but carry each window's stalls; rule 4's "
                    "verdict uses window medians"}


def counters(blocks: list[dict], eligible: str | None) -> dict:
    out: dict[str, Any] = {}
    paths = sorted({p for b in blocks for p in list(b["a_counters"]) + list(b["b_counters"])})
    for arm in ("a", "b"):
        ticks = sum(b["ticks"][0 if arm == "a" else 1] for b in blocks)
        totals = {}
        for path in paths:
            values = [b[f"{arm}_counters"].get(path) for b in blocks]
            totals[path] = None if any(v is None for v in values) else sum(values)
        out[arm] = {"ticks": ticks, "totals": totals,
                    "per_tick": {p: (v / ticks if v is not None and ticks else None) for p, v in totals.items()}}
    if eligible:
        served = {}
        for arm in ("a", "b"):
            totals = out[arm]["totals"]
            base = totals.get(eligible)
            served[arm] = {p: (v / base if base else None) for p, v in totals.items() if p != eligible}
        out["served_fraction"] = served
        out["rule5"] = {"eligible_counter": eligible, "required": SERVED_FRACTION,
                        "verdict_arm_a": all(v is not None and v >= SERVED_FRACTION
                                             for v in served["a"].values()) if served["a"] else None}
    return out


def kernel_section(blocks: list[dict]) -> dict | None:
    if not all(b["a_kernel"] and b["b_kernel"] for b in blocks) or not blocks:
        return None
    out = {}
    for key in blocks[0]["a_kernel"]:
        a = [b["a_kernel"][key] for b in blocks if key in b["a_kernel"]]
        bb = [b["b_kernel"][key] for b in blocks if key in b["b_kernel"]]
        deltas = [b["b_kernel"][key] - b["a_kernel"][key] for b in blocks if key in b["a_kernel"] and key in b["b_kernel"]]
        out[key] = {"a_median": median(a), "b_median": median(bb), "median_delta": median(deltas), "mad": mad(deltas)}
    return out


def null_section(blocks: list[dict]) -> dict:
    deltas = [b["delta_usec"] for b in blocks]
    magnitudes = [abs(d) for d in deltas]
    spread = mad(deltas)
    means = [b["mean_delta_usec"] for b in blocks]
    return {"median_delta_usec": median(deltas), "mad_usec": spread,
            "abs_delta_p50_usec": nearest_rank(magnitudes, 50), "abs_delta_p90_usec": nearest_rank(magnitudes, 90),
            "abs_delta_max_usec": max(magnitudes),
            "smallest_resolvable_delta_usec": max(MAD_FACTOR * spread, CLOCK_QUANTUM_USEC),
            "window_means_median_delta_usec": median(means), "window_means_mad_usec": mad(means),
            "window_means_three_mad_usec": MAD_FACTOR * mad(means),
            "note": f"A and B are the same value: any verdict is a false positive. An effect smaller than "
                    f"{MAD_FACTOR:g} x the null MAD, and never below the {CLOCK_QUANTUM_USEC:g} us clock that quantizes "
                    f"window medians, cannot pass rule 4 on this host and regime, assuming the effect does not change "
                    f"the spread; the sign rule needs roughly 1.5 block standard deviations (about 2.2 x MAD) on top. "
                    f"Window means are not quantized; their 3 x MAD is reported beside it."}


def identity(alternating: dict | None, all_a: dict | None, all_b: dict | None) -> dict:
    prints = {label: (r or {}).get("fingerprint") for label, r in
              (("alternating", alternating), ("all_a", all_a), ("all_b", all_b)) if r is not None}
    ticks = {label: (r or {}).get("final_tick") for label, r in
             (("alternating", alternating), ("all_a", all_a), ("all_b", all_b)) if r is not None}
    values = [v for v in prints.values()]
    exact = len(values) >= 2 and all(isinstance(v, str) and v for v in values) and len(set(values)) == 1 \
        and len(set(ticks.values())) == 1
    note = None
    if not exact and all_a and all_b and all_a.get("fingerprint") == all_b.get("fingerprint") \
            and alternating and alternating.get("fingerprint") != all_a.get("fingerprint"):
        note = "all-A equals all-B but the alternating flight differs: toggling mid-flight is not exact; use --mode process"
    elif not exact and all_a and all_b and all_a.get("fingerprint") != all_b.get("fingerprint"):
        note = "all-A and all-B differ: the switch changes the simulation; it is not a performance-only switch"
    return {"fingerprints": prints, "final_ticks": ticks, "exact": exact, "compared": len(values), "note": note}


def reduce(alternating: dict | None = None, all_a: dict | None = None, all_b: dict | None = None,
           processes: list[dict] | None = None, eligible: str | None = None) -> dict:
    errors = []
    sources = [r for r in ([alternating] if alternating else []) + (processes or [])]
    if not sources:
        raise ABError("no A/B flight to reduce")
    head = sources[0]
    for report in sources + [r for r in (all_a, all_b) if r]:
        if report.get("complete") is not True:
            errors.append(f"incomplete flight ({report.get('schedule')}): {report.get('failure')}")
        for key in ("aircraft_id", "case_id", "battery", "switches", "a_value", "b_value", "block_ticks"):
            if report.get(key) != head.get(key):
                errors.append(f"{key} differs between flights: {head.get(key)!r} vs {report.get(key)!r}")
        if (report.get("backend") or {}).get("actual") != (head.get("backend") or {}).get("actual"):
            errors.append("backend identity differs between flights")
    if alternating:
        if alternating.get("schedule") != "abba":
            raise ABError("the alternating flight must use schedule abba")
        mode, blocks = "in-process", blocks_in_process(alternating)
    else:
        mode, blocks = "process", blocks_from_processes(processes)
    if (head.get("backend") or {}).get("actual", {}).get("backend") != "native":
        errors.append("the flights did not run on the native backend")
    verdict = rule4(blocks)
    ident = identity(alternating, all_a, all_b) if alternating else identity(
        None, next((r for r in processes if r["schedule"] == "A"), None),
        next((r for r in processes if r["schedule"] == "B"), None))
    if mode == "process":
        a_prints = {r["fingerprint"] for r in processes if r["schedule"] == "A"}
        b_prints = {r["fingerprint"] for r in processes if r["schedule"] == "B"}
        ident["process_fingerprints_consistent"] = len(a_prints) == 1 and len(b_prints) == 1
    if not ident["exact"]:
        errors.append("fingerprints differ: " + (ident["note"] or json.dumps(ident["fingerprints"])))
    is_null = head.get("a_value") == head.get("b_value")
    row = {
        "format": ROW_FORMAT, "mode": mode,
        "regime": {key: head.get(key) for key in ("aircraft_id", "case_id", "battery", "trim_profile")},
        "switches": head.get("switches"), "a_value": head.get("a_value"), "b_value": head.get("b_value"),
        "null_run": is_null, "backend": (head.get("backend") or {}).get("actual"), "machine": head.get("machine"),
        "block_ticks": head.get("block_ticks"), "clock": head.get("clock"),
        "arms": {"a": _arm_summary([w for r in sources for w in r["windows"] if w["arm"] == "A"]),
                 "b": _arm_summary([w for r in sources for w in r["windows"] if w["arm"] == "B"])},
        "blocks": [{k: v for k, v in b.items() if k not in ("a_counters", "b_counters", "a_kernel", "b_kernel")}
                   for b in blocks],
        "rule4": verdict, "window_means": window_means(blocks), "counters": counters(blocks, eligible), "kernel": kernel_section(blocks),
        "identity": ident, "null": null_section(blocks) if is_null and blocks else None,
        "errors": errors, "rule4_verdict": verdict["verdict"] and not errors and not is_null,
    }
    if is_null and verdict["verdict"]:
        row["errors"].append("null run passed rule 4: a false positive at this block size")
    return row


def _f(value: Any, digits: int = 2) -> str:
    if value is None:
        return "–"
    return f"{value:.{digits}f}" if isinstance(value, float) else str(value)


def markdown(row: dict) -> str:
    r = row["regime"]
    v = row["rule4"]
    lines = [f"## {r['aircraft_id']} / {r['case_id']}" + (f" / {r['battery']}" if r.get("battery") else "") +
             f": {', '.join(row['switches'])} A={row['a_value']} B={row['b_value']}" +
             (" (null run)" if row["null_run"] else ""), "",
             f"Mode {row['mode']}; {v['blocks']} blocks of {row['block_ticks']} ticks per arm; orders "
             f"{v.get('orders')}; backend {(row.get('backend') or {}).get('backend')}.", "",
             f"**Rule 4: {'PASS' if row['rule4_verdict'] else 'FAIL'}.** Median delta (B - A) "
             f"{_f(v.get('median_delta_usec'))} µs/tick ({_f(v.get('effect_ms_per_s_of_flight'), 3)} ms per second "
             f"of flight); MAD {_f(v.get('mad_usec'))}; ratio {_f(v.get('ratio'))}; same sign "
             f"{v.get('same_sign_blocks')}/{v['blocks']} (needs {v.get('same_sign_required')})."]
    if v.get("reasons"):
        lines.append("Reasons: " + "; ".join(v["reasons"]) + ".")
    m = row.get("window_means")
    if m:
        lines.append(f"Window means (informational): median delta {_f(m['median_delta_usec'])} µs/tick, MAD "
                     f"{_f(m['mad_usec'])}, same sign {m['same_sign_blocks']}/{v['blocks']}.")
    ident = row["identity"]
    lines += ["", f"Fingerprints ({ident['compared']} flights): exact {ident['exact']}" +
              (f" — {ident['note']}" if ident.get("note") else "") + "."]
    lines += ["", "| Block | order | A median µs | B median µs | delta µs | delta of means µs |",
              "| ---: | --- | ---: | ---: | ---: | ---: |"]
    for b in row["blocks"]:
        lines.append(f"| {b['block']} | {b['order']} | {_f(b['a_median_usec'], 1)} | {_f(b['b_median_usec'], 1)} | "
                     f"{_f(b['delta_usec'], 1)} | {_f(b.get('mean_delta_usec'), 2)} |")
    c = row["counters"]
    if c["a"]["totals"]:
        lines += ["", "| Counter | A per tick | B per tick |", "| --- | ---: | ---: |"]
        for path in c["a"]["totals"]:
            lines.append(f"| `{path}` | {_f(c['a']['per_tick'][path], 3)} | {_f(c['b']['per_tick'][path], 3)} |")
        if c.get("rule5"):
            lines.append(f"\nRule 5 (arm A served ≥ {SERVED_FRACTION:.0%} of `{c['rule5']['eligible_counter']}`): "
                         f"{c['rule5']['verdict_arm_a']}.")
    if row.get("kernel"):
        lines += ["", "| Kernel timer, µs/tick | A median | B median | median delta | MAD |",
                  "| --- | ---: | ---: | ---: | ---: |"]
        for key, k in row["kernel"].items():
            lines.append(f"| {key} | {_f(k['a_median'])} | {_f(k['b_median'])} | {_f(k['median_delta'])} | "
                         f"{_f(k['mad'])} |")
    if row.get("null"):
        n = row["null"]
        lines += ["", f"Null distribution: median {_f(n['median_delta_usec'])}, MAD {_f(n['mad_usec'])}, |delta| p50 "
                      f"{_f(n['abs_delta_p50_usec'])} p90 {_f(n['abs_delta_p90_usec'])} max {_f(n['abs_delta_max_usec'])} "
                      f"µs; smallest delta rule 4 can accept here ≈ {_f(n['smallest_resolvable_delta_usec'])} µs/tick "
                      f"(window means: median {_f(n['window_means_median_delta_usec'])}, 3 x MAD "
                      f"{_f(n['window_means_three_mad_usec'])} µs)."]
    if row["errors"]:
        lines += ["", "Errors:"] + [f"- {e}" for e in row["errors"]]
    return "\n".join(lines) + "\n"


def _module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _out_dir(path: Path) -> Path:
    given = str(path).replace("\\", "/").lower()
    out = path.resolve()
    if out.drive.lower() == "c:" or given.startswith("c:") or given.startswith("/c/"):
        raise ABError("--out must not be on C: (owner rule)")
    if out.is_relative_to(ROOT):
        raise ABError("--out must not be inside the repository")
    out.mkdir(parents=True, exist_ok=False)
    return out


def probe_arguments(args: argparse.Namespace) -> list[str]:
    """switch_ab.gd arguments shared by every flight of one regime."""
    base = [f"--aircraft={args.aircraft}", f"--case={args.case}", "--physics-backend=native",
            f"--warmup-ticks={args.warmup_ticks}", f"--switches={','.join(args.switch)}",
            f"--a-value={args.a_value}", f"--b-value={args.b_value}", f"--block-ticks={args.block_ticks}"]
    if args.counter:
        base.append(f"--counters={','.join(args.counter)}")
    if args.battery:
        base.append(f"--battery={args.battery}")
    if args.trim_profile:
        base.append(f"--trim-profile={args.trim_profile}")
    if args.experimental_native_macos:
        base.append("--experimental-native-macos=true")
    return base


def run(args: argparse.Namespace) -> int:
    out = _out_dir(args.out)
    sys.path.insert(0, str(ROOT))
    from tools.testqueue import common as admission  # noqa: E402  (the repository's own admission rule)
    admission.require_exclusive("headless")
    runner = _module("nk10_ab_run_checked", ROOT / "tools/godot/run_checked.py")
    app = (args.app or ROOT / "app").resolve()
    base = probe_arguments(args)

    def fly(label: str, extra: list[str]) -> dict:
        output = out / f"{label}.json"
        report = runner.run_checked([str(args.godot.resolve()), "--headless", "--path", str(app), "--audio-driver",
                                     "Dummy", "--script", str(HERE / "switch_ab.gd"), "--", *base, *extra,
                                     f"--output={output}"], out / "checks", label=label, timeout=args.timeout,
                                    required=[MARKER])
        if not report.get("ok"):
            raise ABError(f"{label} flight failed ({report.get('reason')}); log {report.get('log')}")
        print(f"flown {label}: {output}", flush=True)
        return load(output)

    timers = ["--kernel-timers=on"] if args.kernel_timers else []
    if args.mode == "in-process":
        alternating = fly("abba", ["--schedule=abba", f"--blocks={args.blocks}", *timers])
        all_a = fly("all-a", ["--schedule=A", f"--blocks={args.blocks}"]) if args.identity else None
        all_b = fly("all-b", ["--schedule=B", f"--blocks={args.blocks}"]) if args.identity else None
        row = reduce(alternating, all_a, all_b, eligible=args.eligible)
    else:
        processes = []
        for block in range(args.blocks):
            order = "AB" if block % 4 in (0, 3) else "BA"
            for arm in order:
                processes.append(fly(f"p{block:03d}-{arm}", [f"--schedule={arm}", "--blocks=1", *timers]))
        row = reduce(processes=processes, eligible=args.eligible)
    row["command"] = sys.argv
    (out / "row.json").write_text(json.dumps(row, indent=2) + "\n", encoding="utf-8", newline="\n")
    text = markdown(row)
    (out / "row.md").write_text(text, encoding="utf-8", newline="\n")
    sys.stdout.write(text)
    return 0 if not row["errors"] else 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    runner = commands.add_parser("run", help="fly one regime and reduce it (wrap in the exclusive host lock)")
    runner.add_argument("--godot", type=Path, required=True)
    runner.add_argument("--app", type=Path, help="imported app with the native library installed (default: ./app)")
    runner.add_argument("--out", type=Path, required=True, help="new output directory outside the repository, not on C:")
    runner.add_argument("--aircraft", required=True)
    runner.add_argument("--case", choices=("trim", "maneuver", "runway", "lake"), default="trim")
    runner.add_argument("--battery", choices=("ideal", "pack"))
    runner.add_argument("--trim-profile", choices=("reference", "production"))
    runner.add_argument("--experimental-native-macos", action="store_true",
                        help="macOS: the probe session's explicit research opt-in (session_baseline.py's option); "
                             "without it a Mac flight does not install the native stage")
    runner.add_argument("--switch", action="append", required=True,
                        help="property path from the session (a.b.c) or res://script.gd::static; repeat for a batch")
    runner.add_argument("--counter", action="append", default=[], help="integer property path recorded per window")
    runner.add_argument("--eligible", help="the --counter that counts calls meeting the switch's conditions (rule 5)")
    runner.add_argument("--a-value", default="true")
    runner.add_argument("--b-value", default="false")
    runner.add_argument("--blocks", type=int, default=16)
    runner.add_argument("--block-ticks", type=int, default=450,
                        help="per arm; the default keeps the flight at session_probe's 16,800 ticks, which every "
                             "plan aircraft flies in trim without reaching the ground")
    runner.add_argument("--warmup-ticks", type=int, default=2400)
    runner.add_argument("--kernel-timers", action="store_true", help="read the kernel's method timers per window")
    runner.add_argument("--no-identity", dest="identity", action="store_false",
                        help="skip the all-A and all-B flights (then exactness is unverified)")
    runner.add_argument("--mode", choices=("in-process", "process"), default="in-process")
    runner.add_argument("--timeout", type=float, default=600, help="per flight, seconds")
    reducer = commands.add_parser("reduce", help="reduce existing switch_ab.gd outputs of one regime")
    reducer.add_argument("--alternating", type=Path)
    reducer.add_argument("--all-a", type=Path)
    reducer.add_argument("--all-b", type=Path)
    reducer.add_argument("--processes", type=Path, nargs="*", default=[], help="whole-process flights in run order")
    reducer.add_argument("--eligible")
    reducer.add_argument("--json", type=Path)
    args = parser.parse_args(argv)
    sys.stdout.reconfigure(errors="replace")
    try:
        if args.command == "run":
            if args.eligible and args.eligible not in args.counter:
                raise ABError("--eligible must also be given as --counter")
            return run(args)
        row = reduce(load(args.alternating) if args.alternating else None,
                     load(args.all_a) if args.all_a else None, load(args.all_b) if args.all_b else None,
                     [load(p) for p in args.processes] or None, args.eligible)
        if args.json:
            if args.json.exists():
                raise ABError(f"output exists: {args.json}")
            args.json.write_text(json.dumps(row, indent=2) + "\n", encoding="utf-8", newline="\n")
        sys.stdout.write(markdown(row))
        return 0 if not row["errors"] else 1
    except (ABError, OSError) as error:
        print(f"switch A/B: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
