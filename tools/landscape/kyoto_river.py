"""Write the adapted Kamo reach's OpenRC terrain rings in the Pontochō frame."""

import argparse
import json
from pathlib import Path


# GSI seamless aerial imagery at 35.00515 N, 135.7722 E. Each interpreted
# cross-section is [geographic north, west shore easting, east shore easting]
# in metres. The two outer crossings conceal the ends of the modeled reach.
SECTIONS = [
    (-323, -142, -94), (-290, -124, -80), (-245, -109, -66),
    (-206, -96, -53), (-175, -87, -44), (-145, -82, -40),
    (-113, -77, -39), (-79, -73, -37), (-48, -70, -31),
    (-15, -65, -29), (21, -61, -28), (53, -61, -28),
    (64, -59, -22), (91, -57, -20), (134, -57, -18),
    (178, -56, -16), (243, -55, -15), (306, -54, -14),
    (351, -55, -16), (387, -57, -20), (432, -59, -22),
    (474, -61, -25), (528, -64, -28), (575, -65, -31),
    (621, -66, -30), (656, -67, -28),
]


def build():
    # NED north points towards geographic west; NED east points north.
    origin_north = 46
    west = [[-west_z - origin_north, x] for x, west_z, _ in SECTIONS]
    east = [[-east_z - origin_north, x] for x, _, east_z in reversed(SECTIONS)]
    bank_west = [[n + 3.2, e] for n, e in west]
    bank_east = [[n - 2.8, e] for n, e in east]
    for ring, start, end in [(bank_west, -3, 3), (bank_east, 3, -3)]:
        ring[0][1] += start
        ring[-1][1] += end
    return {
        "format": "openrc-lake v1", "id": "kamo",
        "origin": {"north_m": origin_north, "east_m": 0.0},
        "water_level_down_m": 1.25,
        "shoreline_offsets_ne_m": west + east, "bank_offsets_ne_m": bank_west + bank_east,
        "bed_profile": [{"inset_m": 0.0, "depth_m": 0.0},
                        {"inset_m": 4.0, "depth_m": 0.45},
                        {"inset_m": 14.0, "depth_m": 1.2}],
        "waves": {"max_amplitude_m": 0.04, "min_wavelength_m": 2.0, "max_wavelength_m": 12.0,
                  "min_period_s": 0.6, "max_period_s": 8.0, "shore_fade_m": 3.0,
                  "components": [
                      {"amplitude_m": 0.024, "wavelength_m": 6.2, "period_s": 3.0,
                       "heading_rad": -1.48, "phase_rad": 0.0},
                      {"amplitude_m": 0.012, "wavelength_m": 3.1, "period_s": 1.8,
                       "heading_rad": -0.88, "phase_rad": 1.3}]},
        "source": "Kamo reach interpreted from Geospatial Information Authority of Japan seamless aerial photographs. Adapted water level, banks and bed are estimates.",
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    path = parser.parse_args().output
    path.write_text(json.dumps(build(), indent=2) + "\n", encoding="utf-8", newline="\n")
