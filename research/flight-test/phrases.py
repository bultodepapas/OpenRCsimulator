"""FT-06/FT-07: the sentences of the passport report, in English and Spanish. character.py supplies the numbers.

Every sentence quotes the number it rests on and appears only when that number exists. The word limits below (LIMITS)
are this project's reading aids for models of 1.3 to 3 m, not a flying-qualities standard. Where the automatic pilot
could not hold a figure, the sentence says that this pilot could not: it does not blame the aircraft.
"""
import math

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


def level(value, limits):
    return sum(value >= x for x in limits)


# group key, title en, title es, English topics in reading order
GROUPS = [
    ("speed", "Speed and energy", "Velocidad y energía", ("Speeds", "Dive", "Vertical", "Energy", "Endurance")),
    ("slow", "Slow flight and stall", "Vuelo lento y pérdida", ("Slow flight", "Stall", "Stall in a turn", "Stall with crossed controls", "Spin", "Flaps")),
    ("hands", "Everyday handling", "Manejo normal", ("Pitch", "Roll", "Rudder", "Everyday turns", "Tight turns", "Throttle", "Hands off in level flight", "Hands off in a turn")),
    ("figures", "Aerobatics", "Acrobacia", ("Loop", "Outside loop", "Immelmann and split S", "Slow and point rolls", "Snap roll", "Knife-edge", "Inverted", "Stall turn", "Hands off on vertical lines", "Hover", "Harrier")),
    ("field", "Field and wind", "Pista y viento", ("Take-off and landing", "Going around", "Crosswind", "Gusts")),
    ("engine", "When the engine stops", "Cuando el motor se para", ("Engine out in the climb", "Turning back", "Dead-stick landing")),
]


def grouped(items):
    """[(title en, title es, [(topic, text)])] from sentences(); topics keep the order of GROUPS."""
    order = {topic: (g, i) for g, group in enumerate(GROUPS) for i, topic in enumerate(group[3])}
    out = []
    for g, (_key, en, es, _topics) in enumerate(GROUPS):
        mine = sorted((order[key][1], topic, text) for key, topic, text in items if order[key][0] == g)
        if mine:
            out.append((en, es, [(topic, text) for _i, topic, text in mine]))
    return out


def sentences(f, lang):
    """[(topic key, topic, text)] in the pilot's words. Every sentence quotes the number it rests on."""
    es = lang == "es"
    n = lambda x, d=0: num(x, d, lang)
    out = []

    def say(topic_en, topic_es, en, spanish):
        out.append((topic_en, topic_es if es else topic_en, spanish if es else en))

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
    _more_sentences(f, say, n)
    return out


def _more_sentences(f, say, n):
    """The older figures and the practical tests of card v7."""
    side_es = {"left": "izquierda", "right": "derecha"}
    if f["endurance"]:
        e = f["endurance"]
        same = e["far_kmh"] == e["kmh"]
        full = (f" and {n(e['full_minutes'], 1)} min at full throttle", f" y {n(e['full_minutes'], 1)} min a todo motor") if e["full_minutes"] else ("", "")
        doubt = (" The slow figure rests on the engine model's part-throttle fuel use, which has not been checked against a measurement.", " La cifra lenta depende del consumo a medio gas del modelo de motor, que no se ha contrastado con una medida.") if e["glow"] else ("", "")
        say("Endurance", "Autonomía", f"Level at {n(e['kmh'])} km/h it stays up {n(e['minutes'])} min{full[0]}, keeping {n(100 * e['reserve'])} % in reserve. A normal flight falls in between.{'' if same else ' It goes farthest at ' + n(e['far_kmh']) + ' km/h.'}{doubt[0]}",
            f"Nivelado a {n(e['kmh'])} km/h aguanta {n(e['minutes'])} min{full[1]}, guardando un {n(100 * e['reserve'])} % de reserva. Un vuelo normal queda en medio.{'' if same else ' Llega más lejos a ' + n(e['far_kmh']) + ' km/h.'}{doubt[1]}")
    if f["turn_stall"]:
        t = f["turn_stall"]
        en, sp = {"outside": ("rolls out of the turn", "se sale del giro"), "inside": ("tightens into the turn", "se mete más en el giro"), "both": ("may roll either way", "puede caer a cualquier lado")}[t["side"]]
        say("Stall in a turn", "Pérdida en giro", f"Pulled too hard in a {n(t['bank'])}° turn it {en}, {n(t['worst'])}° in the first second, and loses up to {n(t['height'])} m.",
            f"Si tiras demasiado en un giro a {n(t['bank'])}°, {sp}, {n(t['worst'])}° en el primer segundo, y pierde hasta {n(t['height'])} m.")
    if f["crossed_stall"]:
        t = f["crossed_stall"]
        say("Stall with crossed controls", "Pérdida con mandos cruzados", f"Half rudder with opposite aileron makes the stall worse: it rolls {n(t['roll'])}° in the first second and loses up to {n(t['height'])} m. Do not do it on final." if t["roll"] >= 45 else f"With half rudder and opposite aileron the stall stays mild: {n(t['roll'])}° in the first second and {n(t['height'])} m lost.",
            f"Medio timón con alerón contrario empeora la pérdida: alabea {n(t['roll'])}° en el primer segundo y pierde hasta {n(t['height'])} m. No lo hagas en la final." if t["roll"] >= 45 else f"Con medio timón y alerón contrario la pérdida sigue siendo suave: {n(t['roll'])}° en el primer segundo y {n(t['height'])} m perdidos.")
    if f["rudder"] and f["rudder"]["slip"] < 2:
        say("Rudder", "Timón", "The rudder stick does almost nothing: turn it with the ailerons.", "La palanca de timón no hace casi nada: gíralo con los alerones.")
    elif f["rudder"]:
        r = f["rudder"]
        with_it = r["bank"] >= 10
        say("Rudder", "Timón", f"Rudder alone rolls it {'the same way' if with_it else ('hardly at all' if abs(r['bank']) < 10 else 'the opposite way')}: {n(abs(r['bank']))}° of bank in under three seconds, with up to {n(r['slip'])}° of sideslip.",
            f"El timón solo {'lo alabea hacia el mismo lado' if with_it else ('casi no lo alabea' if abs(r['bank']) < 10 else 'lo alabea hacia el lado contrario')}: {n(abs(r['bank']))}° en menos de tres segundos, con hasta {n(r['slip'])}° de derrape.")
    if f["power_step"]:
        p = f["power_step"]
        if p["inverted_s"]:
            say("Throttle", "Golpe de motor", f"Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in {n(p['inverted_s'], 1)} s. Add power with some down elevator ready.",
                f"Si abres todo el motor sin tocar el elevador, sube tanto que pasa de invertido en {n(p['inverted_s'], 1)} s. Mete motor con algo de elevador abajo preparado.")
        else:
            say("Throttle", "Golpe de motor", f"Opened to full throttle without touching the elevator, it ends climbing at {n(p['path_deg'])}°.", f"Si abres todo el motor sin tocar el elevador, acaba subiendo a {n(p['path_deg'])}°.")
    if f["free_turn"]:
        t = f["free_turn"]
        word = {"levels itself": ("levels itself", "se nivela solo"), "tightens": ("tightens the turn", "cierra el giro"), "keeps the bank": ("keeps the bank", "mantiene el alabeo")}
        en = f"it {word[t['right']][0]}" if t["right"] == t["left"] else f"to the right it {word[t['right']][0]}, to the left it {word[t['left']][0]}"
        sp = word[t["right"]][1] if t["right"] == t["left"] else f"a la derecha {word[t['right']][1]}, a la izquierda {word[t['left']][1]}"
        say("Hands off in a turn", "Giro sin manos", f"Released at {n(t['bank'])}° of bank, {en}. The worst side loses {n(t['height'])} m in ten seconds.", f"Si sueltas a {n(t['bank'])}° de alabeo, {sp}. El peor lado pierde {n(t['height'])} m en diez segundos.")
    if f["outside_loop_m"]:
        say("Outside loop", "Looping por fuera", f"It completes an outside loop, {n(f['outside_loop_m'])} m deep, reaching {n(f['outside_g'], 1)} g.", f"Completa un looping por fuera de {n(f['outside_loop_m'])} m, llegando a {n(f['outside_g'], 1)} g.")
    if f["immelmann_m"] or f["split_s_m"]:
        en, sp = [], []
        if f["immelmann_m"]:
            en.append(f"An Immelmann gains {n(f['immelmann_m'])} m.")
            sp.append(f"Un Immelmann gana {n(f['immelmann_m'])} m.")
        if f["split_s_m"]:
            en.append(f"A split S from cruise speed loses {n(f['split_s_m'])} m: have more than that below you.")
            sp.append(f"Un medio tonel con medio looping hacia abajo pierde {n(f['split_s_m'])} m: ten más que eso debajo.")
        say("Immelmann and split S", "Immelmann y split S", " ".join(en), " ".join(sp))
    if f["slow_roll"]:
        r = f["slow_roll"]
        point = (f" In a four-point roll it overshoots a stop by up to {n(r['point_deg'])}°.", f" En un tonel a cuatro puntos se pasa de la parada hasta {n(r['point_deg'])}°.") if r.get("point_deg") is not None else ("", "")
        say("Slow and point rolls", "Toneles lentos y a puntos", f"A {n(r['time_s'], 1)} s slow roll wanders {n(r['height_m'], 1)} m in height with corrections.{point[0]}", f"Un tonel lento de {n(r['time_s'], 1)} s se mueve {n(r['height_m'], 1)} m en altura, corrigiendo.{point[1]}")
    if f["snap"]:
        r = f["snap"]
        if not r["stalled"]:
            say("Snap roll", "Tonel rápido (snap)", "Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.", "Con elevador y timón a fondo el ala no entra en pérdida a la velocidad de entrada: hace un tonel volado, no uno rápido.")
        elif r["short_deg"] < 45:
            say("Snap roll", "Tonel rápido (snap)", f"It snaps at up to {n(r['dps'])}° per second and loses {n(r['height'])} m.", f"Hace el tonel rápido a hasta {n(r['dps'])}° por segundo y pierde {n(r['height'])} m.")
        else:
            say("Snap roll", "Tonel rápido (snap)", f"The snap starts, at up to {n(r['dps'])}° per second, but the rotation dies {n(r['short_deg'])}° before the turn is complete on its worse side.", f"El tonel rápido arranca, a hasta {n(r['dps'])}° por segundo, pero la rotación se apaga {n(r['short_deg'])}° antes de completar la vuelta en su peor lado.")
    if f["stall_turn"]:
        r = f["stall_turn"]
        if r["good"]:
            say("Stall turn", "Caída de ala", f"This pilot got a clean pivot in {n(r['good'])} of {n(r['tries'])} tries.", f"Este piloto consiguió un pivote limpio en {n(r['good'])} de {n(r['tries'])} intentos.")
        else:
            say("Stall turn", "Caída de ala", f"This pilot got no clean pivot in {n(r['tries'])} tries: full rudder at walking pace was not enough by itself.", f"Este piloto no logró un pivote limpio en {n(r['tries'])} intentos: el timón a fondo casi parado no bastó por sí solo.")
    if f["hover"]:
        h = f["hover"]
        if h["held"]:
            if h["torque_dps"] is None:
                spin = ("", "")
            elif h["wake_over_wing"]:
                spin = (f" With the ailerons released, engine torque turns it at {n(abs(h['torque_dps']))}° per second.", f" Si sueltas los alerones, el par del motor lo gira a {n(abs(h['torque_dps']))}° por segundo.")
            else: # without the wake the wing hardly damps the roll, so the rate is not the aircraft's
                spin = (" The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.", " No se da la velocidad de giro por par: este modelo no tiene estela de hélice sobre el ala que lo frene.")
            say("Hover", "Colgado de la hélice", f"It hangs on the propeller at {n(100 * h['throttle'])} % throttle, holding {n(100 * abs(h['aileron']))} % of aileron against the engine torque.{spin[0]}",
                f"Se cuelga de la hélice con un {n(100 * h['throttle'])} % de motor, con un {n(100 * abs(h['aileron']))} % de alerón contra el par del motor.{spin[1]}")
        else:
            say("Hover", "Colgado de la hélice", f"This pilot could not keep it hanging on the propeller: it lasted {n(h['seconds'], 1)} s.", f"Este piloto no pudo mantenerlo colgado de la hélice: duró {n(h['seconds'], 1)} s.")
    if f["harrier"]:
        h = f["harrier"]
        if h["held"]:
            say("Harrier", "Harrier", f"It flies nose-high at {n(h['pitch'])}° and {n(h['kmh'])} km/h without rocking its wings.", f"Vuela con el morro a {n(h['pitch'])}° y {n(h['kmh'])} km/h sin mecer las alas.")
        else:
            say("Harrier", "Harrier", "This pilot could not hold a harrier: a wing let go first.", "Este piloto no pudo sostener un harrier: antes soltó un ala.")
    if f["go_around"]:
        r = f["go_around"]
        say("Going around", "Motor y al aire", f"Going around from {n(r['from_m'])} m it dips to {n(r['low_m'], 1)} m and is back at 15 m in {n(r['time_s'], 1)} s, even opening the throttle slowly." if not r["touched"] else f"Going around from {n(r['from_m'])} m it touches the ground before it climbs: decide earlier.",
            f"Al frustrar desde {n(r['from_m'])} m baja a {n(r['low_m'], 1)} m y vuelve a 15 m en {n(r['time_s'], 1)} s, incluso abriendo el motor despacio." if not r["touched"] else f"Al frustrar desde {n(r['from_m'])} m toca el suelo antes de subir: decide antes.")
    if f["crosswind_kmh"] is not None and f["crosswind_kmh"] < 2:
        say("Crosswind", "Viento cruzado", "It cannot slip, so in a crosswind it has to land pointing into the wind.", "No puede derrapar, así que con viento cruzado tiene que aterrizar con el morro hacia el viento.")
    elif f["crosswind_kmh"]:
        say("Crosswind", "Viento cruzado", f"In a steady slip at {n(f['slip_speed_kmh'])} km/h it holds its track against {n(f['crosswind_kmh'])} km/h of crosswind, with {n(f['slip_bank'])}° of bank.",
            f"En derrape estable a {n(f['slip_speed_kmh'])} km/h mantiene la trayectoria con {n(f['crosswind_kmh'])} km/h de viento cruzado, con {n(f['slip_bank'])}° de alabeo.")
    if f["gust"]:
        g = f["gust"]
        say("Gusts", "Ráfagas", f"A gust of {n(3.6 * g['mps'])} km/h from below adds {n(g['load'], 2)} g and lifts it {n(g['height'], 1)} m. The same gust from the side tips it {n(g['bank'])}°, sticks released.",
            f"Una ráfaga de {n(3.6 * g['mps'])} km/h desde abajo añade {n(g['load'], 2)} g y lo sube {n(g['height'], 1)} m. La misma de lado lo inclina {n(g['bank'])}°, con los mandos sueltos.")
    if f["engine_cut"]:
        c = f["engine_cut"]
        if c["stalls_after_s"]:
            say("Engine out in the climb", "Parada en subida", f"If the engine stops in a full-power climb, {n(c['stalls_after_s'], 1)} s without lowering the nose ends in a stall and {n(c['lost_m'])} m lost ten seconds after the cut.", f"Si el motor se para en subida a fondo, {n(c['stalls_after_s'], 1)} s sin bajar el morro acaban en pérdida y {n(c['lost_m'])} m menos diez segundos después de la parada.")
        else:
            say("Engine out in the climb", "Parada en subida", f"If the engine stops in a full-power climb, it still flies after {n(c['waited_s'], 1)} s without a reaction.", f"Si el motor se para en subida a fondo, sigue volando tras {n(c['waited_s'], 1)} s sin reaccionar.")
    if f["turn_back_m"]:
        say("Turning back", "Volver a la pista", f"With the engine stopped, turning around costs at least {n(f['turn_back_m'])} m, at {n(f['turn_back_bank'])}° of bank.", f"Con el motor parado, dar la vuelta cuesta como mínimo {n(f['turn_back_m'])} m, a {n(f['turn_back_bank'])}° de alabeo.")
    if f["dead_stick"]:
        d = f["dead_stick"]
        idle = (f" At idle the propeller still helps: {n(f['glide'], 1)} to 1.", f" A ralentí la hélice aún ayuda: {n(f['glide'], 1)} a 1.") if f["glide"] and f["glide"] > 1.15 * d["ratio"] else ("", "")
        if d["turbine"]:
            idle = (" The turbine was at idle, because the simulator cannot cut a running one yet.", " La turbina iba a ralentí, porque el simulador aún no puede cortar una en marcha.")
        elif d["still_prop"] and d["still_prop_drag"]: # FWU-44a
            idle = (" The propeller stands still and brakes the glide.", " La hélice queda parada y frena el planeo.")
        elif d["still_prop"]: # app/physics/propulsion.gd: without propeller.stopped_drag a still propeller makes no force
            idle = (" The propeller stands still and this model gives it no drag, so a real one glides less.", " La hélice queda parada y este modelo no le da resistencia, así que uno real planea menos.")
        say("Dead-stick landing", "Aterrizaje sin motor", f"It glides {n(d['ratio'], 1)} to 1 with the engine stopped at {n(d['glide_kmh'])} km/h and touches at {n(d['touch_kmh'])} km/h.{idle[0]}", f"Planea {n(d['ratio'], 1)} a 1 con el motor parado a {n(d['glide_kmh'])} km/h y toca a {n(d['touch_kmh'])} km/h.{idle[1]}")


def reasons(f, lang):
    """[(title, value, meaning)]: the plain physics behind the flown numbers. Derived with constant sea-level density,
    as the simulator flies it. Each needs only numbers that this aircraft has."""
    es = lang == "es"
    n = lambda x, d=0: num(x, d, lang)
    out = []

    def add(en, spanish):
        out.append(spanish if es else en)

    if f["cl_max"] and "mush" in str(f["stall_break"]):
        add(("What sets its slowest speed", f"CL {n(f['cl_max'], 2)}", f"Each dm² of wing carries {n(f['wing_load_gdm2'])} g. The elevator runs out before the wing stalls, so this is the lift the elevator can ask for, not the most the wing could give."),
            ("Qué fija su velocidad más lenta", f"CL {n(f['cl_max'], 2)}", f"Cada dm² de ala carga {n(f['wing_load_gdm2'])} g. El elevador se acaba antes de que el ala entre en pérdida, así que esta es la sustentación que el elevador puede pedir, no la máxima del ala."))
    elif f["cl_max"]:
        lighter = 3.6 * math.sqrt(0.8) * f["stall_kmh"] / 3.6
        add(("Why it stalls there", f"CL max {n(f['cl_max'], 2)}", f"Each dm² of wing carries {n(f['wing_load_gdm2'])} g, and this is the most the wing can lift. With 20 % less weight the stall would drop from {n(f['stall_kmh'])} to {n(lighter)} km/h."),
            ("Por qué entra en pérdida ahí", f"CL máx {n(f['cl_max'], 2)}", f"Cada dm² de ala carga {n(f['wing_load_gdm2'])} g, y eso es lo más que el ala puede levantar. Con un 20 % menos de peso la pérdida bajaría de {n(f['stall_kmh'])} a {n(lighter)} km/h."))
    if f["speed_ratio"]:
        add(("How hard it can pull", f"{n(f['speed_ratio'] ** 2)} g", "The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold."),
            ("Cuánto puede tirar", f"{n(f['speed_ratio'] ** 2)} g", "La carga que el ala puede dar a velocidad máxima antes de la pérdida: el cuadrado de la máxima entre la pérdida. Tira con cuidado cuando va rápido. El simulador no comprueba si la estructura real aguantaría."))
    if f["drag_share"]:
        add(("What stops it accelerating", f"{n(100 * f['drag_share'])} %", f"Drag at top speed as a share of its weight. Standing still the engine pulls {n(100 * f['thrust_weight'])} % of the weight, but the propeller or fan loses thrust with speed until both meet." if f["thrust_weight"] else "Drag at top speed as a share of its weight. That is all the thrust left at that speed."),
            ("Qué le impide correr más", f"{n(100 * f['drag_share'])} %", f"La resistencia a velocidad máxima, como parte de su peso. Parado, el motor tira un {n(100 * f['thrust_weight'])} % del peso, pero la hélice o turbina pierde empuje con la velocidad hasta que se igualan." if f["thrust_weight"] else "La resistencia a velocidad máxima, como parte de su peso. Es todo el empuje que queda a esa velocidad."))
    if f["turn_lift_share"]:
        share = f["turn_lift_share"]
        en, sp = (("The wing is close to its limit: more power would not tighten the turn much.", "El ala está cerca de su límite: con más motor apenas giraría más cerrado.") if share >= 0.8 else
                  ("The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.", "El siguiente alabeo se perdió con sustentación de sobra, así que el ala no es el límite. Esta prueba no distingue si faltó motor o control.") if f["turn_limit_found"] else
                  ("It held the steepest bank tested, so it may turn tighter.", "Aguantó el alabeo más inclinado que se probó, así que quizá gire más cerrado."))
        add(("Lift used in the tight turn", f"{n(100 * share)} %", "Of the most the wing can give, in the tightest level turn. " + en), ("Sustentación usada en el giro cerrado", f"{n(100 * share)} %", "De lo máximo que puede dar el ala, en el giro nivelado más cerrado. " + sp))
    if f["helix"]:
        add(("How well the ailerons work", n(f["helix"], 3), "The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07."),
            ("Cuánto trabajan los alerones", n(f["helix"], 3), "La velocidad de la punta del ala al alabear, entre la de vuelo, con todo el alerón (pb/2V). Compara aviones de cualquier tamaño y velocidad. Para aviones reales, NACA pedía al menos 0,07."))
    if f["gust"] and f["gust_simple_g"]:
        add(("How it takes a gust", f"{n(f['gust']['load'], 2)} g", f"If the same gust hit all at once it would add {n(f['gust_sudden_g'], 1)} g. This one builds up in {n(f['gust']['duration_s'] / 2, 1)} s, and the aircraft starts rising with it in {n(f['gust_follow_s'], 2)} s. Simple theory for that gives {n(f['gust_simple_g'], 2)} g; turning its nose to the wind changes it a little."),
            ("Cómo recibe una ráfaga", f"{n(f['gust']['load'], 2)} g", f"Si la misma ráfaga llegara de golpe añadiría {n(f['gust_sudden_g'], 1)} g. Esta crece en {n(f['gust']['duration_s'] / 2, 1)} s, y el avión empieza a subir con ella en {n(f['gust_follow_s'], 2)} s. La teoría sencilla para eso da {n(f['gust_simple_g'], 2)} g; que el morro gire hacia el viento lo cambia un poco."))
    if f["useful_power"]:
        add(("Where the battery goes", f"{n(100 * f['useful_power'])} %", "The part of the battery's power that pushes the aircraft at twice the stall speed. The rest is lost in the propeller, the motor and the speed controller."),
            ("A dónde va la batería", f"{n(100 * f['useful_power'])} %", "La parte de la potencia de la batería que empuja el avión al doble de la velocidad de pérdida. El resto se pierde en la hélice, el motor y el variador."))
    if f["endurance"] and f["endurance"]["ratio"]:
        e = f["endurance"]
        add(("What speed costs", f"{n(e['ratio'], 1)} times", f"Fuel or charge used per minute at full throttle, against the slowest speed tested ({n(e['slow_kmh'])} km/h)."),
            ("Lo que cuesta la velocidad", f"{n(e['ratio'], 1)} veces", f"Combustible o carga por minuto a todo motor, frente a la velocidad más lenta probada ({n(e['slow_kmh'])} km/h)."))
    return out
