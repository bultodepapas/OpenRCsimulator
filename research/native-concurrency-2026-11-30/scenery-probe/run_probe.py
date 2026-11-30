"""Run checked, alternating component observations in separate processes.

No worker pool, modified native binary, app launch, or rendered measurement.
GNU time reports whole-process resource costs including external oracle work.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT))
from tools.godot.run_checked import run_checked  # noqa: E402

ENGINE = "4.8.beta2.official.cafc17a19"
ENGINE_SHA512 = "428dca05774fb1b163d13a362bb00d0eb82a447634bf717d24fca9944d9f10e75a8bca30222b648ec87da7125339895d8c6985de0a8767b4df5a44d00de35dc9"
ORDERS = [["A1", "B", "A2"], ["B", "A2", "A1"], ["A2", "A1", "B"]]


def sha(path: Path, algo: str = "sha256") -> str:
    return hashlib.new(algo, path.read_bytes()).hexdigest()


def verify_inputs(out: Path) -> None:
    inputs = json.loads((out / "inputs.json").read_text())
    for path, expected in inputs["fixture_files"].items():
        actual = out / "fixture" / path
        if sha(actual) != expected["sha256"] or actual.stat().st_size != expected["bytes"]:
            raise ValueError(f"source changed: {path}")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--engine", type=Path, required=True)
    args = ap.parse_args()
    out, engine = args.out.resolve(), args.engine.resolve()
    verify_inputs(out)
    version = subprocess.check_output([str(engine), "--version"], text=True).strip()
    if version != ENGINE or sha(engine, "sha512") != ENGINE_SHA512:
        raise ValueError("pinned official Linux editor identity mismatch")
    if not Path("/usr/bin/time").is_file():
        raise ValueError("GNU time is required for this Linux component protocol")
    env = {"engine": version, "engine_sha256": sha(engine), "engine_sha512": sha(engine, "sha512"),
        "platform": platform.platform(), "python": sys.version, "cpu_count": os.cpu_count(),
        "affinity": sorted(os.sched_getaffinity(0)),
        "github_run_id": os.environ.get("GITHUB_RUN_ID"), "github_run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT"),
        "orders": ORDERS, "source_zip_sha256": sha(out / "source.zip"),
        "scope": "Linux hosted runner, headless isolated component, no app or native flight"}
    for name, command in [("lscpu", ["lscpu", "-J"]), ("time_version", ["/usr/bin/time", "--version"])]:
        result = subprocess.run(command, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=True)
        env[name] = result.stdout
    (out / "environment.json").write_text(json.dumps(env, indent=2) + "\n")
    checks = out / "checks"

    def execute(label: str, tail: list[str], marker: str | None = None, resources: Path | None = None) -> None:
        command = [str(engine), "--headless", "--path", str(out / "fixture"), "--audio-driver", "Dummy", *tail]
        if resources is not None:
            command = ["/usr/bin/time", "-v", "-o", str(resources), *command]
        result = run_checked(command, out_dir=checks, label=label, timeout=180,
            required=[] if marker is None else [marker])
        print(json.dumps({"label": label, "ok": result.get("ok"), "directory": result.get("directory")}))
        if not result["ok"]:
            raise RuntimeError(f"checked command failed: {label}: {result}")

    execute("component-import", ["--import"])
    correctness = out / "correctness"
    correctness.mkdir()
    execute("correctness", ["--script", "res://probe/probe.gd", "--", "--mode=correctness", "--out=" + str(correctness)],
        "SCENERY_COMPONENT_COMPLETE mode=correctness", correctness / "process-resources.txt")
    result = json.loads((correctness / "result.json").read_text())
    if not result["ok"] or result["failures"]:
        raise RuntimeError("correctness oracle failed")
    for block, order in enumerate(ORDERS, 1):
        for position, arm in enumerate(order, 1):
            current = out / "runs" / f"block-{block}-{arm}"
            current.mkdir(parents=True)
            execute(f"block-{block}-{arm}", ["--script", "res://probe/probe.gd", "--", "--mode=timing",
                "--arm=" + arm, "--out=" + str(current)], "SCENERY_COMPONENT_COMPLETE mode=timing",
                current / "process-resources.txt")
            (current / "order.json").write_text(json.dumps({"block": block, "position": position, "arm": arm}) + "\n")
    verify_inputs(out)
    if sha(engine, "sha512") != ENGINE_SHA512:
        raise ValueError("engine changed during run")
    # Retain the exact source archive plus raw results, not generated import caches.
    shutil.rmtree(out / "fixture")
    print("SCENERY_COMPONENT_PROTOCOL_COMPLETE")


if __name__ == "__main__":
    main()
