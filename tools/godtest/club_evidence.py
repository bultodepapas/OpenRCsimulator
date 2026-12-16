"""Reduce the stock Stik pass independently of the pilot's completion flag."""
import bisect
import csv
import hashlib
import struct
import math

CUTS = ["departure", "bank", "fpv", "club", "crossing", "detail", "recovery"]
LEGS = ("outbound", "turn", "return", "entry", "overhead", "exit", "complete")
SHOTS = {"departure": "pilot", "bank": "chase", "fpv": "fpv", "club": "pilot", "left": "pilot",
         "center": "pilot", "right": "pilot", "detail": "flyby", "profile": "flyby", "recovery": "pilot"}


def number(record, key):
    value = record[key]
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError(key)
    return value


def read_track(directory, start, end, club):
    """Sampled NED at the stock flat field. The pilot is at (0, 0), pavilion at (-22, 0)."""
    path = directory / "trajectory.csv"
    if path.is_symlink() or path.stat().st_size > 32 * 1024**2:
        raise ValueError("invalid trajectory file")
    track = []
    course = math.pi / 2
    sweep = 0
    with path.open(encoding="utf-8", newline="") as stream:
        for row in csv.DictReader(stream, strict=True):
            if row["phase"] != "club_pass":
                continue
            t = int(row["tick"]) - start
            point = tuple(float(row[k]) for k in ("north_m", "east_m", "down_m"))
            if (row["cycle"] != "0" or row["paused"] != "0" or row["crashed"] != "0"
                    or not 0 <= t <= end - start or not all(map(math.isfinite, point))):
                raise ValueError("invalid club trajectory sample")
            if track:
                last, prev = track[-1]
                if not 0 < t - last <= 120 or math.dist(point, prev) > (t - last) * 60 / 240:
                    raise ValueError("club trajectory gap or jump")
                if last >= club["gates"][0]["tick"]:
                    heading = math.atan2(point[1] - prev[1], point[0] - prev[0])
                    sweep += math.remainder(heading - course, math.tau)
                    course = heading
                    if -point[2] < 10:
                        raise ValueError("club trajectory lost clearance")
            track.append((t, point))
    if not track or track[0][0] > 120 or end - start - track[-1][0] > 120:
        raise ValueError("incomplete club trajectory")
    peak = max(math.hypot(n, e) for _, (n, e, _) in track)
    if peak > 220 or abs(peak - club["max_range_m"]) > 1 or abs(sweep - club["turn_rad"]) > .2:
        raise ValueError("club trajectory contradicts range or right turn")
    for gate in club["gates"]:
        t = gate["tick"]
        # Interpolate each crossing, extrapolating at most one sampling interval at the exit.
        if t > track[-1][0] + 120:
            raise ValueError("missing club recovery")
        i = min(bisect.bisect_left(track, (t,)), len(track) - 1)
        if i == 0:
            raise ValueError("missing club departure")
        (a, p), (b, q) = track[i-1:i+1]
        estimated = tuple(x + (y - x) * (t - a) / (b - a) for x, y in zip(p, q))
        claimed = (number(gate, "north_m") - 22, number(gate, "east_m"), -number(gate, "agl_m"))
        if math.dist(estimated, claimed) > .5:
            raise ValueError("trajectory disagrees at " + gate["leg"])
    return track


def image_matches(path, sample, resolution):
    if path.is_symlink() or not path.is_file() or not 0 < path.stat().st_size <= 32 * 1024**2:
        return False
    data = path.read_bytes()
    if (not data.startswith(b"\xff\xd8") or not data.endswith(b"\xff\xd9")
            or hashlib.sha256(data).hexdigest() != sample["sha256"]):
        return False
    # Godot writes baseline JPEG. Inspect the frame header, leaving pixel review to the viewer.
    offset = 2
    while offset + 10 <= len(data) and data[offset] == 255:
        length = int.from_bytes(data[offset+2:offset+4], "big")
        if length < 2 or offset + length + 2 > len(data):
            return False
        if data[offset+1] == 192:
            height, width = struct.unpack_from(">HH", data, offset+5)
            return length >= 8 and [width, height] == [sample["width"], sample["height"]] == resolution
        offset += 2 + length
    return False


def capture_matches(timing, size, phase):
    """Bind the optional worker receipt to this image and the phase clock."""
    if not isinstance(timing, dict) or timing.get("method") not in ("image_worker", "rd_worker"):
        return False
    keys = ("start_usec", "submit_usec", "ready_usec", "worker_start_usec", "encode_usec", "store_usec", "bytes")
    if any(type(timing.get(key)) is not int or timing[key] < 0 for key in keys):
        return False
    begin, submit, ready, worker, encode, store, length = (timing[key] for key in keys)
    if timing["method"] == "image_worker":
        if not isinstance(timing.get("fallback"), str) or not timing["fallback"] or ready > begin + submit:
            return False
    elif "fallback" in timing or ready < begin + submit:
        return False
    return (length == size and phase["start_usec"] <= begin <= ready <= worker
            and max(begin + submit, worker + encode + store) <= phase["end_usec"])


def club_problem(directory, manifest, phases, track):
    """Return the first unsupported claim. Headless and fixed views have no shot requirement."""
    try:
        phase, = [p for p in phases if p["name"] == "club_pass"]
        if phase["status"] != "complete":
            return None  # A failed maneuver already loses coverage. Preserve valid partial data.
        pilot = phase["pilot"]
        club = pilot["club"]
        gates = club["gates"]
        if (pilot["done"] is not True or pilot["failed"] is not False or club["profile"] != "experimental-god-stik-club-v1"
                or club["leg"] != "complete" or tuple(g["leg"] for g in gates) != LEGS):
            return "club pass lacks ordered departure, turn, crossing and recovery"
        start, end = number(phase, "start_tick"), number(phase, "end_tick")
        previous = 0
        for gate in gates:
            tick = number(gate, "tick")
            if not previous < tick <= min(14400, end - start) or tick % 4 or number(gate, "agl_m") < 10:
                return "club gate outside flight interval or below clearance"
            previous = tick
        outbound, turn, returning, entry, overhead, exit_gate, final = gates
        if not (0 <= number(club, "support_tick") < number(club, "separation_tick") <= outbound["tick"] - 120
                and number(outbound, "agl_m") >= 15 and number(turn, "east_m") >= 110
                and number(returning, "north_m") < 0 and number(returning, "east_m") > 32
                and 2.9 <= number(club, "turn_rad") <= 3.5 and 110 <= number(club, "max_range_m") <= 220):
            return "club pass lacks a bounded right turn"
        if not (31 <= number(entry, "east_m") <= 32 and -1 <= number(overhead, "east_m") <= 0
                and abs(number(overhead, "north_m")) <= 3.5 and 30 <= number(overhead, "agl_m") <= 60
                and -25 <= number(exit_gate, "east_m") <= -24 and number(final, "east_m") < -24
                and number(club, "stable_ticks") >= 1440 and final["tick"] - exit_gate["tick"] >= 1436):
            return "club pass lacks a westbound pavilion crossing and stable exit"
        try:
            track.extend(read_track(directory, start, end, club))
        except (ValueError, csv.Error) as exc:
            return f"invalid club trajectory: {exc}"
        if manifest["headless"] or "views" not in manifest:
            if "club_views" in phase or any(directory.glob("club-*.jpg")):
                return "unexpected club views or captures"
            return None
        views = phase["club_views"]
        samples = views["samples"]
        if "captures" in manifest or "captures" in views:
            if views["captures"] is not manifest.get("captures", True) or views["cuts"] != CUTS:
                return "club capture setting or camera sequence differs from request"
        if manifest.get("captures") is False:
            if samples != [] or views["visual"] != "not_collected" or any(directory.glob("club-*.jpg")):
                return "unexpected images with club captures disabled"
            return None
        if tuple(s["shot"] for s in samples) != tuple(SHOTS) or number(views, "detail_ticks") < 480:
            return "club shot sequence or flyby dwell incomplete"
        timed = any("capture" in s for s in samples)
        previous, frame = start, -1
        windows = [(0, turn), (turn, returning), (returning, entry), (returning, entry)] + [(entry, exit_gate)] * 3 + [(exit_gate, final)] * 3
        for sample, (lower, upper) in zip(samples, windows):
            shot = sample["shot"]
            tick = number(sample, "tick")
            if not previous < tick <= end or sample["view"] != SHOTS[shot] or not 0 < number(sample, "fov_deg") < 180:
                return f"wrong camera or tick for club shot {shot}"
            if not (lower["tick"] if lower else 0) <= tick - start <= upper["tick"] or number(sample, "frame") <= frame:
                return f"club shot outside its leg or stale draw: {shot}"
            previous, frame = tick, sample["frame"]
            if sample["fixed_look"] is not (shot in ("club", "left", "center", "right")):
                return f"wrong look override for {shot}"
            if shot not in ("club", "fpv") and (sample["in_frame"] is not True or not 0 <= number(sample, "x") <= 1
                                   or not 0 <= number(sample, "y") <= 1):
                return f"aircraft center outside club shot {shot}"
            path = directory / f"club-{shot}.jpg"
            if (sample["file"] != path.name or not image_matches(path, sample, manifest["resolution"])):
                return f"club image mismatch for {shot}"
            if timed and not capture_matches(sample.get("capture"), path.stat().st_size, phase):
                return f"invalid capture timing for {shot}"
        reference = samples[3]
        pose = reference["camera_pose"]
        if (len(pose) != 9 or not all(type(x) in (float, int) and math.isfinite(x) for x in pose)
                or any(s["camera_pose"] != pose or s["fov_deg"] != reference["fov_deg"] for s in samples[4:7])):
            return "club crossing camera moved"
        left, center, right = samples[4:7]
        if not (left["x"] < .33 and abs(center["x"] - .5) < .05 and right["x"] > .67):
            return "club crossing did not move from left to right"
    except (KeyError, ValueError, TypeError, OSError, OverflowError):
        return "missing or malformed club pass evidence"
    return None
