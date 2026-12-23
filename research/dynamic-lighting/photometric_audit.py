#!/usr/bin/env python3
"""Print the light levels the renderer's authored data implies, in lux and cd/m2.

Reads app/spec.gd, app/data/sky/sky_table.json and app/data/sky/weather_presets.json and repeats the
arithmetic of app/render/world/sky_state.gd. It starts no engine and measures no pixel.
Convention: 1 scene unit = 100,000 lx (app/data/fields/lights.json), so 1 unit of radiance = 31,831 cd/m2.

    python3 -I research/dynamic-lighting/photometric_audit.py
"""
import json
import math
import re
from pathlib import Path

APP = Path(__file__).resolve().parents[2] / "app"
LUX = 100_000.0
CD_M2 = LUX / math.pi
# sky_state.gd: moonlight and airglow scales, AMBIENT_ZENITH_SHARE.
MOON, FLOOR, ZENITH_SHARE = 2.5e-6, 5e-8, 0.4
MOON_TINT = (0.62, 0.78, 1.0)
GREY = 0.18


def linear(channel):
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def encoded(channel):
    return 12.92 * channel if channel < 0.0031308 else 1.055 * channel ** (1 / 2.4) - 0.055


def luminance(v):
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]


def times(*vectors):
    return [math.prod(c) for c in zip(*vectors)]


def ratio(a, b):
    return [p / max(q, 1e-30) for p, q in zip(a, b)]


SPEC = (APP / "spec.gd").read_text(encoding="utf-8")
SPEC = SPEC[SPEC.index("ATMOSPHERE"):]


def colour(key):
    text = re.search(r'"?%s"?\s*[:=]\s*(?:Color\()?"#?([0-9a-fA-F]{6})' % key, SPEC).group(1)
    return [linear(int(text[i:i + 2], 16) / 255) for i in (0, 2, 4)]


def number(key):
    return float(re.search(r'"?%s"?\s*[:=]\s*([-0-9.e]+)' % key, SPEC).group(1))


ROWS = json.loads((APP / "data/sky/sky_table.json").read_text(encoding="utf-8"))["rows"]


def row(elevation):
    x = min(max((elevation - ROWS[0]["elevation_deg"]) / 0.5, 0.0), len(ROWS) - 1.0)
    i = min(int(x), len(ROWS) - 2)
    f = x - i
    return {k: [p * (1 - f) + q * f for p, q in zip(ROWS[i][k], ROWS[i + 1][k])]
            for k in ("zenith", "haze", "lobe", "sun")}


ZENITH, HAZE, SUN = colour("zenith"), [c * number("haze_energy") for c in colour("haze")], colour("sun_color")
EXPOSURE = number("exposure")
ANCHOR = row(45.0)
K_ZENITH, K_HAZE = ratio(ZENITH, ANCHOR["zenith"]), ratio(HAZE, ANCHOR["haze"])
K_SUN = ratio([c * number("sun_energy") for c in SUN], ANCHOR["sun"])
MIX = [z * ZENITH_SHARE + h * (1 - ZENITH_SHARE) for z, h in zip(ZENITH, HAZE)]
K_AMBIENT = ratio([encoded(c * EXPOSURE) for c in MIX], MIX)
SKY_STATE = (APP / "render/world/sky_state.gd").read_text(encoding="utf-8")
METER = [tuple(map(float, pair)) for pair in re.findall(
    r"Vector2\(([\d.]+), ([\d.]+)\)", re.search(r"const METER_TABLE.*?\]\s*\n", SKY_STATE, re.S).group(0))]
SKY_MAX, MAX_GAIN = (float(re.search(r"const %s := ([\d.e]+)" % key, SKY_STATE).group(1))
                     for key in ("METER_SKY_MAX", "ADAPT_MAX_GAIN"))


def meter_gain(ground, sky):
    """sky_state.gd, meter_gain: exposure relative to Day for light on level ground and the brightest sky band."""
    lux = max(ground, 1e-30) * LUX
    grey = METER[0][1] if lux >= METER[0][0] else METER[-1][1]
    for bright, dim in zip(METER, METER[1:]):
        if dim[0] < lux < bright[0]:
            grey = dim[1] * (bright[1] / dim[1]) ** (math.log(lux / dim[0]) / math.log(bright[0] / dim[0]))
    wanted = grey / (GREY * lux / LUX * EXPOSURE)
    return min(max(min(wanted, SKY_MAX / (max(sky, 1e-30) * EXPOSURE)), 1.0), MAX_GAIN)


def state(sun_elevation, moon_elevation=None):
    """Direct (normal, horizontal) and ambient light, zenith radiance and exposure for one sky."""
    s = row(sun_elevation)
    m = row(moon_elevation) if moon_elevation is not None else None

    def sky(key):
        return [p + (tint * MOON * q if m else 0.0)
                for p, tint, q in zip(s[key], MOON_TINT, m[key] if m else s[key])]

    zenith = [c + z * FLOOR for c, z in zip(times(K_ZENITH, sky("zenith")), ZENITH)]
    haze = [c + h * FLOOR for c, h in zip(times(K_HAZE, sky("haze")), HAZE)]
    direct = luminance(times(K_SUN, s["sun"]))
    horizontal = direct * max(math.sin(math.radians(sun_elevation)), 0.0)
    if m and luminance(times(K_SUN, m["sun"])) * MOON > direct:
        direct = luminance(times(K_SUN, m["sun"])) * MOON
        horizontal = direct * math.sin(math.radians(moon_elevation))
    ambient = luminance(times(K_AMBIENT, [z * ZENITH_SHARE + h * (1 - ZENITH_SHARE) for z, h in zip(zenith, haze)]))
    lobe = luminance(times(K_HAZE, s["lobe"]))
    if m:
        lobe = max(lobe, luminance(times(K_HAZE, MOON_TINT, [MOON * c for c in m["lobe"]])))
    gain = meter_gain(horizontal + ambient, luminance(haze) + lobe)
    return direct, horizontal, ambient, luminance(zenith), gain * EXPOSURE


def line(name, values):
    direct, horizontal, ambient, zenith, exposure = values
    total = horizontal + ambient
    print("| %s | %.3g | %.3g | %.3g | %.3g | %.0f%% | %.3g | %.3g | %.3g |" % (
        name, direct * LUX, horizontal * LUX, ambient * LUX, total * LUX, 100 * ambient / total,
        zenith * CD_M2, exposure, total * exposure * GREY))


print("Field World times\n")
print("| Sky | Direct, normal lx | Direct, ground lx | Ambient lx | Total lx | Ambient share "
      "| Zenith cd/m2 | Exposure | Lit grey x exposure |")
print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
for elevation in (60, 45, 30, 10, 0, -4, -6, -12, -18):
    line("Sun %d deg" % elevation, state(elevation))
line("Full moon 45 deg", state(-30, 45))
line("No moon", state(-30))

print("\nFlat fill colour against the light of the drawn sky (atmosphere.gd, sky_ambient_linear)\n")
print("| Sun | Flat colour lx | Drawn sky lx | Ratio |")
print("| --- | ---: | ---: | ---: |")
for elevation in (45, 10, 0, -0.8, -4, -6):
    s = row(elevation)
    own = 0.77 * 0.5 * (luminance(times(K_ZENITH, s["zenith"])) + luminance(times(K_HAZE, s["haze"])))
    flat = state(elevation)[2]
    print("| %g deg | %.3g | %.3g | %.2f |" % (elevation, flat * LUX, own * LUX, flat / own))

print("\nWeather cards on the fixed Day sun (45 deg)\n")
print("| Card | Cloud cover | Sun on ground klx | Ambient klx | Sunlit : shade |")
print("| --- | ---: | ---: | ---: | ---: |")
for preset in json.loads((APP / "data/sky/weather_presets.json").read_text(encoding="utf-8"))["presets"]:
    r = preset.get("renderer") or {}
    if preset["id"] == "classic" or "sun_intensity" not in r:
        continue  # Classic keeps the calibrated path and ignores these fields.
    sun = luminance([linear(c) for c in r["sun_color"]]) * r["sun_intensity"] * math.sin(math.radians(45))
    ambient = luminance([linear(c) for c in r["ambient_color"]]) * r["ambient_intensity"]
    print("| %s | %.2f | %.0f | %.0f | %.1f |" % (
        preset["id"], r["cloud_cover"], sun * 100, ambient * 100, (sun + ambient) / ambient))
