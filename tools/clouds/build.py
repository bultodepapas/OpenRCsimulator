#!/usr/bin/env python3
"""Rebuild or verify the stock cloud image with a checked, pinned Godot."""
from __future__ import annotations

import argparse
import filecmp
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools/clouds/cook.cpp"
PACKAGER = ROOT / "tools/clouds/package.gd"
CHECKED = ROOT / "tools/godot/run_checked.py"
ASSET = ROOT / "app/assets/sky/cloud-cache/1253.res"
RAW_SHA256 = "93d9fa956cd6ef849e0e5c78e3d8de1a416edd31e0b158c3012b00bb4a305bac"


def run(args: list[str]) -> None:
    subprocess.run(args, cwd=ROOT, check=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="replace the stock resource after verification")
    parser.add_argument("--cxx", default=os.environ.get("CXX", "c++"), help="C++17 compiler executable")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="openrc-cloud-cook-") as scratch:
        work = Path(scratch)
        executable = work / ("cloud_cook.exe" if os.name == "nt" else "cloud_cook")
        raw = work / "1253.rgh"
        candidate = work / "1253.res"
        run([args.cxx, "-std=c++17", "-O2", "-Wall", "-Wextra", "-Werror", "-pedantic",
             "-fno-fast-math", "-ffp-contract=off", str(SOURCE), "-o", str(executable)])
        run([str(executable), str(raw)])
        digest = hashlib.sha256(raw.read_bytes()).hexdigest()
        if digest != RAW_SHA256:
            raise RuntimeError(f"Raw tile identity mismatch: expected {RAW_SHA256}, got {digest}")
        godot = subprocess.check_output(["bash", str(ROOT / "app/get-godot.sh")], cwd=ROOT, text=True).strip()
        base = [sys.executable, str(CHECKED), "--timeout", "90"]
        command = [godot, "--headless", "--path", str(ROOT / "app"), "--audio-driver", "Dummy",
                   "--script", str(PACKAGER), "--", "--input=" + str(raw)]
        run(base + ["--require-text", "Cloud tile packaged:", "--"] + command + ["--output=" + str(candidate)])
        run(base + ["--require-text", "Cloud tile matches C++ and CPU mirror:", "--"] + command
            + ["--output=" + str(candidate), "--check"])
        if args.write:
            ASSET.parent.mkdir(parents=True, exist_ok=True)
            if ASSET.exists() and filecmp.cmp(candidate, ASSET, shallow=False):
                print("Stock cloud resource is already current", flush=True)
                return 0
            staged = None
            try:
                # The sibling is only the final replacement transaction. Build inputs,
                # candidate, and all other scratch remain in the OS temporary directory.
                with tempfile.NamedTemporaryFile(prefix=".cloud-1253-", suffix=".tmp",
                                                 dir=ASSET.parent, delete=False) as output:
                    staged = Path(output.name)
                    with candidate.open("rb") as source:
                        shutil.copyfileobj(source, output)
                    output.flush()
                    os.fsync(output.fileno())
                shutil.copymode(ASSET if ASSET.exists() else candidate, staged)
                os.replace(staged, ASSET)
            finally:
                if staged is not None:
                    staged.unlink(missing_ok=True)
            print(f"Wrote {ASSET.relative_to(ROOT)}", flush=True)
        else:
            if not ASSET.is_file() or not filecmp.cmp(candidate, ASSET, shallow=False):
                raise RuntimeError("Stock cloud resource differs from the rebuilt image; run with --write")
            print("Stock cloud resource matches C++ and pinned-engine serialization", flush=True)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f"cloud cook failed: {error}", file=sys.stderr)
        raise SystemExit(1)
