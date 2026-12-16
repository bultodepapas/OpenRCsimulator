"""Verify the stock Club station against reciprocal accepted approaches."""
import gzip
from hashlib import sha256
import math
import os
from pathlib import Path
from struct import Struct
import subprocess
import sys
from tempfile import TemporaryDirectory

from flight import require
from gear_flight import PARTS, STRIDE, grouped
from view_edit import trace
from window_pair import check_offscreen, flight_adapter, run_offscreen


TOUCH = {"east": (2160, 2163, 2209), "west": (2166, 2163, 2211)}


def approach(producer, heading, tape, dense=False, extra=()):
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
                   *extra, *first, *(t-1 for t in first)})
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
        check_camera(view, n, e, down)


def check_camera(view, n, e, down, zoom=1):
    h = math.hypot(n, e)
    d = math.hypot(h, down+1.7)
    angle = min(50, max(6, math.degrees(2*math.atan(1.524*1080/(60*d)))))
    half = zoom*float(view["target_width"])*int(view["height_px"])/(2*d*int(view["width_px"]))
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


def gear(producer, host, asset, device, tape, interval):
    east = interval in ("east", "detail", "large")
    elevations = interval != "gear"
    adapters = set()
    for heading, ticks in TOUCH.items():
        rows = {int(row.split()[1]): row for row in approach(producer, heading, tape)
                if row.startswith("STIKW1 ") and int(row.split()[1]) in (0, *ticks)}
        require(len(rows) == 4, "missing first compression")
        modes = (MODES[0], "flight-station-aa-north", "flight-station-detail-north")
        if interval == "sun":
            modes = tuple(f"flight-station-aa-{angle}-north" for angle in (90, 30, 12, 5, 2))
        elif interval == "large":
            modes = ("flight-station-aa-2048-5-east", "flight-station-detail-2048-5-east")
        elif interval == "detail":
            modes = ("flight-station-aa-5-east", "flight-station-detail-5-east")
        elif east:
            modes = ("flight-station-aa-12-east", "flight-station-aa-5-east")
        base = None
        for mode in modes:
            detail = mode.startswith("flight-station-detail-")
            adapter, checks, _, _, _ = grouped(host, asset, device, mode, rows)
            adapters.add(adapter)
            side = "2048" if interval == "large" else "1024"
            require(all(row["map_side"] == side for row in checks), "wrong light grid")
            degrees = int(mode.split("-")[-2]) if elevations else 45
            if elevations:
                angle = math.radians(degrees)
                require(all(abs(float(row["sun_e" if east else "sun_n"])-math.cos(angle)) < 1e-6 and
                            float(row["sun_n" if east else "sun_e"]) == 0 and
                            abs(float(row["sun_up"])-math.sin(angle)) < 1e-6 for row in checks),
                        "wrong station light")
                for tick, full in zip(rows, checks[::STRIDE]):
                    check_camera(full, *map(float, rows[tick].split()[7:10]), zoom=8 if detail else 1)
            if base is None:
                base = checks
            elif elevations and not detail:
                require(all(all(a[key] == b[key] for key in ("target_width", "distance_m", "eye_px",
                                                              "az_n", "az_e", "pitch_sin"))
                            for a, b in zip(base, checks)), "sun changed pilot camera")
            elif detail:
                require(all(abs(float(a["target_width"])-8*float(b["target_width"])) < .002 and
                            a["distance_m"] == b["distance_m"] for a, b in zip(base, checks)),
                        "moved magnified station")
            else:
                require(all((a["target_width"], a["distance_m"], a["eye_px"], a["runway_loss"]) ==
                            (b["target_width"], b["distance_m"], b["eye_px"], b["runway_loss"])
                            for a, b in zip(base, checks)), "changed station input")
            for i, tick in enumerate(rows):
                full = checks[i*STRIDE]
                require(full["world_draws"] == "5", "missing intact map")
                for j, part in enumerate(PARTS, 1):
                    row = checks[i*STRIDE+j]
                    require(row["eye_px"] == full["eye_px"], "station gear identity changed")
                    ref, diff, hit, extra, mesh, ground, isolated = (float(row["area_"+key]) for key in
                        ("reference", "disagreement", "recovered", "extra", "mesh_deficit", "ground_deficit", "isolated"))
                    change = float(full["gear_loss"])-float(row["gear_loss"])
                    # Totals are printed at six significant digits.
                    require(0 <= hit <= ref <= isolated and 0 <= mesh <= ref and 0 <= ground <= ref and extra >= 0 and diff >= 0
                            and abs(mesh+ground+hit-ref) < .00002*max(1, ref)
                            and abs(change-hit-extra) < .00002*max(1, float(full["gear_loss"]))
                            and (int(row["changed_px"]) > 0) == (hit+extra > 0), "unaccounted station change")
                    recovered, expected = map(int, row["area_mask"].split("/"))
                    require(0 <= recovered <= expected, "invalid gear mask")
                    if tick == 0 and (detail or (degrees <= 5 and not east)):
                        require(row["area_crop"] == "0,0,0,0" and not isolated and not hit and not extra,
                                "expected airborne crop outside view")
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
                    area_ok = ref > 0 and hit >= .9*ref and extra <= .1*ref+diff
                    if elevations and tick and ref > 0 and not area_ok:
                        print("station_shortfall", heading, tick, mode, part, status,
                              "recovery", hit/ref, "excess", extra/ref)
                    tire = part.startswith("tire_")
                    if east and tick and degrees == 5 and (tire or part == "sleeve_left"):
                        require(ref > 0 and hit > 0, f"missing east-light {part} at {heading} {tick}")
                        # The nose can still be above ground at first main compression.
                        # Require the larger grid to recover even the airborne nose.
                        if tire and (interval == "large" or part != "tire_nose" or tick >= ticks[2]):
                            require(area_ok and status != "uncertain",
                                    f"unresolved {part} at {heading} {tick} {status} {diff=} "
                                    f"{ref=} {hit=} {extra=} {disputed=}")
                    if not east and tick and degrees <= 12 and part != "sleeve_left":
                        require(ref > 0 and hit > 0, f"missing {part} at {heading} {tick} {degrees}")
                        if tire:
                            require(area_ok and status != "uncertain", f"unresolved {part} at {heading} {tick} {degrees}")
                    if not elevations and part == "tire_nose" and tick:
                        require(ref > 0 and hit > 0 and (not detail or ref >= 4),
                                "missing nose tire contribution")
                        if mode == "flight-station-aa-north":
                            require(area_ok, "unresolved nose shadow")
                    if expected >= 4:
                        require(10*recovered >= 9*expected, "missing resolved gear shadow")
                    print("contact", heading, tick, mode, part, status, ref, diff, hit, extra, mesh, row["area_mask"])
    require(len(adapters) == 1, "station adapter changed")


AA_MODES = ("flight-station-aa-north", "flight-off-station-aa-north")


def rates(report):
    return [int(line.split()[0].split("=")[1]) for line in report.splitlines()
            if line.startswith("station_grid=")]


def capture_station(host, asset, device, adapter, frames, target):
    for mode in (AA_MODES[0], "flight-station-detail-north"):
        output = target/mode
        result = subprocess.run([host, asset, mode, "--frames="+str(output)], input="".join(frames),
                                env=dict(os.environ, MTL_DEBUG_LAYER="1") if device == "metal" else None,
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=40)
        print(result.stdout, flush=True)
        check_offscreen(result, mode, frames, False, device, adapter=adapter)
        if mode == AA_MODES[0]:
            grids = rates(result.stdout)
    require(len(grids) == len(frames) and grids[1] == 8 and len(set(grids)) > 1, "lost detail transition")
    return grids


def check_display(target, stamp, rate):
    # Decode both captures to linear light. Use the separately rasterized
    # full-size 8x view as the reference for large silhouette changes.
    def read(name, prefix="view"):
        data = (target/name/f"{prefix}-{stamp}.ppm").read_bytes()
        magic, shape, maximum, pixels = data.split(b"\n", 3)
        w, h = map(int, shape.split())
        require(magic == b"P6" and maximum == b"255" and len(pixels)==3*w*h, "bad station image")
        return w, h, pixels
    w, h, base = read(AA_MODES[0])
    wo, ho, display = read(AA_MODES[0], "display")
    wf, hf, fine = read("flight-station-detail-north")
    require((w,h) == (wo,ho) == (wf,hf), "changed station viewport")
    linear = [v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in (i/255 for i in range(256))]
    error = changed = missed = dark = dark_missed = 0
    for y in range(-48, 48):
        for x in range(-48, 48):
            k = 3*((h//2+y)*w+w//2+x)
            at = 3*((h//2+y*rate)*w+w//2+x*rate)
            patch = [fine[at+i*3*w:at+i*3*w+3*rate] for i in range(rate)]
            # The horizon also has a high red byte. Identify paint by
            # channel dominance, and check pure sky against the base.
            bright = (base[k] >= 150 and base[k] > base[k+1] or
                      any(r >= 150 and r > g for row in patch for r, g in zip(row[::3], row[1::3])))
            if min(min(row[2::3]) for row in patch) > 230:
                require(max(abs(display[k+c]-base[k+c]) for c in range(3)) <= 1,
                        "modified sky outside pilot silhouette")
            tire = (not bright and min(min(row[1::3]) for row in patch) <= 55 and
                    max(max(row[1::3]) for row in patch) >= 100)
            if not (bright or tire):
                continue
            ref = [sum(linear[v] for row in patch for v in row[c::3])/(rate*rate) for c in range(3)]
            if max(abs(linear[base[k+c]]-v) for c,v in enumerate(ref)) < .05:
                continue
            delta = max(abs(linear[display[k+c]]-v) for c,v in enumerate(ref))
            error += delta
            changed += 1
            missed += delta > .03
            dark += tire
            dark_missed += tire and delta > .03
    print(f"station_display={stamp} grid={rate} changed={changed} missed={missed} error={error} dark={dark_missed}/{dark}")
    require(changed >= 8 and missed*10 <= changed and error < .02*changed, "station colour resolve mismatch")
    return dark, dark_missed


def main(producer, host, asset, device, tape, interval="selected"):
    if interval in ("gear", "sun", "east", "detail", "large"):
        gear(producer, host, asset, device, tape, interval)
        return
    if interval == "continuous":
        continuous(producer, host, asset, device, tape)
        return
    require(interval in ("aa", "selected"), "unexpected interval")
    adapter = None
    for heading in ("east", "west", "impact"):
        grids = []
        wreck = heading == "impact"
        frames = recovery(producer) if wreck else approach(producer, heading, tape)
        images = []
        for mode in (AA_MODES if interval == "aa" else MODES):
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
            if interval == "aa":
                grid = rates(checked.stdout)
                require(len(grid) == len(frames) and grid == rates(direct.stdout) and
                        set(grid) <= {2, 4, 8} and (wreck or len(set(grid)) > 1),
                        "lost station coverage or scale transition")
                grids.append(grid)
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
        if grids:
            require(grids[0] == grids[1], "changed Off sample grid")
        if interval == "aa" and heading == "east":
            with TemporaryDirectory() as scratch:
                target = Path(scratch).resolve()
                cuts = [s for s in frames if s.startswith("STIKW1 ") and
                        int(s.split()[1]) in (0, 2209, 2600, 3000, 3300)]
                grids = capture_station(host, asset, device, adapter, cuts, target)
                scores = [check_display(target, i, rate) for i, rate in enumerate(grids, 1) if i > 1]
                require(sum(d for d, _ in scores) >= 4 and sum(m for _, m in scores)*10 <=
                        sum(d for d, _ in scores), "missing dark edge control")


if __name__ == "__main__":
    main(*sys.argv[1:])
