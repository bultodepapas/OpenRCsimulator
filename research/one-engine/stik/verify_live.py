"""Interactive terminal and backpressure tests for the clocked ONE Stik stream on Linux."""
import argparse
import fcntl
import os
from pathlib import Path
import pty
import select
import subprocess
import tempfile
import time
import tty

from verify import AXES, POSE, check_pose, require


class Terminal:
    def __init__(self, path, root):
        self.master, slave = pty.openpty()
        tty.setraw(slave)
        try:
            self.child = subprocess.Popen([path, "--live"], stdin=slave, stdout=subprocess.PIPE,
                                          cwd=root, env={})
        finally:
            os.close(slave)
        self.pending = b""

    def close(self):
        os.close(self.master)
        self.child.kill()
        self.child.wait(timeout=3)
        self.child.stdout.close()

    def type(self, text):
        data = text.encode("ascii")
        require(os.write(self.master, data) == len(data), "incomplete terminal write")

    def read(self):
        while b"\n" not in self.pending:
            out = self.child.stdout
            require(select.select([out], [], [], 3)[0], "timed out waiting for a receipt")
            chunk = os.read(out.fileno(), 16384)
            require(chunk, "unexpected EOF")
            self.pending += chunk
        line, self.pending = self.pending.split(b"\n", 1)
        return line.decode("ascii").split()

    def until(self, request):
        for _ in range(1000):
            row = self.read()
            if row[0] == str(request):
                return row
        raise ValueError(f"missing request {request}")


def terminal_test(term, oracle):
    initial = term.read()
    require(initial[:7] == "0 accepted 1 1 1 pose 0".split(), "no initial pose")
    check_pose(POSE.pack(*map(float, initial[7:])), oracle.read(POSE.size), 0)
    command = None
    for tick in range(1, 241):
        pilot = AXES.unpack(oracle.read(AXES.size))
        if tick == 1:
            command = pilot
            term.type("1 step " + " ".join(map(str, pilot)) + "\n")
            start = time.monotonic()
        if tick == 40:
            term.type("2 pa")  # A partial line cannot block subsequent physics.
        require(pilot == command, "reference pilot changed during hold")
        row = term.read()
        require(row[:7] == f"1 accepted 1 1 {tick + 1} pose {tick}".split(), "bad hold chronology")
        check_pose(POSE.pack(*map(float, row[7:])), oracle.read(POSE.size), tick)
    elapsed = time.monotonic() - start
    term.type("use\n3 step 0 0 0 0.4\n4 resume\n5 step -0.3 0.1 0.2 0.4\n")
    paused = term.until(2)
    require(paused[:4] == "2 accepted 1 1".split() and len(paused) == 5, "pause failed")
    op = int(paused[4])
    require(term.read() == f"3 refused 1 1 {op} paused".split(), "paused input leaked")
    require(term.read() == f"4 accepted 1 1 {op}".split(), "resume published a pose")
    change = term.read()
    require(change[:7] == f"5 accepted 1 1 {op + 1} pose {op}".split(), "input identity lost")
    require(float(change[7]) < -0.25, "roll command did not reach the accepted pose")
    term.type("6 reset\n")
    reset = term.until(6)
    require(reset[1:4] == ["accepted", "2", "1"] and reset[5:] == initial[5:], "reset mismatch")
    require(not term.pending and not select.select([term.child.stdout], [], [], 0.05)[0],
            "old command crossed reset")
    return elapsed


def stalled_reader(term):
    term.read()
    size = fcntl.fcntl(term.child.stdout, fcntl.F_SETPIPE_SZ, 4096)
    term.type("1 step 0 0 0 0.3\n")
    first = term.read()
    require(first[5:7] == ["pose", "1"], "no first sample")
    time.sleep(0.2)
    previous = 1
    for _ in range(500):
        row = term.read()
        require(row[:4] == ["1", "accepted", "1", "1"] and len(row) == 64, "torn receipt")
        tick = int(row[6])
        require(int(row[4]) == tick + 1 and tick > previous, "stale or repeated tick")
        if tick > previous + 1:
            return size, tick - previous - 1
        previous = tick
    raise ValueError("no evidence of progress across a full telemetry pipe")


def stalled_diagnostics(path, root):
    read_end, write_end = os.pipe()
    try:
        size = fcntl.fcntl(write_end, fcntl.F_SETPIPE_SZ, 4096)
        os.write(write_end, b"x" * size)
        with subprocess.Popen([path, "--live-view"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=write_end, cwd=root, env={}) as child:
            try:
                child.stdin.write(b"1 step 0 0 0 0.3\n2 step 0 2 0 0.3\n3 pause\n4 reset\n")
                child.stdin.flush()
                received = b""
                while received.count(b"\n") < 4:
                    require(select.select([child.stdout], [], [], 3)[0], "stalled diagnostic blocked clock")
                    piece = os.read(child.stdout.fileno(), 4096)
                    require(piece, "clocked view ended early")
                    received += piece
                keys = [line.split()[1:7] for line in received.decode("ascii").splitlines()]
                require(keys[2] == "1 1 1 3 2 step".split() and keys[3] == "4 2 1 4 0 reset".split(),
                        "wrong pilot after refused input")
                require(os.read(read_end, size) == b"x" * size, "diagnostic buffer changed")
                child.stdin.close()
                require(child.wait(timeout=3) == 0, "clocked view failed")
                require(select.select([read_end], [], [], 1)[0] and
                        os.read(read_end, size) == b"2 refused 1 1 2 invalid\n", "missing refusal")
            finally:
                if child.poll() is None:
                    child.kill()
    finally:
        os.close(read_end)
        os.close(write_end)


def terminal_hold(program, root):
    with subprocess.Popen([program, "--runway", "--live-view"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=root, env={}) as child:
        try:
            fcntl.fcntl(child.stdout, fcntl.F_SETPIPE_SZ, 4096)
            child.stdin.write(b"1 step 0 -0.29 0 0.3\n")
            child.stdin.flush()
            # Let the pipe fill and hold it through tick 785 and the refusal.
            time.sleep(3.6)
            data = b""
            deadline = time.monotonic()+4
            while b"STIKH1 " not in data:
                require(select.select([child.stdout], [], [], max(0, deadline-time.monotonic()))[0],
                        "terminal notice blocked")
                piece = os.read(child.stdout.fileno(), 4096)
                require(piece, "session stopped at impact")
                data += piece
            require(data.startswith(b"STIKG1 0 ") and data.count(b"\n") < 100 and
                    data.splitlines()[-1].startswith(b"STIKH1 1 1 1 786 785 step hull_contact 21 "),
                    "wrong terminal status after stall")
            frames, errors = child.communicate(b"2 reset\n", timeout=3)
            require(child.returncode == 0 and frames.count(b"\n") == 1 and
                    frames.startswith(b"STIKG1 2 2 1 787 0 reset ") and errors == b"1 refused 1 1 786 hull_contact\n",
                    "failed recovery from terminal hold")
        finally:
            if child.poll() is None:
                child.kill()


def stalled_strike(program, root, reference):
    """Pin the replacement pose ahead of a later hold under sustained pressure."""
    with reference.open("rb") as source, tempfile.TemporaryFile() as commands:
        source.read(POSE.size)
        for tick in range(1, 2418):
            axes = AXES.unpack(source.read(AXES.size))
            commands.write(f"{tick} step {' '.join(map(str, axes))}\n".encode("ascii"))
            source.read(POSE.size + 3*8 + 8)
        commands.seek(0)
        with subprocess.Popen([program, "--soft", "--live-view"], stdin=commands,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, cwd=root, env={}) as child:
            try:
                fcntl.fcntl(child.stdout, fcntl.F_SETPIPE_SZ, 4096)
                # Run through the hard contact without letting a pose out.
                # EOF gives the producer five seconds to drain each pending row.
                time.sleep(10.6)
                data, errors = child.communicate(timeout=6)
                rows = data.splitlines()
                require(child.returncode == 0 and not errors and 3 <= len(rows) < 25, "unstalled strike")
                require(all(len(row)+1 <= 512 for row in rows), "overlong atomic record")
                require(rows[-2].startswith(b"STIKS1 2412 1 1 2413 2411 strike @") and
                        rows[-2].endswith(b" 2411") and
                        rows[-1].startswith(b"STIKH2 2417 1 1 2419 2417 step gear_limit 2 ") and
                        rows[-1].endswith(b" 2411"), "terminal hold overtook propeller change")
                print("PASS stalled strike at 2411 before gear hold at 2417")
            finally:
                if child.poll() is None:
                    child.kill()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("reference", type=Path)
    parser.add_argument("--soft-hard", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as root, args.reference.open("rb") as oracle:
        stalled_diagnostics(args.executable.resolve(), root)
        terminal_hold(args.executable.resolve(), root)
        if args.soft_hard:
            stalled_strike(args.executable.resolve(), root, args.soft_hard)
        for run in (terminal_test, stalled_reader):
            term = Terminal(args.executable.resolve(), root)
            try:
                if run is terminal_test:
                    elapsed = run(term, oracle)
                else:
                    capacity, skipped = run(term)
            finally:
                term.close()
    print(f"PASS PTY: 240 exact steps in {elapsed:.3f}s, pause, change, reset, "
          f"{skipped} skipped samples on a {capacity}-byte pipe")


if __name__ == "__main__":
    main()
