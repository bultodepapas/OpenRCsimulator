"""Versioned benchmark workloads; requested options never imply supported flight profiles."""
from __future__ import annotations

import copy
import json
import math
import re
from pathlib import Path

# Optional display overrides. Omission preserves the product recommendation.
SHADOW_CHOICES = {
    "shadow_technique": ("auto", "native", "projected", "off", "shadowcore"),
    "shadow_quality": ("current", "low", "medium", "high", "ultra"),
    "shadow_aircraft_cue": ("auto", "sun", "vertical", "off"),
    "shadow_distance": ("auto", "near", "field", "far"),
    "shadow_softness": ("auto", "hard", "soft"),
    "shadow_cloud": ("on", "off"),
}

# The RC car circuit on the club field. Omission keeps the product default, which is on. Native fixed-wing
# physics refuses the circuit until NK-15 lands, so workloads that require native ask for "off".
RC_TRACK_CHOICES = ("auto", "on", "off")

SCHEMA = "openrc-godtest-scenario-v1"
STIK = "jensen-das-ugly-stik-60"
BIG_GASSER = "big-gasser-123"
MEGA_STICK = "mega-stick"
VEHICLE_NOTES = {BIG_GASSER: "Experimental aircraft", MEGA_STICK: "Experimental aircraft"}
JET = "sebart-avanti-s-a200-p100rx"
CORSAIR = "f4u-corsair-250"
FIREWORKS = "corsair-fireworks"
FIREWORK_LOADS = ("both", "bombs", "rockets")
FIREWORK_VFX = ("standard", "high", "reduced", "off")
HELICOPTER = "xcell-60-research"
DRONE = "openrc-fpv5-x1"
ROTOR_AIRCRAFT = (HELICOPTER, DRONE)
CARS = ("mt8-bisonte", "monster-car-2", "sendero-318", "neve-360")
BOAT = "openrc-speedboat-460"
MANTA_ELECTRIC = "openrc-manta-720-electric"
MANTA_NITRO = "openrc-manta-720-nitro"
BOATS = (BOAT, MANTA_ELECTRIC, MANTA_NITRO)
BOAT_ROUTES = {f"{name}-{surface}": vehicle
               for name, vehicle in (("sprint", BOAT), ("manta-electric", MANTA_ELECTRIC), ("manta-nitro", MANTA_NITRO))
               for surface in ("oval", "waves")}
AIRSHIP = "rc-blimp-5m"
GLIDER = "glider_trainer"
FLOATPLANES = ("heron-110-g30", "heron-110-n120", "heron-110-e6s")
A10 = "a10-thunderbolt"
MANEUVERS = ("bisonte-ramp", "bisonte-ramp-full", "blimp-turn")
# One maneuver per activity family. The first three have activity sessions of their own; the glider and the Heron
# fly an ordinary flight session in a separate scene.
ACTIVITY_PHASES = ("car_drive", "airship_cruise", "boat_oval", "glider_glide", "floatplane_taxi")
ROTOR_PHASES = ("rotor_takeoff", "rotor_hover")
# Uncalibrated maneuvers any airplane can attempt: a fast pass, a climb to 250 m and a stunt sequence.
WORKOUT = "vehicle-workout"
WORKOUT_PHASES = ("full_throttle", "high_climb", "stunts")
TOUR_AIRCRAFT = (STIK, JET, CORSAIR)
TOUR_PHASES = ["startup", "selection", "loading", "recover", "runway_circuit", "pause", "menu_settings", "menu_controls", "settings", "home", "shutdown"]
PILOT_PHASES = {"club_pass", "takeoff", "climb_right", "farmhouse", "flag", "right_circuit", "runway_circuit", "roll", "recover",
                "large_loop", "approach", "landing", "stop"}
PHASES = {"club_pass", "startup", "home", "selection", "loading", "takeoff", "climb_right", "farmhouse", "flag", "pause", "right_circuit", "runway_circuit", "menu_settings", "menu_controls", "roll", "recover", "large_loop", "approach", "landing", "stop", "settings", "environment", "shutdown"}
PILOT_PHASES.update(ROTOR_PHASES)
PHASES.update(ROTOR_PHASES)
PILOT_PHASES.update((*ACTIVITY_PHASES, *WORKOUT_PHASES))
PHASES.update((*ACTIVITY_PHASES, *WORKOUT_PHASES))
FULL = ["startup", "selection", "loading", "takeoff", "climb_right", "farmhouse", "flag", "pause", "right_circuit", "roll", "recover", "large_loop", "recover", "approach", "landing", "stop", "settings", "environment", "home", "shutdown"]
BASE = dict(schema=SCHEMA, aircraft=STIK, start="runway", landscape="club_field", time="day", weather="calm", sky="clear", seed=20261110, entry="continuous", resolution=[1920, 1080], scene_detail="medium", camera="pilot", timeout_s=900, phase_timeout_s=180, headless=False, cycles=1, sample_s=10, pause_s=5)
LANDSCAPES = ("club_field", "green_paradise", "kyoto_pontocho")
SCENARIOS = {
    "startup": dict(phases=["startup", "shutdown"]),
    "loading": dict(phases=["startup", "selection", "loading", "home", "shutdown"], start="airborne"),
    "smoke": dict(phases=["startup", "selection", "loading", "recover", "pause", "home", "shutdown"], start="airborne", timeout_s=240),
    "big-gasser-pass": dict(aircraft=BIG_GASSER, start="airborne", phases=["startup", "selection", "loading", "recover", "home", "shutdown"], timeout_s=240),
    "mega-stick-pass": dict(aircraft=MEGA_STICK, start="airborne", phases=["startup", "selection", "loading", "recover", "home", "shutdown"], timeout_s=240),
    "porter-pass": dict(aircraft="guaro3d-twin-porter", start="airborne", phases=["startup", "selection", "loading", "recover", "home", "shutdown"], timeout_s=240),
    FIREWORKS: dict(aircraft=CORSAIR, start="airborne", camera="chase", fireworks="both", salvo=False,
                    firework_vfx="standard", captures=False, timeout_s=240,
                    phases=["startup", "selection", "loading", "recover", "home", "shutdown"]),
    WORKOUT: dict(start="airborne", camera="pilot", sample_s=8, timeout_s=900, phase_timeout_s=300, require_native=True, watch_frames=True,
                  phases=["startup", "selection", "loading", "recover", *WORKOUT_PHASES, "pause", "home", "shutdown"]),
    "mustang-pass": dict(aircraft="p51d-mustang-120", start="airborne", phases=["startup", "selection", "loading", "recover", "home", "shutdown"], timeout_s=240),
    "bisonte-drive": dict(aircraft=CARS[0], start="track", camera="chase", phases=["startup", "selection", "loading", "car_drive", "home", "shutdown"], sample_s=4, timeout_s=240),
    "sendero-drive": dict(aircraft=CARS[2], start="track", camera="chase", phases=["startup", "selection", "loading", "car_drive", "home", "shutdown"], sample_s=4, timeout_s=240),
    "neve-drive": dict(aircraft=CARS[3], start="track", camera="chase", phases=["startup", "selection", "loading", "car_drive", "home", "shutdown"], sample_s=4, timeout_s=240),
    "bisonte-ramp": dict(aircraft=CARS[0], start="track", camera="chase", phases=["startup", "selection", "loading", "car_drive", "home", "shutdown"], sample_s=4, timeout_s=240),
    "bisonte-ramp-full": dict(aircraft=CARS[0], start="track", camera="chase", phases=["startup", "selection", "loading", "car_drive", "home", "shutdown"], sample_s=4, timeout_s=240),
    **{name: dict(aircraft=vehicle, start="lake", camera="chase",
                  phases=["startup", "selection", "loading", "boat_oval", "home", "shutdown"],
                  sample_s=6, timeout_s=240) for name, vehicle in BOAT_ROUTES.items()},
    "blimp-turn": dict(aircraft=AIRSHIP, start="airborne", camera="chase", phases=["startup", "selection", "loading", "airship_cruise", "home", "shutdown"], sample_s=4, timeout_s=240),
    "a10-pass": dict(aircraft=A10, start="airborne", phases=["startup", "selection", "loading", "recover", "home", "shutdown"], timeout_s=240),
    "glider-glide": dict(aircraft=GLIDER, start="airborne", phases=["startup", "selection", "loading", "glider_glide", "home", "shutdown"], sample_s=4, timeout_s=240),
    "heron-taxi": dict(aircraft=FLOATPLANES[0], start="lake", camera="chase", phases=["startup", "selection", "loading", "floatplane_taxi", "home", "shutdown"], sample_s=6, timeout_s=240),
    "nitro-drive": dict(aircraft=CARS[1], start="runway", camera="chase", phases=["startup", "selection", "loading", "car_drive", "home", "shutdown"], sample_s=4, timeout_s=240),
    "blimp-cruise": dict(aircraft=AIRSHIP, start="airborne", camera="chase", phases=["startup", "selection", "loading", "airship_cruise", "home", "shutdown"], sample_s=4, timeout_s=240),
    "helicopter-hover": dict(aircraft=HELICOPTER, phases=["startup", "selection", "loading", *ROTOR_PHASES, "home", "shutdown"], sample_s=5, timeout_s=240),
    "drone-hover": dict(aircraft=DRONE, camera="fpv", phases=["startup", "selection", "loading", *ROTOR_PHASES, "home", "shutdown"], sample_s=5, timeout_s=240),
    "ugly-standard": dict(phases=FULL),
    "ugly-night": dict(phases=FULL, time="night"),
    "stik-club": dict(phases=["startup", "selection", "loading", "club_pass", "home", "shutdown"], views="club", captures=False, timeout_s=300),
    "ugly-club-short": dict(phases=["startup", "selection", "loading", "takeoff", "climb_right", "flag", "pause", "right_circuit", "home", "shutdown"]),
    "jet-circuit": dict(aircraft=JET, start="airborne", phases=["startup", "selection", "loading", "recover", "right_circuit", "pause", "home", "shutdown"]),
    "runway-menus": dict(start="airborne", phases=TOUR_PHASES, timeout_s=900, phase_timeout_s=300,
                         watch_frames=True, require_native=True, monitor_hardware=True, rc_track="off",
                         rendering_method="auto", rendering_driver="auto", window_mode="windowed"),
    "club-circuit": dict(start="airborne", phases=["startup", "selection", "loading", "recover", "runway_circuit", "home", "shutdown"],
                         timeout_s=600, phase_timeout_s=300, watch_frames=True, rc_track="on"),
    "transitions": dict(start="airborne", phases=["startup", "selection", "loading", "recover", "settings", "environment", "home", "shutdown"]),
    "green-paradise": dict(landscape="green_paradise", start="airborne", phases=["startup", "selection", "loading", "recover", "pause", "home", "shutdown"]),
    "kyoto": dict(landscape="kyoto_pontocho", start="airborne", phases=["startup", "selection", "loading", "recover", "pause", "home", "shutdown"]),
    "memory": dict(start="airborne", cycles=10, timeout_s=1800, phases=["startup", "selection", "loading", "recover", "home", "shutdown"]),
    "soak": dict(start="airborne", timeout_s=2400, phase_timeout_s=1900, sample_s=1800, phases=["startup", "selection", "loading", "right_circuit", "home", "shutdown"]),
}
ALL_V1 = ["ugly-standard", "ugly-night", "jet-circuit", "transitions", "green-paradise", "memory"]
QUICK = ("smoke", "helicopter-hover", "drone-hover")
AIRCRAFT = [STIK, "stik-electric-6s", "gp-extra-300s-60", "extra-300-electric", "impulso-xl", BIG_GASSER, MEGA_STICK, "guaro3d-twin-porter", "p51d-mustang-120", CORSAIR, JET, A10, "turbo-lumber-evolution", "moonrunner-x99"]
# The fleet suite samples each base airframe once. Explicit vehicle selections
# also accept the shapes reached through Home's Variants button.
MEGA_VARIANTS = ("mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep",
                 "mega-stick-glider", "mega-stick-biplane")
FAMILIES = {"plane": (*AIRCRAFT, *MEGA_VARIANTS), "helicopter": (HELICOPTER,), "drone": (DRONE,), "car": CARS, "airship": (AIRSHIP,), "boat": BOATS,
            "glider": (GLIDER,), "floatplane": FLOATPLANES}
FLIGHT_ACTIVITIES = (GLIDER, *FLOATPLANES)
ACTIVITIES = (*CARS, AIRSHIP, *BOATS, *FLIGHT_ACTIVITIES)
FIREWORK_ROUTES = {HELICOPTER: "helicopter-hover", AIRSHIP: "blimp-cruise"}
VEHICLES = tuple(vehicle for family in FAMILIES.values() for vehicle in family)
# The order of the `vehicles` suite: the newest vehicles first, because they have had the least play.
VEHICLES_NEWEST_FIRST = (
    A10, "impulso-xl", "heron-110-n120", "heron-110-g30", "heron-110-e6s", "neve-360", MANTA_NITRO, MANTA_ELECTRIC, BOAT,
    GLIDER, "sendero-318", *MEGA_VARIANTS, MEGA_STICK, BIG_GASSER, "guaro3d-twin-porter", "extra-300-electric", DRONE,
    "stik-electric-6s", "moonrunner-x99", CORSAIR, "monster-car-2", HELICOPTER, "mt8-bisonte", AIRSHIP,
    "turbo-lumber-evolution", JET, "p51d-mustang-120", "gp-extra-300s-60", STIK)
VEHICLE_ROUTES = {
    "neve-360": ("neve-drive",), "sendero-318": ("sendero-drive",), "monster-car-2": ("nitro-drive",),
    "mt8-bisonte": ("bisonte-drive", "bisonte-ramp-full"), AIRSHIP: ("blimp-cruise", "blimp-turn"), GLIDER: ("glider-glide",),
    HELICOPTER: ("helicopter-hover",), DRONE: ("drone-hover",), **{vehicle: ("heron-taxi",) for vehicle in FLOATPLANES},
    **{vehicle: tuple(name for name, boat in BOAT_ROUTES.items() if boat == vehicle) for vehicle in BOATS}}
# `vehicles --vary` gives each airplane the next row, so one suite meets many skies. Without it every airplane flies
# the same calm, clear day and their frame times can be compared.
WORKOUT_CONDITIONS = (
    dict(time="golden_hour", weather="normal", sky="fair_cumulus", camera="chase"),
    dict(time="night", weather="calm", sky="clear", camera="pilot"),
    dict(time="day", weather="gusty", sky="broken", camera="flyby"),
    dict(time="dawn", weather="steady", sky="cirrus", camera="orbit"),
    dict(time="night_dark", weather="crosswind", sky="electrical_storm", camera="chase"),
    dict(time="sunset", weather="turbulent", sky="overcast", camera="pilot"),
    dict(time="blue_hour", weather="updraft", sky="distant_storm", camera="closeup"),
    dict(time="moonrise", weather="hot-high", sky="classic", camera="pilot"),
    dict(time="daybreak", weather="cool-dense", sky="prestorm", camera="chase"),
    dict(time="evening", weather="normal", sky="clear", camera="flyby"))
TIMES = {"day", "dawn", "golden_hour", "sunset", "blue_hour", "daybreak", "evening", "moonrise", "night", "night_dark"}
WEATHER = {"calm", "normal", "steady", "crosswind", "gusty", "updraft", "turbulent", "hot-high", "cool-dense"}
SKIES = {"classic", "clear", "cirrus", "fair_cumulus", "broken", "overcast", "prestorm", "distant_storm", "electrical_storm"}
RESOLUTIONS = {(1920, 1080), (1920, 1200), (2560, 1440), (2560, 1600), (2560, 1664),
               (2880, 1800), (2880, 1864), (3024, 1964), (3456, 2234), (3440, 1440),
               (3840, 2160), (5120, 2880), (6016, 3384), (1280, 720), (1280, 800), (1600, 900)}
WINDOWED_RESOLUTIONS = {(1920, 1080), (1920, 1200), (2560, 1440), (2560, 1600), (3440, 1440),
                        (3840, 2160), (1280, 720), (1280, 800), (1600, 900)}
RENDER_SCALES = (100, 85, 75, 67, 50)
DYNAMIC_RESOLUTION_TARGETS = (0, 30, 60, 90, 120)
DYNAMIC_RESOLUTION_SOURCES = ("completed_gpu", "rendered_frame_interval")
NUMBERS = {"seed": (0, 2147483647, True), "timeout_s": (10, 3600, False), "phase_timeout_s": (1, 3600, False), "cycles": (1, 50, True), "sample_s": (1, 1800, False), "pause_s": (5, 60, False)}


def scenario(name: str, overrides: dict | None = None) -> dict:
    if name not in SCENARIOS:
        raise ValueError(f"unknown scenario {name!r}; use list")
    result = copy.deepcopy(BASE)
    result.update(max_fps=0, vsync_mode="disabled")
    result.update(copy.deepcopy(SCENARIOS[name]))
    if name == FIREWORKS and (route := FIREWORK_ROUTES.get((overrides or {}).get("aircraft"))):
        # Use the vehicle's regular pilot, start and camera. Keep explicit CLI
        # overrides visible so validation refuses incompatible settings.
        for key in ("phases", "start", "camera", "sample_s"):
            result[key] = copy.deepcopy(SCENARIOS[route][key] if key in SCENARIOS[route] else BASE[key])
    result["id"] = name
    result.update({k: v for k, v in (overrides or {}).items() if v is not None})
    if result.get("views") == "club" and (overrides or {}).get("camera") is not None:
        result.pop("views")
        if result.get("captures") is False:
            result.pop("captures")
    validate(result)
    return result


def firework_sequence(case: dict) -> list[str]:
    return [kind for kind, capacity in (("bomb", 2), ("rocket", 4))
            if case["fireworks"] in ("both", kind + "s")
            for _ in range(capacity if case["salvo"] else 1)]


def club_captures(value: dict) -> bool:
    # Saved club manifests predating the switch required photos.
    return (value.get("views") == "club" and "club_pass" in value["phases"]
            and not value["headless"] and value.get("captures", True))


def validate(value: dict, *, resolved: bool = False) -> None:
    if not isinstance(value, dict):
        raise ValueError("manifest must be an object")
    allowed = set(BASE) | set(SHADOW_CHOICES) | {"id", "phases", "paint", "output_dir", "watch_frames", "require_native", "monitor_hardware", "fail_fast",
                           "rendering_method", "rendering_driver", "render_thread", "window_mode", "max_fps", "vsync_mode", "graphics", "render_scale",
                           "dynamic_resolution_fps", "dynamic_resolution_source", "rc_track"}
    if value.get("id") == FIREWORKS:
        allowed.update(("fireworks", "firework_vfx", "salvo", "captures"))
    if value.get("views") == "club":
        allowed.update(("views", "captures"))
        if "captures" in value and type(value["captures"]) is not bool:
            raise ValueError("captures must be boolean")
    if resolved:
        allowed |= {"isolated_user_dir", "isolated_project_name"}
    if set(value) - allowed:
        raise ValueError(f"unknown manifest fields: {sorted(set(value) - allowed)}")
    missing = set(BASE) | {"id", "phases"}
    if missing - set(value):
        raise ValueError(f"missing manifest fields: {sorted(missing - set(value))}")
    if value["schema"] != SCHEMA:
        raise ValueError("unsupported manifest schema")
    if not isinstance(value["id"], str) or re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,95}", value["id"]) is None:
        raise ValueError("id must be a short nonempty string")
    cameras = {"fpv", "pilot"} if value["aircraft"] == DRONE else {"pilot", "chase", "flyby", "orbit", "closeup"}
    if value["aircraft"] in BOATS:
        cameras = {"pilot", "chase", "fpv"}
    if value["aircraft"] == STIK and value["id"] == "stik-club":
        cameras.add("fpv")
    for key, choices in {"aircraft": VEHICLES, "start": {"runway", "airborne", "hand_launch", "track", "lake"}, "landscape": set(LANDSCAPES), "time": TIMES, "weather": WEATHER, "sky": SKIES, "entry": {"continuous", "isolated"}, "scene_detail": {"low", "medium", "high", "extreme"}, "camera": cameras}.items():
        if not isinstance(value[key], str) or value[key] not in choices:
            raise ValueError(f"unsupported {key}: {value[key]!r}")
    if type(value["headless"]) is not bool:
        raise ValueError("headless must be boolean")
    for key in ("watch_frames", "require_native", "monitor_hardware", "fail_fast"):
        if key in value and type(value[key]) is not bool:
            raise ValueError(f"{key} must be boolean")
    for key, choices in {
        "rendering_method": {"auto", "forward_plus", "mobile", "gl_compatibility"},
        "rendering_driver": {"auto", "vulkan", "metal", "d3d12", "opengl3"},
        "render_thread": {"safe", "separate"},
        "window_mode": {"windowed", "borderless"}, "vsync_mode": {"disabled", "enabled"},
        # GFX-IGPU-01: "automatic" adds the product's first-run graphics recommendation for the actual GPU.
        "graphics": {"fixed", "automatic"}, **SHADOW_CHOICES,
    }.items():
        if key in value and (not isinstance(value[key], str) or value[key] not in choices):
            raise ValueError(f"unsupported {key}: {value[key]!r}")
    if "max_fps" in value and (type(value["max_fps"]) is not int or value["max_fps"] not in {0, 30, 60, 90, 120, 144, 165, 240}):
        raise ValueError("max_fps must be an admitted integer limit")
    if "render_scale" in value and (type(value["render_scale"]) is not int or value["render_scale"] not in RENDER_SCALES):
        raise ValueError("render_scale must be an admitted integer percentage")
    target = value.get("dynamic_resolution_fps", 0)
    if type(target) is not int or target not in DYNAMIC_RESOLUTION_TARGETS:
        raise ValueError("dynamic_resolution_fps must be Off or an admitted frame target")
    if "dynamic_resolution_source" in value and ("dynamic_resolution_fps" not in value
                                                 or value["dynamic_resolution_source"] not in DYNAMIC_RESOLUTION_SOURCES):
        raise ValueError("dynamic resolution source requires an explicit target and a supported source")
    if value.get("dynamic_resolution_source") == "rendered_frame_interval":
        if (value["headless"] or value.get("rendering_method") != "gl_compatibility"
                or value.get("rendering_driver") != "opengl3" or 0 < value.get("max_fps", 0) < target
                or (target and value.get("render_scale", 100) <= 67)):
            raise ValueError("cadence dynamic resolution requires rendered Compatibility/OpenGL, a ceiling above 67% and a compatible frame cap")
    elif target and (value["headless"] or value.get("render_scale", 100) <= 75
                     or value.get("rendering_method") == "gl_compatibility"
                     or value.get("rendering_driver") in {"opengl3", "d3d12"}
                     or 0 < value.get("max_fps", 0) < target):
        raise ValueError("dynamic resolution requires a rendered Vulkan/Metal workload, a ceiling above 75%, and a compatible frame cap")
    if target and value.get("graphics") == "automatic" and "render_scale" not in value:
        raise ValueError("dynamic resolution with automatic graphics requires an explicit render_scale ceiling")
    for key, (minimum, maximum, integer) in NUMBERS.items():
        item = value[key]
        if type(item) not in (float, int) or not math.isfinite(item) or not minimum <= item <= maximum or (integer and int(item) != item):
            raise ValueError(f"{key} must be {'an integer' if integer else 'finite'} in [{minimum}, {maximum}]")
    if value["phase_timeout_s"] > value["timeout_s"]:
        raise ValueError("phase deadline cannot exceed scenario deadline")
    size = value["resolution"]
    if not isinstance(size, list) or len(size) != 2 or any(type(n) is not int for n in size) or tuple(size) not in RESOLUTIONS:
        raise ValueError("resolution must be an admitted product window resolution")
    if tuple(size) not in WINDOWED_RESOLUTIONS and value.get("window_mode") != "borderless":
        raise ValueError("native panel resolution requires --window-mode borderless")
    phases = value["phases"]
    if not isinstance(phases, list) or not 1 <= len(phases) <= 64 or any(type(p) is not str or p not in PHASES for p in phases):
        raise ValueError("phases must contain 1..64 supported phase names")
    if "paint" in value:
        if (value["aircraft"] not in (*FAMILIES["plane"], BOAT, MANTA_ELECTRIC) or not isinstance(value["paint"], str)
                or not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,95}", value["paint"])
                or not (set(phases) - {"startup", "selection", "home", "shutdown"})):
            raise ValueError("paint requires a loaded airplane, Sprint 460 or Manta 720 Electric and a stock paint ID")
    if value["id"] == FIREWORKS:
        route = SCENARIOS[FIREWORK_ROUTES.get(value["aircraft"], FIREWORKS)]
        if (value["aircraft"] not in (*FAMILIES["plane"], *FIREWORK_ROUTES)
                or value["start"] != route.get("start", BASE["start"]) or value["entry"] != "continuous"
                or value["cycles"] != 1 or phases != route["phases"]):
            raise ValueError("corsair-fireworks requires one complete airplane, helicopter or blimp flight")
        if (value.get("fireworks") not in FIREWORK_LOADS or value.get("firework_vfx") not in FIREWORK_VFX
                or type(value.get("salvo")) is not bool or type(value.get("captures")) is not bool):
            raise ValueError("invalid firework load, VFX, salvo or capture setting")
        if value["captures"] and (value["headless"] or value["firework_vfx"] in ("off", "reduced")):
            raise ValueError("--captures requires rendered fireworks with standard or high VFX")
    if "club_pass" in phases or value["id"] == "stik-club" or "views" in value:
        prefixes = (["startup", "shutdown"], ["startup", "selection", "home", "shutdown"],
                    ["startup", "selection", "loading", "home", "shutdown"], SCENARIOS["stik-club"]["phases"])
        if (value["id"] != "stik-club" or phases not in prefixes or value["aircraft"] != STIK
                or value["start"] != "runway" or value["landscape"] != "club_field" or value["weather"] != "calm"
                or value["entry"] != "continuous" or value["cycles"] != 1):
            raise ValueError("stik-club requires one continuous stock Stik runway flight at calm Club Field")
        if value.get("captures") and not club_captures(value):
            raise ValueError("--captures requires a rendered stik-club pass with automatic cameras")
        if "views" in value and value["camera"] != "pilot":
            raise ValueError("the club view sequence must start in pilot view")
    if value["id"] in MANEUVERS:
        route = SCENARIOS[value["id"]]
        if any(value[k] != route[k] for k in ("aircraft", "start")):
            raise ValueError("dynamic activity requires its calibrated vehicle and start")
    is_car = value["aircraft"] in CARS
    is_boat = value["aircraft"] in BOATS
    if (is_boat or value["id"] in BOAT_ROUTES) and BOAT_ROUTES.get(value["id"]) != value["aircraft"]:
        raise ValueError("boat scenarios require their matching Club lake model")
    is_floatplane = value["aircraft"] in FLOATPLANES
    if value["aircraft"] in ACTIVITIES:
        maneuver = ("car_drive" if is_car else "boat_oval" if is_boat else "floatplane_taxi" if is_floatplane
                    else "glider_glide" if value["aircraft"] == GLIDER else "airship_cruise")
        if set(phases) - {"startup", "selection", "loading", maneuver, "home", "shutdown"} or phases.count(maneuver) > 1:
            raise ValueError(f"{value['aircraft']} supports the {maneuver} maneuver")
        if value["start"] not in ({"track", "runway"} if is_car else {"lake"} if is_boat or is_floatplane else {"airborne"}):
            raise ValueError(f"unsupported start for {value['aircraft']}: {value['start']!r}")
        for key, expected in {"landscape": "club_field", "weather": "calm", "entry": "continuous"}.items():
            if value[key] != expected:
                raise ValueError(f"{value['aircraft']} requires {key}={expected}")
        if value["aircraft"] in FLIGHT_ACTIVITIES:
            if value["camera"] not in ({"pilot", "chase"} if is_floatplane else {"pilot", "closeup"}):
                raise ValueError("the floatplane has pilot and chase cameras; the glider has pilot and closeup")
            if (value["time"], value["sky"]) != ("day", "clear"):
                raise ValueError(f"{value['aircraft']} requires time=day and sky=clear")
            if value.get("require_native") or "dynamic_resolution_fps" in value:
                raise ValueError("glider and floatplane flights measure no native backend or dynamic resolution")
        elif not is_boat and value["camera"] not in {"chase", "pilot", "orbit"}:
            raise ValueError("car and airship cameras are chase, pilot and orbit")
        if not 2 <= value["sample_s"] <= 8 or (maneuver in phases and value["sample_s"] >= value["phase_timeout_s"]):
            raise ValueError("activity maneuvers require 2..8 sample seconds within the phase deadline")
        if ("dynamic_resolution_fps" in value and value.get("dynamic_resolution_source") != "rendered_frame_interval"
                or value["aircraft"] == AIRSHIP and value.get("require_native")):
            raise ValueError("unsupported rendering or backend requirement for this activity")
    elif value["start"] in ("track", "lake") or any(phase in ACTIVITY_PHASES for phase in phases):
        raise ValueError("activity starts and maneuvers require their matching vehicle")
    if "rc_track" in value:
        if value["rc_track"] not in RC_TRACK_CHOICES:
            raise ValueError(f"unsupported rc_track: {value['rc_track']!r}")
        if value["aircraft"] not in (*FAMILIES["plane"], DRONE):
            raise ValueError("rc_track applies to fixed-wing and FPV flights")
        if value["rc_track"] != "off" and value["landscape"] != "club_field":
            raise ValueError("the RC circuit exists only at Club Field")
    if set(WORKOUT_PHASES).intersection(phases) and (value["aircraft"] not in FAMILIES["plane"] or value["start"] != "airborne"):
        raise ValueError("the workout maneuvers require an airplane that starts in the air")
    if value["aircraft"] in ROTOR_AIRCRAFT:
        if set(phases) - {"startup", "selection", "loading", *ROTOR_PHASES, "home", "shutdown"}:
            raise ValueError("rotor flights support takeoff and hover phases")
        flown = [phase for phase in phases if phase in ROTOR_PHASES]
        if flown != list(ROTOR_PHASES[:len(flown)]):
            raise ValueError("rotor hover requires one preceding rotor_takeoff")
        for key, expected in {"start": "runway", "landscape": "club_field", "weather": "calm",
                              "time": "day", "sky": "clear", "entry": "continuous"}.items():
            if value[key] != expected:
                raise ValueError(f"this rotor flight requires {key}={expected}")
        if "dynamic_resolution_fps" in value:
            raise ValueError("dynamic resolution is unavailable for rotor flights")
        if "rotor_hover" in flown and value["sample_s"] >= value["phase_timeout_s"]:
            raise ValueError("rotor hover duration must fit within the phase deadline")
        if value["aircraft"] == DRONE and value.get("require_native"):
            raise ValueError("the FPV drone uses its reference backend")
        if value["aircraft"] == HELICOPTER and value["camera"] != "pilot":
            raise ValueError("the helicopter flight requires camera=pilot")
    elif any(phase in ROTOR_PHASES for phase in phases):
        raise ValueError("rotor phases require a helicopter or drone")
    if target and not PILOT_PHASES.intersection(phases):
        raise ValueError("dynamic resolution requires a measured flight phase")
    if value["entry"] == "isolated" and len([p for p in phases if p not in ("startup", "home", "selection", "loading", "shutdown")]) > 1:
        raise ValueError("isolated mode requires one target phase; use --phase")
    if value["entry"] == "isolated" and any(p in phases for p in ("approach", "landing", "stop")) and (value["aircraft"] != STIK or value["start"] != "airborne" or value["weather"] != "calm" or value["landscape"] != "club_field"):
        raise ValueError("isolated landing requires airborne stock Stik at Club Field in calm weather")
    if value["aircraft"] != STIK and any(p in phases for p in ("takeoff", "roll", "large_loop", "approach", "landing", "stop")):
        raise ValueError("this aircraft has no calibrated maneuver/landing profile; use the airborne navigation scenario")
    if value["aircraft"] == "moonrunner-x99" and value["start"] == "runway":
        raise ValueError("MoonRunner has no wheel-runway start")
    if value["landscape"] != "club_field" and value["start"] == "runway":
        raise ValueError("runway scenario requires Club Field")
    if value["landscape"] != "club_field" and any(p in phases for p in ("farmhouse", "flag", "runway_circuit", "approach", "landing", "stop")):
        raise ValueError("landmark and runway profiles require Club Field")
    if resolved:
        path = value.get("output_dir")
        if not isinstance(path, str) or not Path(path).is_absolute():
            raise ValueError("resolved output_dir must be absolute")
        if "isolated_user_dir" in value:
            if not isinstance(value["isolated_user_dir"], str) or not Path(value["isolated_user_dir"]).is_absolute():
                raise ValueError("resolved isolated_user_dir must be absolute")
            if re.fullmatch(r"OpenRC-GodTest-[0-9a-f]{32}", str(value.get("isolated_project_name", ""))) is None:
                raise ValueError("resolved macOS project name is invalid")


def load(path: Path) -> dict:
    if path.stat().st_size > 65536:
        raise ValueError("manifest exceeds 64 KiB")
    result = json.loads(path.read_text(encoding="utf-8"), parse_constant=lambda item: (_ for _ in ()).throw(ValueError(f"nonfinite JSON {item}")))
    validate(result)
    return result


def matrix(overrides: dict | None = None) -> list[dict]:
    """A fixed risk-based screen; explicitly not a claim of exhaustive pair coverage."""
    cases = []
    for time, weather, sky, detail in [("day", "calm", "clear", "medium"), ("night", "calm", "clear", "high"), ("sunset", "gusty", "broken", "medium"), ("day", "turbulent", "overcast", "low"), ("night_dark", "calm", "electrical_storm", "high")]:
        case = scenario("smoke", {"time": time, "weather": weather, "sky": sky, "scene_detail": detail, **(overrides or {})})
        case["id"] = f"matrix-{time}-{weather}-{sky}-{detail}"
        cases.append(case)
    return cases


def vehicles(names: list[str] | None = None, overrides: dict | None = None, *, vary: bool = False) -> list[dict]:
    """Every vehicle on its own route, newest first. Airplanes fly the workout; the other families keep their maneuvers."""
    options = overrides or {}
    if "aircraft" in options or "phases" in options:
        raise ValueError("vehicles takes vehicle ids, e.g. `godtest vehicles a10-thunderbolt neve-360`, and keeps each complete route")
    cases, airplanes = [], 0
    for vehicle in names or VEHICLES_NEWEST_FIRST:
        for name in VEHICLE_ROUTES.get(vehicle, (WORKOUT,)):
            conditions = WORKOUT_CONDITIONS[airplanes % len(WORKOUT_CONDITIONS)] if vary and name == WORKOUT else {}
            case = scenario(name, {**conditions, **options, "aircraft": vehicle})
            if name == WORKOUT:
                airplanes += 1
            case["id"] = f"workout-{vehicle}" if name == WORKOUT else f"{name}-{vehicle}" if name == "heron-taxi" else name
            cases.append(case)
    return cases


def graphics_standard(overrides: dict | None = None) -> list[dict]:
    """Two sustained circuits and two close-ground activities for shared graphics changes."""
    options = dict(graphics="automatic", render_scale=100, seed=1253,
                   window_mode="borderless", watch_frames=True, monitor_hardware=True)
    options.update(overrides or {})
    if "aircraft" in options or "phases" in options:
        raise ValueError("graphics-standard uses its four vehicles and their complete routes")
    cases = []
    for aircraft in (STIK, JET):
        phases = ["startup", "selection", "loading", "recover", "runway_circuit", "home", "shutdown"]
        case = scenario("runway-menus", {"sky": "classic", **options, "aircraft": aircraft, "phases": phases})
        case["id"] = f"graphics-circuit-{aircraft}"
        cases.append(case)
    for name in ("drone-hover", "blimp-cruise"):
        cases.append(scenario(name, {"sample_s": 8, **options}))
    return cases


def performance_tour(overrides: dict | None = None) -> list[dict]:
    """One reviewed circuit/menu workload for each of the three required aircraft."""
    options = overrides or {}
    if "aircraft" in options or "phases" in options:
        raise ValueError("performance-tour keeps all three aircraft and phases; use run runway-menus for a focused case")
    for key, expected in {"start": "airborne", "landscape": "club_field", "entry": "continuous", "watch_frames": True, "require_native": True, "monitor_hardware": True}.items():
        if key in options and options[key] != expected:
            raise ValueError(f"performance-tour requires {key}={expected}")
    cases = []
    for aircraft in TOUR_AIRCRAFT:
        case = scenario("runway-menus", {**options, "aircraft": aircraft})
        case["id"] = f"performance-tour-{aircraft}"
        cases.append(case)
    return cases
