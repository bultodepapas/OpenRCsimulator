#!/usr/bin/env python3
"""Recreate the production sonic-mast coefficient/sample spot check in Python."""
import json
import math

from splash_spectra import HEIGHT_M, resolve_modes


def perturbation(seed: int, reference_speed: float, from_deg: float,
                 north: float, east: float, height: float, time: float) -> list[float]:
    direction = math.radians(from_deg)
    reference_north = -reference_speed * math.cos(direction)
    reference_east = -reference_speed * math.sin(direction)
    wind = [0.0, 0.0, 0.0]
    for _, kn, ke, kd, an, ae, cross, amp, phase0, omega in resolve_modes(seed, reference_east, reference_north):
        phase = (kn * north + ke * east + phase0 + omega * time) % math.tau
        vertical = kd * height
        fraction = min(1.0, max(0.0, vertical / math.tau))
        weight = fraction**3 * (10.0 + fraction * (-15.0 + 6.0 * fraction))
        derivative = 30 * fraction**2 * (1-fraction)**2 * kd / math.tau if 0 < fraction < 1 else 0.0
        potential = weight * math.sin(vertical)
        slope = derivative * math.sin(vertical) + weight * kd * math.cos(vertical)
        horizontal = amp * slope * math.cos(phase)
        wind[0] += ae * horizontal
        wind[1] -= an * horizontal
        wind[2] += amp * potential * cross * math.sin(phase)
    return wind


if __name__ == "__main__":
    times = (0.0, 0.1, 7.3, 119.9, 1800.0, 3599.9)
    print(json.dumps([{"time_s": t, "wind_ned_mps": perturbation(107, 3.0, 225.0, 0.0, 0.0, HEIGHT_M, t)} for t in times], indent=2))
