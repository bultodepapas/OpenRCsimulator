#!/usr/bin/env python3
"""Reproduce GOD TEST report gaps with offline synthetic fixtures only.

Usage: python reproduce_evidence_gaps.py --repo /path/to/OpenRCsimulator
Expected source: 1c7bcdd9189acf895a98c269478e1ab80282eddd.
No Godot, GPU, bridge or remote job is started. All fixture files are temporary.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--repo", required=True, type=Path)
args = parser.parse_args()
REPO = args.repo.resolve()
sys.path[:0] = [str(REPO / "tools/godtest"), str(REPO)]
import catalog
import frame_phases
from analysis import compare, report
from runner import write_json
from test_godtest import artifacts, replace_stream


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def case(root, name):
    path = root / name
    frames = artifacts(path)
    execution = load(path / "execution.json")
    execution.update(engine_command_verified=True, engine_files_changed=[],
                     engine_files={str(root / "offline-engine"): hashlib.sha256(b"fixture").hexdigest()})
    write_json(path / "execution.json", execution)
    return path, frames


def brief(result):
    return {key: result[key] for key in ("data", "coverage", "performance", "issues")}


def identity_probe(root):
    left, _ = case(root, "identity-left")
    right, _ = case(root, "identity-right")
    controls = [brief(report(path, write=False)) for path in (left, right)]
    for path in (left, right):
        execution = load(path / "execution.json")
        for key in ("source_changed", "engine_command_verified", "engine_files", "engine_files_changed"):
            execution.pop(key, None)
        write_json(path / "execution.json", execution)
    result = compare(left, right, "startup")
    return {"controls": controls, "after_missing_receipts": [brief(report(p, write=False)) for p in (left, right)],
            "comparison_eligible": result["eligible"], "comparison_reasons": result["reasons"],
            "expected_repaired_behavior": "missing required provenance makes comparison ineligible"}


def phase_order_probe(root):
    path, frames = case(root, "regressing-phase-order")
    replace_stream(path, frames, [10_000, 10_000, 50_000, 50_000, 10_000, 10_000], [0, 0, 1, 1, 0, 0])
    runtime = load(path / "runtime.json")
    runtime["phases"][0].update(end_usec=1_140_000, wall_seconds=.14, frames=4)
    write_json(path / "runtime.json", runtime)
    result = report(path, write=False)
    return {**brief(result), "pace_error": result["integrity"]["simulation_pace_error"],
            "stream_phase_indices": [0, 0, 1, 1, 0, 0], "runtime_phase_indices": [0],
            "reported_phase_0_ms": result["phases"][0]["frame_ms"],
            "comparison_eligible": compare(path, path, "startup")["eligible"],
            "expected_repaired_behavior": "regressing or unknown phase index makes phase evidence ineligible"}


def duration_probe(root):
    path, frames = case(root, "duration-mismatch")
    replace_stream(path, frames, [60_000] * 100, [0] * 100)
    runtime = load(path / "runtime.json")
    runtime["phases"][0].update(start_usec=1_000_000, end_usec=7_000_000, wall_seconds=6.0, frames=100)
    write_json(path / "runtime.json", runtime)
    control = report(path, write=False)["loading"]
    runtime["phases"][0]["wall_seconds"] = .033
    write_json(path / "runtime.json", runtime)
    result = report(path, write=False)
    return {**brief(result), "frame_total_seconds": 6.0, "event_duration_seconds": 6.0,
            "consistent_control_target": control, "inconsistent_target": result["loading"],
            "expected_repaired_behavior": "recompute/reconcile event duration; never pass 6 s startup against 5 s target"}


def cycles_probe(root):
    path, frames = case(root, "missing-second-cycle")
    manifest = catalog.scenario("startup", {"cycles": 2, "phases": ["selection", "shutdown"]})
    write_json(path / "manifest.requested.json", manifest)
    write_json(path / "manifest.resolved.json", dict(manifest, output_dir=str(path)))
    replace_stream(path, frames, [10_000] * 4, [0, 0, 1, 1])
    runtime = load(path / "runtime.json")
    first = runtime["phases"][0]
    first.update(name="selection", id="0-0-selection", cycle=0, index=0,
                 start_usec=1_000_000, end_usec=1_020_000, wall_seconds=.02)
    second = dict(first, id="0-1-selection", index=1, start_usec=1_020_000, end_usec=1_040_000)
    runtime["phases"] = [first, second]
    write_json(path / "runtime.json", runtime)
    result = report(path, write=False)
    return {**brief(result), "requested_cycles": 2, "observed_cycle_labels": [0, 0],
            "comparison_eligible": compare(path, path, "selection")["eligible"],
            "expected_repaired_behavior": "missing cycle 1 makes coverage incomplete"}


def phase_cli_probe(root):
    path, frames = case(root, "truncated-phase-cli")
    stream = path / frame_phases.STREAM_NAME
    rows = [json.loads(line) for line in stream.read_text(encoding="utf-8").splitlines()]
    metrics = rows[1]["metrics"]
    metrics.update(phase_valid=[1, 1], phase_drawn=[1, 1], phase_ticks=[1, 1],
                   phase_tick_scripts_usec=[100, 100], phase_tick_max_usec=[100, 100])
    for name in frame_phases.DURATIONS:
        metrics[f"phase_{name}_usec"] = [16000, 17000] if name == "render" else [0, 0]
    raw = b"".join((json.dumps(row) + "\n").encode() for row in rows)
    stream.write_bytes(raw)
    frames["stream"].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
    write_json(path / "frametimes.json", frames)
    control = report(path, write=False)["data"]
    stream.write_bytes(b"\n".join(raw.splitlines()[:-1]) + b"\n")
    reduced = report(path, write=False)
    command = [sys.executable, "-B", str(REPO / "tools/godtest/frame_phases.py"), str(path), "--phase", "startup", "--json"]
    process = subprocess.run(command, text=True, capture_output=True, timeout=15)
    return {"control_data": control, "main_report": brief(reduced), "diagnostic_exit_code": process.returncode,
            "diagnostic_result": json.loads(process.stdout), "diagnostic_stderr": process.stderr,
            "expected_repaired_behavior": "diagnostic rejects corruption or explicitly labels recovered unverified prefix"}


def stale_report_probe(root):
    path, _ = case(root, "stale-report")
    report(path)
    previous = {name: hashlib.sha256((path / name).read_bytes()).hexdigest() for name in ("report.json", "report.html")}
    runtime = load(path / "runtime.json")
    runtime["phases"] = [None]
    write_json(path / "runtime.json", runtime)
    process = subprocess.run([sys.executable, "-B", str(REPO / "tools/godtest/godtest.py"), "report", str(path)],
                             text=True, capture_output=True, timeout=15)
    retained = {name: hashlib.sha256((path / name).read_bytes()).hexdigest() for name in previous}
    return {"exit_code": process.returncode, "exception_tail": process.stderr.strip().splitlines()[-1],
            "prior_outputs_unchanged": previous == retained, "retained_report_data": load(path / "report.json")["data"],
            "expected_repaired_behavior": "publish ineligible/current result or explicitly mark prior result stale"}


with tempfile.TemporaryDirectory(prefix="godtest-audit-evidence-") as temporary:
    root = Path(temporary)
    results = {"source_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=REPO, text=True).strip(),
               "method": "synthetic offline artifact probes; no Godot or hardware workload", "identity": identity_probe(root),
               "phase_order": phase_order_probe(root), "duration": duration_probe(root), "cycles": cycles_probe(root),
               "phase_diagnostic": phase_cli_probe(root), "stale_report": stale_report_probe(root)}
print(json.dumps(results, indent=2, allow_nan=False))
