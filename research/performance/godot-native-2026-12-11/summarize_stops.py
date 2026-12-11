"""Check and reduce the two characterization logs. No dependencies beyond Python 3.10."""
import argparse
import csv
import json
import math
from pathlib import Path
import re
import sys

EDGES = (195, 201, 207)
FAILED = {195: 2183, 200: 2209, 201: 2214, 207: 2245}
CONTROLS = ("script", "wrapped", "incoming")
TRIALS = ("exact_zero", "incoming_small", "incoming_large")
ERROR = "step rejected: integrated state is nonfinite, malformed, or has a degenerate quaternion"


def require(condition, context):
    if not condition:
        raise ValueError(str(context))


def records(path, edges):
    data = {}
    done = []
    for line in path.read_text().splitlines():
        if line.startswith("STOP_SERIES_DONE "):
            done.append(int(line.split()[1]))
        if not line.startswith("STOP_SERIES "):
            continue
        row = json.loads(line.split(" ", 1)[1])
        key = (row["margin_mg"], row["arm"])
        require(not done and key not in data, ("extra/duplicate record", key))
        data[key] = row
    expected = set()
    for mg in EDGES if edges else range(190, 211):
        expected.add((mg, "stock"))
        if edges or mg in (190, 200, 210):
            expected.update((mg, k) for k in CONTROLS)
        if edges or mg == 200:
            expected.update((mg, k) for k in TRIALS)
    require(data.keys() == expected and done == [len(expected)], (path, done, expected ^ data.keys()))
    return data


def check(data):
    for (mg, arm), r in data.items():
        key = mg, arm
        bad = mg in FAILED and not arm.startswith("incoming")
        tick = FAILED[mg] if bad else 2400
        p = r["probe"]
        require(r["crash"] is False and r["tick"] == tick and r["fault"] == (ERROR if bad else ""), key)
        require(0 < r["switch_attempt"] <= tick and r["switch_attempt"] == data[mg, "stock"]["switch_attempt"], key)
        require(r["native_calls"] == (tick + int(bad) if arm == "stock" else 0), key)
        require(all(re.fullmatch("[0-9a-f]{64}", r[k]) for k in ("prefix", "digest")), key)
        if arm != "stock":
            require(data[mg, "script"]["prefix"] == r["prefix"], key)
        if arm == "wrapped":
            require(data[mg, "script"]["digest"] == r["digest"], key)
        if arm in ("script", "wrapped"):
            require(data[mg, "stock"]["events"] == r["events"], key)
        observed = arm not in ("script", "stock")
        require((p["probes"] > 0 if observed else p["probes"] == 0), key)
        marked = p["probes"] if arm.startswith("incoming") else int(arm == "exact_zero")
        require(p["changes"] == marked, key)
        require(p["reason"] == ("event failed time and surface residual bounds" if observed and bad else ""), key)
        events = r["events"]
        require([e[1] for e in events] == ["fuel_exhausted", "glow_stopped"] +
                ([] if bad else ["glow_rotor_stopped"]), key)
        require(0 < events[0][0] == events[1][0] < r["switch_attempt"], key)
        require(events[:2] == data[mg, "stock"]["events"][:2], key)
        require(math.isfinite(r["final_rpm"]) and 0 <= r["minimum_rpm"] <= r["final_rpm"], key)
        if bad:
            require(p["stop"] == [] and r["final_rpm"] > 0, key)
        else:
            when, residual, width = p["stop"]
            n = events[-1][0]
            require(r["switch_attempt"] <= n <= tick and n - 1 <= 240 * when <= n, key)
            require(abs(residual) <= 1e-10 and 0 <= width <= 1e-12 and r["final_rpm"] == 0, key)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("full", type=Path)
    parser.add_argument("edges", type=Path)
    args = parser.parse_args()
    data = records(args.full, False)
    more = records(args.edges, True)
    for key in data.keys() & more.keys():
        require(data[key] == more[key], ("stock repeat drift", key))
    data.update(more)
    check(data)
    out = csv.writer(sys.stdout, lineterminator="\n")
    fields = ["margin_mg", "arm", "switch_attempt", "tick", "native_calls", "minimum_rpm", "final_rpm"]
    out.writerow(fields + ["event_ticks", "stop_s", "residual_rpm", "width_s", "probes", "changes",
                           "fault", "reason", "prefix_sha256", "digest_sha256"])
    for key in sorted(data):
        row = data[key]
        p = row["probe"]
        events = " ".join(f"{i}/{name}" for i, name in row["events"])
        out.writerow([row[k] for k in fields] + [events] + (p["stop"] or [""] * 3) +
                     [p["probes"], p["changes"], row["fault"], p["reason"], row["prefix"], row["digest"]])


if __name__ == "__main__":
    main()
