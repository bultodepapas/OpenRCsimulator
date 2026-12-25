"""FT-06: the aircraft passport. Turns the profiles of one run into numbers a pilot can use, plain sentences about how
each aircraft feels, a comparison of the fleet and checks of the numbers against simple physics.

bench.py calls write(directory, language); it reads <dir>/<aircraft>/profile.json and traces, and writes report.html,
report.md and report.json there. A value comes only from a test that was valid; anything else is absent, never guessed.
The word limits below (LIMITS) are this project's reading aids for models of 1.3 to 3 m, not a flying-qualities standard.
"""
import csv
import html
import json
import math
from pathlib import Path

G = 9.80665
RHO = 1.225

LIMITS = {
    "roll_360_s": (1.0, 2.0, 3.0),        # F3A set-up: three rolls in 4 s (1.3 s each) high rate, 6 s (2 s each) low rate
    "wing_drop_deg": (15.0, 45.0),        # bank reached in the first second of the power-off stall
    "half_energy_s": (3.0, 6.0),          # time to lose half the kinetic energy, throttle closed, level
    "wcl": (5.0, 8.0, 12.0),              # wing cube loading, kg/m3 (same number as oz/ft3)
}


def num(x, digits=0, lang="en"):
    if x is None or (isinstance(x, float) and not math.isfinite(x)):
        return "–"
    text = f"{x:,.{digits}f}"
    if float(text.replace(",", "")) == 0:
        text = text.replace("-", "")
    return text.replace(",", "\u202f").replace(".", ",") if lang == "es" else text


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
    f["ps"] = excess_power(folder) if metric("vmax", "max_level_speed_mps") else []
    f["missing"] = [{"test": t, "skipped": bool(r.get("skipped")), "why": "; ".join(str(n) for n in r.get("notes", [])[:2])} for t, r in results.items() if not r.get("valid")]
    f["checks"] = checks(f, rows, metric, folder)
    return f, profile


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
    return out


CHECK_TEXT = {
    "turn_radius": ("Turn radius against V²/(g·tan bank), worst turn", "Radio de giro frente a V²/(g·tan alabeo), peor giro"),
    "turn_load": ("Load factor against 1/cos bank, worst turn", "Factor de carga frente a 1/cos alabeo, peor giro"),
    "drag_area": ("Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal)", "Resistencia al frenar frente a la del picado a ralentí (la hélice a ralentí empuja en una y frena en la otra: decenas de % son normales)"),
}


def level(value, limits):
    return sum(value >= x for x in limits)


def sentences(f, lang):
    """[(topic, text)] in the pilot's words. Every sentence quotes the number it rests on."""
    es = lang == "es"
    n = lambda x, d=0: num(x, d, lang)
    out = []

    def say(topic_en, topic_es, en, spanish):
        out.append((topic_es if es else topic_en, spanish if es else en))

    if f["stall_kmh"] and f["top_kmh"]:
        r = f["speed_ratio"]
        wide = ("a wide speed range", "un margen de velocidad amplio") if r >= 3.5 else (("a normal speed range", "un margen de velocidad normal") if r >= 2.5 else ("a narrow speed range", "un margen de velocidad estrecho"))
        say("Speeds", "Velocidades", f"It stalls at {n(f['stall_kmh'])} km/h and reaches {n(f['top_kmh'])} km/h level: top speed is {n(r, 1)} times the stall, {wide[0]}.",
            f"Entra en pérdida a {n(f['stall_kmh'])} km/h y llega a {n(f['top_kmh'])} km/h nivelado: la máxima es {n(r, 1)} veces la pérdida, {wide[1]}.")
    if f["slow_kmh"]:
        say("Slow flight", "Vuelo lento", f"Under power it still holds height at {n(f['slow_kmh'])} km/h, with the nose {n(f['slow_pitch'])}° up.",
            f"Con motor aún mantiene la altura a {n(f['slow_kmh'])} km/h, con el morro {n(f['slow_pitch'])}° arriba.")
    if f["stall_bank"] is not None:
        side = {"left": "izquierda", "right": "derecha"}.get(f["stall_side"], "")
        if "mush" in str(f["stall_break"]):
            say("Stall", "Pérdida", "It runs out of elevator before the wing lets go: it mushes down wings level instead of breaking.",
                "Se queda sin elevador antes de que el ala suelte: baja blando y nivelado, sin romper.")
        else:
            k = level(f["stall_bank"], LIMITS["wing_drop_deg"])
            en = ("The stall is gentle", "It drops a wing in the stall, but you can catch it", "The stall bites")[k]
            sp = ("La pérdida es suave", "Cae de un ala en la pérdida, pero se puede atajar", "La pérdida muerde")[k]
            say("Stall", "Pérdida", f"{en}: {n(f['stall_bank'])}° of bank{' to the ' + f['stall_side'] if k else ''} in the first second and {n(f['stall_height_m'])} m lost before it flies again.",
                f"{sp}: {n(f['stall_bank'])}° de alabeo{' a la ' + side if k else ''} en el primer segundo y {n(f['stall_height_m'])} m perdidos hasta volver a volar.")
    if f["pull"]:
        g, s = f["pull"][0]["load_gain_g"], f["pull"][0]["stick"]
        limit = f["pull_stall_stick"]
        tail = (f" At {n(100 * limit)} % the wing stalls: pull gently.", f" Al {n(100 * limit)} % el ala entra en pérdida: tira con suavidad.") if limit else (" None of the pulls stalled the wing.", " Ningún tirón metió el ala en pérdida.")
        say("Pitch", "Cabeceo", f"At cruise speed, {n(100 * s)} % of elevator adds {n(g, 1)} g.{tail[0]}", f"A velocidad de crucero, un {n(100 * s)} % de elevador añade {n(g, 1)} g.{tail[1]}")
    if f["roll_360_s"]:
        k = level(f["roll_360_s"], LIMITS["roll_360_s"])
        en = ("Very quick in roll", "Quick in roll", "Calm in roll", "Slow in roll")[k]
        sp = ("Rapidísimo en alabeo", "Rápido en alabeo", "Tranquilo en alabeo", "Lento en alabeo")[k]
        coast = f.get("roll_coast_deg")
        say("Roll", "Alabeo", f"{en}: a full roll takes {n(f['roll_360_s'], 1)} s at cruise speed" + (f", and it turns {n(abs(coast))}° more after you centre the stick." if coast is not None and coast > 0 else "."),
            f"{sp}: un tonel completo dura {n(f['roll_360_s'], 1)} s a velocidad de crucero" + (f", y gira {n(abs(coast))}° más después de centrar la palanca." if coast is not None and coast > 0 else "."))
    elif f["roll_dps"]:
        say("Roll", "Alabeo", f"Very slow in roll at cruise speed: full aileron reaches {n(f['roll_dps'])}° per second and does not finish a roll in five seconds. Fly faster to roll.",
            f"Muy lento en alabeo a velocidad de crucero: con todo el alerón llega a {n(f['roll_dps'])}° por segundo y no termina un tonel en cinco segundos. Para hacer toneles hay que ir más rápido.")
    if f["gentle"]:
        t = f["gentle"][min(1, len(f["gentle"]) - 1)]
        say("Everyday turns", "Giros suaves", f"A {n(t['bank_deg'])}° turn is {n(2 * t['radius_m'])} m across and takes {n(t['time_360_s'])} s; it costs {n(-3.6 * t['speed_change_mps'], 1)} km/h and {n(100 * t['extra_elevator_stick'])} % of elevator.",
            f"Un giro a {n(t['bank_deg'])}° mide {n(2 * t['radius_m'])} m de ancho y dura {n(t['time_360_s'])} s; cuesta {n(-3.6 * t['speed_change_mps'], 1)} km/h y un {n(100 * t['extra_elevator_stick'])} % de elevador.")
    if f["turn_radius_m"]:
        say("Tight turns", "Giros cerrados", f"At full throttle it holds {n(f['turn_bank'])}° of bank without sinking: {n(f['turn_radius_m'])} m of radius, {n(f['turn_g'], 1)} g and {n(f['turn_rate_dps'])}° per second.",
            f"A todo motor aguanta {n(f['turn_bank'])}° de alabeo sin hundirse: {n(f['turn_radius_m'])} m de radio, {n(f['turn_g'], 1)} g y {n(f['turn_rate_dps'])}° por segundo.")
    if f["vertical_m"]:
        if f["unlimited"]:
            say("Vertical", "Vertical", f"It climbs straight up without limit and settles at {n(f['vertical_end_kmh'])} km/h.", f"Sube en vertical sin límite y se estabiliza a {n(f['vertical_end_kmh'])} km/h.")
        elif f["vertical_end"] == "time":
            say("Vertical", "Vertical", f"From {n(f['vertical_entry_kmh'])} km/h it goes {n(f['vertical_m'])} m straight up in {n(f['vertical_s'])} s and is still climbing at {n(f['vertical_end_kmh'])} km/h.",
                f"Desde {n(f['vertical_entry_kmh'])} km/h sube {n(f['vertical_m'])} m en vertical en {n(f['vertical_s'])} s y aún sigue subiendo a {n(f['vertical_end_kmh'])} km/h.")
        elif f["vertical_end"] == "fell off the line":
            say("Vertical", "Vertical", f"From {n(f['vertical_entry_kmh'])} km/h it goes {n(f['vertical_m'])} m straight up; then the controls no longer hold the line and the nose falls away.",
                f"Desde {n(f['vertical_entry_kmh'])} km/h sube {n(f['vertical_m'])} m en vertical; después los mandos ya no sostienen la línea y el morro cae.")
        else:
            say("Vertical", "Vertical", f"From {n(f['vertical_entry_kmh'])} km/h it goes {n(f['vertical_m'])} m straight up in {n(f['vertical_s'])} s before it runs out of speed.",
                f"Desde {n(f['vertical_entry_kmh'])} km/h sube {n(f['vertical_m'])} m en vertical durante {n(f['vertical_s'])} s antes de quedarse sin velocidad.")
    if f["dive_kmh"]:
        say("Dive", "Picado", f"Straight down it reaches {n(f['dive_kmh'])} km/h" + (" and stops accelerating." if f["dive_reached"] else " and was still accelerating in one of the dives when the height ran out.") + f" Leave {n(f['dive_pull_out_m'])} m to pull out.",
            f"En picado vertical llega a {n(f['dive_kmh'])} km/h" + (" y ya no acelera más." if f["dive_reached"] else " y en alguno de los picados aún aceleraba cuando se acabó la altura.") + f" Reserva {n(f['dive_pull_out_m'])} m para recuperar.")
    if f["loop_m"]:
        extra = (f" The slowest clean loop starts at {n(f['loop_entry_kmh'])} km/h.", f" El looping limpio más lento empieza a {n(f['loop_entry_kmh'])} km/h.") if f["loop_entry_kmh"] else ("", "")
        say("Loop", "Looping", f"From 80 % of top speed a tight loop is {n(f['loop_m'])} m tall and takes {n(f['loop_s'], 1)} s.{extra[0]}",
            f"Desde el 80 % de la máxima, un looping cerrado mide {n(f['loop_m'])} m y dura {n(f['loop_s'], 1)} s.{extra[1]}")
    if f["knife_tested"]:
        if f["knife_throttle"] is not None:
            en = f"With rudder it holds knife-edge from {n(100 * f['knife_throttle'])} % throttle, using {n(100 * f['knife_rudder'])} % of the rudder stick."
            sp = f"Con timón sostiene el cuchillo desde un {n(100 * f['knife_throttle'])} % de motor, usando un {n(100 * f['knife_rudder'])} % del timón."
        else:
            en = f"It does not hold knife-edge even with rudder: at full throttle it sinks {n(f['knife_sink_mps'], 1)} m/s."
            sp = f"No sostiene el cuchillo ni con timón: a todo motor se hunde a {n(f['knife_sink_mps'], 1)} m/s."
        if f["knife_free_10m_s"]:
            en += f" Without rudder it loses 10 m in {n(f['knife_free_10m_s'], 1)} s."
            sp += f" Sin timón pierde 10 m en {n(f['knife_free_10m_s'], 1)} s."
        roll, pitch = f.get("knife_roll_mix"), f.get("knife_pitch_mix")
        if roll is not None and abs(roll) >= 5:
            en += f" The rudder also rolls it {'the same way' if roll < 0 else 'the opposite way'}: {n(abs(roll))} % of the rudder's stick in aileron corrects it."
            sp += f" El timón además lo alabea hacia {'el mismo lado' if roll < 0 else 'el lado contrario'}: se corrige mezclando un {n(abs(roll))} % de alerón con el timón."
        if pitch is not None and abs(pitch) >= 5:
            en += f" It pulls toward the {'belly' if pitch > 0 else 'canopy'}: a {n(abs(pitch))} % mix of {'up' if pitch > 0 else 'down'} elevator corrects it."
            sp += f" Tira hacia {'la panza' if pitch > 0 else 'la cabina'}: se corrige mezclando un {n(abs(pitch))} % de elevador {'arriba' if pitch > 0 else 'abajo'}."
        say("Knife-edge", "Cuchillo", en, sp)
    if f["inverted_stick"] is not None:
        push = -100 * f["inverted_stick"]
        say("Inverted", "Invertido", f"Upside down it needs {n(push)} % of down elevator to stay level." if push >= 1 else "Upside down it stays level with almost no push.",
            f"Boca abajo pide un {n(push)} % de elevador abajo para no perder altura." if push >= 1 else "Boca abajo se mantiene nivelado casi sin empujar.")
    if f["line_up"] and f["line_down"]:
        en, sp = [], []
        for key, where_en, where_es in (("line_up", "going up", "subiendo"), ("line_down", "going down", "bajando")):
            p = f[key]["pitch"]
            en.append(f"{where_en} {n(abs(p))}° per second toward the {'canopy' if p > 0 else 'belly'}" if abs(p) >= 1 else f"{where_en} it stays put")
            sp.append(f"{where_es}, {n(abs(p))}° por segundo hacia {'la cabina' if p > 0 else 'la panza'}" if abs(p) >= 1 else f"{where_es}, se queda quieto")
        say("Hands off on vertical lines", "Líneas verticales sin manos", "The nose drifts " + "; ".join(en) + ".", "El morro se va: " + "; ".join(sp) + ".")
    if f["half_energy_s"]:
        k = level(f["half_energy_s"], LIMITS["half_energy_s"])
        en = ("It slows down at once", "It keeps its speed for a moment", "It keeps its speed: start slowing down early")[k]
        sp = ("Frena enseguida", "Conserva la velocidad un momento", "Conserva mucho la velocidad: empieza a frenar pronto")[k]
        glide = (f" Best glide is {n(f['glide'], 1)} to 1.", f" El mejor planeo es de {n(f['glide'], 1)} a 1.") if f["glide"] else ("", "")
        say("Energy", "Energía", f"{en}. With the throttle closed it loses half its energy in {n(f['half_energy_s'], 1)} s.{glide[0]}",
            f"{sp}. Sin motor pierde la mitad de su energía en {n(f['half_energy_s'], 1)} s.{glide[1]}")
    if f["liftoff_kmh"] or f["approach_kmh"]:
        en, sp = [], []
        if f["liftoff_kmh"]:
            en.append(f"It lifts off at {n(f['liftoff_kmh'])} km/h after {n(f['ground_roll_m'])} m.")
            sp.append(f"Despega a {n(f['liftoff_kmh'])} km/h tras {n(f['ground_roll_m'])} m.")
        if f["approach_kmh"]:
            en.append(f"Come in at {n(f['approach_kmh'])} km/h; it then rolls {n(f['rollout_m'])} m.")
            sp.append(f"Entra a {n(f['approach_kmh'])} km/h; después rueda {n(f['rollout_m'])} m.")
        say("Take-off and landing", "Despegue y aterrizaje", " ".join(en), " ".join(sp))
    if f["spins"]:
        spun = [s for s in f["spins"] if s["entered"] == "spin"]
        if not spun:
            say("Spin", "Barrena", "Full rudder and elevator did not hold it in a spin.", "Con timón y elevador a fondo no se quedó en barrena.")
        elif all(s["recovered"] for s in f["spins"]):
            worst = max(s["recovery_turns"] or 0.0 for s in spun)
            say("Spin", "Barrena", f"It spins, losing about {n(max(s['height_lost_per_turn_m'] or 0 for s in spun))} m per turn, and comes out within {n(worst, 1)} turns.",
                f"Entra en barrena, pierde unos {n(max(s['height_lost_per_turn_m'] or 0 for s in spun))} m por vuelta y sale en {n(worst, 1)} vueltas o menos.")
        else:
            say("Spin", "Barrena", "It spins, and the recovery controls did not stop it in one direction.", "Entra en barrena, y los mandos de recuperación no la pararon en uno de los lados.")
    if f["free_bank_10_s"] is not None:
        say("Hands off in level flight", "Nivelado sin manos", f"After a touch of elevator and aileron, ten seconds alone leave it at {n(abs(f['free_bank_10_s']))}° of bank and {n(abs(f['free_height_10_s']), 1)} m {'above' if f['free_height_10_s'] > 0 else 'below'} its height.",
            f"Tras un toque de elevador y alerón, diez segundos solo lo dejan con {n(abs(f['free_bank_10_s']))}° de alabeo y {n(abs(f['free_height_10_s']), 1)} m más {'alto' if f['free_height_10_s'] > 0 else 'bajo'}.")
    if len(f["flaps"]) > 1:
        a, b = f["flaps"][0], f["flaps"][-1]
        if a["stall_kmh"] and b["stall_kmh"]:
            say("Flaps", "Flaps", f"Full flap lowers the stall from {n(a['stall_kmh'])} to {n(b['stall_kmh'])} km/h and the take-off run from {n(a['ground_roll_m'])} to {n(b['ground_roll_m'])} m. Lowered hands off, it balloons {n(f['flap_balloon_m'])} m: be ready to push.",
                f"A flap completo la pérdida baja de {n(a['stall_kmh'])} a {n(b['stall_kmh'])} km/h y la carrera de despegue de {n(a['ground_roll_m'])} a {n(b['ground_roll_m'])} m. Si los bajas sin tocar nada, sube {n(f['flap_balloon_m'])} m: prepárate para empujar.")
    return out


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
    ("spool_s", 2, "s", "Engine response, 10 to 90 %", "Respuesta del motor, 10 a 90 %"),
]
FLEET = ["stall_kmh", "top_kmh", "dive_kmh", "liftoff_kmh", "thrust_weight", "vertical_m", "roll_360_s", "turn_radius_m", "loop_entry_kmh", "knife", "half_energy_s", "wcl"]
FLEET_LABEL = {
    "stall_kmh": ("Stall km/h", "Pérdida km/h"), "top_kmh": ("Top km/h", "Máxima km/h"), "dive_kmh": ("Dive km/h", "Picado km/h"), "liftoff_kmh": ("Take-off km/h", "Despegue km/h"),
    "thrust_weight": ("Thrust / weight", "Empuje / peso"), "vertical_m": ("Vertical m", "Vertical m"), "roll_360_s": ("Full roll s", "Tonel s"), "turn_radius_m": ("Turn radius m", "Radio m"),
    "loop_entry_kmh": ("Loop entry km/h", "Entrada looping km/h"), "knife": ("Knife-edge", "Cuchillo"), "half_energy_s": ("Half energy s", "Media energía s"), "wcl": ("Cube loading", "Carga cúbica")}
DIGITS = {"thrust_weight": 2, "roll_360_s": 1, "half_energy_s": 1, "wcl": 1}
# key, label en, label es, unit, digits
STRIPS = [("stall_kmh", "Stall speed", "Velocidad de pérdida", "km/h", 0), ("top_kmh", "Top level speed", "Máxima nivelado", "km/h", 0), ("dive_kmh", "Dive speed", "Velocidad en picado", "km/h", 0),
          ("thrust_weight", "Static thrust to weight", "Empuje entre peso", "", 2), ("climb_mps", "Best climb", "Mejor subida", "m/s", 0), ("roll_dps", "Roll rate", "Velocidad de alabeo", "°/s", 0),
          ("pull_g_per_stick", "Pitch: g per full stick", "Cabeceo: g por palanca", "g", 1), ("turn_radius_m", "Tightest turn, full throttle", "Radio de giro a todo motor", "m", 0),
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


def write(directory, lang="en"):
    directory = Path(directory)
    run = json.loads((directory / "run.json").read_text(encoding="utf-8"))
    plan = json.loads((directory / "plan.json").read_text(encoding="utf-8")) if (directory / "plan.json").is_file() else {}
    order = [a for a in run["aircraft"] if (directory / a / "profile.json").is_file()]
    if not order:
        raise SystemExit(f"{directory}: no profiles to report")
    fleet, profiles = [], []
    for aircraft in order:
        f, profile = facts(directory / aircraft)
        fleet.append(f)
        profiles.append(profile)
    (directory / "report.json").write_text(json.dumps({"format": "openrc-flight-character v1", "card": run.get("card"), "commit": run.get("commit"), "aircraft": fleet}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (directory / "report.md").write_text(markdown(fleet, run, lang), encoding="utf-8")
    template = (Path(__file__).resolve().parent / "report.html").read_text(encoding="utf-8")
    (directory / "report.html").write_text(page(template, fleet, profiles, run, plan, lang), encoding="utf-8")
    return directory / "report.html"


def markdown(fleet, run, lang):
    i = 1 if lang == "es" else 0
    lines = ["# " + ("Carácter de los aviones" if i else "Aircraft character"), "",
             ("Predicciones del modelo del simulador, no medidas de un avión real." if i else "Predictions of the simulator's model, not measurements of a real aircraft.") + f" {run.get('card')}, commit `{str(run.get('commit'))[:10]}`.", "",
             "| " + ("Avión" if i else "Aircraft") + " | " + " | ".join(FLEET_LABEL[k][i] for k in FLEET) + " |", "| --- |" + " ---: |" * len(FLEET)]
    lines += ["| " + f["name"] + " | " + " | ".join(fleet_cell(f, k, lang) for k in FLEET) + " |" for f in fleet]
    for f in fleet:
        lines += ["", f"## {f['name']}", ""] + [f"- **{topic}.** {text}" for topic, text in sentences(f, lang)]
        for c in f["checks"]:
            lines.append(f"- _{CHECK_TEXT[c['check']][i]}: {num(c['difference_pct'], 1, lang)} %._")
        if f["missing"]:
            lines.append(("- Sin resultado válido: " if i else "- No valid result: ") + "; ".join(m["test"] + (f" ({m['why']})" if m["why"] else "") for m in f["missing"]) + ".")
    return "\n".join(lines) + "\n"


def page(template, fleet, profiles, run, plan, lang):
    i = 1 if lang == "es" else 0
    esc = html.escape
    sections = []
    for f in fleet:
        items = "".join(f"<div><dt>{esc(t)}</dt><dd>{esc(x)}</dd></div>" for t, x in sentences(f, lang))
        numbers = "".join(f"<div><span>{esc(label[i])}</span><b>{esc((fleet_cell(f, key, lang) if key == 'vertical_m' else num(f.get(key), d, lang)) + ('' if key == 'vertical_m' and f['unlimited'] else ' ' + unit))}</b></div>"
                          for key, d, unit, *label in TABLE if f.get(key) is not None)
        proof = "".join(f"<li>{esc(CHECK_TEXT[c['check']][i])}: <b>{esc(num(c['difference_pct'], 1, lang))} %</b></li>" for c in f["checks"])
        gaps = "".join(f"<li><b>{esc(m['test'])}</b>{': ' + esc(m['why']) if m['why'] else ''}</li>" for m in f["missing"])
        sections.append(f"<section class=plane data-id=\"{esc(f['id'])}\" hidden><h2>{esc(f['name'])}</h2><div class=two><div><h3>{('Dónde queda en la flota', 'Where it stands in the fleet')[1 - i]}</h3><div class=strips></div></div>"
                        f"<div><h3>{('Potencia de sobra según la velocidad', 'Power to spare at each speed')[1 - i]}</h3><p class=note>{('Cuánto podría subir a todo motor en cada velocidad. Gris: el resto de la flota.', 'How fast it could climb at full throttle at each speed. Grey: the rest of the fleet.')[1 - i]}</p><svg class=ps role=img aria-label=\"Ps\"></svg></div></div>"
                        f"<h3>{('Cómo se siente', 'How it feels')[1 - i]}</h3><dl>{items}</dl><h3>{('Números', 'Numbers')[1 - i]}</h3><div class=numbers>{numbers}</div>"
                        f"<div class=two><div><h3>{('Comprobaciones con física sencilla', 'Checks against simple physics')[1 - i]}</h3><ul>{proof or '<li>–</li>'}</ul></div>"
                        + (f"<div><h3>{('Pruebas sin resultado válido', 'Tests without a valid result')[1 - i]}</h3><ul>{gaps}</ul></div>" if gaps else "") + "</div></section>")
    head = "".join(f"<th scope=col>{esc(FLEET_LABEL[k][i])}</th>" for k in FLEET)
    body = "".join(f"<tr data-id=\"{esc(f['id'])}\"><th scope=row class=name>{esc(f['name'])}</th>" + "".join(f"<td>{esc(fleet_cell(f, k, lang))}</td>" for k in FLEET) + "</tr>" for f in fleet)
    slow = min((f["stall_kmh"] for f in fleet if f["stall_kmh"]), default=None)
    fast = max((f["dive_kmh"] or f["top_kmh"] or 0 for f in fleet), default=0)
    title = (f"De {num(slow)} a {num(fast)} km/h: así vuela cada avión" if i else f"From {num(slow)} to {num(fast)} km/h: how each aircraft flies") if len(fleet) > 1 else fleet[0]["name"]
    backend = sorted({p["backend"]["actual"]["backend"] for p in profiles})
    data = {"lang": lang, "fleet": [{k: f.get(k) for k in ("id", "name", "stall_kmh", "slow_kmh", "top_kmh", "dive_kmh", "ps", *(s[0] for s in STRIPS))} for f in fleet],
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
        "FOOT": (f"Son predicciones del modelo del simulador, voladas por un piloto automático en aire en calma; no son medidas de aviones reales. Tarjeta {run.get('card')}, motor {', '.join(backend)}, código {str(run.get('commit'))[:10]}{' con cambios sin guardar' if run.get('dirty_paths') else ''}." if i else
                 f"These are predictions of the simulator's model, flown by an automatic pilot in calm air; they are not measurements of real aircraft. Card {run.get('card')}, backend {', '.join(backend)}, commit {str(run.get('commit'))[:10]}{' with uncommitted changes' if run.get('dirty_paths') else ''}.")}
    for key, value in words.items():
        template = template.replace("{{" + key + "}}", value if key in ("HEAD", "BODY", "SECTIONS") else esc(value))
    return template.replace("{{DATA}}", json.dumps(data, ensure_ascii=False).replace("<", "\\u003c"))
