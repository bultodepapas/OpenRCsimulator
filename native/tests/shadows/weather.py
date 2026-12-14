"""Check the clocked compact crosswind poses through a direct viewer."""
import os
import re
import struct
import subprocess
import sys

from flight import direct_draws, require

COMMANDS = """1 step 0 0 0 0.2
2 pause
3 save
4 reset
5 restore
6 redraw
7 resume
8 step 0 0 0 0.2
9 pause
"""
DIGEST = "d57e670cebcf8ba3930b66b4e7fd4907421db05d63a1d20c9f9b5ee480b15e7f"


def check(producer, host, source, device, direction):
    def get(mode, commands=COMMANDS):
        run = subprocess.run([producer, "--final-"+direction, mode], input=commands, capture_output=True,
                             text=True, check=True, timeout=10)
        require(" refused " not in run.stderr, "refused clocked command")
        return run.stdout

    packed = get("--live-view")
    lines = packed.splitlines(keepends=True)
    reference = get("--view").splitlines()
    require(len(lines) == len(reference) == 6 and all(len(line) <= 512 for line in lines), "bad atomic length")
    expected = []
    for line, row in zip(lines, reference):
        fields = row.split()
        if fields[0] == "STIKR1":
            require(line == "STIKR1 6 2 2 4 1\n" and row == line.strip(), "bad hold")
        else:
            items = line.split()
            require(fields[0] == "STIKW1" and items[:7] == fields[:7] and items[7].startswith("@") and
                    bytes.fromhex(items[7][1:]) == struct.pack(">25d", *map(float, fields[7:32])) and
                    items[8:] == fields[32:], "altered packed sample")
            sites = tuple(map(float, fields[7:10] + fields[30:32]))
        expected.append((fields[1:6], sites))
    require(expected[0][1] == expected[2][1] and expected[1][1] == expected[3][1] == expected[4][1]
            and expected[5][1] != expected[1][1] and expected[0][1][3] != expected[0][1][4], "stale weather")
    env = os.environ.copy()
    option = "--present"
    if device == "metal":
        env["MTL_DEBUG_LAYER"] = "1"
        option = "--color-only"
    run = subprocess.run([host, source, "flight-low-north", option], env=env, text=True, input=packed,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=40)
    print(run.stdout)
    require(run.returncode == 0 and "PASS 6 submissions" in run.stdout and not re.search(
        "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", run.stdout), "invalid weather draw")
    if device == "metal":
        require("Metal API Validation Enabled" in run.stdout, "missing Metal validation")
    direct_draws(run.stdout.splitlines(), [False, False, False, False, True, False], ground=True)
    receipts = [dict(item.split("=") for item in line.split()) for line in run.stdout.splitlines()
                if line.startswith("rendered=")]
    require(len(receipts) == len(expected), "missing displayed sites")
    for receipt, (identity, sites) in zip(receipts, expected):
        require([receipt[k] for k in ("input", "run", "branch", "operation", "tick")] == identity and
                receipt["weather_v3"] == DIGEST and receipt["epoch_s"] == "0" and receipt["hz"] == "240" and
                float(receipt["weather_s"]) == int(identity[-1])*(1./240) and
                tuple(float(receipt[k]) for k in ("north_m", "east_m", "down_m", "cg_wind_n", "mast_wind_n")) == sites,
                "wrong frame weather")

    # Drop every pose after launch, including the strike. Restore a
    # terminal checkpoint over a fresh launch, then recover once more.
    commands = "".join(f"{i} step 0 -0.29 0 0.2\n" for i in range(1,420))
    dive = get("--view", commands + "420 save\n421 reset\n422 restore\n423 reset\n").splitlines(True)
    require(dive[-4].startswith("STIKH3 419 1 1 421 419 step hull_contact 24 ") and
            dive[-4].endswith(" 415\n") and dive[-2].split()[7:] == dive[-4].split()[7:],
            "unexpected Club incident")
    for options in ([], [option]):
        run = subprocess.run([host, source, "flight-low-north", *options], env=env, text=True,
                             input=dive[0]+"".join(dive[-4:]), stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, timeout=40)
        print(run.stdout)
        require(run.returncode == 0 and "PASS 5 submissions" in run.stdout and
                run.stdout.count("tick=419 strike=415 roster=withdrawn\n") == 2 and
                run.stdout.count("weather_v3="+DIGEST) == 3 and not re.search(
                    "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", run.stdout),
                "invalid Club withdrawal")
        if device == "metal":
            require("Metal API Validation Enabled" in run.stdout, "missing Metal validation")
        if options:
            direct_draws(run.stdout.splitlines(), [False]*5, ground=True, withdrawn=(2,4))
        else:
            require(run.stdout.count(" eye_px=0 shadow_px=0 runway_px=") == 2, "stale terminal pixels")


if __name__ == "__main__":
    for heading in ("east", "west"):
        check(*sys.argv[1:], heading)
    print("PASS clocked Club weather samples")
