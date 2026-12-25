"""Our fin law applied to the 1/40 scale Akron, against the tunnel (NACA Report 432, tables I, II-c and III-c).

python3 research/rc-airship/akron_tail.py
"""
import json
import math
from pathlib import Path

BLIMP = Path(__file__).resolve().parents[2] / "app/data/airships/rc-blimp-5m.json"
ANGLES = (3, 6, 9, 12, 15, 18, 20)
# Pitching moment about the center of buoyancy over q * volume, elevator neutral, q = 25.6 lb/ft^2.
BARE = (0.078, 0.150, 0.212, 0.260, 0.307, 0.348, 0.377)
MARK_I = (0.050, 0.082, 0.100, 0.105, 0.088, 0.063, 0.043)
MARK_II = (0.043, 0.073, 0.087, 0.084, 0.070, 0.050, 0.035)

VOLUME = 115.0  # ft^3
TAIL_AREA = 5.074  # ft^2, both horizontal Mark I fins
SPAN = 11.663 / 12  # ft, one exposed fin at the elevator
TIP_RADIUS = 20.669 / 12  # ft, from the hull axis
TAIL_ARM = 7.7  # ft, center of buoyancy to the fin centroid scaled from figure 2 (+-0.3)


def slope(aspect: float) -> float:
    """Lift slope of an isolated low-aspect-ratio plate, as airship_data.gd computes it."""
    return math.tau * aspect / (2 + math.sqrt(aspect * aspect + 4))


def fin_normal(angle_deg: float, aspect: float, scale: float, crossflow: float) -> float:
    s, c = math.sin(math.radians(angle_deg)), math.cos(math.radians(angle_deg))
    return scale * slope(aspect) * s * c + crossflow * s * abs(s)


def akron_aspect() -> float:
    return 2 * SPAN**2 / (TAIL_AREA / 2)


def measured_normal(index: int) -> float:
    """Restoring moment that the Mark I tail added, as a normal coefficient on its own area."""
    return (BARE[index] - MARK_I[index]) * VOLUME / (TAIL_AREA * TAIL_ARM)


def main() -> None:
    fin = json.loads(BLIMP.read_text())["fins"][0]
    scale, crossflow = fin["lift_slope_scale"]["value"], fin["crossflow_drag_coefficient"]["value"]
    print("angle  measured  our law  measured/ours")
    for i, angle in enumerate(ANGLES):
        ours = fin_normal(angle, akron_aspect(), scale, crossflow)
        print(f"{angle:5d}  {measured_normal(i):8.3f}  {ours:7.3f}  {measured_normal(i) / ours:13.2f}")
    root = (TIP_RADIUS - SPAN, TIP_RADIUS - 0.35)
    print("slender-body gain of a fin on a hull, (1 + r/s)^2:",
          " to ".join(f"{(1 + r / TIP_RADIUS) ** 2:.1f}" for r in root))


if __name__ == "__main__":
    main()
