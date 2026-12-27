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


def wing_run(path, patched, trial):
    report = json.loads((path / "result.json").read_text())
    receipt = json.loads((path / "receipt.json").read_text())
    if (report["step"] != "VQ-RTL-D.1" or report["errors"] or receipt["engine_exit"] != 0
            or receipt["stop_reason"] != "completed" or receipt["engine_sha256"] != report["engine_sha256"]
            or report["patched"] != patched or report["trial"] != trial
            or report["directional"] != (trial or not patched) or report["msaa"] != 2
            or report["graphics"]["renderer"] != "forward_plus" or report["driver"] != "vulkan"):
        raise ValueError(f"{path}: wrong wing run or engine")
    captures = report.pop("captures")
    report["gpu_driver"] = receipt["driver"]
    return report, captures


def compare_wings(flat, field, official):
    a, control = wing_run(flat, True, False)
    b, trial = wing_run(field, True, True)
    c, reference = wing_run(official, False, False)
    match(a, b, "patched control", {"trial", "directional"})
    match(b, c, "official reference", {"trial", "patched", "engine_sha256"})
    result = {}
    for sun in ("sun65", "sun8"):
        key = "wing_" + sun
        x, y, z = control[key], trial[key], reference[key]
        # Keep the displayed sky, exposure and sunlight fixed across processes.
        match(x, y, key, {"ambient", "cards_srgb", "field", "field_radiance", "omit_disc", "image_sha256", "poses"})
        match(y, z, key, {"cards_srgb", "image_sha256", "poses"})
        cards = [{k: [round(t * 255) for t in rgb] for k, rgb in run["cards_srgb"].items()} for run in (x, y, z)]
        if cards[0]["up"] != cards[0]["down"] or cards[1]["up"] == cards[1]["down"]:
            raise ValueError(f"{key}: expected flat control and directional trial")
        result[key] = {"cards_rgb8": cards}
        views = {key: (x, y, z)}
        for bank in ("-35", "35"):
            poses = [v["poses"][bank] for v in (x, y, z)]
            if len({pose["frame"] for pose in poses}) != 1:
                raise ValueError(f"{key} bank {bank}: mismatched pose")
            views[f"{sun}_bank{bank}"] = poses
        for name, frames in views.items():
            left, right, stock = (read(path, name, {"sha256": f["image_sha256"]})
                                  for path, f in zip((flat, field, official), frames))
            result.setdefault(name, {}).update(flat_to_field=stats(ImageChops.difference(left, right)),
                                               field_to_official=stats(ImageChops.difference(right, stock)))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("left", type=Path)
    parser.add_argument("right", type=Path)
    parser.add_argument("--wing", metavar="OFFICIAL", type=Path, help="Compare patched flat and directional with stock")
    args = parser.parse_args()
    data = compare_wings(args.left, args.right, args.wing) if args.wing else compare(args.left, args.right)
    print(json.dumps(data, indent=2))
