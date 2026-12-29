"""Compare one native Club circuit pair. Does not grade presentation or qualify a preset."""
import argparse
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
        if (draw["tick"] != tick or draw["view"] != "chase" or draw["clock"] != tick / 240
                or draw["support"] or draw["seam"] != seam or draw["rays"] != rays
                or (draw["traced_instances"] > 0) != full or (full and draw["cue"])
                or any(draw[k] != full for k in ("active", "owns_aircraft", "engine_owner"))
                or any(terms[key] != value for key, value in expected.items())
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


def compare(off, full, identity):
    control = durations(off, "patched_off", identity)
    trial = durations(full, "full", identity)
    for key in (*DIGESTS, "device", "lighting", "sky", "sun", "exposure", "distance_m", "clearance_m"):
        if off[key] != full[key]:
            raise ValueError(f"Different {key} across arms")
    if (off["backend"]["identity"] != full["backend"]["identity"]
            or any(a[k] != b[k] for a, b in zip(off["draws"], full["draws"], strict=True) for k in POSE)):
        raise ValueError("Backend or endpoint pose mismatch")
    return dict(pairs=len(control), device=off["device"], preset_decision="inconclusive",
                interval="root viewport GPU, nearest rank", off_ms=stats(control), full_ms=stats(trial),
                full_minus_off_ms=stats([b - a for a, b in zip(control, trial, strict=True)]))


def checked_log(folder, cap, *, automatic=False, capture_id=None):
    log, = folder.glob("*/engine.log")
    receipt = json.loads(log.with_name("report.json").read_bytes())
    if automatic and (not capture_id or receipt["capture_id"] != capture_id):
        raise ValueError(f"{folder}: live frame capture ID does not match the checked run")
    content = log.read_bytes()
    args = ["--audio-driver", "Dummy", "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--windowed", "--resolution", "1920x1080", "--single-window", "--disable-vsync", "--max-fps", str(cap), "--"]
    tail = ["--warmup=10", "--t=60"] if automatic else ["--capture", "--t=0"]
    command = receipt["command"]
    prefix = "--frametimes=" if automatic else "--out="
    if (not receipt["ok"] or not receipt["complete"] or receipt["process_exit"] != 0
            or hashlib.sha256(content).hexdigest() != receipt["log_sha256"]
            or command[1:-1] != args + ARGS[:-2] + tail or not command[-1].startswith(prefix)):
        raise ValueError(f"{folder}: failed check, unexpected arguments or modified engine log")
    return content.decode("utf-8", errors="replace").splitlines()


def live(folder, circuit):
    """Check ordinary process timing independently of the manually stepped GPU frames."""
    from native_summary import rendering_gate, validate_native_report

    frames = json.loads((folder / "frames.json").read_text(encoding="utf-8"))
    errors, result = validate_native_report(frames)
    if errors or result is None or not rendering_gate(frames)["eligible"]:
        raise ValueError(f"{folder}: invalid live frame report or render progress {errors[:2]}")
    lines = checked_log(folder, frames["max_fps"], automatic=True, capture_id=frames["capture_id"])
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
            or settings["msaa_3d"] != 2 or settings["scaling_3d_scale"] != 1 or frames["vsync_mode"] != 0
            or frames["graphics_profile"]["active"] != "high" or frames["camera"]["mode"] != "chase"
            or frames["scene_at_report"]["landscape_id"] != circuit["field"]
            or frames["aircraft_id"] != "jensen-das-ugly-stik-60" or frames["frame_diagnostics"]["enabled"]
            or frames["actual_warmup_s"] < 10 or frames["actual_sample_s"] < 60
            or not session["window_focused"] or session["crashed"] or session["holds"]
            or sim["fault"] or sim["paused"] or sim["physics_ticks_per_second"] != 240
            or status["backend"]["identity"] != circuit["backend"]["identity"]
            or status["arm"] != circuit["arm"] or status["pilot_error"] or status["inputs"] != sim["end_tick"]
            or not status["clearance_m"] > 0 or not status["cache_deferred"]
            or flight["admission"]["route"] != "settings" or flight["admission"]["requested"]["ray_tracing"] != mode
            or flight["admission"]["effective_mode"] != mode or flight["seam"] != seam
            or flight["state"] != ("ACTIVE" if seam else "NOT_STARTED") or flight["owns_aircraft"] != bool(seam)
            or (seam and (not flight["engine_owns_casters"] or not flight["scene_live"]
                          or flight["admission"]["effective_quality"] != "high"))):
        raise ValueError(f"{folder}: unexpected live flight, endpoint or renderer")
    return dict(process_ms=result["frame_ms"], sim_wall=result["tick_wall_ratio"],
                over_25_ms=sum(t > 25000 for t in frames["frame_wall_usec"]),
                display_hz=frames["screen_refresh_hz"], fps_cap=frames["max_fps"], frames=frames["frames"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--live", type=Path, metavar="ROOT", help="Also check the two live flights under ROOT")
    args = parser.parse_args()
    try:
        reports = [json.loads((args.directory / f).read_text(encoding="utf-8"))
                   for f in ("off/result.json", "full/result.json", "identity.json")]
        for folder in ("off", "full"):
            if "Club circuit 14400 ticks, 3601 draws" not in checked_log(args.directory / folder, 60):
                raise ValueError(f"{folder}: missing completed circuit")
        result = compare(*reports)
        if args.live:
            sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
            if json.loads((args.live / "identity.json").read_bytes()) != reports[2]:
                raise ValueError("Different benchmark build for the live runs")
            result["live_off"] = live(args.live / "liveoff", reports[0])
            result["live_full"] = live(args.live / "livefull", reports[1])
            if any(result["live_off"][k] != result["live_full"][k] for k in ("display_hz", "fps_cap")):
                raise ValueError("Different live cap or display")
        print(json.dumps(result, indent=2, allow_nan=False))
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
