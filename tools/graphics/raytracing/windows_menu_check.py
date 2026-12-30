"""Check C.3 recovery or one C.4 Blue hour flight against a verified Windows RT manifest."""
import argparse
import json
from pathlib import Path

from tools.graphics.raytracing import package_windows as rt
from tools.graphics.raytracing.windows_package_check import STIK, check_high
from tools.release.manifest import read_json, require


DUSK_AIRCRAFT = {"stik": STIK, "hx": "xcell-60-research"}


def check_identity(row, manifest, first, aircraft=STIK):
    files = manifest["files"]
    source = manifest["source"]
    require(row["build"] == first["build"] and row["build"].split("|")[:2] ==
            [source["application_version"], source["commit"]]
            and row["variant"] == row["feature"] == manifest["variant"] == rt.FEATURE
            and row["executable_sha256"] == files[rt.EXE]["sha256"] and row["package_error"] == "",
            "wrong build or executable")
    require(row["window"] == [1920, 1080] and row["gpu"] == first["gpu"] and "NVIDIA" in row["gpu"]
            and row["user_args"] is False and row["rt_args"] is False and not row["guard_failed"],
            "unexpected window, adapter, arguments or renderer failure")
    if row["event"] in ("flight_ready", "flight_end"):
        identity = row["physics"]["identity"]
        require(row["route"] == "menu" and row["aircraft"] == aircraft and identity["backend"] == "native"
                and identity["binary_sha256"] == files[f"{rt.KERNEL}/{rt.KERNEL_DLL}"]["sha256"],
                f"expected menu aircraft {aircraft} and packaged native kernel")


def check_idle(row):
    engine = row["engine"]
    require(engine["active"] is False and engine["enabled"] is False, "tracing still enabled")
    # Compatibility exposes no engine scene counters. Idle Vulkan can retain a sample setting of 1.
    if row["high"]:
        require(engine["engine_scene"] is False and engine["engine_shadow_ownership"] is False
                and engine["tlas_instances"] == engine["traced_instances"] == engine["debug_flags"] == 0
                and engine["engine_error"] == "", "engine scene or shadow claim survived teardown")


def check_raster(row, refusal):
    require(row["controller"] is False and row["latched"] is False and row["owns_aircraft"] is False
            and row["state"] == "NOT_STARTED" and not row.get("frames_submitted"), "unexpected RT work")
    if refusal:
        admission = row["admission"]
        require(admission["may_start"] is False and admission["effective_mode"] == "off"
                and admission["samples"] == 0 and admission["reason"] == row["reason"] == refusal,
                f"expected refusal {refusal}")
    else:
        require("admission" not in row, "Off entered admission")


def check_full(row, *, interrupted=False):
    # Ready can precede the aircraft handoff. The interrupted flight has no later end event.
    engine = row["engine"]
    check_high(dict(row, engine_status=engine), require_aircraft=not interrupted)
    require(engine["enabled"] is True and engine["engine_shadow_ownership"] is True
            and row["admission"]["self_test"]["passed"] is True, "missing enabled scene, shadow claim or self-test")


def check_dusk(ready, row, mode):
    for event in (ready, row):
        require(event["landscape"] == "club_field" and event["home_preset"] == "blue_hour"
                and abs(event["sun_elevation_deg"] + 4) < 0.1
                and (event["aircraft"] != DUSK_AIRCRAFT["hx"] or event["stock_visual"] is True),
                "expected Club Blue hour and the selected stock aircraft")
    require(row["tick"] > ready["tick"] >= 0 and row["livery"] == ready["livery"],
            "expected simulation progress and the same paint")
    if mode == "off":
        return  # The event reader already checked raster and idle engine state.
    # A fresh dusk start has no directional handoff. The engine API still owns the scene.
    engine, admission = row["engine"], row["admission"]
    require(admission["effective_mode"] == "full" and admission["effective_quality"] == "high"
            and admission["self_test"]["passed"] is True and admission["runtime_reason"] == "shadow_suspended"
            and row["state"] == "SUSPENDED" and row["reason"] == "native_shadows_inactive"
            and row["seam"] == "integrated" and row["caster_scene"]["effective"] == "engine"
            and row["scene_live"] is True and row["lamps_confirmed"] is True and row["landing_selected"] > 0
            and all(row[k] is False for k in ("scene_confirmed", "owns_aircraft", "engine_owns_casters"))
            and row["frames_submitted"] == 0 and row["effect_error"] == "",
            "expected Full High lamps, landing beam selected and the sun suspended from entry")
    require(all(engine[k] is True for k in ("enabled", "active", "engine_scene", "engine_shadow_ownership"))
            and all(engine[k] > 0 for k in ("tlas_instances", "traced_instances", "light_count", "lights_matched"))
            and [engine[k] for k in ("samples", "ambient_samples", "specular_samples", "light_samples")] == [1, 4, 1, 4]
            and engine["debug_flags"] == 0 and engine["engine_error"] == "",
            "missing live scene, matches or High lamp samples")


def check_events(rows, manifest, *, dusk=None, off_control=None):
    """Keep the complete C.3 route separate from a C.4 flight and its optional raster control."""
    require(dusk or off_control is None, "an Off control requires a Blue hour flight")
    _check_session(rows, manifest, dusk, "full")
    if off_control is None:
        return
    _check_session(off_control, manifest, dusk, "off")
    require(rows[-1]["time"] < off_control[0]["time"] or off_control[-1]["time"] < rows[0]["time"],
            "expected separate Full and Off sessions")
    for full, off in zip(rows, off_control, strict=True):
        require(all(full[key] == off[key] for key in ("build", "gpu", "graphics_mode")),
                "different build, GPU or graphics profile in Off control")
        if full["event"] in ("flight_ready", "flight_end"):
            require(full["livery"] == off["livery"], "different paint in Off control")


def _check_session(rows, manifest, dusk, initial_mode):
    index = 0

    def next_event():
        return rows[index]["event"] if index < len(rows) else None

    def take(event, mode, *, restart=False, standard=False, latch=False, refusal=None):
        nonlocal index
        require(next_event() == event, f"event {index + 1}: expected {event}, got {next_event()}")
        row = rows[index]
        check_identity(row, manifest, rows[0], DUSK_AIRCRAFT[dusk] if dusk else STIK)
        if index:
            last = rows[index - 1]
            require(row["time"] >= last["time"] and (row["pid"] != last["pid"]) == restart,
                    f"event {index + 1}: unexpected process or time change")
        profile = ("gl_compatibility", "opengl3") if standard else ("forward_plus", "vulkan")
        high = not standard
        require(row["high"] is high and (row["renderer"], row["driver"]) == profile
                and row["graphics_mode"] in (("standard",) if standard else ("auto", "high"))
                and row["request"] == {"ray_tracing": mode, "ray_tracing_quality": "high"}
                and row["latch_open"] is latch, f"event {index + 1}: unexpected profile, request or marker")
        flight = event in ("flight_ready", "flight_end")
        if flight and mode == "full" and not refusal:
            require(row["controller"] is True and row["latched"] is True and row["admission"]["may_start"] is True,
                    "Full flight did not start")
            if event == "flight_end" and not dusk:
                check_full(row)
        else:
            check_idle(row)
            if dusk:
                require(row["engine"]["light_count"] == row["engine"]["lights_matched"] == 0,
                        "lamp list or matches survived teardown")
            if flight:
                check_raster(row, refusal)
        index += 1
        return row

    def flight(mode, refusal=None):
        interrupted = refusal == "crash_latch_open"
        tracing = mode == "full" and not refusal
        for event in ("flight_ready", "flight_end"):
            take(event, mode, latch=tracing or interrupted, refusal=refusal)
        take("home", mode, latch=interrupted)

    def restart_in(mode, *, standard=False, latch=False):
        # A desktop handoff may need a second launch from the saved profile.
        require(next_event() == "home", "missing restart")
        while next_event() == "home":
            row = take("home", mode, restart=True, standard=standard, latch=latch)
            require(row["graphics_mode"] == ("standard" if standard else "high"), "missing renderer selection")

    take("home", initial_mode)
    if dusk:
        flight(initial_mode)
        require(index == len(rows), "expected a single Blue hour flight")
        check_dusk(rows[1], rows[2], initial_mode)
        return
    take("keep", "off")
    take("keep", "full")
    flight("full")
    take("keep", "off")
    flight("off")
    restart_in("off", standard=True)
    take("keep", "off", standard=True)
    restart_in("off")
    take("keep", "off")  # Projected shadows
    take("keep", "full")
    flight("full", "native_shadows_inactive")
    take("keep", "full")  # Automatic shadows
    check_full(take("flight_ready", "full", latch=True), interrupted=True)
    restart_in("full", latch=True)
    flight("full", "crash_latch_open")
    take("keep", "off")
    flight("off")
    require(index == len(rows), "unexpected trailing events")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dusk", choices=DUSK_AIRCRAFT, help="check one fresh Full High Blue hour flight")
    parser.add_argument("--off-control", type=Path, help="separate matching RT Off log for --dusk")
    parser.add_argument("manifest", type=Path)
    parser.add_argument("logs", type=Path, nargs="+", help="rt-smoke.jsonl files in launch order")
    args = parser.parse_args()
    if args.dusk and len(args.logs) != 1:
        parser.error("Supply one Full log for --dusk and use --off-control for the separate Off log")

    def events(paths):
        return [json.loads(line) for path in paths for line in path.read_text(encoding="utf-8").splitlines()]

    try:
        rows = events(args.logs)
        control = events([args.off_control]) if args.off_control else None
        check_events(rows, read_json(args.manifest), dusk=args.dusk, off_control=control)
    except (OSError, KeyError, TypeError, ValueError) as exc:
        parser.error(str(exc))
    step = f"C.4 Blue hour ({args.dusk})" if args.dusk else "C.3"
    if control is not None:
        step += " with matched Off control"
    print(f"{step} recorder passed on {rows[0]['gpu']} ({len(rows)} events). Check settings, images and replays separately.")


if __name__ == "__main__":
    main()
