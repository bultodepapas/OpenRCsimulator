"""FT-06/FT-07: the aircraft passport. Turns the profiles of one run into numbers a pilot can use, plain sentences about how
each aircraft feels, a comparison of the fleet and checks of the numbers against simple physics.

bench.py calls write(directory, language); it reads <dir>/<aircraft>/profile.json and traces, and writes report.html,
report.md and report.json there. A value comes only from a test that was valid; anything else is absent, never guessed.
phrases.py turns those numbers into sentences.
"""
import csv
import html
import json
import math
import statistics
from pathlib import Path

from phrases import grouped, num, reasons, sentences

G = 9.80665
RHO = 1.225

def trace(folder, name):
    path = folder / f"{name}.csv"
    if not path.is_file():
        return []
    with path.open(encoding="utf-8") as lines:
        return list(csv.DictReader(line for line in lines if not line.startswith("#")))


def excess_power(folder):
    """Specific excess power against speed from the level acceleration at full throttle: Ps = V/g dV/dt + dh/dt."""
    rows = [(float(r["t_s"]), float(r["speed_mps"]), float(r["alt_m"])) for r in trace(folder, "vmax")]
    points = []
    span = 5 # rows on each side
    for i in range(span, len(rows) - span):
        (t0, v0, h0), (t1, v1, h1) = rows[i - span], rows[i + span]
        if rows[i][0] < 0.75 or t1 <= t0:
            continue
        ps = rows[i][1] / G * (v1 - v0) / (t1 - t0) + (h1 - h0) / (t1 - t0)
        if points and rows[i][1] < points[-1][0] + 0.4:
            continue
        points.append((round(rows[i][1], 2), round(ps, 2)))
    return points


def drag_area_from_slowing(folder, mass):
    """Zero-lift drag area (m2) from the throttle-closed deceleration: m dV/dt = -(A V^2 + B / V^2), least squares."""
    rows = [(float(r["t_s"]), float(r["speed_mps"])) for r in trace(folder, "decel")]
    sums = [0.0] * 5
    speeds = []
    for i in range(5, len(rows) - 5):
        if rows[i][0] < 1.5: # the engine is still spooling down
            continue
        speeds.append(rows[i][1])
        v = rows[i][1]
        drag = -mass * (rows[i + 5][1] - rows[i - 5][1]) / (rows[i + 5][0] - rows[i - 5][0])
        a, b = v * v, 1.0 / (v * v)
        for k, term in enumerate((a * a, a * b, b * b, a * drag, b * drag)):
            sums[k] += term
    det = sums[0] * sums[2] - sums[1] ** 2
    if not speeds or max(speeds) < 1.4 * min(speeds) or det <= 0.0: # too narrow a range to tell A from B
        return None
    return 2.0 * (sums[3] * sums[2] - sums[4] * sums[1]) / det / RHO


def side_view(folder):
    """The loop from the side, starting at the origin: [[along the entry heading, height], ...] in metres."""
    rows = trace(folder, "loop")
    if len(rows) < 8:
        return []
    heading = math.radians(float(rows[0]["yaw_deg"]))
    start = [float(rows[0][k]) for k in ("north_m", "east_m", "alt_m")]
    step = max(1, len(rows) // 48)
    return [[round((float(r["north_m"]) - start[0]) * math.cos(heading) + (float(r["east_m"]) - start[1]) * math.sin(heading), 1), round(float(r["alt_m"]) - start[2], 1)]
            for r in rows[::step] + rows[-1:]]


def facts(folder):
    profile = json.loads((folder / "profile.json").read_text(encoding="utf-8"))
    results = profile["results"]

    def metric(test, *keys):
        value = results.get(test, {})
        if not value.get("valid"):
            return None
        value = value.get("metrics", {})
        for key in keys:
            value = value.get(key) if isinstance(value, dict) else None
        return value

    def rows(test):
        return results[test].get("table", []) if results.get(test, {}).get("valid") else []

    def row(test, case):
        return next((r for r in rows(test) if r.get("case") == case), {})

    def kmh(x):
        return 3.6 * x if x is not None else None

    mass, area, span = profile.get("flight_mass_kg") or profile["mass_kg"], profile["wing_area_m2"], profile["span_m"]
    f = {"id": profile["aircraft"], "name": profile["name"], "mass_kg": mass, "span_m": span, "area_m2": area,
         "wing_load_gdm2": 10.0 * mass / area, "wcl": mass / area ** 1.5, "aspect_ratio": span * span / area}
    vs = metric("stall_power_off", "stall_speed_mps")
    f.update(stall_kmh=kmh(vs), stall_power_kmh=kmh(metric("stall_power_on", "stall_speed_mps")), stall_break=metric("stall_power_off", "break_kind"),
             stall_bank=abs(metric("stall_power_off", "bank_in_first_second_deg") or 0.0) if vs else None, stall_side=metric("stall_power_off", "wing_drop"),
             stall_height_m=metric("stall_power_off", "altitude_lost_m"), slow_kmh=metric("slow_flight", "slowest_level_speed_kmh"),
             slow_pitch=metric("slow_flight", "pitch_attitude_deg"), top_kmh=metric("vmax", "max_level_speed_kmh"),
             top_90_s=metric("vmax", "time_to_90_percent_s"), liftoff_kmh=kmh(metric("takeoff", "liftoff_speed_mps")), ground_roll_m=metric("takeoff", "ground_roll_m"),
             approach_kmh=kmh(metric("landing", "approach_speed_mps")), touchdown_kmh=kmh(metric("landing", "touchdown_speed_mps")), rollout_m=metric("landing", "rollout_m"),
             climb_mps=metric("climb", "best", "vertical_speed_mps"), glide=metric("glide", "best", "glide_ratio"),
             half_energy_s=metric("decel", "time_to_half_energy_s"), slow_down_s=metric("decel", "time_to_1_3vs_s"), slow_down_m=metric("decel", "distance_to_1_3vs_m"))
    f["speed_ratio"] = f["top_kmh"] / f["stall_kmh"] if f["top_kmh"] and f["stall_kmh"] else None
    dives = rows("dive")
    f["dive_kmh"] = max((r["dive_speed_kmh"] for r in dives), default=None)
    f["dive_idle_kmh"] = kmh(next((r.get("terminal_speed_mps") for r in dives if r["throttle"] == 0.0), None))
    f["dive_pull_out_m"] = max((r.get("pull_out_height_m") or 0.0 for r in dives), default=None)
    f["dive_reached"] = all(r["reached_terminal"] for r in dives) if dives else None
    up = (rows("vertical_climb") or [{}])[-1]
    f.update(vertical_m=up.get("height_gained_m"), vertical_s=up.get("vertical_time_s"), unlimited=up.get("unlimited_vertical"), vertical_end=up.get("ends_with"),
             vertical_end_kmh=kmh(up.get("speed_end_mps")), thrust_weight=up.get("static_thrust_to_weight"), vertical_entry_kmh=kmh(up.get("entry_speed_mps")))
    f["gentle"] = [{k: r.get(k) for k in ("bank_deg", "radius_m", "time_360_s", "speed_change_mps", "extra_elevator_stick")} for r in rows("turn_gentle")]
    f.update(turn_radius_m=metric("turn_envelope", "tightest_radius_m"), turn_rate_dps=metric("turn_envelope", "best_turn_rate_dps"),
             turn_g=metric("turn_envelope", "best_turn_rate_g"), turn_bank=metric("turn_envelope", "steepest_sustained_bank_deg"))
    rolls = [r for r in rows("roll_rate") if r["case"].startswith("start")]
    f["roll_360_s"] = max((r["time_to_360_s"] for r in rolls if r.get("time_to_360_s")), default=None)
    f["roll_dps"] = max((r["max_roll_rate_dps"] for r in rolls), default=None)
    steps = rows("roll_feel")
    if steps:
        last = steps[-1]
        f.update(roll_63_s=last["time_to_63_percent_s"], roll_90_s=last["time_to_90_deg_s"], roll_coast_deg=last["roll_after_release_deg"], roll_adverse_deg=last["adverse_sideslip_deg"])
    pulls = rows("pitch_feel")
    f["pull"] = [{k: r[k] for k in ("stick", "load_gain_g", "stalls", "time_to_half_load_s")} for r in pulls]
    f["pull_g_per_stick"] = pulls[0]["load_per_stick_g"] if pulls else None
    f["pull_stall_stick"] = next((r["stick"] for r in pulls if r["stalls"]), None)
    f.update(loop_m=metric("loop", "loop_height_m"), loop_s=metric("loop", "loop_time_s"), loop_entry_kmh=kmh(metric("loop_entry", "least_clean_entry_mps")))
    edge = rows("knife_edge")
    f["knife_tested"] = bool(edge)
    pairs = {}
    for r in edge:
        pairs.setdefault(r["throttle"], {})[r["direction"]] = r
    pairs = {t: p for t, p in pairs.items() if len(p) == 2}
    f["knife_throttle"] = min((t for t, p in pairs.items() if p["left"]["sustained"] and p["right"]["sustained"]), default=None)
    if pairs:
        # Both sides together: half their difference removes the engine torque and the trim, which push the same way on both.
        p = pairs[f["knife_throttle"] if f["knife_throttle"] is not None else max(pairs)]
        rudder = 0.5 * (p["right"]["rudder_stick"] - p["left"]["rudder_stick"])
        f.update(knife_rudder=abs(rudder), knife_sink_mps=-min(p["left"]["vertical_speed_mps"], p["right"]["vertical_speed_mps"]))
        if abs(rudder) > 0.1:
            f.update(knife_roll_mix=50.0 * (p["right"]["aileron_stick"] - p["left"]["aileron_stick"]) / rudder,
                     knife_pitch_mix=50.0 * (p["right"]["elevator_stick"] + p["left"]["elevator_stick"]) / abs(rudder))
    f["knife_free_10m_s"] = min((r["time_to_lose_10_m_s"] for r in rows("knife_edge_no_rudder") if r.get("time_to_lose_10_m_s")), default=None)
    f.update(inverted_stick=metric("inverted", "elevator_stick"), inverted_extra_throttle=(metric("inverted", "throttle") or 0.0) - (metric("inverted", "upright_throttle") or 0.0) if metric("inverted", "throttle") else None)
    for label in ("up", "down"):
        line = row("trim_lines", label)
        f[f"line_{label}"] = {k: line[k + "_drift_deg"] / line["hands_off_s"] for k in ("pitch", "yaw", "roll")} if line else None
    spins = rows("spin")
    f["spins"] = [{k: r.get(k) for k in ("direction", "entered", "turns_in_6_s", "recovery_turns", "recovered", "height_lost_per_turn_m")} for r in spins]
    mode = row("modes", "start")
    f.update(phugoid_zeta=mode.get("phugoid_zeta"), phugoid_s=mode.get("phugoid_period_s"), dutch_zeta=mode.get("dutch_roll_zeta"), dutch_hz=mode.get("dutch_roll_hz"),
             spiral_double_s=mode.get("spiral_time_to_double_s"), roll_tau_s=mode.get("roll_time_constant_s"))
    f.update(free_bank_10_s=metric("hands_off", "bank_10_s_deg"), free_height_10_s=metric("hands_off", "height_change_10_s_m"), spool_s=metric("throttle_response", "spool_up_10_90_s"))
    f["flaps"] = [{"flaps": r["flaps"], "stall_kmh": kmh(r.get("stall_speed_mps")), "liftoff_kmh": kmh(r.get("liftoff_speed_mps")), "ground_roll_m": r.get("ground_roll_m")} for r in rows("flaps_effect")]
    f.update(flap_balloon_m=metric("flaps_effect", "balloon_m"), flap_nose_up=metric("flaps_effect", "most_nose_up_deg"), flap_nose_down=metric("flaps_effect", "most_nose_down_deg"))
    f.update(practical(folder, metric, rows, row, kmh, results.get("endurance", {}).get("params", {}).get("reserve", 0.2), results.get("gust", {}).get("params", {}).get("duration_s", 1.0)))
    f.update(why(f, metric, rows, folder))
    f["loop_path"] = side_view(folder) if f["loop_m"] else []
    f["ps"] = excess_power(folder) if metric("vmax", "max_level_speed_mps") else []
    f["missing"] = [{"test": t, "skipped": bool(r.get("skipped")), "why": "; ".join(str(n) for n in r.get("notes", [])[:2])} for t, r in results.items() if not r.get("valid")]
    f["checks"] = checks(f, rows, metric, folder)
    return f, profile


def rolled(row):
    """Bank after the rudder step without the jump at 180 degrees: the peak roll rate tells which way it went round."""
    bank, rate = row["bank_after_2_75_s_deg"], row["peak_roll_rate_dps"]
    return bank + math.copysign(360.0, rate) if abs(bank) > 90.0 and bank * rate < 0.0 else bank


def practical(folder, metric, rows, row, kmh, reserve, gust_s):
    """The older figures (cards v3 to v5) and the practical tests of card v7. None where a test gave no valid result."""
    f = {}
    used = [r for r in rows("endurance") if r.get("minutes")]
    f["endurance"] = None
    if used:
        longest, farthest, full = max(used, key=lambda r: r["minutes"]), max(used, key=lambda r: r["range_km"]), next((r for r in used if r["case"] == "full_throttle"), {})
        f["endurance"] = {"minutes": longest["minutes"], "kmh": kmh(longest["speed_mps"]), "far_kmh": kmh(farthest["speed_mps"]), "far_km": farthest["range_km"], "full_minutes": full.get("minutes"), "reserve": reserve, "glow": metric("endurance", "source") == "glow fuel",
                          "slow_kmh": kmh(used[0]["speed_mps"]), "ratio": full["use_per_minute"] / used[0]["use_per_minute"] if full and used[0] is not full else None}
    f["endurance_min"] = f["endurance"]["minutes"] if used else None
    f["full_min"] = f["endurance"]["full_minutes"] if used else None
    turning = [r for r in rows("stall_turning") if "mush" not in str(r["break_kind"])]
    f["turn_stall"] = {"bank": max(r["bank_deg"] for r in turning), "worst": max(abs(r["roll_off_in_1_s_deg"]) for r in turning), "height": max(r["altitude_lost_m"] for r in turning),
                       "side": turning[0]["roll_off"] if len({r["roll_off"] for r in turning}) == 1 else "both"} if turning else None
    crossed = rows("stall_cross_controlled")
    f["crossed_stall"] = {"roll": max(abs(r["roll_off_in_1_s_deg"]) for r in crossed), "height": max(r["altitude_lost_m"] for r in crossed)} if crossed else None
    steps = rows("rudder_step")
    # Bank toward the rudder counts as positive; the two sides are averaged, which removes the engine torque.
    f["rudder"] = {"bank": statistics.mean(rolled(r) * (1 if r["direction"] == "right" else -1) for r in steps), "slip": max(r["max_sideslip_deg"] for r in steps)} if len(steps) == 2 else None
    f["power_step"] = {"inverted_s": metric("power_step", "inverted_at_100pct_s"), "path_deg": metric("power_step", "path_angle_end_100pct_deg")} if metric("power_step", "path_angle_end_100pct_deg") is not None else None
    free = rows("bank_release")
    first = {r["side"]: r for r in free if r["bank_deg"] == min(x["bank_deg"] for x in free)} if free else {}
    f["free_turn"] = {"bank": first["right"]["bank_deg"], "right": first["right"]["answer"], "left": first["left"]["answer"], "height": max(0.0, -min(r["height_change_m"] for r in first.values()))} if len(first) == 2 else None
    f.update(outside_loop_m=metric("outside_loop", "loop_depth_m"), outside_g=metric("outside_loop", "min_load_factor_g"), immelmann_m=metric("immelmann", "height_gain_m"), split_s_m=metric("split_s", "height_lost_m"))
    slow, points = rows("slow_roll"), rows("point_roll")
    f["slow_roll"] = {"time_s": statistics.mean(r["roll_time_s"] for r in slow), "height_m": max(r["max_height_deviation_m"] for r in slow),
                      "point_deg": max((v for r in points for k, v in r.items() if k.startswith("over_rotation_point_") and v is not None), default=None)} if slow else None
    snaps = rows("snap_roll")
    f["snap"] = {"stalled": all(r["entered"].startswith("snap") for r in snaps), "dps": max(r["peak_roll_rate_dps"] for r in snaps), "height": max(r["height_lost_m"] for r in snaps),
                 "short_deg": max(r.get("autorotation_short_of_finish_deg") or 0.0 for r in snaps)} if snaps else None
    turns = rows("stall_turn")
    f["stall_turn"] = {"tries": len(turns), "good": sum(r["outcome"] == "pivot" for r in turns)} if turns else None
    f["hover"] = {"held": metric("hover", "held"), "throttle": metric("hover", "throttle"), "aileron": metric("hover", "aileron_stick") or 0.0, "seconds": metric("hover", "time_held_s"),
                  "torque_dps": metric("hover", "torque_roll_dps"), "wake_over_wing": metric("hover", "wake_over_wing")} if metric("hover", "held") is not None else None
    noses = rows("harrier")
    kept = [r for r in noses if r["held"]]
    f["harrier"] = {"held": bool(kept), "pitch": kept[-1]["pitch_held_deg"] if kept else None, "kmh": kmh(kept[-1]["speed_mps"]) if kept else None} if noses else None
    again = row("go_around", "slow")
    f["go_around"] = {"from_m": again["go_around_height_m"], "low_m": again["min_wheel_height_m"], "time_s": again["time_to_15_m_s"], "touched": again["touched"]} if again and again.get("time_to_15_m_s") else None
    slips = [r for r in rows("sideslip") if r["held"]]
    best = max(slips, key=lambda r: r["crosswind_mps"], default={})
    f.update(crosswind_kmh=kmh(best.get("crosswind_mps")), slip_speed_kmh=kmh(best.get("speed_mps")), slip_bank=abs(best["bank_deg"]) if best else None)
    up, side = row("gust", "below"), row("gust", "right")
    f["gust"] = {"mps": up["gust_mps"], "duration_s": gust_s, "speed_mps": up["speed_mps"], "load": up["peak_extra_load_g"], "height": up["max_height_change_m"], "bank": side["max_bank_deg"]} if up and side else None
    f["gust_g"] = f["gust"]["load"] if f["gust"] else None
    cuts = rows("engine_cut_climb")
    f["engine_cut"] = None
    if cuts:
        bad = next((r for r in cuts if r["stalled"]), None)
        f["engine_cut"] = {"stalls_after_s": bad["reaction_s"] if bad else None, "lost_m": max(0.0, -bad["height_change_10_s_m"]) if bad else None, "waited_s": max(r["reaction_s"] for r in cuts)}
    f.update(turn_back_m=metric("glide_turn", "least_height_lost_180_m"), turn_back_bank=metric("glide_turn", "least_height_per_180_bank_deg"))
    f["dead_stick"] = {"ratio": metric("dead_stick_landing", "glide_ratio"), "glide_kmh": kmh(metric("dead_stick_landing", "glide_speed_mps")), "touch_kmh": kmh(metric("dead_stick_landing", "touchdown_speed_mps"))} if metric("dead_stick_landing", "glide_ratio") else None
    if f["dead_stick"]:
        last = (trace(folder, "dead_stick_landing_glide") or [{}])[-1]
        f["dead_stick"]["turbine"] = str(metric("dead_stick_landing", "engine_out")).startswith("turbine")
        f["dead_stick"]["still_prop"] = "engine_rpm" in last and float(last["engine_rpm"]) < 100.0
        f["dead_stick"]["still_prop_drag"] = "propeller_stopped_drag" in json.loads((folder / "profile.json").read_text(encoding="utf-8"))
    return f


def why(f, metric, rows, folder):
    """Plain physics derived from the flown numbers; phrases.reasons() explains each one."""
    weight = f["mass_kg"] * G
    cl_max = 2.0 * weight / (RHO * f["area_m2"] * (f["stall_kmh"] / 3.6) ** 2) if f["stall_kmh"] else None
    out = {"cl_max": cl_max, "drag_share": None, "turn_lift_share": None, "turn_limit_found": None, "helix": None, "gust_sudden_g": None, "gust_simple_g": None, "gust_follow_s": None, "useful_power": None}
    drag = drag_area_from_slowing(folder, f["mass_kg"]) if metric("decel", "entry_speed_mps") else None
    if drag and f["top_kmh"]:
        out["drag_share"] = 0.5 * RHO * (f["top_kmh"] / 3.6) ** 2 * drag / weight
    held = [r for r in rows("turn_envelope") if r.get("held")]
    if held and cl_max:
        tight = min(held, key=lambda r: r["radius_m"])
        out["turn_lift_share"] = tight["load_factor_g"] * weight / (0.5 * RHO * tight["speed_mps"] ** 2 * f["area_m2"]) / cl_max
        out["turn_limit_found"] = tight["bank_deg"] < max(r["bank_deg"] for r in rows("turn_envelope")) # a steeper bank was tried and not held
    rolls = [r for r in rows("roll_rate") if r["case"].startswith("start")]
    if rolls:
        out["helix"] = max(math.radians(r["max_roll_rate_dps"]) * f["span_m"] / (2.0 * r["speed_mps"]) for r in rolls)
    if f["gust"]:
        # Lift slope of a straight wing, 2 pi A / (A + 2). A sudden gust adds V w a / 2 per wing loading. The flown gust is
        # half a cosine wave: an aircraft free to rise only (no pitching) follows it with the lag 2 m / (rho V S a).
        slope = 2.0 * math.pi * f["aspect_ratio"] / (f["aspect_ratio"] + 2.0)
        speed = f["gust"]["speed_mps"]
        lag = 2.0 * f["mass_kg"] / (RHO * speed * f["area_m2"] * slope)
        turn = 2.0 * math.pi / f["gust"]["duration_s"] * lag
        out.update(gust_sudden_g=0.5 * RHO * speed * f["gust"]["mps"] * slope * f["area_m2"] / weight, gust_follow_s=lag)
        out["gust_simple_g"] = out["gust_sudden_g"] * 0.5 * turn / math.sqrt(1.0 + turn * turn)
    cruise, sinking = next((r for r in rows("endurance") if r["case"] == "2.0Vs" and r.get("electric_power_w")), None), next((r for r in rows("glide") if r["case"] == "2.0Vs"), None)
    if cruise and sinking and sinking.get("vertical_speed_mps", 0.0) < 0.0:
        out["useful_power"] = -weight * sinking["vertical_speed_mps"] / cruise["electric_power_w"]
    return out


def checks(f, rows, metric, folder):
    """Independent arithmetic on the flown numbers. A large difference asks for a look; it proves nothing by itself."""
    out = []
    turns = [r for r in rows("turn_gentle") + rows("turn_envelope") if r.get("held")]
    if turns:
        errors = [100.0 * (r["radius_m"] / (r["speed_mps"] ** 2 / (G * math.tan(math.radians(r["bank_held_deg"])))) - 1.0) for r in turns]
        out.append({"check": "turn_radius", "difference_pct": max(errors, key=abs)})
        errors = [100.0 * (r["load_factor_g"] * math.cos(math.radians(r["bank_held_deg"])) - 1.0) for r in turns]
        out.append({"check": "turn_load", "difference_pct": max(errors, key=abs)})
    idle = next((r for r in rows("dive") if r["throttle"] == 0.0 and r.get("terminal_speed_mps")), None)
    if idle and metric("decel", "entry_speed_mps"):
        dive = 2.0 * f["mass_kg"] * G * abs(math.sin(math.radians(idle["path_angle_deg"]))) / (idle["air_density_kgm3"] * idle["terminal_speed_mps"] ** 2)
        slowing = drag_area_from_slowing(folder, f["mass_kg"])
        if slowing:
            out.append({"check": "drag_area", "difference_pct": 100.0 * (slowing / dive - 1.0), "dive_cd": dive / f["area_m2"], "slowing_cd": slowing / f["area_m2"]})
    if f["gust"] and f["gust_simple_g"]:
        out.append({"check": "gust_load", "difference_pct": 100.0 * (f["gust"]["load"] / f["gust_simple_g"] - 1.0)})
    return out


CHECK_TEXT = {
    "gust_load": ("Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal)", "Carga de la ráfaga desde abajo frente a un avión que solo sube con ella (girar el morro hacia el viento la alivia: entre un 10 y un 50 % menos es normal)"),
    "turn_radius": ("Turn radius against V²/(g·tan bank), worst turn", "Radio de giro frente a V²/(g·tan alabeo), peor giro"),
    "turn_load": ("Load factor against 1/cos bank, worst turn", "Factor de carga frente a 1/cos alabeo, peor giro"),
    "drag_area": ("Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal)", "Resistencia al frenar frente a la del picado a ralentí (la hélice a ralentí empuja en una y frena en la otra: decenas de % son normales)"),
}


# key, digits, unit, label en, label es
TABLE = [
    ("mass_kg", 2, "kg", "Mass", "Masa"), ("span_m", 2, "m", "Span", "Envergadura"), ("wing_load_gdm2", 0, "g/dm²", "Wing loading", "Carga alar"),
    ("wcl", 1, "kg/m³", "Wing cube loading", "Carga alar cúbica"), ("thrust_weight", 2, "", "Static thrust to weight", "Empuje estático entre peso"),
    ("stall_kmh", 0, "km/h", "Stall, power off", "Pérdida sin motor"), ("stall_power_kmh", 0, "km/h", "Stall, half throttle", "Pérdida a medio motor"),
    ("slow_kmh", 0, "km/h", "Slowest level flight", "Vuelo nivelado más lento"), ("liftoff_kmh", 0, "km/h", "Take-off", "Despegue"),
    ("approach_kmh", 0, "km/h", "Approach", "Aproximación"), ("top_kmh", 0, "km/h", "Top level speed", "Máxima nivelado"),
    ("dive_kmh", 0, "km/h", "Fastest dive flown", "Picado más rápido volado"), ("climb_mps", 1, "m/s", "Best climb", "Mejor subida"),
    ("vertical_m", 0, "m", "Height in the vertical", "Altura en vertical"), ("glide", 1, ": 1", "Best glide", "Mejor planeo"),
    ("roll_dps", 0, "°/s", "Roll rate, full stick", "Velocidad de alabeo a fondo"), ("roll_63_s", 2, "s", "Roll response, 63 %", "Respuesta en alabeo, 63 %"),
    ("pull_g_per_stick", 1, "g", "g per full stick, small pulls", "g por palanca completa, tirones cortos"),
    ("turn_radius_m", 0, "m", "Tightest full-throttle level turn, radius", "Giro nivelado más cerrado a todo motor, radio"), ("turn_g", 1, "g", "g in that turn rate", "g en el giro más rápido"),
    ("loop_entry_kmh", 0, "km/h", "Slowest loop entry", "Entrada mínima al looping"), ("half_energy_s", 1, "s", "Time to lose half the energy", "Tiempo en perder media energía"),
    ("phugoid_s", 1, "s", "Phugoid period", "Periodo del fugoide"), ("phugoid_zeta", 2, "", "Phugoid damping", "Amortiguamiento del fugoide"),
    ("dutch_zeta", 2, "", "Dutch-roll damping", "Amortiguamiento del balanceo holandés"), ("spiral_double_s", 0, "s", "Spiral: time to double", "Espiral: tiempo en doblarse"),
    ("endurance_min", 0, "min", "Longest flight, 20 % reserve", "Vuelo más largo, 20 % de reserva"), ("full_min", 1, "min", "Flight at full throttle", "Vuelo a todo motor"),
    ("crosswind_kmh", 0, "km/h", "Crosswind held in a slip", "Viento cruzado en derrape"), ("gust_g", 2, "g", "Load added by a 3 m/s gust from below", "Carga añadida por una ráfaga de 3 m/s desde abajo"),
    ("turn_back_m", 0, "m", "Height to turn around, engine stopped", "Altura para dar la vuelta sin motor"), ("helix", 3, "", "Roll helix angle pb/2V", "Ángulo de hélice en alabeo pb/2V"), ("cl_max", 2, "", "CL max from the stall", "CL máx según la pérdida"),
    ("spool_s", 2, "s", "Engine response, 10 to 90 %", "Respuesta del motor, 10 a 90 %"),
]
FLEET = ["stall_kmh", "top_kmh", "dive_kmh", "liftoff_kmh", "thrust_weight", "vertical_m", "roll_360_s", "turn_radius_m", "loop_entry_kmh", "knife", "half_energy_s", "endurance_min", "crosswind_kmh", "wcl"]
FLEET_LABEL = {
    "stall_kmh": ("Stall km/h", "Pérdida km/h"), "top_kmh": ("Top km/h", "Máxima km/h"), "dive_kmh": ("Dive km/h", "Picado km/h"), "liftoff_kmh": ("Take-off km/h", "Despegue km/h"),
    "thrust_weight": ("Thrust / weight", "Empuje / peso"), "vertical_m": ("Vertical m", "Vertical m"), "roll_360_s": ("Full roll s", "Tonel s"), "turn_radius_m": ("Turn radius m", "Radio m"),
    "loop_entry_kmh": ("Loop entry km/h", "Entrada looping km/h"), "knife": ("Knife-edge", "Cuchillo"), "half_energy_s": ("Half energy s", "Media energía s"), "endurance_min": ("Longest flight min", "Vuelo más largo min"), "crosswind_kmh": ("Crosswind km/h", "Viento cruzado km/h"), "wcl": ("Cube loading", "Carga cúbica")}
DIGITS = {"thrust_weight": 2, "roll_360_s": 1, "half_energy_s": 1, "wcl": 1}
# key, label en, label es, unit, digits
STRIPS = [("stall_kmh", "Stall speed", "Velocidad de pérdida", "km/h", 0), ("top_kmh", "Top level speed", "Máxima nivelado", "km/h", 0), ("dive_kmh", "Dive speed", "Velocidad en picado", "km/h", 0),
          ("thrust_weight", "Static thrust to weight", "Empuje entre peso", "", 2), ("climb_mps", "Best climb", "Mejor subida", "m/s", 0), ("roll_dps", "Roll rate", "Velocidad de alabeo", "°/s", 0),
          ("pull_g_per_stick", "Pitch: g per full stick", "Cabeceo: g por palanca", "g", 1), ("turn_radius_m", "Tightest turn, full throttle", "Radio de giro a todo motor", "m", 0),
          ("endurance_min", "Longest flight", "Vuelo más largo", "min", 0), ("crosswind_kmh", "Crosswind held in a slip", "Viento cruzado en derrape", "km/h", 0),
          ("half_energy_s", "Time to lose half its energy", "Tiempo en perder media energía", "s", 1), ("wcl", "Wing cube loading", "Carga alar cúbica", "kg/m³", 1)]


def fleet_cell(f, key, lang):
    if key == "knife":
        if not f["knife_tested"]:
            return "–"
        if f["knife_throttle"] is None:
            return "no"
        return f"{num(100 * f['knife_throttle'], 0, lang)} % " + ("motor" if lang == "es" else "power")
    if key == "vertical_m" and f["unlimited"]:
        return "sin límite" if lang == "es" else "no limit"
    if key == "vertical_m" and f["vertical_end"] == "time" and f.get(key):
        return "> " + num(f[key], 0, lang)  # still climbing when the test ended
    return num(f.get(key), DIGITS.get(key, 0), lang)


CHANGE_KEYS = [t[0] for t in TABLE] + ["loop_m", "slow_pitch", "stall_bank", "stall_height_m", "free_bank_10_s", "knife_rudder", "knife_sink_mps", "inverted_stick", "outside_loop_m", "split_s_m", "immelmann_m", "turn_bank"]
CHANGE_LABEL = {"loop_m": ("m", "Loop height", "Altura del looping"), "slow_pitch": ("°", "Nose attitude in the slowest flight", "Morro en el vuelo más lento"), "stall_bank": ("°", "Bank in the first second of the stall", "Alabeo en el primer segundo de la pérdida"),
                "stall_height_m": ("m", "Height lost in the stall", "Altura perdida en la pérdida"), "free_bank_10_s": ("°", "Bank after ten seconds hands off", "Alabeo tras diez segundos sin manos"),
                "knife_rudder": ("", "Rudder in knife-edge", "Timón en cuchillo"), "knife_sink_mps": ("m/s", "Sink in knife-edge", "Descenso en cuchillo"), "inverted_stick": ("", "Elevator stick inverted", "Elevador en invertido"),
                "outside_loop_m": ("m", "Outside loop depth", "Profundidad del looping por fuera"), "split_s_m": ("m", "Split S height", "Altura del split S"), "immelmann_m": ("m", "Immelmann height", "Altura del Immelmann"),
                "turn_bank": ("°", "Steepest level turn", "Giro nivelado más inclinado")}


def changes(f, before, lang, least_pct=1.0):
    """[(label, before, after, %)] of the passport numbers that moved at least least_pct %, largest first."""
    i = 1 if lang == "es" else 0
    labels = {key: (unit, *label) for key, _digits, unit, *label in TABLE} | CHANGE_LABEL
    out = []
    for key in CHANGE_KEYS:
        a, b = before.get(key), f.get(key)
        if a is None: # nothing to compare: the earlier run did not have it
            continue
        unit, *label = labels[key]
        change = None if b is None else 100.0 * (b - a) / max(abs(a), 1e-9)
        if change is not None and abs(change) < least_pct:
            continue
        size = max(abs(x) for x in (a, b) if x is not None)
        digits = 0 if size >= 100 else (1 if size >= 10 else (2 if size >= 1 else 3))
        out.append((label[i], *(num(x, digits, lang) + (" " + unit if unit and x is not None else "") for x in (a, b)), change))
    return sorted(out, key=lambda row: -abs(row[3]) if row[3] is not None else -math.inf)


def setup_differences(before, run, lang):
    """What else differs between two runs, so that a changed number is not blamed on the aircraft."""
    i = 1 if lang == "es" else 0
    names = {"card": ("card", "tarjeta"), "commit": ("commit", "código"), "physics_backend": ("backend", "motor físico"), "battery": ("battery", "batería"), "flaps": ("flaps", "flaps"), "params": ("test parameters", "parámetros de las pruebas"), "data_override": ("aircraft data", "datos del avión")}
    out = []
    for key, name in names.items():
        a, b = before.get(key), run.get(key)
        if a != b:
            out.append(name[i] if key in ("params", "data_override") else f"{name[i]} {str(a)[:12] if a is not None else '–'} → {str(b)[:12] if b is not None else '–'}")
    return ("Entre las dos corridas también cambia: " if i else "The two runs also differ in: ") + "; ".join(out) + "." if out else ""


def write(directory, lang="en", baseline=None):
    """baseline: an earlier run to compare with. Its place is kept in report.json, so --report finds it again."""
    directory = Path(directory)
    if baseline is None and (directory / "report.json").is_file():
        baseline = json.loads((directory / "report.json").read_text(encoding="utf-8")).get("baseline")
    earlier = Path(baseline) if baseline and (Path(baseline) / "run.json").is_file() else None
    run = json.loads((directory / "run.json").read_text(encoding="utf-8"))
    plan = json.loads((directory / "plan.json").read_text(encoding="utf-8")) if (directory / "plan.json").is_file() else {}
    differences = setup_differences(json.loads((earlier / "run.json").read_text(encoding="utf-8")), run, lang) if earlier else ""
    order = [a for a in run["aircraft"] if (directory / a / "profile.json").is_file()]
    if not order:
        raise SystemExit(f"{directory}: no profiles to report")
    fleet, profiles = [], []
    for aircraft in order:
        f, profile = facts(directory / aircraft)
        old = earlier / aircraft if earlier else None
        f["battery"] = profile.get("battery")
        f["changes"] = changes(f, facts(old)[0], lang) if old and (old / "profile.json").is_file() else None
        fleet.append(f)
        profiles.append(profile)
    (directory / "report.json").write_text(json.dumps({"format": "openrc-flight-character v1", "card": run.get("card"), "commit": run.get("commit"), "baseline": str(earlier) if earlier else None, "aircraft": fleet}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (directory / "report.md").write_text(markdown(fleet, run, lang, differences), encoding="utf-8")
    template = (Path(__file__).resolve().parent / "report.html").read_text(encoding="utf-8")
    (directory / "report.html").write_text(page(template, fleet, profiles, run, plan, lang, differences), encoding="utf-8")
    return directory / "report.html"


def markdown(fleet, run, lang, differences=""):
    i = 1 if lang == "es" else 0
    lines = ["# " + ("Carácter de los aviones" if i else "Aircraft character"), "",
             ("Predicciones del modelo del simulador, no medidas de un avión real." if i else "Predictions of the simulator's model, not measurements of a real aircraft.") + f" {run.get('card')}, commit `{str(run.get('commit'))[:10]}`.", "",
             "| " + ("Avión" if i else "Aircraft") + " | " + " | ".join(FLEET_LABEL[k][i] for k in FLEET) + " |", "| --- |" + " ---: |" * len(FLEET)]
    lines += ["| " + f["name"] + " | " + " | ".join(fleet_cell(f, k, lang) for k in FLEET) + " |" for f in fleet]
    for f in fleet:
        lines += ["", f"## {f['name']}"]
        for en, es, items in grouped(sentences(f, lang)):
            lines += ["", f"### {es if i else en}", ""] + [f"- **{topic}.** {text}" for topic, text in items]
        lines += ["", "### " + ("Por qué vuela así" if i else "Why it flies this way"), ""] + [f"- **{title}: {value}.** {text}" for title, value, text in reasons(f, lang)]
        if f["changes"] is not None:
            lines += ["", "### " + ("Qué cambió" if i else "What changed"), ""] + ([differences, ""] if differences else []) + ([f"- {label}: {a} → {b}" + (f" ({c:+.0f} %)" if c is not None else "") for label, a, b, c in f["changes"]] or ["- " + ("Nada por encima del 1 %." if i else "Nothing above 1 %.")])
        lines += ["", "### " + ("Comprobaciones y huecos" if i else "Checks and gaps"), ""]
        for c in f["checks"]:
            lines.append(f"- _{CHECK_TEXT[c['check']][i]}: {num(c['difference_pct'], 1, lang)} %._")
        if f["missing"]:
            lines.append(("- Sin resultado válido: " if i else "- No valid result: ") + "; ".join(m["test"] + (f" ({m['why']})" if m["why"] else "") for m in f["missing"]) + ".")
    return "\n".join(lines) + "\n"


def page(template, fleet, profiles, run, plan, lang, differences=""):
    i = 1 if lang == "es" else 0
    esc = html.escape
    sections = []
    for f in fleet:
        items = "".join(f"<h4>{esc(es if i else en)}</h4><dl>" + "".join(f"<div><dt>{esc(t)}</dt><dd>{esc(x)}</dd></div>" for t, x in group) + "</dl>" for en, es, group in grouped(sentences(f, lang)))
        whys = "".join(f"<div><dt>{esc(t)}</dt><dd><b>{esc(v)}</b>{esc(x)}</dd></div>" for t, v, x in reasons(f, lang))
        moved = ""
        if f["changes"] is not None:
            moved = f"<h3>{('Qué cambió', 'What changed')[1 - i]}</h3>" + (f"<p class=note>{esc(differences)}</p>" if differences else "") + (f"<div class=numbers>" + "".join(f"<div><span>{esc(label)}</span><b>{esc(a)} → {esc(b)}</b></div>" for label, a, b, _c in f["changes"]) + "</div>" if f["changes"] else f"<p class=note>{('Nada por encima del 1 %.', 'Nothing above 1 %.')[1 - i]}</p>")
        supply = {"pack": ("Voló con su batería real, que baja de voltaje y se gasta.", "Flown on its real battery pack, which sags and runs down."), "ideal": ("Voló con una fuente eléctrica ideal, sin caída de voltaje.", "Flown on an ideal electric source, with no voltage sag.")}.get(f["battery"])
        numbers = "".join(f"<div><span>{esc(label[i])}</span><b>{esc((fleet_cell(f, key, lang) if key == 'vertical_m' else num(f.get(key), d, lang)) + ('' if key == 'vertical_m' and f['unlimited'] else ' ' + unit))}</b></div>"
                          for key, d, unit, *label in TABLE if f.get(key) is not None)
        proof = "".join(f"<li>{esc(CHECK_TEXT[c['check']][i])}: <b>{esc(num(c['difference_pct'], 1, lang))} %</b></li>" for c in f["checks"])
        gaps = "".join(f"<li><b>{esc(m['test'])}</b>{': ' + esc(m['why']) if m['why'] else ''}</li>" for m in f["missing"])
        sections.append(f"<section class=plane data-id=\"{esc(f['id'])}\" hidden><h2>{esc(f['name'])}</h2>{f'<p class=note>{esc(supply[1 - i])}</p>' if supply else ''}<div class=two><div><h3>{('Dónde queda en la flota', 'Where it stands in the fleet')[1 - i]}</h3><div class=strips></div></div>"
                        f"<div><h3>{('Potencia de sobra según la velocidad', 'Power to spare at each speed')[1 - i]}</h3><p class=note>{('Cuánto podría subir a todo motor en cada velocidad. Gris: el resto de la flota.', 'How fast it could climb at full throttle at each speed. Grey: the rest of the fleet.')[1 - i]}</p><svg class=ps role=img aria-label=\"Ps\"></svg></div></div>"
                        f"{moved}<div class=two><div><h3>{('Looping a escala', 'Loop to scale')[1 - i]}</h3><p class=note>{('De lado, desde el 80 % de la velocidad máxima. Las dos figuras usan la misma escala.', 'From the side, entered at 80 % of top speed. Both drawings share one scale.')[1 - i]}</p><svg class=loop role=img></svg></div>"
                        f"<div><h3>{('Giro más cerrado', 'Tightest level turn')[1 - i]}</h3><p class=note>{('Desde arriba, a todo motor y sin perder altura.', 'From above, at full throttle, holding height.')[1 - i]}</p><svg class=turn role=img></svg></div></div>"
                        f"<h3>{('Cómo se siente', 'How it feels')[1 - i]}</h3>{items}<h3>{('Por qué vuela así', 'Why it flies this way')[1 - i]}</h3><dl class=why>{whys}</dl><h3>{('Números', 'Numbers')[1 - i]}</h3><div class=numbers>{numbers}</div>"
                        f"<div class=two><div><h3>{('Comprobaciones con física sencilla', 'Checks against simple physics')[1 - i]}</h3><ul>{proof or '<li>–</li>'}</ul></div>"
                        + (f"<div><h3>{('Pruebas sin resultado válido', 'Tests without a valid result')[1 - i]}</h3><ul>{gaps}</ul></div>" if gaps else "") + "</div></section>")
    head = "".join(f"<th scope=col>{esc(FLEET_LABEL[k][i])}</th>" for k in FLEET)
    body = "".join(f"<tr data-id=\"{esc(f['id'])}\"><th scope=row class=name>{esc(f['name'])}</th>" + "".join(f"<td>{esc(fleet_cell(f, k, lang))}</td>" for k in FLEET) + "</tr>" for f in fleet)
    slow = min((f["stall_kmh"] for f in fleet if f["stall_kmh"]), default=None)
    fast = max((f["dive_kmh"] or f["top_kmh"] or 0 for f in fleet), default=0)
    title = (f"De {num(slow)} a {num(fast)} km/h: así vuela cada avión" if i else f"From {num(slow)} to {num(fast)} km/h: how each aircraft flies") if len(fleet) > 1 else fleet[0]["name"]
    backend = sorted({p["backend"]["actual"]["backend"] for p in profiles})
    data = {"lang": lang, "fleet": [{k: f.get(k) for k in ("id", "name", "stall_kmh", "slow_kmh", "top_kmh", "dive_kmh", "ps", "loop_path", "loop_m", "turn_radius_m", *(s[0] for s in STRIPS))} for f in fleet],
            "strips": [{"key": k, "label": es if i else en, "unit": u, "digits": d} for k, en, es, u, d in STRIPS]}
    words = {
        "LANG": lang, "TITLE": title, "NAME": "Carácter de los aviones" if i else "Aircraft character",
        "SEARCH": "Flight benchmark report of OpenRC Simulator: compares radio-controlled aircraft by speed, climb, turning, roll, stall and knife-edge, with plain sentences on how each one feels. Pick an aircraft to see its passport.",
        "LEAD": ("Cada barra va de la pérdida a la velocidad máxima nivelado; la parte clara es lo que gana en picado. Toca un avión para ver su ficha." if i else
                 "Each bar runs from the stall to the top level speed; the pale part is what a dive adds. Pick an aircraft to see its passport."),
        "PICK": "Avión" if i else "Aircraft", "FLEET": "La flota en una tabla" if i else "The fleet in one table", "PLANE": "Avión" if i else "Aircraft",
        "FLEETNOTE": ("Cuchillo: el menor motor probado con el que mantiene la altura con timón. Carga cúbica: masa entre superficie elevada a 1,5; más baja se siente más ligera." if i else
                      "Knife-edge: the least throttle flown that holds height with rudder. Cube loading: mass over area to the 1.5; lower feels lighter."),
        "HEAD": head, "BODY": body, "SECTIONS": "".join(sections),
        "FOOT": (f"Son predicciones del modelo del simulador, voladas por un piloto automático en aire en calma salvo en la prueba de ráfagas; no son medidas de aviones reales. Tarjeta {run.get('card')}, motor {', '.join(backend)}, código {str(run.get('commit'))[:10]}{' con cambios sin guardar' if run.get('dirty_paths') else ''}." if i else
                 f"These are predictions of the simulator's model, flown by an automatic pilot in calm air except in the gust test; they are not measurements of real aircraft. Card {run.get('card')}, backend {', '.join(backend)}, commit {str(run.get('commit'))[:10]}{' with uncommitted changes' if run.get('dirty_paths') else ''}.")}
    for key, value in words.items():
        template = template.replace("{{" + key + "}}", value if key in ("HEAD", "BODY", "SECTIONS") else esc(value))
    return template.replace("{{DATA}}", json.dumps(data, ensure_ascii=False).replace("<", "\\u003c"))
