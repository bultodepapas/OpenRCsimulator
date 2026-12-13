"""Compare the stock flat profile to separate native FlightSession runs."""
import argparse
import math
from pathlib import Path
import struct
import subprocess
import tempfile

from verify import AXES, POSE, Session, check_pose, require

TRAVEL = struct.Struct("<3d")
RADII = (.0381, .0381, .034925)
CASES = {"glide": (5400, ""), "east": (5400, ""), "west": (5400, ""),
         "hard": (2417, "gear_limit"), "dive": (785, "hull_contact")}


def command(source):
    return "step " + " ".join(map(str, AXES.unpack(source.read(AXES.size))))


def check_redraw(program, root, profile, commands, rows):
    tick = 4707
    require(min(map(float, rows[tick][-3:])) > 0, "expected loaded tricycle gear")
    sequence = commands[:tick] + ["redraw", "pause", "redraw", "redraw", "resume", commands[tick]]
    text = "".join(f"{i} {line}\n" for i, line in enumerate(sequence, 1))
    actual = subprocess.run([program, profile, "--view"], input=text, text=True, cwd=root, env={},
                            capture_output=True, timeout=20, check=True)
    frames = actual.stdout.splitlines()
    require(f"{tick+1} refused 1 1 {tick+1} redraw_unavailable" in actual.stderr, "unpaused redraw")
    require(len(frames) == tick+4 and frames[tick].split() == rows[tick], "wrong held pose")
    for offset in (1, 2):
        require(frames[tick+offset] == f"STIKR1 {tick+2+offset} 1 1 {tick+1} {tick}", "moved during pause")
    require(frames[-1].split()[2:] == rows[tick+1][2:], "redraw changed resumed pose or wheel phase")


def check(program, root, folder, name):
    count, reason = CASES[name]
    profile = "--runway-" + name if name in ("east", "west") else "--runway"
    commands, gear = [], []
    with (folder / (name + ".bin")).open("rb") as source, subprocess.Popen(
            [program, profile], text=True, cwd=root, env={},
            stdin=subprocess.PIPE, stdout=subprocess.PIPE) as child:
        try:
            owner = Session(child)
            check_pose(owner.initial, source.read(POSE.size), 0)
            spin = [0.] * 3
            previous = (0.,) * 3
            for tick in range(1, count + 1):
                commands.append(command(source))
                expected = source.read(POSE.size)
                check_pose(owner.send(commands[-1]), expected, tick)
                speeds = POSE.unpack(expected)[44:47]
                for i, radius in enumerate(RADII):
                    spin[i] = math.fmod(spin[i] - .5*(previous[i]+speeds[i])*(1/240)/radius, math.tau)
                previous = speeds
                travel = tuple(max(0., x) for x in TRAVEL.unpack(source.read(TRAVEL.size)))
                gear.append(tuple(spin) + travel)
            if reason:
                commands.append(command(source))
                require(source.readline().decode().strip() == reason, "reference incident changed")
                impact = TRAVEL.unpack(source.read(TRAVEL.size))
                owner.send(commands[-1], False, reason=reason)
                owner.send(commands[-1], False, reason=reason)
            else:
                require(all(x > .01 for x in travel) and min(speeds) > 5, "missing rollout")
                east = POSE.unpack(expected)[18]
                if name in ("east", "west"):
                    require(east > 250 if name == "east" else east < -250, "wrong ground track")
            require(not source.read(1), "unexpected oracle tail")
            owner.send("save")
            check_pose(owner.send("reset"), owner.initial, 0)
            check_pose(owner.send("restore"), expected, count)
            owner.send("resume")
            if reason:
                owner.send(commands[-1], False, reason=reason)
            child.stdin.close()
            require(child.wait(timeout=5) == 0, "session failed")
        finally:
            if child.poll() is None:
                child.kill()
    commands.extend(["save", "reset", "restore", "resume", commands[-1]])
    text = "".join(f"{i} {line}\n" for i, line in enumerate(commands, 1))
    result = subprocess.run([program, profile, "--view"], input=text, text=True,
                            cwd=root, env={}, capture_output=True, timeout=20, check=True)
    messages = [line.split() for line in result.stdout.splitlines()]
    rows = [line for line in messages if line[0] == "STIKG1"]
    last = count - bool(reason)
    require(len(rows) == last + (2 if reason else 4), "unexpected visual publication")
    for tick in range(1, last+1):
        line = rows[tick]
        require(line[:7] == f"STIKG1 {tick} 1 1 {tick+1} {tick} step".split() and len(line) == 30,
                f"bad runway transaction {tick}")
        require(tuple(map(float, line[24:])) == gear[tick-1], f"wheel mismatch at tick {tick}")
    reset = rows[last+1]
    require(reset[6] == "reset" and reset[7:] == rows[0][7:], "reset retained wheel phase")
    if reason:
        notices = [line for line in messages if line[0] == "STIKH1"]
        require(len(notices) == 2 and len(messages) == len(rows)+2, "missing terminal hold")
        require(notices[0][:7] == f"STIKH1 {count} 1 1 {count+1} {count} step".split() and
                notices[1][:7] == f"STIKH1 {count+4} 2 2 {count+3} {count} restore".split(),
                "wrong terminal identity")
        for notice in notices:
            require(notice[7] == reason and tuple(map(float, notice[8:])) == impact, "wrong impact facts")
        require(result.stderr.count(" refused ") == 2 and result.stderr.count(reason) == 2,
                "missing terminal refusal")
    else:
        if name == "glide":
            check_redraw(program, root, profile, commands, rows)
        restored = rows[-2]
        require(restored[6] == "restore" and tuple(map(float, restored[24:])) == (0.,)*3 + travel,
                "restore changed compression or retained wheel phase")
        require(rows == messages and rows[-1][6] == "step" and " refused " not in result.stderr, "resume failed")
    print("PASS", name, count, "exact steps,", reason or "three rolling wheels")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("folder", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as root:
        for name in CASES:
            check(args.executable.resolve(), root, args.folder, name)


if __name__ == "__main__":
    main()
