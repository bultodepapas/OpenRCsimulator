"""D.1. Compare the bank over Club's trees and the sky at two existing zoom settings."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

from club_compare import PILOT_BANK_TICKS, POSE, SETUP, arguments, validate, verify_files

CROP = (880, 492, 1040, 588)
LAYERS = ("scene", "field", "sky", "clear")


def measure(scene, field, sky, clear):
    """Screen-space differences on the same silhouette. No visibility score or performance claim."""
    def diff(a, b):
        return np.abs(a.astype(np.int16) - b.astype(np.int16)).max(axis=2)

    # First check most of the tile matches the empty field. Then use the
    # union so a white tip against pale sky can still count over the trees.
    sky_delta = diff(sky, clear)
    field_delta = diff(scene, field)
    if np.percentile(field_delta, 95) > 3:
        raise ValueError("Missing or different field background")
    mask = (sky_delta > 12) | (field_delta > 12)
    rows, cols = np.where(mask)
    if len(rows) < 10 or np.ptp(cols) < 10 or mask[:2].any() or mask[-2:].any() or mask[:, :2].any() or mask[:, -2:].any():
        raise ValueError("Missing or clipped aircraft in the bank")
    if np.median(diff(field, clear)[mask]) < 16 or (diff(scene, sky)[mask] <= 3).sum() < 5:
        raise ValueError("Missing field or inconsistent aircraft lighting")
    red, green, blue = np.moveaxis(sky.astype(np.int16), 2, 0)
    # In this eastbound bank the upper, bright tip is on the right.
    tip = np.arange(mask.shape[1]) >= cols.min() + 0.8 * np.ptp(cols)
    result = {"width": int(np.ptp(cols)) + 1}
    for name, select in (("aircraft", mask), ("red", mask & (red - np.maximum(green, blue) >= 32)),
                         ("tip", mask & tip)):
        result[name] = {"pixels": int(select.sum())}
        for key, delta in (("trees", field_delta), ("sky", sky_delta)):
            visible = delta[select]
            result[name][key] = int((visible > 32).sum())
    return result


def read_arm(folder, report, paint, law):
    bank = report["pilot_bank"]
    livery = "" if paint == "factory" else paint
    declared = [arg for arg in arguments(report) if arg.startswith("--livery=")]
    if (bank["law"] != law or bank["paint"] != livery or declared != (["--livery=" + livery] if livery else [])
            or set(bank["frames"]) != set(map(str, PILOT_BANK_TICKS))):
        raise ValueError(f"{folder}: wrong zoom, paint or bank window")
    verify_files(folder, report)
    frames = []
    for tick in PILOT_BANK_TICKS:
        layers = []
        for label in LAYERS:
            path = folder / f"{tick}-{label}.png"
            if hashlib.sha256(path.read_bytes()).hexdigest() != bank["frames"][str(tick)][label]:
                raise ValueError(f"{path}: changed diagnostic tile")
            with Image.open(path) as im:
                if im.format != "PNG" or im.size != (160, 96) or im.mode not in ("RGB", "RGBA"):
                    raise ValueError(f"{path}: unexpected region")
                layers.append(np.array(im.convert("RGB")))
        if tick in (1888, 1920, 1952):
            with Image.open(folder / f"{tick}.png") as full:
                if not np.array_equal(layers[0], np.asarray(full.convert("RGB").crop(CROP))):
                    raise ValueError(f"{folder}: restored view differs from the pilot image")
        frames.append(measure(*layers))
    return frames


def compare(root):
    result = {}
    baseline = {}
    for paint in ("factory", "silver_ace"):
        for law in ("constant", "large"):
            group = root / f"{paint}-{law}"
            folders = [group / k for k in ("flat_off", "flat_high")]
            reports = [json.loads((k / "result.json").read_bytes()) for k in folders]
            validate(reports, pilot_bank=True)
            control = reports[0]
            reference = baseline.setdefault("constant", control)
            same_law = baseline.setdefault(law, control)
            if (any(control[k] != reference[k] for k in (*SETUP, "engine_sha256"))
                    or control["backend"]["identity"] != reference["backend"]["identity"]):
                raise ValueError("Changed lighting, device, backend or editor")
            for draw, original, same in zip(control["draws"], reference["draws"], same_law["draws"], strict=True):
                if (any(draw[k] != original[k] for k in POSE if k != "fov") or draw["fov"] != same["fov"]
                        or (law == "large" and draw["tick"] in PILOT_BANK_TICKS and draw["fov"] >= original["fov"])):
                    raise ValueError(f"Changed pose or unexpected FOV at {draw['tick']}")
            for folder, report in zip(folders, reports, strict=True):
                result[f"{group.name}/{folder.name}"] = read_arm(folder, report, paint, law)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    print(json.dumps(compare(parser.parse_args().root), indent=2))
