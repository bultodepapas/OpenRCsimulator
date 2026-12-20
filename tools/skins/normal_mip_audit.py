"""Estimate detail lost when filtering stock RGB tangent normals over square footprints."""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image


def mean_length_loss(image, width):
    """Return mean and maximum 1 - length(mean(unit normals)) for aligned blocks."""
    if width <= 0 or image.width % width or image.height % width:
        raise ValueError(f"{width} must divide both dimensions of the map")
    total = worst = 0.0
    # Bound float scratch even for 8K inputs. Never normalize intermediate mip averages.
    strip = max(1, 64 // width) * width
    for y in range(0, image.height, strip):
        tile = image.crop((0, y, image.width, min(y + strip, image.height)))
        vectors = np.asarray(tile, dtype=np.float32) * (2.0 / 255.0) - 1.0
        vectors /= np.linalg.norm(vectors, axis=-1, keepdims=True)
        average = vectors.reshape(-1, width, image.width // width, width, 3).mean(axis=(1, 3))
        loss = np.maximum(0, 1 - np.linalg.norm(average, axis=-1))
        total += loss.sum(dtype=np.float64)
        worst = max(worst, float(loss.max()))
    return total / ((image.width // width) * (image.height // width)), worst


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("maps", type=Path, nargs="+")
    args = parser.parse_args()
    for path in args.maps:
        with Image.open(path) as image:
            if image.mode != "RGB":
                parser.error(f"{path}: expected a three-channel RGB normal map")
            for width in (2, 4, 8):
                try:
                    mean, worst = mean_length_loss(image, width)
                except ValueError as error:
                    parser.error(f"{path}: {error}")
                print(f"{path.name} {width}x{width} normal length loss: mean {mean:.6f} max {worst:.6f}")


if __name__ == "__main__":
    main()
