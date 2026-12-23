#!/usr/bin/env python3
"""FIELD-WORLD-PLAN FW-21: the sky through the day, from a physical atmosphere, as a small committed table.

For each sun elevation from -20 to +90 degrees (0.5 degree steps) it integrates single scattering through a
spherical atmosphere (Rayleigh + Mie + ozone absorption, Earth shadow included) and stores, per RGB channel:

- zenith:   sky radiance straight up;
- haze:     horizon radiance (view elevation 1 degree) away from the sun: the colour distant objects fade to;
- lobe:     extra horizon radiance toward the sun's azimuth, and lobe_k, its fitted angular exponent
            (horizon(az) = haze + lobe * cos(az)^lobe_k); lobe_height_deg, its vertical e-folding height. With the
            sun low or set, brightness and shape come from measurements (GLOW below), the colour from the model;
- sun:      transmittance from the ground to the sun (the direct light's colour and strength);
- cloud:    transmittance to the sun from the cloud deck (1.5 km): clouds stay lit after sunset.

Values are relative (top-of-atmosphere sun = 1 in every channel). The game anchors them at the calibrated 45 degree
look (Spec.ATMOSPHERE), so only their change with elevation comes from this model.

Model constants: E. Bruneton's 2017 reference implementation (BSD-3) and S. Hillaire, "A Scalable and Production
Ready Sky and Atmosphere Rendering Technique", EGSR 2020 (Earth defaults). LGT-31: 15 wavelengths from 410 to 690 nm
become linear sRGB through the CIE 1931 observer (Wyman, Sloan and Shirley, JCGT 2013), relative to the sun above the
atmosphere. Three wavelengths used directly as RGB turned the sky after sunset magenta and red.
Multiple scattering: an isotropic approximation after Hillaire 2020 (second order averaged over the sphere, the
infinite series as 1 / (1 - f_ms)), tabulated by altitude and local sun elevation. Ground reflection is omitted
(estimate: twilight slightly darker than real).

The sunward glow at low sun is measured: M. J. Koomen et al., "Measurements of the Brightness of the Twilight Sky",
J. Opt. Soc. Am. 42, 353 (1952), Table II (Maryland, 30 m, clear). In absolute units the model's zenith and shaded
horizon agree with it within 30% from sunset to -6 degrees, but its glow is 4 times too bright at sunset and 39 times
at -12: the lower air blocks grazing sunlight that the model lets through (likely cause). twilight_check.py compares.

Stdlib only, five processes, about 25 s. Output rounded to 6 significant digits so platform libm differences cannot
change the bytes.
  python3 tools/world/sky_table.py            write app/data/sky/sky_table.json
  python3 tools/world/sky_table.py --check    fail if the committed table differs from a fresh run
"""
import json
import math
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "app" / "data" / "sky" / "sky_table.json"

R_GROUND = 6360e3          # m
R_TOP = 6420e3             # m
OBSERVER_M = 2.0           # pilot eye height, rounded
CLOUD_DECK_M = 1500.0      # Spec.ATMOSPHERE.cloud_deck_m
WAVELENGTHS = list(range(410, 700, 20))     # nm; the model runs on three at a time
RAYLEIGH = (0.0, 0.0, 0.0)  # scattering, 1/m at sea level; set per process by use_wavelengths()
RAYLEIGH_550 = 13.558e-6
RAYLEIGH_H = 8000.0
MIE_SCATTER = 3.996e-6
MIE_EXTINCT = 4.40e-6
MIE_H = 1200.0
MIE_G = 0.8
OZONE = (0.0, 0.0, 0.0)     # absorption, 1/m at peak density; set per process
OZONE_550 = 1.881e-6
# Bruneton 2017 at WAVELENGTHS: ozone cross section (relative to 550 nm below) and solar irradiance (W/m2/nm).
OZONE_CROSS = [2.763e-27, 8.451e-27, 2.316e-26, 4.924e-26, 9.016e-26, 1.602e-25, 2.755e-25, 3.5e-25, 4.672e-25, 4.701e-25,
               4.305e-25, 3.215e-25, 2.238e-25, 1.473e-25, 9.423e-26]
OZONE_CROSS_550 = 3.5e-25
SOLAR = [1.73054, 1.61253, 2.03474, 2.02212, 1.95809, 1.8298, 1.8931, 1.8504, 1.8345, 1.78158, 1.6965, 1.64654, 1.52143,
         1.5113, 1.4482]
SUN_LUX = 133100.0          # illuminance of the sun above the atmosphere: turns cd/m2 into table units
FOOT_CANDLE = 10.7639       # cd/ft2 to cd/m2
# Koomen 1952, Table II, cd/ft2. Sun elevation: toward the sun at 0 and 10 degrees up, away from it at 0 and 10, and at
# 10 degrees up 45 degrees to the side. The paper leaves sunset at 0 degrees blank; the value there is the reading at 22.5
# degrees of azimuth raised by the 10 degree readings' step (estimate).
GLOW = [(-15.0, 2.8e-4, 2.1e-4, 5.6e-5, 5.4e-5, 1.2e-4), (-12.0, 1.7e-3, 1.5e-3, 2.5e-4, 2.5e-4, 6.8e-4),
        (-9.0, 0.035, 0.03, 3.2e-3, 3.0e-3, 0.015), (-6.0, 0.8, 0.7, 0.09, 0.08, 0.35), (-3.0, 17.0, 15.0, 2.0, 2.0, 10.0),
        (0.0, 158.0, 150.0, 42.0, 40.0, 58.0), (5.0, 1000.0, 1000.0, 180.0, 170.0, 260.0)]
GLOW_MODEL_DEG = 20.0       # the model's own glow from here up; blended above 5 degrees (estimate)
# The measured glow falls no faster than the shader's own fade, but above some 20 degrees it is blue-white, and the lobe has
# one colour, the horizon's. A lower glow keeps the pink and blue above it (judged on captures).
GLOW_HEIGHT_DEG = 20.0
GRADIENT_CURVE = 2.6        # Spec.ATMOSPHERE.gradient_curve: the sky shader fades the horizon by (1 - sin(up))^2.6
OZONE_CENTER = 25e3
OZONE_HALF_WIDTH = 15e3
ELEVATIONS = [e / 2.0 for e in range(-40, 181)]
VIEW_STEPS = 96
SUN_STEPS = 32
HORIZON_VIEW_DEG = 1.0
LOBE_HIGH_DEG = 15.0
SUN_RADIUS_DEG = 0.2665
ZENITH_MIE_MU_MAX = math.cos(math.radians(35.0))  # aureole excluded from the zenith sample (estimate: halo width)


def densities(r):
    h = r - R_GROUND
    ozone = max(0.0, 1.0 - abs(h - OZONE_CENTER) / OZONE_HALF_WIDTH)
    return math.exp(-h / RAYLEIGH_H), math.exp(-h / MIE_H), ozone


def extinction(r):
    dr, dm, do = densities(r)
    return [RAYLEIGH[c] * dr + MIE_EXTINCT * dm + OZONE[c] * do for c in range(3)]


def ray_sphere_exit(p, d, radius):
    """Distance along d from p (inside the sphere) to the sphere's surface."""
    b = sum(p[i] * d[i] for i in range(3))
    c = sum(x * x for x in p) - radius * radius
    return -b + math.sqrt(max(b * b - c, 0.0))


def hits_ground(p, d):
    b = sum(p[i] * d[i] for i in range(3))
    c = sum(x * x for x in p) - R_GROUND * R_GROUND
    return b < 0.0 and b * b - c > 0.0


def transmittance(p, d, steps):
    """Transmittance from p along d to the top of the atmosphere; 0 when the Earth is in the way."""
    if hits_ground(p, d):
        return [0.0, 0.0, 0.0]
    length = ray_sphere_exit(p, d, R_TOP)
    depth = [0.0, 0.0, 0.0]
    prev = 0.0
    for i in range(1, steps + 1):
        t = length * (i / steps) ** 2           # denser steps near the start (thicker air)
        mid = (prev + t) / 2.0
        q = [p[k] + d[k] * mid for k in range(3)]
        ext = extinction(math.sqrt(sum(x * x for x in q)))
        for c in range(3):
            depth[c] += ext[c] * (t - prev)
        prev = t
    return [math.exp(-x) for x in depth]


def scattering(r):
    dr, dm, _ = densities(r)
    return [RAYLEIGH[c] * dr + MIE_SCATTER * dm for c in range(3)]


def single_from(p, view, sun, steps, sun_steps):
    """Single-scattered radiance arriving at p along -view, and f_ms, the isotropic re-scatter fraction (Hillaire)."""
    if hits_ground(p, view):
        b = sum(p[i] * view[i] for i in range(3))
        c = sum(x * x for x in p) - R_GROUND * R_GROUND
        length = -b - math.sqrt(max(b * b - c, 0.0))
    else:
        length = ray_sphere_exit(p, view, R_TOP)
    mu = sum(view[i] * sun[i] for i in range(3))
    pr, pm = phase_rayleigh(mu), phase_mie(mu)
    depth = [0.0, 0.0, 0.0]
    out = [0.0, 0.0, 0.0]
    fms = [0.0, 0.0, 0.0]
    prev = 0.0
    for i in range(1, steps + 1):
        t = length * (i / steps) ** 2
        ds = t - prev
        mid = (prev + t) / 2.0
        q = [p[k] + view[k] * mid for k in range(3)]
        r = math.sqrt(sum(x * x for x in q))
        dr, dm, do = densities(r)
        ext = [RAYLEIGH[c] * dr + MIE_EXTINCT * dm + OZONE[c] * do for c in range(3)]
        t_sun = transmittance(q, sun, sun_steps)
        for c in range(3):
            att = math.exp(-(depth[c] + ext[c] * ds / 2.0))
            out[c] += att * (RAYLEIGH[c] * dr * pr + MIE_SCATTER * dm * pm) * t_sun[c] * ds
            fms[c] += att * (RAYLEIGH[c] * dr + MIE_SCATTER * dm) * ds
            depth[c] += ext[c] * ds
        prev = t
    return out, fms


def sphere_directions(n):
    """Fibonacci sphere, deterministic."""
    golden = math.pi * (3.0 - math.sqrt(5.0))
    out = []
    for i in range(n):
        y = 1.0 - 2.0 * (i + 0.5) / n
        rad = math.sqrt(max(0.0, 1.0 - y * y))
        out.append([math.cos(golden * i) * rad, y, math.sin(golden * i) * rad])
    return out


PSI_HEIGHTS = [0.0, 500.0, 1000.0, 2000.0, 3500.0, 5000.0, 8000.0, 12000.0, 18000.0, 25000.0, 35000.0, 50000.0, 60000.0]
PSI_SUN = [float(e) for e in range(-24, 92, 2)]
PSI_DIRS = 32


def psi_table():
    """Multiple-scattering radiance per unit scattering coefficient, Psi(height, local sun elevation), RGB."""
    dirs = sphere_directions(PSI_DIRS)
    table = []
    for h in PSI_HEIGHTS:
        row_h = []
        p = [0.0, R_GROUND + h, 0.0]
        for se in PSI_SUN:
            sun = direction(se, 0.0)
            l_avg = [0.0, 0.0, 0.0]
            f_avg = [0.0, 0.0, 0.0]
            for d in dirs:
                l1, f1 = single_from(p, d, sun, 24, 12)
                for c in range(3):
                    l_avg[c] += l1[c] / PSI_DIRS
                    f_avg[c] += f1[c] / PSI_DIRS
            # Sphere-averaged radiance is the isotropic second-order source per unit scattering coefficient.
            row_h.append([l_avg[c] / (1.0 - min(f_avg[c], 0.99)) for c in range(3)])
        table.append(row_h)
    return table


def psi_lookup(psi, h, sun_elevation_deg):
    h = min(max(h, PSI_HEIGHTS[0]), PSI_HEIGHTS[-1])
    i = 0
    while i < len(PSI_HEIGHTS) - 2 and PSI_HEIGHTS[i + 1] < h:
        i += 1
    fh = (h - PSI_HEIGHTS[i]) / (PSI_HEIGHTS[i + 1] - PSI_HEIGHTS[i])
    se = min(max(sun_elevation_deg, PSI_SUN[0]), PSI_SUN[-1])
    j = min(int((se - PSI_SUN[0]) / 2.0), len(PSI_SUN) - 2)
    fs = (se - PSI_SUN[j]) / 2.0
    out = []
    for c in range(3):
        a = psi[i][j][c] * (1.0 - fs) + psi[i][j + 1][c] * fs
        b = psi[i + 1][j][c] * (1.0 - fs) + psi[i + 1][j + 1][c] * fs
        out.append(a * (1.0 - fh) + b * fh)
    return out


def phase_rayleigh(mu):
    return 3.0 / (16.0 * math.pi) * (1.0 + mu * mu)


def phase_mie(mu):  # Cornette-Shanks
    g = MIE_G
    return 3.0 / (8.0 * math.pi) * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * (1.0 + g * g - 2.0 * g * mu) ** 1.5)


def direction(elevation_deg, azimuth_deg):
    """Unit vector in a frame where +y is up at the observer and azimuth 0 is toward +x."""
    e = math.radians(elevation_deg)
    a = math.radians(azimuth_deg)
    return [math.cos(e) * math.cos(a), math.sin(e), math.cos(e) * math.sin(a)]


def radiance(view, sun, psi, mie_mu_max=1.0):
    """Sky radiance seen from the observer along `view` for a unit top-of-atmosphere sun: single scattering plus the
    isotropic multiple-scattering source Psi(height, local sun elevation). `mie_mu_max` caps the Mie phase so a sample
    near the sun leaves out the aureole (the sky shader draws the sun's halo itself)."""
    p0 = [0.0, R_GROUND + OBSERVER_M, 0.0]
    length = ray_sphere_exit(p0, view, R_TOP)
    mu = sum(view[i] * sun[i] for i in range(3))
    pr, pm = phase_rayleigh(mu), phase_mie(min(mu, mie_mu_max))
    depth = [0.0, 0.0, 0.0]
    out = [0.0, 0.0, 0.0]
    prev = 0.0
    for i in range(1, VIEW_STEPS + 1):
        t = length * (i / VIEW_STEPS) ** 2
        ds = t - prev
        mid = (prev + t) / 2.0
        q = [p0[k] + view[k] * mid for k in range(3)]
        r = math.sqrt(sum(x * x for x in q))
        dr, dm, do = densities(r)
        ext = [RAYLEIGH[c] * dr + MIE_EXTINCT * dm + OZONE[c] * do for c in range(3)]
        half = [depth[c] + ext[c] * ds / 2.0 for c in range(3)]
        t_sun = transmittance(q, sun, SUN_STEPS)
        local_sun = math.degrees(math.asin(max(-1.0, min(1.0, sum(q[k] * sun[k] for k in range(3)) / r))))
        ms = psi_lookup(psi, r - R_GROUND, local_sun)
        for c in range(3):
            scatter = RAYLEIGH[c] * dr * pr + MIE_SCATTER * dm * pm
            total = RAYLEIGH[c] * dr + MIE_SCATTER * dm
            out[c] += math.exp(-half[c]) * (scatter * t_sun[c] + total * ms[c]) * ds
            depth[c] += ext[c] * ds
        prev = t
    return out


def sun_visible_fraction(elevation_deg):
    """Share of the solar disc above the geometric horizon (a straight edge across a disc of 0.2665 degrees)."""
    x = max(-1.0, min(1.0, elevation_deg / SUN_RADIUS_DEG))
    return 0.5 + (x * math.sqrt(1.0 - x * x) + math.asin(x)) / math.pi


def use_wavelengths(group):
    global RAYLEIGH, OZONE
    RAYLEIGH = tuple(RAYLEIGH_550 * (550.0 / w) ** 4.08 for w in group)
    OZONE = tuple(OZONE_550 * OZONE_CROSS[WAVELENGTHS.index(w)] / OZONE_CROSS_550 for w in group)


def samples(group):
    """Every sampled quantity at three wavelengths, for each sun elevation."""
    use_wavelengths(group)
    psi = psi_table()
    lift = [0.0, R_GROUND + OBSERVER_M, 0.0]
    out = []
    for e in ELEVATIONS:
        sun = direction(e, 0.0)
        look = lambda up, az: radiance(direction(up, az), sun, psi)
        out.append({
            "zenith": radiance([0.0, 1.0, 0.0], sun, psi, ZENITH_MIE_MU_MAX),
            "toward": look(HORIZON_VIEW_DEG, 0.0), "side": look(HORIZON_VIEW_DEG, 45.0), "away": look(HORIZON_VIEW_DEG, 180.0),
            "high_toward": look(LOBE_HIGH_DEG, 0.0), "high_away": look(LOBE_HIGH_DEG, 180.0),
            # Above the horizon the disc is lifted a little so the transmittance is evaluated where the light comes from.
            "sun": transmittance(lift, direction(max(e, SUN_RADIUS_DEG), 0.0), SUN_STEPS * 4),
            "cloud": transmittance([0.0, R_GROUND + CLOUD_DECK_M, 0.0], sun, SUN_STEPS * 4),
        })
    return out


def _bell(x, height, centre, below, above):
    return height * math.exp(-0.5 * ((x - centre) / (below if x < centre else above)) ** 2)


def _srgb(spectrum):
    """Linear sRGB of values at WAVELENGTHS under sunlight, before the division by white."""
    x = y = z = 0.0
    for nm, solar, value in zip(WAVELENGTHS, SOLAR, spectrum):
        v = value * solar
        x += v * (_bell(nm, 1.056, 599.8, 37.9, 31.0) + _bell(nm, 0.362, 442.0, 16.0, 26.7) + _bell(nm, -0.065, 501.1, 20.4, 26.2))
        y += v * (_bell(nm, 0.821, 568.8, 46.9, 40.5) + _bell(nm, 0.286, 530.9, 16.3, 31.1))
        z += v * (_bell(nm, 1.217, 437.0, 11.8, 36.0) + _bell(nm, 0.681, 459.0, 26.0, 13.8))
    return [3.2406 * x - 1.5372 * y - 0.4986 * z, -0.9689 * x + 1.8758 * y + 0.0415 * z, 0.0557 * x - 0.2040 * y + 1.0570 * z]


WHITE = _srgb([1.0] * len(WAVELENGTHS))


def to_rgb(spectrum):
    """RGB relative to the sun above the atmosphere. A colour outside sRGB is greyed just enough to fit."""
    rgb = [c / w for c, w in zip(_srgb(spectrum), WHITE)]
    y, low = lum(rgb), min(rgb)
    if low < 0.0:
        rgb = [max(y + (c - y) * y / (y - low), 0.0) for c in rgb]
    return rgb


def lum(v):
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]


def measured_glow(elevation_deg):
    """Luminance at the horizon in table units, exponent and height of the measured glow."""
    low = min(max(sum(1 for g in GLOW if g[0] <= elevation_deg) - 1, 0), len(GLOW) - 2)
    f = min((elevation_deg - GLOW[low][0]) / (GLOW[low + 1][0] - GLOW[low][0]), 1.0)  # keeps falling below the last reading
    f = max(f, -2.0)

    def shape(g):
        at_horizon, at_ten = g[1] - g[3], g[2] - g[4]
        # The shader's own fade already takes this much away 10 degrees up.
        fade = (1.0 - math.sin(math.radians(10.0))) ** GRADIENT_CURVE
        k = math.log((g[5] - g[4]) / at_ten) / math.log(math.cos(math.radians(45.0)))
        return math.sqrt(at_horizon * at_ten / fade) * FOOT_CANDLE / SUN_LUX, k

    a, b = shape(GLOW[low]), shape(GLOW[low + 1])
    f_shape = min(max(f, 0.0), 1.0)
    return a[0] ** (1.0 - f) * b[0] ** f, a[1] * (1.0 - f_shape) + b[1] * f_shape


def row(elevation_deg, s):
    zenith, toward, side, away, high_toward, high_away, sun_t, cloud_t = (
        to_rgb(s[key]) for key in ("zenith", "toward", "side", "away", "high_toward", "high_away", "sun", "cloud"))
    lobe = [max(toward[c] - away[c], 0.0) for c in range(3)]
    # cos(45°)^k = (side - away) / (toward - away), fitted on luminance.
    ratio = (lum(side) - lum(away)) / max(lum(toward) - lum(away), 1e-30)
    lobe_k = math.log(min(max(ratio, 1e-6), 0.999999)) / math.log(math.cos(math.radians(45.0)))
    # Vertical decay of the sunward excess: excess(15°) / excess(1°) = exp(-14° / h).
    excess_low = max(lum(toward) - lum(away), 1e-30)
    excess_high = max(lum(high_toward) - lum(high_away), 1e-30)
    v_ratio = min(max(excess_high / excess_low, 1e-6), 0.999999)
    lobe_height = (LOBE_HIGH_DEG - HORIZON_VIEW_DEG) / -math.log(v_ratio)
    lobe_k = min(max(lobe_k, 1.0), 64.0)
    lobe_height = min(max(lobe_height, 1.0), 90.0)
    if elevation_deg < GLOW_MODEL_DEG:
        top = GLOW[-1][0]
        x = min(max((elevation_deg - top) / (GLOW_MODEL_DEG - top), 0.0), 1.0)
        share = 1.0 - x * x * (3.0 - 2.0 * x)
        glow, glow_k = measured_glow(min(elevation_deg, top))
        if elevation_deg > top:  # carry the last measured correction up, fading it out
            reference = row(top, SAMPLES[ELEVATIONS.index(top)])
            glow = lum(lobe) * reference["measured_over_model"] ** share
        correction = glow / max(lum(lobe), 1e-30)
        lobe = [c * correction for c in lobe]
        lobe_k = lobe_k ** (1.0 - share) * glow_k ** share
        lobe_height = lobe_height ** (1.0 - share) * GLOW_HEIGHT_DEG ** share
    else:
        correction = 1.0
    if elevation_deg < 0.0:
        # In every reading after sunset the shaded horizon is at least as bright as the zenith. The model has no light left
        # there from -9 degrees: only a trace of red.
        away = [max(a, z) for a, z in zip(away, zenith)]
    visible = sun_visible_fraction(elevation_deg)
    return {
        "elevation_deg": elevation_deg,
        "zenith": zenith,
        "haze": away,
        "lobe": lobe,
        "lobe_k": lobe_k,
        "lobe_height_deg": lobe_height,
        "sun": [x * visible for x in sun_t],
        "cloud": cloud_t,
        "measured_over_model": correction,
    }


def rounded(value):
    if isinstance(value, list):
        return [rounded(v) for v in value]
    if isinstance(value, float):
        return float(f"{value:.6g}")
    return value


SAMPLES = []


def table():
    groups = [tuple(WAVELENGTHS[i:i + 3]) for i in range(0, len(WAVELENGTHS), 3)]
    with ProcessPoolExecutor(max_workers=len(groups)) as pool:
        parts = list(pool.map(samples, groups))
    SAMPLES[:] = [{key: [v for part in parts for v in part[i][key]] for key in parts[0][i]} for i in range(len(ELEVATIONS))]
    rows = [{k: rounded(v) for k, v in row(e, SAMPLES[i]).items() if k != "measured_over_model"} for i, e in enumerate(ELEVATIONS)]
    return {
        "format": "openrc-sky-table v1",
        "generator": "tools/world/sky_table.py",
        "metadata": {
            "kind": "derived",
            "source": "Single scattering through a spherical atmosphere (Rayleigh, Mie, ozone; Bruneton 2017 and "
                      "Hillaire 2020 Earth constants, 15 wavelengths to linear sRGB) plus Hillaire's isotropic "
                      "multiple-scattering approximation; no ground reflection (estimate: twilight slightly dark). Sunward "
                      "glow with the sun below 5 deg: Koomen et al. 1952, blended to the model at 20 deg. Relative to a unit "
                      "top-of-atmosphere sun; anchored in game at 45°.",
            "elevation_deg": {"unit": "deg", "kind": "derived", "source": "Apparent sun elevation, -20 to 90 in 0.5 steps"},
            "zenith": {"unit": "relative radiance (RGB)", "kind": "derived", "source": "Sky straight up, Mie aureole within 35° of the sun excluded"},
            "haze": {"unit": "relative radiance (RGB)", "kind": "derived", "source": "Horizon (1° up) opposite the sun"},
            "lobe": {"unit": "relative radiance (RGB)", "kind": "derived", "source": "Horizon toward the sun minus haze; brightness measured (Koomen 1952) at low sun, colour from the model"},
            "lobe_k": {"unit": "1", "kind": "derived", "source": "Exponent of cos(azimuth) fitted at 45° on luminance; measured at low sun"},
            "lobe_height_deg": {"unit": "deg", "kind": "derived", "source": "Vertical e-folding height of the sunward excess on top of the sky shader's own fade"},
            "sun": {"unit": "transmittance (RGB)", "kind": "derived", "source": "Ground to sun, times the visible disc share"},
            "cloud": {"unit": "transmittance (RGB)", "kind": "derived", "source": "1.5 km deck to sun, Earth shadow included"},
        },
        "rows": rows,
    }


def main():
    text = json.dumps(table(), indent=1, sort_keys=True) + "\n"
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8").replace("\r\n", "\n") != text:
            print(f"{OUT} is stale: run tools/world/sky_table.py", file=sys.stderr)
            sys.exit(1)
        print("sky table current")
        return
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text, encoding="utf-8", newline="\n")
    print(f"wrote {OUT} ({len(ELEVATIONS)} rows)")


if __name__ == "__main__":
    main()
