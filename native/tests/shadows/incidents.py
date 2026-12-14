"""Q17/Q29. Keep sealed damage even when reset replaces every damaged pose."""
import os
import subprocess
import sys
import time

from flight import require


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


def blocked(program):
    # First let the reader install the initial pose. Fill the rest of
    # the pipe before starting the clock, on macOS as well as Linux.
    reader, writer = os.pipe()
    with os.fdopen(reader,"rb",buffering=0) as poses, os.fdopen(writer,"wb",buffering=0) as sink:
        with subprocess.Popen([program,"--final-east","--incidents","--live-view"],
                              stdin=subprocess.PIPE,stdout=sink,stderr=subprocess.PIPE) as child:
            try:
                require(poses.readline().startswith(b"STIKW1 0 "), "missing initial pose")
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
                child.stdin.write(b"2 reset\n")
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
                require(records(child.stderr.read().decode())==trace("--final-east",1,1,2),
                        "lost incident under backpressure")
                print("PASS strike and hull across reset with",count,"queued bytes")
            finally:
                if child.poll() is None:
                    child.kill()


def main(program):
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
