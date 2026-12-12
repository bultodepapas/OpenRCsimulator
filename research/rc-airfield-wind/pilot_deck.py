#!/usr/bin/env python3
"""Prepare masked Stik finals, then launch one flight at a time with normal cues and ORFL recording."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import random
import subprocess

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
SCENARIOS = APP / "data/scenarios"
CONDITIONS = ("no wind", "steady crosswind profile", "traveling band", "turbulent gusts")
# First row of a balanced Latin square for four conditions; cyclic shifts give all rows.
ORDER = (0, 1, 3, 2)


def weather(condition, seed, epoch):
    filename = ("gusty_crosswind_final_v1.json" if condition == 3 else
                "traveling_crosswind_final_v1.json")
    config = json.loads((SCENARIOS / filename).read_text())
    spatial = config["spatial_wind"]
    spatial["identity"].update(seed_u32=seed, epoch_offset_s=epoch)
    if condition in (0, 1):
        spatial.pop("traveling_band")
        spatial["format"] = "openrc-spatial-wind v1"
    if condition == 0:
        spatial["profile"].update(reference_speed_mps=0.0, free_air_wind_ned_mps=[0.0, 0.0, 0.0])
    return config


def prepare(directory, participant, seed):
    # Reserve this directory once. Never overwrite recordings, ratings or an operator key.
    directory.mkdir(parents=True, exist_ok=False)
    rng = random.Random(seed)
    key = []
    ratings = []
    for block in range(2):
        east = (participant // 4 + block) % 2 == 0
        row = (participant + 2 * block) % 4
        block_seed = rng.randint(1, 2**32 - 1)
        epoch = rng.uniform(0.0, 1.0) + 2.0 * block
        order = [(row + column) % 4 for column in ORDER]
        challenge = 2 + (participant + block) % 2
        # Four balanced first exposures, then a masked repeat and transfer trial of one challenge.
        for position, condition in enumerate([*order, challenge, challenge]):
            trial = 1 + 6 * block + position
            realization_seed = block_seed
            purpose = "first"
            config = weather(condition, block_seed, epoch)
            if position == 4:
                purpose = "repeat"
            elif position == 5:
                purpose = "transfer"
                realization_seed = (block_seed + rng.randrange(1, 2**32 - 1) - 1) % (2**32 - 1) + 1
                config = weather(condition, realization_seed, epoch)
                if condition == 2:
                    # A pure band's seed has no effect. Move its actual leading edge by 24–40 m.
                    band = config["spatial_wind"]["traveling_band"]
                    band["origin_normal_m"] += rng.choice((-1, 1)) * rng.uniform(24.0, 40.0)
            raw = (json.dumps(config, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()
            (directory / f"trial-{trial:02}.json").write_bytes(raw)
            direction = "east" if east else "west"
            key.append(dict(trial=trial, direction=direction, condition=CONDITIONS[condition],
                            purpose=purpose, seed=realization_seed, epoch_s=epoch, weather_sha256=hashlib.sha256(raw).hexdigest()))
            ratings.append(dict(trial=trial, direction=direction, outcome="", workload_0_to_10="",
                                realism_0_to_10="", perceived_wind="", cue_or_control_comment=""))
    for name, rows in (("operator-key.csv", key), ("pilot-ratings.csv", ratings)):
        with (directory / name).open("x", newline="", encoding="utf-8") as out:
            writer = csv.DictWriter(out, fieldnames=rows[0].keys())
            writer.writeheader()
            writer.writerows(rows)


def fly(directory, trial, godot):
    with (directory / "operator-key.csv").open(newline="", encoding="utf-8") as handle:
        row = next(r for r in csv.DictReader(handle) if int(r["trial"]) == trial)
    config = (directory / f"trial-{trial:02}.json").resolve()
    if hashlib.sha256(config.read_bytes()).hexdigest() != row["weather_sha256"]:
        raise ValueError("trial weather changed since the deck was prepared")
    recording = config.with_suffix(".orfl")
    if recording.exists():
        raise FileExistsError(f"recording already exists: {recording}")
    command = [str(godot.resolve()), "--path", str(APP), "--", "--approach=" + row["direction"],
               "--weather-file=" + str(config), "--flight-log=" + str(recording)]
    return subprocess.run(command).returncode


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    build = actions.add_parser("prepare", help="create twelve masked trials in a new directory")
    build.add_argument("directory", type=Path)
    build.add_argument("--participant", type=int, required=True, help="zero-based enrollment number")
    build.add_argument("--seed", type=int, required=True, help="new reproducible seed for this pilot")
    launch = actions.add_parser("fly", help="launch one masked approach and record the accepted controls")
    launch.add_argument("directory", type=Path)
    launch.add_argument("--trial", type=int, choices=range(1, 13), required=True)
    launch.add_argument("--godot", type=Path, required=True)
    args = parser.parse_args()
    if args.action == "prepare":
        if args.participant < 0:
            parser.error("participant must be nonnegative")
        prepare(args.directory, args.participant, args.seed)
    else:
        raise SystemExit(fly(args.directory, args.trial, args.godot))
