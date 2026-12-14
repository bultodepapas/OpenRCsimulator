"""Verify and pair V2 fixture directories in launch order."""

import argparse
import csv
import hashlib
import io
import json
from datetime import datetime, timedelta
from pathlib import Path

from paired_cost import HEADER, analyze


def club_state(trial, candidate, reduced, lake, ambient=1, field_budget="", water_owner=False):
    output = [2560, 1440] if lake else [1920, 1080]
    scene = trial["scene"]
    if (scene["output"] != output or scene["scale"] != 1 or scene["msaa"] != 4
            or scene["seed"] != "VQ-RTL" or scene["time"] != 1.5 or not scene["model"] or not scene["camera"]):
        raise ValueError("Unexpected Club scene")
    if water_owner:
        lighting = scene["lighting"]
        expected = ("--capture --scripted --t=1.5 --aircraft=jensen-das-ugly-stik-60 --lake_target=level "
                    "--rt=full --rt_field=on --rt_specular_range=100 --rt_apertures=on --engine_shadows "
                    "--time-of-day=08:00 --rt_quality=high").split()
        if (sorted(lighting["arguments"]) != sorted(expected) or not lighting["sun"] or not lighting["color"]
                or lighting["energy"] <= 0 or not lighting["wind"] or lighting["shadows"] is not True):
            raise ValueError("Unexpected lake lighting")
    stable = {}
    for key in ("before", "after"):
        status = trial[key]
        if status.get("field_budget", "") != field_budget:
            raise ValueError("Unexpected field budget")
        if water_owner:
            water = status["water"]
            if (water["mode"] != ("probe" if candidate else "planar")
                    or water["planar_active_at_report"] is not (not candidate)
                    or water["capture_size_at_report"] != ([0, 0] if candidate else [960, 540])
                    or water["requested"] != ("" if candidate else "planar") or water.get("split_capture")):
                raise ValueError("Unexpected lake reflection owner")
        if status.get("frame_index", None if field_budget or water_owner else 0) != 0:
            raise ValueError("Unexpected sample frame")
        full = candidate or water_owner
        if (status["active"] is not full or status["controller"] is not full
                or status["pending_builds"] != 0 or status["debug_flags"] != trial["flags"]):
            raise ValueError("Unexpected Club route")
        if full:
            if (status["samples"] != (4 if reduced else 16) or status["ambient_samples"] != (ambient if reduced else 4) or status["specular_samples"] != 1
                    or status["specular_range"] != 100 or status["lit_instances"] <= 0
                    or status["textured_instances"] <= 0 or status["tlas_instances"] < status["lit_instances"]):
                raise ValueError("Unexpected Club lighting")
        elif status["tlas_instances"] or status["surface_table_bytes"]:
            raise ValueError("Off retained RT resources")
        state = {k: v for k, v in status.items() if k not in ("video_memory_estimate_peak", "max_delta_us")}
        if stable and state != stable:
            raise ValueError("Club scene changed during timing")
        stable = state
    return stable


def club_memory(path, duration):
    raw = path.read_bytes()
    rows = list(csv.reader(io.StringIO(raw.decode("utf-8")), strict=True))
    if len(rows) < duration or any(len(row) != 4 for row in rows):
        raise ValueError("Incomplete device memory log")
    used = [int(row[1]) for row in rows]
    if min(used) <= 0:
        raise ValueError("Invalid device memory sample")
    return {"device_peak_mib": max(used), "device_initial_mib": used[0],
            "memory_samples": len(used), "memory_sha256": hashlib.sha256(raw).hexdigest()}


def pair(directories, samples, strata=False, club=False, reduced=False, lake=False, ambient=1, field_budget="", water_owner=False):
    if ambient not in (1, 2, 3) or (ambient != 1 and not reduced):
        raise ValueError("Ambient trials require reduced mode")
    if field_budget not in ("", "sun", "both") or (field_budget and reduced):
        raise ValueError("Field budget requires a combined High trial")
    if water_owner and (reduced or lake or field_budget):
        raise ValueError("Water ownership requires the 1080p High lake comparison")
    club = club or reduced or lake or bool(field_budget) or water_owner
    if club and strata:
        raise ValueError("Specify one workload")
    if len(directories) < 6 or len(directories) % 2:
        raise ValueError("Supply at least three complete pairs")
    workload = "r0b-diffuse-1080-vulkan-4x" if strata else "r0b-v1-1080-vulkan-4x"
    baseline, candidate = (1736, 1736 | 4194304) if strata else (0, 1736)
    fixture = "/v2_viewport_probe.gd"
    states = {}
    if club:
        workload, candidate, fixture = "club-stik-14m-1080-vulkan-4x", 3389128, "/v2_club_probe.gd"
    if water_owner:
        workload, baseline, fixture = "club-stik-water-owner-1080-vulkan-4x", candidate & ~32768, "/v2_lake_probe.gd"
    if lake:
        workload = "club-stik-lake-1440-vulkan-4x"
    if field_budget:
        workload += f"-field-{field_budget}"
    if reduced:
        workload += "-reduced"
        if ambient != 1:
            workload += f"-ambient{ambient}"
    stream = io.StringIO()
    writer = csv.writer(stream)
    writer.writerow(HEADER)
    common = None
    available = None
    runs = []
    for i, root in enumerate(directories):
        trial = json.loads((root / "result.json").read_text(encoding="utf-8"))
        receipt = json.loads((root / "receipt.json").read_text(encoding="utf-8"))
        if receipt["engine_exit"] != 0 or receipt["stop_reason"] != "completed":
            raise ValueError(f"{root}: incomplete run")
        start = datetime.strptime(receipt["started_utc"], "%Y-%m-%dT%H:%M:%SZ")
        if available is not None and start < available:
            raise ValueError(f"{root}: overlapping or out-of-order runs")
        available = start + timedelta(seconds=receipt["duration_s"])
        warm, span = trial["warmup_us"], trial["submission_span_us"]
        if warm < 10_000_000 or span < 60_000_000 or (warm + span) / 1e6 > receipt["duration_s"] + 1:
            raise ValueError(f"{root}: invalid or short duration")
        if trial["adapter"] != receipt["gpu"] or not receipt["script"].endswith(fixture):
            raise ValueError(f"{root}: unexpected fixture or adapter")
        identity = {k: receipt[k] for k in ("engine_sha256", "gpu", "driver", "extra_arguments")}
        identity["scene"] = trial["scene"]
        if common is None:
            common = identity
        if common != identity or trial["scene"]["fixed_sample_frame"] != 0:
            raise ValueError(f"{root}: mixed inputs or varying sample frame")
        if trial["scene"].get("floor_brdf") != ([0.0, 1.0] if strata else None):
            raise ValueError(f"{root}: unexpected receiver")
        number = i // 2 + 1
        arm, flags = ("control", baseline) if i % 4 in (0, 3) else ("candidate", candidate)
        if (trial["round"], trial["flags"], trial["samples"]) != (number, flags, samples):
            raise ValueError(f"{root}: expected round {number} {arm} with {samples} samples")
        if club:
            state = club_state(trial, arm == "candidate", reduced, lake, ambient, field_budget, water_owner)
            if states.setdefault(arm, state) != state:
                raise ValueError("Inconsistent Club coverage across rounds")
        raw = (root / "timings.csv").read_bytes()
        rows = csv.reader(io.StringIO(raw.decode("utf-8")), strict=True)
        if next(rows, None) != HEADER:
            raise ValueError(f"{root}: incorrect header")
        count = 0
        for count, row in enumerate(rows, 1):
            if row[:-1] != [str(number), arm, workload, str(flags), str(count), f"frozen-{count}"]:
                raise ValueError(f"{root}: unexpected frame {count}")
            writer.writerow(row)
        if count != samples:
            raise ValueError(f"{root}: incomplete tape")
        runs.append({"round": number, "arm": arm, "started_utc": receipt["started_utc"],
                     "warmup_us": warm, "submission_span_us": span,
                     "gpu_temp_peak_c": receipt["gpu_temp_peak_c"], "csv_sha256": hashlib.sha256(raw).hexdigest()})
        if club:
            runs[-1].update(club_memory(root / "memory.csv", receipt["duration_s"]))
            runs[-1]["engine_peak_bytes"] = trial["after"]["video_memory_estimate_peak"]
    if club:
        common["routes"] = states
    if strata:
        # The inherited scene recipe is recorded before the diffuse override.
        scene = common["scene"]
        if "floor" in scene:
            scene["floor"]["metallic"], scene["floor"]["roughness"] = scene["floor_brdf"]
    stream.seek(0)
    return {"inputs": common, "runs": runs, **analyze(stream, samples, len(runs) // 2)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", type=Path, nargs="+")
    parser.add_argument("--samples", type=int, default=3660)
    parser.add_argument("--strata", action="store_true", help="Compare A4 with reduced diffuse sampling on a matte floor")
    parser.add_argument("--club", action="store_true", help="Check frozen Club Off and combined renders")
    parser.add_argument("--reduced", action="store_true", help="Check Club with four sun and one ambient ray")
    parser.add_argument("--ambient", type=int, default=1, help="Select one, two or three ambient rays in reduced mode")
    parser.add_argument("--lake", action="store_true", help="Check 1440p lake Off and combined renders")
    parser.add_argument("--field-budget", choices=("sun", "both"), default="",
                        help="Check field sampling on combined High in both processes")
    parser.add_argument("--water-owner", action="store_true", help="Compare active planar and traced water at 1080p")
    args = parser.parse_args()
    try:
        result = pair(args.directories, args.samples, args.strata, args.club, args.reduced, args.lake, args.ambient, args.field_budget, args.water_owner)
    except (KeyError, ValueError, csv.Error, OSError, TypeError) as error:
        parser.error(str(error))
    print(json.dumps(result, default=float, allow_nan=False, indent=2))


if __name__ == "__main__":
    main()
