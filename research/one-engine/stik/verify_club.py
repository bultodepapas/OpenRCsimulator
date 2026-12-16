"""Compare a Club command tape against the installed standalone producer."""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

from verify import AXES, POSE, check_motion, check_pose, require
from verify_final import compare
from verify_runway import RADII, TRAVEL, command


def load(path):
    size, remainder = divmod(path.stat().st_size - POSE.size - TRAVEL.size,
                             AXES.size + POSE.size + TRAVEL.size)
    require(1920 < size <= 60000 and not remainder, "incomplete Club records")
    commands, states, travel = [], [], []
    with path.open("rb") as source:
        for tick in range(size + 1):
            if tick:
                commands.append(command(source))
            states.append(source.read(POSE.size))
            stroke = TRAVEL.unpack(source.read(TRAVEL.size))
            require(all(map(math.isfinite, stroke)), "invalid wheel reference")
            travel.append(tuple(max(0., x) for x in stroke))
        require(not source.read(1), "trailing Club data")
    return commands, states, travel


def check_session(program, root, commands, states, exact):
    actual = []
    peak_distance = peak_chord = 0.

    def check(record, expected, tick):
        nonlocal peak_distance, peak_chord
        if tick < len(actual):
            # Restoration must replay exactly even when comparing across hosts.
            check_pose(record, actual[tick], tick)
            return
        require(tick == len(actual), "missing solver tick")
        actual.append(record)
        if exact:
            check_pose(record, expected, tick)
        else:
            a, b = POSE.unpack(record), POSE.unpack(expected)
            require(a[:4] == b[:4], f"changed command at {tick}")
            peak_distance = max(peak_distance, math.dist(a[17:20], b[17:20]))
            peak_chord = max(peak_chord, math.dist(a[23:27], b[23:27]))
            require(peak_distance < .001 and peak_chord < .0001, f"changed trajectory at {tick}")

    compare(program, "--club", commands, states, root, check)
    print("peak CG difference (m)", peak_distance, "peak quaternion chord", peak_chord)
    return actual


def check_view(program, root, commands, states, travel, exact, departure):
    wire = "".join(f"{i} {cmd}\n" for i, cmd in enumerate(commands + ["pause", "redraw", "reset"], 1))
    output = subprocess.run([program, "--club", "--view"], input=wire, capture_output=True,
                            text=True, check=True, cwd=root, env={}, timeout=60)
    frames = output.stdout.splitlines(keepends=True)
    require(len(frames) == len(states)+2 and frames[-2].startswith("STIKR1 ") and
            frames[-1].split()[6:] == ["reset"] + frames[0].split()[7:], "lost hold or ground reset")
    phase, spin, rates = 0., [0.] * 3, (0.,) * 3
    edges = []
    for tick, line in enumerate(frames[:-2]):
        items = line.split()
        kind = "step" if tick else "initialize"
        require(items[:7] == f"STIKL1 {tick} 1 1 {tick+1} {tick} {kind}".split()
                and len(items) == 31 and items[-1] == "0", f"invalid Club pose {tick}")
        stroke = tuple(map(float, items[27:30]))
        require(all((x > 0) == (y > 0) and abs(x-y)<.0001 for x,y in zip(stroke,travel[tick])),
                f"changed wheel support at {tick}")
        pose = POSE.unpack(states[tick])
        if tick:
            phase = (phase + math.tau*(pose[30]/60.)*(1./240)) % math.tau
            for i, radius in enumerate(RADII):
                spin[i] = math.fmod(spin[i] - .5*(rates[i]+pose[44+i])*(1./240)/radius, math.tau)
        rates = pose[44:47]
        check_motion(tuple(map(float, items[7:24])), pose, phase, tick)
        require(tuple(map(float, items[24:27])) == tuple(spin) and (not exact or stroke == travel[tick]),
                f"wheel rotation or displacement at {tick}")
        supported = tuple(x > 0 for x in stroke)
        if not tick or supported != edges[-1][1]:
            edges.append((tick, supported))
    require(all(edges[0][1]) and any(not any(s) for _, s in edges), "no loaded start or liftoff")
    if departure:
        require(not any(edges[-1][1]), "departure not airborne")
    else:
        require(all(edges[-1][1]) and len(commands) > 8192 and
                math.hypot(*POSE.unpack(states[-1])[20:23]) < .5, "missing loaded stop")
    print("steps", len(commands), "wheel changes", edges)
    return frames


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("program", type=Path)
    parser.add_argument("tape", type=Path)
    parser.add_argument("--departure", action="store_true")
    parser.add_argument("--compare-motion", action="store_true")
    parser.add_argument("--frames", type=Path)
    args = parser.parse_args()
    program = args.program.resolve(strict=True)
    commands, states, travel = load(args.tape)
    with tempfile.TemporaryDirectory() as root:
        actual = check_session(program, root, commands, states, not args.compare_motion)
        frames = check_view(program, root, commands, actual, travel, not args.compare_motion, args.departure)
    if args.frames:
        with args.frames.open("x") as out:
            out.writelines(frames)
    print("PASS", "cross-host motion and exact local restore" if args.compare_motion else "exact states, restore and presentation")


if __name__ == "__main__":
    main()
