"""Compare completed GPU timestamp durations for one deterministic render workload.

Supply a UTF-8 CSV with this exact header (one row per measured sample).
round,arm,workload,variant,sample,sample_id,gpu_ms

Use 1-based round and sample numbers. Give control (e.g. Off) and candidate
distinct variant IDs. Reference the common conditions and timed interval in
workload, and the rendered input (frame, view, accepted state) in sample_id.
Each sample_id must be unique within a run and match across arms and rounds.
Exclude warmup before numbering samples. Supply positive durations in ms.

JSON reports nearest-rank percentiles per round for both arms and their
paired differences (candidate minus control). max_sample is the first
sample number attaining the maximum. The p95 ranges span whole rounds.

Use the planned counts. See viewport_cost.py for the frozen R0b fixture exporter.
Verify timestamp provenance, identities, alternation, duration and host
conditions separately. The report makes no qualification decision.
"""

import argparse
import csv
import json
import math
import re
from decimal import Decimal


HEADER = "round,arm,workload,variant,sample,sample_id,gpu_ms".split(",")
ARMS = ("control", "candidate")


def distribution(values):
    ordered = sorted(values)
    # Nearest rank, using integer arithmetic for exact percentile boundaries.
    stats = {f"p{p}": ordered[(p * len(values) - 1) // 100] for p in (50, 95, 99)}
    return {
        **stats, "min": ordered[0], "max": ordered[-1],
        "max_sample": values.index(ordered[-1]) + 1,
    }


def index(token, limit, name, line):
    if (not re.fullmatch(r"[1-9][0-9]*", token)
            or len(token) > len(str(limit)) or int(token) > limit):
        raise ValueError(f"line {line}: expected {name} in 1..{limit}")
    return int(token)


def analyze(stream, samples, rounds=3):
    if samples < 1 or rounds < 3:
        raise ValueError("require positive samples and at least three rounds")
    reader = csv.reader(stream, strict=True)
    if next(reader, None) != HEADER:
        raise ValueError(f"expected CSV header {','.join(HEADER)}")

    workload = None
    variants, ids, timings = {}, {}, {}
    for row in reader:
        line = reader.line_num
        if len(row) != len(HEADER) or any(
                not s or s.strip() != s or not s.isprintable() for s in row):
            raise ValueError(f"line {line}: expected seven nonempty fields without padding")
        number, arm, common, variant, sample, identity, token = row
        number = index(number, rounds, "round", line)
        sample = index(sample, samples, "sample", line)
        if arm not in ARMS:
            raise ValueError(f"line {line}: expected control or candidate")
        if workload is not None and common != workload:
            raise ValueError(f"line {line}: mixed workload IDs")
        workload = common
        if variants.setdefault(arm, variant) != variant:
            raise ValueError(f"line {line}: variant IDs must be distinct and stable per arm")
        if ids.setdefault(sample, identity) != identity:
            raise ValueError(f"line {line}: mismatched sample_id for sample {sample}")
        key = (number, arm, sample)
        if key in timings:
            raise ValueError(f"line {line}: duplicate {key}")
        if not re.fullmatch(r"[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?", token):
            raise ValueError(f"line {line}: invalid gpu_ms")
        if not 0 < float(token) < math.inf:
            raise ValueError(f"line {line}: gpu_ms must be positive and finite")
        timings[key] = Decimal(token)

    expected = 2 * rounds * samples
    if len(timings) != expected:
        missing = next((r, arm, s)
                       for r in range(1, rounds + 1) for arm in ARMS
                       for s in range(1, samples + 1) if (r, arm, s) not in timings)
        raise ValueError(f"missing {missing}: expected {expected} records, got {len(timings)}")
    if variants["control"] == variants["candidate"]:
        raise ValueError("control and candidate must have distinct variant IDs")
    if len(set(ids.values())) != samples:
        raise ValueError("duplicate sample_id at different sample numbers")

    results = []
    for number in range(1, rounds + 1):
        control, candidate = (
            [timings[number, arm, s] for s in range(1, samples + 1)] for arm in ARMS
        )
        deltas = [b - a for a, b in zip(control, candidate)]
        results.append({
            "round": number,
            "control_ms": distribution(control),
            "candidate_ms": distribution(candidate),
            "candidate_minus_control_ms": distribution(deltas),
        })
    ranges = {}
    for name in ("control_ms", "candidate_ms", "candidate_minus_control_ms"):
        p95s = [result[name]["p95"] for result in results]
        ranges[name] = [min(p95s), max(p95s)]
    return {
        "workload": workload, "variants": variants, "pairs_per_round": samples,
        "percentile_method": "nearest rank", "rounds": results,
        "p95_range_across_rounds": ranges,
    }


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("csv_file")
    parser.add_argument("--samples", type=int, required=True, help="planned pairs per round")
    parser.add_argument("--rounds", type=int, default=3, help="planned rounds (minimum/default 3)")
    args = parser.parse_args()
    try:
        with open(args.csv_file, encoding="utf-8-sig", newline="") as stream:
            report = analyze(stream, args.samples, args.rounds)
        print(json.dumps(report, default=float, allow_nan=False, indent=2))
    except (OSError, csv.Error, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
