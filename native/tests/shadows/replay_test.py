"""Reject a substituted producer, missing history and incorrect received poses."""
from pathlib import Path
import shutil
import subprocess
import struct
import sys
from tempfile import TemporaryDirectory, TemporaryFile
from unittest.mock import patch

from flight import require
from replay_trace import identity, replay


def stalled(program, digest, wire):
    # Wait for the producer to finish before reading even the first pose.
    with TemporaryFile(mode="w+") as report, subprocess.Popen(
            [program, "--club", "--incidents", "--timed-view"], stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, stderr=report, text=True) as child:
        try:
            child.stdin.write(wire)
            child.stdin.close()
            require(child.wait(timeout=10)==0, "stalled Club reader blocked exit")
            report.seek(0)
            observed = child.stdout.read().splitlines()
            return observed, replay(program, digest, report.read(), observed)
        finally:
            if child.poll() is None:
                child.kill()


def club(program, digest):
    if sys.platform.startswith("linux"):
        # Only initialization and the last sample should drain on EOF.
        wire = "".join(f"{i} step 0 0 0 0\n" for i in range(1, 121))
        observed, poses = stalled(program, digest, wire)
        require(len(poses)==121 and observed==[poses[0], poses[-1]], "stale Club backlog")
        # A pause must promote the pending sample before the next redraw.
        observed, poses = stalled(program, digest, "1 step 0 0 0 0\n2 pause\n3 redraw wide\n4 reset\n")
        require(observed==poses and len(poses)==4 and poses[2].startswith("STIKR2 3 "),
                "lost paused Club redraw")
        # Closing a pipe with initialization still queued leaves bytes
        # visible to FIONREAD. Keep stdin open to rule out an EOF exit.
        import select
        with subprocess.Popen([program, "--club", "--timed-view"], stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as child:
            try:
                require(select.select([child.stdout], [], [], 5)[0], "missing Club launch")
                child.stdout.close()
                child.stdin.write(b"1 step 0 0 0 0\n")
                child.stdin.flush()
                require(child.wait(timeout=5)==1, "lost Club reader not detected")
            finally:
                if child.poll() is None:
                    child.kill()

    # Keep the aircraft at idle beyond the short trace capacity, then
    # open the throttle, save the loaded wheels and cross a reset.
    wire = ("C1 keys 0\n"+"H\n"*8192+"C2 keys 128\n"+"H\n"*239+
            "C3 pause\nC4 save\nC5 reset\nC6 restore\nC7 resume\nC8 keys 0\n")
    result = subprocess.run([program,"--club","--keyboard","--articulated","--incidents","--replay-view"],
                            input=wire, text=True, capture_output=True, check=True, timeout=25)
    frames = result.stdout.splitlines()
    poses = replay(program,digest,result.stderr,frames)
    require(len(poses)==8437 and all(len(p)<512 and p.startswith("STIKL") for p in poses),
            "incomplete Club replay")

    def unpack(frame):
        return struct.unpack(">23d", bytes.fromhex(frame.split()[7][1:]))

    initial, idle, rolling, reset, restored, resumed = map(unpack,
        [poses[0], poses[8193], poses[-4], poses[-3], poses[-2], poses[-1]])
    require(initial==reset and initial[11]==idle[11]==0 and min(initial[-3:])>0 and
            abs(idle[1]-initial[1])<.001 and rolling[1]>idle[1] and rolling[11]>.49,
            "bad ground start, idle drift or missing roll")
    require(poses[-2].startswith("STIKL2 ") and rolling==restored and
            resumed[1]>rolling[1] and resumed[11]==rolling[11], "lost Club checkpoint")


def main(program):
    digest = identity(program)
    club(program,digest)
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
