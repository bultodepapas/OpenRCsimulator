"""Versioned experimental physical-course presets and admission checks.

The pilot and evidence collector do not change vehicle dynamics. A preset is a
requested experiment, not evidence that its controller, handling or hardware is
qualified. Old scenarios carry no course object and remain unchanged.
"""
from __future__ import annotations

FORMAT = "openrc-godtest-course-v1"
STIK = "jensen-das-ugly-stik-60"
DRONE = "openrc-fpv5-x1"
CARS = ("mt8-bisonte", "monster-car-2")
TRACKS = ("openrc-practice-oval-1", "openrc-tower-sprint-1")
CAR_TRACK = "bisonte-dirt-circuit"
RUNWAY = "club-field-runway"
COURSE_PHASES = {"runway_takeoff": "takeoff", "drone_race": "drone_course", "car_track": "car_course"}


def newcases() -> dict[str, dict]:
    """Twenty deterministic distinct physical workload requests for catalog.SCENARIOS."""
    result = {}
    runway_course = {"format": FORMAT, "kind": "runway_takeoff", "course_id": RUNWAY,
                     "mode": "takeoff", "min_ground_ticks": 120, "liftoff_clear_ticks": 120,
                     "max_start_speed_mps": 0.05, "min_ground_displacement_m": 0.5, "min_climb_agl_m": 18.0,
                     "max_lateral_m": "runway_half_width",
                     "contact_policy": "observe_roll_rebounds_reject_post_liftoff"}
    for weather in ("calm", "steady", "crosswind", "gusty"):
        result["runway-takeoff-" + weather] = {
            "aircraft": STIK, "start": "runway", "weather": weather,
            "phases": ["startup", "selection", "loading", "takeoff", "home", "shutdown"],
            "timeout_s": 600, "phase_timeout_s": 420, "course": dict(runway_course)}
    for prefix, course_id in (("oval", TRACKS[0]), ("tower", TRACKS[1])):
        for mode, laps in (("lap", 1), ("race", 3)):
            result[f"drone-{prefix}-{mode}"] = {
                "aircraft": DRONE, "start": "runway", "camera": "fpv", "sample_s": 5,
                "phases": ["startup", "selection", "loading", "drone_course", "home", "shutdown"],
                "timeout_s": 900, "phase_timeout_s": 600,
                "course": {"format": FORMAT, "kind": "drone_race", "course_id": course_id,
                           "mode": mode, "laps": laps, "target_speed_mps": 7.0, "contact_policy": "reject"}}
    for prefix, vehicle in (("bisonte", CARS[0]), ("nitro", CARS[1])):
        for pace, speed in (("slow", 2.3), ("fast", 4.55)):
            for mode in ("circuit", "tabletop", "step_up"):
                result[f"{prefix}-{pace}-{mode}"] = {
                    "aircraft": vehicle, "start": "track", "camera": "chase", "sample_s": 4,
                    "phases": ["startup", "selection", "loading", "car_course", "home", "shutdown"],
                    "timeout_s": 900, "phase_timeout_s": 600,
                    "course": {"format": FORMAT, "kind": "car_track", "course_id": CAR_TRACK,
                               "mode": mode, "pace": pace, "target_speed_mps": speed, "laps": 1,
                               "pace_min_ratio": 0.9, "pace_max_ratio": 1.3, "pace_hold_ticks": 120,
                               "min_airborne_ticks": 20 if pace == "fast" and mode != "circuit" else 0,
                               "settle_ticks": 120, "stop_speed_mps": 0.3, "contact_policy": "reject_damage"}}
    return result


def validate(manifest: dict) -> None:
    """Raise on an unsupported new course; a legacy manifest is unaffected.

    The per-kind closed shapes intentionally avoid silently accepting fields a
    controller cannot execute. Varying profiles requires a new reviewed version.
    """
    if not isinstance(manifest, dict):
        raise ValueError("manifest must be an object")
    if "course" not in manifest:
        return
    course = manifest["course"]
    if not isinstance(course, dict) or course.get("format") != FORMAT:
        raise ValueError("invalid course format")
    kind = course.get("kind")
    required = {
        "runway_takeoff": {"format", "kind", "course_id", "mode", "min_ground_ticks", "liftoff_clear_ticks", "max_start_speed_mps", "min_ground_displacement_m", "min_climb_agl_m", "max_lateral_m", "contact_policy"},
        "drone_race": {"format", "kind", "course_id", "mode", "laps", "target_speed_mps", "contact_policy"},
        "car_track": {"format", "kind", "course_id", "mode", "pace", "target_speed_mps", "laps", "pace_min_ratio", "pace_max_ratio", "pace_hold_ticks", "min_airborne_ticks", "settle_ticks", "stop_speed_mps", "contact_policy"},
    }
    if not isinstance(kind, str) or kind not in required or set(course) != required[kind]:
        raise ValueError("unsupported course kind or course fields")
    phase = COURSE_PHASES[kind]
    phases = manifest.get("phases")
    if phases != ["startup", "selection", "loading", phase, "home", "shutdown"]:
        raise ValueError("course requires its complete ordered lifecycle")
    if (manifest.get("landscape") != "club_field" or manifest.get("entry") != "continuous"
            or "dynamic_resolution_fps" in manifest):
        raise ValueError("course requires continuous Club Field without dynamic resolution")
    if kind == "runway_takeoff":
        if (manifest.get("aircraft") != STIK or manifest.get("start") != "runway"
                or manifest.get("weather") not in {"calm", "steady", "crosswind", "gusty"}
                or course != {"format": FORMAT, "kind": kind, "course_id": RUNWAY, "mode": "takeoff",
                              "min_ground_ticks": 120, "liftoff_clear_ticks": 120,
                              "max_start_speed_mps": 0.05, "min_ground_displacement_m": 0.5, "min_climb_agl_m": 18.0,
                              "max_lateral_m": "runway_half_width",
                              "contact_policy": "observe_roll_rebounds_reject_post_liftoff"}
                or type(course["min_ground_ticks"]) is not int or type(course["liftoff_clear_ticks"]) is not int):
            raise ValueError("unsupported runway takeoff profile")
    elif kind == "drone_race":
        if (manifest.get("aircraft") != DRONE or manifest.get("start") != "runway"
                or manifest.get("weather") != "calm" or manifest.get("time") != "day"
                or manifest.get("sky") != "clear" or manifest.get("camera") not in {"pilot", "fpv"}
                or manifest.get("require_native", False)
                or course["course_id"] not in TRACKS or (course["mode"], course["laps"]) not in (("lap", 1), ("race", 3))
                or type(course["laps"]) is not int or type(course["target_speed_mps"]) not in (int, float)
                or course["target_speed_mps"] != 7.0 or course["contact_policy"] != "reject"):
            raise ValueError("unsupported drone race profile")
    else:
        pace = course["pace"]
        expected_speed = {"slow": 2.3, "fast": 4.55}.get(pace) if isinstance(pace, str) else None
        if (manifest.get("aircraft") not in CARS or manifest.get("start") != "track"
                or manifest.get("weather") != "calm" or manifest.get("camera") not in {"chase", "pilot", "orbit"}
                or course["course_id"] != CAR_TRACK
                or course["mode"] not in {"circuit", "tabletop", "step_up"} or expected_speed is None
                or type(course["target_speed_mps"]) not in (int, float) or course["target_speed_mps"] != expected_speed
                or type(course["laps"]) is not int or course["laps"] != 1
                or type(course["pace_min_ratio"]) not in (int, float) or course["pace_min_ratio"] != 0.9
                or type(course["pace_max_ratio"]) not in (int, float) or course["pace_max_ratio"] != 1.3
                or type(course["pace_hold_ticks"]) is not int or course["pace_hold_ticks"] != 120
                or type(course["min_airborne_ticks"]) is not int
                or course["min_airborne_ticks"] != (20 if course["pace"] == "fast" and course["mode"] != "circuit" else 0)
                or type(course["settle_ticks"]) is not int or course["settle_ticks"] != 120
                or type(course["stop_speed_mps"]) not in (int, float) or course["stop_speed_mps"] != 0.3
                or course["contact_policy"] != "reject_damage"):
            raise ValueError("unsupported car course profile")
