"""Reduce bounded accepted-tick evidence for experimental physical courses.

Receipts establish observations in this simulator, not physical or target-hardware
qualification. A pilot's own done flag is never a substitute for these checks.
"""
from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path
import re

import course_catalog as catalog

FORMAT = "openrc-godtest-course-evidence-v1"
MAX_BYTES = 512 * 1024 * 1024
MAX_LINE_BYTES = 1024 * 1024
MAX_SAMPLES = 500_000
MAX_EVENTS = 20_000
MAX_PHASES = 50
MAX_AIRBORNE_EPISODES = 128
HZ = 240
FILENAME = "course-evidence.jsonl"


def _number(value):
    return type(value) in (int, float) and math.isfinite(value)


def _vector(value, count):
    return isinstance(value, list) and len(value) == count and all(_number(v) for v in value)


def _text(value):
    return isinstance(value, str) and 0 < len(value) <= 512


def _int(value, minimum=0):
    return type(value) is int and value >= minimum


class _EvidenceError(ValueError):
    def __init__(self, message, code=None):
        super().__init__(message)
        self.code = code


def _need(condition, message, code=None):
    if not condition:
        raise _EvidenceError(message, code)


def _location(phase, line, tick):
    return {"file": FILENAME, "line": line, "cycle": phase.cycle if phase else None,
            "phase_id": phase.phase_id if phase and len(phase.phase_id) <= 96 else None,
            "tick": tick if _int(tick) and tick < 2**63 else None}


def _rejected(failure):
    return {"issues": ["course evidence: " + failure["message"]], "summaries": [], "first_failure": failure}


def _evidence_step(code):
    if code in ("course.receipt", "course.phase_incomplete", "course.phases"):
        return "Check runtime.json for the first failed phase and observer completion before retrying."
    if code in ("course.tick_sequence", "course.tick_clock", "course.discontinuity"):
        return "Check adjacent accepted samples for consecutive ticks, 240 Hz time and position continuity."
    if code.startswith("course.drone.") or code == "course.car.gate_order":
        return "Compare the preceding positions and gate order against the prepared course geometry."
    if code in ("course.digest", "course.file", "course.truncated", "course.trailer"):
        return "Collect the entire original run again and verify its runtime receipt, counts and SHA-256."
    return "Inspect this record against the course contract and collect a fresh run if the data is incomplete."


def _identity(begin, manifest, runtime):
    ident = begin.get("identity")
    course = manifest["course"]
    _need(isinstance(ident, dict), "missing prepared course identity")
    vehicle = manifest["aircraft"]
    model = "mt8-bisonte-electric-4wd-estimate-v1" if vehicle == catalog.CARS[0] else vehicle
    _need(ident.get("vehicle_id") == vehicle and ident.get("model_id") == model,
          "prepared vehicle/model differs from request")
    _need(ident.get("field_id") == "default" and ident.get("course_id") == course["course_id"]
          and _text(ident.get("course_identity")), "prepared field or course identity differs")
    actual = runtime.get("identity", {})
    _need(isinstance(actual, dict), "runtime identity unavailable")
    _need(actual.get("course") == ident, "prepared course geometry differs from runtime identity")
    flight = actual.get("flight_aircraft", {})
    _need(isinstance(flight, dict) and flight.get("requested") == vehicle and flight.get("flight") == vehicle
          and flight.get("model") == model, "runtime vehicle/model identity differs")
    backend = ident.get("backend")
    _need(isinstance(backend, (str, dict)) and bool(backend) and backend == actual.get("backend"),
          "prepared and runtime backend identities differ")
    kind = course["kind"]
    physics = actual.get("physics", {})
    if kind == "runway_takeoff":
        field = actual.get("field", {})
        _need(isinstance(field, dict) and ident["course_identity"] == field.get("sha256"),
              "runway field identity differs")
        runway = ident.get("runway")
        keys = ("center_north_m", "center_east_m", "length_east_west_m", "width_north_south_m")
        _need(isinstance(runway, dict) and all(_number(runway.get(k)) for k in keys)
              and runway[keys[2]] > 0 and runway[keys[3]] > 0, "invalid prepared runway rectangle")
    elif kind == "drone_race":
        race = physics.get("race", {}) if isinstance(physics, dict) else {}
        _need(isinstance(race, dict) and ident["course_identity"] == race.get("course")
              and ident.get("ruleset") == race.get("ruleset") == "openrc-local-race-v1"
              and ident.get("path_policy") == race.get("path_policy") == "openrc-chord-path-v2",
              "race course or adjudication identity differs")
        gates = ident.get("gate_ids")
        _need(isinstance(gates, list) and 3 <= len(gates) <= 32 and all(_text(x) for x in gates)
              and len(set(gates)) == len(gates), "invalid prepared gate roster")
        geometry = ident.get("gates")
        _need(isinstance(geometry, list) and len(geometry) == len(gates), "prepared gate geometry is unavailable")
        for gate, gate_id in zip(geometry, gates):
            _need(isinstance(gate, dict) and gate.get("id") == gate_id
                  and all(_vector(gate.get(key), 3) for key in ("c", "n", "u", "v"))
                  and _number(gate.get("w")) and gate["w"] > 0
                  and _number(gate.get("h")) and gate["h"] > 0, "invalid prepared gate geometry")
            axes = [gate[key] for key in ("n", "u", "v")]
            _need(all(math.isclose(sum(v*v for v in axis), 1.0, rel_tol=0, abs_tol=1e-6) for axis in axes)
                  and all(abs(sum(a*b for a, b in zip(axes[i], axes[j]))) <= 1e-6
                          for i, j in ((0, 1), (0, 2), (1, 2))), "gate axes are not orthonormal")
    else:
        field_course = physics.get("course", {}) if isinstance(physics, dict) else {}
        _need(isinstance(field_course, dict) and ident["course_identity"] == field_course.get("sha256")
              and physics.get("spawn_id") == "track_start", "track course or spawn identity differs")
        track = ident.get("track")
        keys = ("center_north_m", "center_east_m", "half_straight_m", "radius_m", "lane_width_m")
        _need(isinstance(track, dict) and all(_number(track.get(k)) for k in keys)
              and all(track[k] > 0 for k in keys[2:]), "invalid prepared ground track")
        _need(track.get("id") == course["course_id"], "prepared track ID differs from request")
        spawns = track.get("spawns")
        _need(isinstance(spawns, list), "prepared track spawns are unavailable")
        starts = [entry for entry in spawns if isinstance(entry, dict) and entry.get("id") == "track_start"]
        _need(len(starts) == 1 and all(_number(starts[0].get(k)) for k in ("north_m", "east_m", "heading_rad"))
              and abs(starts[0]["north_m"] - (track["center_north_m"] - track["radius_m"])) <= 0.01
              and abs(math.remainder(starts[0]["heading_rad"] - math.pi / 2, math.tau)) <= 0.01,
              "track_start geometry is missing or incompatible")
        ramps = track.get("ramps")
        _need(isinstance(ramps, list) and len(ramps) <= 16, "missing prepared ramp geometry")
        ids = []
        for ramp in ramps:
            keys = ("north_m", "east_m", "height_m", "approach_m", "deck_m", "descent_m", "width_m")
            _need(isinstance(ramp, dict) and _text(ramp.get("id")) and all(_number(ramp.get(k)) for k in keys)
                  and ramp["height_m"] >= 0 and ramp["approach_m"] > 0 and ramp["deck_m"] >= 0
                  and ramp["descent_m"] > 0 and ramp["width_m"] > 0, "invalid prepared ramp geometry")
            ids.append(ramp["id"])
        _need(len(ids) == len(set(ids)) and (course["mode"] == "circuit" or course["mode"] in ids),
              "requested obstacle missing or duplicated")
    return ident


def _stadium(track, position):
    north = position[0] - track["center_north_m"]
    east = position[1] - track["center_east_m"]
    half, radius = track["half_straight_m"], track["radius_m"]
    lateral = abs(math.hypot(north, max(0.0, abs(east) - half)) - radius)
    length = 4 * half + math.tau * radius
    if -half <= east <= half and north <= 0:
        progress = east + half
    elif east > half:
        progress = 2 * half + radius * math.atan2(east - half, -north)
    elif -half <= east <= half:
        progress = 2 * half + math.pi * radius + half - east
    else:
        progress = 4 * half + math.pi * radius + radius * math.atan2(-east - half, north)
    return progress, length, lateral


def _car_gates(track, mode):
    cn, ce = track["center_north_m"], track["center_east_m"]
    half, radius, width = track["half_straight_m"], track["radius_m"], track["lane_width_m"] / 2
    spawn = next(x for x in track["spawns"] if x.get("id") == "track_start")
    start = spawn["east_m"] + 3.0
    _need(ce - half < start < ce, "track start gate is outside its straight")
    def gate(name, north, east, nn, ne):
        return {"id": name, "north": north, "east": east, "nn": nn, "ne": ne, "width": width}
    if mode == "circuit":
        return [gate("start", cn-radius, start, 0, 1), gate("south_mid", cn-radius, ce, 0, 1),
                gate("east_turn", cn, ce+half+radius, 1, 0), gate("north_mid", cn+radius, ce, 0, -1),
                gate("west_turn", cn, ce-half-radius, -1, 0), gate("finish", cn-radius, start, 0, 1)]
    ramp = next(r for r in track["ramps"] if r["id"] == mode)
    entry = ramp["east_m"] - ramp["deck_m"]/2 - ramp["approach_m"]
    exit_ = ramp["east_m"] + ramp["deck_m"]/2 + ramp["descent_m"]
    _need(abs(ramp["north_m"] - (cn-radius)) <= .01 and spawn["east_m"] < entry < exit_ < ce + half,
          "obstacle gates do not follow the prepared spawn and track")
    return [gate("feature_entry", cn-radius, entry, 0, 1), gate("feature_exit", cn-radius, exit_, 0, 1)]


class _Phase:
    def __init__(self, begin, manifest, runtime, phase):
        self.course = manifest["course"]
        self.kind = self.course["kind"]
        self.identity = _identity(begin, manifest, runtime)
        if self.kind == "runway_takeoff":
            initial = begin.get("initial_state")
            _need(isinstance(initial, dict) and _vector(initial.get("position"), 3)
                  and _vector(initial.get("velocity_ned"), 3) and _vector(initial.get("attitude"), 4)
                  and math.isclose(sum(v*v for v in initial["attitude"]), 1.0, rel_tol=0, abs_tol=1e-4)
                  and math.hypot(*initial["velocity_ned"]) <= self.course["max_start_speed_mps"],
                  "runway takeoff did not begin from an observed stationary accepted state")
        self.cycle = begin["cycle"]
        self.index = begin["phase_index"]
        self.phase_id = begin["phase_id"]
        self.begin_tick = begin["tick"]
        self.phase = phase
        self.last_tick = self.begin_tick
        self.last_position = initial["position"] if self.kind == "runway_takeoff" else None
        self.last_speed = math.hypot(*initial["velocity_ned"]) if self.kind == "runway_takeoff" else 0.0
        self.samples = 0
        self.events = 0
        self.max_speed = 0.0
        self.speed_hold = self.max_speed_hold = 0
        self.speed_hold_distance = 0.0
        self.pace_verified = False
        self.ground_run = self.ground_peak = 0
        self.ground_total = 0
        self.clear_run = self.clear_peak = 0
        self.clear_start_tick = None
        self.clear_peak_agl = None
        self.roll_rebounds = []
        self.ground_ready = False
        self.liftoff = False
        self.climb = False
        self.roll_start_east = None
        self.roll_end_east = None
        self.mu_min = self.mu_max = None
        self.friction_rows = 0
        self.race_ids = set()
        self.race_attempt = None
        self.race_countdown_time = None
        self.race_countdown_tick = None
        self.race_go_time = None
        self.race_go_tick = None
        self.race_lap_start = None
        self.race_lap_durations = []
        self.race_lap_ticks = []
        self.race_go = False
        self.next_gate = 0
        self.race_laps = 0
        self.race_finished = False
        self.race_last_time = -1.0
        self.pending_crossings = []
        self.sample_pair = None
        self.settle_run = self.settle_peak = 0
        self.route_progress = 0.0
        self.last_progress = None
        self.car_gates = _car_gates(self.identity["track"], self.course["mode"]) if self.kind == "car_track" else []
        self.car_next_gate = 0
        self.car_gate_ticks = []
        self.visited = False
        self.approach_seen = False
        self.exited = False
        self.takeoff_in_obstacle = False
        self.previous_wheel_supported = False
        self.jump_active = False
        self.jump_run = self.jump_peak = 0
        self.jump_landed = False
        self.airborne_run = self.airborne_peak = 0
        self.airborne_start_tick = None
        self.airborne_peak_agl = None
        self.airborne_episode_count = 0
        self.airborne_episodes = []
        self.max_agl = 0.0
        self.pending_tick = None
        self.line = None
        self.failure = None

    def _miss(self, tick, code, message, next_step, expected, observed):
        # Keep checking the stream. A later integrity failure invalidates even
        # an earlier plausible observation, including one from another cycle.
        if self.failure is None:
            self.failure = {**_location(self, self.line, tick), "category": "physical",
                            "code": code, "message": message, "next_step": next_step,
                            "expected": expected, "observed": observed}

    def event(self, record):
        tick = record.get("tick")
        _need(_int(tick) and self.last_tick <= tick <= self.last_tick + 1 and tick > self.begin_tick,
              "course event is outside the current accepted tick")
        if tick > self.last_tick:
            self.pending_tick = tick
        event = record.get("event")
        _need(isinstance(event, dict) and _text(event.get("type")), "invalid course event")
        when = event.get("time_s")
        if when is not None:
            _need(_number(when) and (tick - 1) / HZ - 1e-6 <= when <= tick / HZ + 1e-6,
                  "course event clock does not belong to its accepted tick")
        name = event["type"]
        if self.kind == "drone_race":
            if name in ("impact", "scrape", "prop_damage", "crash", "pack_depleted", "race_abort", "race_refused", "race_cancelled"):
                self._miss(tick, "course.drone.interrupted", "drone race recorded a contact, crash, refusal or abort",
                           "Inspect the event and adjacent positions at the next gate.",
                           {"uninterrupted": True}, {"event": name, "next_gate_index": self.next_gate})
            if name.startswith("race_"):
                _need(_number(when) and when >= self.race_last_time, "race event clock regressed")
                self.race_last_time = when
                eid, attempt = event.get("event_id"), event.get("attempt")
                _need(_text(eid) and eid not in self.race_ids and _int(attempt, 1), "missing or duplicate race event identity")
                self.race_ids.add(eid)
                if self.race_attempt is None:
                    self.race_attempt = attempt
                _need(attempt == self.race_attempt, "race attempt changed within the phase")
                if name == "race_countdown":
                    _need(self.race_countdown_time is None and not self.race_go
                          and event.get("countdown_ticks") == 720,
                          "race countdown is missing, duplicated or differs from the rules")
                    self.race_countdown_time, self.race_countdown_tick = when, tick
                elif name == "race_go":
                    _need(self.race_countdown_time is not None and not self.race_go and self.next_gate == 0
                          and math.isclose(when - self.race_countdown_time, 720 / HZ, rel_tol=0, abs_tol=1e-6),
                          "race GO does not follow the complete countdown")
                    self.race_go = True
                    self.race_go_time, self.race_lap_start, self.race_go_tick = when, when, tick
                elif name == "race_gate":
                    gates = self.identity["gate_ids"]
                    _need(self.race_go and not self.race_finished and self.next_gate < len(gates)
                          and _int(event.get("gate")) and event.get("gate") == self.next_gate
                          and event.get("gate_id") == gates[self.next_gate]
                          and _int(event.get("lap"), 1) and event.get("lap") == self.race_laps + 1
                          and _number(event.get("u_m")) and _number(event.get("v_m")),
                          "race gate is missing, out of order or mismatched", "course.drone.gate_order")
                    self.next_gate += 1
                    if tick == self.last_tick:
                        _need(self.sample_pair is not None and self.sample_pair[0] == tick,
                              "race gate has no adjacent accepted positions")
                        self._crossing(event, self.sample_pair[1], self.sample_pair[2], tick)
                    else:
                        self.pending_crossings.append((tick, event))
                elif name == "race_lap":
                    _need(self.race_go and self.next_gate == len(self.identity["gate_ids"])
                          and _int(event.get("lap"), 1) and event.get("lap") == self.race_laps + 1
                          and _number(event.get("duration_s")) and event["duration_s"] > 0
                          and math.isclose(event["duration_s"], when - self.race_lap_start,
                                           rel_tol=0, abs_tol=1e-6),
                          "race lap does not follow all prepared gates")
                    self.race_lap_durations.append(event["duration_s"])
                    self.race_lap_ticks.append(tick)
                    self.race_lap_start = when
                    self.race_laps += 1
                    self.next_gate = 0
                elif name == "race_finish":
                    durations = event.get("lap_durations_s")
                    _need(self.race_laps == 3 and event.get("laps") == 3 and not self.race_finished
                          and _number(event.get("total_s")) and event["total_s"] > 0
                          and math.isclose(event["total_s"], when - self.race_go_time, rel_tol=0, abs_tol=1e-6)
                          and isinstance(durations, list) and len(durations) == 3
                          and all(_number(value) and math.isclose(value, observed, rel_tol=0, abs_tol=1e-6)
                                  for value, observed in zip(durations, self.race_lap_durations)),
                          "race finish does not follow three valid laps")
                    self.race_finished = True
        elif self.kind == "car_track":
            if name in ("damage", "crash", "impact", "recovery", "reset"):
                self._miss(tick, "course.car.incident", "car course recorded damage, impact or recovery",
                           "Review wheel and hull contacts around the event.",
                           {"clean_run": True}, {"event": name})
        else:
            if name in ("crash", "impact", "recovery", "reset"):
                self._miss(tick, "course.runway.incident", "runway takeoff recorded a crash or reset",
                           "Inspect wheel contact and climb immediately before the event.",
                           {"clean_run": True}, {"event": name})
        self.events += 1

    def _crossing(self, event, previous, position, tick):
        _need(previous is not None, "race gate has no preceding accepted position")
        gate = self.identity["gates"][event["gate"]]
        def dot(axis, value):
            return sum(a * b for a, b in zip(axis, value))
        a = [previous[i] - gate["c"][i] for i in range(3)]
        b = [position[i] - gate["c"][i] for i in range(3)]
        d0, d1 = dot(gate["n"], a), dot(gate["n"], b)
        _need(d0 < 0 <= d1 and (d1 - d0) * HZ >= 1.0,
              "race gate event contradicts directed accepted motion", "course.drone.gate_direction")
        fraction = -d0 / (d1 - d0)
        crossing = [a[i] + fraction * (b[i] - a[i]) for i in range(3)]
        u, v = dot(gate["u"], crossing), dot(gate["v"], crossing)
        epsilon = 250.0 / (HZ * HZ * 8.0)
        expected_time = (tick - 1 + fraction) / HZ
        _need(abs(u) + epsilon < gate["w"] and abs(v) + epsilon < gate["h"]
              and math.isclose(u, event["u_m"], rel_tol=0, abs_tol=1e-4)
              and math.isclose(v, event["v_m"], rel_tol=0, abs_tol=1e-4)
              and math.isclose(expected_time, event["time_s"], rel_tol=0, abs_tol=1e-6),
              "race gate event contradicts the prepared aperture or crossing clock", "course.drone.gate_crossing")

    def sample(self, row):
        tick = row.get("tick")
        _need(_int(tick) and tick == self.last_tick + 1 and (self.pending_tick is None or self.pending_tick == tick),
              "accepted course sample tick is missing, repeated or out of order", "course.tick_sequence")
        self.pending_tick = None
        _need(_number(row.get("time_s")) and math.isclose(row["time_s"], tick / HZ, rel_tol=0, abs_tol=1e-6),
              "course sample does not match the 240 Hz clock", "course.tick_clock")
        p, v, q = row.get("position"), row.get("velocity_ned"), row.get("attitude")
        _need(_vector(p, 3) and _vector(v, 3) and _vector(q, 4)
              and math.isclose(sum(x*x for x in q), 1.0, rel_tol=0, abs_tol=1e-4),
              "invalid accepted course state")
        _need(row.get("paused") is False and type(row.get("crashed")) is bool,
              "course sample is paused, crashed or lacks explicit state")
        if row["crashed"]:
            self._miss(tick, "course.crash", "course sample recorded a crash",
                       "Review contact events and the last accepted velocities before the crash.",
                       {"crashed": False}, {"crashed": True})
        _need(all(abs(x) <= 1_000_000 for x in p) and all(abs(x) <= 10_000 for x in v),
              "accepted course state exceeds the observation bounds")
        speed = math.hypot(*v)
        if self.last_position is not None:
            displacement = math.dist(p, self.last_position)
            _need(displacement <= max(speed, self.last_speed) / HZ + 0.05,
                  "course position jumped between accepted ticks", "course.discontinuity")
        previous = self.last_position
        self.previous_sample_position = previous
        self.horizontal_step_m = (math.hypot(p[0] - previous[0], p[1] - previous[1])
                                  if previous is not None else 0.0)
        self.sample_pair = (tick, previous, p)
        for event_tick, event in self.pending_crossings:
            _need(event_tick == tick, "race crossing is missing its accepted endpoint")
            self._crossing(event, previous, p, tick)
        self.pending_crossings.clear()
        self.last_position, self.last_speed = p, speed
        self.max_speed = max(self.max_speed, speed)
        agl = row.get("agl_m")
        if _number(agl):
            self.max_agl = max(self.max_agl, agl)
        if self.kind in ("runway_takeoff", "car_track"):
            support = row.get("support")
            _need(isinstance(support, dict) and _int(support.get("wheel_count"))
                  and support["wheel_count"] <= 16 and type(support.get("airborne")) is bool,
                  "wheel support observation is unavailable")
            wheels = support["wheel_count"]
            if self.kind == "car_track":
                _need(wheels <= 4 and _int(support.get("hull_count"))
                      and support["airborne"] is (wheels == 0 and support["hull_count"] == 0),
                      "car wheel/hull support contradicts airborne state")
                _need(_text(row.get("damage_stage")) and _int(row.get("wall_contact_count")),
                      "car damage or wall contact state is unavailable")
                damage = row.get("damage")
                keys = ("body_damage", "suspension_damage", "drive_scale")
                _need(isinstance(damage, dict) and all(_number(damage.get(key)) for key in keys),
                      "car numeric damage or drive authority is unavailable")
                if row["damage_stage"] != "intact" or row["wall_contact_count"] != 0:
                    self._miss(tick, "course.car.contact", "car damage or wall contact state is not clean",
                               "Inspect the car path and wall contacts immediately before this tick.",
                               {"intact": True, "wall_contact": False},
                               {"intact": row["damage_stage"] == "intact", "wall_contact": row["wall_contact_count"] > 0})
                if not (0 <= damage["body_damage"] <= 1e-12 and 0 <= damage["suspension_damage"] <= 1e-12
                        and 1 - 1e-12 <= damage["drive_scale"] <= 1 + 1e-12):
                    self._miss(tick, "course.car.damage", "car numeric damage or drive authority changed",
                               "Compare wheel loads and hull support before and after the first damage change.",
                               {"body_damage": 0, "suspension_damage": 0, "drive_scale": 1, "tolerance": 1e-12},
                               {key: damage[key] for key in keys})
            else:
                _need(support["airborne"] is (wheels == 0), "runway wheel support contradicts airborne state")
            rows = row.get("contact_rows", [])
            _need(isinstance(rows, list) and len(rows) <= 32, "invalid contact rows")
            if rows:
                _need(sum(r.get("grounded") is True for r in rows if isinstance(r, dict)) == wheels,
                      "wheel support count differs from contact observations")
            for contact in rows:
                _need(isinstance(contact, dict) and type(contact.get("grounded")) is bool,
                      "invalid contact observation")
                for key in ("normal_n", "longitudinal_force_n", "lateral_force_n", "slip_speed_mps", "mu", "rolling"):
                    _need(key not in contact or _number(contact[key]), "nonfinite contact observation")
                if "position" in contact:
                    _need(_vector(contact["position"], 3), "invalid contact position")
                for key in ("normal_n", "mu", "rolling"):
                    _need(key not in contact or contact[key] >= 0, "negative normal load or friction coefficient")
                if "normal_n" in contact:
                    _need(contact["grounded"] is (contact["normal_n"] > 0),
                          "wheel contact flag differs from observed normal load")
                if contact["grounded"] and all(_number(contact.get(key)) for key in ("normal_n", "longitudinal_force_n", "lateral_force_n", "slip_speed_mps")):
                    self.friction_rows += 1
                if contact["grounded"] and _number(contact.get("mu")):
                    mu = contact["mu"]
                    self.mu_min = mu if self.mu_min is None else min(mu, self.mu_min)
                    self.mu_max = mu if self.mu_max is None else max(mu, self.mu_max)
            if self.kind == "runway_takeoff":
                self._runway_sample(row, wheels, rows)
            else:
                surface = row.get("center_surface")
                if surface is not None:
                    _need(isinstance(surface, dict), "invalid car center surface observation")
                    for key in ("mu", "track_coverage"):
                        if surface.get(key) is not None:
                            _need(_number(surface[key]) and surface[key] >= 0,
                                  "invalid car center surface metric")
                    if surface.get("track_coverage") is not None:
                        _need(surface["track_coverage"] <= 1, "invalid car track coverage")
                self._car_sample(row, wheels, support["hull_count"], speed)
        self.samples += 1
        self.last_tick = tick

    def _runway_sample(self, row, wheels, rows):
        runway = self.identity["runway"]
        if wheels:
            if self.liftoff:
                self._miss(row["tick"], "course.runway.recontact", "wheel contact returned after confirmed liftoff",
                           "Compare vertical speed and wheel loads across the first recontact.",
                           {"wheel_count": 0}, {"wheel_count": wheels, "clear_ticks": self.clear_run})
            if self.clear_run:
                _need(len(self.roll_rebounds) < 128, "runway roll rebound episode bound reached")
                self.roll_rebounds.append({"start_tick": self.clear_start_tick, "end_tick": row["tick"],
                                           "ticks": self.clear_run, "peak_body_agl_m": self.clear_peak_agl})
                self.clear_run = 0
                self.clear_start_tick = None
                self.clear_peak_agl = None
            grounded = [r for r in rows if r.get("grounded") is True]
            _need(len(grounded) == wheels and all(_vector(r.get("position"), 3) for r in grounded),
                  "supported wheel positions are unavailable")
            for contact in grounded:
                p = contact["position"]
                north = abs(p[0] - runway["center_north_m"])
                east = abs(p[1] - runway["center_east_m"])
                if north > runway["width_north_south_m"] / 2 or east > runway["length_east_west_m"] / 2:
                    self._miss(row["tick"], "course.runway.boundary", "supported wheel left the runway",
                               "Compare wheel position, side force and slip speed just before leaving the runway.",
                               {"inside_runway": True}, {"wheel_north_m": p[0], "wheel_east_m": p[1]})
            self.ground_run += 1
            self.ground_total += 1
            if self.roll_start_east is None:
                self.roll_start_east = row["position"][1]
            self.roll_end_east = row["position"][1]
            self.ground_peak = max(self.ground_peak, self.ground_run)
            self.ground_ready = self.ground_ready or self.ground_run >= self.course["min_ground_ticks"]
        else:
            self.ground_run = 0
            if self.clear_run == 0:
                self.clear_start_tick = row["tick"]
                self.clear_peak_agl = None
            self.clear_run += 1
            self.clear_peak = max(self.clear_peak, self.clear_run)
            agl = row.get("agl_m")
            _need(_number(agl), "runway climb height unavailable")
            self.clear_peak_agl = agl if self.clear_peak_agl is None else max(self.clear_peak_agl, agl)
            if self.clear_run >= self.course["liftoff_clear_ticks"]:
                if not self.ground_ready:
                    self._miss(row["tick"], "course.runway.short_roll",
                               "confirmed liftoff occurred before the required supported roll",
                               "Check the spawn and wheel support through the initial ground roll.",
                               {"min_ground_ticks": self.course["min_ground_ticks"]},
                               {"max_ground_ticks": self.ground_peak})
                self.liftoff = True
            if self.liftoff and agl >= self.course["min_climb_agl_m"] and row["velocity_ned"][2] < 0:
                self.climb = True

    def _car_sample(self, row, wheels, hulls, speed):
        position = row["position"]
        track = self.identity["track"]
        if wheels == 0 and hulls == 0:
            if not self.airborne_run:
                self.airborne_start_tick = row["tick"]
                self.airborne_peak_agl = None
            self.airborne_run += 1
            self.airborne_peak = max(self.airborne_peak, self.airborne_run)
            agl = row.get("agl_m")
            if _number(agl):
                self.airborne_peak_agl = agl if self.airborne_peak_agl is None else max(self.airborne_peak_agl, agl)
        elif self.airborne_run:
            self._end_car_airborne_episode(row["tick"] - 1)
        progress, circumference, lateral = _stadium(track, position)
        limit = track["lane_width_m"] / 2 + 1e-6
        _need(math.isfinite(lateral), "invalid lateral position on the prepared track")
        if lateral > limit:
            self._miss(row["tick"], "course.car.boundary", "car left the prepared track lane",
                       "Check steering and approach speed before the first lane departure.",
                       {"max_offset_m": limit}, {"offset_m": lateral})
        if self.last_progress is not None:
            delta = progress - self.last_progress
            if delta > circumference / 2:
                delta -= circumference
            elif delta < -circumference / 2:
                delta += circumference
            self.route_progress += delta
        self.last_progress = progress
        if self.previous_sample_position is not None and self.car_next_gate < len(self.car_gates):
            self._car_gate_crossings(self.previous_sample_position, position, row["tick"])
        horizontal = math.hypot(row["velocity_ned"][0], row["velocity_ned"][1])
        if (self.course["pace_min_ratio"] * self.course["target_speed_mps"] <= horizontal
                <= self.course["pace_max_ratio"] * self.course["target_speed_mps"]):
            self.speed_hold += 1
            self.speed_hold_distance += self.horizontal_step_m
        else:
            self.speed_hold = 0
            self.speed_hold_distance = 0.0
        self.max_speed_hold = max(self.max_speed_hold, self.speed_hold)
        if (self.speed_hold >= self.course["pace_hold_ticks"] and self.speed_hold_distance >=
                0.8 * self.course["target_speed_mps"] * (self.speed_hold - 1) / HZ
                and self.speed_hold_distance <=
                1.4 * self.course["target_speed_mps"] * (self.speed_hold + 1) / HZ):
            self.pace_verified = True
        if self.course["mode"] != "circuit":
            ramp = next(r for r in track["ramps"] if r["id"] == self.course["mode"])
            start = ramp["east_m"] - ramp["deck_m"] / 2 - ramp["approach_m"]
            end = ramp["east_m"] + ramp["deck_m"] / 2 + ramp["descent_m"]
            within = abs(position[0] - ramp["north_m"]) <= ramp["width_m"] / 2
            if within and position[1] <= start and wheels > 0 and hulls == 0:
                self.approach_seen = True
            on_obstacle = self.approach_seen and within and start <= position[1] <= end
            surface = row.get("center_surface")
            if (on_obstacle and isinstance(surface, dict) and surface.get("feature_id") == self.course["mode"]):
                self.visited = True
            if (self.visited and within and start <= position[1] <= end + 1.5
                    and wheels == 0 and hulls == 0 and self.previous_wheel_supported):
                self.takeoff_in_obstacle = True
                self.jump_active = True
            if self.visited and within and position[1] >= end:
                self.exited = True
            if self.jump_active and wheels == 0 and hulls == 0:
                self.jump_run += 1
                self.jump_peak = max(self.jump_peak, self.jump_run)
            elif self.jump_run:
                if (wheels > 0 and position[1] >= ramp["east_m"]
                        and self.jump_run >= self.course["min_airborne_ticks"]):
                    self.jump_landed = True
                self.jump_run = 0
                self.jump_active = False
        all_gates = self.car_next_gate == len(self.car_gates)
        route_done = (all_gates and self.route_progress >= circumference - 0.25 if self.course["mode"] == "circuit"
                      else all_gates and self.exited and (not self.course["min_airborne_ticks"] or self.jump_landed))
        upright = 1 - 2 * (row["attitude"][1] ** 2 + row["attitude"][2] ** 2)
        if route_done and wheels > 0 and hulls == 0 and speed <= self.course["stop_speed_mps"] and upright > 0.90:
            self.settle_run += 1
            self.settle_peak = max(self.settle_peak, self.settle_run)
        else:
            self.settle_run = 0
        self.previous_wheel_supported = wheels > 0 and hulls == 0

    def _end_car_airborne_episode(self, last_unsupported_tick):
        self.airborne_episode_count += 1
        if len(self.airborne_episodes) < MAX_AIRBORNE_EPISODES:
            self.airborne_episodes.append({"start_tick": self.airborne_start_tick,
                                           "end_tick": last_unsupported_tick,
                                           "ticks": self.airborne_run,
                                           "peak_body_agl_m": self.airborne_peak_agl})
        self.airborne_run = 0
        self.airborne_start_tick = None
        self.airborne_peak_agl = None

    def _car_gate_crossings(self, previous, position, tick):
        for index, gate in enumerate(self.car_gates):
            if self.course["mode"] == "circuit" and ((index == len(self.car_gates) - 1 and self.car_next_gate == 0)
                    or (index == 0 and self.car_next_gate > 0)):
                continue
            nn, ne = gate["nn"], gate["ne"]
            d0 = (previous[0] - gate["north"]) * nn + (previous[1] - gate["east"]) * ne
            d1 = (position[0] - gate["north"]) * nn + (position[1] - gate["east"]) * ne
            forward, backward = d0 < 0 <= d1, d0 > 0 >= d1
            if not forward and not backward:
                continue
            fraction = -d0 / (d1 - d0)
            north = previous[0] + fraction * (position[0] - previous[0])
            east = previous[1] + fraction * (position[1] - previous[1])
            lateral = -(north - gate["north"]) * ne + (east - gate["east"]) * nn
            if abs(lateral) >= gate["width"]:
                continue
            _need(forward and index == self.car_next_gate, "car gate crossed backward or out of order",
                  "course.car.gate_order")
            self.car_gate_ticks.append(tick)
            self.car_next_gate += 1
            break

    def finish(self, row):
        _need(row.get("status") == "complete" and self.phase.get("status") == "complete",
              "course phase did not complete", "course.phase_incomplete")
        _need(self.samples > 0 and self.pending_tick is None and not self.pending_crossings and _int(row.get("tick"))
              and row.get("tick") == self.last_tick
              and row.get("tick") == self.phase.get("end_tick"), "course sample stream does not reach phase end")
        result = {"phase_id": self.phase_id, "phase_index": self.index, "cycle": self.cycle,
                  "kind": self.kind, "samples": self.samples, "events": self.events,
                  "max_speed_mps": self.max_speed, "max_agl_m": self.max_agl,
                  "scope": "accepted simulation observations; not physical or hardware qualification"}
        if self.kind == "runway_takeoff":
            roll = self.roll_end_east - self.roll_start_east if self.roll_start_east is not None else 0
            if (self.ground_peak < self.course["min_ground_ticks"] or self.clear_peak < self.course["liftoff_clear_ticks"]
                    or not self.climb or roll < self.course["min_ground_displacement_m"]):
                self._miss(self.last_tick, "course.runway.departure", "runway roll, sustained liftoff or climb is incomplete",
                           "Check ground support, continuous wheel clearance and upward velocity at the climb threshold.",
                           {key: self.course[key] for key in ("min_ground_ticks", "liftoff_clear_ticks",
                                                             "min_ground_displacement_m", "min_climb_agl_m")},
                           {"ground_ticks": self.ground_peak, "clear_ticks": self.clear_peak, "ground_roll_m": roll,
                            "max_agl_m": self.max_agl, "climb": self.climb})
            result.update(ground_ticks=self.ground_peak, ground_supported_peak_ticks=self.ground_peak,
                          ground_supported_total_ticks=self.ground_total, liftoff_clear_ticks=self.clear_peak,
                          roll_rebounds=self.roll_rebounds,
                          ground_roll_m=roll,
                          climb_agl_m=self.max_agl, supported_wheel_friction_rows=self.friction_rows,
                          modeled_contact_mu_min=self.mu_min, modeled_contact_mu_max=self.mu_max)
        elif self.kind == "drone_race":
            if not self.race_go or self.race_laps < self.course["laps"] or (self.course["mode"] == "race" and not self.race_finished):
                self._miss(self.last_tick, "course.drone.laps", "requested race lap or finish is incomplete",
                           "Compare the countdown, GO, last gate, lap and finish events in sequence.",
                           {"laps": self.course["laps"], "require_finish": self.course["mode"] == "race"},
                           {"go": self.race_go, "laps": self.race_laps, "next_gate_index": self.next_gate,
                            "finished": self.race_finished})
            result.update(valid_laps=self.race_laps, gate_count=len(self.identity["gate_ids"]),
                          race_finished=self.race_finished, attempt=self.race_attempt,
                          subphases=[{"name": "countdown", "start_tick": self.race_countdown_tick,
                                      "end_tick": self.race_go_tick}]
                              + [{"name": f"lap_{i + 1}",
                                  "start_tick": self.race_go_tick if i == 0 else self.race_lap_ticks[i - 1],
                                  "end_tick": tick, "duration_s": self.race_lap_durations[i]}
                                 for i, tick in enumerate(self.race_lap_ticks)])
        else:
            track = self.identity["track"]
            circumference = 4 * track["half_straight_m"] + math.tau * track["radius_m"]
            # Route and jump are prerequisites for settling. Report the first
            # unmet prerequisite instead of masking every miss as a failed stop.
            if not self.pace_verified:
                self._miss(self.last_tick, "course.car.pace", "requested car pace was not sustained and corroborated by position",
                           "Check continuous in-band speed against actual horizontal travel.",
                           {key: self.course[key] for key in ("target_speed_mps", "pace_hold_ticks")},
                           {"max_in_band_ticks": self.max_speed_hold, "travel_verified": False})
            elif self.car_next_gate != len(self.car_gates):
                self._miss(self.last_tick, "course.car.gates", "car did not cross all prepared gates in order",
                           "Inspect the approach to the next expected gate.",
                           {"gate_count": len(self.car_gates)}, {"passed": self.car_next_gate,
                            "next_gate": self.car_gates[self.car_next_gate]["id"]})
            elif self.course["mode"] == "circuit" and self.route_progress < circumference - 0.25:
                self._miss(self.last_tick, "course.car.lap", "car did not complete the prepared track lap",
                           "Check progress through the final turn and finish line.",
                           {"min_progress_m": circumference - 0.25}, {"progress_m": self.route_progress})
            elif self.course["mode"] != "circuit" and not (self.visited and self.exited):
                self._miss(self.last_tick, "course.car.obstacle", "car did not traverse the requested obstacle",
                           "Inspect the center surface at the requested approach and exit.",
                           {"obstacle": self.course["mode"]}, {"visited": self.visited, "exited": self.exited})
            elif self.course["min_airborne_ticks"] and not (self.takeoff_in_obstacle
                    and self.jump_peak >= self.course["min_airborne_ticks"] and self.jump_landed):
                self._miss(self.last_tick, "course.car.jump", "jump takeoff, continuous airborne interval or landing is incomplete",
                           "Check wheel and hull support through the target ramp and landing.",
                           {"min_airborne_ticks": self.course["min_airborne_ticks"], "landed": True},
                           {"takeoff": self.takeoff_in_obstacle, "max_airborne_ticks": self.jump_peak,
                            "landed": self.jump_landed})
            elif self.settle_peak < self.course["settle_ticks"]:
                self._miss(self.last_tick, "course.car.settle", "car did not stop and settle on wheels",
                           "Check stop speed, upright attitude and wheel support after the route.",
                           {key: self.course[key] for key in ("settle_ticks", "stop_speed_mps")},
                           {"max_settle_ticks": self.settle_peak})
            if self.airborne_run:
                self._end_car_airborne_episode(self.last_tick)
            result.update(pace_target_mps=self.course["target_speed_mps"], pace_hold_ticks=self.max_speed_hold,
                          pace_window_scope="consecutive in-band accepted ticks; not a full-course speed ceiling",
                          route_progress_m=self.route_progress, settle_ticks=self.settle_peak,
                          gates=[{"id": gate["id"], "tick": tick}
                                 for gate, tick in zip(self.car_gates, self.car_gate_ticks)],
                          obstacle=self.course["mode"], obstacle_traversed=self.visited and self.exited,
                          max_contiguous_airborne_ticks=self.airborne_peak,
                          airborne_episodes=self.airborne_episodes,
                          airborne_episode_count=self.airborne_episode_count,
                          airborne_episodes_truncated=self.airborne_episode_count > len(self.airborne_episodes),
                          target_max_contiguous_airborne_ticks=self.jump_peak, target_jump_landed=self.jump_landed)
        return result


def evaluate(directory: Path, manifest: dict, runtime: dict, phases: list) -> dict:
    """A failed course has no summaries. Only a fully checked stream can establish an observed miss."""
    if "course" not in manifest:
        return {"issues": [], "summaries": []}
    current = item = line = first_failure = None
    code = "course.manifest"
    try:
        catalog.validate(manifest)
        course = manifest["course"]
        expected_name = catalog.COURSE_PHASES[course["kind"]]
        code = "course.phases"
        _need(isinstance(runtime, dict) and isinstance(phases, list), "missing runtime phase evidence")
        matching = [p for p in phases if isinstance(p, dict) and p.get("name") == expected_name]
        cycles = manifest.get("cycles")
        _need(_int(cycles, 1) and len(matching) == cycles
              and [p.get("cycle") for p in matching] == list(range(cycles)),
              "course phase count or order differs from requested cycles")
        expected = {}
        seen_indices = set()
        for p in matching:
            cycle, index = p.get("cycle"), p.get("index")
            _need(_int(cycle) and cycle < cycles and cycle not in expected and _int(index) and index not in seen_indices
                  and p.get("requested") is True and p.get("id") == f"{cycle}-{index}-{expected_name}"
                  and _int(p.get("start_tick")) and _int(p.get("end_tick"))
                  and p["end_tick"] >= p["start_tick"], "invalid course phase or cycle identity")
            expected[cycle] = p
            seen_indices.add(index)
        code = "course.file"
        path = Path(directory) / FILENAME
        _need(not path.is_symlink() and path.is_file() and path.stat().st_size <= MAX_BYTES,
              "course evidence is missing, linked or oversized")
        code = "course.receipt"
        identity = runtime.get("identity", {})
        receipt = identity.get("course_evidence") if isinstance(identity, dict) else None
        _need(isinstance(receipt, dict) and receipt.get("format") == FORMAT
              and receipt.get("file") == path.name and receipt.get("complete") is True
              and isinstance(receipt.get("sha256"), str) and re.fullmatch(r"[0-9a-f]{64}", receipt["sha256"]),
              "course evidence receipt is missing or incomplete")
        count = events = phase_count = 0
        next_cycle = 0
        summaries = []
        seen_header = seen_trailer = False
        digest = hashlib.sha256()
        code = "course.file"
        with path.open("rb") as source:
            # Iterating a file by line can allocate the entire 512 MiB stream
            # before enforcing the record limit if the first newline is lost.
            total_bytes = 0
            for line, raw in enumerate(iter(lambda: source.readline(MAX_LINE_BYTES + 1), b""), 1):
                item = None
                total_bytes += len(raw)
                _need(total_bytes <= MAX_BYTES, "course evidence is oversized", "course.file")
                _need(len(raw) <= MAX_LINE_BYTES, "course evidence record exceeds the line bound", "course.line_limit")
                digest.update(raw)
                code = "course.invalid_json"
                item = json.loads(raw, parse_constant=lambda value: (_ for _ in ()).throw(ValueError("nonfinite course number: " + value)))
                code = "course.record"
                _need(isinstance(item, dict) and not seen_trailer, "invalid record after course trailer")
                kind = item.get("type")
                if current is not None:
                    current.line = line
                if not seen_header:
                    code = "course.header"
                    _need(kind == "header" and item.get("format") == FORMAT and item.get("course") == course
                          and item.get("aircraft") == manifest["aircraft"]
                          and type(item.get("tick_hz")) is int and item.get("tick_hz") == HZ,
                          "course evidence header does not match request")
                    seen_header = True
                elif kind == "begin":
                    code = "course.begin"
                    _need(current is None and next_cycle < cycles and _int(item.get("cycle"))
                          and item.get("cycle") == next_cycle,
                          "course phase began out of cycle order")
                    p = expected[next_cycle]
                    _need(_int(item.get("phase_index")) and item.get("phase_index") == p["index"]
                          and item.get("phase_id") == p["id"] and item.get("name") == expected_name
                          and _int(item.get("tick")) and item.get("tick") == p["start_tick"],
                          "course begin differs from runtime phase")
                    current = _Phase(item, manifest, runtime, p)
                elif kind in ("sample", "event"):
                    code = "course." + kind
                    _need(current is not None and _int(item.get("cycle")) and item.get("cycle") == current.cycle
                          and _int(item.get("phase_index")) and item.get("phase_index") == current.index,
                          "course sample or event belongs to another phase")
                    if kind == "sample":
                        count += 1
                        _need(count <= MAX_SAMPLES, "course sample cap reached")
                        current.sample(item)
                    else:
                        events += 1
                        _need(events <= MAX_EVENTS, "course event cap reached")
                        current.event(item)
                elif kind == "end":
                    code = "course.end"
                    _need(current is not None and _int(item.get("cycle")) and item.get("cycle") == current.cycle
                          and _int(item.get("phase_index")) and item.get("phase_index") == current.index,
                          "course end belongs to another phase")
                    summaries.append(current.finish(item))
                    first_failure = first_failure or current.failure
                    current = None
                    phase_count += 1
                    _need(phase_count <= MAX_PHASES, "course phase cap reached")
                    next_cycle += 1
                elif kind == "trailer":
                    code = "course.trailer"
                    _need(current is None and next_cycle == cycles and item.get("complete") is True
                          and _int(item.get("sample_count")) and item.get("sample_count") == count
                          and _int(item.get("event_count")) and item.get("event_count") == events
                          and _int(item.get("phase_count")) and item.get("phase_count") == phase_count,
                          "course evidence trailer or counts differ")
                    seen_trailer = True
                else:
                    raise ValueError("unknown course evidence record")
                code = "course.file"
        line = item = None
        code = "course.truncated"
        _need(seen_header and seen_trailer, "course evidence is an interrupted prefix")
        code = "course.digest"
        _need(digest.hexdigest() == receipt["sha256"]
              and _int(receipt.get("sample_count")) and receipt.get("sample_count") == count
              and _int(receipt.get("event_count")) and receipt.get("event_count") == events
              and _int(receipt.get("phase_count")) and receipt.get("phase_count") == phase_count,
              "course evidence hash or retained receipt counts differ")
        if first_failure:
            return _rejected({**first_failure, "verified": True})
        return {"issues": [], "summaries": summaries}
    except (OSError, ValueError, TypeError, KeyError, IndexError, OverflowError, RecursionError, AttributeError) as error:
        if isinstance(error, _EvidenceError) and error.code:
            code = error.code
        if isinstance(error, OSError):
            code, line, item = "course.file", None, None
        tick = item.get("tick") if isinstance(item, dict) else None
        last_tick = current.last_tick if current and current.samples and current.last_tick < 2**63 else None
        return _rejected({**_location(current, line, tick), "last_sample_tick": last_tick,
                          "category": "evidence", "verified": False, "code": code,
                          "message": str(error)[:240], "next_step": _evidence_step(code)})


def evidence_problems(directory: Path, manifest: dict, runtime: dict, phases: list) -> list[str]:
    return evaluate(directory, manifest, runtime, phases)["issues"]
