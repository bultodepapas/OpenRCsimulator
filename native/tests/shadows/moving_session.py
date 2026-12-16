"""Q17/Q29. Lose the initial breakup, resume motion and restore a paused wreck in a live viewer."""
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory, TemporaryFile
from threading import Timer

from aftermath import STEP, check_pair, recovery
from flight import direct_draws, require
from incidents import outcomes
from recover_journal import recover
from replay_trace import identity, replay
from window_pair import flight_adapter
from window_resume import presentation_times


def drive(owner, viewer=None, *, stop_at_restore=False, articulated=False):
    motion = "STIKVA" if articulated else "STIKV4"
    received, selected = [], []

    def send(commands):
        owner.stdin.write(commands)
        owner.stdin.flush()

    def take(prefix, minimum=0):
        for line in owner.stdout:
            require(line.endswith("\n"),"truncated motion record")
            received.append(line[:-1])
            if line.startswith(prefix) and (not minimum or int(line.split()[6][1:])>=minimum):
                return line
        raise ValueError(f"lost motion at {prefix}")

    def show(prefix):
        line = take(prefix)
        selected.append(line)
        if viewer is not None:
            viewer.stdin.write(line)
            viewer.stdin.flush()

    show("STIKG1 0 ")
    send(STEP)
    # The owner continues to sample visual time. The first wreck reaching
    # the viewer must reconstruct the impact and all 17 delayed groups.
    take(f"{motion} 1 ",42)
    send("2 pause\n3 save\n4 redraw\n")
    show(f"{motion} 4 ")
    saved = int(selected[-1].split()[6][1:])
    require(42<=saved<120, "missed the active release window")
    send("5 resume\n")
    take(f"{motion} 5 ",120)
    send("6 pause\n7 redraw\n")
    show(f"{motion} 7 ")
    later = int(selected[-1].split()[6][1:])
    require(120<=later<240,"missed resumed motion")
    # Drain each required pose before a later command can replace it in
    # the owner's deferred slot or refuse a redraw with a pending write.
    for command,prefix in (("8 reset","STIKG1 8 "), ("9 restore",f"{motion} 9 "),
                           ("10 redraw",f"{motion} 10 ")):
        send(command+"\n")
        show(prefix)
    if not stop_at_restore:
        send("11 reset\n")
        owner.stdin.close()
        show("STIKG1 11 ")
        require(not owner.stdout.read(),"extra publication after reset")
    if viewer is not None:
        viewer.stdin.close()
    return received,selected,saved,later


def connected(producer,host,asset,device,option,root,articulated):
    policy = "--articulated" if articulated else "--breakup"
    view = "flight-mesh" if articulated else "flight"
    journal = root/"motion"
    digest = identity(producer)
    env = dict(os.environ,MTL_DEBUG_LAYER="1") if device=="metal" else os.environ
    with TemporaryFile(mode="w+") as trace, TemporaryFile(mode="w+") as report, \
            subprocess.Popen([producer,"--runway",policy,"--journal",journal,"--timed-view"],
                             stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=trace,text=True) as owner, \
            subprocess.Popen([host,asset,view,option],env=env,stdin=subprocess.PIPE,
                             stdout=report,stderr=subprocess.STDOUT,text=True) as viewer:
        deadline = Timer(30,owner.kill)
        deadline.start()
        try:
            received,frames,saved,later = drive(owner,viewer,articulated=articulated)
            require(owner.wait(timeout=8)==0 and viewer.wait(timeout=45)==0,"motion session failed")
        finally:
            deadline.cancel()
            deadline.join()
            for process in (owner,viewer):
                if process.poll() is None:
                    process.kill()
            report.seek(0)
            text = report.read()
            print(text)
        trace.seek(0)
        log = trace.read()
    decisions = outcomes(log)
    require(recover(producer,digest,journal.read_bytes(),log)==(len(decisions),805,0),"incomplete motion journal")
    replay(producer,digest,log,received)
    transfers = [s for s in log.splitlines() if s.startswith("STIKF1 ")]
    require(transfers==["STIKF1 802 1 2 3","STIKF1 802 2 1 3","STIKF1 804 0 0 3"],
            "missing or repeated terminal ownership")
    require([row[4] for row in decisions if row[3]=="command"]==
            ["commit","accepted","accepted","redraw","accepted","accepted","redraw",
             "commit","commit","redraw","commit"], "unexpected pause or restore decision")
    return text,frames,saved,later


def verify(text,frames,saved,later,device,option,view):
    marker = "Metal API Validation Enabled" if device=="metal" else "Khronos validation active with synchronization"
    require(marker in text and "PASS 7 submissions" in text and f" mode={view} " in text and not re.search(
        "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug",text),"incomplete validated session")
    if option=="--resume-window":
        presentation_times(text,7)
    elif option=="--color-only":
        require("window=0" in text and "offscreen, display unmeasured" in text and
                "audit=" not in text,"wrong direct offscreen target")
    expected = [(0,1,1,1,0),(4,1,1,802,801),(7,1,1,802,801),(8,2,1,803,0),
                (9,2,2,804,801),(10,2,2,804,801),(11,3,1,805,0)]
    seen = [dict(word.split("=") for word in line.split()) for line in text.splitlines()
            if line.startswith("rendered=")]
    require(len(seen)==len(frames)==len(expected),"wrong motion submission count")
    for i,(key,frame,line) in enumerate(zip(expected,frames,seen),1):
        require(int(line["rendered"])==i and tuple(map(int,frame.split()[1:6]))==key and
                tuple(int(line[k]) for k in ("input","run","branch","operation","tick"))==key,
                f"wrong motion identity at submission {i}")
        if not key[-1]:
            require("roster" not in line,"wreck survived reset")
            continue
        if view=="flight-mesh":
            require(line.get("articulation")=="live" and line.get("floor")=="mesh",
                    "restored wreck lost articulated mesh support")
        require(line["roster"]=="wreck" and line["cause"]=="hull_contact" and line["point"]=="21" and
                line["fragments"]=="3" and line["cursor"]==("2" if key[2]==1 else "0") and
                line["severity"]=="C4" and line["crossing"]=="25" and line["scheduled"]==line["released"]=="262142" and
                int(line["visual_frame"])==(later if i==3 else saved), "wrong restored wreck")
    # Redraw 4 first supplies the missed geometry, and redraw 7 advances it.
    # Only redraw 10 can reuse the depth generated by the restore.
    reuse = [False]*5+[True,False]
    batches = [5,14,14,5,14,14,5]
    direct_draws(text.splitlines(),reuse,batches=batches)
    return reuse,batches


def main(producer,host,asset,device,option,reader,view="flight"):
    require(view in ("flight","flight-mesh"), "invalid wreck support")
    articulated = view=="flight-mesh"
    require((device=="metal" and option in ("--color-only","--resume-window")) or
            (device=="vk" and option in ("--present","--color-only")), "invalid device or output request")
    inputs = (producer,host,reader,asset,Path(asset).with_name("stik.wreck"))
    frozen = tuple(map(identity,inputs))
    def unchanged():
        require(frozen==tuple(map(identity,inputs)),"changed motion inputs")

    with TemporaryDirectory() as directory:
        text,frames,saved,later = connected(producer,host,asset,device,option,Path(directory),articulated)
    unchanged()
    reuse,batches = verify(text,frames,saved,later,device,option,view)
    recovery(reader,asset,frames)
    if articulated:
        subprocess.run([reader,asset,"--mesh-recovery"],input="".join(frames),text=True,
                       check=True,timeout=30)
    unchanged()
    # Replay the exact selected wire records under pixel inspection. The
    # separate direct live submissions above contain no audit readbacks.
    adapter = flight_adapter(text,device)
    images = check_pair(host,asset,device,option,frames,reuse,batches,view,adapter)
    unchanged()
    if images is not None:
        require(images[0]==images[3]==images[6] and images[1]==images[4]==images[5] and
                len(set(images))==3, "changed recovered pixels or frozen motion")
    if images is None:
        print("Direct pixels unverified")
    else:
        if option=="--color-only":
            off = "flight-off-mesh" if articulated else "flight-off"
            unlit = check_pair(host,asset,device,option,frames,reuse,batches,off,adapter)
            unchanged()
            require(unlit[0]==unlit[3]==unlit[6] and unlit[1]==unlit[4]==unlit[5] and
                    len(set(unlit))==3 and all(a!=b for a,b in zip(images,unlit)),
                    "missing shadow difference or inconsistent Off recovery")
        print("Matching settled Xvfb snapshots" if option=="--present" else f"Matching {device} audit hashes")
    print("producer viewer reader asset layout",*frozen)
    print(f"PASS lost breakup, paused frame {saved}, resumed frame {later}, restored branch and reset")


if __name__=="__main__":
    main(*sys.argv[1:])
