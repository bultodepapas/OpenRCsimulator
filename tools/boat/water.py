"""Bake the Sprint wake and ripple lookup. Python 3 and NumPy, no input assets."""
from pathlib import Path
import struct
import zlib

import numpy as np


SIZE = 256
OUTPUT = Path(__file__).resolve().parents[2] / "app/assets/vehicles/boat/water_detail.png"


def bake():
    rng = np.random.default_rng(460)
    k = np.fft.fftfreq(SIZE) * SIZE
    x, y = np.meshgrid(k, k)
    radius = np.hypot(x, y)
    # Integral Fourier modes tile exactly. Concentrate energy near 20 cycles
    # per tile with a broad directional lobe and a tail of smaller ripples.
    spectrum = np.fft.fft2(rng.normal(size=x.shape))
    spectrum *= np.exp(-((radius - 20) / 12)**2) / (1 + (y / 9)**2)
    slope = np.stack([np.fft.ifft2(spectrum * (1j * axis)).real for axis in (x, y)], axis=-1)
    slope = 0.5 + 0.15 * slope / slope.std()

    # Independently filtered turbulent coverage plus scattered air pockets.
    noise = np.fft.fft2(rng.normal(size=x.shape))
    foam = np.fft.ifft2(noise / (1 + (radius / 5)**2)**0.75).real
    foam = 0.55 + 0.21 * foam / foam.std()
    dx, dy = np.meshgrid(np.arange(-6, 7), np.arange(-6, 7))
    for _ in range(1700):
        cx, cy = rng.integers(SIZE, size=2)
        r = 0.7 + 3.5 * rng.random()**3
        distance = np.hypot(dx - rng.random(), dy - rng.random()) - r
        index = ((dy + cy) % SIZE, (dx + cx) % SIZE)
        foam[index] += 0.31 * np.exp(-2 * distance**2) - 0.43 * np.clip(-distance, 0, 1)
    return np.rint(np.clip(np.dstack([slope, foam]), 0, 1) * 255).astype(np.uint8)


def chunk(name, data):
    return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))


if __name__ == "__main__":
    header = struct.pack(">2I5B", SIZE, SIZE, 8, 2, 0, 0, 0)
    raw = b"".join(b"\0" + row.tobytes() for row in bake())
    OUTPUT.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                       + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
