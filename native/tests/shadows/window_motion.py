"""Manual Metal display check. Keep the actual window visible for each arm."""
import math
import os
from pathlib import Path
from queue import Queue
import re
import subprocess
import sys
from tempfile import TemporaryFile
import threading
import time

from flight import require
import window_clock


def run(prefix, option):
    """Send the next command only after observing the preceding display."""
    viewer = [prefix / "bin/shadow_lab", prefix / "share/openrc/stik.asset", "flight-contact", option]
    env = dict(os.environ, MTL_DEBUG_LAYER="1")
    lines = []
    queue = Queue()

    def read(pipe):
        for line in pipe:
            queue.put(line.rstrip())
        queue.put(None)

    def shown(request):
        stamp = None
        deadline = time.monotonic() + 12
        while True:
            line = queue.get(timeout=max(0., deadline-time.monotonic()))
            require(line is not None, "ended before display")
            print(line)
            lines.append(line)
            if line.startswith("rendered=") and f" input={request} " in line:
                stamp = line.split()[0].split("=")[1]
            if stamp and line.startswith(f"presented={stamp} "):
                return

    bounds = [window_clock.calibrate()]
    with TemporaryFile(mode="w+") as source, subprocess.Popen(
            [prefix / "bin/stik_stream", "--soft", "--timed-view"], stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, stderr=source, text=True) as owner:
        try:
            with subprocess.Popen(viewer, stdin=owner.stdout, stdout=subprocess.PIPE, env=env,
                                  stderr=subprocess.STDOUT, text=True) as host:
                owner.stdout.close()
                reader = threading.Thread(target=read, args=(host.stdout,), daemon=True)
                reader.start()
                try:
                    shown(0)  # No second frame to provoke the callback.
                    bounds.append(window_clock.calibrate())
                    sent = window_clock.now()
                    owner.stdin.write("1 step 0 0 0 0.3\n")
                    owner.stdin.flush()
                    for i in range(1, 9):
                        time.sleep(max(0., (sent + 300_000_000*i - window_clock.now())/1e9))
                        bounds.append(window_clock.calibrate())
                    owner.stdin.write("2 pause\n3 redraw\n")
                    owner.stdin.flush()
                    shown(3)
                    bounds.append(window_clock.calibrate())
                    owner.stdin.write("4 reset\n")
                    owner.stdin.close()
                    shown(4)
                    require(host.wait(timeout=5) == 0, "failed viewer")
                    reader.join(timeout=5)
                    require(not reader.is_alive(), "stuck display reader")
                    while (line := queue.get_nowait()) is not None:
                        print(line)
                        lines.append(line)
                finally:
                    if host.poll() is None:
                        host.kill()
            require(owner.wait(timeout=5) == 0, "invalid command")
            source.seek(0)
            trace = source.read().splitlines()
        finally:
            if owner.poll() is None:
                owner.kill()
    bounds.append(window_clock.calibrate())
    print(f"write_ns {sent}")
    for a,b in bounds:
        print(f"clock_offset_ns {a} {b}")
    for line in trace:
        print(line)
    return lines, (trace, bounds, sent)


def analyze(lines, option):
    text = "\n".join(lines)
    require("Metal API Validation Enabled" in text and "mode=flight-contact" in text and
            "window=1" in text and not re.search("Metal Validation|MTLDebug|unpresented=|FAIL", text),
            "invalid Metal session")
    poses, times = [], []
    coalesced = 0
    drawable = -1
    peak = 0
    for line in lines:
        if line.startswith("coalesced="):
            coalesced += int(line.split()[0].split("=")[1])
        elif line.startswith("rendered="):
            row = dict(field.split("=") for field in line.split())
            require(int(row["rendered"]) == len(poses)+1 and row["strike"] == "0", "invalid frame")
            poses.append(tuple(int(row[x]) for x in ("input", "run", "branch", "operation", "tick")))
            peak = max(peak, len(poses)-len(times))
        elif line.startswith("presented="):
            row = dict(field.split("=") for field in line.split())
            t = float(row["host_seconds"])
            require(int(row["presented"]) == len(times)+1 <= len(poses) and
                    int(row["drawable"]) > drawable and math.isfinite(t) and
                    t > (times[-1] if times else 0), "wrong presentation order")
            drawable = int(row["drawable"])
            times.append(t)
    require(len(times) == len(poses) >= 5 and f"PASS {len(times)} submissions" in text and
            text.count("ground_draws=5 caster_draws=5 eye_draws=6 color_targets=1 readback_bytes=0") == len(times),
            "incomplete direct presentation")
    require(peak == (2 if option == "--overlap" else 1), "did not exercise the requested schedule")
    require(poses[0] == (0,1,1,1,0), "unexpected initial pose")
    last = 0
    for pose in poses[1:-2]:
        tick = pose[-1]
        require(tick > last and pose == (1,1,1,tick+1,tick), "regressed motion")
        last = tick
    require(last == len(times)-3+coalesced and poses[-2:] == [(3,1,1,last+1,last), (4,2,1,last+2,0)],
            "lost operation, redraw or reset")
    motion = times[1:-2]
    gaps = [b-a for a,b in zip(motion, motion[1:])]
    return poses, times, (f"{option} motion={len(motion)} ticks={last} coalesced={coalesced} peak={peak} "
                          f"first_to_last_s={motion[-1]-motion[0]:.6f} max_interval_ms={1000*max(gaps):.3f}")


if __name__ == "__main__":
    root, mode = sys.argv[1:]
    require(mode in ("--present", "--overlap"), "expected installation root and --present or --overlap")
    lines, (trace, bounds, sent) = run(Path(root).resolve(), mode)
    poses, times, detail = analyze(lines, mode)
    result = window_clock.join(trace, poses, times, bounds, sent)
    print("PASS", detail, *(f"{key}={value}" for key,value in result.items()))
