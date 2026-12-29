"""Profile the native Club burst. These instrumented draws cannot qualify a preset."""
import argparse
from datetime import timedelta, timezone
import json
from pathlib import Path

from club_sustained_cost import DRAWS, check_patched_pair, clock_ranges, durations, gpu_receipts, same_circuit, stats
from paired_cost import distribution


# The 240 FPS cap preserves submitted poses but advances the tape faster than wall time.
RUNS = {"normal_full": "full", "normal_off": "off", "fast_full": "full", "fast_off": "off",
        "fast_sun": "one_sun", "fast_ambient": "no_ambient", "fast_gloss": "no_gloss", "fast_again": "full"}
RAYS = {"off": [0, 0, 0], "full": [16, 4, 1], "one_sun": [1, 4, 1],
        "no_ambient": [16, 0, 1], "no_gloss": [16, 4, 0]}
CAPS = {name: 60 if name.startswith("normal_") else 240 for name in RUNS}
SCENE = "OpenRC Ray-Traced Caster Scene"
INTERVALS = ("scene", "depth_group", "pre_opaque", "opaque", "late")
WINDOWS = {"before": (9240, 9260), "burst": (9264, 9308), "after": (9312, 9380)}


def stages(report, name, identity):
    variant = RUNS[name]
    arm = "patched_off" if variant == "off" else "full"
    probe = report["passes"]
    if probe["arm"] != variant:
        raise ValueError(f"{name}: wrong pass variant")
    root = durations(report, arm, identity, pass_rays=RAYS[variant], cap=CAPS[name])
    parts = {"root": root, **{key: [] for key in INTERVALS}}
    for frame, marks in zip(report["timing"]["intervals"], probe["stages"], strict=True):
        edges = (frame["begin_ns"], marks["Render 3D Scene"], marks["club_pre"],
                 marks["Render Opaque Pass"], marks["club_post"], frame["end_ns"])
        if (marks["tick"] != frame["tick"] or marks["frame"] != frame["frame"] or marks.get("duplicate_mark")
                or any(type(v) is not int for v in edges) or any(a >= b for a, b in zip(edges, edges[1:]))
                or (SCENE in marks) != (arm == "full")
                or (SCENE in marks and not edges[0] < marks[SCENE] < edges[1])):
            raise ValueError(f"{name}: invalid GPU boundaries at tick {frame['tick']}")
        for key, a, b in zip(INTERVALS, edges[:-1], edges[1:], strict=True):
            parts[key].append(b - a)
    return parts


def summary(parts):
    result = {}
    for label, values in parts.items():
        result[label] = stats(values)
        for window, (first, last) in WINDOWS.items():
            subset = values[DRAWS.index(first):DRAWS.index(last) + 1]
            result[label][window] = distribution(subset)["p50"] / 1e6
    return result


def compare(trial, control):
    return summary({key: [x - y for x, y in zip(trial[key], control[key], strict=True)] for key in trial})


def profile(root, offset):
    identity = json.loads((root / "identity.json").read_bytes())
    if identity["build"]["dirty"] or identity["omitted"] != []:
        raise ValueError("Expected a clean full-asset diagnostic export")
    check_patched_pair(identity["pair"])
    reports = {name: json.loads((root / name / "result.json").read_bytes()) for name in RUNS}
    gpu_receipts(root, reports, pass_caps=CAPS)
    zone = timezone(timedelta(minutes=offset))
    parts, runs = {}, {}
    driver = previous = None
    for name, report in reports.items():
        if previous is not None and report["start"] <= previous:
            raise ValueError(f"{name}: unexpected run order")
        previous = report["end"]
        parts[name] = stages(report, name, identity)
        same_circuit(reports["normal_full"], report)
        version, ranges = clock_ranges(root / name / "gpu.csv", report, zone)
        if driver is not None and version != driver:
            raise ValueError("Different driver versions")
        driver = version
        # Clock polls bracket the estimated host time. Never rescale or discard a draw.
        near = ranges[DRAWS.index(9240):DRAWS.index(9380) + 1]
        measured = summary(parts[name])
        if RUNS[name] != "off":
            # This subinterval also contains culling. It cannot price the TLAS alone.
            measured.update(summary({"caster_through_cull": [
                mark["Render 3D Scene"] - mark[SCENE] for mark in report["passes"]["stages"]]}))
        runs[name] = dict(ms=measured, seconds=report["end"] - report["start"],
                          nearby_mhz=[min(lo for lo, _ in near), max(hi for _, hi in near)])
    effects = {"normal_full_minus_off": compare(parts["normal_full"], parts["normal_off"])}
    for full in ("fast_full", "fast_again"):
        for other in ("fast_off", "fast_sun", "fast_ambient", "fast_gloss"):
            effects[f"{full}_minus_{other}"] = compare(parts[full], parts[other])
    effects["fast_again_minus_full"] = compare(parts["fast_again"], parts["fast_full"])
    return dict(device=reports["normal_full"]["device"], driver=driver, draws_per_run=len(DRAWS),
                build=identity["build"]["commit"], exe_sha256=identity["exe"]["sha256"],
                scope="Diagnostic only. Each window reports the median in ms. Caster through cull is part of scene.",
                windows=WINDOWS, runs=runs, paired_ms=effects)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--clock-offset-minutes", type=int, required=True)
    args = parser.parse_args()
    try:
        print(json.dumps(profile(args.directory, args.clock_offset_minutes), indent=2, allow_nan=False))
    except (OSError, KeyError, ValueError, TypeError) as exc:
        parser.error(str(exc))
