"""Verify matched Club captures before producing optional, blind 60 Hz clips."""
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
PILOT_WINDOWS = (range(1800, 2040, 4), range(2628, 2868, 4))
ROTOR_RASTER = ("propeller/engine_drive_front", "propeller/engine_drive_rear", "propeller/propeller_hub")
LIGHT_TRIALS = tuple(f"{fill}_{mode}" for fill in ("flat", "directional") for mode in ("off", "high", "half"))
LIGHT_TICKS = [t for center in (1920, 2400, 2748) for t in range(center - 32, center + 33, 4)]
BANK_TICKS = [0, 60, 120, 156, 160, 164, 196, 220, 240, 280, 320, 360, 420, 480]
PROFILE = dict(samples=16, ambient_samples=4, specular_samples=1, ambient_range_m=5,
               world_casters=True, trace_lights=True, caster_scene="engine",
               trace_whole_field=True, vegetation_reach_m=300)
FULL = dict(ambient_samples=4, ambient_range=5, ambient_strength=1, specular_samples=1,
            specular_range=2.5, specular_max_roughness=0.25, specular_strength=1, specular_hit_color=True)
OFF = dict(ambient_samples=0, specular_samples=0, light_count=0, lights_matched=0, tlas_instances=0)


def arguments(report):
    return [arg for arg in report["arguments"] if not arg.startswith("--out=")]


def expected_terms(full, strength=1):
    terms = dict(enabled=full, active=full, engine_scene=full, engine_shadow_ownership=full,
                 debug_flags=0, pending_builds=0, frame_index=0, **(FULL if full else OFF))
    if full:
        terms["ambient_strength"] = strength
    return terms


def validate(reports, *, timing=False, light=False, moving_high=None):
    arms = ("patched_off", "full") if timing else tuple(ARMS)
    if light:
        arms = ("patched_off", "full", "full") * (1 if timing else 2)
        if len(reports) != len(arms):
            raise ValueError("Expected timed Off, High and half" if timing else "Expected the six lighting trials")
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
            or (not timing and not light and base["engine_sha256"] == reports[2]["engine_sha256"])):
        raise ValueError("Expected fixed daylight, one Stik and the correct editors")
    end = 3360 if base["approach"] else 960 if base["start"] == "runway" else 480
    frames = end // 4 + 1
    samples = list(range(0, end + 1, 4 if base["sequence"] else 120))
    if base["approach"] and not base["sequence"]:
        samples = sorted(samples + [2744, 2748])
    review = base.get("shadow_review", False)
    bank = light and base["field"] == "green_paradise"
    if light and base["lighting"].get("local_seconds") != (28800 if bank else 43200):
        raise ValueError("Unexpected lighting clock")
    if bank:
        if (review or timing or base["approach"] or base["start"] != "airborne" or view != "closeup"
                or base["sequence"] or base["cut"] or not base["tape_sha256"]
                or not {"--alt=4", "--landscape=green_paradise", "--time-of-day=08:00", "--weather=calm"} <= set(args)):
            raise ValueError("Expected a dedicated Green bank comparison")
        samples = BANK_TICKS
    elif review or light:
        if ((timing and review) or not base["approach"] or base["field"] != "club_field" or base["start"] != "airborne"
                or base["sequence"] or base["cut"] or view not in ("pilot", "chase")
                or "--time-of-day=12:00" not in args or "--weather=calm" not in args):
            raise ValueError("Expected a dedicated noon shadow review")
        if light:
            if review or view != "pilot" or not base["tape_sha256"]:
                raise ValueError("Expected a dedicated noon lighting comparison")
            samples = LIGHT_TICKS
        elif view == "pilot":
            samples = [tick for window in PILOT_WINDOWS for tick in window]
    # The ambient timing sequence records a fresh Off tape. Ordinary C.2 pairs
    # both replay a separate pilot control.
    replay_all = timing and not light
    if timing:
        samples = []
        if (not base["approach"] or base["field"] != "club_field" or base["start"] != "airborne"
                or base["sequence"] or base["cut"] or (replay_all and not base["source_sha256"])):
            raise ValueError("Expected a timed Club approach with one view and no readbacks")
    for i, arm in enumerate(arms):
        mode, seam, rays = ARMS[arm]
        r = reports[i]
        if r.get("light_trial", "") != (LIGHT_TRIALS[i] if light else ""):
            raise ValueError("Wrong lighting trial")
        if light:
            held = bank and i == 1 and moving_high is not None
            if r.get("holds") or ("shadow_terms" in r) != held:
                raise ValueError("Keep held lighting diagnostics separate from the moving comparison")
            full = arm == "full"
            directional = LIGHT_TRIALS[i].startswith("directional_")
            high = moving_high if moving_high is not None else reports[1]
            control = high if full else base
            if (r["directional_fill"] is not directional or not r["sky_reflections"]
                    or r["coverage"] != control["coverage"]
                    or (full and r["admission"]["profile"] != PROFILE)):
                raise ValueError("Wrong fill, coverage or High profile")
            terms = expected_terms(full, 0.5 if LIGHT_TRIALS[i].endswith("_half") else 1)
            terms.update(light_count=0, lights_matched=0)
        if r.get("shadow_review", False) is not review:
            raise ValueError("Mixed shadow review and ordinary flight")
        editor = base if light else reports[i // 2 * 2]
        if (r["arm"] != arm or not r["engine_sha256"] or r["engine_sha256"] != editor["engine_sha256"]
                or arguments(r) != args or r["backend"]["identity"] != base["backend"]["identity"]
                or any(r[k] != base[k] for k in SETUP) or r["renderer"] != "forward_plus" or r["driver"] != "vulkan"
                or r["viewport"] != [1920, 1080] or not r["msaa4"] or r["scale_3d"] != 1 or r["seed"] != "VQ-RTL"
                or r["quad_azimuth_requested"] or r["field_budget"] or r["hit_data_requested"]):
            raise ValueError(f"{arm}: different setup or editor")
        source = base["source_sha256"] if replay_all else (base["tape_sha256"] if i else "")
        if (r["rate"] != 240 or r["step_ticks"] != 4 or r["frames"] != frames or len(r["draws"]) != frames
                or r["source_sha256"] != source or r["matched"] != (end + 1 if replay_all or i else 0)
                or [s["tick"] for s in r["samples"]] != samples):
            raise ValueError(f"{arm}: incomplete flight or wrong tape")
        a = r["admission"]
        fallback = review and view == "chase" and arm == "aircraft"
        if (a["route"] != "settings" or a["effective_mode"] != mode
                or a["requested"]["ray_tracing"] != ("full" if fallback else mode)
                or (fallback and "scene_queries_unavailable" not in a["notes"])
                or a["requested"]["ray_tracing_quality"] != "high" or r["full"] != (arm == "full")
                or (seam and (not a["self_test"]["passed"] or a["effective_quality"] != "high"))
                or (not seam and a["reason"] != "off_requested")):
            raise ValueError(f"{arm}: unexpected admission")
        owner = "composite_candidate" if arm == "aircraft" else seam
        if not r["coverage"] or (owner and owner not in r["coverage"].values()):
            raise ValueError(f"{arm}: no aircraft coverage")
        if review and any(r["coverage"].get(key) != "raster" for key in ROTOR_RASTER):
            raise ValueError(f"{arm}: lost rotor raster fallback")
        if review and arm == "aircraft":
            memory = a["memory"]
            if (memory["status"] != "unknown" or memory["vram_mib"] or memory["reserve_mib"] != 32
                    or memory["local_allocations_mib"] or memory["required_mib"]):
                raise ValueError("Expected unknown memory on the pinned official editor")
        if review and arm == "full":
            memory = a["memory"]
            if (memory["status"] != "within_budget" or memory["vram_mib"] <= 0
                    or memory["local_allocations_mib"] <= 0 or memory["reserve_mib"] != 256
                    or memory["required_mib"] != memory["local_allocations_mib"] + 256):
                raise ValueError("Unconfirmed Full High memory allowance")
        if arm == "full":
            field = r["casters"]
            bare = r.get("receiver_only", False)
            if (not field["whole_field"]["live"] or field.get("error") or field.get("dropped") or (bank and not bare)
                    or (bare and (r["field"] != "green_paradise" or field["admitted_nodes"] or r.get("traced_field_caster")))
                    or (not bare and (field["admitted_nodes"] <= 0 or not r.get("traced_field_caster")))):
                raise ValueError("Missing Full field")
        previous = 0
        for j, draw in enumerate(r["draws"]):
            tick = 4 * j
            expected_view = r["cut"] if r["cut"] and tick >= end // 2 else view
            if bank:
                expected_view = "closeup" if tick < 128 else "orbit"
                if (draw["support"] or draw["bank_deg"] != base["draws"][j]["bank_deg"]
                        or (tick == 160 and not 5 <= abs(draw["bank_deg"]) < 90)):
                    raise ValueError(f"{arm}: missing or mismatched airborne bank at tick {tick}")
            if light:
                # The held replay inserts four draws per term for eight terms.
                step = 33 if held and tick == 160 else 1
                if full and tick and draw["count"] - previous != step:
                    raise ValueError(f"{LIGHT_TRIALS[i]}: unexpected draw count at tick {tick}")
                if not timing and 2100 <= tick < 2544:
                    expected_view = "closeup"
                reference = control["draws"][j]
                if (any(draw["terms"][k] != v for k, v in terms.items())
                        or draw["traced_instances"] != reference["traced_instances"]
                        or draw["terms"]["tlas_instances"] != reference["terms"]["tlas_instances"]
                        or (full and draw["terms"]["tlas_instances"] <= 0)):
                    raise ValueError(f"{LIGHT_TRIALS[i]}: wrong lighting at tick {tick}")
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


def check_bank_terms(folder, reports):
    from club_shadow_review import validate_terms, verify_images

    held = json.loads((folder / "result.json").read_text())
    if reports[0]["field"] != "green_paradise" or "shadow_terms" not in held:
        raise ValueError("Expected a separate Green bank diagnostic")
    # Replay the same input and views. Only the extra diagnostic draws may differ.
    validate([reports[0], held, *reports[2:]], light=True, moving_high=reports[1])
    verify_files(folder, held)
    if held["samples"] != reports[1]["samples"]:
        raise ValueError("Held replay changed the moving High baseline")
    validate_terms(held, bank=True)
    verify_images(folder, held)
    print("Green bank matched all High frames and restored tick 160 after lighting isolation")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--light", action="store_true", help="Use " + ", ".join(LIGHT_TRIALS))
    parser.add_argument("--bank-terms", type=Path, help="Separate held flat_high replay for Green --light")
    parser.add_argument("folders", nargs="+", type=Path, help="Directories in order: " + ", ".join(ARMS))
    parser.add_argument("--blind", type=Path, help="Fresh private directory for lossless pairs and a separate answer key")
    args = parser.parse_args()
    reports = [json.loads((folder / "result.json").read_text()) for folder in args.folders]
    if args.light and args.blind:
        parser.error("Use the four-arm pilot comparison for blind clips")
    if args.bank_terms and not args.light:
        parser.error("--bank-terms requires --light")
    validate(reports, light=args.light)
    for folder, report in zip(args.folders, reports):
        verify_files(folder, report)
    if args.light:
        if args.bank_terms:
            check_bank_terms(args.bank_terms, reports)
        for left, right in ((0, 1), (1, 2), (3, 4), (4, 5), (0, 3), (1, 4), (2, 5)):
            changed = sum(a["sha256"] != b["sha256"] for a, b in zip(reports[left]["samples"], reports[right]["samples"]))
            print(LIGHT_TRIALS[left], LIGHT_TRIALS[right], changed, "different PNGs of", len(reports[left]["samples"]))
        return
    if reports[0].get("shadow_review") and "--view=chase" in arguments(reports[0]):
        from club_shadow_review import measure
        measure(args.folders, reports)
    for left, right in PAIRS:
        control, candidate = reports[left], reports[right]
        changed = sum(a["sha256"] != b["sha256"] for a, b in zip(control["samples"], candidate["samples"]))
        a, b = control["coverage"], candidate["coverage"]
        owner = {"aircraft": "composite_candidate", "full": "integrated", "patched_off": "raster"}[candidate["arm"]]
        print(control["arm"], candidate["arm"], changed, "different PNGs of", len(control["samples"]))
        print("Caster differences from raster", {k: b.get(k, "absent") for k in a if a[k] == "raster"
              and b.get(k) != owner})
    if args.blind:
        if not reports[0]["sequence"] and not (reports[0].get("shadow_review") and "--view=pilot" in arguments(reports[0])):
            parser.error("Clips require a complete sequence or both pilot shadow review windows")
        blind_clips(args.blind, args.folders, reports)


if __name__ == "__main__":
    main()
