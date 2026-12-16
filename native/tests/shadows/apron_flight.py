"""Changing accepted aircraft and two independent grids through the field fade."""
import math
import os
import re
import subprocess
import sys

from flight import require
from runway import approach


def check_sites(report, frames):
    # Invert the fixed field basis independently. Recover each accepted
    # north/east/down origin from points before and after placement.
    points = re.findall(r"^apron_pose=(.*)$", report, re.M)
    require(len(points) == 22, "missing apron bindings")
    rotation = complex(math.cos(math.radians(32)), math.sin(math.radians(32)))
    site = complex(79.783822345795656, -271.10768354666368)
    for i, record in enumerate(points):
        pose, *values = record.split()
        require(int(pose) == i and len(values) == 18, "bad apron binding")
        leg, station = divmod(i, 11)
        north, east, down = map(float, frames[12*leg+station+1].split()[7:10])
        sign = 1 if leg == 0 else -1
        for j in range(0, 18, 6):
            x, y, z, u, v, w = map(float, values[j:j+6])
            origin = sign*(site+complex(u, w+.236)*rotation)-complex(x, z)
            require(abs(origin-complex(north, east)) < 2e-6 and abs(y-v-down) < 2e-6,
                    f"lost accepted position at pose {pose}")


def main(producer, host, asset, device):
    ticks = range(4683, 4694)
    frames, expected = [], []
    for heading in ("west", "east"):
        rows = approach(producer, heading, extra_ticks=ticks)
        frames.extend(rows[t] for t in (0, *ticks))
        expected.extend((heading, t, backup) for t in ticks for backup in (0, 1))
    env = dict(os.environ, MTL_DEBUG_LAYER="1") if device == "metal" else None
    marker = "Metal API Validation Enabled" if device == "metal" else "Khronos validation active with synchronization"

    def render(records, fault="", error="", suffix=""):
        args = [host, asset, "apron-flight"+suffix]
        if fault:
            args.append("--fault="+fault)
        result = subprocess.run(args, input="".join(records), text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, env=env, timeout=100)
        report = result.stdout
        print(report, flush=True)
        require(not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", report),
                "apron validation error")
        if error:
            require(result.returncode == 1 and "FAIL "+error in report and "PASS " not in report,
                    f"missed {error}")
        else:
            require(result.returncode == 0 and "PASS 44 submissions" in report, "incomplete apron flight")
            check_sites(report, records)
        if fault or not error:
            require(marker in report, "missing device validation")
        return [dict(item.split("=") for item in line.split()) for line in report.splitlines()
                if line.startswith("requested_m=")]

    require(not render(frames[:5]+frames[6:], error="unexpected apron flight endpoint"),
            "submitted with a missing endpoint")
    require(not render(frames[12:]+frames[:12], error="wrong apron approach site"),
            "submitted reversed approaches")
    for suffix in ("", "-crop", "-span"):
        crop = suffix == "-crop"
        rows = render(frames, suffix=suffix)
        require(len(rows) == len(expected), "lost a fitted draw or fallback")
        tiles = set()
        for i, (heading, tick, backup) in enumerate(expected):
            row = rows[i]
            require((row["approach"], int(row["tick"]), int(row["backup"])) == (heading, tick, backup) and
                    int(row["submitted"]) == i+1 and int(row["pose"]) == i//2 and
                    row["perspective"] == row["off_camera" if crop else "pan"] == "1", "wrong flight station")
            transfers = ("actor_ramp", "actor_only") if crop else ("roof_actor", "actor_actor", "actor_ramp", "actor_only")
            require(row["requested_m"] == ("1" if backup else row["fitted_span"]) and
                    all(int(row[key]) > 0 for key in transfers), "missing transfer or fit")
            if suffix == "-span":
                span = (65-abs(tick-4688))/32
                require(float(row["field_span"]) == span and float(row["field_radius_m"])+.01 <= span/2,
                        "missing field coverage")
                if (heading, tick) in (("west", 4683), ("east", 4693)):
                    require(float(row["actor_radius_m"]) > span/2 and int(row["outside_runway"]) > 1000,
                            "lost aircraft shadow outside field")
                if heading == "west" and tick == 4683:
                    require(int(row["outside_mesh"]) > 1000, "lost self-shadow outside field")
                if (heading, tick) in (("west", 4684), ("east", 4692)):
                    require(int(row["band_runway"]) > 1000, "lost outside runway shadow during fade")
                if heading == "west" and tick == 4684:
                    require(int(row["band_mesh"]) > 500, "lost outside self-shadow during fade")
            tile = tuple(row[k] for k in ("fitted_span", "tile_u", "tile_v"))
            if backup:
                require(tile == primary, "fallback grid moved")
            else:
                primary = tile
                tiles.add(tile)
        require(len(tiles) == 22, "frozen flight fit")
    require(not render(frames, "field-clip", "clipped Stik field caster", "-span"), "submitted clipped field")
    require(len(render(frames, "span-lag", "Stik map ownership mismatch", "-span")) == 3, "late width rejection")
    require(len(render(frames, "cull", "missing or duplicate caster draw", "-crop")) == 1,
            "late off-camera rejection")
    require(len(render(frames, "depth-lag", "Stik map ownership mismatch")) == 3, "late depth rejection")
    require(len(render(frames, "bad-backup", "Stik split fallback changed color")) == 2, "late backup rejection")


if __name__ == "__main__":
    main(*sys.argv[1:])
