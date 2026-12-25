"""Fit the `quadratic-advance-v1` rotor law (app/physics/multirotor/rotor.gd) to measured propellers.

x = J_axial / J0 and y = J_in-plane / J0, both from J = V / (n D):
  climb and edgewise   T / T0 = 1 - a x - (1 - a) x^2 + c y^2        Q / Q0 = 1 + p x + q x^2
  descent              T / T0 = 1 - d S(s) + 0.7 z^2 / (z + 0.4) + min(0.28 s t, 0.3) + c y^2
with s and t the descent and in-plane speeds over the hover inflow speed, S = 3 s^2 - 2 s^3 up to s = 1, z = s - 1.

nasa-tm-20210014010-points.csv holds 375 points read from the vector markers of figures 44 and 47 of NASA
TM-20210014010 (16x8 three-blade, public domain; 0 deg climbs along the axis, 180 deg descends). UIUC points come from
propeller_speed_loss.py. Needs numpy.

python3 research/drone-racing/propeller_advance.py
"""
import csv
import math
from pathlib import Path

import numpy as np

import propeller_speed_loss as uiuc

POINTS = Path(__file__).with_name("nasa-tm-20210014010-points.csv")
PITCH_WEIGHT = (4.6 / 5.1 - 0.75) / (0.984 - 0.75)  # the F5146 between the two UIUC propellers


def nasa():
    with POINTS.open() as file:
        rows = np.array([[float(v) for v in row.values()] for row in csv.DictReader(file)])
    angle = np.radians(rows[:, 0])
    return rows[:, 1] * np.cos(angle), rows[:, 1] * np.sin(angle), rows[:, 2], rows[:, 3], rows[:, 0]


def shape(columns, value):
    """Least squares value = v0 (1 + sum k_i column_i): (v0, k, residual / v0)."""
    matrix = np.column_stack([np.ones(len(value)), *columns])
    fit = np.linalg.lstsq(matrix, value, rcond=None)[0]
    return fit[0], fit[1:] / fit[0], (matrix @ fit - value) / fit[0]


def zero_and_slope(linear, square):
    zero = (-linear - math.sqrt(linear * linear - 4 * square)) / (2 * square)
    return zero, -linear * zero


def rms(error):
    return float(np.sqrt(np.mean(np.square(error))))


def fit_nasa():
    axial, plane, thrust, torque, angle = nasa()
    climb = angle <= 90
    ct0, k, error = shape((axial[climb], axial[climb] ** 2, plane[climb] ** 2), thrust[climb])
    j0, slope = zero_and_slope(k[0], k[1])
    cq0, m, torque_error = shape((axial[climb], axial[climb] ** 2, plane[climb] ** 2), torque[climb])
    law = {"j0": j0, "slope": slope, "cross": k[2] * j0 * j0, "p": m[0] * j0, "q": m[1] * j0 * j0, "loss": 0.10}
    inflow = math.sqrt(2 * ct0 / math.pi)
    down = descent(-axial[~climb] / inflow, plane[~climb] / inflow, plane[~climb] / j0, law) - thrust[~climb] / ct0
    return law, ct0, cq0, {"thrust": rms(error), "torque": rms(torque_error), "descent": rms(down)}


def descent(s, t, y, law):
    entry, past = np.minimum(s, 1), np.maximum(s - 1, 0)
    return (1 - law["loss"] * entry ** 2 * (3 - 2 * entry) + 0.7 * past ** 2 / (past + 0.4)
            + np.minimum(0.28 * s * t, 0.3) + law["cross"] * np.minimum(y, 1) ** 2)


def fit_uiuc(table):
    """The static row is measured in another run, so it stays fixed at 1."""
    j, ct, cp = np.array(table).T
    keep = (j > 0) & (ct > -0.001)
    j, ct, cp = j[keep], ct[keep] / ct[0], cp[keep] / cp[0]
    matrix = np.column_stack([j, j * j])
    k = np.linalg.lstsq(matrix, ct - 1, rcond=None)[0]
    m = np.linalg.lstsq(matrix, cp - 1, rcond=None)[0]
    j0, slope = zero_and_slope(*k)
    return {"j0": j0, "slope": slope, "p": m[0] * j0, "q": m[1] * j0 * j0}, {
        "thrust": rms(matrix @ k + 1 - ct), "torque": rms(matrix @ m + 1 - cp)}


def main():
    law, ct0, _, errors = fit_nasa()
    print("NASA 16x8 three-blade  " + "  ".join(f"{k} {v:.3f}" for k, v in law.items()) + f"  static CT {ct0:.4f}")
    print("   rms over static: " + ", ".join(f"{k} {v:.3f}" for k, v in errors.items()))
    fits = []
    for name, table in (("5x3.75 three-blade", uiuc.THREE_BLADE_375), ("5x4.92 two-blade", uiuc.TWO_BLADE_492)):
        fit, error = fit_uiuc(table)
        fits.append(fit)
        print(f"UIUC {name:18s}" + "  ".join(f"{k} {v:.3f}" for k, v in fit.items())
              + "   rms: " + ", ".join(f"{k} {v:.3f}" for k, v in error.items()))
    low, high = fits
    print("F5146 by pitch         " + "  ".join(f"{k} {low[k] + (high[k] - low[k]) * PITCH_WEIGHT:.3f}" for k in low))


if __name__ == "__main__":
    main()
