"""FWU-35. Reduce checked v5 cards to a complete Extra-family comparison."""
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path
from statistics import mean

INSTALLATIONS = ("300s", "gasser", "ep", "pack")
WINGS = ("blend", "uniform", "graded")
SHIFTS = (0, 125, 250)
SPINS = ("spin", "spin_inverted")
SIDES = ("right", "left")
STEP = 12  # The card writes one row per 12 accepted ticks.
HZ = 240
NU = 1.5e-5  # Assumed kinematic viscosity in m²/s. The law does not vary with Re.


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sample(row):
    """Signed earth-vertical rotation in FRD, independent of the card's angle maximum."""
    phi, theta = (math.radians(float(row[k])) for k in ("roll_deg", "pitch_deg"))
    p, q, r = (float(row[k]) for k in ("p_radps", "q_radps", "r_radps"))
    u, v, w = (float(row[k]) for k in ("u_mps", "v_mps", "w_mps"))
    yaw = -p * math.sin(theta) + math.cos(theta) * (q * math.sin(phi) + r * math.cos(phi))
    alpha = math.degrees(math.atan2(w, u))
    speed = math.hypot(u, v, w)
    require(all(map(math.isfinite, (yaw, alpha, speed))) and speed > 0, "invalid spin sample")
    return alpha, yaw, speed


def arrested(row, negative, limit):
    alpha, yaw, _ = sample(row)
    return (-negative < alpha < limit and abs(float(row["roll_deg"])) < 45
            and abs(float(row["p_radps"])) < 0.5 and abs(yaw) < 0.5)


def screen(rows, flight, evidence, card):
    """Screen the last two full seconds of held input, then check the end of pullout."""
    require([float(row["tick"]) for row in rows] == list(range(0, flight["ticks"] + 1, STEP)),
            "missing, repeated or truncated spin samples")
    release = flight["entry_tick"] + 6 * HZ
    require(flight["entry_tick"] >= 0 and flight["ticks"] >= release, "incomplete six-second entry")
    limit = evidence["stall_start_deg"]
    negative = evidence["negative_start_deg"]
    inverted = flight["test"] == "spin_inverted"
    held = [sample(row) for row in rows if release - 2 * HZ <= float(row["tick"]) < release]
    n = HZ // STEP
    require(len(held) == 2 * n, "incomplete rotation windows")
    rates = []
    fractions = []
    for window in (held[:n], held[n:]):
        rates.append(mean(yaw for _, yaw, _ in window))
        direction = math.copysign(1, rates[-1])
        fractions.append(mean((a < -negative if inverted else a > limit) and direction * yaw > math.tau / 3
                              for a, yaw, _ in window))
    rotating = rates[0] * rates[1] > 0 and min(map(abs, rates)) > math.tau / 3
    sustained = rotating and min(fractions) >= 0.90
    # Six successive 20 Hz samples span 250 ms. A momentary yaw zero is insufficient.
    tail = rows[-6:]
    arrest = (card["recovered"] and not flight["floor_stop"] and float(tail[0]["tick"]) >= release
              and all(arrested(row, negative, limit) for row in tail))
    # A successful climb can end the card while the pilot still commands pitch.
    settled = arrest and all(math.hypot(*(float(r[k]) for k in ("p_radps", "q_radps", "r_radps"))) < 0.5
                             for r in tail)
    rejection = flight["rejection"]
    require(not rejection or (inverted and not card["recovered"] and not flight["floor_stop"]),
            "unexpected rejection")
    return dict(card_spin=int(card["entered"] == "spin"), turns=card["turns_in_6_s"],
                held_spin=int(sustained), card_recovered=int(card["recovered"]),
                arrest=None if rejection else int(arrest), pullout=None if rejection else int(settled),
                accepted_ticks=flight["ticks"], rejection=rejection,
                floor=int(flight["floor_stop"]), mean_alpha_deg=mean(a for a, _, _ in held),
                mean_yaw_dps=math.degrees(mean(rates)), mean_re=round(mean(v for _, _, v in held)
                                                                      * evidence["chord_m"] / NU))


def reduce_case(folder, key, backend, evidence):
    require(tuple(evidence[k] for k in ("installation", "wing", "shift")) == key, "wrong trial")
    require(evidence["backend"]["backend"] == backend, "backend fallback")
    profile_path, = folder.glob("*/profile.json")
    profile = json.loads(profile_path.read_bytes())
    require(profile["format"] in ("ft-card-v5", "ft-card-v6", "ft-card-v7")
            and profile["aircraft_input_sha256"] == evidence["aircraft_sha256"],
            "wrong aircraft input or card")
    if evidence["stock"]:
        require(evidence["original_sha256"] == evidence["aircraft_sha256"], "modified stock control")
    else:
        require(hashlib.sha256((folder / "trial.json").read_bytes()).hexdigest() == evidence["aircraft_sha256"],
                "trial changed after flight")
    flights = {(f["test"], f["side"]): f for f in evidence["coverage"]}
    expected = {(name, "") for name in ("stall_power_off", "vmax", "hands_off")}
    expected.update((test, side) for test in SPINS for side in SIDES)
    require(set(flights) == expected and len(evidence["coverage"]) == 7, "incomplete flight coverage")
    for flight in flights.values():
        ticks = flight["ticks"]
        require(ticks > 0 and (backend != "native" or (
            flight["contexts"] >= ticks and flight["stages"] >= 4 * ticks)), "missing native calls")
    results = profile["results"]
    for name in ("trim_sweep", "stall_power_off", "vmax", "modes", "hands_off"):
        require(results[name]["valid"], f"{folder}: invalid {name}")
    start, = [r for r in results["modes"]["table"] if r["case"] == "start"]
    trim, = [r for r in results["trim_sweep"]["table"] if r["case"] == "x1.00"]
    hands = results["hands_off"]["metrics"]
    summary = {k: evidence[k] for k in ("installation", "wing", "shift", "stock", "peak_cl", "cl25", "clp15")}
    summary.update(trim_alpha_deg=trim["alpha_deg"], trim_pitch=trim["stick_pitch"], trim_throttle=trim["throttle"],
                   vs_mps=results["stall_power_off"]["metrics"]["stall_speed_mps"],
                   start_re=round(evidence["start_speed"] * evidence["chord_m"] / NU),
                   spiral_double_s=start["spiral_time_to_double_s"], spiral_half_s=start["spiral_time_to_half_s"],
                   bank_10_deg=hands["bank_10_s_deg"] if flights["hands_off", ""]["ticks"] >= 10 * HZ else None,
                   bank_end_deg=hands["bank_30_s_deg"],
                   floor_s=hands["reached_floor_s"])
    for test in SPINS:
        for side in SIDES:
            card, = [r for r in results[test]["table"] if r["case"] == side]
            with (profile_path.parent / f"{test}_{side}.csv").open() as stream:
                rows = list(csv.DictReader(line for line in stream if not line.startswith("#")))
            fields = screen(rows, flights[test, side], evidence, card)
            tag = ("inv" if test == "spin_inverted" else "up") + "_" + side[0]
            summary.update({f"{tag}_{k}": v for k, v in fields.items()})
    summary["input_sha256"] = evidence["aircraft_sha256"]
    return {k: round(v, 5) if isinstance(v, float) else v for k, v in summary.items()}


def check_reference(folder, key, native):
    reference = json.loads((folder / "evidence.json").read_bytes())
    require(reference["backend"]["backend"] == "gdscript_reference", "wrong comparison backend")
    for field in ("inputs", "aircraft_sha256", "installation", "wing", "shift", "stock"):
        require(reference[field] == native[field], f"{key}: different {field}")
    for a, b in zip(native["coverage"], reference["coverage"], strict=True):
        for field in ("test", "side", "entry_tick", "ticks", "state_sha256", "rejection", "floor_stop"):
            require(a[field] == b[field], f"{key}: {a['test']} {a['side']} mismatch in {field}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--check-reference", action="store_true",
                        help="compare five stock controls and the graded Gasser at 0.125 chord")
    args = parser.parse_args()
    matrix = [(a, w, s) for a in INSTALLATIONS for w in WINGS for s in SHIFTS] + [("stik", "stock", 0)]
    rows = []
    identity = None
    originals = {}
    for key in matrix:
        folder = args.folder / ("{}-{}-{}-native".format(*key))
        evidence = json.loads((folder / "evidence.json").read_bytes())
        current = evidence["backend"], evidence["inputs"]
        if identity is None:
            identity = current
        require(current == identity, "mixed kernel or probe versions")
        original = originals.setdefault(key[0], evidence["original_sha256"])
        require(original == evidence["original_sha256"], f"{key}: different base aircraft")
        rows.append(reduce_case(folder, key, "native", evidence))
        if args.check_reference and (evidence["stock"] or key == ("gasser", "graded", 125)):
            check_reference(args.folder / ("{}-{}-{}-gdscript_reference".format(*key)), key, evidence)
    for name in INSTALLATIONS:
        require(sum(r["stock"] for r in rows if r["installation"] == name) == 1, "missing stock control")
    with args.output.open("x", newline="") as stream:
        writer = csv.DictWriter(stream, rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    rejected = sum(bool(v) for row in rows for k, v in row.items() if k.endswith("_rejection"))
    print(f"FWU-35: {len(rows)} cards, {len(rows)*4} spin attempts, {rejected} rejected recoveries")


if __name__ == "__main__":
    main()
