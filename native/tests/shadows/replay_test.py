"""Reject a substituted producer, missing history and incorrect received poses."""
import subprocess
import sys

from flight import require
from replay_trace import identity, replay


def main(program):
    digest = identity(program)
    wire = ("1 restore\n2 resume\n3 keys 2\n4 save\n5 pause\n6 keys 4\n7 redraw\n"
            "8 restore\n9 redraw\n10 resume\n11 keys 0\n12 pause\n13 reset\n")
    live = subprocess.run([program,"--soft","--keyboard","--incidents","--timed-view"],
                          input=wire, text=True, capture_output=True, timeout=10)
    require(live.returncode==0, "keyboard trace failed")
    trace, observed = live.stderr, live.stdout.splitlines()
    poses = replay(program,digest,trace,observed)
    # Save does not disarm the first command. The held tick after save
    # must not move the saved checkpoint, and pause rejects input 6.
    require([p.split()[1:6] for p in poses]==[
        row.split() for row in ("0 1 1 1 0","3 1 1 2 1","3 1 1 3 2","7 1 1 3 2",
                                "8 1 2 4 1","9 1 2 4 1","11 1 2 5 2","13 2 1 6 0")],
            "incorrect held tick or recovered checkpoint")

    def reject(reason, log=trace, records=observed, expected=digest):
        try:
            replay(program,expected,log,records)
        except ValueError as error:
            require(reason in str(error), f"wrong rejection: {error}")
            return
        raise ValueError("invalid replay passed")

    reject("producer identity",expected="0"*64)
    reject("incomplete command",log="\n".join(row for row in trace.splitlines() if " held " not in row))
    reject("different decision",log=trace.split("STIKC1_END")[0])
    reject("different decision",log=trace.replace("STIKE1_END 3 ","STIKE1_END 4 "))
    reject("different decision",log=trace.replace("6 command paused","6 command accepted"))
    reject("missing session boundary",records=observed[:-1])
    reject("changed observed pose",records=[observed[0],observed[1]+"0",*observed[2:]])
    reject("reordered",records=[observed[0],observed[2],observed[1],*observed[3:]])
    # H is an attempt, never permission to invent a pilot at startup.
    bad = subprocess.run([program,"--soft","--incidents","--replay-view"],input=b"H\n",
                         capture_output=True, timeout=5)
    require(bad.returncode==2 and b"STIKC1_END" not in bad.stderr, "replayed unarmed input")
    print("PASS clocked command replay, checkpoint, held sample and rejected substitutions")


if __name__=="__main__":
    main(sys.argv[1])
