#!/usr/bin/env python3
"""Verify Phase 3.3's four-aircraft, full-rate rudder-step workload against fresh processes."""
import argparse
import hashlib
import json
from pathlib import Path

AIRCRAFT = ("jensen-das-ugly-stik-60", "stik-electric-6s", "p51d-mustang-120", "gp-extra-300s-60")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def trace_digest(path):
    digest = hashlib.sha256()
    ticks = []
    with path.open("rb") as stream:
        for line in stream:
            if line.startswith(b"# created_utc:"):
                digest.update(b"# created_utc:\n")
                continue
            digest.update(line)
            if not line.startswith((b"#", b"tick,")):
                ticks.append(int(line.split(b",", 1)[0]))
    require(ticks == list(range(721)), f"{path}: incomplete 240 Hz trace")
    return digest.hexdigest()


def fingerprint(directory):
    record = json.loads((directory / "run.json").read_text(encoding="utf-8"))
    jobs, size = record["jobs"], record["batch_size"]
    require((jobs, size) in ((1, 1), (1, 4), (2, 1), (2, 2)), f"{directory}: unknown arm")
    processes = record["processes"]
    expected_batches = [list(AIRCRAFT[i:i + size]) for i in range(0, len(AIRCRAFT), size)]
    require([p["aircraft"] for p in processes] == expected_batches and
            all(p["exit"] == 0 and p["script_errors"] == 0 for p in processes), f"{directory}: process receipts")
    require(record["full_traces"] is True and record["diagnostics"] is False, f"{directory}: trace mode")
    require(tuple(record["aircraft"]) == AIRCRAFT and record["only"] == "rudder_step",
            f"{directory}: unexpected workload or merge order")
    outputs = {"card": record["card"], "godot": record["godot"],
               "summary": hashlib.sha256((directory / "summary.md").read_bytes()).hexdigest()}
    for aircraft, run in record["aircraft"].items():
        folder = directory / aircraft
        profile = json.loads((folder / "profile.json").read_text(encoding="utf-8"))
        duration_key = "wall_s" if size == 1 else "in_process_s"
        require(run[duration_key] > 0, f"{folder}: missing aircraft completion time")
        require(run["exit"] == 0 and run["script_errors"] == 0 and run["data_identity_matches"] is True
                and run["valid_tests"] == run["tests"] == 1 and profile["aircraft"] == aircraft
                and run["data_sha256"] == profile["aircraft_input_sha256"], f"{folder}: invalid receipt")
        require(list(profile["results"]) == ["rudder_step"] and profile["results"]["rudder_step"]["valid"] is True,
                f"{folder}: incomplete card")
        del profile["results"]["rudder_step"]["wall_s"]
        outputs[f"{aircraft}/profile.json"] = hashlib.sha256(json.dumps(profile).encode()).hexdigest()
        outputs[f"{aircraft}/profile.md"] = hashlib.sha256((folder / "profile.md").read_bytes()).hexdigest()
        traces = sorted(folder.glob("*.csv"))
        require([p.name for p in traces] == ["rudder_step_left.csv", "rudder_step_right.csv"],
                f"{folder}: unexpected trace inventory")
        for path in traces:
            outputs[f"{aircraft}/{path.name}"] = trace_digest(path)
    return (jobs, size), outputs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidates", type=Path, nargs="+")
    args = parser.parse_args()
    arm, expected = fingerprint(args.baseline)
    require(arm == (1, 1), "expected a fresh serial baseline")
    arms = {arm}
    for directory in args.candidates:
        arm, actual = fingerprint(directory)
        arms.add(arm)
        for key in expected:
            require(actual[key] == expected[key], f"{directory}: {key} differs")
        print(f"{directory} (jobs={arm[0]}, batch size={arm[1]}): four matching profiles and eight matching traces (5768 recorded rows)")
    require(len(arms) == 4, "expected fresh and warm serial and parallel runs")


if __name__ == "__main__":
    main()
