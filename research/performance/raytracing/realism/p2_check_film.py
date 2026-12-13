"""Read the eight P2 films with Blender's linear EXR loader."""
import hashlib
import json
import sys
from pathlib import Path

import bpy
import numpy as np


def pixels(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f"Changed capture {path}")
    image = bpy.data.images.load(str(path.resolve()), check_existing=False)
    try:
        if tuple(image.size) != (1920, 1080):
            raise ValueError(f"Wrong dimensions in {path}")
        rgba = np.empty(1920 * 1080 * 4, np.float32)
        image.pixels.foreach_get(rgba)
        if not np.isfinite(rgba).all() or not (rgba[3::4] == 1).all():
            raise ValueError(f"Invalid radiance in {path}")
        return rgba.reshape(-1, 4)[:, :3]
    finally:
        bpy.data.images.remove(image)


def check(path):
    report = json.loads(path.read_text(encoding="utf-8"))
    if report["step"] != "VQ-RTL-P2" or report["error"] or report["samples"] != 32:
        raise ValueError("Expected a complete P2 run")
    captures = report["batches"]
    if set(captures) != {f"{i}{j}" for i in ("0", "120", "260", "return") for j in "ab"}:
        raise ValueError("Expected the AE-01-R1 tape")
    results = {}
    for label in ("0", "120", "260", "return"):
        batch = []
        for index, suffix in enumerate("ab"):
            name = label + suffix
            record = captures[name]
            tick = 120 if label == "return" else int(label)
            if record["tick"] != tick or record["first_pattern"] != index * report["samples"]:
                raise ValueError(f"Unexpected sample sequence in {name}")
            if label == "return" and record["sha256"] != captures["120" + suffix]["sha256"]:
                raise ValueError(f"Seek did not reproduce {name}")
            rgb = pixels(path.parent / (name + ".exr"), record["sha256"])
            batch.append(rgb)
            results[name] = dict(minimum=float(rgb.min()), maximum=float(rgb.max()),
                                 mean=rgb.mean(axis=0, dtype=np.float64).tolist())
        delta = np.abs(batch[1] - batch[0])
        if not delta.any():
            raise ValueError(f"Unchanged ray sequence in {label}")
        results[label + "b"].update(peak_delta=float(delta.max()), changed=int(delta.any(axis=1).sum()),
                                    rmse=float(np.sqrt(np.mean(delta ** 2, dtype=np.float64))))
    return results


if __name__ == "__main__":
    source, output = sys.argv[sys.argv.index("--") + 1:]
    with Path(output).open("x", encoding="utf-8") as stream:
        json.dump(check(Path(source)), stream, indent=2, allow_nan=False)
        stream.write("\n")
