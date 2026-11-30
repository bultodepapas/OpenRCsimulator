"""Verify one completed native visual follow-up archive from the repository root.

The input archive remains compressed. Install Pillow and NumPy in the graphics
Python environment. Pass the full candidate Git commit and a new JSON output path.
"""
import argparse
import hashlib
import io
import json
import math
import re
import statistics
import subprocess
from pathlib import Path
from zipfile import ZipFile

import numpy as np
from PIL import Image


BASE = "a46dc92c99e9ac8d7780548cb2d06139e6e3ce92"
WIDTH_ONLY = "7e7645d89dde8ca754f24911e101b7eaafe82252"
CURRENT_MAIN = "d57e8b44cd7a8179788e84397de333a93c9ceab6"
COMPONENT_FIXTURE = "research/performance/native_visual_audit/capture_followup.gd"
COMPONENT_FIXTURE_SHA256 = "40f09fbfba5ca814f3a41b513e8705b1e9c87ad55564e5a349e755764f252581"
ENGINE = "v4.8.beta2.official.cafc17a19"
SIZE = (1920, 1080)
BLOCKS = ("1-baseline", "2-candidate", "3-candidate", "4-baseline")
SHADERS = {
    "app/render/lake/lily_pad.gdshader",
    "app/render/lens/rain_streaks.gdshader",
    "app/render/rotor/heli_night_rotor.gdshader",
}
# The independent reader owns this roster. Twelve candidate shaders stay active
# in both arms when only the three component shaders are replaced by main.
CURRENT_CHANGES = {
    "app/assets/vehicle-paints/turbo-lumber-evolution/aserradero.gdshader",
    "app/render/ground.gdshader",
    "app/render/lake/bank.gdshader",
    "app/render/lake/lily_pad.gdshader",
    "app/render/lake/water.gdshader",
    "app/render/landscape_upgrade/countryside_surface.gdshader",
    "app/render/landscape_upgrade/ridge_haze.gdshader",
    "app/render/lens/lens_film.gdshader",
    "app/render/lens/rain_streaks.gdshader",
    "app/render/rotor/heli_night_rotor.gdshader",
    "app/render/weather/rain_curtain.gdshader",
    "app/render/windsock_deformation.gdshaderinc",
    "app/render/world/moon_disc.gdshaderinc",
    "app/scenery/building_roofs.gdshader",
    "app/scenery/pit_shelter_roof.gdshader",
}
HARNESSES = {
    "research/performance/native_visual_audit/followup_capture.py",
    COMPONENT_FIXTURE,
    "tools/graphics/native_visual_audit.py",
    "tools/godot/run_checked.py",
    "tools/godot/resource_samples.py",
}
VIEWS = {
    "lily": ["lily_crest", "lily_trough", "lily_calm", "lily_field_t3"],
    "rain": ["rain_volume", "rain_near_d3", "rain_far_d12", "rain_off"],
    "rotor": ["rotor_shallow_p0", "rotor_shallow_p90", "rotor_faceon_p0", "rotor_offaxis",
              "rotor_spin_positive", "rotor_spin_negative", "rotor_backside"],
}
DRIVERS = {
    "gl_compatibility": ("OpenGL", "Compatibility", "opengl3"),
    "forward_plus": ("Vulkan", "Forward+", "vulkan"),
}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def git_bytes(revision, name):
    return subprocess.check_output(["git", "show", f"{revision}:{name}"])


def near(a, b):
    return math.isclose(a, b, rel_tol=1.e-10, abs_tol=1.e-9)


def verify_runtime_manifest(raw, candidate):
    """Verify checkout-byte hashes, including files with explicit CRLF attributes."""
    manifest = json.loads(raw)
    tree = subprocess.check_output(["git", "ls-tree", "-r", "-z", candidate, "--", "app", "assets"])
    blobs = {}
    for entry in tree.split(b"\0"):
        if entry:
            header, path = entry.split(b"\t", 1)
            mode, kind, oid = header.split()
            require(kind == b"blob" and mode in (b"100644", b"100755"), "Nonregular runtime path")
            blobs[path.decode()] = oid.decode()
    require(isinstance(manifest, dict) and set(manifest) == set(blobs), "Runtime manifest roster differs from Git")
    # cat-file --filters resolves checkout contents, including nested attributes.
    # One blob at a time bounds reader memory even for a multi-gigabyte tree.
    git = ["git", "--attr-source=" + candidate, "-c", "core.autocrlf=false", "-c", "core.eol=lf",
           "cat-file", "--filters"]
    for path, oid in blobs.items():
        with subprocess.Popen([*git, "--path=" + path, oid], stdout=subprocess.PIPE) as proc:
            actual = hashlib.file_digest(proc.stdout, "sha256").hexdigest()
            require(proc.wait() == 0 and actual == manifest[path], "Runtime checkout bytes differ: " + path)
    return {"files": len(blobs), "sha256": digest(raw)}


def verify_ablation(read, plan, source):
    require(json.loads(read("plan.json")) == plan, "Stored plan disagrees with the completed summary")
    require(plan["runtime_input_mode"] == "clean_committed_checkout", "Expected captured committed runtime")
    require(plan["viewport"] == list(SIZE) and plan["environment"] == {
        "OPENRC_SCENERY": "on", "OPENRC_SCENERY_AUDIO": "off", "OPENRC_SCENERY_BIRDS": "off",
        "OPENRC_SCENE_DETAIL": "medium", "LP_NUM_THREADS": "2", "LIBGL_ALWAYS_SOFTWARE": "1",
    }, "Ablation viewport or environment changed")
    sides = ["baseline", "candidate", "candidate", "baseline"]
    require(plan["order"] == sides and [b["block"] for b in plan["blocks"]] == list(BLOCKS)
            and [b["variant"] for b in plan["blocks"]] == sides, "Incorrect ablation launch order")
    for field, expected in (("changed_runtime_paths", CURRENT_CHANGES), ("variant_shader_paths", SHADERS),
                            ("held_candidate_changes", CURRENT_CHANGES - SHADERS)):
        require(sorted(plan[field]) == sorted(expected), "Incorrect ablation roster: " + field)
    require(source["harness"][COMPONENT_FIXTURE] == COMPONENT_FIXTURE_SHA256, "Unexpected component fixture")
    checked = verify_runtime_manifest(read("candidate-runtime-sha256.json"), plan["candidate_head"])
    return {"baseline_shader_commit": CURRENT_MAIN, "held_runtime_commit": plan["candidate_head"],
            "replaced_in_baseline": sorted(SHADERS), "held_candidate_changes": sorted(CURRENT_CHANGES - SHADERS),
            "candidate_runtime_manifest": checked}


def verify_bound_shader(block, workload, report, source):
    path = {"lily": "app/render/lake/lily_pad.gdshader", "rain": "app/render/lens/rain_streaks.gdshader",
            "rotor": "app/render/rotor/heli_night_rotor.gdshader"}[workload]
    resource_path = "res://" + path.removeprefix("app/")
    require(all(row["controls"]["shader"] == resource_path for row in report["records"]),
            "Unexpected bound component shader in " + block)
    side = "base" if block.endswith("-baseline") else "candidate"
    require(report["active_shader_sha256"] == source[side][path], "Bound shader file digest differs in " + block)
    return {"path": resource_path, "sha256": report["active_shader_sha256"]}


def identity(read, baseline, candidate):
    recorded = json.loads(read("source-identity.json"))
    expected_changes = {BASE: SHADERS, WIDTH_ONLY: {"app/render/lens/rain_streaks.gdshader"},
                        CURRENT_MAIN: CURRENT_CHANGES}[baseline]
    changed = subprocess.check_output(["git", "diff", "--no-renames", "--name-only", "-z",
                                       baseline, candidate, "--", "app", "assets"])
    require({p.decode() for p in changed.split(b"\0") if p} == expected_changes,
            "The comparator has unexpected production source changes")
    for group, commit, paths in (("base", baseline, SHADERS), ("candidate", candidate, SHADERS),
                                 ("harness", candidate, HARNESSES)):
        require(set(recorded[group]) == paths, "Unexpected " + group + " source roster")
        for path in sorted(paths):
            require(digest(git_bytes(commit, path)) == recorded[group][path], "Git identity differs: " + path)
    return recorded


def sampler_identity(resources, exit_code):
    samples = resources["samples"]
    require(isinstance(resources["pid"], int) and resources["pid"] > 0 and
            math.isfinite(resources["process_create_time"]) and resources["process_create_time"] > 0 and
            len(samples) >= 2, "A launched process identity and two retained samples are required")
    status = resources["identity_status"]
    if status == "verified":
        return
    # A poll that finds the original process gone is discarded. Earlier verified
    # samples still describe this successfully exited invocation's sampled window.
    require(status == "process_exited" and exit_code == 0 and resources["stop_reason"] == "process_exited"
            and resources["required_coverage"] == "partial" and not resources["capped"],
            "Unavailable, reused or inconsistent process identity")
    times = [sample["elapsed_seconds"] for sample in samples]
    require(all(math.isfinite(t) and t >= 0 for t in times) and times == sorted(times) and
            times[-1] <= resources["invocation"]["elapsed_seconds"] + 0.01,
            "Terminal-exit telemetry has no consistent pre-exit sample window")


def verify_process(read, block, observation, report, renderer, workload, source):
    checked = observation["checked_report"]
    require(checked.startswith(block + "/checks/capture/"), "Incorrect checked report")
    contents = read(checked)
    require(digest(contents) == observation["checked_report_sha256"], "Checked report hash differs")
    verdict = json.loads(contents)
    require(verdict["ok"] and verdict["complete"] and verdict["process_exit"] == 0 and
            verdict["exit_code"] == 0 and verdict["reason"] == "passed" and verdict["counts"]["error"] == 0,
            "Capture did not exit naturally and successfully")
    folder = checked.rsplit("/", 1)[0] + "/"
    log_bytes = read(folder + "engine.log")
    require(digest(log_bytes) == verdict["log_sha256"] and len(log_bytes) == verdict["log_bytes"],
            "Engine log integrity mismatch")
    log = log_bytes.decode(errors="replace").splitlines()
    require(any(line.startswith("Godot Engine " + ENGINE + " -") for line in log), "Wrong engine build")
    api, label, driver = DRIVERS[renderer]
    device = [line for line in log if line.startswith(api + " ") and f" - {label} - Using Device" in line
              and re.search(r"\b(llvmpipe|lavapipe)\b", line, re.IGNORECASE)]
    require(len(device) == 1 and device[0] == observation["device"], "Software device log disagrees")
    require(re.search(r"\b(llvmpipe|lavapipe)\b", report["adapter"], re.IGNORECASE) and
            report["method"] == renderer and report["driver"].lower() == driver, "Renderer readback disagrees")
    engine = report["engine"]
    require((engine["major"], engine["minor"], engine["status"], engine["build"]) == (4, 8, "beta2", "official")
            and engine["hash"].startswith("cafc17a19"), "Engine readback disagrees")
    require(any("Native follow-up complete: " + workload in line for line in log), "Missing native finish marker")
    resource_record = verdict["resources"]
    resource_bytes = read(folder + resource_record["file"])
    require(resource_record["published"] and len(resource_bytes) == resource_record["bytes"] and
            digest(resource_bytes) == resource_record["sha256"], "Resource evidence integrity mismatch")
    resources = json.loads(resource_bytes)
    invocation = resources["invocation"]
    for k in ("capture_id", "command", "cwd", "started_utc", "process_exit", "reason", "log_sha256"):
        require(invocation[k] == verdict[k], "Sampler invocation mismatch: " + k)
    require(resources["capture_id"] == verdict["capture_id"], "Sampler capture IDs differ")
    sampler_identity(resources, verdict["process_exit"])
    for filename in ("run_checked.py", "resource_samples.py"):
        require(resources["tool_source_sha256"][filename] == source["harness"]["tools/godot/" + filename],
                "Sampler tool source disagrees: " + filename)
    samples = resources["samples"]
    require(len(samples) == resources["sample_count"] == resource_record["sample_count"] and len(samples) >= 2,
            "Insufficient resource samples")
    summary = resources["summary"]
    require(summary == resource_record["summary"], "Resource summaries disagree")
    rss = max(s["rss_bytes"] for s in samples if s.get("rss_bytes") is not None)
    require(rss > 0 and rss == summary["peaks"]["rss_bytes"], "Peak process RSS disagrees")
    total_cpu = 0.0
    for key in ("cpu_user_seconds", "cpu_system_seconds"):
        counter = [s[key] for s in samples if s.get(key) is not None]
        require(len(counter) >= 2 and key not in summary["counter_resets"] and
                all(a <= b for a, b in zip(counter, counter[1:])), "Invalid process CPU counter: " + key)
        difference = counter[-1] - counter[0]
        require(near(difference, summary["counter_deltas"][key]), "Process CPU delta disagrees")
        total_cpu += difference
    shown = observation["process_including_startup_and_captures"]
    require(shown["sampled_peak_rss_bytes"] == rss and near(total_cpu, shown["sampled_cpu_seconds"]) and
            len(samples) == shown["sample_count"] and resources["required_coverage"] == shown["coverage"],
            "Observed process metrics disagree")
    return {"device": device[0], "adapter": report["adapter"], "engine": engine,
            "warn_count": verdict["counts"]["warning"], "natural_exit": True,
            "sample_count": len(samples), "sampled_peak_rss_bytes": rss, "sampled_cpu_seconds": total_cpu,
            "coverage": resources["required_coverage"], "capture_id": verdict["capture_id"],
            "sampler_identity_status": resources["identity_status"], "sampler_stop_reason": resources["stop_reason"],
            "first_last_sample_elapsed_s": [samples[0]["elapsed_seconds"], samples[-1]["elapsed_seconds"]]}


def verify_metrics(bench, recorded):
    require(bench["timing_valid"] and bench["render_timing_enabled"] and bench["warmup_frames"] >= 60 and
            bench["warmup_usec"] >= 3_000_000, "Warm-up or timing guard failed")
    names = ("frame_ms_raw", "viewport_cpu_ms_raw", "viewport_gpu_ms_raw")
    for metric in names:
        values = bench[metric]
        require(len(values) == 31 and all(math.isfinite(v) and v >= 0 for v in values), "Invalid " + metric)
    wall = bench["frame_ms_raw"][1:]
    require(min(bench["frame_ms_raw"]) > 0, "Frame intervals must be positive")
    ordered = sorted(wall)
    result = {"samples_after_bootstrap": len(wall),
              "throughput_fps": 1000 * len(wall) / sum(wall),
              "median_render_loop_fps": statistics.median(1000 / ms for ms in wall),
              "wall_ms_p50": statistics.median(wall), "wall_ms_p95": ordered[math.ceil(.95 * len(wall)) - 1],
              "wall_ms_worst": max(wall)}
    for resource, field, median_key in [("cpu", names[1], "viewport_cpu_positive_poll_ms_median"),
                                      ("gpu", names[2], "viewport_gpu_poll_ms_median_freshness_unverified")]:
        usable = [v for v in bench[field][1:] if v > 0]
        result["viewport_" + resource + "_positive_polls"] = len(usable)
        result[median_key] = statistics.median(usable) if usable else None
    for original, key in (("video_memory", "engine_video_memory_bytes"), ("draws", "draw_calls"),
                          ("visible_draws", "visible_draws"), ("shadow_draws", "shadow_draws"),
                          ("primitives", "primitives")):
        result[key] = bench[original]
    for key, calculated in result.items():
        actual = recorded[key]
        require(calculated == actual if calculated is None or actual is None else near(calculated, actual),
                "Rendered metric mismatch: " + key)
    result.update(warmup_frames=bench["warmup_frames"], warmup_usec=bench["warmup_usec"])
    return result


def decode(data):
    with Image.open(io.BytesIO(data)) as img:
        require(img.format == "PNG" and img.size == SIZE, "Invalid image dimensions or format")
        return np.asarray(img.convert("RGB"))


def camera_xy(point, state):
    eye, at = (np.asarray(state[k], dtype=float) for k in ("eye", "at"))
    forward = at - eye
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, [0, 1, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, forward)
    direction = np.asarray(point, dtype=float) - eye
    factor = 540 / math.tan(math.radians(state["fov"] / 2)) / np.dot(direction, forward)
    return [960 + factor * np.dot(direction, right), 540 - factor * np.dot(direction, up)]


def held_state(workload, row):
    control, view = row["controls"], row["view"]
    if workload == "lily":
        require([control["pad_count"], control["flower_count"]] == [105, 14]
                and control["shader"] == "res://render/lake/lily_pad.gdshader", "Unrecognized plant binding")
        expected_count = 0 if view == "lily_calm" else 2
        require(len(control["wave_counts"]) >= 3 and set(control["wave_counts"]) == {expected_count},
                "Plant/water wave inputs disagree")
        east, _, south = control["pad_position"]
        sample = min(1, max(0, control["selected_pad_shore_m"] / control["shore_fade_m"]))
        fade = sample * sample * (3 - 2 * sample)
        def height(time):
            total = 0.
            for wave, phase in zip(control["wave_params"][:expected_count], control["wave_phases"]):
                amplitude, wavelength, period, angle = wave
                at = east * math.sin(angle) - south * math.cos(angle)
                total += amplitude * math.sin(math.tau * (at / wavelength - time / period) + phase)
            return total * fade
        height_now = height(row["clock_s"])
        require(math.isclose(height_now, control["selected_pad_wave_m"], abs_tol=2.e-6),
                "Actual pad position, shore and stock clock disagree with held wave")
        if view in ("lily_crest", "lily_trough"):
            extrema = (max if view == "lily_crest" else min)(height(i / 240) for i in range(960))
            require(math.isclose(extrema, height_now, abs_tol=2.e-6), "Named view omits its selected pad extremum")
        elif view == "lily_calm":
            require(control["selected_pad_wave_m"] == 0, "Calm wave is nonzero")
    elif workload == "rain":
        require(control["width_m"] > 0 and math.isclose(control["width_m"], .009, abs_tol=1.e-7)
                and control["quality"] == "medium" and control["view"] == "pilot"
                and control["glasses"] is False and row["fov"] == 50, "Rain volume configuration differs")
        require(control["visible"] == (view != "rain_off"), "Rain visibility disagrees")
        if view in ("rain_near_d3", "rain_far_d12"):
            depth = 3 if view == "rain_near_d3" else 12
            require(control["box_centre"] == [0, 0, -depth] and control["visible_instances"] == 1,
                    "Isolated streak depth/count differs")
    else:
        phase = math.pi / 2 if view == "rotor_shallow_p90" else 0
        cosine = {"rotor_faceon_p0": 1, "rotor_backside": -.2}.get(view, .2)
        center = [1.9, 1.1, -8] if view == "rotor_offaxis" else [0, 0, -14.8083564]
        speed = {"rotor_spin_positive": 60, "rotor_spin_negative": -60}.get(view, 0)
        require(control["omega_rad_s"] == speed and math.isclose(control["phase_rad"], phase, abs_tol=1.e-6)
                and math.isclose(control["axis_cosine"], cosine, abs_tol=1.e-6)
                and np.allclose(control["mount_position"], center, rtol=0, atol=1.e-6)
                and (control["top_side"], control["bottom_side"]) == (1., -1.) and
                row["eye"] == [0., 0., 0.] and row["at"] == [0., 0., -1.], "Rotor pose or sidedness differs")


def bounds(mask):
    ys, xs = np.nonzero(mask)
    return [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())] if len(xs) else None


def distribution(diff):
    require(diff.size > 0, "Empty image or measurement crop")
    return {"nonzero_pixels": int(np.any(diff != 0, axis=2).sum()), "rgb_L1": int(np.abs(diff).sum()),
            "peak_abs_channel": int(np.abs(diff).max())}


def view_changes(read_image, old_block, new_block, view, row):
    old, new = (read_image(b, view) for b in (old_block, new_block))
    diff = new - old
    result = distribution(diff)
    result["change_box_xyxy"] = bounds(np.any(diff != 0, axis=2))
    if view in ("rain_near_d3", "rain_far_d12"):
        result["relative_to_own_held_off"] = {}
        for block, im in ((old_block, old), (new_block, new)):
            signal = im - read_image(block, "rain_off")
            result["relative_to_own_held_off"][block] = {
                **distribution(signal), "bounds": bounds(np.any(signal != 0, axis=2)),
                "sum_signed_rgb_DN": int(signal.sum())}
    if view.startswith("lily_"):
        for key in ("pad_position", "flower_position"):
            x, y = camera_xy(row["controls"][key], row)
            sx = slice(max(0, int(x - 40)), min(1920, int(x + 41)))
            sy = slice(max(0, int(y - 40)), min(1080, int(y + 41)))
            region = diff[sy, sx]
            result[key] = {"source_center_pixel": [x, y],
                           "diff_40px_square_radius": distribution(region) if region.size else None}
    if view.startswith("rotor_"):
        result["relative_to_background"] = {}
        for block, im in ((old_block, old), (new_block, new)):
            bg = np.median(im[:8, :32], axis=(0, 1)).astype(np.int16)
            signal = im - bg
            peak = signal.max(axis=2)
            result["relative_to_background"][block] = {
                "background": bg.tolist(), **distribution(signal),
                "above_bg_4DN_pixels": int((peak > 4).sum()), "above_bg_16DN_pixels": int((peak > 16).sum()),
                "above_bg_64DN_pixels": int((peak > 64).sum()), "bbox_16DN": bounds(peak > 16),
                "signed_rgb_DN": signal.sum(axis=(0, 1)).tolist()}
    return result


def inspect(archive, candidate):
    require(re.fullmatch("[0-9a-f]{40}", candidate), "Full candidate Git commit required")
    with ZipFile(archive) as zipped:
        members = zipped.namelist()
        require(len(set(members)) == len(members), "Duplicate ZIP member")
        summaries = [path for path in members if path == "summary.json" or
                     (path.endswith("/summary.json") and "/checks/" not in path)]
        require(len(summaries) == 1, "One completed native summary required")
        prefix = summaries[0][:-len("summary.json")]
        read = lambda member: zipped.read(prefix + member)
        summary = json.loads(read("summary.json"))
        plan = summary["plan"]
        baseline = plan["base_commit"]
        workload, renderer = plan["workload"], plan["renderer"]
        require(summary["complete"] and plan["candidate_head"] == candidate and
                (baseline in (BASE, CURRENT_MAIN) or (baseline == WIDTH_ONLY and workload == "rain")),
                "Source pair or capture status mismatch")
        require([row["block"] for row in summary["observations"]] == list(BLOCKS), "Invalid A/B/B/A order")
        source = identity(read, baseline, candidate)
        selected_bench = {"lily": "lily_field_t3", "rain": "rain_volume", "rotor": "rotor_spin_positive"}[workload]
        result = {"workload": workload, "renderer": renderer, "baseline": baseline, "candidate": candidate,
                  "order": BLOCKS, "archive": archive.name, "summary_sha256": digest(read("summary.json")),
                  "git_verified_source_hashes": source, "blocks": {}, "pairs": []}
        if baseline == CURRENT_MAIN:
            result["component_ablation"] = verify_ablation(read, plan, source)
        hashes, inputs = {}, {}
        read_image = lambda block, name: decode(read(f"{block}/images/{name}.png")).astype(np.int16)
        for block, observation in zip(BLOCKS, summary["observations"]):
            report = json.loads(read(block + "/images/capture.json"))
            if baseline == CURRENT_MAIN:
                require(observation["variant"] == block.split("-", 1)[1] and
                        observation == json.loads(read(block + "/observation.json")),
                        "Completed summary and per-block observation disagree")
                first = summary["observations"][0]
                require(report["vsync"] == 0 and observation["conditions"] == first["conditions"]
                        and observation["device"] == first["device"], "Ablation device or settings changed")
            require(report["complete"] and report["workload"] == workload and report["viewport"] == list(SIZE)
                    and report["msaa"] == 4 and report["render_scale"] == 1, "Invalid viewport/fixture readback")
            rows = report["records"]
            require([row["view"] for row in rows] == VIEWS[workload], "Unexpected native view order or roster")
            for row in rows:
                held_state(workload, row)
            conditions = [{k: v for k, v in row.items() if k != "sha256"} for row in rows]
            require(not inputs or inputs == conditions, "Variant camera, clock or workload controls differ")
            inputs = conditions
            require(report["benchmark_controls"] == next(r for r in inputs if r["view"] == selected_bench),
                    "Benchmark restoration record differs")
            observed = observation["conditions"]
            require(observed["views"] == conditions and all(observed[k] == report[k] for k in
                    ("adapter", "method", "driver", "engine", "viewport", "msaa", "render_scale",
                     "vsync", "benchmark_controls", "workload")), "Summary controls differ from native records")
            result["blocks"][block] = {"process": verify_process(read, block, observation, report, renderer,
                                                                 workload, source),
                                       "metrics": verify_metrics(report["benchmark"], observation["metrics"])}
            if baseline == CURRENT_MAIN:
                result["blocks"][block]["active_shader"] = verify_bound_shader(block, workload, report, source)
            hashes[block] = {}
            corners, uniform_views = {}, {}
            for row in rows:
                view = row["view"]
                png = read(f"{block}/images/{view}.png")
                rgb = decode(png)
                got = digest(rgb.tobytes())
                require(digest(png) == row["sha256"] == observation["images"][view]["png_sha256"] and
                        got == observation["images"][view]["rgb_sha256"], "PNG/RGB integrity mismatch: " + view)
                hashes[block][view] = got
                corner = rgb[0,0]
                corners[view] = corner.tolist()
                if np.all(rgb == corner):
                    require(workload == "rotor" and block.endswith("-baseline") and
                            view in {"rotor_shallow_p0", "rotor_offaxis", "rotor_backside"},
                            "Blank image in a required visible view: " + view)
                    uniform_views[view] = corner.tolist()
            if uniform_views:
                positive_controls = ("rotor_faceon_p0", "rotor_shallow_p90",
                                     "rotor_spin_positive", "rotor_spin_negative")
                for view, background in uniform_views.items():
                    require(all(background == corners[k] and k not in uniform_views for k in positive_controls),
                            "Uniform baseline rotor color differs from visible controls: " + view)
            result["blocks"][block]["uniform_rgb"] = uniform_views
        for base, cand in ((BLOCKS[0], BLOCKS[1]), (BLOCKS[3], BLOCKS[2])):
            fps = lambda block: result["blocks"][block]["metrics"]["throughput_fps"]
            change = 100 * (fps(cand) / fps(base) - 1)
            result["pairs"].append({"baseline": base, "candidate": cand, "throughput_change_percent": change,
                 "views": {r["view"]: view_changes(read_image, base, cand, r["view"], r) for r in inputs}})
        result["repeat_rgb"] = {v: {"baseline": hashes[BLOCKS[0]][v] == hashes[BLOCKS[3]][v],
                                    "candidate": hashes[BLOCKS[1]][v] == hashes[BLOCKS[2]][v]}
                                for v in VIEWS[workload]}
        if workload == "rotor":
            require(all(all(repeats.values()) for repeats in result["repeat_rgb"].values()),
                    "Rotor validation requires exact within-variant RGB repeats")
        if baseline == WIDTH_ONLY:
            for view in VIEWS["rain"]:
                require(len({hashes[b][view] for b in BLOCKS}) == 1,
                        "Zero-fade clipping changed held RGB bytes or repeatability: " + view)
        result["scope"] = ("Checked raw PNGs, held inputs, natural exits, direct process samples and raw software "
                           "frame intervals. Display-byte differences and registered crops do not establish object "
                           "identity or physical light energy. GPU-query freshness remains unknown.")
        return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("candidate")
    parser.add_argument("output", type=Path)
    arguments = parser.parse_args()
    if arguments.output.exists():
        parser.error("Output already exists")
    data = inspect(arguments.archive, arguments.candidate)
    with arguments.output.open("x") as out:
        json.dump(data, out, indent=2, allow_nan=False)
        out.write("\n")
    print(f"Verified {data['renderer']}, {data['workload']}, {len(data['blocks'])} blocks")

