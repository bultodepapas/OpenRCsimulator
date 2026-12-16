"""Offline scheduling hypotheses. Never changes the hosted roster or cancels a run."""
import argparse
import csv
from datetime import datetime
import json
import math
from pathlib import Path
from statistics import median

from phase_roster import checkout_roster


def estimate(history, scripts, count=8):
    costs = {}
    support = 0.0
    for row in history["rows"]:
        seconds = row["elapsed_seconds"]
        if not (row["complete"] and row["ok"] and math.isfinite(seconds) and seconds > 0):
            raise ValueError("incomplete or invalid unit timing")
        if row["category"] == "fixed_brake_support":
            support += seconds
        elif row["category"] == "unit_script":
            if row["test"] in costs:
                raise ValueError("duplicate unit timing")
            costs[row["test"]] = seconds
        elif row["category"] != "shard_import":
            raise ValueError("unknown timing category")
    if len(costs) != history["unit_script_count"] or not costs or len(set(scripts)) != len(scripts):
        raise ValueError("inconsistent timing or script inventory")
    if support:
        costs["app/tests/test_fixed_gear_brake_input.gd"] += support
    missing = sorted(set(scripts) - costs.keys())
    assumed = median(costs.values())
    costs.update(dict.fromkeys(missing, assumed))
    modulo, weighted = [0.0] * count, [0.0] * count
    assignment = [[] for _ in weighted]
    for i, name in enumerate(scripts):
        modulo[i % count] += costs[name]
    for name in sorted(scripts, key=lambda name: (-costs[name], name)):
        target = min(range(count), key=weighted.__getitem__)
        assignment[target].append(name)
        weighted[target] += costs[name]
    return {"history_run": history["run_id"], "unmeasured": missing, "assumed_seconds": assumed,
            "modulo_seconds": modulo, "weighted_seconds": weighted, "proposed_shards": assignment}


def replay(rows):
    """One active main push plus latest pending tip. Elapsed durations are held fixed."""
    arrivals = sorted((datetime.fromisoformat(row["created_utc"].replace("Z", "+00:00")).timestamp(),
                       int(row["run_id"]), int(row["elapsed_s"])) for row in rows if row["ref"] == "main")
    end = 0
    pending = None
    started, superseded = [], []
    for arrival, run, elapsed in arrivals:
        if elapsed <= 0:
            raise ValueError("invalid run duration")
        if pending and arrival >= end:
            started.append(pending[0])
            end += pending[1]
            pending = None
        if arrival >= end:
            started.append(run)
            end = arrival + elapsed
        else:
            if pending:
                superseded.append(pending[0])
            pending = run, elapsed
    if pending:
        started.append(pending[0])
    return {"modeled_starts": started, "would_lose_per_push_qualification": superseded}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("history", type=Path)
    parser.add_argument("audit", type=Path)
    args = parser.parse_args()
    scripts = ["app/" + name for name in checkout_roster(Path("app"), "units")]
    model = estimate(json.loads(args.history.read_text(encoding="utf-8")), scripts)
    with args.audit.open(encoding="utf-8", newline="") as stream:
        model.update(replay(csv.DictReader(stream)))
    print(json.dumps(model, indent=2))


if __name__ == "__main__":
    main()
