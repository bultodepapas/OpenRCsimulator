"""Challenge the frozen and independent scenery reducers using disposable file copies.

Usage: python challenge_scenery_evidence.py EXTRACTED_SCENERY --report challenges.json
No engine or simulator is launched. All changed inputs and reducer outputs are temporary.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import zipfile


FROZEN_SHA = "a8f354505c673a425f17dfc1aa5558459760ceb163730c7cdec5750d576e200b"
INDEPENDENT = Path(__file__).parent / "verify_scenery_independently.py"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def update(path, change):
    obj = json.loads(path.read_bytes())
    change(obj)
    path.write_text(json.dumps(obj, indent=2) + "\n", encoding="utf-8")


def shared_wrong_identity(root):
    def replace(data):
        for row in data["measurements"]:
            if row["layout"] == "stock" and row["mode"] == "load_from":
                row["output_sha256"] = "0" * 64
    for arm in ("A1", "A2", "B"):
        update(root / "runs" / f"block-1-{arm}" / "result.json", replace)


def missing_cell(root):
    update(root / "runs/block-2-B/result.json", lambda data: data["measurements"].pop())


def permuted_cells(root):
    def swap(data):
        rows = data["measurements"]
        rows[0], rows[-1] = rows[-1], rows[0]
    update(root / "runs/block-2-B/result.json", swap)


def wrong_process_order(root):
    update(root / "runs/block-2-B/order.json", lambda data: data.update(position=3))


def edited_public_pair(root, arms):
    for arm in arms:
        path = root / "correctness/oracles" / f"wrong-format.{arm}.bin"
        data = path.read_bytes()
        old = b"format: expected"
        if data.count(old) != 1:
            raise ValueError("Refusal input does not expose the expected single text span")
        path.write_bytes(data.replace(old, b"format: rejected"))


def changed_predicate_tapes(root):
    root = root / "correctness/oracles"
    for arm in ("A", "B"):
        path = root / f"predicate.{arm}.bin"
        data = bytearray(path.read_bytes())
        data[0] ^= 1
        path.write_bytes(data)


def forged_log_identity(root):
    reports = [p for p in (root / "checks").glob("*/report.json")
               if json.loads(p.read_bytes())["label"] == "block-2-B"]
    if len(reports) != 1:
        raise ValueError("Missing unique checked command for digest challenge")
    update(reports[0], lambda data: data.update(log_sha256="0" * 64))


CASES = {
    "unchanged-control": None,
    "one-output-identity-wrong-in-all-three-arms": shared_wrong_identity,
    "measurement-cell-missing": missing_cell,
    "measurement-row-order-permuted-with-values-and-keys-intact": permuted_cells,
    "process-order-receipt-wrong": wrong_process_order,
    "one-public-refusal-binary-altered": lambda root: edited_public_pair(root, ("B",)),
    "both-public-refusal-binaries-altered-identically": lambda root: edited_public_pair(root, ("A", "B")),
    "both-predicate-tapes-altered-identically": changed_predicate_tapes,
    "checked-log-digest-forged": forged_log_identity,
}


def validate(script, root):
    result = subprocess.run([sys.executable, str(script), str(root)], capture_output=True,
                            text=True, timeout=45, env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"})
    lines = [s for s in result.stderr.splitlines() if s.strip()]
    detail = lines[-1].replace(str(root), "<disposable>") if lines else None
    return {"accepted": result.returncode == 0, "exit": result.returncode, "diagnostic": detail}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    root = args.input.resolve()
    with zipfile.ZipFile(root / "source.zip") as archive:
        frozen_bytes = archive.read("harness/reduce.py")
    if sha(frozen_bytes) != FROZEN_SHA:
        raise ValueError("Source archive contains a different reducer from the reviewed freeze")
    results = {}
    for label, mutate in CASES.items():
        with TemporaryDirectory(prefix="openrc-scenery-integrity-") as temp:
            temp = Path(temp)
            staged = temp / "retained"
            shutil.copytree(root, staged)
            frozen = temp / "reduce.py"
            frozen.write_bytes(frozen_bytes)
            if mutate:
                mutate(staged)
            independent_result = validate(INDEPENDENT, staged)
            frozen_result = validate(frozen, staged)
            results[label] = {"frozen": frozen_result, "independent": independent_result}
    control = results["unchanged-control"]
    if not all(row["accepted"] for row in control.values()):
        raise ValueError(f"Unchanged raw data failed a verification control: {control}")
    missed = [name for name, row in results.items()
              if name != "unchanged-control" and row["independent"]["accepted"]]
    if missed:
        raise ValueError(f"Independent verifier accepted corrupted data: {missed}")
    output = {"format": "openrc-independent-scenery-challenges-v1",
              "frozen_reducer_sha256": FROZEN_SHA, "independent_verifier_sha256": sha(INDEPENDENT.read_bytes()),
              "source_archive_sha256": sha((root / "source.zip").read_bytes()), "controls": results}
    args.report.write_text(json.dumps(output, indent=2) + "\n", encoding="utf-8")
    print(f"Audited the unchanged input and {len(results) - 1} disposable mutations")


if __name__ == "__main__":
    main()
