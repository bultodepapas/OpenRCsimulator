"""Buffer clocked endpoints, then deliver them together to the direct host."""
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryFile

from flight import direct_draws, require
from window_pair import flight_adapter, offscreen


def held(producer):
    with subprocess.Popen([producer, "--live-view"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, text=True) as session:
        try:
            rows = [session.stdout.readline()]
            session.stdin.write("1 step 0 0 0 0.3\n")
            session.stdin.flush()
            for _ in range(64):
                rows.append(session.stdout.readline())
            session.stdin.write("2 pause\n3 redraw\n4 redraw\n5 reset\n")
            session.stdin.close()
            rows.extend(session.stdout)
            require(session.wait(timeout=5) == 0 and not session.stderr.read(), "failed clocked command")
        finally:
            if session.poll() is None:
                session.kill()
    require(rows[0].split()[6]=="initialize" and rows[-3].startswith("STIKR1 3 ") and
            rows[-2].startswith("STIKR1 4 ") and
            rows[-1].split()[6]=="reset", "missing clocked boundaries")
    for tick, line in enumerate(rows[1:-3], 1):
        require(line.split()[:7] == ["STIKA1", "1", "1", "1", str(tick+1), str(tick), "step"],
                "incomplete held-command tape")
    return rows


def main():
    producer, host, source, device = sys.argv[1:]
    rows = held(producer)
    count = len(rows)-4
    require(64 <= count <= 128 and len("".join(rows)) < 65536, "unbounded clocked sample")
    option = "--color-only" if device=="metal" else "--present"
    env = os.environ.copy()
    if device=="metal":
        env["MTL_DEBUG_LAYER"] = "1"

    def show(tape, rejected=False):
        # A regular file makes one complete input burst available on both hosts.
        with TemporaryFile() as incoming:
            incoming.write("".join(tape).encode("ascii"))
            incoming.seek(0)
            trial = subprocess.run([host,source,"flight",option], stdin=incoming, text=True, env=env,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
        text = trial.stdout
        print(text)
        require(trial.returncode == int(rejected) and not re.search(
            "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug",text), "device failure")
        if device=="metal":
            require("Metal API Validation Enabled" in text,"missing Metal validation")
        return text

    output = show(rows)
    require(f"coalesced={count-1} input=1 operation={count+1} tick={count}\n" in output and
            "PASS 5 submissions" in output,"missed held-command group")
    direct_draws(output.splitlines(), [False, False, True, True, False])
    expected = [(0,1,1,0),(1,1,count+1,count),(3,1,count+1,count),(4,1,count+1,count),(5,2,count+2,0)]
    require([line for line in output.splitlines() if line.startswith("rendered=")] ==
            [f"rendered={i} input={request} run={run} branch=1 operation={op} tick={tick}"
             for i,(request,run,op,tick) in enumerate(expected,1)],"stale frame or missing redraw")
    # Replaying the same request for an image audit must preserve every tick,
    # even though the live direct host collapses that burst to its last pose.
    burst = rows[:5]
    adapter = flight_adapter(output,device)
    checked = offscreen(host,source,"flight",burst,False,device,adapter=adapter)
    require(checked==offscreen(host,source,"flight",burst,True,device,adapter=adapter),
            "held-command audit skipped or changed a pose")
    broken = rows[32].split()
    broken[14] = "75"
    rows[32] = " ".join(broken)+"\n"
    fault = show(rows,True)
    require("FAIL surface beyond throw" in fault and "rendered=2" not in fault and
            "coalesced=" not in fault,"unvalidated superseded command")
    print("PASS clocked backlog and rejected intermediate pose via",Path(host).name)


if __name__ == "__main__":
    main()
