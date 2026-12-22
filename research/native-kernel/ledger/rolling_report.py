#!/usr/bin/env python3
"""FWU-61. Rebuild one host's powered-rolling CSV from the checked flight reports."""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
from pathlib import Path

import fwu_terms as fwu

# Directory, catalog ID, battery, throttle percentage for the December rolling window.
CASES = (
    ("basic", fwu.STIK, "ideal", 10),
    ("glow", "stik-glow-61fx-2t", "ideal", 4),
    ("electric", "stik-electric-6s", "pack", 25),
    ("corsair", "f4u-corsair-250", "ideal", 6),
    ("avanti", "sebart-avanti-s-a200-p100rx", "ideal", 15),
)
SAMPLES = 2400


def csv_row(summary: dict, arm: str) -> dict:
    result = summary[arm]
    row = dict(aircraft=summary["aircraft_id"], battery=summary["battery"], regime="rolling", data=arm,
               roll_percent=summary["roll_percent"], samples=SAMPLES,
               input_sha256=result["aircraft_sha256"], fingerprint=result["fingerprint"])
    if "trim_profile" in summary:
        row["trim_profile"] = summary["trim_profile"]
    if "trim_start" in result:
        row["start_sha256"] = result["trim_start"]["start_sha256"]
    row.update({k: round(v, 6) for k, v in sorted(result["rolling"].items()) if k != "ticks"})
    for i, (tick, batch) in enumerate(zip(result["individual_ticks"], result["batches"]), 1):
        for stat in ("p50", "p95", "p99", "max"):
            row[f"run{i}_tick_{stat}_us"] = tick[f"{stat}_usec"]
        row[f"run{i}_batch_p50_us"] = round(batch["median_batch_mean_usec"], 4)
        row[f"run{i}_batch_p95_us"] = round(batch["p95_batch_mean_usec"], 4)
    row.update({k + "_us": round(v, 4) for k, v in result["timed_usec_per_tick"].items()})
    row["timer_mean_delta_us"] = round(result["timer_mean_delta_usec"], 4)
    return row


def campaign(root: Path, receipt_path: Path, trim_profile: str | None = None) -> tuple[dict, list[dict]]:
    """Validate all eight arms before returning any rows. Retain unrounded comparison evidence."""
    receipt = json.loads(receipt_path.read_bytes())
    pins = {key: fwu.sha(path) for key, path in {
        "receipt": receipt_path, "driver": Path(fwu.__file__), "probe": fwu.PROBE, "session_probe": fwu.SESSION,
        "validator": Path(fwu.session_baseline.__file__), "reducer": Path(fwu.reduce.__file__),
        "verifier": Path(fwu.verify_identical.__file__),
    }.items()}
    common = None
    evidence = {}
    rows = []
    for name, aircraft, battery, percent in CASES:
        directory = root / name
        summary = json.loads((directory / "summary.json").read_bytes())
        expected = dict(aircraft_id=aircraft, battery=battery, case_id="rolling", observer=True,
                        physics_backend="native", trim_profile=trim_profile, godot=fwu.session_baseline.REQUIRED_GODOT_REPORT,
                        requested=dict(warmup_ticks=fwu.WARMUP, sample_ticks=SAMPLES))
        if (summary["format"] != "openrc-fwu61 v1" or summary["budget_usec"] != fwu.BUDGET
                or summary.get("trim_profile") != trim_profile
                or summary["roll_percent"] != percent or summary["cost_observations_enabled"] is not True
                or summary["removed"] != list(fwu.TERMS[aircraft])
                or ("without" in summary) != bool(fwu.TERMS[aircraft])):
            raise ValueError(f"{name}: wrong rolling configuration")
        fwu.check_native_window(summary, SAMPLES)
        inputs = summary["input_sha256"]
        if inputs != dict(pins, engine=inputs["engine"]) or summary["probe_sha256"] != pins["probe"]:
            raise ValueError(f"{name}: different build receipt or research scripts")
        context = {k: summary[k] for k in ("machine", "world", "solver_identity_kind", "solver_sha256",
                                          "native", "input_sha256", "tick_hz", "experimental_native_macos")}
        context["trim_profile"] = trim_profile
        if common is None:
            common = context
        elif common != context:
            raise ValueError(f"{name}: mixed hosts, builds or simulation inputs")

        arms = ("current", "without") if fwu.TERMS[aircraft] else ("current",)
        for arm in arms:
            flights = []
            for role in ("1", "2", "timed", "witness"):
                path = directory / f"{arm}-{role}.json"
                report = json.loads(path.read_bytes())
                errors = fwu.session_baseline.validate_probe_report(report, expected=expected)
                if errors or report.get("roll_percent") != percent or ("rolling" in report) != (role == "witness"):
                    raise ValueError(f"{path}: invalid rolling flight {errors}")
                if any(summary[k] != value for k, value in fwu.identity(report).items()):
                    raise ValueError(f"{path}: summary identity differs")
                fwu.check_receipt(receipt, inputs["engine"], report)
                fwu.check_native_window(report, SAMPLES)
                flights.append(report)
            result = fwu.summarize(*flights)
            if result != summary[arm]:
                raise ValueError(f"{name}/{arm}: summary differs from raw flights")
            if arm == "current":
                data = flights[0]["battery"]["data_path"]
                base = (fwu.ROOT / "app/data/aircraft").resolve()
                stock = (fwu.ROOT / "app" / data.removeprefix("res://")).resolve()
                if not stock.is_relative_to(base) or fwu.sha(stock) != result["aircraft_sha256"]:
                    raise ValueError(f"{name}: stock data changed")
            else:
                reduced = fwu.without_terms(stock.read_bytes(), aircraft)
                if ((directory / "without.json").read_bytes() != reduced
                        or hashlib.sha256(reduced).hexdigest() != result["aircraft_sha256"]):
                    raise ValueError(f"{name}: reduced data changed")
            evidence[name, arm] = {k: result[k] for k in ("aircraft_sha256", "fingerprint", "rolling")}
            if "trim_start" in result:
                evidence[name, arm]["trim_start"] = result["trim_start"]
            rows.append(csv_row(summary, arm))
    return dict(context=common, arms=evidence), rows


def match(a: dict, b: dict) -> None:
    """Require the same build and trajectories. Never combine measurements across hosts."""
    def inputs(proof: dict) -> dict:
        context = proof["context"]
        platform = {k: v for k, v in context["machine"].items() if k not in ("processor", "logical_cpu_count")}
        return dict(context, machine=platform)

    other = inputs(b)
    for key, value in inputs(a).items():
        if other[key] != value:
            raise ValueError(f"different campaign input: {key}")
    for arm, result in a["arms"].items():
        if b["arms"].get(arm) != result:
            raise ValueError(f"different aircraft, trajectory or rolling evidence: {arm}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--receipt", type=Path, required=True)
    parser.add_argument("--trim-profile", choices=("reference", "production"),
                        help="require this explicit trim profile on every flight, omit for legacy reports")
    parser.add_argument("--match", type=Path, help="other raw campaign on the same build")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    proof, rows = campaign(args.root, args.receipt, args.trim_profile)
    if args.match:
        match(proof, campaign(args.match, args.receipt, args.trim_profile)[0])
    with args.out.open("x", encoding="utf-8", newline="") as output:
        writer = csv.DictWriter(output, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    print(f"{proof['context']['machine']['processor']}: verified {len(rows)} rows")
