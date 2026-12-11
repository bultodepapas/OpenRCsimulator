"""Run seven pristine NK-10 timer pairs or summarize an existing run. No runtime edits."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
LEDGER = ROOT / "research/native-kernel/ledger"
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
    binary = None
    for i, (name, aircraft, regime) in enumerate(CASES):
        def read(stem):
            return json.loads((root / name / (stem + ".json")).read_text())
        row, verdict, on, off = map(read, ("row", "verdict", "timed", "untimed"))
        order = ("off-on", "on-off")[i % 2]
        if not (row["valid_for_record"] and not row["warnings"] and verdict["identical"]
                and verdict["order"] == (["untimed", "timed"] if i % 2 == 0 else ["timed", "untimed"]) and row["identical_to_untimed"]
                and all(c["ok"] for c in verdict["checked_runs"].values())):
            raise ValueError(f"Inspect ledger verdict for {name}")
        for raw, state in [(on, "on"), (off, "off")]:
            actual = raw["backend"]["actual"]
            if name == "electric" and not (raw["battery"]["mode"] == "pack" and raw["battery"]["dynamic"]):
                raise ValueError("Finite pack required")
            stats = raw["backend"]["native_stats"]
            binary = binary or actual["binary_sha256"]
            if not (raw["complete"] and raw["aircraft_id"] == aircraft and raw["case_id"] == regime
                    and actual["backend"] == "native" and binary == actual["binary_sha256"]
                    and raw["completed"] == {"sample_ticks": 14400, "warmup_ticks": 2400}
                    and stats["context_calls"] == 16800 and stats["stage_calls"] == 67200
                    and raw["final_tick"] == 16800 and raw["observer"]
                    and raw["fingerprint_boundaries"] == 16801 and raw["tick_hz"] == 240
                    and raw["kernel_timing"] == state and raw["fingerprint"] == row["identity"]["fingerprint"]
                    and len(raw["tick_usec"]) == 14400):
                raise ValueError(f"Run mismatch in {name} {state}")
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
