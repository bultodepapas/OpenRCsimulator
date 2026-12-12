#!/usr/bin/env python3
"""Synthetic follow-up to switch_screen.py. Run with python3 -B promotion_probe.py.

Only the fixture launcher below supplies the proposed additional evidence.
Real v1 reports lack these receipts and the independent opportunity tape.
No timing, authentication of launches, or production admission is implied.
"""
from copy import deepcopy
import csv
import hashlib
import json
import sys

import switch_challenge as fixtures
from switch_screen import Rejected, check, screen, sources

CALLS, ANSWERS = fixtures.ELIGIBLE, "native_x_answers"
REASONS = {"disabled", "guard"}
IDENTITY = ("aircraft_id", "case_id", "battery", "trim_profile", "backend", "machine",
            "clock", "switches", "a_value", "b_value", "probe_sha256", "session_probe_sha256",
            "solver_sha256", "aircraft_sha256", "tape_sha256")


def digest(report):
    return hashlib.sha256(json.dumps(report, sort_keys=True, allow_nan=False).encode()).hexdigest()


def inspect_batch(ab, data, manifest, identity, opportunities):
    """Compare to separately retained evidence. Never mint IDs or derive eligibility here."""
    flights, _, _ = sources(data)
    check(len(flights) == len(manifest) == len(opportunities), "slot count")
    # Layout comes from the fixture protocol, never from the first report.
    paired = "processes" in data
    windows = 2 if paired else 24
    check(len(flights) == (24 if paired else 3), "wrong number of launches")
    check(all(t == opportunities[0] for t in opportunities), "inconsistent route tape")
    for field in ("launch_id", "report_id"):
        ids = [r.get(field) for r, _ in flights]
        check(all(isinstance(v, str) and v.strip() for v in ids)
              and len(set(ids)) == len(ids), f"missing or repeated {field}")
    totals = {"A": 0, "B": 0}
    last = {"A": [], "B": []}
    for (r, schedule), receipt, tape in zip(flights, manifest, opportunities):
        check((r["launch_id"], r["report_id"], schedule, digest(r)) == receipt, "receipt mismatch")
        check(all(k in r for k in IDENTITY) and digest({k: r[k] for k in IDENTITY}) == identity,
              "unexpected source or identity")
        check(r["requested"] == {"warmup_ticks": 20, "sample_ticks": windows * 10}
              and r["block_ticks"] == 10 and r["blocks"] == windows // 2, "unexpected timing layout")
        check(len(r["windows"]) == len(tape) == windows, "opportunity tape length")
        exposure = {"A": 0, "B": 0}
        calls = served = 0
        for w, ticks in zip(r["windows"], tape):
            check(len(ticks) == 10 and all(type(v) is int and v >= 0 for v in ticks), "invalid opportunity tape")
            expected = sum(ticks)
            c, reasons = w["counters"], w["refusals"]
            check(c[CALLS] == expected, "opportunity mismatch")
            check(set(reasons) == REASONS and all(type(v) is int and v >= 0 for v in reasons.values())
                  and c[ANSWERS] + sum(reasons.values()) == expected, "invalid refusals")
            check(reasons["disabled"] == (expected if w["arm"] == "B" else 0), "wrong refusal arm")
            exposure[w["arm"]] += expected
            calls += expected
            served += c[ANSWERS]
            if schedule == "abba" or "processes" in data:
                totals[w["arm"]] += sum(w["tick_usec"])
                last[w["arm"]].append(w["tick_usec"][-1])
        arms = ("A", "B") if schedule == "abba" else (schedule,)
        check(all(exposure[arm] > 0 for arm in arms), "unexercised arm")
        if schedule == "A" and "processes" not in data:
            check(calls and served / calls >= ab.SERVED_FRACTION, "insufficient control coverage")

    # Refusals stay outside the two rate counters understood by the existing screen.
    result, delta = screen(ab, data, CALLS, ANSWERS)
    veto = []
    if result == "faster_A":
        if totals["A"] >= totals["B"]:
            veto.append("no total saving")
        # Predeclared synthetic event: worst window-ending tick, in microseconds.
        # Real studies need their own event definition and noise policy.
        if max(last["A"]) > max(last["B"]):
            veto.append("window-end hitch")
    return "+".join(veto) or result, delta


def evaluate(*args):
    try:
        return inspect_batch(*args)
    except Rejected as exc:
        return str(exc), None
    except (KeyError, TypeError, ValueError, IndexError, AttributeError, OverflowError):
        return "malformed evidence", None


def launch(data):
    """Mock producer. IDs precede replay attacks. Equal timing arrays are legitimate."""
    flights, _, _ = sources(data)
    for i, (report, _) in enumerate(flights):
        report.update(launch_id=f"L{i}", report_id=f"R{i}", solver_sha256="5" * 64,
                      aircraft_sha256="6" * 64, tape_sha256="7" * 64)
        for w in report["windows"]:
            w["refusals"] = {"guard": 0, "disabled": 10 if w["arm"] == "B" else 0}
    # The synthetic test script specifies ten eligible calls per window,
    # independent of reported counters and measured tick lengths.
    return [[[1] * 10 for _ in range(2 if "processes" in data else 24)] for _ in flights]


def receipts(data):
    return [(r["launch_id"], r["report_id"], schedule, digest(r)) for r, schedule in sources(data)[0]]


def challenges(base, processes):
    data = deepcopy(processes)
    a, b = data["processes"][:2]
    for i, r in enumerate(data["processes"]):
        data["processes"][i] = deepcopy(a if r["schedule"] == "A" else b)
    yield "replayed_pair", data, "missing or repeated launch_id"
    for key in ("all_a", "alternating"):
        data = deepcopy(base)
        n = int(key == "alternating")
        for w in data[key]["windows"]:
            if w["arm"] == "A":
                w["counters"] = {CALLS: n, ANSWERS: n}
                n = 0
        yield f"underreported_{key}", data, "opportunity mismatch"

    for name, position, delay, expected in (
        ("stalls", -1, 40000, "no total saving+window-end hitch"),
        ("total_only", 0, 40000, "no total saving"),
        ("event_only", -1, 200, "window-end hitch"),
    ):
        data = deepcopy(base)
        for w in data["alternating"]["windows"]:
            if w["arm"] == "A":
                w["tick_usec"][position] = delay
        yield name, data, expected

    for field in ("solver_sha256", "aircraft_sha256", "tape_sha256"):
        data = deepcopy(base)
        data["all_b"][field] = "f" * 64
        yield f"changed_{field}", data, "unexpected source or identity"
    data = deepcopy(base)
    for report in data.values():
        report["machine"] = {}
    yield "absent_host", data, "unexpected source or identity"
    data = deepcopy(base)
    data["all_b"]["report_id"] = data["all_a"]["report_id"]
    yield "duplicate_report", data, "missing or repeated report_id"
    data = deepcopy(base)
    w = data["alternating"]["windows"][0]
    w["refusals"]["guard"] = 1
    yield "double_count", data, "invalid refusals"
    w["counters"][ANSWERS] -= 1
    yield "119_of_120", data, "faster_A"
    del w["refusals"]["guard"]
    yield "unnamed_refusal", data, "invalid refusals"
    data = deepcopy(base)
    for w in data["all_a"]["windows"]:
        w["counters"][ANSWERS] = 0
        w["refusals"]["guard"] = 10
    yield "unused_control", data, "insufficient control coverage"


def main():
    fixture = fixtures.fixture_module()
    ab = fixture.ab
    cases = list(fixtures.cases(fixture.flight))
    base, processes = cases[0][2], cases[3][2]
    tapes = {False: launch(base), True: launch(processes)}
    identity = digest({k: base["alternating"][k] for k in IDENTITY})
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["fixture", "prior_screen", "delta_B_minus_A_us", "proposal"])
    count = 0

    def test(name, data, expected, manifest=None, tape=None):
        nonlocal count
        try:
            prior, delta = screen(ab, data, CALLS, ANSWERS)
        except (Rejected, KeyError):
            prior, delta = "rejected or missing field", None
        actual, observed = evaluate(ab, data, receipts(data) if manifest is None else manifest,
                                    identity, tapes["processes" in data] if tape is None else tape)
        writer.writerow([name, prior, delta, actual])
        if actual != expected or (observed is not None and observed != delta):
            raise AssertionError((name, expected, actual))
        count += 1
        return prior

    for name, _, data in cases[:4]:
        if data is not base and data is not processes:
            launch(data)
        test(name, data, {"matched_processes": "faster_A", "no_difference": "quiet"}.get(name, name))
    for name, data, expected in challenges(base, processes):
        if test(name, data, expected) != "faster_A":
            raise AssertionError(f"prior screen changed for {name}")
    manifest = receipts(base)
    data = deepcopy(base)
    data["all_a"]["windows"][0]["tick_usec"][0] += 1
    test("edited_capture", data, "receipt mismatch", manifest)
    del data["all_a"]["launch_id"]
    test("missing_launch", data, "missing or repeated launch_id", manifest)
    data = deepcopy(base)
    del data["all_a"]["probe_sha256"]
    test("missing_source", data, "unexpected source or identity")
    def change(data, tape, index, window, count):
        tape[index][window] = [1] * count + [0] * (10 - count)
        row = sources(data)[0][index][0]["windows"][window]
        active = row["arm"] == "A"
        row["counters"] = {CALLS: count, ANSWERS: count if active else 0}
        row["refusals"]["disabled"] = 0 if active else count

    data, tape = deepcopy((base, tapes[False]))
    change(data, tape, 0, 0, 3)
    test("changed_route", data, "inconsistent route tape", tape=tape)
    for i in (1, 2):
        change(data, tape, i, 0, 3)
    test("variable_opportunities", data, "faster_A", tape=tape)
    tape[2][0].reverse()
    test("same_window_count_wrong_ticks", data, "inconsistent route tape", tape=tape)
    for index, name in ((2, "unexercised_all_b"), (0, "unexercised_alternating_b")):
        data, tape = deepcopy((base, tapes[False]))
        for j, w in enumerate(sources(data)[0][index][0]["windows"]):
            if w["arm"] == "B":
                change(data, tape, index, j, 0)
        test(name, data, "inconsistent route tape", tape=tape)
    data, tape = deepcopy((base, tapes[False]))
    for j, w in enumerate(data["alternating"]["windows"]):
        if w["arm"] == "B":
            for i in range(3):
                change(data, tape, i, j, 0)
    test("unexercised_b_matched_tapes", data, "unexercised arm", tape=tape)
    for paired, original in ((False, base), (True, processes)):
        data = deepcopy(original)
        for r, _ in sources(data)[0]:
            for key in ("requested", "completed"):
                r[key]["warmup_ticks"] += 2000
            for key in ("input_reads", "final_tick", "fingerprint_boundaries"):
                r[key] += 2000
            for w in r["windows"]:
                w["first_tick"] += 2000
        test("warmup_drift_" + ("process" if paired else "switch"), data, "unexpected timing layout")

    # Exercise the original malformed inputs too, retaining the receipts from
    # the matching intact control when the schedule itself cannot be parsed.
    for name, _, data in cases[4:]:
        control = processes if "processes" in data else base
        try:
            launch(data)
            manifest = receipts(data)
        except Rejected:
            manifest = receipts(control)
        reason, delta = evaluate(ab, data, manifest, identity, tapes["processes" in data])
        if delta is not None:
            raise AssertionError(f"unexpected acceptance of {name}")
        try:
            screen(ab, data, CALLS, ANSWERS)
        except Rejected:
            writer.writerow([name, "rejected", None, reason])
        else:
            raise AssertionError(f"prior screen changed for {name}")
        count += 1
    print(f"{count} synthetic expectations matched", file=sys.stderr)


if __name__ == "__main__":
    main()
