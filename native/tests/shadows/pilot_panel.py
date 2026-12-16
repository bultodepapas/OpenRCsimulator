"""Record one installed pilot window. A real panel requires explicit opt-in."""
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

from flight import require
from incidents import outcomes
from pilot_timeline import join, window_events
from recover_journal import recover
from replay_trace import identity
from window_clock import calibrate


def flight_mode(off, station):
    if station == "aa":
        return "flight-off-station-aa-north" if off else "flight-station-aa-north"
    if station == "centre":
        return "flight-off-station-north" if off else "flight-station-north"
    return "flight-off-mesh" if off else "flight-contact-mesh"


def check(program, digest, journal, text, bounds, off=False, station=None):
    marker = "Metal API Validation Enabled" if bounds else "Khronos validation active with synchronization"
    mode = flight_mode(off, station)
    require(marker in text and "pilot_source=scripted" in text and f"mode={mode} " in text and
            ("shadow_maps=0 shadow_bytes=0 camera_depth=D32F" in text) == off and
            not re.search("MTLDebug|Metal Validation|VUID-|Validation Error|SYNC-HAZARD|pilot_hold=", text),
            "invalid rehearsal")
    poses = []
    rows = outcomes(text)
    require(recover(program, digest, journal, text, publications=poses) == (len(rows), int(rows[-1][8]), 0),
            "incomplete rehearsal journal")
    commands = [row for row in rows if row[3] == "command"]
    require([row[4] for row in commands] == [
        "accepted", "commit", "commit", "accepted", "accepted", "redraw", "redraw", "commit",
        "commit", "redraw", "accepted", "hull_contact", "commit", "accepted", "commit",
        "accepted", "accepted", "redraw", "redraw", "commit", "commit", "accepted", "commit", "commit"],
        "changed pilot decisions")
    results, first = join(text, poses, bounds)
    receipts = [dict(word.split("=") for word in line.split())
                for line in text.splitlines() if line.startswith("rendered=")]
    draws = [dict(word.split("=") for word in line.split())
             for line in text.splitlines() if line.startswith("submitted=")]
    tiles = [dict(word.split("=") for word in line.split())
             for line in text.splitlines() if line.startswith("station_grid=")]
    if station == "aa":
        require(len(tiles) == len(draws) and all(
            tile["stamp"] == draw["submitted"] and tile["station_grid"] in ("2", "4", "8") and
            tile["tile_draws"] == draw["eye_draws"] and int(tile["tile_bytes"]) == 12*1024*1024
            for tile, draw in zip(tiles, draws)), "missing or incomplete station tile")
    else:
        require(not tiles, "unexpected station tile")
    seen = {}
    for frame, draw in zip(receipts, draws):
        request = int(frame["input"])
        require(draw["readback_bytes"] == "0" and draw["color_targets"] == "1" and
                int(draw["eye_draws"]) > 1, "unexpected pilot draw")
        if off:
            require(draw["caster_draws"] == draw["depth_source"] == "0" and "ground_draws" not in draw,
                    "shadow work while disabled")
        elif station:
            require("ground_draws" not in draw and int(draw["depth_source"]) > 0 and
                    (int(draw["caster_draws"]) == int(draw["eye_draws"])-1 if
                     draw["depth_source"] == frame["rendered"] else draw["caster_draws"] == "0"),
                    "missing Club caster map or unexpected second pass")
        else:
            require(draw["caster_draws"] == draw["ground_draws"], "missing ground shadows")
        seen.setdefault(request, (frame, draw))
    require({3, 6, 7, 8, 9, 10, 11, 13, 15, 18, 19, 20, 21, 23, 24} <= first.keys(),
            "missing displayed command")
    saved = seen[7][0]
    for request in (6, 7, 9, 10, 11):
        frame = seen[request][0]
        require(frame["floor"] == "mesh" and frame["articulation"] == "live" and
                all(frame[k] == saved[k] for k in ("tick", "released", "scheduled", "fragments")),
                "changed restored wreck")
        if request != 11:
            require(frame["visual_frame"] == saved["visual_frame"], "changed held wreck age")
    require(int(saved["visual_frame"]) > 0 and int(seen[11][0]["visual_frame"]) > int(saved["visual_frame"]),
            "restored motion froze")
    if not off:
        require(seen[9][1]["depth_source"] == seen[9][0]["rendered"] == seen[10][1]["depth_source"] and
                seen[10][1]["caster_draws"] == "0" and int(seen[9][1]["caster_draws"]) > 0,
                "wrong checkpoint depth")
    require(seen[19][0]["tick"] == seen[21][0]["tick"] and
            int(seen[23][0]["tick"]) > int(seen[21][0]["tick"]) and
            all(seen[i][0]["tick"] == "0" and "roster" not in seen[i][0] for i in (8, 13, 20, 24)),
            "lost intact restore or reset")
    label = "Metal display" if bounds else "Vulkan viewer receipt only"
    print("PASS scripted recovery", mode, label, len(results), "frames", len(poses), "publications")
    print("dispatch upper bounds in ms", {i: round(ns/1e6, 3) for i, ns in first.items()})


def check_club(program, digest, journal, text, bounds):
    """Account for recorded commands even if no matching frame was shown."""
    marker = "Metal API Validation Enabled" if bounds else "Khronos validation active with synchronization"
    require(marker in text and "pilot_source=scripted" not in text and
            "STIKC1 --club 1 keys-articulated " in text and "mode=flight-station-aa-north " in text and
            not re.search("MTLDebug|Metal Validation|VUID-|Validation Error|SYNC-HAZARD|pilot_hold=", text),
            "invalid Club pilot flight")
    events = window_events(text)
    rows = outcomes(text)
    poses = []
    require(recover(program, digest, journal, text, publications=poses) == (len(rows), int(rows[-1][8]), 0),
            "incomplete Club journal")
    results, first = join(text, poses, bounds)
    published = {int(pose.split()[1]) for pose in poses}
    receipt = "display" if bounds else "viewer"
    seen = set()
    for row in rows:
        if row[3] != "command":
            continue
        request = int(row[2])
        status = row[4]
        if request in first:
            require(request in published, "missing publication for receipt")
            status = receipt
            if request in events and events[request][0] < 8:
                seen.add(request)
        elif request in published:
            status = "superseded"
        print("request", request, "decision", row[4], "result", status,
              "dispatch_upper_ns", first.get(request, "-"))
    require(seen, "no flight key reached the viewer")
    print("PASS Club journal and", receipt, "receipts", len(results), "of", len(poses), "publications")
    return seen


def run(prefix, directory, panel, off=False, station=None, manual=False):
    prefix = prefix.resolve(strict=True)
    directory = directory.resolve()
    directory.mkdir()
    program = prefix/"bin/stik_stream"
    digest = identity(program)
    journal, log = directory/"flight", directory/"window.log"
    option = "--pilot-club-articulated-trace=" if manual else "--pilot-rehearsal="
    command = [prefix/"bin/shadow_lab", prefix/"share/openrc/stik.asset", flight_mode(off, station),
               option+str(program), "--journal="+str(journal)]
    env = dict(os.environ)
    if panel:
        require(sys.platform == "darwin", "expected macOS panel")
        env["MTL_DEBUG_LAYER"] = "1"
    else:
        require(sys.platform == "linux", "expected Linux Xvfb")
        env.pop("WAYLAND_DISPLAY", None)
        env["XDG_SESSION_TYPE"] = "x11"
        command = ["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", *command]
    bounds = [calibrate()] if panel else None
    with log.open("x") as output, subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=output,
            stderr=subprocess.STDOUT, env=env, start_new_session=True) as child:
        try:
            deadline = time.monotonic()+(300 if manual else 25)
            while child.poll() is None:
                require(time.monotonic() < deadline, "pilot window timeout")
                if panel:
                    bounds.append(calibrate())
                time.sleep(.25)
        finally:
            if child.poll() is None:
                # Include the private X server, viewer and stream on timeout.
                try:
                    os.killpg(child.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
    if panel:
        bounds.append(calibrate())
        (directory/"clocks").write_text("".join(f"{a} {b}\n" for a, b in bounds))
    text = log.read_text()
    require(child.returncode == 0, f"pilot window failed, see {log}")
    if manual:
        return check_club(program, digest, journal.read_bytes(), text, bounds)
    print(text, flush=True)
    check(program, digest, journal.read_bytes(), text, bounds, off, station)


if __name__ == "__main__":
    panels = {"--metal-window": None, "--metal-station": "centre", "--metal-station-aa": "aa"}
    if len(sys.argv) == 4 and sys.argv[1] == "--metal-club":
        run(Path(sys.argv[2]), Path(sys.argv[3]), True, station="aa", manual=True)
    elif len(sys.argv) == 4 and sys.argv[1] in panels:
        run(Path(sys.argv[2]), Path(sys.argv[3]), True, station=panels[sys.argv[1]])
    elif len(sys.argv) == 2:
        with TemporaryDirectory() as root:
            run(Path(sys.argv[1]), Path(root)/"recovery", False)
    else:
        raise SystemExit("pilot_panel.py PREFIX or pilot_panel.py --metal-club|--metal-window|--metal-station|--metal-station-aa PREFIX NEW_DIRECTORY")
