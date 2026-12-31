"""Wing roll and yaw derivatives in the body axes that the aircraft contract uses (FWU-48).

Run: python3 research/aero/wing_axes.py  (prints the check against published charts; writes nothing)

``Aero._global_loads`` multiplies the roll and yaw coefficients by body rates and adds the moments in body axes. Wing
theory gives them in stability axes, where x points into the wind. The two differ by the angle of attack. At 4 degrees
that moves ``Cnp`` by about 0.03, as much as the coefficient itself, because the large roll damping leaks into yaw.

The wing also pays for uneven lift with uneven induced drag. ``induced_yaw`` takes that from the FWU-38 lattice, for a
steady roll and for an aileron deflection:

    Cnp  = cnp_per_cl * CL              (the usual -CL/8 is only the tilted-lift half)
    Cnda = -adverse_yaw * CL * Clda     (the DATCOM factor K; the old 2K = 0.30 counted it twice)

Conventions: body x forward, y right, z down. Positive roll drops the right wing, positive yaw swings the nose right.
An aileron deflection is positive trailing edge down, so the right one has a negative ``Clda``. Rates are ``pb/2V`` and
``rb/2V``. Pass only what the wing and the stabiliser produce: lifting surfaces whose force turns with the wind. Fin and
fuselage terms are built from body-axis arms and are added afterwards.
"""

from __future__ import annotations

import math
from collections.abc import Callable, Sequence
from typing import NamedTuple

import roll_damping as rd

SAMPLES = 40  # midpoint samples of the onset across one panel


class InducedYaw(NamedTuple):
    cnp_per_cl: float   # stability-axis Cnp per unit lift coefficient, negative
    adverse_yaw: float  # -Cnda / (CL * Clda), positive


def level_angle(cl: float, cl0: float, cla: float) -> float:
    """Body angle of attack (rad) at which the airplane carries ``cl``."""
    return (cl - cl0) / cla


def induced_yaw(span: float, chords: Sequence, aileron: Callable[[float], float], *, kappa: float,
                quarter_chord_sweep_deg: float = 0.0, panels_per_side: int = rd.DEFAULT_PANELS_PER_SIDE) -> InducedYaw:
    """Yaw of the tilted lift and the induced drag, linear in the symmetric loading.

    ``aileron(y)`` is the incidence shape on the right half, with the opposite sign on the left; its size cancels.
    Downwash at the lifting line is half the far-wake value. Sweep shapes the loading but not that downwash.
    """
    span, half, points, area = rd._planform(span, None, None, chords)
    sweep = rd._angle(quarter_chord_sweep_deg, "quarter_chord_sweep_deg", 60.0)
    lattice = rd._Lattice(span, half, points, area, sweep, 0.0, rd._kappa(kappa), rd._panels(panels_per_side))
    edges, mids = lattice.edges, lattice.mids
    widths = [b - a for a, b in zip(edges, edges[1:])]

    def circulation(onset, mirror):
        matrix = [[a + mirror * m for a, m in zip(direct, image)] for direct, image in zip(lattice.direct, lattice.mirror)]
        return rd._solve(matrix, [-value for value in onset])

    def downwash(gamma, mirror):
        return [sum(g * (1/(y-a) - 1/(y-b) + mirror * (1/(y+b) - 1/(y+a))) for g, a, b in zip(gamma, edges, edges[1:]))
                / (4 * math.pi) for y in mids]

    def moment(values):
        return sum(v * y * w for v, y, w in zip(values, mids, widths))

    shape = [sum(rd._number(aileron(a + (i + 0.5) * w / SAMPLES), "aileron", sign="any") for i in range(SAMPLES)) / SAMPLES
             for a, w in zip(edges, widths)]
    if not any(shape):
        raise ValueError("the aileron shape is zero everywhere")
    level = circulation([1.0] * len(mids), 1.0)
    level_wash = downwash(level, 1.0)
    lift = sum(g * w for g, w in zip(level, widths))

    def induced_moment(gamma):
        wash = downwash(gamma, -1.0)
        return moment([g * w0 + g0 * w for g, g0, w0, w in zip(gamma, level, level_wash, wash)])

    # Unit angle of attack throughout; the lift coefficient is 4 * lift / area, so the ratios below are per unit CL.
    roll = circulation([2.0 * y / span for y in mids], -1.0)
    tilt = moment([g * 2.0 * y / span for g, y in zip(level, mids)])
    cnp_per_cl = (induced_moment(roll) - tilt) / (lift * span)
    deflected = circulation(shape, -1.0)
    return InducedYaw(cnp_per_cl, area * induced_moment(deflected) / (4.0 * lift * moment(deflected)))


def rates_in_body_axes(alpha: float, *, clp: float, clr: float, cnp: float, cnr: float) -> tuple[float, float, float, float]:
    """Turn (Clp, Clr, Cnp, Cnr) from stability to body axes. Rates and moments both turn by ``alpha`` (rad)."""
    s, c = math.sin(alpha), math.cos(alpha)
    return (clp*c*c - (clr+cnp)*s*c + cnr*s*s,
            clr*c*c + (clp-cnr)*s*c - cnp*s*s,
            cnp*c*c + (clp-cnr)*s*c - clr*s*s,
            cnr*c*c + (clr+cnp)*s*c + clp*s*s)


def moments_in_body_axes(alpha: float, *, roll: float, yaw: float) -> tuple[float, float]:
    """Turn one (roll, yaw) moment pair from stability to body axes."""
    s, c = math.sin(alpha), math.cos(alpha)
    return roll*c - yaw*s, yaw*c + roll*s


def wing_rates(alpha: float, cl: float, factors: InducedYaw, *, clp: float, cnr: float) -> tuple[float, float, float, float]:
    """Body-axis (Clp, Clr, Cnp, Cnr) of the wing at lift coefficient ``cl``: lattice ``clp``, CL/4 and the lattice yaw."""
    return rates_in_body_axes(alpha, clp=clp, clr=cl/4, cnp=factors.cnp_per_cl*cl, cnr=cnr)


def aileron_moments(alpha: float, cl: float, factors: InducedYaw, *, clda: float) -> tuple[float, float]:
    """Body-axis (Clda, Cnda) of one aileron from its stability-axis roll derivative."""
    return moments_in_body_axes(alpha, roll=clda, yaw=-factors.adverse_yaw*cl*clda)


# NASA TN D-6800 (Wolowicz and Yancey 1972), read by eye: fig. 4.4.2-1 (K, ailerons from 0.6 of the half span to the tip,
# taper 0.5) and fig. 6.4.1-1 (Cnp/CL, taper 0.5).
CHART_K = {4: .260, 6: .182, 8: .137}
CHART_CNP = {4: -.039, 6: -.053, 8: -.063, 10: -.070}


def tapered(aspect_ratio: float, taper: float, span: float = 2.0) -> list[tuple[float, float]]:
    root = 2.0 * span / aspect_ratio / (1.0 + taper)
    return [(0.0, root), (span / 2.0, taper * root)]


if __name__ == "__main__":
    print("AR   K lattice / chart    Cnp/CL lattice / chart   (taper 0.5, aileron 0.6 to 1.0)")
    for ar in sorted(CHART_CNP):
        got = induced_yaw(2.0, tapered(ar, 0.5), lambda y: float(y >= 0.6), kappa=1.0)
        print(f"{ar:2d}   {got.adverse_yaw:.3f} / {CHART_K.get(ar, float('nan')):.3f}        {got.cnp_per_cl:.4f} / {CHART_CNP[ar]:.3f}")
