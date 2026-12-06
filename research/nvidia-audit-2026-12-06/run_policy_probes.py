#!/usr/bin/env python3
"""Run unchanged production policy code in a disposable project using the checked runner.

Linux only: profile isolation uses the Linux XDG locations. This reproduces audit counterexamples.
A successful run means the reported defects
were observed; it does not mean the product was repaired or rendered on NVIDIA.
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

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
RESOURCE = re.compile(r'(?:preload|load)\("res://([^"\n]+)"\)')


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path, help="new directory outside app/")
    args = parser.parse_args()
    if sys.platform != "linux":
        parser.error("this isolated harness supports Linux only; native-platform isolation is not qualified")
    output = args.out.resolve()
    if output.exists() or output.is_relative_to((ROOT / "app").resolve()):
        parser.error("--out must be new and outside app/")
    engine = args.godot.resolve(strict=True)
    output.mkdir(parents=True)
    project = output / "project"
    project.mkdir()
    project.joinpath("project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="OpenRC NVIDIA audit policy fixture"\n'
        '[rendering]\nrenderer/rendering_method="forward_plus"\n', encoding="utf-8")
    shutil.copyfile(HERE / "policy_probe.gd", project / "policy_probe.gd")
    pending = RESOURCE.findall((HERE / "policy_probe.gd").read_text(encoding="utf-8"))
    pending.append("data/gpu/capability.json")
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
    sys.path.insert(0, str(ROOT))
    from tools.godot.run_checked import run_checked
    # Only this fixture's disposable user profile is touched.
    environment = {"XDG_DATA_HOME": str(output / "user-data"),
                   "XDG_CONFIG_HOME": str(output / "user-config"),
                   "XDG_CACHE_HOME": str(output / "user-cache")}
    previous = {key: os.environ.get(key) for key in environment}
    try:
        os.environ.update(environment)
        result = run_checked([str(engine), "--headless", "--path", str(project),
                              "--audio-driver", "Dummy", "--script", "res://policy_probe.gd"],
                             output / "checks", timeout=60, label="nvidia-policy-counterexamples",
                             required=["NV_AUDIT_PROBE checks=4 observed=4"])
    finally:
        for key, value in previous.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
    log = Path(result["log"]).read_text(encoding="utf-8", errors="replace")
    observations = [json.loads(line.removeprefix("NV_AUDIT_JSON ")) for line in log.splitlines()
                    if line.startswith("NV_AUDIT_JSON ")]
    receipt = {"format": "openrc-nvidia-audit-policy-probe-v1",
               "source_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "source_files_sha256": inputs, "fixture_sha256": digest(HERE / "policy_probe.gd"),
               "runner_sha256": digest(Path(__file__)), "engine_sha256": digest(engine),
               "scope": "unchanged GDScript policies, synthetic inputs, headless; no NVIDIA SDK execution",
               "checked_result": result, "observations": observations}
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps({"ok": result["ok"], "receipt": str(output / "receipt.json"),
                      "observations": observations, "diagnostics": result.get("counts")}, indent=2))
    if not result["ok"]:
        print(log[-12000:])
    return 0 if result["ok"] and len(observations) == 1 else 1


if __name__ == "__main__":
    raise SystemExit(main())
