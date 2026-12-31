"""Verify the optional aircraft screen against the unaided 100 m view in each eye."""

import argparse
from hashlib import sha256
from io import BytesIO
import json
import math
from pathlib import Path
import re

from tools.vr import check_stereo
from tools.vr.check_visibility import footprint, mask, project


BANKS = [0, 6, 90, 174, 180, 186, 270, 354]


def screen_center(xr, eye):
    # Fixed position relative to the centred pilot in metres, from vr_spotter.gd.
    x, y, depth = 0.58, -0.42, 1.65
    pose = dict(azimuth=math.degrees(math.atan2(x, depth)),
                elevation=math.degrees(math.atan2(y, math.hypot(x, depth))))
    return project(xr, eye, pose, math.hypot(x, y, depth))


def measure(off_empty, on_empty, off, on, aircraft, screen, radius):
    """Compare two images of the same paused pose with their own empty views."""
    x, y = aircraft
    region = (x - 32, y - 32, x + 32, y + 32)
    if mask(off.crop(region), on.crop(region)).getbbox():
        raise ValueError("Spotter changed the main aircraft image")
    original = footprint(off_empty, on_empty, off, aircraft, 32)
    inset = footprint(on_empty, on_empty, on, screen, radius)
    if max(inset["width_px"], inset["height_px"]) <= max(original["width_px"], original["height_px"]):
        raise ValueError("No magnification at the expected screen position")
    # The projected CG is off centre on this side view. Centre the practice
    # crop on the visible outline so the 128 px window keeps the whole tail.
    x, y = screen
    window = (x - radius, y - radius, x + radius, y + radius)
    left, top, right, bottom = mask(on_empty.crop(window), on.crop(window)).getbbox()
    inset["crop_center_px"] = (x - radius + (left + right) // 2, y - radius + (top + bottom) // 2)
    return dict(unaided=original, inset=inset)


def verify(folder):
    from PIL import Image

    check_stereo.verify(folder, lean=True)
    log, = folder.glob("check/*/engine.log")
    xr, text = check_stereo.diagnostics(log)
    banks, = re.findall(r"^VR_PROBE spotter complete tick=0 banks=(.+)$", text, re.M)
    if json.loads(banks) != BANKS or xr["world_scale"] != 1:
        raise ValueError("Unexpected roll poses or world scale")
    first, = (folder / "profile").rglob("vr-*-0.png")
    pid = first.name.split("-")[1]
    sources = {}

    def read(tag, eye):
        file = first.with_name(f"spot-{tag}-{pid}-{eye}.png")
        name, = re.findall(rf"^VR_PROBE spot-{tag}_eye={eye} .+ file=(.+)$", text, re.M)
        if Path(name.replace("\\", "/")).name != file.name:
            raise ValueError(f"Capture from another session: {name}")
        raw = file.read_bytes()
        sources[file.name] = sha256(raw).hexdigest()
        with Image.open(BytesIO(raw)) as image:
            if image.format != "PNG" or image.size != tuple(xr["eye_size"]):
                raise ValueError(f"Expected full eye capture: {name}")
            return image.convert("RGB")

    rows = []
    for eye in range(2):
        aircraft = project(xr, eye, dict(azimuth=9, elevation=2.3), 100)
        screen = screen_center(xr, eye)
        radius = round(min(xr["eye_size"]) * 0.09)
        off_empty, on_empty = read("off-empty", eye), read("on-empty", eye)
        seen = set()
        for bank in BANKS:
            off, on = read(f"off-{bank}", eye), read(f"on-{bank}", eye)
            try:
                values = measure(off_empty, on_empty, off, on, aircraft, screen, radius)
            except ValueError as error:
                raise ValueError(f"Eye {eye} at {bank} degrees: {error}") from error
            x, y = screen
            inset = values["inset"]
            if (inset["height_px"] > inset["width_px"]) != (bank in (90, 270)):
                raise ValueError(f"Unexpected inset orientation in eye {eye} at {bank} degrees")
            digest = sha256(on.crop((x - radius, y - radius, x + radius, y + radius)).tobytes()).digest()
            if digest in seen:
                raise ValueError(f"Repeated inset in eye {eye} at {bank} degrees")
            seen.add(digest)
            rows.append(dict(eye=eye, bank=bank, **values))
    return dict(samples=rows, sources=sources, eye_size=xr["eye_size"], pid=pid)


def practice_cases(data):
    cases = []
    for row in data["samples"]:
        angle = row["bank"]
        if angle in (90, 270):
            continue
        for view, mode in (("unaided", "off"), ("inset", "on")):
            sample = row[view]
            center = sample.get("crop_center_px", sample["center_px"])
            if (max(sample["width_px"], sample["height_px"]) > 128
                    or any(p < 64 or p + 64 > limit for p, limit in zip(center, data["eye_size"]))):
                raise ValueError("Spotter practice crop would clip the aircraft or eye")
            name = f"spot-{mode}-{angle}-{data['pid']}-{row['eye']}.png"
            cases.append(dict(image=name, view=view, eye=row["eye"], center=center, bank=angle,
                              answer="inverted" if 90 < angle < 270 else "upright"))
    return cases


def write_report(folder, out, data):
    cases = practice_cases(data)
    out.mkdir()
    first, = (folder / "profile").rglob("vr-*-0.png")
    for name, digest in data["sources"].items():
        raw = first.with_name(name).read_bytes()
        if sha256(raw).hexdigest() != digest:
            raise ValueError(f"Changed after verification: {name}")
        if "empty" not in name:
            (out / name).write_bytes(raw)
    (out / "measurements.json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    practice = Path(__file__).with_name("orientation.html").read_text(encoding="utf-8")
    (out / "orientation.html").write_text(practice.replace("TRIAL_CASES", json.dumps(cases))
                                          .replace("ACTIVE_SAMPLES", "null"), encoding="utf-8")
    template = Path(__file__).with_name("spotter.html").read_text(encoding="utf-8")
    (out / "index.html").write_text(template.replace("SPOTTER_DATA", json.dumps(data["samples"]))
                                    .replace("CAPTURE_PID", data["pid"]), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    data = verify(args.folder)
    for name in ("unaided", "inset"):
        widths = [max(row[name]["width_px"], row[name]["height_px"]) for row in data["samples"]]
        print(f"{name} longest dimension: {min(widths)}–{max(widths)} pixels")
    if args.report:
        write_report(args.folder, args.report, data)
