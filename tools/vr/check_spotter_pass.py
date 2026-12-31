"""Measure projected obstruction during the packed VR turn and low pass."""

import argparse
import json
import math
from pathlib import Path
import re

from tools.vr import check_stereo
from tools.vr.check_visibility import footprint, mask, project
from tools.vr.flight_match import baseline


def path():
    for i in range(13):
        angle = math.radians(5 * i)
        yield f"turn-{i:02}", (25 * math.sin(angle), 7, -100 + 25 * (1 - math.cos(angle)))
    for i in range(21):
        yield f"low-{i:02}", (-2 + 0.4 * i, -1.45, -8)


def pixel(xr, eye, point):
    x, y, z = point
    pose = dict(azimuth=math.degrees(math.atan2(x, -z)),
                elevation=math.degrees(math.atan2(y, math.hypot(x, z))))
    return project(xr, eye, pose, math.hypot(x, y, z))


def crossing(rows):
    covered = [i for i, row in enumerate(rows) if row["covered_px"]]
    if not covered or covered[0] == 0 or covered[-1] == len(rows) - 1:
        raise ValueError("Low pass must enter and leave the screen")
    if len(covered) != covered[-1] - covered[0] + 1:
        raise ValueError("Discontinuous crossing")
    return dict(first_overlap=covered[0], last_overlap=covered[-1], first_clear=covered[-1] + 1,
                peak_fraction=max(row["covered_px"] / row["aircraft_px"] for row in rows))


def samples(text, *, legacy=False):
    expected = dict(path())
    rows = [json.loads(line) for line in re.findall(r"^VR_PROBE pass sample=(.+)$", text, re.M)]
    tags = [f"pass-{mode}-{tag}" for mode in ("off", "on") for tag in ("before", *expected, "after")]
    markers = re.findall(r"^VR_PROBE pass (sample=.+|complete .+)$", text, re.M)
    if ([row["tag"] for row in rows] != tags or len(markers) != len(rows) + 1
            or markers[-1] != "complete tick=0"):
        raise ValueError("Incomplete or reordered pass")
    index = {row["tag"]: row for row in rows}
    for tag, point in expected.items():
        for mode in ("off", "on"):
            row = index[f"pass-{mode}-{tag}"]
            if not math.dist(point, row["position"]) < 0.0001:
                raise ValueError(f"Unexpected position at {tag}")
            if any(type(row[k]) is not int or row[k] <= 0 for k in ("draws", "primitives")):
                raise ValueError(f"Invalid rendering counters at {tag}")
    # Older recordings used an always-visible screen and had no visibility bits.
    if legacy and not any("shown" in row for row in rows):
        return index
    if not all("shown" in row for row in rows):
        raise ValueError("Missing screen visibility data")
    hidden = []
    for tag in ("before", *expected, "after"):
        off, on = (index[f"pass-{mode}-{tag}"] for mode in ("off", "on"))
        if off.get("shown") is not False or type(on.get("shown")) is not bool:
            raise ValueError(f"Invalid screen visibility at {tag}")
        if not on["shown"]:
            if not tag.startswith("low-"):
                raise ValueError(f"Missing screen at {tag}")
            if on["draws"] != off["draws"]:
                raise ValueError(f"Hidden screen changed draw count at {tag}")
            hidden.append(int(tag[4:]))
    last = sum(tag.startswith("low-") for tag in expected) - 1
    if (not hidden or hidden[0] == 0 or hidden[-1] == last
            or len(hidden) != hidden[-1] - hidden[0] + 1):
        raise ValueError("Expected one hidden interval between visible low-pass endpoints")
    return index


def check_completion(text, backend, digest):
    events = re.findall(r"^VR_(?:PROBE (?:pass complete|pass flight suspended|completed)|PILOT exit) .+$",
                        text, re.M)
    if events != ["VR_PROBE pass complete tick=0", "VR_PROBE pass flight suspended tick=1200",
                  "VR_PROBE completed 1200 ticks, paused and restarted",
                  "VR_PILOT exit stopping_seen=true running=false"]:
        raise ValueError("Incomplete spotting flight or shutdown")
    summary, = re.findall(r"^VR_PROBE flight (.+)$", text, re.M)
    flight = json.loads(summary)
    if (flight["backend"] != backend or flight["backend_ok"] is not True or flight["accepted_ticks"] != 1200
            or flight["native_ticks"] != (1200 if backend == "native" else 0)
            or flight["numeric_sha256"] != digest or flight["aircraft_out_of_view"] is not True
            or flight["aircraft_reacquired"] is not True):
        raise ValueError("Spotting flight did not match paired flight or recover aircraft")


def blocked_pixels(sample, covered, eye):
    # The old baseline intentionally crosses the screen. A new run must
    # protect the union of both eye masks, including a one-pixel overlap.
    if not sample.get("shown", True):
        return 0
    if covered and ("shown" in sample or sample["tag"].startswith("pass-on-turn")):
        raise ValueError(f"Screen obstructed the aircraft in eye {eye} at {sample['tag']}")
    return covered


def check_hidden(off, on, field, screen, label):
    for box in (field, screen):
        if mask(off.crop(box), on.crop(box)).getbbox():
            raise ValueError(f"Hidden screen changed the view at {label}")


def verify(folder, *, legacy=False):
    from PIL import Image, ImageChops, ImageDraw, ImageFilter

    check_stereo.verify(folder, lean=True)
    log, = folder.glob("check/*/engine.log")
    xr, text = check_stereo.diagnostics(log)
    index = samples(text, legacy=legacy)
    paired, = folder.glob("paired/*/engine.log")
    check_completion(text, *baseline(paired.read_text(encoding="utf-8", errors="replace")))
    raw, = re.findall(r"^VR_PROBE pass corners=(.+)$", text, re.M)
    corners = json.loads(raw)
    if len(corners) != 4 or any(not -2 < p[2] < -1 for p in corners) or xr["world_scale"] != 1:
        raise ValueError("Expected the screen in front of both paths at unit scale")
    first, = (folder / "profile").rglob("vr-*-0.png")
    pid = first.name.split("-")[1]
    result = dict(eyes=[], counters=[], eye_size=xr["eye_size"])
    for tag, _ in path():
        off, on = (index[f"pass-{mode}-{tag}"] for mode in ("off", "on"))
        result["counters"].append(dict(tag=tag, off=off, on=on, extra_draws=on["draws"] - off["draws"],
                                       extra_primitives=on["primitives"] - off["primitives"]))
    for eye in range(2):
        def read(mode, tag):
            name = f"pass-{mode}-{tag}"
            file = first.with_name(f"{name}-{pid}-{eye}.png")
            logged, = re.findall(rf"^VR_PROBE {name}_eye={eye} .+ file=(.+)$", text, re.M)
            with Image.open(file) as image:
                if (Path(logged.replace("\\", "/")).name != file.name or image.format != "PNG"
                        or image.size != tuple(xr["eye_size"])):
                    raise ValueError(f"Mismatched capture at {file}")
                return image.convert("RGB")

        before, after = read("off", "before"), read("off", "after")
        blank = read("on", "before")
        quad = Image.new("L", before.size)
        vertices = [pixel(xr, eye, p) for p in corners]
        ImageDraw.Draw(quad).polygon(vertices, fill=255)
        interior = quad.filter(ImageFilter.MinFilter(5))
        expanded = quad.filter(ImageFilter.MaxFilter(5))
        exterior = ImageChops.invert(expanded)
        if not ImageChops.multiply(mask(blank, before), interior).getbbox():
            raise ValueError("Missing screen at the projected corners")
        if ImageChops.multiply(mask(blank, read("on", "after")), interior).getbbox():
            raise ValueError("Unstable empty screen")
        rows = []
        for tag, point in path():
            off, on = read("off", tag), read("on", tag)
            x, y = pixel(xr, eye, point)
            radius = min(120, x, y, off.width - x, off.height - y) if tag.startswith("low") else 32
            if radius < 32:
                raise ValueError("Aircraft too close to the edge of the eye")
            original = footprint(before, after, off, (x, y), radius)
            rect = x - radius, y - radius, x + radius, y + radius
            aircraft = mask(before.crop(rect), off.crop(rect))
            covered = ImageChops.multiply(aircraft, quad.crop(rect)).histogram()[255]
            sample = index[f"pass-on-{tag}"]
            shown = sample.get("shown", True)
            blocked = blocked_pixels(sample, covered, eye)
            if shown:
                changed = ImageChops.multiply(mask(off.crop(rect), on.crop(rect)), exterior.crop(rect))
                if ImageChops.multiply(changed, aircraft).getbbox():
                    raise ValueError(f"Main aircraft changed outside screen in eye {eye} at {tag}")
                inset = ImageChops.multiply(mask(read("empty", tag), on), interior)
                inset_px = inset.histogram()[255]
                if not inset_px:
                    raise ValueError(f"No inset image at {tag}")
            else:
                if (first.with_name(f"pass-empty-{tag}-{pid}-{eye}.png").exists()
                        or f"VR_PROBE pass-empty-{tag}_eye={eye} " in text):
                    raise ValueError(f"Unexpected empty screen capture while hidden at {tag}")
                check_hidden(off, on, rect, expanded.getbbox(), f"{tag} eye {eye}")
                inset_px = 0
            rows.append(dict(tag=tag, aircraft_px=original["changed_px"], covered_px=covered,
                             blocked_px=blocked, shown=shown,
                             inset_px=inset_px, center_px=[x, y]))
        result["eyes"].append(dict(eye=eye, vertices=vertices, samples=rows, **crossing(rows[13:])))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--legacy", action="store_true", help="Allow old captures without visibility markers")
    args = parser.parse_args()
    print(json.dumps(verify(args.folder, legacy=args.legacy), indent=2))
