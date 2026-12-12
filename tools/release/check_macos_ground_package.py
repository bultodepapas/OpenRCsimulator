"""Run the signed universal ZIP on ARM64 and check both production ground sessions."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import sys

import macos_reference_receipt as bundle_receipt


def check_sessions(executable: Path, output: Path, expected: str, library_hash: str) -> list[dict]:
    log = output / f"{expected}.log"
    runner = Path(__file__).resolve().parents[1] / "godot/run_checked.py"
    command = [sys.executable, str(runner), "--out-dir", str(output / "checks"),
               "--label", expected, "--timeout", "180", "--require-text", "GROUND_PACKAGE ",
               "--", str(executable), "--headless", "--audio-driver", "Dummy",
               "--log-file", str(output / f"{expected}-godot.log"), "--", "--check-ground-package"]
    with log.open("x") as stream:
        subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT, check=True)
    rows = [json.loads(line.removeprefix("GROUND_PACKAGE ")) for line in log.read_text().splitlines()
            if line.startswith("GROUND_PACKAGE ")]
    if [row["vehicle"] for row in rows] != ["mt8-bisonte", "monster-car-2"]:
        raise ValueError(f"missing car sessions in {log}")
    for row in rows:
        if row["backend"] != expected or row["binary_sha256"] != library_hash or row["tick"] != 720:
            raise ValueError(f"unexpected packaged car identity or tick count in {log}: {row}")
    return rows


def check(archive: Path, output: Path) -> None:
    if sys.platform != "darwin" or platform.machine() != "arm64":
        raise ValueError("an Apple Silicon host running ARM64 Python is required")
    output.mkdir(parents=True, exist_ok=False)
    identity = bundle_receipt.verify_zip(archive)
    install = output / "install"
    install.mkdir()
    subprocess.run(["/usr/bin/ditto", "-x", "-k", str(archive), str(install)], check=True)
    app, = install.glob("*.app")
    executable, = (app / "Contents/MacOS").iterdir()
    inspected = bundle_receipt.verify(executable, "arm64")
    if identity["receipt_sha256"] != inspected["receipt_sha256"]:
        raise ValueError("extracted app differs from the verified ZIP")
    library = app / "Contents/Frameworks/libopenrc_ground_vehicle.dylib"
    for path in (library, app):
        subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(path)], check=True)
    binary_hash = hashlib.sha256(library.read_bytes()).hexdigest()
    native = check_sessions(executable, output, "native", binary_hash)
    # Use the same executable, PCK, scenery and tape with the receipt unavailable
    # in this private extraction. Restore it before handing the app to the caller.
    receipt = app.with_name(app.name + bundle_receipt.SUFFIX)
    held = output / "control-receipt"
    receipt.rename(held)
    try:
        reference = check_sessions(executable, output, "gdscript_reference", "")
    finally:
        held.rename(receipt)
    if [r["state_sha256"] for r in native] != [r["state_sha256"] for r in reference]:
        raise ValueError("final car states differ from the same package running the reference evaluator")
    result = dict(receipt_sha256=inspected["receipt_sha256"], native=native, reference=reference)
    (output / "result.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    check(args.archive.resolve(), args.out.resolve())
