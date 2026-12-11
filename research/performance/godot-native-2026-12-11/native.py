"""Run seven pristine NK-10 timer pairs or summarize an existing run. No runtime edits."""
import argparse
import csv
from pathlib import Path
import subprocess
import sys

from audit_records import LEDGER, ROOT, checked_row, pair, reducer, require

CASES = (
    ("stik", "jensen-das-ugly-stik-60", "trim"),
    ("corsair", "f4u-corsair-250", "runway"),
    ("avanti", "sebart-avanti-s-a200-p100rx", "trim"),
    ("corsair-air", "f4u-corsair-250", "trim"),
    ("stik-ground", "jensen-das-ugly-stik-60", "runway"),
    ("glow", "stik-glow-61fx-2t", "trim"),
    ("electric", "stik-electric-6s", "trim"),
)


def measure(root):
    engine = subprocess.check_output([str(ROOT / "app/get-godot.sh")], text=True).strip()
    for i, (name, aircraft, regime) in enumerate(CASES):
        out = root / name
        subprocess.run([sys.executable, LEDGER / "verify_identical.py", "kernel", "--source", ROOT,
                        "--godot", engine, "--out", out, "--aircraft", aircraft, "--case", regime,
                        "--physics-backend", "native", "--order", ("off-on", "on-off")[i % 2],
                        "--warmup-ticks", "2400", "--sample-ticks", "14400",
                        *(["--battery", "pack"] if name == "electric" else [])], cwd=ROOT, check=True, stdout=sys.stderr)
        subprocess.run([sys.executable, LEDGER / "reduce.py", "--pristine-timed", out / "timed.json",
                        "--pristine", out / "untimed.json", "--json", out / "row.json",
                        "--markdown", out / "row.md"], cwd=ROOT, check=True, stdout=sys.stderr)


def summarize(root):
    baseline = None
    for i, (name, aircraft, regime) in enumerate(CASES):
        target = root / name
        order = ("off-on", "on-off")[i % 2]
        off, on = pair(target, aircraft, regime, order=order)
        row = checked_row(target, reducer.kernel_row(on, off))
        identity = (on["backend"]["actual"], on["machine"], on["solver_sha256"])
        baseline = baseline or identity
        require(identity == baseline and not row["warnings"] and row["identical_to_untimed"],
                target, "timer row or series identity")
        binary = on["backend"]["actual"]["binary_sha256"]
        us = {k: v["usec_per_tick"] for k, v in row["lines"].items()}
        total = row["whole_tick_usec_per_tick"]
        if abs(sum(us.values()) - total) > 1e-6 or row["integrate_tick"]["calls_per_tick"] != 1:
            raise ValueError(f"Check closure and dispatch in {name}")
        ticks = row["tick"]["untimed_tick"]
        batch = row["tick"]["gate_p_untimed_tick"]
        guard = row["methods"]["guards_match_leaf_refs"]
        yield dict(aircraft=aircraft, regime=regime, order=order, samples=14400,
                   **{"off_" + k: round(v, 3) for k, v in ticks.items() if k.endswith("_usec")},
                   off_batch_p95_us=round(batch["p95_batch_mean_usec"], 3),
                   on_total_us=round(total, 3), **{"on_" + k + "_us": round(v, 3) for k, v in us.items()},
                   on_integrator_self_us=round(row["integrate_tick"]["self_usec_per_tick"], 3),
                   on_guard_self_us=round(guard["self_usec_per_tick"], 3),
                   on_guard_max_us=round(guard["max_usec"], 3),
                   max_self_speedup=round(total / (total - us["kernel_self"]), 4),
                   fingerprint=on["fingerprint"], binary_sha256=binary,
                   aircraft_sha256=on["aircraft_sha256"], solver_sha256=on["solver_sha256"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="directory outside the checkout")
    parser.add_argument("--summarize-only", action="store_true")
    args = parser.parse_args()
    base = args.output.resolve()
    if not args.summarize_only:
        if base.is_relative_to(ROOT):
            parser.error("choose a new directory outside the checkout")
        base.mkdir(parents=True, exist_ok=False)
        measure(base)
    records = list(summarize(base))
    writer = csv.DictWriter(sys.stdout, fieldnames=list(records[0]), lineterminator="\n")
    writer.writeheader()
    writer.writerows(records)
