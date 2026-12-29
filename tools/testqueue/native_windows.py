"""Fixed Windows native suite partitions, run only inside the queue's disposable copy."""
from __future__ import annotations

import csv
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile

from .common import inherited

ROOT = Path(__file__).resolve().parents[2]
KERNEL = ROOT / "research/native-kernel"
REGIMES = ("hull", "rolling", "airborne", "soft_cut")
PARTS = {"nk4-qualify", "rcv-qualify", "fwu61", *("fwu61-" + regime.replace("_", "-") for regime in REGIMES)}


def run_partition(attempt: Path, part: str) -> dict:
    if part not in PARTS or sys.platform != "win32":
        raise ValueError("expected a Windows native suite partition")
    if (ROOT != attempt.resolve() / "source" or attempt.resolve().drive.lower() == "c:"
            or Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve() != attempt.resolve()):
        raise ValueError("Windows native work requires an owned attempt off C:")
    if not inherited("headless") or not inherited("performance"):
        raise ValueError("Windows native work requires exclusive headless admission")
    engine = Path(os.environ["OPENRC_GODOT"])
    env = dict(os.environ, LOCALAPPDATA=str(attempt / "profile"), PYTHONDONTWRITEBYTECODE="1",
               PYTHONUTF8="1", GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="core.autocrlf", GIT_CONFIG_VALUE_0="false")
    if part == "rcv-qualify":
        return qualify_ground(attempt, engine, env)
    if part == "nk4-qualify":
        with tempfile.TemporaryDirectory(dir=attempt / "temp") as scratch:
            return qualify(attempt, Path(scratch), engine, env)
    regimes = REGIMES if part == "fwu61" else (part.removeprefix("fwu61-").replace("-", "_"),)
    return campaign(attempt, engine, env, regimes)


def seed_toolchain(tools: Path, builder, env: dict) -> None:
    # Reuse installed dependencies read-only. The builder verifies the pins in the private copy.
    cache = Path("D:/OpenRC/nk-toolchain")
    compiler = cache / "mingw/components-20.0"
    if not shutil.which("g++") and (compiler / "bin/g++.exe").is_file():
        env["PATH"] = str(compiler / "bin") + os.pathsep + env["PATH"]
        env["C_INCLUDE_PATH"] = env["CPLUS_INCLUDE_PATH"] = str(compiler / "include")
    seed = cache / "tool-root-final"
    if (seed / "godot-cpp/.git").is_dir():
        subprocess.run(["git", "clone", "-q", "--no-hardlinks", str(seed / "godot-cpp"),
                        str(tools / "godot-cpp")], env=env, check=True)
    wheel = seed / "downloads" / builder.locked.load_lock()["scons"]["wheel_filename"]
    if wheel.is_file():
        (tools / "downloads").mkdir()
        shutil.copyfile(wheel, tools / "downloads" / wheel.name)


def qualify_ground(attempt: Path, engine: Path, env: dict) -> dict:
    """Build and prove the development DLL without modifying the source checkout."""
    script = ROOT / "research/rc-monster-truck/native/build.py"
    spec = importlib.util.spec_from_file_location("ground", script)
    ground = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ground)
    tools = ground.locked.TOOL_ROOT / "mingw"
    tools.mkdir(parents=True)
    seed_toolchain(tools, ground, env)
    command = [sys.executable, str(script), "--mingw-dev"]
    subprocess.run([*command, "--jobs", "8", "--godot", str(engine)], cwd=ROOT, env=env, check=True)
    subprocess.run([*command, "--install-host-only"], cwd=ROOT, env=env, check=True)
    evidence = attempt / "rcv"
    evidence.mkdir()
    for name in ("openrc_ground_vehicle.dll", "build-receipt.windows.json", "LICENSE.godot-cpp.md",
                 "parity-windows-latest.log"):
        shutil.copyfile(tools / name, evidence / name)
    return json.loads((evidence / "build-receipt.windows.json").read_bytes())


def qualify(attempt: Path, tools: Path, engine: Path, env: dict) -> dict:
    """Follow NK-4's installer gates, including its separate mutation build."""
    subprocess.run([sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--timeout", "180",
                    "--out-dir", str(attempt / "checks"), "--label", "stage-parse", "--",
                    str(engine), "--headless", "--path", str(ROOT / "app"), "--audio-driver", "Dummy",
                    "--check-only", "--script", str(KERNEL / "stage_oracle.gd")], cwd=ROOT, env=env, check=True)
    spec = importlib.util.spec_from_file_location("nk4", KERNEL / "build_windows.py")
    windows = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(windows)
    builder = windows.nk
    env["OPENRC_NK_TOOL_ROOT"] = str(tools)
    seed_toolchain(tools, builder, env)

    def launch(script, *args):
        print(script, *args, flush=True)
        subprocess.run([sys.executable, str(KERNEL / script), *args], cwd=ROOT, env=env, check=True)

    launch("build_windows.py", "--jobs", "8")
    launch("build_windows.py", "--jobs", "8", "--mutant")
    for key in builder.VERIFICATIONS:
        launch("run.py", "--godot", str(engine), "--script", builder.ORACLE_SCRIPTS[key],
               *shlex.split(builder.ORACLE_ARGUMENTS[key]), "--timeout", "2400")
    launch("build_windows.py", "--install-app")
    installed = ROOT / "app/native/kernel"
    receipt = installed / "build-receipt-windows.json"
    record = json.loads(receipt.read_bytes())["platforms"]["windows"]
    evidence = attempt / "nk4"
    evidence.mkdir()
    for gate in record["verification"].values():
        shutil.copyfile(tools / gate["results"], evidence / gate["results"])
    for name in (".gdignore", "openrc_native_kernel.dll", "openrc_native_kernel_windows.gdextension",
                 receipt.name, "LICENSE.godot-cpp.md"):
        shutil.copyfile(installed / name, evidence / name)
    return {"binary_sha256": record["binary_sha256"], "gates": sorted(record["verification"]),
            "receipt_sha256": builder.sha256_file(receipt)}


def campaign(attempt: Path, engine: Path, env: dict, regimes: tuple[str, ...]) -> dict:
    """Validate the installed stage and replay before collecting production cases."""
    # The receipt binds the actual engine. The console wrapper has a separate identity.
    direct = engine.with_name(engine.name.replace("_console.exe", ".exe"))
    receipt = ROOT / "app/native/kernel/build-receipt-windows.json"
    record = json.loads(receipt.read_bytes())["platforms"]["windows"]
    if hashlib.sha256(direct.read_bytes()).hexdigest() != record["engine_sha256"]:
        raise ValueError("Windows engine differs from the native receipt")

    def checked(label, *args, require=None):
        command = [sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--out-dir", str(attempt / "checks"),
                   "--timeout", "1800", "--label", label]
        if require:
            command.extend(["--require-text", require])
        subprocess.run([*command, "--", str(engine), "--headless", "--path", str(ROOT / "app"),
                        "--audio-driver", "Dummy", *args], cwd=ROOT, env=env, check=True)

    if not json.loads((attempt / "manifest.json").read_bytes())["import_files"]:
        checked("import", "--import")
    for test in ("stage", "session", "replay"):
        checked(test, "--script", f"res://tests/test_native_{test}.gd",
                require=f"NK3_NATIVE_{test.upper()}_NATIVE verdict=pass")

    output = attempt / "fwu61"
    output.mkdir()
    shutil.copyfile(receipt, output / receipt.name)
    reports = {}
    for regime in regimes:
        print("Collecting FWU-61", regime, flush=True)
        table = output / (regime + ".csv")
        subprocess.run([sys.executable, str(KERNEL / "ledger/rolling_report.py"), str(output / regime),
                        "--case", regime, "--trim-profile", "production", "--collect-with", str(direct),
                        "--receipt", str(output / receipt.name), "--out", str(table)], cwd=ROOT, env=env, check=True)
        with table.open(encoding="utf-8", newline="") as stream:
            rows = list(csv.DictReader(stream))
        if len(rows) != (2 if regime == "soft_cut" else 8) or any(row["regime"] != regime for row in rows):
            raise ValueError("incomplete FWU-61 report")
        reports[regime] = {"rows": len(rows), "sha256": hashlib.sha256(table.read_bytes()).hexdigest()}
    return {"binary_sha256": record["binary_sha256"], "reports": reports}
