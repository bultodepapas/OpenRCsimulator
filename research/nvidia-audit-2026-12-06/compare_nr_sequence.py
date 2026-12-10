#!/usr/bin/env python3
"""Inspect one aligned SDR sequence. Read PNGs only. No GPU, runtime or game hooks."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re

import numpy as np
from PIL import Image


def sequence(folder):
    """Require one consecutive numbered clip, independent of zero padding."""
    if not folder.is_dir():
        raise ValueError(f"missing directory: {folder}")
    frames = []
    for path in folder.iterdir():
        if path.suffix.lower() != ".png":
            continue
        match = re.fullmatch(r"(.*?)([0-9]+)", path.stem)
        if not match:
            raise ValueError(f"expected a trailing frame number: {path}")
        frames.append((int(match[2]), match[1], path.name))
    frames.sort()
    if len(frames) < 2 or any(n != frames[0][0] + i or prefix != frames[0][1]
                               for i, (n, prefix, _) in enumerate(frames)):
        raise ValueError(f"expected one consecutive sequence of at least two PNGs: {folder}")
    return [name for _, _, name in frames]


def read_png(path, mask=False):
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[24:25] != b"\x08":
        raise ValueError(f"expected an 8-bit PNG: {path}")
    with Image.open(io.BytesIO(data)) as image:
        if image.is_animated or "transparency" in image.info:
            raise ValueError(f"animated or keyed PNG: {path}")
        if mask:
            if image.mode != "L":
                raise ValueError(f"expected a grayscale mask: {path}")
            values = np.asarray(image)
            if not np.all((values == 0) | (values == 255)) or not np.any(values):
                raise ValueError(f"expected a nonempty 0/255 mask: {path}")
            pixels = values == 255
        else:
            if image.mode not in ("RGB", "RGBA") or (
                    image.mode == "RGBA" and image.getextrema()[3] != (255, 255)):
                raise ValueError(f"expected opaque RGB or RGBA: {path}")
            pixels = np.asarray(image.convert("RGB"), dtype=np.int16)
        color_tags = tuple(image.info.get(key) for key in (
            "gamma", "srgb", "chromaticity", "icc_profile"))
    return pixels, hashlib.sha256(data).hexdigest(), color_tags


def changes(delta):
    magnitude = np.abs(delta)
    return {"pixels": int(magnitude.size // 3),
            "changed_pixels": int(np.count_nonzero(np.any(magnitude != 0, axis=-1))),
            "mean_abs_rgb": float(magnitude.mean()), "max_channel": int(magnitude.max())}


def compare(off, on, repeat=None, masks=None):
    roots = {"off": off, "on": on}
    if repeat is not None:
        roots["repeat"] = repeat
    if masks is not None:
        roots["mask"] = masks
    if len({path.resolve() for path in roots.values()}) != len(roots):
        raise ValueError("use separate capture directories")
    names = sequence(off)
    for root in roots.values():
        if sequence(root) != names:
            raise ValueError(f"frame names differ: {root}")
    rows, size, color_tags = [], None, None
    last_source = last_result = last_edit = None
    for name in names:
        inputs, hashes, paths = {}, {}, []
        for key, root in roots.items():
            path = root / name
            if any(path.samefile(other) for other in paths):
                raise ValueError(f"reused input file: {path}")
            paths.append(path)
            pixels, hashes[key], tags = read_png(path, mask=key == "mask")
            if key != "mask":
                if color_tags is None:
                    color_tags = tags
                if tags != color_tags:
                    raise ValueError(f"PNG color metadata differs: {path}")
            size = size or pixels.shape[:2]
            if pixels.shape[:2] != size:
                raise ValueError(f"dimensions differ: {root / name}")
            inputs[key] = pixels
        source, result = inputs["off"], inputs["on"]
        edit = result - source
        row = {"frame": name, "sha256": hashes, "edit": changes(edit)}
        if masks is not None:
            row["protected"] = changes(edit[inputs["mask"]])
        if repeat is not None:
            row["repeat_difference"] = changes(inputs["repeat"] - result)
        if last_source is not None:
            row["edit_change_mean_abs_rgb"] = float(np.abs(edit - last_edit).mean())
            row["repeated_output_on_changed_input"] = bool(
                np.array_equal(last_result, result) and not np.array_equal(last_source, source))
        rows.append(row)
        last_source, last_result, last_edit = source, result, edit
    peak = max(rows[1:], key=lambda r: r["edit_change_mean_abs_rgb"])
    return {"schema": "openrc-nr-sequence-v1", "width": size[1], "height": size[0],
            "units": "8-bit RGB code values, no color conversion or motion compensation",
            "unchanged_frames": [r["frame"] for r in rows if not r["edit"]["changed_pixels"]],
            "repeat_candidates": [r["frame"] for r in rows if r.get("repeated_output_on_changed_input")],
            "largest_edit_change": peak["frame"] if peak["edit_change_mean_abs_rgb"] else None,
            "frames": rows}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("off", type=Path, help="one baseline PNG sequence")
    parser.add_argument("on", type=Path, help="processed sequence with identical filenames")
    parser.add_argument("--repeat", type=Path, help="second processed run from the same inputs")
    parser.add_argument("--masks", type=Path, help="per-frame grayscale PNGs, 255 marks protected pixels")
    args = parser.parse_args()
    try:
        report = compare(args.off, args.on, args.repeat, args.masks)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    print(json.dumps(report, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
