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


# Exercise a camera change, a sun change at fixed width, an unchanged
# redraw and a return to the saved view. Each command keeps the held age.
EDITS = (" wide", " wide-high", " wide-high", "")


def drive(owner, viewer=None, *, stop_at_restore=False, articulated=False, edits=()):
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
        for request, edit in enumerate(edits, 11):
            send(f"{request} redraw{edit}\n")
            show(f"{motion} {request} ")
        reset = 11+len(edits)
        send(f"{reset} reset\n")
        owner.stdin.close()
        show(f"STIKG1 {reset} ")
        require(not owner.stdout.read(),"extra publication after reset")
    if viewer is not None:
        viewer.stdin.close()
    return received,selected,saved,later


def connected(producer,host,asset,device,option,root,view):
    articulated = view.endswith("-mesh")
    policy = "--articulated" if articulated else "--breakup"
    edits = EDITS if view=="flight-contact-mesh" else ()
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
            received,frames,saved,later = drive(owner,viewer,articulated=articulated,edits=edits)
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
             "commit","commit","redraw"]+["redraw"]*len(edits)+["commit"], "unexpected pause or restore decision")
    return text,frames,saved,later


def verify(text,frames,saved,later,device,option,view):
    marker = "Metal API Validation Enabled" if device=="metal" else "Khronos validation active with synchronization"
    require(marker in text and f"PASS {len(frames)} submissions" in text and f" mode={view} " in text and not re.search(
        "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug",text),"incomplete validated session")
    if option=="--resume-window":
        presentation_times(text,len(frames))
    elif option=="--color-only":
        require("window=0" in text and "offscreen, display unmeasured" in text and
                "audit=" not in text,"wrong direct offscreen target")
    expected = [(0,1,1,1,0),(4,1,1,802,801),(7,1,1,802,801),(8,2,1,803,0),
                (9,2,2,804,801),(10,2,2,804,801),(11,3,1,805,0)]
    seen = [dict(word.split("=") for word in line.split()) for line in text.splitlines()
            if line.startswith("rendered=")]
    contact = view=="flight-contact-mesh"
    if contact:
        expected[-1:] = [(request,2,2,804,801) for request in range(11,15)] + [(15,3,1,805,0)]
        require([f.split()[6] for f in frames[6:10]]==
                [f"r{saved}{suffix}" for suffix in (":w",":b",":b","")], "lost paused view edit")
    require(len(seen)==len(frames)==len(expected),"wrong motion submission count")
    for i,(key,frame,line) in enumerate(zip(expected,frames,seen),1):
        require(int(line["rendered"])==i and tuple(map(int,frame.split()[1:6]))==key and
                tuple(int(line[k]) for k in ("input","run","branch","operation","tick"))==key,
                f"wrong motion identity at submission {i}")
        if not key[-1]:
            require("roster" not in line,"wreck survived reset")
            continue
        if view.endswith("-mesh"):
            require(line.get("articulation")=="live" and line.get("floor")=="mesh",
                    "restored wreck lost articulated mesh support")
        require(line["roster"]=="wreck" and line["cause"]=="hull_contact" and line["point"]=="21" and
                line["fragments"]=="3" and line["cursor"]==("2" if key[2]==1 else "0") and
                line["severity"]=="C4" and line["crossing"]=="25" and line["scheduled"]==line["released"]=="262142" and
                int(line["visual_frame"])==(later if i==3 else saved), "wrong restored wreck")
    # Redraw 4 first supplies the missed geometry, and redraw 7 advances it.
    # Only identical held views (10 and, with edits, 13) can reuse depth.
    reuse = [key[0] in (10,13) for key in expected]
    batches = [14 if key[4] else 5 for key in expected]
    direct_draws(text.splitlines(),reuse,ground=contact,batches=batches)
    return reuse,batches


def main(producer,host,asset,device,option,reader,view="flight"):
    require(view in ("flight","flight-mesh","flight-contact-mesh"), "invalid wreck support")
    articulated = view.endswith("-mesh")
    require((device=="metal" and option in ("--color-only","--resume-window")) or
            (device=="vk" and option in ("--present","--color-only")), "invalid device or output request")
    inputs = (producer,host,reader,asset,Path(asset).with_name("stik.wreck"))
    frozen = tuple(map(identity,inputs))
    def unchanged():
        require(frozen==tuple(map(identity,inputs)),"changed motion inputs")

    with TemporaryDirectory() as directory:
        text,frames,saved,later = connected(producer,host,asset,device,option,Path(directory),view)
    unchanged()
    reuse,batches = verify(text,frames,saved,later,device,option,view)
    # The CPU completion controls use the same seven geometry endpoints.
    # The device and journal checks retain every intermediate camera edit.
    poses = frames[:6]+frames[-1:]
    recovery(reader,asset,poses)
    if articulated:
        subprocess.run([reader,asset,"--mesh-recovery"],input="".join(poses),text=True,
                       check=True,timeout=30)
    unchanged()
    # Replay the exact selected wire records under pixel inspection. The
    # separate direct live submissions above contain no audit readbacks.
    adapter = flight_adapter(text,device)
    images = check_pair(host,asset,device,option,frames,reuse,batches,view,adapter)
    unchanged()

    def check_images(values):
        require(values[0]==values[3]==values[-1] and values[1]==values[4]==values[5] and
                len({values[0],values[1],values[2]})==3, "changed recovered pixels or frozen motion")
        if view=="flight-contact-mesh":
            require(values[1]==values[9] and values[7]==values[8] and len(set(values))==5,
                    "stale camera, light or restored shadow")

    if images is None:
        print("Direct pixels unverified")
    else:
        check_images(images)
        if option=="--color-only":
            if view=="flight-contact-mesh":
                # Keep the posed floor and receiver camera fixed. Only the
                # ground pass changes between these two hard-shadow paths.
                tiled = check_pair(host,asset,device,option,frames,reuse,batches,"flight-mesh",adapter)
                unchanged()
                check_images(tiled)
                require(all(a!=b for a,b in zip(images,tiled)), "missing runway projection")
            off = "flight-off-mesh" if articulated else "flight-off"
            unlit = check_pair(host,asset,device,option,frames,reuse,batches,off,adapter)
            unchanged()
            check_images(unlit)
            require(all(a!=b for a,b in zip(images,unlit)),
                    "missing shadow difference or inconsistent Off recovery")
        print("Matching settled Xvfb snapshots" if option=="--present" else f"Matching {device} audit hashes")
    print("producer viewer reader asset layout",*frozen)
    print(f"PASS lost breakup, paused frame {saved}, resumed frame {later}, restored branch and reset")


if __name__=="__main__":
    main(*sys.argv[1:])
