"""Check L5b/L7 flight diagnostics against the same native Full replay."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import fmean

CARDS = ("pilot_up", "pilot_down", "aircraft_up", "aircraft_down")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_arm(directory, source):
    guard = json.loads((directory / "receipt.json").read_bytes())
    data = json.loads((directory / "result.json").read_bytes())
    log = (directory / "engine.log").read_text(errors="replace")
    if ("VK_LAYER_KHRONOS_validation" not in log or guard["engine_exit"] != 0 or guard["stop_reason"] != "completed"
            or any(word in log for word in ("VUID-", "SYNC-HAZARD", "ERROR:", "Validation Error", "Leaked instance:"))):
        raise ValueError(f"Invalid Vulkan run at {directory}")
    end = {"airborne": 480, "runway": 960}[data["start"]]
    if (data["engine_sha256"] != guard["engine_sha256"] or data["device"] != guard["gpu"]
            or data["backend"]["identity"]["backend"] != "native" or not data["full"]
            or data["source_sha256"] != source or data["tape_sha256"] != sha(directory / "flight.orfl")
            or data["matched"] != end + 1 or data["frames"] != end // 4 + 1
            or data["rate"] != 240 or data["step_ticks"] != 4 or data["seed"] != "VQ-RTL"
            or data["scale_3d"] != 1 or not data["msaa4"] or data["cut"] or data["sequence"]):
        raise ValueError("Wrong engine, tape, step count or flight setup")
    if [s["tick"] for s in data["samples"]] != list(range(0, end + 1, 120)):
        raise ValueError("Incomplete pose checks")
    for sample in data["samples"]:
        if (sample["flags"] != 3389128 or sample["rays"] != [16, 4, 1] or sample["lit"] <= 0
                or sample["view"] != "chase" or sample["sha256"] != sha(directory / f"{sample['tick']}.png")):
            raise ValueError("Unexpected flight image or settings")
    if [h["tick"] for h in data["holds"]] != ([240, 960] if end == 960 else []):
        raise ValueError("Missing hold")
    for hold in data["holds"]:
        if hold["sha256"] != sha(directory / f"held_{hold['tick']}.png"):
            raise ValueError("Wrong held image")
    setup = {k: data[k] for k in ("engine_sha256", "device", "backend", "source_sha256", "start", "liftoff_tick")}
    setup["driver"] = guard["driver"]
    setup["args"] = [arg for arg in data["arguments"] if not arg.startswith("--out=")]
    if (data["field_budget"] or data["quad_azimuth_requested"] or data["hit_data_requested"] or
            not {"--rt_quality=high", "--rt=full", "--rt_realism=combined", "--physics-backend=native",
                 "--time-of-day=08:00" if end == 960 else "--time-of-day=12:00"} <= set(setup["args"])):
        raise ValueError("Unexpected variant")
    receipt = dict(started=guard["started_utc"], report=sha(directory / "result.json"), log=sha(directory / "engine.log"))
    return setup, data, receipt


def validate_card(row, reset):
    if len(row) != 16 or not all(math.isfinite(v) and v >= 0 for v in row):
        raise ValueError("Invalid integrated radiance")
    clear, direct, fresh, weight, hits, faces, old, grey, open_hit, cached, full, half, absolute, light, valid, current = row
    epsilon = 1e-5
    if (not 127 < weight < 129 or direct > clear + epsilon or clear <= 0
            or hits > 1 + epsilon or faces > hits + epsilon or grey > faces + epsilon
            or old > current + epsilon or current > faces + epsilon or full > open_hit + epsilon
            or (not valid and light) or (not old and abs(open_hit - cached) > epsilon)
            or (not current and abs(open_hit - fresh) > epsilon) or (reset and old)):
        raise ValueError("Inconsistent transport or stale hit")


def rms(values):
    return math.sqrt(fmean(v * v for v in values))


def summarize(rows):
    if not rows:
        raise ValueError("No valid receivers")
    # The common sky term is identical for all bounce estimates. Subtract
    # only the reflected contribution when measuring the cache error.
    def error(column):
        return rms(r[column] - r[10] for r in rows)

    hits, faces = sum(r[4] for r in rows), sum(r[5] for r in rows)
    return dict(valid=len(rows), direct_fallback=sum(r[14] == 0 for r in rows),
                direct_rms=rms((r[13] if r[14] else r[0]) - r[1] for r in rows),
                hit_weight=hits / len(rows), unresolved_weight=(hits - faces) / len(rows),
                unresolved_hit_fraction=(hits - faces) / hits if hits else None,
                prior_fraction=sum(r[6] for r in rows) / faces if faces else None,
                current_fraction=sum(r[15] for r in rows) / faces if faces else None,
                default_grey_weight=fmean(r[7] for r in rows),
                black_hit_rms=rms(r[10] for r in rows), open_hit_rms=error(8), prior_rms=error(9),
                current_rms=error(2), reference_delta=error(11), mean_absolute_ray_error=fmean(r[12] for r in rows))


def valid_receiver(index, contact, plane, row):
    if len(contact) != 8 or not all(math.isfinite(v) for v in contact):
        raise ValueError("Malformed primary ray")
    if index < 4:
        if any(contact):
            raise ValueError("Unexpected pilot contact")
        return True
    if not row and not any(contact):
        return False
    sign = 1 if index % 2 == 0 else -1
    target = [plane[0], plane[1] + sign * (0.45 - contact[3]), plane[2]]
    if (not 0 < contact[3] < 0.9 or abs(math.hypot(*contact[4:7]) - 1) >= 1e-4
            or contact[5] * sign <= 0 or math.dist(contact[:3], target) > 1e-4):
        raise ValueError("Invalid aircraft surface")
    return True


def analyze(data, guarded, ground=False):
    frames = data["volume"]
    sequence = list(range(0, data["matched"], 4))
    if [f["tick"] for f in frames] != sequence:
        raise ValueError("Missing probe draw")
    previous = None
    groups = [[] for _ in range(8)]
    for frame in frames:
        for name in ("pilot", "plane", "sun"):
            if len(frame[name]) != 3 or not all(map(math.isfinite, frame[name])):
                raise ValueError("Invalid coordinates")
        reset = previous is None or previous["epoch"] != frame["epoch"]
        if (frame.get("ground_focus", False) is not ground or len(frame["cards"]) != 8 or len(frame["contacts"]) != 8
                or frame["guard"] is not guarded or frame["instances"] <= 0 or frame["generation"] <= 0
                or not 0 < frame["reflection_only"] <= frame["instances"] or frame["epoch"] < 1
                or not 0 <= frame["age"] < 120 or not 0 <= frame["resident"] <= 16384
                or not 0 <= frame["updates"] <= (512 if not frame["tick"] else 128)
                or not 0 <= frame["invalidated"] <= 16384 or (not guarded and frame["invalidated"])
                or (previous and (previous["generation"] >= frame["generation"]
                                  or frame["epoch"] != previous["epoch"] + int(previous["sun"] != frame["sun"])))):
            raise ValueError("Stale generation, wrong policy or budget")
        for i, row in enumerate(frame["cards"]):
            contact = frame["contacts"][i]
            if i % 4 >= 2 and (contact != frame["contacts"][i - 2] or bool(row) != bool(frame["cards"][i - 2])):
                raise ValueError("Mismatched cascade receivers")
            if not valid_receiver(i, contact, frame["plane"], row):
                continue
            validate_card(row, reset)
            groups[i].append(row)
        previous = frame
    if guarded and not any(f["invalidated"] for f in frames):
        raise ValueError("No moving cells were tested")
    return dict(draws=len(frames), oldest_s=max(f["age"] for f in frames) / 240,
                updates=sum(f["updates"] for f in frames), invalidated=sum(f["invalidated"] for f in frames),
                peak_resident=max(f["resident"] for f in frames),
                reflection_only=sorted({f["reflection_only"] for f in frames}),
                cards={f"{CARDS[i % 2 + 2 * (i // 4)]}_{1 + (i // 2) % 2}m": summarize(rows)
                       for i, rows in enumerate(groups)})


def display_differences(control, flight, directory, data):
    changes = {}
    for key, prefix in (("samples", ""), ("holds", "held_")):
        for a, b in zip(flight[key], data[key], strict=True):
            if a == b:
                continue
            if {k: v for k, v in a.items() if k != "sha256"} != {k: v for k, v in b.items() if k != "sha256"}:
                raise ValueError("Different state, camera or hold")
            # Load optional image dependencies only to investigate a mismatch.
            import numpy as np
            from PIL import Image

            name = f"{prefix}{a['tick']}.png"
            x, y = [np.asarray(Image.open(root / name).convert("RGB"), np.int16) for root in (control, directory)]
            if x.shape != y.shape or x.shape != (1080, 1920, 3):
                raise ValueError("Wrong image dimensions")
            delta = np.abs(x - y).max(axis=2)
            changes[name] = dict(pixels=int((delta != 0).sum()), peak=int(delta.max()), sha256=b["sha256"])
    return changes


def compare(tape, control, reuse, swept, ground, diagnose=False):
    source = sha(tape)
    setup, flight, receipt = read_arm(control, source)
    out = dict(setup=setup, control=receipt, images=[s["sha256"] for s in flight["samples"]], holds=flight["holds"])
    if "volume" in flight:
        raise ValueError("Expected uninstrumented Full")
    for arm, directory in (("reuse", reuse), ("swept", swept), ("ground", ground)):
        settings, data, record = read_arm(directory, source)
        if settings != setup:
            raise ValueError("Different settings")
        record["changed_images"] = display_differences(control, flight, directory, data)
        if record["changed_images"] and not diagnose:
            raise ValueError("Different display output")
        out[arm] = {**record, **analyze(data, arm != "reuse", arm == "ground")}
        if arm == "reuse":
            before = data["volume"]
            continue
        drift = {}
        for a, b in zip(before, data["volume"], strict=True):
            if any(a[k] != b[k] for k in ("plane", "pilot", "sun", "contacts", "instances", "reflection_only", "updates")):
                raise ValueError("Different positions or surfaces")
            for x, y in zip(a["cards"], b["cards"]):
                if bool(x) != bool(y) or x and any(x[k] != y[k] for k in (0, 1, 3, 4)):
                    raise ValueError("Changed primary integral")
                if not x:
                    continue
                for name, k in (("faces", 5), ("grey", 7), ("open", 8), ("reference", 10), ("coarse", 11)):
                    if x[k] != y[k]:
                        delta = drift.setdefault(name, {"count": 0, "peak": 0.0})
                        delta["count"] += 1
                        delta["peak"] = max(delta["peak"], abs(x[k] - y[k]))
        if drift and not diagnose:
            raise ValueError("Changed secondary reference")
        out[arm]["secondary_drift"] = drift
    out["display_identical"] = not any(out[arm]["changed_images"] for arm in ("reuse", "swept", "ground"))
    out["comparison_valid"] = out["display_identical"] and not any(out[arm]["secondary_drift"] for arm in ("swept", "ground"))
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--diagnose", action="store_true", help="Report failed display and secondary comparisons. Primary checks still apply.")
    for name in ("tape", "control", "reuse", "swept", "ground"):
        parser.add_argument(name, type=Path)
    print(json.dumps(compare(**vars(parser.parse_args())), indent=2, allow_nan=False))
