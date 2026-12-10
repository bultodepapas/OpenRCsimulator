"""Validate event-bounded artifacts and compare only eligible workload segments."""
from __future__ import annotations

import hashlib
import html
import json
import math
from pathlib import Path
import statistics
from collections import defaultdict
import heapq
import catalog

from runner import read_json, write_json
from resource_coverage import (validate_resource_timing, validate_resource_required_fields,
                               validate_resource_owner_clock)
from pace_windows import PaceWindowAccumulator
from render_evidence import RenderAccumulator, validate_rendering
from gpu_coverage import validate_gpu_timing
from graphics_evidence import validate_graphics
from activity_evidence import activity_problems
from course_evidence import evaluate as evaluate_course

REDUCER_SOURCES = {name: hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
                   for name in ("analysis.py", "catalog.py", "runner.py", "resource_coverage.py",
                                "gpu_coverage.py", "pace_windows.py", "render_evidence.py", "graphics_evidence.py",
                                "activity_evidence.py", "course_catalog.py", "course_evidence.py")}
REDUCER_SHA256 = hashlib.sha256(json.dumps(REDUCER_SOURCES, sort_keys=True).encode()).hexdigest()


def _dynamic_resolution_problem(phase: dict, manifest: dict) -> str:
    trace = phase.get("dynamic_resolution")
    if not isinstance(trace, list) or not trace:
        return "missing controller observations"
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


def validate_stream(directory: Path, frames: dict, *, on_chunk=None) -> dict:
    """Optional readers see provisional chunks. Discard them on any validation failure."""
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
    sample_bounds = {}
    phase_hitches = defaultdict(lambda: {str(limit): dict(frames=0, consecutive=0, max_consecutive=0,
        excess_ms=0.0, slow_time_ms=0.0, runs=0, consecutive_ms=0.0, max_run_ms=0.0)
        for limit in (16.667, 33.333, 50, 100)})
    phase_final_counters = {}
    previous_phase = None
    slowest = []
    simulation_pace = PaceWindowAccumulator()
    simulation_pace_error = None
    rendering = RenderAccumulator()
    with path.open("rb") as source:
        for line in iter(lambda: source.readline(8 * 1024 * 1024 + 1), b""):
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
                key = str(int(phase_index))
                phase_samples[key].append(wall)
                if key not in sample_bounds:
                    sample_bounds[key] = {"first_end_usec": ends[offset]}
                sample_bounds[key]["last_end_usec"] = ends[offset]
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
        phase_pacing[index] = {"frames": len(values), "sample_wall_ms": elapsed_ms, **sample_bounds[index],
                               "fps_mean": len(values) * 1000 / elapsed_ms,
                               "assignment": "phase_index at interval end; denominator is assigned wall time"}
        for stats in phase_hitches[index].values():
            stats["slow_time_percent"] = 100 * stats["slow_time_ms"] / elapsed_ms
            stats["over_budget_percent"] = 100 * stats["frames"] / len(values)
        values.sort()
        for suffix, fraction in (("1pct", .01), ("01pct", .001)):
            tail = max(1, math.floor(len(values) * fraction))
            phase_pacing[index][f"fps_{suffix}_low"] = tail * 1_000_000 / sum(values[-tail:])
            phase_pacing[index][f"low_{suffix}_frames"] = tail
            phase_pacing[index][f"low_{suffix}_status"] = "available" if len(values) >= round(1/fraction) else "short_sample"
        phase_pacing[index]["low_method"] = "reciprocal of mean slowest tail; floor(N*fraction), at least one sample"
        phase_stats[index] = {name: values[max(0, math.ceil(q*len(values))-1)] / 1000 for name, q in (("p50", .5), ("p95", .95), ("p99", .99), ("max", 1))}
    return {"valid": True, "frames": count, "chunks": chunks, "phase_stats": phase_stats,
            "stream_sha256": digest.hexdigest(), "stream_file": filename,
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
        if not _sha256(receipt.get("report_sha256")):
            raise ValueError("frame watcher artifact hash differs from its execution receipt")
        value = read_json(path, expected_sha256=receipt["report_sha256"])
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


def _gpu_sensor_stats(devices: list[dict], name: str) -> dict:
    """Reduce one normalized v1 channel. Legacy captures can lack optional sensors."""
    readings, states = [], defaultdict(int)
    lower = -273.15 if name == "temperature_c" else 0
    upper = 100 if name.endswith("_pct") else (2**63 - 1 if name.endswith("_bytes") else 1e9)
    for device in devices:
        reading = device["metrics"].get(name)
        state = device["metric_status"].get(name, "missing")
        if (state == "available" and type(reading) in (int, float) and lower <= reading <= upper
                and (not name.endswith("_bytes") or type(reading) is int)):
            readings.append(reading)
        elif reading is not None or state not in ("unsupported", "permission_denied", "error", "missing"):
            state = "invalid"
        states[state] += 1
    return {"count": len(readings), "min": min(readings, default=None), "max": max(readings, default=None),
            "mean": statistics.mean(readings) if readings else None, "status_counts": dict(states)}


def _verify_gpu_samples(value: dict, execution: dict) -> dict:
    """Verify required utilization and rebuild display metrics from the individual polls."""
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
                entry = observed.setdefault(key, {"identity": identity, "backend": backend.get("backend"), "devices": []})
                if entry["identity"] != identity or entry["backend"] != backend.get("backend"):
                    raise ValueError("GPU device identity changed during observation")
                entry["devices"].append(device)
    if max(0, stop - previous_end) > gap_limit:
        raise ValueError("GPU observation stopped before the owned run ended")
    summary = value.get("summary_by_device", {})
    if not observed or not isinstance(summary, dict) or set(summary) != set(observed):
        raise ValueError("GPU summary does not match observed devices")
    rebuilt = {}
    for key, item in observed.items():
        devices, recorded = item["devices"], summary[key]
        stats = recorded.get("metrics", {}).get("gpu_utilization_pct", {})
        expected = _gpu_sensor_stats(devices, "gpu_utilization_pct")
        if (len(devices) != len(samples) or recorded.get("samples") != len(devices) or stats.get("count") != len(devices)
                or recorded.get("identity") != item["identity"] or recorded.get("backend") != item["backend"]
                or any(type(stats.get(k)) not in (int, float) or not math.isfinite(stats[k])
                       or not math.isclose(stats[k], expected[k], rel_tol=1e-9, abs_tol=1e-9) for k in ("min", "max", "mean"))):
            raise ValueError("GPU summary or per-device coverage differs from raw utilization")
        metrics = {"gpu_utilization_pct": expected}
        for name in ("memory_utilization_pct", "graphics_clock_mhz", "memory_clock_mhz", "temperature_c",
                     "power_w", "memory_used_bytes", "memory_total_bytes", "memory_allocated_bytes",
                     "renderer_utilization_pct", "tiler_utilization_pct"):
            metrics[name] = _gpu_sensor_stats(devices, name)
        rebuilt[key] = {"identity": item["identity"], "backend": item["backend"],
                        "samples": len(devices), "metrics": metrics}
    return rebuilt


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


def _resource_metrics(value: dict) -> dict:
    """Rebuild sampled intervals from raw counters. A process can occupy several cores."""
    samples = value["samples"]
    cpu_keys = ("cpu_user_seconds", "cpu_system_seconds")
    required = ("elapsed_seconds", *cpu_keys, "rss_bytes")
    for row in samples:
        if not isinstance(row, dict) or any(type(row.get(k)) not in (int, float) or
                not math.isfinite(row[k]) or row[k] < 0 for k in required):
            raise ValueError("process resource counters are missing or invalid")
    peak = peak_window = None
    for first, last in zip(samples, samples[1:]):
        seconds = last["elapsed_seconds"] - first["elapsed_seconds"]
        if seconds <= 0 or any(last[k] < first[k] for k in cpu_keys):
            raise ValueError("process resource clock/counters decreased")
        percent = 100 * sum(last[k] - first[k] for k in cpu_keys) / seconds
        if not math.isfinite(percent):
            raise ValueError("derived process resource metrics are not finite")
        if peak is None or percent > peak:
            peak, peak_window = percent, seconds
    elapsed = samples[-1]["elapsed_seconds"] - samples[0]["elapsed_seconds"]
    cpu_seconds = sum(samples[-1][k] - samples[0][k] for k in cpu_keys)
    mean = 100 * cpu_seconds / elapsed
    if not math.isfinite(mean):
        raise ValueError("derived process resource metrics are not finite")

    def counters(key):
        # Never bridge a disabled, missing or denied observation with the summary.
        if any(not isinstance(row.get("field_status"), dict) or row["field_status"].get(key) != "ok"
               or type(row.get(key)) is not int or not 0 <= row[key] < 2**64 for row in samples):
            return []
        return [row[key] for row in samples]

    summary = value.get("summary")
    resets = summary.get("counter_resets", []) if isinstance(summary, dict) else []
    if (not isinstance(resets, list) or any(k in resets for k in cpu_keys)
            or any(not isinstance(row.get("field_status"), dict)
                   or any(row["field_status"].get(k) != "ok" for k in cpu_keys) for row in samples)):
        peak = peak_window = mean = cpu_seconds = None
    rss = counters("rss_bytes")
    io = {}
    for key in ("io_read_bytes", "io_write_bytes", "io_read_count", "io_write_count"):
        values = counters(key)
        io[key] = (values[-1] - values[0] if values and isinstance(resets, list) and key not in resets
                   and all(a <= b for a, b in zip(values, values[1:])) else None)
    return {"sampled_wall_seconds": elapsed, "cpu_seconds": cpu_seconds,
            "cpu_percent_mean": mean, "cpu_percent_peak": peak, "cpu_peak_window_seconds": peak_window,
            "rss_peak_bytes": max(rss, default=None),
            "rss_delta_bytes": rss[-1] - rss[0] if rss else None,
            "threads_peak": max(counters("num_threads"), default=None) if value.get("include_threads") is True else None,
            "virtual_memory_available_min_bytes": min(counters("virtual_memory_available_bytes"), default=None),
            "swap_used_peak_bytes": max(counters("swap_used_bytes"), default=None),
            "io_counter_deltas": io,
            "io_scope": "direct process counters where available, physical disk traffic unverified",
            "memory_scope": "RSS belongs to the process, available memory and swap are system-wide"}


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
            if (required or expected is not None) and not _sha256(expected):
                raise ValueError(f"{key} artifact does not match its execution receipt")
            value = read_json(path, 128 * 1024 * 1024 if key == "gpu" else 32 * 1024 * 1024,
                              expected_sha256=expected)
            if key == "gpu":
                if value.get("format") != "openrc-godtest-gpu-v1":
                    raise ValueError("unsupported GPU sample format")
                gpu = {k: v for k, v in value.items() if k not in ("samples", "summary_by_device")}
                gpu["summary_by_device"] = {}
                gpu["reported_timing_coverage"] = gpu.get("timing_coverage")
                gpu["timing_coverage"] = validate_gpu_timing(value, execution)
                gpu["path"] = filename
                gpu["correlation"] = "whole-device observations; renderer-device binding and frame causation are not established"
                if value.get("status") != "available" or value.get("thread_alive"):
                    issues.append("GPU utilization sampling is " + str(value.get("status", "unavailable")))
                else:
                    gpu["summary_by_device"] = _verify_gpu_samples(value, execution)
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
            resources = {"status": value.get("measurement_status", "unknown"), "path": filename,
                "identity": value.get("identity_status"), "pid": value.get("pid"),
                "coverage": value.get("required_coverage"), "timing_coverage": timing,
                "field_coverage": field_coverage, "owner_clock": owner_clock, "samples": len(samples),
                **_resource_metrics(value),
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


def _usec(value) -> bool:
    return type(value) is int and 0 <= value < 2**63


def _transition_seconds(phase: dict) -> float | None:
    """Event boundaries define duration. Assigned frame intervals can cross those boundaries."""
    start, end, wall = (phase.get(key) for key in ("start_usec", "end_usec", "wall_seconds"))
    if not _usec(start) or not _usec(end) or start >= end or type(wall) not in (float, int):
        return None
    seconds = (end - start) / 1_000_000
    if not 0 < wall <= 2**63 or not math.isclose(wall, seconds, rel_tol=0, abs_tol=0.0000005):
        return None
    samples = phase.get("pacing", {})
    if not start <= samples.get("first_end_usec", -1) <= samples.get("last_end_usec", -1) <= end:
        return None
    return seconds


_LOADING_EVENTS = ("phase_start", "fly_requested", "flight_ready", "flight_interactive",
                   "flight_draw_observed", "phase_end")
_READY_DRAWS = ("drone_ready_draw_observed", "activity_ready_draw_observed")


def _loading_events(directory: Path, digest: str) -> dict:
    """An environment phase can launch another flight. Keep only explicit loading phases."""
    path = directory / "events.jsonl"
    limit = 64 * 1024 * 1024
    if not _sha256(digest) or path.is_symlink() or not path.is_file() or path.stat().st_size > limit:
        raise ValueError("invalid loading event file or receipt")
    hashed = hashlib.sha256()
    previous = size = 0
    by_cycle = defaultdict(list)
    with path.open("rb") as handle:
        for count, line in enumerate(iter(lambda: handle.readline(8 * 1024 * 1024 + 1), b""), 1):
            size += len(line)
            if size > limit or count > 20_000 or len(line) > 8 * 1024 * 1024:
                raise ValueError("event stream exceeds bounds")
            hashed.update(line)
            item = json.loads(line)
            if not isinstance(item, dict) or not _usec(item.get("monotonic_usec")) or item["monotonic_usec"] < previous:
                raise ValueError("invalid event clock or order")
            previous = item["monotonic_usec"]
            if item.get("phase") != "loading" or item.get("event") not in _LOADING_EVENTS + _READY_DRAWS:
                continue
            cycle = item.get("cycle")
            if type(cycle) is not int or not 0 <= cycle < 50 or not isinstance(item.get("data"), dict):
                raise ValueError("invalid loading event cycle or data")
            if len(by_cycle[cycle]) >= len(_LOADING_EVENTS) + 1:
                raise ValueError("duplicate loading events")
            by_cycle[cycle].append(item)
    if hashed.hexdigest() != digest:
        raise ValueError("events.jsonl differs from execution receipt")
    return by_cycle


def _product_loading(events: list, phase: dict, manifest: dict) -> dict:
    ready_draw = None
    if len(events) == len(_LOADING_EVENTS) + 1:
        ready_draw = events[3]
        aircraft = manifest["aircraft"]
        expected = _READY_DRAWS[0] if aircraft == catalog.DRONE else _READY_DRAWS[1]
        if (aircraft not in (*catalog.CARS, catalog.AIRSHIP, catalog.DRONE)
                or ready_draw["event"] != expected or not _usec(ready_draw["data"].get("drawn"))
                or ready_draw["data"]["drawn"] < 2):
            raise ValueError("unexpected Ready draw observation")
        events = events[:3] + events[4:]
    if tuple(item["event"] for item in events) != _LOADING_EVENTS:
        raise ValueError("loading events missing, repeated or out of order")
    opened, request, ready, interactive, draw, closed = events
    if (opened["data"].get("id") != phase["id"] or opened["data"].get("name") != "loading"
            or opened["data"].get("requested") is not phase["requested"]
            or any(closed["data"].get(key) != phase[key] for key in
                   ("id", "index", "name", "cycle", "status", "start_usec", "end_usec"))
            or not phase["start_usec"] <= opened["monotonic_usec"] <= draw["monotonic_usec"]
            <= phase["end_usec"] <= closed["monotonic_usec"]):
        raise ValueError("loading event boundaries disagree with the runtime phase")
    handoff = {"fly_to_ready_usec": ready["monotonic_usec"] - request["monotonic_usec"],
               "ready_to_interactive_usec": interactive["monotonic_usec"] - ready["monotonic_usec"],
               "interactive_to_draw_callback_usec": draw["monotonic_usec"] - interactive["monotonic_usec"]}
    if ready_draw:
        handoff.update(ready_to_menu_draw_usec=ready_draw["monotonic_usec"] - ready["monotonic_usec"],
                       menu_draw_to_interactive_usec=interactive["monotonic_usec"] - ready_draw["monotonic_usec"])
    if "loading" not in ready["data"]:
        return {"status": "unavailable", "reason": "route did not emit a product stage receipt", **handoff}
    data = ready["data"]["loading"]
    if (not isinstance(data, dict) or data.get("status") != "ready"
            or data.get("aircraft") != manifest.get("aircraft") or data.get("landscape") != manifest.get("landscape")
            or any(not _usec(data.get(key)) for key in ("accepted_usec", "feedback_usec", "total_usec"))
            or ("scene_prefetch_adopted" in data and type(data["scene_prefetch_adopted"]) is not bool)
            or data.get("scene_load_fallback") not in (None, "thread_start_failed")):
        raise ValueError("invalid product loading identity, status or timing")
    accepted, total, feedback = data["accepted_usec"], data["total_usec"], data["feedback_usec"]
    rows = data.get("phases")
    if (not request["monotonic_usec"] <= accepted < accepted + total <= ready["monotonic_usec"]
            or not isinstance(rows, list) or not 1 <= len(rows) <= 512):
        raise ValueError("product loading lies outside Fly to Ready or has an invalid stage count")
    stages = []
    cursor = None
    for row in rows:
        if (not isinstance(row, dict) or not isinstance(row.get("stage"), str)
                or not 1 <= len(row["stage"]) <= 256 or not row["stage"].strip() or not row["stage"].isprintable()
                or any(not _usec(row.get(key)) for key in ("started_usec", "checkpoint_wait_usec", "work_usec"))):
            raise ValueError("invalid product loading stage")
        start, wait = row["started_usec"], row["checkpoint_wait_usec"]
        if cursor is None:
            if not accepted <= start <= accepted + feedback <= start + wait:
                raise ValueError("first feedback lies outside the first loading checkpoint")
        elif start != cursor:
            raise ValueError("product loading stages overlap or have a gap")
        cursor = start + wait + row["work_usec"]
        stages.append({key: row[key] for key in ("stage", "started_usec", "checkpoint_wait_usec", "work_usec")})
    if cursor != accepted + total:
        raise ValueError("product loading stages do not close at the total duration")
    return {"status": "available", "stages": stages, "total_usec": total, "feedback_usec": feedback,
            "pre_stage_usec": stages[0]["started_usec"] - accepted,
            "work_usec": sum(row["work_usec"] for row in stages),
            "checkpoint_wait_usec": sum(row["checkpoint_wait_usec"] for row in stages),
            "scene_prefetch_adopted": data.get("scene_prefetch_adopted"),
            "scene_load_fallback": data.get("scene_load_fallback"), **handoff}


def _loading_report(directory, execution, manifest, phases, eligible):
    events = None
    missing = {"status": "unavailable", "reason": "no execution receipt for events.jsonl"}
    if eligible and "events_sha256" in execution and any(p.get("name") == "loading" for p in phases):
        try:
            events = _loading_events(directory, execution["events_sha256"])
        except (OSError, ValueError, RecursionError) as error:
            missing = {"status": "invalid", "reason": str(error)}
    rows = []
    for phase in phases:
        name = phase.get("name")
        if name not in ("startup", "loading"):
            continue
        seconds = _transition_seconds(phase)
        target = 5 if name == "startup" else 2
        observed = (phase.get("requested") is True and phase.get("status") == "complete"
                    and seconds is not None and eligible)
        product = {"status": "unavailable", "reason": "no eligible product loading phase"}
        if name == "loading" and observed:
            try:
                product = missing if events is None else _product_loading(events.get(phase["cycle"], []), phase, manifest)
            except (KeyError, TypeError, ValueError) as error:
                product = {"status": "invalid", "reason": str(error)}
        rows.append(dict(phase_id=phase.get("id"), cycle=phase.get("cycle"), name=name, seconds=seconds,
                         scope="internal startup to Home" if name == "startup" else "Fly through pilot binding and next draw callback",
                         target_seconds=target, screen_target_met=seconds <= target if observed else None,
                         qualification="scope/repeats must match owning loading protocol", product=product))
    return rows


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
    integrity = {}
    try:
        if frames.get("format") != "openrc-godtest-frames-v1" or frames.get("completion_kind") != "scenario_event":
            raise ValueError("unsupported event frame format")
        integrity = validate_stream(directory, frames, on_chunk=on_chunk)
    except (OSError, ValueError, TypeError, KeyError) as error:
        problems.append(str(error))
    if runtime.get("format") != "openrc-godtest-runtime-v1":
        problems.append("missing or unsupported runtime report")
    if execution.get("failure"):
        problems.append(execution["failure"])
    log = execution.get("log")
    if not isinstance(log, dict):
        log = {}
    diagnostics = log.get("diagnostics")
    first_error = next((item for item in diagnostics if isinstance(item, dict)
                        and item.get("severity") == "error"), None) if isinstance(diagnostics, list) else None
    counts = log.get("counts")
    errors = counts.get("error") if isinstance(counts, dict) else None
    if type(errors) is not int or errors < 0 or not isinstance(log.get("missing_required_text"), list):
        problems.append("final engine log inspection is unavailable")
    elif errors:
        problems.append("engine errors recorded")
    if log.get("missing_required_text"):
        problems.append("runtime completion marker missing")
    shutdown = execution.get("shutdown", {})
    if not isinstance(shutdown, dict):
        shutdown = {}
    if (shutdown.get("stopped") is not True or shutdown.get("forced") is not False
            or shutdown.get("crash") or type(shutdown.get("launcher_exit_code")) is not int
            or shutdown.get("launcher_exit_code") != 0):
        problems.append("clean owned process exit was not verified")
    files = execution.get("engine_files")
    identity_issues = []
    if execution.get("source_changed") is not False or execution.get("changed_frozen_files") != []:
        identity_issues.append("identity.source_unverified")
    if (execution.get("engine_command_verified") is not True or execution.get("engine_files_changed") != []
            or not isinstance(files, dict) or not files
            or not all(name.strip() and _sha256(digest) for name, digest in files.items())):
        identity_issues.append("identity.engine_unverified")
    problems.extend(identity_issues)
    if runtime.get("complete") is not True or runtime.get("data") != "complete":
        problems.append("runtime/data incomplete")
    phase_records = runtime.get("phases", [])
    if not isinstance(phase_records, list) or not all(isinstance(row, dict) for row in phase_records):
        problems.append("invalid phase records")
        phase_records = []
    indices = [row.get("index") for row in phase_records]
    if (any(type(index) is not int or not 0 <= index <= 10000 for index in indices)
            or any(right <= left for left, right in zip(indices, indices[1:]))):
        problems.append("invalid or out-of-order runtime phase indices")
    unknown = set(integrity.get("phase_stats", {})) - {str(index) for index in indices}
    if unknown:
        problems.append("frame stream has unknown phase indices: " + ", ".join(sorted(unknown)[:8]))
    if integrity.get("simulation_pace_error"):
        problems.append("frame phase chronology is inconsistent: " + integrity["simulation_pace_error"])
    graphics = validate_graphics(manifest, runtime.get("identity", {}), phase_records) if manifest_valid else {"status": "unavailable", "issues": []}
    problems.extend(graphics["issues"])
    for phase in phase_records:
        if not isinstance(phase, dict) or phase.get("status") not in ("complete", "failed", "unsupported"):
            problems.append("invalid phase result")
            break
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
        if measured_flight and manifest.get("dynamic_resolution_fps", 0):
            issue = _dynamic_resolution_problem(phase, manifest)
            if issue:
                problems.append(f"dynamic resolution not verified at {phase.get('id')}: {issue}")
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
            if type(phase.get(key)) not in (float, int) or not 0 <= phase[key] <= 2**63:
                problems.append(f"invalid phase {key}")
        if (phase.get("name") in ("startup", "loading") and phase.get("requested") is True
                and phase.get("status") == "complete" and _transition_seconds(phase) is None):
            problems.append(f"unverified transition duration or frame boundaries: {phase.get('id')}")
        for key in ("p50", "p95", "p99", "max"):
            value = phase.get("frame_ms", {}).get(key)
            if value is None and not observed:
                continue
            if type(value) not in (float, int) or not math.isfinite(value) or value < 0:
                problems.append("invalid phase frame distribution")
    rendering = validate_rendering(requested_manifest, manifest, runtime, phase_records,
                                   integrity.get("phase_rendering", {}), execution)
    problems.extend(rendering["issues"])
    if isinstance(requested_manifest, dict) and requested_manifest.get("render_scale") != manifest.get("render_scale"):
        problems.append("render scale differs between requested and resolved manifests")
    if isinstance(requested_manifest, dict) and requested_manifest.get("dynamic_resolution_fps") != manifest.get("dynamic_resolution_fps"):
        problems.append("dynamic resolution target differs between requested and resolved manifests")
    if manifest_valid and "dynamic_resolution_fps" in manifest:
        effective = runtime.get("identity", {}).get("effective_display", {})
        if not isinstance(effective, dict) or effective.get("dynamic_resolution_fps") != manifest["dynamic_resolution_fps"]:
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
            problems.append("software renderer cannot qualify target-GPU performance")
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
    course_evidence = {"issues": [], "summaries": []}
    if manifest_valid:
        if "course" in manifest:
            course_evidence = evaluate_course(directory, manifest, runtime, phase_records)
            activity_issues = list(course_evidence["issues"])
            if {key: manifest.get(key) for key in requested_manifest} != requested_manifest:
                activity_issues.append("requested physical course and resolved workload differ")
        else:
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
    for phase in phase_records:
        if phase.get("name") in catalog.ROTOR_PHASES and phase.get("status") == "complete" and (
                not manifest_valid or not rotor_receipt_valid(phase, manifest)):
            problems.append(f"completed rotor phase lacks takeoff or hover evidence: {phase.get('id')}")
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
        problems.append("rendered performance workload requires actual native physics; reference fallback was observed")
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
    loading = _loading_report(directory, execution, manifest, phase_records,
                              eligible=rendered and not problems and coverage == "complete")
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
                  performance="single_run_screen" if rendered and not problems and coverage == "complete" and (not monitoring["required"] or monitoring["complete"]) else "not_qualified",
                  hardware_qualified=False, repeat_campaign="not_collected", issues=problems,
                  phases=phase_records, metrics=runtime.get("metrics", {}), integrity=integrity, graphics=graphics,
                  targets=targets, loading=loading, resources=resources, shutdown=shutdown,
                  flight_observations=flight_observations, frame_watch=watched,
                  physics_backend=runtime.get("identity", {}).get("backend", {}), gpu=gpu, monitoring=monitoring,
                  course_evidence=course_evidence, first_engine_error=first_error, identity_issues=identity_issues)
    if write:
        write_json(directory / "report.json", result)
        def number(value, digits=2):
            if type(value) not in (int, float) or not -2**63 <= value <= 2**63:
                return "unavailable"
            return f"{value:.{digits}f}"
        rows = "".join(f"<tr><td>{html.escape(str(p.get('name')))}</td><td>{html.escape(str(p.get('status')))}</td><td>{number(p.get('wall_seconds'), 3)}</td><td>{number(p.get('frame_ms', {}).get('p95'))}</td><td>{number(p.get('frame_ms', {}).get('p99'))}</td><td>{number(p.get('pacing', {}).get('fps_mean'))}</td><td>{number(p.get('hitches', {}).get('16.667', {}).get('slow_time_percent'))}</td><td>{p.get('hitches', {}).get('16.667', {}).get('max_consecutive', 'unavailable')}</td><td>{html.escape(str(p.get('reason', '')))}</td></tr>" for p in phase_records)
        document = f"""<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content='width=device-width'><title>OpenRC GOD TEST</title><style>body{{font:16px system-ui;margin:3em;max-width:90em;background:#10171d;color:#e6eef5}}table{{border-collapse:collapse;width:100%}}td,th{{padding:.6em;border-bottom:1px solid #43515d;text-align:left}}code{{color:#9ed7cb}}li{{margin:.4em 0}}</style><h1>OpenRC GOD TEST · {html.escape(manifest['id'])}</h1><p>Execution: {html.escape(str(result['execution']))} · Data: {result['data']} · Coverage: {html.escape(str(coverage))} · Flight: {html.escape(str(result['flight']))}</p><p>{'Rendered' if rendered else 'Headless / drawing unqualified'} · Single instrumented run. Hardware qualification and physical validation remain separate.</p><ul>{''.join('<li>'+html.escape(issue)+'</li>' for issue in problems)}</ul><table><thead><tr><th>Phase</th><th>Status</th><th>Wall s</th><th>p95 ms</th><th>p99 ms</th><th>Mean callback FPS</th><th>Slow wall % (&gt;16.667 ms)</th><th>Max slow run (frames)</th><th>Reason</th></tr></thead><tbody>{rows}</tbody></table><p>Raw evidence is retained beside this report. GPU counters are not display presentation times. Short phase percentiles are exploratory. FPS and slow-wall share use the sum of intervals assigned at their end to each phase, which differs from event-bounded phase duration. Threshold runs stop at phase changes; edge runs may be clipped. Detailed 16.667/33.333/50/100 ms observations are in report.json. These fixed thresholds are distinct from the debug bridge target plus tolerance.</p></html>"""
        for transition in loading:
            if transition["name"] != "loading":
                continue
            product = transition["product"]
            label = html.escape(str(transition["phase_id"]))
            section = f"<h3>Loading · {label}</h3>"
            if "fly_to_ready_usec" in product:
                section += (f"<p>Fly to Ready {product['fly_to_ready_usec']/1000:.2f} ms. "
                            f"Ready to interactive {product['ready_to_interactive_usec']/1000:.2f} ms. "
                            f"Interactive to draw callback {product['interactive_to_draw_callback_usec']/1000:.2f} ms.</p>")
            if "ready_to_menu_draw_usec" in product:
                section += (f"<p>Ready to interactive includes {product['ready_to_menu_draw_usec']/1000:.2f} ms "
                            "until the Ready menu draw observation.</p>")
            if product["status"] == "available":
                section += (f"<p>First feedback {product['feedback_usec']/1000:.2f} ms. "
                            f"Accepted to ready {product['total_usec']/1000:.2f} ms, including "
                            f"{product['pre_stage_usec']/1000:.2f} ms before the first stage. "
                            "Stage work includes waits outside checkpoints. It measures elapsed time, "
                            "so CPU use requires independent evidence.</p>"
                            "<table><thead><tr><th>Stage</th><th>Work ms</th><th>Checkpoint wait ms</th></tr></thead><tbody>")
                section += "".join(f"<tr><td>{html.escape(row['stage'])}</td><td>{row['work_usec']/1000:.2f}</td>"
                                   f"<td>{row['checkpoint_wait_usec']/1000:.2f}</td></tr>" for row in product["stages"])
                section += "</tbody></table>"
            else:
                section += f"<p>Product stages {product['status']} · {html.escape(product['reason'])}</p>"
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
        activity_rows = []
        if not problems and coverage == "complete":
            for phase in phase_records:
                if phase.get("name") not in catalog.ACTIVITY_PHASES or phase.get("status") != "complete":
                    continue
                pilot = phase["pilot"]
                outcome = (f"Braked to {pilot['speed_mps']:.2f} m/s" if phase["name"] == "car_drive"
                           else f"Minimum clearance {pilot['min_agl_m']:.2f} m")
                activity_rows.append(f"<tr><td>{html.escape(str(phase['id']))}</td>"
                                     f"<td>{pilot['motion_ticks'] / 240:.2f}</td>"
                                     f"<td>{pilot['forward_displacement_m']:.2f}</td>"
                                     f"<td>{pilot['peak_speed_mps']:.2f}</td><td>{outcome}</td></tr>")
        if activity_rows:
            section = ("<h2>Activity movement</h2><table><tr><th>Phase</th><th>Moving time (sim s)</th>"
                       "<th>Forward displacement (m)</th><th>Peak horizontal speed (m/s)</th><th>Outcome</th></tr>"
                       + "".join(activity_rows) + "</table><p><a href='trajectory.csv'>Sampled trajectory</a></p>")
            document = document.replace("</html>", section + "</html>")
        if "course" in manifest:
            section = ("<h2>Physical course observations</h2><p>Experimental guidance. "
                       "Check the issues and verification state before interpreting a failed attempt.</p>"
                       "<p><a href='course-evidence.jsonl'>Course evidence stream</a></p><pre>"
                       + html.escape(json.dumps(course_evidence, indent=2)) + "</pre>")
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
            hardware_section = f"<h2>CPU, GPU and memory</h2><p>Monitoring complete: {monitoring['complete']}. Process CPU averaged {number(resources.get('cpu_percent_mean'))}% and peaked at {number(resources.get('cpu_percent_peak'))}% over {number(resources.get('cpu_peak_window_seconds'))} s. One fully occupied logical CPU is 100%. Process RSS peak: {number(resources.get('rss_peak_bytes') / 1048576 if resources.get('rss_peak_bytes') is not None else None)} MiB. GPU utilization: {html.escape(str(gpu.get('status')))}.</p><ul>{''.join('<li>'+html.escape(issue)+'</li>' for issue in monitoring['issues'])}</ul><p><a href='resources.json'>Process samples</a> · <a href='gpu.json'>Per-device GPU samples</a>. Measurements begin after bridge readiness. GPU activity includes other processes; the sampled device is not automatically identified as the renderer. Missing counters remain unavailable.</p>"
            document = document.replace("</html>", hardware_section + "</html>")
        (directory / "report.html").write_text(document, encoding="utf-8")
    return result


def compare(baseline: Path, candidate: Path, phase_name: str | None = None) -> dict:
    paths = [baseline.resolve(), candidate.resolve()]
    reports = [report(path, write=False) for path in paths]
    manifests = [read_json(path / "manifest.resolved.json") for path in paths]
    runtimes = [read_json(path / "runtime.json") for path in paths]
    executions = [read_json(path / "execution.json") for path in paths]
    reasons = []
    for role, result in zip(("baseline", "candidate"), reports):
        reasons.extend(f"{role}: {issue}" for issue in result["identity_issues"])
        if result["data"] != "valid": reasons.append(f"{role}: ineligible artifacts")
        if not result["rendered"]: reasons.append(f"{role}: rendered performance not established")
        if not phase_name and result["coverage"] != "complete": reasons.append(f"{role}: incomplete coverage")
    ignored = {"output_dir", "isolated_user_dir", "isolated_project_name"}
    if {k: v for k, v in manifests[0].items() if k not in ignored} != {k: v for k, v in manifests[1].items() if k not in ignored}:
        reasons.append("requested workload differs")
    for key in ("actual_resolution", "viewport_size", "selection", "backend", "scenery_sha256", "field", "pilot", "camera", "effective_weather", "effective_lighting", "effective_sky", "graphics"):
        if runtimes[0].get("identity", {}).get(key) != runtimes[1].get("identity", {}).get(key):
            reasons.append(f"effective {key} differs")
    hardware_keys = ("cpu_model", "adapter_name", "adapter_vendor", "adapter_api_version", "os_name", "os_version", "rendering_method", "rendering_driver", "vsync_mode", "max_fps", "reconstruction_at_start")
    for key in hardware_keys:
        values = [runtime.get("identity", {}).get("diagnostics", {}).get(key) for runtime in runtimes]
        if values[0] != values[1] or values[0] is None:
            reasons.append(f"hardware/render identity unavailable or different: {key}")
    if executions[0].get("engine_files") != executions[1].get("engine_files"):
        reasons.append("engine executable identity differs")
    if executions[0].get("resource_sampling") != executions[1].get("resource_sampling"):
        reasons.append("external observer configuration differs")
    selected = [[p for p in result["phases"] if p.get("requested") and (phase_name is None or p["name"] == phase_name)] for result in reports]
    if any(not rows for rows in selected): reasons.append("requested comparison phase is absent")
    if any(p["status"] != "complete" for rows in selected for p in rows): reasons.append("selected phase coverage is incomplete")
    if [[(p["name"], p["cycle"]) for p in rows] for rows in selected][0] != [[(p["name"], p["cycle"]) for p in rows] for rows in selected][1]:
        reasons.append("selected phase layout differs")
    # Route equivalence needs an explicit geometric receipt. Startup/loading/pause are
    # independently bounded transitions; adaptive flight is conservatively unqualified.
    if phase_name not in ("startup", "loading", "selection", "pause", "home"):
        reasons.append("adaptive whole-flight geometric equivalence has not been qualified; select a transition phase")
    changes = []
    if not reasons:
        for left, right in zip(*selected):
            delta = {}
            for key in ("p50", "p95", "p99", "max"):
                a, b = left["frame_ms"][key], right["frame_ms"][key]
                delta[key] = {"baseline_ms": a, "candidate_ms": b, "delta_ms": b-a, "change_pct": (b/a-1)*100 if a else None}
            changes.append(dict(phase=left["name"], cycle=left["cycle"], frames=delta, baseline_wall_s=left["wall_seconds"], candidate_wall_s=right["wall_seconds"]))
    return dict(format="openrc-godtest-comparison-v1", eligible=not reasons, reasons=reasons, changes=changes,
                confidence="single_pair_screen_only", regression_verdict="inconclusive_without_repeated_pairs")
