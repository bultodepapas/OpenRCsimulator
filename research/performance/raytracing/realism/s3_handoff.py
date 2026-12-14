"""Compare the S3 dawn and dusk transitions on the same renderer."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import median

import numpy as np
from PIL import Image

ANGLES = [1.90, 1.99, 2, 2.01, 2.05, 2.10, 2.25, 2.50, 3, 4, 5, 5.99, 6, 6.01, 8]
REGIONS = {"frame": (0, 0, 1920, 1080), "sky": (0, 0, 1920, 440),
           "grey": (461, 696, 562, 800), "chrome": (910, 696, 1011, 800),
           "rough": (1359, 696, 1460, 800)}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(directory, experiment):
    proof = json.loads((directory / "receipt.json").read_text())
    log = (directory / "engine.log").read_text(errors="replace")
    data = json.loads((directory / "result.json").read_text())
    rows = data["rows"]
    if (proof["engine_exit"] or proof["stop_reason"] != "completed" or "VK_LAYER_KHRONOS_validation" not in log
            or any(message in log for message in ("ERROR:", "VUID-", "SYNC-HAZARD", "Validation Error"))
            or data["device"] != proof["gpu"] or not data["msaa4"] or data["scale"] != 1
            or data["experiment"] != experiment or [r["degrees"] for r in rows] != ANGLES + ANGLES[-2::-1]):
        raise ValueError(f"Invalid render at {directory}")
    for i, row in enumerate(rows):
        if row["sha256"] != digest(directory / f"{i:02d}.png"):
            raise ValueError("Capture digest mismatch")
        for key in ("ambient", "sun", "ratio"):
            if len(row[key]) != 3 or not all(math.isfinite(x) and x >= 0 for x in row[key]):
                raise ValueError(f"Invalid {key}")
    images = [r["sha256"] for r in rows]
    report = dict(start=proof["started_utc"], result=digest(directory / "result.json"), textures=data["textures"],
                  sequence=hashlib.sha256("".join(images).encode()).hexdigest(),
                  reverse_matches=sum(x == y for x, y in zip(images[:14], reversed(images))),
                  median_update_us=median(r["update_us"] for r in rows),
                  max_update_us=max(r["update_us"] for r in rows))
    return {k: proof[k] for k in ("gpu", "driver", "engine_sha256")}, rows, report


def image(directory, index):
    with Image.open(directory / f"{index:02d}.png") as src:
        if src.size != (1920, 1080):
            raise ValueError("Expected 1080p")
        return np.asarray(src.convert("RGB"), dtype=np.int16)


def transition(directory, rows, indices):
    result = []
    before = image(directory, indices[0])
    for i in indices[1:]:
        after = image(directory, i)
        difference = np.abs(after - before).max(axis=2)
        step = dict(degrees=rows[i]["degrees"], column=rows[i]["column"], ratio=rows[i]["ratio"])
        for name, (x, y, right, bottom) in REGIONS.items():
            values = difference[y:bottom, x:right]
            step[name] = [round(float(values.mean()), 5), int(np.percentile(values, 95)),
                          int(values.max()), int((values > 3).sum())]
        result.append(step)
        before = after
    return result


def compare(base, trial, default, restored):
    result = {"regions": REGIONS}
    for name, directory in (("default", default), ("restored", restored), ("base", base), ("trial", trial)):
        column = name in ("base", "trial")
        setup, rows, record = read(directory, "column" if column else "")
        if setup != result.setdefault("setup", setup):
            raise ValueError("Changed engine or GPU")
        result[name] = record
        if not column:
            if record["textures"] or record["sequence"] != result["default"]["sequence"]:
                raise ValueError("Default sky changed")
            continue
        if name == "trial":
            if record["textures"] != 1:
                raise ValueError("Expected a single reused sky texture")
            for row in rows:
                t = max(0.0, min(1.0, (row["degrees"] - 2) / 4))
                active = t > 0
                if (row["column"] != active or row["sky_source"] != active
                        or active and abs(row["contribution"] - t * t * (3 - 2 * t)) > 1e-5):
                    raise ValueError("Unexpected daylight interpolation")
        record["reverse_peaks"] = []
        for i in range(14):
            delta = np.abs(image(directory, i) - image(directory, 28 - i))
            record["reverse_peaks"].append(int(delta.max()))
        record["rising"] = transition(directory, rows, range(1, 6))
        record["setting"] = transition(directory, rows, range(23, 28))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("base", "trial", "default", "restored"):
        parser.add_argument(key, type=Path)
    print(json.dumps(compare(**vars(parser.parse_args())), indent=2, allow_nan=False))
