"""Verify the stock Club station against reciprocal accepted approaches."""
import gzip
from hashlib import sha256
import math
from pathlib import Path
from struct import Struct
import subprocess
import sys

from flight import require
from gear_flight import PARTS, STRIDE, grouped
from view_edit import trace
from window_pair import check_offscreen, flight_adapter, run_offscreen


TOUCH = {"east": (2160, 2163, 2209), "west": (2166, 2163, 2211)}


def approach(producer, heading, tape, dense=False):
    axes = Struct("<4d")
    data = gzip.decompress(Path(tape).read_bytes())
    require(sha256(data).hexdigest() == "541b6294245c532813e681ca02a94b3c30c27ec2b459d6eb8e42c2aecdecde4d"
            and len(data) == axes.size*6600, "changed pilot commands")
    start = 0 if heading == "east" else axes.size*3300
    commands = "".join(f"{i} step {r} {p} {y} {t}\n" for i, (r, p, y, t) in
                       enumerate(axes.iter_unpack(data[start:start+axes.size*3300]), 1))
    commands += "3301 pause\n3302 redraw\n3303 reset\n"
    lines = subprocess.check_output([producer, "--final-"+heading, "--view"], input=commands,
                                    text=True, timeout=30).splitlines(True)
    require(len(lines) == 3303 and lines[3301] == "STIKR1 3302 1 1 3301 3300\n" and
            lines[3302].startswith("STIKW1 3303 2 1 "), "missing Club pause or reset")
    first = TOUCH[heading]
    for tick, line in enumerate(lines[:3301]):
        items = line.split()
        require(items[:6] == f"STIKW1 {tick} 1 1 {tick+1} {tick}".split() and
                [float(x) > 0 for x in items[27:30]] == [tick >= t for t in first] and
                items[32] == "0", "changed contact history")
    if dense:
        return lines[:3301:4]+lines[-2:]
    keep = sorted({0, 120, 240, 380, 1054, 1055, 1920, 2600, 3000, 3300,
                   *first, *(t-1 for t in first)})
    return [lines[i] for i in keep]+lines[-2:]


def recovery(producer):
    # Retain the strike and contact. Drop intermediate motion, then
    # restore the checkpoint at the exact paused visual age.
    rows, _ = trace(producer, "C1 step 0 -0.29 0 0.2\n"+"H\n"*419+"V\n"*84+
                    "C2 pause\nC3 save\nC4 redraw\nC5 reset\nC6 restore\nC7 redraw\nC8 reset\n")
    take = [row+"\n" for row in rows if row.split()[1] != "1" or
            row.startswith("STIKDC ") or row.split()[6] in ("strike", "s2", "s42")]
    require([s.split()[6] for s in take] ==
            ["initialize", "strike", "step", "s2", "s42", "s42", "reset", "r42", "r42", "reset"],
            "lost pilot recovery")
    return take


def check_view(report, frames, off, dense=False):
    views = [dict(w.split("=") for w in line.split()) for line in report.splitlines()
             if line.startswith("submitted=") and "distance_m=" in line]
    require(len(views) == len(frames), "lost pilot view")
    if not off:
        # Selected controls must have a sun-facing witness in every frame.
        # In a 60 Hz sweep require one in every second, excluding replay.
        gap = longest = missing = 0
        hits = clear = 0
        for view in (views[:-2] if dense else views):
            total = int(view["self_errors"].split("/")[1])
            shaded = int(view["self"])
            hits += shaded
            clear += total-shaded
            gap = 0 if total else gap+1
            longest = max(longest, gap)
            missing += int(not total)
        print(f"station_self_missing={missing} longest_gap={longest} shaded={hits} clear={clear}")
        require(hits and clear and longest < (60 if dense else 1), "insufficient self-shadow witnesses")
    for view, frame in zip(views, frames):
        require((int(view["runway_pixels"]) == 0) == off and
                (float(view["runway_loss"]) == 0) == off, "missing or unexpected runway shadow")
        # At handoff the camera tracks the displayed wreck map centre,
        # not the producer's pre-impact root position.
        if frame.startswith(("STIKDC ", "STIKVC ")):
            continue
        if not frame.startswith("STIKR1 "):
            coords = frame.split()[7:10]
            n, e, down = (Struct(">3d").unpack_from(bytes.fromhex(coords[0][1:]))
                          if coords[0].startswith("@") else map(float, coords))
        h = math.hypot(n, e)
        d = math.hypot(h, down+1.7)
        angle = min(50, max(6, math.degrees(2*math.atan(1.524*1080/(60*d)))))
        half = float(view["target_width"])*int(view["height_px"])/(2*d*int(view["width_px"]))
        require(abs(float(view["distance_m"])-d)<.001 and
                abs(float(view["pitch_sin"])-(1.7+down)/d)<1e-6 and
                abs(float(view["az_n"])+n/h)<1e-6 and abs(float(view["az_e"])+e/h)<1e-6 and
                abs(math.degrees(2*math.atan(half))-angle)<.001, "misplaced Club camera")


MODES = ("flight-station-north", "flight-off-station-north")


def continuous(producer, host, asset, device, tape):
    adapter = None
    for heading in ("east", "west"):
        frames = approach(producer, heading, tape, True)
        checked = run_offscreen(host, asset, MODES[0], frames, False, device, timeout=1200)
        if adapter is None:
            adapter = flight_adapter(checked.stdout, device)
        reference = check_offscreen(checked, MODES[0], frames, False, device, adapter=adapter)
        check_view(checked.stdout, frames, False, dense=True)
        images = []
        for mode in MODES:
            run = run_offscreen(host, asset, mode, frames, True, device, timeout=900)
            hashes = check_offscreen(run, mode, frames, True, device, adapter=adapter)
            require(len(hashes) == 828 and hashes[0] == hashes[-1] and hashes[-2] == hashes[-3],
                    "incomplete station trace")
            require(all(a != b for a, b in zip(hashes[:825], hashes[1:826])), "frozen output")
            images.append(hashes)
            digest = sha256(b"".join(map(bytes.fromhex, hashes))).hexdigest()
            print(f"{mode} {heading} images={len(hashes)} sha256={digest}")
        require(reference == images[0], "station audit differs from direct flight")
        require(all(a != b for a, b in zip(*images)), "missing shadow difference")
        print(f"PASS {heading} 826 station pairs plus hold and reset, offscreen only")


def gear(producer, host, asset, device, tape):
    adapters = set()
    for heading, ticks in TOUCH.items():
        rows = {int(row.split()[1]): row for row in approach(producer, heading, tape)
                if row.startswith("STIKW1 ") and int(row.split()[1]) in (0, *ticks)}
        require(len(rows) == 4, "missing first compression")
        base = None
        for mode in (MODES[0], "flight-station-detail-north"):
            adapter, checks, _, _, _ = grouped(host, asset, device, mode, rows)
            adapters.add(adapter)
            if base is None:
                base = checks
            else:
                require(all(abs(float(a["target_width"])-8*float(b["target_width"])) < .002 and
                            a["distance_m"] == b["distance_m"] for a, b in zip(base, checks)),
                        "moved magnified station")
            for i, tick in enumerate(rows):
                full = checks[i*STRIDE]
                require(full["world_draws"] == "5", "missing intact map")
                for j, part in enumerate(PARTS, 1):
                    row = checks[i*STRIDE+j]
                    require(row["eye_px"] == full["eye_px"], "station gear identity changed")
                    ref, diff, hit, extra, hidden, isolated = (float(row["area_"+key]) for key in
                        ("reference", "disagreement", "recovered", "extra", "hidden", "isolated"))
                    change = float(full["runway_loss"])-float(row["runway_loss"])
                    # Totals are printed at six significant digits.
                    require(0 <= hit <= ref <= isolated and 0 <= hidden <= ref and extra >= 0 and diff >= 0
                            and abs(change-hit-extra) < .00002*max(1, float(full["runway_loss"]))
                            and (int(row["changed_px"]) > 0) == (hit+extra > 0), "unaccounted station change")
                    recovered, expected = map(int, row["area_mask"].split("/"))
                    require(0 <= recovered <= expected, "invalid gear mask")
                    if tick == 0 and mode != MODES[0]:
                        require(row["area_crop"] == "0,0,0,0" and not isolated, "expected airborne crop outside detail")
                        continue
                    require(row["area_crop"] != "0,0,0,0", "lost contact crop")
                    disputed = int(row["area_ambiguous"])
                    if not isolated:
                        status = "unobserved"
                    elif not ref:
                        status = "occluded"
                    elif diff > .1*ref or disputed:
                        status = "uncertain"
                    elif expected < 4:
                        status = "small"
                    else:
                        status = "measured"
                    # Each heading needs a positive geometric and device
                    # control. Other parts can be inside the wing shadow.
                    if part == "tire_nose" and tick:
                        require(ref > 0 and hit > 0 and (mode == MODES[0] or ref >= 4),
                                "missing nose tire contribution")
                    if expected >= 4:
                        require(10*recovered >= 9*expected, "missing resolved gear shadow")
                    print("contact", heading, tick, mode, part, status, ref, diff, hit, extra, hidden, row["area_mask"])
    require(len(adapters) == 1, "station adapter changed")


def main(producer, host, asset, device, tape, interval="selected"):
    if interval == "gear":
        gear(producer, host, asset, device, tape)
        return
    if interval == "continuous":
        continuous(producer, host, asset, device, tape)
        return
    require(interval == "selected", "unexpected interval")
    adapter = None
    for heading in ("east", "west", "impact"):
        wreck = heading == "impact"
        frames = recovery(producer) if wreck else approach(producer, heading, tape)
        images = []
        for mode in MODES:
            checked = run_offscreen(host, asset, mode, frames, False, device)
            if adapter is None:
                adapter = flight_adapter(checked.stdout, device)
            hashes = check_offscreen(checked, mode, frames, False, device, adapter=adapter)
            off = mode.startswith("flight-off")
            require(checked.stdout.splitlines().count("shadow_maps=0 shadow_bytes=0 camera_depth=D32F") == int(off),
                    "unexpected Off resources")
            if wreck:
                require(checked.stdout.count("floor=mesh") == 6, "missing posed wreck")
            check_view(checked.stdout, frames, off)
            direct = run_offscreen(host, asset, mode, frames, True, device)
            reuse = [i in (5, 8) for i in range(10)] if wreck else None
            require(check_offscreen(direct, mode, frames, True, device, reuse, adapter=adapter) == hashes,
                    "direct station mismatch")
            if wreck:
                require(hashes[0] == hashes[6] == hashes[9] and hashes[4] == hashes[5] == hashes[7] == hashes[8]
                        and len(set(hashes)) == 5, "failed wreck checkpoint")
            else:
                require(hashes[0] == hashes[-1] and hashes[-2] == hashes[-3] and len(set(hashes)) == len(hashes)-2,
                        "stale camera or failed hold and reset")
            images.append(hashes)
        require(all(a != b for a, b in zip(*images)), "no aircraft shadow contribution")


if __name__ == "__main__":
    main(*sys.argv[1:])
