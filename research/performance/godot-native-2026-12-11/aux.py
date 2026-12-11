"""Identify callbacks in disposable projects. See measurements.md for interpretation."""
import argparse
import csv
import json
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
LEDGER = ROOT / "research/native-kernel/ledger"
CASES = [
    ("corsair", "f4u-corsair-250", "runway"),
    ("avanti", "sebart-avanti-s-a200-p100rx", "trim"),
    ("electric", "stik-electric-6s", "trim"),
    ("glow", "stik-glow-61fx-2t", "trim"),
]


def measure(base):
    engine = subprocess.check_output([str(ROOT / "app/get-godot.sh")], text=True).strip()
    table = base / "aux.json"
    table.write_bytes(subprocess.check_output([sys.executable, HERE / "aux_buckets.py"], cwd=ROOT))

    def run(tool, *args):
        subprocess.run([sys.executable, LEDGER / (tool + ".py"), *args], cwd=ROOT,
                       stdout=sys.stderr, check=True)

    def compare(copy, output, aircraft, regime, *flags):
        run("verify_identical", "run", "--source", ROOT, "--godot", engine, "--copy", copy,
            "--out", output, "--physics-backend", "native", "--warmup-ticks", "480",
            "--sample-ticks", "2400", "--aircraft", aircraft, "--case", regime, *flags)

    def reduce_row(source, target, *flags):
        run("reduce", "--probe", source / "instrumented.json", "--pristine", source / "pristine.json",
            "--json", target / "row.json", "--markdown", target / "row.md", *flags)

    stock = base / "inst-rows"
    with tempfile.TemporaryDirectory(dir=base) as work:
        copy = Path(work) / "inst-app"
        run("instrument", "--source", ROOT, "--dest", copy)
        for name, flags in [("on", ["--ledger", "on"]), ("no-kernel", ["--ledger", "on", "--kernel-timing", "off"]),
                            ("off", ["--ledger", "off"])]:
            compare(copy, stock / name, *CASES[0][1:], *flags)
        reduce_row(stock / "on", stock, "--off", stock / "off/instrumented.json",
                   "--kernel-off", stock / "no-kernel/instrumented.json")
    with tempfile.TemporaryDirectory(dir=base) as work:
        copy = Path(work) / "aux-app"
        run("instrument", "--source", ROOT, "--dest", copy, "--buckets", table)
        for name, aircraft, regime in CASES:
            out = base / "extra-rows" / name
            compare(copy, out, aircraft, regime, "--ledger", "on",
                    *(["--battery", "pack"] if name == "electric" else []))
            reduce_row(out, out)


def summarize(base):
    flight = None
    for kind, name, aircraft, regime in [("stock", *CASES[0]), *(("extended", *c) for c in CASES)]:
        stock = kind == "stock"
        target = base / "inst-rows" if stock else base / "extra-rows" / name
        row = json.loads((target / "row.json").read_text())
        ident = row["identity"]
        if not (row["valid_for_record"] and not row["errors"] and not row["closure"]["flag"]
                and ident["aircraft_id"] == aircraft and ident["case_id"] == regime
                and row["sample_ticks"] == 2400 and row["warmup_ticks"] == 480):
            raise ValueError(f"Invalid row {target}")
        for source in (["on", "off", "no-kernel"] if stock else ["."]):
            verdict = json.loads((target / source / "verdict.json").read_text())
            if not verdict["identical"] or not all(c["ok"] for c in verdict["checked_runs"].values()):
                raise ValueError(f"Bad verdict for {target / source}")
            for arm in ["pristine", "instrumented"]:
                record = json.loads((target / source / (arm + ".json")).read_text())
                if (record["fingerprint"] != ident["fingerprint"] or not record["complete"]
                        or record["backend"]["actual"]["backend"] != "native"):
                    raise ValueError(f"Check {source} {arm}")
        if name == "corsair":
            flight = flight or ident["fingerprint"]
            if ident["fingerprint"] != flight:
                raise ValueError("Corsair control changed")
        split = row["split"]["lines"]["step_callback_transition"]
        callbacks = [b for b in row["buckets"] if b["group"] == "callback"]
        active = [b for b in callbacks if b["calls_per_tick"]]
        yield dict(mapping=kind, aircraft=aircraft, regime=regime,
                   pristine_us=round(row["tick"]["pristine_tick"]["mean_usec"], 3),
                   instrumented_us=round(row["tick"]["probe_tick"]["mean_usec"], 3),
                   integrate_callback_us=round(row["kernel"]["methods"]["integrate_tick"]["callback_usec_per_tick"], 3),
                   transition_upper_us=round(split["usec_per_tick"], 3),
                   unmapped_tick_us=round(row["closure"]["coverage"]["uncovered_usec_per_tick"], 3),
                   callback_buckets=len(callbacks),
                   active_calls_and_exclusive_us=" | ".join(
                       f"{b['id']} {b['calls_per_tick']:g}x {b['exclusive_usec_per_tick']:.3f}" for b in active),
                   warnings=" | ".join(row["warnings"]), fingerprint=ident["fingerprint"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="fresh directory outside the checkout")
    parser.add_argument("--summarize-only", action="store_true")
    args = parser.parse_args()
    base = args.output.resolve()
    if not args.summarize_only:
        if base.is_relative_to(ROOT):
            parser.error("choose a new directory outside the checkout")
        base.mkdir(parents=True, exist_ok=False)
        measure(base)
    rows = list(summarize(base))
    writer = csv.DictWriter(sys.stdout, fieldnames=list(rows[0]), lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
