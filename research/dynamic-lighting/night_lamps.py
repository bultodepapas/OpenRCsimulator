#!/usr/bin/env python3
"""Numbers behind Phase E of the dynamic lighting plan. Calculation only, standard library.

    python3 research/dynamic-lighting/night_lamps.py

1. The intensity that each drawn lens stands for, against the real light beside it.
2. The proposed size of a halo, by intensity, distance and exposure.
3. Which lamps should be visible against sunlit ground.
4. How bright a beam in the air is, seen from the side.

Lens values were read from the shader parameters of a running night flight on 2026-12-25 (airplane and field), and from
heli_night_lights.gd. Scene unit: 1.0 = 100,000 lx.
"""
import math

LUX = 1.0e5
PIXELS = 1080 / (2 * math.tan(math.radians(25)))  # pixels per radian: 1080 lines, 50 degrees high
STIK_SPAN_M = 1.52
GREY_DAY = 0.127  # 18% grey card on screen, sun at 45 degrees



def step(a: float, b: float, r: float) -> float:
    t = min(max((r - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def disc_share(profile, outer: float) -> float:
    """Light of a round profile out to `outer` lens radii, against a full disc of the lens's own diameter."""
    n = 4000
    return sum(profile((i + 0.5) * outer / n) * 2 * (i + 0.5) * outer / n * outer / n for i in range(n))


# What each shader makes of a lens of unit radius. r = distance from the middle in lens radii.
PROFILES = {
    # Drawn on a square, so its corners count too.
    "light_sprite": (math.sqrt(math.pi) / 2 * math.erf(2)) ** 2 / math.pi,
    "field_lamp": disc_share(lambda r: min((1 - step(0.25, 0.52, r / 1.8)) * 0.85 + math.exp(-7 * (r / 1.8) ** 2) * 0.12, 1)
                             * (1 - step(0.85, 1.0, r / 1.8)), 1.8),
    "runway_marker": disc_share(lambda r: min((1 - step(0.55, 1.0, r)) + (0.24 * math.exp(-0.68 * r * r) + 0.07 * math.exp(-0.31 * r * r))
                                              * (1 - step(2.4, 3.0, r)), 1), 3.0),
    "runway_lamp_point": disc_share(lambda r: (0.9 * 4 * math.exp(-r * r) + 0.1 * math.exp(-r * r / 4)) / math.pi, 3.0),
}


def lens_candela(shader: str, radiance: float, diameter_m: float) -> float:
    return radiance * LUX * (diameter_m / 2) ** 2 * PROFILES[shader]


# name, shader, radiance, diameter in m, real light in cd, smallest size in pixels, limit on screen
LENSES = [
    ("Airplane navigation", "light_sprite", 2.5, 0.025, 60, 4.0, 2.5),
    ("Airplane strobe", "light_sprite", 2.5, 0.035, 60, 4.0, 2.5),
    ("Airplane landing light", "light_sprite", 2.5, 0.025, 700, 4.0, 2.5),
    ("Helicopter navigation", "light_sprite", 1.2, 0.014, 3, 3.5, 0.65),
    ("Helicopter landing light", "light_sprite", 1.2, 0.016, 700, 3.5, 0.65),
    ("Runway stake", "runway_marker", 0.08, 0.05, 5, 3.8, 1.0),
    ("REIL", "runway_lamp_point", 0.25, 0.08, 40, 2.0, 2.0),
    ("Aerodrome beacon", "runway_lamp_point", 6.667, 0.30, 15000, 2.0, 2.0),
    ("Outer flood head", "field_lamp", 0.96, 0.26, 6000, 3.0, 4.0),
    ("Inner flood head", "field_lamp", 0.32, 0.26, 2000, 3.0, 4.0),
]
LAMPS = [("stake", 5), ("navigation", 10), ("strobe", 60), ("landing", 700), ("flood", 6000), ("beacon", 15000)]
DISTANCES = (20, 50, 100, 200, 400)
EXPOSURES = (("dusk", 172), ("floodlit runway", 622), ("full moon", 32561), ("no moon, no floods", 1.2e6))


def halo_px(candela: float, metres: float, exposure: float, by_exposure: float) -> float:
    """2 to 12 px, a soft limit at both ends. The eye's glare falls as angle^-2.5..-3, so size goes with light^(1/3)."""
    light = candela / metres**2 * (exposure / 622) ** by_exposure
    grown = (light / 0.05) ** (1 / 3)
    return 2 + 10 * grown / (1 + grown)


def on_screen(candela: float, metres: float, exposure: float) -> float:
    """A lens smaller than a pixel, spread over that pixel: linear value after exposure, before the tone curve."""
    return math.pi * candela / metres**2 * PIXELS**2 / LUX * exposure


def beam(candela: float, metres: float, half_angle_deg: float, scatter_per_m: float, exposure: float) -> float:
    width = 2 * metres * math.tan(math.radians(half_angle_deg))
    return math.pi * candela / metres**2 * scatter_per_m / (4 * math.pi) * width / LUX * exposure


def main() -> None:
    print("1. Intensity that the drawn lens stands for, and how far away it still sits on its limit")
    for name, shader, radiance, diameter, real, px, cap in LENSES:
        # Its level falls with (diameter / drawn size)^2 once it is smaller than its fewest pixels.
        limit = [diameter * PIXELS / px * math.sqrt(max(radiance * x / cap, 0)) for _, x in EXPOSURES[1:3]]
        if shader == "runway_lamp_point":  # held bright as far as the eye still sees a disc, 1 minute of arc
            limit = [diameter / 0.000291 * math.sqrt(radiance * x * 1.18 / cap) for _, x in EXPOSURES[1:3]]
        print(f"  {name:25s} lens {lens_candela(shader, radiance, diameter):8.1f} cd   real light {real:6d} cd   limit {cap:4.2f}"
              f" up to {limit[0]:6.0f} m on the floodlit runway, {limit[1]:6.0f} m under a full moon")
    print("\n2. Halo in pixels at", ", ".join(f"{d} m" for d in DISTANCES))
    print("  Span of the Ugly Stik:  " + "  ".join(f"{STIK_SPAN_M / d * PIXELS:.0f}" for d in DISTANCES))
    for power in (1.0, 0.25):
        print(f"  size follows exposure^{power}")
        for label, exposure in EXPOSURES:
            sizes = [[halo_px(cd, d, exposure, power) for d in DISTANCES] for _, cd in LAMPS]
            step = min(b[2] / a[2] for a, b in zip(sizes, sizes[1:]))
            print(f"   {label:19s} " + " | ".join(n + " " + " ".join(f"{v:.1f}" for v in s) for (n, _), s in zip(LAMPS, sizes))
                  + f" | smallest step at 100 m x{step:.3f}")

    print(f"\n3. A lens by day (exposure 0.6) on one pixel. Sunlit grey card: {GREY_DAY}")
    for name, cd in LAMPS:
        print(f"  {name:12s} " + "  ".join(f"{d} m {on_screen(cd, d, 0.6):.2f}" for d in DISTANCES))

    print("\n4. A beam seen from the side (even scattering). Ground under a full moon: 0.016, with no moon 0.003")
    for name, cd, metres, angle in (("Landing light, 5 m ahead", 700, 5, 16), ("Beacon, 20 m ahead", 15000, 20, 5), ("Truck, 3 m ahead", 100, 3, 20)):
        for air, scatter in (("clear, 23 km", 3.912 / 23e3), ("haze, 10 km", 3.912 / 10e3), ("morning mist", 3.0e-3)):
            print(f"  {name:25s} {air:13s} " + "  ".join(f"{label} {beam(cd, metres, angle, scatter, x):.5f}" for label, x in EXPOSURES[1:]))


if __name__ == "__main__":
    main()
