"""Compare four matched S09 pilot sequences and optional independent GPU samples."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import median
from urllib.parse import quote

if __package__:
    from .compare_sunbreak import delta, isolated, read_image, require
else:
    from compare_sunbreak import delta, isolated, read_image, require

CLIPS = {"pass": range(2408, 3121, 8), "landing": range(2648, 3361, 8)}
RANGES = {f"{mode}_{distance}_{side}": range(2456, 2641, 8)
          for distance in (50, 100, 200) for mode in ("auto", "fixed") for side in ("left", "right")}
VIEW = {"tick", "camera", "fov", "light", "exposure", "sun_energy", "bank_deg",
        "prop_phase", "model", "gear", "analytic_at_vertex"}
ARMS = ((False, False), (True, False), (True, True), (False, False))


def equal(rows, where):
    for row in rows[1:]:
        for key in set(rows[0]) | set(row):
            require(key in rows[0] and key in row and row[key] == rows[0][key], f"{where} differs in {key}")


def geometry(frame):
    # The visual origin is offset from the CG. Convert the pilot eye back to NED.
    x, y, z = frame["camera"]["position"]
    n, e, d = frame["state"][:3]
    north, east, up = n + z, e - x, -d - y
    return {"range": math.hypot(north, east, up), "bearing": math.degrees(math.atan2(east, north)),
            "elevation": math.degrees(math.atan2(up, math.hypot(north, east))),
            "fov": frame["fov"], "tip_px": frame["tip_px"]}


def validate_ranges(run):
    require(run["sky"]["seed"] == 1254 and run["msaa"] == 2 and run["graphics"]["active"] == "high"
            and run["graphics"]["renderer"] == "forward_plus", "Expected the shaded High range fixture")
    for name, ticks in RANGES.items():
        mode, distance, side = name.split("_")
        flight = run[name]
        require(flight["backend"]["backend"] == "native" and flight["ticks"] == 3120
                and flight["first_contact"] == -1 and len(flight["trace_sha256"]) == 64,
                f"Incomplete airborne trial at {name}")
        require(flight == run[f"auto_{distance}_{side}"], f"Zoom changed the flight at {name}")
        for tick in ticks:
            f = run["frames"][f"{name}_{tick}"]
            require(0 < f["analytic_at_vertex"] <= 0.90, f"Unshaded reference at {name} {tick}")
            require(math.dist(f["camera"]["position"], (0, 1.7, 0)) < 1e-5
                    and f["auto_zoom"] == (mode == "auto") and not f["magnifier"]
                    and (6 <= f["fov"] <= 50 if mode == "auto" else f["fov"] == 50)
                    and 0 < f["tip_px"] < 480 and max(f["gear"]) < 0, f"Bad view at {name} {tick}")
        end = run["frames"][f"{name}_2640"]
        view = geometry(end)
        require(abs(view["range"] - int(distance)) < 1 and abs(view["bearing"] + 45) < 1
                and abs(view["elevation"] - 8) < 1 and abs(end["heading_deg"] - 90) < 5
                and abs(end["pitch_deg"]) < 15, f"Off target at {name}")
        sign = -1 if side == "left" else 1
        opposite = "right" if side == "left" else "left"
        other = run["frames"][f"{mode}_{distance}_{opposite}_2640"]
        require(10 <= sign * end["bank_deg"] <= 20 and sign * end["right_drop_m"] > 0
                and abs(end["bank_deg"] + other["bank_deg"]) < 4, f"Unbalanced bank at {name}")
        if mode == "auto" and distance != "50":
            fixed = run["frames"][f"fixed_{distance}_{side}_2640"]
            require(end["fov"] < fixed["fov"] and end["tip_px"] > fixed["tip_px"], f"No zoom at {name}")


def validate(folders, profiles):
    paths = list(folders) + list(profiles)
    require(len(folders) == 4 and len(profiles) in (0, 3)
            and len({p.resolve() for p in paths}) == len(paths), "Use separate launches")
    runs = [json.loads((p / "flight.json").read_text()) for p in paths]
    equal([{k: v for k, v in r.items() if k not in {"frames", "film", "profile", "unshaded"}}
           for r in runs], "Flight")
    ref = runs[0]
    ranged = ref["format"] == "VQ-04b-S09-ranges"
    require(ref["format"] == "VQ-04b-S09-motion" or (ranged and not profiles), "Unsupported capture mode")
    require(not ref["errors"] and ref["sources"]
            and ref["scale"] == 1 and ref["detail"] == "high" and ref["scenery"]
            and ref["aircraft"] == "jensen-das-ugly-stik-60" and not ref["livery"]
            and ref["automatic_angle"] > 0 and ref["hard"]["effective"]["cloud_shadows"]
            and ref["hard"]["effective"]["softness"] == "hard"
            and ref["physics"]["identity"]["backend"] == "native", "Invalid native flight")
    clips = RANGES if ranged else CLIPS
    expected = {f"{clip}_{t:04d}": t for clip, ticks in clips.items() for t in ticks}
    for i, run in enumerate(runs):
        profile = i >= 4
        film, lit = (i == 5, False) if profile else ARMS[i]
        require((run["film"], run["unshaded"], run["profile"]) == (film, lit, profile),
                f"Wrong arm at {paths[i]}")
        require(run["frames"].keys() == expected.keys(), f"Unmatched clip at {paths[i]}")
        if profile:
            require(not any(paths[i].glob("*.png")), "Unexpected images in a profiling launch")
        for key, frame in run["frames"].items():
            require(frame["tick"] == expected[key] and VIEW <= frame.keys(), f"Bad sample at {key}")
            strength = frame["strength"]
            require(0 < strength <= 1 if film and not lit else strength == 0, f"Wrong shading at {key}")
            if ranged:
                seeds = frame["cache_seeds"]
                require(frame["cache"] == {"ground": "ready", "sky": "ready"}
                        and len(seeds["ground"]) == 1 and seeds["ground"] == seeds["sky"]
                        and (frame["film_cached"] is True if film else "film_cached" not in frame),
                        f"Unsettled cloud map at {key}")
            if profile:
                require("sha256" not in frame and frame["video_bytes"] > 0
                        and math.isfinite(frame["gpu_ms"]) and frame["gpu_ms"] > 0,
                        f"Missing viewport measurements at {key}")
            else:
                require(not frame["paused"] and frame["preset"] == "fair_cumulus", f"Unexpected sky or hold at {key}")
    for key in expected:
        samples = [r["frames"][key] for r in runs]
        equal([{k: f[k] for k in VIEW} for f in samples], key)
        equal([{k: v for k, v in f.items() if k not in {"sha256", "strength", "film_cached"}}
               for f in samples[:4]], key)
        if profiles:
            require(samples[1]["strength"] == samples[5]["strength"], f"Profile shade mismatch at {key}")
    if ranged:
        validate_ranges(ref)
    else:
        require(ref["pass"]["ticks"] == 3120 and ref["pass"]["first_contact"] == -1
                and ref["pass"]["peak_bank_deg"] >= 10 and ref["landing"]["ticks"] == 3840
                and ref["touchdown"] and 0 < ref["landing"]["first_contact"] < CLIPS["landing"].start,
                "Incomplete bank or rollout")
        banks = [ref["frames"][f"pass_{tick}"]["bank_deg"] for tick in CLIPS["pass"][23:]]
        require(min(banks) <= -10 and max(banks) >= 10, "Missing a bank direction for the pilot review")
    return runs, clips


def crop(folder, name, frame, full):
    image = read_image(folder, name, frame, full)
    return image.crop((720, 300, 1200, 780)) if full else image


def center_counts(stock, shade, lit, repeat):
    # The aircraft occupies a small part of a 480 px crop. Reduce sky and
    # scenery noise near it, retaining both controls in the same 64 px square.
    box = (208, 208, 272, 272)
    a, s, u, b = [image.crop(box) for image in (stock, shade, lit, repeat)]
    mask = isolated((a, b), (u, s), (0, 0, a.width, a.height))
    counts = {"stock_repeat": delta(a, b)["over_four"], "material": delta(a, u)["over_four"],
              "shade": delta(u, s)["over_four"], "darker": mask["darker"]["pixels"]}
    counts["above_controls"] = counts["darker"] > 0 and counts["shade"] > max(
        counts["stock_repeat"], counts["material"])
    return counts


def viewport(frames):
    times = sorted(f["gpu_ms"] for f in frames)
    return {"median_gpu_ms": median(times), "p95_gpu_ms": times[math.ceil(len(times) * 0.95) - 1],
            "peak_video_bytes": max(f["video_bytes"] for f in frames)}


def compare(folders, profiles=()):
    runs, clips = validate(folders, profiles)
    result = {}
    for clip, ticks in clips.items():
        frames = {}
        for tick in ticks:
            key = f"{clip}_{tick:04d}"
            full = tick == 2640 if clips is RANGES else tick in (2840, 3120)
            a, shade, lit, b = [crop(p, key, r["frames"][key], full) for p, r in zip(folders, runs)]
            mask = isolated((a, b), (lit, shade))
            sample = runs[0]["frames"][key]
            # Keep the original motion report's model-origin distances reproducible.
            view = geometry(sample) if clips is RANGES else {
                "range": math.dist(sample["camera"]["position"], sample["model"]["position"])}
            frames[key] = {"tick": tick, "bank": sample["bank_deg"], **view,
                           "stock_repeat": delta(a, b)["over_four"],
                           "material": delta(a, lit)["over_four"], "shade": delta(lit, shade)["over_four"],
                           "darker": mask["darker"]["pixels"], "brighter": mask["brighter"]["pixels"]}
            if clips is RANGES:
                frames[key]["center"] = center_counts(a, shade, lit, b)
        result[clip] = {"frames": frames}
        if profiles:
            result[clip]["viewport"] = [viewport([r["frames"][k] for k in frames]) for r in runs[4:]]
    return result


def review(output, folders, result):
    """Reference the original PNGs so the directory can be moved as a unit."""
    root = output.resolve().parent
    require(all(p.resolve().parent == root for p in folders), "Save the review beside the clip directories")
    data = {"receipts": [hashlib.sha256((p / "flight.json").read_bytes()).hexdigest() for p in folders]}
    for clip, summary in result.items():
        data[clip] = [dict(row, files=[f"{quote(p.resolve().name)}/{name}.png" for p in folders])
                      for name, row in summary["frames"].items()]
    template = Path(__file__).with_name("sunbreak_review.html").read_text(encoding="utf-8")
    with output.open("x", encoding="utf-8") as file:
        file.write(template.replace("__FLIGHT__", json.dumps(data, allow_nan=False)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path, nargs=4, metavar="DIR", help="stock, film, unshaded film, stock")
    parser.add_argument("--profiles", type=Path, nargs=3, default=(), metavar="DIR", help="stock, film, stock")
    parser.add_argument("--review", type=Path, help="New offline review HTML beside the capture directories")
    args = parser.parse_args()
    try:
        result = compare(args.captures, args.profiles)
        if args.review:
            review(args.review, args.captures, result)
        print(json.dumps(result, indent=2, allow_nan=False))
    except (ValueError, KeyError, IndexError, TypeError, OSError) as error:
        parser.error(str(error))
