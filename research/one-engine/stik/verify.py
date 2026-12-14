"""Exercise the ONE stock binding in an empty directory and compare every scalar bit."""
import argparse
import math
from pathlib import Path
import struct
import subprocess
import tempfile

POSE = struct.Struct("<57d")
AXES = struct.Struct("<4d")


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def check_pose(actual, expected, tick):
    if actual != expected:
        for index, (x, y) in enumerate(zip(POSE.unpack(actual), POSE.unpack(expected))):
            require(x.hex() == y.hex(), f"tick {tick} field {index}: {x.hex()} != {y.hex()}")


class Session:
    def __init__(self, child):
        self.child = child
        self.sequence = 0
        self.run = self.branch = self.operation = 1
        self.tick = 0
        self.initial = self.receive(0, True, True)

    def receive(self, request, accepted, publish, reason="invalid", kind="pose"):
        line = self.child.stdout.readline().split()
        expected = [str(request), "accepted" if accepted else "refused",
                    str(self.run), str(self.branch), str(self.operation)]
        require(line[:5] == expected, f"expected {expected}, received {line[:7]}")
        if not publish:
            require(line[5:] == ([] if accepted else [reason]), f"unexpected pose for request {request}")
            return None
        require(line[5:7] == [kind, str(self.tick)], f"wrong tick on request {request}")
        values = list(map(float, line[7:]))
        require(all(map(math.isfinite, values)), f"nonfinite value on request {request}")
        return POSE.pack(*values)

    def send(self, command, accepted=True, offset=1, reason="invalid", strike_pose=None):
        request = self.sequence + offset
        self.child.stdin.write(f"{request} {command}\n")
        self.child.stdin.flush()
        if offset == 1:
            self.sequence += 1
        if strike_pose is not None:
            self.operation += 1
            check_pose(self.receive(request, True, True, kind="strike"), strike_pose, self.tick)
        publish = False
        if accepted:
            if command.startswith(("step ", "keys ")):
                self.tick += 1
                publish = True
            elif command == "save":
                self.saved = self.tick
            elif command == "reset":
                self.run += 1
                self.branch = 1
                self.tick = 0
                publish = True
            elif command == "restore":
                self.branch += 1
                self.tick = self.saved
                publish = True
        if publish:
            self.operation += 1
        return self.receive(request, accepted, publish, reason)


def compare(owner, source):
    check_pose(owner.initial, source.read(POSE.size), 0)
    owner.send("restore", False)
    for bad in ["step 0 0 0 -0.1", "step 0 1.1 0 1", "step nan 0 0 0", "step 0 0 0",
                "step 0 0 0 0 0", "step 0-1 0 1", "reset extra", "restore extra"]:
        owner.send(bad, False)
    owner.send("reset", False, 0)
    owner.send("reset", False, 2)
    replay = []
    for tick in range(1, 961):
        axes = AXES.unpack(source.read(AXES.size))
        command = "step " + " ".join(map(str, axes))
        expected = source.read(POSE.size)
        if tick == 481:
            owner.send("save")
            owner.send("pause")
            owner.send(command, False, reason="paused")
            owner.send("resume")
        if tick > 480:
            replay.append((command, expected))
        check_pose(owner.send(command), expected, tick)
    check_pose(owner.send("reset"), source.read(POSE.size), 0)
    check_pose(owner.send("restore"), source.read(POSE.size), 480)
    require(not source.read(1), "unexpected reference data")
    owner.send(replay[0][0], False, reason="paused")
    owner.send("resume")
    for command, expected in replay:
        check_pose(owner.send(command), expected, owner.tick)


def descent(owner):
    check_pose(owner.send("reset"), owner.initial, 0)
    # Unqualified low altitude must fail after an otherwise valid pilot packet.
    dive = "step 0 -0.29 0 0.3"
    for _ in range(754):
        last = owner.send(dive)
    require(3.81 < -POSE.unpack(last)[19] < 3.91, "unexpected height before refusal")
    owner.send(dive, False, reason="low_altitude")
    owner.send("save")
    owner.send(dive, False, reason="low_altitude")
    check_pose(owner.send("restore"), last, 754)


def check_motion(values, pose, phase, tick):
    require(len(values) == 17 and values[:12] == pose[17:20] + pose[23:27] + pose[53:] + (pose[3],),
            f"unexpected published motion at tick {tick}")
    require(values[12] == -pose[33] * math.radians(20) and values[13] == phase,
            f"steering or phase at tick {tick}")
    require(values[14:] == (0.0, -0.004791624035345973, -0.0056075626480187185), "model datum")


def presentation(program, root, source):
    source.seek(0)
    poses = [POSE.unpack(source.read(POSE.size))]
    commands = []
    for i in range(1, 961):
        axes = AXES.unpack(source.read(AXES.size))
        commands.append(f"{i} step " + " ".join(map(str, axes)) + "\n")
        poses.append(POSE.unpack(source.read(POSE.size)))
    process = subprocess.run([program, "--view"], cwd=root, env={}, text=True,
                             input="".join(commands), capture_output=True, timeout=20, check=True)
    rows = process.stdout.splitlines()
    require(len(rows) == len(poses), "dropped display transaction")
    phase = 0.0
    for tick, (pose, row) in enumerate(zip(poses, rows)):
        if tick:
            phase = (phase + math.tau * (pose[30] / 60.0) * (1.0 / 240)) % math.tau
        fields = row.split()
        kind = "step" if tick else "initialize"
        require(fields[:7] == f"STIKA1 {tick} 1 1 {tick+1} {tick} {kind}".split(), "display key")
        values = tuple(map(float, fields[7:]))
        check_motion(values, pose, phase, tick)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("reference", type=Path)
    parser.add_argument("regenerated", type=Path)
    args = parser.parse_args()
    require(args.regenerated.read_bytes() == Path(__file__).with_name("stock.inc").read_bytes(),
            "stale compiled aircraft")
    with tempfile.TemporaryDirectory() as root, args.reference.open("rb") as reference:
        presentation(args.executable.resolve(), root, reference)
        reference.seek(0)
        with subprocess.Popen([args.executable.resolve()], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              text=True, cwd=root, env={}) as child:
            try:
                session = Session(child)
                compare(session, reference)
                descent(session)
                child.stdin.close()
                require(child.wait(timeout=10) == 0, "session failed")
            finally:
                if child.poll() is None:
                    child.kill()
    print("PASS stock Stik: 960 native steps, 57 doubles, 480 replay steps, reset, paused restore and refusals")


if __name__ == "__main__":
    main()
