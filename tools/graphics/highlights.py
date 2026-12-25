#!/usr/bin/env python3
"""LGT-44: reads the pictures of app/tests/benchmark_highlights.gd and prints how much each way of drawing sparkles.

The truth is the same view through a lens eight times longer, averaged back to the normal size in linear light.
  flicker  how much brightness jumps for one frame, beyond what the truth does (display levels, 0 to 255)
  sparks   pixels per frame that jump by more than 24 levels for one frame while the truth stays calm
  error    root mean square difference from the truth (levels)
  gloss    light in the brightest pixels of the aircraft, as a share of the truth: below 1 the highlight went dull
  follows  correlation with the truth of that light through the roll: the highlight still moves across the wing

    python tools/graphics/highlights.py <directory> [<directory> ...] [--keep]
The raw pictures are deleted after reading unless --keep is given. Needs numpy.
First results: docs/research/dynamic-lighting/phase-d-2026-12-25.md#calmer-highlights
"""
import json
import pathlib
import sys

import numpy as np

SPARK = 24.0
WEIGHTS = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


def decode(values):
    return np.where(values <= 0.04045, values / 12.92, ((values + 0.055) / 1.055) ** 2.4)


def encode(values):
    values = np.clip(values, 0.0, 1.0)
    return np.where(values <= 0.0031308, values * 12.92, 1.055 * values ** (1 / 2.4) - 0.055)


def frames(path, width, height, image_format, linear):
    """Yields each picture in linear light. Formats of Godot's Image: 4 RGB8, 5 RGBA8, 14 RGBH, 15 RGBAH."""
    kind, channels = {4: (np.uint8, 3), 5: (np.uint8, 4), 14: (np.float16, 3), 15: (np.float16, 4)}[image_format]
    data = np.memmap(path, dtype=kind, mode="r").reshape(-1, height, width, channels)
    for picture in data:
        picture = picture[:, :, :3].astype(np.float32)
        if kind is np.uint8:
            picture /= 255.0
        yield np.clip(picture, 0.0, 1.0) if linear else decode(picture)


def levels(picture):
    return encode(picture) @ WEIGHTS * 255.0


def jumps(series):
    """A pixel that is brighter or darker than both neighbours in time. A steady change does not count."""
    before, now, after = series[:-2], series[1:-1], series[2:]
    up = np.minimum(now - before, now - after)
    down = np.minimum(before - now, after - now)
    return np.maximum(np.maximum(up, down), 0.0)


def study(folder, keep):
    report = json.loads((folder / "report.json").read_text())
    width, height = report["crop"]
    lens = report["lens"]
    out = {"renderer": report["renderer"], "aircraft": report["aircraft"], "livery": report["livery"], "time": report["time"], "ranges": {}}
    for distance, row in report["ranges"].items():
        truth = []
        for picture in frames(folder / f"{distance}-truth.raw", width * lens, height * lens, row["format"], report["linear"]):
            truth.append(levels(picture.reshape(height, lens, width, lens, 3).mean(axis=(1, 3))))
        truth = np.stack(truth)
        calm = jumps(truth)
        background = np.median(truth, axis=(1, 2), keepdims=True)
        bright = truth.max(axis=(1, 2)) - background[:, 0, 0]
        threshold = background + 0.5 * bright[:, None, None]
        gloss = np.where(truth > threshold, truth - background, 0.0).sum(axis=(1, 2))
        result = {"span_px": round(row["span_px"], 1), "truth_flicker": round(float(calm.sum(axis=(1, 2)).mean()), 1), "arms": {}}
        for arm in report["arms"]:
            series = np.stack([levels(p) for p in frames(folder / f"{distance}-{arm}.raw", width, height, row["format"], report["linear"])])
            jump = jumps(series)
            shine = np.where(series > threshold, series - background, 0.0).sum(axis=(1, 2))
            follows = float(np.corrcoef(shine, gloss)[0, 1]) if gloss.std() > 0 and shine.std() > 0 else 0.0
            area = np.abs(truth - background) > 6.0
            result["arms"][arm] = {
                "flicker": round(float(jump.sum(axis=(1, 2)).mean()), 1),
                "sparks": round(float((jump - calm > SPARK).sum(axis=(1, 2)).mean()), 3),
                "error": round(float(np.sqrt(((series - truth)[area] ** 2).mean())), 2),
                "gloss": round(float(shine.sum() / max(gloss.sum(), 1e-6)), 3),
                "follows": round(follows, 3),
            }
        out["ranges"][distance] = result
    (folder / "highlights.json").write_text(json.dumps(out, indent=1))
    if not keep:
        for path in folder.glob("*.raw"):
            path.unlink()
    return out


def main():
    keep = "--keep" in sys.argv
    for name in [a for a in sys.argv[1:] if not a.startswith("--")]:
        out = study(pathlib.Path(name), keep)
        print(out["renderer"], out["aircraft"], out["livery"] or "stock", out["time"])
        for distance, row in out["ranges"].items():
            print(f"  {distance} m, {row['span_px']} px wide, truth flickers {row['truth_flicker']}")
            for arm, values in row["arms"].items():
                print("    %-8s" % arm, "  ".join(f"{k} {v}" for k, v in values.items()))


if __name__ == "__main__":
    main()
