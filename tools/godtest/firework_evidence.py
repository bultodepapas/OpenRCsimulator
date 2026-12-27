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


def _drag_contact(record, origin, velocity, point, start, end, scale):
    """Reconstruct boost and coast as separate constant-acceleration intervals with linear drag."""
    if record["motion"] != "drag_v1":
        raise ValueError("unknown firework motion")
    rocket = record["kind"] == "rocket"
    drag = .14 if rocket else .10
    burn = .40 if rocket else 0.
    radius = (.024 if rocket else .043) * scale
    half_length = (.126 if rocket else .087) * scale
    forward, up = (_vector(record, k) for k in ("rail_forward", "rail_up"))
    wind, boost = (_vector(record, k) for k in ("wind_mps", "boost_mps2"))
    if (abs(math.hypot(*forward) - 1) > 1e-5 or abs(math.hypot(*up) - 1) > 1e-5
            or abs(sum(a*b for a, b in zip(forward, up))) > 1e-5
            or math.dist(boost, [v * (37.5 if rocket else 0.) for v in forward]) > 1e-4
            or abs(number(record, "drag_per_s") - drag) > 1e-7 or abs(number(record, "burn_s") - burn) > 1e-7
            or abs(number(record, "hit_radius_m") - radius) > 1e-6):
        raise ValueError("invalid firework rail, propulsion or radius")

    def path(t):
        pos, vel = origin, velocity
        for duration, thrust in ((min(t, burn), boost), (max(0., t - burn), (0., 0., 0.))):
            if not duration:
                continue
            f = -math.expm1(-drag * duration) / drag
            q = (duration - f) / drag
            acc = [a + g - drag * (v - w) for a, g, v, w in zip(thrust, (0., -9.81, 0.), vel, wind)]
            pos = [p + v * duration + a * q for p, v, a in zip(pos, vel, acc)]
            vel = [v + a * f for v, a in zip(vel, acc)]
        return pos, vel

    sample = number(record, "sample_s")
    if not start < sample < end or not math.dist(path(sample - start)[0], _vector(record, "sample_m")) <= .015:
        raise ValueError("firework in-flight sample disagrees with launch path")
    predicted, tangent = path(end - start)
    if not math.dist(predicted, point) <= .015:
        raise ValueError("firework contact disagrees with launch path")
    # The surface test uses the center of a sphere along the body's axis.
    offset = _vector(record, "hit_offset_m")
    subdivisions = 3 if record["surface"] == "obstacle" else 1
    reach = math.hypot(*offset)
    if not any(abs(reach - half_length * i / subdivisions) <= 1e-5 for i in range(subdivisions + 1)):
        raise ValueError("firework contact outside the tested spheres")
    speed = math.hypot(*tangent)
    if speed * speed > .001:
        axis = [v / speed for v in tangent]
        along = sum(a*b for a, b in zip(offset, axis))
        if math.dist(offset, [v * along for v in axis]) > .001:
            raise ValueError("firework contact off the body axis")
    return [p + d for p, d in zip(point, offset)], radius


def _contact(record, phase, aircraft=catalog.CORSAIR):
    # Only the original Corsair used fixed-size toys before scale was recorded.
    if "motion" not in record and "size_factor" not in record and aircraft == catalog.CORSAIR:
        scale = 1.0
    else:
        scale = number(record, "size_factor")
    if scale <= 0 or (aircraft == catalog.CORSAIR and not math.isclose(scale, 1.0, abs_tol=1e-5)):
        raise ValueError("invalid firework size")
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
    if "motion" in record:
        point, radius = _drag_contact(record, origin, velocity, point, start, end, scale)
    else:
        if record.keys() & {"wind_mps", "boost_mps2", "drag_per_s", "burn_s", "hit_radius_m", "hit_offset_m"}:
            raise ValueError("missing firework motion version")
        radius = 0.04 * scale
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


def _observations(record, previous, headless):
    shot, generation = record["shot_id"], record["generation"]
    if (type(shot) is not int or shot < 1 or type(generation) is not int or generation < 0
            or (previous and (generation != previous["generation"] or shot <= previous["shot_id"]))
            or record["motion_backend"] not in ("native", "gdscript_reference")):
        raise ValueError("invalid firework release identity or motion backend")
    finish = record["finish"]
    burst = [p + d for p, d in zip(record["impact_m"], record["hit_offset_m"])]
    if record["surface"] != "obstacle":
        burst[1] = record["surface_y_m"]
    if (finish["result"] != record.get("proxy", {}).get("kind", "surface")
            or abs(number(finish, "time_s") - record["impact_s"]) > 1e-6
            or math.dist(_vector(finish, "point_m"), burst) > .002):
        raise ValueError("firework finish disagrees with observed contact")
    for stage in ("launch_view", "impact_view"):
        view = record[stage]
        origin, bounds, blocked = (view[k] for k in ("origin_in_frustum", "bounds_in_frustum", "proxy_occluded"))
        if (not isinstance(view["view"], str) or not view["view"]
                or any(v is not None and type(v) is not bool for v in (origin, bounds, blocked))
                or (blocked is True) != bool(view.get("proxy_id"))):
            raise ValueError("invalid firework camera observation")
        if headless:
            if any(v is not None for v in (origin, bounds, blocked)):
                raise ValueError("headless firework view claimed visibility")
        else:
            _vector(view, "eye_m")
            if (origin is None or (bounds is None) != (stage == "impact_view" and not record["confetti"])
                    or not 0 < number(view, "fov_deg") < 180 or abs(math.hypot(*_vector(view, "forward")) - 1) > 1e-5):
                raise ValueError("missing or invalid firework camera projection")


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
    if (phase["status"] != "complete" or data["cleared"] is not True or "photo_error" in data or data["loadout"] != load
            or selection["fireworks"] != load or data["salvo"] is not salvo or data["vfx"] != mode):
        raise ValueError("incomplete display or changed load")
    expected = catalog.firework_sequence(manifest)
    launches = data["launches"]
    if [r["kind"] for r in launches] != expected:
        raise ValueError("wrong release count or order")
    if any(r.get("motion") != launches[0].get("motion") for r in launches):
        raise ValueError("mixed firework motion versions")
    if "motion" in launches[0] and manifest["captures"] and data.get("photos_complete") is not True:
        raise ValueError("incomplete firework captures")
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
        if "motion" in record:
            _observations(record, launches[i-1] if i else None, manifest["headless"])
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
    frame, previous_s = -1, -math.inf
    for sample in photos:
        path = directory / sample["file"]
        slot = sample["slot"]
        if type(slot) is not int or slot not in windows[path.name]:
            raise ValueError("capture targets the wrong firework rack")
        a, b = windows[path.name][slot]
        time_s = number(sample, "time_s")
        due = number(sample, "due_s") if "due_s" in sample else time_s
        if (type(sample["frame"]) is not int or sample["frame"] <= frame or time_s < previous_s
                or not a <= due <= time_s < b
                or not image_matches(path, sample, manifest["resolution"])
                or not capture_matches(sample["capture"], path.stat().st_size, phase)):
            raise ValueError("invalid firework capture: " + path.name)
        frame, previous_s = sample["frame"], time_s
    return dict(loadout=load, salvo=salvo, vfx=mode, launches=len(launches), impacts=len(contacts),
                surfaces=sorted(set(contacts.values())), cleared_tick=max(r["cleared_tick"] for r in launches),
                confetti_per_impact=paper, audio="streams_observed_master_muted", images=sorted(windows),
                visual="review_required" if windows else "not_collected")
