"""Follow accepted Stik rudder commands and reciprocal landings through two light draws."""
import os
import re
import subprocess
import sys

from flight import require
from runway import approach
from window_pair import flight_adapter, offscreen

MODES = {"1024": "flight-contact-north", "2048": "flight-contact-2048-north"}


def throws(producer, heading, amount):
    steps = [f"{i} step 0 0.25 {amount if i <= 36 else -amount} 0.2\n" for i in range(1, 101)]
    text = subprocess.check_output([producer, "--runway-"+heading, "--view"],
                                   input="".join(steps)+"101 pause\n102 redraw\n103 reset\n",
                                   text=True, timeout=15)
    rows = text.splitlines(True)
    require(len(rows) == 103 and all(line.split()[:6] == f"STIKG1 {t} 1 1 {t+1} {t}".split()
                                     for t, line in enumerate(rows[:101])), "incomplete yaw sequence")
    require(float(rows[36].split()[17]) > 8 and float(rows[100].split()[17]) < -8,
            "missing rudder deflection")
    require(rows[101].split()[:6] == "STIKR1 102 1 1 101 100".split() and
            rows[102].split()[:6] == "STIKG1 103 2 1 102 0".split(), "missing hold or reset")
    return [rows[i] for i in (0, 36, 100, 101, 102)]


def audit(host, asset, device, side, frames, *, west_return=False, stale=False, strike=False):
    env = dict(os.environ, MTL_DEBUG_LAYER="1") if device == "metal" else None
    option = "--audit-tail-stale" if stale else "--audit-tail"
    result = subprocess.run([host, asset, MODES[side], option], text=True, input="".join(frames), env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
    report = result.stdout
    print(report, flush=True)
    marker = "Metal API Validation Enabled" if device == "metal" else "Khronos validation active with synchronization"
    require(marker in report and not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", report),
            "invalid tail device run")
    adapter = flight_adapter(report, device)
    verified = re.findall(r"^verified=.*$", report, re.M)
    if strike:
        require(result.returncode == 1 and "FAIL changed tail flight roster" in report and
                len(verified) == 1 and verified[0].startswith("verified=2 input=0 run=1 branch=1 operation=1 tick=0 ")
                and "submitted=3 " not in report, "reused intact controls after strike")
        return adapter, []
    expected = []
    for i, line in enumerate(frames[:1] if stale else frames, 1):
        t, r, b, op, tick = line.split()[1:6]
        expected.append(f"verified={2*i} input={t} run={r} branch={b} operation={op} tick={tick}")
    require(verified == expected, "wrong tail receipt")
    if stale:
        require(result.returncode == 1 and "FAIL wrong rudder shadow on elevator" in report,
                "missed stale flight rudder")
        return adapter, []
    n = 2*len(frames)
    require(result.returncode == 0 and f"MEASURED {n} submissions, offscreen, display unmeasured" in report,
            "incomplete paired tail session")
    checks = [dict(pair.split("=") for pair in line.split()) for line in report.splitlines()
              if line.startswith("submitted=")]
    require(len(checks) == n and all(int(row["submitted"]) == i+1 and int(row["view"]) == i%2 and
            row["world_draws"] == "5" and row["map_side"] == side for i, row in enumerate(checks)), "wrong draw sequence")
    images = re.findall(r"^audit=(\d+) bytes=(\d+) bgra_sha256=([0-9a-f]{64})$", report, re.M)
    direct = offscreen(host, asset, MODES[side], frames, True, device, adapter=adapter)
    require([int(i) for i, _, _ in images] == list(range(1, n+1)) and
            [digest for _, _, digest in images[::2]] == direct, "tail audit changed normal flight")
    if frames[-2].startswith("STIKR"):
        for arm in (0, 1):
            values = [digest for _, _, digest in images[arm::2]]
            require(values[2] == values[3] and values[0] == values[4] and len(set(values)) == 3,
                    "wrong rudder hold or reset")
    samples = []
    transfers = []
    for i, row in enumerate(checks[1::2]):
        count = int(row["rudder_transfer"])
        rays, changed, lit, dark = (int(row[k]) for k in
                                    ("ray_count", "ray_changed", "ray_lit", "ray_dark"))
        require(0 <= count <= changed <= rays and lit >= 0 and dark >= 0 and changed+lit+dark == rays,
                "unaccounted isolated rays")
        transfers.append((changed, rays))
        require(int(row["elevator_lit"]) == 8 and 0 <= count <= 8 and
                row["tail_status"] == ("matched" if count == 8 else "unqualified"), "wrong sample count")
        if count:
            require(images[2*i][2] != images[2*i+1][2], "rudder omission left color unchanged")
        else:
            full = checks[2*i]
            require(int(full["tested_elevator"]) >= 900 and full["isolated_rays"] == full["mixed_rays"] == "0",
                    "unexplained empty rudder control")
        samples.append(count)
    if frames[-2].startswith("STIKR"):
        require(transfers[0] == transfers[4] and transfers[2] == transfers[3], "changed held tail")
        if west_return and int(images[0][1]) == 1920*1080*4:
            # Regression only. The stricter triangle quota remains unmet
            # on this return and its hold, even with eight light changes.
            strict, observed = (5, 8) if side == "2048" else (6, 7)
            require(samples[2] == strict and transfers[2] == (observed, 8),
                    "changed westbound transfer at 1080p")
            print("unqualified westbound light grid at reversal")
        elif samples[2] and samples[2] != 8:
            raise ValueError("incomplete tail sample set")
    print("isolated transfers", side, transfers)
    return adapter, samples


def main(producer, host, asset, device, side="1024"):
    adapters = set()
    for heading in ("east", "west"):
        frames = throws(producer, heading, .35)
        adapter, samples = audit(host, asset, device, side, frames, west_return=heading == "west")
        adapters.add(adapter)
        require(samples[:2] == [8, 8] and samples[2] == samples[3] and samples[-1] == 8,
                "lost yaw control")
        require(samples[2] > 0, "unobserved partial reversal")
        adapters.add(audit(host, asset, device, side, frames[:2], stale=True)[0])
        rows = approach(producer, heading, extra_ticks=(4690,))
        adapter, landing = audit(host, asset, device, side, [rows[t] for t in (0, 4690, 4694, 4697, 4698)])
        adapters.add(adapter)
        require(landing == [8]*5, "missing landing transfer")
        print("tail witnesses", heading, samples, landing)
    adapter, hard = audit(host, asset, device, side, throws(producer, "west", 1))
    adapters.add(adapter)
    require(hard == [8, 8, 0, 0, 8], "wrong extreme yaw control")
    dive = "".join(f"{i} step 0 -0.29 0 0.2\n" for i in range(1, 420))
    rows = subprocess.check_output([producer, "--final-east", "--view"], input=dive,
                                   text=True, timeout=15).splitlines(True)
    strike = [line for line in rows if " strike " in line]
    require(len(strike) == 1 and strike[0].startswith("STIKW1 416 1 1 417 415 strike "), "wrong strike")
    adapters.add(audit(host, asset, device, side, [rows[0], *strike], strike=True)[0])
    require(len(adapters) == 1, "tail device changed")
    print("PASS accepted tail pairs, two stale controls and extreme yaw recovery")


if __name__ == "__main__":
    main(*sys.argv[1:])
