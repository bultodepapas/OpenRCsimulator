#!/usr/bin/env python3
"""Run the actual OpenRC application through a versioned, bounded benchmark."""
from __future__ import annotations
import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import signal
import traceback
import sys
import time
import uuid

import brief
import catalog
import frame_pacing
import tour_compact
from activity_evidence import boat_energy_label
from analysis import compare, report
from runner import ROOT, run, write_json, read_json, check_frozen, file_hash
import runner


def parser():
    result = argparse.ArgumentParser(prog="godtest", description=__doc__, allow_abbrev=False,
                                     epilog="Exit codes: 0 passed; 1 a case failed, is partial or ineligible; "
                                            "2 configuration, tool or infrastructure fault (a suite stops when the display server is lost); 130 cancelled (Ctrl-C, SIGTERM, SIGHUP). "
                                            "Try 'godtest list --brief', 'godtest quick --dry-run' or 'godtest run drone-hover'.")
    sub = result.add_subparsers(dest="command", required=True)
    listing = sub.add_parser("list", help="show scenarios, aircraft and suites", allow_abbrev=False)
    listing.add_argument("--brief", action="store_true", help="one line per scenario with aircraft and flight phases")
    listing.add_argument("--family", choices=catalog.FAMILIES, help="show scenarios and vehicles for one family")
    commands = {
        "run": "fly one named scenario", "quick": "short flights with the Stik, helicopter and FPV drone",
        "campaign": "run your choice of scenarios in order, sharing the verified project snapshot",
        "all": "run the original all-v1 suite", "memory": "repeat flight and Home transitions",
        "soak": "measure a sustained circuit", "fleet": "sample the fixed-wing fleet",
        "vehicles": "fly or drive every vehicle one by one, newest first, or only those you name",
        "graphics-standard": "measure two runway circuits, FPV hover and airship cruise",
        "matrix": "screen selected conditions", "performance-tour": "measure three runway circuits and menus",
    }
    for name, description in commands.items():
        command = sub.add_parser(name, help=description, description=description, allow_abbrev=False)
        if name == "run":
            command.add_argument("scenario", choices=sorted(catalog.SCENARIOS))
            command.add_argument("--paint", help="Stock paint ID for an airplane, Sprint 460 or Manta 720 Electric")
        if name == "vehicles":
            command.add_argument("vehicles", nargs="*", metavar="VEHICLE", help="vehicle ids in the order to run (default: all, newest first)")
            command.add_argument("--vary", action="store_true",
                                 help="give each airplane a different time, weather, sky and camera instead of one calm, clear day")
        if name == "campaign":
            command.add_argument("--shadow-pair", nargs=2, choices=catalog.SHADOW_CHOICES["shadow_technique"],
                                 metavar=("BASELINE", "CANDIDATE"),
                                 help="run both shadow techniques per scenario, e.g. --shadow-pair auto shadowcore")
            command.add_argument("--cadence-pair", type=int, choices=catalog.DYNAMIC_RESOLUTION_TARGETS[1:],
                                 help="Run each case twice on Compatibility/OpenGL, first fixed then adaptive "
                                      "at the given FPS target. Defaults to automatic graphics, low detail, classic sky and a 75%% ceiling.")
            command.add_argument("scenarios", nargs="+", choices=sorted(catalog.SCENARIOS), metavar="SCENARIO")
        if name == "run":
            command.add_argument("--fireworks", choices=catalog.FIREWORK_LOADS,
                                 help="corsair-fireworks load (default both, one launch per kind)")
            command.add_argument("--salvo", action="store_true", default=None,
                                 help="corsair-fireworks: empty the selected racks together")
            command.add_argument("--firework-vfx", choices=catalog.FIREWORK_VFX,
                                 help="corsair-fireworks: select particle quality or test sound alone")
        if name in ("run", "campaign"):
            photos = command.add_mutually_exclusive_group()
            photos.add_argument("--captures", action="store_true", default=None,
                                help="Save stik-club views or firework launch and impact JPEGs (off by default)")
            photos.add_argument("--no-captures", dest="captures", action="store_false",
                                help="Disable JPEGs, including in saved manifests")
        command.add_argument("--manifest", type=Path)
        command.add_argument("--dry-run", action="store_true")
        command.add_argument("--headless", action="store_true", default=None)
        command.add_argument("--vehicle", "--aircraft", dest="aircraft", choices=catalog.VEHICLES)
        command.add_argument("--time", choices=sorted(catalog.TIMES))
        command.add_argument("--weather", choices=sorted(catalog.WEATHER))
        command.add_argument("--sky", choices=sorted(catalog.SKIES))
        command.add_argument("--start", choices=("runway", "airborne", "hand_launch", "track", "lake"))
        command.add_argument("--landscape", choices=("club_field", "green_paradise"))
        command.add_argument("--rc-track", choices=catalog.RC_TRACK_CHOICES,
                             help="RC car circuit at Club Field; the product default is on")
        command.add_argument("--resolution", default=None, help="1920x1080 is primary")
        shadows = command.add_argument_group("shadow overrides", "Omitted options keep the selected graphics policy.")
        for key, values in catalog.SHADOW_CHOICES.items():
            shadows.add_argument("--" + key.replace("_", "-"), choices=values)
        command.add_argument("--scene-detail", choices=("low", "medium", "high", "extreme"))
        command.add_argument("--camera", choices=("pilot", "chase", "flyby", "orbit", "closeup", "fpv"))
        command.add_argument("--rendering-method", choices=("auto", "forward_plus", "mobile", "gl_compatibility"))
        command.add_argument("--rendering-driver", choices=("auto", "vulkan", "metal", "d3d12", "opengl3"))
        command.add_argument("--render-thread", choices=("safe", "separate"), help="Override the engine's render thread for this run")
        command.add_argument("--window-mode", choices=("windowed", "borderless"))
        command.add_argument("--max-fps", type=int, choices=(0, 30, 60, 90, 120, 144, 165, 240))
        command.add_argument("--vsync-mode", choices=("enabled", "disabled"))
        command.add_argument("--render-scale", type=int, choices=catalog.RENDER_SCALES,
                             help="Native bilinear 3D scale in percent, or ceiling for dynamic resolution")
        command.add_argument("--dynamic-resolution-fps", type=int, choices=catalog.DYNAMIC_RESOLUTION_TARGETS,
                             help="opt in to experimental dynamic resolution (0 is Off)")
        command.add_argument("--dynamic-resolution-source", choices=catalog.DYNAMIC_RESOLUTION_SOURCES,
                             help="default completed_gpu needs the patched engine, rendered_frame_interval needs stock Compatibility")
        command.add_argument("--graphics", choices=("fixed", "automatic"),
                             help="fixed: the comparison workload (default except --cadence-pair); automatic: the product's first-run recommendation for this GPU")
        command.add_argument("--phase", choices=sorted(catalog.PHASES))
        command.add_argument("--entry", choices=("continuous", "isolated"))
        command.add_argument("--seed", type=int)
        command.add_argument("--cycles", type=int)
        command.add_argument("--sample-s", type=float, help="sample duration in seconds (car, airship or boat: 2 to 8)")
        command.add_argument("--pause-s", type=float, help="wall seconds for a pause phase (5 to 60)")
        command.add_argument("--minutes", type=float)
        command.add_argument("--timeout-s", type=float)
        command.add_argument("--phase-timeout-s", type=float)
        command.add_argument("--repeats", type=int, default=1)
        command.add_argument("--resources", action="store_true")
        command.add_argument("--fail-fast", action="store_true", default=None, dest="fail_fast",
                             help="stop the scenario at the first engine error line instead of recording it and continuing")
        command.add_argument("--godot", help="native editor/debug executable")
        command.add_argument("--snapshot", type=Path, help="reuse a verified prior snapshot.json instead of copying another project")
        command.add_argument("--fresh-snapshot", action="store_true", help="freeze a new source copy even when the snapshot cache holds a verified one")
        command.add_argument("--out", type=Path, help="fresh run directory; suite creates numbered children")
    command = sub.add_parser("report", help="summarize a retained run or suite; --rebuild rewrites its report files", allow_abbrev=False)
    command.add_argument("directory", type=Path, nargs="?", help="run or suite directory (omit with --latest)")
    command.add_argument("--latest", action="store_true", help="the most recent run or suite under the output root")
    command.add_argument("--brief", action="store_true", help="one-screen text: result, root cause, phases, hitches, memory, engine errors")
    command.add_argument("--json", action="store_true", dest="as_json", help="print the structured summary (summary.json) instead of text")
    command.add_argument("--rebuild", action="store_true", help="rewrite report.json, report.html and summary.json in the retained directory")
    command = sub.add_parser("diagnose", aliases=["fps"], help="show FPS, stutters, loading, pace and memory leads from saved evidence", allow_abbrev=False)
    command.add_argument("directory", type=Path, nargs="?", help="retained run or local suite")
    command.add_argument("--latest", action="store_true", help="analyze the most recent run or suite")
    command.add_argument("--fps", type=int, default=60, help="exploratory callback budget in FPS, 1–1000 (default 60)")
    command.add_argument("--json", action="store_true", help="print the machine-readable investigation")
    command.add_argument("--out", type=Path, help="fresh directory outside the input for HTML and JSON")
    command = sub.add_parser("runs", help="list recent runs and suites under the output root, newest first", allow_abbrev=False)
    command.add_argument("--root", type=Path, help="output root (default: the launcher's output root)")
    command.add_argument("--limit", type=int, default=20)
    command = sub.add_parser("clean", help="prune cached snapshots and, optionally, old runs under the output root", allow_abbrev=False)
    command.add_argument("--root", type=Path, help="output root (default: the launcher's output root)")
    command.add_argument("--keep-snapshots", type=int, default=1, help="complete cache entries to keep, newest first (default 1)")
    command.add_argument("--runs-older-than", type=float, metavar="DAYS", help="also delete runs and suites last modified before DAYS ago")
    command.add_argument("--dry-run", action="store_true", help="list what would be removed without deleting")
    command = sub.add_parser("shadows", help="recheck standalone native shadow pairs offline", allow_abbrev=False)
    command.add_argument("directory", type=Path, help="retained plan.json and runs.json")
    command.add_argument("--stats", type=Path, required=True, help="trusted shadow_pair_stats executable")
    command = sub.add_parser("compare", allow_abbrev=False)
    command.add_argument("--baseline", type=Path, required=True)
    command.add_argument("--candidate", type=Path, required=True)
    command.add_argument("--vary-shadows", action="store_true",
                         help="allow shadow overrides to differ, retaining the other comparison gates")
    command.add_argument("--phase", choices=sorted(catalog.PHASES))
    command.add_argument("--out", type=Path)
    command = sub.add_parser("resume", help="retry failed cases of a retained suite, keeping earlier attempts", allow_abbrev=False)
    command.add_argument("suite", type=Path)
    command.add_argument("--out", type=Path, required=True)
    return result


ORCHESTRATOR_INPUTS = ("godtest.py", "catalog.py", "analysis.py", "tour_report.py", "runner.py", "brief.py",
                       "frame_monitor.py", "hardware.py", "isolation.py", "admission.py",
                       "resource_coverage.py", "pace_windows.py", "render_evidence.py", "gpu_coverage.py",
                       "graphics_evidence.py", "activity_evidence.py", "club_evidence.py", "firework_evidence.py", "frame_pacing.py", "frame_phases.py")
OBSERVER_PATHS = tuple("tools/godtest/" + name for name in ORCHESTRATOR_INPUTS) + (
    "tools/godot/resource_samples.py", "tools/debug/frame_watch.py",
    "tools/debug/frame_capture.py", "tools/debug/debugctl.py", "tools/testqueue/processes.py")


def _observer_sources() -> dict:
    return {name: file_hash(ROOT / name) for name in OBSERVER_PATHS}


def _write_compact(suite_dir: Path, *, only_if_missing: bool = False) -> None:
    """Best effort: a compact-summary problem never changes a tour's verdict or exit code.

    A rebuild never replaces a retained file: its host and source belong to the machine that ran the tour.
    """
    if only_if_missing and (suite_dir / "tour-compact.json").exists():
        return
    try:
        tour_compact.write(suite_dir)
    except Exception as error:  # noqa: BLE001 - any failure here is a note, never a verdict
        print(f"godtest: tour-compact.json not written: {type(error).__name__}: {error}", file=sys.stderr)


def _tour_success(result: dict) -> bool:
    cases = result.get("cases", [])
    return (bool(cases) and result.get("data") == "valid" and result.get("coverage") == "complete" and
            all(_case_success(case) for case in cases) and
            all(case.get("requested_headless") is True or case.get("monitoring", {}).get("complete") is True for case in cases) and
            (all(case.get("requested_headless") is True for case in cases) or result.get("performance") == "screen_only"))


def _case_success(result: dict) -> bool:
    return brief.passed(result)


def list_runs(root: Path, limit: int = 20) -> list[dict]:
    """Retained runs and suites directly under `root`, newest first, with their recorded verdicts."""
    entries = []
    if not root.is_dir():
        return entries
    for child in root.iterdir():
        if not child.is_dir():
            continue
        try:
            modified = child.stat().st_mtime
            if (child / "suite.json").is_file():
                suite = read_json(child / "suite.json", 16 * 1024 * 1024)
                cases = suite.get("cases") if isinstance(suite.get("cases"), list) else []
                entries.append({"path": str(child), "kind": "suite", "modified": modified, "suite": suite.get("suite"),
                                "cases": len(cases), "complete": suite.get("complete"),
                                "scenarios": [case.get("scenario") for case in cases if isinstance(case, dict)][:8]})
            elif (child / "manifest.requested.json").is_file():
                summary = read_json(child / "summary.json", 16 * 1024 * 1024) if (child / "summary.json").is_file() else {}
                if not summary and (child / "report.json").is_file():
                    summary = read_json(child / "report.json", 64 * 1024 * 1024)
                    summary["passed"] = brief.passed(summary)
                manifest = read_json(child / "manifest.requested.json", 65536) if not summary else {}
                cause = summary.get("root_cause") if isinstance(summary.get("root_cause"), dict) else None
                entries.append({"path": str(child), "kind": "run", "modified": modified,
                                "scenario": summary.get("scenario") or manifest.get("id"), "aircraft": summary.get("aircraft") or manifest.get("aircraft"),
                                "passed": summary.get("passed") if summary else None, "execution": summary.get("execution"),
                                "root_cause": cause.get("text") if cause else None, "finished": (child / "execution.json").is_file()})
        except (OSError, ValueError, UnicodeError):
            entries.append({"path": str(child), "kind": "unreadable", "modified": child.stat().st_mtime if child.exists() else 0})
    entries.sort(key=lambda item: item["modified"], reverse=True)
    return entries[:max(1, limit)]


def _print_runs(entries: list[dict]) -> None:
    if not entries:
        print("no retained runs; run a scenario first (godtest run smoke --headless)")
        return
    for item in entries:
        stamp = time.strftime("%Y-%m-%d %H:%M", time.localtime(item["modified"]))
        if item["kind"] == "suite":
            print(f"{stamp}  suite  {item.get('suite')}  cases={item.get('cases')} complete={item.get('complete')}  {item['path']}")
        elif item["kind"] == "run":
            verdict = "PASS" if item.get("passed") else ("unfinished" if not item.get("finished") else "FAIL" if item.get("passed") is False else "unreported")
            cause = f"  cause: {item['root_cause']}" if item.get("root_cause") else ""
            print(f"{stamp}  run    {item.get('scenario')}/{item.get('aircraft')}  {verdict}  {item['path']}{cause}")
        else:
            print(f"{stamp}  ?      {item['path']}")


_HELD_LEASES: list[Path] = []


def _hold_snapshot(snapshot: dict, run_dir: Path) -> None:
    """Lease a shared suite snapshot for the rest of this process so pruning leaves it alone between cases."""
    lease = runner.lease_snapshot(Path(snapshot["root"]).parent, run_dir)
    if lease is not None:
        _HELD_LEASES.append(lease)


def _clean(args) -> int:
    root = (args.root or runner.default_output_root()).resolve()
    verb = "would remove" if args.dry_run else "removed"
    leased = [item for item in runner.list_snapshots(root / "snapshots") if item["leases"]]
    for item in leased:
        print(f"kept snapshot {item['key']}: in use by {item['leases']} running God Test(s)")
    snapshots = runner.prune_snapshots(root / "snapshots", args.keep_snapshots, dry_run=args.dry_run)
    freed = sum(item["bytes"] for item in snapshots)
    for item in snapshots:
        print(f"{verb} snapshot {item['key']} ({item['bytes'] / 1e9:.2f} GB{', partial' if item['partial'] else ''})")
    print(f"{verb} {len(snapshots)} snapshot(s), {freed / 1e9:.2f} GB; kept the newest {max(0, args.keep_snapshots)} under {root / 'snapshots'}")
    if args.runs_older_than is not None:
        runs = runner.prune_runs(root, args.runs_older_than, dry_run=args.dry_run)
        for item in runs:
            print(f"{verb} run {item['path']} (last modified {time.strftime('%Y-%m-%d', time.localtime(item['modified']))})")
        print(f"{verb} {len(runs)} run(s) older than {args.runs_older_than:g} days under {root}")
    return 0


def _pending_case(directory: Path, index: int, manifest: dict, *, state: str = "pending", attempts=None) -> dict:
    result = {"run_dir": str(directory / f"{index + 1:03d}-{manifest['id']}"),
              "scenario": manifest["id"], "aircraft": manifest["aircraft"], "state": state}
    if attempts:
        result["attempts"] = attempts
    return result


def _valid_host_identity(value: object) -> bool:
    if not isinstance(value, dict) or value.get("format") != "openrc-godtest-host-v1":
        return False
    for key in ("host_sha256", "boot_sha256"):
        digest = value.get(key)
        if not isinstance(digest, str) or len(digest) != 64 or any(c not in "0123456789abcdef" for c in digest):
            return False
    return isinstance(value.get("scope"), str) and bool(value["scope"])


def _verified_retry_identity(path: Path, manifest: dict, observers: dict, current_host: dict) -> tuple[dict, str, dict]:
    """Admit only a stopped, source-bound attempt with the same observers and engine."""
    launch_receipt = path / "bridge/launch.json"
    execution_path = path / "execution.json"
    if not execution_path.is_file():
        handle = launch_receipt if launch_receipt.exists() else path
        raise ValueError(f"original attempt ownership/shutdown is unknown; reconcile the original handle before retrying: {handle}")
    execution = read_json(execution_path)
    original_host = execution.get("host_identity")
    if not _valid_host_identity(original_host) or original_host != current_host:
        raise ValueError(f"original host or boot identity is missing or differs; retry on the matching host and boot: {path}")
    launched = execution.get("launch", {})
    if launch_receipt.exists() or launched:
        shutdown = execution.get("shutdown", {})
        if not isinstance(launched, dict) or not isinstance(shutdown, dict) or shutdown.get("stopped") is not True:
            raise ValueError(f"original launched process has no verified shutdown; reconcile its original handle: {launch_receipt}")
        pid = launched.get("pid")
        if type(pid) is not int or shutdown.get("pid") != pid:
            raise ValueError(f"original launch and shutdown identities differ; reconcile its original handle: {launch_receipt}")
        if launch_receipt.exists():
            receipt = read_json(launch_receipt)
            if receipt.get("launcher_pid") != launched.get("launcher_pid") or receipt.get("port") != launched.get("port"):
                raise ValueError(f"original launcher identity differs; reconcile its original handle: {launch_receipt}")
    elif execution.get("state") not in ("failed", "timeout"):
        raise ValueError(f"original process ownership is unknown; reconcile the attempt before retrying: {path}")
    requested = read_json(path / "manifest.requested.json", 65536)
    resolved = read_json(path / "manifest.resolved.json", 65536)
    excluded = {"output_dir", "isolated_user_dir", "isolated_project_name"}
    if requested != manifest or {key: value for key, value in resolved.items() if key not in excluded} != manifest or Path(resolved.get("output_dir", "")).resolve() != path:
        raise ValueError(f"original attempt does not match its planned manifest: {path}")
    snapshot = read_json(path / "snapshot.json")
    for section, digest_name in (("files", "source_digest"), ("imports", "imported_digest")):
        values = snapshot.get(section)
        if not isinstance(values, dict) or not values or snapshot.get(digest_name) != hashlib.sha256(json.dumps(values, sort_keys=True).encode()).hexdigest():
            raise ValueError(f"original frozen {section} identity is unavailable: {path}")
    if check_frozen(snapshot):
        raise ValueError(f"original frozen source or imports changed: {path}")
    if execution.get("resource_sampling") is not True or execution.get("gpu_sampling") is not True:
        raise ValueError(f"original resource monitoring identity is incomplete: {path}")
    if (execution.get("resource_sampler_source_sha256") != observers["tools/godot/resource_samples.py"]
            or execution.get("resource_sampler_source_changed") is not False):
        raise ValueError(f"original CPU sampler source differs, changed or is unknown: {path}")
    orchestrator = execution.get("orchestrator_sources", {})
    if not isinstance(orchestrator, dict):
        raise ValueError(f"original orchestrator identity is invalid: {path}")
    for name in ORCHESTRATOR_INPUTS:
        if orchestrator.get(name) != observers["tools/godtest/" + name]:
            raise ValueError(f"original observer source differs or is unknown ({name}): {path}")
    watch_sources = execution.get("frame_watch", {}).get("source_sha256")
    if watch_sources is not None and (not isinstance(watch_sources, dict) or any(observers.get(key) != value for key, value in watch_sources.items())):
        raise ValueError(f"original frame-watch observer source differs: {path}")
    engines = execution.get("engine_files")
    if not isinstance(engines, dict) or not engines:
        raise ValueError(f"original engine identity is unavailable: {path}")
    for name, digest in engines.items():
        candidate = Path(name)
        if not candidate.is_absolute() or not candidate.is_file() or not isinstance(digest, str) or file_hash(candidate) != digest:
            raise ValueError(f"original engine executable is missing or changed: {name}")
    # The runner records the selected engine first, even when the bridge command
    # is wrapped by xvfb-run or a Windows console binary has a sibling GUI binary.
    engine = next(iter(engines))
    command = execution.get("command", [])
    if launched and (not isinstance(command, list) or not any(os.path.normcase(str(Path(str(arg)).resolve())) == os.path.normcase(str(Path(engine).resolve())) for arg in command)):
        raise ValueError(f"original engine does not match the launched command: {path}")
    return snapshot, engine, engines


def _resume_tour(args, previous: dict) -> int:
    from tour_report import _case_path, _planned, report_tour
    source = args.suite.resolve()
    problems = []
    planned = _planned(previous, problems)
    entries = previous.get("cases")
    if previous.get("format") != "openrc-godtest-suite-v1" or problems or not planned or not isinstance(entries, list) or len(entries) > len(planned):
        raise ValueError("resume requires a valid retained tour plan: " + "; ".join(problems))
    destination = args.out.resolve()
    destination.mkdir(parents=True, exist_ok=False)
    observers = previous.get("observer_sources")
    metadata = {"format": "openrc-godtest-suite-v1", "suite": "performance-tour-v1",
                "planned_cases": planned, "source_suite": str(source), "observer_sources": observers}
    # Retain every prior slot immediately, even if preflight or an early retry
    # fails. Same-slot source_suite provenance lets a later resume recover them.
    outcomes = [copy.deepcopy(entries[i]) if i < len(entries) else _pending_case(destination, i, item)
                for i, item in enumerate(planned)]

    def save(complete=False, error=None):
        value = {**metadata, "complete": complete, "cases": outcomes}
        if error: value["resume_error"] = error
        write_json(destination / "suite.json", value)

    save()
    try:
        if not isinstance(observers, dict) or observers != _observer_sources():
            raise ValueError("original resource/frame observer identity is missing or changed; a matching retained campaign is required")
        current_host = runner.campaign_host_identity()
        if not _valid_host_identity(current_host):
            raise ValueError("current host or boot identity is unavailable; refusing to resume")
        admitted, shared, engine, engines = [], None, None, None
        for index, manifest in enumerate(planned):
            entry = entries[index] if index < len(entries) else None
            if entry is not None and not isinstance(entry, dict):
                raise ValueError(f"invalid retained case slot {index + 1}")
            original = (_case_path(source, previous, index, planned, entry, {source}) if entry else
                        source / f"{index + 1:03d}-{manifest['id']}")
            if not original.exists():
                if entry and entry.get("state") == "starting":
                    raise ValueError(f"original attempt owner is unknown; reconcile the starting slot before retrying: {original}")
                if entry and entry.get("state") not in ("pending", None):
                    raise ValueError(f"retained case directory is missing: {original}")
                admitted.append((entry, None, None))
                continue
            snapshot, candidate_engine, candidate_engines = _verified_retry_identity(original, manifest, observers, current_host)
            if shared is None:
                shared, engine, engines = snapshot, candidate_engine, candidate_engines
            elif (snapshot["source_digest"], snapshot["imported_digest"], candidate_engine, candidate_engines) != (shared["source_digest"], shared["imported_digest"], engine, engines):
                raise ValueError(f"retained attempts do not share the same frozen source and engine: {original}")
            try:
                reduced = report(original, write=False)
            except (OSError, ValueError, TypeError, KeyError, AttributeError):
                reduced = None
            if reduced and (reduced.get("scenario") != manifest["id"] or reduced.get("aircraft") != manifest["aircraft"]):
                raise ValueError(f"retained case report differs from its planned aircraft: {original}")
            admitted.append((entry, original, reduced))
        if shared is None or engine is None:
            raise ValueError("no retained stopped attempt establishes both frozen source and matching engine identity; start a fresh campaign")
        _hold_snapshot(shared, args.out)
        for index, manifest in enumerate(planned):
            entry, original, reduced = admitted[index]
            attempts = list(entry.get("attempts", [])) if entry else []
            # External completed references must already occupy the same slot in
            # the source suite so the report can verify the provenance chain.
            if entry and reduced and _case_success(reduced):
                outcomes[index] = {key: reduced[key] for key in ("run_dir", "scenario", "aircraft", "execution", "data", "coverage", "flight", "performance", "issues")}
                outcomes[index].update(reused=True, attempts=attempts)
                save()
                continue
            if original is not None:
                attempt = {"run_dir": str(original)}
                if reduced:
                    attempt.update({key: reduced.get(key) for key in ("execution", "data", "coverage", "flight", "issues")})
                attempts.append(attempt)
            outcomes[index] = _pending_case(destination, index, manifest, state="starting", attempts=attempts)
            save()
            output = Path(outcomes[index]["run_dir"])
            print(f"Retrying or starting {index + 1}/{len(planned)}: {manifest['id']}", flush=True)
            path, _ = run(manifest, output, godot=engine, resources=True, snapshot=shared)
            current = report(path)
            outcomes[index] = {key: current[key] for key in ("run_dir", "scenario", "aircraft", "execution", "data", "coverage", "flight", "performance", "issues")}
            outcomes[index]["attempts"] = attempts
            save()
        save(complete=True)
        result = report_tour(destination)
        _write_compact(destination)
        print(json.dumps({"suite": str(destination), "data": result["data"], "coverage": result["coverage"], "performance": result["performance"], "issues": result["issues"]}, indent=2))
        return 0 if _tour_success(result) else 1
    except BaseException as error:
        save(error=f"{type(error).__name__}: {error}")
        raise


def resume_suite(args) -> int:
    previous = read_json(args.suite.resolve() / "suite.json")
    if previous.get("suite") == "performance-tour-v1":
        return _resume_tour(args, previous)
    if previous.get("suite") == "campaign":
        verify_campaign_roster(previous)
    if previous.get("format") != "openrc-godtest-suite-v1" or not isinstance(previous.get("cases"), list) or not previous["cases"]:
        raise ValueError("resume requires a retained versioned suite index")
    planned = previous.get("planned_cases")
    if planned is not None and (not isinstance(planned, list) or len(planned) != len(previous["cases"])):
        raise ValueError("suite stopped before all planned cases produced attempts; start the campaign again in a fresh directory")
    destination = args.out.resolve()
    destination.mkdir(parents=True, exist_ok=False)
    outcomes = []
    metadata = {key: previous[key] for key in ("suite", "planned_cases") if key in previous}
    for index, entry in enumerate(previous["cases"]):
        original = Path(entry["run_dir"]).resolve()
        prior = report(original, write=False)
        attempts = list(entry.get("attempts", []))
        if _case_success(prior):
            outcomes.append(dict(entry, reused=True))
            print(f"Keeping valid case: {prior['scenario']}", flush=True)
            continue
        manifest = read_json(original / "manifest.resolved.json", 65536)
        for key in ("output_dir", "isolated_user_dir", "isolated_project_name"):
            manifest.pop(key, None)
        catalog.validate(manifest)
        if manifest["id"] != entry["scenario"]:
            raise ValueError("suite entry differs from its requested scenario")
        execution = read_json(original / "execution.json")
        engine = _prior_engine(execution)
        snapshot = read_json(original / "snapshot.json")
        print(f"Retrying {index+1}/{len(previous['cases'])}: {manifest['id']}", flush=True)
        output = destination / f"{index+1:03d}-{manifest['id']}"
        path, _ = run(manifest, output, godot=engine, resources=bool(execution.get("resource_sampling", (original / "resources.json").exists())), snapshot=snapshot)
        current = report(path)
        attempts.append({key: entry.get(key) for key in ("run_dir", "execution", "data", "coverage", "flight", "issues")})
        outcome = {key: current[key] for key in ("run_dir", "scenario", "aircraft", "execution", "data", "coverage", "flight", "performance", "issues")}
        outcome["attempts"] = attempts
        outcomes.append(outcome)
        # Publish partial progress so an interrupted retry campaign is itself resumable.
        write_json(destination / "suite.json", {"format": "openrc-godtest-suite-v1", **metadata, "complete": False, "source_suite": str(args.suite.resolve()), "cases": outcomes + previous["cases"][index+1:]})
    write_json(destination / "suite.json", {"format": "openrc-godtest-suite-v1", **metadata, "complete": True, "source_suite": str(args.suite.resolve()), "cases": outcomes})
    print(json.dumps({"suite": str(destination), "cases": outcomes}, indent=2))
    return 0 if all(_case_success(report(Path(item["run_dir"]), write=False)) for item in outcomes) else 1


def _prior_engine(execution: dict) -> str:
    """The pinned engine of a retained run: its hashed engine file, never a display wrapper such as xvfb-run."""
    engine_files = execution.get("engine_files")
    candidates = list(engine_files) if isinstance(engine_files, dict) and engine_files else list(execution.get("command", [])[:1])
    for candidate in candidates:
        if isinstance(candidate, str) and Path(candidate).is_file() and not Path(candidate).name.startswith("xvfb-run"):
            return candidate
    raise ValueError("matching prior engine executable is unavailable")


def _cancel_on_signal(signum, _frame) -> None:
    raise KeyboardInterrupt(f"signal {signum}")


def _install_cancellation_handlers() -> None:
    """A tool timeout or closed terminal must still run owned-process cleanup."""
    for name in ("SIGTERM", "SIGHUP", "SIGBREAK"):
        number = getattr(signal, name, None)
        if number is None:
            continue
        try:
            signal.signal(number, _cancel_on_signal)
        except (ValueError, OSError):
            pass  # not the main thread, or unsupported on this platform


def _cadence_pairs(args, overrides: dict) -> list[dict]:
    if args.dynamic_resolution_fps is not None or args.dynamic_resolution_source is not None or args.captures:
        raise ValueError("--cadence-pair sets both dynamic resolution controls and requires captures off")
    if args.rendering_method not in (None, "gl_compatibility") or args.rendering_driver not in (None, "opengl3"):
        raise ValueError("--cadence-pair requires Compatibility/OpenGL")
    settings = dict(graphics="automatic", scene_detail="low", sky="classic", render_scale=75,
                    rendering_method="gl_compatibility", rendering_driver="opengl3",
                    dynamic_resolution_source="rendered_frame_interval")
    settings.update(overrides)
    cases = []
    for name in args.scenarios:
        fixed = catalog.scenario(name, dict(settings, dynamic_resolution_fps=0))
        fixed["require_native"] = fixed["aircraft"] not in (catalog.AIRSHIP, *catalog.FLIGHT_ACTIVITIES)
        if fixed["aircraft"] in catalog.FAMILIES["plane"]:
            fixed.setdefault("rc_track", "off")
        cases.extend((fixed, dict(fixed, dynamic_resolution_fps=args.cadence_pair)))
    return cases


def plan(args) -> list[dict]:
    overrides = {key: getattr(args, key) for key in ("aircraft", "paint", "fireworks", "firework_vfx", "salvo", "time", "weather", "sky", "start", "landscape", "rc_track", "scene_detail", *catalog.SHADOW_CHOICES, "camera", "entry", "seed", "cycles", "sample_s", "pause_s", "timeout_s", "phase_timeout_s", "headless", "rendering_method", "rendering_driver", "render_thread", "window_mode", "max_fps", "vsync_mode", "graphics", "render_scale", "dynamic_resolution_fps", "dynamic_resolution_source", "fail_fast") if getattr(args, key, None) is not None}
    if args.resolution:
        try:
            overrides["resolution"] = [int(n) for n in args.resolution.lower().split("x")]
        except ValueError as error:
            raise ValueError("resolution must look like 1920x1080") from error
    if args.minutes is not None:
        if args.command != "soak": raise ValueError("--minutes belongs to soak")
        overrides.update(sample_s=args.minutes*60, timeout_s=args.minutes*60+300, phase_timeout_s=args.minutes*60+120)
    if args.phase and args.entry == "isolated":
        overrides["phases"] = [args.phase]
        if args.phase not in ("startup", "home", "selection", "loading"):
            overrides["start"] = "airborne"
    if args.command == "performance-tour" and args.phase:
        raise ValueError("performance-tour requires every circuit/menu phase; use run runway-menus --phase for diagnosis")
    if args.manifest:
        if args.command != "run": raise ValueError("--manifest belongs to run")
        item = catalog.load(args.manifest)
        if args.camera and item.get("views") == "club":
            item.pop("views", None)
            item.pop("captures", None)
        item.update(overrides)
        cases = [item]
    elif args.command == "graphics-standard":
        if args.phase:
            raise ValueError("graphics-standard measures every route; use run for a single phase")
        cases = catalog.graphics_standard(overrides)
    elif args.command == "performance-tour":
        cases = catalog.performance_tour(overrides)
    elif args.command == "matrix":
        cases = catalog.matrix(overrides)
    elif args.command == "campaign":
        if len(args.scenarios) > 32:
            raise ValueError("campaign accepts up to 32 scenarios per repeat")
        if args.aircraft:
            raise ValueError("campaign uses each named scenario's vehicle; use run to override one vehicle")
        if args.shadow_pair:
            if args.shadow_technique or args.cadence_pair is not None or args.captures:
                raise ValueError("--shadow-pair owns the technique and cannot combine with cadence pairs or captures")
            if args.shadow_pair[0] == args.shadow_pair[1]:
                raise ValueError("--shadow-pair requires two distinct techniques")
            cases = [catalog.scenario(name, dict(overrides, shadow_technique=technique))
                     for name in args.scenarios for technique in args.shadow_pair]
        elif args.cadence_pair is None:
            cases = [catalog.scenario(name, overrides) for name in args.scenarios]
        else:
            cases = _cadence_pairs(args, overrides)
    elif args.command == "quick":
        if args.aircraft or args.phase:
            raise ValueError("quick runs all three flights; use run <scenario> to select an aircraft or phase")
        cases = [catalog.scenario(name, overrides) for name in catalog.QUICK]
    elif args.command == "vehicles":
        if args.phase:
            raise ValueError("vehicles keeps each complete route; use run <scenario> --vehicle <id> --phase for one phase")
        if unknown := sorted(set(args.vehicles) - set(catalog.VEHICLES)):
            raise ValueError(f"unknown vehicle: {', '.join(unknown)}; choose " + ", ".join(catalog.VEHICLES_NEWEST_FIRST))
        cases = catalog.vehicles(args.vehicles, overrides, vary=args.vary)
    elif args.command == "fleet":
        cases = []
        for aircraft in catalog.AIRCRAFT:
            item = catalog.scenario("jet-circuit", {**overrides, "aircraft": aircraft})
            item["id"] = f"fleet-{aircraft}"
            cases.append(item)
    else:
        names = catalog.ALL_V1 if args.command == "all" else [args.scenario if args.command == "run" else args.command]
        cases = [catalog.scenario(name, overrides) for name in names]
    if args.phase:
        for item in cases:
            if args.entry == "isolated":
                item["phases"] = [args.phase]
                if args.phase not in ("startup", "home", "selection", "loading"): item["start"] = "airborne"
            elif args.phase in item["phases"]:
                prefix = item["phases"][:item["phases"].index(args.phase)+1]
                if args.phase not in ("startup", "home", "shutdown"):
                    prefix.append("home")
                if args.phase != "shutdown":
                    prefix.append("shutdown")
                item["phases"] = prefix
            else:
                raise ValueError(f"phase {args.phase} is not on scenario {item['id']}")
    if getattr(args, "captures", None) is not None:
        automatic = [case for case in cases if case.get("views") == "club" or case["id"] == catalog.FIREWORKS]
        if args.captures and not automatic:
            raise ValueError("--captures requires corsair-fireworks or stik-club with automatic cameras")
        for case in automatic:
            case["captures"] = args.captures
    if not 1 <= args.repeats <= 20: raise ValueError("repeats must be in 1..20")
    expanded = [dict(item) for _ in range(args.repeats) for item in cases]
    for item in cases:
        catalog.validate(item)
        if "paint" in item and item["aircraft"] in catalog.BOATS:
            # Check new runs against this checkout. Saved reports use their frozen evidence.
            paints = read_json(ROOT / "app/data/vehicle_paints.json")["vehicles"][item["aircraft"]]["skins"]
            if item["paint"] not in {skin["id"] for skin in paints}:
                raise ValueError(f"unknown paint for {item['aircraft']}; choose " + ", ".join(skin["id"] for skin in paints))
    return expanded


def _shared_monitoring(cases: list[dict]) -> list[str] | None:
    """The monitoring issue list when every case of a multi-case suite has the same incomplete required monitoring."""
    lists = []
    for case in cases:
        monitoring = case.get("monitoring") or {}
        if not (monitoring.get("required") and not monitoring.get("complete")):
            return None
        lists.append([str(issue) for issue in monitoring.get("issues", [])])
    return lists[0] if len(lists) > 1 and all(item == lists[0] for item in lists) else None


def _suite_verdict(verdicts: list[str], passed: bool, valid: bool) -> str:
    """pass; not_qualified when a valid suite fails only through cases that are not qualified; otherwise fail."""
    if passed:
        return "pass"
    return "not_qualified" if valid and "not_qualified" in verdicts and all(item in ("pass", "not_qualified") for item in verdicts) else "fail"


def _print_stopped(suite: dict) -> None:
    stopped = suite.get("stopped")
    if isinstance(stopped, dict) and stopped:
        print(f"STOPPED  {stopped.get('reason')} after case {stopped.get('after_case')}: no later case was started")


def _print_brief_case(case: dict, monitor: bool = True) -> None:
    backend = case.get("physics_backend") or case.get("identity", {}).get("backend")
    actual = backend.get("backend", "unavailable") if isinstance(backend, dict) else "unavailable"
    print(f"{case.get('aircraft', 'unknown aircraft')} ({case.get('scenario', 'unknown scenario')})"
          f"  flight={case.get('flight', 'unavailable')}  coverage={case.get('coverage', 'unavailable')}"
          f"  data={case.get('data', 'unavailable')}  backend={actual}"
          f"  rendering={case.get('rendering', {}).get('status', 'unavailable')}")
    for line in frame_pacing.lines(case.get("frame_pacing", {})):
        print(line)
    for phase in case.get("phases", []):
        phase_id = phase.get("id") or phase.get("phase_id")
        if phase.get("status") in ("failed", "unsupported"):
            print(f"  {phase_id} {phase['status']}: {phase.get('reason') or 'see phase report'}")
        elif (case.get("data") == "valid" and case.get("coverage") == "complete"
              and case.get("aircraft") in catalog.ROTOR_AIRCRAFT and phase.get("status") == "complete"
              and phase.get("name") == "rotor_hover"):
            pilot = phase["pilot"]
            print(f"  {phase_id}: held {pilot['inside_hover_ticks'] / 240:.2f} sim s,"
                  f" height {pilot['hover_window_min_agl_m']:.2f}-{pilot['hover_window_max_agl_m']:.2f} m AGL,"
                  f" max drift {pilot['hover_window_max_horizontal_m']:.2f} m,"
                  f" max speed {pilot['hover_window_max_speed_mps']:.2f} m/s")
        elif (case.get("data") == "valid" and case.get("coverage") == "complete"
              and phase.get("status") == "complete" and phase.get("name") in catalog.ACTIVITY_PHASES):
            pilot = phase["pilot"]
            if phase["name"] == "boat_oval":
                print(f"  {phase_id}: {pilot['gates']} gates in {pilot['motion_ticks'] / 240:.2f} sim s,"
                      f" peak {pilot['peak_speed_mps']:.2f} m/s, {boat_energy_label(pilot)}")
                continue
            detail = (f"speed after braking {pilot['speed_mps']:.2f} m/s" if phase["name"] == "car_drive"
                      else f"rose {pilot['max_rise_m']:.2f} m" if phase["name"] == "floatplane_taxi"
                      else f"minimum height {pilot['min_agl_m']:.2f} m AGL")
            print(f"  {phase_id}: moved for {pilot['motion_ticks'] / 240:.2f} sim s,"
                  f" advanced {pilot['forward_displacement_m']:.2f} m, {detail}")
    for issue in case.get("issues", []):
        print(f"  {issue}")
    monitoring = case.get("monitoring", {})
    if monitor and monitoring.get("required") and not monitoring.get("complete"):
        print("  Required hardware monitoring incomplete")
        for issue in monitoring.get("issues", []):
            print(f"  {issue}")


def verify_suite_roster(index: dict) -> None:
    """Every planned case of a non-tour suite has exactly one retained child in its planned slot (GDT-18)."""
    planned, cases = index.get("planned_cases"), index.get("cases")
    suite = index.get("suite")
    if (index.get("format") != "openrc-godtest-suite-v1" or not isinstance(suite, str) or suite == "performance-tour-v1"
            or not isinstance(planned, list) or not planned or not isinstance(cases, list)
            or len(planned) != len(cases)):
        raise ValueError(f"{suite or 'suite'} has missing or extra cases; inspect suite.json for collected attempts")
    seen = set()
    for position, (manifest, case) in enumerate(zip(planned, cases), start=1):
        catalog.validate(manifest)
        if not isinstance(case, dict) or not isinstance(case.get("run_dir"), str):
            raise ValueError(f"{suite} case {position} has no retained run directory")
        path = Path(case["run_dir"]).resolve()
        if (path in seen or case.get("scenario") != manifest["id"] or case.get("aircraft") != manifest["aircraft"]
                or path.name != f"{position:03d}-{manifest['id']}"
                or read_json(path / "manifest.requested.json", 65536) != manifest):
            raise ValueError(f"{suite} case {position} differs from its planned vehicle, scenario or configuration")
        seen.add(path)


verify_campaign_roster = verify_suite_roster


def _report_command(directory: Path, show_brief: bool, *, rebuild: bool = False, as_json: bool = False) -> int:
    """Summarize retained evidence. Nothing is rewritten unless --rebuild asks for it."""
    directory = directory.resolve()
    if (directory / "suite.json").is_file():
        suite = read_json(directory / "suite.json")
        if suite.get("suite") == "performance-tour-v1":
            from tour_report import report_tour
            result = report_tour(directory, write=rebuild)
            if rebuild:
                _write_compact(directory, only_if_missing=True)
            passed = _tour_success(result)
            summary = {key: result[key] for key in ("run_dir", "suite", "data", "coverage", "performance", "issues")}
            cases = result["cases"]
            if as_json:
                summary["cases"] = [{key: case.get(key) for key in ("number", "aircraft", "data", "frame_pacing")}
                                    for case in cases]
            valid = result.get("data") == "valid" and result.get("coverage") == "complete" and suite.get("complete") is True
            summary["verdict"] = _suite_verdict([brief.verdict(case) for case in cases], passed, valid)
            if show_brief:
                _print_stopped(suite)
                shared = _shared_monitoring(cases)
                print(f"{suite.get('suite')}  cases={len(cases)}  collection_complete={suite.get('complete')}"
                      f"  verdict={summary['verdict']}")
                if shared is not None:
                    print(f"MONITOR  (all cases) {'; '.join(shared) or 'required hardware monitoring incomplete'}")
                for case in cases:
                    _print_brief_case(case, monitor=shared is None)
                for issue in summary.get("issues", []):
                    print(f"  {issue}")
                print(f"Performance: {summary['performance']}")
        else:
            try:
                verify_suite_roster(suite)
                roster_problem = None
            except (ValueError, OSError, TypeError, KeyError) as error:
                roster_problem = str(error)  # a verdict on the retained suite, never a tool fault
            entries = [entry for entry in suite.get("cases", []) if isinstance(entry, dict) and entry.get("run_dir")]
            cases = [report(Path(entry["run_dir"]), write=rebuild) for entry in entries]
            summaries = [brief.summarize(case, Path(entry["run_dir"])) for case, entry in zip(cases, entries)]
            if rebuild:
                for item, entry in zip(summaries, entries):
                    write_json(Path(entry["run_dir"]) / "summary.json", item)
            passed = bool(cases) and suite.get("complete") is True and roster_problem is None and all(_case_success(case) for case in cases)
            valid = bool(cases) and suite.get("complete") is True and roster_problem is None
            verdict = _suite_verdict([brief.verdict(case) for case in cases], passed, valid)
            summary = {"suite": suite.get("suite"), "complete": suite.get("complete"), "passed": passed, "verdict": verdict, "run_dir": str(directory),
                       "roster_problem": roster_problem, "cases": summaries if as_json else cases}
            if show_brief:
                shared = _shared_monitoring(cases)
                _print_stopped(suite)
                print(f"SUITE    {brief.VERDICT_TEXT[verdict]}  {suite.get('suite')}  cases={len(cases)}  collection_complete={suite.get('complete')}  dir={directory}")
                if roster_problem:
                    print(f"ROSTER   {roster_problem}")
                if shared is not None:
                    print(f"MONITOR  (all cases) {'; '.join(shared) or 'required hardware monitoring incomplete'}")
                for item in summaries:
                    print(brief.render(item, compact=len(summaries) > 3, monitor=shared is None))
    else:
        case = report(directory, write=rebuild)
        passed = _case_success(case)
        summary = brief.summarize(case, directory)
        if rebuild:
            write_json(directory / "summary.json", summary)
        if show_brief:
            print(brief.render(summary))
        elif not as_json:
            summary = {key: case[key] for key in ("run_dir", "execution", "data", "coverage", "flight", "performance", "issues")}
    if as_json or not show_brief:
        print(json.dumps(summary, indent=2))
    return 0 if passed else 1


def shadow_report(directory: Path, stats: Path) -> dict:
    """Re-admit original fixed-tape observations. Never trust cached statistics or launch a viewer."""
    sys.path.insert(0, str(ROOT))
    from tools.shadows import native_pairs

    def source(name, limit):
        path = directory / name
        if path.is_symlink() or not path.is_file() or path.stat().st_size > limit:
            raise ValueError(f"missing or oversized native pair input: {name}")
        return path.read_bytes()

    plan = source("plan.json", 16 << 20)
    runs = source("runs.json", 128 << 20)
    result = native_pairs.analyze(plan, runs, stats.resolve(strict=True))
    result.update(source="standalone_native_pairs", hardware_qualified=False, visual="not_evaluated")
    if result["status"] != "rejected":
        spec = native_pairs.decode(plan)
        result.update(context=spec["context"], arms={arm: spec[arm] for arm in ("A", "B")},
                      presentations_per_arm=len(spec["frames"]))
    return result


def main(argv=None) -> int:
    cli = parser()
    if not (sys.argv[1:] if argv is None else argv):
        cli.print_help()
        return 0
    args = cli.parse_args(argv)
    if args.command not in ("list", "report", "compare", "runs", "clean", "diagnose", "fps", "shadows") and not getattr(args, "dry_run", False):
        _install_cancellation_handlers()
    try:
        if args.command == "shadows":
            result = shadow_report(args.directory, args.stats)
            print(json.dumps(result, indent=2, allow_nan=False))
            return int(result["status"] == "rejected")
        if args.command == "list":
            vehicles = catalog.FAMILIES[args.family] if args.family else catalog.VEHICLES
            scenarios = {name: spec for name, spec in catalog.SCENARIOS.items()
                         if spec.get("aircraft", catalog.STIK) in vehicles}
            notes = {key: label for key, label in catalog.VEHICLE_NOTES.items() if key in vehicles}
            if args.brief:
                for name in scenarios:
                    case = catalog.scenario(name)
                    flight = ", ".join(p for p in case["phases"] if p in catalog.PILOT_PHASES)
                    note = notes.get(case["aircraft"])
                    suffix = f" [{note}]" if note else ""
                    print(f"{name:18} {case['aircraft']:29} {flight or 'startup / transitions'}{suffix}")
                return 0
            if args.family:
                print(json.dumps({"family": args.family, "vehicles": vehicles, "scenarios": scenarios, "vehicle_notes": notes}, indent=2))
                return 0
            print(json.dumps({"suite": "all-v1", "all": catalog.ALL_V1, "quick": catalog.QUICK, "graphics-standard": [case["id"] for case in catalog.graphics_standard()], "performance-tour-v1": list(catalog.TOUR_AIRCRAFT), "scenarios": scenarios, "aircraft": [*catalog.FAMILIES["plane"], *catalog.ROTOR_AIRCRAFT], "families": catalog.FAMILIES, "vehicle_notes": notes, "limitations": ["experimental pilot; only stock Stik has a full landing profile", "source/debug only; native hardware qualification remains separate", "whole-flight comparison requires geometric qualification"]}, indent=2))
            return 0
        if args.command == "runs":
            _print_runs(list_runs((args.root or runner.default_output_root()).resolve(), args.limit))
            return 0
        if args.command == "clean":
            return _clean(args)
        if args.command in ("report", "diagnose", "fps"):
            if args.latest and args.directory is not None:
                raise ValueError("choose a directory or --latest")
            if args.latest:
                latest = list_runs(runner.default_output_root().resolve(), 1)
                if not latest:
                    raise ValueError(f"no retained runs under {runner.default_output_root()}")
                args.directory = Path(latest[0]["path"])
            if args.directory is None:
                raise ValueError(f"{args.command} needs a run or suite directory, or --latest")
            if args.command != "report":
                from diagnose import command
                return command(args)
            return _report_command(args.directory, args.brief, rebuild=args.rebuild, as_json=args.as_json)
        if args.command == "compare":
            result = compare(args.baseline, args.candidate, args.phase, vary_shadows=args.vary_shadows)
            if args.out:
                if args.out.exists(): raise ValueError("comparison output must be fresh")
                write_json(args.out, result)
            print(json.dumps(result, indent=2))
            return 0 if result["eligible"] else 1
        if args.command == "resume":
            sys.path.insert(0, str(ROOT))
            from tools.testqueue.common import enabled, inherited
            if enabled() and not inherited("rendered"):
                raise ValueError("resume is unsupported as a standalone command on an enrolled host; a source-bound resume adapter is not available")
            return resume_suite(args)
        sys.path.insert(0, str(ROOT))
        from tools.testqueue.common import enabled, inherited
        managed = not args.dry_run and enabled() and not inherited("rendered")
        if managed:
            if any(getattr(args, key) is not None for key in ("godot", "out", "snapshot")):
                raise ValueError("GOD TEST output, snapshot and engine belong to the worker; omit --godot, --out and --snapshot on an enrolled host")
            if args.manifest is not None:
                raise ValueError("external GOD TEST manifests must first be bound into a reviewed preset")
        cases = plan(args)
        from tools.godtest.admission import execution_budget
        if args.dry_run:
            try:
                budget = {"status": "fits_queue_limit", "execution_budget_seconds": execution_budget(cases)}
            except ValueError as error:
                budget = {"status": "rejected", "execution_budget_seconds": None, "reason": str(error)}
            preview = {}
            notes = {case["aircraft"]: catalog.VEHICLE_NOTES[case["aircraft"]]
                     for case in cases if case["aircraft"] in catalog.VEHICLE_NOTES}
            if notes:
                preview["vehicle_notes"] = notes
            if any(case["id"] == catalog.FIREWORKS for case in cases):
                preview["fireworks"] = [dict(launches=catalog.firework_sequence(case),
                                             captures=[f"firework-{kind}-{stage}.jpg"
                                                       for kind in dict.fromkeys(catalog.firework_sequence(case))
                                                       for stage in ("launch", "impact") if case["captures"]],
                                             audio="check launch and pop streams with master muted")
                                        for case in cases if case["id"] == catalog.FIREWORKS]
            if any("club_pass" in case["phases"] for case in cases):
                from club_evidence import LEGS, SHOTS
                preview["club_pass"] = dict(profile="experimental-god-stik-club-v1", gates=LEGS,
                                            range_limit_m=220, overhead_agl_m=[30, 60], deadline_sim_s=60,
                                            captures=SHOTS if any(map(catalog.club_captures, cases)) else {},
                                            qualification="experimental, visual review required only for captured images")
            print(json.dumps({**preview, "suite": "performance-tour-v1" if args.command == "performance-tour" else "all-v1" if args.command == "all" else args.command, "cases": cases,
                              "case_timeout_sum_seconds": sum(item["timeout_s"] for item in cases), "managed_admission": budget,
                              "case_count": len(cases), "note": "execution lease planning only, not measured duration or a completion guarantee; queue waiting and pre-adapter preparation are outside the lease; filesystem and reduction work have a heuristic allowance; fleet profiles and hardware gates remain explicit"}, indent=2))
            return 0
        if managed:
            from tools.testqueue.integration import run as admitted_run
            budget_seconds = execution_budget(cases)
            return admitted_run("godtest", list(argv if argv is not None else sys.argv[1:]), ROOT, timeout=budget_seconds)
        suite_dir = None
        if len(cases) > 1 or args.command == "campaign":
            suite_dir = (args.out or runner.default_output_root() / f"suite-{args.command}-{time.strftime('%Y%m%d-%H%M%S')}-{uuid.uuid4().hex[:8]}").resolve()
            suite_dir.mkdir(parents=True, exist_ok=False)
            print(f"GOD TEST suite: {suite_dir}", flush=True)
        tour = args.command == "performance-tour"
        outcomes = [_pending_case(suite_dir, index, item) for index, item in enumerate(cases)] if tour else []
        suite_metadata = {"format": "openrc-godtest-suite-v1", "suite": "performance-tour-v1" if args.command == "performance-tour" else args.command, "planned_cases": cases}
        if tour:
            suite_metadata["observer_sources"] = _observer_sources()
        if suite_dir:
            write_json(suite_dir / "suite.json", {**suite_metadata, "complete": False, "cases": outcomes})
        shared_snapshot = read_json(args.snapshot) if args.snapshot else None
        all_passed = True
        for index, manifest in enumerate(cases):
            shadow = f" [shadows={manifest['shadow_technique']}]" if "shadow_technique" in manifest else ""
            print(f"GOD TEST {index+1}/{len(cases)}: {manifest['id']}{shadow}", flush=True)
            output = (suite_dir / f"{index+1:03d}-{manifest['id']}") if suite_dir else args.out
            if tour:
                outcomes[index]["state"] = "starting"
                write_json(suite_dir / "suite.json", {**suite_metadata, "complete": False, "cases": outcomes})
            try:
                path, execution = run(manifest, output, godot=args.godot, resources=args.resources, snapshot=shared_snapshot,
                                      fresh_snapshot=args.fresh_snapshot)
                if len(cases) > 1 and shared_snapshot is None:
                    shared_snapshot = read_json(path / "snapshot.json")
                    _hold_snapshot(shared_snapshot, suite_dir or path)
                result = report(path)
                summary = brief.summarize(result, path)
                write_json(path / "summary.json", summary)
                all_passed = _case_success(result) and all_passed
            except BaseException as error:
                if tour:
                    outcomes[index]["error"] = f"{type(error).__name__}: {error}"
                    write_json(suite_dir / "suite.json", {**suite_metadata, "complete": False, "cases": outcomes})
                raise
            item = {key: result[key] for key in ("run_dir", "scenario", "aircraft", "execution", "data", "coverage", "flight", "performance", "issues")}
            if tour: outcomes[index] = item
            else: outcomes.append(item)
            print(brief.render(summary), flush=True)
            if suite_dir and execution.get("infrastructure") and index + 1 < len(cases):
                # GOD-14i: a lost display server makes every later case ineligible; stop instead of wasting them.
                write_json(suite_dir / "suite.json", {**suite_metadata, "complete": False, "cases": outcomes,
                                                      "stopped": {"reason": "display_lost", "after_case": index + 1}})
                note = ""
                if tour:
                    try:
                        from tour_report import report_tour
                        report_tour(suite_dir)
                        note = f"; partial tour report: {suite_dir / 'report.html'}"
                    except (OSError, ValueError, TypeError, KeyError) as error:
                        note = f"; partial tour report skipped: {error}"
                print(f"godtest: display server lost during case {index + 1}; no subsequent suite cases started "
                      f"(infrastructure fault, not a benchmark result){note}", file=sys.stderr)
                print(f"next: godtest report --brief {suite_dir}", flush=True)
                return 2
            if suite_dir:
                write_json(suite_dir / "suite.json", {**suite_metadata, "complete": index + 1 == len(cases), "cases": outcomes})
        if suite_dir and args.command == "performance-tour":
            from tour_report import report_tour
            summary = report_tour(suite_dir)
            _write_compact(suite_dir)
            print(json.dumps({"report": str(suite_dir / "report.html"), "data": summary["data"], "coverage": summary["coverage"], "performance": summary["performance"], "issues": summary["issues"]}, indent=2))
            print(f"next: godtest report --brief {suite_dir}", flush=True)
            return 0 if _tour_success(summary) else 1
        print(f"next: godtest report --brief {suite_dir or path}", flush=True)
        return 0 if all_passed else 1
    except KeyboardInterrupt:
        print("godtest: cancelled; owned launch cleanup attempted; no subsequent suite cases started", file=sys.stderr)
        return 130
    except (OSError, ValueError, RuntimeError, KeyError, TypeError) as error:
        print(f"godtest: {error}", file=sys.stderr)
        return 2
    except Exception as error:  # a tool fault is never a failed benchmark
        print(f"godtest: internal error {type(error).__name__}: {error}", file=sys.stderr)
        print("".join(traceback.format_exception(error)[-6:]), file=sys.stderr)
        return 2
    finally:
        while _HELD_LEASES:
            runner.release_lease(_HELD_LEASES.pop())


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")
    sys.stderr.reconfigure(errors="backslashreplace")
    raise SystemExit(main())
