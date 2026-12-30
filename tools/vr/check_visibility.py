"""X-PERC-9.3c. Measure static aircraft footprints in the two pre-distortion eye buffers."""

import argparse
from hashlib import sha256
import json
import math
from pathlib import Path
import re

from tools.vr import check_stereo


RANGES = (50, 100, 200)
# A reproducible mask on the probe's 8-bit previews, not a human vision threshold.
MIN_DELTA = 8


def project(xr, eye, pose, distance):
    """Project the model CG from head space using Godot's column-major transforms."""
    yaw = math.radians(pose["azimuth"])
    up = math.radians(pose["elevation"])
    point = (math.sin(yaw) * math.cos(up), math.sin(up), -math.cos(yaw) * math.cos(up))
    offset = xr["offsets"]["args"][eye]["args"]
    relative = [v * distance - offset[9 + i] for i, v in enumerate(point)]
    local = [sum(offset[i * 3 + j] * relative[j] for j in range(3)) for i in range(3)] + [1]
    p = xr["projections"]["args"][eye]["args"]
    x, y, _, w = [sum(p[j * 4 + i] * local[j] for j in range(4)) for i in range(4)]
    if w <= 0:
        raise ValueError("Target behind the eye")
    width, height = xr["eye_size"]
    return round(width * (1 + x / w) / 2), round(height * (1 - y / w) / 2)


def mask(a, b):
    from PIL import ImageChops

    r, g, blue = ImageChops.difference(a, b).split()
    return ImageChops.lighter(ImageChops.lighter(r, g), blue).point(lambda v: 255 if v >= MIN_DELTA else 0)


def footprint(empty, after, frame, center, radius):
    x, y = center
    rect = x - radius, y - radius, x + radius, y + radius
    if min(rect[:2]) < 0 or rect[2] > frame.width or rect[3] > frame.height:
        raise ValueError("Target outside the captured eye")
    background = empty.crop(rect)
    if mask(background, after.crop(rect)).getbbox():
        raise ValueError(f"Background changed at {center}")
    changed = mask(background, frame.crop(rect))
    box = changed.getbbox()
    if not box:
        raise ValueError(f"No aircraft pixels at {center}")
    left, top, right, bottom = box
    if min(left, top) == 0 or max(right, bottom) == 2 * radius:
        raise ValueError(f"Clipped mask at {center}")
    # The visual surrounds the CG. Allow two pixels for projection rounding
    # and thin parts dropping below the mask threshold at the longest range.
    if not (left - 2 <= radius < right + 2 and top - 2 <= radius < bottom + 2):
        raise ValueError(f"Mask misses projected aircraft at {center}")
    return dict(center_px=center, width_px=right - left, height_px=bottom - top,
                changed_px=changed.histogram()[255])


def verify(folder):
    from PIL import Image

    # Require the same calibrated stereo view, lean and process as the menu check.
    check_stereo.verify(folder, lean=True)
    log, = folder.glob("check/*/engine.log")
    xr, text = check_stereo.diagnostics(log)
    raw, = re.findall(r"^VR_PROBE visibility complete tick=0 poses=(.+)$", text, re.M)
    poses = json.loads(raw)
    expected = {(az, el, heading, bank) for el in (10, 1)
                for az, heading, bank in ((-15, -90, 0), (-5, 180, -30), (5, 180, 30), (15, 90, 0))}
    if len(poses) != len(expected) or {(p["azimuth"], p["elevation"], p["heading"], p["bank"])
                                      for p in poses} != expected:
        raise ValueError("Unexpected visibility poses")
    original, = (folder / "profile").rglob("vr-*-0.png")
    pid = original.name.split("-")[1]
    size = tuple(map(int, xr["eye_size"]))

    def pair(tag):
        images = []
        for eye in range(2):
            path = original.with_name(f"{tag}-{pid}-{eye}.png")
            records = re.findall(rf"^VR_PROBE {tag}_eye={eye} .* file=(.+)$", text, re.M)
            if len(records) != 1 or Path(records[0]).name != path.name:
                raise ValueError(f"Missing or stale eye capture for {path.name}")
            with Image.open(path) as image:
                if image.format != "PNG" or image.size != size:
                    raise ValueError(f"Invalid image for {path.name}")
                images.append(image.convert("RGB"))
        if images[0] == images[1]:
            raise ValueError(f"Duplicate eyes for {tag}")
        return images

    before, after = pair("before"), pair("after")
    rows = []
    seen = set()
    for distance in RANGES:
        for eye, frame in enumerate(pair(f"range-{distance}")):
            digest = sha256(frame.tobytes()).digest()
            if digest in seen:
                raise ValueError("Repeated image across ranges")
            seen.add(digest)
            # A fixed angular window covers the closest stock model without
            # overlapping its neighbours, including at the lower elevation.
            radius = round(min(size) * 0.025)
            for pose in poses:
                center = project(xr, eye, pose, distance)
                result = footprint(before[eye], after[eye], frame, center, radius)
                rows.append(dict(distance_m=distance, eye=eye, **pose, **result))
    return dict(eye_size=size, min_delta=MIN_DELTA, samples=rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="Monado evidence directory recorded with --visibility")
    try:
        print(json.dumps(verify(parser.parse_args().folder), indent=2))
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        parser.error(str(error))
