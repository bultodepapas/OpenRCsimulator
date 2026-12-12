#!/usr/bin/env python3
"""Offline linear wear-mask probe. No engine, image, or timing inputs.

A straight stripe parallel to a texel axis is constant along its length, so
bilinear reconstruction reduces to a linear cross-section. The ideal mask
is one inside the stripe and zero elsewhere. Integrate each texel's footprint,
round to UNORM8, then integrate the reconstructed profile at base level.
"""

from math import ceil, floor, isclose
from statistics import median

PHASES = 256
UNITS = 5 * PHASES  # Both 1/256 phases and 1/10 half-width steps are exact.
WIDTHS_CM = (5, 10, 20, 100)
PITCHES_CM = (25, 12.5, 6.25, 3.125, 1.5625)


def profile(width, phase):
    """Return peak, total area and absolute error area, in texel units."""
    left, right = phase - width / 2, phase + width / 2
    # Include a fully empty texel on each side. Integer positions are centres.
    start, stop = floor(left) - 1, ceil(right) + 1
    # Use integer edge coordinates for exact ties during half-up rounding.
    lo_edge, hi_edge = round(left * UNITS), round(right * UNITS)
    samples = []
    for x in range(start, stop + 1):
        a = x * UNITS - UNITS // 2
        overlap = max(0, min(hi_edge, a + UNITS) - max(lo_edge, a))
        samples.append(((255 * overlap + UNITS // 2) // UNITS) / 255)

    # The total integral is the sum of unit-area tents. Integrate the part
    # inside the ideal stripe exactly, clipping each segment to the two edges.
    inside = 0.0
    for x, (a, b) in enumerate(zip(samples, samples[1:]), start):
        lo, hi = max(left - x, 0.0), min(right - x, 1.0)
        if hi > lo:
            inside += (hi - lo) * (a + (b - a) * (lo + hi) / 2)
    total = sum(samples)
    return max(samples), total, (width - inside) + (total - inside)


def mip_bytes(side, channels):
    """Packed 8-bit channels, square power-of-two patch through 1 x 1."""
    return channels * sum((side >> i) ** 2 for i in range(side.bit_length()))


def probe(width_cm, pitch_cm):
    width = width_cm / pitch_cm
    peaks, errors = [], []
    for i in range(PHASES):
        peak, area, error = profile(width, i / PHASES)
        # At most two edge texels each contribute half an 8-bit step.
        assert abs(area - width) <= 1 / 255 + 1e-12
        peaks.append(peak)
        errors.append(error / width)
    p95 = sorted(errors)[ceil(0.95 * PHASES) - 1]
    misses = sum(p < 0.5 for p in peaks)
    return min(peaks), median(peaks), max(peaks), misses, p95


def main():
    assert profile(0, 0.25) == (0, 0, 0)
    # One full texel produces a unit triangle. Half a texel of absolute
    # error remains even though its peak and total area are both exact.
    assert profile(1, 0) == (1, 1, 0.5)
    assert isclose(profile(1, 0.5)[0], 128 / 255)
    assert isclose(profile(0.2, 0.5)[0], 26 / 255)
    assert probe(100, 25)[:4] == (1, 1, 1, 0)
    assert probe(5, 25)[3] == PHASES
    assert mip_bytes(512, 4) == 1_398_100

    print(f"Isolated stripe, {PHASES} equally spaced phases in [0, 1) texel")
    print("Peak relative to ideal 1. Miss = peak below 0.5 (diagnostic only).")
    print("L1 = integrated absolute error / true width, p95 by nearest rank.")
    print("pitch_cm  width_cm  peak_min  peak_med  peak_max  misses  p95_L1")
    for pitch in PITCHES_CM:
        for width in WIDTHS_CM:
            low, mid, high, misses, error = probe(width, pitch)
            print(f"{pitch:8g}  {width:8g}  {low:8.3f}  {mid:8.3f}  "
                  f"{high:8.3f}  {misses:6d}  {error:6.1%}")

    print("\nFull mip payload only, uncompressed, before padding or overhead")
    print("pitch_cm  128m_side_px  128m_RGBA8_MiB  16m_side_px  16m_R8_MiB")
    for pitch in PITCHES_CM:
        field, local = int(12800 / pitch), int(1600 / pitch)
        print(f"{pitch:8g}  {field:12d}  {mip_bytes(field, 4) / 2**20:14.3f}  "
              f"{local:11d}  {mip_bytes(local, 1) / 2**20:10.3f}")


if __name__ == "__main__":
    main()
