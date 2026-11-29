"""CAM-FPV-07c. Compare one measured hardware block using the existing frame-stream reader."""

import argparse
import hashlib
import json
from pathlib import Path

from native_summary import _hydrate_stream_report, rendering_gate, validate_native_report
from session_baseline import percentile_nearest_rank


ROLES = ("exterior", "fixed", "manual", "osd")
BACKENDS = ("gdscript_reference", "native_gdextension")


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def document(path, expected_hash=None):
    data = path.read_bytes()
    if expected_hash:
        require(hashlib.sha256(data).hexdigest() == expected_hash, f"SHA-256 differs for {path}")
    return json.loads(data)


def summarize_run(folder, role, backend):
    health = document(folder / "health.json")
    case, proof, scenario = (health[key] for key in ("fpv_case", "backend_proof", "scenario"))
    require(health["complete"] and health["timing_eligible"] and health["source_unchanged"]
            and not any(health["violations"].values()), "unhealthy or ineligible capture")
    require(case["role"] == role and case["requested_optics"] == backend, "unexpected presentation role")
    require(proof["identity"]["backend"] == "native" and proof["backend_unchanged"]
            and proof["backend_domain_guard"] and not proof["experimental_native_macos"]
            and proof["native_coverage_checks"] == case["consumed_ticks"], "native physics coverage differs")
    frame_path = folder / "frames.json"
    frame = document(frame_path, health["frame_report_sha256"])
    require(frame["capture_id"] == health["capture_id"] and frame["route"] == "benchmark-fpv-" + role,
            "frame and health identities differ")
    checks = list((folder / "checked").glob("*/report.json"))
    require(len(checks) == 1, "expected one checked execution")
    check = document(checks[0])
    require(check["ok"] and check["exit_code"] == 0 and check["capture_id"] == frame["capture_id"],
            "checked execution failed or identifies another run")
    command = check["command"]
    engine_args = command[:command.index("--")]
    require(not any(arg.split("=")[0] in ("--headless", "--fixed-fps", "--time-scale") for arg in engine_args),
            "requires a drawable normal-clock execution")
    resources = document(checks[0].with_name("resources.json"), check["resources"]["sha256"])
    require(resources["capture_id"] == frame["capture_id"] and resources["required_coverage"] == "complete",
            "missing matched required process-resource coverage")
    report, stream = _hydrate_stream_report(frame, frame_path, include_metrics=True)
    errors, timing = validate_native_report(report)
    require(not errors and timing and rendering_gate(report)["eligible"], f"invalid rendered stream: {errors}")
    require(stream["sha256"] == health["frame_stream_sha256"], "stream SHA-256 differs")
    metrics = {}
    for name in ("render_cpu_ms", "render_gpu_ms"):
        values = report["raw_metrics"][name]
        observed = [v for v in values if v > 0]
        require(observed, f"no positive sampled {name}")
        metrics[name] = {f"p{p}": percentile_nearest_rank(observed, p) for p in (50, 95, 99)}
        metrics[name].update(positive_polls=len(observed), total_polls=len(values))
    render = scenario["effective_render"]
    require(render["stable"] and render["contiguous"] and render["seal_observed"], "render settings changed")
    scenario_args = sorted(arg for arg in scenario["arguments"]
                           if arg.split("=", 1)[0] not in ("--case", "--fpv-optics", "--frametimes"))
    reference = (health["source_digest"], case["tape_sha256"], case["tape_ticks"], proof["identity"],
                 proof["initial_simulation_checkpoint_sha256"], case["mount"], scenario["seed"],
                 scenario["solved_start_sha256"], scenario["collision_world_identity"], render["start"], engine_args, scenario_args,
                 {key: frame[key] for key in ("aircraft_id", "os_version", "adapter", "preset", "graphics_profile",
                                              "vsync_mode", "max_fps", "screen_refresh_hz", "sample_s", "warmup_s")},
                 frame["scene_at_report"]["installed_scenery_quality"])
    windows = {item["end_tick"]: item["sha256"] for item in health["checkpoints"] if not item.get("partial")}
    require(set(windows) == set(range(6000, case["consumed_ticks"] + 1, 6000)) and windows,
            "incomplete accepted state/input checkpoints")
    result = dict(role=role, requested_optics=backend, camera=case["camera"], native_loaded=case["native_optics_loaded"],
                  frame_ms=timing["frame_ms"], simulation_wall_ratio=timing["simulation_wall_ratio"],
                  viewport_positive_poll_ms=metrics, resources=str(checks[0].with_name("resources.json")),
                  output=render["start"], consumed_ticks=case["consumed_ticks"],
                  main_window_surface_at_start=case.get("main_window_surface_at_start"),
                  main_window_surface_at_seal=case.get("main_window_surface_at_seal"),
                  post_seal_color_texture_px=case.get("post_seal_color_texture_px"),
                  post_seal_color_texture_msaa=case.get("post_seal_color_texture_msaa"))
    reference += (result["main_window_surface_at_start"], result["main_window_surface_at_seal"],
                  result["post_seal_color_texture_px"])
    require(result["main_window_surface_at_start"] == result["main_window_surface_at_seal"],
            "main-window surface changed between startup and seal")
    return reference, windows, result


def summarize(folder):
    matched, windows, runs = None, {}, []
    for role in ROLES:
        for backend in BACKENDS:
            run = folder / f"{role}-{backend}"
            try:
                reference, points, result = summarize_run(run, role, backend)
                require(matched is None or reference == matched, "tape, physics, engine, display or scene differs")
                matched = reference
                for tick, digest in points.items():
                    require(windows.setdefault(tick, digest) == digest, f"state/input checkpoint differs at {tick}")
                runs.append(result)
            except (KeyError, TypeError, ValueError, OSError) as error:
                raise ValueError(f"{run}: {error}") from error
    return dict(format="openrc-fpv-performance-block v1", runs=runs, source_sha256=matched[0],
                tape_sha256=matched[1], physics=matched[3], matched_ticks=min(r["consumed_ticks"] // 6000 * 6000 for r in runs),
                acquired_drawable_texture_pixels=None, attributed_allocations=None)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(summarize(args.folder), indent=2, allow_nan=False))
    except (OSError, ValueError) as error:
        parser.exit(1, f"FPV comparison refused: {error}\n")
