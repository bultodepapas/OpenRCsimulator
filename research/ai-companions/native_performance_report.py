"""Reject inactive/slow-clock native captures before evaluating frame budgets."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
from pathlib import Path


BACKENDS = ("gdscript_reference", "native")


def assess(frames: dict, fixture: dict, count: int, minimum_seconds: float = 60.0, *,
           platform: str = "Windows", renderer: str = "gl_compatibility", window: str = "1280x720",
           player_backend: str | None = None, companion_backend: str | None = None,
           checked: dict | None = None) -> dict:
    errors: list[str] = []

    def invalid(reason: str) -> dict:
        return {"valid_active_workload": False, "invalid_reasons": [reason],
                "count": count, "simulation_wall_ratio": 0.0, "frame_ms": {},
                "clock_budget_pass": False, "render_budget_pass": False}

    def finite_number(value: object) -> bool:
        return type(value) in (int, float) and math.isfinite(value)

    # A malformed capture must fail as evidence, including NaN/Infinity and
    # booleans masquerading as numbers. Never trust only its summary percentiles.
    if not isinstance(frames, dict) or not isinstance(fixture, dict):
        return invalid("capture and fixture must be objects")
    if type(count) is not int or not 0 <= count <= 3:
        return invalid("invalid requested count")
    for obj, names in [(frames, ["simulation", "raw_metrics", "frame_ms", "flight_companions"]),
                       (fixture, ["initial", "final"])]:
        if any(not isinstance(obj.get(name), dict) for name in names):
            return invalid("missing or malformed capture objects")
    for name in ["actual_sample_s", "actual_warmup_s", "actual_sample_start_monotonic_usec",
                 "actual_sample_end_monotonic_usec"]:
        if not finite_number(frames.get(name)):
            return invalid("missing or nonfinite " + name)
    sample_count = frames.get("frames")
    ticks = frames["raw_metrics"].get("sim_tick")
    wall = frames.get("frame_end_monotonic_usec")
    durations = frames.get("frame_wall_usec")
    if (type(sample_count) is not int or sample_count < 2
            or any(not isinstance(a, list) or len(a) != sample_count for a in [ticks, wall, durations])):
        return invalid("missing common frame/tick/duration samples")
    if (any(not finite_number(t) or t != int(t) or t < 0 for t in ticks)
            or any(not finite_number(t) or t != int(t) or t <= 0 for t in wall + durations)):
        return invalid("invalid tick, wall or frame-duration sample")
    roster = frames["flight_companions"].get("roster")
    if not isinstance(roster, list) or any(not isinstance(a, dict) for a in roster):
        return invalid("malformed companion roster")
    if count and not isinstance(frames["flight_companions"].get("status"), dict):
        return invalid("malformed companion status")
    if not all(finite_number(fixture[key].get("tick")) for key in ["initial", "final"]):
        return invalid("missing or invalid endpoint tick")
    timing = frames["frame_ms"]
    if any(not finite_number(timing.get(key)) or timing[key] <= 0 for key in ["p50", "p95", "p99", "max"]):
        return invalid("missing or invalid frame percentiles")

    def require(value: bool, reason: str) -> None:
        if not value:
            errors.append(reason)

    require(frames.get("complete") is True and not frames.get("failure"), "incomplete frame capture")
    require(frames.get("os") == platform and frames.get("backend") == renderer, "wrong graphics renderer or OS")
    actor_capture = fixture.get("format") == "openrc-afc-native-input-fixture v2"
    target_changed = (platform, renderer, window) != ("Windows", "gl_compatibility", "1280x720")
    if actor_capture or target_changed or player_backend is not None or companion_backend is not None:
        require(actor_capture, "missing per-aircraft fixture")
        if not isinstance(checked, dict):
            errors.append("missing checked engine report")
        else:
            counts = checked.get("counts")
            require(checked.get("complete") is True and checked.get("ok") is True
                    and checked.get("process_exit") == 0 and isinstance(counts, dict)
                    and counts.get("error") == 0, "checked engine run failed")
            cmd = checked.get("command")
            require(isinstance(cmd, list) and "--" in cmd and cmd[cmd.index("--") + 1:] == fixture.get("arguments"),
                    "checked command differs from fixture")
        require(player_backend in BACKENDS and companion_backend in BACKENDS, "declare both expected physics backends")
        pixels = frames.get("window_size_at_report")
        require(isinstance(pixels, list) and len(pixels) == 2 and all(type(x) is int and x > 0 for x in pixels)
                and f"{pixels[0]}x{pixels[1]}" == window, "wrong output window size")
        progress = frames.get("render_progress")
        require(isinstance(progress, dict) and progress.get("status") == "observed", "render progress unconfirmed")
        adapter = frames.get("adapter")
        require(isinstance(adapter, str) and bool(adapter.strip()) and not any(
            s in adapter.lower() for s in ["llvmpipe", "lavapipe", "softpipe", "swiftshader", "basic render"]),
            "hardware adapter unconfirmed")
        ids = {f"companion-{n}" for n in range(count)}
        require(all(isinstance(a.get("id"), str) for a in roster)
                and {a["id"] for a in roster} == ids, "frame roster identities differ")
        world = fixture["initial"].get("world_identity")
        scene = frames.get("scene_at_report")
        require(isinstance(world, str) and bool(re.fullmatch("[0-9a-f]{64}", world))
                and isinstance(scene, dict) and scene.get("collision_world_identity") == world
                and fixture["final"].get("world_identity") == world
                and all(a.get("world_identity") == world for a in roster), "collision worlds differ")
        native_identities = []
        for endpoint in ("initial", "final"):
            capture = fixture[endpoint]
            require(capture.get("window_focused") is True and capture.get("holds") == {},
                    f"{endpoint} flight lost focus or was held")
            agents = capture.get("companion_stages")
            if not isinstance(agents, dict) or set(agents) != ids:
                errors.append(f"{endpoint} companion slots differ")
                continue
            actors = [("player", capture.get("player_stage"), player_backend)]
            actors.extend((k, agents[k], companion_backend) for k in sorted(ids))
            for name, status, expected in actors:
                identity = status.get("identity") if isinstance(status, dict) else None
                if not isinstance(identity, dict) or identity.get("backend") != expected or expected not in BACKENDS:
                    errors.append(f"{endpoint} {name} physics backend mismatch")
                    continue
                if expected == "native":
                    require(all(isinstance(identity.get(k), str) and re.fullmatch("[0-9a-f]{64}", identity[k])
                                for k in ["source_sha256", "binary_sha256", "lock_sha256"]),
                            f"{endpoint} {name} native receipt incomplete")
                    native_identities.append(identity)
        require(all(i == native_identities[0] for i in native_identities), "native identities differ")
    else:
        require(frames.get("window") == window, "wrong window size")
    require(float(frames.get("actual_sample_s", 0)) >= minimum_seconds, "sample duration too short")
    require(frames["actual_warmup_s"] >= 10.0, "warmup duration too short")
    start, end = frames["actual_sample_start_monotonic_usec"], frames["actual_sample_end_monotonic_usec"]
    require(start >= 0 and end > start and wall[-1] == end
            and wall[0] - durations[0] == start, "sample endpoints do not match frame durations")
    require(abs(sum(durations) / 1e6 - frames["actual_sample_s"]) <= 1e-6
            and abs((end - start) / 1e6 - frames["actual_sample_s"]) <= 1e-6,
            "reported sample duration disagrees with raw frames")
    require(all(b - a == d for a, b, d in zip(wall, wall[1:], durations[1:])),
            "frame durations disagree with monotonic timestamps")
    ordered = sorted(durations)
    measured = {name: ordered[max(0, math.ceil(q * sample_count) - 1)] / 1000.0
                for name, q in [("p50", .5), ("p95", .95), ("p99", .99), ("max", 1.0)]}
    require(all(abs(timing[k] - measured[k]) <= 1e-9 for k in measured),
            "reported frame percentiles disagree with raw frames")
    require(fixture.get("active_flight_endpoint") is True, "inactive fixture endpoint")
    first, final = fixture.get("initial", {}), fixture.get("final", {})
    require(first.get("tick") == 0 and final.get("tick", 0) > 0, "fixture launch/tick mismatch")
    require(not final.get("paused", True) and not final.get("crashed", True)
            and not final.get("prop_strike", True) and final.get("fault") == "", "stopped or damaged player")
    sim = frames.get("simulation", {})
    require(sim.get("end_tick") == final.get("tick") and sim.get("physics_enabled") is True
            and not sim.get("paused", True) and sim.get("fault") == "", "frame/fixture player mismatch")
    require(frames.get("input_enabled") is True and sim.get("physics_ticks_per_second") == 240, "wrong input/physics policy")
    ticks = frames.get("raw_metrics", {}).get("sim_tick", [])
    wall = frames.get("frame_end_monotonic_usec", [])
    require(len(ticks) > 1 and len(ticks) == len(wall) == frames.get("frames"), "missing common frame/tick samples")
    ratio = 0.0
    pace_range = None
    if len(ticks) > 1 and len(ticks) == len(wall):
        require(all(math.isfinite(t) and t == int(t) and t >= 0 for t in ticks), "invalid tick sample")
        require(all(b >= a for a, b in zip(ticks, ticks[1:])), "simulation tick reset")
        require(all(b > a for a, b in zip(wall, wall[1:])), "nonmonotonic wall samples")
        span = (wall[-1] - wall[0]) / 1e6
        ratio = (ticks[-1] - ticks[0]) / 240.0 / span if span > 0 else 0.0
        if actor_capture:
            require(ticks[-1] > ticks[0] and ticks[-1] == final.get("tick"), "inactive or mismatched sample clock")
            # Bound each sliding observation by actual frames at least one second apart.
            # A stall followed by catch-up can disappear in the full-run average.
            first_index = 0
            local_ratios = []
            for index, end_usec in enumerate(wall):
                cutoff = end_usec - 1_000_000
                if wall[first_index] > cutoff:
                    continue
                while first_index + 1 < index and wall[first_index + 1] <= cutoff:
                    first_index += 1
                seconds = (end_usec - wall[first_index]) / 1e6
                local_ratios.append((ticks[index] - ticks[first_index]) / 240.0 / seconds)
            if local_ratios:
                pace_range = {"min": min(local_ratios), "max": max(local_ratios)}
        else:
            require(0.98 <= ratio <= 1.02, "simulation did not maintain wall time within 2 percent")
    fleet = frames.get("flight_companions", {})
    roster = fleet.get("roster", [])
    require(len(roster) == count, "wrong companion roster size")
    if count:
        status = fleet.get("status", {})
        require(status.get("active") == count and not status.get("error")
                and status.get("faulted") == 0 and status.get("crashed") == 0, "fleet is not fully active")
    for aircraft in roster:
        require(aircraft.get("tick") == final.get("tick") and not aircraft.get("paused", True)
                and not aircraft.get("crashed", True) and aircraft.get("fault") == ""
                and aircraft.get("failure") == "", "companion stopped or lost clock synchronization")
    arguments = fixture.get("arguments", [])
    arms = [a.removeprefix("--planning-arm=") for a in arguments
            if isinstance(a, str) and a.startswith("--planning-arm=")] if isinstance(arguments, list) else []
    if arms or "planning" in fixture:
        require(actor_capture and count > 0 and len(arms) == 1, "missing or ambiguous planning trial")
        plan = fixture.get("planning")
        if not isinstance(plan, dict):
            errors.append("planning receipt missing")
        else:
            arm = plan.get("arm")
            require(arms == [arm] and arm in ("serial", "batch-inline", "one-worker", "two-workers")
                    and plan.get("complete") is True, "planning arm or completion mismatch")
            if arm != "serial":
                require(isinstance(fixture.get("batch_sha256"), str)
                        and re.fullmatch("[0-9a-f]{64}", fixture["batch_sha256"]), "batch source missing")
            require(plan.get("batches_since_launch") == (final["tick"] + 3) // 4, "planning cadence differs")
            phase_counts = []
            for phase_name in ("planning", "held"):
                phase = plan.get(phase_name)
                counts = []
                for channel in ("prepare", "fleet"):
                    summary = phase.get(channel) if isinstance(phase, dict) else None
                    if not isinstance(summary, dict) or type(summary.get("ticks")) is not int or summary["ticks"] <= 0:
                        errors.append(f"missing {phase_name} {channel} samples")
                        continue
                    values = [summary.get(k) for k in ("p50_us", "p95_us", "p99_us", "max_us")]
                    require(all(type(v) is int and v >= 0 for v in values) and sorted(values) == values,
                            f"invalid {phase_name} {channel} durations")
                    counts.append(summary["ticks"])
                if len(counts) == 2:
                    require(counts[0] == counts[1], f"inconsistent {phase_name} samples")
                    phase_counts.append(counts[0])
            if len(phase_counts) == 2:
                planned, held = phase_counts
                require(abs(3 * planned - held) <= 3, "measured planning cadence differs")
                # The first measured frame can contain up to 12 accepted catch-up ticks.
                delta = ticks[-1] - ticks[0]
                require(delta <= planned + held <= delta + 12, "planning samples differ from frame ticks")
    p95, p99 = measured["p95"], measured["p99"]
    budget_pass = math.isfinite(p95) and math.isfinite(p99) and p95 <= 16.67 and p99 <= 25.0
    clock_pass = 0.99 <= ratio <= 1.01 if actor_capture else 0.98 <= ratio <= 1.02
    return {"valid_active_workload": not errors, "invalid_reasons": errors,
            "count": count, "simulation_wall_ratio": ratio, "frame_ms": measured,
            "clock_budget_pass": not errors and clock_pass, "one_second_observed_pace": pace_range,
            "render_budget_pass": not errors and clock_pass and budget_pass,
            "scope": "Single capture. The clock gate uses the full sample. Inspect local pace and match source, engine, graphics settings, input and load across runs."}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--frames", type=Path, required=True)
    parser.add_argument("--fixture", type=Path, required=True)
    parser.add_argument("--count", type=int, choices=range(4), required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--platform", default="Windows")
    parser.add_argument("--renderer", default="gl_compatibility")
    parser.add_argument("--window", default="1280x720", help="Expected output window in pixels")
    parser.add_argument("--player-backend", choices=BACKENDS)
    parser.add_argument("--companion-backend", choices=BACKENDS)
    parser.add_argument("--checked", type=Path, help="Checked launcher report for this flight (required for v2)")
    args = parser.parse_args()
    if args.out.exists():
        parser.error("Output must be new")
    result = assess(json.loads(args.frames.read_text()), json.loads(args.fixture.read_text()), args.count,
                    platform=args.platform, renderer=args.renderer, window=args.window,
                    player_backend=args.player_backend, companion_backend=args.companion_backend,
                    checked=json.loads(args.checked.read_text()) if args.checked else None)
    sources = [args.frames, args.fixture, Path(__file__)]
    if args.checked:
        sources.append(args.checked)
    result["sources"] = {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in sources}
    args.out.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, indent=2))
    return 0 if result["valid_active_workload"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
