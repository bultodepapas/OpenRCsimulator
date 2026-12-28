"""F.1. Measure how much the same pixels change across three fixed ray patterns."""
import argparse
import hashlib
import json
from math import ceil
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageStat

COUNTS = {"baseline": (4, 1), "no_ambient": (0, 1), "no_specular": (4, 0), "sun_only": (0, 0),
          "ambient8": (8, 1), "specular2": (4, 2), "repeat": (4, 1)}
PATTERNS = (0, 7, 19)
# Inset from the outline of the factory Stik fin in the D.3 4 m view. Includes the cross.
FIN = [(692, 638), (699, 625), (711, 610), (728, 593), (748, 579), (765, 571),
       (778, 569), (788, 573), (793, 581), (790, 593), (783, 604), (758, 617), (724, 632), (701, 640)]
CROP = (680, 550, 810, 650)


def metrics(images, mask):
    low, high = images[0], images[0]
    for frame in images[1:]:
        low = ImageChops.darker(low, frame)
        high = ImageChops.lighter(high, frame)
    r, g, b = ImageChops.subtract(high, low).split()
    span = ImageChops.lighter(ImageChops.lighter(r, g), b)
    hist = span.histogram(mask)
    count = sum(hist)
    p95 = next(i for i in range(256) if sum(hist[:i + 1]) >= ceil(0.95 * count))
    return {"pixels": count, "p95_range": p95, "mean_range": round(ImageStat.Stat(span, mask).mean[0], 3),
            "above_8": sum(hist[9:]), "mean_luma": round(sum(ImageStat.Stat(im.convert("L"), mask).mean[0]
                                                          for im in images) / len(images), 3)}


def compare(folder: Path):
    report = json.loads((folder / "result.json").read_text(encoding="utf-8"))
    rows = report["frames"]
    admission = report["admission"]
    if (report["step"] != "F.1" or report["stable"] is not True or len(rows) != len(COUNTS) * len(PATTERNS)
            or report["field"] != "club_field" or report["lighting"]["mode"] != "astronomical"
            or report["lighting"]["local_seconds"] != 43200 or admission["route"] != "settings"
            or admission["effective_mode"] != "full" or admission["effective_quality"] != "high"
            or not admission["self_test"]["passed"]):
        raise ValueError("Expected a complete F.1 capture with saved High Full at Club noon")
    # The exclusive Windows run keeps its independently verified build identity one level up.
    identity = folder.parent / "engine.json"
    if identity.exists() and report["engine"] != json.loads(identity.read_text(encoding="utf-8"))["sha256"]:
        raise ValueError("F.1 editor differs from the unpacked build")
    first = rows["baseline_0"]
    mask = Image.new("L", (CROP[2] - CROP[0], CROP[3] - CROP[1]))
    ImageDraw.Draw(mask).polygon([(x - CROP[0], y - CROP[1]) for x, y in FIN], fill=255)
    result = {}
    for arm, (ambient, specular) in COUNTS.items():
        images = []
        for pattern in PATTERNS:
            label = f"{arm}_{pattern}"
            row = rows[label]
            expected = dict(samples=16, ambient_samples=ambient, specular_samples=specular, debug_flags=0,
                            frame_index=pattern, pose=first["pose"], tlas_instances=first["tlas_instances"],
                            traced_instances=first["traced_instances"])
            path = folder / (label + ".png")
            if (not first["pose"] or min(first["tlas_instances"], first["traced_instances"]) <= 0
                    or any(row[k] != v for k, v in expected.items())
                    or hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]
                    or (arm == "repeat" and row["sha256"] != rows[f"baseline_{pattern}"]["sha256"])):
                raise ValueError(f"Changed image, pose or render setup at {label}")
            with Image.open(path) as image:
                if image.format != "PNG" or image.size != (1920, 1080) or image.mode not in ("RGB", "RGBA"):
                    raise ValueError(f"Expected a 1080p RGB capture at {label}")
                images.append(image.crop(CROP).convert("RGB"))
        result[arm] = metrics(images, mask)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    print(json.dumps(compare(parser.parse_args().folder), indent=2))
