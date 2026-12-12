"""Reproduce the audit's Linux fixtures from the repository root, outside the checkout."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
DATA = ROOT / "docs/research" / HERE.name
FLAGS = ["-std=c++17", "-Wall", "-Wextra", "-Werror", "-fno-fast-math", "-ffp-contract=off",
         "-Iresearch/native-kernel/src", "-Iresearch/rc-monster-truck/native/src"]
PY = [sys.executable, "-B"]


def require(ok, where):
    if not ok:
        raise ValueError(where)


def run(args, log, **kw):
    with log.open("wb") as dest:
        subprocess.run(args, cwd=ROOT, stdout=dest, check=True, **kw)
    return log.read_text().splitlines()


def reference(out, script, name, *args):
    path = out / name
    lines = run([*PY, HERE / script, *args], path)
    require(path.read_bytes() == (DATA / name).read_bytes(), f"changed fixture {path}")
    print(f"{name} matched {len(lines) - 1} data rows", flush=True)


def native(out, stem):
    runs = []
    for tag, flags in (("opt", ["-O3"]), ("ubsan", ["-O1", "-fsanitize=undefined",
                                                   "-fno-sanitize-recover=all"])):
        exe = out / f"{stem}-{tag}"
        subprocess.run(["g++", *FLAGS, *flags, HERE / f"{stem}.cpp", "-o", exe], cwd=ROOT, check=True)
        runs.append(run([exe], exe.with_suffix(".txt")))
    require(runs[0] == runs[1], stem + " release and sanitizer disagree")
    return runs[0]


def road_rows(lines):
    rows = [bytes.fromhex(s.split()[1]) for s in lines if s.startswith("ROAD_TRACE ")]
    require(len(rows) == 5 and all(len(row) == 22 * 8 for row in rows), "road shape")
    require([struct.unpack_from("<d", r)[0] for r in rows] == [-30., -28.75, -25., -7.5, -3.75],
            "road order")
    for row, pos, value in zip(rows[1:], (16, 8, 8, 8),
                               ("f8ef432b172f653f", "dd54526365784bbf", "894eafa36a752bbf", "bd0881a29ace123f")):
        require(row[pos:pos + 8].hex() == value, "unexpected terrain reference")
    return rows


def checked(out, project, engine, stem, marker):
    dest = out / stem
    run([*PY, "tools/godot/run_checked.py", "--out-dir", dest, "--timeout", "40",
         "--require-text", marker, "--", engine, "--headless", "--path", project, "--audio-driver",
         "Dummy", "--script", HERE / f"{stem}.gd"], out / f"{stem}.log",
        env=dict(os.environ, XDG_DATA_HOME=str(out / "data")), stderr=subprocess.STDOUT)
    log, = dest.glob("*/engine.log")
    return log.read_text().splitlines()


def compare_ties(cpp, gd):
    pairs = []
    for line in cpp:
        if not line.startswith("TIE_NATIVE_PAIR "):
            continue
        _, gap, prefer, *body = line.split()
        rows = []
        for entry in body:
            name, at, shift, width, residual = entry.strip("[]").split(",")
            require(float(shift) == -float(residual), "residual sign")
            rows.append([name, float(at), float(shift), float(width)])
        pairs.append((int(gap.split("=")[1]), prefer == "prefer=B", rows))
    records = [json.loads(line.removeprefix("TIE_PAIR ")) for line in gd if line.startswith("TIE_PAIR ")]
    require(len(pairs) == 10 and pairs == [(p["gap_ulp"], p["prefer_b"], p["reports"]) for p in records],
            "tie reports disagree")


def incident(out, engine):
    project = out / "incident"
    project.mkdir()
    (project / "project.godot").write_text("config_version=5\n")
    pending, seen = ["economy/incident.gd"], set()
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        seen.add(name)
        source = (ROOT / "app" / name).read_bytes()
        (project / name).parent.mkdir(parents=True, exist_ok=True)
        (project / name).write_bytes(source)
        pending.extend(re.findall(r'preload\("res://([^"]+\.gd)"\)', source.decode()))
    checked(out, project, engine, "incident_probe", "INCIDENT_PASS 20")
    target = project / "economy/incident.gd"
    text = target.read_text()
    needle = "\tvar count := _tick_event_count if tick == _last_tick else 0"
    require(text.count(needle) == 1, "mutation site")
    shortcut = ("\tif tick > _last_tick and events.is_empty() and not crashed and not restored:\n"
                "\t\t_last_tick = tick\n\t\t_tick_event_count = 0\n"
                '\t\treturn {ok = true, status = "duplicate"}\n')
    target.write_text(text.replace(needle, shortcut + needle))
    wrong = out / "premature-return"
    wrong.mkdir()
    try:
        checked(wrong, project, engine, "incident_probe", "INCIDENT_PASS 20")
    except subprocess.CalledProcessError:
        log, = (wrong / "incident_probe").glob("*/engine.log")
        failed = [line for line in log.read_text().splitlines() if line.startswith("FAIL ")]
        require(failed == ["FAIL history tail", "FAIL history idempotence"], "unrelated failure")
    else:
        raise ValueError("incident mutation escaped")
    finally:
        target.write_text(text)
    print("20 incident checks passed and the premature return failed both history checks", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="new directory outside the repository")
    parser.add_argument("--engine", action="store_true", help="also run the pinned Linux Godot headlessly")
    args = parser.parse_args()
    out = args.out.resolve()
    if out.is_relative_to(ROOT) or out.exists():
        parser.error("use a new directory outside the repository")
    out.mkdir(parents=True)
    run([*PY, "research/native-kernel/ledger/test_switch_ab.py"], out / "unit.log", stderr=subprocess.STDOUT)
    reference(out, "switch_challenge.py", "switch.csv")
    reference(out, "switch_screen.py", "switch-screen.csv")
    reference(out, "promotion_probe.py", "promotion.csv")
    ties = native(out, "tie_native")
    counts = " cases=20 reports=40 outside_width=8"
    require(ties[-1] == "TIE_NATIVE_DONE" + counts, "tie summary")
    road = native(out, "road_trace")
    require("FIRST_COS_DOWN f7ef432b172f653f" in road, "sensitivity result")
    rows = road_rows(road)
    print("C++ optimized and UBSan controls matched", flush=True)
    if args.engine:
        project = out / "project"
        (project / "physics").mkdir(parents=True)
        (project / "project.godot").write_text("config_version=5\n")
        for name in ("ground_terrain", "lake_surface", "math3d", "rigid_body", "resource_event_step",
                     "event_bracket", "integrator"):
            shutil.copyfile(ROOT / f"app/physics/{name}.gd", project / f"physics/{name}.gd")
        engine = subprocess.check_output(["app/get-godot.sh"], cwd=ROOT, text=True).strip()
        gd = checked(out, project, engine, "road_trace", "ROAD_TRACE_DONE")
        require(road_rows(gd) == rows, "road terms differ")
        compare_ties(ties, checked(out, project, engine, "tie_probe", "TIE_DONE" + counts))
        print("Godot matched all 110 binary64 road values and the near-tie reports", flush=True)
        incident(out, engine)
        reference(out, "thread_matrix.py", "threads.csv", out / "threads")
    print("Review fixtures passed. Historical failures are expected. No release or speed qualification.")


if __name__ == "__main__":
    main()
