"""Estimated conventional sailplane derivatives. See calibration/README.md for assumptions."""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "aero"))
from aileron_effectiveness import derive_effectiveness
from wing_axes import aileron_moments, induced_yaw, level_angle, wing_rates


def configure(data, *, large, aileron):
    """``aileron`` is the (inner, outer) station of the right aileron in metres."""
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
        "Clda_left": 0.118 if large else 0.097,
        "Clda_right": -0.118 if large else -0.097,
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
    # FWU-48: the wing's yaw terms come from its lattice in stability axes and are turned to
    # body axes. Clp and Clda above are a typed pair for the whole airplane.
    (speed,) = data["start"].values()
    mass = math.fsum(i["mass"]["value"] for i in data["inventory"])
    lift = mass * 9.80665 / (0.5 * 1.225 * speed["value"] ** 2 * area)
    angle = level_angle(lift, coeff["CL0"]["value"], cla)
    inner, outer = aileron
    factors = induced_yaw(
        span,
        [(0.0, chords[0]), (span / 2, chords[1])],
        lambda y: float(inner <= y <= outer),
        kappa=0.9,
    )
    _, wing_clr, wing_cnp, wing_cnr = wing_rates(
        angle, lift, factors, clp=coeff["Clp"]["value"], cnr=-coeff["CD0"]["value"] / 4
    )
    _, yaw = aileron_moments(angle, lift, factors, clda=coeff["Clda_right"]["value"])
    # The fin turns about the CG. Its moments are stored about the reference point.
    cg = data["balance"]["plan_cg"]["value"]
    gx, gz = (x - cg[0]) / span, (z - cg[2]) / span
    dx, dz = (cg[0] - arp[0]) / span, (cg[2] - arp[2]) / span
    cross = 2 * vertical * gx * gz
    cyp, cyr = -2 * vertical * gz, 2 * vertical * gx
    # Rounded, like the strip gain, so that every platform writes the same bytes.
    for key, value in {
        "CYp": cyp,
        "Clr": wing_clr + cross + dz * cyr,
        "Cnp": wing_cnp + cross - dx * cyp,
        "Cnr": wing_cnr - 2 * vertical * gx * gx - dx * cyr,
        "Cnda_right": yaw,
        "Cnda_left": -yaw,
        "CYdr": cy,
        "Cndr": -cy * ax,
        "Cldr": cy * az,
        "Cnb": vertical * ax + surfaces["body_cn_beta"]["value"],
        "Clb": -vertical * az + surfaces["wing_body_cl_beta"]["value"],
        "CYb": -vertical + surfaces["body_cy_beta"]["value"],
        "CYr": cyr,
    }.items():
        put(coeff, key, round(value, 12), True)
