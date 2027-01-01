"""GOD-14c: a one-screen, agent-readable summary of a retained GOD TEST case.

Everything shown already exists in report.json, runtime.json and execution.json;
this module only selects, orders and names it. The root cause is the earliest
decisive failure: infrastructure fault (a lost display server), supervisor fault,
engine crash, driver fault, first failed phase, first engine error, first reducer
issue. The verdict separates a pass, a valid case left unqualified only by
hardware monitoring (GOD-14i) and a failure; `passed` and exit codes are unchanged.
"""
from __future__ import annotations

import json
import catalog
import frame_pacing
from pathlib import Path
from activity_evidence import DRIVE_PROFILE, boat_energy_label

MAX_HITCHES = 5
MAX_ISSUES = 6
MAX_ERRORS = 3
LIMIT = 64 * 1024 * 1024


def _read(path: Path) -> dict:
    try:
        if path.is_file() and path.stat().st_size <= LIMIT:
            value = json.loads(path.read_text(encoding="utf-8"))
            return value if isinstance(value, dict) else {}
    except (OSError, ValueError, UnicodeError):
        pass
    return {}


def _text(value, limit: int = 220) -> str:
    text = str(value).replace("\n", " ").strip()
    return text if len(text) <= limit else text[:limit - 1] + "…"


def _num(value, digits: int = 1, unit: str = "") -> str:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return "-"
    return f"{value:.{digits}f}{unit}"


def _mb(value) -> str:
    return "-" if not isinstance(value, (int, float)) or isinstance(value, bool) else f"{value / 1048576:.0f} MB"


def passed(case: dict) -> bool:
    monitoring = case.get("monitoring", {})
    return (case.get("data") == "valid" and case.get("coverage") == "complete" and
            ((case.get("requested_headless") is True and case.get("rendered") is False and
              case.get("rendering", {}).get("status") == "not_requested") or
             (case.get("requested_headless") is False and case.get("rendered") is True and
              case.get("rendering", {}).get("status") == "complete" and
              (not monitoring.get("required") or monitoring.get("complete") is True))))


def verdict(case: dict) -> str:
    """pass, not_qualified (only required hardware monitoring keeps a valid, complete, rendered case from passing) or fail."""
    if passed(case):
        return "pass"
    monitoring = case.get("monitoring", {})
    if (case.get("data") == "valid" and case.get("coverage") == "complete" and case.get("flight") in ("completed", "not_run") and
            case.get("requested_headless") is False and case.get("rendered") is True and
            case.get("rendering", {}).get("status") == "complete" and
            monitoring.get("required") and monitoring.get("complete") is not True):
        return "not_qualified"
    return "fail"


VERDICT_TEXT = {"pass": "PASS", "not_qualified": "NOT_QUALIFIED", "fail": "FAIL"}


def root_cause(case: dict, execution: dict, runtime: dict) -> dict | None:
    """The earliest decisive failure, with where to look next."""
    if passed(case):
        return None
    infrastructure = execution.get("infrastructure")
    if isinstance(infrastructure, dict) and infrastructure:
        return {"kind": "infrastructure", "text": _text("display server lost: " + str(infrastructure.get("evidence") or infrastructure.get("kind"))),
                "where": "bridge/engine.log, compositor log"}
    state = execution.get("state")
    if state in ("failed", "timeout", "cancelled") and execution.get("failure"):
        return {"kind": "supervisor", "text": _text(execution["failure"]), "where": "execution.json"}
    crash = (execution.get("shutdown") or case.get("shutdown") or {}).get("crash")
    if isinstance(crash, dict) and crash:
        stack = crash.get("script_stack") or crash.get("stack") or []
        detail = f"; first frame {stack[0]}" if isinstance(stack, list) and stack else ""
        return {"kind": "crash", "text": _text(str(crash.get("reason", crash)) + detail), "where": "bridge/engine.log"}
    if runtime.get("execution") in ("failed", "refused") and runtime.get("reason"):
        return {"kind": "driver", "text": _text(runtime["reason"]), "where": "runtime.json failure_snapshot, events.jsonl"}
    for phase in case.get("phases", []):
        if isinstance(phase, dict) and phase.get("status") in ("failed", "unsupported"):
            return {"kind": "phase", "text": _text(f"phase {phase.get('id') or phase.get('phase_id')} {phase['status']}: "
                                                   f"{phase.get('reason') or 'see phase report'}"), "where": "events.jsonl, trajectory.csv"}
    first = (runtime.get("engine_errors") or {}).get("first") or (execution.get("engine_errors_live") or {}).get("first")
    if isinstance(first, dict) and first:
        where = f"{first.get('file') or ''}:{first.get('line') or ''}".strip(":")
        return {"kind": "engine_error", "text": _text(f"engine {first.get('level') or first.get('kind') or 'error'} during "
                                                      f"{first.get('phase') or 'startup'}: {first.get('message')} ({where})"),
                "where": "bridge/engine.log"}
    issues = [issue for issue in case.get("issues", []) if isinstance(issue, str)]
    if issues:
        return {"kind": "issue", "text": _text(issues[0]), "where": "report.json issues"}
    monitoring = case.get("monitoring", {})
    if monitoring.get("required") and not monitoring.get("complete"):
        text = "; ".join(_text(item) for item in monitoring.get("issues", [])[:2]) or "required hardware monitoring incomplete"
        return {"kind": "monitoring", "text": text, "where": "resources.json, gpu.json"}
    if case.get("rendering", {}).get("issues"):
        return {"kind": "rendering", "text": _text(case["rendering"]["issues"][0]), "where": "report.json rendering"}
    return {"kind": "verdict", "text": f"data={case.get('data')} coverage={case.get('coverage')} flight={case.get('flight')}", "where": "report.json"}


def _circuit(runtime: dict) -> dict:
    """The RC circuit the flight really had; absent in runs recorded before the driver reported it."""
    record = (runtime.get("identity") or {}).get("rc_track")
    return {"circuit": "on" if record.get("identity") else "off"} if isinstance(record, dict) else {}


def _phase_rows(case: dict) -> list[dict]:
    rows = []
    for phase in case.get("phases", []):
        if not isinstance(phase, dict):
            continue
        wall, sim = phase.get("wall_seconds"), phase.get("sim_seconds")
        ratio = sim / wall if isinstance(wall, (int, float)) and isinstance(sim, (int, float)) and wall > 0 and sim > 0 else None
        frame, pacing, hitches = phase.get("frame_ms") or {}, phase.get("pacing") or {}, phase.get("hitches") or {}
        rows.append({"id": phase.get("id") or phase.get("phase_id"), "status": phase.get("status"), "reason": phase.get("reason") or "",
                     "wall_s": wall, "sim_wall": ratio, "frames": phase.get("frames"),
                     "p50_ms": frame.get("p50"), "p95_ms": frame.get("p95") or phase.get("p95_ms"), "p99_ms": frame.get("p99") or phase.get("p99_ms"),
                     "max_ms": frame.get("max") or phase.get("worst_ms"), "fps": pacing.get("fps_mean") or phase.get("fps_mean"),
                     "fps_1pct_low": pacing.get("fps_1pct_low") or phase.get("fps_1pct_low"),
                     "over_33ms": (hitches.get("33.333") or {}).get("frames")})
    return rows


def _hitches(case: dict) -> list[dict]:
    phases = [phase for phase in case.get("phases", []) if isinstance(phase, dict)]
    origin = phases[0].get("start_usec") if phases else None
    out = []
    for item in (case.get("integrity") or {}).get("slowest_frames") or []:
        if not isinstance(item, dict):
            continue
        index = item.get("phase_index")
        name = phases[index].get("name") if isinstance(index, int) and 0 <= index < len(phases) else None
        at = (item["end_usec"] - origin) / 1e6 if isinstance(item.get("end_usec"), (int, float)) and isinstance(origin, (int, float)) else None
        out.append({"wall_ms": item.get("wall_ms"), "at_s": at, "phase": name, "frame": item.get("frame")})
    return out[:MAX_HITCHES]


def _memory(case: dict) -> dict:
    samples = []
    for phase in case.get("phases", []):
        counters = phase.get("engine_counters_at_last_sample") if isinstance(phase, dict) else None
        if isinstance(counters, dict) and isinstance(counters.get("memory_static_bytes"), (int, float)):
            samples.append((phase.get("name"), counters))
    result = {"static_start_bytes": None, "static_end_bytes": None, "static_delta_bytes": None, "home_visits_bytes": [],
              "resources_end": None, "orphans_end": None, "rss_peak_bytes": (case.get("resources") or {}).get("rss_peak_bytes")}
    if samples:
        result["static_start_bytes"] = samples[0][1]["memory_static_bytes"]
        result["static_end_bytes"] = samples[-1][1]["memory_static_bytes"]
        result["static_delta_bytes"] = result["static_end_bytes"] - result["static_start_bytes"]
        result["resources_end"] = samples[-1][1].get("resource_count")
        result["orphans_end"] = samples[-1][1].get("orphan_node_count")
        result["home_visits_bytes"] = [counters["memory_static_bytes"] for name, counters in samples if name == "home"]
    return result


def summarize(case: dict, run_dir: Path | None = None) -> dict:
    """A structured one-screen summary; `render` turns it into text."""
    directory = Path(run_dir) if run_dir else Path(str(case.get("run_dir", "")))
    execution = _read(directory / "execution.json") if directory.name else {}
    runtime = _read(directory / "runtime.json") if directory.name else {}
    backend = case.get("physics_backend") or (runtime.get("identity") or {}).get("backend") or {}
    diagnostics = (runtime.get("identity") or {}).get("diagnostics") or {}
    engine_errors = runtime.get("engine_errors") or {}
    live = execution.get("engine_errors_live") or {}
    log_counts = (execution.get("log") or {}).get("counts") or {}
    errors = [record for record in engine_errors.get("records", []) if isinstance(record, dict)][:MAX_ERRORS]
    if not errors:
        errors = [record for record in live.get("records", []) if isinstance(record, dict)][:MAX_ERRORS]
    cause = root_cause(case, execution, runtime)
    issues = []
    for issue in case.get("issues", []):
        if isinstance(issue, str) and issue not in issues and not (cause and issue == cause.get("text")):
            issues.append(issue)
    return {
        "format": "openrc-godtest-summary-v1",
        **({"shadows": case["shadows"]} if "shadows" in case else {}),
        **({"fireworks": case["fireworks"]} if "fireworks" in case else {}),
        **({"club": case["club"]} if "club" in case else {}),
        "passed": passed(case), "verdict": verdict(case),
        "scenario": case.get("scenario"), "aircraft": case.get("aircraft"),
        "execution": case.get("execution"), "data": case.get("data"), "coverage": case.get("coverage"),
        "flight": case.get("flight"), "performance": case.get("performance"),
        "run_dir": str(directory) if directory.name else None,
        "html": str(directory / "report.html") if directory.name and (directory / "report.html").is_file() else None,
        "root_cause": cause,
        "setup": {"backend": backend.get("backend", "unavailable"), **_circuit(runtime), "headless": case.get("requested_headless"),
                  "rendering_status": (case.get("rendering") or {}).get("status"),
                  "rendering_method": diagnostics.get("rendering_method"), "rendering_driver": diagnostics.get("rendering_driver"),
                  "adapter": diagnostics.get("adapter_name"), "resolution": (runtime.get("identity") or {}).get("actual_resolution"),
                  "wall_s": (case.get("metrics") or {}).get("wall_seconds"), "frames": (case.get("metrics") or {}).get("frames"),
                  "launch_to_bridge_s": execution.get("launch_to_bridge_s")},
        "phases": _phase_rows(case),
        **({"frame_pacing": frame_pacing.compact(case["frame_pacing"])} if "frame_pacing" in case else {}),
        "flight_lines": flight_lines(case),
        "hitches": _hitches(case),
        "loading": [{"phase_id": item.get("phase_id"), "seconds": item.get("seconds"), "target_seconds": item.get("target_seconds"), "scope": item.get("scope")}
                    for item in case.get("loading", []) if isinstance(item, dict)],
        "memory": _memory(case),
        "engine": {"errors": log_counts.get("error", engine_errors.get("by_level", {}).get("error")),
                   "warnings": log_counts.get("warning", engine_errors.get("by_level", {}).get("warning")),
                   "first_error": engine_errors.get("first") or live.get("first"), "records": errors,
                   "crash": (execution.get("shutdown") or case.get("shutdown") or {}).get("crash")},
        "failure_snapshot": runtime.get("failure_snapshot") or None,
        "performance_issues": [item for item in case.get("performance_issues", []) if isinstance(item, str)],
        "issues": issues,
        "monitoring": {"required": (case.get("monitoring") or {}).get("required"), "complete": (case.get("monitoring") or {}).get("complete")},
    }


def flight_lines(case: dict) -> list[str]:
    """Family-specific numbers from completed pilot phases of a valid, complete case."""
    if case.get("data") != "valid" or case.get("coverage") != "complete":
        return []
    lines = []
    if fx := case.get("fireworks"):
        visual = "review firework-*.jpg" if fx["images"] else "no captures"
        lines.append(f"Fireworks: {fx['loadout']} ({fx['vfx']}), {fx['launches']} launches, {fx['impacts']} impacts "
                     f"({', '.join(fx['surfaces'])}), cleared by tick {fx['cleared_tick']}, "
                     f"{fx['confetti_per_impact']} pieces each, audio streams observed (muted), {visual}")
    for phase in case.get("phases", []):
        if not isinstance(phase, dict) or phase.get("status") != "complete" or not isinstance(phase.get("pilot"), dict):
            continue
        pilot, name, phase_id = phase["pilot"], phase.get("name"), phase.get("id") or phase.get("phase_id")
        try:
            if name == "rotor_hover":
                lines.append(f"{phase_id}: held {pilot['inside_hover_ticks'] / 240:.2f} sim s, height {pilot['hover_window_min_agl_m']:.2f}-{pilot['hover_window_max_agl_m']:.2f} m AGL, "
                             f"max drift {pilot['hover_window_max_horizontal_m']:.2f} m, max speed {pilot['hover_window_max_speed_mps']:.2f} m/s")
            elif name == "car_drive" and "maneuver" in pilot:
                route = pilot["maneuver"]
                lines.append(f"{phase_id}: {route['id']}, airborne {(route['landing_tick']-route['launch_tick'])/240:.2f} s, "
                             f"full throttle {route['full_ticks']/240:.2f} s, peak {pilot['peak_speed_mps']:.2f} m/s, "
                             f"stopped at {pilot['speed_mps']:.2f} m/s, damage={phase['damage_stage_end']}")
            elif name == "car_drive":
                brake = f"speed after braking {pilot['speed_mps']:.2f} m/s"
                if pilot.get("profile") == DRIVE_PROFILE:
                    brake = (f"braked from {pilot['brake_entry_mps']:.2f} m/s over {pilot['braking_distance_m']:.3f} m, "
                             f"final {pilot['speed_mps']:.3f} m/s, held {(pilot['stopped_ticks'] - 1) / 240:.2f} s")
                lines.append(f"{phase_id}: moved for {pilot['motion_ticks'] / 240:.2f} sim s, advanced {pilot['forward_displacement_m']:.2f} m, {brake}")
            elif name == "boat_oval":
                lines.append(f"{phase_id}: {pilot['gates']} gates, peak {pilot['peak_speed_mps']:.2f} m/s, "
                             f"{boat_energy_label(pilot)}")
            elif name == "airship_cruise" and "maneuver" in pilot:
                lines.append(f"{phase_id}: blimp turn and return in {pilot['motion_ticks']/240:.2f} s, "
                             f"peak {pilot['peak_speed_mps']:.2f} m/s, minimum height {pilot['min_agl_m']:.2f} m AGL")
            elif name == "floatplane_taxi":
                lines.append(f"{phase_id}: taxied for {pilot['motion_ticks'] / 240:.2f} sim s, advanced {pilot['forward_displacement_m']:.2f} m, "
                             f"peak {pilot['peak_speed_mps']:.2f} m/s, rose {pilot['max_rise_m']:.2f} m")
            elif name in ("airship_cruise", "glider_glide"):
                lines.append(f"{phase_id}: moved for {pilot['motion_ticks'] / 240:.2f} sim s, advanced {pilot['forward_displacement_m']:.2f} m, minimum height {pilot['min_agl_m']:.2f} m AGL")
            elif name == "club_pass":
                club = pilot["club"]
                gate = club["gates"][4]
                views = "no shot sequence"
                if "club_views" in phase:
                    views = ("review club-*.jpg" if phase["club_views"].get("captures", True)
                             else "automatic cameras, captures off")
                lines.append(f"{phase_id}: max range {club['max_range_m']:.1f} m, pavilion at {gate['tick']/240:.1f} s, "
                             f"{gate['agl_m']:.1f} m AGL, offset {gate['north_m']:+.1f} m N, {views}")
            elif name in catalog.WORKOUT_PHASES:
                work = pilot["workout"]
                if name == "stunts":
                    incomplete = [item["id"] for item in work["stunts"] if not item["completed"]]
                    slowest = max(work["stunts"], key=lambda item: item["recovery_s"])
                    lines.append(f"{phase_id}: {len(work['stunts']) - len(incomplete)} of {len(work['stunts'])} stunts completed"
                                 + (f" (not {', '.join(incomplete)})" if incomplete else "")
                                 + f", slowest recovery {slowest['recovery_s']:.1f} s after {slowest['id']}, lowest {work['min_agl_m']:.0f} m AGL")
                else:
                    lines.append(f"{phase_id}: peak {work['peak_speed_mps']:.1f} m/s, highest {work['peak_agl_m']:.0f} m AGL "
                                 f"in {work['elapsed_sim_s']:.1f} sim s" + ("" if work["reached"] else ", target NOT reached"))
            elif name == "runway_circuit" and isinstance(pilot.get("laps"), (int, float)):
                lines.append(f"{phase_id}: laps {pilot['laps']}")
        except (KeyError, TypeError, ValueError):
            continue
    return lines


def render(summary: dict, *, compact: bool = False, monitor: bool = True) -> str:
    """`monitor=False` omits monitoring lines a suite brief prints once for all cases."""
    label = VERDICT_TEXT.get(summary.get("verdict"), "PASS" if summary["passed"] else "FAIL")
    lines = [f"RESULT   {label}  {summary.get('scenario')} / {summary.get('aircraft')}  execution={summary.get('execution')} "
             f"data={summary.get('data')} coverage={summary.get('coverage')} flight={summary.get('flight')} "
             f"performance={summary.get('performance')} rendering={summary['setup'].get('rendering_status') or 'unavailable'}"]
    if note := catalog.VEHICLE_NOTES.get(summary.get("aircraft")):
        lines.append(f"MODEL    {note}. This scenario checks operation only.")
    cause = summary.get("root_cause")
    if cause and cause["kind"] == "monitoring" and not monitor:
        lines.append("CAUSE    [monitoring] shared by all cases; see MONITOR (all cases) above")
    elif cause:
        lines.append(f"CAUSE    [{cause['kind']}] {cause['text']}  → {cause['where']}")
    pacing = summary.get("frame_pacing", {})
    lines.extend(frame_pacing.lines(pacing))
    samples = summary.get("shadows", {}).get("samples", [])
    if samples:
        lines.append("SHADOWS  " + ", ".join(dict.fromkeys(
            f"{s['technique']} / {s['quality']}" + (f" (fitter {s['fitter']})" if s['fitter'] else "") for s in samples)))
    if compact:
        return "\n".join(lines)
    if summary.get("run_dir"):
        lines.append(f"DIR      {summary['run_dir']}" + (f"  html={summary['html']}" if summary.get("html") else ""))
    setup = summary["setup"]
    render_text = "headless" if setup.get("headless") else (f"{setup.get('rendering_method') or '?'}/{setup.get('rendering_driver') or '?'}"
                                                             + (f" {setup['adapter']}" if setup.get("adapter") else ""))
    resolution = setup.get("resolution")
    lines.append(f"SETUP    backend={setup.get('backend')}" + (f"  circuit={setup['circuit']}" if setup.get("circuit") else "") + f"  render={render_text}"
                 + (f"  actual={resolution[0]}x{resolution[1]}" if isinstance(resolution, list) and len(resolution) == 2 else "")
                 + f"  wall={_num(setup.get('wall_s'), 1, ' s')}  frames={setup.get('frames') if setup.get('frames') is not None else '-'}"
                 + (f"  bridge_ready={_num(setup.get('launch_to_bridge_s'), 1, ' s')}" if setup.get("launch_to_bridge_s") is not None else ""))
    if summary["phases"]:
        lines.append(f"PHASES   {'id':<22} {'status':<11} {'wall_s':>7} {'sim/wall':>8} {'p50':>6} {'p95':>6} {'p99':>6} {'max':>8} {'fps':>6} {'1%low':>6} {'>33ms':>5}")
        for row in summary["phases"]:
            lines.append(f"         {_text(row['id'], 22):<22} {_text(row['status'], 11):<11} {_num(row['wall_s']):>7} {_num(row['sim_wall'], 3):>8} "
                         f"{_num(row['p50_ms']):>6} {_num(row['p95_ms']):>6} {_num(row['p99_ms']):>6} {_num(row['max_ms']):>8} "
                         f"{_num(row['fps'], 0):>6} {_num(row['fps_1pct_low'], 0):>6} {row['over_33ms'] if row['over_33ms'] is not None else '-':>5}"
                         + (f"  {_text(row['reason'], 90)}" if row["status"] in ("failed", "unsupported") and row["reason"] else ""))
    for text in summary.get("flight_lines", []):
        lines.append(f"FLIGHT   {text}")
    for event in pacing.get("peaks", []):
        lines.append(f"EPISODE  {_text(event['phase'], 60)}  {frame_pacing.peak_text(event)}")
    for event in pacing.get("other_peaks", []):
        lines.append(f"OTHER    {_text(event['phase'], 60)}  {frame_pacing.peak_text(event)}")
    if summary["hitches"] and "frame_pacing" not in summary:
        lines.append("HITCHES  " + "; ".join(f"{_num(h['wall_ms'], 0)} ms @ {_num(h['at_s'])} s in {h['phase'] or '?'} (frame {h['frame']})" for h in summary["hitches"]))
    if summary["loading"]:
        lines.append("LOADING  " + "; ".join(f"{item['phase_id']} {_num(item['seconds'])} s (target {item['target_seconds']} s)" for item in summary["loading"]))
    memory = summary["memory"]
    if memory.get("static_start_bytes") is not None:
        delta = memory["static_delta_bytes"]
        text = f"MEMORY   static {_mb(memory['static_start_bytes'])} → {_mb(memory['static_end_bytes'])} ({'+' if delta >= 0 else ''}{delta / 1048576:.0f} MB)"
        if memory.get("resources_end") is not None:
            text += f"  resources={int(memory['resources_end'])}  orphans={int(memory['orphans_end'] or 0)}"
        if memory.get("rss_peak_bytes"):
            text += f"  rss_peak={_mb(memory['rss_peak_bytes'])}"
        if len(memory.get("home_visits_bytes", [])) >= 2:
            text += "  home visits: " + ", ".join(_mb(value).replace(" MB", "") for value in memory["home_visits_bytes"]) + " MB"
        lines.append(text)
    engine = summary["engine"]
    engine_text = f"ENGINE   errors={engine.get('errors') if engine.get('errors') is not None else '-'} warnings={engine.get('warnings') if engine.get('warnings') is not None else '-'}"
    if engine.get("crash"):
        engine_text += f"  crash={_text(engine['crash'].get('reason', engine['crash']) if isinstance(engine['crash'], dict) else engine['crash'], 120)}"
    lines.append(engine_text)
    for record in engine["records"]:
        where = f"{record.get('file') or ''}:{record.get('line') or ''}".strip(":")
        lines.append(f"         {record.get('level') or record.get('kind')} in {record.get('phase') or 'startup'}: {_text(record.get('message'), 140)}" + (f" ({where})" if where else ""))
    snapshot = summary.get("failure_snapshot")
    if snapshot:
        state = snapshot.get("state") or []
        position = f" ned=({state[0]:.1f},{state[1]:.1f},{state[2]:.1f}) m" if len(state) >= 3 else ""
        lines.append(f"AT FAIL  {snapshot.get('phase') or '?'} tick={snapshot.get('tick', '-')} sim={_num(snapshot.get('sim_s'), 2, ' s')}{position}"
                     f" paused={snapshot.get('paused', '-')} holds={snapshot.get('holds', [])} screen={snapshot.get('top_screen') or '-'}")
    if summary["issues"]:
        shown = summary["issues"][:MAX_ISSUES]
        lines.append("ISSUES   " + "; ".join(_text(issue, 120) for issue in shown) + (f" (+{len(summary['issues']) - len(shown)} more)" if len(summary["issues"]) > len(shown) else ""))
    if monitor and summary["monitoring"].get("required") and not summary["monitoring"].get("complete"):
        lines.append("MONITOR  required hardware monitoring incomplete (see monitoring.issues in report.json)")
    if summary.get("performance_issues"):
        lines.append("PERF     not qualified: " + "; ".join(_text(issue, 120) for issue in summary["performance_issues"][:MAX_ISSUES]))
    return "\n".join(lines)
