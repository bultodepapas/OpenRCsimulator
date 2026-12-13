"""UI-FS-08 Linux reproduction of the 45229b16 reference audit, including defects."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
PROBE = Path(__file__).with_name("statistics_audit.gd").resolve()
SUITES = (
    "flight_statistics_store", "flight_statistics_resets", "flight_statistics_writer",
    "flight_statistics_lock", "statistics_delete_commit", "ground_flight_events",
    "flight_metrics", "flight_statistics_detector",
)
PROJECT = """config_version=5
[application]
config/name="OpenRC Stats Review"
[rendering]
renderer/rendering_method="gl_compatibility"
[physics]
common/physics_ticks_per_second=240
common/max_physics_steps_per_frame=12
common/physics_jitter_fix=0.0
"""


def stage(project: Path) -> None:
    """Copy only the local script closure and the stock data needed for profile checks."""
    project.mkdir()
    (project / "project.godot").write_text(PROJECT, encoding="utf-8")
    todo = [APP / f"tests/test_{name}.gd" for name in SUITES] + [PROBE]
    # The test and service also resolve scripts by path at runtime.
    todo.extend(APP / f"statistics/{name}.gd" for name in (
        "detector", "reducer", "service", "writer", "store", "fixed_wing_adapter", "profiles",
    ))
    seen = set()
    while todo:
        source = todo.pop().resolve()
        if source in seen:
            continue
        seen.add(source)
        if source != PROBE:
            dest = project / source.relative_to(APP)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, dest)
        text = source.read_text(encoding="utf-8")
        todo.extend(APP / path for path in re.findall(r'preload\("res://([^"]+\.gd)"\)', text))
    for group in ("aircraft", "schema", "ground", "fuels", "glow", "batteries"):
        for source in (APP / "data" / group).rglob("*.json"):
            dest = project / source.resolve().relative_to(APP)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, dest)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cost", action="store_true", help="also run synthetic timing samples")
    args = parser.parse_args()
    if sys.platform != "linux":
        parser.error("the disposable XDG environment is qualified on Linux only")
    sys.path.insert(0, str(ROOT))
    from tools.testqueue.common import require_exclusive
    if os.environ.get("OPENRC_TESTPOOL_CONFIG") and not os.environ.get("OPENRC_TESTQUEUE_CONTEXT"):
        parser.error("the temporary project needs a local exclusive attempt on a pool host")
    require_exclusive("headless")
    editor = subprocess.check_output(["bash", "app/get-godot.sh"], cwd=ROOT, text=True).strip()
    logs = ROOT / "tmp"
    logs.mkdir(exist_ok=True)
    out = tempfile.mkdtemp(prefix="statistics-audit-", dir=logs)
    print(f"Checked reports: {out}", flush=True)
    with tempfile.TemporaryDirectory(prefix="openrc-statistics-") as directory:
        scratch = Path(directory)
        project = scratch / "app"
        stage(project)
        # Record the working-tree inputs actually staged, including local edits.
        files = {p.relative_to(scratch).as_posix(): p for p in project.rglob("*") if p.is_file()}
        files.update({p.name: p for p in (PROBE, Path(__file__).resolve())})
        manifest = "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {name}\n"
                           for name, p in sorted(files.items()))
        (Path(out) / "inputs.sha256").write_bytes(manifest.encode())
        print(f"Input manifest SHA-256 {hashlib.sha256(manifest.encode()).hexdigest()}", flush=True)
        env = os.environ.copy()
        for category in ("DATA", "CONFIG", "CACHE"):
            env[f"XDG_{category}_HOME"] = str(scratch / category.lower())

        def run(label: str, *params: str, marker: str = "") -> None:
            cmd = [sys.executable, "-B", "tools/godot/run_checked.py",
                   "--timeout", "180", "--out-dir", out, "--label", label]
            if marker:
                cmd.extend(["--require-text", marker])
            cmd.extend(["--", editor, "--headless", "--path", str(project),
                        "--audio-driver", "Dummy", *params])
            subprocess.run(cmd, cwd=ROOT, env=env, check=True)

        run("import", "--import")
        run("parse", "--check-only", "--script", str(PROBE))
        for name in SUITES:
            marker = "0 failures" if name == "statistics_delete_commit" else "0 failed"
            run(name, "--script", f"res://tests/test_{name}.gd", marker=", " + marker)
        flags = ["--characterize"]
        if args.cost:
            flags.append("--cost")
        run("audit", "--script", str(PROBE), "--", *flags,
            marker=f"{103 if args.cost else 97} checks, 0 differences from baseline")


if __name__ == "__main__":
    main()
