"""Compare one native Club circuit pair. Does not grade presentation or qualify a preset."""
import argparse
from bisect import bisect_left, bisect_right
from collections import Counter
import csv
from datetime import datetime, timedelta, timezone
import hashlib
import json
import math
from pathlib import Path, PureWindowsPath
import re
import sys

from club_compare import ARMS, POSE, PROFILE, arguments, expected_terms
from club_cost import tagged_intervals
from paired_cost import distribution


# Windows x64 SHA-256 of the two 4.8 beta 2 files checked against the SHA-512
# member pins in app/get-godot.sh and app/get-templates.sh. Recheck on engine changes.
OFFICIAL = {"editor": "9d735a72c1a06bf42379829257b0bf966a6cf0ea507c6d8efa051bcfc8faccf2",
            "template": "afb685959c66c67df9016a5f9d54996d4360b61542cdd6b15410beb2b86aeede"}
TICKS = 14400
DRAWS = range(0, TICKS + 1, 4)
DRAWS_120 = range(0, TICKS + 1, 2)


def draw_ticks(cap):
    # A 240 FPS pass profile is a faster replay of the 60 Hz draws.
    return DRAWS_120 if cap == 120 else DRAWS

GPU_BUDGET_NS = 2_500_000
DIGESTS = ("inputs_sha256", "states_sha256", "poses_sha256")
ARGS = ["--aircraft=jensen-das-ugly-stik-60", "--physics-backend=native", "--rates=full",
        "--start=airborne", "--view=chase", "--weather=calm", "--engine_shadows",
        "--time-of-day=12:00", "--rt=settings", "--capture", "--t=0"]


def durations(r, arm, identity, *, pass_rays=None, cap=60, quality="high"):
    if quality not in ("high", "medium") or (quality == "medium" and (pass_rays or arm == "official_off")):
        raise ValueError("Unsupported circuit preset or profile variant")
    profile = PROFILE if quality == "high" else dict(PROFILE, samples=8, ambient_range_m=3)
    profiling = pass_rays is not None
    if profiling != ("passes" in r) or cap not in ((60, 240) if profiling else (60, 120)):
        raise ValueError("Keep instrumented flights separate from sustained timing")
    draws = draw_ticks(cap)
    backend = r["backend"]["identity"]
    if (r["arm"] != arm or arguments(r) != ARGS or backend["backend"] != "native"
            or backend["binary_sha256"] != identity["dll"]["sha256"]
            or r["engine_sha256"] != identity["exe"]["sha256"]
            or not r["device"] or r["renderer"] != "forward_plus" or r["driver"] != "vulkan"
            or r["viewport"] != [1920, 1080] or r["field"] != "club_field" or r["seed"] != "VQ-RTL"
            or r["lighting"]["mode"] != "astronomical" or r["lighting"]["local_seconds"] != 43200
            or not r["sun"] or not r["exposure"] > 0 or r["pilot_seed"] != 20261021
            or r.get("holds") or r.get("samples") or r.get("shadow_review") or r.get("light_trial")
            or r["ticks"] != TICKS or r["frames"] != len(draws) or r.get("step_ticks", 4) != draws.step
            or not r["distance_m"] >= 500 or not r["clearance_m"] > 0
            or any(not re.fullmatch("[0-9a-f]{64}", value) for value in
                   (backend["binary_sha256"], r["engine_sha256"], *(r[k] for k in DIGESTS)))):
        raise ValueError(f"{arm}: wrong build, native backend, scene or circuit")
    mode, seam, rays = ARMS[arm]
    full = mode == "full"
    if full:
        rays = pass_rays or [profile["samples"], profile["ambient_samples"], profile["specular_samples"]]
    a = r["admission"]
    if (a["route"] != "settings" or a["requested"]["ray_tracing"] != mode
            or a["requested"]["ray_tracing_quality"] != quality or a["effective_mode"] != mode
            or (full and (a["profile"] != profile or not a["self_test"]["passed"]
                          or a["effective_quality"] != quality or not r["traced_field_caster"]
                          or seam not in r["coverage"].values()))
            or (not full and a["reason"] != "off_requested")):
        raise ValueError(f"{arm}: wrong settings or coverage")
    expected = dict(expected_terms(full), light_count=0, lights_matched=0)
    if full:
        expected["ambient_range"] = profile["ambient_range_m"]
    if pass_rays is not None and full:
        expected.update(ambient_samples=rays[1], specular_samples=rays[2])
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
    if full and r["draws"][-1]["count"] - r["draws"][0]["count"] < len(draws):
        raise ValueError("Insufficient Full submissions for the circuit")
    timing = r["timing"]
    expected_span_us = (len(draws) - 1) * 1_000_000 // cap
    if (not timing["cache_deferred_first"] or not timing["cache_deferred_last"]
            or not timing["warmup_us"] >= 10_000_000
            or not timing["submission_span_us"] >= expected_span_us - 250_000):
        raise ValueError(f"{arm}: incomplete warm-up, cache deferral or duration")
    return tagged_intervals(timing["intervals"], draws)


def stats(ns, draws=DRAWS):
    result = distribution(ns)
    tick = draws[result.pop("max_sample") - 1]
    return dict(max_tick=tick, **{key: value / 1e6 for key, value in result.items()})


def excess_windows(delta, draws=DRAWS):
    """Locate consecutive draws above the paired p95 target without filtering any samples."""
    windows = []
    for tick, cost in zip(draws, delta, strict=True):
        if cost <= GPU_BUDGET_NS:
            continue
        if not windows or tick != windows[-1]["last_tick"] + draws.step:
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


def check_engine_receipts(reference, pair):
    if any(reference[key]["sha256"] != digest for key, digest in OFFICIAL.items()):
        raise ValueError("Official pins mismatch")
    check_patched_pair(pair)


def check_patched_pair(pair):
    # Actual PE code and file hashes are checked by the exporter before capture.
    root = str(Path(__file__).resolve().parents[4])
    if root not in sys.path:
        sys.path.insert(0, root)
    from tools.graphics.raytracing import package_windows as windows

    pins = (windows.HERE / "patches.sha256").read_text(encoding="ascii").splitlines()
    hashes = [pair[key]["sha256"] for key in ("editor", "template_release")]
    if (pair["schema"] != 1 or pair["variant"] != "windows-rt"
            or pair["godot_commit"] != windows.PIN or pair["scons_args"] != windows.OPTIONS
            or [row["sha256"] + "  " + row["name"] for row in pair["patches"]] != pins
            or hashes[0] == hashes[1] or any(not re.fullmatch("[0-9a-f]{64}", h) for h in hashes)):
        raise ValueError("Experimental engine pair mismatch")


def official_control(official, off, reference, identity):
    """Compare two native Off runs. The official engine has no RT status API."""
    check_engine_receipts(reference, identity["pair"])
    if (reference["build"] != identity["build"] or reference["build"]["dirty"]
            or reference["omitted"] != [] or identity["omitted"] != []
            or reference["dll"] != identity["dll"] or reference["exe"]["sha256"] == identity["exe"]["sha256"]):
        raise ValueError("Expected two distinct releases of the same complete private circuit")
    control = durations(official, "official_off", reference)
    trial = durations(off, "patched_off", identity)
    same_circuit(official, off)
    baseline = stats(control)
    return dict(pairs=len(control), official_ms=baseline, allowance_ms=max(.1, .01 * baseline["p95"]),
                p95_difference_ms=stats(trial)["p95"] - baseline["p95"],
                patched_minus_official_ms=stats([b - a for a, b in zip(control, trial, strict=True)]))


def compare(off, full, identity, *, quality="high", cap=60):
    draws = draw_ticks(cap)
    control = durations(off, "patched_off", identity, quality=quality, cap=cap)
    trial = durations(full, "full", identity, quality=quality, cap=cap)
    same_circuit(off, full)
    delta = [b - a for a, b in zip(control, trial, strict=True)]
    return dict(pairs=len(control), device=off["device"], preset_decision="inconclusive",
                interval="root viewport GPU, nearest rank", off_ms=stats(control, draws), full_ms=stats(trial, draws),
                full_minus_off_ms=stats(delta, draws), over_2_5_ms_windows=excess_windows(delta, draws))


def repeat_control(off, repeat, full, identity):
    """Keep the initial comparison and report how sensitive it is to the Off run."""
    if identity["build"]["dirty"] or identity["omitted"] != []:
        raise ValueError("The Off repeat needs a clean complete circuit")
    first = durations(off, "patched_off", identity)
    second = durations(repeat, "patched_off", identity)
    trial = durations(full, "full", identity)
    same_circuit(off, repeat)
    same_circuit(off, full)
    if not off["start"] < off["end"] < repeat["start"] < repeat["end"] < full["start"] < full["end"]:
        raise ValueError("Expected separate flights in order Off, Off, Full")
    noise = [b - a for a, b in zip(first, second, strict=True)]
    shared = [b - max(a, r) for a, r, b in zip(first, second, trial, strict=True)]
    return dict(pairs=len(first), repeat_ms=stats(second), repeat_minus_off_ms=stats(noise),
                absolute_change_ms=stats([abs(value) for value in noise]),
                full_minus_repeat_ms=stats([b - a for a, b in zip(second, trial, strict=True)]),
                over_2_5_ms_against_both=excess_windows(shared),
                scope="One Full flight against two baselines. Do not subtract noise or count two trials.")


def power_samples(path, rows):
    """Bind the extra fields to the exact clock samples used for this arm."""
    states = []
    with path.open(encoding="utf-8", newline="") as stream:
        for row, extended in zip(rows, csv.reader(stream, skipinitialspace=True), strict=True):
            if len(extended) != 11 or extended[:8] != row:
                raise ValueError(f"{path}: mismatched GPU polls")
            display, memory, state = extended[8:]
            if (display not in ("Enabled", "Disabled") or int(memory) <= 0
                    or not re.fullmatch(r"P(?:[0-9]|1[0-5])", state)):
                raise ValueError(f"{path}: invalid NVIDIA power state")
            states.append((int(memory), state, display))
    return states


def clock_observations(path, report, zone, *, power=False):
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
        rows = list(csv.reader(stream, skipinitialspace=True))
    for stamp, version, device, _, _, _, speed, _ in rows:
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
    states = power_samples(path.with_name("gpu-raw.csv"), rows) if power else []
    nearby_states = []
    ranges = []
    for t in times:
        left = bisect_right(polls, t - margin) - 1
        right = bisect_left(polls, t + margin)
        nearby = clocks[left:right + 1]
        ranges.append((min(nearby), max(nearby)))
        if power:
            nearby_states.append(set(states[left:right + 1]))
    return driver, ranges, nearby_states


def clock_ranges(path, report, zone):
    driver, ranges, _ = clock_observations(path, report, zone)
    return driver, ranges


def power_context(left, right, delta, draws=DRAWS):
    """Keep transitions and every draw in the count. Polls cannot establish per-draw clocks."""
    def label(values):
        modes = {(memory, state) for memory, state, _ in values}
        return "%d MHz %s" % next(iter(modes)) if len(modes) == 1 else "mixed"

    groups = {}
    windows = []
    for tick, a, b, cost in zip(draws, left, right, delta, strict=True):
        pair = label(a) + " / " + label(b)
        group = groups.setdefault(pair, dict(draws=0, over_2_5_ms=0))
        group["draws"] += 1
        group["over_2_5_ms"] += int(cost > GPU_BUDGET_NS)
        if 9240 <= tick <= 9380:
            if not windows or windows[-1]["modes"] != pair:
                windows.append(dict(first_tick=tick, modes=pair))
            windows[-1]["last_tick"] = tick
    return dict(by_memory_and_state=groups, tick_window=windows,
                display_flags=sorted({flag for arm in (left, right) for values in arm for _, _, flag in values}),
                order="Off / Full. Mixed means multiple memory speeds or power states in nearby polls.")


def clock_context(root, off, full, offset_minutes, *, off_folder="off", power=False, cap=60):
    """Describe clock bias around a checked pair without dropping or rescaling any GPU times."""
    zone = timezone(timedelta(minutes=offset_minutes))
    driver, a, left = clock_observations(root / off_folder / "gpu.csv", off, zone, power=power)
    version, b, right = clock_observations(root / "full/gpu.csv", full, zone, power=power)
    if version != driver:
        raise ValueError("Different NVIDIA drivers across arms")
    draws = draw_ticks(cap)
    control, trial = (tagged_intervals(r["timing"]["intervals"], draws) for r in (off, full))
    delta = [y - x for x, y in zip(control, trial, strict=True)]
    peak = delta.index(max(delta))
    groups = {key: dict(draws=0, over_2_5_ms=0) for key in ("off_higher", "full_higher", "overlap")}
    for (lo, hi), (low, high), cost in zip(a, b, delta, strict=True):
        group = groups["off_higher" if lo > high else "full_higher" if low > hi else "overlap"]
        group["draws"] += 1
        group["over_2_5_ms"] += int(cost > GPU_BUDGET_NS)
    window = [dict(tick=draws[i], off_ms=control[i] / 1e6, full_ms=trial[i] / 1e6,
                   off_mhz=a[i], full_mhz=b[i])
              for i in range(max(0, peak - 2), min(len(delta), peak + 3))]
    result = dict(driver=driver, utc_offset_minutes=offset_minutes, sampled_ranges=groups,
                  peak_neighborhood=window, scope="Nearby NVIDIA polls only. No per-draw clock or adjusted cost.")
    if power:
        result["power"] = power_context(left, right, delta, draws)
    return result


def checked_log(folder, cap, *, automatic=False, capture_id=None, vsync=False, phases=False, desktop=False, gpu_profile=False):
    log, = folder.glob("*/engine.log")
    receipt = json.loads(log.with_name("report.json").read_bytes())
    if automatic and (not capture_id or receipt["capture_id"] != capture_id):
        raise ValueError(f"{folder}: live frame capture ID does not match the checked run")
    content = log.read_bytes()
    args = ["--audio-driver", "Dummy", "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--windowed", "--resolution", "1920x1080", "--single-window"]
    if not vsync:
        args.append("--disable-vsync")
    if gpu_profile:
        args.append("--gpu-profile")
    args.extend(["--max-fps", str(cap), "--"])
    seconds = 10 if phases else 15 if desktop else 60
    tail = ["--warmup=10", f"--t={seconds}"] if automatic else ["--capture", "--t=0"]
    command = receipt["command"]
    if (desktop and len(command) >= 4 and PureWindowsPath(command[0]).name.lower() == "python.exe"
            and command[1] == "-B" and PureWindowsPath(command[2]).name == "club_standard.py"):
        if not (folder / "vulkan.csv").is_file():
            raise ValueError("Missing Vulkan trace from the standard-user diagnostic")
        command = command[3:]
        receipt = dict(receipt, command=command)
    prefix = "--frametimes=" if automatic else "--out="
    if (not receipt["ok"] or not receipt["complete"] or receipt["process_exit"] != 0
            or hashlib.sha256(content).hexdigest() != receipt["log_sha256"]
            or command[1:-1] != args + ARGS[:-2] + tail or not command[-1].startswith(prefix)):
        raise ValueError(f"{folder}: failed check, unexpected arguments or modified engine log")
    return content.decode("utf-8", errors="replace").splitlines(), receipt


def check_processes(arms, receipts):
    """Include setup, warm-up and shutdown when checking for concurrent GPU work."""
    spans = []
    for name, receipt in receipts.items():
        stamp = datetime.fromisoformat(receipt["started_utc"])
        if stamp.utcoffset() != timedelta(0):
            raise ValueError(f"{name}: expected a UTC launch time")
        start = stamp.timestamp()
        end = start + receipt["elapsed_seconds"]
        if not (math.isfinite(end) and start <= arms[name]["start"] < arms[name]["end"] <= end):
            raise ValueError(f"{name}: measured flight outside checked process lifetime")
        spans.append((start, end))
    spans.sort()
    if any(before[1] > after[0] for before, after in zip(spans, spans[1:])):
        raise ValueError("Checked processes overlap during GPU measurements")


def gpu_receipts(root, arms, *, pass_caps=None, alternating=False, cap=60):
    receipts = {}
    ids, paths, executables, bindings = set(), set(), {}, {}
    for name, report in arms.items():
        folder = root / name
        if pass_caps is None:
            lines, receipt = checked_log(folder, cap)
        else:
            lines, receipt = checked_log(folder, pass_caps[name], gpu_profile=True)
        receipts[name] = receipt
        command, capture = receipt["command"], receipt["capture_id"]
        target = PureWindowsPath(command[-1].removeprefix("--out="))
        executable = PureWindowsPath(command[0])
        version = "4.8.beta2.official" if name == "official" else "4.8.beta.custom_build"
        suffix = PureWindowsPath(name, "result.json").parts
        if (not lines or not lines[0].startswith(f"Godot Engine v{version}.cafc17a19 ")
                or lines.count(f"Club circuit 14400 ticks, {len(draw_ticks(cap))} draws") != 1
                or command[command.index("--") + 1:] != report["arguments"]
                or not target.is_absolute() or target.parts[-len(suffix):] != suffix
                or not capture or capture in ids or target in paths):
            raise ValueError(f"{name}: wrong engine, output, capture or incomplete circuit")
        ids.add(capture)
        paths.add(target)
        executables[name] = executable
        digests = [line.split()[-1] for line in lines if line.startswith("Club result SHA256 ")]
        if "capture_id" in report or "executable" in report or digests:
            if (report.get("capture_id") != capture or PureWindowsPath(report["executable"]) != executable
                    or digests != [hashlib.sha256((folder / "result.json").read_bytes()).hexdigest()]):
                raise ValueError(f"{name}: result does not belong to the checked process")
            bindings[name] = "capture ID, executable, output path and logged digest"
        else:
            bindings[name] = "legacy output path only"
    if alternating or "repeat/off" in arms or pass_caps is not None:
        if "legacy output path only" in bindings.values():
            raise ValueError("This diagnostic requires capture IDs and result digests for every arm")
        check_processes(arms, receipts)
    patched = {exe for key, exe in executables.items() if key != "official"}
    if len(patched) != 1 or executables.get("official") in patched:
        raise ValueError("Expected one patched executable and a distinct official executable")
    return bindings


def alternating_pairs(root, offset_minutes, *, power=False, quality="high", cap=60):
    """Measure three independent pairs. No two flights may share a receipt or overlap."""
    names = [p.parent.name for p in root.glob("*/identity.json")]
    if len(names) != 3:
        raise ValueError("Expected exactly three pair directories with build identities")
    identity = json.loads((root / names[0] / "identity.json").read_bytes())
    if identity["build"]["dirty"] or identity["omitted"] != []:
        raise ValueError("Alternating pairs need a clean full-asset circuit")
    arms = {f"{name}/{mode}": json.loads((root / name / mode / "result.json").read_bytes())
            for name in names for mode in ("off", "full")}
    draws = draw_ticks(cap)
    gpu_receipts(root, arms, alternating=True, cap=cap)
    names.sort(key=lambda name: arms[name + "/off"]["start"])
    previous = None
    repeats = {}
    results = []
    for name in names:
        folder = root / name
        if json.loads((folder / "identity.json").read_bytes()) != identity:
            raise ValueError(f"{name}: different benchmark build")
        off, full = arms[name + "/off"], arms[name + "/full"]
        same_circuit(arms[names[0] + "/off"], off)
        order = sorted(("off", "full"), key=lambda key: arms[f"{name}/{key}"]["start"])
        pair = compare(off, full, identity, quality=quality, cap=cap)
        if previous is not None:
            first = arms[name + "/" + order[0]]
            if order == results[-1]["order"] or first["start"] <= previous["end"]:
                raise ValueError("Expected three chronological pairs with alternating launch order")
            # Reversing launch order also gives an adjacent repeat of each arm.
            before, after = (tagged_intervals(r["timing"]["intervals"], draws) for r in (previous, first))
            repeats[order[0]] = stats([abs(x - y) for x, y in zip(before, after, strict=True)], draws)
        previous = arms[name + "/" + order[1]]
        clocks = clock_context(folder, off, full, offset_minutes, power=power, cap=cap)
        if power and clocks["power"]["display_flags"] != ["Enabled"]:
            raise ValueError(f"{name}: inactive display during alternating GPU measurement")
        if results and clocks["driver"] != results[0]["clock_context"]["driver"]:
            raise ValueError("Different NVIDIA drivers across pairs")
        results.append(dict(name=name, order=order, clock_context=clocks, **pair))
    costs = [pair["full_minus_off_ms"]["p95"] for pair in results]
    return dict(quality=quality, cap=cap, pairs=results, paired_p95_ms=costs, adjacent_absolute_change_ms=repeats,
                within_gpu_budget=max(costs) <= GPU_BUDGET_NS / 1e6,
                scope="GPU timing only. Check Off variation, CPU, allocation peaks and presentation separately.")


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


def vulkan_summary(path, pid, hz, first, last, draw_span):
    """Use the observed desktop span for presents and the complete device lifetime for allocations."""
    with path.open(encoding="ascii", newline="") as f:
        device, *rows, end = csv.reader(f)
    numbered = len(end) == 7
    if (len(device) != 4 or len(end) not in (6, 7)
            or device[0] != "device" or list(map(int, device[2:])) != [pid, hz] or end[0] != "end"
            or not int(device[1]) < first < last < int(end[1])):
        raise ValueError("Wrong process, clock or device lifetime")
    blocks = Counter()
    current = peak = count = local_count = chain = 0
    presented = []
    outputs = {}
    ordinal = 0
    for kind, *values in rows:
        qpc, *data = map(int, values)
        if not int(device[1]) <= qpc <= int(end[1]):
            raise ValueError("Event outside device lifetime")
        if kind in ("alloc", "free"):
            size, recorded = data
            sign = 1 if kind == "alloc" else -1
            count += int(sign > 0)
            local_count += int(sign > 0 and size > 0)
            blocks[size] += sign
            current += sign * size
            if size < 0 or blocks[size] < 0 or recorded != current:
                raise ValueError("Invalid allocation history")
            peak = max(peak, current)
        elif kind == "chain":
            generation, width, height, mode = data
            if generation != chain + 1 or first <= qpc <= last:
                raise ValueError("Unexpected swapchain transition")
            chain = generation
        elif kind == "present":
            ordinal += 1
            done, generation, image, status, *ids = data
            if ids != ([ordinal] if numbered else []):
                raise ValueError("Non-consecutive present ID")
            if not chain or generation != chain or not qpc <= done <= int(end[1]) or image < 0 or status:
                raise ValueError("Invalid or failed present")
            if first <= qpc <= last:
                if (width, height) != (1920, 1080):
                    raise ValueError("Unexpected swapchain size")
                presented.append((qpc, done, mode, ordinal))
        elif kind == "output":
            generation, present_id, domain, clock_id, stamp, complete = data
            if (not numbered or not chain or generation != chain or not 1 <= present_id <= ordinal
                    or present_id in outputs or complete != 1 or stamp < 0):
                raise ValueError("Invalid presentation timing report")
            outputs[present_id] = (generation, domain, clock_id, stamp)
        else:
            raise ValueError("Unknown Vulkan event")
    if numbered and int(end[-1]) != ordinal:
        raise ValueError("Missing present records")
    if +blocks or not peak or list(map(int, end[2:6])) != [peak, count, count, 0]:
        raise ValueError("Incomplete allocation history")
    gaps = [(b[0] - a[0]) * 1000 / hz for a, b in zip(presented, presented[1:])]
    # Present starts and composed IDs can straddle either boundary by one draw.
    if (abs(len(presented) - draw_span) > 2 or not gaps or min(gaps) <= 0 or sum(gaps) < 13900
            or len({row[2] for row in presented}) != 1):
        raise ValueError("Incomplete presentation series")
    summary = dict(device_local_peak_mib=peak / 2**20, allocations=count, device_local_allocations=local_count,
                swapchain_mode=presented[0][2], present_calls=len(presented),
                intervals_ms=distribution(gaps), over_25_ms=sum(t > 25 for t in gaps),
                numbered=numbered, call_ms=distribution([(b - a) * 1000 / hz for a, b, _, _ in presented]))
    if outputs:
        first_id, last_id = presented[0][-1], presented[-1][-1]
        reports = [outputs.get(i) for i in range(first_id, last_id + 1)]
        if None in reports or len({r[:3] for r in reports}) != 1:
            raise ValueError("Missing presentation result or mixed time domains")
        # A zero stage timestamp means unavailable. It cannot establish a drop.
        times = [row[-1] for row in reports if row[-1]]
        intervals = [(b - a) / 1e6 for a, b in zip(times, times[1:])]
        if not intervals or min(intervals) < 0 or sum(intervals) < 13900:
            raise ValueError("Invalid first-pixel output intervals")
        # Two complete, nonzero reports can still carry the same timestamp.
        # Keep this inconclusive even when every desktop marker was observed.
        repeated = intervals.count(0)
        if repeated:
            raise ValueError(f"{repeated} repeated first-pixel output timestamps in present IDs "
                             f"{first_id}–{last_id}. Drop count unresolved")
        missing = len(reports) - len(times)
        summary["first_pixel_out"] = dict(first_id=first_id, last_id=last_id, reported=len(times),
                unavailable=missing, dropped=None if missing else 0, intervals_ms=distribution(intervals),
                over_25_ms=sum(t > 25 for t in intervals))
    return summary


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
    result = dict(observed_draws=len(changed), first_draw=rows[0][-1], last_draw=previous_draw,
                unobserved_draws=previous_draw - rows[0][-1] + 1 - len(changed),
                repeated_updates=len(rows) - len(changed), coalesced_updates=coalesced, seconds=span,
                changes_per_second=len(intervals) / span, change_ms=distribution(intervals),
                scope="Desktop image changes only. Unobserved draws include any observer losses.")
    trace = path.with_name("vulkan.csv")
    if trace.exists():
        result["vulkan"] = vulkan_summary(trace, marker["pid"], frequency, changed[0], changed[-1],
                                          previous_draw - rows[0][-1])
    return result


def live(folder, circuit, *, vsync=False, phases=False, desktop=False):
    """Check ordinary process timing independently of the manually stepped GPU frames."""
    from native_summary import rendering_gate, validate_native_report

    frames = json.loads((folder / "frames.json").read_text(encoding="utf-8"))
    errors, result = validate_native_report(frames)
    if errors or result is None or not rendering_gate(frames)["eligible"]:
        raise ValueError(f"{folder}: invalid live frame report or render progress {errors[:2]}")
    lines, receipt = checked_log(folder, frames["max_fps"], automatic=True, capture_id=frames["capture_id"],
                                    vsync=vsync, phases=phases, desktop=desktop)
    executable = receipt["command"][0]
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
    parser.add_argument("--cap", type=int, choices=(60, 120), default=60, help="Expected GPU circuit cadence in frames per second")
    parser.add_argument("--quality", choices=("high", "medium"), default="high", help="Expected RT preset for a single GPU pair or alternating pairs")
    parser.add_argument("--alternating", action="store_true", help="Read exactly three pair directories in launch order")
    parser.add_argument("--repeat-off", action="store_true", help="Check repeat/off/result.json between Off and Full")
    parser.add_argument("--clock-offset-minutes", type=int, help="Read both GPU arms' gpu.csv using local time minus UTC in minutes")
    parser.add_argument("--power-context", action="store_true", help="Check extended gpu-raw.csv beside each paired gpu.csv")
    parser.add_argument("--wait-control", action="store_true", help="Read only the two instrumented ten-second Off flights")
    parser.add_argument("--desktop", choices=("liveoff", "livefull"), help="Read a separate 15 s desktop marker run")
    args = parser.parse_args()
    if args.quality != "high" and args.live:
        parser.error("Live runs require High")
    if (args.quality != "high" or args.cap != 60) and (args.official or args.repeat_off or args.wait_control or args.desktop):
        parser.error("These controls require the standard 60 FPS High circuit")
    if args.alternating and (args.clock_offset_minutes is None or args.live or args.official or args.repeat_off
                             or args.wait_control or args.desktop):
        parser.error("--alternating requires --clock-offset-minutes and a separate three-pair directory")
    if args.power_context and args.clock_offset_minutes is None:
        parser.error("--power-context requires --clock-offset-minutes")
    if args.sync_control and not args.live:
        parser.error("--sync-control requires --live")
    if (args.wait_control or args.desktop) and (args.live or args.official or args.repeat_off
                                               or args.clock_offset_minutes is not None or (args.wait_control and args.desktop)):
        parser.error("Run each diagnostic separately from GPU and uninstrumented live timing")
    try:
        if args.alternating:
            result = alternating_pairs(args.directory, args.clock_offset_minutes, power=args.power_context, quality=args.quality, cap=args.cap)
            print(json.dumps(result, indent=2, allow_nan=False))
            return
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
        arms = {"off": reports[0], "full": reports[1]}
        if args.repeat_off:
            arms["repeat/off"] = json.loads((args.directory / "repeat/off/result.json").read_bytes())
        if args.official:
            arms["official"] = json.loads((args.directory / "official/result.json").read_bytes())
        bindings = gpu_receipts(args.directory, arms, cap=args.cap)
        result = compare(*reports, quality=args.quality, cap=args.cap)
        result["gpu_receipt_binding"] = bindings
        if args.repeat_off:
            result["off_repeat"] = repeat_control(arms["off"], arms["repeat/off"], arms["full"], reports[2])
        if args.official:
            reference = json.loads((args.directory / "official.json").read_bytes())
            official = arms["official"]
            result["official_control"] = official_control(official, reports[0], reference, reports[2])
        if args.clock_offset_minutes is not None:
            result["clock_context"] = clock_context(
                args.directory, reports[0], reports[1], args.clock_offset_minutes, power=args.power_context, cap=args.cap)
            if args.repeat_off:
                result["off_repeat"]["clock_context"] = clock_context(
                    args.directory, arms["repeat/off"], arms["full"], args.clock_offset_minutes,
                    off_folder="repeat/off", power=args.power_context)
            if args.official:
                driver, _, _ = clock_observations(
                    args.directory / "official/gpu.csv", official, timezone(timedelta(minutes=args.clock_offset_minutes)),
                    power=args.power_context)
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
