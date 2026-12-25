"""How strong should airship fins be? Slender-body theory for fins on a hull, checked on both Akron tails, then applied
to the 5 m blimp. Result: docs/research/rc-airship/fin-strength-trial-2026-12-25.md.

python3 research/rc-airship/fin_strength.py
"""
import json
import math
from pathlib import Path

import akron_tables as ak

ROOT = Path(__file__).resolve().parents[2]
BLIMP = ROOT / "app/data/airships/rc-blimp-5m.json"
TODAY = 0.85  # lift_slope_scale before the trial
CROSSFLOW = 1.15  # the blimp's crossflow_drag_coefficient
TE_X = -2.126  # m, fin trailing edge at the root (assets/aircraft/rc-blimp-5m/geometry.json, te_point_m)


# --- theory ------------------------------------------------------------------------------------

def slope(aspect):
    """Helmbold lift slope, as airship_data.gd computes it."""
    return math.tau * aspect / (2 + math.sqrt(aspect * aspect + 4))


def carry_incidence(k):
    """Fins plus the hull load they cause, over isolated fins: K_W(B) + K_B(W) of NACA 1307. k = r/s."""
    return (1 + k) ** 2


def carry_deflection(k):
    """The same for a deflected control: k_W(B) + k_B(W), which slender-body theory makes equal to K_W(B)."""
    if k <= 0:
        return 1.0
    a = (1 + k**4) * (0.5 * math.atan(0.5 * (1 / k - k)) + math.pi / 4)
    return 2 / math.pi / (1 - k) ** 2 * (a - k * k * ((1 / k - k) + 2 * math.atan(k)))


def potential_area(n, tip, root):
    """Force per q and per radian that n equal fins (n > 2) add to a closed hull. The hull circle and its fins map to a
    circle of radius c with c^(n/2) = (s^(n/2) + r^n / s^(n/2)) / 2; the added cross-flow mass is 2 pi rho (c^2 - r^2).
    A pair of fins, or a cruciform, gives 2 pi (s - r)^2 (1 + r/s)^2."""
    h = n / 2
    c = ((tip**h + root**n / tip**h) / 2) ** (1 / h)
    return 4 * math.pi * (c * c - root * root)


def length_factor(aspect):
    """Helmbold over the slender limit pi A / 2."""
    return 4 / (2 + math.sqrt(aspect * aspect + 4))


def crossflow_gain(root, tip):
    """Mean of (1 + r^2/y^2)^2 on the exposed span: the hull speeds up the cross flow that its fins meet."""
    f = lambda y: y - 2 * root**2 / y - root**4 / (3 * y**3)
    return (f(tip) - f(root)) / (tip - root)


# --- tunnel ------------------------------------------------------------------------------------

def lift_fit(rows):
    """Least squares y = a sin cos + b sin|sin| + c."""
    m = [[0.0] * 4 for _ in range(3)]
    for angle, y in rows:
        s, c = math.sin(math.radians(angle)), math.cos(math.radians(angle))
        v = (s * c, s * abs(s), 1.0)
        for i in range(3):
            for j in range(3):
                m[i][j] += v[i] * v[j]
            m[i][3] += v[i] * y
    for i in range(3):
        for k in range(3):
            if k != i:
                f = m[k][i] / m[i][i]
                m[k] = [p - f * q for p, q in zip(m[k], m[i])]
    return tuple(m[i][3] / m[i][i] for i in range(3))


def measured_neutral(mark):
    """[(pitch, normal force / q, restoring moment / q)] that a tail adds to the bare hull, elevator neutral."""
    out = []
    drag0 = ak.DRAG[mark][1] - ak.BARE_DRAG[1]  # the tail's own drag at zero pitch stays out of the normal force
    for j, pitch in enumerate(ak.PITCH):
        a = math.radians(pitch)
        lift = ak.LIFT[mark][4][j] - ak.BARE_LIFT[j]
        drag = ak.DRAG[mark][j] - ak.BARE_DRAG[j] - drag0
        force = (lift * math.cos(a) + drag * math.sin(a)) * ak.VOLUME ** (2 / 3)
        out.append((pitch, force, (ak.BARE_MOMENT[j] - ak.MOMENT[mark][4][j]) * ak.VOLUME))
    return out


def akron(mark):
    """Geometry, potential slope and measured slopes of one tail, in feet and radians."""
    f = ak.FINS[mark]
    te = f["hinge"] + f["aft"]
    root = ak.radius(te)
    span = f["tip"] - root
    aspect = 2 * span * span / (f["area"] / 2)
    rows = measured_neutral(mark)
    force = lift_fit([(p, n) for p, n, _ in rows])
    moment = lift_fit([(p, m) for p, _, m in rows])
    arm = sum(m for p, _, m in rows if p >= 9) / sum(n for p, n, _ in rows if p >= 9)
    # Elevator: central difference over +-10 degrees at the smallest pitch angles.
    cols = range(4)
    step = math.radians(20) * len(cols)
    lift_d = sum(ak.LIFT[mark][6][j] - ak.LIFT[mark][2][j] for j in cols) * ak.VOLUME ** (2 / 3) / step
    moment_d = -sum(ak.MOMENT[mark][6][j] - ak.MOMENT[mark][2][j] for j in cols) * ak.VOLUME / step
    potential = potential_area(4, f["tip"], root) * length_factor(aspect)
    return {"ratio": root / f["tip"], "aspect": aspect, "potential": potential, "force": force, "moment": moment,
        "arm": arm, "tau": math.sqrt(f["elevator"] / f["area"]), "lift_d": lift_d, "moment_d": moment_d,
        "kept": force[0] / potential, "area": f["area"],
        "gain": crossflow_gain(ak.radius(f["hinge"] - 1.0), f["tip"])}


def candidate(tail, pitch, delta, kept, vortex, crossflow=CROSSFLOW):
    """Normal force / q of a tail with the game's law shape: one linear slope, a flap that shifts the angle,
    plate crossflow and the optional vortex term, which fades to nothing side-on."""
    a = math.radians(pitch) + tail["tau"] * math.radians(delta)
    s, c = math.sin(a), math.cos(a)
    # The vortex rolls up from the fin's leading and side edges, so it follows the fin's own angle, not the flap's.
    s0, c0 = math.sin(math.radians(pitch)), math.cos(math.radians(pitch))
    return kept * tail["potential"] * s * c + tail["area"] * (crossflow * s * abs(s) + vortex * c0 * c0 * s0 * abs(s0))


def score(mark, tail, kept, vortex, neutral):
    """RMS error of moment and lift coefficient over the tunnel table, and the RMS of the tail's own moment."""
    e_m = e_l = size = 0.0
    n = 0
    for i, delta in enumerate(ak.ELEVATOR):
        if neutral != (delta == 0):
            continue
        for j, pitch in enumerate(ak.PITCH):
            force = candidate(tail, pitch, delta, kept, vortex)
            moment = (ak.BARE_MOMENT[j] - ak.MOMENT[mark][i][j]) - force * tail["arm"] / ak.VOLUME
            lift = (ak.LIFT[mark][i][j] - ak.BARE_LIFT[j]) - force * math.cos(math.radians(pitch)) / ak.VOLUME ** (2 / 3)
            e_m += moment**2
            e_l += lift**2
            size += (ak.BARE_MOMENT[j] - ak.MOMENT[mark][i][j]) ** 2
            n += 1
    return math.sqrt(e_m / n), math.sqrt(e_l / n), math.sqrt(size / n)


def best(tails, with_vortex):
    """Loss factor and vortex coefficient with the smallest moment error over the given tails (grid search)."""
    found = None
    for i in range(30, 161, 2):
        for k in range(0, 61 if with_vortex else 1, 2):
            kept, vortex = i / 100, k / 10
            total = sum(score(m, t, kept, vortex, flag)[0] ** 2 for m, t in tails.items() for flag in (True, False))
            if found is None or total < found[0]:
                found = (total, kept, vortex)
    return found[1:]


# --- blimp -------------------------------------------------------------------------------------

def blimp():
    data = json.loads(BLIMP.read_text())
    fin = data["fins"][0]
    profile = data["envelope"]["radius_profile"]["value"]

    def radius(x):
        for (xa, ra), (xb, rb) in zip(profile, profile[1:]):
            if xb <= x <= xa:
                return ra + (rb - ra) * (xa - x) / (xa - xb)
        raise ValueError(x)

    area = fin["area_fixed"]["value"] + fin["area_moving"]["value"]
    centroid = fin["centroid"]["value"][0]
    tip = radius(centroid) + fin["span"]["value"]
    root = radius(TE_X)
    aspect = 2 * (tip - root) ** 2 / area
    law_aspect = 2 * fin["span"]["value"] ** 2 / area
    return {"area": area, "tip": tip, "root": root, "ratio": root / tip, "aspect": aspect,
        "drag": data["hull_aero"]["axial_drag_coefficient"]["value"], "volume": data["envelope"]["volume"]["value"],
        "potential": potential_area(3, tip, root) * length_factor(aspect),
        "pair_rule": 0.75 * potential_area(4, tip, root) * length_factor(aspect),
        "law": 1.5 * area * slope(law_aspect), "tau": math.sqrt(fin["area_moving"]["value"] / area),
        "gain": crossflow_gain(radius(centroid), tip), "chord": fin["mean_chord"]["value"],
        "arm": data["envelope"]["centroid"]["value"][0] - centroid}


# --- checks ------------------------------------------------------------------------------------

# NACA 604 table VIII, elevator neutral: pressure force on one fin over q, ft^2, at corrected pitch angles.
FIN_PITCH = (11.6, 17.0, 22.5, 28.1, 33.9)
FIN_FORCE = {"Mark II": (.84, 1.42, 1.96, 2.60, 2.37), "fin 3": (.87, 1.31, 1.96, 2.01, 2.80), "fin 4": (.77, 1.25, 1.71, 2.14, 2.32)}


def load_shift(tails):
    """How far ahead of the fin's area centroid the tail force acts, in mean chords, averaged over both tails."""
    return sum((ak.FINS[m]["centroid"] - t["arm"]) / ak.FINS[m]["chord"] for m, t in tails.items()) / len(tails)


def recommend(tails, b, kept, vortex):
    """lift_slope_scale and vortex_lift_coefficient that give the blimp's fins the Akron's turning moment. The game puts
    the force at the fin centroid, so both shrink with the arm; the vortex also follows the hull's crossflow gain."""
    arm = 1 - load_shift(tails) * b["chord"] / b["arm"]
    gain = b["gain"] / (sum(t["gain"] for t in tails.values()) / len(tails))
    return arm * kept * b["potential"] / b["law"], arm * gain * vortex


def growth(kept, vortex):
    """Force of the Mark II tail at the angles of NACA 604 over its force at 11.6 degrees."""
    tail = akron("Mark II")
    values = [candidate(tail, p, 0, kept, vortex) for p in FIN_PITCH]
    return [v / values[0] for v in values]


def layer_loss(drag, volume, radius_at_te, span):
    """Share of the free-stream pressure that the hull's boundary layer takes from the fin span at its trailing edge.
    The momentum area is half the hull's drag area; a 1/7 power profile loses 2.29 momentum thicknesses."""
    momentum = drag * volume ** (2 / 3) / 2 / (math.tau * radius_at_te)
    return 2.29 * momentum / span


def main():
    tails = {m: akron(m) for m in ak.FINS}
    print("Akron            r/s   aspect  theory  measured  kept | arm ft | elevator/incidence: measured, law")
    for m, t in tails.items():
        print(f"{m:15s} {t['ratio']:5.2f} {t['aspect']:7.2f} {t['potential']:7.2f} {t['force'][0]:8.2f} {t['kept']:6.2f}"
              f" | {t['arm']:5.2f} | {t['lift_d'] / t['force'][0]:.2f}, {t['tau']:.2f};"
              f" arm of elevator {t['moment_d'] / t['lift_d']:.2f} ft; sin^2 term {t['force'][1] / t['area']:.2f}")
    print("\nbest fits (moment, all elevator angles)")
    for name, with_vortex in (("slope only", False), ("slope and vortex", True)):
        kept, vortex = best(tails, with_vortex)
        print(f"{name}: kept {kept:.2f}, vortex {vortex:.1f}")
        for m, t in tails.items():
            a, b = score(m, t, kept, vortex, True), score(m, t, kept, vortex, False)
            print(f"  {m:8s} neutral: moment {a[0]:.4f} of {a[2]:.3f}, lift {a[1]:.4f} | deflected: moment {b[0]:.4f} of {b[2]:.3f}, lift {b[1]:.4f}")
        for m in tails:
            other = {k: v for k, v in tails.items() if k != m}
            l2, v2 = best(other, with_vortex)
            print(f"  fitted on the other tail ({l2:.2f}, {v2:.1f}), {m}: moment {score(m, tails[m], l2, v2, True)[0]:.4f} neutral, {score(m, tails[m], l2, v2, False)[0]:.4f} deflected")
    print("\nfin force growth from 11.6 to 33.9 degrees (NACA 604)")
    for name, f in FIN_FORCE.items():
        print(f"  {name:16s}", " ".join("%.2f" % (v / f[0]) for v in f))
    print("  slope and vortex", " ".join("%.2f" % v for v in growth(0.70, 3.4)))
    print("  slope only      ", " ".join("%.2f" % v for v in growth(0.98, 0.0)))
    b = blimp()
    one = ak.FINS["Mark I"]
    te = ak.radius(one["hinge"] + one["aft"])
    print("boundary layer share of the loss: Akron %.2f, blimp %.2f" % (
        layer_loss(ak.BARE_DRAG[1], ak.VOLUME, te, one["tip"] - te),
        layer_loss(b["drag"], b["volume"], b["root"], b["tip"] - b["root"])))
    print(f"\nblimp: r/s {b['ratio']:.2f}, aspect {b['aspect']:.2f}, theory {b['potential']:.3f} m^2 per radian,"
          f" law at scale 1 {b['law']:.3f} m^2; three fins over 3/4 of a cruciform {b['potential'] / b['pair_rule']:.3f}")
    print("carry-over, incidence %.2f, deflection %.2f" % (carry_incidence(b["ratio"]), carry_deflection(b["ratio"])))
    print("crossflow gain: blimp %.2f, Akron %s" % (b["gain"], ", ".join("%.2f" % t["gain"] for t in tails.values())))
    print("load ahead of the fin centroid: %.2f mean chords" % load_shift(tails))
    for kept, vortex in ((0.55, 2.0), (0.60, 3.4), (0.65, 3.4), (0.70, 3.4), (0.75, 4.3)):
        print("  kept %.2f, vortex %.1f: lift_slope_scale %.2f, vortex_lift_coefficient %.1f" % (
            kept, vortex, *recommend(tails, b, kept, vortex)))


if __name__ == "__main__":
    main()
