#!/usr/bin/env python3
"""NK-10 synthetic challenges for switch_ab.py. Read-only, no Godot or live timings.

Run from the checkout with Python 3.10+. Default exit 0 means the experiment ran.
--fail-on-gap also exits 1 when any deliberately malformed input passes its
target check. Exit 2 indicates a broken baseline or unexpected experiment.
"""
import argparse
import importlib.util
from pathlib import Path
import sys

ELIGIBLE = "native_x_calls"


def fixture_module():
    # Load the repository's public test fixture together with its actual reducer.
    sys.dont_write_bytecode = True
    filename = "research/native-kernel/ledger/test_switch_ab.py"
    options = [Path(__file__).resolve().parents[3] / filename, Path.cwd() / filename]
    path = next((p for p in options if p.is_file()), None)
    if path is None:
        raise FileNotFoundError("Run inside the OpenRC checkout")
    spec = importlib.util.spec_from_file_location("switch_challenge_fixture", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def cases(make):
    def sample(schedule, blocks=12, **options):
        # Add tick continuity and completion fields omitted by the unit fixture.
        report = make(schedule, blocks=blocks, **options)
        step = report["block_ticks"]
        counts = {"warmup_ticks": 20, "sample_ticks": 2 * blocks * step}
        total = sum(counts.values())
        report.update(completed=counts.copy(), requested=counts, final_tick=total,
                      input_reads=total, fingerprint_boundaries=total + 1,
                      machine={"os": "synthetic"}, probe_sha256="1" * 64,
                      session_probe_sha256="2" * 64)
        report["backend"]["actual"]["binary_sha256"] = "3" * 64
        for i, w in enumerate(report["windows"]):
            w["first_tick"] = counts["warmup_ticks"] + i * step
        return report

    def arms(**options):
        return {key: sample(schedule, **options) for key, schedule in
                [("alternating", "abba"), ("all_a", "A"), ("all_b", "B")]}

    def processes():
        return [sample(arm, blocks=1) for i in range(12)
                for arm in ("AB" if i % 4 in (0, 3) else "BA")]

    # Detection and approval are different. A reliably slower A should also
    # pass the two-sided statistical test. Never treat its sign as an A win.
    yield "faster_A", "detect", arms(a=100, b=115)
    yield "slower_A", "detect", arms(a=125, b=100)
    yield "no_difference", "quiet", arms(a=100, b=100)
    yield "matched_processes", "detect", {"processes": processes()}

    data = arms()
    del data["all_b"]
    yield "missing_B_control", "identity", data
    data = arms()
    data["all_b"] = sample("A")
    yield "A_control_twice", "identity", data
    data = arms()
    data["alternating"]["windows"][0]["tick_usec"] = [100]
    yield "one_of_ten_ticks", "window", data
    data = arms()
    data["alternating"]["windows"].append(data["alternating"]["windows"][0].copy())
    yield "duplicate_window", "window", data
    data = arms()
    data["alternating"]["windows"][1]["first_tick"] -= 1
    yield "overlapping_ticks", "window", data
    data = arms()
    data["alternating"]["windows"][0]["value"] = False  # A was meant to be true.
    yield "wrong_switch_value", "window", data
    data = arms()
    data["all_b"]["probe_sha256"] = "4" * 64
    yield "control_probe_changed", "identity", data
    reports = processes()
    reports[-1]["fingerprint"] = "a" * 64
    yield "last_process_drift", "identity", {"processes": reports}
    reports = processes()
    reports.append(sample("B", blocks=1))
    yield "unpaired_process", "window", {"processes": reports}
    yield "answers_exceed_eligible", "reach", arms(served=11)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fail-on-gap", action="store_true")
    strict = parser.parse_args().fail_on_gap
    fixture = fixture_module()
    gaps = failed = 0
    print("fixture,target,rule4,rule5_A,delta_B_minus_A_us,result")
    for name, target, data in cases(fixture.flight):
        control = target in ("detect", "quiet")
        try:
            row = fixture.ab.reduce(**data, eligible=ELIGIBLE)
            effect = row["rule4_verdict"]
            reach = row["counters"]["rule5"]["verdict_arm_a"]
            delta = row["rule4"].get("median_delta_usec")
            if control:
                sign_ok = delta is not None and (delta < 0 if name == "slower_A" else
                                                delta == 0 if target == "quiet" else delta > 0)
                passed = not row["errors"] and effect == (target == "detect") and reach and sign_ok
            else:
                passed = bool(row["errors"]) or not (reach if target == "reach" else effect)
        except fixture.ab.ABError:
            effect = reach = delta = "refused"
            passed = not control
        failed += int(control and not passed)
        gaps += int(not control and not passed)
        outcome = ("control_ok" if passed else "control_failed") if control else ("blocked" if passed else "gap")
        print(f"{name},{target},{effect},{reach},{delta},{outcome}")
    print(f"Malformed cases passing target check = {gaps}. Failed controls = {failed}.", file=sys.stderr)
    return 2 if failed else int(strict and gaps > 0)


if __name__ == "__main__":
    raise SystemExit(main())
