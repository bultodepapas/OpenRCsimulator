"""Rebuild the preregistered component decision from all retained process rows."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import statistics


def percentile(values: list[int], probability: float) -> float:
    return sorted(values)[max(0, math.ceil(len(values) * probability) - 1)]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("out", type=Path)
    args = ap.parse_args()
    out = args.out.resolve()
    correctness = json.loads((out / "correctness/result.json").read_text())
    if not correctness["ok"] or correctness["failures"]:
        raise ValueError("failed correctness")
    pairs = list((out / "correctness/oracles").glob("*.A.bin"))
    if len(pairs) != 15:
        raise ValueError(f"expected 14 public typed oracle pairs plus predicate tape, got {len(pairs)}")
    for path in pairs:
        if path.read_bytes() != path.with_name(path.name.replace(".A.bin", ".B.bin")).read_bytes():
            raise ValueError(f"typed mismatch: {path.name}")
    oracle_hashes = {layout: hashlib.sha256((out / "correctness/oracles" / f"{layout}-valid.A.bin").read_bytes()).hexdigest()
        for layout in ["stock", "shuffled"]}
    expected_inputs = correctness["correctness"]["input_identities"]
    orders = {1: ["A1", "B", "A2"], 2: ["B", "A2", "A1"], 3: ["A2", "A1", "B"]}
    processes = []
    for block in [1, 2, 3]:
        for arm in ["A1", "A2", "B"]:
            path = out / "runs" / f"block-{block}-{arm}" / "result.json"
            data = json.loads(path.read_text())
            if not data["ok"] or data["failures"] or data["arm"] != arm or data["mode"] != "timing":
                raise ValueError(f"failed process: {path}")
            order = json.loads((path.parent / "order.json").read_text())
            if order != {"block": block, "position": orders[block].index(arm) + 1, "arm": arm}:
                raise ValueError("process order mismatch")
            if data["engine"]["hash"] != "cafc17a192acf67903910a68aeb3c076c0907a4b":
                raise ValueError("engine hash mismatch")
            if len(data["measurements"]) != 4:
                raise ValueError("missing measurement cells")
            cells = {}
            for row in data["measurements"]:
                key = row["layout"] + "/" + row["mode"]
                durations = row["durations_us"]
                if key in cells or len(durations) != 60 or row["samples"] != 60 or row["warmup"] != 10:
                    raise ValueError("measurement roster mismatch")
                if any(type(v) is not int or v <= 0 for v in durations):
                    raise ValueError("invalid measurement")
                if (row["output_sha256"] != oracle_hashes[row["layout"]]
                        or row["field_sha256"] != expected_inputs[row["layout"] + "_field_sha256"]
                        or row["raw_sha256"] != expected_inputs["raw_sha256"]):
                    raise ValueError("row not bound to independent correctness inputs/output")
                cells[key] = {"p50_us": statistics.median(durations), "p95_us": percentile(durations, .95),
                    "min_us": min(durations), "max_us": max(durations),
                    "static_memory_before": row["static_memory_before"], "static_memory_after": row["static_memory_after"],
                    "output_sha256": row["output_sha256"], "field_sha256": row["field_sha256"], "raw_sha256": row["raw_sha256"]}
            processes.append({"block": block, "arm": arm, "pid": data["pid"], "cells": cells,
                "result_sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    if len({p["pid"] for p in processes}) != 9:
        raise ValueError("expected nine distinct Godot processes")
    comparisons = []
    for key in ["stock/validate", "stock/load_from", "shuffled/validate", "shuffled/load_from"]:
        blocks = []
        for block in [1, 2, 3]:
            cells = {p["arm"]: p["cells"][key] for p in processes if p["block"] == block}
            for field in ["output_sha256", "field_sha256", "raw_sha256"]:
                if len({c[field] for c in cells.values()}) != 1:
                    raise ValueError(f"identity mismatch: {block}/{key}/{field}")
            base50 = statistics.mean([cells["A1"]["p50_us"], cells["A2"]["p50_us"]])
            base95 = statistics.mean([cells["A1"]["p95_us"], cells["A2"]["p95_us"]])
            blocks.append({"block": block, "A1": cells["A1"], "A2": cells["A2"], "B": cells["B"],
                "aa_difference_fraction": abs(cells["A1"]["p50_us"] - cells["A2"]["p50_us"]) / base50,
                "p50_saving_fraction": 1 - cells["B"]["p50_us"] / base50,
                "p95_saving_fraction": 1 - cells["B"]["p95_us"] / base95})
        hurdle = max(.05, 2 * max(x["aa_difference_fraction"] for x in blocks))
        comparisons.append({"cell": key, "blocks": blocks, "screening_hurdle_fraction": hurdle,
            "passes_component_screen": all(x["p50_saving_fraction"] > hurdle and x["p95_saving_fraction"] >= 0 for x in blocks)})
    reports = list((out / "checks").glob("*/report.json"))
    if len(reports) != 11 or any(not json.loads(p.read_text())["ok"] for p in reports):
        raise ValueError("incomplete/failed checked command roster")
    expected_labels = {"component-import", "correctness"} | {f"block-{block}-{arm}" for block in [1, 2, 3] for arm in ["A1", "A2", "B"]}
    if {json.loads(p.read_text())["label"] for p in reports} != expected_labels:
        raise ValueError("checked command labels differ")
    summary = {"schema": "openrc-scenery-component-summary-v1", "ok": True,
        "scope": "Three ordered A/A/B blocks in a Linux hosted component fixture; not frame, GPU, native simulation, exported app or target-host evidence",
        "measured_processes": len(processes), "checked_commands": len(reports),
        "samples_per_cell_per_process": 60, "correctness": correctness["correctness"],
        "processes": processes, "comparisons": comparisons,
        "decision_rule": "Stock load_from must beat max(5%, 2*maximum matched A/A p50 spread) in each block, with nonregressing per-process p95. Shuffled is a required adverse-layout control; failure prevents general adoption. Target parent remains unmeasured."}
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    for item in comparisons:
        print(json.dumps({"cell": item["cell"], "screen": item["passes_component_screen"],
            "p50_saving": [round(x["p50_saving_fraction"], 6) for x in item["blocks"]],
            "p95_saving": [round(x["p95_saving_fraction"], 6) for x in item["blocks"]]}))


if __name__ == "__main__":
    main()
