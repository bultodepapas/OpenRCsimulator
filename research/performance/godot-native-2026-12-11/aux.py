"""Identify callbacks in disposable projects. See measurements.md for interpretation."""
import argparse
import csv
from pathlib import Path
import subprocess
import sys
import tempfile

from audit_records import HERE, LEDGER, ROOT, checked_row, pair, read, reducer, require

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
    flight = baseline = None
    stock_ids = [b["id"] for b in read(LEDGER / "buckets.json")["buckets"]]
    extended_ids = stock_ids + ["liquid_fuel_flight.aux", "flight_session._coupled_aux", "flight_session._turbine_aux"]
    for kind, name, aircraft, regime in [("stock", *CASES[0]), *(("extended", *c) for c in CASES)]:
        stock = kind == "stock"
        target = base / "inst-rows" if stock else base / "extra-rows" / name
        runs = {}
        for mode in (["on", "off", "no-kernel"] if stock else ["on"]):
            folder = target / mode if stock else target
            clean, probe = pair(folder, aircraft, regime, mode=mode,
                                bucket_ids=stock_ids if stock else extended_ids)
            identity = (clean["backend"]["actual"], clean["machine"], clean["solver_sha256"])
            baseline = baseline or identity
            require(identity == baseline, folder, "series identity")
            if name == "corsair":
                flight = flight or clean["fingerprint"]
                require(clean["fingerprint"] == flight, folder, "Corsair control changed")
            runs[mode] = probe
            if mode == "on":
                pristine = clean
            else:
                require(probe["solver_sha256"] == runs["on"]["solver_sha256"], folder, "copy drift")
        row = checked_row(target, reducer.reduce(runs["on"], pristine=pristine, off=runs.get("off"),
                                                  kernel_off=runs.get("no-kernel")))
        require(not row["closure"]["flag"], target, "ledger closure")
        ident = row["identity"]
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
