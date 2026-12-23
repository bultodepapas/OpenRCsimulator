#!/usr/bin/env python3
"""Did three-wavelength sampling cause the red twilight fill? (Yes: LGT-31 moved the sky table to 15 wavelengths.)

Runs the atmosphere of tools/world/sky_table.py twice: at 680/550/440 nm used directly as RGB, as the table did until
2026-12-23, and at 15 wavelengths from 410 to 690 nm turned into linear sRGB through the CIE 1931 observer. Both are divided by their
own 45 degree value, as the game anchors its table. It writes nothing. About 15 seconds.

Ozone cross sections and solar irradiance: E. Bruneton's 2017 reference implementation (BSD-3).
Colour matching: the analytic fit of Wyman, Sloan and Shirley, JCGT 2013.

    python3 -I research/dynamic-lighting/twilight_spectrum.py
"""
import importlib.util
import math
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

TABLE = Path(__file__).resolve().parents[2] / "tools" / "world" / "sky_table.py"
# 360 to 710 nm in steps of 10. Cross sections in m2, irradiance in W/m2/nm.
OZONE = [1.18e-27, 2.182e-28, 2.818e-28, 6.636e-28, 1.527e-27, 2.763e-27, 5.52e-27, 8.451e-27, 1.582e-26, 2.316e-26,
         3.669e-26, 4.924e-26, 7.752e-26, 9.016e-26, 1.48e-25, 1.602e-25, 2.139e-25, 2.755e-25, 3.091e-25, 3.5e-25,
         4.266e-25, 4.672e-25, 4.398e-25, 4.701e-25, 5.019e-25, 4.305e-25, 3.74e-25, 3.215e-25, 2.662e-25, 2.238e-25,
         1.852e-25, 1.473e-25, 1.209e-25, 9.423e-26, 7.455e-26, 6.566e-26]
SOLAR = [1.11776, 1.14259, 1.01249, 1.14716, 1.72765, 1.73054, 1.6887, 1.61253, 1.91198, 2.03474, 2.02042, 2.02212,
         1.93377, 1.95809, 1.91686, 1.8298, 1.8685, 1.8931, 1.85149, 1.8504, 1.8341, 1.8345, 1.8147, 1.78158, 1.7533,
         1.6965, 1.68194, 1.64654, 1.6048, 1.52143, 1.55622, 1.5113, 1.474, 1.4482, 1.41018, 1.36775]
THREE = (680, 550, 440)
MANY = list(range(410, 700, 20))
SUN_DEG = [45.0, 6.0, 0.0, -2.0, -4.0, -6.0, -8.0, -10.0, -12.0]
ZENITH_SHARE = 0.4  # sky_state.gd, AMBIENT_ZENITH_SHARE


def at(values, nm):
    return values[(nm - 360) // 10]


def sky(nm):
    """[fill, sunward horizon] at three wavelengths for every sun height."""
    spec = importlib.util.spec_from_file_location("sky_table", TABLE)
    model = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(model)
    if nm == THREE:  # the constants the table had for them
        model.RAYLEIGH, model.OZONE = (5.802e-6, 13.558e-6, 33.1e-6), (0.650e-6, 1.881e-6, 0.085e-6)
    else:
        ozone_scale = model.OZONE_550 / at(OZONE, 550)
        model.RAYLEIGH = tuple(model.RAYLEIGH_550 * (550.0 / w) ** 4.08 for w in nm)
        model.OZONE = tuple(at(OZONE, w) * ozone_scale for w in nm)
    model.PSI_SUN = [float(e) for e in range(-24, 48, 2)]  # the lowest rows are enough up to 45 degrees
    psi = model.psi_table()
    out = {}
    for e in SUN_DEG:
        sun = model.direction(e, 0.0)
        zenith = model.radiance([0.0, 1.0, 0.0], sun, psi, model.ZENITH_MIE_MU_MAX)
        away, toward = (model.radiance(model.direction(model.HORIZON_VIEW_DEG, a), sun, psi) for a in (180.0, 0.0))
        out[e] = [[ZENITH_SHARE * z + (1.0 - ZENITH_SHARE) * h for z, h in zip(zenith, away)], toward]
    return nm, out


def lobe(x, height, centre, below, above):
    return height * math.exp(-0.5 * ((x - centre) / (below if x < centre else above)) ** 2)


def to_rgb(spectrum):
    x = y = z = 0.0
    for nm, value in spectrum:
        x += value * (lobe(nm, 1.056, 599.8, 37.9, 31.0) + lobe(nm, 0.362, 442.0, 16.0, 26.7) + lobe(nm, -0.065, 501.1, 20.4, 26.2))
        y += value * (lobe(nm, 0.821, 568.8, 46.9, 40.5) + lobe(nm, 0.286, 530.9, 16.3, 31.1))
        z += value * (lobe(nm, 1.217, 437.0, 11.8, 36.0) + lobe(nm, 0.681, 459.0, 26.0, 13.8))
    return [3.2406 * x - 1.5372 * y - 0.4986 * z, -0.9689 * x + 1.8758 * y + 0.0415 * z, 0.0557 * x - 0.2040 * y + 1.0570 * z]


def luminance(c):
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def hue(c):
    return ":".join(f"{v / max(c):.2f}" for v in c)


def main():
    groups = [THREE] + [tuple(MANY[i:i + 3]) for i in range(0, len(MANY), 3)]
    with ProcessPoolExecutor(max_workers=6) as pool:
        result = dict(pool.map(sky, groups))
    white = to_rgb([(w, at(SOLAR, w)) for w in MANY])

    def three(e, part):
        return result[THREE][e][part]

    def many(e, part):
        spectrum = [(w, at(SOLAR, w) * result[g][e][part][i]) for g in groups[1:] for i, w in enumerate(g)]
        return [c / w for c, w in zip(to_rgb(spectrum), white)]

    print("sun deg | fill r:g:b, 3 wavelengths | fill r:g:b, 15 | fill brightness 15/3 | sunward horizon over fill, 3 | 15")
    for e in SUN_DEG:
        a, b = ([c / n for c, n in zip(f(e, 0), f(45.0, 0))] for f in (three, many))
        glow = [luminance(f(e, 1)) / luminance(f(e, 0)) for f in (three, many)]
        print(f"{e:g} | {hue(a)} | {hue(b)} | {luminance(b) / luminance(a):.2f} | {glow[0]:.1f} | {glow[1]:.1f}")


if __name__ == "__main__":
    main()
