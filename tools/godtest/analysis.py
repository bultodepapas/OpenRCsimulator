"""Validate event-bounded artifacts and compare only eligible workload segments."""
from __future__ import annotations

import copy
import hashlib
import html
import json
import math
from pathlib import Path
import statistics
from collections import defaultdict
import heapq
import catalog
import frame_pacing
import firework_evidence

from runner import check_receipt_digests, read_json, write_json
from resource_coverage import (validate_resource_timing, validate_resource_required_fields,
                               validate_resource_owner_clock)
from pace_windows import PaceWindowAccumulator
from render_evidence import RenderAccumulator, validate_rendering
from gpu_coverage import validate_gpu_timing
from graphics_evidence import validate_graphics, validate_shadows
from activity_evidence import DRIVE_PROFILE, activity_problems, boat_energy_label
from club_evidence import SHOTS, club_problem

WORKOUT_STUNTS = ("roll_right", "roll_left", "loop", "inverted", "snap", "spin", "dive")

REDUCER_SOURCES = {name: hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
                   for name in ("analysis.py", "catalog.py", "runner.py", "resource_coverage.py",
                                "gpu_coverage.py", "pace_windows.py", "render_evidence.py", "graphics_evidence.py",
                                "activity_evidence.py", "club_evidence.py", "firework_evidence.py", "frame_pacing.py", "frame_phases.py")}
REDUCER_SHA256 = hashlib.sha256(json.dumps(REDUCER_SOURCES, sort_keys=True).encode()).hexdigest()


def _cadence_window(window) -> bool:
    if not isinstance(window, dict):
        return False
    if any(type(window.get(key)) is not int or window[key] < 0
           for key in ("accepted", "accepted_usec", "discarded", "discarded_usec", "elapsed_usec", "p75_usec")):
        return False
    elapsed = window["elapsed_usec"]
    count = window["accepted"] + window["discarded"]
    version = window.get("version", 1)
    if type(version) is not int or version not in (1, 2):
        return False
    seconds = 2
    if version == 2:
        scale = window.get("scale")
        previous = window.get("trial_from", scale)
        if not all(type(x) in (int, float) and math.isfinite(x) for x in (scale, previous)):
            return False
        if previous >= scale:
            seconds = 1
    return (window["accepted"] >= 30 * seconds and window["accepted_usec"] >= seconds * 1_000_000 and window["p75_usec"] >= 1000
            and elapsed == window["accepted_usec"] + window["discarded_usec"]
            and window["discarded_usec"] <= 0.05 * elapsed
            and type(window.get("draw_fps")) in (int, float)
            and math.isclose(window["draw_fps"], count * 1_000_000 / elapsed, rel_tol=1e-5)
            and type(window.get("mean_usec")) in (int, float)
            and math.isclose(window["mean_usec"], elapsed / count, rel_tol=1e-5)
            and type(window.get("excess_ratio")) in (int, float) and 0 <= window["excess_ratio"] <= 1)


def _cadence_decision(reason, sampled, configured, levels, large_drop=False) -> bool:
    """A request carries the previous window and the newly configured viewport."""
    def rung(value):
        if type(value) in (int, float):
            return next((i for i, level in enumerate(levels) if math.isclose(value, level, abs_tol=1e-6)), None)
        return None

    before, after = rung(sampled), rung(configured)
    if before is None or after is None:
        return False
    if reason == "scale_floor":
        return before == after == 0
    if reason in ("holding", "trial_kept"):
        return before == after
    if large_drop:
        if reason == "testing_lower_scale" and levels[before] == 1.0:
            return levels[after] in (0.85, 0.92)
        if reason in ("workload_relief", "no_measured_gain") and levels[after] == 1.0:
            return levels[before] in (0.85, 0.92)
    if reason in ("testing_lower_scale", "recovery_no_headroom"):
        return after == before - 1
    return reason in ("testing_higher_scale", "workload_relief", "no_measured_gain") and after == before + 1


def _cadence_problem(phase: dict, manifest: dict, trace: list) -> str:
    """Validate configured scale and active cadence. validate_rendering independently checks raw draws."""
    session = phase.get("dynamic_resolution_session_id")
    start, end, start_draw = phase.get("start_usec"), phase.get("end_usec"), phase.get("start_drawn")
    if (any(type(n) is not int or n < 0 for n in (session, start, end, start_draw))
            or not session or end <= start or phase.get("rendered") is not True):
        return "missing cadence session or rendered phase bounds"
    target = manifest["dynamic_resolution_fps"]
    ceiling = manifest.get("render_scale", 100) / 100
    ladder_version = None

    def matches(receipt, scale):
        return (isinstance(receipt, dict) and receipt.get("bilinear") is True
                and type(receipt.get("scale")) in (int, float)
                and math.isclose(receipt["scale"], scale, abs_tol=1e-6))

    when, last_event, last_draw, scale = start, -1, -1, None
    for row in trace:
        if not isinstance(row, dict) or row.get("phase_id") != phase.get("id"):
            return "cadence observation belongs to another phase"
        at, state = row.get("observed_usec"), row.get("status")
        if (type(at) is not int or not when <= at <= end or not isinstance(state, dict)
                or state.get("target_fps") != target):
            return "invalid cadence observation time or target"
        when = at
        if scale is None and at - start > 100_000:
            return "cadence activation did not cover the start of the phase"
        if scale is None and state.get("state") == "awaiting_controller" and "completed_frame" not in state:
            continue
        version = state.get("ladder_version", 1)
        if type(version) is not int or version not in (1, 2) or ladder_version not in (None, version):
            return "invalid cadence ladder version"
        if ladder_version is None:
            ladder_version = version
            ladder = (0.67, 0.75, 0.85, 0.92, 1.0) if version == 2 else (0.67, 0.75, 0.85, 1.0)
            levels = [step for step in ladder if step <= ceiling]
        if state.get("reason") in ("insufficient_coverage", "trial_timeout", "trial_interrupted"):
            return f"insufficient cadence evidence ({state['reason']})"
        if (state.get("state") != "observing" or state.get("source") != "rendered_frame_interval"
                or type(state.get("session_id")) is not int or state["session_id"] != session
                or state.get("output_size") != manifest["resolution"] or "completed_frame" in state
                or not state.get("reason")):
            return f"inactive or mismatched cadence controller ({state.get('reason', 'unknown')})"
        if state["reason"] not in ("warming", "workload_changed"):
            window = state.get("window")
            if not _cadence_window(window):
                return f"missing or unreliable cadence window ({state['reason']})"
            if version == 2 and window.get("version") != 2:
                return "missing cadence comparison window"
            # Only a native downstep (or its reversal) may skip 92%. A failed
            # 92 -> 85 trial can also block this shortcut during the same view.
            metrics = (("p75_usec", "mean_usec") if state["reason"] == "testing_lower_scale"
                       else ("reference_usec", "reference_mean_usec"))
            large_drop = (version == 2 and 0.92 in levels and all(
                type(window.get(k)) in (int, float) and math.isfinite(window[k])
                and window[k] > (1_000_000 / target) * 1.05 for k in metrics))
            if not _cadence_decision(state["reason"], window.get("scale"), state.get("configured_scale"), levels, large_drop):
                return "cadence decision disagrees with sampled and requested scales"
            rejected = state["reason"] == "no_measured_gain"
            if rejected and window.get("version") != 2:
                return "missing cadence reduction comparison"
            if window.get("version") == 2 and state["reason"] in (
                    "trial_kept", "workload_relief", "recovery_no_headroom", "no_measured_gain"):
                prior = window.get("trial_from")
                lower = type(prior) in (int, float) and prior > window["scale"]
                direction = "testing_lower_scale" if lower else "testing_higher_scale"
                if not _cadence_decision(direction, prior, window["scale"], levels, large_drop):
                    return "invalid cadence trial origin"
                if state["reason"] != "trial_kept" and (lower != (state["reason"] != "recovery_no_headroom")
                        or not math.isclose(prior, state["configured_scale"], abs_tol=1e-6)):
                    return "cadence rollback did not restore the previous level"
                if lower:
                    gained = True
                    for metric, reference in (("mean_usec", "reference_mean_usec"), ("p75_usec", "reference_usec")):
                        value = window.get(reference)
                        if type(value) not in (int, float) or not math.isfinite(value) or value <= 0:
                            return "invalid cadence reduction reference"
                        gained = gained and window[metric] <= 0.95 * value
                    if gained == rejected:
                        return "cadence reduction disagrees with measured gain"
        event, drawn = state.get("observed_usec"), state.get("draw_count")
        if (type(event) is not int or type(drawn) is not int or not last_event < event <= at
                or drawn < max(last_draw, 0) or (scale is not None and event < start)):
            return "invalid cadence decision sequence"
        last_event, last_draw = event, drawn
        scale, saved = state.get("configured_scale"), state.get("saved_ceiling")
        if (type(saved) not in (int, float) or not math.isclose(saved, ceiling, abs_tol=1e-6)
                or type(scale) not in (int, float) or not any(math.isclose(scale, s, abs_tol=1e-6) for s in levels)
                or not matches(row.get("flight_3d_scaling"), scale)):
            return "cadence scale differs from the allowed ladder or viewport"
    closing = phase.get("dynamic_resolution_end")
    if scale is None or not isinstance(closing, dict) or not matches(closing.get("flight_3d_scaling"), scale):
        return "missing active cadence or mismatched closing scale"
    drawn, current, observed = (closing.get(key) for key in ("draw_count", "engine_draw_count", "observed_usec"))
    # The driver can run one draw before the controller. Use the cadence interval cutoff for freshness.
    if (any(type(n) is not int for n in (drawn, current, observed)) or drawn <= start_draw
            or drawn < last_draw or current - drawn not in (0, 1)
            or not start <= observed <= end or end - observed > max(100_000, 4_000_000 / target)
            or (drawn > last_draw and observed < last_event)):
        return "stale cadence or no draw progress at phase end"
    return ""


def _cadence_summary(manifest, result, measured_sessions):
    """Separate an observed controller from an admitted run and a retained scale change."""
    target = manifest["dynamic_resolution_fps"]
    flights = [p for p in result["phases"] if p.get("requested") and p.get("name") in catalog.PILOT_PHASES]
    verified = (result["rendered"] and result["data"] == "valid" and result["coverage"] == "complete"
                and bool(flights) and all(p.get("status") == "complete" for p in flights))
    ceiling = manifest.get("render_scale")
    if ceiling is None and result["graphics"].get("status") == "complete":
        ceiling = result["graphics"]["expected"].get("render_scale", 100)
    info = dict(target_fps=target, ceiling_pct=ceiling, status="unverified")
    backend = result.get("physics_backend")
    if isinstance(backend, dict) and backend.get("backend") in ("native", "gdscript_reference"):
        info["physics_backend"] = backend["backend"]
    if not target:
        if verified and ceiling is not None:
            info["status"] = "fixed"
        return info

    minimum = final = None
    changes = 0
    for phase in flights:
        previous = None
        trace = phase.get("dynamic_resolution")
        session = phase.get("dynamic_resolution_session_id")
        if not isinstance(trace, list) or type(session) is not int or session <= 0:
            continue
        for row in trace:
            if not isinstance(row, dict) or row.get("phase_id") != phase.get("id"):
                continue
            state = row.get("status")
            if (not isinstance(state, dict) or state.get("state") != "observing"
                    or state.get("source") != "rendered_frame_interval" or state.get("target_fps") != target
                    or type(state.get("session_id")) is not int or state["session_id"] != session
                    or state.get("output_size") != manifest["resolution"] or "completed_frame" in state):
                continue
            info["status"] = "observed_unverified"
            if state.get("reason") == "insufficient_coverage" and "insufficient_window" not in info:
                window = state.get("window")
                if isinstance(window, dict) and all(type(window.get(k)) is int and window[k] >= 0
                                                    for k in ("accepted", "discarded")):
                    info["insufficient_window"] = {k: window[k] for k in ("accepted", "discarded")}
                    elapsed, lost = window.get("elapsed_usec"), window.get("discarded_usec")
                    if type(elapsed) is int and type(lost) is int and elapsed > 0 and 0 <= lost <= elapsed:
                        info["insufficient_window"]["discarded_time_pct"] = round(100 * lost / elapsed, 1)
            if verified and session in measured_sessions:
                scale = round(state["configured_scale"] * 100)
                if previous is not None and scale != previous:
                    changes += 1
                minimum = min(scale, minimum) if minimum is not None else scale
                previous = final = scale
                if (state["observed_usec"] >= phase["start_usec"] and state["reason"] in
                        ("trial_kept", "no_measured_gain", "workload_relief", "recovery_no_headroom")):
                    info["last_trial"] = state["reason"]
    if final is not None:
        info.update(status="verified", min_pct=minimum, final_pct=final, changes=changes)
    return info


def _dynamic_resolution_problem(phase: dict, manifest: dict) -> str:
    trace = phase.get("dynamic_resolution")
    if not isinstance(trace, list) or not trace:
        return "missing controller observations"
    if manifest.get("dynamic_resolution_source") == "rendered_frame_interval":
        return _cadence_problem(phase, manifest, trace)
    target = manifest["dynamic_resolution_fps"]
    output = manifest["resolution"]
    ceiling = manifest.get("render_scale", 100) / 100
    # Mirror the flight viewport's half-pixel adjustment when an exact 75% scalar rounds below the floor.
    floor = 0.75
    minimum_size = tuple((axis * 75 + 99) // 100 for axis in output)
    if tuple(axis * 75 // 100 for axis in output) != minimum_size:
        floor = max((pixels + 0.5) / axis for pixels, axis in zip(minimum_size, output))
    sizes = {tuple(int(axis * scale) for axis in output): scale
             for scale in (floor, 0.85, ceiling) if floor <= scale <= ceiling}
    confirmed = False
    when = phase.get("start_usec", 0)
    end = phase.get("end_usec", -1)
    if type(when) is not int or type(end) is not int:
        return "invalid phase timing"
    previous: dict = {}
    controller_seen = False
    for row in trace:
        if not isinstance(row, dict) or row.get("phase_id") != phase.get("id"):
            return "observation belongs to another phase"
        at = row.get("observed_usec")
        if type(at) is not int or not when <= at <= end:
            return "observation lies outside the phase or is out of order"
        when = at
        state = row.get("status")
        if not isinstance(state, dict) or state.get("target_fps") != target:
            return "controller target differs from the manifest"
        if state.get("state") == "awaiting_controller" and not controller_seen and "completed_frame" not in state:
            continue
        if state.get("source", "completed_gpu") != "completed_gpu":
            return "controller source differs from the requested completed GPU feedback"
        if state.get("state") not in ("observing", "apply_pending"):
            return f"controller inactive ({state.get('reason', state.get('state', 'unknown'))})"
        if not controller_seen and at - phase["start_usec"] > 100_000:
            return "controller activation did not cover the start of the phase"
        controller_seen = True
        frame = state.get("completed_frame")
        if frame is None:
            continue
        if not isinstance(frame, dict) or state["state"] != "observing" or frame.get("output_size") != output:
            return "completed frame does not identify the active output"
        if any(type(frame.get(key)) is not int or frame[key] < 0 for key in ("frame_id", "generation", "recorded_usec")) or frame["recorded_usec"] > at:
            return "invalid completed frame identity"
        size = frame.get("input_size")
        scale = state.get("configured_scale")
        if (not isinstance(size, list) or len(size) != 2 or any(type(axis) is not int for axis in size)
                or tuple(size) not in sizes or type(scale) not in (int, float)
                or not math.isclose(scale, sizes[tuple(size)], abs_tol=1e-6)):
            return "completed pixels do not match an allowed scale"
        if previous and frame != previous and (frame["generation"] <= previous["generation"] or frame["frame_id"] <= previous["frame_id"]):
            return "completed scale identity did not advance"
        previous = frame
        confirmed = True
    if not confirmed:
        return "no completed frame confirmed an active scale"
    closing = phase.get("dynamic_resolution_end")
    if not isinstance(closing, dict) or any(type(closing.get(key)) is not int for key in ("frame_id", "generation", "recorded_usec")):
        return "missing fresh completed frame at phase end"
    if (closing["recorded_usec"] < max(phase["start_usec"], end - 100_000, previous["recorded_usec"])
            or closing["recorded_usec"] > end or closing["frame_id"] < previous["frame_id"]
            or any(closing.get(key) != previous[key] for key in ("generation", "input_size", "output_size"))):
        return "phase-end frame is stale or differs from the confirmed scale"
    return ""


def validate_stream(directory: Path, frames: dict, *, on_chunk=None, pacing=None) -> dict:
    """Optional readers see provisional chunks through `on_chunk`; discard them on any validation failure."""
    stream = frames.get("stream", {})
    filename = stream.get("file", "")
    if not isinstance(filename, str) or Path(filename).name != filename or not filename:
        raise ValueError("frame stream filename must be a local basename")
    path = directory / filename
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 268435456:
        raise ValueError("invalid or oversized frame stream")
    digest = hashlib.sha256()
    count, chunks, previous_end, header, trailer = 0, 0, None, None, None
    metric_schema = None
    phase_samples = defaultdict(list)
    phase_hitches = defaultdict(lambda: {str(limit): dict(frames=0, consecutive=0, max_consecutive=0,
        excess_ms=0.0, slow_time_ms=0.0, runs=0, consecutive_ms=0.0, max_run_ms=0.0)
        for limit in (16.667, 33.333, 50, 100)})
    phase_final_counters = {}
    sample_bounds = {}
    previous_phase = None
    slowest = []
    simulation_pace = PaceWindowAccumulator()
    simulation_pace_error = None
    rendering = RenderAccumulator()
    with path.open("rb") as source:
        for line in source:
            if len(line) > 8 * 1024 * 1024:
                raise ValueError("frame chunk exceeds 8 MiB")
            digest.update(line)
            item = json.loads(line, parse_constant=lambda value: (_ for _ in ()).throw(ValueError(f"invalid stream number {value}")))
            if not isinstance(item, dict) or trailer is not None:
                raise ValueError("invalid records after stream trailer")
            if header is None:
                if item.get("type") != "header" or item.get("format") != "openrc-frame-stream v1":
                    raise ValueError("invalid stream header")
                header = item
                continue
            if item.get("type") == "trailer":
                trailer = item
                continue
            if item.get("type") != "chunk" or item.get("sequence") != chunks or item.get("start_frame") != count:
                raise ValueError("frame stream sequence discontinuity")
            size = item.get("frames")
            if type(size) is not int or not 1 <= size <= 512:
                raise ValueError("invalid chunk frame count")
            walls, ends, engine = item.get("wall_usec"), item.get("end_usec"), item.get("engine_delta_s")
            if not all(isinstance(series, list) and len(series) == size for series in (walls, ends, engine)):
                raise ValueError("inconsistent chunk arrays")
            for wall, end, delta in zip(walls, ends, engine):
                if type(wall) is not int or type(end) is not int or wall <= 0 or end < wall or type(delta) not in (float, int) or not math.isfinite(delta) or delta < 0:
                    raise ValueError("invalid frame clock")
                if previous_end is not None and end - wall != previous_end:
                    raise ValueError("noncontiguous frame intervals")
                previous_end = end
            metrics = item.get("metrics")
            if not isinstance(metrics, dict) or len(metrics) > 64:
                raise ValueError("invalid metric schema")
            if "phase_index" not in metrics:
                raise ValueError("phase_index is required for phase reduction")
            if metric_schema is None:
                metric_schema = sorted(metrics)
            if sorted(metrics) != metric_schema:
                raise ValueError("metric schema changed")
            for key, series in metrics.items():
                if not isinstance(key, str) or not isinstance(series, list) or len(series) != size or any(type(value) not in (float, int) or not math.isfinite(value) for value in series):
                    raise ValueError("invalid metric values")
            for offset, (phase_index, wall) in enumerate(zip(metrics.get("phase_index", []), walls)):
                if phase_index != int(phase_index) or not 0 <= phase_index <= 10000:
                    raise ValueError("invalid phase index")
                if previous_phase is not None and phase_index != previous_phase:
                    for stats in phase_hitches[str(int(previous_phase))].values():
                        stats["consecutive"] = 0
                        stats["consecutive_ms"] = 0.0
                if pacing is not None:
                    pacing.add(int(phase_index), count + offset, wall, ends[offset], metrics, offset)
                previous_phase = phase_index
                rendering.add(phase_index, ends[offset], wall,
                              *(metrics[key][offset] if key in metrics else None for key in
                                ("render_frames_drawn", "render_interval_draws", "render_window_drawable",
                                 "render_window_transition")))
                if simulation_pace_error is None:
                    try:
                        simulation_pace.add(phase_index, wall, ends[offset],
                                            *(metrics[key][offset] if key in metrics else None
                                              for key in ("sim_tick", "sim_time_s", "paused", "crashed")))
                    except ValueError as error:
                        # Preserve frame-time evidence even when its phase order
                        # cannot support the stricter simulation-clock analysis.
                        simulation_pace_error = str(error)
                phase_samples[str(int(phase_index))].append(wall)
                bounds = sample_bounds.setdefault(str(int(phase_index)), {"first_end_usec": ends[offset]})
                bounds["last_end_usec"] = ends[offset]
                phase_final_counters[str(int(phase_index))] = {key: metrics[key][offset] for key in ("memory_static_bytes", "resource_count", "orphan_node_count", "render_texture_memory_bytes") if key in metrics}
                for limit, stats in phase_hitches[str(int(phase_index))].items():
                    if wall / 1000 > float(limit):
                        if not stats["consecutive"]:
                            stats["runs"] += 1
                        stats["frames"] += 1
                        stats["consecutive"] += 1
                        stats["consecutive_ms"] += wall / 1000
                        stats["max_run_ms"] = max(stats["max_run_ms"], stats["consecutive_ms"])
                        stats["max_consecutive"] = max(stats["max_consecutive"], stats["consecutive"])
                        stats["excess_ms"] += wall / 1000 - float(limit)
                        stats["slow_time_ms"] += wall / 1000
                    else:
                        stats["consecutive"] = 0
                        stats["consecutive_ms"] = 0.0
                entry = (wall, count + offset, int(phase_index), ends[offset])
                if len(slowest) < 20: heapq.heappush(slowest, entry)
                elif entry > slowest[0]: heapq.heapreplace(slowest, entry)
            if on_chunk is not None:
                on_chunk(item)
            count += size
            chunks += 1
    if header is None or trailer is None:
        raise ValueError("frame stream is an interrupted prefix")
    if stream.get("bytes") != path.stat().st_size or stream.get("sha256") != digest.hexdigest():
        raise ValueError("frame stream byte count/hash mismatch")
    if any(item.get("frames") != count or item.get("chunks") != chunks for item in (stream, trailer)) or frames.get("frames") != count:
        raise ValueError("frame stream receipt mismatch")
    if frames.get("complete") is not True or stream.get("complete") is not True or trailer.get("complete") is not True:
        raise ValueError("frame collection is incomplete")
    if count == 0:
        raise ValueError("empty frame collection")
    phase_stats = {}
    phase_pacing = {}
    for index, values in phase_samples.items():
        elapsed_ms = sum(values) / 1000
        phase_pacing[index] = {"sample_wall_ms": elapsed_ms, **sample_bounds[index],
                               "assignment": "phase_index at interval end; denominator is assigned wall time"}
        for stats in phase_hitches[index].values():
            stats["slow_time_percent"] = 100 * stats["slow_time_ms"] / elapsed_ms
            stats["over_budget_percent"] = 100 * stats["frames"] / len(values)
        if pacing is not None:
            pacing.before_sort(int(index), values)
        values.sort()
        phase_pacing[index].update(frame_pacing.rates(values))
        phase_stats[index] = {name: values[max(0, math.ceil(q*len(values))-1)] / 1000 for name, q in (("p50", .5), ("p95", .95), ("p99", .99), ("max", 1))}
    return {"valid": True, "frames": count, "chunks": chunks, "phase_stats": phase_stats,
            "stream_file": filename, "stream_sha256": digest.hexdigest(),
            "phase_hitches": dict(phase_hitches), "phase_pacing": phase_pacing,
            "phase_final_counters": phase_final_counters,
            "phase_simulation_pace": simulation_pace.finish() if simulation_pace_error is None else {},
            "simulation_pace_error": simulation_pace_error,
            "phase_rendering": rendering.finish(),
            "slowest_frames": [dict(wall_ms=w/1000, frame=i, phase_index=p, end_usec=end) for w,i,p,end in sorted(slowest, reverse=True)]}


def rotor_receipt_valid(phase: dict, manifest: dict) -> bool:
    """Bind takeoff and sustained hover observations to the selected vehicle and phase."""
    pilot = phase.get("pilot")
    family = {catalog.HELICOPTER: "helicopter", catalog.DRONE: "drone"}.get(manifest.get("aircraft"))
    if (not family or not isinstance(pilot, dict) or pilot.get("family") != family
            or pilot.get("phase") != phase["name"] or pilot.get("takeoff_observed") is not True
            or pilot.get("done") is not True or pilot.get("failed") is not False):
        return False
    start = phase.get("start_tick")
    end = phase.get("end_tick")
    first = pilot.get("hover_window_start_tick")
    last = pilot.get("hover_window_end_tick")
    if (any(type(tick) is not int for tick in (start, end, first, last))
            or not 0 <= start <= first < last <= end or pilot.get("tick") != last
            or pilot.get("observation_stride_ticks") != 4):
        return False
    seconds = manifest["sample_s"] if phase["name"] == "rotor_hover" else 1.0
    ticks = pilot.get("inside_hover_ticks")
    required = math.ceil(seconds / (1.0 / 240.0))
    if (type(ticks) is not int or pilot.get("required_hover_ticks") != required
            or ticks < required or ticks != last - first):
        return False
    target = 1.2 if family == "helicopter" else 1.5
    fields = ("agl_m", "min_agl_m", "max_agl_m", "max_horizontal_displacement_m", "max_speed_mps",
              "hover_window_min_agl_m", "hover_window_max_agl_m", "hover_window_max_horizontal_m",
              "hover_window_max_speed_mps")
    if any(type(pilot.get(key)) not in (int, float) or not math.isfinite(pilot[key]) for key in fields):
        return False
    return (pilot.get("target_agl_m") == target and abs(pilot["agl_m"] - target) <= 0.6
            and pilot["min_agl_m"] <= pilot["agl_m"] <= pilot["max_agl_m"] <= 4.0
            and target - 0.6 <= pilot["hover_window_min_agl_m"] <= pilot["agl_m"] <= pilot["hover_window_max_agl_m"] <= target + 0.6
            and 0 <= pilot["hover_window_max_horizontal_m"] <= min(3.0, pilot["max_horizontal_displacement_m"])
            and pilot["max_horizontal_displacement_m"] <= 5.0
            and 0 <= pilot["hover_window_max_speed_mps"] <= min(1.5, pilot["max_speed_mps"]))


def workout_receipt_valid(phase: dict) -> bool:
    """A completed workout phase says what it reached; the stunts list one finished attempt per maneuver, each recovered."""
    value = phase.get("pilot", {}).get("workout")
    if not isinstance(value, dict) or value.get("kind") != phase.get("name") or type(value.get("reached")) is not bool:
        return False
    numbers = ("elapsed_sim_s", "peak_speed_mps", "min_speed_mps", "peak_agl_m", "min_agl_m")
    if any(type(value.get(key)) not in (int, float) or not math.isfinite(value[key]) for key in numbers):
        return False
    stunts = value.get("stunts")
    if phase["name"] != "stunts":
        return stunts == []
    return (isinstance(stunts, list) and [item.get("id") for item in stunts if isinstance(item, dict)] == list(WORKOUT_STUNTS)
            and all(type(item.get("completed")) is bool and type(item.get("recovery_s")) in (int, float) for item in stunts))


def runway_receipt_valid(value: dict) -> bool:
    """Do not turn a pilot's bare done flag or heading rotation into runway coverage."""
    if not isinstance(value, dict) or value.get("format") != "openrc-godtest-runway-circuit-v1" or value.get("complete") is not True or value.get("failed") is not False:
        return False
    fields = ("center_north_m", "center_east_m", "target_radius_m", "runway_enclosing_radius_m",
              "inner_radius_m", "outer_radius_m", "clockwise_sweep_rad", "lap_sim_seconds",
              "minimum_radius_m", "maximum_radius_m", "minimum_agl_m", "maximum_agl_m")
    if any(type(value.get(key)) not in (float, int) or not math.isfinite(value[key]) for key in fields):
        return False
    return (value.get("quadrants_mask") == 15 and value["clockwise_sweep_rad"] >= math.tau - 1e-9
            and value["lap_sim_seconds"] >= 10 and value["runway_enclosing_radius_m"] > 0
            and value["inner_radius_m"] > value["runway_enclosing_radius_m"]
            and value["inner_radius_m"] <= value["target_radius_m"] <= value["outer_radius_m"]
            and value["inner_radius_m"] <= value["minimum_radius_m"] <= value["maximum_radius_m"] <= value["outer_radius_m"]
            and value.get("agl_limits_m") == [20, 140]
            and 20 <= value["minimum_agl_m"] <= value["maximum_agl_m"] <= 140)


def watch_report(directory: Path, execution: dict, runtime: dict, problems: list[str]) -> dict:
    """Keep the bridge's original format and validate its separately owned receipt."""
    receipt = execution.get("frame_watch", {})
    try:
        path = directory / "frame-watch/watch.json"
        if receipt.get("status") != "complete" or receipt.get("error") or receipt.get("thread_alive") is not False or receipt.get("source_changed") is not False:
            raise ValueError("frame watcher did not complete cleanly")
        sources = receipt.get("source_sha256", {})
        expected_sources = {"tools/godtest/frame_monitor.py", "tools/debug/frame_watch.py", "tools/debug/frame_capture.py", "tools/debug/debugctl.py"}
        if not isinstance(sources, dict) or set(sources) != expected_sources or not all(_sha256(value) for value in sources.values()):
            raise ValueError("frame watcher source identity is missing or invalid")
        monitor_source = execution.get("orchestrator_sources", {}).get("frame_monitor.py")
        if monitor_source is not None and sources["tools/godtest/frame_monitor.py"] != monitor_source:
            raise ValueError("frame watcher source differs from the loaded orchestrator")
        if not path.is_file() or path.is_symlink():
            raise ValueError("frame watcher artifact is missing")
        if receipt.get("report_sha256") != hashlib.sha256(path.read_bytes()).hexdigest():
            raise ValueError("frame watcher artifact hash differs from its execution receipt")
        value = read_json(path)
        if value.get("format") != "openrc-debug-frame-watch v1" or value.get("outcome") != "owner_stopped" or value.get("error") or value.get("final_poll") != "complete":
            raise ValueError("incomplete or unsupported frame watch")
        segments = value.get("segments", [])
        if len(segments) != 1 or value.get("gaps"):
            raise ValueError("frame watch has missing frames or changed epochs")
        segment = segments[0]
        identity = {key: segment.get(key) for key in ("capture_id", "launch_instance", "epoch")}
        armed = runtime.get("identity", {}).get("frame_watch", {})
        if identity != value.get("identity") or identity != receipt.get("identity") or identity != armed.get("identity") or armed.get("run_id") != directory.name:
            raise ValueError("frame watch identity differs from the armed runtime")
        if not segment.get("overall", {}).get("frames") or segment.get("rows_lost") != 0 or segment.get("coverage") != "contiguous":
            raise ValueError("frame watch contains no complete continuous sample")
        totals = segment.get("reconciliation", {})
        if set(totals) != {"relative_stutter_total", "stall_total", "hitch_total"} or any(item.get("agrees") is not True for item in totals.values()):
            raise ValueError("frame watch counters do not reconcile")
        # Both recorders use the engine's monotonic clock; the route string alone
        # cannot distinguish a paused Settings overlay from active flight.
        incidents = []
        for incident in value.get("incidents", []):
            item = dict(incident)
            item["triggers"] = [dict(trigger, phase_at_interval_end=next(
                (phase.get("id") for phase in runtime.get("phases", [])
                 if type(trigger.get("end_usec")) is int and phase.get("start_usec", math.inf) <= trigger["end_usec"] < phase.get("end_usec", -math.inf)), None))
                for trigger in incident.get("triggers", [])]
            incidents.append(item)
        return {"status": "complete", "path": "frame-watch/watch.json", "html": "frame-watch/report.html",
                "scope": receipt.get("coverage_scope"), "overall": segment["overall"],
                "incidents": incidents, "hangs": value.get("hangs", []), "policy": value.get("policy", {}),
                "triggers_not_captured": value.get("triggers_not_captured", {}), "drop_blind_s": value.get("drop_blind_s"),
                "phase_assignment": "trigger interval end on engine clock; overlapping transitions remain boundary observations"}
    except (OSError, ValueError, TypeError, KeyError, AttributeError) as error:
        problems.append(str(error))
        return {"status": "incomplete", "error": str(error)}


def _sha256(value) -> bool:
    return isinstance(value, str) and len(value) == 64 and all(char in "0123456789abcdef" for char in value)


def _verify_gpu_samples(value: dict, execution: dict) -> None:
    """Recheck utilization evidence instead of accepting an `available` label alone."""
    digest = value.get("source_sha256")
    if not _sha256(digest) or value.get("source_changed") is not False or execution.get("orchestrator_sources", {}).get("hardware.py") != digest:
        raise ValueError("GPU sampler source identity changed or is unverified")
    if value.get("source_end_sha256") != digest:
        raise ValueError("GPU sampler final source identity is unverified")
    if value.get("thread_alive") is not False or value.get("sample_cap_reached") is not False or value.get("worker_exit_reason") != "owner_stopped":
        raise ValueError("GPU sampler did not stop cleanly within its coverage bound")
    samples = value.get("samples")
    if not isinstance(samples, list) or len(samples) < 2 or value.get("sample_count") != len(samples):
        raise ValueError("GPU utilization needs at least two verified samples")
    timing = value.get("timing_coverage", {})
    interval = value.get("interval_seconds")
    if type(interval) not in (int, float) or not math.isfinite(interval) or interval <= 0 or timing.get("status") != "complete":
        raise ValueError("GPU sampling time coverage is incomplete")
    gap_limit = round((3 * interval + 0.25) * 1_000_000)
    start, stop = value.get("start_monotonic_usec"), value.get("stop_requested_monotonic_usec")
    if type(start) is not int or type(stop) is not int or not 0 <= start <= stop:
        raise ValueError("GPU sampling observation bounds are invalid")
    observed, previous_start, previous_end = {}, None, start
    for sample in samples:
        before, after = sample.get("start_monotonic_usec"), sample.get("end_monotonic_usec")
        if type(before) is not int or type(after) is not int or not previous_end <= before <= after:
            raise ValueError("GPU sample clock brackets are invalid or out of order")
        if before - (previous_start if previous_start is not None else start) > gap_limit:
            raise ValueError("GPU sample clock contains an excessive gap")
        # The independent owner-clock validator handles bounded stop races and
        # excludes post-stop reads from timing support.
        previous_start, previous_end = before, after
        backends = sample.get("backends")
        if not isinstance(backends, list) or not backends:
            raise ValueError("GPU sample has no backend observations")
        in_poll = set()
        for backend in backends:
            lower, upper = backend.get("start_monotonic_usec"), backend.get("end_monotonic_usec")
            if type(lower) is not int or type(upper) is not int or not before <= lower <= upper <= after:
                raise ValueError("GPU backend clock brackets are outside their poll")
            devices = backend.get("devices")
            if not isinstance(devices, list):
                raise ValueError("GPU backend device list is invalid")
            for device in devices:
                identity = device.get("identity", {})
                key, utilization = identity.get("key"), device.get("metrics", {}).get("gpu_utilization_pct")
                if not isinstance(key, str) or not key or key in in_poll or type(utilization) not in (int, float) or not math.isfinite(utilization) or not 0 <= utilization <= 100:
                    raise ValueError("GPU utilization or device identity is missing or invalid")
                if device.get("metric_status", {}).get("gpu_utilization_pct") != "available" or backend.get("status") != "available":
                    raise ValueError("GPU utilization observation is incomplete")
                in_poll.add(key)
                entry = observed.setdefault(key, {"identity": identity, "backend": backend.get("backend"), "values": []})
                if entry["identity"] != identity or entry["backend"] != backend.get("backend"):
                    raise ValueError("GPU device identity changed during observation")
                entry["values"].append(utilization)
    if max(0, stop - previous_end) > gap_limit:
        raise ValueError("GPU observation stopped before the owned run ended")
    summary = value.get("summary_by_device", {})
    if not observed or set(summary) != set(observed):
        raise ValueError("GPU summary does not match observed devices")
    for key, item in observed.items():
        values, recorded = item["values"], summary[key]
        stats = recorded.get("metrics", {}).get("gpu_utilization_pct", {})
        expected = {"min": min(values), "max": max(values), "mean": statistics.mean(values)}
        if (len(values) != len(samples) or recorded.get("samples") != len(values) or stats.get("count") != len(values)
                or recorded.get("identity") != item["identity"] or recorded.get("backend") != item["backend"]
                or any(type(stats.get(k)) not in (int, float) or not math.isfinite(stats[k]) or not math.isclose(stats[k], v, rel_tol=1e-9, abs_tol=1e-9) for k, v in expected.items())):
            raise ValueError("GPU summary or per-device coverage differs from raw utilization")


def monitor_lifecycle(execution: dict) -> dict:
    """Bind both observer windows to the start/stop order actually used by runner."""
    ordered = (("resource_observation", "start_requested_usec"),
               ("resource_observation", "start_returned_usec"),
               ("gpu_observation", "start_requested_usec"),
               ("gpu_observation", "start_returned_usec"),
               ("resource_observation", "stop_requested_usec"),
               ("resource_observation", "finish_returned_usec"),
               ("gpu_observation", "stop_requested_usec"),
               ("gpu_observation", "finish_returned_usec"))
    bounds = {}
    for owner, key in ordered:
        value = execution.get(owner, {})
        if not isinstance(value, dict) or key not in value:
            return {"status": "unavailable", "reason": "observer lifecycle receipt is missing", "bounds": bounds}
        stamp = value[key]
        if type(stamp) is not int or not 0 <= stamp <= 2**63 - 1:
            return {"status": "incomplete", "reason": "observer lifecycle timestamp is invalid", "bounds": bounds}
        bounds[owner + "." + key] = stamp
    stamps = list(bounds.values())
    # CPU rounds perf_counter seconds; GPU truncates perf_counter_ns. Permit
    # only their microsecond representation difference, not scheduling gaps.
    complete = all(later + 2 >= earlier for earlier, later in zip(stamps, stamps[1:]))
    return {"status": "complete" if complete else "incomplete",
            "reason": None if complete else "CPU/GPU observer windows contradict the runner lifecycle",
            "bounds": bounds, "rounding_tolerance_usec": 2}


def hardware_report(directory: Path, execution: dict, required: bool) -> tuple[dict, dict, dict]:
    """Keep capability and sample coverage separate from frame-data integrity."""
    resources = {"status": "not_requested", "rss_peak_bytes": None, "cpu_percent_mean": None}
    gpu = {"status": "not_requested", "summary_by_device": {}}
    issues = []
    for filename, key in (("resources.json", "resources"), ("gpu.json", "gpu")):
        path = directory / filename
        requested = required or execution.get("resource_sampling" if key == "resources" else "gpu_sampling")
        if not requested and not path.exists():
            continue
        try:
            if path.is_symlink() or not path.is_file():
                raise ValueError(f"{key} artifact is missing")
            expected = execution.get(key + "_sha256")
            if (required or expected) and expected != hashlib.sha256(path.read_bytes()).hexdigest():
                raise ValueError(f"{key} artifact does not match its execution receipt")
            value = read_json(path, 128 * 1024 * 1024 if key == "gpu" else 32 * 1024 * 1024)
            if key == "gpu":
                if value.get("format") != "openrc-godtest-gpu-v1":
                    raise ValueError("unsupported GPU sample format")
                gpu = {k: v for k, v in value.items() if k != "samples"}
                gpu["reported_timing_coverage"] = gpu.get("timing_coverage")
                gpu["timing_coverage"] = validate_gpu_timing(value, execution)
                gpu["path"] = filename
                gpu["correlation"] = "whole-device observations; renderer-device binding and frame causation are not established"
                if value.get("status") != "available" or value.get("thread_alive"):
                    issues.append("GPU utilization sampling is " + str(value.get("status", "unavailable")))
                else:
                    _verify_gpu_samples(value, execution)
                if gpu["timing_coverage"]["status"] != "complete":
                    issues.append("GPU timing coverage is " + gpu["timing_coverage"]["status"] + ": " +
                                  ", ".join(gpu["timing_coverage"]["reasons"]))
                continue
            if value.get("format") != "openrc-resource-samples v1":
                raise ValueError("unsupported process sample format")
            if required and (not _sha256(execution.get("resource_sampler_source_sha256")) or execution.get("resource_sampler_source_changed") is not False):
                raise ValueError("process resource sampler source identity changed or is unverified")
            samples = value.get("samples", [])
            if not isinstance(samples, list) or len(samples) < 2 or value.get("sample_count") != len(samples):
                raise ValueError("process resources need at least two verified samples")
            if value.get("identity_status") != "verified" or value.get("pid") != execution.get("launch", {}).get("pid"):
                raise ValueError("process resources do not identify the launched simulator")
            timing = validate_resource_timing(value)
            field_coverage = validate_resource_required_fields(value)
            owner_clock = validate_resource_owner_clock(value, execution)
            resources.update(timing_coverage=timing, field_coverage=field_coverage, owner_clock=owner_clock)
            fields = ("elapsed_seconds", "cpu_user_seconds", "cpu_system_seconds", "rss_bytes")
            if any(not isinstance(row, dict) or any(type(row.get(k)) not in (float, int) or not math.isfinite(row[k]) or row[k] < 0 for k in fields) for row in samples):
                raise ValueError("process resource counters are missing or invalid")
            for earlier, later in zip(samples, samples[1:]):
                if later["elapsed_seconds"] <= earlier["elapsed_seconds"] or any(later[k] < earlier[k] for k in ("cpu_user_seconds", "cpu_system_seconds")):
                    raise ValueError("process resource clock/counters decreased")
            elapsed = samples[-1]["elapsed_seconds"] - samples[0]["elapsed_seconds"]
            cpu_seconds = sum(samples[-1][k] - samples[0][k] for k in ("cpu_user_seconds", "cpu_system_seconds"))
            cpu_percent = 100 * cpu_seconds / elapsed
            if not all(math.isfinite(item) for item in (elapsed, cpu_seconds, cpu_percent)):
                raise ValueError("derived process resource metrics are not finite")
            peak = value.get("summary", {}).get("peaks", {})
            resources = {"status": value.get("measurement_status", "unknown"), "path": filename,
                "identity": value.get("identity_status"), "pid": value.get("pid"),
                "coverage": value.get("required_coverage"), "timing_coverage": timing,
                "field_coverage": field_coverage, "owner_clock": owner_clock, "samples": len(samples),
                "sampled_wall_seconds": elapsed, "cpu_seconds": cpu_seconds,
                "cpu_percent_mean": cpu_percent,
                "cpu_percent_peak": peak.get("cpu_percent"),
                "rss_peak_bytes": max(row["rss_bytes"] for row in samples),
                "rss_delta_bytes": samples[-1]["rss_bytes"] - samples[0]["rss_bytes"],
                "threads_peak": peak.get("num_threads"),
                "io_counter_deltas": value.get("summary", {}).get("counter_deltas", {}),
                "scope": execution.get("resource_scope"), "errors": value.get("errors", []),
                "cpu_scope": "direct process; 100% means one logical CPU fully occupied; may exceed 100%",
                "phase_correlation": "host monotonic samples are separate from engine phase clock; no same-frame causal claim"}
            if value.get("required_coverage") != "complete":
                issues.append("process resource sample coverage is incomplete")
            if timing["status"] != "complete":
                issues.append("process resource timing coverage is " + timing["status"] + ": " + ", ".join(timing["reasons"]))
            for label, assessment in (("required fields", field_coverage), ("owner clock", owner_clock)):
                if assessment["status"] != "complete":
                    issues.append("process resource " + label + " is " + assessment["status"] + ": " + ", ".join(assessment["reasons"]))
        except (OSError, ValueError, TypeError, KeyError, AttributeError, OverflowError) as error:
            issues.append(str(error))
            if key == "gpu":
                gpu = {"status": "unavailable", "error": str(error), "summary_by_device": {}}
            else:
                resources.update(status="unavailable", error=str(error))
    lifecycle = {"status": "not_requested"}
    if required or resources.get("status") != "not_requested" or gpu.get("status") != "not_requested":
        lifecycle = monitor_lifecycle(execution)
        if lifecycle["status"] != "complete":
            issues.append(lifecycle["reason"])
    complete = (resources.get("coverage") == "complete" and resources.get("timing_coverage", {}).get("status") == "complete"
                and resources.get("field_coverage", {}).get("status") == "complete"
                and resources.get("owner_clock", {}).get("status") == "complete"
                and gpu.get("status") == "available" and not issues)
    return resources, gpu, {"required": required, "complete": complete, "issues": issues, "lifecycle": lifecycle,
                            "scope": "independently bracketed CPU/GPU observer windows after bridge readiness; startup and setup before each observer starts and physical presentation are not sampled"}


def screen_target_status(target: dict) -> str:
    checks = [target.get(key) for key in ("p95_within_18ms", "p99_within_25ms",
              "simulation_pace_target_met", "local_simulation_pace_target_met")]
    if any(value is False for value in checks):
        return "missed"
    return "met_observed_screen" if all(value is True for value in checks) else "inconclusive"


def report(directory: Path, *, write: bool = True, on_chunk=None) -> dict:
    directory = directory.resolve()
    manifest = read_json(directory / "manifest.resolved.json", 65536)
    execution = read_json(directory / "execution.json") if (directory / "execution.json").exists() else {}
    runtime = read_json(directory / "runtime.json") if (directory / "runtime.json").exists() else {}
    frames = read_json(directory / "frametimes.json") if (directory / "frametimes.json").exists() else {}
    problems = []
    requested_manifest = None
    try:
        requested_manifest = read_json(directory / "manifest.requested.json", 65536)
    except (OSError, ValueError, TypeError) as error:
        problems.append("original requested manifest is unavailable: " + str(error))
    manifest_valid = True
    for label, value, resolved in (("requested", requested_manifest, False), ("resolved", manifest, True)):
        try:
            catalog.validate(value, resolved=resolved)
        except (ValueError, TypeError, KeyError, AttributeError, OverflowError) as error:
            manifest_valid = False
            problems.append(f"{label} manifest is invalid: {error}")
    phase_records = runtime.get("phases", [])
    if not isinstance(phase_records, list):
        problems.append("invalid phase records")
        phase_records = []
    if any(not isinstance(phase, dict) for phase in phase_records):
        problems.append("invalid phase result")
        phase_records = [phase for phase in phase_records if isinstance(phase, dict)]
    integrity = {}
    pacing = None if manifest.get("headless") is True else frame_pacing.Collector(phase_records)
    try:
        if frames.get("format") != "openrc-godtest-frames-v1" or frames.get("completion_kind") != "scenario_event":
            raise ValueError("unsupported event frame format")
        integrity = validate_stream(directory, frames, on_chunk=on_chunk, pacing=pacing)
    except (OSError, ValueError, TypeError, KeyError) as error:
        problems.append(str(error))
    if runtime.get("format") != "openrc-godtest-runtime-v1":
        problems.append("missing or unsupported runtime report")
    if execution.get("failure"):
        problems.append(execution["failure"])
    log = execution.get("log")
    if not isinstance(log, dict):
        log = {}
    counts = log.get("counts")
    errors = counts.get("error") if isinstance(counts, dict) else None
    if type(errors) is not int or errors < 0 or not isinstance(log.get("missing_required_text"), list):
        problems.append("final engine log inspection is unavailable")
    elif errors:
        problems.append("engine errors recorded")
    if log.get("missing_required_text"):
        problems.append("runtime completion marker missing")
    shutdown = execution.get("shutdown", {})
    if not shutdown.get("stopped") or shutdown.get("forced") or shutdown.get("crash") or shutdown.get("launcher_exit_code") != 0:
        problems.append("clean owned process exit was not verified")
    if execution.get("source_changed") is not False:
        problems.append("source changed during execution" if execution.get("source_changed")
                        else "source identity evidence is missing")
    engine_files = execution.get("engine_files")
    if (execution.get("engine_command_verified") is not True or execution.get("engine_files_changed") != []
            or not isinstance(engine_files, dict) or not engine_files
            or not all(isinstance(name, str) and _sha256(value) for name, value in engine_files.items())):
        problems.append("engine identity evidence is missing, changed or differs from the launched command")
    if runtime.get("complete") is not True or runtime.get("data") != "complete":
        problems.append("runtime/data incomplete")
    if any(phase.get("status") not in ("complete", "failed", "unsupported") for phase in phase_records):
        problems.append("invalid phase result")
    # GDT-02: every sampled stream phase must have a runtime record; a phase-order fault is not evidence.
    if integrity.get("simulation_pace_error"):
        problems.append("frame phase chronology is inconsistent: " + str(integrity["simulation_pace_error"]))
    recorded_indexes = {str(phase.get("index")) for phase in phase_records}
    unknown = sorted(index for index in integrity.get("phase_stats", {}) if index not in recorded_indexes)
    if unknown:
        problems.append("frame samples are assigned to phases without a runtime record: " + ", ".join(unknown))
    graphics = validate_graphics(manifest, runtime.get("identity", {}), phase_records) if manifest_valid else {"status": "unavailable", "issues": []}
    problems.extend(graphics["issues"])
    shadows = validate_shadows(manifest, runtime.get("identity", {}), phase_records) if manifest_valid else {"issues": []}
    problems.extend(shadows["issues"])
    performance_issues = []  # valid data that cannot stand for target hardware
    cadence_sessions = set()
    measured_sessions = set()
    for phase in phase_records:
        if type(phase.get("requested")) is not bool:
            problems.append("phase requested flags must be explicit booleans")
        observed = integrity.get("phase_stats", {}).get(str(phase.get("index")))
        phase["frame_ms"] = observed or {"p50": None, "p95": None, "p99": None, "max": None}
        phase["frame_statistics_status"] = "available" if observed else "unavailable_no_verified_samples"
        phase["pacing"] = integrity.get("phase_pacing", {}).get(str(phase.get("index")), {})
        if not observed and phase.get("requested") and phase.get("status") == "complete":
            problems.append(f"requested phase has no verified frame samples: {phase.get('id')}")
        measured_flight = (manifest_valid and phase.get("requested") and phase["status"] == "complete"
                           and phase.get("name") in catalog.PILOT_PHASES)
        if (measured_flight and manifest.get("dynamic_resolution_source") == "rendered_frame_interval"
                and manifest["dynamic_resolution_fps"] == 0
                and any(phase.get(k) for k in ("dynamic_resolution", "dynamic_resolution_end", "dynamic_resolution_session_id"))):
            problems.append(f"unexpected controller evidence in fixed control at {phase.get('id')}")
        if measured_flight and manifest.get("dynamic_resolution_fps", 0):
            issue = _dynamic_resolution_problem(phase, manifest)
            if issue.startswith("insufficient cadence evidence") and str(manifest.get("id", "")).startswith("workout-"):
                # The vehicle tour looks for faults in each vehicle. One long frame leaves the controller too few clean
                # frames to judge; that limits the timing and says nothing against the flight.
                performance_issues.append(f"dynamic resolution not measured at {phase.get('id')}: {issue}")
            elif issue:
                problems.append(f"dynamic resolution not verified at {phase.get('id')}: {issue}")
            elif manifest.get("dynamic_resolution_source") == "rendered_frame_interval":
                session = phase["dynamic_resolution_session_id"]
                cadence_sessions.add(session)
                # A short recovery phase can end during warmup. Demand at least one
                # usable decision in measured flight for each bound session.
                if any(row["status"].get("reason") not in ("warming", "workload_changed")
                       and row["status"].get("observed_usec", -1) >= phase["start_usec"]
                       and _cadence_window(row["status"].get("window")) for row in phase["dynamic_resolution"]):
                    measured_sessions.add(session)
        elif measured_flight and ("render_scale" in manifest or graphics.get("status") == "complete"):
            expected_scale = manifest.get("render_scale", graphics.get("expected", {}).get("render_scale", 100)) / 100
            for boundary in ("start", "end"):
                scaling = phase.get(f"{boundary}_flight_3d_scaling")
                scale = scaling.get("scale") if isinstance(scaling, dict) else None
                if (type(scale) not in (int, float) or not 0 < scale <= 1
                        or not math.isclose(scale, expected_scale, abs_tol=1e-6)
                        or scaling.get("bilinear") is not True):
                    problems.append(f"requested bilinear render scale not verified at {phase.get('id')} {boundary}")
        phase["hitches"] = integrity.get("phase_hitches", {}).get(str(phase.get("index")), {})
        phase["engine_counters_at_last_sample"] = integrity.get("phase_final_counters", {}).get(str(phase.get("index")), {})
        phase["simulation_pace"] = integrity.get("phase_simulation_pace", {}).get(str(phase.get("index")),
            {"status": "unavailable_stream_evidence", "issues": [integrity.get("simulation_pace_error") or "no_verified_samples"]})
        for key in ("wall_seconds", "sim_seconds"):
            if type(phase.get(key)) not in (float, int) or not math.isfinite(phase[key]) or phase[key] < 0:
                problems.append(f"invalid phase {key}")
        if phase.get("status") in ("complete", "failed"):
            start, end = phase.get("start_usec"), phase.get("end_usec")
            if type(start) is not int or type(end) is not int or end < start:
                problems.append(f"invalid phase event bounds: {phase.get('id')}")
            elif type(phase.get("wall_seconds")) in (float, int) and not math.isclose(phase["wall_seconds"], (end - start) / 1_000_000, abs_tol=0.002):
                problems.append(f"phase duration disagrees with its event bounds: {phase.get('id')}")
        for key in ("p50", "p95", "p99", "max"):
            value = phase.get("frame_ms", {}).get(key)
            if value is None and not observed:
                continue
            if type(value) not in (float, int) or not math.isfinite(value) or value < 0:
                problems.append("invalid phase frame distribution")
    if cadence_sessions - measured_sessions:
        problems.append("dynamic resolution has no complete in-flight cadence window for a session")
    rendering = validate_rendering(requested_manifest, manifest, runtime, phase_records,
                                   integrity.get("phase_rendering", {}), execution)
    problems.extend(rendering["issues"])
    if isinstance(requested_manifest, dict) and requested_manifest.get("render_scale") != manifest.get("render_scale"):
        problems.append("render scale differs between requested and resolved manifests")
    if isinstance(requested_manifest, dict) and requested_manifest.get("dynamic_resolution_fps") != manifest.get("dynamic_resolution_fps"):
        problems.append("dynamic resolution target differs between requested and resolved manifests")
    if isinstance(requested_manifest, dict) and requested_manifest.get("dynamic_resolution_source") != manifest.get("dynamic_resolution_source"):
        problems.append("dynamic resolution source differs between requested and resolved manifests")
    if manifest_valid and "dynamic_resolution_fps" in manifest:
        effective = runtime.get("identity", {}).get("effective_display", {})
        if (not isinstance(effective, dict) or type(effective.get("dynamic_resolution_fps")) not in (int, float)
                or effective["dynamic_resolution_fps"] != manifest["dynamic_resolution_fps"]):
            problems.append("runtime dynamic resolution preference differs from the manifest")
        elif manifest["dynamic_resolution_fps"] and effective.get("render_scale") != manifest.get("render_scale", 100):
            problems.append("runtime adaptive ceiling differs from the manifest")
    requested_rendered = rendering["requested_headless"] is False
    rendered = requested_rendered and rendering["status"] == "complete"
    display_ok = runtime.get("metrics", {}).get("requested_resolution_match") is True
    if requested_rendered and not display_ok:
        problems.append("actual window dimensions differ from requested workload")
    diagnostic = runtime.get("identity", {}).get("diagnostics", {})
    if requested_rendered:
        for key, expected in execution.get("rendering_requested", {}).items():
            if diagnostic.get(key) != expected:
                problems.append(f"actual {key} differs from requested workload")
        adapter = str(diagnostic.get("adapter_name", "")).lower()
        if any(name in adapter for name in ("llvmpipe", "lavapipe", "swiftshader", "software rasterizer", "microsoft basic render")):
            performance_issues.append(f"software renderer cannot qualify target-GPU performance: {diagnostic.get('adapter_name')}")
    if manifest.get("isolated_user_dir"):
        isolation = execution.get("profile_isolation", {})
        if (runtime.get("identity", {}).get("user_dir") != manifest["isolated_user_dir"] or
                isolation.get("user_dir") != manifest["isolated_user_dir"] or
                isolation.get("project_name") != manifest.get("isolated_project_name")):
            problems.append("macOS runtime profile does not match its isolated launch receipt")
    coverage = runtime.get("coverage", "none")
    if rendering["status"] == "incomplete" or not manifest_valid:
        coverage = "partial"
    missing_phases = [name for name in manifest.get("phases", []) if name != "shutdown" and not any(p.get("name") == name and p.get("requested") is True for p in phase_records)]
    if missing_phases:
        problems.append("requested phases are absent: " + ", ".join(missing_phases))
        coverage = "partial"
    if any(p.get("requested") and p.get("status") != "complete" for p in phase_records):
        coverage = "partial"
    club_track = []
    fireworks = None
    if manifest_valid:
        try:
            fireworks = firework_evidence.check(directory, manifest, requested_manifest, runtime, phase_records)
            if fireworks and fireworks["images"]:
                performance_issues.append("firework captures include camera changes, viewport readback and JPEG encoding")
        except (KeyError, TypeError, ValueError, OSError, OverflowError) as exc:
            problems.append(f"invalid firework evidence: {exc}")
            coverage = "partial"
        if "club_pass" in manifest["phases"] or "club_pass" in requested_manifest["phases"]:
            problem = club_problem(directory, manifest, phase_records, club_track)
            if rendered and catalog.club_captures(manifest):
                performance_issues.append("club captures include viewport readback and JPEG encoding")
            if any(manifest.get(key) != requested_manifest.get(key) for key in ("views", "captures", "camera", "phases", "headless")):
                problem = "club flight differs from requested manifest"
            if problem:
                problems.append(problem)
                coverage = "partial"
        activity_issues = activity_problems(directory, manifest, requested_manifest, runtime, phase_records)
        if activity_issues:
            problems.extend(activity_issues)
            coverage = "partial"
    if manifest_valid and manifest["aircraft"] in catalog.ROTOR_AIRCRAFT:
        expected = [p for p in manifest["phases"] if p in catalog.ROTOR_PHASES]
        identity = runtime.get("identity", {}).get("flight_aircraft", {})
        if expected and any(identity.get(key) != manifest["aircraft"] for key in ("requested", "flight", "model")):
            problems.append("rotor flight identity differs from the selected vehicle")
            coverage = "partial"
        for cycle in range(int(manifest["cycles"])):
            flown = [p["name"] for p in phase_records if p.get("cycle") == cycle and p.get("name") in catalog.ROTOR_PHASES]
            if flown != expected:
                problems.append(f"cycle {cycle} did not record the requested rotor phases in order")
                coverage = "partial"
    if manifest_valid and manifest["aircraft"] in catalog.FAMILIES["plane"]:
        loaded = any(p.get("name") in ("loading", *catalog.PILOT_PHASES) and p.get("status") == "complete" for p in phase_records)
        identity = runtime.get("identity", {}).get("flight_aircraft")
        if loaded and (not isinstance(identity, dict) or any(identity.get(key) != manifest["aircraft"] for key in ("requested", "flight", "model"))):
            problems.append("flight aircraft identity differs from the selected vehicle or is missing")
            coverage = "partial"
        if requested_manifest.get("paint") != manifest.get("paint"):
            problems.append("resolved stock paint differs from the requested paint")
            coverage = "partial"
        if "paint" in manifest and (not loaded or not isinstance(identity, dict) or identity.get("paint") != manifest["paint"]):
            problems.append("loaded stock paint was not verified")
            coverage = "partial"
    for phase in phase_records:
        if phase.get("name") in catalog.ROTOR_PHASES and phase.get("status") == "complete" and (
                not manifest_valid or not rotor_receipt_valid(phase, manifest)):
            problems.append(f"completed rotor phase lacks takeoff or hover evidence: {phase.get('id')}")
            coverage = "partial"
        if phase.get("name") in catalog.WORKOUT_PHASES and phase.get("status") == "complete" and not workout_receipt_valid(phase):
            problems.append(f"completed workout phase lacks its maneuver evidence: {phase.get('id')}")
            coverage = "partial"
        if phase.get("name") == "runway_circuit" and phase.get("status") == "complete" and not runway_receipt_valid(phase.get("pilot", {}).get("runway_circuit")):
            problems.append("completed runway circuit has no valid position-based lap receipt")
            coverage = "partial"
        if phase.get("name") in ("menu_settings", "menu_controls") and phase.get("status") == "complete":
            if phase.get("menu_screen") != phase["name"].removeprefix("menu_") or phase.get("pause_tick_invariant") is not True or phase.get("pause_state_invariant") is not True or type(phase.get("resume_to_tick_ms")) not in (float, int) or not math.isfinite(phase["resume_to_tick_ms"]):
                problems.append("completed menu phase lacks pause/return/resume evidence")
                coverage = "partial"
    watched = watch_report(directory, execution, runtime, problems) if manifest.get("watch_frames") else {"status": "not_requested"}
    if manifest.get("require_native") and requested_rendered and runtime.get("identity", {}).get("backend", {}).get("backend") != "native":
        status = runtime.get("identity", {}).get("physics")
        reason = status.get("reason") if isinstance(status, dict) else None
        cause = f" ({reason})" if isinstance(reason, str) and reason else ""
        problems.append("rendered performance workload requires actual native physics; reference fallback was observed" + cause)
    # A loss inside startup precedes any flight session (macOS can briefly move focus
    # while the window is created); the driver then requires a focused window before
    # selection, and later losses or pauses still fail.
    focus_losses = runtime.get("metrics", {}).get("focus_losses", 0)
    startup_focus_losses = sum(p["focus_losses"] for p in phase_records if isinstance(p, dict)
                               and p.get("name") == "startup" and type(p.get("focus_losses")) is int and p["focus_losses"] > 0)
    if focus_losses and (type(focus_losses) is not int or focus_losses > startup_focus_losses):
        problems.append("native focus loss observed; session equivalence requires diagnosis")
    active = [p for p in phase_records if p.get("name") in catalog.PILOT_PHASES and p.get("status") == "complete"]
    targets = []
    for phase in active:
        duration = phase.get("wall_seconds", 0)
        ratio = phase.get("sim_seconds", 0) / duration if duration else None
        available = phase["frame_statistics_status"] == "available"
        local = phase["simulation_pace"]
        worst = (local.get("worst_window") or {}).get("simulation_wall_ratio")
        fastest = (local.get("fastest_window") or {}).get("simulation_wall_ratio")
        observed_local_miss = ((worst is not None and worst < .99) or
                               (fastest is not None and fastest > 1.01))
        # A supported bad window is an observation even if the remaining phase
        # is incomplete. A positive screen requires complete window support.
        local_complete = local.get("status") == "available" and local.get("partial_windows") == 0
        local_target = False if observed_local_miss else (True if local_complete else None)
        targets.append({"phase_id": phase.get("id"), "phase_index": phase.get("index"), "pacing_target": ("screen_only" if duration < 60 else "observed") if available else "unavailable",
                        "p95_within_18ms": phase["frame_ms"]["p95"] <= 18 if available else None,
                        "p99_within_25ms": phase["frame_ms"]["p99"] <= 25 if available else None,
                        "simulation_wall_ratio": ratio, "simulation_pace_target_met": ratio is not None and 0.99 <= ratio <= 1.01,
                        "local_simulation_pace_status": local.get("status", "unavailable"),
                        "local_simulation_pace_target_met": local_target,
                        "worst_local_simulation_wall_ratio": worst,
                        "fastest_local_simulation_wall_ratio": fastest,
                        "maximum_observed_simulation_lag_seconds": local.get("maximum_lag_seconds"),
                        "local_simulation_pace_target_reason": ("observed_window_miss" if observed_local_miss else
                            "partial_tail_unscored" if local.get("partial_windows", 0) > 0 else
                            "complete_full_windows" if local_complete else "insufficient_or_invalid_local_evidence"),
                        "simulation_pace_target_scope": "exploratory 0.99–1.01 phase total and supported 1 s windows; an unscored partial tail prevents a positive local screen; no hardware or statistical qualification"})
        targets[-1]["screen_target_status"] = screen_target_status(targets[-1])
    loading = []
    for phase in phase_records:
        if phase.get("name") in ("startup", "loading"):
            loading.append(dict(phase_id=phase.get("id"), seconds=phase.get("wall_seconds"),
                                scope="internal startup to Home" if phase["name"] == "startup" else "Fly through ready/draw and benchmark binding",
                                target_seconds=5 if phase["name"] == "startup" else 2,
                                screen_target_met=phase.get("wall_seconds", math.inf) <= (5 if phase["name"] == "startup" else 2),
                                qualification="scope/repeats must match owning loading protocol"))
    resources, gpu, monitoring = hardware_report(directory, execution, manifest.get("monitor_hardware", False))
    flight_observations = []
    for phase in phase_records:
        pilot = phase.get("pilot", {})
        if phase.get("name") not in ("landing", "stop") or not pilot.get("touchdown"):
            continue
        margin = pilot.get("minimum_wheel_runway_margin_m")
        flight_observations.append(dict(phase_id=phase.get("id"), touchdown=pilot["touchdown"],
                                       contact_episodes=pilot.get("contact_episodes"),
                                       maximum_contact_sink_mps=pilot.get("maximum_contact_sink_mps"),
                                       minimum_wheel_runway_margin_m=margin,
                                       wheel_outside_runway_observed=type(margin) in (int, float) and margin < 0))
    result = dict(format="openrc-godtest-report-v1", reducer_sha256=REDUCER_SHA256, reducer_sources=REDUCER_SOURCES,
                  run_dir=str(directory), scenario=manifest["id"], aircraft=manifest["aircraft"],
                  execution=runtime.get("execution", execution.get("state", "unknown")), data="valid" if not problems else "ineligible",
                  coverage=coverage, flight=runtime.get("flight", "not_run"), rendered=rendered,
                  requested_headless=rendering["requested_headless"], rendering=rendering,
                  performance="single_run_screen" if rendered and not problems and not performance_issues and coverage == "complete" and (not monitoring["required"] or monitoring["complete"]) else "not_qualified",
                  performance_issues=performance_issues,
                  hardware_qualified=False, repeat_campaign="not_collected", issues=problems,
                  phases=phase_records, metrics=runtime.get("metrics", {}), integrity=integrity, graphics=graphics, shadows=shadows,
                  targets=targets, loading=loading, resources=resources, shutdown=shutdown,
                  flight_observations=flight_observations, frame_watch=watched,
                  physics_backend=runtime.get("identity", {}).get("backend", {}), gpu=gpu, monitoring=monitoring)
    if fireworks and not problems and coverage == "complete":
        result["fireworks"] = fireworks
    if club_track and not problems and coverage == "complete":
        pilot = next(p["pilot"] for p in phase_records if p["name"] == "club_pass")
        club = pilot["club"]
        result["club"] = dict(trajectory_samples=len(club_track), max_range_m=club["max_range_m"],
                              overhead=club["gates"][4], saturated_updates=pilot.get("saturated_updates"),
                              pilot_updates=pilot.get("pilot_updates"), captures=rendered and catalog.club_captures(manifest))
        result["club"]["visual"] = "review_required" if result["club"]["captures"] else "not_collected"
    result["frame_pacing"] = (pacing.summary(result, runtime.get("identity", {}).get("frame_phases"))
                              if pacing else {"status": "unavailable"})
    if manifest_valid and manifest.get("dynamic_resolution_source") == "rendered_frame_interval":
        cadence = _cadence_summary(manifest, result, measured_sessions)
        if graphics["status"] == "complete":
            recommended = runtime["identity"]["graphics"]["recommendation"].get("dynamic_resolution_fps")
            if type(recommended) in (int, float) and recommended in catalog.DYNAMIC_RESOLUTION_TARGETS:
                cadence["recommended_fps"] = int(recommended)
        result["frame_pacing"]["cadence"] = cadence
    note = catalog.VEHICLE_NOTES.get(manifest["aircraft"])
    if note:
        result["vehicle_note"] = note
    if write:
        write_json(directory / "report.json", result)
        vehicle_notice = f"<p><strong>{html.escape(note)}</strong> · {html.escape(manifest['aircraft'])}</p>" if note else ""
        def number(value):
            return "unavailable" if value is None else f"{value:.2f}"
        rows = "".join(f"<tr><td>{html.escape(str(p.get('name')))}</td><td>{html.escape(str(p.get('status')))}</td><td>{p.get('wall_seconds', 0):.3f}</td><td>{number(p.get('frame_ms', {}).get('p95'))}</td><td>{number(p.get('frame_ms', {}).get('p99'))}</td><td>{number(p.get('pacing', {}).get('fps_mean'))}</td><td>{number(p.get('hitches', {}).get('16.667', {}).get('slow_time_percent'))}</td><td>{p.get('hitches', {}).get('16.667', {}).get('max_consecutive', 'unavailable')}</td><td>{html.escape(str(p.get('reason', '')))}</td></tr>" for p in phase_records)
        document = f"""<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content='width=device-width'><title>OpenRC GOD TEST</title><style>body{{font:16px system-ui;margin:3em;max-width:90em;background:#10171d;color:#e6eef5}}table{{border-collapse:collapse;width:100%}}td,th{{padding:.6em;border-bottom:1px solid #43515d;text-align:left}}code{{color:#9ed7cb}}li{{margin:.4em 0}}</style><h1>OpenRC GOD TEST · {html.escape(manifest['id'])}</h1>{vehicle_notice}<p>Execution: {html.escape(str(result['execution']))} · Data: {result['data']} · Coverage: {html.escape(str(coverage))} · Flight: {html.escape(str(result['flight']))}</p><p>{'Rendered' if rendered else 'Headless / drawing unqualified'} · Single instrumented run. Hardware qualification and physical validation remain separate.</p><ul>{''.join('<li>'+html.escape(issue)+'</li>' for issue in problems)}</ul>{frame_pacing.section(result["frame_pacing"])}<table><thead><tr><th>Phase</th><th>Status</th><th>Wall s</th><th>p95 ms</th><th>p99 ms</th><th>Mean callback FPS</th><th>Slow wall % (&gt;16.667 ms)</th><th>Max slow run (frames)</th><th>Reason</th></tr></thead><tbody>{rows}</tbody></table><p>Raw evidence is retained beside this report. GPU counters are not display presentation times. Short phase percentiles are exploratory. FPS and slow-wall share use the sum of intervals assigned at their end to each phase, which differs from event-bounded phase duration. Threshold runs stop at phase changes; edge runs may be clipped. Detailed 16.667/33.333/50/100 ms observations are in report.json. These fixed thresholds are distinct from the debug bridge target plus tolerance.</p></html>"""
        if shadows.get("samples"):
            table = "".join("<tr>" + "".join(f"<td>{html.escape(str(value))}</td>" for value in
                    (s["phase"], s["technique"], s["quality"], s["distance_m"], s["softness"], s["aircraft_cue"],
                     s["cloud_shadows"], s["fitter"] or "–", s["depth_projectors"],
                     s["native_projectors"], s["field_maps"])) + "</tr>" for s in shadows["samples"])
            section = ("<h2>Shadows</h2><p>Overrides: " + html.escape(json.dumps(shadows["overrides"])) +
                       "</p><p>Installed at phase end. Fitter availability and map counts do not prove visible shadows.</p>"
                       "<table><tr><th>Phase</th><th>Technique</th><th>Quality</th><th>Range (m)</th>"
                       "<th>Softness</th><th>Cue</th><th>Clouds</th><th>Fitter</th>"
                       "<th>Depth projectors</th><th>Using C++</th><th>Club base maps</th></tr>" + table + "</table>")
            document = document.replace("</html>", section + "</html>")
        hover_rows = []
        for phase in phase_records:
            if (manifest_valid and phase.get("name") == "rotor_hover" and phase.get("status") == "complete"
                    and rotor_receipt_valid(phase, manifest)):
                p = phase["pilot"]
                hover_rows.append(f"<tr><td>{html.escape(str(phase.get('id')))}</td>"
                                  f"<td>{p['inside_hover_ticks'] / 240:.2f}</td>"
                                  f"<td>{p['hover_window_min_agl_m']:.2f}–{p['hover_window_max_agl_m']:.2f}</td>"
                                  f"<td>{p['hover_window_max_horizontal_m']:.2f}</td>"
                                  f"<td>{p['hover_window_max_speed_mps']:.2f}</td></tr>")
        if hover_rows:
            section = ("<h2>Hover measurements</h2><table><tr><th>Phase</th><th>Hold (sim s)</th>"
                       "<th>Height above ground (m)</th><th>Maximum drift (m)</th><th>Maximum speed (m/s)</th>"
                       "</tr>" + "".join(hover_rows) + "</table><p><a href='trajectory.csv'>Sampled trajectory</a></p>")
            document = document.replace("</html>", section + "</html>")
        if "club" in result:
            points = " ".join(f"{e:.2f},{-n:.2f}" for _, (n, e, _) in club_track)
            photos = "on" if result["club"]["captures"] else "off"
            route = (f'<h2>Club pass · north up</h2><p>JPEG captures {photos}</p><svg width="480" viewBox="-235 -120 470 270">'
                     f'<polyline fill="none" stroke="#168998" stroke-width="2" points="{points}"/>'
                     '<circle r="3"/><text x="7" y="3">Pilot</text>'
                     '<circle cy="22" r="4" fill="#d35"/><text x="7" y="27">Pavilion</text></svg>'
                     '<p><a href="trajectory.csv">Sampled trajectory</a></p>')
            document = document.replace("</html>", route + "</html>")
        if result.get("club", {}).get("visual") == "review_required":
            images = "".join(f'<a href="club-{shot}.jpg"><img width="32%" src="club-{shot}.jpg" alt="{shot}"></a>'
                             for shot in SHOTS)
            document = document.replace("</html>", "<h2>Club pass · review required</h2>" + images + "</html>")
        if "fireworks" in result:
            fx = result["fireworks"]
            details = (f'<h2>Toy fireworks · {html.escape(manifest["aircraft"])} · {fx["vfx"]}</h2><p>{fx["loadout"]} · {fx["launches"]} launches · '
                       f'{fx["impacts"]} impacts ({", ".join(fx["surfaces"])}) · {fx["confetti_per_impact"]} pieces per impact. '
                       f'Displays and voices cleared by tick {fx["cleared_tick"]}. '
                       'Launch and pop streams observed with Master muted.</p>')
            if fx["images"]:
                details += "<h3>Launch and impact · review required</h3>"
                for filename in sorted(fx["images"], key=lambda name: (name.split("-")[1], "impact" in name)):
                    details += f'<a href="{filename}"><img width="48%" src="{filename}" alt="{filename}"></a>'
            document = document.replace("</html>", details + "</html>")
        activity_rows = []
        if not problems and coverage == "complete":
            for phase in phase_records:
                if phase.get("name") not in catalog.ACTIVITY_PHASES or phase.get("status") != "complete":
                    continue
                pilot = phase["pilot"]
                outcome = (f"Braked to {pilot['speed_mps']:.2f} m/s" if phase["name"] == "car_drive"
                           else f"{pilot['gates']} gates, {boat_energy_label(pilot)}" if phase["name"] == "boat_oval"
                           else f"Rose {pilot['max_rise_m']:.2f} m, stayed on the water" if phase["name"] == "floatplane_taxi"
                           else f"Minimum clearance {pilot['min_agl_m']:.2f} m")
                if phase["name"] == "car_drive" and pilot.get("profile") == DRIVE_PROFILE:
                    outcome += (f" from {pilot['brake_entry_mps']:.2f} m/s over {pilot['braking_distance_m']:.3f} m, "
                                f"held {(pilot['stopped_ticks'] - 1) / 240:.2f} s")
                if "maneuver" in pilot and phase["name"] == "car_drive":
                    route = pilot["maneuver"]
                    outcome += (f", airborne {(route['landing_tick'] - route['launch_tick']) / 240:.2f} s, "
                                f"damage {html.escape(phase['damage_stage_end'])}")
                activity_rows.append(f"<tr><td>{html.escape(str(phase['id']))}</td>"
                                     f"<td>{pilot['motion_ticks'] / 240:.2f}</td>"
                                     f"<td>{pilot['forward_displacement_m']:.2f}</td>"
                                     f"<td>{pilot['peak_speed_mps']:.2f}</td><td>{outcome}</td></tr>")
        if activity_rows:
            section = ("<h2>Activity movement</h2><table><tr><th>Phase</th><th>Moving time (sim s)</th>"
                       "<th>Forward displacement (m)</th><th>Peak horizontal speed (m/s)</th><th>Outcome</th></tr>"
                       + "".join(activity_rows) + "</table><p><a href='trajectory.csv'>Sampled trajectory</a></p>")
            document = document.replace("</html>", section + "</html>")
        flight_notes = "".join(f"<li>{html.escape(str(item['phase_id']))}: wheel contact outside the runway rectangle was observed (minimum margin {item['minimum_wheel_runway_margin_m']:.2f} m). Collection and stopping coverage do not establish a successful runway landing.</li>" for item in flight_observations if item["wheel_outside_runway_observed"])
        if flight_notes:
            document = document.replace("<table>", "<ul>" + flight_notes + "</ul><table>", 1)
        target_rows = "".join("<tr>" + "".join("<td>" + html.escape(str(value)) + "</td>" for value in (
            target["phase_id"], target["screen_target_status"], number(target["simulation_wall_ratio"]),
            number(target["worst_local_simulation_wall_ratio"]), number(target["fastest_local_simulation_wall_ratio"]),
            number(target["maximum_observed_simulation_lag_seconds"]), target["local_simulation_pace_status"])) + "</tr>"
            for target in targets)
        if target_rows:
            target_section = ("<h2>Simulation pace and screen targets</h2><table><thead><tr><th>Phase</th><th>Screen targets</th>"
                "<th>Total sim / wall</th><th>Worst 1 s sim / wall</th><th>Fastest 1 s sim / wall</th><th>Max observed lag s</th>"
                "<th>Local pace evidence</th></tr></thead><tbody>" + target_rows + "</tbody></table>"
                "<p>Screen targets combine p95 ≤18 ms, p99 ≤25 ms and simulation / wall ratios of 0.99–1.01. "
                "A missed supported window remains visible even when phase-wide averages recover. Missing channels, holds, "
                "unsupported windows, an unscored partial tail or excessive exclusions cannot produce a positive local screen. Ratios are callback "
                "observations; short maneuvers are exploratory, and no statistical or hardware qualification is implied. "
                "Raw window support, partial tails and clock issues are retained in report.json.</p>")
            document = document.replace("</html>", target_section + "</html>")
        if manifest.get("watch_frames"):
            summary = watched.get("overall", {})
            watch_section = f"<h2>Stutters and FPS drops</h2><p>Watcher: {html.escape(watched['status'])}. Relative stutter frames: {summary.get('relative_stutter_frames', 'unavailable')}; stalls: {summary.get('stall_frames', 'unavailable')}; incidents: {len(watched.get('incidents', []))}; freezes: {len(watched.get('hangs', []))}.</p><p>1% low: {number(summary.get('fps_1pct_low'))} FPS; 0.1% low: {number(summary.get('fps_01pct_low'))} FPS. <a href='frame-watch/report.html'>Open the original stutter report and incident evidence</a>.</p><p>Watching begins after the Home arming barrier; earlier startup is covered only by GOD TEST. Bridge route statistics combine flight and its menu overlays. Incident triggers in report.json are associated with the GOD TEST phase at interval end. Short-tail and detector warmup limits remain in the original report.</p>"
            document = document.replace("</html>", watch_section + "</html>")
        if monitoring["required"] or execution.get("resource_sampling"):
            hardware_section = f"<h2>CPU, GPU and memory</h2><p>Monitoring complete: {monitoring['complete']}. Process CPU mean: {number(resources.get('cpu_percent_mean'))}% of one logical CPU. Process RSS peak: {number(resources.get('rss_peak_bytes') / 1048576 if resources.get('rss_peak_bytes') is not None else None)} MiB. GPU utilization: {html.escape(str(gpu.get('status')))}.</p><ul>{''.join('<li>'+html.escape(issue)+'</li>' for issue in monitoring['issues'])}</ul><p><a href='resources.json'>Process samples</a> · <a href='gpu.json'>Per-device GPU samples</a>. Measurements begin after bridge readiness. GPU activity includes other processes; the sampled device is not automatically identified as the renderer. Missing counters remain unavailable.</p>"
            document = document.replace("</html>", hardware_section + "</html>")
        (directory / "report.html").write_text(document, encoding="utf-8")
    return result


def compare(baseline: Path, candidate: Path, phase_name: str | None = None, *, vary_shadows: bool = False) -> dict:
    paths = [baseline.resolve(), candidate.resolve()]
    reports = [report(path, write=False) for path in paths]
    manifests = [read_json(path / "manifest.resolved.json") for path in paths]
    runtimes = [read_json(path / "runtime.json") for path in paths]
    executions = [read_json(path / "execution.json") for path in paths]
    reasons = []
    for role, result in zip(("baseline", "candidate"), reports):
        if result["data"] != "valid": reasons.append(f"{role}: ineligible artifacts")
        if result.get("fireworks", {}).get("visual") == "review_required":
            reasons.append(f"{role}: firework captures preclude timing comparisons")
        if result.get("club", {}).get("visual") == "review_required":
            reasons.append(f"{role}: club captures preclude timing comparisons")
        if not result["rendered"]: reasons.append(f"{role}: rendered performance not established")
        if not phase_name and result["coverage"] != "complete": reasons.append(f"{role}: incomplete coverage")
    ignored = {"output_dir", "isolated_user_dir", "isolated_project_name"}
    varied = {k: [m.get(k) for m in manifests] for k in catalog.SHADOW_CHOICES
              if vary_shadows and manifests[0].get(k) != manifests[1].get(k)}
    host_check = "not_requested"
    if vary_shadows:
        ignored.update(varied)
        hosts = [execution.get("host_identity") for execution in executions]
        host_check = "unavailable"
        if all(isinstance(host, dict) and _sha256(host.get("host_sha256")) and _sha256(host.get("boot_sha256"))
               for host in hosts):
            host_check = "matched" if hosts[0] == hosts[1] else "different"
            if host_check == "different":
                reasons.append("host or boot differs")
        if not varied:
            reasons.append("no shadow override differs")
        if any(r.get("shadows", {}).get("status") != "observed" for r in reports):
            reasons.append("shadow evidence unavailable")
        try:
            snapshots = [read_json(path / "snapshot.json") for path in paths]
            for snapshot in snapshots:
                check_receipt_digests(snapshot)
            if any(snapshots[0][k] != snapshots[1][k] for k in ("source_digest", "imported_digest")):
                reasons.append("frozen source or imports differ")
        except (OSError, ValueError):
            reasons.append("unverified frozen source or imports")
        displays = [rt.get("identity", {}).get("effective_display") for rt in runtimes]
        if not all(isinstance(d, dict) for d in displays):
            reasons.append("display evidence unavailable")
        else:
            left, right = ({k: v for k, v in d.items() if k not in varied} for d in displays)
            if left != right:
                reasons.append("other display settings differ")
    if {k: v for k, v in manifests[0].items() if k not in ignored} != {k: v for k, v in manifests[1].items() if k not in ignored}:
        reasons.append("requested workload differs")
    for key in ("actual_resolution", "viewport_size", "selection", "backend", "rc_track", "scenery_sha256", "field", "pilot", "camera", "effective_weather", "effective_lighting", "effective_sky", "graphics"):
        values = [rt.get("identity", {}).get(key) for rt in runtimes]
        if key == "graphics" and varied:
            # Preserve the original recommendation, policy inputs and all unvaried settings.
            values = copy.deepcopy(values)
            for value in values:
                if isinstance(value, dict):
                    for section in ("overrides", "skipped", "expected", "readback", "applied"):
                        if isinstance(value.get(section), dict):
                            for option in varied:
                                value[section].pop(option, None)
        if values[0] != values[1]:
            reasons.append(f"effective {key} differs")
    hardware_keys = ("cpu_model", "adapter_name", "adapter_vendor", "adapter_api_version", "os_name", "os_version", "rendering_method", "rendering_driver", "vsync_mode", "max_fps", "reconstruction_at_start")
    for key in hardware_keys:
        values = [runtime.get("identity", {}).get("diagnostics", {}).get(key) for runtime in runtimes]
        if values[0] != values[1] or values[0] is None:
            reasons.append(f"hardware/render identity unavailable or different: {key}")
    if not executions[0].get("engine_files") or executions[0].get("engine_files") != executions[1].get("engine_files"):
        reasons.append("engine executable identity differs or is unavailable")
    if executions[0].get("resource_sampling") != executions[1].get("resource_sampling"):
        reasons.append("external observer configuration differs")
    selected = [[p for p in result["phases"] if p.get("requested") and (phase_name is None or p["name"] == phase_name)] for result in reports]
    if any(not rows for rows in selected): reasons.append("requested comparison phase is absent")
    if any(p["status"] != "complete" for rows in selected for p in rows): reasons.append("selected phase coverage is incomplete")
    if [[(p["name"], p["cycle"]) for p in rows] for rows in selected][0] != [[(p["name"], p["cycle"]) for p in rows] for rows in selected][1]:
        reasons.append("selected phase layout differs")
    if vary_shadows and not reasons:
        for left, right in zip(*selected):
            policies = [p.get("shadows", {}).get("effective") for p in (left, right)]
            if not all(policies):
                reasons.append("selected phase lacks shadow evidence")
            elif policies[0] == policies[1]:
                reasons.append("selected phase has identical effective shadow policies")
    # Keep adaptive routes outside qualified changes. A named maneuver may
    # still supply descriptive observations if every other gate passed.
    exploratory = not reasons and vary_shadows and phase_name in catalog.PILOT_PHASES
    if phase_name not in ("startup", "loading", "selection", "pause", "home"):
        reasons.append("adaptive whole-flight geometric equivalence has not been qualified; select a transition phase")
    changes, observations = [], []
    if not reasons or exploratory:
        for left, right in zip(*selected):
            delta = {}
            for key in ("p50", "p95", "p99", "max"):
                a, b = left["frame_ms"][key], right["frame_ms"][key]
                delta[key] = {"baseline_ms": a, "candidate_ms": b, "delta_ms": b-a, "change_pct": (b/a-1)*100 if a else None}
            row = dict(phase=left["name"], cycle=left["cycle"], frames=delta,
                       baseline_wall_s=left["wall_seconds"], candidate_wall_s=right["wall_seconds"])
            if vary_shadows:
                row["shadows"] = [p["shadows"] for p in (left, right)]
            (observations if exploratory else changes).append(row)
    return dict(format="openrc-godtest-comparison-v1", eligible=not reasons, reasons=reasons, changes=changes,
                shadow_changes=varied, host_check=host_check, exploratory_observations=observations,
                confidence="single_pair_screen_only", regression_verdict="inconclusive_without_repeated_pairs")
