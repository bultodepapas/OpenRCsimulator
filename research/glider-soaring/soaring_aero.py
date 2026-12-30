"""Estimated conventional sailplane derivatives. See calibration/README.md for assumptions."""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "aero"))
from aileron_effectiveness import derive_effectiveness


def configure(data, *, large):
    aero = data["aero"]
    wing = data["reference"]
    area, span, chord, arp = (
        wing[k]["value"]
        for k in ("wing_area", "wing_span", "mean_chord", "aero_reference_point")
    )
    ref = (
        "SG-03 "
        + data["id"]
        + " / research/glider-soaring/soaring_aero.py and calibration/README.md"
    )

    def put(group, key, value, derived=False):
        group[key] = {
            "value": value,
            "unit": group[key]["unit"],
            "kind": "derived" if derived else "estimated",
            "source": ref,
        }

    aero["source"] = (
        ref
        + ". Design estimates pending measurements. Remaining template terms retain donor labels."
    )
    surfaces, coeff = aero["surfaces"], aero["coefficients"]
    tail, fin = surfaces["horizontal"], surfaces["vertical"]
    ar = span * span / area
    # Finite-span wing slope with a reduced effective 2D slope at model Reynolds numbers.
    section = 5.65 if large else 5.45
    efficiency = 0.79 if large else 0.81
    k = 1 / (math.pi * efficiency * ar)
    slope = section / (1 + section * k)
    wash = 2 * slope / (math.pi * ar)
    free = 3.35 if large else 3.05
    tail_slope = free * (1 - wash)
    elevator = 0.51 if large else 0.48
    put(tail, "downwash_gradient", wash, True)
    put(tail, "lift_slope", tail_slope, True)
    # The loader multiplies this effective gain by (1 - wash) for the free tail.
    put(tail, "control_effectiveness", elevator / (1 - wash), True)
    put(tail, "incidence", math.radians(-4.25 if large else -2.8), True)
    share = tail["area"]["value"] / area
    arm = (tail["position"]["value"][0] - arp[0]) / chord
    cla = slope + tail_slope * share
    clde = share * free * elevator
    # q is normalized by 2V/c. Local tail velocity uses the free slope.
    clq = 2 * share * free * arm
    # The wing acts at the reference station. Use the same static tail
    # moment and incidence through the transition to local surface loads.
    cma = -tail_slope * share * arm
    for key, value in {
        "CLa": cla,
        "Cma": cma,
        "Cm0": cma * tail["incidence"]["value"],
        "k_induced": k,
        "CLde": clde,
        "Cmde": -clde * arm,
        "CLq": clq,
        "Cmq": -clq * arm,
    }.items():
        put(coeff, key, value, True)
    # These polar coefficients describe the whole aircraft in the attached regime.
    for key, value in {
        "CL0": 0.245 if large else 0.185,
        "CD0": 0.0215 if large else 0.0235,
        "CL_minD": 0.16 if large else 0.15,
        "Clp": -0.64 if large else -0.55,
        "Clr": 0.14,
        "Cnp": -0.025,
        "Clda_left": 0.118 if large else 0.097,
        "Clda_right": -0.118 if large else -0.097,
        "Cnda_left": -0.008 if large else -0.012,
        "Cnda_right": 0.008 if large else 0.012,
    }.items():
        put(coeff, key, value)
    # Use the template Viterna estimate with this wing's aspect ratio.
    put(aero["envelope"], "CD90", 1.11 + 0.018 * ar, True)
    put(aero["envelope"], "CL_max", 1.24 if large else 1.16)
    put(aero["envelope"], "CL_min", -0.77 if large else -0.79)
    put(aero["envelope"], "stall_blend_width", 5.0)
    # The wing strips must give the same roll moment as Clda. Round so that every
    # platform writes the same bytes.
    chords = (wing["root_chord"]["value"], wing["tip_chord"]["value"])
    strip_gain = derive_effectiveness(
        area, span, cla, tail_slope * share, coeff["Clda_right"]["value"], chords
    )
    put(surfaces, "wing_aileron_effectiveness", round(strip_gain, 12), True)
    put(fin, "lift_slope", 2.35 if large else 2.4)
    put(fin, "control_effectiveness", 0.52 if large else 0.55)
    vertical = fin["lift_slope"]["value"] * fin["area"]["value"] / area
    cy = vertical * fin["control_effectiveness"]["value"]
    x, _, z = fin["position"]["value"]
    ax, az = (x - arp[0]) / span, (z - arp[2]) / span
    # Additional yaw-rate damping represents distributed wing and body drag.
    put(coeff, "Cnr", -2 * vertical * ax * ax - (0.05 if large else 0.035))
    for key, value in {
        "CYdr": cy,
        "Cndr": -cy * ax,
        "Cldr": cy * az,
        "Cnb": vertical * ax + surfaces["body_cn_beta"]["value"],
        "Clb": -vertical * az + surfaces["wing_body_cl_beta"]["value"],
        "CYb": -vertical + surfaces["body_cy_beta"]["value"],
        "CYr": 2 * vertical * ax,
    }.items():
        put(coeff, key, value, True)
