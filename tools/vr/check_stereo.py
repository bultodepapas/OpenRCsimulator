"""Measure the X-PERC-9 pilot panel in a saved Linux or Windows stereo probe."""

import argparse
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import re
from statistics import median


# Geometry of the fixed, forward-facing start panel in app/ui/vr_pause.gd.
EDGES_M = (-0.69, 0.69)
DEPTH_M = 1.65


def panel_edges(image, xr, eye, label, shift=0.0):
    from PIL import ImageChops

    width, height = map(int, xr["eye_size"])
    if image.size != (width, height):
        raise ValueError(f"Unexpected eye target in {label}")
    # Godot serializes projection columns. Each eye has its own optical center.
    p = xr["projections"]["args"][eye]["args"]
    offset = xr["offsets"]["args"][eye]["args"][9]
    center = (1 - p[8]) * width / 2
    focal = p[0] * width / 2
    expected = [center + focal * (edge - offset - shift) / DEPTH_M for edge in EDGES_M]
    # Take the median over the central rows so text does not dominate.
    band = image.crop((0, int(height * .42), width, int(height * .58))).convert("RGB")
    gradient = ImageChops.difference(band.crop((0, 0, width - 1, band.height)),
                                     band.crop((1, 0, width, band.height)))
    pixels = gradient.load()
    strength = [median(sum(pixels[x, y]) for y in range(band.height)) for x in range(width - 1)]
    # Wide asymmetric projections can put both edges on one side of the
    # texture midpoint. Split at the projected panel centre in this eye.
    mid = round(sum(expected) / 2)
    if not 0 < expected[0] < mid < expected[1] < width:
        raise ValueError(f"Clipped or reversed panel in {label}")
    found = [max(side, key=strength.__getitem__) for side in (range(mid), range(mid, width - 1))]
    # The gradient index is the pixel just before a rasterized edge.
    if not all(abs(x - target) < 2 and strength[x] > 0 for x, target in zip(found, expected)):
        raise ValueError(f"{label} panel edges {found}, expected {[round(x, 1) for x in expected]} px")
    return found


def diagnostics(log: Path) -> tuple[dict, str]:
    text = log.read_text(encoding="utf-8", errors="replace")
    snapshot, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    xr = json.loads(snapshot)
    left, right = xr["offsets"]["args"]
    if not left["args"][9] < 0 < right["args"][9]:
        raise ValueError("Expected separate left and right eyes")
    return xr, text


def verify(folder: Path, *, lean: bool = False) -> dict:
    from PIL import Image

    log, = [*folder.glob("check/*/engine.log"), *folder.glob("checks/flight-*/engine.log")]
    xr, text = diagnostics(log)
    results = {}
    pid = None
    for tag, marker, shift in [("vr", "eye", 0.0), ("lean", "lean_eye", 0.20)]:
        if shift and not lean:
            continue
        paths = sorted((folder / "profile").rglob(f"{tag}-*-*.png"))
        if len(paths) != 2:
            raise ValueError(f"Expected one {tag} pair")
        measured = []
        for eye, path in enumerate(paths):
            match = re.fullmatch(rf"{tag}-(\d+)-{eye}\.png", path.name)
            records = re.findall(rf"^VR_PROBE {marker}={eye} .* file=(.+)$", text, re.M)
            if not match or len(records) != 1 or Path(records[0].replace("\\", "/")).name != path.name:
                raise ValueError(f"Capture does not match the probe log for {path.name}")
            if pid is not None and pid != match[1]:
                raise ValueError("Eye captures came from different processes")
            pid = match[1]
            with Image.open(path) as image:
                if image.format != "PNG":
                    raise ValueError(f"Unexpected image format in {path.name}")
                measured.append(panel_edges(image, xr, eye, path.name, shift))
        results[tag] = measured
    if lean:
        results["leftward_shift_px"] = [[a - b for a, b in zip(start, end)]
                                        for start, end in zip(results["vr"], results["lean"])]
    return results


def verify_cold(folder: Path, *, captures=None) -> dict:
    """Check the projection submitted by the Windows export before and after looking away."""
    from PIL import Image

    log, = folder.glob("checks/cold-*/engine.log")
    xr, _ = diagnostics(log)
    width, height = map(int, xr["eye_size"])
    # Earlier cold trials stored the runtime directly in the attempt profile.
    # Require one location so mixed evidence cannot mask a bad capture.
    sim, = [path for path in (folder / "OpenRC Simulator VR/simulator", folder / "simulator") if path.is_dir()]
    session, frame = None, 0
    initial = []
    turned = []
    measured = {}
    # Older trials saved only the initial and turned views. New trials
    # preserve the first frame before Recenter can mask a misplaced panel.
    names = ["arrival", "pilot", "turn"]
    if captures is not None:
        if len(captures) == 4:
            names.append("spotter")
        if [c["capture"] for c in captures] != names:
            raise ValueError("Expected arrival, pilot, turn and optional spotter captures in order")
    elif not (sim / "screenshot.arrival.bmp").exists() and not (sim / "screenshot_status.arrival.json").exists():
        names = names[1:]
    for index, name in enumerate(names):
        sidecar = sim / f"screenshot_status.{name}.json"
        bitmap = sim / f"screenshot.{name}.bmp"
        if not sidecar.is_file() or not bitmap.is_file():
            raise ValueError(f"Missing simulator capture for {name}")
        status = json.loads(sidecar.read_text(encoding="utf-8"))
        geo = status["geometry"]
        if (status["capture_id"] != name or status["layer"] != "projection_native" or status["eye"] != "both"
                or geo["layout"] != "side_by_side" or not geo["session_id"]
                or (session is not None and geo["session_id"] != session)
                or not frame < status["requestFrame"] <= status["capturedFrame"] == geo["frame_id"]):
            raise ValueError(f"Unrelated simulator capture for {name}")
        session, frame = geo["session_id"], geo["frame_id"]
        data = bitmap.read_bytes()
        if captures is not None:
            record = captures[index]
            if frame != record["frame"] or sha256(data).hexdigest() != record["sha256"]:
                raise ValueError(f"Changed simulator capture for {name}")
        with Image.open(BytesIO(data)) as pair:
            if (pair.format != "BMP" or pair.mode != "RGB" or pair.size != (2 * width, height)
                    or pair.size != (status["width"], status["height"]) or len(geo["projection_eyes"]) != 2):
                raise ValueError(f"Unexpected stereo target for {name}")
            eyes = []
            for eye, side in enumerate(("left", "right")):
                view = geo["projection_eyes"][eye]
                if view["eye"] != side or view["viewport"] != [eye * width, 0, width, height]:
                    raise ValueError(f"Unexpected {side} viewport for {name}")
                image = pair.crop((eye * width, 0, (eye + 1) * width, height))
                if all(lo == hi for lo, hi in image.getextrema()):
                    raise ValueError(f"Blank {side} eye for {name}")
                pixels = image.tobytes()
                if pixels in eyes:
                    raise ValueError(f"Duplicated eyes for {name}")
                eyes.append(pixels)
                if name in ("arrival", "pilot"):
                    measured.setdefault(name, []).append(panel_edges(image, xr, eye, f"{name} {side}"))
                    if name == "pilot":
                        initial.append(pixels)
                elif pixels == initial[eye]:
                    raise ValueError(f"Unchanged {side} eye after {name}")
                elif name == "turn":
                    turned.append(pixels)
                elif pixels == turned[eye]:
                    raise ValueError(f"Stale {side} eye from turn")
    return {**measured, "both_eyes_changed": True}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="One vr-check-* or vr-simulator output directory")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--lean", action="store_true", help="Require the second pair during the 20 cm lean")
    mode.add_argument("--cold", action="store_true", help="Check the Windows export's cold/ folder")
    args = parser.parse_args()
    try:
        print(json.dumps(verify_cold(args.folder) if args.cold else verify(args.folder, lean=args.lean)))
    except (ValueError, OSError, KeyError, TypeError, IndexError) as error:
        parser.error(str(error))
