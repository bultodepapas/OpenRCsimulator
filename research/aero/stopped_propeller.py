"""FWU-44a: drag coefficient of a stopped propeller from NACA TR 464, scaled by solidity.

TR 464 (Hartman, 1933) measured Tc = T/(rho V2 D2) of a locked two-blade 4412
propeller against its blade angle at 0.75R (figure 12). The blade then acts as
a plate across the flow, so its drag follows blade area: the coefficient is
scaled by solidity from that propeller to the model's. This is a full-size
result carried to a small propeller, an estimate for each aircraft.
"""

from __future__ import annotations

import math

SOURCE = "NACA TR 464 fig. 12, https://ntrs.nasa.gov/citations/19930091538"
# Blade angle at 0.75R (deg), -Tc. 17 deg is the report's own drag table (94.4 lb at 100 mph, 9 ft); the rest was read
# from the printed curve to about +-0.0003.
TR464_LOCKED = ((0.0, 0.0252), (10.0, 0.0246), (17.0, 0.0228), (20.0, 0.0222), (30.0, 0.0190))
# Propeller 4412: radius and blade width (in), NACA TR 306 figure 1.
TR306_4412 = ((10.0, 6.27), (12.0, 6.54), (18.0, 7.12), (24.0, 7.25), (30.0, 7.07), (36.0, 6.45), (42.0, 5.42),
              (48.0, 4.05), (51.0, 3.31), (54.0, 0.0))


def solidity(rows, blades: int, radius: float | None = None) -> float:
    """Blade area over disc area from (radius, chord) rows in one unit."""
    radius = rows[-1][0] if radius is None else radius
    area = 0.0
    for (r0, c0), (r1, c1) in zip(rows, rows[1:]):
        area += 0.5 * (c0 + c1) * (r1 - r0)
    return blades * area / (math.pi * radius * radius)


REFERENCE_SOLIDITY = solidity(TR306_4412, 2)


def blade_angle(diameter: float, pitch: float) -> float:
    """Blade angle at 0.75R (deg) of a constant-pitch propeller; diameter and pitch in one unit."""
    return math.degrees(math.atan(pitch / (math.pi * 0.75 * diameter)))


def locked_coefficient(angle: float) -> float:
    if not TR464_LOCKED[0][0] <= angle <= TR464_LOCKED[-1][0]:
        raise ValueError(f"blade angle {angle:g} deg is outside the TR 464 rows")
    for (a0, c0), (a1, c1) in zip(TR464_LOCKED, TR464_LOCKED[1:]):
        if angle <= a1:
            return c0 + (c1 - c0) * (angle - a0) / (a1 - a0)
    raise AssertionError


def stopped_drag(sigma: float, angle: float, propellers: int = 1) -> dict:
    """The aircraft-data quantity for `propulsion.propeller.stopped_drag`. `propellers` counts equal propellers that
    share one modelled map."""
    if not (math.isfinite(sigma) and 0.0 < sigma < 0.4 and propellers >= 1):
        raise ValueError("solidity or propeller count is out of range")
    value = propellers * locked_coefficient(angle) * sigma / REFERENCE_SOLIDITY
    source = (f"FWU-44a (research/aero/stopped_propeller.py): locked-propeller drag / (rho V2 D2); {SOURCE}, "
              f"{locked_coefficient(angle):.4f} at {angle:.1f} deg blade angle at 0.75R, times solidity {sigma:.4f} / "
              f"{REFERENCE_SOLIDITY:.4f} of the tested propeller 4412 (NACA TR 306 fig. 1)")
    if propellers > 1:
        source += f", times {propellers} propellers in one map"
    return {"value": round(value, 4), "unit": "1", "kind": "estimated",
            "source": source + "; full-size data on a model propeller, not measured on this one"}
