"""Verify and pair V2 fixture directories in launch order."""

import argparse
import csv
import hashlib
import io
import json
from datetime import datetime, timedelta
from pathlib import Path

from paired_cost import HEADER, analyze


def pair(directories, samples, strata=False):
    if len(directories) < 6 or len(directories) % 2:
        raise ValueError("Supply at least three complete pairs")
    workload = "r0b-diffuse-1080-vulkan-4x" if strata else "r0b-v1-1080-vulkan-4x"
    baseline, candidate = (1736, 1736 | 4194304) if strata else (0, 1736)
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
        if trial["adapter"] != receipt["gpu"] or not receipt["script"].endswith("/v2_viewport_probe.gd"):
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
    args = parser.parse_args()
    try:
        result = pair(args.directories, args.samples, args.strata)
    except (KeyError, ValueError, csv.Error, OSError, TypeError) as error:
        parser.error(str(error))
    print(json.dumps(result, default=float, allow_nan=False, indent=2))


if __name__ == "__main__":
    main()
