"""VQ-07e. Compare two capture_field_reflections.gd directories on the same host."""

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageStat


FRAMES = ["clear_first", "clear", "fair_first", "fair",
          *(f"bank_{i:02}" for i in range(36)), "pilot", "return", "club"]
TRIAL_FIELDS = {"sha256", "ambient", "sky_contribution", "field", "omit_disc"}
# Half-open rectangles in the 1080p fixture. The pilot box includes sky around
# the model. Check placement again if the installation or camera changes.
PATCHES = {
    "fair": {"red_wing": (830, 446, 901, 480), "white_wing": (794, 390, 834, 416),
             "fin": (631, 551, 656, 571), "gear": (951, 612, 962, 643),
             "muffler": (1095, 448, 1132, 460), "sky": (20, 20, 1900, 250)},
    "club": {"porch_wall": (874, 520, 917, 605), "turf": (1260, 885, 1520, 996)},
    "pilot": {"stik": (937, 525, 975, 554)},
}


def load(directory):
    report = json.loads((directory / "flight.json").read_text())
    frames = report.pop("frames")
    if report["format"] != "VQ-07e" or report["errors"] or set(frames) != set(FRAMES):
        raise ValueError(f"{directory}: failed or incomplete capture")
    trial = report.pop("trial") or "stock"
    return trial, report, frames


def match(a, b, label, skip=()):
    changed = sorted(k for k in (a.keys() | b.keys()) - set(skip)
                     if k not in a or k not in b or a[k] != b[k])
    if changed:
        raise ValueError(f"{label}: mismatched {', '.join(changed)}")


def read(directory, name, frame):
    path = directory / (name + ".png")
    if hashlib.sha256(path.read_bytes()).hexdigest() != frame["sha256"]:
        raise ValueError(f"{path}: image hash mismatch")
    with Image.open(path) as image:
        if image.size != (1920, 1080):
            raise ValueError(f"{path}: expected 1080p")
        return image.convert("RGB")


def stats(delta):
    # Count a pixel once using its largest absolute display-code change.
    r, g, b = delta.split()
    counts = ImageChops.lighter(ImageChops.lighter(r, g), b).histogram()
    return {"changed": sum(counts[1:]), "ge4": sum(counts[4:]), "ge16": sum(counts[16:]),
            "peak": max(i for i, n in enumerate(counts) if n)}


def compare(left, right):
    a, first, frames_a = load(left)
    b, second, frames_b = load(right)
    match(first, second, "flight")
    for name in FRAMES:
        match(frames_a[name], frames_b[name], name, TRIAL_FIELDS)
    result = {}
    for name in FRAMES:
        x, y = read(left, name, frames_a[name]), read(right, name, frames_b[name])
        delta = ImageChops.difference(x, y)
        result[name] = stats(delta)
        for label, box in PATCHES.get(name, {}).items():
            means = [[round(c, 1) for c in ImageStat.Stat(im.crop(box)).mean] for im in (x, y)]
            result[name].setdefault("patches", {})[label] = {
                "box": box, "mean_rgb": means, **stats(delta.crop(box))}
    return {"left": a, "right": b, "frames": result}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("left", type=Path)
    parser.add_argument("right", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(args.left, args.right), indent=2))
