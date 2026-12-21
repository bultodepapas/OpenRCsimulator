"""VQ-01d. Compare two checked capture_stik_visibility.gd runs at native pixel size."""

import argparse
import hashlib
import json
import math
from pathlib import Path

from PIL import Image, ImageChops


RANGES = [5, 20, 50, 100, 200]
SEQUENCES = {"flight": 64, **{f"arc_{d:03}": 36 for d in RANGES}}
LABELS = ["before", "installed", *(f"{name}_{i:02}" for name, count in SEQUENCES.items()
                                  for i in range(count)), "restored"]


def read(directory):
    report = json.loads((directory / "flight.json").read_text())
    frames = report.pop("frames")
    arm = report.pop("arm")
    if (report["format"] != "VQ-01d" or report["errors"] or set(frames) != set(LABELS)
            or arm not in ("stock", "mip5", "flat", "film", "panels") or report["trial"]
            or report["graphics"]["active"] != "high" or report["graphics"]["renderer"] != "forward_plus"
            or report["msaa"] != 2 or report["scale"] != 1 or report["fps"] != 24
            or report["view"] != "pilot" or report["zoom"] != "constant"
            or report["aircraft"] != "jensen-das-ugly-stik-60" or not report["manifest_sha256"]
            or report["physics"]["identity"]["backend"] != "native" or report["surfaces"] != 14
            or report["ranges_m"] != RANGES or report["crop"] != [720, 300, 480, 480]):
        raise ValueError(f"{directory}: incomplete or unsuitable capture")
    for label, frame in frames.items():
        flying = label.startswith("flight_")
        tick = (int(label[-2:]) + 1) * 10 if flying else (0 if label in ("before", "installed") else 640)
        if frame["tick"] != tick or frame["paused"] == flying or frame["magnifier"]:
            raise ValueError(f"{directory}/{label}: wrong tick, pause or magnifier")
        if (frame["preset"] != "fair_cumulus" or frame["field"] or frame["omit_disc"]
                or not 0 < frame["fov"] < 180 or not math.isfinite(frame["range_m"])):
            raise ValueError(f"{directory}/{label}: invalid lighting or camera")
        if label.startswith("arc_") and abs(frame["range_m"] - int(label[4:7])) > 0.001:
            raise ValueError(f"{directory}/{label}: camera out of position")
    return arm, report, frames


def region(directory, label, frame):
    path = directory / (label + ".png")
    if hashlib.sha256(path.read_bytes()).hexdigest() != frame["sha256"]:
        raise ValueError(f"{path}: hash mismatch")
    with Image.open(path) as image:
        if image.size != ((1920, 1080) if frame["full"] else (480, 480)):
            raise ValueError(f"{path}: size mismatch")
        rgb = image.convert("RGB")
        return rgb.crop((720, 300, 1200, 780)) if frame["full"] else rgb


def compare(left, right):
    if left.samefile(right):
        raise ValueError("Use separate capture directories")
    a, first, frames = read(left)
    b, second, other = read(right)
    if first != second:
        raise ValueError("Different aircraft, lighting, graphics, engine or camera configuration")
    for label in LABELS:
        x, y = frames[label], other[label]
        if x.keys() != y.keys() or any(x[k] != y[k] for k in x if k != "sha256"):
            raise ValueError(f"{label}: unmatched pose, state, inputs or rendering")
    rows = {}
    for label in LABELS:
        x = region(left, label, frames[label])
        y = region(right, label, other[label])
        red, green, blue = ImageChops.difference(x, y).split()
        delta = ImageChops.lighter(ImageChops.lighter(red, green), blue)
        histogram = delta.histogram()
        rows[label] = {"peak": delta.getextrema()[1], "ge4": sum(histogram[4:]),
                       "ge16": sum(histogram[16:]), "ge64": sum(histogram[64:])}
        if (a == b or label in ("before", "restored")) and frames[label]["sha256"] != other[label]["sha256"]:
            raise ValueError(f"{label}: repeat or restoration did not match")
    return {"left": a, "right": b, "frames": rows}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("left", type=Path)
    parser.add_argument("right", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(args.left, args.right), indent=2))
