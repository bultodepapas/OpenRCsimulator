"""Compare held Mode 2 keys with native FlightSession before and after rollback."""
import argparse
import os
from pathlib import Path
import select
import struct
import subprocess
import tempfile

from verify import POSE, Session, check_pose, require


def compare(session, source):
    initial = source.read(POSE.size)
    check_pose(session.initial, initial, 0)
    limits = set()
    for bad in ("step 0 0 0 1", "keys", "keys -1", "keys 256", "keys 1.5", "keys 1 2"):
        session.send(bad, False)
    for tick in range(1, 721):
        mask = source.read(1)[0]
        expected = source.read(POSE.size)
        limits.add(POSE.unpack(expected)[3])
        if tick == 20:
            checkpoint = expected
        if tick == 21:
            session.send("save")
            session.send("pause")
            session.send("keys 255", False, reason="paused")
            session.send("resume")
        command = f"keys {mask}"
        check_pose(session.send(command), expected, tick)

    require({0., 1.} <= limits, "missing throttle limit")
    check_pose(session.send("reset"), initial, 0)
    check_pose(source.read(POSE.size), checkpoint, 20)
    check_pose(session.send("restore"), checkpoint, 20)
    session.send("keys 128", False, reason="paused")
    session.send("resume")
    for tick in range(21, 721):
        mask = source.read(1)[0]
        check_pose(session.send(f"keys {mask}"), source.read(POSE.size), tick)
    require(not source.read(1), "unexpected trailing reference")


def live(program, root, direction):
    # Leave the producer alone for at least 36 clocked steps per key
    # change. Compare using actual tick boundaries, never wall time.
    args = [program, "--final-"+direction, "--keyboard"]
    with subprocess.Popen([*args, "--live-view"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          cwd=root, env={}, bufsize=0) as child:
        try:
            rows = []

            def read():
                require(select.select([child.stdout], [], [], 5)[0], "missing live pose")
                row = child.stdout.readline().decode().split()
                require(row and row[0] == "STIKW1" and int(row[5]) == len(rows), "lost live tick")
                rows.append(row)

            read()
            masks = {1: 130, 3: 65, 4: 0}
            for i, mask in masks.items():
                child.stdin.write(f"{i} keys {mask}\n".encode())
                remaining = 36
                while remaining:
                    read()
                    remaining -= int(rows[-1][1]) == i
                if i == 1:
                    child.stdin.write(b"2 keys 256\n")
                    for _ in range(12):
                        read()
                        require(rows[-1][1] == "1", "invalid mask replaced held keys")
            child.stdin.write(b"5 pause\n6 keys 255\n")
            child.stdin.close()
            for line in child.stdout:
                row = line.decode().split()
                require(row[1] == "4" and int(row[5]) == len(rows), "advanced on pause")
                rows.append(row)
            require(child.wait(timeout=5) == 0, "clocked keyboard failed")
            refused = [line.split() for line in child.stderr if b" refused " in line]
            require([(r[0], r[-1]) for r in refused] == [(b"2", b"invalid"), (b"6", b"paused")],
                    "unexpected keyboard refusals")
            require(rows[int(refused[0][4])][1] == "1", "first tick after refusal changed command")
        finally:
            if child.poll() is None:
                child.kill()
    commands = "".join(f"{i} keys {masks[int(row[1])]}\n" for i, row in enumerate(rows[1:], 1))
    result = subprocess.run([*args, "--view"], input=commands, text=True, capture_output=True,
                            cwd=root, env={}, check=True, timeout=10)
    expected = result.stdout.splitlines()
    require(len(expected) == len(rows), "missing keyboard playback")
    for row, line in zip(rows, expected):
        values = line.split()
        require(row[2:7] == values[2:7] and row[8:] == values[32:] and
                row[7] == "@" + struct.pack(">25d", *map(float, values[7:32])).hex(),
                "clocked keys did not advance exactly once per accepted tick")
    print("PASS held keys", direction, len(rows)-1, "live steps")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("references", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as root:
        for direction in ("east", "west"):
            with (args.references/f"keyboard-{direction}.bin").open("rb") as source, subprocess.Popen(
                    [args.executable.resolve(), "--final-"+direction, "--keyboard"], cwd=root,
                    stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env={}) as owner:
                try:
                    compare(Session(owner), source)
                    owner.stdin.close()
                    require(owner.wait(timeout=10) == 0, "keyboard session failed")
                finally:
                    if owner.poll() is None:
                        owner.kill()
            print("PASS sport keyboard", direction, "720 steps and 700 restored steps")
            if os.name == "posix":
                live(args.executable.resolve(), root, direction)


if __name__ == "__main__":
    main()
