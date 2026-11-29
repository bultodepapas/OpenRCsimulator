"""Audit the retained Linux diagnostic inputs and summaries without timing any workload."""

import argparse
from collections import Counter
from copy import deepcopy
import hashlib
import json
import math
from pathlib import Path
import shutil
from statistics import median
import subprocess
import sys
import tempfile


SOURCE_REVISION = "d57e8b44cd7a8179788e84397de333a93c9ceab6"
RAW_SHA256 = {
    "native-probe": "21732db4de8065a37746625aa6a5269b942b43842d801c52c859f454b538f9c7",
    "ipc-probe": "767d9fff0cc943352e9e2aec1807a7b65d621756426341a3bf44a94e4d3f5871",
}
# GitHub Contents API blob IDs for the source revision above.
HEADER_BLOBS = {
    "nk_helicopter_inflow.hpp": "1921129d10d899ed8cf1f92b7f512dee7056a0d2",
    "nk_math.hpp": "44e3ae81b659fd2570c1f05565a329d3965e181e",
}
SIZES = (64, 1024, 16384, 65536)


class InvalidEvidence(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise InvalidEvidence(message)


def load(path):
    return json.loads(path.read_text(encoding="utf-8"))


def positive_integer(value):
    return type(value) is int and value > 0


def percentile(values, q):
    return sorted(values)[math.ceil(q * len(values)) - 1]


def span(values):
    return {"min": min(values), "median": median(values), "max": max(values)}


def check_hashes(probe, headers):
    name = probe.name
    manifest = load(probe / "provenance.json")
    if name == "native-probe":
        hashes = manifest["hashes"]
        tracked = {"raw.json", "summary.json", "probe.cpp", "mutation.cpp",
                   "negative-control.json", "summarize.py"}
        require(manifest["source_revision"] == SOURCE_REVISION, "native source revision")
    else:
        hashes = manifest["sha256"]
        tracked = {"raw.json", "summary.json", "summarize.py", "ipc_probe.cpp"}
        require(manifest["investigated_application_commit"] == SOURCE_REVISION, "IPC source revision")

    require(hashes["raw.json"] == RAW_SHA256[name], "raw dataset identity")
    for filename in tracked:
        digest = hashlib.sha256((probe / filename).read_bytes()).hexdigest()
        require(digest == hashes[filename], f"SHA-256 mismatch for {name}/{filename}")
    if name == "native-probe":
        for header, blob in HEADER_BLOBS.items():
            content = (headers / header).read_bytes()
            git_header = f"blob {len(content)}\0".encode("ascii")
            require(hashlib.sha1(git_header + content).hexdigest() == blob,
                    f"Git source identity differs for {header}")
            require(hashlib.sha256(content).hexdigest() == hashes["../reference-headers/" + header],
                    f"manifest header SHA-256 differs for {header}")
    return {"raw_sha256": RAW_SHA256[name], "checked_files": sorted(tracked)}


def native_records(data):
    expected = {(size, 0, 0) for size in (0, 1, 8, 64, 512)}
    for size in (0, 1, 8, 64, 512):
        for workers in (1, 2, 4, 8):
            for chunk in (1, 8, 32):
                if chunk == 1 or chunk <= size:
                    expected.add((size, workers, chunk))
    cells = [tuple(cell) for cell in data["cells_n_workers_chunk"]]
    require(len(cells) == len(expected) and set(cells) == expected, "native cell roster")
    require(data["seed"] == 20261129 and data["warmup_blocks"] == 8 and data["blocks"] == 200,
            "native trial metadata")
    require(data["input_status_true"] == 490, "reported OK-input count")
    by_cell = {cell: {} for cell in cells}
    for block, index, active, ns in data["samples_block_cell_active_ns"]:
        require(type(index) is int and 0 <= index < len(cells), "native cell index")
        require(type(block) is int and 0 <= block < 200, "native block index")
        require(positive_integer(ns), "nonpositive native duration")
        cell = cells[index]
        n, workers, chunk = cell
        if workers == 0:
            valid_active = active == int(n > 0)
        else:
            valid_active = int(n > 0) <= active <= min(workers, math.ceil(n / chunk))
        require(type(active) is int and valid_active, "impossible native participation")
        require(block not in by_cell[cell], "duplicate native cell in block")
        by_cell[cell][block] = (active, ns)
    require(all(len(blocks) == 200 for blocks in by_cell.values()), "missing native block/cell")
    total_rows = 200 * sum(cell[0] for cell in cells)
    require(data["rows_checked_measured"] == total_rows, "native verified-row count")
    return by_cell


def check_native(probe, raw):
    by_cell = native_records(raw)
    reduced = []
    for cell, blocks in sorted(by_cell.items()):
        n, workers, chunk = cell
        rows = [blocks[b] for b in range(200)]
        active = Counter(a for a, _ in rows)
        times = [t for _, t in rows]
        serial = by_cell[n, 0, 0]
        reduced.append({
            "n": n, "workers": workers, "chunk": chunk,
            "median_ns": median(times), "p95_ns": percentile(times, .95),
            "p99_ns": percentile(times, .99),
            "active_hist": {str(key): count for key, count in active.items()},
            "faster_than_paired_serial": sum(t < serial[b][1] for b, t in enumerate(times)),
        })
    require(reduced == load(probe / "summary.json"), "native summary differs")
    serial_p99 = next(r["p99_ns"] for r in reduced if (r["n"], r["workers"]) == (512, 0))
    better = [[r["workers"], r["chunk"]] for r in reduced
              if r["n"] == 512 and r["workers"] and r["p99_ns"] < serial_p99]
    control = load(probe / "negative-control.json")
    require(control["returncode"] == -6 and control["signal"] == "SIGABRT"
            and control["source_sha256"] == hashlib.sha256((probe / "mutation.cpp").read_bytes()).hexdigest(),
            "recorded native mutation receipt differs")
    return {"cells": len(by_cell), "timings": 200 * len(by_cell),
            "reported_checked_item_rows": raw["rows_checked_measured"],
            "reported_ok_input_templates_of_512": raw["input_status_true"],
            "all_summary_fields_reproduced": True,
            "lower_p99_than_inline_at_512_workers_chunk": better,
            "original_mutation_signal_as_recorded": control["signal"]}


def ipc_records(raw):
    runs = raw["runs"]
    require(raw["clock"] == "CLOCK_MONOTONIC" and raw["warmup_per_block"] == 25
            and raw["samples_per_block"] == 200, "IPC experiment metadata")
    require([run["run"] for run in runs] == list(range(5)), "IPC helper lifetimes")
    for run in runs:
        require(run["first_block_index"] == run["run"] % 4, "IPC size rotation")
        require(positive_integer(run["fork_exec_ready_ns"]) and positive_integer(run["stop_reap_ns"]),
                "nonpositive IPC lifecycle time")
        require(set(run["samples_ns"]) == {str(s) for s in SIZES}, "IPC size roster")
        for values in run["samples_ns"].values():
            require(len(values) == 200 and all(map(positive_integer, values)),
                    "missing or invalid IPC sample")
    return runs


def check_ipc(probe, raw):
    runs = ipc_records(raw)
    summary = {key + "_us": span([r[key + "_ns"] / 1000 for r in runs])
               for key in ("fork_exec_ready", "stop_reap")}
    summary["roundtrip_us"] = {}
    for size in SIZES:
        blocks = [[ns / 1000 for ns in r["samples_ns"][str(size)]] for r in runs]
        summary["roundtrip_us"][str(size)] = {
            "run_medians": span([median(b) for b in blocks]),
            "run_p95": span([percentile(b, .95) for b in blocks]),
            "run_p99": span([percentile(b, .99) for b in blocks]),
            "worst_observed": max(max(b) for b in blocks),
        }
    require(summary == load(probe / "summary.json"), "IPC summary differs")
    return {"helpers": len(runs), "timed_roundtrips": 5 * 4 * 200,
            "timed_plus_warmup_roundtrips": 5 * 4 * 225, "all_summary_fields_reproduced": True}


def make_mutation(raw, case):
    changed = deepcopy(raw)
    if case == "native_missing_sample":
        changed["samples_block_cell_active_ns"].pop()
    elif case == "native_invalid_participation":
        changed["samples_block_cell_active_ns"][0][2] = 85
    elif case == "native_incorrect_work_count":
        changed["rows_checked_measured"] = 42
    elif case == "ipc_missing_sample":
        changed["runs"][-1]["samples_ns"]["65536"].pop()
    elif case == "ipc_invalid_startup":
        changed["runs"][0]["fork_exec_ready_ns"] = -1
    elif case == "ipc_invalid_rotation":
        changed["runs"][1]["first_block_index"] = 3
    return changed


def challenge(probe, raw, validator, cases):
    outcomes = {}
    # The native formatter writes in-place. Keep every corrupted copy and output private.
    with tempfile.TemporaryDirectory() as scratch:
        temp = Path(scratch)
        shutil.copyfile(probe / "summarize.py", temp / "summarize.py")
        for case, formatter_should_reject in cases:
            changed = make_mutation(raw, case)
            (temp / "raw.json").write_text(json.dumps(changed), encoding="utf-8")
            result = subprocess.run([sys.executable, "-E", "summarize.py"], cwd=temp,
                                    capture_output=True, timeout=30, check=False)
            formatter_rejected = result.returncode != 0
            require(formatter_rejected == formatter_should_reject, f"unexpected formatter result for {case}")
            try:
                validator(changed)
            except InvalidEvidence as exc:
                reason = str(exc)
            else:
                raise InvalidEvidence(f"independent validator accepted {case}")
            outcomes[case] = {"formatter_rejected": formatter_rejected, "strict_rejection": reason}
    return outcomes


def main():
    base = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence-dir", type=Path, default=base,
                        help="Directory containing native-probe and ipc-probe")
    parser.add_argument("--headers", type=Path, default=base.parent / "native-kernel" / "src",
                        help="Pinned application native header directory")
    args = parser.parse_args()
    artifacts = args.evidence_dir.resolve()
    if not (artifacts / "native-probe").is_dir() and (artifacts / "evidence/native-probe").is_dir():
        artifacts = artifacts / "evidence"
    report = {
        "format": "openrc-native-concurrency-independent-check-v1", "source_revision": SOURCE_REVISION,
        "retained_header_git_blob_ids": HEADER_BLOBS, "verified_manifests": {}, "mutation_checks": {},
    }
    for name, reducer, validator, mutations in (
        ("native-probe", check_native, native_records, [("native_missing_sample", True),
          ("native_invalid_participation", False), ("native_incorrect_work_count", False)]),
        ("ipc-probe", check_ipc, ipc_records, [("ipc_missing_sample", True),
          ("ipc_invalid_startup", False), ("ipc_invalid_rotation", False)]),
    ):
        probe = artifacts / name
        report["verified_manifests"][name] = check_hashes(probe, args.headers)
        raw = load(probe / "raw.json")
        report[name] = reducer(probe, raw)
        report["mutation_checks"].update(challenge(probe, raw, validator, mutations))
    report["scope"] = ("Retained files and synthetic data only. Executable hashes and runtime output comparisons "
                       "are original provenance. This check does not rebuild or rerun timed experiments.")
    print(json.dumps(report, sort_keys=True, indent=2))


if __name__ == "__main__":
    main()
