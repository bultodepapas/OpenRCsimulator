"""Recheck the toy display against the requested load and retained draws."""
import math

import catalog
from club_evidence import image_matches, capture_matches, number


def _vector(record, key):
    xyz = record[key]
    if not isinstance(xyz, list) or len(xyz) != 3 or not all(type(v) in (int, float) and math.isfinite(v) for v in xyz):
        raise ValueError(f"invalid firework {key}")
    return xyz


def _proxy_clearance(proxy, point):
    """Invert the field's NED transform. The camera sweep pads each box face separately."""
    if not isinstance(proxy["id"], str) or not proxy["id"]:
        raise ValueError("missing obstacle ID")
    x, y, z = point
    n, e, d = -z - number(proxy, "north"), x - number(proxy, "east"), -y - number(proxy, "down")
    if proxy["shape"] == "box":
        s, c = number(proxy, "sin_heading"), number(proxy, "cos_heading")
        half = [number(proxy, k) for k in ("half_x", "half_down", "half_z")]
        if min(half) > 0 and abs(math.hypot(s, c) - 1) < 1e-6:
            return max(abs(v) - h for v, h in zip((e*c - n*s, d, n*c + e*s), half))
    elif proxy["shape"] == "capsule":
        radius, half = number(proxy, "radius"), number(proxy, "half_length")
        if radius > 0 and half >= 0:
            return math.hypot(n, e, max(0, abs(d) - half)) - radius
    raise ValueError("invalid firework obstacle geometry")


def _contact(record, phase, aircraft=catalog.CORSAIR):
    # Only the original Corsair used fixed-size toys before scale was recorded.
    if "size_factor" not in record and aircraft == catalog.CORSAIR:
        scale = 1.0
    else:
        scale = number(record, "size_factor")
    if scale <= 0 or (aircraft == catalog.CORSAIR and not math.isclose(scale, 1.0, abs_tol=1e-5)):
        raise ValueError("invalid firework size")
    radius = 0.04 * scale
    start, end = number(record, "launch_s"), number(record, "impact_s")
    elapsed = end - start
    launch, impact, cleared = (record[k] for k in ("launch_tick", "impact_tick", "cleared_tick"))
    # The solver finds contact between ticks. Presentation observes it and frees
    # the display within one frame (project.godot allows at most 12 steps).
    if (not all(type(t) is int for t in (launch, impact, cleared))
            or not phase["start_sim_s"] <= start < end <= phase["end_sim_s"] or elapsed > 20.001
            or not phase["start_tick"] <= launch < impact < cleared <= phase["end_tick"]
            or abs(launch - 240 * start) > 1e-6 or not -1e-6 <= impact - 240 * end <= 12.000001
            or not -1e-6 <= cleared - 240 * (end + 2.8) <= 12.000001 or record["voice_freed"] is not True):
        raise ValueError("invalid firework launch, contact or cleanup tick")
    origin, velocity, point = (_vector(record, k) for k in ("launch_m", "velocity_mps", "impact_m"))
    predicted = [p + v * elapsed for p, v in zip(origin, velocity)]
    predicted[1] -= 4.905 * elapsed**2
    # Allow the vertical snap at the last bisection, plus render-space rounding.
    if math.dist(predicted, point) > 0.015:
        raise ValueError("firework contact disagrees with launch path")
    height = number(record, "surface_y_m")
    clearance = point[1] - height
    if record["surface"] == "obstacle":
        if clearance < radius - 0.002:
            raise ValueError("firework obstacle contact below the field")
        clearance = _proxy_clearance(record["proxy"], point)
    elif record["surface"] not in ("ground", "water") or "proxy" in record:
        raise ValueError("invalid firework contact surface")
    if abs(clearance - radius) > 0.005:
        raise ValueError("firework missed the reported surface")
    return start, end


def check(directory, manifest, requested, runtime, phases):
    if catalog.FIREWORKS not in (manifest["id"], requested["id"]):
        return None
    keys = ("id", "aircraft", "start", "phases", "fireworks", "salvo", "firework_vfx", "captures", "headless", "resolution")
    if any(manifest.get(k) != requested.get(k) for k in keys):
        raise ValueError("flight differs from requested firework manifest")
    maneuver = {catalog.HELICOPTER: "rotor_hover", catalog.AIRSHIP: "airship_cruise"}.get(manifest["aircraft"], "recover")
    phase, = (p for p in phases if p["name"] == maneuver)
    data = phase["fireworks"]
    load, mode, salvo = manifest["fireworks"], manifest["firework_vfx"], manifest["salvo"]
    selection = runtime["identity"]["selection"]
    if selection["aircraft"] != manifest["aircraft"] or selection["start"] != manifest["start"]:
        raise ValueError("Home selection differs from requested firework aircraft or start")
    if (phase["status"] != "complete" or data["cleared"] is not True or data["loadout"] != load
            or selection["fireworks"] != load or data["salvo"] is not salvo or data["vfx"] != mode):
        raise ValueError("incomplete display or changed load")
    expected = catalog.firework_sequence(manifest)
    launches = data["launches"]
    if [r["kind"] for r in launches] != expected:
        raise ValueError("wrong release count or order")
    counts = {"standard": (60, 128), "high": (108, 256), "off": (0, 0), "reduced": (0, 0)}
    trail, paper = counts[mode]
    windows = {}
    contacts = {}
    for i, record in enumerate(launches):
        kind, slot = record["kind"], record["slot"]
        first = 2 if load == "both" and kind == "rocket" else 0
        if type(slot) is not int or slot in contacts or not first <= slot < first + (2 if kind == "bomb" else 4):
            raise ValueError("duplicate or wrong firework rack")
        start, end = _contact(record, phase, manifest["aircraft"])
        contacts[slot] = record["surface"]
        if i and ((salvo and start != launches[0]["launch_s"]) or (not salvo and start - launches[i-1]["launch_s"] < .699)):
            raise ValueError("unexpected release interval")
        cue = "whistle.wav" if kind == "bomb" else "whoosh.wav"
        if record["cue"] != cue or record["pop"] != "pop.wav":
            raise ValueError("missing launch or impact audio")
        if (type(record["trail"]) is not int or type(record["confetti"]) is not int
                or (record["trail"], record["confetti"]) != (trail, paper)):
            raise ValueError("particle counts differ from requested VFX")
        if manifest["captures"]:
            windows.setdefault(f"firework-{kind}-launch.jpg", {})[slot] = start + .119, end
            windows.setdefault(f"firework-{kind}-impact.jpg", {})[slot] = end + .349, end + 2.8
    photos = data["photos"]
    if (sorted(s["file"] for s in photos) != sorted(windows)
            or sorted(p.name for p in directory.glob("firework-*.jpg")) != sorted(windows)):
        raise ValueError("missing, duplicate or unexpected firework image")
    frame = -1
    for sample in photos:
        path = directory / sample["file"]
        slot = sample["slot"]
        if type(slot) is not int or slot not in windows[path.name]:
            raise ValueError("capture targets the wrong firework rack")
        a, b = windows[path.name][slot]
        if (type(sample["frame"]) is not int or sample["frame"] <= frame or not a <= number(sample, "time_s") < b
                or not image_matches(path, sample, manifest["resolution"])
                or not capture_matches(sample["capture"], path.stat().st_size, phase)):
            raise ValueError("invalid firework capture: " + path.name)
        frame = sample["frame"]
    return dict(loadout=load, salvo=salvo, vfx=mode, launches=len(launches), impacts=len(contacts),
                surfaces=sorted(set(contacts.values())), cleared_tick=max(r["cleared_tick"] for r in launches),
                confetti_per_impact=paper, audio="streams_observed_master_muted", images=sorted(windows),
                visual="review_required" if windows else "not_collected")
