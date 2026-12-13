"""Scripted commands through two concurrently running standalone processes. No pose tape."""
import math
import os
from pathlib import Path
import re
import subprocess
import sys

COMMANDS = b"""1 step 0.3 0 0.1 0.5
2 pause
3 save
4 step -0.3 0 0.1 0.5
5 reset
6 restore
7 step 0 0 0 1
8 resume
9 step -0.1 0.2 0 0.5
10 pause
"""

EXPECTED = [(0, 1, 1, 0), (1, 1, 1, 1), (5, 2, 1, 0), (6, 2, 2, 1), (9, 2, 2, 2)]


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def main():
    producer, host, source, device, *options = sys.argv[1:]
    require(not options or (device == "metal" and options == ["--window"]), "invalid viewer option")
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
    require("4 refused 1 1 2 paused" in replies and "7 refused 2 2 4 paused" in replies, "missing refusal")
    verified = [line for line in result.splitlines() if line.startswith("verified=")]
    expected = [f"verified={i} input={request} run={run} branch={branch} operation={i} tick={tick}"
                for i, (request, run, branch, tick) in enumerate(EXPECTED, 1)]
    require(verified == expected and "PASS 5 submissions" in result, "wrong command-to-frame ordering")
    require(not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", result), "GPU validation failed")
    if device == "metal":
        require("Metal API Validation Enabled" in result, "no Metal validation")
        reports = [line for line in result.splitlines() if line.startswith("presented=")]
        if options:
            require(len(reports) == len(expected) and "Metal presentation callbacks verified" in result,
                    "missing Metal display feedback")
            previous, last = -1, 0.
            for stamp, line in enumerate(reports, 1):
                fields = dict(field.split("=") for field in line.split())
                drawable, shown = int(fields["drawable"]), float(fields["host_seconds"])
                require(int(fields["presented"]) == stamp and drawable > previous and
                        math.isfinite(shown) and shown > last, "invalid Metal display feedback")
                previous, last = drawable, shown
        else:
            require(not reports and "offscreen, display unmeasured" in result, "false display receipt")
    print("PASS scripted live pipe, two held refusals and five verified frames via", Path(host).name)


if __name__ == "__main__":
    main()
