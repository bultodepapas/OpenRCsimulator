"""Drive only the installed flight window on a private Xvfb display."""
import fcntl
import os
from pathlib import Path
import queue
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import threading
import time

from flight import require
from incidents import outcomes
import pilot_panel
from pilot_timeline import join, window_events
from recover_journal import recover
from replay_trace import identity
from window_pair import flight_adapter, render, snapshot


def checkpoint_flight(keys, observe, settled):
    """Recover a moving wreck, then replace the checkpoint with a flying Stik."""
    def field(row, name):
        return int(re.search(rf" {name}=(\d+)",row)[1])

    def capture(request):
        # Observe a different view first. A stale queued image cannot
        # establish the reference for a later return to standard width.
        previous = settled()
        keys("key","5","key","2")
        observe(rf"^rendered=\d+ input={request} .* view_edit=wide ")
        wide = settled(previous)
        keys("key","1")
        row = observe(rf"^rendered=\d+ input={request+1} ")
        return row, settled(wide)

    observe(r"^rendered=1 input=0 .* tick=0 ")
    window = keys("search", "--name", "^OpenRC Stik")
    require(window.isdecimal(), "missing or duplicate checkpoint window")
    keys("windowfocus",window,"key","6","key","p","keydown","Up")
    observe(r"^rendered=\d+ input=3 .* visual_frame=[1-9]\d* .*articulation=live floor=mesh")
    keys("key","Escape","keyup","Up")
    observe(r"^pilot_input=4 .* command=pause")
    held, saved = capture(6)
    wreck_image = saved
    keys("key","r")
    observe(r"^rendered=\d+ input=8 run=2 branch=1 .* tick=0 ")
    reset = settled(saved)
    keys("key","6")
    restored = observe(r"^rendered=\d+ input=9 run=2 branch=2 .* floor=mesh")
    require(settled(reset)==saved, "keyboard restore changed the image")
    keys("key","1")
    again = observe(r"^rendered=\d+ input=10 run=2 branch=2 .* floor=mesh")
    require(settled()==saved, "held redraw changed the restored image")

    # Resume a terminal state. The solver must refuse fresh keys while
    # the visual clock continues to advance.
    keys("key","p")
    moving = observe(r"^rendered=\d+ input=11 run=2 branch=2 .* floor=mesh")
    require(field(again,"tick")==field(moving,"tick") and
            field(again,"visual_frame")<field(moving,"visual_frame"),
            "restored wreck froze or advanced the solver")

    keys("key","r")
    observe(r"^rendered=\d+ input=13 run=3 branch=1 .* tick=0 ")
    require(settled()==reset, "wreck survived second reset")
    keys("key","p")
    observe(r"^rendered=\d+ input=15 run=3 .* tick=[1-9]")
    # A valid checkpoint exists, but neither key may act during flight.
    keys("key","5","key","6","key","Escape")
    observe(r"^pilot_input=16 .* command=pause")
    airborne, saved = capture(18)
    keys("key","r")
    observe(r"^rendered=\d+ input=20 run=4 branch=1 .* tick=0 ")
    require(settled(saved)==reset, "inconsistent launch after intact flight")
    keys("key","6")
    intact = observe(r"^rendered=\d+ input=21 run=4 branch=2 .* tick=[1-9]")
    require(settled(reset)==saved, "intact checkpoint changed the image")
    keys("key","p")
    resumed = observe(r"^rendered=\d+ input=23 run=4 branch=2 .* tick=[1-9]")
    require(field(airborne,"tick")==field(intact,"tick")<field(resumed,"tick") and
            all("roster=wreck" not in row for row in (airborne,intact,resumed)),
            "intact restore or resume lost the saved flight")
    keys("key","r")
    observe(r"^rendered=\d+ input=24 run=5 branch=1 .* tick=0 ")
    return (held, restored, again), (reset, wreck_image, saved)


def replay_checkpoints(host, model, text, poses, screens, draws):
    """Replay only sealed publications corresponding to observed checkpoint views."""
    results, first = join(text, poses)
    events = window_events(text)
    require(events[1] == events[2] and events[3][:2] == (2, 1), "missing start or elevator event")
    for pattern, replacement in ((r"^window_key=2 ", "window_key=3 "),
                                 (r"^window_key=.*? first_input=3 .*\n", ""),
                                 (r" event_ns=\d+", " event_ns=0")):
        altered = re.sub(pattern, replacement, text, count=1, flags=re.M)
        require(altered != text, "missing window event control")
        try:
            window_events(altered)
        except ValueError:
            continue
        raise ValueError("accepted wrong event "+pattern)
    require({8, 9, 10, 11, 13, 20, 21, 23, 24} <= first.keys(), "missing response to recovery")
    print("PASS keyboard timeline", len(results), "receipts, first response IDs", sorted(first))
    for pattern, replacement in ((r"^pilot_frame=2 ", "pilot_frame=1 "),
                                 (r"^visual_ns .*\n", ""),
                                 (r"^endpoint_ns .*\n", ""),
                                 (r"^pilot_frame=2 ready_ns=\d+", "pilot_frame=2 ready_ns=1"),
                                 (r"^pilot_input=2 dispatch_ns=\d+", "pilot_input=2 dispatch_ns=1")):
        altered = re.sub(pattern, replacement, text, count=1, flags=re.M)
        require(altered != text, "missing timeline mutation")
        try:
            join(altered, poses)
        except ValueError:
            continue
        raise ValueError("accepted broken timeline "+pattern)
    selected = (0, 8, 9, 10, 11, 13, 20, 21, 23, 24)
    seen = {}
    for line in text.splitlines():
        if line.startswith("rendered="):
            row = dict(word.split("=") for word in line.split())
            seen.setdefault(int(row["input"]), row)
    frames, batches = [], []
    available = iter(poses)
    for request in selected:
        row = seen[request]
        key = [row[name] for name in ("input", "run", "branch", "operation", "tick")]
        for pose in available:
            fields = pose.split()
            if fields[1:6] != key:
                continue
            if "visual_frame" in row and (not fields[0].startswith("STIKV") or
                    fields[6][1:].split(":")[0] != row["visual_frame"]):
                continue
            frames.append(pose+"\n")
            batches.append(int(draws[row["rendered"]]["eye_draws"])-1)
            break
        else:
            raise ValueError(f"unmatched keyboard publication {request}")
    adapter = flight_adapter(text, "vk")

    def compare(mode):
        with TemporaryDirectory() as directory:
            images = render(Path(directory), host, model, mode, frames, ["--present"],
                            [r == 10 for r in selected], batches, adapter)
        require(images[0] == images[1] == images[5] == images[6] == images[9] and
                images[2] == images[3] and len(set(images)) == 5,
                f"{mode} changed a hold or froze after resume")
        return images

    hard = compare("flight-contact-mesh")
    require((hard[0], hard[2], hard[7]) == screens, "journal differs from held keyboard images")
    off = compare("flight-off-mesh")
    require(all(a != b for a, b in zip(hard, off)), "missing keyboard shadow difference")
    print("PASS keyboard checkpoint images, 10 Hard/Off pairs")


def exercise(host, model, producer, xdo, long_club=False):
    # Xvfb chooses a free display. Never send key events to the caller's display.
    with subprocess.Popen(["Xvfb", "-displayfd", "1", "-nolisten", "tcp",
                           "-screen", "0", "1920x1080x24", "-fbdir", str(host.parent)], stdout=subprocess.PIPE, text=True) as server:
        try:
            number = server.stdout.readline().strip()
            require(number.isdecimal(), "missing virtual display")
            env = dict(os.environ, DISPLAY=":"+number, XDG_SESSION_TYPE="x11")
            env.pop("WAYLAND_DISPLAY", None)

            def keys(*args):
                return subprocess.check_output([xdo, *args], env=env, text=True, timeout=4).strip()

            events = queue.Queue()
            log = []

            def observe(pattern):
                deadline = time.monotonic()+10
                while time.monotonic() < deadline:
                    row = events.get(timeout=max(.01, deadline-time.monotonic()))
                    if re.search(pattern, row):
                        return row
                raise TimeoutError(pattern)

            def drain(viewer,log,events):
                for line in viewer.stdout:
                    log.append(line)
                    events.put(line)

            def settled(previous=None):
                # A queued Vulkan present is not yet a server image.
                deadline = time.monotonic()+3
                while time.monotonic()<deadline:
                    time.sleep(.05)
                    image = snapshot(host.parent/"Xvfb_screen0")
                    time.sleep(.05)
                    if image!=previous and image==snapshot(host.parent/"Xvfb_screen0"):
                        return image
                raise TimeoutError("held pilot window did not settle")

            digest = identity(producer)
            journal = host.parent/"window flight.journal"
            with subprocess.Popen([host, model, "flight-low-north", "--pilot-east-breakup-trace="+str(producer),
                                   "--journal="+str(journal)],
                                  stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  text=True, env=env) as viewer:
                reader = threading.Thread(target=drain, args=(viewer,log,events), daemon=True)
                reader.start()
                try:
                    observe(r"^rendered=1 input=0 .* tick=0 ")
                    window = keys("search", "--name", "^OpenRC Stik")
                    require(window.isdecimal(), "missing or duplicate pilot window")
                    keys("windowfocus", window, "key", "p")
                    observe(r"^rendered=\d+ input=2 .* tick=[1-9]")
                    keys("keydown", "Right")
                    observe(r"^rendered=\d+ input=3 ")
                    keys("keydown", "w")
                    observe(r"^rendered=\d+ input=4 ")
                    keys("keyup", "Right")
                    observe(r"^rendered=\d+ input=5 ")
                    # Remove focus with W down. Its release cannot reach the window.
                    keys("windowfocus", "0")
                    observe(r"^pilot_input=6 .* command=pause")
                    keys("keyup", "w", "windowfocus", window, "key", "p")
                    observe(r"^rendered=\d+ input=8 ")
                    keys("key", "Escape")
                    observe(r"^pilot_input=9 .* command=pause")
                    # The legacy breakup stream resets rotational phases.
                    keys("key","5","key","6")
                    keys("key", "r")
                    observe(r"^rendered=\d+ input=10 run=2 branch=1 .* tick=0 ")
                    # Exercise a full held dive on the installed producer.
                    keys("key", "p", "keydown", "Up")
                    observe(r"^rendered=\d+ input=13 run=2 .* roster=wreck .* severity=C[0-4] .* released=\d+")
                    keys("key", "Escape", "keyup", "Up")
                    observe(r"^pilot_input=14 .* command=pause")
                    colors = []
                    for request, key in enumerate("12341", 15):
                        keys("key", key)
                        observe(rf"^rendered=\d+ input={request} run=2 .* roster=wreck ")
                        colors.append(settled(colors[-1] if colors else None))
                    require(colors[0]==colors[-1] and len(set(colors))==4, "stale pilot redraw")
                    keys("key", "r")
                    observe(r"^rendered=\d+ input=20 run=3 branch=1 .* tick=0 ")
                    keys("key", "q")
                    require(viewer.wait(timeout=10)==0, "pilot failed to exit")
                finally:
                    if viewer.poll() is None:
                        viewer.kill()
                    reader.join(timeout=3)
                    print("".join(log))
            text = "".join(log)
            expected = ["resume", "keys 0", "keys 2", "keys 130", "keys 128", "pause",
                        "resume", "keys 0", "pause", "reset", "resume", "keys 0", "keys 4", "pause",
                        "redraw", "redraw wide", "redraw high", "redraw wide-high", "redraw", "reset"]
            records = re.findall(r"^pilot_input=(\d+) dispatch_ns=(\d+) command=(.+)$", text, re.M)
            require([int(r[0]) for r in records] == list(range(1,len(expected)+1)) and
                    [r[2] for r in records] == expected and
                    all(int(a[1]) <= int(b[1]) for a,b in zip(records,records[1:])), "bad key transitions")
            events_by_id = window_events(text)
            require(6 not in events_by_id and events_by_id[9][:2] == (9, 1),
                    "focus loss attributed to Escape")
            history = outcomes(text)
            require(recover(producer,digest,journal.read_bytes(),text)==(len(history),int(history[-1][8]),0),
                    "installed window differs from synchronized journal")
            require("STIKC1 --final-east 1 keys-breakup " in text, "wrong pilot transfer policy")
            commands = [row for row in history if row[3]=="command"]
            require([bytes.fromhex(row[-1]).decode() for row in commands]==
                    [f"{i} {key}" for i,key in enumerate(expected,1)] and
                    all(row[4] in ("accepted","commit") for row in commands[:14]+commands[19:]) and
                    all(row[4]=="redraw" and row[6:10]==commands[13][6:10] for row in commands[14:19]),
                    "window commands missing from producer history")
            times = [row.split() for row in text.splitlines() if row.startswith("input_ns ")]
            require(len(times)==len(records) and all(row[1]==key[0] and int(row[-1])>=int(key[1])
                    for row,key in zip(times,records)), "unmatched pilot input time")
            commits = [tuple(row[2:3]+row[6:10]) for row in history if row[4]=="commit"]
            endpoints = [tuple(row.split()[1:6]) for row in text.splitlines() if row.startswith("endpoint_ns ")]
            rendered = re.findall(r"^rendered=(\d+) input=(\d+) run=(\d+) branch=(\d+) operation=(\d+) tick=(\d+)",
                                  text, re.M)
            submitted = re.findall(r"^submitted=(\d+) ", text, re.M)
            require(commits==endpoints and [row[0] for row in rendered]==submitted and
                    all(row[1:]==commits[int(row[4])-1] for row in rendered if not 15<=int(row[1])<=19) and
                    [row[1:] for row in rendered if 15<=int(row[1])<=19]==
                    [tuple(r[2:3]+r[6:10]) for r in commands[14:19]] and
                    rendered[-1][1:]==commits[-1], "submission without a matching committed endpoint")
            # Before reset the next held tick may reach the terminal guard.
            # No other refusal is valid, including one on an explicit key.
            stopped = [r for r in history if r[3]=="held" and r[4]!="commit"]
            require(len(stopped)<=1 and all(r[2]=="13" and r[4]=="hull_contact" and
                    r[8]==commits[-2][3] for r in stopped), "unexpected held refusal")
            require([line for line in text.splitlines() if " refused " in line]==
                    [f"13 refused 2 1 {r[8]} hull_contact" for r in stopped], "unmatched refusal")
            require("PASS " in text and "readback_bytes=0" in text and not re.search(
                "FAIL |VUID-|SYNC-HAZARD|Validation Error", text), "invalid pilot window")

            # A second installed flight uses articulated damage, mesh support
            # and full-resolution runway projection. Save the moving wreck,
            # reset, restore and hold. Compare actual private X server pixels.
            checkpoint = host.parent/"checkpoint.journal"
            events = queue.Queue()
            log = []
            with subprocess.Popen([host, model, "flight-contact-mesh", "--pilot-east-articulated-trace="+str(producer),
                                   "--journal="+str(checkpoint)], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True, env=env) as viewer:
                reader = threading.Thread(target=drain, args=(viewer,log,events), daemon=True)
                reader.start()
                try:
                    (held, restored, again), screens = checkpoint_flight(keys, observe, settled)
                    keys("key","q")
                    require(viewer.wait(timeout=10)==0, "checkpoint viewer failed to exit")
                finally:
                    if viewer.poll() is None:
                        viewer.kill()
                    reader.join(timeout=3)
                    print("".join(log))
            text = "".join(log)
            history = outcomes(text)
            poses = []
            require(recover(producer,digest,checkpoint.read_bytes(),text,publications=poses)==
                    (len(history),int(history[-1][8]),0),
                    "checkpoint journal mismatch")
            require([row[4] for row in history if row[3]=="command"]==
                    ["accepted","commit","commit","accepted","accepted","redraw","redraw","commit","commit","redraw",
                     "accepted","hull_contact","commit","accepted","commit","accepted","accepted","redraw","redraw",
                     "commit","commit","accepted","commit","commit"],
                    "unexpected checkpoint decisions")
            receipts = [dict(word.split("=") for word in row.split()) for row in (held,restored,again)]
            for field in ("tick","visual_frame","released","scheduled","fragments"):
                require(len({r[field] for r in receipts})==1, "checkpoint changed "+field)
            draws = {r["submitted"]:r for r in (dict(word.split("=") for word in line.split())
                     for line in log if line.startswith("submitted="))}
            source = receipts[1]["rendered"]
            fresh, reused = draws[source], draws[receipts[2]["rendered"]]
            require(fresh["depth_source"]==reused["depth_source"]==source and
                    int(fresh["ground_draws"])==int(fresh["caster_draws"])>0 and
                    reused["ground_draws"]==reused["caster_draws"]=="0" and
                    "PASS " in text and not re.search("FAIL |VUID-|SYNC-HAZARD|Validation Error", text),
                    "stale depth after keyboard restore")
            replay_checkpoints(host, model, text, poses, screens, draws)

            # The calm Club launch must work through the actual OS event
            # callbacks, with the extended trace and a paused ground restore.
            club = host.parent/"club.journal"
            events = queue.Queue()
            log = []
            # Keep the producer's shutdown trace out of the live viewer
            # pipe. A full pipe intentionally disables viewer telemetry.
            diagnostic = host.parent/"club.log"
            with diagnostic.open("x") as output, subprocess.Popen([host, model, "flight-station-aa-north",
                                   "--pilot-club-articulated-trace="+str(producer), "--journal="+str(club)],
                                  stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                  stderr=output, text=True, env=env) as viewer:
                reader = threading.Thread(target=drain, args=(viewer,log,events), daemon=True)
                reader.start()
                try:
                    observe(r"^rendered=1 input=0 .* tick=0 ")
                    window = keys("search", "--name", "^OpenRC Stik")
                    require(window.isdecimal(), "missing or duplicate Club window")
                    keys("windowfocus", window, "key", "p")
                    if long_club:
                        # Cross the old 8,192-decision boundary without changing
                        # the pilot's intended position before applying throttle.
                        observe(r"^rendered=\d+ input=2 .* tick=[1-9]")
                        time.sleep(35)
                        observe(r"^rendered=\d+ input=2 .* tick=(8[3-9]\d{2}|9\d{3}|\d{5}) ")
                    keys("keydown", "w")
                    observe(r"^rendered=\d+ input=3 .* tick=[1-9]\d{2,} ")
                    keys("keyup", "w")
                    observe(r"^rendered=\d+ input=4 ")
                    keys("key", "Escape", "key", "5", "key", "1")
                    observe(r"^rendered=\d+ input=7 ")
                    original = settled()
                    keys("key", "r")
                    observe(r"^rendered=\d+ input=8 .* tick=0 ")
                    reset = settled(original)
                    keys("key", "6")
                    observe(r"^rendered=\d+ input=9 .* branch=2 ")
                    require(settled(reset)==original, "Club restore changed visible pose")
                    keys("key", "q")
                    require(viewer.wait(timeout=18)==0, "Club viewer failed to exit")
                finally:
                    if viewer.poll() is None:
                        viewer.kill()
                    reader.join(timeout=3)
                    print("".join(log))
            seen = pilot_panel.check_club(producer, digest, club.read_bytes(),
                                          "".join(log)+diagnostic.read_text(), None)
            require(seen == {3, 4}, "missing Club throttle edge")

            # Interrupt the viewer while a held key is still being sampled.
            # Only use bytes that were already present before termination.
            partial = host.parent/"interrupted.journal"
            with subprocess.Popen([host, model, "flight-off-north", "--pilot-east-impact="+str(producer),
                                   "--journal="+str(partial)], stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,
                                  stderr=subprocess.PIPE,env=env) as viewer:
                try:
                    window = keys("search", "--sync", "--onlyvisible", "--name", "^OpenRC Stik")
                    deadline = time.monotonic()+8
                    while True:
                        keys("windowfocus",window,"key","p")
                        time.sleep(.12)
                        prefix = partial.read_bytes()
                        if b" held commit " in prefix and prefix.endswith(b"\n") and \
                                prefix.splitlines()[-1].startswith(b"STIKJ2_SYNC "):
                            break
                        require(viewer.poll() is None and time.monotonic()<deadline, "no sealed window flight")
                finally:
                    if viewer.poll() is None:
                        viewer.kill()
                    viewer.communicate(timeout=6)
            count,op,tail = recover(producer,digest,prefix)
            require(viewer.returncode<0 and partial.read_bytes().startswith(prefix) and count>op>2 and tail==0,
                    "lost interrupted window prefix")

            # Keep stdout full before launch. Neither keyboard polling nor
            # teardown may wait for a reader, including after an active hold.
            read_fd, write_fd = os.pipe()
            with os.fdopen(read_fd, "rb"), os.fdopen(write_fd, "wb", buffering=0) as sink:
                size = fcntl.fcntl(sink, fcntl.F_SETPIPE_SZ, 4096)
                require(sink.write(b"x"*size) == size, "cannot fill telemetry pipe")
                with subprocess.Popen([host, model, "flight-off", "--pilot="+str(producer)],
                                      stdin=subprocess.DEVNULL, stdout=sink, stderr=subprocess.PIPE,
                                      text=True, env=env) as viewer:
                    try:
                        window = keys("search", "--sync", "--onlyvisible", "--name", "^OpenRC Stik")
                        keys("windowfocus", window, "key", "p", "keydown", "w")
                        time.sleep(1.5)
                        keys("keyup", "w", "key", "Escape", "key", "q")
                        error = viewer.communicate(timeout=10)[1]
                        require(viewer.returncode == 0 and "incomplete pilot telemetry" in error and
                                not re.search("VUID-|SYNC-HAZARD|Validation Error|FAIL ", error),
                                "blocked pilot log: "+error)
                    finally:
                        if viewer.poll() is None:
                            viewer.kill()
        finally:
            server.terminate()
            server.wait(timeout=5)


def main():
    cmake, build, config, xdo, *extra = sys.argv[1:]
    require(extra in ([], ["--long-club"]), "unsupported pilot check")
    with TemporaryDirectory() as root:
        stage = Path(root)/"installed pilot"
        subprocess.run([cmake, "--install", build, "--config", config, "--component", "lab",
                        "--prefix", stage], check=True, timeout=15)
        exercise(stage/"bin/shadow_lab", stage/"share/openrc/stik.asset", stage/"bin/stik_stream", xdo, bool(extra))
        pilot_panel.run(stage, Path(root)/"rehearsal", False)
        pilot_panel.run(stage, Path(root)/"off", False, off=True)
        pilot_panel.run(stage, Path(root)/"station", False, station="centre")
        pilot_panel.run(stage, Path(root)/"station-aa", False, station="aa")
        pilot_panel.run(stage, Path(root)/"station-aa-off", False, off=True, station="aa")
        # A broken producer can keep stdout open without sending a pose.
        sleeper = stage/"sleep"
        sleeper.write_text("#!/bin/sh\nexec sleep 60\n")
        sleeper.chmod(0o700)
        result = subprocess.run([stage/"bin/shadow_lab", stage/"share/openrc/stik.asset", "flight",
                                 "--pilot="+str(sleeper)], timeout=12, capture_output=True, text=True)
        require(result.returncode==1 and "pilot channel stalled" in result.stderr, "unbounded startup")


if __name__ == "__main__":
    main()
