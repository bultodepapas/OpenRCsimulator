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


def lenses(render, frames, expected):
    # Standard vertical FOV and the constant law from PilotCamera.auto_fov.
    # Compare identical stamps and geometry, including both backup images.
    fixed = render(frames, suffix="-pilot")
    auto = render(frames, suffix="-auto")
    detail = render(frames, suffix="-detail")
    require(len(fixed) == len(auto) == len(detail) == len(expected), "lost a pilot view")
    for i, ((heading, tick, backup), wide, zoom) in enumerate(zip(expected, fixed, auto)):
        d = (20, 50, 100, 100, 50, 20, 20, 50, 100, 100, 50)[tick-4683]
        angle = math.degrees(2*math.atan(1.524*1080/(2*d*30)))
        for row, fov in ((wide, 50), (zoom, max(6, min(50, angle)))):
            require((row["approach"], int(row["tick"]), int(row["backup"])) == (heading, tick, backup) and
                    int(row["submitted"]) == i+1 and int(row["pose"]) == i//2 and
                    float(row["range_m"]) == d and int(row["aircraft_px"]) > 0, "wrong pilot cut")
            half = float(row["lens_m"])*int(row["height_px"])/(2*d*int(row["width_px"]))
            require(abs(math.degrees(2*math.atan(half))-fov)<.001, "wrong vertical pilot lens")
        require((wide["linear_sha256"] == zoom["linear_sha256"]) == (d != 100),
                "stale view or unintended zoom")
        crop = detail[i]
        require(int(crop["range_m"]) == 100 and int(crop["pose"]) == i//2 and
                int(crop["backup"]) == backup and int(crop["detail_expected"]) > 0 and
                0 < float(crop["resolved_peak"]) <= 1, "missing magnified footprint")
        if d == 100:
            for row in (wide, zoom):
                require(row["runway_centres"] == ("sampled" if int(row["actor_only"]) else "unresolved"),
                        "silent centre-sample loss")
            require(abs(float(crop["lens_m"])*16-float(zoom["lens_m"]))<.001, "wrong crop scale")
            if not backup:
                require(float(zoom["area16"]) > 0 and
                        abs(float(zoom["area16"])*256-int(crop["detail_expected"])) < .01,
                        "crop moved relative to the output grid")
            require(int(zoom["aircraft_px"]) > int(wide["aircraft_px"]), "lost autozoom")
    require(len(render(frames, "lost-footprint", "lost distant pilot shadow", "-detail")) == 1,
            "late footprint rejection")
    require(len(render(frames, "frozen-lens", "wrong pilot horizon", "-pilot"))==3, "late lens rejection")


def main(producer, host, asset, device, mode="approach"):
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
                if line.startswith("submitted=" if suffix == "-d16-field" else "requested_m=")]

    if mode == "projected":
        full = render(frames, suffix="-d16")
        field = render(frames, suffix="-d16-field")
        require(len(full) == len(field) == len(expected), "incomplete projected flight")
        for i, ((heading, tick, backup), a, b) in enumerate(zip(expected, full, field)):
            for row in (a, b):
                require((row["approach"], int(row["tick"]), int(row["pose"]), int(row["submitted"])) ==
                        (heading, tick, i//2, i+1) and row["perspective"] == row["pan"] == "1",
                        "wrong projected flight station")
                require(int(row["roof_actor"]) > 1000 and row["actor_actor"] == "0", "wrong receiver set")
            require(int(a["backup"]) == backup and a["requested_m"] == ("1" if backup else a["fitted_span"]),
                    "missing projected fallback")
            require(a["field_depth_hash"] == b["field_depth_hash"] and a["protected_hash"] == b["protected_hash"],
                    "aircraft cue changed the field map or protected colours")
            require(int(a["actor_ramp"]) >= 1000 and int(a["actor_only"]) >= 1000 and
                    "cue_depth_hash" in a and "cue_depth_hash" not in b and b["actor_ramp"] == b["actor_only"] == "0",
                    "missing or retained projected shadow")
            if backup:
                require(a["cue_depth_hash"] == full[i-1]["cue_depth_hash"], "backup changed depth")
        require(len({row["cue_depth_hash"] for row in full}) == 22, "frozen projected depth")
        require(len(render(frames, "depth-lag", "Stik map ownership mismatch", "-d16")) == 3, "late depth rejection")
        return

    if mode == "resolve":
        full = render(frames, suffix="-resolve")
        field = render(frames, suffix="-field")
        require(len(full) == len(field) == len(expected), "incomplete runway resolve")
        for i, ((heading, tick, backup), a, b) in enumerate(zip(expected, full, field)):
            for row, control in ((a, 0), (b, 1)):
                require((row["approach"], int(row["tick"]), int(row["backup"])) == (heading, tick, backup)
                        and int(row["submitted"]) == i+1 and int(row["field_control"]) == control
                        and float(row["range_m"]) == 100, "wrong runway resolve station")
            require(a["mesh_sha256"] == b["mesh_sha256"] and a["aircraft_px"] == b["aircraft_px"] and a["lens_m"] == b["lens_m"]
                    and float(a["runway_loss"]) > float(b["runway_loss"])
                    and a["linear_sha256"] != b["linear_sha256"], "no distant runway contribution")
        require(len(render(frames, "centre-only", "wrong pilot runway resolve", "-resolve")) == 1,
                "late centre-only rejection")
        return
    if mode == "pilot":
        lenses(render, frames, expected)
        return
    require(mode == "approach", "unexpected approach mode")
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
