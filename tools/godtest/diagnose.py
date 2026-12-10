"""Read-only investigation of saved GOD TEST inputs, usable without a running engine."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import analysis
import catalog
from frame_drops import FrameDrops
from runner import read_json

FORMAT = "openrc-godtest-diagnosis-v1"
MAX_CASES = 128
MAX_HOTSPOTS = 12
MAX_FINDINGS = 20
INVALID_INPUT = (OSError, ValueError, KeyError, TypeError, IndexError, AttributeError, OverflowError, RecursionError)
SCOPE = ("Exploratory callback timing. Engine draw, physical presentation and simulation pace are separate. "
         "CPU is process-wide, 100% per logical CPU. GPU sensors cover whole devices. "
         "Host samples have no per-frame clock or renderer binding.")
SOURCES = {name: hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
           for name in ("diagnose.py", "frame_drops.py", "frame_phases.py", "diagnosis_html.py")}


def _short(value):
    return " ".join(str(value).split())[:320]


def _finding(code, summary, source, step, phase_id=None):
    return dict(code=code, summary=_short(summary), source=_short(source),
                next_step=_short(step), phase_id=phase_id)


def _faults(result):
    failure = result["course_evidence"].get("first_failure")
    if failure:
        location = failure["file"] + (f" line {failure['line']}" if failure.get("line") else "")
        detail = failure["message"]
        if failure["verified"]:
            if failure.get("tick") is not None:
                location += f" tick {failure['tick']}"
            detail += f" Expected {failure.get('expected')}. Observed {failure.get('observed')}."
        yield _finding(failure["code"], detail, location, failure["next_step"], failure.get("phase_id"))
    error = result.get("first_engine_error")
    if error:
        yield _finding("engine.error", error.get("message", "Engine error"),
                       f"bridge/engine.log line {error.get('line', '?')}",
                       "Read the first stack and check whether later phase failures are consequences.")
    for phase in result["phases"]:
        if phase.get("status") in ("failed", "unsupported"):
            yield _finding("phase." + phase["status"], phase.get("reason") or phase["status"],
                           "runtime.json", "Inspect this transition in events.jsonl and check the last accepted tick.",
                           phase.get("id"))
            break
    issues = [item for item in result["issues"] if not failure or item != "course evidence: " + failure["message"]]
    if issues:
        yield _finding("evidence.ineligible", issues[0], "execution.json / runtime.json",
                       "Resolve the collection issue before comparing runs. Preserve this attempt.")
    if result["coverage"] != "complete":
        yield _finding("coverage.partial", f"Coverage is {result['coverage']}", "runtime.json",
                       "Match requested phases and cycles against the completed phase IDs.")
    if result["monitoring"]["issues"]:
        yield _finding("monitor.incomplete", result["monitoring"]["issues"][0], "resources.json / gpu.json",
                       "Check sampler capabilities, identity and time coverage. Leave unavailable channels unknown.")


def _follow_up(row, stream):
    contrast = row["contrast"]
    leader = contrast["leader"]
    means = contrast.get("slow_mean_ms", {})
    # Sustained overruns have no fast baseline. Show absolute timings separately.
    absolute = [name for name, ms in means.items() if ms > 0 and ms == max(means.values())]
    probe = leader
    if not probe and len(absolute) == 1 and not contrast["within_budget"] and contrast["over_budget"] >= .8 * row["over_budget"]:
        probe = absolute[0]
    if probe == "render":
        step = ("Use debugctl render and layers. Repeat the same view at a lower render scale with fixed output, "
                "cap and VSync. Verify device work in the Visual Profiler.")
    elif probe in ("physics", "after_physics"):
        step = ("Check tick count versus cost per tick in frame_phases.py. Repeat with script profiling "
                "and inspect the native kernel separately when active.")
    elif probe in ("process", "pre_process", "tail_process"):
        step = ("Repeat in an isolated debug launch with --script-profile. Inspect profile seconds=20 sort=self "
                "and compare with the same route without profiling.")
    elif probe in ("between", "tail_engine"):
        step = ("Check cap, VSync, deferred work and waits. Keep the scene fixed and capture scheduler states "
                "on the target before attributing idle time.")
    else:
        step = ("Open the matching frame-watch incident if recorded. Check the frame split coverage, "
                "then repeat this phase with a matched control.")
    peak = row["worst_burst"]
    bracket = f" Largest mean increase in {leader} (+{row['contrast']['delta_ms'][leader]:g} ms)." if leader else ""
    if not leader and probe:
        bracket = f" No within-budget baseline. Largest timed bracket {probe} ({means[probe]:g} ms mean)."
    return _finding("frames.over_budget",
                    f"{row['excess_ms']:.2f} ms over budget across {row['over_budget']}/{row['frames']} intervals."
                    f" Worst burst at frames {peak['first_frame']}–{peak['last_frame']}.{bracket}",
                    f"{stream} frame {peak['peak_frame']}", step, row["phase_id"])


def _loading(rows):
    for row in rows:
        product = row["product"]
        if product["status"] == "invalid":
            yield _finding("loading.invalid", product["reason"], "events.jsonl",
                           "Inspect the event receipt, cycle order and stage boundaries.", row["phase_id"])
        if row["screen_target_met"] is False:
            step = "Repeat in matching cold and warm conditions. Separate engine startup from the Fly transition."
            if "fly_to_ready_usec" in product:
                spans = [(product["interactive_to_draw_callback_usec"], "binding to draw callback"),
                         (row["seconds"] * 1e6 - product["fly_to_ready_usec"] - product["ready_to_interactive_usec"]
                          - product["interactive_to_draw_callback_usec"], "transition outside Fly to draw callback")]
                if "ready_to_menu_draw_usec" in product:
                    spans.extend([(product["ready_to_menu_draw_usec"], "activity setup through Ready menu draws"),
                                  (product["menu_draw_to_interactive_usec"], "Ready menu resume")])
                else:
                    spans.append((product["ready_to_interactive_usec"], "Ready to pilot binding"))
                if product["status"] == "available":
                    spans.extend([(product["pre_stage_usec"], "product setup"),
                                  (product["fly_to_ready_usec"] - product["total_usec"], "Fly to Ready outside product work")])
                else:
                    spans.append((product["fly_to_ready_usec"], "Fly to Ready"))
                for stage in product.get("stages", []):
                    spans.extend([(stage["work_usec"], f"work in {stage['stage']}"),
                                  (stage["checkpoint_wait_usec"], f"checkpoint wait in {stage['stage']}")])
                elapsed, label = max(spans)
                step = f"Check {label} ({elapsed/1000:g} ms). Compare an equivalent warm visit."
            yield _finding("loading.over_target", f"{row['seconds']:.3f} s exceeded the {row['target_seconds']} s screen.",
                           "runtime.json / events.jsonl", step, row["phase_id"])


def _home_growth(phases):
    """Use only comparable post-load Home checkpoints after the warm-up cycle."""
    loaded, homes = set(), {}
    for phase in phases:
        cycle = phase["cycle"]
        if phase["status"] != "complete":
            return []
        if phase["name"] == "loading":
            loaded.add(cycle)
        elif phase["name"] == "home" and cycle in loaded:
            if cycle in homes:
                return []
            homes[cycle] = phase["engine_counters_at_last_sample"]
    if loaded != set(homes) or loaded != set(range(len(loaded))) or len(loaded) < 4:
        return []
    rows = []
    for key in ("resource_count", "orphan_node_count", "memory_static_bytes", "render_texture_memory_bytes"):
        values = [homes[i].get(key) for i in range(1, len(loaded))]
        if (all(type(x) in (float, int) and 0 <= x <= 2**63 and x == int(x) for x in values)
                and all(a < b for a, b in zip(values, values[1:]))):
            rows.append(dict(counter=key, post_warmup=values, change=values[-1]-values[0]))
    return rows


def _owned(phase):
    start, end = phase.get("start_usec"), phase.get("end_usec")
    samples = phase["pacing"]
    return (type(start) is int and type(end) is int and 0 <= start < end
            and start <= samples.get("first_end_usec", -1) <= samples.get("last_end_usec", -1) <= end)


def _observations(result, rows, growth, excluded):
    watch = result["frame_watch"]
    if watch.get("hangs"):
        yield _finding("watch.freeze", f"{len(watch['hangs'])} watcher freeze observations.",
                       "frame-watch/report.html", "Open the incident lead-up and check heartbeat coverage.")
    yield from _loading(result["loading"])
    by_index = {p["index"]: p for p in result["phases"]}
    for target in result["targets"]:
        if target["phase_index"] in excluded:
            continue
        phase = by_index[target["phase_index"]]
        a, b = phase.get("start_tick"), phase.get("end_tick")
        ratio = None
        if type(a) is int and type(b) is int and 0 <= a <= b < 2**63:
            ratio = round((b - a) * 1e6 / 240 / (phase["end_usec"] - phase["start_usec"]), 6)
        if target["local_simulation_pace_target_met"] is False or (ratio is not None and not .99 <= ratio <= 1.01):
            yield _finding("simulation.pace", f"Sim/wall {ratio}, supported 1 s range "
                           f"{target['worst_local_simulation_wall_ratio']} to {target['fastest_local_simulation_wall_ratio']}.",
                           "runtime.json / frametimes.json",
                           "Inspect supported windows, holds, lag recovery, tick count and per-tick cost.",
                           target["phase_id"])
            break
    for key in growth:
        yield _finding("memory.home_growth", f"{key['counter']} rose each post-warmup Home visit (+{key['change']}).",
                       "frametimes.json", "Repeat the memory route. Compare debugctl objects at matching Home states "
                       "and check for cache saturation before calling a leak.")
    for row in rows:
        cadence = row["cadence"]
        if cadence:
            yield _finding("frames.periodic", f"Large hitches recur about every {cadence['median_gap_ms']/1000:.3f} s "
                           f"({cadence['matching_gaps']}/{cadence['observed_gaps']} gaps).",
                           result["integrity"]["stream_file"], "Change one observer cadence in a separate run. "
                           "Check whether the period moves before blaming the game.", row["phase_id"])
            break
    for row in rows:
        if row["name"] not in ("startup", "loading"):
            yield _follow_up(row, result["integrity"]["stream_file"])


def _hardware(result):
    resource, gpu = result["resources"], result["gpu"]
    keys = ("status", "samples", "cpu_percent_mean", "cpu_percent_peak", "cpu_peak_window_seconds",
            "rss_peak_bytes", "rss_delta_bytes", "threads_peak", "io_counter_deltas",
            "virtual_memory_available_min_bytes", "swap_used_peak_bytes")
    devices = [{"device": _short(name), "samples": value["samples"], "metrics": value["metrics"]}
               for name, value in gpu["summary_by_device"].items()]
    return dict(complete=result["monitoring"]["complete"], required=result["monitoring"]["required"],
                issues=[_short(issue) for issue in result["monitoring"]["issues"][:8]],
                process={k: resource.get(k) for k in keys}, gpu_status=gpu["status"], devices=devices)


def _watch_context(watch, ranked):
    # Both observers timestamp on the engine monotonic clock. Their frame numbers,
    # budgets and trigger policies are independent.
    for row in ranked:
        burst = row["worst_burst"]
        matches = []
        for number, incident in enumerate(watch.get("incidents", []), 1):
            for trigger in incident["triggers"]:
                stamp = trigger.get("end_usec")
                if (type(stamp) is int and burst["start_usec"] < stamp <= burst["end_usec"]
                        and trigger["phase_at_interval_end"] == row["phase_id"]):
                    matches.append(dict(incident_position=number, kind=_short(trigger.get("kind")), end_usec=stamp))
                    break
        row["watch_overlap"] = matches[:10]


def inspect_case(path: Path, fps: int) -> dict:
    drops = FrameDrops(fps)
    result = analysis.report(path, write=False, on_chunk=drops.add_chunk)
    valid = result["data"] == "valid"
    rendered = valid and result["rendered"] is True
    excluded = {p["index"] for p in result["phases"] if p.get("requested") and not _owned(p)} if valid else set()
    ranked = drops.ranked(result, excluded) if rendered else []
    growth = _home_growth(result["phases"]) if valid and not excluded and result["coverage"] == "complete" else []
    findings = list(_faults(result))
    if valid:
        if excluded:
            findings.append(_finding("phase.unbound", f"Excluded phase indices {sorted(excluded)} from attribution.",
                                     "runtime.json / frametimes.json",
                                     "Compare event bounds to frame endpoints. Check focus and arming waits."))
        findings.extend(_observations(result, ranked, growth, excluded))
    hardware = _hardware(result)
    watch = result["frame_watch"]
    _watch_context(watch, ranked[:MAX_HOTSPOTS])
    summary = {k: result[k] for k in ("scenario", "aircraft", "execution", "data", "flight", "coverage",
                                      "performance", "rendered", "requested_headless")}
    summary.update(directory=path.name, issues=[_short(issue) for issue in result["issues"][:12]],
                   needs_attention=(not valid or result["coverage"] != "complete" or bool(excluded)
                                    or any(item["code"] == "loading.invalid" for item in findings)
                                    or (hardware["required"] and not hardware["complete"])),
                   first_course_failure=result["course_evidence"].get("first_failure"),
                   stream_sha256=result["integrity"].get("stream_sha256"),
                   callback_budget=("partial" if excluded else "observed") if rendered else "unavailable",
                   hotspot_count=len(ranked), hotspots=ranked[:MAX_HOTSPOTS],
                   loading=result["loading"], home_growth=growth, hardware=hardware,
                   findings=findings[:MAX_FINDINGS], finding_count=len(findings),
                   watch=dict(status=watch["status"], incidents=len(watch.get("incidents", [])),
                              hangs=len(watch.get("hangs", []))))
    json.dumps(summary, allow_nan=False)
    return summary


def _check_files(path: Path):
    if not path.is_dir() or path.is_symlink():
        raise ValueError("expected a local, regular case directory")
    for name in ("manifest.requested.json", "manifest.resolved.json", "runtime.json", "execution.json",
                 "frametimes.json", "resources.json", "gpu.json", "events.jsonl", "trajectory.csv",
                 "course-evidence.jsonl", "frame-watch", "frame-watch/watch.json"):
        target = path / name
        if target.is_symlink() or (target.exists() and name != "frame-watch" and not target.is_file()):
            raise ValueError(f"linked or non-regular evidence: {name}")


def _read_case(path, fps, manifest=None, entry=None):
    try:
        _check_files(path)
        if manifest is not None:
            raw = entry.get("run_dir")
            if (not isinstance(raw, str) or not Path(raw).is_absolute() or Path(raw) != path
                    or entry.get("scenario") != manifest["id"] or entry.get("aircraft") != manifest["aircraft"]
                    or read_json(path / "manifest.requested.json", 65536) != manifest):
                raise ValueError("suite slot, local path or requested manifest differs from the plan")
        case = inspect_case(path, fps)
        if manifest and (case["scenario"], case["aircraft"]) != (manifest["id"], manifest["aircraft"]):
            raise ValueError("resolved vehicle or scenario differs from the plan")
        return case
    except INVALID_INPUT as error:
        finding = _finding("evidence.unreadable", str(error) or type(error).__name__, path.name,
                           "Inspect this attempt in place. For a reused case, diagnose its original directory directly.")
        return dict(directory=path.name, needs_attention=True, data="unreadable", findings=[finding],
                    callback_budget="unavailable", hotspots=[], loading=[], finding_count=1)


def diagnose(directory: Path, fps: int = 60) -> dict:
    root = directory.resolve(strict=True)
    if not root.is_dir():
        raise ValueError("expected a run or suite directory")
    FrameDrops(fps)  # validate even when the suite stopped before its first case
    index = root / "suite.json"
    issues = []
    if index.is_symlink():
        raise ValueError("linked suite index")
    if index.exists():
        if not index.is_file():
            raise ValueError("expected a regular suite index")
        suite = read_json(index)
        planned, entries = suite.get("planned_cases"), suite.get("cases")
        if (suite.get("format") != "openrc-godtest-suite-v1" or not isinstance(planned, list)
                or not 1 <= len(planned) <= MAX_CASES or not isinstance(entries, list)):
            raise ValueError("diagnosis needs a versioned suite with a bounded planned roster")
        if suite.get("complete") is not True or len(entries) != len(planned):
            issues.append(f"Suite incomplete or inconsistent. {len(entries)} entries for {len(planned)} planned slots.")
        cases = []
        for i, manifest in enumerate(planned):
            if not isinstance(manifest, dict):
                raise ValueError("invalid planned manifest")
            catalog.validate(manifest)
            name = f"{i+1:03d}-{manifest['id']}"
            if Path(name).name != name:
                raise ValueError("invalid case name")
            entry = entries[i] if i < len(entries) and isinstance(entries[i], dict) else {}
            cases.append(_read_case(root / name, fps, manifest, entry))
    else:
        if not (root / "manifest.resolved.json").is_file():
            raise ValueError("no suite.json or manifest.resolved.json in this directory")
        cases = [_read_case(root, fps)]
    return dict(format=FORMAT, scope=SCOPE, input=root.name, fps=fps, budget_ms=1000 / fps, issues=issues,
                reducer_sha256=analysis.REDUCER_SHA256, diagnostic_sources=SOURCES,
                has_findings=bool(issues) or any(c["finding_count"] for c in cases),
                needs_attention=bool(issues) or any(c["needs_attention"] for c in cases), cases=cases)


def command(args):
    from diagnosis_html import render
    if args.out is not None:
        destination = args.out.resolve()
        if destination.is_relative_to(args.directory.resolve()) or args.out.is_symlink() or destination.exists():
            raise ValueError("--out must be a fresh directory outside the input")
    try:
        value = diagnose(args.directory, args.fps)
    except INVALID_INPUT as error:
        raise ValueError("cannot diagnose input: " + _short(error)) from error
    encoded = json.dumps(value, indent=2, allow_nan=False)
    if args.out is not None:
        document = render(value)
        destination.mkdir(parents=True, exist_ok=False)
        (destination / "diagnosis.json").write_text(encoded + "\n", encoding="utf-8")
        (destination / "diagnosis.html").write_text(document, encoding="utf-8")
    if args.json:
        print(encoded)
    else:
        print(f"GOD TEST · {args.fps} FPS callback budget ({value['budget_ms']:.3f} ms) · exploratory")
        for issue in value["issues"]:
            print(issue)
        for case in value["cases"]:
            print(f"{_short(case['directory'])}  data={case['data']}  budget={case['callback_budget']}  "
                  f"findings={case['finding_count']}")
            for item in case["findings"][:4]:
                print(f"  {item['code']}  {_short(item['phase_id'] or '')}  {item['summary']}  [{item['source']}]")
                print(f"    {item['next_step']}")
            if case["hotspots"]:
                top = case["hotspots"][0]
                print(f"  Highest callback excess: {_short(top['phase_id'])}  {top['excess_ms']:.2f} ms")
        if args.out is not None:
            print(destination / "diagnosis.html")
    return int(value["needs_attention"])
