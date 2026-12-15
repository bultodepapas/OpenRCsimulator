"""Scripted commands through two concurrently running standalone processes. No pose tape."""
import math
import os
from pathlib import Path
import re
import subprocess
import sys

COMMANDS = b"""1 restore
2 step 0.3 0 0.1 0.5
3 pause
4 save
5 step -0.3 0 0.1 0.5
6 redraw
7 reset
8 restore
9 redraw
10 step 0 0 0 1
11 restore
12 redraw
13 resume
14 step -0.1 0.2 0 0.5
15 pause
16 redraw
"""

# Request, run, branch, operation, tick. A redraw increments only the viewer stamp.
EXPECTED = [
    (0, 1, 1, 1, 0), (2, 1, 1, 2, 1), (6, 1, 1, 2, 1),
    (7, 2, 1, 3, 0), (8, 2, 2, 4, 1), (9, 2, 2, 4, 1),
    (11, 2, 3, 5, 1), (12, 2, 3, 5, 1), (14, 2, 3, 6, 2), (16, 2, 3, 6, 2),
]


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def direct_draws(lines, redraws, ground=False, audit_bytes=0, withdrawn=(), shadows=True, batches=None):
    actual = [line for line in lines if line.startswith("submitted=")]
    expected = []
    source = 0
    for index, redraw in enumerate(redraws, 1):
        retired = index in withdrawn
        if not redraw:
            source = 0 if retired or not shadows else index
        ranges = (0 if retired else 5) if batches is None else batches[index-1]
        writes = 0 if redraw or not shadows else ranges
        plane = f" ground_draws={writes}" if ground else ""
        expected.append(f"submitted={index} depth_source={source}{plane} caster_draws={writes} "
                        f"eye_draws={ranges+1} color_targets=1 readback_bytes={audit_bytes}")
    require(actual == expected and expected, "wrong depth source or direct passes")


def main():
    producer, host, source, device, *options = sys.argv[1:]
    direct = options in (["--present"], ["--color-only"], ["--overlap"])
    visible = options in (["--present"], ["--window"], ["--overlap"])
    require(not options or options == ["--present"] or
            (device == "metal" and (direct or visible)), "invalid viewer option")
    env = os.environ.copy()
    if device == "metal":
        env["MTL_DEBUG_LAYER"] = "1"
    with subprocess.Popen([producer, "--live-view"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE) as owner:
        try:
            with subprocess.Popen([host, source, "flight", *options], env=env, stdin=owner.stdout,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as consumer:
                owner.stdout.close()
                try:
                    owner.stdin.write(COMMANDS)
                    owner.stdin.close()
                    result = consumer.communicate(timeout=60)[0].decode("utf-8")
                finally:
                    if consumer.poll() is None:
                        consumer.kill()
                print(result)
                require(consumer.returncode == 0, "flight host failed")
            require(owner.wait(timeout=5) == 0, "producer failed")
            replies = owner.stderr.read().decode("utf-8").splitlines()
        finally:
            if owner.poll() is None:
                owner.kill()
    require(set(replies) == {"1 refused 1 1 1 invalid", "5 refused 1 1 2 paused", "10 refused 2 2 4 paused"},
            "unexpected refusal set")
    submissions = [line for line in result.splitlines() if line.startswith("submitted=")]
    require(len(submissions) == len(EXPECTED), "missing submission")
    planes = [line for line in result.splitlines() if line.startswith("camera_plane=")]
    if direct:
        require(not planes and "verified=" not in result and "eye_px=" not in result, "unexpected pixel comparison")
        direct_draws(submissions, [request in (6, 9, 12, 16) for request, *_ in EXPECTED])
    else:
        require(len(planes)==1, "expected one camera probe report")
        match = re.fullmatch(r"camera_plane=(\S+) subpixel_bits=(\d+)",planes[0])
        require(match, "invalid camera probe report")
        plane,bits = match[1],int(match[2])
        require(bits>=8 and (device!="metal" or bits==8), "wrong camera grid precision")
        require(plane in ("projected","snapped") if bits<=10 else plane=="snapped-unprobed",
                "wrong camera probe result for grid precision")
        metrics = [line.split(" pose=", 1)[1] for line in submissions]
        for index in (2, 5, 6, 7, 9):
            require(metrics[index] == metrics[index-1], f"changed display at held sample {index}")
    stage = "rendered" if direct else "verified"
    verified = [line for line in result.splitlines() if line.startswith(("verified=", "rendered="))]
    expected = [f"{stage}={i} input={request} run={run} branch={branch} operation={operation} tick={tick}"
                for i, (request, run, branch, operation, tick) in enumerate(EXPECTED, 1)]
    require(verified == expected and f"PASS {len(expected)} submissions" in result, "wrong command-to-frame ordering")
    require(not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", result), "GPU validation failed")
    if device == "metal":
        require("Metal API Validation Enabled" in result, "no Metal validation")
        reports = [line for line in result.splitlines() if line.startswith("presented=")]
        startup = [line for line in result.splitlines() if line.startswith("startup=")]
        if visible:
            require(len(reports) == len(expected) and "Metal presentation callbacks verified" in result,
                    "missing Metal display feedback")
            pixels = re.search(r"screen_backing=(\d+x\d+) internal=(\d+x\d+)", result)
            require(pixels and f"target={pixels[2]} window=1" in result and 1 <= len(startup) <= 3,
                    "missing window or startup geometry")
            previous, last = -1, 0.
            for index, line in enumerate(startup):
                fields = dict(field.split("=") for field in line.split())
                drawable, shown = int(fields["drawable"]), float(fields["host_seconds"])
                require(int(fields["startup"]) == index and drawable > previous and
                        fields["drawable_px"] == pixels[2] and math.isfinite(shown) and
                        (shown > 0 if index == len(startup)-1 else shown == 0), "invalid startup receipt")
                previous, last = drawable, shown
            for stamp, line in enumerate(reports, 1):
                fields = dict(field.split("=") for field in line.split())
                drawable, shown = int(fields["drawable"]), float(fields["host_seconds"])
                require(int(fields["presented"]) == stamp and drawable > previous and
                        math.isfinite(shown) and shown > last, "invalid Metal display feedback")
                previous, last = drawable, shown
        else:
            require(not reports and not startup and "offscreen, display unmeasured" in result, "false display receipt")
    print("PASS scripted live pipe, rejected restore, paused steps and four redraws via", Path(host).name)


if __name__ == "__main__":
    main()
