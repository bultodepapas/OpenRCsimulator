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


def panel_edges(path, size):
    with Image.open(path) as image:
        if image.size != size or image.format != "PNG":
            raise ValueError(f"Unexpected eye target in {path.name}")
        width, height = size
        # Take the median over the central rows so text does not dominate.
        band = image.crop((0, int(height * .42), width, int(height * .58))).convert("RGB")
        gradient = np.abs(np.diff(np.asarray(band, dtype=np.int16), axis=1)).sum(axis=2)
        strength = np.median(gradient, axis=0)
        mid = width // 2
        return np.array([strength[:mid].argmax(), mid + strength[mid:].argmax()])


def verify(folder: Path, *, lean: bool = False) -> dict:
    log, = [*folder.glob("check/*/engine.log"), *folder.glob("checks/flight-*/engine.log")]
    text = log.read_text(encoding="utf-8", errors="replace")
    snapshot, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    xr = json.loads(snapshot)
    width, height = map(int, xr["eye_size"])
    left, right = xr["offsets"]["args"]
    offsets = np.array([left["args"][9], right["args"][9]])
    if not offsets[0] < 0 < offsets[1]:
        raise ValueError("Expected separate left and right eyes")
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
            # Godot serializes projection columns. The optical center can differ
            # substantially between eyes even with a symmetric physical IPD.
            p = xr["projections"]["args"][eye]["args"]
            center = (1 - p[8]) * width / 2
            focal = p[0] * width / 2
            expected = center + focal * (EDGES_M - offsets[eye] - shift) / DEPTH_M
            found = panel_edges(path, (width, height))
            # The gradient index is the pixel just before a rasterized edge.
            if not np.all(np.abs(found - expected) < 2):
                raise ValueError(f"{path.name} panel edges {found}, expected {expected.round(1)} px")
            measured.append(found.tolist())
        results[tag] = measured
    if lean:
        results["leftward_shift_px"] = (np.array(results["vr"]) - results["lean"]).tolist()
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="One vr-check-* or vr-simulator output directory")
    parser.add_argument("--lean", action="store_true", help="Require the second pair during the 20 cm lean")
    args = parser.parse_args()
    try:
        print(json.dumps(verify(args.folder, lean=args.lean)))
    except (ValueError, OSError, KeyError, TypeError, IndexError) as error:
        parser.error(str(error))
