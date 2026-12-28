"""Check the held B.2/B.4 draws separately from the saved High flight."""
import hashlib


def validate_terms(report, *, bank=False):
    rows = report["shadow_terms"]
    normal = {sample["tick"]: sample["sha256"] for sample in report["samples"]}
    expected = set()
    for tick in ((160,) if bank else (2400, 2744)):
        draw = report["draws"][tick // 4]
        high = rows[f"{tick}_high"]
        terms = ["high", "no_bounds", "repeat"]
        if tick != 2744:
            terms += ["no_ambient", "no_gloss", "sun_only", "half_ambient", "raster_sun"]
        for term in terms:
            label = f"{tick}_{term}"
            expected.add(label)
            row = rows[label]
            raster = term == "raster_sun"
            fixed = dict(samples=16, frame_index=0, ambient_range=5, specular_range=2.5,
                         specular_strength=1, specular_max_roughness=0.25, exposure=report["exposure"],
                         debug_flags=int(term == "no_bounds"), ambient_strength=0.5 if term == "half_ambient" else 1,
                         ambient_samples=0 if term in ("no_ambient", "sun_only") else 4,
                         specular_samples=0 if term in ("no_gloss", "sun_only", "raster_sun") else 1)
            if (any(row[k] != v for k, v in fixed.items())
                    or any(row[k] != draw[k] for k in ("camera", "state", "fov"))
                    or (bank and (row["tlas_instances"] != draw["terms"]["tlas_instances"]
                                  or row["traced_instances"] != draw["traced_instances"]))
                    or any(row[k] != high[k] for k in ("tlas_instances", "traced_instances", "tan_angular_radius", "shadow_opacity"))
                    or not 0 < row["traced_instances"] <= row["tlas_instances"] or row["shadow_opacity"] <= 0
                    or (raster and not (row["sun_dot"] < 0.99999 and row["excluded_from_shadow_maps"] == 0))
                    or (not raster and not (row["sun_dot"] > 0.999995 and row["excluded_from_shadow_maps"] > 0))
                    or ((term == "repeat" or (bank and term == "high")) and row["sha256"] != normal[tick])):
                raise ValueError("Unmatched lighting, geometry or baseline at " + label)
    if set(rows) != expected:
        raise ValueError("Unexpected shadow terms")


def check_baseline(first, restored, tick):
    from PIL import ImageChops
    # Require exact ground and reference grass through the trial. An extra settling
    # draw can move a display code elsewhere. The restored and normal PNGs must match.
    diff = ImageChops.difference(first.convert("RGB"), restored.convert("RGB"))
    region = (780, 700, 1140, 860) if tick == 2400 else (780, 560, 1140, 820)
    if diff.crop(region).getbbox() or any(peak > 1 for _, peak in diff.getextrema()):
        raise ValueError(f"Changed High baseline at {tick}")
    red, green, blue = diff.split()
    return diff.width * diff.height - ImageChops.lighter(ImageChops.lighter(red, green), blue).histogram()[0]


def grass(image):
    # Same three 24 x 8 patches as the original chase measurement. Linearize display RGB first.
    def linear(x):
        x /= 255
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4

    def mean(y):
        patch = image.crop((875, y, 899, y + 8)).convert("RGB")
        return sum(0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
                   for r, g, b in patch.getdata()) / 192

    lit = (mean(708) + mean(766)) / 2
    shadow = mean(738)
    if not 0 < shadow < lit:
        raise ValueError("Recheck the low-pass grass patches")
    return dict(shadow=shadow, lit=lit, percent=100 * shadow / lit)


def bank_patches(image):
    """Display codes on the Green wing at tick 160. Compare with the held sun-only control."""
    from PIL import ImageStat
    red = image.crop((947, 593, 969, 620)).convert("RGB")
    white = image.crop((1040, 172, 1090, 188)).convert("L")
    return dict(underside_rgb=tuple(round(v) for v in ImageStat.Stat(red).mean),
                white_stddev=round(ImageStat.Stat(white).stddev[0], 2))


def verify_images(folder, full):
    from PIL import Image
    for label, row in sorted(full["shadow_terms"].items()):
        path = folder / (label + ".png")
        if hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]:
            raise ValueError("Changed " + label)
        with Image.open(path) as image:
            if image.size != (1920, 1080) or image.format != "PNG" or image.mode not in ("RGB", "RGBA"):
                raise ValueError("Expected 1080p RGB PNG")
            image.load()
            if label.startswith("2400_"):
                print(label, grass(image))
            elif label.startswith("160_"):
                print(label, bank_patches(image))


def measure(folders, reports):
    from PIL import Image
    full = reports[-1]
    validate_terms(full)
    for folder, report in zip(folders, reports, strict=True):
        with Image.open(folder / "2400.png") as image:
            print(report["arm"], grass(image))
    verify_images(folders[-1], full)
    for tick in (2400, 2744):
        with Image.open(folders[-1] / f"{tick}_high.png") as first, Image.open(folders[-1] / f"{tick}_repeat.png") as restored:
            print(tick, "High repeat drift outside measurement (max 1 code)", check_baseline(first, restored, tick))
        rows = full["shadow_terms"]
        print(tick, "bounds disabled identical to restored High",
              rows[f"{tick}_no_bounds"]["sha256"] == rows[f"{tick}_repeat"]["sha256"])
