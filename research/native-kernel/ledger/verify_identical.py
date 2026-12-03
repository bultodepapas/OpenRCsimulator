#!/usr/bin/env python3
"""NK-10 cost ledger: prove that instrumentation leaves the simulation unchanged.

Runs (or takes the outputs of) one session_probe case on the pristine app and on the instrumented copy and requires
identical state fingerprints and run identities. Any difference fails and prints both values.

  compare --pristine P.json --instrumented I.json
  run --godot EXE --source ROOT --copy DEST --out NEW_DIR --aircraft ID --case CASE [probe options]
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import sys
from typing import Any

HERE = Path(__file__).resolve().parent
VERDICT_FORMAT = "openrc-nk10-identity v1"
MANIFEST_FORMAT = "openrc-nk10-ledger-copy v1"
# Every field that describes what was simulated. Timings, probe/solver source identities and machine are excluded.
IDENTICAL = ("fingerprint", "fingerprint_boundaries", "final_tick", "completed", "requested", "input_reads",
             "aircraft_id", "case_id", "observer", "aircraft_sha256", "experimental_native_macos", "trim_profile",
             "trim_start", "battery", "world", "tick_hz", "template_release")
EXPECTED_TO_DIFFER = ("probe_sha256", "solver_sha256")
SWITCHES = ("OPENRC_LEDGER", "OPENRC_LEDGER_KERNEL")


class VerifyError(ValueError):
    pass


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def _native_counts(report: dict) -> Any:
    stats = report.get("backend", {}).get("native_stats") or {}
    return {key: stats.get(key) for key in ("stage_calls", "context_calls")} if stats else None


def compare(pristine: dict, instrumented: dict) -> dict:
    differences = []
    for label, report in (("pristine", pristine), ("instrumented", instrumented)):
        if report.get("complete") is not True or report.get("failure"):
            differences.append({"field": f"{label}.complete", "pristine": pristine.get("failure"),
                                "instrumented": instrumented.get("failure")})
    for label, report in (("pristine", pristine), ("instrumented", instrumented)):
        fingerprint = report.get("fingerprint")
        if not isinstance(fingerprint, str) or not fingerprint:
            differences.append({"field": f"{label}.fingerprint missing or empty", "pristine": pristine.get("fingerprint"),
                                "instrumented": instrumented.get("fingerprint")})
    if "nk10_ledger" in pristine:
        differences.append({"field": "pristine is an instrumented run", "pristine": True, "instrumented": None})
    if "nk10_ledger" not in instrumented:
        differences.append({"field": "instrumented has no nk10_ledger", "pristine": None, "instrumented": False})
    for key in IDENTICAL:
        if pristine.get(key) != instrumented.get(key):
            differences.append({"field": key, "pristine": pristine.get(key), "instrumented": instrumented.get(key)})
    for key in ("requested", "actual"):
        a, b = pristine.get("backend", {}).get(key), instrumented.get("backend", {}).get(key)
        if a != b:
            differences.append({"field": f"backend.{key}", "pristine": a, "instrumented": b})
    if _native_counts(pristine) != _native_counts(instrumented):
        differences.append({"field": "backend.native_stats counts", "pristine": _native_counts(pristine),
                            "instrumented": _native_counts(instrumented)})
    return {
        "format": VERDICT_FORMAT, "identical": not differences, "differences": differences,
        "compared": list(IDENTICAL) + ["backend.requested", "backend.actual", "backend.native_stats counts"],
        "expected_to_differ": {key: {"pristine": pristine.get(key), "instrumented": instrumented.get(key)}
                               for key in EXPECTED_TO_DIFFER},
        "fingerprint": pristine.get("fingerprint"),
        "backend": pristine.get("backend", {}).get("actual"),
        "ledger_switch": instrumented.get("nk10_ledger", {}).get("ledger_switch"),
        "scope": "session_probe's fingerprint covers types, shapes and numeric simulation arrays at the initial boundary "
                 "and every warmup and sample tick, not every Session, event or checkpoint field.",
    }


def _load_json(path: Path) -> dict:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise VerifyError(f"{path}: {error}") from error
    if not isinstance(value, dict):
        raise VerifyError(f"{path}: expected a JSON object")
    return value


def check_copy(source: Path, copy: Path) -> dict:
    """The copy must still hold what instrument.py wrote, and the source what it read."""
    manifest = _load_json(copy / "ledger-manifest.json")
    if manifest.get("format") != MANIFEST_FORMAT:
        raise VerifyError(f"{copy}: not an NK-10 ledger copy")
    problems = []
    for relative, row in manifest.get("files", {}).items():
        if _sha256(source / relative) != row["before_sha256"]:
            problems.append(f"source {relative} changed since instrumentation")
        if _sha256(copy / relative) != row["after_sha256"]:
            problems.append(f"copy {relative} differs from what instrument.py wrote")
    probe = manifest.get("session_probe", {})
    if _sha256(source / probe.get("source", "research/performance/session_probe.gd")) != probe.get("sha256") \
            or _sha256(copy / "app/__ledger/session_probe.gd") != probe.get("sha256"):
        problems.append("session_probe.gd differs between the source, the copy and the manifest")
    if problems:
        raise VerifyError("; ".join(problems) + "; make a new copy")
    return manifest


def _module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def probe_arguments(args: argparse.Namespace) -> list[str]:
    out = [f"--aircraft={args.aircraft}", f"--case={args.case}", f"--physics-backend={args.physics_backend}",
           f"--warmup-ticks={args.warmup_ticks}", f"--sample-ticks={args.sample_ticks}", f"--observer={args.observer}"]
    if args.battery:
        out.append(f"--battery={args.battery}")
    if args.trim_profile:
        out.append(f"--trim-profile={args.trim_profile}")
    return out


def run(args: argparse.Namespace) -> int:
    source, copy = args.source.resolve(), args.copy.resolve()
    given = str(args.out).replace("\\", "/").lower()
    out = args.out.resolve()
    if out.drive.lower() == "c:" or given.startswith("c:") or given.startswith("/c/"):
        raise VerifyError("--out must not be on C: (owner rule)")
    if out.is_relative_to(source):
        raise VerifyError("--out must not be inside the source tree")
    manifest = check_copy(source, copy)
    out.mkdir(parents=True, exist_ok=False)
    sys.path.insert(0, str(source))
    from tools.testqueue import common as admission  # noqa: E402  (the repository's own admission rule)
    admission.require_exclusive("headless")
    runner = _module("nk10_run_checked", source / "tools/godot/run_checked.py")
    common = [str(args.godot.resolve()), "--headless", "--audio-driver", "Dummy"]
    user = probe_arguments(args)
    ledger = "0" if args.ledger == "off" else "1"
    kernel = ledger if args.kernel_timing == "follow" else ("0" if args.kernel_timing == "off" else "1")
    plan = [
        ("pristine", source / "app", str(source / "research/performance/session_probe.gd"), "session probe:", {}),
        ("instrumented", copy / "app", "res://__ledger/ledger_probe.gd", "ledger probe: complete",
         {"OPENRC_LEDGER": ledger, "OPENRC_LEDGER_KERNEL": kernel}),
    ]
    outputs, checks = {}, {}
    for label, app, script, marker, switches in plan:
        output = out / f"{label}.json"
        previous = {key: os.environ.get(key) for key in SWITCHES}
        for key in SWITCHES:
            os.environ.pop(key, None)
        os.environ.update(switches)
        try:
            report = runner.run_checked([*common[:2], "--path", str(app), *common[2:], "--script", script, "--",
                                         *user, f"--output={output}"], out / "checks", label=label,
                                        timeout=args.timeout, required=[marker])
        finally:
            for key, value in previous.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value
        checks[label] = {key: report.get(key) for key in ("ok", "reason", "process_exit", "log", "report")}
        if not report.get("ok"):
            raise VerifyError(f"{label} run failed ({report.get('reason')}); log {report.get('log')}")
        outputs[label] = _load_json(output)
    verdict = compare(outputs["pristine"], outputs["instrumented"])
    verdict.update({"checked_runs": checks, "copy": str(copy), "source_git": manifest.get("source_git"),
                    "probe_arguments": user, "switches": plan[1][4], "outputs": {k: str(out / f"{k}.json") for k in outputs}})
    (out / "verdict.json").write_text(json.dumps(verdict, indent=2) + "\n", encoding="utf-8", newline="\n")
    return report_verdict(verdict, out / "verdict.json")


def report_verdict(verdict: dict, path: Path | None) -> int:
    where = f" ({path})" if path else ""
    if verdict["identical"]:
        print(f"NK-10 identity PASS: fingerprint {verdict['fingerprint']}{where}")
        return 0
    print(f"NK-10 identity FAIL{where}", file=sys.stderr)
    for item in verdict["differences"]:
        print(f"  {item['field']}: pristine={json.dumps(item['pristine'])} "
              f"instrumented={json.dumps(item['instrumented'])}", file=sys.stderr)
    return 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    comparer = commands.add_parser("compare", help="compare two existing probe outputs")
    comparer.add_argument("--pristine", type=Path, required=True)
    comparer.add_argument("--instrumented", type=Path, required=True)
    comparer.add_argument("--json", type=Path, help="write the verdict here (new file)")
    runner = commands.add_parser("run", help="run the case on the pristine app and the instrumented copy, then compare")
    runner.add_argument("--godot", type=Path, required=True, help="the pinned engine the native receipt names")
    runner.add_argument("--source", type=Path, required=True, help="repository root (imported app/)")
    runner.add_argument("--copy", type=Path, required=True, help="instrument.py --dest directory")
    runner.add_argument("--out", type=Path, required=True, help="new output directory (not on C:)")
    runner.add_argument("--aircraft", required=True)
    runner.add_argument("--case", choices=("trim", "maneuver", "runway", "lake"), default="trim")
    runner.add_argument("--physics-backend", choices=("native", "gdscript_reference"), default="native")
    runner.add_argument("--warmup-ticks", type=int, default=2400)
    runner.add_argument("--sample-ticks", type=int, default=14400)
    runner.add_argument("--observer", choices=("on", "off"), default="on")
    runner.add_argument("--battery", choices=("ideal", "pack"))
    runner.add_argument("--trim-profile", choices=("reference", "production"))
    runner.add_argument("--ledger", choices=("on", "off"), default="on",
                        help="OPENRC_LEDGER for the instrumented run; off keeps the wrappers and skips GDScript timing")
    runner.add_argument("--kernel-timing", choices=("follow", "on", "off"), default="follow",
                        help="OPENRC_LEDGER_KERNEL for the instrumented run; follow = same as --ledger")
    runner.add_argument("--timeout", type=float, default=1800)
    args = parser.parse_args(argv)
    try:
        if args.command == "compare":
            if args.json is not None and args.json.exists():
                raise VerifyError(f"output exists: {args.json}")
            verdict = compare(_load_json(args.pristine), _load_json(args.instrumented))
            if args.json:
                args.json.write_text(json.dumps(verdict, indent=2) + "\n", encoding="utf-8", newline="\n")
            return report_verdict(verdict, args.json)
        return run(args)
    except (VerifyError, OSError, ValueError) as error:
        print(f"NK-10 verify: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
