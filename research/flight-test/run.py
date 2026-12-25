#!/usr/bin/env python3
"""FT-02: run the standard flight-test battery on fixed-wing catalog aircraft and record its provenance.

Usage (repository root):
  python research/flight-test/run.py --out tmp/ft-baseline [--aircraft all|id,id] [--godot PATH] [--jobs N] [--batch-size N]
                                     [--only test,test] [--full-traces] [--app DISPOSABLE_COPY_OF_APP] [--data GENERATED_JSON]
                                     [--physics-backend gdscript_reference|native]
                                     [--params PARAMETERS_JSON] [--flaps FRACTION] [--battery ideal|pack|default]
                                     [--source-commit HASH]   (a copy without Git on another machine)

Writes <out>/<aircraft>/profile.{json,md} plus traces (flight_test.gd), <out>/run.json (card version, git commit and
dirty paths, Godot version, data-file SHA-256 and exit status per aircraft) and <out>/summary.md. Exit status 1 when a
run fails or Godot reports a script error; a test that is not valid is a result, not a run failure.
"""
import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "research" / "flight-test" / "flight_test.gd"
ERROR = re.compile(r"^(SCRIPT ERROR|ERROR):", re.M)


def find_godot(explicit):
    for candidate in [explicit, os.environ.get("GODOT"),
                      ROOT / ".tools" / ("Godot_v4.8-beta2_win64_console.exe" if os.name == "nt" else "Godot_v4.8-beta2_linux.x86_64")]:
        if candidate and Path(candidate).is_file():
            return str(candidate)
    sys.exit("no Godot found: pass --godot or set GODOT (pinned version: app/get-godot.sh)")


APP = ROOT / "app"


def godot(binary, args, timeout):
    command = [binary, "--headless", "--path", str(APP), "--audio-driver", "Dummy", "--script", str(SCRIPT), "--"] + args
    return subprocess.run(command, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)


def git(*args):
    try:
        # rstrip only: porcelain lines start with a status column that may be a space.
        return subprocess.run(["git", "-C", str(ROOT)] + list(args), capture_output=True, text=True, check=True).stdout.rstrip("\n")
    except (OSError, subprocess.CalledProcessError):
        return ""


def card_version():
    match = re.search(r'const VERSION := "([^"]+)"', SCRIPT.read_text(encoding="utf-8"))
    return match.group(1) if match else "unknown"


def card_tests():
    return set(re.findall(r'^\s*_run\("([^"]+)"', SCRIPT.read_text(encoding="utf-8"), re.M))


def data_paths(battery="ideal"):
    """Catalog ID -> data file, read from the catalog source (res:// paths under app/). With a finite battery, the pack
    data of each aircraft that has one."""
    text = (APP / "app_state" / "aircraft_catalog.gd").read_text(encoding="utf-8")
    pairs = re.findall(r'id = "([^"]+)".*?data = "res://([^"]+)"', text, re.S)
    if battery != "ideal":
        pairs += re.findall(r'id = "([^"]+)"(?:(?!\bid = ").)*?battery_data = "res://([^"]+)"', text, re.S)
    return {aircraft: APP / path for aircraft, path in pairs}


def backend_matches(report, requested):
    """Check actual installation separately from the number of ticks flown."""
    backend = report.get("backend")
    if not isinstance(backend, dict) or backend.get("requested") != requested:
        return False
    actual = backend.get("actual")
    if not isinstance(actual, dict) or actual.get("backend") != requested:
        return False
    native = requested == "native"
    if native:
        if not isinstance(actual.get("backend_version"), str) or not actual["backend_version"]:
            return False
        if type(actual.get("abi_version")) is not int or actual["abi_version"] < 1:
            return False
        if not all(re.fullmatch("[0-9a-f]{64}", actual.get(k, ""))
                   for k in ("binary_sha256", "source_sha256", "lock_sha256")):
            return False
    for name, result in report["results"].items():
        if type(result.get("valid")) is not bool:
            return False
        if result["valid"] and name not in {"trim_sweep", "modes", "aero_sweep"} and not result.get("accepted_ticks"):
            return False
    accepted, covered = backend.get("accepted_ticks"), backend.get("native_ticks")
    ticks = [result.get("accepted_ticks") for result in report["results"].values()]
    return (type(accepted) is int and type(covered) is int and bool(ticks)
            and all(type(n) is int and n >= 0 for n in ticks) and accepted == sum(ticks)
            and covered == (accepted if native else 0))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True)
    parser.add_argument("--aircraft", default="all")
    parser.add_argument("--godot")
    parser.add_argument("--physics-backend", choices=("gdscript_reference", "native"),
                        help="require this stage backend for catalog flights (default: gdscript_reference)")
    parser.add_argument("--jobs", type=int, default=min(4, os.cpu_count() or 1))
    parser.add_argument("--batch-size", type=int, help="maximum aircraft per process (default: pairs for the standard 4-job catalog rudder_step, otherwise 1)")
    parser.add_argument("--only")
    parser.add_argument("--full-traces", action="store_true")
    parser.add_argument("--diagnostics", action="store_true", help="also write <test>.aero.csv: regime weights and oracle/local/blended coefficients")
    parser.add_argument("--timeout", type=float, help="seconds per Godot process, including all aircraft in a batch (default: 3600)")
    parser.add_argument("--app", help="a disposable copy of app/ holding one explicit candidate change")
    parser.add_argument("--data", help="generated candidate JSON for one explicitly selected aircraft; data id must match")
    parser.add_argument("--params", help="JSON file {test: {parameter: value}} for the parameterized tests (bench.py writes it)")
    parser.add_argument("--flaps", type=float, help="fly every test with the flaps at this fraction (0-1), on aircraft that have them")
    parser.add_argument("--battery", choices=("ideal", "pack", "default"), default="ideal",
                        help="electric aircraft: constant source (ideal), finite pack, or what a player gets (default)")
    parser.add_argument("--source-commit", help="for a copy without Git: the commit it was made from; recorded as given, not checked")
    args = parser.parse_args()
    if args.source_commit and git("rev-parse", "HEAD"):
        parser.error("--source-commit is only for a copy without Git; this tree knows its commit")
    if args.battery != "ideal" and args.data:
        parser.error("--battery chooses the catalog data; --data already names it")
    if args.params and not Path(args.params).is_file():
        parser.error("--params must name an existing JSON file")
    if args.flaps is not None and not 0.0 <= args.flaps <= 1.0:
        parser.error("--flaps takes 0 to 1")
    available = card_tests()
    expected_tests = set(args.only.split(",")) if args.only is not None else available
    if not expected_tests or not expected_tests <= available:
        parser.error(f"unknown or empty test selection: {sorted(expected_tests - available)}")
    selected_ids = [a for a in args.aircraft.split(",") if a]
    if args.batch_size is not None and args.batch_size < 1:
        parser.error("--batch-size must be positive")
    if not selected_ids or any(not re.fullmatch(r"[A-Za-z0-9_-]+", a) for a in selected_ids):
        parser.error("--aircraft requires catalog IDs")
    if len(selected_ids) != len(set(selected_ids)):
        parser.error("--aircraft must not contain duplicate IDs")
    global APP
    if args.app:
        APP = Path(args.app).resolve()
    data_override = Path(args.data).resolve() if args.data else None
    if data_override and (args.aircraft == "all" or len(selected_ids) != 1):
        parser.error("--data requires exactly one explicit --aircraft")
    if data_override and not data_override.is_file():
        parser.error("--data must name an existing generated aircraft JSON file")
    binary = find_godot(args.godot)
    out = Path(args.out).resolve()
    if out.exists() and (not out.is_dir() or any(out.iterdir())):
        parser.error("--out must be a new or empty directory; existing evidence is preserved")
    out.mkdir(parents=True, exist_ok=True)

    if args.aircraft == "all":
        listing = godot(binary, ["--list"], 300)
        ids = re.findall(r"^FT-AIRCRAFT (\S+)", listing.stdout, re.M)
        if listing.returncode or ERROR.search(listing.stdout + "\n" + listing.stderr) or not ids or len(set(ids)) != len(ids):
            sys.exit("invalid or incomplete fixed-wing catalog listing:\n" + listing.stdout + listing.stderr)
    else:
        ids = selected_ids

    # The measured catalog order keeps four processes occupied. Custom studies
    # and long cards keep their individual deadlines and process isolation.
    catalog_pairs = (args.batch_size is None and args.aircraft == "all" and args.only == "rudder_step"
                     and args.jobs == 4 and len(ids) >= 8 and args.timeout is None
                     and not (args.app or args.full_traces or args.diagnostics))
    if args.batch_size is None:
        args.batch_size = 2 if catalog_pairs else 1
    if args.timeout is None:
        args.timeout = 3600.0

    extra = (["--only=" + args.only] if args.only else []) + (["--full-traces"] if args.full_traces else []) + (["--diagnostics"] if args.diagnostics else [])
    if args.physics_backend:
        extra.append("--physics-backend=" + args.physics_backend)
    if args.params:
        extra.append("--params=" + str(Path(args.params).resolve()))
    if args.flaps is not None:
        extra.append(f"--flaps={args.flaps}")
    if args.battery != "ideal":
        extra.append(f"--battery={args.battery}")
    requested = args.physics_backend or "gdscript_reference"
    if data_override:
        extra.append("--data=" + str(data_override))
    paths = data_paths(args.battery)
    if data_override:
        if ids[0] not in paths:
            parser.error("--data requires a known catalog aircraft")
        paths[ids[0]] = data_override

    def inspect_profile(directory, aircraft, code, errors):
        profile = directory / "profile.json"
        valid = total = loaded_hash = backend = None
        if profile.is_file():
            try:
                report = json.loads(profile.read_text(encoding="utf-8"))
                loaded_hash = report.get("aircraft_input_sha256")
                results = report["results"]
                total = len(results)
                valid = sum(1 for r in results.values() if r.get("valid"))
                backend = report.get("backend")
                if not code and (report.get("format") != card_version() or set(results) != expected_tests):
                    code = "incomplete_card"
                if not code and (report.get("aircraft") != aircraft or not backend_matches(report, requested)):
                    code = "backend_or_aircraft_mismatch"
            except (ValueError, KeyError, TypeError, AttributeError):
                code = code or "invalid_profile"
        data = paths.get(aircraft)
        disk_hash = hashlib.sha256(data.read_bytes()).hexdigest() if data and data.is_file() else None
        identity_matches = isinstance(loaded_hash, str) and len(loaded_hash) == 64 and loaded_hash == disk_hash
        if code == 0 and not identity_matches:
            code = "data_identity_mismatch"
            errors += 1
        return {
            "exit": code, "script_errors": errors, "valid_tests": valid, "tests": total,
            "backend": backend,
            "data_file": (str(data.relative_to(APP)) if data.is_relative_to(APP) else str(data)).replace("\\", "/") if data else None,
            "data_sha256": loaded_hash, "data_file_sha256_after": disk_hash, "data_identity_matches": identity_matches,
        }

    def fly(batch, retry=False):
        shared = len(batch) > 1
        selection = "--batch=" + ",".join(batch) if shared else "--aircraft=" + batch[0]
        # Existing comparators discover <out>/<id>/profile.json. Keep warm results
        # private until the child has exited and its receipts and input hashes pass.
        work = out / f".batch-{batch[0]}" if shared else out
        if retry:
            work = out / f".retry-{batch[0]}"
        if shared or retry:
            work.mkdir()
        started = time.monotonic()
        try:
            result = godot(binary, [selection, "--out=" + str(work)] + extra, args.timeout)
            log = result.stdout + "\n" + result.stderr
            code = result.returncode
        except subprocess.TimeoutExpired as expired:
            log = b"".join(part or b"" for part in (expired.stdout, expired.stderr)).decode("utf-8", errors="replace")
            code = "timeout"
        elapsed = round(time.monotonic() - started, 3)
        log = log.replace(str(ROOT).replace("\\", "/") + "/", "").replace(str(ROOT) + os.sep, "")
        log = "\n".join(line for line in log.splitlines() if not line.startswith("Godot Engine")) + "\n"
        errors = len(ERROR.findall(log))
        receipts = re.findall(r"^FT-BATCH-DONE (\S+) (\d+)$", log, re.M)
        if shared and code == 0 and [aircraft for aircraft, _ in receipts] != batch:
            code = "incomplete_batch"
        durations = {aircraft: int(us) / 1e6 for aircraft, us in receipts}
        shared_log = out / f"batch-{batch[0]}.log"
        if shared:
            shared_log.write_text(log, encoding="utf-8")
        runs = {}
        for aircraft in batch:
            source = work / aircraft
            directory = out / aircraft
            run = inspect_profile(source, aircraft, code, errors)
            if shared:
                run["in_process_s"] = durations.get(aircraft)
            else:
                run["wall_s"] = elapsed
            runs[aircraft] = run
            if shared and catalog_pairs and (code or errors):
                continue  # The individual retry owns the public directory.
            if (shared or retry) and not run["exit"] and not run["script_errors"]:
                source.rename(directory)
            directory.mkdir(exist_ok=True)
            aircraft_log = f"Shared Godot process log: ../{shared_log.name}\n" if shared else log
            if (shared or retry) and source.is_dir():
                aircraft_log += f"Rejected artifacts: ../{work.name}/{aircraft}\n"
            if run["exit"] == "data_identity_mismatch":
                aircraft_log += "ERROR: flight-test loaded input identity does not match the reported data file\n"
            if run["exit"] == "backend_or_aircraft_mismatch":
                aircraft_log += "ERROR: flight-test aircraft or backend coverage does not match the request\n"
            if run["exit"] == "incomplete_card":
                aircraft_log += "ERROR: flight-test version or cases do not match the request\n"
            (directory / "run.log").write_text(aircraft_log, encoding="utf-8")
        if (shared or retry) and not any(work.iterdir()):
            work.rmdir()
        return runs, {"aircraft": batch, "wall_s": elapsed, "exit": code, "script_errors": errors}

    batches = [ids[i:i + args.batch_size] for i in range(0, len(ids), args.batch_size)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        outcomes = list(pool.map(fly, batches))
        # A shared failure must still expose the unaffected aircraft's result.
        # Keep the failed process in the receipt and signal the failure on exit.
        retries = [a for _, p in outcomes if catalog_pairs and len(p["aircraft"]) > 1
                   and (p["exit"] or p["script_errors"]) for a in p["aircraft"]]
        if retries:
            print("Shared catalog process failed; retrying individually: " + ", ".join(retries), file=sys.stderr)
            outcomes.extend(pool.map(fly, ([a] for a in retries), [True] * len(retries)))
    runs = {aircraft: run for batch_runs, _ in outcomes for aircraft, run in batch_runs.items()}

    version = subprocess.run([binary, "--version"], capture_output=True, text=True).stdout.strip()
    dirty = [line[3:] for line in git("status", "--porcelain", "--", "app", "research/flight-test").splitlines()]
    record = {"card": card_version(), "commit": args.source_commit or git("rev-parse", "HEAD"), "commit_given": bool(args.source_commit), "dirty_paths": dirty, "godot": version,
              "app": "app" if APP == ROOT / "app" else str(APP),
              "data_override": str(data_override) if data_override else None,
              "physics_backend": requested, "explicit_backend": args.physics_backend is not None,
              "only": args.only, "aircraft": runs, "jobs": args.jobs, "batch_size": args.batch_size,
              "processes": [process for _, process in outcomes], "full_traces": args.full_traces,
              "diagnostics": args.diagnostics, "flaps": args.flaps, "battery": args.battery,
              "params": json.loads(Path(args.params).read_text(encoding="utf-8")) if args.params else None}
    (out / "run.json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")

    sys.path.insert(0, str(Path(__file__).parent))
    import summarize
    finished = [a for a in ids if runs[a]["exit"] == 0 and not runs[a]["script_errors"] and runs[a]["valid_tests"] is not None]
    if finished:
        from io import StringIO
        buffer = StringIO()
        stdout, sys.stdout = sys.stdout, buffer
        try:
            summarize.main_with(out, finished)
        finally:
            sys.stdout = stdout
        (out / "summary.md").write_text(buffer.getvalue(), encoding="utf-8")

    failed = bool(retries)
    for aircraft, run in runs.items():
        bad = run["exit"] != 0 or run["script_errors"] or run["tests"] is None
        failed = failed or bad
        timing = f", {run['wall_s']} s" if "wall_s" in run else ""
        print(f"{'FAIL' if bad else 'ok  '} {aircraft:32s} exit {run['exit']}, script errors {run['script_errors']}, "
              f"valid {run['valid_tests']}/{run['tests']}{timing}")
    print(f"card {record['card']}, commit {record['commit'][:10]}{' (dirty)' if dirty else ''}; summary {out / 'summary.md'}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
