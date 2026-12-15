"""Reject a substituted producer, missing history and incorrect received poses."""
from pathlib import Path
import shutil
import subprocess
import struct
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch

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

    def reject(reason, log=trace, records=observed, expected=digest, source=program):
        try:
            replay(source,expected,log,records)
        except ValueError as error:
            require(reason in str(error), f"wrong rejection: {error}")
            return
        raise ValueError("invalid replay passed")

    binding = f"STIKBUILD1 {digest} nk-stage-rk4 standalone-cpp --soft 1 keys -"
    require(trace.splitlines().count(binding)==1, "missing capture identity")
    with TemporaryDirectory() as directory:
        copy = Path(directory)/Path(program).name
        shutil.copy(program,copy)
        require(replay(copy,digest,trace,observed)==poses, "replay depends on executable location")
        # Never execute a modified binary, even if given its current digest.
        changed = copy.with_name("changed-"+copy.name)
        changed.write_bytes(copy.read_bytes()+b"changed")
        with patch("subprocess.run",side_effect=AssertionError("launched unverified producer")):
            reject("producer identity",expected="0"*64)
            reject("recorded producer identity",expected=identity(changed),source=changed)
            for replacement in ("",binding+"\n"+binding,binding.replace(digest,"0"*64),
                                binding.replace("rk4","rk2"),binding.replace("cpp","other"),
                                binding.replace("keys","axes"),binding.replace("--soft","--runway")):
                reject("producer identity",log=trace.replace(binding,replacement))
            reject("misplaced producer identity",log=trace.replace(binding,"")+"\n"+binding)

    reject("incomplete command",log="\n".join(row for row in trace.splitlines() if " held " not in row))
    reject("different decision",log=trace.split("STIKC1_END")[0])
    reject("different decision",log=trace.replace("STIKE1_END 3 ","STIKE1_END 4 "))
    reject("different decision",log=trace.replace("6 command paused","6 command accepted"))
    states = [line for line in trace.splitlines() if line.startswith("STIKSTATE1 ")]
    require(len(states)==6 and states[1].split()[2:]==states[3].split()[2:] and
            states[0].split()[2:]==states[-1].split()[2:], "checkpoint or initial state changed")
    reject("incomplete solver",log=trace.replace(states[2],""))
    reject("invalid solver",log=trace.replace(states[2],states[1]))
    # Change only the least significant bit of a load, leaving the visible
    # pose and command histories intact.
    altered = states[2][:-1]+format(int(states[2][-1],16)^1,"x")
    reject("different solver state at operation 3",log=trace.replace(states[2],altered))
    # Compare the binary fields with the independent decimal diagnostics.
    plain = subprocess.run([program,"--soft","--keyboard"],input="1 keys 2\n2 keys 2\n",
                           capture_output=True,check=True,text=True,timeout=5)
    require(len(plain.stdout.splitlines())==3, "missing decimal diagnostics")
    for row,state in zip(plain.stdout.splitlines(),states[:3]):
        values = [float(x) for x in row.split()[7:-4]]
        words = bytes.fromhex(state.split()[-1])
        expected = struct.pack(">53d",*values)
        require(words[40*8:44*8]+words[:40*8]+words[44*8:47*8]+words[50*8:]==expected,
                "solver fields differ from owner diagnostics")
    reject("missing session boundary",records=observed[:-1])
    reject("changed observed pose",records=[observed[0],observed[1]+"0",*observed[2:]])
    reject("reordered",records=[observed[0],observed[2],observed[1],*observed[3:]])
    # H is an attempt, never permission to invent a pilot at startup.
    bad = subprocess.run([program,"--soft","--incidents","--replay-view"],input=b"H\n",
                         capture_output=True, timeout=5)
    require(bad.returncode==2 and b"STIKC1_END" not in bad.stderr, "replayed unarmed input")
    for request in (b"B1 reset\n",b"B1 redraw extra\n",b"B2 redraw\n"):
        bad = subprocess.run([program,"--soft","--incidents","--replay-view"], input=request,
                             capture_output=True, timeout=5)
        require(bad.returncode==2 and b"STIKC1_END" not in bad.stderr, "invalid transport override")
    print("PASS clocked command replay, checkpoint, held sample and rejected substitutions")


if __name__=="__main__":
    main(sys.argv[1])
