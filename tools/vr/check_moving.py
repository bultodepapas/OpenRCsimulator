"""Check the 100 m pilot-camera roll against simultaneous simulated VR views."""

import argparse
from collections import defaultdict
import csv
from hashlib import sha256
from io import BytesIO
import json
import math
from pathlib import Path
import re
from statistics import median

from tools.vr import check_stereo
from tools.vr.check_visibility import MIN_DELTA, footprint, project


CROP = (320, 192)
FRAMES = 60
STRONG_DELTA = 64
VIEWS = ("desktop", "left", "right")


def verify(folder):
    from PIL import Image

    check_stereo.verify(folder, lean=True)
    log, = folder.glob("check/*/engine.log")
    xr, text = check_stereo.diagnostics(log)
    if xr["world_scale"] != 1 or text.splitlines().count("VR_PROBE moving complete tick=0 frames=60") != 1:
        raise ValueError("Expected a complete true-scale roll at tick zero")
    start, = re.findall(r"^VR_PROBE roll origin=\((\d+), (\d+)\) desktop=\(1920, 1080\) span=([\d.]+)$", text, re.M)
    origin = tuple(map(int, start[:2]))
    size = tuple(map(int, xr["eye_size"]))
    if any(a + b > c for a, b, c in zip(origin, CROP, size)):
        raise ValueError("Invalid eye crop")
    frames = re.findall(r"^VR_PROBE roll frame=(\d+) range=([\d.]+) fov=([\d.]+)$", text, re.M)
    if [int(f[0]) for f in frames] != list(range(FRAMES)):
        raise ValueError("Expected 60 ordered samples")
    # Default constant auto-zoom holds 30 face-on pixels at reference height.
    expected = math.degrees(2 * math.atan(float(start[2]) * 1080 / (2 * 100 * 30)))
    for _, distance, fov in frames:
        if abs(float(distance) - 100) > .001 or abs(float(fov) - expected) > .01:
            raise ValueError("Unexpected range or pilot zoom")

    original, = (folder / "profile").rglob("vr-*-0.png")
    pid = original.name.split("-")[1]
    sources = {}
    captures = re.findall(r"^VR_PROBE ([\w-]+)_eye=(\d+) size=\((\d+), (\d+)\) file=(.+)$", text, re.M)

    finishes = ["factory"]
    provenance = {}
    pairs = re.findall(r"^VR_PROBE paint (.+)$", text, re.M)
    if pairs or any(r[0].startswith("honeybee-") for r in captures):
        pattern = r"pair=factory,honeybee tier=(low|medium|high) manifest=([a-f0-9]{64})"
        match = re.fullmatch(pattern, pairs[0]) if len(pairs) == 1 else None
        if not match:
            raise ValueError("Missing or ambiguous paint comparison identity")
        finishes.append("honeybee")
        provenance = dict(tier=match[1], model_manifest_sha256=match[2])

    records = defaultdict(list)
    for record in captures:
        records[record[0], int(record[1])].append(record)

    def load(tag, eye=0):
        path = original.with_name(f"{tag}-{pid}-{eye}.png")
        if len(records[tag, eye]) != 1:
            raise ValueError(f"Missing or duplicated capture for {path.name}")
        record, = records[tag, eye]
        shape = (1920, 1080) if tag.removeprefix("honeybee-").startswith(("empty-", "pilot-")) else size
        if Path(record[4]).name != path.name or tuple(map(int, record[2:4])) != shape:
            raise ValueError(f"Wrong source for {path.name}")
        data = path.read_bytes()
        sources[path.name] = sha256(data).hexdigest()
        with Image.open(BytesIO(data)) as im:
            if im.format != "PNG" or im.size != CROP:
                raise ValueError(f"Invalid crop for {path.name}")
            return im.convert("RGB")

    before = [load("arc-before", eye) for eye in range(2)]
    after = [load("arc-after", eye) for eye in range(2)]
    rows = []
    seen = set()
    for i in range(FRAMES):
        pose = dict(azimuth=3 + 12 * i / (FRAMES - 1), elevation=2.3)
        for view in VIEWS:
            if view == "desktop":
                background = control = load(f"empty-{i:02}")
                tag, eye = f"pilot-{i:02}", 0
                center = (160, 96)
            else:
                eye = int(view == "right")
                background, control = before[eye], after[eye]
                tag = f"arc-{i:02}"
                pixel = project(xr, eye, pose, 100)
                center = tuple(p - offset for p, offset in zip(pixel, origin))
            for finish in finishes:
                frame = load(tag if finish == "factory" else "honeybee-" + tag, eye)
                digest = sha256(frame.tobytes()).digest()
                if digest in seen:
                    raise ValueError(f"Repeated frame at {finish} {view} {i}")
                seen.add(digest)
                try:
                    sample = footprint(background, control, frame, center, 32)
                    if len(finishes) > 1:
                        sample["strong_px"] = contrast(background, frame, sample["changed_px"])
                except ValueError as error:
                    raise ValueError(f"{finish} {view} frame {i}: {error}") from error
                rows.append(dict(frame=i, view=view, paint=finish, bank_deg=i * 360 // FRAMES, **pose, **sample))
    if len(finishes) > 1:
        provenance["strong_delta"] = STRONG_DELTA
        provenance["paired_counts"] = compare_counts(rows)
    return dict(fps=30, range_m=100, eye_size=size, eye_origin=origin, desktop_fov_deg=float(frames[0][2]),
                min_delta=MIN_DELTA, samples=rows, sources=sources, finishes=finishes, **provenance)


def contrast(background, frame, aircraft_pixels):
    """Count stronger differences with the 64-code threshold from CAM-22."""
    from PIL import ImageChops

    r, g, b = ImageChops.difference(frame, background).split()
    counts = ImageChops.lighter(ImageChops.lighter(r, g), b).histogram()
    if sum(counts[MIN_DELTA:]) != aircraft_pixels:
        raise ValueError("Change outside the aircraft window")
    return sum(counts[STRONG_DELTA:])


def compare_counts(samples):
    """Compare identical poses separately for each camera, without pooling eyes."""
    result = []
    for view in VIEWS:
        rows = [r for r in samples if r["view"] == view]
        for key in ("changed_px", "strong_px"):
            factory = [r[key] for r in rows if r["paint"] == "factory"]
            honeybee = [r[key] for r in rows if r["paint"] == "honeybee"]
            deltas = [h - f for f, h in zip(factory, honeybee, strict=True)]
            result.append(dict(view=view, metric=key, factory_median=median(factory),
                               honeybee_median=median(honeybee), more=sum(d > 0 for d in deltas),
                               same=deltas.count(0), fewer=sum(d < 0 for d in deltas)))
    return result


def write_report(folder, out, data):
    """Copy only verified crops. The viewer works from disk without a web server."""
    out.mkdir()
    original, = (folder / "profile").rglob("vr-*-0.png")
    pid = original.name.split("-")[1]
    for name, digest in data["sources"].items():
        raw = original.with_name(name).read_bytes()
        if sha256(raw).hexdigest() != digest:
            raise ValueError(f"Changed after verification: {name}")
        (out / name).write_bytes(raw)
    (out / "measurements.json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    with (out / "measurements.csv").open("w", newline="", encoding="utf-8") as output:
        writer = csv.DictWriter(output, fieldnames=list(data["samples"][0]))
        writer.writeheader()
        writer.writerows(data["samples"])
    template = Path(__file__).with_name("moving.html").read_text(encoding="utf-8")
    viewer = template.replace("CAPTURE_PID", pid).replace("SAMPLE_DATA", json.dumps(data["samples"]))
    viewer = viewer.replace("PAIRED_COUNTS", json.dumps(data.get("paired_counts", [])))
    (out / "index.html").write_text(viewer, encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--report", type=Path, help="New directory for the local comparison")
    args = parser.parse_args()
    try:
        result = verify(args.folder)
        if args.report:
            write_report(args.folder, args.report, result)
        for name in VIEWS:
            for finish in result["finishes"]:
                rows = [r for r in result["samples"] if r["view"] == name and r["paint"] == finish]
                counts = [r["changed_px"] for r in rows]
                print(f"{name} {finish}: {len(counts)} frames, changed pixels {min(counts)}–{max(counts)}, "
                      f"median {median(counts)}")
    except (OSError, ValueError, KeyError, TypeError, IndexError) as exc:
        parser.error(str(exc))
