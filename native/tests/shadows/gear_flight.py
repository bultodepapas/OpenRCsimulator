"""Q03 centre samples. Measure each gear blocker through accepted wheel contact."""
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

from flight import require
from runway import approach
from window_pair import flight_adapter, offscreen


PARTS = ("wire", "sleeve_left", "hub_nose", "tire_nose", "tire_left", "tire_right")
STRIDE = 1+len(PARTS)
TOUCH = range(4692, 4700)
# Index in the accepted compression triplet and first positive tick.
FIRST = {"tire_left": (0, 4698), "tire_right": (1, 4697), "tire_nose": (2, 4694)}


def area_screen(row, width, height, changed):
    """Compare a binary device centre with four CPU footprint estimates."""
    x, y, w, h = map(int, row["area_crop"].split(","))
    require(0 <= x < x+w <= width and 0 <= y < y+h <= height, "clipped area crop")
    weights = [tuple(map(int, item.split("/"))) for item in row["area_weight"].split(",")]
    hits, expected = map(int, row["area_recovered"].split("/"))
    boundary, uncertain = map(int, row["area_uncertain"].split("/"))
    extra = int(row["area_extra"])
    require([n for _, n in weights] == [256, 529, 1024, 1681] and
            all(expected*((n+1)//2) <= count <= w*h*n for count, n in weights),
            "invalid area samples")
    require(0 <= hits <= expected and 0 <= boundary <= uncertain and
            0 <= extra <= w*h-expected-uncertain and hits+boundary+extra == changed,
            "unaccounted gear contribution")
    if expected < 4 or any(count < 4*n for count, n in weights):
        return "small" if any(count for count, _ in weights) else "unobserved"
    # Bound sensitivity to all observed changes in the half-pixel vote.
    # Unchanged GPU pixels with disputed votes may all be missed shadows.
    if 10*hits < 9*expected:
        return "loss"
    return "sensitive" if 10*hits < 9*(expected+uncertain-boundary) else "recovered"


def previews(directory, width, height, checks):
    paths = [directory/f"view-{i+1}.ppm" for i in range(STRIDE)]
    require(set(directory.iterdir()) == set(paths), "incomplete gear previews")
    header = f"P6\n{width} {height}\n255\n".encode("ascii")
    for i, path in enumerate(paths):
        data = path.read_bytes()
        require(data.startswith(header) and len(data) == len(header)+3*width*height, "bad gear PPM")
        if not i:
            full = data
            continue
        # Skip identical scanlines. Count RGB pixels, not changed channels.
        changed = 0
        for start in range(len(header), len(data), 3*width):
            a, b = full[start:start+3*width], data[start:start+3*width]
            if a != b:
                changed += sum(a[x:x+3] != b[x:x+3] for x in range(0, len(a), 3))
        expected = int(checks[i]["recovered"].split("/")[0])+int(checks[i]["false_px"])
        require(changed == expected, f"wrong contribution in {path.name}")


def grouped(host, asset, device, mode, rows, directory=None, *, rays=False):
    frames = list(rows.values())
    env = dict(os.environ, MTL_DEBUG_LAYER="1") if device == "metal" else None
    option = "--audit-rays" if rays else "--audit-gear" if directory is None else f"--audit-gear={directory}"
    result = subprocess.run([host, asset, mode, option], text=True, input="".join(frames),
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=135, env=env)
    report = result.stdout
    print(report, flush=True)
    n = STRIDE*len(frames)
    marker = "Metal API Validation Enabled" if device == "metal" else "Khronos validation active with synchronization"
    require(result.returncode == 0 and marker in report and
            f"MEASURED {n} submissions, offscreen, display unmeasured" in report and
            not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", report), "bad gear run")
    adapter = flight_adapter(report, device)
    expected = [f"verified={STRIDE*i} input={t} run=1 branch=1 operation={t+1} tick={t}"
                for i, t in enumerate(rows, 1)]
    receipts = re.findall(r"^verified=.*$", report, re.M)
    if mode.startswith("flight-station-"):
        require(all(" strike=0 weather_v3=" in row for row in receipts), "missing Club weather")
        receipts = [row.split(" strike=", 1)[0] for row in receipts]
    require(receipts == expected, "wrong grouped receipt")
    size = re.search(r"target=(\d+)x(\d+) window=0", report)
    require(size and (size.groups() == ("1920", "1080") or
                      (device == "metal" and size.groups() == ("2560", "1600"))), "unexpected gear size")
    count = int(size[1])*int(size[2])*4
    images = re.findall(r"^audit=(\d+) bytes=(\d+) bgra_sha256=([0-9a-f]{64})$", report, re.M)
    require([(int(i), int(b)) for i, b, _ in images] == [(i, count) for i in range(1, n+1)], "lost image")
    direct = offscreen(host, asset, mode, frames, True, device, adapter=adapter)
    require([digest for _, _, digest in images[::STRIDE]] == direct, "full gear changed direct output")
    checks = [dict(pair.split("=") for pair in line.split()) for line in report.splitlines()
              if line.startswith("submitted=")]
    require(len(checks) == n, "missing gear submissions")
    if directory is not None:
        require(n == STRIDE, "expected a single launch for previews")
        previews(directory, int(size[1]), int(size[2]), checks)
        retry = subprocess.run([host, asset, mode, option], text=True, input=frames[0],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30, env=env)
        require(retry.returncode == 1 and "expected fresh absolute frames directory" in retry.stdout
                and "submitted=" not in retry.stdout, "reused gear directory")
    for index, row in enumerate(checks):
        require(int(row["submitted"]) == index+1 and int(row["view"]) == index%STRIDE and
                row.get("gear") == (None, *PARTS)[index%STRIDE], "wrong gear order")
    return adapter, checks, size, images, direct


def measure(host, asset, device, mode, rows, directory=None):
    adapter, checks, size, images, direct = grouped(host, asset, device, mode, rows, directory)
    positive, measured = set(), set()
    for i, tick in enumerate(rows):
        for arm, name in enumerate((None, *PARTS)):
            index = STRIDE*i+arm
            row = checks[index]
            require(row["world_draws"] == "5", "wrong gear map")
            if name is None:
                require(int(row["tile_reference_errors"]) > 2*int(row["ground_errors"]), "lost runway improvement")
                continue
            hits, expected_px = map(int, row["recovered"].split("/"))
            require(0 <= hits <= expected_px, "invalid gear totals")
            side = mode.startswith("flight-contact-side") and tick != 0
            require(("area_crop" in row) == side, "wrong gear area view")
            if side:
                status = area_screen(row, int(size[1]), int(size[2]), hits+int(row["false_px"]))
                print("area", mode, tick, name, status, row["area_recovered"], row["area_uncertain"])
            if name.startswith("tire_"):
                total = sum(int(row["gap_"+key]) for key in ("rows", "missing", "ambiguous", "unobserved"))
                require(total == int(row["wheel_rows"]), "incomplete wheel scans")
                if int(row["gap_rows"]):
                    low, high = map(int, row["gap_delta_px"].split(","))
                    shift = int(row["min_clear_px"])-int(row["min_reference_px"])
                    require(-2 <= low <= shift <= high <= 2, f"{mode} tick {tick} excessive gap under {name}")
                    wheel, first = FIRST[name]
                    if side and tick == first and row["centre"] == "matched" and not int(row["gap_missing"]):
                        require(float(rows[tick].split()[-3+wheel]) > 0, "unloaded wheel")
                        require(status == "recovered", f"{mode} tick {tick} weak area control for {name}")
                        measured.add(name)
                else:
                    require("gap_delta_px" not in row, "unobservable gap reported as zero")
            if expected_px >= 4:
                require(10*hits >= 9*expected_px and int(row["delta_px"].split(",")[1]) <= 2,
                        f"{mode} tick {tick} lost {name}")
                require(images[index][2] != direct[i], f"unchanged {name} color")
                if row["centre"] == "matched":
                    positive.add(name)
            if row["centre"] != "matched":
                print("unqualified", mode, tick, name, row["centre"], row["recovered"])
    return adapter, positive, measured


def main(producer, host, asset, device, heading):
    rows = approach(producer, heading, extra_ticks=TOUCH)
    contact = {t: rows[t] for t in (0, *TOUCH)}
    touching = [tuple(i for i, d in enumerate(rows[t].split()[-3:]) if float(d)>0) for t in TOUCH]
    require(touching == [(), (), (2,), (2,), (2,), (1, 2), (0, 1, 2), (0, 1, 2)], "shifted contact")
    adapters, observed, gaps = set(), set(), set()
    # Keep both tracking views. Only the low camera isolates all wheel
    # gaps across the two headings. Freeze the same contact ticks in each.
    side = {t: rows[t] for t in (0, 4694, 4697, 4698)}
    cases = [("flight-contact-north", contact), ("flight-low-north", contact),
             ("flight-contact-side-north", side), ("flight-contact-side", side)]
    if heading == "east":
        cases.append(("flight-contact", {0: rows[0]}))
    for mode, poses in cases:
        with TemporaryDirectory() as scratch:
            directory = Path(scratch).resolve()/"gear" if mode == "flight-contact" else None
            adapter, positive, measured = measure(host, asset, device, mode, poses, directory)
        adapters.add(adapter)
        observed.update(positive)
        if mode.startswith("flight-contact-side"):
            gaps.update(measured)
    require(len(adapters) == 1, "adapter changed during contact")
    required = set(PARTS) if heading == "east" else set(PARTS)-{"sleeve_left"}
    require(required <= observed, f"no positive control for {sorted(required-observed)}")
    # A hidden wheel in one view needs a positive at that wheel's first
    # compression in another. No credit for the prior airborne tick.
    required_gaps = {"tire_left"} if heading == "east" else {"tire_nose", "tire_right"}
    require(required_gaps <= gaps, f"missing first-contact scans {sorted(required_gaps-gaps)}")
    print("PASS gear controls", heading, sorted(observed), "centre samples and first-contact area screens")


if __name__ == "__main__":
    main(*sys.argv[1:])
