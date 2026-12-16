"""Q17/Q29. Keep sealed damage even when reset replaces every damaged pose."""
import os
from pathlib import Path
import subprocess
import sys
import time
from tempfile import TemporaryDirectory, TemporaryFile

from flight import require
from replay_trace import identity, replay
from recover_journal import recover


START = "STIKE1_ROW 0 1 1 1 1 0 initialize 0 0 0 3 0 active 0"


def records(text):
    return [row for row in text.splitlines() if row.startswith("STIKE1")]


def trace(profile, strike_id, impact_id, reset_id, restore=False):
    rows = [f"STIKE1 {profile} 1 {5 if restore else 4}", START,
            f"STIKE1_ROW {strike_id} 1 1 1 417 415 strike 1 0 2 1 415 active 0",
            f"STIKE1_ROW {impact_id} 1 1 1 421 419 step 2 0 1 0 415 hull_contact 24",
            f"STIKE1_ROW {reset_id} 2 2 1 422 0 reset 0 0 0 3 0 active 0"]
    if restore:
        rows += [f"STIKE1_ROW {reset_id+1} 3 2 2 423 419 restore 0 0 0 0 415 hull_contact 24",
                 "STIKE1_END 3 2 2 423 419 0 0"]
    else:
        rows.append("STIKE1_END 2 2 1 422 0 0 3")
    return rows


def run(program, profile, commands):
    wire = "".join(f"{i} {line}\n" for i,line in enumerate(commands,1))
    def invoke(options):
        return subprocess.run([program,profile,*options,"--view"], input=wire, text=True,
                              capture_output=True, timeout=12)
    comparison = invoke([])
    audit = invoke(["--incidents"])
    require(comparison.returncode==0 and audit.stdout==comparison.stdout, "history changed pose delivery")
    return audit


def outcomes(text):
    rows = [row.split() for row in text.splitlines() if row.startswith("STIKC1")]
    header, *body, end = rows
    require(header[0]=="STIKC1" and int(header[-1])==len(body) and
            end==["STIKC1_END", str(len(body)), body[-1][5], body[-1][8], body[-1][10]],
            "incomplete command history")
    require(all(len(row)==13 and row[:2]==["STIKC1_ROW",str(i)]
                for i,row in enumerate(body,1)), "missing outcome")
    return body


def command_history(program):
    for mode in ("--view","--live-view"):
        for eol in (b"\n",b"\r\n"):
            payload = b"1 save".ljust(256)
            result = subprocess.run([program,"--soft","--incidents",mode], input=payload+eol,
                                    capture_output=True, timeout=5)
            require(result.returncode==0 and bytes.fromhex(outcomes(result.stderr.decode())[-1][-1])==payload,
                    "command boundary or line ending changed")
            result = subprocess.run([program,"--soft","--incidents",mode], input=payload+b" "+eol,
                                    capture_output=True, timeout=5)
            require(result.returncode!=0 and b"STIKC1_END" not in result.stderr,
                    "overlong command trace accepted")
    requests = ["1 save","2 pause","3 resume","4 bad","5 bad","6 bad","7 bad","8 bad","9 bad",
                "9 reset","11 reset","10 pause","11 step 0 0 0 0","12 redraw","13 restore"]
    wire = "\n".join(requests)+"\n"
    for mode in ("--view","--live-view","--timed-view"):
        audit = subprocess.run([program,"--soft","--incidents",mode], input=wire, text=True,
                               capture_output=True, timeout=5)
        require(audit.returncode==0 and [line.split()[0] for line in audit.stdout.splitlines()]==
                ["STIKS1","STIKR1","STIKS1"], "refusal published a pose or reset")
        initial, *commands = outcomes(audit.stderr)
        require(initial[3:5]==["initialize","commit"] and
                [row[3] for row in commands]==["command"]*len(requests) and
                [bytes.fromhex(row[-1]).decode() for row in commands]==requests,
                "lost or substituted command")
        require([row[4] for row in commands]==["accepted"]*3+["invalid"]*8+
                ["accepted","paused","redraw","commit"], "incorrect result")
        require(all(row[5:12]=="1 1 1 1 0 0 3".split() for row in commands[:-1]) and
                commands[-1][5:12]=="2 1 2 2 0 0 3".split(), "wrong command key")
    for profile,limit in (("--soft",8192),("--club",65536)):
        capacity(program,profile,limit)


def capacity(program,profile,limit):
    for count in (limit-1,limit,limit+1):
        audit = run(program,profile,["save"]*(count-1))
        if count<=limit:
            require(audit.returncode==0 and len(outcomes(audit.stderr))==count, "outcome capacity")
        else:
            require(audit.returncode==1 and "incomplete Stik command history" in audit.stderr and
                    "STIKC1_END" not in audit.stderr and not records(audit.stderr), "silent command overrun")


def blocked(program):
    # First let the reader install the initial pose. Fill the rest of
    # the pipe before starting the clock, on macOS as well as Linux.
    digest = identity(program)
    reader, writer = os.pipe()
    with os.fdopen(reader,"rb",buffering=0) as poses, os.fdopen(writer,"wb",buffering=0) as sink:
        with TemporaryDirectory() as directory, TemporaryFile() as log, subprocess.Popen(
                              [program,"--final-east","--journal",str(Path(directory)/"flight"),"--timed-view"],
                              stdin=subprocess.PIPE,stdout=sink,stderr=log) as child:
            try:
                launch = poses.readline()
                require(launch.startswith(b"STIKW1 0 "), "missing initial pose")
                os.set_blocking(writer, False)
                count = 0
                for block in (4096,512,1):
                    while True:
                        try:
                            count += os.write(writer,b"x"*block)
                        except BlockingIOError:
                            break
                # One held command. The owner records the strike at 415
                # and terminal at 419 even if neither reaches the viewer.
                child.stdin.write(b"1 step 0 -0.29 0 0.2\n")
                child.stdin.flush()
                time.sleep(2.25)
                # Paused and otherwise eligible, but reset has not reached
                # the reader. A redraw reference would name an unseen pose.
                child.stdin.write(b"2 reset\n3 pause\n4 redraw\n")
                child.stdin.close()
                time.sleep(.15)
                sink.close()
                queued = bytearray()
                while len(queued)<count:
                    part=poses.read(count-len(queued))
                    require(part, "short pipe filler")
                    queued.extend(part)
                require(queued == b"x"*count and child.wait(timeout=6)==0, "stalled publication failed")
                remaining = poses.read().splitlines()
                require(len(remaining)==1 and remaining[0].startswith(b"STIKW1 2 2 1 422 0 reset "),
                        "lost reset or leaked damaged pose")
                log.seek(0)
                report = log.read().decode()
                require(records(report)==trace("--final-east",1,1,2),
                        "lost incident under backpressure")
                restored = replay(program,digest,report,[launch.decode().strip(),remaining[0].decode()])
                require(len(restored)==422 and restored[416].startswith("STIKW1 1 1 1 417 415 strike ") and
                        restored[420].startswith("STIKH3 1 1 1 421 419 step hull_contact 24 "),
                        "missing replay endpoints across blocked delivery")
                history = outcomes(report)
                marker = f"STIKB1 {len(history)}\n"
                require(marker in report and history[-1][2:5]==["4","command","redraw_unavailable"],
                        "missing redraw backpressure")
                require(recover(program,digest,(Path(directory)/"flight").read_bytes(),report)==
                        (len(history),422,0), "journal lost redraw backpressure")
                try:
                    replay(program,digest,report.replace(marker,""),[launch.decode().strip(),remaining[0].decode()])
                except ValueError as error:
                    require("different decision" in str(error), "wrong missing-backpressure failure")
                else:
                    raise ValueError("replayed blocked redraw without transport evidence")
                endpoints = [r.split()[1:6] for r in report.splitlines() if r.startswith("endpoint_ns ")]
                require([r[2:3]+r[6:10] for r in history if r[4]=="commit"]==endpoints and
                        len(endpoints)==422, "timing and command keys diverged")
                require(history[416][2:12]=="1 strike commit 1 1 1 417 415 1 1".split() and
                        history[-5][2:12]=="1 held commit 1 1 1 421 419 2 0".split() and
                        history[-4][2:12]=="1 held hull_contact 1 1 1 421 419 2 0".split() and
                        history[-3][2:12]=="2 command commit 2 2 1 422 0 0 3".split(),
                        "missed held outcome before recovery")
                print("PASS strike and hull across reset with",count,"queued bytes")
            finally:
                if child.poll() is None:
                    child.kill()


def main(program):
    command_history(program)
    for direction in ("--final-east","--final-west"):
        audit=run(program,direction,["restore","pause","redraw","resume"]+
                  ["step 0 -0.29 0 0.2"]*419+["step 0 0 0 0","save","reset","restore","redraw"])
        require(audit.returncode==0 and records(audit.stderr)==trace(direction,420,423,426,True),
                "bad restored incident sequence")
    audit=run(program,"--runway",["step 0 -0.29 0 0.2"]*801)
    require(audit.returncode==0 and records(audit.stderr)==["STIKE1 --runway 1 3",START,
            "STIKE1_ROW 801 1 1 1 802 801 step 1 0 2 0 0 hull_contact 21",
            "STIKE1_ROW 801 1 1 1 802 801 step 2 1 1 0 0 hull_contact 21",
            "STIKE1_END 1 1 1 802 801 2 0"], "incorrect multi-part ordinal")
    for total in (255,256,257):
        audit=run(program,"--soft",["reset"]*(total-1))
        rows=records(audit.stderr)
        if total<=256:
            require(audit.returncode==0 and len(rows)==total+2 and
                    rows[-1]==f"STIKE1_END {total} {total} 1 {total} 0 0 3", "journal boundary")
        else:
            require(audit.returncode==1 and not rows and "incomplete Stik incident history" in audit.stderr,
                    "silent journal overrun")
    audit=run(program,"--runway",["reset"]*254+["step 0 -0.29 0 0.2"]*801)
    require(audit.returncode==1 and not records(audit.stderr) and
            "incomplete Stik incident history" in audit.stderr, "partial two-role withdrawal")
    if os.name=="posix":
        blocked(program)
    print("PASS ordered ownership, restore, refusals and history capacity")


if __name__=="__main__":
    main(sys.argv[1])
