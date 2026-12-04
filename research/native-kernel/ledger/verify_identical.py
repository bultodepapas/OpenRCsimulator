#!/usr/bin/env python3
"""NK-10 cost ledger: prove that measurement leaves the simulation unchanged.

Runs (or takes the outputs of) one session_probe case twice and requires identical state fingerprints and run
identities. Any difference fails and prints both values.

  compare --pristine P.json --instrumented I.json      pristine app vs the instrumented copy
  compare-timers --untimed U.json --timed T.json       pristine app, kernel method timers off vs on
  run --godot EXE --source ROOT --copy DEST --out NEW_DIR --aircraft ID --case CASE [probe options]
  kernel --godot EXE --source ROOT --out NEW_DIR --aircraft ID --case CASE [probe options]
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
SCOPE = ("session_probe's fingerprint covers types, shapes and numeric simulation arrays at the initial boundary "
         "and every warmup and sample tick, not every Session, event or checkpoint field.")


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


def _differences(a: dict, b: dict, la: str, lb: str) -> list[dict]:
    """Completion, fingerprints and every simulated identity field of two runs of one case."""
    out = []
    def add(field: str, va: Any, vb: Any) -> None:
        out.append({"field": field, la: va, lb: vb})
    for label, report in ((la, a), (lb, b)):
        if report.get("complete") is not True or report.get("failure"):
            add(f"{label}.complete", a.get("failure"), b.get("failure"))
        fingerprint = report.get("fingerprint")
        if not isinstance(fingerprint, str) or not fingerprint:
            add(f"{label}.fingerprint missing or empty", a.get("fingerprint"), b.get("fingerprint"))
    for key in IDENTICAL:
        if a.get(key) != b.get(key):
            add(key, a.get(key), b.get(key))
    for key in ("requested", "actual"):
        va, vb = a.get("backend", {}).get(key), b.get("backend", {}).get(key)
        if va != vb:
            add(f"backend.{key}", va, vb)
    if _native_counts(a) != _native_counts(b):
        add("backend.native_stats counts", _native_counts(a), _native_counts(b))
    return out


def _verdict(a: dict, b: dict, la: str, lb: str, differences: list[dict]) -> dict:
    return {
        "format": VERDICT_FORMAT, "labels": [la, lb], "identical": not differences, "differences": differences,
        "compared": list(IDENTICAL) + ["backend.requested", "backend.actual", "backend.native_stats counts"],
        "expected_to_differ": {key: {la: a.get(key), lb: b.get(key)} for key in EXPECTED_TO_DIFFER},
        "fingerprint": a.get("fingerprint"), "backend": a.get("backend", {}).get("actual"), "scope": SCOPE,
    }


def compare(pristine: dict, instrumented: dict) -> dict:
    differences = _differences(pristine, instrumented, "pristine", "instrumented")
    if "nk10_ledger" in pristine:
        differences.append({"field": "pristine is an instrumented run", "pristine": True, "instrumented": None})
    if "nk10_ledger" not in instrumented:
        differences.append({"field": "instrumented has no nk10_ledger", "pristine": None, "instrumented": False})
    verdict = _verdict(pristine, instrumented, "pristine", "instrumented", differences)
    verdict["ledger_switch"] = instrumented.get("nk10_ledger", {}).get("ledger_switch")
    return verdict


def compare_timers(untimed: dict, timed: dict) -> dict:
    """Two pristine runs, kernel method timers off and on: the timers must not change the simulation."""
    differences = _differences(untimed, timed, "untimed", "timed")
    for label, report, want in (("untimed", untimed, "off"), ("timed", timed, "on")):
        if "nk10_ledger" in report:
            differences.append({"field": f"{label} is an instrumented run", "untimed": None, "timed": None})
        if report.get("kernel_timing", "off") != want:
            differences.append({"field": f"{label}.kernel_timing is not {want}", "untimed": untimed.get("kernel_timing"),
                                "timed": timed.get("kernel_timing")})
    if not isinstance(timed.get("kernel_method_stats"), dict) or not timed["kernel_method_stats"]:
        differences.append({"field": "timed run has no kernel_method_stats", "untimed": None, "timed": None})
    return _verdict(untimed, timed, "untimed", "timed", differences)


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
    if args.experimental_native_macos:
        out.append("--experimental-native-macos=true")
    return out


def _output_dir(source: Path, out_arg: Path) -> Path:
    given = str(out_arg).replace("\\", "/").lower()
    out = out_arg.resolve()
    if out.drive.lower() == "c:" or given.startswith("c:") or given.startswith("/c/"):
        raise VerifyError("--out must not be on C: (owner rule)")
    if out.is_relative_to(source):
        raise VerifyError("--out must not be inside the source tree")
    return out


def _run_plan(source: Path, args: argparse.Namespace, out: Path, plan: list[tuple]) -> tuple[dict, dict]:
    """Each plan row: label, app dir, script, completion marker, environment switches, extra probe arguments."""
    sys.path.insert(0, str(source))
    from tools.testqueue import common as admission  # noqa: E402  (the repository's own admission rule)
    admission.require_exclusive("headless")
    runner = _module("nk10_run_checked", source / "tools/godot/run_checked.py")
    engine = str(args.godot.resolve())
    user = probe_arguments(args)
    outputs, checks = {}, {}
    for label, app, script, marker, switches, extra in plan:
        output = out / f"{label}.json"
        previous = {key: os.environ.get(key) for key in SWITCHES}
        for key in SWITCHES:
            os.environ.pop(key, None)
        os.environ.update(switches)
        try:
            report = runner.run_checked([engine, "--headless", "--path", str(app), "--audio-driver", "Dummy",
                                         "--script", script, "--", *user, *extra, f"--output={output}"],
                                        out / "checks", label=label, timeout=args.timeout, required=[marker])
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
    return outputs, checks


def run(args: argparse.Namespace) -> int:
    source, copy = args.source.resolve(), args.copy.resolve()
    out = _output_dir(source, args.out)
    manifest = check_copy(source, copy)
    out.mkdir(parents=True, exist_ok=False)
    ledger = "0" if args.ledger == "off" else "1"
    kernel = ledger if args.kernel_timing == "follow" else ("0" if args.kernel_timing == "off" else "1")
    switches = {"OPENRC_LEDGER": ledger, "OPENRC_LEDGER_KERNEL": kernel}
    plan = [
        ("pristine", source / "app", str(source / "research/performance/session_probe.gd"), "session probe:", {}, []),
        ("instrumented", copy / "app", "res://__ledger/ledger_probe.gd", "ledger probe: complete", switches, []),
    ]
    outputs, checks = _run_plan(source, args, out, plan)
    verdict = compare(outputs["pristine"], outputs["instrumented"])
    verdict.update({"checked_runs": checks, "copy": str(copy), "source_git": manifest.get("source_git"),
                    "probe_arguments": probe_arguments(args), "switches": switches,
                    "outputs": {k: str(out / f"{k}.json") for k in outputs}})
    (out / "verdict.json").write_text(json.dumps(verdict, indent=2) + "\n", encoding="utf-8", newline="\n")
    return report_verdict(verdict, out / "verdict.json")


def kernel(args: argparse.Namespace) -> int:
    """Pristine app only: the case with the kernel's method timers off and on, in the requested order."""
    source = args.source.resolve()
    out = _output_dir(source, args.out)
    out.mkdir(parents=True, exist_ok=False)
    probe = str(source / "research/performance/session_probe.gd")
    rows = {"untimed": ("untimed", source / "app", probe, "session probe:", {}, ["--kernel-timing=off"]),
            "timed": ("timed", source / "app", probe, "session probe:", {}, ["--kernel-timing=on"])}
    order = ["untimed", "timed"] if args.order == "off-on" else ["timed", "untimed"]
    outputs, checks = _run_plan(source, args, out, [rows[label] for label in order])
    verdict = compare_timers(outputs["untimed"], outputs["timed"])
    verdict.update({"checked_runs": checks, "order": order, "probe_arguments": probe_arguments(args),
                    "outputs": {k: str(out / f"{k}.json") for k in outputs}})
    (out / "verdict.json").write_text(json.dumps(verdict, indent=2) + "\n", encoding="utf-8", newline="\n")
    return report_verdict(verdict, out / "verdict.json")


def report_verdict(verdict: dict, path: Path | None) -> int:
    where = f" ({path})" if path else ""
    la, lb = verdict.get("labels", ["pristine", "instrumented"])
    if verdict["identical"]:
        print(f"NK-10 identity PASS ({la} = {lb}): fingerprint {verdict['fingerprint']}{where}")
        return 0
    print(f"NK-10 identity FAIL ({la} vs {lb}){where}", file=sys.stderr)
    for item in verdict["differences"]:
        print(f"  {item['field']}: {la}={json.dumps(item.get(la))} {lb}={json.dumps(item.get(lb))}", file=sys.stderr)
    return 1


def _case_arguments(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--godot", type=Path, required=True, help="the pinned engine the native receipt names")
    parser.add_argument("--source", type=Path, required=True, help="repository root (imported app/)")
    parser.add_argument("--out", type=Path, required=True, help="new output directory (not on C:)")
    parser.add_argument("--aircraft", required=True)
    parser.add_argument("--case", choices=("trim", "maneuver", "runway", "lake"), default="trim")
    parser.add_argument("--physics-backend", choices=("native", "gdscript_reference"), default="native")
    parser.add_argument("--warmup-ticks", type=int, default=2400)
    parser.add_argument("--sample-ticks", type=int, default=14400)
    parser.add_argument("--observer", choices=("on", "off"), default="on")
    parser.add_argument("--battery", choices=("ideal", "pack"))
    parser.add_argument("--trim-profile", choices=("reference", "production"))
    parser.add_argument("--experimental-native-macos", action="store_true",
                        help="macOS: the probe session's explicit research opt-in (session_baseline.py's option); "
                             "without it a Mac probe session does not install the native stage")
    parser.add_argument("--timeout", type=float, default=1800)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    comparer = commands.add_parser("compare", help="compare a pristine and an instrumented probe output")
    comparer.add_argument("--pristine", type=Path, required=True)
    comparer.add_argument("--instrumented", type=Path, required=True)
    comparer.add_argument("--json", type=Path, help="write the verdict here (new file)")
    timers = commands.add_parser("compare-timers", help="compare pristine outputs with kernel timers off and on")
    timers.add_argument("--untimed", type=Path, required=True)
    timers.add_argument("--timed", type=Path, required=True)
    timers.add_argument("--json", type=Path, help="write the verdict here (new file)")
    runner = commands.add_parser("run", help="run the case on the pristine app and the instrumented copy, then compare")
    _case_arguments(runner)
    runner.add_argument("--copy", type=Path, required=True, help="instrument.py --dest directory")
    runner.add_argument("--ledger", choices=("on", "off"), default="on",
                        help="OPENRC_LEDGER for the instrumented run; off keeps the wrappers and skips GDScript timing")
    runner.add_argument("--kernel-timing", choices=("follow", "on", "off"), default="follow",
                        help="OPENRC_LEDGER_KERNEL for the instrumented run; follow = same as --ledger")
    kernels = commands.add_parser("kernel", help="pristine app only: kernel method timers off and on, then compare")
    _case_arguments(kernels)
    kernels.add_argument("--order", choices=("off-on", "on-off"), default="off-on")
    args = parser.parse_args(argv)
    try:
        if args.command in ("compare", "compare-timers"):
            if args.json is not None and args.json.exists():
                raise VerifyError(f"output exists: {args.json}")
            verdict = compare(_load_json(args.pristine), _load_json(args.instrumented)) if args.command == "compare" \
                else compare_timers(_load_json(args.untimed), _load_json(args.timed))
            if args.json:
                args.json.write_text(json.dumps(verdict, indent=2) + "\n", encoding="utf-8", newline="\n")
            return report_verdict(verdict, args.json)
        return run(args) if args.command == "run" else kernel(args)
    except (VerifyError, OSError, ValueError) as error:
        print(f"NK-10 verify: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
