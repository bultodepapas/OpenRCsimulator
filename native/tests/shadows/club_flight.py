"""Paired direct station draws from verify_club.py, including each wheel transition."""
from hashlib import sha256
from pathlib import Path
import os
import struct
import subprocess
import sys

from flight import direct_draws, require
from replay_trace import identity, replay
from window_pair import check_offscreen, flight_adapter, run_offscreen


def circuit(tape, count):
    # The oracle supplies commands only. Compare every resulting packed
    # publication with the independently checked decimal flight.
    data = Path(tape).read_bytes()
    require(len(data)==480+512*count, "wrong command tape length")
    return ["step "+" ".join(map(str, struct.unpack_from("<4d", data, 480+512*i)))
            for i in range(count)]


def check_flight(flight, records):
    for tick, line in enumerate(flight):
        fields = line.split()
        packed = "@"+struct.pack(">23d", *map(float, fields[7:30])).hex()
        require(records[tick].split() == fields[:7]+[packed,"0"], f"changed flight pose {tick}")


def history(program, tape, flight):
    count = len(flight)-1
    commands = [f"C{i} {cmd}" for i, cmd in enumerate(circuit(tape, count), 1)]

    def send(action):
        nonlocal count
        count += 1
        commands.append(f"C{count} {action}")

    for cmd in ("pause","save","redraw","reset","restore","redraw","resume","step 0 0 0 0","reset"):
        send(cmd)
    # After the circuit, fly a separate powered departure into a dive
    # in the same history. Wait for the moving wreck before saving it.
    send("step 0 0 0 1")
    commands.extend(["H"]*1919)
    send("step 0 -0.65 0 0.2")
    commands.extend(["H"]*742+["V"]*84)
    for cmd in ("pause","save","redraw","reset","restore","redraw","resume"):
        send(cmd)
    commands.extend(["V","V"])
    send("reset")
    digest = identity(program)
    run = subprocess.run([program, "--club", "--articulated", "--incidents", "--replay-view"],
                         input="\n".join(commands)+"\n", text=True, capture_output=True,
                         timeout=90, check=True)
    records = run.stdout.splitlines()
    require(replay(program,digest,run.stderr,records)==records, "nonrepeatable Club session")
    check_flight(flight, records)
    end = records[len(flight):]
    kept = end[:6]+[end[6+1919],end[6+2662]]+end[-7:]
    require(kept[0].startswith("STIKR1 ") and kept[3].startswith("STIKR1 ") and
            kept[2].startswith("STIKL2 ") and kept[7].startswith("STIKDB ") and
            [row.split()[6] for row in kept[4:]] == [
        "step", "reset",
        "step", "step", "s42", "s42", "reset", "r42", "r42", "r43", "reset"
    ], "wrong recovery sequence")
    print("PASS exact local replay", len(records), "publications", digest)
    return [row+"\n" for row in kept]


def sample(path, program, tape):
    lines = Path(path).read_text().splitlines(keepends=True)
    require(len(lines) > 8192 and lines[-2].startswith("STIKR1 ") and
            lines[-1].split()[6:] == ["reset"] + lines[0].split()[7:], "missing circuit boundary")
    # Half-second intervals through the orbit, full rate around every transition.
    ticks = set(range(0, len(lines)-2, 120)) | {len(lines)-3}
    changes = []
    for tick, line in enumerate(lines[:-2]):
        row = line.split()
        require(row[:6] == ["STIKL1", str(tick), "1", "1", str(tick+1), str(tick)]
                and len(row) == 31 and row[-1] == "0", "incomplete calm Club flight")
        contact = tuple(float(v) > 0 for v in row[27:30])
        if not tick or changes[-1][1] != contact:
            changes.append((tick, contact))
            ticks.update(range(max(0, tick-8), min(tick+9, len(lines)-2)))
    require(all(changes[0][1]) and all(changes[-1][1]) and any(not any(s) for _, s in changes),
            "expected loaded departure, flight and landing")
    return [lines[t] for t in sorted(ticks)], history(program,tape,lines[:-2])


def main(host, asset, path, device, producer, tape):
    flight, recovery = sample(path, producer, tape)
    frames = flight + recovery
    reuse = [row.startswith("STIKR1 ") or i in (len(flight)+9, len(flight)+12)
             for i,row in enumerate(frames)]
    # The initial crossing still has five caster ranges. The released
    # articulated wreck has fourteen, including on pause and restore.
    batches = [14 if row.startswith("STIKVB ") else 5 for row in frames]
    adapter = None
    images = []
    for mode in ("flight-station-aa-north", "flight-off-station-aa-north"):
        run = run_offscreen(host, asset, mode, frames, True, device, timeout=600)
        require(f"mode={mode} " in run.stdout, "wrong Club station mode")
        if adapter is None:
            adapter = flight_adapter(run.stdout, device)
        hashes = check_offscreen(run, mode, frames, True, device, reuse, batches, adapter)
        end = hashes[len(flight):]
        require(hashes[0] == end[1] == end[5] == end[10] == end[14] and
                hashes[len(flight)-1] == end[0] == end[2] == end[3] != hashes[0] and
                end[8] == end[9] == end[11] == end[12] and
                len({end[6],end[7],end[8],end[13],hashes[0]}) == 5,
                "lost stop, wreck motion or restored checkpoint")
        images.append(hashes)
        print(mode, len(hashes), sha256(b"".join(map(bytes.fromhex, hashes))).hexdigest())
    same = [i for i, (a, b) in enumerate(zip(*images)) if a == b]
    if same:
        # At altitude the runway shadow can be outside the camera and
        # only the unlit underside visible. Investigate every identical pair.
        require(all(i < len(flight) and -float(frames[i].split()[9]) > 3 for i in same),
                "no visible change at ground, hold or reset")
        selection = [frames[0]] + [frames[i] for i in same]
        mode = "flight-station-aa-north"
        audit = run_offscreen(host, asset, mode, selection, False, device)
        checked = check_offscreen(audit, mode, selection, False, device, adapter=adapter)
        require(checked == [images[0][i] for i in [0] + same], "changed diagnostic images")
        reports = [dict(word.split("=") for word in line.split())
                   for line in audit.stdout.splitlines() if line.startswith("submitted=")]
        require(len(reports)==len(selection) and all(row["runway_pixels"]=="0" and
                row["self_errors"]=="0/0" and row["self"]=="0" and int(row["eye_px"])>0
                for row in reports[1:]), "identical pair with observable receiver")
        print("UNOBSERVED airborne ticks", [frames[i].split()[5] for i in same])
    print("PASS delivery", len(frames), "pairs including recovery, differing flight images",
          len(flight)-len(same), "offscreen only")


def check_clocked(program, digest, flight, root, mode):
    from incidents import outcomes
    from recover_journal import recover

    report = (root/"producer").read_text()
    rows = outcomes(report)
    poses = []
    require(recover(program, digest, (root/"flight").read_bytes(), report, publications=poses) ==
            (len(rows), int(rows[-1][8]), 0), "missing clocked decisions")
    received = [bytes.fromhex(row[-1]).decode("ascii") for row in rows if row[3]=="command"]
    require(received == (root/"commands").read_text().splitlines(), "changed command tape")
    check_flight(flight, poses)
    text = (root/"viewer").read_text()
    require(f"mode={mode} screen=1920x1080 " in text and "Khronos validation active with synchronization" in text
            and not any(tag in text for tag in ("VUID-", "Validation Error", "SYNC-HAZARD", "FAIL ")),
            "invalid Vulkan run")
    rendered = [dict(field.split("=") for field in line.split())
                for line in text.splitlines() if line.startswith("rendered=")]
    require(rendered and f"PASS {len(rendered)} submissions, presentation queued, display unmeasured" in text,
            "incomplete queued presentation")
    available = iter(enumerate(poses))
    shown = []
    for stamp, row in enumerate(rendered, 1):
        require(row["rendered"] == str(stamp), "missing submission")
        key = [row[name] for name in ("input", "run", "branch", "operation", "tick")]
        for index, pose in available:
            parts = pose.split()
            if parts[0] == "STIKR1":
                parts.append("redraw")
            if parts[1:6] != key:
                continue
            age = parts[6][1:] if parts[0]=="STIKVB" else "0" if parts[0]=="STIKDB" else None
            if age == row.get("visual_frame"):
                shown.append((index, parts))
                break
        else:
            raise ValueError(f"unexpected presentation {key}")
    require(shown[0][0]==0 and shown[-1][0]==len(poses)-1, "missing flight boundary")
    off = mode.startswith("flight-off-")
    require(("shadow_maps=0 shadow_bytes=0 camera_depth=D32F" in text)==off,
            "wrong Club shadow allocation")
    redraws = {r[2] for r in rows if r[4]=="redraw"}
    # During release a wreck changes topology. Check the caster count
    # against the visible ranges and require the final split at the hold.
    draws = [dict(item.split("=") for item in line.split()) for line in text.splitlines()
             if line.startswith("submitted=")]
    batches = [int(d["eye_draws"])-1 for d in draws]
    require(len(batches)==len(shown) and all(
        (n==14 if p[6] in ("s42", "r42") else n>=5) if p[0]=="STIKVB" else n==5
        for n, (_, p) in zip(batches, shown)), "missing Club geometry")
    direct_draws(text.splitlines(), [p[1] in redraws for _,p in shown],
                 shadows=not off, batches=batches)
    largest = max(b[0]-a[0]-1 for a,b in zip(shown, shown[1:]))
    print("queued", len(shown), "of", len(poses), "largest gap", largest, "publications")
    tail = [p for i,p in shown if i >= len(flight) and (p[6]!="step" or p[0]=="STIKDB")]
    print("recovery", [(p[3], p[5], p[6]) for p in tail])
    require(any(i == len(flight)-1 for i,_ in shown), "missing stop")
    require([p[5:7] for p in tail if p[6] in ("reset", "restore", "r42", "redraw")] ==
            [[str(len(flight)-1), "redraw"], ["0", "reset"], [str(len(flight)-1), "restore"],
             [str(len(flight)-1), "redraw"], ["0", "reset"], ["0", "reset"],
             ["2663", "r42"], ["2663", "r42"], ["0", "reset"]] and
            any(p[0]=="STIKDB" and p[5]=="2663" for p in tail) and
            sum(p[6]=="s42" for p in tail)==2, "missed impact, pause or restore")
    require(any(p[6].startswith("r") and p[6][1:].isdigit() and int(p[6][1:])>42 for p in tail),
            "no restored motion")
    require(not any(r[3]=="command" and r[4] not in ("accepted","commit","redraw") for r in rows),
            "refused command")
    print("PASS clocked Club", mode, digest, "virtual window only")


def clocked(host, asset, path, program, tape, directory, shadow):
    """Stream one command per 240 Hz slot to a private Linux Vulkan window."""
    require(sys.platform == "linux" and shadow in ("hard", "off"), "expected Linux Hard or Off")
    import fcntl
    root = Path(directory)
    root.mkdir()
    flight = Path(path).read_text().splitlines()[:-2]
    commands = circuit(tape, len(flight)-1)
    # Give the window time to consume each discrete operation. Repeated
    # pauses keep the solver still. Save also works during visual release.
    hold = ["pause"] * 96
    restore = hold + ["save", "redraw"] + hold + ["reset"] + hold + ["restore"] + hold + ["redraw"] + hold
    commands += restore + ["resume", "step 0 0 0 0", "reset"] + hold + ["resume"]
    commands += ["step 0 0 0 1"]*1920 + ["step 0 -0.65 0 0.2"]*743
    commands += ["save"]*83 + restore + ["resume"] + ["save"]*47 + hold + ["reset"] + hold
    source = root/"commands"
    source.write_text("".join(f"{i} {cmd}\n" for i, cmd in enumerate(commands, 1)))
    mode = ("flight-" if shadow=="hard" else "flight-off-")+"station-aa-north"
    digest = identity(program)
    with subprocess.Popen(["Xvfb", "-displayfd", "1", "-nolisten", "tcp", "-screen", "0", "1920x1080x24"],
                          stdout=subprocess.PIPE, text=True) as server:
        try:
            display = server.stdout.readline().strip()
            require(display.isdecimal(), "missing private display")
            env = dict(os.environ, DISPLAY=":"+display, XDG_SESSION_TYPE="x11")
            env.pop("WAYLAND_DISPLAY", None)
            with source.open() as feed, (root/"producer").open("x") as log, (root/"viewer").open("x") as out:
                with subprocess.Popen([program, "--club", "--articulated", "--journal", str(root/"flight"),
                                       "--timed-view"], stdin=feed, stderr=log, stdout=subprocess.PIPE) as owner:
                    try:
                        print("pose pipe bytes", fcntl.fcntl(owner.stdout, fcntl.F_GETPIPE_SZ), flush=True)
                        with subprocess.Popen([host, asset, mode, "--present"], env=env, stdin=owner.stdout,
                                              stdout=out, stderr=subprocess.STDOUT) as viewer:
                            owner.stdout.close()
                            try:
                                require(viewer.wait(timeout=270)==0 and owner.wait(timeout=20)==0,
                                        "clocked flight failed")
                            finally:
                                if viewer.poll() is None:
                                    viewer.kill()
                    finally:
                        if owner.poll() is None:
                            owner.kill()
        finally:
            server.terminate()
    check_clocked(program, digest, flight, root, mode)


if __name__ == "__main__":
    if sys.argv[1] == "--clocked":
        clocked(*sys.argv[2:])
    else:
        main(*sys.argv[1:])
