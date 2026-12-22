"""Compare four matched S09 pilot sequences and optional independent GPU samples."""
import argparse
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
VIEW = {"tick", "camera", "fov", "light", "exposure", "sun_energy", "bank_deg",
        "prop_phase", "model", "gear", "analytic_at_vertex"}
ARMS = ((False, False), (True, False), (True, True), (False, False))


def equal(rows, where):
    for row in rows[1:]:
        for key in set(rows[0]) | set(row):
            require(key in rows[0] and key in row and row[key] == rows[0][key], f"{where} differs in {key}")


def validate(folders, profiles):
    paths = list(folders) + list(profiles)
    require(len(folders) == 4 and len(profiles) in (0, 3)
            and len({p.resolve() for p in paths}) == len(paths), "Use separate launches")
    runs = [json.loads((p / "flight.json").read_text()) for p in paths]
    equal([{k: v for k, v in r.items() if k not in {"frames", "film", "profile", "unshaded"}}
           for r in runs], "Flight")
    ref = runs[0]
    require(ref["format"] == "VQ-04b-S09-motion" and not ref["errors"] and ref["sources"]
            and ref["scale"] == 1 and ref["detail"] == "high" and ref["scenery"]
            and ref["aircraft"] == "jensen-das-ugly-stik-60" and not ref["livery"]
            and ref["automatic_angle"] > 0 and ref["hard"]["effective"]["cloud_shadows"]
            and ref["hard"]["effective"]["softness"] == "hard"
            and ref["physics"]["identity"]["backend"] == "native", "Invalid native flight")
    require(ref["pass"]["ticks"] == 3120 and ref["pass"]["first_contact"] == -1
            and ref["pass"]["peak_bank_deg"] >= 10 and ref["landing"]["ticks"] == 3840
            and ref["touchdown"] and 0 < ref["landing"]["first_contact"] < CLIPS["landing"].start,
            "Incomplete bank or rollout")
    expected = {f"{clip}_{t:04d}": t for clip, ticks in CLIPS.items() for t in ticks}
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
            if profile:
                require("sha256" not in frame and frame["video_bytes"] > 0
                        and math.isfinite(frame["gpu_ms"]) and frame["gpu_ms"] > 0,
                        f"Missing viewport measurements at {key}")
            else:
                require(not frame["paused"] and frame["preset"] == "fair_cumulus", f"Unexpected sky or hold at {key}")
    for key in expected:
        samples = [r["frames"][key] for r in runs]
        equal([{k: f[k] for k in VIEW} for f in samples], key)
        equal([{k: v for k, v in f.items() if k not in {"sha256", "strength"}} for f in samples[:4]], key)
        if profiles:
            require(samples[1]["strength"] == samples[5]["strength"], f"Profile shade mismatch at {key}")
    return runs


def crop(folder, name, frame):
    full = frame["tick"] in (2840, 3120)
    image = read_image(folder, name, frame, full)
    return image.crop((720, 300, 1200, 780)) if full else image


def viewport(frames):
    times = sorted(f["gpu_ms"] for f in frames)
    return {"median_gpu_ms": median(times), "p95_gpu_ms": times[math.ceil(len(times) * 0.95) - 1],
            "peak_video_bytes": max(f["video_bytes"] for f in frames)}


def compare(folders, profiles=()):
    runs = validate(folders, profiles)
    result = {}
    for clip, ticks in CLIPS.items():
        frames = {}
        for tick in ticks:
            key = f"{clip}_{tick:04d}"
            a, shade, lit, b = [crop(p, key, r["frames"][key]) for p, r in zip(folders, runs)]
            mask = isolated((a, b), (lit, shade))
            sample = runs[0]["frames"][key]
            frames[key] = {"tick": tick, "bank": sample["bank_deg"],
                           "range": math.dist(sample["camera"]["position"], sample["model"]["position"]),
                           "stock_repeat": delta(a, b)["over_four"],
                           "material": delta(a, lit)["over_four"], "shade": delta(lit, shade)["over_four"],
                           "darker": mask["darker"]["pixels"], "brighter": mask["brighter"]["pixels"]}
        result[clip] = {"frames": frames}
        if profiles:
            result[clip]["viewport"] = [viewport([r["frames"][k] for k in frames]) for r in runs[4:]]
    return result


def review(output, folders, result):
    """Reference the original PNGs so the directory can be moved as a unit."""
    root = output.resolve().parent
    require(all(p.resolve().parent == root for p in folders), "Save the review beside the clip directories")
    data = {}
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
    except (ValueError, KeyError, TypeError, OSError) as error:
        parser.error(str(error))
