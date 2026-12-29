"""Compare one native Club circuit pair. Does not grade presentation or qualify a preset."""
import argparse
from bisect import bisect_left, bisect_right
import csv
from datetime import datetime, timedelta, timezone
import hashlib
import json
from pathlib import Path
import re
import sys

from club_compare import ARMS, POSE, PROFILE, arguments, expected_terms
from club_cost import tagged_intervals
from paired_cost import distribution


TICKS = 14400
DRAWS = range(0, TICKS + 1, 4)
GPU_BUDGET_NS = 2_500_000
DIGESTS = ("inputs_sha256", "states_sha256", "poses_sha256")
ARGS = ["--aircraft=jensen-das-ugly-stik-60", "--physics-backend=native", "--rates=full",
        "--start=airborne", "--view=chase", "--weather=calm", "--engine_shadows",
        "--time-of-day=12:00", "--rt=settings", "--capture", "--t=0"]


def durations(r, arm, identity):
    backend = r["backend"]["identity"]
    if (r["arm"] != arm or arguments(r) != ARGS or backend["backend"] != "native"
            or backend["binary_sha256"] != identity["dll"]["sha256"]
            or r["engine_sha256"] != identity["exe"]["sha256"]
            or not r["device"] or r["renderer"] != "forward_plus" or r["driver"] != "vulkan"
            or r["viewport"] != [1920, 1080] or r["field"] != "club_field" or r["seed"] != "VQ-RTL"
            or r["lighting"]["mode"] != "astronomical" or r["lighting"]["local_seconds"] != 43200
            or not r["sun"] or not r["exposure"] > 0 or r["pilot_seed"] != 20261021
            or r.get("holds") or r.get("samples") or r.get("shadow_review") or r.get("light_trial")
            or r["ticks"] != TICKS or r["frames"] != len(DRAWS)
            or not r["distance_m"] >= 500 or not r["clearance_m"] > 0
            or any(not re.fullmatch("[0-9a-f]{64}", value) for value in
                   (backend["binary_sha256"], r["engine_sha256"], *(r[k] for k in DIGESTS)))):
        raise ValueError(f"{arm}: wrong build, native backend, scene or circuit")
    mode, seam, rays = ARMS[arm]
    full = mode == "full"
    a = r["admission"]
    if (a["route"] != "settings" or a["requested"]["ray_tracing"] != mode
            or a["requested"]["ray_tracing_quality"] != "high" or a["effective_mode"] != mode
            or (full and (a["profile"] != PROFILE or not a["self_test"]["passed"]
                          or a["effective_quality"] != "high" or not r["traced_field_caster"]
                          or seam not in r["coverage"].values()))
            or (not full and a["reason"] != "off_requested")):
        raise ValueError(f"{arm}: wrong settings or coverage")
    expected = dict(expected_terms(full), light_count=0, lights_matched=0)
    for tick, draw in zip((0, TICKS), r["draws"], strict=True):
        terms = draw["terms"]
        if arm == "official_off":
            if terms is not None:
                raise ValueError("Official Off cannot report patched-engine counters")
        elif not isinstance(terms, dict) or any(terms[key] != value for key, value in expected.items()):
            raise ValueError(f"{arm}: unexpected engine status at tick {tick}")
        if (draw["tick"] != tick or draw["view"] != "chase" or draw["clock"] != tick / 240
                or draw["support"] or draw["seam"] != seam or draw["rays"] != rays
                or (draw["traced_instances"] > 0) != full or (full and draw["cue"])
                or any(draw[k] != full for k in ("active", "owns_aircraft", "engine_owner"))
                or (full and (terms["tlas_instances"] <= 0 or draw["count"] <= 0))
                or (not full and draw["count"] != 0)):
            raise ValueError(f"{arm}: invalid ownership or draw at tick {tick}")
    # The first observation precedes warm-up. Extra submissions during warm-up
    # and drain are expected, but fewer than the number of tagged draws is invalid.
    if full and r["draws"][-1]["count"] - r["draws"][0]["count"] < len(DRAWS):
        raise ValueError("Insufficient Full submissions for the circuit")
    timing = r["timing"]
    if (not timing["cache_deferred_first"] or not timing["cache_deferred_last"]
            or not timing["warmup_us"] >= 10_000_000 or not timing["submission_span_us"] >= 59_750_000):
        raise ValueError(f"{arm}: incomplete warm-up, cache deferral or duration")
    return tagged_intervals(timing["intervals"], DRAWS)


def stats(ns):
    result = distribution(ns)
    tick = DRAWS[result.pop("max_sample") - 1]
    return dict(max_tick=tick, **{key: value / 1e6 for key, value in result.items()})


def excess_windows(delta):
    """Locate consecutive draws above the paired p95 target without filtering any samples."""
    windows = []
    for tick, cost in zip(DRAWS, delta, strict=True):
        if cost <= GPU_BUDGET_NS:
            continue
        if not windows or tick != windows[-1]["last_tick"] + DRAWS.step:
            windows.append(dict(first_tick=tick, last_tick=tick, draws=0, peak_tick=tick, peak_ms=0))
        window = windows[-1]
        window["last_tick"] = tick
        window["draws"] += 1
        if cost / 1e6 > window["peak_ms"]:
            window.update(peak_tick=tick, peak_ms=cost / 1e6)
    return windows


def same_circuit(control, trial):
    for key in (*DIGESTS, "device", "lighting", "sky", "sun", "exposure", "distance_m", "clearance_m"):
        if control[key] != trial[key]:
            raise ValueError(f"Different {key} across arms")
    if (control["backend"]["identity"] != trial["backend"]["identity"]
            or any(a[k] != b[k] for a, b in zip(control["draws"], trial["draws"], strict=True) for k in POSE)):
        raise ValueError("Backend or endpoint pose mismatch")


def official_control(official, off, reference, identity):
    """Compare two native Off runs. The official engine has no RT status API."""
    if (reference["build"] != identity["build"] or reference["build"]["dirty"]
            or reference["omitted"] != [] or identity["omitted"] != []
            or reference["dll"] != identity["dll"] or reference["exe"]["sha256"] == identity["exe"]["sha256"]
            or any(not re.fullmatch("[0-9a-f]{64}", reference[key]["sha256"]) for key in ("editor", "template"))):
        raise ValueError("Expected two distinct releases of the same complete private circuit")
    control = durations(official, "official_off", reference)
    trial = durations(off, "patched_off", identity)
    same_circuit(official, off)
    baseline = stats(control)
    return dict(pairs=len(control), official_ms=baseline, allowance_ms=max(.1, .01 * baseline["p95"]),
                p95_difference_ms=stats(trial)["p95"] - baseline["p95"],
                patched_minus_official_ms=stats([b - a for a, b in zip(control, trial, strict=True)]))


def compare(off, full, identity):
    control = durations(off, "patched_off", identity)
    trial = durations(full, "full", identity)
    same_circuit(off, full)
    delta = [b - a for a, b in zip(control, trial, strict=True)]
    return dict(pairs=len(control), device=off["device"], preset_decision="inconclusive",
                interval="root viewport GPU, nearest rank", off_ms=stats(control), full_ms=stats(trial),
                full_minus_off_ms=stats(delta), over_2_5_ms_windows=excess_windows(delta))


def clock_ranges(path, report, zone):
    """Bracket draws with host samples. GPU timestamps need not share the host epoch."""
    stamps = report["timing"]["intervals"]
    start = report["start"]
    elapsed = report["end"] - start
    times = [start + (s["begin_ns"] - stamps[0]["begin_ns"]) / 1e9 for s in stamps]
    # Span agreement cannot bound a constant delay between submission and execution.
    margin = 0.05
    if (abs(elapsed - report["timing"]["submission_span_us"] / 1e6) > margin
            or abs(times[-1] - report["end"]) > margin):
        raise ValueError(f"{path}: inconsistent host, submission or GPU spans")
    polls, clocks = [], []
    driver = None
    with path.open(encoding="utf-8", newline="") as stream:
        for stamp, version, device, _, _, _, speed, _ in csv.reader(stream, skipinitialspace=True):
            instant = datetime.strptime(stamp, "%Y/%m/%d %H:%M:%S.%f").replace(tzinfo=zone).timestamp()
            if (device != report["device"] or not version or driver not in (None, version)
                    or int(speed) <= 0 or (polls and instant <= polls[-1])):
                raise ValueError(f"{path}: inconsistent NVIDIA clock log")
            driver = version
            polls.append(instant)
            clocks.append(int(speed))
    if not polls or polls[0] > times[0] - margin or polls[-1] < times[-1] + margin:
        raise ValueError(f"{path}: clock log does not cover the flight")
    first = bisect_right(polls, times[0] - margin) - 1
    last = bisect_left(polls, times[-1] + margin)
    if any(polls[i + 1] - polls[i] > 0.5 for i in range(first, last)):
        raise ValueError(f"{path}: gap in clock samples during flight")
    ranges = []
    for t in times:
        left = bisect_right(polls, t - margin) - 1
        right = bisect_left(polls, t + margin)
        nearby = clocks[left:right + 1]
        ranges.append((min(nearby), max(nearby)))
    return driver, ranges


def clock_context(root, off, full, offset_minutes):
    """Describe clock bias around a checked pair without dropping or rescaling any GPU times."""
    zone = timezone(timedelta(minutes=offset_minutes))
    driver, a = clock_ranges(root / "off/gpu.csv", off, zone)
    version, b = clock_ranges(root / "full/gpu.csv", full, zone)
    if version != driver:
        raise ValueError("Different NVIDIA drivers across arms")
    control, trial = (tagged_intervals(r["timing"]["intervals"], DRAWS) for r in (off, full))
    delta = [y - x for x, y in zip(control, trial, strict=True)]
    peak = delta.index(max(delta))
    groups = {key: dict(draws=0, over_2_5_ms=0) for key in ("off_higher", "full_higher", "overlap")}
    for (lo, hi), (low, high), cost in zip(a, b, delta, strict=True):
        group = groups["off_higher" if lo > high else "full_higher" if low > hi else "overlap"]
        group["draws"] += 1
        group["over_2_5_ms"] += int(cost > GPU_BUDGET_NS)
    window = [dict(tick=DRAWS[i], off_ms=control[i] / 1e6, full_ms=trial[i] / 1e6,
                   off_mhz=a[i], full_mhz=b[i])
              for i in range(max(0, peak - 2), min(len(delta), peak + 3))]
    return dict(driver=driver, utc_offset_minutes=offset_minutes, sampled_ranges=groups,
                peak_neighborhood=window, scope="Nearby NVIDIA polls only. No per-draw clock or adjusted cost.")


def checked_log(folder, cap, *, automatic=False, capture_id=None, vsync=False, phases=False, desktop=False):
    log, = folder.glob("*/engine.log")
    receipt = json.loads(log.with_name("report.json").read_bytes())
    if automatic and (not capture_id or receipt["capture_id"] != capture_id):
        raise ValueError(f"{folder}: live frame capture ID does not match the checked run")
    content = log.read_bytes()
    args = ["--audio-driver", "Dummy", "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--windowed", "--resolution", "1920x1080", "--single-window"]
    if not vsync:
        args.append("--disable-vsync")
    args.extend(["--max-fps", str(cap), "--"])
    seconds = 10 if phases else 15 if desktop else 60
    tail = ["--warmup=10", f"--t={seconds}"] if automatic else ["--capture", "--t=0"]
    command = receipt["command"]
    prefix = "--frametimes=" if automatic else "--out="
    if (not receipt["ok"] or not receipt["complete"] or receipt["process_exit"] != 0
            or hashlib.sha256(content).hexdigest() != receipt["log_sha256"]
            or command[1:-1] != args + ARGS[:-2] + tail or not command[-1].startswith(prefix)):
        raise ValueError(f"{folder}: failed check, unexpected arguments or modified engine log")
    return content.decode("utf-8", errors="replace").splitlines(), command[0]


def render_controls(frames):
    """Compare the workload settings without matching the aircraft's final position or transient counters."""
    scene = frames["scene_at_report"]
    settings = frames["render_settings"]
    return dict(scenery=scene["installed_scenery_quality"], lod=scene["mesh_lod_threshold_px"],
                trees=scene["field_tree_detail_instances"], meadow=scene["runway_meadow"],
                shadows=frames["shadows"]["effective"], aa=settings["screen_space_aa"],
                scaling=settings["scaling_3d_mode"], reconstruction=settings["reconstruction"]["effective"],
                reflections=settings["lake_reflections"]["mode"])


def phase_summary(frames):
    from tools.godtest.frame_phases import DURATIONS, summarize

    meta = frames["frame_diagnostics"]
    if (meta.get("format") != "openrc-frame-phases v1" or meta.get("enabled") is not True
            or meta.get("started") is not True or meta.get("separate_render_thread") is not False):
        raise ValueError("Missing main-thread phase probe")
    metrics = frames["raw_metrics"]
    keys = ["phase_valid", "phase_drawn", "phase_ticks", "phase_tick_scripts_usec", "phase_tick_max_usec",
            *(f"phase_{k}_usec" for k in DURATIONS)]
    rows = []
    for values in zip(frames["frame_wall_usec"], *(metrics[k] for k in keys), strict=True):
        row = dict(zip(["wall_usec", *keys], values, strict=True))
        if (row["phase_valid"] != 1 or row["phase_drawn"] != 1
                or any(v < 0 or int(v) != v for v in values)):
            raise ValueError("Incomplete or invalid main-loop phase split")
        rows.append(row)
    return summarize(rows, (25.0,))


def desktop_summary(path, marker, capture_id):
    """Report consecutive marker observations. A missed desktop update makes gaps ambiguous."""
    with path.open(encoding="ascii", newline="") as stream:
        reader = csv.reader(stream)
        if next(reader, []) != ["pid", "hz", "qpc", "updates", "tag", "draw"]:
            raise ValueError("Invalid desktop CSV header")
        rows = [tuple(map(int, row)) for row in reader]
    if (not rows or not re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", capture_id) or marker["gaps"] != 0
            or not 1 <= marker["draws"] <= 65535 or marker["pid"] <= 0
            or marker["tag"] != int(capture_id[:8], 16)):
        raise ValueError("Missing, discontinuous or unrelated desktop marker")
    frequency = rows[0][1] if len(rows[0]) == 6 else 0
    changed = []
    previous_time = previous_draw = coalesced = 0
    for pid, hz, qpc, updates, tag, draw in rows:
        if (pid != marker["pid"] or tag != marker["tag"] or hz != frequency or hz <= 0
                or qpc <= previous_time or updates < 1 or not 1 <= draw <= marker["draws"]
                or draw < previous_draw):
            raise ValueError("Invalid desktop row or marker identity")
        if previous_time:
            coalesced += updates - 1
        if draw != previous_draw:
            changed.append(qpc)
        previous_time, previous_draw = qpc, draw
    span = (changed[-1] - changed[0]) / frequency
    if not 14 <= span <= 15.5:
        raise ValueError("Insufficient or inconsistent coverage of the 15 s desktop probe")
    intervals = [(b - a) * 1000 / frequency for a, b in zip(changed, changed[1:])]
    return dict(observed_draws=len(changed), first_draw=rows[0][-1], last_draw=previous_draw,
                unobserved_draws=previous_draw - rows[0][-1] + 1 - len(changed),
                repeated_updates=len(rows) - len(changed), coalesced_updates=coalesced, seconds=span,
                changes_per_second=len(intervals) / span, change_ms=distribution(intervals),
                scope="Desktop image changes only. Unobserved draws include any observer losses.")


def live(folder, circuit, *, vsync=False, phases=False, desktop=False):
    """Check ordinary process timing independently of the manually stepped GPU frames."""
    from native_summary import rendering_gate, validate_native_report

    frames = json.loads((folder / "frames.json").read_text(encoding="utf-8"))
    errors, result = validate_native_report(frames)
    if errors or result is None or not rendering_gate(frames)["eligible"]:
        raise ValueError(f"{folder}: invalid live frame report or render progress {errors[:2]}")
    lines, executable = checked_log(folder, frames["max_fps"], automatic=True, capture_id=frames["capture_id"],
                                    vsync=vsync, phases=phases, desktop=desktop)
    markers = [json.loads(line.removeprefix("Club desktop ")) for line in lines if line.startswith("Club desktop ")]
    if len(markers) != int(desktop) or (desktop and phases):
        raise ValueError("Desktop observation must be separate from performance or phase timing")
    status, = (json.loads(line.removeprefix("Club live ")) for line in lines if line.startswith("Club live "))
    flight = status["rt"]
    mode, seam, _ = ARMS[circuit["arm"]]
    if seam:
        engine = flight["engine_status"]
        terms = dict(expected_terms(True), samples=16, light_count=0, lights_matched=0)
        if (any(engine[k] != v for k, v in terms.items()) or engine["engine_error"]
                or engine["tlas_instances"] <= 0 or engine["traced_instances"] <= 0):
            raise ValueError(f"{folder}: unexpected live engine settings")
    session = frames["session_at_report"]
    sim = frames["simulation"]
    settings = frames["render_settings"]
    if (frames["adapter"] != circuit["device"] or frames["backend"] != circuit["renderer"]
            or frames["rendering_driver"] != circuit["driver"] or frames["window_size_at_report"] != circuit["viewport"]
            or settings["msaa_3d"] != 2 or settings["scaling_3d_scale"] != 1 or frames["vsync_mode"] != int(vsync)
            or frames["graphics_profile"]["active"] != "high" or frames["camera"]["mode"] != "chase"
            or frames["scene_at_report"]["landscape_id"] != circuit["field"]
            or frames["aircraft_id"] != "jensen-das-ugly-stik-60" or frames["frame_diagnostics"]["enabled"] != phases
            or frames["actual_warmup_s"] < 10 or frames["actual_sample_s"] < (10 if phases else 15 if desktop else 60)
            or not session["window_focused"] or session["crashed"] or session["holds"]
            or sim["fault"] or sim["paused"] or sim["physics_ticks_per_second"] != 240
            or (not phases and not desktop and status["backend"]["identity"] != circuit["backend"]["identity"])
            or status["arm"] != circuit["arm"] or status["pilot_error"] or status["inputs"] != sim["end_tick"]
            or not status["clearance_m"] > 0 or not status["cache_deferred"]
            or flight["admission"]["route"] != "settings" or flight["admission"]["requested"]["ray_tracing"] != mode
            or flight["admission"]["effective_mode"] != mode or flight["seam"] != seam
            or flight["state"] != ("ACTIVE" if seam else "NOT_STARTED") or flight["owns_aircraft"] != bool(seam)
            or (seam and (not flight["engine_owns_casters"] or not flight["scene_live"]
                          or flight["admission"]["effective_quality"] != "high"))):
        raise ValueError(f"{folder}: unexpected live flight, endpoint or renderer")
    stats = result["frame_ms"]
    ratio = result["tick_wall_ratio"]
    summary = dict(process_ms=stats, sim_wall=ratio, vsync=vsync, capture_id=frames["capture_id"],
                executable=executable, screen_index=frames["screen_index"], controls=render_controls(frames),
                over_25_ms=sum(t > 25000 for t in frames["frame_wall_usec"]),
                display_hz=frames["screen_refresh_hz"], fps_cap=frames["max_fps"], frames=frames["frames"])
    if desktop:
        identity = json.loads((folder.parent / "identity.json").read_bytes())
        backend = status["backend"]["identity"]
        observer = json.loads((folder / "observer.json").read_bytes())
        if (observer["exit"] != 0 or observer["pid"] != markers[0]["pid"] or observer["pid"] != frames["pid"]
                or abs(markers[0]["draws"] - frames["frames"]) > 1
                or frames["requested_seconds"] != 15 or frames["warmup_s"] != 10
                or frames["max_fps"] != 120 or not frames["screen_refresh_hz"] >= 59.9
                or backend["backend"] != "native" or backend["binary_sha256"] != identity["dll"]["sha256"]
                or markers[0]["engine_sha256"] != identity["exe"]["sha256"]):
            raise ValueError("Unexpected desktop trial settings or build")
        summary["device"] = frames["adapter"]
        summary["desktop"] = desktop_summary(folder / "desktop.csv", markers[0], frames["capture_id"])
    elif phases:
        if frames["requested_seconds"] != 10 or frames["warmup_s"] != 10:
            raise ValueError("Expected a ten-second phase sample after ten seconds of warm-up")
        summary.update(phases=phase_summary(frames), backend=status["backend"]["identity"],
                       engine_sha256=frames["frame_diagnostics"]["engine_sha256"])
    else:
        summary["process_in_limits"] = stats["p95"] <= 18 and stats["p99"] <= 25 and 0.99 <= ratio <= 1.01
    return summary


def check_live_group(off, full, sync=None):
    runs = [r for r in (off, full, sync) if r is not None]
    if len({r["capture_id"] for r in runs}) != len(runs):
        raise ValueError("Repeated live capture ID")
    if len({(r["fps_cap"], r["screen_index"], r["display_hz"]) for r in runs}) != 1:
        raise ValueError("Different live cap or display")
    if sync is None:
        return
    if len({r["executable"] for r in runs}) != 1 or off["display_hz"] <= 0 or off["fps_cap"] <= 0:
        raise ValueError("VSync control requires the same executable path, a known refresh rate and a fixed cap")
    if off["controls"] != sync["controls"]:
        raise ValueError("VSync control changed the Off rendering settings")


def wait_control(root):
    identity = json.loads((root / "identity.json").read_bytes())
    device = json.loads((root / "liveoff/frames.json").read_bytes())["adapter"]
    setup = dict(arm="patched_off", device=device, renderer="forward_plus", driver="vulkan",
                 viewport=[1920, 1080], field="club_field")
    off = live(root / "liveoff", setup, phases=True)
    sync = live(root / "sync_off", setup, vsync=True, phases=True)
    check_live_group(off, None, sync)
    if (not device or not re.fullmatch("[0-9a-f]{64}", off["engine_sha256"])
            or not re.fullmatch("[0-9a-f]{64}", off["backend"]["binary_sha256"])
            or not off["engine_sha256"] == sync["engine_sha256"] == identity["exe"]["sha256"]
            or off["backend"] != sync["backend"] or off["backend"]["backend"] != "native"
            or off["backend"]["binary_sha256"] != identity["dll"]["sha256"] or off["fps_cap"] != 120):
        raise ValueError("Expected the same native kernel and 120 FPS limit for both Off flights")
    return dict(device=device, vsync_off=off, vsync_on=sync, scope="Diagnostic only. No displayed-frame or GPU timing.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--live", type=Path, metavar="ROOT", help="Also check the two live flights under ROOT")
    parser.add_argument("--sync-control", action="store_true", help="Also check live Off with VSync enabled under ROOT/sync_off")
    parser.add_argument("--official", action="store_true", help="Check official/result.json against the patched Off flight")
    parser.add_argument("--clock-offset-minutes", type=int, help="Read both GPU arms' gpu.csv using local time minus UTC in minutes")
    parser.add_argument("--wait-control", action="store_true", help="Read only the two instrumented ten-second Off flights")
    parser.add_argument("--desktop", choices=("liveoff", "livefull"), help="Read a separate 15 s desktop marker run")
    args = parser.parse_args()
    if args.sync_control and not args.live:
        parser.error("--sync-control requires --live")
    if (args.wait_control or args.desktop) and (args.live or args.official or args.clock_offset_minutes is not None
                                               or (args.wait_control and args.desktop)):
        parser.error("Run each diagnostic separately from GPU and uninstrumented live timing")
    try:
        if args.desktop:
            sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
            device = json.loads((args.directory / args.desktop / "frames.json").read_bytes())["adapter"]
            if not device.startswith("NVIDIA "):
                raise ValueError("Expected an NVIDIA device for this desktop probe")
            setup = dict(arm="patched_off" if args.desktop == "liveoff" else "full",
                         device=device, renderer="forward_plus", driver="vulkan",
                         viewport=[1920, 1080], field="club_field")
            print(json.dumps(live(args.directory / args.desktop, setup, desktop=True), indent=2, allow_nan=False))
            return
        if args.wait_control:
            sys.path[:0] = [str(Path(__file__).resolve().parents[i]) for i in (4, 2)]
            print(json.dumps(wait_control(args.directory), indent=2, allow_nan=False))
            return
        reports = [json.loads((args.directory / f).read_text(encoding="utf-8"))
                   for f in ("off/result.json", "full/result.json", "identity.json")]
        for folder in (("off", "full", "official") if args.official else ("off", "full")):
            lines, _ = checked_log(args.directory / folder, 60)
            if "Club circuit 14400 ticks, 3601 draws" not in lines:
                raise ValueError(f"{folder}: missing completed circuit")
        result = compare(*reports)
        if args.official:
            reference = json.loads((args.directory / "official.json").read_bytes())
            official = json.loads((args.directory / "official/result.json").read_bytes())
            result["official_control"] = official_control(official, reports[0], reference, reports[2])
        if args.clock_offset_minutes is not None:
            result["clock_context"] = clock_context(args.directory, reports[0], reports[1], args.clock_offset_minutes)
            if args.official:
                driver, _ = clock_ranges(args.directory / "official/gpu.csv", official,
                                         timezone(timedelta(minutes=args.clock_offset_minutes)))
                if driver != result["clock_context"]["driver"]:
                    raise ValueError("Different NVIDIA driver for the official control")
        if args.live:
            sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
            if json.loads((args.live / "identity.json").read_bytes()) != reports[2]:
                raise ValueError("Different benchmark build for the live runs")
            runs = {"live_off": live(args.live / "liveoff", reports[0]),
                    "live_full": live(args.live / "livefull", reports[1])}
            if args.sync_control:
                runs["sync_off"] = live(args.live / "sync_off", reports[0], vsync=True)
            check_live_group(runs["live_off"], runs["live_full"], runs.get("sync_off"))
            result.update(runs)
        print(json.dumps(result, indent=2, allow_nan=False))
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
