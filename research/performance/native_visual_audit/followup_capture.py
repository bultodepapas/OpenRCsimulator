"""ABBA native component captures for the second independently reviewed shader pass.

Run only in a disposable Linux checkout on an admitted drawing renderer. The
prior audit's evidence reducer is reused; its frozen source scope is not changed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import signal
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/graphics"))
from native_visual_audit import (CONTINUATION_SHADERS, CURRENT_MAIN, DRIVERS, FIXED_ENV, ORDER, SIZE, dump, git, metrics,
                                names, renderer_line, runtime_hashes, sha, shader_variant)

BASE = "a46dc92c99e9ac8d7780548cb2d06139e6e3ce92"
WIDTH_ONLY = "7e7645d89dde8ca754f24911e101b7eaafe82252"
SHADERS = (
    "app/render/lake/lily_pad.gdshader",
    "app/render/lens/rain_streaks.gdshader",
    "app/render/rotor/heli_night_rotor.gdshader",
)
FIXTURE = "research/performance/native_visual_audit/capture_followup.gd"
WORKLOADS = ("lily", "rain", "rotor")
VIEWS = {
    "lily": {"lily_crest", "lily_trough", "lily_calm", "lily_field_t3"},
    "rain": {"rain_volume", "rain_near_d3", "rain_far_d12", "rain_off"},
    "rotor": {"rotor_shallow_p0", "rotor_shallow_p90", "rotor_faceon_p0", "rotor_offaxis",
              "rotor_spin_positive", "rotor_spin_negative", "rotor_backside"},
}
HARNESS_FILES = (FIXTURE, "research/performance/native_visual_audit/followup_capture.py",
                 "tools/graphics/native_visual_audit.py", "tools/godot/run_checked.py",
                 "tools/godot/resource_samples.py")
SAMPLES = 31
# The first native attempt recorded these old-shader views as background-only,
# while face-on, quarter-turn and both spinning controls drew the same meshes.
# Keep that disappearance as evidence; a corrected-shader blank still fails.
BASELINE_ROTOR_DROPOUTS = {"rotor_shallow_p0", "rotor_offaxis", "rotor_backside"}


def source_changes(plan=False, base=BASE):
    revisions = [base] if plan else [base, "HEAD"]
    changed = names(git("diff", "--no-renames", "--name-only", "-z", *revisions, "--", "app", "assets"))
    expected = (CONTINUATION_SHADERS if base == CURRENT_MAIN else
                set(SHADERS) if base == BASE else {"app/render/lens/rain_streaks.gdshader"})
    if set(changed) != expected:
        raise ValueError(f"Expected exactly the reviewed shader changes {sorted(expected)}, got {changed}")
    if not plan:
        if git("status", "--porcelain=v1", "-z", "--untracked-files=all", "--", "app", "assets"):
            raise ValueError("Runtime must be clean before switching variants")
        if any(not item.startswith("H ") for item in names(git("ls-files", "-v", "-z", "--", "app", "assets"))):
            raise ValueError("Sparse, unmerged or assume-unchanged runtime cannot establish source identity")
    return changed


def commands(engine, renderer, workload, output):
    checked = [sys.executable, str(ROOT / "tools/godot/run_checked.py")]
    common = [engine, "--path", str(ROOT / "app"), "--audio-driver", "Dummy"]
    result = []
    for index, side in enumerate(ORDER, 1):
        block = f"{index}-{side}"
        directory = output / block
        result.append({"block": block, "variant": side, "commands": {
            "import": [*checked, "--out-dir", str(directory / "checks/import"), "--label", "import",
                       "--timeout", "1200", "--", *common, "--headless", "--import"],
            "capture": [*checked, "--out-dir", str(directory / "checks/capture"), "--label", "capture",
                        "--timeout", "1200", "--resources", "--resource-interval", "1",
                        "--require-text", "Native follow-up complete:", "--", *common,
                        "--rendering-method", renderer, "--rendering-driver", DRIVERS[renderer][0],
                        "--resolution", "1920x1080", "--windowed", "--max-fps", "0",
                        "--script", str(ROOT / FIXTURE), "--",
                        f"--out={directory / 'images'}", f"--workload={workload}"]}})
    return result


def pictures(directory, report, variant):
    from PIL import Image
    expected = {row["view"] for row in report["records"]}
    if len(expected) != len(report["records"]) or expected != VIEWS[report["workload"]]:
        raise ValueError("Missing, unexpected or duplicate required native view")
    if {path.stem for path in directory.glob("*.png")} != expected:
        raise ValueError("PNG roster differs from native records")
    result = {}
    backgrounds = {}
    for row in report["records"]:
        path = directory / (row["view"] + ".png")
        data = path.read_bytes()
        if sha(data) != row["sha256"] or not data.endswith(b"\0\0\0\0IEND\xaeB\x60\x82"):
            raise ValueError(f"Incomplete or mismatched PNG: {path}")
        with Image.open(path) as png:
            png.verify()
        with Image.open(path) as png:
            if png.size != SIZE or png.format != "PNG":
                raise ValueError("Native image does not meet the 1080p contract")
            rgb = png.convert("RGB")
            uniform = all(low == high for low, high in rgb.getextrema())
            allowed_dropout = (variant == "baseline" and report["workload"] == "rotor"
                               and row["view"] in BASELINE_ROTOR_DROPOUTS)
            if uniform and not allowed_dropout:
                raise ValueError(f"Unexpected uniform image: {path}")
            backgrounds[row["view"]] = rgb.getpixel((0, 0))
            result[row["view"]] = {"png_sha256": sha(data), "rgb_sha256": sha(rgb.tobytes()),
                                   "rgb_extrema": rgb.getextrema(), "uniform_rgb": uniform}
    if report["workload"] == "rotor" and len(set(backgrounds.values())) != 1:
        raise ValueError("Rotor views do not share the positive controls' background")
    return result


def validate_controls(report):
    workload = report["workload"]
    rows = {row["view"]: row for row in report["records"]}
    if set(rows) != VIEWS[workload] or len(rows) != len(report["records"]):
        raise ValueError("Missing, unexpected or duplicate native control")
    benchmark_view = {"lily": "lily_field_t3", "rain": "rain_volume", "rotor": "rotor_spin_positive"}[workload]
    expected_benchmark = {key: value for key, value in rows[benchmark_view].items() if key != "sha256"}
    if report["benchmark_controls"] != expected_benchmark:
        raise ValueError("Benchmark did not restore the declared image fixture")
    for name, row in rows.items():
        for point in ("eye", "at"):
            if (len(row[point]) != 3 or not all(type(x) in (int, float) and math.isfinite(x) for x in row[point])):
                raise ValueError("Invalid camera position/target")
        if row["eye"] == row["at"] or not 1 <= row["fov"] <= 120 or not math.isfinite(row["clock_s"]):
            raise ValueError("Invalid view or presentation clock")
        control = row["controls"]
        if workload == "lily":
            if (control["shader"] != "res://render/lake/lily_pad.gdshader" or
                    control["water_shader"] != "res://render/lake/water.gdshader" or
                    (control["pad_count"], control["flower_count"]) != (105, 14) or
                    len(control["wave_counts"]) < 3 or
                    set(control["wave_counts"]) != ({0} if name == "lily_calm" else {2}) or
                    len(control["pad_scale"]) != 3 or not all(.279999 <= x <= .470001 for x in control["pad_scale"]) or
                    len(control["flower_scale"]) != 3 or
                    not all(math.isclose(x, 1.25, abs_tol=1.e-6) for x in control["flower_scale"])):
                raise ValueError(f"Wrong production lily configuration: {name}")
            if name == "lily_field_t3" and (row["eye"] != [121., 3.5, -77.] or row["at"] != [129., -.45, -87.]
                                              or row["fov"] != 55 or row["clock_s"] != 3):
                # Vector3 stores float32: use tolerance for the target's .45m ordinate below.
                if not (row["eye"] == [121., 3.5, -77.] and row["at"][::2] == [129., -87.]
                        and math.isclose(row["at"][1], -.45, abs_tol=1.e-6)
                        and row["fov"] == 55 and row["clock_s"] == 3):
                    raise ValueError("Lily field reference camera changed")
            height = control["selected_pad_wave_m"]
            if (not math.isfinite(height) or (name == "lily_crest" and height <= 0)
                    or (name == "lily_trough" and height >= 0) or (name == "lily_calm" and height != 0)):
                raise ValueError("Lily crest/trough/calm state did not discriminate displacement")
        elif workload == "rain":
            if (control["shader"] != "res://render/lens/rain_streaks.gdshader" or
                    control["quality"] != "medium" or control["view"] != "pilot" or control["glasses"] is not False or
                    not math.isclose(control["width_m"], .009, abs_tol=1.e-7) or
                    control["visible"] is not (name != "rain_off") or row["fov"] != 50):
                raise ValueError(f"Wrong production rain configuration: {name}")
            if name in ("rain_near_d3", "rain_far_d12"):
                depth = 3 if name == "rain_near_d3" else 12
                if (control["visible_instances"] != 1 or control["box_centre"] != [0., 0., -depth]
                        or not all(math.isclose(x, .0001, abs_tol=1.e-8) for x in control["box_size"])
                        or not math.isclose(control["far_fade_m"], 16.56, abs_tol=1.e-5)):
                    raise ValueError("Rain distance control changed")
            elif control["capacity"] != 20000 or (name == "rain_volume" and control["visible_instances"] <= 1):
                raise ValueError("Rain volume does not use the production medium budget")
        else:
            if (control["shader"] != "res://render/rotor/heli_night_rotor.gdshader" or
                    not math.isclose(control["radius_local_m"], .79136735200882, abs_tol=1.e-7) or
                    not math.isclose(control["width_m"], .008, abs_tol=1.e-7) or control["min_px"] != 2 or
                    (control["top_vertices"], control["bottom_vertices"]) != (260, 260) or
                    (control["top_indices"], control["bottom_indices"]) != (768, 768) or row["fov"] != 50):
                raise ValueError(f"Wrong production rotor configuration: {name}")
            expected_speed = 60 if name == "rotor_spin_positive" else (-60 if name == "rotor_spin_negative" else 0)
            if control["omega_rad_s"] != expected_speed:
                raise ValueError("Rotor stopped/signed-spin control changed")
            expected_cos = 1. if name == "rotor_faceon_p0" else (-.2 if name == "rotor_backside" else .2)
            expected_position = [1.9, 1.1, -8.] if name == "rotor_offaxis" else [0., 0., -14.8083564]
            expected_phase = math.pi / 2 if name == "rotor_shallow_p90" else 0.
            if (not math.isclose(control["axis_cosine"], expected_cos, abs_tol=1.e-6)
                    or not math.isclose(control["phase_rad"], expected_phase, abs_tol=1.e-6)
                    or len(control["mount_position"]) != 3
                    or not all(math.isclose(a, b, abs_tol=1.e-6) for a, b in zip(control["mount_position"], expected_position))
                    or (control["top_side"], control["bottom_side"]) != (1., -1.)
                    or row["eye"] != [0., 0., 0.] or row["at"] != [0., 0., -1.]):
                raise ValueError("Rotor phase, tilt, side, distance or camera control changed")


def read_observation(block, output, renderer, workload):
    directory = output / block["block"]
    checks, = (directory / "checks/capture").glob("*/report.json")
    verdict = json.loads(checks.read_text())
    if not (verdict["ok"] and verdict["complete"] and verdict["reason"] == "passed"
            and verdict["process_exit"] == 0):
        raise ValueError("Only natural, successful process exits qualify")
    log = checks.with_name("engine.log").read_text(errors="replace")
    if sha(checks.with_name("engine.log").read_bytes()) != verdict["log_sha256"]:
        raise ValueError("Checked log digest mismatch")
    report = json.loads((directory / "images/capture.json").read_text())
    if (report["complete"] is not True or report["method"] != renderer or report["workload"] != workload
            or report["viewport"] != list(SIZE) or report["msaa"] != 4 or report["render_scale"] != 1.0):
        raise ValueError("Incomplete or unmatched native fixture")
    if not re.search(r"llvmpipe|lavapipe", report["adapter"], re.I):
        raise ValueError("This campaign is explicitly a Mesa software experiment")
    validate_controls(report)
    resource_path = checks.with_name("resources.json")
    telemetry = json.loads(resource_path.read_text())
    if sha(resource_path.read_bytes()) != verdict["resources"]["sha256"] or telemetry["capture_id"] != verdict["capture_id"]:
        raise ValueError("Process sampler identity mismatch")
    resource = telemetry["summary"]
    user, kernel = (resource["counter_deltas"][name] for name in ("cpu_user_seconds", "cpu_system_seconds"))
    if telemetry["sample_count"] < 2 or user is None or kernel is None or not resource["peaks"]["rss_bytes"]:
        raise ValueError("Missing process CPU/RSS samples")
    conditions = {key: report[key] for key in ("adapter", "method", "driver", "engine", "viewport", "msaa",
                  "render_scale", "workload", "vsync", "benchmark_controls")}
    conditions["views"] = [{key: value for key, value in row.items() if key != "sha256"} for row in report["records"]]
    return {"block": block["block"], "variant": block["variant"], "conditions": conditions,
            "device": renderer_line(log, renderer), "images": pictures(directory / "images", report, block["variant"]),
            "metrics": metrics(report["benchmark"], SAMPLES),
            "process_including_startup_and_captures": {
                "sampled_peak_rss_bytes": resource["peaks"]["rss_bytes"],
                "sampled_cpu_seconds": user + kernel, "sample_count": telemetry["sample_count"],
                "coverage": telemetry["required_coverage"]},
            "natural_exit": True, "checked_report": str(checks.relative_to(output)),
            "checked_report_sha256": sha(checks.read_bytes())}


def host_identity():
    info = Path("/proc/cpuinfo").read_text() if Path("/proc/cpuinfo").exists() else ""
    models = sorted({line.split(":", 1)[1].strip() for line in info.splitlines() if line.startswith("model name")})
    return {"platform": platform.platform(), "machine": platform.machine(), "cpu_models": models,
            "logical_cpus": os.cpu_count(), "proc_cpuinfo_sha256": sha(info.encode()),
            "github_run_id": os.environ.get("GITHUB_RUN_ID"), "github_run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="Godot")
    parser.add_argument("--renderer", choices=DRIVERS, required=True)
    parser.add_argument("--workload", choices=WORKLOADS, required=True)
    parser.add_argument("--base", choices=(BASE, WIDTH_ONLY, CURRENT_MAIN), default=BASE,
                        help="Original baseline, width-only rain, or three-shader ablation on the current candidate runtime")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--plan", action="store_true")
    parser.add_argument("--disposable-checkout", action="store_true")
    args = parser.parse_args()
    if args.base == WIDTH_ONLY and args.workload != "rain":
        raise ValueError("The width-only baseline is only a rain optimization comparison")
    paths = source_changes(args.plan, args.base)
    output = args.out.resolve()
    plan = {"base_commit": args.base, "candidate_head": git("rev-parse", "HEAD").decode().strip(),
            "runtime_input_mode": "working_tree_plan" if args.plan else "clean_committed_checkout",
            "changed_runtime_paths": paths, "variant_shader_paths": list(SHADERS),
            "held_candidate_changes": sorted(set(paths) - set(SHADERS)),
            "baseline_assembly": ("Three baseline shader blobs on the complete candidate runtime; other audited changes held identical"
                                  if args.base == CURRENT_MAIN else "Baseline runtime differs only at the reviewed shader paths"),
            "workload": args.workload, "renderer": args.renderer,
            "order": list(ORDER), "viewport": list(SIZE), "environment": FIXED_ENV,
            "xdg_profile": "Fresh cache/data/config directories per process block; project import cache retained",
            "blocks": commands(args.godot, args.renderer, args.workload, output),
            "limitations": ["Component fixtures and static held clocks, not flight-session performance.",
                            "Software renderer; no physical GPU throughput or GPU memory residency claim.",
                            "Viewport GPU query freshness is unverified; positive polls are reported separately.",
                            "Process CPU/RSS covers startup and captures as well as the timed fixture."]}
    if args.plan:
        print(json.dumps(plan, indent=2))
        return 0
    if not args.disposable_checkout or not os.environ.get("DISPLAY") or output.exists():
        raise ValueError("A disposable checkout, drawing display, and new output directory are required")
    if git("status", "--porcelain=v1", "--", *HARNESS_FILES):
        raise ValueError("Evidence harness must match its recorded commit")
    # Preserve the shared runner's ordinary cancellation rollback contract.
    # SIGKILL/host loss cannot run cleanup; the disposable checkout is not reused.
    def terminate(signum, _frame):
        raise SystemExit(128 + signum)
    signal.signal(signal.SIGTERM, terminate)
    output.mkdir(parents=True)
    dump(output / "plan.json", plan)
    dump(output / "host.json", host_identity())
    originals = {name: (ROOT / name).read_bytes() for name in SHADERS}
    before = {name: git("show", f"{args.base}:{name}") for name in SHADERS}
    actual = runtime_hashes(ROOT)
    dump(output / "candidate-runtime-sha256.json", actual)
    dump(output / "source-identity.json", {"base": {p: sha(b) for p, b in before.items()},
         "candidate": {p: sha(b) for p, b in originals.items()},
         "harness": {p: sha((ROOT / p).read_bytes()) for p in HARNESS_FILES}})
    observations = []
    lock = Path(git("rev-parse", "--path-format=absolute", "--git-path", "openrc-native-visual-audit.lock").decode().strip())
    with lock.open("x"):
        try:
            for block in plan["blocks"]:
                desired = before if block["variant"] == "baseline" else originals
                with shader_variant(ROOT, originals, desired), tempfile.TemporaryDirectory(prefix="openrc-followup-profile-") as profile:
                    env = {**os.environ, **FIXED_ENV, **{key: str(Path(profile) / key) for key in
                           ("XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME")}}
                    for label, command in block["commands"].items():
                        subprocess.run(command, cwd=ROOT, env=env, check=True)
                    observation = read_observation(block, output, args.renderer, args.workload)
                    if observations and (observation["conditions"] != observations[0]["conditions"]
                                         or observation["device"] != observations[0]["device"]):
                        raise ValueError("Variant camera, controls or renderer did not match")
                    expected = {**actual, **{p: sha(b) for p, b in desired.items()}}
                    if runtime_hashes(ROOT) != expected:
                        raise ValueError("Runtime changed during import/capture")
                    observations.append(observation)
                    dump(output / block["block"] / "observation.json", observation)
        finally:
            lock.unlink()
    if runtime_hashes(ROOT) != actual:
        raise ValueError("Candidate restoration failed")
    pairs = []
    for a, b in ((observations[0], observations[1]), (observations[3], observations[2])):
        pairs.append({"baseline": a["block"], "candidate": b["block"],
                      "throughput_fps_change_percent": 100 * (b["metrics"]["throughput_fps"] / a["metrics"]["throughput_fps"] - 1)})
    repeats = {side: {view: observations[indices[0]]["images"][view]["rgb_sha256"] ==
                          observations[indices[1]]["images"][view]["rgb_sha256"]
                      for view in observations[indices[0]]["images"]}
               for side, indices in (("baseline", (0, 3)), ("candidate", (1, 2)))}
    if args.workload == "rotor" and not all(same for views in repeats.values() for same in views.values()):
        raise ValueError("Rotor dropout/control evidence did not repeat exactly within its variant")
    if args.base == WIDTH_ONLY and any(
            observation["images"][view]["rgb_sha256"] != observations[0]["images"][view]["rgb_sha256"]
            for observation in observations[1:] for view in VIEWS["rain"]):
        raise ValueError("Exact-zero clipping changed visible rain pixels or failed to repeat")
    dump(output / "summary.json", {"complete": True, "plan": plan, "observations": observations,
                                  "paired_order_comparisons": pairs, "repeat_rgb_identity": repeats})
    print("Native follow-up ABBA complete:", args.renderer, args.workload)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
