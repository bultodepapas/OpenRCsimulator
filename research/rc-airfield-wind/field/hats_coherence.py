#!/usr/bin/env python3
"""Synthetic two-sonic comparison at the spacing in Chougule et al. (2017), Fig. 11."""
import json
import math
from pathlib import Path

import numpy as np
from scipy.signal import csd, welch

from splash_spectra import resolve_modes

HEIGHT = 5.15
SPACING = 0.63
SPEED = 3.8  # Illustrative speed at probe height; raw Fig. 11 runs are unavailable.
FS = 20
SECONDS = 600
SEEDS = range(200, 216)


def compare():
    # Mean along north, sensor line along east. Translate the field in its physical frame.
    free = SPEED * math.log(10 / 0.03) / math.log(HEIGHT / 0.03)
    time = np.arange(SECONDS * FS) / FS
    weights = json.loads(Path(__file__).with_name("splash_results.json").read_text())["weighted_wavelength_group_scales"]
    configurations = {"equal": np.ones(4), "weighted": np.sqrt(weights)}
    accumulated = {name: [] for name in configurations}
    options = dict(fs=FS, window="hann", nperseg=120 * FS, noverlap=0, detrend="linear")
    for seed in SEEDS:
        by_group = np.zeros((4, 2, len(time)))
        for group, _, ke, kd, _, _, cross, amp, phase, omega in resolve_modes(seed, 0.0, free):
            wall = min(1.0, kd * HEIGHT / math.tau)
            taper = wall**3 * (10.0 + wall * (-15.0 + 6.0 * wall))
            scale = -amp * taper * math.sin(kd * HEIGHT) * cross  # upward component
            for sensor, east in enumerate([0.0, SPACING]):
                by_group[group, sensor] += scale * np.sin(phase + ke * east + omega * time)
        for name, scales in configurations.items():
            a, b = np.einsum("g,gst->st", scales, by_group)
            f, aa = welch(a, **options)
            _, bb = welch(b, **options)
            _, ab = csd(a, b, **options)
            accumulated[name].append((aa, bb, ab))
    # Average spectra across independent seeds before taking the magnitude squared.
    # Pick the closest Fourier bin to k1 * dy = 1 under Taylor's mapping f = k1 U / (2 pi).
    index = int(np.argmin(abs(math.tau * f * SPACING / SPEED - 1.0)))
    report = {"frequency_hz": float(f[index]), "k1_dy": float(math.tau * f[index] * SPACING / SPEED)}
    for name, spectra in accumulated.items():
        aa, bb, ab = np.mean(spectra, axis=0)[:, index]
        report[name + "_vertical_magnitude_squared_coherence"] = float(abs(ab)**2 / (aa.real * bb.real))
    return report


if __name__ == "__main__":
    print(json.dumps(compare(), indent=2, allow_nan=False))
