"""Check S09 native off/on/off captures before comparing their RGB values."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def read_image(folder, name, frame, full):
    path = folder / (name + ".png")
    require(hashlib.sha256(path.read_bytes()).hexdigest() == frame["sha256"], f"Hash mismatch at {path}")
    with Image.open(path) as image:
        require(image.size == ((1920, 1080) if full else (480, 480)), f"Unexpected size at {path}")
        return image.convert("RGB")


def strongest(image):
    r, g, b = image.split()
    return ImageChops.lighter(r, ImageChops.lighter(g, b))


def delta(before, after):
    maximum = strongest(ImageChops.difference(before, after))
    hist = maximum.histogram()
    return {"changed": sum(hist[1:]), "over_four": sum(hist[5:]), "peak": maximum.getextrema()[1],
            "bounds": maximum.getbbox()}


def isolated(stock, film, center=None):
    # Default to the central half of each axis to reduce background
    # motion. This rectangle contains scenery too, so it is not a wing mask.
    lit, shade = film
    noise = Image.new("L", lit.size)
    for image in stock:
        noise = ImageChops.lighter(noise, strongest(ImageChops.difference(lit, image)))
    stable = noise.point(lambda value: 255 if value <= 1 else 0)
    if center is None:
        center = (lit.width // 4, lit.height // 4, 3 * lit.width // 4, 3 * lit.height // 4)
    result = {}
    for name, a, b in (("darker", lit, shade), ("brighter", shade, lit)):
        change = strongest(ImageChops.subtract(a, b)).point(lambda value: 255 if value > 4 else 0)
        mask = ImageChops.darker(change, stable)
        result[name] = {"pixels": mask.crop(center).histogram()[255], "bounds": mask.getbbox()}
    return result


def match(rows, keys, where):
    for key in keys:
        require(rows[0][key] == rows[1][key] == rows[2][key], f"{where} differs in {key}")


def compare(folders):
    require(len({f.resolve() for f in folders}) == 3, "Use three separate launches")
    runs = [json.loads((f / "flight.json").read_text()) for f in folders]
    require([x["film"] for x in runs] == [False, True, False], "Expected stock, film, stock")
    match(runs, set(runs[0]) - {"frames", "film"}, "Flight")
    run = runs[0]
    require(run["format"] == "VQ-04b-S09" and not run["errors"] and run["automatic_angle"] > 0
            and run["physics"]["identity"]["backend"] == "native", "Invalid High flight")
    require(run["pass"]["ticks"] == 3120 and run["pass"]["first_contact"] == -1
            and run["pass"]["peak_bank_deg"] >= 10 and run["landing"]["ticks"] == 3840
            and 0 < run["landing"]["first_contact"] < 3840, "Incomplete maneuvers")
    frames = [r["frames"] for r in runs]
    names = set(frames[0])
    require(all(set(f) == names for f in frames), "Unmatched frames")
    touchdown = run["landing"]["first_contact"]
    require(run["touchdown"] and run["sources"], "Missing touchdown point or source information")
    full_names = {"pass_2640", "pass_2840", "wing_2640", "wing_2840", "landing_3120",
                  f"wheels_{touchdown:04d}", "wheels_3120"}
    expected = full_names | {name + "_control" for name in full_names} | {"pass_entry", "landing_entry"}
    expected.update(f"pass_{t:04d}" for t in [1920, 2400, *range(2520, 3001, 40), 3120])
    expected.update(f"landing_{t:04d}" for t in [1440, 1920, touchdown, 2400, 2640, 2880, 3120, 3360, 3840])
    require(names == expected, f"Unexpected or missing samples {names ^ expected}")
    results = {}
    for name in sorted(names):
        if name.endswith("_control"):
            continue
        rows = [f[name] for f in frames]
        match(rows, set(rows[0]) - {"sha256"}, name)
        require(rows[1]["strength"] > 0, f"Cloud shadows disabled at {name}")
        full = name in full_names
        tick = 0 if name.endswith("_entry") else int(name.rsplit("_", 1)[1])
        require(rows[0]["tick"] == tick and rows[0]["full"] == full, f"Wrong tick or crop at {name}")
        a, b, c = [read_image(folder, name, row, full) for folder, row in zip(folders, rows)]
        item = {"stock_repeat": delta(a, c), "film_vs_stock": delta(a, b)}
        if full:
            key = name + "_control"
            controls = [f[key] for f in frames]
            match(controls, set(controls[0]) - {"sha256"}, key)
            for frame, control in zip(rows, controls):
                match([frame, control, frame], set(control) - {"sha256"}, key)
            x, y, z = [read_image(folder, key, row, True) for folder, row in zip(folders, controls)]
            item.update(isolated=isolated((a, c, x, z), (y, b)),
                        film_shade=delta(b, y), film_unshaded_vs_stock=delta(x, y),
                        stock_hold=delta(a, x), restored_hold=delta(c, z))
        item["cached"] = rows[1]["cached"]
        results[name] = item
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path, nargs=3, metavar="DIR")
    print(json.dumps(compare(parser.parse_args().captures), indent=2))
