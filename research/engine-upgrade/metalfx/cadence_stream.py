"""Portable DT-MAC-12b scheduler replay. Only a temporary tree is modified."""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import os
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
PATCHES = HERE.parents[2] / "tools/graphics/metalfx/patches"
STATE = "drivers/metal/openrc_mfx_present_state.h"
PROOF = "servers/rendering/storage/metalfx_presentation.h"
PINS = {
    STATE: "0a285e70dfab42dda563a01fabce76a5573c96a1178acee5f1af827ded5958ac",
    PROOF: "66233258ca75412aa791bc17cc270c07b073797252d6b1ece288f19e66b5070d",
}


def run(root: Path, *args: str, data: bytes | None = None) -> str:
    return subprocess.run(args, cwd=root, input=data, check=True, timeout=90,
                          stdout=subprocess.PIPE).stdout.decode("utf-8")


def prepare(root: Path) -> None:
    run(root, "git", "init", "-q")
    for number in ("0008", "0015", "0016", "0017"):
        patch, = PATCHES.glob(number + "-*.patch")
        run(root, "git", "apply", "--whitespace=error", "--include=" + STATE,
            "--include=" + PROOF, "-", data=patch.read_bytes().replace(b"\r\n", b"\n"))
    for path, pin in PINS.items():
        if hashlib.sha256((root / path).read_bytes()).hexdigest() != pin:
            raise RuntimeError(f"Unexpected scheduler dependency {path}. Review the new source first.")


def build(root: Path, variant: str, sanitize: bool) -> dict[str, dict[str, int]]:
    flags = (["-O1", "-fsanitize=undefined", "-fno-sanitize-recover=all"]
             if sanitize else ["-O2"])
    run(root, os.environ.get("CXX", "c++"), "-std=c++17", *flags, "-pthread",
        "-Wall", "-Wextra", "-Werror", "-I.", str(HERE / "cadence_stream.cpp"), "-o", variant)
    output = run(root, str(root / variant))
    print(variant + "\n" + output, end="")
    result = {}
    for row in csv.DictReader(io.StringIO(output)):
        name = row.pop("scenario")
        if name in result:
            raise ValueError(name)
        result[name] = {k: int(v) for k, v in row.items()}
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ubsan", action="store_true", help="use compiler undefined-behavior checks")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="openrc-fg-") as folder:
        root = Path(folder)
        prepare(root)
        control = build(root, "current", args.ubsan)
        # Counterfactual only. The input interval and all other checks stay intact.
        path = root / STATE
        old = b"p_job.real_interval < 2.0 * p_period || p_job.real_interval > 2.1 * p_period"
        new = b"p_job.real_interval < 2.0 * p_period - 1e-6 || p_job.real_interval > 2.1 * p_period + 1e-6"
        original = path.read_bytes()
        if original.count(old) != 1:
            raise ValueError("The interval comparison changed")
        path.write_bytes(original.replace(old, new))
        candidate = build(root, "one_microsecond", args.ubsan)
        if len(control) != 12 or control.keys() != candidate.keys():
            raise RuntimeError("Missing scenarios")
        for results in (control, candidate):
            if results["mismatch_144"]["complete_pairs"] or results["mismatch_fractional"]["complete_pairs"]:
                raise RuntimeError("Cadence mismatch accepted")
            if not results["unproved_source"]["real_only"]:
                raise RuntimeError("Missing GPU proof accepted")
            if not results["busy_endpoint"]["broken_pairs"] or not results["no_drawable_endpoint"]["broken_pairs"]:
                raise RuntimeError("Missed endpoint did not break a pair")
            if results["restart_epoch"]["complete_pairs"] <= results["busy_endpoint"]["complete_pairs"]:
                raise RuntimeError("New epoch did not recover")
        if candidate["rational_60"]["complete_pairs"] != 18000 or control["integer_cap_60"]["complete_pairs"]:
            raise RuntimeError("Expected quantization witness absent")
        if not (control["rational_60"]["complete_pairs"] == 12000
                and control["aligned_fractional"]["complete_pairs"] == 6000
                and candidate["aligned_fractional"]["complete_pairs"] == 18000
                and candidate["integer_cap_long"]["real_only"] > 0
                and candidate["alternating_80us"]["complete_pairs"] == 9000):
            raise RuntimeError("Check source quantization, drift and alternating jitter")
        print("FG_STREAM_CHECKS_OK")


if __name__ == "__main__":
    main()
