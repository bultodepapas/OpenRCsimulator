"""Test both graphics consumers in disposable minimal projects. No timing attribution."""
import argparse
import csv
import json
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
CONSUMERS = ("render/auto_calibration.gd", "render/frame_phases.gd")
STATIC = 'int(ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1)) == 2'
LIVE = '(not RenderingServer.is_on_render_thread())'


def stage(project, variant, setting):
    project.mkdir(parents=True)
    (project / "project.godot").write_text(
        f"config_version=5\n[rendering]\ndriver/threads/thread_model={setting}\n")
    todo = list(CONSUMERS)
    visited = set()
    while todo:
        name = todo.pop()
        if name in visited:
            continue
        visited.add(name)
        source = (ROOT / "app" / name).read_text(encoding="utf-8")
        todo.extend(re.findall(r'preload\("res://([^"]+\.gd)"\)', source))
        if variant == "experiment" and name in CONSUMERS:
            if source.count(STATIC) != 1:
                raise ValueError(f"Revisit the historical experiment for {name}")
            source = source.replace(STATIC, LIVE)
        path = project / name
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_text(source, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="new scratch directory outside this repository")
    args = parser.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(ROOT):
        parser.error("out must be outside this repository")
    out.mkdir(parents=True)
    engine = subprocess.check_output(["app/get-godot.sh"], cwd=ROOT, text=True).strip()
    cases = []
    for variant in ("original", "experiment"):
        for setting in (1, 2):
            for override in ("omitted", "safe", "separate"):
                dest = out / f"{variant}-{setting}-{override}"
                project = dest / "app"
                stage(project, variant, setting)
                cmd = [sys.executable, "tools/godot/run_checked.py", "--out-dir", str(dest / "runs"),
                       "--timeout", "40", "--require-text", "THREAD_MATRIX ", "--",
                       engine, "--headless", "--path", str(project), "--audio-driver", "Dummy"]
                if override != "omitted":
                    cmd.extend(["--render-thread", override])
                cmd.extend(["--script", str(HERE / "thread_matrix.gd")])
                with (dest / "console.log").open("wb") as log:
                    subprocess.run(cmd, check=True, cwd=ROOT, env=dict(os.environ, XDG_DATA_HOME=str(dest / "data")),
                                   stdout=log, stderr=subprocess.STDOUT)
                log, = (dest / "runs").glob("*/engine.log")
                row, = [json.loads(line.removeprefix("THREAD_MATRIX ")) for line in log.read_text().splitlines()
                        if line.startswith("THREAD_MATRIX ")]
                expect = setting == 2 if override == "omitted" else override == "separate"
                result = setting == 2 if variant == "original" else expect
                expected = dict(setting=setting, separate=expect, calibration=result, phases=result,
                                poll_10_ms=not result, poll_50_ms=True)
                if row != expected:
                    raise ValueError((dest.name, row, expected))
                cases.append(dict(variant=variant, override=override, **expected, mismatch=expect != result))
    writer = csv.DictWriter(sys.stdout, fieldnames=cases[0].keys(), lineterminator="\n")
    writer.writeheader()
    writer.writerows(cases)


if __name__ == "__main__":
    main()
