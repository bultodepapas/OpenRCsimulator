"""V2 Linux live flight pacing and scheduled main-thread time, in launch order."""
import argparse
import hashlib
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from frame_diagnose import diagnose
from session_baseline import percentile_nearest_rank


def main_thread(ends, samples):
    first, last = samples["first"], samples["last"]
    if len(ends) < 2 or not first or not last:
        raise ValueError("Missing main thread counters")
    for end, sample in ((ends[0], first), (ends[-1], last)):
        if not 0 <= sample["wall_us"] - end <= 5000 or sample["cpu_ns"] <= 0:
            raise ValueError("CPU sample outside the frame boundary")
    span = (last["wall_us"] - first["wall_us"]) / 1000
    elapsed = (last["cpu_ns"] - first["cpu_ns"]) / 1e6
    if not 0 < elapsed <= span:
        raise ValueError("Invalid scheduled time")
    return {"scheduled_ms_per_frame": elapsed / (len(ends) - 1),
            "off_cpu_ms_per_frame": (span - elapsed) / (len(ends) - 1)}


def cache_policy(row):
    if "pipeline_cache" not in row:
        return "unobserved"
    cache = row["pipeline_cache"]
    enabled = cache["hosted"]
    expected = {"installed": True, "running": enabled, "deferring": enabled}
    if type(enabled) is not bool or cache["first"] != expected or cache["last"] != expected:
        raise ValueError("Unexpected flight cache gate")
    return "flight_host" if enabled else "standalone"


def flight(directory, full):
    frames = directory / "frames.json"
    log = directory / "engine.log"
    receipt = json.loads((directory / "receipt.json").read_bytes())
    if receipt["engine_exit"] != 0 or receipt["stop_reason"] != "completed" or not diagnose(frames, log)["valid"]:
        raise ValueError(f"Invalid flight or log in {directory}")
    q = json.loads(frames.read_bytes())
    row, = [json.loads(line[8:]) for line in log.read_text().splitlines() if line.startswith("V2 live ")]
    identity = row["backend"]["identity"]
    args = [a for a in row["arguments"] if not a.startswith(("--out=", "--frametimes="))]
    mode = ["--rt=full", "--rt_realism=balanced"] if full else ["--rt=off"]
    expected = ["--warmup=30", "--t=60", "--frame-diagnostics", "--aircraft=jensen-das-ugly-stik-60",
                "--physics-backend=native", "--start=airborne", "--alt=60", "--view=chase", "--weather=calm",
                "--engine_shadows", "--time-of-day=12:00", "--rt_quality=high"]
    if (args != expected + mode or not row["quad_azimuth_requested"] or row["seed"] != "VQ-RTL"
            or q["max_fps"] != 60 or q["backend"] != "forward_plus" or row["device"] != receipt["gpu"]
            or not row["msaa4"] or row["scale_3d"] != 1 or q["window"] != "1920x1080" or q["vsync"]
            or q["camera"]["mode"] != "chase" or q["aircraft_id"] != "jensen-das-ugly-stik-60"
            or not q["complete"] or q["render_progress"]["status"] != "observed" or q["input_enabled"]
            or row["crashed"] or row["scripted"] or q["actual_sample_s"] < 60 or q["actual_warmup_s"] < 30
            or row["engine_sha256"] != receipt["engine_sha256"] or identity["backend"] != "native"
            or not identity["binary_sha256"] or row["device"] != q["adapter"]):
        raise ValueError(f"Unexpected flight setup in {directory}")
    status = row["rt"].get("engine_status", {})
    if full:
        if (not status["active"] or status["pending_builds"] or not status["quad_azimuth"]
                or status["debug_flags"] != 3389128 or status["lit_instances"] <= 0
                or [status[k] for k in ("samples", "ambient_samples", "specular_samples")] != [4, 3, 1]):
            raise ValueError("Expected lit rotated balanced renderer")
    elif row["rt"]["state"] != "NOT_STARTED" or status.get("active"):
        raise ValueError("Off retained the controller")
    setup = dict(engine=row["engine_sha256"], backend=identity, adapter=q["adapter"], driver=receipt["driver"],
                 arguments=args[:-len(mode)], pipeline_cache=cache_policy(row))
    ends = q["frame_end_monotonic_usec"]
    raw = q["raw_metrics"]
    stats = q["frame_ms"]
    sim = q["measured_simulation"]
    ratio = sim["ticks"] / 240 * 1e6 / (ends[-1] - ends[0])
    run = dict(run=directory.name, full=full, actual_warmup_s=q["actual_warmup_s"],
               shader_diagnostics=log.read_text().count("OpVectorExtractDynamic is not supported yet."), frames_sha256=hashlib.sha256(frames.read_bytes()).hexdigest(),
               frames=len(ends), frame_ms=stats, sim_wall=ratio, start_tick=sim["start_tick"], end_tick=sim["end_tick"],
               over_25_ms=sum(v > 25000 for v in q["frame_wall_usec"]), actual_sample_s=q["actual_sample_s"],
               engine_video_peak_bytes=max(raw["render_video_memory_bytes"]), lit=status.get("lit_instances", 0),
               pacing_in_limits=stats["p95"] <= 18 and stats["p99"] <= 25 and 0.99 <= ratio <= 1.01,
               monitors_p95={k: percentile_nearest_rank(raw[k], 95)
                             for k in ("frame_setup_cpu_ms", "render_cpu_ms", "render_gpu_ms")},
               **main_thread(ends, row["main_thread"]))
    return setup, run


def analyze(directories):
    if len(directories) != 4 or len({d.resolve() for d in directories}) != 4:
        raise ValueError("Expected four distinct runs in Off, balanced, balanced, Off order")
    setups, runs = zip(*(flight(d, i in (1, 2)) for i, d in enumerate(directories)))
    if any(s != setups[0] for s in setups) or len({r["frames_sha256"] for r in runs}) != 4:
        raise ValueError("Mixed configurations or repeated reports")
    return {"setup": setups[0], "runs": runs, "scheduled_delta_ms_per_frame": [
        runs[c]["scheduled_ms_per_frame"] - runs[b]["scheduled_ms_per_frame"] for c, b in ((1, 0), (2, 3))]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", type=Path, nargs=4)
    print(json.dumps(analyze(parser.parse_args().runs), indent=2, allow_nan=False))
