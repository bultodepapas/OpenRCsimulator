#!/usr/bin/env python3
"""Proposed screen for paired switch evidence. Demonstration only, no production verdict."""
import csv
import math
import re
import sys

import switch_challenge as fixtures


class Rejected(ValueError):
    pass


def check(condition, reason):
    if not condition:
        raise Rejected(reason)


def order(block):
    return "AB" if block % 4 in (0, 3) else "BA"


def sources(data):
    if set(data) == {"processes"}:
        flights = data["processes"]
        check(flights and len(flights) % 2 == 0, "unpaired process")
        expected = [order(i // 2)[i % 2] for i in range(len(flights))]
        return list(zip(flights, expected)), len(flights) // 2, 1
    check(set(data) == {"alternating", "all_a", "all_b"}, "incomplete controls")
    n = data["alternating"]["blocks"]
    return [(data["alternating"], "abba"), (data["all_a"], "A"), (data["all_b"], "B")], n, n


def windows(flight, schedule, count, eligible, answers):
    check(flight["schedule"] == schedule, "wrong schedule")
    step = flight["block_ticks"]
    warmup = flight["requested"]["warmup_ticks"]
    samples = count * 2 * step
    total = warmup + samples
    check(type(step) is int and 1 <= step <= 72000 and type(count) is int and 1 <= count <= 200
          and samples <= 400000 and type(warmup) is int and warmup >= 0, "invalid window size")
    check(flight["blocks"] == count and len(flight["windows"]) == 2 * count, "window count")
    check(flight["complete"] is True and not flight["failure"]
          and flight["completed"] == flight["requested"] == {"warmup_ticks": warmup, "sample_ticks": samples}
          and flight["input_reads"] == flight["final_tick"] == total
          and flight["fingerprint_boundaries"] == total + 1, "incomplete tick accounting")
    for index, window in enumerate(flight["windows"]):
        block, position = divmod(index, 2)
        pair = order(block) if schedule == "abba" else schedule * 2
        arm = pair[position]
        value = flight["a_value" if arm == "A" else "b_value"]
        check((window["block"], window["position"], window["order"], window["arm"])
              == (block, position, pair, arm), "wrong window order")
        check(type(window["value"]) is type(value) and window["value"] == value, "switch mismatch")
        check(window["first_tick"] == warmup + index * step, "noncontiguous ticks")
        ticks = window["tick_usec"]
        check(len(ticks) == step and all(type(t) in (int, float) and math.isfinite(t) and t >= 0
                                         for t in ticks), "missing or invalid ticks")
        counters = window["counters"]
        check(set(counters) == {eligible, answers} and all(type(v) is int for v in counters.values())
              and 0 <= counters[answers] <= counters[eligible], "invalid answer count")


def screen(ab, data, eligible, answers):
    """Inspect the unmodified inputs and reducer result without seeing fixture names."""
    flights, blocks, count = sources(data)
    check(blocks >= ab.MIN_BLOCKS, "too few paired blocks")
    head = flights[0][0]
    check(eligible != answers and len(head["counters"]) == 2 and set(head["counters"]) == {eligible, answers},
          "expected one eligible and one answer counter")
    check(head["format"] == ab.FORMAT and head["switches"] and head["kernel_timers"] is False
          and head["backend"]["actual"]["backend"] == "native", "unsupported report")
    for digest in (head["probe_sha256"], head["session_probe_sha256"], head["fingerprint"],
                   head["backend"]["actual"]["binary_sha256"]):
        check(re.fullmatch("[0-9a-f]{64}", digest), "invalid digest")
    for flight, schedule in flights:
        for key in ("format", "aircraft_id", "case_id", "battery", "trim_profile", "backend", "machine",
                    "clock", "switches", "a_value", "b_value", "counters", "kernel_timers", "block_ticks",
                    "requested", "fingerprint", "probe_sha256", "session_probe_sha256"):
            check(type(flight[key]) is type(head[key]) and flight[key] == head[key], f"changed {key}")
        windows(flight, schedule, count, eligible, answers)

    row = ab.reduce(**data, eligible=eligible)
    check(not row["errors"] and row["identity"]["exact"]
          and row["identity"].get("process_fingerprints_consistent", True), "identity or reducer error")
    expected_ticks = blocks * head["block_ticks"] * (2 if "processes" in data else 1)
    check(row["rule4"]["blocks"] == blocks and all(
        row["arms"][arm]["ticks"] == row["counters"][arm]["ticks"] == expected_ticks for arm in ("a", "b")),
        "reducer lost samples")
    # The all-A and all-B identity controls do not contribute to the effect.
    measured = data["processes"] if "processes" in data else [head]
    for arm in ("a", "b"):
        raw = [w["counters"] for report in measured for w in report["windows"] if w["arm"] == arm.upper()]
        check(row["counters"][arm]["totals"] == {k: sum(c[k] for c in raw) for k in (eligible, answers)},
              "reducer lost counters")
    reach = row["counters"]["served_fraction"]["a"][answers]
    check(row["counters"]["rule5"]["verdict_arm_a"] is True and reach is not None
          and ab.SERVED_FRACTION <= reach <= 1, "insufficient A coverage")
    delta = row["rule4"]["median_delta_usec"]
    if not row["rule4_verdict"]:
        return "quiet", delta
    check(not row["null_run"] and delta != 0, "null detection")
    return ("faster_A" if delta > 0 else "slower_A"), delta


def main():
    fixture = fixtures.fixture_module()
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["fixture", "screen", "delta_B_minus_A_us", "reason"])
    controls, rejected = [], 0
    for name, target, data in fixtures.cases(fixture.flight):
        try:
            result, delta = screen(fixture.ab, data, fixtures.ELIGIBLE, "native_x_answers")
            reason = ""
        except Rejected as exc:
            result, delta, reason = "rejected", None, str(exc)
        writer.writerow([name, result, delta, reason])
        # Test expectations are separate from the screening function.
        if target in ("detect", "quiet"):
            controls.append((result, delta))
        elif result == "rejected":
            rejected += 1
        else:
            raise AssertionError(f"unexpected acceptance of {name}")
    if controls != [("faster_A", 15), ("slower_A", -25), ("quiet", 0), ("faster_A", 10)] or rejected != 10:
        raise AssertionError("challenge outcomes changed")
    print(f"{len(controls)} controls matched and {rejected} malformed cases rejected", file=sys.stderr)


if __name__ == "__main__":
    main()
