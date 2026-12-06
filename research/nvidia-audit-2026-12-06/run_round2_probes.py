#!/usr/bin/env python3
"""Run round-two policy witnesses and the existing cache-gate check on Linux.

Uses the audited Linux stock Godot, a new isolated project/profile and the
repository checked runner. Refuses configured pool/queue execution because this
fixture's profile isolation has only been qualified for local unenrolled runs.
Does not render, install or execute a vendor SDK.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
RESOURCE = re.compile(r'(?:preload|load)\("res://([^"\n]+)"\)')
AUDITED_ENGINE_SHA256 = "34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564"


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if sys.platform != "linux":
        parser.error("Linux only: profile isolation uses XDG directories")
    output = args.out.resolve()
    if output.exists() or output.is_relative_to(ROOT):
        parser.error("--out must be new and outside the repository")
    engine = args.godot.resolve(strict=True)
    engine_sha256 = digest(engine)
    if engine_sha256 != AUDITED_ENGINE_SHA256:
        parser.error("--godot must match the audited 4.8-beta2 Linux x86_64 executable hash")
    sys.path.insert(0, str(ROOT))
    from tools.testqueue.common import enabled
    if os.environ.get("OPENRC_TESTPOOL_CONFIG") or enabled():
        parser.error("configured testpool/testqueue execution requires a separately qualified isolated fixture; "
                     "this research runner does not change or bypass admission configuration")
    from tools.godot.run_checked import run_checked
    output.mkdir(parents=True)
    project = output / "project"
    project.mkdir()
    fixture = HERE / "round2_policy_probe.gd"
    shutil.copyfile(fixture, project / fixture.name)
    pending = RESOURCE.findall(fixture.read_text(encoding="utf-8"))
    pending.extend(["data/gpu/capability.json", "tests/test_pipeline_cache_gate.gd"])
    inputs: dict[str, str] = {}
    while pending:
        relative = pending.pop()
        source = (ROOT / "app" / relative).resolve(strict=True)
        if not source.is_relative_to((ROOT / "app").resolve()):
            raise ValueError(f"resource leaves app: {relative}")
        key = "app/" + relative
        if key in inputs:
            continue
        target = project / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        inputs[key] = digest(source)
        if source.suffix == ".gd":
            pending.extend(RESOURCE.findall(source.read_text(encoding="utf-8")))
    project.joinpath("project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="OpenRC round two audit fixture"\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
        'rendering_device/pipeline_cache/save_chunk_size_mb=3.0\n', encoding="utf-8")
    environment = {"XDG_DATA_HOME": str(output / "user-data"),
                   "XDG_CONFIG_HOME": str(output / "user-config"),
                   "XDG_CACHE_HOME": str(output / "user-cache")}
    previous = {key: os.environ.get(key) for key in environment}
    results = []
    try:
        os.environ.update(environment)
        for script, marker in [(fixture.name, "NV_R2_PROBE checks=7 observed=7"),
                               ("tests/test_pipeline_cache_gate.gd", "pipeline cache gate: 9 checks, 0 failed")]:
            result = run_checked([str(engine), "--headless", "--path", str(project),
                                  "--audio-driver", "Dummy", "--script", "res://" + script],
                                 output / "checks", timeout=60, label=Path(script).stem, required=[marker])
            log = Path(result["log"]).read_text(encoding="utf-8", errors="replace")
            observations = [json.loads(line.removeprefix("NV_R2_JSON ")) for line in log.splitlines()
                            if line.startswith("NV_R2_JSON ")]
            results.append({"script": script, "result": result, "observations": observations})
            print(json.dumps({"script": script, "ok": result["ok"], "counts": result["counts"],
                              "observations": observations}, indent=2))
            if not result["ok"]:
                print(log[-12000:])
    finally:
        for key, value in previous.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
    receipt = {"format": "openrc-nvidia-audit-round2-probes-v1",
               "source_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "production_baseline": "1c7bcdd9189acf895a98c269478e1ab80282eddd",
               "scope": "Linux headless policy witnesses and unchanged cache-gate test; no GPU, SDK, real menu or cache I/O",
               "execution": {"mode": "local_unenrolled", "pool_configured": False,
                             "queue_enabled": False, "profile_environment": environment,
                             "engine_matches_audited_hash": True},
               "source_files_sha256": inputs, "fixture_sha256": digest(fixture),
               "runner_sha256": digest(Path(__file__)), "engine_sha256": engine_sha256,
               "fixture_project_sha256": digest(project / "project.godot"), "checks": results}
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return 0 if all(row["result"]["ok"] for row in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
