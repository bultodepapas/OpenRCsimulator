"""Drive only the installed flight window on a private Xvfb display."""
import fcntl
import os
from pathlib import Path
import queue
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import threading
import time

from flight import require
from incidents import outcomes
from recover_journal import recover
from replay_trace import identity
from window_pair import snapshot


def exercise(host, model, producer, xdo):
    # Xvfb chooses a free display. Never send key events to the caller's display.
    with subprocess.Popen(["Xvfb", "-displayfd", "1", "-nolisten", "tcp",
                           "-screen", "0", "1920x1080x24", "-fbdir", str(host.parent)], stdout=subprocess.PIPE, text=True) as server:
        try:
            number = server.stdout.readline().strip()
            require(number.isdecimal(), "missing virtual display")
            env = dict(os.environ, DISPLAY=":"+number, XDG_SESSION_TYPE="x11")
            env.pop("WAYLAND_DISPLAY", None)

            def keys(*args):
                return subprocess.check_output([xdo, *args], env=env, text=True, timeout=4).strip()

            events = queue.Queue()
            log = []

            def observe(pattern):
                deadline = time.monotonic()+10
                while time.monotonic() < deadline:
                    row = events.get(timeout=max(.01, deadline-time.monotonic()))
                    if re.search(pattern, row):
                        return row
                raise TimeoutError(pattern)

            digest = identity(producer)
            journal = host.parent/"window flight.journal"
            with subprocess.Popen([host, model, "flight-low-north", "--pilot-east-breakup-trace="+str(producer),
                                   "--journal="+str(journal)],
                                  stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  text=True, env=env) as viewer:
                def drain():
                    for line in viewer.stdout:
                        log.append(line)
                        events.put(line)
                reader = threading.Thread(target=drain, daemon=True)
                reader.start()
                try:
                    observe(r"^rendered=1 input=0 .* tick=0 ")
                    window = keys("search", "--name", "^OpenRC Stik")
                    require(window.isdecimal(), "missing or duplicate pilot window")
                    keys("windowfocus", window, "key", "p")
                    observe(r"^rendered=\d+ input=2 .* tick=[1-9]")
                    keys("keydown", "Right")
                    observe(r"^rendered=\d+ input=3 ")
                    keys("keydown", "w")
                    observe(r"^rendered=\d+ input=4 ")
                    keys("keyup", "Right")
                    observe(r"^rendered=\d+ input=5 ")
                    # Remove focus with W down. Its release cannot reach the window.
                    keys("windowfocus", "0")
                    observe(r"^pilot_input=6 .* command=pause")
                    keys("keyup", "w", "windowfocus", window, "key", "p")
                    observe(r"^rendered=\d+ input=8 ")
                    keys("key", "Escape")
                    observe(r"^pilot_input=9 .* command=pause")
                    keys("key", "r")
                    observe(r"^rendered=\d+ input=10 run=2 branch=1 .* tick=0 ")
                    # Exercise a full held dive on the installed producer.
                    keys("key", "p", "keydown", "Up")
                    observe(r"^rendered=\d+ input=13 run=2 .* roster=wreck .* severity=C[0-4] .* released=\d+")
                    keys("key", "Escape", "keyup", "Up")
                    observe(r"^pilot_input=14 .* command=pause")
                    screen = host.parent/"Xvfb_screen0"
                    colors = []
                    for request, key in enumerate("12341", 15):
                        keys("key", key)
                        observe(rf"^rendered=\d+ input={request} run=2 .* roster=wreck ")
                        # A queued Vulkan present is not yet a server image.
                        deadline = time.monotonic()+3
                        while time.monotonic()<deadline:
                            time.sleep(.05)
                            image = snapshot(screen)
                            time.sleep(.05)
                            if image==snapshot(screen) and (not colors or image!=colors[-1]):
                                colors.append(image)
                                break
                        require(len(colors)==request-14, "held pilot window did not change")
                    require(colors[0]==colors[-1] and len(set(colors))==4, "stale pilot redraw")
                    keys("key", "r")
                    observe(r"^rendered=\d+ input=20 run=3 branch=1 .* tick=0 ")
                    keys("key", "q")
                    require(viewer.wait(timeout=10)==0, "pilot failed to exit")
                finally:
                    if viewer.poll() is None:
                        viewer.kill()
                    reader.join(timeout=3)
                    print("".join(log))
            text = "".join(log)
            expected = ["resume", "keys 0", "keys 2", "keys 130", "keys 128", "pause",
                        "resume", "keys 0", "pause", "reset", "resume", "keys 0", "keys 4", "pause",
                        "redraw", "redraw wide", "redraw high", "redraw wide-high", "redraw", "reset"]
            records = re.findall(r"^pilot_input=(\d+) dispatch_ns=(\d+) command=(.+)$", text, re.M)
            require([int(r[0]) for r in records] == list(range(1,len(expected)+1)) and
                    [r[2] for r in records] == expected and
                    all(int(a[1]) <= int(b[1]) for a,b in zip(records,records[1:])), "bad key transitions")
            history = outcomes(text)
            require(recover(producer,digest,journal.read_bytes(),text)==(len(history),int(history[-1][8]),0),
                    "installed window differs from synchronized journal")
            require("STIKC1 --final-east 1 keys-breakup " in text, "wrong pilot transfer policy")
            commands = [row for row in history if row[3]=="command"]
            require([bytes.fromhex(row[-1]).decode() for row in commands]==
                    [f"{i} {key}" for i,key in enumerate(expected,1)] and
                    all(row[4] in ("accepted","commit") for row in commands[:14]+commands[19:]) and
                    all(row[4]=="redraw" and row[6:10]==commands[13][6:10] for row in commands[14:19]),
                    "window commands missing from producer history")
            times = [row.split() for row in text.splitlines() if row.startswith("input_ns ")]
            require(len(times)==len(records) and all(row[1]==key[0] and int(row[-1])>=int(key[1])
                    for row,key in zip(times,records)), "unmatched pilot input time")
            commits = [tuple(row[2:3]+row[6:10]) for row in history if row[4]=="commit"]
            endpoints = [tuple(row.split()[1:6]) for row in text.splitlines() if row.startswith("endpoint_ns ")]
            rendered = re.findall(r"^rendered=(\d+) input=(\d+) run=(\d+) branch=(\d+) operation=(\d+) tick=(\d+)",
                                  text, re.M)
            submitted = re.findall(r"^submitted=(\d+) ", text, re.M)
            require(commits==endpoints and [row[0] for row in rendered]==submitted and
                    all(row[1:]==commits[int(row[4])-1] for row in rendered if not 15<=int(row[1])<=19) and
                    [row[1:] for row in rendered if 15<=int(row[1])<=19]==
                    [tuple(r[2:3]+r[6:10]) for r in commands[14:19]] and
                    rendered[-1][1:]==commits[-1], "submission without a matching committed endpoint")
            # Before reset the next held tick may reach the terminal guard.
            # No other refusal is valid, including one on an explicit key.
            stopped = [r for r in history if r[3]=="held" and r[4]!="commit"]
            require(len(stopped)<=1 and all(r[2]=="13" and r[4]=="hull_contact" and
                    r[8]==commits[-2][3] for r in stopped), "unexpected held refusal")
            require([line for line in text.splitlines() if " refused " in line]==
                    [f"13 refused 2 1 {r[8]} hull_contact" for r in stopped], "unmatched refusal")
            require("PASS " in text and "readback_bytes=0" in text and not re.search(
                "FAIL |VUID-|SYNC-HAZARD|Validation Error", text), "invalid pilot window")

            # Interrupt the viewer while a held key is still being sampled.
            # Only use bytes that were already present before termination.
            partial = host.parent/"interrupted.journal"
            with subprocess.Popen([host, model, "flight-off-north", "--pilot-east-impact="+str(producer),
                                   "--journal="+str(partial)], stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,
                                  stderr=subprocess.PIPE,env=env) as viewer:
                try:
                    window = keys("search", "--sync", "--onlyvisible", "--name", "^OpenRC Stik")
                    deadline = time.monotonic()+8
                    while True:
                        keys("windowfocus",window,"key","p")
                        time.sleep(.12)
                        prefix = partial.read_bytes()
                        if b" held commit " in prefix and prefix.endswith(b"\n") and \
                                prefix.splitlines()[-1].startswith(b"STIKJ2_SYNC "):
                            break
                        require(viewer.poll() is None and time.monotonic()<deadline, "no sealed window flight")
                finally:
                    if viewer.poll() is None:
                        viewer.kill()
                    viewer.communicate(timeout=6)
            count,op,tail = recover(producer,digest,prefix)
            require(viewer.returncode<0 and partial.read_bytes().startswith(prefix) and count>op>2 and tail==0,
                    "lost interrupted window prefix")

            # Keep stdout full before launch. Neither keyboard polling nor
            # teardown may wait for a reader, including after an active hold.
            read_fd, write_fd = os.pipe()
            with os.fdopen(read_fd, "rb"), os.fdopen(write_fd, "wb", buffering=0) as sink:
                size = fcntl.fcntl(sink, fcntl.F_SETPIPE_SZ, 4096)
                require(sink.write(b"x"*size) == size, "cannot fill telemetry pipe")
                with subprocess.Popen([host, model, "flight-off", "--pilot="+str(producer)],
                                      stdin=subprocess.DEVNULL, stdout=sink, stderr=subprocess.PIPE,
                                      text=True, env=env) as viewer:
                    try:
                        window = keys("search", "--sync", "--onlyvisible", "--name", "^OpenRC Stik")
                        keys("windowfocus", window, "key", "p", "keydown", "w")
                        time.sleep(1.5)
                        keys("keyup", "w", "key", "Escape", "key", "q")
                        error = viewer.communicate(timeout=10)[1]
                        require(viewer.returncode == 0 and "incomplete pilot telemetry" in error and
                                not re.search("VUID-|SYNC-HAZARD|Validation Error|FAIL ", error),
                                "blocked pilot log: "+error)
                    finally:
                        if viewer.poll() is None:
                            viewer.kill()
        finally:
            server.terminate()
            server.wait(timeout=5)


def main():
    cmake, build, config, xdo = sys.argv[1:]
    with TemporaryDirectory() as root:
        stage = Path(root)/"installed pilot"
        subprocess.run([cmake, "--install", build, "--config", config, "--component", "lab",
                        "--prefix", stage], check=True, timeout=15)
        exercise(stage/"bin/shadow_lab", stage/"share/openrc/stik.asset", stage/"bin/stik_stream", xdo)
        # A broken producer can keep stdout open without sending a pose.
        sleeper = stage/"sleep"
        sleeper.write_text("#!/bin/sh\nexec sleep 60\n")
        sleeper.chmod(0o700)
        result = subprocess.run([stage/"bin/shadow_lab", stage/"share/openrc/stik.asset", "flight",
                                 "--pilot="+str(sleeper)], timeout=12, capture_output=True, text=True)
        require(result.returncode==1 and "pilot channel stalled" in result.stderr, "unbounded startup")


if __name__ == "__main__":
    main()
