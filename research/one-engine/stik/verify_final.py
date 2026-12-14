"""Replay only the pilot commands. Check fixed-step states, wheel events and optional device samples."""
import argparse
import math
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile

from verify import POSE, Session, check_motion, check_pose, require
from verify_runway import RADII, TRAVEL, command

DIGEST = "d57e670cebcf8ba3930b66b4e7fd4907421db05d63a1d20c9f9b5ee480b15e7f"
TOUCH = {"east": (2160, 2163, 2209), "west": (2166, 2163, 2211)}
SAVE = 1920
WIND = struct.Struct("<2d")


def tape(path):
    with path.open("rb") as source:
        commands, states, travel = [], [source.read(POSE.size)], [(0.,)*3]
        wind = [WIND.unpack(source.read(WIND.size))]
        for _ in range(3300):
            commands.append(command(source))
            states.append(source.read(POSE.size))
            travel.append(tuple(max(0., x) for x in TRAVEL.unpack(source.read(TRAVEL.size))))
            wind.append(WIND.unpack(source.read(WIND.size)))
        require(not source.read(1), "unexpected trajectory data")
    return commands, states, travel, wind


def compare(program, profile, commands, states, root):
    with subprocess.Popen([program, profile], text=True, cwd=root, env={}, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE) as child:
        try:
            session = Session(child)
            check_pose(session.initial, states[0], 0)
            for tick, cmd in enumerate(commands, 1):
                check_pose(session.send(cmd), states[tick], tick)
                if tick == SAVE:
                    session.send("save")
            check_pose(session.send("reset"), states[0], 0)
            check_pose(session.send("restore"), states[SAVE], SAVE)
            session.send(commands[SAVE], False, reason="paused")
            session.send("resume")
            for tick in range(SAVE+1, len(states)):
                check_pose(session.send(commands[tick-1]), states[tick], tick)
            child.stdin.close()
            require(child.wait(timeout=5) == 0, "failed final")
        finally:
            if child.poll() is None:
                child.kill()


def view(program, heading, commands, states, travel, wind, root, exact):
    profile = "--final-" + heading
    steps = commands + ["pause", "redraw", "reset"]
    wire = "".join(f"{i} {cmd}\n" for i, cmd in enumerate(steps, 1))
    result = subprocess.run([program, profile, "--view"], input=wire, text=True, capture_output=True,
                            timeout=30, cwd=root, env={}, check=True)
    require(result.stderr == f"profile={profile} weather_v3={DIGEST} epoch_s=0\n3301 accepted 1 1 3301\n", "wrong profile or refusal")
    frames = result.stdout.splitlines(keepends=True)
    require(len(frames) == 3303 and frames[-2] == "STIKR1 3302 1 1 3301 3300\n" and
            frames[-1].split()[6:] == ["reset"] + frames[0].split()[7:33], "wrong hold or reset")
    require(frames[0].split()[33:] == [DIGEST, "0", "240"], "missing weather identity")
    crossings = []
    phase, spin = 0., [0.] * 3
    rates = (0.,) * 3
    for tick, row in enumerate(frames[:-2]):
        items = row.split()
        kind = "step" if tick else "initialize"
        require(items[:7] == f"STIKW1 {tick} 1 1 {tick+1} {tick} {kind}".split()
                and len(items) == (33 if tick else 36) and items[32] == "0", "missing undamaged pose")
        stroke = tuple(map(float, items[27:30]))
        if exact:
            pose = POSE.unpack(states[tick])
            if tick:
                phase = (phase + math.tau*(pose[30]/60.)*(1./240)) % math.tau
                for i, radius in enumerate(RADII):
                    spin[i] = math.fmod(spin[i] - .5*(rates[i]+pose[44+i])*(1./240)/radius, math.tau)
            rates = pose[44:47]
            check_motion(tuple(map(float, items[7:24])), pose, phase, tick)
            require(tuple(map(float, items[30:32])) == wind[tick], f"wrong station wind at {tick}")
            require(tuple(map(float, items[24:27])) == tuple(spin) and stroke == travel[tick],
                    f"wheel rotation or displacement at {tick}")
        active = tuple(x > 0 for x in stroke)
        if not tick or active != previous:
            crossings.append((tick, active))
        previous = active
    events = TOUCH[heading]
    require(crossings == [(t, tuple(t >= first for first in events)) for t in [0, *sorted(events)]],
            f"changed wheel events {crossings}")
    selected = sorted({0, 1054, 1055, SAVE, 3300, *(t-1 for t in events), *events})
    print(heading, "first positive travel by wheel", events, "frames", len(frames))
    return "".join([frames[i] for i in selected] + frames[-2:])


def check_sites(sample, output):
    receipts = [dict(item.split("=") for item in line.split()) for line in output.splitlines()
                if line.startswith("verified=")]
    inputs = sample.splitlines()
    require(len(inputs) == len(receipts), "dropped weather sample")
    for line, row in zip(inputs, receipts):
        fields = line.split()
        if fields[0] != "STIKR1":
            sites = tuple(map(float, fields[7:10]+fields[30:32]))
        require([row[key] for key in ("input", "run", "branch", "operation", "tick")] == fields[1:6] and
                row["weather_v3"] == DIGEST and row["epoch_s"] == "0" and row["hz"] == "240" and
                float(row["weather_s"]) == int(fields[5])*(1./240) and
                tuple(float(row[key]) for key in ("north_m", "east_m", "down_m", "cg_wind_n", "mast_wind_n")) == sites,
                "weather sample separated from pose")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("program", type=Path)
    parser.add_argument("oracle", type=Path)
    parser.add_argument("--viewer", type=Path)
    parser.add_argument("--commands-only", action="store_true", help="foreign tape, no platform parity claim")
    args = parser.parse_args()
    if args.commands_only:
        require(args.viewer, "expected a device for a foreign command tape")
    here = Path(__file__).resolve().parent
    require((here/"final.inc").read_bytes() == (args.oracle/"final.inc").read_bytes(), "regenerate final.inc")
    with tempfile.TemporaryDirectory() as root:
        for heading in TOUCH:
            commands, states, travel, wind = tape(args.oracle/f"final-{heading}.bin")
            if not args.commands_only:
                compare(args.program.resolve(), "--final-"+heading, commands, states, root)
            sample = view(args.program.resolve(), heading, commands, states, travel, wind, root, not args.commands_only)
            if args.viewer:
                env = dict(os.environ, MTL_DEBUG_LAYER="1")
                run = subprocess.run([args.viewer.resolve(), here.parents[2]/"native/assets/stik.asset",
                                      "flight-low-north"], input=sample, env=env, text=True, timeout=90,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                print(run.stdout)
                require(run.returncode == 0 and "PASS 13 submissions" in run.stdout and
                        not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", run.stdout),
                        "failed final view")
                if "offscreen" in run.stdout:
                    require("Metal API Validation Enabled" in run.stdout, "missing Metal validation")
                check_sites(sample, run.stdout)
    print("PASS", "command playback only" if args.commands_only else "6600 exact steps and 2760 restored steps")


if __name__ == "__main__":
    main()
