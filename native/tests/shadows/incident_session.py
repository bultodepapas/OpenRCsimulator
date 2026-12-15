"""Q17/Q29. Join a live clocked dive to selected direct submissions."""
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory, TemporaryFile

from flight import direct_draws, require
from incidents import outcomes, records, START
from recover_journal import recover
from replay_trace import identity, replay
from window_resume import presentation_times


def main(producer, host, asset, device, option, *, policy="", flight="flight-low-north"):
    require((device=="metal" and option in ("--color-only","--resume-window")) or
            (device=="vk" and option=="--present"), "invalid device and display request")
    digest = identity(producer)
    impact = bool(policy)
    mode = [policy] if impact else []
    terminal = {"":"STIKH3 ", "--impact":"STIKX3 ", "--breakup":"STIKD6 ", "--crossing":"STIKD9 ", "--articulated":"STIKDC "}[policy]
    restore = 10 if impact else 9
    env = os.environ.copy()
    if device=="metal":
        env["MTL_DEBUG_LAYER"] = "1"
    with TemporaryDirectory() as directory, TemporaryFile(mode="w+") as trace, TemporaryFile(mode="w+") as report, \
            subprocess.Popen([producer,"--final-east",*mode,"--journal",str(Path(directory)/"flight"),"--timed-view"],
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=trace, text=True) as owner, \
            subprocess.Popen([host,asset,flight,option], env=env, stdin=subprocess.PIPE,
                             stdout=report, stderr=subprocess.STDOUT, text=True) as viewer:
        selected = []
        forwarded = []
        observed = []

        def relay(line):
            fields = line.split()
            observed.append(line.rstrip("\n"))
            selected.append(fields[1:6])
            forwarded.append(observed[-1])
            viewer.stdin.write(line)
            viewer.stdin.flush()

        try:
            relay(owner.stdout.readline())
            owner.stdin.write("1 restore\n2 save\n3 pause\n4 redraw\n5 resume\n6 step 0 -0.29 0 0.2\n")
            owner.stdin.flush()
            # Relay a fixed subset while both processes are running. Drop every
            # damaged pose before the hold, including the same-tick replacement.
            for line in owner.stdout:
                if line.startswith("STIKR1 ") or line.split()[4]=="416":
                    relay(line)
                if line.startswith(terminal):
                    relay(line)
                    break
            else:
                raise ValueError("missing terminal notice")
            owner.stdin.write("7 step 0 0 0 0\n")
            owner.stdin.write("8 pause\n9 redraw\n" if impact else "8 redraw\n")
            owner.stdin.write(f"{restore} restore\n{restore+1} redraw\n{restore+2} reset\n")
            owner.stdin.close()
            for line in owner.stdout:
                # Deliberately omit automatic motion between impact and the
                # paused redraw. The latter must reconstruct the missed age.
                if line.startswith("STIKV") and line.split()[1]!="9":
                    observed.append(line.rstrip("\n"))
                    continue
                relay(line)
            viewer.stdin.close()
            require(owner.wait(timeout=6)==0 and viewer.wait(timeout=45)==0, "session failed")
        finally:
            for process in (owner,viewer):
                if process.poll() is None:
                    process.kill()
            report.seek(0)
            text = report.read()
            print(text)
        trace.seek(0)
        log = trace.read()
        journal = (Path(directory)/"flight").read_bytes()
    history = outcomes(log)
    require(recover(producer,digest,journal,log)==(len(history),423,0), "incomplete connected journal")
    motions = sum(row[4]=="present" for row in history)
    publications = replay(producer,digest,log,observed)
    require(len(publications)==425+impact+motions, "incomplete connected replay")
    commands = [r for r in history if r[3]=="command"]
    stop = ["accepted","redraw"] if impact else ["redraw_unavailable"]
    require([int(r[2]) for r in commands]==list(range(1,restore+3)) and
            [r[4] for r in commands]==["invalid","accepted","accepted","redraw","accepted","commit",
                                       "hull_contact",*stop,"commit","redraw","commit"],
            "wrong ordered decisions")
    require([r for r in log.splitlines() if r.startswith("STIKF1 ")]==
            (["STIKF1 421 2 1 1"] if impact else []), "incorrect wreck transfer count")
    require(records(log)==["STIKE1 --final-east 1 5", START,
            "STIKE1_ROW 6 1 1 1 417 415 strike 1 0 2 1 415 active 0",
            "STIKE1_ROW 6 1 1 1 421 419 step 2 0 1 0 415 hull_contact 24",
            f"STIKE1_ROW {restore} 2 1 2 422 0 restore 0 0 0 3 0 active 0",
            f"STIKE1_ROW {restore+2} 3 2 1 423 0 reset 0 0 0 3 0 active 0",
            "STIKE1_END 3 2 1 423 0 0 3"], "wrong ownership history")
    commits = [r[2:3]+r[6:10] for r in history if r[4]=="commit"]
    endpoints = [line.split()[1:6] for line in log.splitlines() if line.startswith("endpoint_ns ")]
    require(len(commits)==423 and endpoints==commits, "wrong sealed endpoint times")
    expected = [commits[0], ["4","1","1","1","0"], commits[415], commits[420], commits[421],
                [str(restore+1),"1","2","422","0"], commits[422]]
    if impact:
        expected.insert(4,["9","1","1","421","419"])
    require(selected==expected, "missing intact, terminal or recovery pose")
    require(f"PASS {len(expected)} submissions" in text and not re.search(
        "VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug",text), "device failure")
    marker = "Metal API Validation Enabled" if device=="metal" else "Khronos validation active with synchronization"
    require(marker in text, "missing device validation")
    if option=="--resume-window":
        presentation_times(text,len(expected))
    elif device=="metal":
        require("window=0" in text and "offscreen, display unmeasured" in text and
                "presented=" not in text, "unexpected offscreen feedback")
    off = flight=="flight-off-north"
    require(text.splitlines().count("shadow_maps=0 shadow_bytes=0 camera_depth=D32F")==int(off),
            "wrong flight shadow allocations")
    direct_draws(text.splitlines(), [key[0] in ("4",str(restore+1)) or (impact and not motions and key[0]=="9")
                                     for key in expected], ground=flight=="flight-low-north", shadows=not off,
                 withdrawn=() if impact else (4,))
    seen = [dict(field.split("=") for field in line.split()) for line in text.splitlines()
            if line.startswith("rendered=")]
    require(len(seen)==len(expected), "unexpected frame count")
    for stamp,(frame,key) in enumerate(zip(seen,expected),1):
        stopped = key[3]=="421"
        require(int(frame["rendered"])==stamp and
                [frame[k] for k in ("input","run","branch","operation","tick")]==key and
                frame["strike"]==("415" if stopped else "0") and
                frame.get("roster")==(("wreck" if impact else "withdrawn") if stopped else None),
                "wrong submission identity or ownership")
        if impact and stopped:
            require(frame["fragments"]=="1" and frame["cursor"]=="2" and frame["point"]=="24" and
                    frame["cause"]=="hull_contact", "stale wreck census")
            if policy in ("--crossing","--articulated"):
                expected_pose = "live" if policy=="--articulated" else "prepared"
                require(0<float(frame["display_fraction"])<1 and frame["articulation"]==expected_pose,
                        "missing displayed impact")
            if policy in ("--breakup","--crossing","--articulated"):
                require(frame["severity"]=="C2" and frame["crossing"]=="25" and
                        frame["scheduled"]==frame["released"]=="0" and
                        int(frame["visual_frame"])==(motions if key[0]=="9" else 0), "wrong initial breakup")

    return log,publications,forwarded,text


if __name__=="__main__":
    main(*sys.argv[1:])
