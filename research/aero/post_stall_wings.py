"""Measured whole-wing lift and drag up to 90 degrees against the production flat-plate law.

Two wind tunnels, both near the Reynolds number of the models:
- NACA Report 317 (Knight, Wenzinger 1929), Re 151,000-153,000, aspect ratio 6: tables VI, XV, XVI and XXIX;
- TU Delft (Ma, Smeur, de Croon 2021), open data set 10.4121/16620226 (CC0): one MH32 wing with a winglet,
  span 1 m, chord 0.225 m, no propeller, no flap, 13.5 m/s.
The production law past the stall is cl = CD90 sin(2a) / 2 and cd = CD0 + CD90 sin(a)^2 (app/physics/aero.gd).

    python3 research/aero/post_stall_wings.py
    python3 -I research/aero/post_stall_wings.py --reduce "<folder that holds Dataset/ and mat/>"
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path

# Angle of attack (deg): (CD, CL).
CLARK_Y = {-6: (0.021, -0.019), -3: (0.017, 0.176), 0: (0.021, 0.398), 3: (0.034, 0.614), 6: (0.050, 0.813),
           15: (0.149, 1.172), 30: (0.552, 0.874), 45: (0.808, 0.769), 60: (1.090, 0.608), 75: (1.290, 0.321),
           90: (1.360, -0.017)}
# Two such wings one chord apart, both areas as reference: no stagger, and the upper wing 25 % of the chord forward.
BIPLANE = {-6: (0.025, -0.017), -3: (0.025, 0.154), 0: (0.029, 0.335), 3: (0.042, 0.523), 6: (0.059, 0.689),
           16: (0.145, 1.135), 30: (0.505, 0.786), 45: (0.726, 0.657), 60: (0.773, 0.400), 75: (0.634, 0.145),
           90: (0.664, -0.032)}
BIPLANE_STAGGERED = {-6: (0.021, 0.027), -3: (0.023, 0.167), 0: (0.028, 0.356), 3: (0.047, 0.542), 6: (0.059, 0.725),
                     16: (0.157, 1.156), 30: (0.526, 0.837), 45: (0.819, 0.764), 60: (0.995, 0.525),
                     75: (0.877, 0.190), 90: (0.677, -0.031)}
# Flat plate, 5 by 30 in, corrected for blocking by the report.
FLAT_PLATE = {20: (0.341, 0.954), 30: (0.540, 0.915), 45: (0.841, 0.819), 60: (1.113, 0.643), 75: (1.331, 0.366),
              90: (1.400, 0.024)}
# Printed by --reduce.
DELFT = {20: (0.35, 0.91), 30: (0.55, 0.83), 45: (0.89, 0.83), 60: (1.19, 0.66), 75: (1.39, 0.44), 90: (1.49, 0.14)}


def law(angle: float, cd90: float = 1.2, cd0: float = 0.03) -> tuple[float, float]:
    """(CD, CL) of the fully separated production law."""
    a = math.radians(angle)
    return cd0 + cd90 * math.sin(a) ** 2, 0.5 * cd90 * math.sin(2.0 * a)


def resultant(pair: tuple[float, float]) -> float:
    return math.hypot(*pair)


def lift_slope(table: dict) -> float:
    """Least-squares lift slope from -6 to 6 degrees, per radian."""
    rows = [(math.radians(a), table[a][1]) for a in (-6, -3, 0, 3, 6)]
    ma = sum(a for a, _ in rows) / len(rows)
    mc = sum(c for _, c in rows) / len(rows)
    return sum((a - ma) * (c - mc) for a, c in rows) / sum((a - ma) ** 2 for a, _ in rows)


def reduce_delft(folder: Path) -> dict:
    """Repeat the authors' reduction (auxifun/thro070.m) on the clean wing, averaged over 2 degrees."""
    import numpy as np
    from scipy.io import loadmat
    fixture = loadmat(folder / "mat/calithro70.mat")
    data = np.loadtxt(folder / "Dataset/0thro0flap.txt")
    alpha, speed = data[:, 13], data[:, 11]
    rho = 1.293 * data[:, 9] / 101325.0 * 273.15 / (data[:, 8] + 273.15)
    order = np.argsort(fixture["alpha0"].ravel())
    table = {}
    for angle in DELFT:
        rows = (speed > 13.0) & (speed < 14.5) & (abs(alpha - angle) < 1.0)
        x, y = (data[rows, i] - data[:121, i].mean()
                - np.interp(alpha[rows], fixture["alpha0"].ravel()[order], fixture[f"Fac{i}"].ravel()[order])
                for i in (1, 2))
        a, load = np.radians(alpha[rows]), 0.5 * rho[rows] * speed[rows] ** 2 * 0.225
        table[angle] = (round(float(np.mean((np.cos(a) * x - np.sin(a) * y) / load)), 2),
                        round(float(np.mean((-np.sin(a) * x - np.cos(a) * y) / load)), 2))
    return table


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--reduce", type=Path)
    options = parser.parse_args()
    if options.reduce:
        print(reduce_delft(options.reduce))
        return
    print("Resultant force coefficient\nangle   law  Clark Y  plate  Delft  biplane  staggered")
    for angle in (30, 45, 60, 75, 90):
        print(f"{angle:5d} " + " ".join(f"{resultant(t):6.2f}" for t in (
            law(angle), CLARK_Y[angle], FLAT_PLATE[angle], DELFT[angle], BIPLANE[angle], BIPLANE_STAGGERED[angle])))
    one = lift_slope(CLARK_Y)
    print(f"Lift slope: one wing {one:.2f}/rad; biplane x{lift_slope(BIPLANE) / one:.3f}, "
          f"staggered x{lift_slope(BIPLANE_STAGGERED) / one:.3f}")


if __name__ == "__main__":
    main()
