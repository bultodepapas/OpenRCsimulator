"""Analytic VQ-RTL fixture targets and a resource estimate. No device measurements."""

import argparse
import json
import math

MIB = 1 << 20


def dielectric(angle_deg, eta=1.333):
    """Exact unpolarized air-to-dielectric reflectance, angle measured from normal."""
    c = math.cos(math.radians(angle_deg))
    t = math.sqrt(1.0 - (1.0 - c * c) / (eta * eta))
    rs = (c - eta * t) / (c + eta * t)
    rp = (eta * c - t) / (eta * c + t)
    return (rs * rs + rp * rp) / 2.0


def water(specular):
    """Scalar F0 and F90 from the current custom direct light function."""
    f0 = 0.16 * specular ** 2
    return {"specular": specular, "f0": f0, "f90": min(1.0, 3 * 50 * 0.33 * f0)}


def lambert_cap(angle_deg, sky=1.0, cap=0.0, albedo=0.18):
    """Diffuse output under a constant sky with a different radiance in a zenith cap."""
    # Integral of cos(theta)/pi over a cap of half-angle theta is sin(theta)^2.
    mass = math.sin(math.radians(angle_deg)) ** 2
    return albedo * (sky * (1.0 - mass) + cap * mass)


def strip_coverage(distance=100, left=0.10, right=0.30):
    """Uniform projected 0.53 degree disc and a strip perpendicular to its axis."""
    radius = distance * math.tan(math.radians(0.53 / 2))

    def integral(x):
        u = max(-1, min(1, x / radius))
        return (u * math.sqrt(1 - u * u) + math.asin(u)) / math.pi

    return integral(right) - integral(left)


def sampled_strip(rings, sectors, strips=((100.0, 0.1, 0.3),)):
    """Independent equal-area polar quadrature. Count overlapping occluders once."""
    if rings < 1 or sectors < 1:
        raise ValueError("Positive sample dimensions required")
    radius = math.tan(math.radians(0.53 / 2))
    directions = [math.cos(math.tau * (s + 0.5) / sectors) for s in range(sectors)]
    blocked = 0
    for i in range(rings):
        r = radius * math.sqrt((i + 0.5) / rings)
        for x in directions:
            blocked += any(lo <= z * r * x <= hi for z, lo, hi in strips)
    return blocked / (rings * sectors)


def bc7_bytes(side):
    """One complete square mip chain, tightly packed, 16 bytes per 4x4 block."""
    size = 0
    while side >= 1:
        size += ((side + 3) // 4) ** 2 * 16
        side //= 2
    return size


def ledger(width, height, hero, scenery, surfaces, rays):
    pixels = ((width + 1) // 2) * ((height + 1) // 2)
    signals = pixels * 8 * surfaces
    textures = hero * bc7_bytes(512) + scenery * bc7_bytes(256)
    return {
        "half_extent_pixels": pixels,
        "primary_queries_if_all_half_extent_pixels_trace": pixels * rays,
        "full_extent_queries_at_same_rate": width * height * rays,
        "half_extent_rgba16f_bytes": signals,
        "bc7_bytes": textures,
        "example_subtotal_mib": (signals + textures) / MIB,
        "remaining_mib_before_other_allocations": {
            str(cap): cap - (signals + textures) / MIB for cap in (256, 512)
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name, default in (("width", 1920), ("height", 1080), ("hero", 64),
                          ("scenery", 128), ("surfaces", 4), ("rays", 4)):
        parser.add_argument("--" + name, type=int, default=default)
    args = parser.parse_args()
    if min(args.width, args.height) < 1 or min(vars(args).values()) < 0:
        parser.error("Extents must be positive. Counts must be non-negative.")
    print(json.dumps({
        "scope": "analytic targets and illustrative payloads only",
        "inputs": vars(args),
        "water_air_to_1.333": {
            "exact": {str(a): dielectric(a) for a in (0, 45, 60, 70, 80, 89, 90)},
            "current_direct": water(0.76),
            "changing_only_specular": water(math.sqrt(dielectric(0) / 0.16)),
        },
        "grey_18_percent": {
            "unit_sky": lambert_cap(0),
            "black_45_degree_cap": lambert_cap(45),
            "green_45_degree_cap_rgb": [lambert_cap(45, cap=c) for c in (0, 1, 0)],
        },
        "centre_miss_strip_coverage_100m": strip_coverage(),
        "independent_strip_coverage": {
            str(r * a): sampled_strip(r, a)
            for r, a in ((8, 32), (128, 512), (256, 512))
        },
        "solar_disc_diameter_m_on_perpendicular_plane": {
            str(z): 2 * z * math.tan(math.radians(0.53 / 2))
            for z in (2, 30, 50, 100, 300)
        },
        "resource_estimate": ledger(**vars(args)),
    }, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
