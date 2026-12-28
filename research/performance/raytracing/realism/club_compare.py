"""Verify one four-process Club capture before producing optional, blind 60 Hz clips."""
import argparse
import hashlib
import json
from pathlib import Path
import secrets
import shutil
import subprocess

# Position is significant. Each pair must use one editor and its own Off control.
ARMS = {
    "official_off": ("off", "", [0, 0, 0]),
    "aircraft": ("aircraft_shadows", "composite", [16, 0, 0]),
    "patched_off": ("off", "", [0, 0, 0]),
    "full": ("full", "integrated", [16, 4, 1]),
}
SETUP = ("device", "field", "approach", "start", "lighting", "sky", "exposure", "sun", "sequence", "cut")
POSE = ("camera", "fov", "state", "model", "support", "clock")
PAIRS = ((0, 1), (2, 3), (0, 2))


def arguments(report):
    return [arg for arg in report["arguments"] if not arg.startswith("--out=")]


def validate(reports, *, timing=False):
    arms = ("patched_off", "full") if timing else tuple(ARMS)
    if len(reports) != len(arms):
        if timing:
            raise ValueError("Expected patched_off and full")
        raise ValueError("Expected official_off, aircraft, patched_off and full")
    base = reports[0]
    args = arguments(base)
    view, = [arg[7:] for arg in args if arg.startswith("--view=")]
    if (view not in ("pilot", "chase", "closeup") or "--rt=settings" not in args
            or "--aircraft=jensen-das-ugly-stik-60" not in args or not base["device"]
            or not base["sun"] or base["exposure"] <= 0 or base["lighting"]["mode"] != "astronomical"
            or (not timing and base["engine_sha256"] == reports[2]["engine_sha256"])):
        raise ValueError("Expected fixed daylight, one Stik and the correct editors")
    end = 3360 if base["approach"] else 960 if base["start"] == "runway" else 480
    frames = end // 4 + 1
    samples = list(range(0, end + 1, 4 if base["sequence"] else 120))
    if base["approach"] and not base["sequence"]:
        samples = sorted(samples + [2744, 2748])
    if timing:
        samples = []
        if (not base["approach"] or base["field"] != "club_field" or base["start"] != "airborne"
                or base["sequence"] or base["cut"] or not base["source_sha256"]):
            raise ValueError("Expected a timed Club approach with one view and no readbacks")
    for i, arm in enumerate(arms):
        mode, seam, rays = ARMS[arm]
        r = reports[i]
        if (r["arm"] != arm or not r["engine_sha256"] or r["engine_sha256"] != reports[i // 2 * 2]["engine_sha256"]
                or arguments(r) != args or r["backend"]["identity"] != base["backend"]["identity"]
                or any(r[k] != base[k] for k in SETUP) or r["renderer"] != "forward_plus" or r["driver"] != "vulkan"
                or r["viewport"] != [1920, 1080] or not r["msaa4"] or r["scale_3d"] != 1 or r["seed"] != "VQ-RTL"
                or r["quad_azimuth_requested"] or r["field_budget"] or r["hit_data_requested"]):
            raise ValueError(f"{arm}: different setup or editor")
        source = base["source_sha256"] if timing else (base["tape_sha256"] if i else "")
        if (r["rate"] != 240 or r["step_ticks"] != 4 or r["frames"] != frames or len(r["draws"]) != frames
                or r["source_sha256"] != source or r["matched"] != (end + 1 if timing or i else 0)
                or [s["tick"] for s in r["samples"]] != samples):
            raise ValueError(f"{arm}: incomplete flight or wrong tape")
        a = r["admission"]
        if (a["route"] != "settings" or a["effective_mode"] != mode or a["requested"]["ray_tracing"] != mode
                or a["requested"]["ray_tracing_quality"] != "high" or r["full"] != (arm == "full")
                or (seam and (not a["self_test"]["passed"] or a["effective_quality"] != "high"))
                or (not seam and a["reason"] != "off_requested")):
            raise ValueError(f"{arm}: unexpected admission")
        owner = "composite_candidate" if arm == "aircraft" else seam
        if not r["coverage"] or (owner and owner not in r["coverage"].values()):
            raise ValueError(f"{arm}: no aircraft coverage")
        if arm == "full" and (not r["casters"]["whole_field"]["live"] or r["casters"]["admitted_nodes"] <= 0
                              or not r.get("traced_field_caster")):
            raise ValueError("Missing Full field")
        previous = 0
        for j, draw in enumerate(r["draws"]):
            tick = 4 * j
            expected_view = r["cut"] if r["cut"] and tick >= end // 2 else view
            if (draw["tick"] != tick or draw["view"] != expected_view or not abs(draw["clock"] - tick / 240) <= 1e-6
                    or any(draw[k] != base["draws"][j][k] for k in POSE)
                    or (r["approach"] and draw["support"] != (tick >= 2748))):
                raise ValueError(f"{arm}: pose, view or time mismatch at tick {tick}")
            if (draw["seam"] != seam or draw["rays"] != rays or draw["owns_aircraft"] != bool(seam)
                    or draw["active"] != bool(seam) or draw["engine_owner"] != (arm == "full")
                    or (draw["traced_instances"] > 0) != (arm == "full")
                    or (seam and (draw["count"] <= previous or draw["cue"])) or (not seam and draw["count"])):
                raise ValueError(f"{arm}: inactive or wrong shadow owner at tick {tick}")
            previous = draw["count"]
        for sample in r["samples"]:
            draw = r["draws"][sample["tick"] // 4]
            if (sample["transform"] != draw["camera"] or sample["rays"] != rays or sample["flags"] != 0
                    or any(sample[k] != draw[k] for k in ("view", "fov", "state"))):
                raise ValueError(f"{arm}: image metadata disagrees at tick {sample['tick']}")


def verify_files(folder, report):
    def digest(path):
        return hashlib.sha256(path.read_bytes()).hexdigest()

    receipt = json.loads((folder / "receipt.json").read_text())
    if (receipt["engine_exit"] or receipt["stop_reason"] != "completed"
            or receipt["engine_sha256"] != report["engine_sha256"]
            or digest(folder / "flight.orfl") != report["tape_sha256"]):
        raise ValueError(f"{folder}: runner or flight log mismatch")
    if report["samples"]:
        from PIL import Image
    for sample in report["samples"]:
        path = folder / f"{sample['tick']}.png"
        if digest(path) != sample["sha256"]:
            raise ValueError(f"{path}: changed PNG")
        with Image.open(path) as image:
            if image.size != (1920, 1080) or image.mode not in ("RGB", "RGBA") or image.format != "PNG":
                raise ValueError(f"{path}: expected 1080p RGB")
            image.verify()
    return receipt


def clip(folder, samples, output):
    # The files are named by simulation tick, not by frame number. Preserve RGB codes.
    command = ["ffmpeg", "-v", "error", "-n", "-f", "image2pipe", "-framerate", "60", "-c:v", "png",
               "-i", "-", "-an", "-c:v", "libx264rgb", "-threads", "2", "-preset", "veryfast", "-crf", "0", str(output)]
    with subprocess.Popen(command, stdin=subprocess.PIPE) as process:
        for s in samples:
            process.stdin.write((folder / f"{s['tick']}.png").read_bytes())
        process.stdin.close()
        if process.wait():
            raise ValueError(f"Failed to encode {output}")


def blind_clips(root, folders, reports):
    root.mkdir(mode=0o700)
    review = root / "review"
    controls = root / "controls"
    review.mkdir()
    controls.mkdir()
    key = {}
    encoded = {}
    for pair, arms in enumerate(PAIRS, 1):
        order = list(arms)
        secrets.SystemRandom().shuffle(order)
        for label, index in zip("AB", order):
            name = f"{pair}{label}.mkv"
            if index in encoded:
                # Showing the repeated Off clips alongside the effects would reveal both controls.
                shutil.copyfile(encoded[index], controls / name)
            else:
                encoded[index] = review / name
                clip(folders[index], reports[index]["samples"], encoded[index])
            key[name] = reports[index]["arm"]
    (root / "key.json").write_text(json.dumps(key, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", nargs=4, type=Path, help="Directories in order: " + ", ".join(ARMS))
    parser.add_argument("--blind", type=Path, help="Fresh private directory for lossless pairs and a separate answer key")
    args = parser.parse_args()
    reports = [json.loads((folder / "result.json").read_text()) for folder in args.folders]
    validate(reports)
    for folder, report in zip(args.folders, reports):
        verify_files(folder, report)
    for left, right in PAIRS:
        control, candidate = reports[left], reports[right]
        changed = sum(a["sha256"] != b["sha256"] for a, b in zip(control["samples"], candidate["samples"]))
        a, b = control["coverage"], candidate["coverage"]
        owner = {"aircraft": "composite_candidate", "full": "integrated", "patched_off": "raster"}[candidate["arm"]]
        print(control["arm"], candidate["arm"], changed, "different PNGs of", len(control["samples"]))
        print("Caster differences from raster", {k: b.get(k, "absent") for k in a if a[k] == "raster"
              and b.get(k) != owner})
    if args.blind:
        if not reports[0]["sequence"]:
            parser.error("Clips require OPENRC_RT_SEQUENCE=1")
        blind_clips(args.blind, args.folders, reports)


if __name__ == "__main__":
    main()
