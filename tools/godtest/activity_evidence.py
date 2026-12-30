"""Verify the motion, simulation clock and loaded model of a completed Home activity."""
from __future__ import annotations

import csv
import math
from pathlib import Path
import re

import catalog

DRIVE_PROFILE = "experimental-god-car-drive-v2"


def boat_energy_label(pilot: dict) -> str:
    return f"fuel {pilot['fuel_ml']:.1f} mL" if "fuel_ml" in pilot else f"charge {pilot['charge']:.1%}"


def _identity_problem(manifest: dict, identity: dict) -> str:
    vehicle = manifest["aircraft"]
    flight = identity.get("flight_aircraft")
    physics = identity.get("physics")
    backend = identity.get("backend")
    camera = identity.get("camera")
    if not all(isinstance(value, dict) for value in (flight, physics, backend, camera)):
        return "missing loaded vehicle or physics identity"
    if camera.get("view") != manifest["camera"]:
        return "active vehicle camera differs from requested camera"
    model = "mt8-bisonte-electric-4wd-estimate-v1" if vehicle == "mt8-bisonte" else vehicle
    digest = flight.get("data_sha256")
    if (flight.get("requested") != vehicle or flight.get("flight") != vehicle or flight.get("model") != model
            or not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest)):
        return "selected activity, loaded vehicle or data identity differs"
    if vehicle in catalog.BOATS:
        if catalog.BOAT_ROUTES.get(manifest["id"]) != vehicle:
            return "selected boat differs from its lake scenario"
        if "paint" in manifest and (flight.get("paint") != manifest["paint"]
                                    or identity.get("returned_paint") != manifest["paint"]):
            return "boat paint was not verified on the loaded model and return to Home"
        if vehicle == catalog.MANTA_NITRO and (physics.get("tank_ml") != 300 or "pack_ah" in physics):
            return "Manta Nitro requires the stock 300 mL tank"
        if vehicle == catalog.MANTA_ELECTRIC and (physics.get("pack_ah") != 5 or "tank_ml" in physics):
            return "Manta Electric requires the stock 5 Ah pack"
        hull = physics.get("hull")
        if (physics.get("vehicle") != vehicle or physics.get("data") != digest
                or physics.get("course") != "club-oval-v2" or type(physics.get("effects")) is not bool
                or physics.get("waves") is not manifest["id"].endswith("-waves")
                or not re.fullmatch(r"[0-9a-f]{64}", str(physics.get("lake")))
                or hull not in ("native", "reference")
                or backend.get("backend") != ("native" if hull == "native" else "gdscript_reference")
                or (manifest.get("require_native") and hull != "native")):
            return "boat hull, lake, waves or backend differs"
    elif vehicle in catalog.FLIGHT_ACTIVITIES:
        if (backend.get("backend") not in ("gdscript_reference", "native") or physics.get("start") != manifest["start"]
                or physics.get("identity") != backend):
            return "start or physics backend of the glider or floatplane differs"
    elif vehicle == catalog.AIRSHIP:
        if (backend.get("backend") != "gdscript_reference" or physics.get("data_sha256") != digest
                or physics.get("start") != "air" or physics.get("wind_ned") != [0, 0, 0]):
            return "airship release, wind, data or physics backend differs"
    else:
        spawn = "track_start" if manifest["start"] == "track" else "start"
        if (backend.get("backend") not in ("gdscript_reference", "native") or physics.get("vehicle_id") != vehicle
                or physics.get("spawn_id") != spawn or not isinstance(physics.get("solver"), dict)
                or physics["solver"].get("backend_identity") != backend or not isinstance(physics.get("model"), dict)
                or physics["model"].get("id") != model or physics["model"].get("sha256") != digest):
            return "track spawn, vehicle model or installed ground physics backend differs"
    return ""


def _motion_receipt_valid(phase: dict, manifest: dict) -> bool:
    car = manifest["aircraft"] in catalog.CARS
    boat = manifest["aircraft"] in catalog.BOATS
    floatplane = manifest["aircraft"] in catalog.FLOATPLANES
    family = ("car" if car else "boat" if boat else "floatplane" if floatplane
              else "glider" if manifest["aircraft"] == catalog.GLIDER else "airship")
    pilot = phase.get("pilot")
    drive = car and manifest["id"] not in catalog.MANEUVERS
    profiles = ("experimental-god-activity-v1", DRIVE_PROFILE) if drive else ("experimental-god-activity-v1",)
    if (not isinstance(pilot, dict) or pilot.get("profile") not in profiles
            or pilot.get("family") != family or pilot.get("phase") != phase["name"]
            or pilot.get("done") is not True or pilot.get("failed") is not False):
        return False
    ticks = [phase.get("start_tick"), pilot.get("phase_start_tick"), pilot.get("phase_end_tick"), phase.get("end_tick")]
    if any(type(t) is not int for t in ticks) or not 0 <= ticks[0] <= ticks[1] < ticks[2] <= ticks[3]:
        return False
    duration = ticks[2] - ticks[1]
    motion = pilot.get("motion_ticks")
    required = math.ceil(manifest["sample_s"] * 240)
    if (type(motion) is not int or not required <= motion <= duration or pilot.get("required_motion_ticks") != required
            or pilot.get("tick") != ticks[2] or pilot.get("pilot_updates") != duration + 1):
        return False
    fields = ["forward_displacement_m", "peak_speed_mps", "speed_mps"]
    if pilot["profile"] == DRIVE_PROFILE:
        fields.extend(["brake_entry_mps", "braking_distance_m"])
    if boat:
        nitro = manifest["aircraft"] == catalog.MANTA_NITRO
        fields.append("fuel_ml" if nitro else "charge")
    elif not car:
        fields.append("max_rise_m" if floatplane else "min_agl_m")
    if any(type(pilot.get(key)) not in (int, float) or not math.isfinite(pilot[key]) for key in fields):
        return False
    if ((not boat and pilot["forward_displacement_m"] < 0.5) or pilot["peak_speed_mps"] < 0.35
            or not 0 <= pilot["speed_mps"] <= pilot["peak_speed_mps"]):
        return False
    route = pilot.get("maneuver")
    if boat:
        if nitro:
            valid_energy = 0 < pilot["fuel_ml"] < 300 and "charge" not in pilot
        else:
            valid_energy = 0 < pilot["charge"] <= 1 and "fuel_ml" not in pilot
            if manifest["aircraft"] == catalog.MANTA_ELECTRIC:
                valid_energy = valid_energy and pilot["charge"] < 1
        return (route is None and type(pilot.get("gates")) is int and 3 <= pilot["gates"] <= 6
                and (pilot["gates"] >= 4 or pilot["forward_displacement_m"] >= 0.5)
                and valid_energy and pilot["speed_mps"] >= 0.35 and pilot.get("brake_ticks") == 0)
    if manifest["id"] in catalog.MANEUVERS:
        if not isinstance(route, dict) or route.get("id") != manifest["id"]:
            return False
        fields = ["entry_tick", "steer_ticks"] + (["launch_tick", "landing_tick", "full_ticks", "stopped_ticks"]
                                                   if car else ["abeam_tick"])
        if not all(type(route.get(k)) is int for k in fields) or not 60 <= route["steer_ticks"] <= duration:
            return False
        if car:
            if (not all(type(route.get(k)) in (int, float) and math.isfinite(route[k])
                        for k in ("launch_east_m", "landing_east_m"))
                    or not ticks[1] < route["launch_tick"] <= route["landing_tick"] - 20 < route["entry_tick"] < ticks[2]
                    or not route["landing_tick"] + 120 <= route["entry_tick"]
                    or not -5.6 <= route["launch_east_m"] < -3.2 or route["landing_east_m"] <= route["launch_east_m"]
                    or route.get("settled") is not True or type(pilot.get("brake_ticks")) is not int
                    or not 60 <= route["stopped_ticks"] <= pilot["brake_ticks"]
                    or route["entry_tick"] >= ticks[2] - pilot["brake_ticks"]
                    or not 0 <= route["full_ticks"] <= route["launch_tick"] - ticks[1]
                    or (manifest["id"] == "bisonte-ramp-full" and route["full_ticks"] != route["launch_tick"] - ticks[1])):
                return False
        elif not (ticks[1] < route["entry_tick"] < route["abeam_tick"] < ticks[2] and pilot["min_agl_m"] >= 3):
            return False
    elif route is not None:
        return False
    if car:
        brake = pilot.get("brake_ticks")
        if pilot["profile"] == DRIVE_PROFILE:
            hold = pilot.get("stopped_ticks")
            if (type(brake) is not int or type(hold) is not int or not 61 <= hold <= brake
                    or not 0.35 <= pilot["brake_entry_mps"] <= pilot["peak_speed_mps"]
                    or not 0 < pilot["braking_distance_m"] <= pilot["peak_speed_mps"] * (brake - hold + 1) / 240 + 0.001):
                return False
        return (phase.get("damage_stage_end") in ("intact", "scuffed", "damaged")
                and type(brake) is int and 1 <= brake <= duration - motion and pilot["speed_mps"] <= 0.30)
    if floatplane:
        # The hull may lift as it gains speed, but a taxi stays on the water.
        return 0 <= pilot["max_rise_m"] <= 0.3 and pilot["speed_mps"] >= 0.35 and pilot.get("brake_ticks") == 0
    return pilot["min_agl_m"] >= 1.0 and pilot["speed_mps"] >= 0.35 and pilot.get("brake_ticks") == 0


def _verify_motion_window(phase: dict, samples: list, heading: float) -> None:
    # The driver samples every 100 ms of wall time. Allow one missed interval
    # plus frame jitter at real-time pace. Larger holes cannot establish movement.
    max_gap_ticks = 60
    pilot = phase["pilot"]
    start, end = pilot["phase_start_tick"], pilot["phase_end_tick"]
    motion_end = end - pilot["brake_ticks"]
    motion_start = motion_end - pilot["motion_ticks"]
    samples = [(tick, n, e) for tick, n, e in samples if start <= tick <= end]
    if (len(samples) < 2 or samples[0][0] - start > max_gap_ticks or end - samples[-1][0] > max_gap_ticks):
        raise ValueError("trajectory does not cover both ends of the claimed maneuver")
    driven = [sample for sample in samples if motion_start <= sample[0] <= motion_end]
    if (len(driven) < 2 or driven[0][0] - motion_start > max_gap_ticks
            or motion_end - driven[-1][0] > max_gap_ticks):
        raise ValueError("trajectory does not span the claimed continuous motion")
    peak = 0.0
    for (left, n0, e0), (right, n1, e1) in zip(samples, samples[1:]):
        interval = right - left
        if interval <= 0 or interval > max_gap_ticks:
            raise ValueError("trajectory has an unsupported sample gap")
        speed = math.hypot(n1 - n0, e1 - e0) * 240 / interval
        peak = max(peak, speed)
        # Straight-line chords slightly understate curved travel. Retain a
        # 2% allowance against the pilot's 0.35 m/s horizontal speed threshold.
        if motion_start <= left and right <= motion_end and speed < 0.35 * 0.98:
            raise ValueError("sampled positions contradict continuous motion")
    first, last = samples[0], samples[-1]
    north, east = last[1] - first[1], last[2] - first[2]
    distance = north * math.cos(heading) + east * math.sin(heading)
    # An unobserved fraction of each endpoint may shorten or lengthen the
    # chord. Bound that allowance by sampled speed, never by a claimed peak.
    # The Ready orientation precedes the pilot's begin_phase by a few ticks.
    missing_seconds = (first[0] - start + end - last[0]) / 240
    tolerance = 0.02 + missing_seconds * (peak + 0.35) + 0.02 * math.hypot(north, east)
    # A fast boat can be west of the launch point on the return straight.
    returning = phase["name"] == "boat_oval" and pilot["gates"] >= 4
    if (not returning and distance <= 0) or abs(pilot["forward_displacement_m"] - distance) > tolerance:
        raise ValueError("claimed forward displacement differs from sampled forward displacement")
    if phase["name"] == "boat_oval":
        # Require ordered samples of the opening straight, bend and, when
        # claimed, the turn onto the return leg. Leave room for frame jitter.
        track = iter(samples)
        if (math.hypot(first[1] - 102, first[2] - 119) > 1
                or not any(abs(n - 102) < 3 and abs(e - 139) < 2 for _, n, e in track)
                or not any(abs(n - 110) < 3 and abs(e - 147) < 3 for _, n, e in track)
                or (returning and not any(abs(n - 118) < 3 and abs(e - 139) < 3 for _, n, e in track))):
            raise ValueError("trajectory lacks the claimed Club oval gates")
    if phase["name"] == "car_drive" and (pilot.get("profile") == DRIVE_PROFILE or "maneuver" in pilot):
        hold = pilot["stopped_ticks"] if pilot.get("profile") == DRIVE_PROFILE else pilot["maneuver"]["stopped_ticks"]
        stopped = [p for p in samples if p[0] >= end - hold + 1]
        if len(stopped) < 2:
            raise ValueError("insufficient trajectory samples during stop")
        for (t, n, e), (t1, n1, e1) in zip(stopped, stopped[1:]):
            if math.hypot(n1 - n, e1 - e) * 240 > .31 * (t1 - t):
                raise ValueError("sampled movement contradicts the sustained stop")
        if pilot.get("profile") == DRIVE_PROFILE:
            # A chord through sampled braking positions cannot exceed the
            # pilot's full horizontal path. Short stops may fall between samples.
            braking = [p for p in samples if motion_end <= p[0] <= end - hold + 1]
            chord_sum = sum(math.hypot(n1 - n, e1 - e)
                            for (_, n, e), (_, n1, e1) in zip(braking, braking[1:]))
            if chord_sum > pilot["braking_distance_m"] + 0.001:
                raise ValueError("sampled movement exceeds reported braking distance")
    if "maneuver" in pilot:
        route = pilot["maneuver"]
        def nearest(tick):
            return min(samples, key=lambda sample: abs(sample[0] - tick))
        _, en, ee = nearest(route["entry_tick"])
        if route["id"] == "blimp-turn":
            _, an, ae = nearest(route["abeam_tick"])
            if (abs(ee - first[2] - 10) > 1 or an > first[1] - 9 or ae < ee + 5
                    or last[1] > first[1] - 9 or last[2] > first[2] + 5 or math.hypot(*last[1:]) > 12.5
                    or any(math.hypot(n, e) > 50 for _, n, e in samples)):
                raise ValueError("trajectory lacks a local blimp turn and return")
        else:
            # Stock figure eight. The pilot crosses the north side of the eastern
            # hairpin at entry and brakes as it passes the easternmost point.
            center_north, turn_east, radius, half_lane = 39.6, 12.0, 7.2, 1.6
            if (abs(ee - turn_east) > 1 or abs(en - (center_north + radius)) > half_lane
                    or abs(last[1] - center_north) > half_lane or abs(last[2] - (turn_east + radius)) > half_lane
                    or any(abs(nearest(route[leg + "_tick"])[2] - route[leg + "_east_m"]) > 1
                           for leg in ("launch", "landing"))):
                raise ValueError("trajectory lacks tabletop approach or eastern bend")
    if peak > pilot["peak_speed_mps"] * 1.02 + 0.01:
        raise ValueError("claimed peak speed is below sampled horizontal speed")


def _verify_trajectory(path: Path, phases: dict, state: list) -> None:
    """Corroborate per-tick pilot receipts with the driver's independently sampled positions."""
    samples = {key: [] for key in phases}
    jump_heights = {}
    last = {}
    if not isinstance(state, list) or len(state) != 13:
        raise ValueError("missing initial rigid body for forward direction")
    quat = state[6:10]
    if (not all(type(v) in (int, float) and math.isfinite(v) for v in quat)
            or not math.isclose(sum(v * v for v in quat), 1.0, abs_tol=1e-5)):
        raise ValueError("invalid initial orientation")
    w, x, y, z = quat
    heading = math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
    if path.is_symlink() or path.stat().st_size > 64 * 1024 * 1024:
        raise ValueError("invalid trajectory file or size")
    with path.open(newline="", encoding="utf-8") as stream:
        rows = csv.DictReader(stream, strict=True)
        for row in rows:
            if row["phase"] not in catalog.ACTIVITY_PHASES:
                continue
            key = (int(row["cycle"]), row["phase"])
            if key not in phases:
                continue
            phase = phases[key]
            tick, when = int(row["tick"]), int(row["wall_usec"])
            north, east, down = (float(row[name]) for name in ("north_m", "east_m", "down_m"))
            if (not phase["start_tick"] <= tick <= phase["end_tick"]
                    or not phase["start_usec"] <= when <= phase["end_usec"]
                    or row["paused"] != "0" or row["crashed"] != "0"
                    or not all(math.isfinite(v) for v in (north, east, down))
                    or not math.isclose(float(row["sim_s"]), tick / 240, abs_tol=1e-5)):
                raise ValueError(f"{key}: invalid accepted trajectory sample")
            route = phase["pilot"].get("maneuver", {})
            if (route.get("id") in ("bisonte-ramp", "bisonte-ramp-full")
                    and route["launch_tick"] <= tick < route["landing_tick"] and -5.6 <= east <= 1):
                jump_heights[key] = max(jump_heights.get(key, 0), -down)
            point = (tick, north, east)
            if key in last and (tick < last[key][0] or when < last[key][1]):
                raise ValueError(f"{key}: trajectory clock regressed")
            if key in last and tick == last[key][0]:
                if point != samples[key][-1]:
                    raise ValueError(f"{key}: position changed at the same tick")
            else:
                samples[key].append(point)
            last[key] = (tick, when)
    for key, phase in phases.items():
        try:
            _verify_motion_window(phase, samples[key], heading)
            # The stock tabletop is 0.48 m high on the 0.035 m pad. Require an
            # independent datum sample well above the deck during tire/hull separation.
            if phase["name"] == "car_drive" and "maneuver" in phase["pilot"] and jump_heights.get(key, 0) < .78:
                raise ValueError("trajectory does not corroborate tabletop airtime")
        except ValueError as error:
            raise ValueError(f"{key}: {error}") from error


def activity_problems(directory: Path, manifest: dict, requested: dict, runtime: dict, phases: list) -> list[str]:
    vehicle = manifest["aircraft"]
    if vehicle not in catalog.ACTIVITIES and requested["aircraft"] not in catalog.ACTIVITIES:
        return []
    if {k: manifest.get(k) for k in requested} != requested or manifest.get("paint") != requested.get("paint"):
        return ["requested activity and resolved workload differ"]
    expected = [name for name in manifest["phases"] if name in catalog.ACTIVITY_PHASES]
    if not expected and not any(p.get("name") == "loading" and p.get("status") == "complete"
                                for p in phases if isinstance(p, dict)):
        return []
    problems = []
    identity_issue = _identity_problem(manifest, runtime.get("identity", {}))
    if identity_issue:
        problems.append(identity_issue)
    measured = {}
    records = [p for p in phases if isinstance(p, dict) and p.get("name") in catalog.ACTIVITY_PHASES]
    if [(p.get("cycle"), p["name"]) for p in records] != [
            (cycle, name) for cycle in range(int(manifest["cycles"])) for name in expected]:
        problems.append("requested activity phases differ from the recorded cycles")
    pilot_identity = runtime.get("identity", {}).get("pilot", {})
    configured = pilot_identity.get("profile", {}) if isinstance(pilot_identity, dict) else {}
    for phase in records:
        if phase.get("status") != "complete":
            continue
        if phase.get("requested") is not True or not _motion_receipt_valid(phase, manifest):
            problems.append(f"{phase.get('id')}: motion receipt does not verify the requested maneuver")
            continue
        if isinstance(configured, dict) and "profile" in configured and phase["pilot"]["profile"] != configured["profile"]:
            problems.append(f"{phase.get('id')}: motion profile differs from configured pilot")
            continue
        measured[(phase["cycle"], phase["name"])] = phase
    if measured:
        try:
            _verify_trajectory(directory / "trajectory.csv", measured, runtime["identity"].get("initial_state"))
        except (OSError, ValueError, TypeError, KeyError, csv.Error) as error:
            problems.append(f"activity trajectory evidence: {error}")
    return problems
