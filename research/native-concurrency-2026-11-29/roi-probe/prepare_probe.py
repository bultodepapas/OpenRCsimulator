"""Bind the stock component and write a two-line candidate into disposable evidence."""

import difflib
import hashlib
import json
import os
import platform
import subprocess
import sys
from pathlib import Path


BASE = "259165077f0dce8a392601b1240e541b93119d9d"
APP = "6734d99931ac576dad7f115d4ba026cbcdd17f2c"
ASSETS = "7cf388f18270d9d18f589b165ed1d07fc1c43c5c"
INCIDENT = "ac2ca88f7df523df115c56cd6ae50ee0c3a13c39a9a2cf9c3f7a8a7c32796de1"
EDITOR = "4.8.beta2.official.cafc17a19"
PROBE = "research/native-concurrency-2026-11-29/roi-probe"


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def prepare(engine, output):
    output.mkdir(parents=True, exist_ok=True)
    original = Path("app/economy/incident.gd")
    version = subprocess.check_output([str(engine), "--version"], text=True).strip()
    if (git("rev-parse", "HEAD:app"), git("rev-parse", "HEAD:assets"), sha(original)) != (APP, ASSETS, INCIDENT):
        raise ValueError("App, assets or ledger differ from pinned main")
    if version != EDITOR or git("status", "--porcelain", "--", "app", "assets"):
        raise ValueError("Unexpected editor or dirty app/assets")
    source = original.read_text(encoding="utf-8")
    eager = '\t\tvar local: Dictionary = resolved.get("actions", {}).get(id, resolved).duplicate(true)\n'
    update = '\t\t\tlocal.recommendation = recommendation\n'
    if source.count(eager) != 1 or source.count(update) != 1:
        raise ValueError("Expected exactly one copy and one guarded write")
    candidate = source.replace(eager, eager.replace(".duplicate(true)", ""))
    candidate = candidate.replace(update, "\t\t\tlocal = local.duplicate(true)\n" + update)
    destination = output / "candidate.gd"
    destination.write_bytes(candidate.encode("utf-8"))
    (output / "candidate.diff").write_text("".join(difflib.unified_diff(
        source.splitlines(keepends=True), candidate.splitlines(keepends=True),
        fromfile=str(original), tofile="generated/candidate.gd")), encoding="utf-8")
    paths = [original, Path("app/economy/damage_assessment.gd"), Path("app/economy/checkpoint.gd"),
             Path("app/sim/aircraft_contact_events.gd"), Path("app/data/economy/cost-profiles.json"),
             Path("app/data/aircraft/f4u_corsair_250.json"), Path("app/data/aircraft/sebart_avanti_s_a200.json"),
             Path("tools/godot/run_checked.py"), Path("app/get-godot.sh"), Path(".github/workflows/concurrency-roi.yml"),
             *(Path(PROBE) / name for name in ("incident_probe.gd", "prepare_probe.py", "reduce.py", "README.md"))]
    receipt = {
        "base_commit": BASE, "experiment_commit": git("rev-parse", "HEAD"), "app_tree": APP, "assets_tree": ASSETS,
        "engine_version": version, "engine_sha256": sha(engine), "candidate_sha256": sha(destination),
        "source_sha256": {str(path): sha(path) for path in paths},
        "kernel": platform.platform(), "architecture": platform.machine(), "cpu_count": os.cpu_count(),
        "affinity": sorted(os.sched_getaffinity(0)) if hasattr(os, "sched_getaffinity") else None,
        "run": {key: os.environ.get(key) for key in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "RUNNER_OS",
                                                     "RUNNER_ARCH", "ImageOS", "ImageVersion")},
    }
    (output / "source.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    prepare(Path(sys.argv[1]).resolve(strict=True), Path(sys.argv[2]))
