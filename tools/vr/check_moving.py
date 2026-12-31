"""Check the 100 m pilot-camera roll against simultaneous simulated VR views."""

import argparse
from collections import defaultdict
import csv
from hashlib import sha256
from io import BytesIO
import json
import math
from pathlib import Path
import re
from statistics import median

from tools.vr import check_stereo
from tools.vr.check_visibility import MIN_DELTA, footprint, mask, project


CROP = (320, 192)
FRAMES = 60
STRONG_DELTA = 64
VIEWS = ("desktop", "left", "right")
GROUPS = {
    "no-wing-": ["wing_frame_left", "wing_frame_right"],
    "no-tail-": ["stab", "elevator_hinge", "fin", "ventral_fin", "rudder_hinge"],
}


def verify(folder, baseline=None, *, report=None):
    from PIL import Image

    check_stereo.verify(folder, lean=True)
    log, = folder.glob("check/*/engine.log")
    xr, text = check_stereo.diagnostics(log)
    if xr["world_scale"] != 1 or text.splitlines().count("VR_PROBE moving complete tick=0 frames=60") != 1:
        raise ValueError("Expected a complete true-scale roll at tick zero")
    start, = re.findall(r"^VR_PROBE roll origin=\((\d+), (\d+)\) desktop=\(1920, 1080\) span=([\d.]+)$", text, re.M)
    origin = tuple(map(int, start[:2]))
    right = re.findall(r"^VR_PROBE roll right_origin=(.+)$", text, re.M)
    right_origin = origin
    if right:
        match = re.fullmatch(r"\((\d+), (\d+)\)", right[0])
        if len(right) != 1 or not match:
            raise ValueError("Invalid right eye crop")
        right_origin = tuple(map(int, match.groups()))
    origins = (origin, right_origin)
    size = tuple(map(int, xr["eye_size"]))
    if any(a + b > c for corner in origins for a, b, c in zip(corner, CROP, size)):
        raise ValueError("Invalid eye crop")
    frames = re.findall(r"^VR_PROBE roll frame=(\d+) range=([\d.]+) fov=([\d.]+)$", text, re.M)
    if [int(f[0]) for f in frames] != list(range(FRAMES)):
        raise ValueError("Expected 60 ordered samples")
    # Default constant auto-zoom holds 30 face-on pixels at reference height.
    expected = math.degrees(2 * math.atan(float(start[2]) * 1080 / (2 * 100 * 30)))
    for _, distance, fov in frames:
        if abs(float(distance) - 100) > .001 or abs(float(fov) - expected) > .01:
            raise ValueError("Unexpected range or pilot zoom")

    original, = (folder / "profile").rglob("vr-*-0.png")
    pid = original.name.split("-")[1]
    sources = {}
    captures = re.findall(r"^VR_PROBE ([\w-]+)_eye=(\d+) size=\((\d+), (\d+)\) file=(.+)$", text, re.M)

    finishes = ["factory"]
    provenance = {}
    pairs = re.findall(r"^VR_PROBE paint (.+)$", text, re.M)
    if pairs or any(r[0].startswith("honeybee-") for r in captures):
        pattern = r"pair=factory,honeybee tier=(low|medium|high) manifest=([a-f0-9]{64})"
        match = re.fullmatch(pattern, pairs[0]) if len(pairs) == 1 else None
        if not match:
            raise ValueError("Missing or ambiguous paint comparison identity")
        finishes.append("honeybee")
        provenance = dict(tier=match[1], model_manifest_sha256=match[2])

    silhouettes = re.findall(r"^VR_PROBE silhouette (.+)$", text, re.M)
    if silhouettes or any(tag.startswith(tuple(GROUPS)) for tag, *_ in captures):
        pattern = r"factory manifest=([a-f0-9]{64}) groups=(.+)"
        match = re.fullmatch(pattern, silhouettes[0]) if len(silhouettes) == 1 else None
        if pairs or not match or json.loads(match[2]) != GROUPS:
            raise ValueError("Expected one factory wing and tail comparison")
        provenance = dict(model_manifest_sha256=match[1], groups=GROUPS, silhouette_maps=[],
                          msaa=verify_msaa(text, captures))

    records = defaultdict(list)
    for record in captures:
        records[record[0], int(record[1])].append(record)

    def load(tag, eye=0, prefix=""):
        camera_tag = tag
        tag = prefix + tag
        path = original.with_name(f"{tag}-{pid}-{eye}.png")
        if len(records[tag, eye]) != 1:
            raise ValueError(f"Missing or duplicated capture for {path.name}")
        record, = records[tag, eye]
        shape = (1920, 1080) if camera_tag.startswith(("empty-", "pilot-")) else size
        if Path(record[4].replace("\\", "/")).name != path.name or tuple(map(int, record[2:4])) != shape:
            raise ValueError(f"Wrong source for {path.name}")
        data = path.read_bytes()
        sources[path.name] = sha256(data).hexdigest()
        with Image.open(BytesIO(data)) as im:
            if im.format != "PNG" or im.size != CROP:
                raise ValueError(f"Invalid crop for {path.name}")
            return im.convert("RGB")

    before = [load("arc-before", eye) for eye in range(2)]
    after = [load("arc-after", eye) for eye in range(2)]
    rows = []
    seen = set()
    for i in range(FRAMES):
        pose = dict(azimuth=3 + 12 * i / (FRAMES - 1), elevation=2.3)
        for view in VIEWS:
            if view == "desktop":
                background = control = load(f"empty-{i:02}")
                tag, eye = f"pilot-{i:02}", 0
                center = (160, 96)
            else:
                eye = int(view == "right")
                background, control = before[eye], after[eye]
                tag = f"arc-{i:02}"
                pixel = project(xr, eye, pose, 100)
                center = tuple(p - offset for p, offset in zip(pixel, origins[eye]))
            for finish in finishes:
                frame = load(tag, eye, "" if finish == "factory" else "honeybee-")
                digest = sha256(frame.tobytes()).digest()
                if digest in seen:
                    raise ValueError(f"Repeated frame at {finish} {view} {i}")
                seen.add(digest)
                try:
                    sample = footprint(background, control, frame, center, 32)
                    if silhouettes:
                        points = {}
                        for part in ("wing", "tail"):
                            omitted = load(tag, eye, f"no-{part}-")
                            counts, points[part] = component(background, frame, omitted, center)
                            sample.update({f"{part}_{k}": v for k, v in counts.items()})
                        provenance["silhouette_maps"].append(points)
                    if len(finishes) > 1:
                        sample["strong_px"] = contrast(background, frame, sample["changed_px"])
                except ValueError as error:
                    raise ValueError(f"{finish} {view} frame {i}: {error}") from error
                rows.append(dict(frame=i, view=view, paint=finish, bank_deg=i * 360 // FRAMES, **pose, **sample))
    if silhouettes:
        provenance["silhouette_summary"] = summarize_components(rows)
    if len(finishes) > 1:
        provenance["strong_delta"] = STRONG_DELTA
        provenance["paired_counts"] = compare_counts(rows)
    result = dict(fps=30, range_m=100, eye_size=size, eye_origin=origin, right_eye_origin=right_origin,
                  desktop_fov_deg=float(frames[0][2]),
                  min_delta=MIN_DELTA, samples=rows, sources=sources, finishes=finishes, **provenance)
    if baseline is not None:
        original = verify(baseline)
        result["msaa_comparison"] = compare_msaa(baseline, original, folder, result)
        for row, reference in zip(rows, original["samples"], strict=True):
            for part in ("wing", "tail"):
                row[f"default_{part}_silhouette_px"] = reference[f"{part}_silhouette_px"]
    if report is not None:
        write_report(folder, report, result, paired=baseline is not None)
        if baseline is not None:
            write_report(baseline, report / "default", original, paired=True)
    return result


def compare_msaa(baseline, original, folder, trial):
    """Pair verified poses only when the same probe made both rolls."""
    if (original.get("msaa", {}).get("requested") != "default" or "msaa" not in trial
            or trial["msaa"]["original"] != original["msaa"]["active"]
            or trial["msaa"]["active"] == original["msaa"]["active"]):
        raise ValueError("Expected a default silhouette baseline and a different MSAA trial")

    def identity(root, data):
        inputs = json.loads((root / "inputs.json").read_text(encoding="utf-8"))
        if not re.fullmatch("[a-f0-9]{64}", inputs.get("pack", "")):
            raise ValueError("Missing pack identity")
        log, = root.glob("check/*/engine.log")
        xr, text = check_stereo.diagnostics(log)
        return inputs, xr, data["model_manifest_sha256"], re.findall(r"^VR_PROBE roll .+$", text, re.M)

    if identity(baseline, original) != identity(folder, trial):
        raise ValueError("Different input files, renderer or camera settings")
    counts = []
    for view in VIEWS:
        for part in ("wing", "tail"):
            key = part + "_silhouette_px"
            deltas = [b[key] - a[key] for a, b in zip(original["samples"], trial["samples"], strict=True)
                      if a["view"] == view]
            counts.append(dict(view=view, part=part, more=sum(d > 0 for d in deltas),
                               same=deltas.count(0), fewer=sum(d < 0 for d in deltas)))
    return counts


def verify_msaa(text, captures):
    """Require every colour buffer to match the trial, including the restored lean."""
    pattern = r"^VR_PROBE silhouette_msaa original=([1248]) requested=(default|[248]) active=([1248])$"
    (original, requested, active), = re.findall(pattern, text, re.M)
    if active != (original if requested == "default" else requested):
        raise ValueError("Wrong silhouette MSAA setting")
    expected = {tag: (original if tag == "lean" else active) for tag, *_ in captures}
    expected["vr"] = original
    measured = re.findall(r"^VR_PROBE target tag=([\w-]+) samples=([1248])$", text, re.M)
    if len(expected) != len(measured) or dict(measured) != expected:
        raise ValueError("Incomplete or mismatched colour target sample counts")
    return dict(original=int(original), requested=requested, active=int(active))


def component(background, intact, omitted, center):
    """Separate a paint or occlusion change from losing a pixel to the background."""
    from PIL import ImageChops

    x, y = center
    window = (x - 32, y - 32, x + 32, y + 32)
    visible = mask(background, intact)
    remains = mask(background, omitted)
    changed = mask(intact, omitted)
    for layer in (visible, remains, changed):
        if layer.histogram()[255] != layer.crop(window).histogram()[255]:
            raise ValueError("Silhouette change outside the aircraft window")
    if not remains.getbbox():
        raise ValueError("Hiding a part removed the entire aircraft")
    # Exclude overlap with the fuselage and sub-threshold rounding differences.
    lost = ImageChops.darker(changed, ImageChops.subtract(visible, remains))
    # Row-major indices in the original crop let the viewer highlight exactly
    # what was counted, without repeating threshold arithmetic in the browser.
    pixels = [i for i, value in enumerate(lost.tobytes()) if value]
    return dict(changed_px=changed.histogram()[255], silhouette_px=len(pixels)), pixels


def summarize_components(samples):
    summary = []
    for view in VIEWS:
        rows = [row for row in samples if row["view"] == view]
        for part in ("wing", "tail"):
            if not any(row[f"{part}_changed_px"] for row in rows):
                raise ValueError(f"No {part} change in the entire {view} sequence")
            counts = [row[f"{part}_silhouette_px"] for row in rows]
            summary.append(dict(view=view, part=part, minimum=min(counts), median=median(counts),
                                maximum=max(counts), zero=counts.count(0), one=counts.count(1)))
    return summary


def contrast(background, frame, aircraft_pixels):
    """Count stronger differences with the 64-code threshold from CAM-22."""
    from PIL import ImageChops

    r, g, b = ImageChops.difference(frame, background).split()
    counts = ImageChops.lighter(ImageChops.lighter(r, g), b).histogram()
    if sum(counts[MIN_DELTA:]) != aircraft_pixels:
        raise ValueError("Change outside the aircraft window")
    return sum(counts[STRONG_DELTA:])


def compare_counts(samples):
    """Compare identical poses separately for each camera, without pooling eyes."""
    result = []
    for view in VIEWS:
        rows = [r for r in samples if r["view"] == view]
        for key in ("changed_px", "strong_px"):
            factory = [r[key] for r in rows if r["paint"] == "factory"]
            honeybee = [r[key] for r in rows if r["paint"] == "honeybee"]
            deltas = [h - f for f, h in zip(factory, honeybee, strict=True)]
            result.append(dict(view=view, metric=key, factory_median=median(factory),
                               honeybee_median=median(honeybee), more=sum(d > 0 for d in deltas),
                               same=deltas.count(0), fewer=sum(d < 0 for d in deltas)))
    return result


def orientation_cases(data, pid, *, moving=False):
    """Use intact factory captures. Score a clip by its final pose."""
    cases = []
    for view in VIEWS:
        rows = [r for r in data["samples"] if r["view"] == view]
        tag = "pilot" if view == "desktop" else "arc"
        names = [f"{tag}-{row['frame']:02}-{pid}-{int(view == 'right')}.png" for row in rows]
        # Split the roll without crossing the jump back to frame zero.
        ends = range(9, FRAMES, 10) if moving else (0, 1, 29, 30, 31, 59)
        for end in ends:
            angle = rows[end]["bank_deg"]
            # One fixed window per clip preserves the movement in each eye.
            center = rows[end - 5 if moving else end]["center_px"]
            case = dict(image=names[end], view=view, center=center, bank=angle,
                        answer="inverted" if 90 < angle < 270 else "upright")
            if moving:
                case["frames"] = names[end - 9:end + 1]
            cases.append(case)
    return cases


def write_report(folder, out, data, *, paired=False):
    """Copy only verified crops. The viewer works from disk without a web server."""
    out.mkdir()
    original, = (folder / "profile").rglob("vr-*-0.png")
    pid = original.name.split("-")[1]
    for name, digest in data["sources"].items():
        raw = original.with_name(name).read_bytes()
        if sha256(raw).hexdigest() != digest:
            raise ValueError(f"Changed after verification: {name}")
        (out / name).write_bytes(raw)
    (out / "measurements.json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    with (out / "measurements.csv").open("w", newline="", encoding="utf-8") as output:
        writer = csv.DictWriter(output, fieldnames=list(data["samples"][0]))
        writer.writeheader()
        writer.writerows(data["samples"])
    template = Path(__file__).with_name("moving.html").read_text(encoding="utf-8")
    viewer = template.replace("CAPTURE_PID", pid).replace("SAMPLE_DATA", json.dumps(data["samples"]))
    viewer = viewer.replace("PAIRED_COUNTS", json.dumps(data.get("paired_counts", [])))
    viewer = viewer.replace("SILHOUETTE_SUMMARY", json.dumps(data.get("silhouette_summary", [])))
    viewer = viewer.replace("SILHOUETTE_MAPS", json.dumps(data.get("silhouette_maps", [])))
    viewer = viewer.replace("ACTIVE_SAMPLES", str(data.get("msaa", {}).get("active", 0)))
    viewer = viewer.replace("DEFAULT_SAMPLES", str(data.get("msaa", {}).get("original", 0)))
    viewer = viewer.replace("MSAA_COMPARISON", json.dumps(data.get("msaa_comparison", [])))
    viewer = viewer.replace("PAIRED_ROLL", json.dumps(paired))
    if "silhouette_maps" in data:
        exercise = Path(__file__).with_name("orientation.html").read_text(encoding="utf-8")
        exercise = exercise.replace("ACTIVE_SAMPLES", str(data["msaa"]["active"]))
        for page, moving in (("orientation.html", False), ("motion.html", True)):
            cases = orientation_cases(data, pid, moving=moving)
            (out / page).write_text(exercise.replace("TRIAL_CASES", json.dumps(cases)), encoding="utf-8")
    (out / "index.html").write_text(viewer, encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--baseline", type=Path, help="Default silhouette run to compare with an MSAA trial")
    parser.add_argument("--report", type=Path, help="New directory for the local comparison")
    args = parser.parse_args()
    try:
        result = verify(args.folder, args.baseline, report=args.report)
        for row in result.get("silhouette_summary", []):
            print(f"{row['view']} {row['part']}: median {row['median']} silhouette pixels, "
                  f"{row['zero']} poses with none, {row['one']} with one")
        for row in result.get("msaa_comparison", []):
            print(f"{row['view']} {row['part']} vs default: {row['more']} more, "
                  f"{row['same']} equal, {row['fewer']} fewer")
        for name in VIEWS:
            for finish in result["finishes"]:
                rows = [r for r in result["samples"] if r["view"] == name and r["paint"] == finish]
                counts = [r["changed_px"] for r in rows]
                print(f"{name} {finish}: {len(counts)} frames, changed pixels {min(counts)}–{max(counts)}, "
                      f"median {median(counts)}")
    except (OSError, ValueError, KeyError, TypeError, IndexError) as exc:
        parser.error(str(exc))
