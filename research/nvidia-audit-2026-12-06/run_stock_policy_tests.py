#!/usr/bin/env python3
"""Run three unchanged policy tests in an isolated Linux headless stock-engine fixture.

This is not a full application launch. The fixture removes only the autoload and
internationalization sections from project.godot, retains the renderer/override
settings under test, and copies app_root.gd for a text-inspection assertion only.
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
RESOURCE = re.compile(r'(?:preload|load)\("res://([^"\n]+)"\)')
TESTS = ("tests/test_renderer_preference.gd", "tests/test_nvidia_reflex.gd", "tests/test_reconstruction.gd")


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if sys.platform != "linux":
        parser.error("this isolated harness supports Linux only")
    output = args.out.resolve()
    if output.exists() or output.is_relative_to((ROOT / "app").resolve()):
        parser.error("--out must be new and outside app/")
    engine = args.godot.resolve(strict=True)
    output.mkdir(parents=True)
    project = output / "project"
    project.mkdir()
    pending = [*TESTS, "data/gpu/capability.json"]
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
    source_project = ROOT / "app/project.godot"
    section = ""
    lines = []
    for line in source_project.read_text(encoding="utf-8").splitlines(keepends=True):
        if line.startswith("[") and line.rstrip().endswith("]"):
            section = line.strip()[1:-1]
        if section not in ("autoload", "internationalization"):
            lines.append(line)
    project.joinpath("project.godot").write_text("".join(lines), encoding="utf-8")
    inputs["app/project.godot"] = digest(source_project)
    shutil.copyfile(ROOT / "app/app_root.gd", project / "app_root.gd")
    inputs["app/app_root.gd"] = digest(ROOT / "app/app_root.gd")
    sys.path.insert(0, str(ROOT))
    from tools.godot.run_checked import run_checked
    environment = {"XDG_DATA_HOME": str(output / "user-data"),
                   "XDG_CONFIG_HOME": str(output / "user-config"),
                   "XDG_CACHE_HOME": str(output / "user-cache")}
    previous = {key: os.environ.get(key) for key in environment}
    results = []
    try:
        os.environ.update(environment)
        for script in TESTS:
            result = run_checked([str(engine), "--headless", "--path", str(project),
                                  "--audio-driver", "Dummy", "--script", "res://" + script],
                                 output / "checks", timeout=60, label=Path(script).stem,
                                 required=["0 failed"])
            log = Path(result["log"]).read_text(encoding="utf-8", errors="replace")
            summary = [line for line in log.splitlines() if "checks," in line]
            results.append({"script": script, "result": result, "summaries": summary})
            print(json.dumps({"script": script, "ok": result["ok"], "counts": result["counts"], "summary": summary}))
            if not result["ok"]:
                print(log[-12000:])
    finally:
        for key, value in previous.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
    receipt = {"format": "openrc-nvidia-audit-stock-policy-baselines-v2",
               "source_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "scope": "unchanged policy scripts in Linux headless stock-engine fixture; no full app, Streamline or GPU execution",
               "fixture_transform": "project.godot removes autoload and internationalization only; app_root.gd copied for text inspection, not executed",
               "source_files_sha256": inputs, "fixture_project_sha256": digest(project / "project.godot"),
               "runner_sha256": digest(Path(__file__)), "engine_sha256": digest(engine), "tests": results}
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return 0 if all(row["result"]["ok"] for row in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
