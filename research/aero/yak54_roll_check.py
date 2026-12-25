#!/usr/bin/env python3
"""Check the fleet's roll method on a flight-tested aerobatic RC airplane: the University of Kansas 75 cc Yak-54.

Run: python3 research/aero/yak54_roll_check.py  (prints a table; writes nothing)

Jager (2008) and Leong (2008) measured this airplane's geometry and flew aileron steps with it. Leong replayed the
recorded aileron through a handbook model (AAA) and through derivatives from a vortex lattice (AVL). This script puts
the same wing through the three methods a generator can use:

    strip/strip      aileron and roll damping both from strip theory (the fleet before FWU-38)
    strip/lattice    strip aileron, lattice roll damping (the fleet after FWU-38 step 1)
    lattice/lattice  both from the lattice (FWU-38 step 3)

and prints the steady roll helix per aileron angle, d(pb/2V)/d(delta), against the flight. The lift slope cancels, except
in the small tail and drag terms, which are left out here.
"""

from __future__ import annotations

import math

import roll_damping as rd
from antisymmetric_loading import antisymmetric_factor

FT = 0.3048
SPAN, AREA, TAPER = 7.90 * FT, 10.90 * FT * FT, 0.46      # Jager table 2 = Leong table 3-1, measured on the airplane
SWEEP = -2.0                                              # deg, quarter chord, same table
AILERON_INNER = 0.197                                     # m, Jager appendix G; the aileron runs from here to the tip
HINGE = ((AILERON_INNER, 0.75), (1.0, 0.705))             # chord fraction ahead of the hinge, inner end and tip
EFFECTIVENESS = 0.8                                       # hinge gap and low Reynolds number, as in the Extra 300S generator
KAPPA = 0.9
AAA, AVL = 0.3490 / 0.3819, 0.3707 / 0.5858               # Jager table 12, Cl_da / -Cl_p
# Total bank change of Leong's three aileron steps, read from figures 5-12 to 5-14 (deg): flight, AAA model on the same input.
STEPS = ((82.0, 119.0), (46.0, 65.0), (80.0, 104.0))


def flap_tau(chord_fraction: float) -> float:
    """Thin-airfoil flap effectiveness for a flap of this chord fraction."""
    theta = math.acos(2.0 * chord_fraction - 1.0)
    return 1.0 - (theta - math.sin(theta)) / math.pi


def main() -> None:
    half = SPAN / 2.0
    root = 2.0 * AREA / (SPAN * (1.0 + TAPER))
    chords = [(0.0, root), (half, root * TAPER)]

    def onset(y: float) -> float:
        if y < AILERON_INNER:
            return 0.0
        t = (y - AILERON_INNER) / (half - AILERON_INNER)
        return flap_tau(1.0 - (HINGE[0][1] + t * (HINGE[1][1] - HINGE[0][1])))

    n = 4000
    strip = 0.0                                           # Cl per CLa for +onset on one half and -onset on the other
    for i in range(n):
        y = (i + 0.5) * half / n
        strip += 2.0 * onset(y) * (root + (root * TAPER - root) * y / half) * y * half / n
    strip /= AREA * SPAN
    damping_strip = -rd.strip_roll_damping_ratio(TAPER)
    aileron = antisymmetric_factor(SPAN, chords, onset, kappa=KAPPA, quarter_chord_sweep_deg=SWEEP)
    damping = rd.roll_damping_factor(SPAN, AREA, TAPER, SWEEP, kappa=KAPPA)
    ratios = [flight / model for flight, model in STEPS]
    flight = AAA * sum(ratios) / len(ratios)
    print(f"lattice/strip: aileron {aileron:.3f}, damping {damping:.3f}")
    print(f"flight over AAA in the three steps: {', '.join(f'{r:.2f}' for r in ratios)} -> d(pb/2V)/d(delta) {flight:.3f} "
          f"({AAA * min(ratios):.3f} to {AAA * max(ratios):.3f})")
    print(f"{'method':18}{'ideal flap':>12}{'over flight':>12}{'x 0.8':>8}{'over flight':>12}")
    for name, a, d in (("strip/strip", 1.0, 1.0), ("strip/lattice", 1.0, damping), ("lattice/lattice", aileron, damping)):
        value = strip * a / (damping_strip * d)
        print(f"{name:18}{value:12.3f}{value / flight:12.2f}{value * EFFECTIVENESS:8.3f}{value * EFFECTIVENESS / flight:12.2f}")
    print(f"{'AAA (published)':18}{AAA:12.3f}{AAA / flight:12.2f}")
    print(f"{'AVL (published)':18}{AVL:12.3f}{AVL / flight:12.2f}")


if __name__ == "__main__":
    main()
