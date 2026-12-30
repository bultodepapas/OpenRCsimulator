"""Measure the X-PERC-9 pilot panel in a saved Linux or Windows stereo probe."""

import argparse
import json
from pathlib import Path
import re

import numpy as np
from PIL import Image


# Geometry of the fixed, forward-facing start panel in app/ui/vr_pause.gd.
EDGES_M = np.array([-0.69, 0.69])
DEPTH_M = 1.65


def panel_edges(image, xr, eye, label, shift=0.0):
    width, height = map(int, xr["eye_size"])
    if image.size != (width, height):
        raise ValueError(f"Unexpected eye target in {label}")
    # Godot serializes projection columns. Each eye has its own optical center.
    p = xr["projections"]["args"][eye]["args"]
    offset = xr["offsets"]["args"][eye]["args"][9]
    center = (1 - p[8]) * width / 2
    focal = p[0] * width / 2
    expected = center + focal * (EDGES_M - offset - shift) / DEPTH_M
    # Take the median over the central rows so text does not dominate.
    band = image.crop((0, int(height * .42), width, int(height * .58))).convert("RGB")
    gradient = np.abs(np.diff(np.asarray(band, dtype=np.int16), axis=1)).sum(axis=2)
    strength = np.median(gradient, axis=0)
    mid = width // 2
    found = np.array([strength[:mid].argmax(), mid + strength[mid:].argmax()])
    # The gradient index is the pixel just before a rasterized edge.
    if not np.all(np.abs(found - expected) < 2):
        raise ValueError(f"{label} panel edges {found}, expected {expected.round(1)} px")
    return found.tolist()


def diagnostics(log: Path) -> tuple[dict, str]:
    text = log.read_text(encoding="utf-8", errors="replace")
    snapshot, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    xr = json.loads(snapshot)
    left, right = xr["offsets"]["args"]
    if not left["args"][9] < 0 < right["args"][9]:
        raise ValueError("Expected separate left and right eyes")
    return xr, text


def verify(folder: Path, *, lean: bool = False) -> dict:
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
        results["leftward_shift_px"] = (np.array(results["vr"]) - results["lean"]).tolist()
    return results


def verify_cold(folder: Path) -> dict:
    """Check the projection submitted by the Windows export before and after looking away."""
    log, = folder.glob("checks/cold-*/engine.log")
    xr, _ = diagnostics(log)
    width, height = map(int, xr["eye_size"])
    sim = folder / "simulator"
    session, frame = None, 0
    initial = []
    measured = {}
    # Older trials saved only the initial and turned views. New trials
    # preserve the first frame before Recenter can mask a misplaced panel.
    names = ["pilot", "turn"]
    if (sim / "screenshot.arrival.bmp").exists() or (sim / "screenshot_status.arrival.json").exists():
        names.insert(0, "arrival")
    for name in names:
        status = json.loads((sim / f"screenshot_status.{name}.json").read_text(encoding="utf-8"))
        geo = status["geometry"]
        if (status["capture_id"] != name or status["layer"] != "projection_native" or status["eye"] != "both"
                or geo["layout"] != "side_by_side" or not geo["session_id"]
                or (session is not None and geo["session_id"] != session)
                or not frame < status["requestFrame"] <= status["capturedFrame"] == geo["frame_id"]):
            raise ValueError(f"Unrelated simulator capture for {name}")
        session, frame = geo["session_id"], geo["frame_id"]
        with Image.open(sim / f"screenshot.{name}.bmp") as pair:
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
                if name != "turn":
                    measured.setdefault(name, []).append(panel_edges(image, xr, eye, f"{name} {side}"))
                    if name == "pilot":
                        initial.append(pixels)
                elif pixels == initial[eye]:
                    raise ValueError(f"Unchanged {side} eye after turn")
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
