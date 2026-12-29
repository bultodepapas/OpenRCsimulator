"""Pair patched Club draws by tick. Short GPU diagnostic only."""
import argparse
from datetime import datetime, timedelta
import json
from pathlib import Path

from club_compare import PROFILE, arguments, expected_terms, validate, verify_files
from paired_cost import distribution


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
    # Lighting trials already check the exact strength and zero local lights
    # on every draw in club_compare.validate.
    expected = {} if report.get("light_trial") else expected_terms(full)
    for draw in report["draws"]:
        tick = draw["tick"]
        terms = draw["terms"]
        if (any(terms[key] != value for key, value in expected.items())
                or (full and (terms["tlas_instances"] <= 0 or terms["light_count"] < 0
                              or not 0 <= terms["lights_matched"] <= terms["light_count"]
                              or (terms["light_count"] and terms["light_samples"] != 4)))):
            raise ValueError(f"Wrong engine route or active terms at tick {tick}")
    return tagged_intervals(stamps, (draw["tick"] for draw in report["draws"]))


def tagged_intervals(stamps, ticks):
    """Validate the timestamp ring separately from any synchronous scene observations."""
    durations = []
    previous = None
    for tick, stamp in zip(ticks, stamps, strict=True):
        start, end, frame = stamp["begin_ns"], stamp["end_ns"], stamp["frame"]
        if (any(type(value) is not int for value in (start, end, frame, stamp["tick"]))
                or stamp["tick"] != tick or frame < 0 or not 0 < start < end
                or (previous and (frame != previous["frame"] + 1 or start < previous["end_ns"]))):
            raise ValueError(f"Missing, duplicate or mismatched GPU timestamp at tick {tick}")
        durations.append(end - start)
        previous = stamp
    return durations


def compare(off, full, half=None):
    reports = [off, full] if half is None else [off, full, half]
    validate(reports, timing=True, light=half is not None)
    backend = off["backend"]["identity"]["backend"]
    if (backend not in ("native", "gdscript_reference") or f"--physics-backend={backend}" not in arguments(off)
            or "--time-of-day=12:00" not in arguments(off) or "--weather=calm" not in arguments(off)):
        raise ValueError("Expected the requested backend, noon and calm air")
    names = ("off", "full") if half is None else ("off", "high", "half")
    durations = {name: intervals(report) for name, report in zip(names, reports, strict=True)}

    def stats(ns):
        result = distribution(ns)
        tick = off["draws"][result.pop("max_sample") - 1]["tick"]
        return dict(max_tick=tick, **{key: value / 1e6 for key, value in result.items()})

    result = dict(pairs=len(durations["off"]))
    for i, name in enumerate(names):
        result[f"{name}_ms"] = stats(durations[name])
        for control in names[:i]:
            delta = [b - a for a, b in zip(durations[control], durations[name], strict=True)]
            result[f"{name}_minus_{control}_ms"] = stats(delta)
    return result


def pair(folders, *, ambient=False):
    if ambient and len(folders) != 3:
        raise ValueError("Supply flat Off, High and half in launch order")
    if not ambient and (not folders or len(folders) % 2):
        raise ValueError("Supply complete Off/Full pairs in alternating launch order")
    runs, rounds, trials = [], [], []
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
        if ambient:
            runs[-1]["light_trial"] = report.get("light_trial", "")
            trials.append(report)
            continue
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
    if ambient:
        rounds.append(compare(*trials))
    return dict(preset_decision="inconclusive", reason="Short 14 s diagnostic, no peak memory or presentation evidence",
                interval="root viewport GPU, nearest-rank percentiles", runs=runs, rounds=rounds,
                device=baseline["device"], driver=driver, backend=baseline["backend"]["identity"],
                editor=baseline["engine_sha256"], tape=baseline["tape_sha256" if ambient else "source_sha256"],
                arguments=arguments(baseline))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ambient", action="store_true", help="Supply the flat Off, High and half trials in order")
    parser.add_argument("folders", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(pair(args.folders, ambient=args.ambient), allow_nan=False, indent=2))
    except (OSError, TypeError, ValueError, KeyError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
