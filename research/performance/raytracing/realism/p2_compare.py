"""Report independent linear patch disagreement for V1c and P2."""
import argparse
import json
from math import isfinite, sqrt
from pathlib import Path


def samples(data, field, pilot):
    if data["crop"] != [0, 532, 1920, 16]:
        raise ValueError("Unexpected reference region")
    batches = data[field]
    if [b["samples"] for b in batches] != [pilot, 256, 256]:
        raise ValueError("Expected a pilot and two 256-sample batches")
    if batches[1]["seed"] == batches[2]["seed"]:
        raise ValueError("Independent batch seeds required")
    rows = []
    for entry in batches:
        if len(entry["patches"]) != 30 or any(len(p) != 3 for p in entry["patches"]):
            raise ValueError("Expected three RGB patches on each of ten cards")
        row = [c for patch in entry["patches"] for c in patch]
        if not all(isfinite(c) for c in row):
            raise ValueError("Nonfinite radiance")
        if row[-3:] != [2, 0.5, 0.125] or row[48:51] != [0.25]*3:
            raise ValueError("Linear emission or mirror coverage changed")
        rows.append(row)
    return rows


def residual(left, right):
    errors = [abs(a-b) for a, b in zip(left, right, strict=True)]
    return {"max_abs": max(errors), "rmse": sqrt(sum(x*x for x in errors)/len(errors))}


def compare(reference, candidate):
    if candidate["fixture"] != "VQ-RTL-P2" or not candidate["ok"] or candidate["errors"]:
        raise ValueError("P2 fixture failed")
    if reference["space"] != "linear Rec.709" or reference["resolution"] != [1920, 1080]:
        raise ValueError("Unexpected reference settings")
    a = samples(reference, "batches", 64)
    b = samples(candidate, "captures", 32)

    def average(rows):
        return [(x+y)/2 for x, y in zip(rows[1], rows[2], strict=True)]

    return {"cycles_pilot_to_final": residual(a[0], a[2]),
            "cycles_between_seeds": residual(a[1], a[2]),
            "p2_pilot_to_final": residual(b[0], b[2]),
            "p2_between_seeds": residual(b[1], b[2]),
            "p2_vs_cycles": residual(average(a), average(b))}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cycles", type=Path)
    parser.add_argument("p2", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(json.loads(args.cycles.read_text(encoding="utf-8")),
                             json.loads(args.p2.read_text(encoding="utf-8"))), indent=2))
