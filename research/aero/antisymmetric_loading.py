"""Rolling moment of an antisymmetric incidence distribution from the FWU-38 kappa-Weissinger lattice.

Run: python3 research/aero/antisymmetric_loading.py  (prints a check; writes nothing)

Strip theory takes the finite wing's symmetric lift slope and multiplies it by the local incidence. An aileron
deflection or the dihedral angle in a sideslip gives the two halves opposite incidence, which induces more downwash
than the symmetric loading behind that lift slope. Strip theory therefore overstates both rolling moments, exactly as
it overstates roll damping (FWU-38, roll_damping.py). ``antisymmetric_factor`` returns lattice / strip for any
incidence shape on the same planform, so a generator that already scales Clp by ``roll_damping_factor`` can scale its
aileron and dihedral terms consistently:

    Cl = antisymmetric_factor(...) * strip integral with the generator's own CLa_w

For the shape onset(y) = y the factor equals ``roll_damping_factor``.
"""

from __future__ import annotations

import math
from collections.abc import Callable, Sequence

import roll_damping as rd

SAMPLES = 40  # midpoint samples of the onset across one panel


def antisymmetric_factor(span: float, chords: Sequence, onset: Callable[[float], float], *, kappa: float,
                         quarter_chord_sweep_deg: float = 0.0, panels_per_side: int = rd.DEFAULT_PANELS_PER_SIDE) -> float:
    """Lattice over strip rolling moment for incidence +onset(y) on the right half and -onset(y) on the left."""
    span, half, points, area = rd._planform(span, None, None, chords)
    sweep = rd._angle(quarter_chord_sweep_deg, "quarter_chord_sweep_deg", 60.0)
    lattice = rd._Lattice(span, half, points, area, sweep, 0.0, rd._kappa(kappa), rd._panels(panels_per_side))
    chord = rd._interpolator(points)
    means, strip = [], 0.0
    for y0, y1 in zip(lattice.edges, lattice.edges[1:]):
        dy = (y1 - y0) / SAMPLES
        ys = [y0 + (i + 0.5) * dy for i in range(SAMPLES)]
        values = [rd._number(onset(y), "onset", sign="any") for y in ys]
        means.append(sum(values) / SAMPLES)
        strip += sum(a * chord(y) * y for a, y in zip(values, ys)) * dy
    if strip == 0.0:
        raise ValueError("the incidence shape has no strip rolling moment")
    matrix = [[a - m for a, m in zip(direct, mirror)] for direct, mirror in zip(lattice.direct, lattice.mirror)]
    gamma = rd._solve(matrix, [-a for a in means])
    moment = 2.0 * sum(g * y * (y1 - y0) for g, y, y0, y1 in zip(gamma, lattice.mids, lattice.edges, lattice.edges[1:]))
    return moment / (lattice.lift_slope() * strip)


if __name__ == "__main__":
    planform = [(0.0, 0.7), (1.4, 0.35)]
    print("onset y      ", antisymmetric_factor(2.8, planform, lambda y: y, kappa=0.9),
          rd.roll_damping_factor(2.8, None, None, kappa=0.9, chords=planform))
    for inner, outer in ((0.0, 1.4), (0.84, 1.33), (1.0, 1.4)):
        print(f"aileron {inner}-{outer}", [round(antisymmetric_factor(2.8, planform, lambda y: float(inner <= y <= outer), kappa=0.9,
                                                                    panels_per_side=n), 4) for n in (40, 80, 160)])
