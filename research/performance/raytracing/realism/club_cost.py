"""Pair regular patched Off and High Full Club draws. Short diagnostic only."""
import argparse
from datetime import datetime, timedelta
import json
from pathlib import Path

from club_compare import arguments, validate, verify_files
from paired_cost import distribution

PROFILE = dict(samples=16, ambient_samples=4, specular_samples=1, ambient_range_m=5,
               world_casters=True, trace_lights=True, caster_scene="engine",
               trace_whole_field=True, vegetation_reach_m=300)
FULL = dict(ambient_samples=4, ambient_range=5, ambient_strength=1, specular_samples=1,
            specular_range=2.5, specular_max_roughness=0.25, specular_strength=1, specular_hit_color=True)
OFF = dict(ambient_samples=0, specular_samples=0, light_count=0, lights_matched=0, tlas_instances=0)


def intervals(report):
    full = report["arm"] == "full"
    if full and report["admission"]["profile"] != PROFILE:
        raise ValueError("Unexpected High profile")
    timing = report["timing"]
    stamps = timing["intervals"]
    # Allow a quarter second of scheduler/cap jitter over the 14 s approach.
    if (len(stamps) != report["frames"] or timing["warmup_us"] < 10_000_000
            or type(timing["submission_span_us"]) is not int
            or timing["submission_span_us"] < (len(stamps) - 1) * 1_000_000 / 60 - 250_000
            or not timing["cache_deferred_first"]
            or not timing["cache_deferred_last"] or report["holds"] or report["samples"]):
        raise ValueError("Incomplete timing, cache gate, warm-up or unexpected readbacks")
    expected = dict(enabled=full, active=full, engine_scene=full, engine_shadow_ownership=full,
                    debug_flags=0, pending_builds=0, frame_index=0, **(FULL if full else OFF))
    durations = []
    previous = None
    for draw, stamp in zip(report["draws"], stamps, strict=True):
        tick = draw["tick"]
        terms = draw["terms"]
        if (any(terms[key] != value for key, value in expected.items())
                or (full and (terms["tlas_instances"] <= 0 or terms["light_count"] < 0
                              or not 0 <= terms["lights_matched"] <= terms["light_count"]
                              or (terms["light_count"] and terms["light_samples"] != 4)))):
            raise ValueError(f"Wrong engine route or active terms at tick {tick}")
        start, end, frame = stamp["begin_ns"], stamp["end_ns"], stamp["frame"]
        if (any(type(value) is not int for value in (start, end, frame, stamp["tick"]))
                or stamp["tick"] != tick or frame < 0 or not 0 < start < end
                or (previous and (frame != previous["frame"] + 1 or start < previous["end_ns"]))):
            raise ValueError(f"Missing, duplicate or mismatched GPU timestamp at tick {tick}")
        durations.append(end - start)
        previous = stamp
    return durations


def compare(off, full):
    validate([off, full], timing=True)
    backend = off["backend"]["identity"]["backend"]
    if (backend not in ("native", "gdscript_reference") or f"--physics-backend={backend}" not in arguments(off)
            or "--time-of-day=12:00" not in arguments(off) or "--weather=calm" not in arguments(off)):
        raise ValueError("Expected the requested backend, noon and calm air")
    control, candidate = intervals(off), intervals(full)

    def stats(ns):
        result = distribution(ns)
        tick = off["draws"][result.pop("max_sample") - 1]["tick"]
        return dict(max_tick=tick, **{key: value / 1e6 for key, value in result.items()})

    return dict(pairs=len(control), off_ms=stats(control), full_ms=stats(candidate),
                full_minus_off_ms=stats([b - a for a, b in zip(control, candidate)]))


def pair(folders):
    if not folders or len(folders) % 2:
        raise ValueError("Supply complete Off/Full pairs in alternating launch order")
    runs, rounds = [], []
    available = baseline = driver = None
    for i, folder in enumerate(folders):
        report = json.loads((folder / "result.json").read_text())
        receipt = verify_files(folder, report)
        start = datetime.strptime(receipt["started_utc"], "%Y-%m-%dT%H:%M:%SZ")
        arm = "patched_off" if i % 4 in (0, 3) else "full"
        timing = report["timing"]
        stamps = timing["intervals"]
        if (report["arm"] != arm or receipt["gpu"] != report["device"] or not receipt["driver"]
                or (driver and driver != receipt["driver"]) or not receipt["script"].endswith("/club_flight_probe.gd")
                or receipt["extra_arguments"].split() != ["--single-window", "--disable-vsync", "--max-fps", "60"]
                or (available and start < available) or any(folder.glob("*.png")) or not stamps
                or stamps[-1]["end_ns"] - stamps[0]["begin_ns"] > (receipt["duration_s"] + 1) * 1e9
                or timing["warmup_us"] + timing["submission_span_us"] > (receipt["duration_s"] + 1) * 1e6):
            raise ValueError(f"{folder}: wrong launch order, hardware, time, readback or invocation")
        available = start + timedelta(seconds=receipt["duration_s"])
        driver = receipt["driver"]
        runs.append(dict(arm=arm, started_utc=receipt["started_utc"], warmup_us=timing["warmup_us"],
                         submission_span_us=timing["submission_span_us"], gpu_temp_peak_c=receipt["gpu_temp_peak_c"]))
        if baseline is None:
            baseline = report
        if arm == "full":
            # Compare each candidate to the first control as well as its own
            # pair so a later round cannot silently switch tapes or cameras.
            if i > 1:
                validate([baseline, report], timing=True)
            full = report
        else:
            off = report
        if i % 2:
            rounds.append(compare(off, full))
    return dict(preset_decision="inconclusive", reason="14 s tape, no peak memory or presentation evidence",
                interval="root viewport GPU, nearest-rank percentiles", runs=runs, rounds=rounds,
                device=baseline["device"], driver=driver, backend=baseline["backend"]["identity"],
                editor=baseline["engine_sha256"], tape=baseline["source_sha256"], arguments=arguments(baseline))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(pair(args.folders), allow_nan=False, indent=2))
    except (OSError, TypeError, ValueError, KeyError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
