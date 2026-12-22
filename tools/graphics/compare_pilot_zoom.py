"""CAM-22. Check native paired bank clips and optionally embed the original center pixels for offline review."""
import argparse
import base64
import hashlib
import io
import json
import math
from pathlib import Path

from tools.shadows.compare_sunbreak import read_image, require
from tools.shadows.compare_sunbreak_motion import equal, geometry

TICKS = range(2456, 2641, 8)
ROUTES = ("50", "100", "200", "low_100")
LAWS = {"auto": ("constant", 30), "large": ("large", 45)}


def check_pair(run, route, side):
    distance = int(route.split("_")[-1])
    tracks = [f"{mode}_{route}_{side}" for mode in LAWS]
    equal([run[key] for key in tracks], route + side)
    flight = run[tracks[0]]
    require(flight["backend"]["backend"] == "native" and len(flight["trace_sha256"]) == 64
            and flight["ticks"] == 3120 and flight["first_contact"] == -1, f"Invalid flight {tracks[0]}")
    for tick in TICKS:
        frames = [run["frames"][f"{track}_{tick}"] for track in tracks]
        equal([{k: v for k, v in f.items() if k not in {"law", "sha256", "tip_px", "fov"}}
               for f in frames], f"{route} {side} {tick}")
        for f, (law, target) in zip(frames, LAWS.values()):
            view = geometry(f)
            require(f["tick"] == tick and not f["paused"] and f["auto_zoom"] and f["law"] == law
                    and not f["magnifier"] and f["strength"] == 0 and max(f["gear"]) < 0
                    and math.dist(f["camera"]["position"], (0, 1.7, 0)) < 1e-5, f"Bad view {law} {tick}")
            expected = math.degrees(2 * math.atan(f["span_m"] * 1080 / (2 * target * view["range"])))
            require(abs(f["fov"] - max(6, min(50, expected))) < 0.01 and 0 < f["tip_px"] < 100,
                    f"Unexpected projection {law} {route} {tick}")
        ratio = math.tan(math.radians(frames[0]["fov"] / 2)) / math.tan(math.radians(frames[1]["fov"] / 2))
        require(abs(frames[1]["tip_px"] - ratio * frames[0]["tip_px"]) < 0.05, "Wing projection mismatch")
    sign = -1 if side == "left" else 1
    elevation = 2.3 if route.startswith("low") else 8
    require(abs(view["range"] - distance) < 1 and abs(view["bearing"] + 45) < 1
            and abs(view["elevation"] - elevation) < 1 and 10 <= sign * f["bank_deg"] <= 20
            and sign * f["right_drop_m"] > 0, f"Off target {route} {side}")
    return tracks


def compare(folder, output=None):
    receipt = (folder / "flight.json").read_bytes()
    run = json.loads(receipt)
    require(run["format"] == "CAM-22-zoom" and not run["errors"] and not run["film"]
            and not run["profile"] and not run["unshaded"] and not run["livery"]
            and run["aircraft"] == "jensen-das-ugly-stik-60" and run["sky"]["seed"] == 1254
            and run["graphics"]["active"] == "high" and run["scale"] == 1 and run["msaa"] == 2
            and run["scenery"] and run["detail"] == "high", "Expected stock 1080p High camera pairs")
    clips = {}
    pixels = {}
    for route in ROUTES:
        for side in ("left", "right"):
            for name in check_pair(run, route, side):
                clip = clips[name] = []
                for tick in TICKS:
                    key = f"{name}_{tick}"
                    f = run["frames"][key]
                    image = read_image(folder, key, f, tick == TICKS[-1])
                    clip.append(dict(geometry(f), bank=f["bank_deg"], tick=tick))
                    if output:
                        if tick == TICKS[-1]:
                            image = image.crop((720, 300, 1200, 780))
                        stream = io.BytesIO()
                        image.save(stream, "PNG", compress_level=2)
                        pixels[key] = base64.b64encode(stream.getvalue()).decode("ascii")
    require(len(run["frames"]) == len(clips) * len(TICKS), "Extra frames")
    result = {"receipt": hashlib.sha256(receipt).hexdigest(), "clips": clips}
    if output:
        template = Path(__file__).with_name("pilot_zoom.html").read_text(encoding="utf-8")
        with output.open("x", encoding="utf-8") as review:
            review.write(template.replace("__DATA__", json.dumps(dict(result, pixels=pixels), allow_nan=False)))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--review", type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(compare(args.folder, args.review), allow_nan=False, indent=2))
    except (ValueError, KeyError, TypeError, OSError, IndexError, ZeroDivisionError) as error:
        parser.error(str(error))
