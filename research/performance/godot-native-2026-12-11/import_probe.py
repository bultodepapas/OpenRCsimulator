"""Time two imports of a disposable app copy on Linux. Excludes copy time."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from time import monotonic

ROOT = Path(__file__).resolve().parents[3]


def capture(out, engine, label):
    command = [sys.executable, "tools/godot/run_checked.py", "--out-dir", str(out / label),
               "--label", label, "--timeout", "600", "--", engine, "--headless",
               "--path", str(out / "app"), "--audio-driver", "Dummy", "--import"]
    start = monotonic()
    with (out / (label + ".log")).open("wb") as log:
        result = subprocess.run(command, cwd=ROOT, env=dict(os.environ, XDG_DATA_HOME=str(out / "data")),
                                stdout=log, stderr=subprocess.STDOUT)
    wall = monotonic() - start
    path, = (out / label).glob("*/engine.log")
    log = re.sub(r"\x1b\[[0-9;]*m", "", path.read_text(errors="replace"))
    progress = [line.split("reimport | ", 1)[1] for line in log.splitlines() if "reimport | " in line]
    return dict(label=label, elapsed_s=round(wall, 3), exit=result.returncode,
                scene_starts=log.count("Started Import Scene"),
                reached_rock="Rock_Medium_1.gltf" in progress,
                last_progress=progress[-1] if progress else None,
                errors=log.count("ERROR:"), log_sha256=hashlib.sha256(path.read_bytes()).hexdigest())


def footprint(out):
    scenes = list((out / "app/.godot/imported").glob("*.scn"))
    paints = [p for p in scenes if p.name.startswith("f4u_corsair") and ".glb-" in p.name]
    return dict(scene_files=len(scenes), scene_bytes=sum(p.stat().st_size for p in scenes),
                corsair_files=len(paints), corsair_bytes=sum(p.stat().st_size for p in paints))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="fresh directory outside the checkout, allow 5 GiB")
    out = parser.parse_args().output.resolve()
    if out.is_relative_to(ROOT):
        parser.error("choose a fresh directory outside the checkout")
    out.mkdir(parents=True, exist_ok=False)
    engine = subprocess.check_output(["app/get-godot.sh"], cwd=ROOT, text=True).strip()
    tracked = subprocess.check_output(["git", "ls-files", "-z", "app"], cwd=ROOT).split(b"\0")[:-1]
    for name in tracked:
        path = Path(os.fsdecode(name))
        if (ROOT / path).is_symlink() or ".godot" in path.parts:
            raise ValueError(path)
        (out / path).parent.mkdir(exist_ok=True, parents=True)
        shutil.copy2(ROOT / path, out / path)
    # The source installation is separate from Git. Keep the verified aircraft extension.
    shutil.copytree(ROOT / "app/native", out / "app/native", dirs_exist_ok=True, symlinks=True)
    info = dict(tracked=len(tracked), engine=subprocess.check_output([engine, "--version"], text=True).strip(),
                native={str(p.relative_to(out)): hashlib.sha256(p.read_bytes()).hexdigest()
                        for p in (out / "app/native").rglob("*.so")}, runs=[])
    for label in ("cold", "warm"):
        row = capture(out, engine, label)
        info["runs"].append(row)
        info["scene_cache"] = footprint(out)
        (out / "import.json").write_text(json.dumps(info, indent=2) + "\n")
        print(row, flush=True)
        if row["exit"] or row["errors"]:
            raise SystemExit(1)


if __name__ == "__main__":
    main()
