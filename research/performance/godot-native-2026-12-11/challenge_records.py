"""Replay both series, then change one JSON field per test in memory. No writes."""
import argparse
from pathlib import Path
from unittest.mock import patch

import audit_records as audit
import aux
import native


def challenge(driver, base, path, fields, replacement, expected):
    """Refuse a false green from a test that never reached the intended record."""
    original = audit.read
    hits = 0

    def altered(file):
        nonlocal hits
        data = original(file)
        if file == path:
            hits += 1
            obj = data
            for key in fields[:-1]:
                obj = obj[key]
            key = fields[-1]
            if obj[key] == replacement:
                raise AssertionError(f"ineffective mutation at {path} {fields}")
            obj[key] = replacement
        return data

    with patch.object(audit, "read", altered):
        try:
            list(driver.summarize(base))
        except ValueError as exc:
            if hits != 1 or expected not in str(exc):
                raise
            print(f"blocked {path.relative_to(base)} {fields} ({expected})")
            return
    raise AssertionError(f"accepted mutation at {path} {fields}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("native", type=Path, help="existing native.py output")
    parser.add_argument("aux", type=Path, help="existing aux.py output")
    args = parser.parse_args()
    total = 0
    for driver, root, count in [(native, args.native, 7), (aux, args.aux, 5)]:
        baseline = list(driver.summarize(root))
        if len(baseline) != count:
            raise AssertionError("incomplete baseline")
        print(f"control {driver.__name__}: {len(baseline)} rows")
        if driver is native:
            dirs = [(root / name, root / name) for name, *_ in native.CASES]
            mean = ("tick", "untimed_tick", "mean_usec")
        else:
            stock = root / "inst-rows"
            dirs = [(stock / "on", stock)]
            dirs.extend((root / "extra-rows" / name,) * 2 for name, *_ in aux.CASES)
            mean = ("tick", "pristine_tick", "mean_usec")
        for pair, row in dirs:
            challenge(driver, root, pair / "verdict.json", ("checked_runs",), {}, "exactly both checked runs")
            challenge(driver, root, row / "row.json", mean, -710, "stale reduction")
            total += 2

    def test(driver, filename, fields, value, reason):
        nonlocal total
        base = args.native if driver is native else args.aux
        challenge(driver, base, base / filename, fields, value, reason)
        total += 1

    test(native, "stik/verdict.json", ("fingerprint",), "0" * 64, "stale verdict")
    test(native, "stik/verdict.json", ("checked_runs", "timed", "process_exit"), 1, "failed timed capture")
    test(native, "stik/timed.json", ("machine", "godot"), "other", "machine drift")
    test(native, "stik/untimed.json", ("solver_sha256",), "0" * 64, "solver drift")
    test(native, "stik/timed.json", ("kernel_timing",), "off", "timer arm")
    test(native, "stik/untimed.json", ("input_usec", 0), 999999, "tick partition")
    test(native, "stik/timed.json", ("kernel_method_stats", "overflow"), 1, "method timing state")
    test(native, "stik/untimed.json", ("fingerprint",), "0" * 64, "raw identity differences")
    test(aux, "inst-rows/on/verdict.json", ("checked_runs",), {"pristine": {"ok": True}},
         "exactly both checked runs")
    test(aux, "inst-rows/off/pristine.json", ("backend", "native_stats", "stage_calls"), 0, "session counters")
    test(aux, "inst-rows/no-kernel/instrumented.json", ("nk10_ledger", "kernel_switch"), "1", "ledger arm")
    test(aux, "inst-rows/on/instrumented.json", ("nk10_ledger", "window", "first_tick"), 0, "ledger arm")
    test(aux, "extra-rows/electric/pristine.json", ("battery", "dynamic"), False, "finite pack")
    test(aux, "extra-rows/glow/instrumented.json", ("simulation_usec",), [1], "invalid simulation_usec")
    print(f"12 baseline rows accepted, {total} mutations blocked")


if __name__ == "__main__":
    main()
