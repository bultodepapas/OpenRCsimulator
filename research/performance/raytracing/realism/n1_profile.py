"""Measure the N1 fixture shadow against an independent circular segment integral."""

import argparse
import json
import math
from pathlib import Path

from PIL import Image


def visible(x):
    """At half height the ideal blocker cuts the source disc at -x.

    Use the unbiased receiver, a zero-thickness edge and a horizontal emitter.
    The shader offsets the origin and tilts the emitter toward the receiver.
    """
    u = max(-1.0, min(1.0, -x / 0.4))
    return 0.5 + (math.asin(u) + u * math.sqrt(1.0 - u * u)) / math.pi


def linear(value):
    s = value / 255.0
    return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4


def crossing(profile, level):
    for i, (a, b) in enumerate(zip(profile, profile[1:])):
        if a >= level > b:
            return i + (a - level) / (a - b)
    raise ValueError("Missing shadow edge")


def width(profile):
    return crossing(profile, 0.1) - crossing(profile, 0.9)


def measure(control, shadow, channel):
    center = [660, 1260][channel]
    reference = []
    observed = []
    variance = []
    for dx in range(-80, 80):
        x = center + dx
        reference.append(visible((dx + 0.5) / 150.0))
        column = []
        for y in range(440, 640):
            base = linear(control[x, y][channel])
            if not 0.02 < base < 0.99:
                raise ValueError("Missing or clipped control")
            column.append(linear(shadow[x, y][channel]) / base)
        mean = sum(column) / len(column)
        observed.append(mean)
        variance.append(sum((v - mean) ** 2 for v in column) / len(column))
    error = [a - b for a, b in zip(observed, reference)]
    return {
        "width_10_90_px": width(observed),
        "reference_width_px": width(reference),
        "offset_50_px": crossing(observed, 0.5) - crossing(reference, 0.5),
        "signed_bias": sum(error) / len(error),
        "profile_rmse": math.sqrt(sum(e * e for e in error) / len(error)),
        "row_noise_rms": math.sqrt(sum(variance) / len(variance)),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    root = parser.parse_args().directory

    def read(label):
        with Image.open(root / (label + ".png")) as im:
            if im.size != (1920, 1080):
                raise ValueError("Expected the 1080p N1 fixture")
            return im.convert("RGB")

    control = read("clear")
    results = {}
    for label in ("split", "both"):
        shadow = read(label)
        results[label] = [measure(control.load(), shadow.load(), i) for i in range(2)]
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
