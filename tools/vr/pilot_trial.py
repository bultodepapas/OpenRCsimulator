"""Make a local X-PERC-9.3 pilot card or compare two separate launches."""

import argparse
from collections import Counter
import json
from pathlib import Path
import re


UNKNOWN = "unknown"
HOLDS = {
    "Waiting for headset focus": "XR focus",
    "Return to the OpenRC window": "window focus",
    "Waiting for a headset pose": "pose unavailable",
    "Waiting for headset orientation": "orientation",
    "Waiting for headset position": "position",
    "Waiting for tracking in Stage or Local space": "tracking",
    "Look ahead to recenter": "recenter",
}


def version(value, pattern=r"[0-9]{1,4}(?:\.[0-9]{1,5}){1,3}"):
    return value if isinstance(value, str) and re.fullmatch(pattern, value) else UNKNOWN


def runtime(system):
    # Runtime and system names are arbitrary vendor text. Emit known labels only.
    name = system.get("XRRuntimeName")
    if not isinstance(name, str):
        return UNKNOWN
    if name.startswith("Monado(XRT)"):
        return "Monado (remote simulator)" if system.get("OpenXRSystemName") == "Monado: Remote HMD" else "Monado"
    return name if name in ("OpenXR Simulator Runtime", "Meta XR Simulator", "Oculus", "Oculus OpenXR",
                            "Meta Quest Link", "SteamVR/OpenXR", "SteamVR", "Windows Mixed Reality") else UNKNOWN


def details(snapshot):
    def field(key, choices):
        value = snapshot.get(key)
        return value if value in choices else UNKNOWN

    def flag(key):
        value = snapshot.get(key)
        return ("yes" if value else "no") if type(value) is bool else UNKNOWN

    system = snapshot.get("system")
    if not isinstance(system, dict):
        system = {}
    size = snapshot.get("eye_size")
    pixels = UNKNOWN
    if isinstance(size, list) and len(size) == 2 and all(
            type(x) in (int, float) and 0 < x <= 65536 and int(x) == x for x in size):
        pixels = f"{int(size[0])} x {int(size[1])} px"
    mode = snapshot.get("space")
    space = {2: "Local", 4: "Stage"}.get(mode, UNKNOWN) if type(mode) is int else UNKNOWN
    session = snapshot.get("session")
    focus = ("yes" if session == 5 else "no") if type(session) is int and 0 <= session <= 8 else UNKNOWN
    views = snapshot.get("view_count")
    engine = version(snapshot.get("engine"), r"[0-9]{1,2}(?:\.[0-9]{1,2}){1,2}"
                     r"(?:-(?:beta|rc|dev)[0-9]{1,2})?(?: \(official\))?")
    rate = snapshot.get("refresh_hz")
    refresh = f"{rate:.2f} Hz" if type(rate) in (int, float) and 0 < rate <= 1000 else UNKNOWN
    return [
        ("Platform", field("platform", ("Windows", "Linux"))),
        ("Build commit", version(snapshot.get("build_commit"), r"[0-9a-f]{40}")),
        ("Runtime reported by OpenXR", runtime(system)),
        ("Reported runtime version", version(system.get("XRRuntimeVersion"))),
        ("Godot", f"{engine}, template {flag('template')}, debug {flag('debug')}"),
        ("Renderer and driver", f"{field('renderer', ('mobile', 'forward_plus', 'gl_compatibility'))} / "
                                f"{field('driver', ('vulkan', 'd3d12', 'metal', 'opengl3'))}"),
        ("Flight backend", field("backend", ("native", "gdscript_reference"))),
        ("XR viewport and reference space", f"{flag('use_xr')}, {space}"),
        ("Views and per-eye render target", f"{views if type(views) is int and 0 < views <= 16 else UNKNOWN}, {pixels}"),
        ("Headset refresh reported at readiness", refresh),
        ("XR and window focused at snapshot", f"{focus}, {flag('window_focused')}"),
    ]


def _object(raw, label):
    try:
        value = json.loads(raw)
    except (ValueError, RecursionError):
        raise ValueError(f"Malformed VR_PILOT {label}.") from None
    if not isinstance(value, dict):
        raise ValueError(f"Expected a VR_PILOT {label} object.")
    return value


def _distribution(value):
    if not isinstance(value, dict):
        return UNKNOWN
    count = value.get("samples")
    if type(count) is not int or not 0 < count <= 16384:
        return UNKNOWN
    times = [value.get(p) for p in ("p50", "p95", "p99", "max")]
    if not all(type(t) in (int, float) and 0 <= t <= 3_600_000 for t in times) or times != sorted(times):
        return UNKNOWN
    return " / ".join(f"{t:.2f}" for t in times) + f" ({count})"


def _timing_segment(segment):
    def number(key):
        n = segment.get(key)
        return str(n) if type(n) is int and 0 <= n <= 10**9 else UNKNOWN

    elapsed = segment.get("elapsed_usec")
    duration = f"{elapsed / 1_000_000:.3f}" if type(elapsed) is int and 0 <= elapsed <= 3_600_000_000 else UNKNOWN
    reason = segment.get("ended")
    if reason not in ("window", "pause", "stop", "quit", "capacity"):
        reason = UNKNOWN
    backend = segment.get("backend")
    if backend not in ("native", "gdscript_reference"):
        backend = UNKNOWN
    verified = segment.get("backend_ok")
    if verified is not True:
        backend += " (mismatch)" if verified is False else " (unverified)"
    overview = " | ".join([number("start_tick"), duration, reason, backend,
                           number("native_ticks") + " / " + number("accepted_ticks")])
    readings = [
        ("Process interval", "interval_ms"),
        ("Process to pre-draw", "process_to_pre_draw_ms"),
        ("Pre-draw to post-draw", "pre_to_post_draw_ms"),
        ("Post-draw to process", "post_draw_to_process_ms"),
        ("First physics callback to process", "first_physics_to_process_ms"),
        ("Viewport CPU", "render_cpu_ms"),
        ("Setup CPU", "frame_setup_cpu_ms"),
        ("Cached GPU", "cached_gpu_ms"),
    ]
    table = "\n".join(f"| {name} | {_distribution(segment.get(key))} |" for name, key in readings)
    return f"""| Start tick | Seconds | End | Backend | Native / accepted ticks |
| ---: | ---: | --- | --- | --- |
| {overview} |

| Reading | p50 / p95 / p99 / maximum in ms (samples) |
| --- | --- |
{table}"""


def _timing_table(segments, label):
    if not segments:
        return ""
    heading = f"""

### Application timing · {label}

Each segment starts at the first process boundary after resume. Earlier ticks are outside the sample.
Process intervals include waits. Phase readings can overlap. GPU readings are cached and their age is unknown.
Headset presentation, compositor misses, dropped frames and synthesized frames remain unknown.
"""
    return heading + "".join(f"\n#### Segment {i}\n\n{segment}\n" for i, segment in enumerate(segments, 1))


def _observations(lines):
    snapshot = None
    segments = []
    failure = UNKNOWN
    ready = request = shutdown = UNKNOWN
    counts, holds = Counter(), Counter()
    tracking = UNKNOWN
    refused = False
    # Only the pilot coordinator's structured lines may contribute. A restart
    # reuses the initial ready marker and diagnostics within the same launch.
    for line in lines:
        if not line.startswith("VR_PILOT "):
            continue
        event = line.removeprefix("VR_PILOT ").strip()
        if refused or shutdown != UNKNOWN:
            raise ValueError("Multiple or ambiguous launches. Use one Godot log per card.")
        if event.startswith("diagnostics"):
            if snapshot is not None:
                raise ValueError("Multiple diagnostics. Use one Godot log per card.")
            snapshot = _object(event.removeprefix("diagnostics "), "diagnostics")
        elif event.startswith("timing "):
            if ready == UNKNOWN:
                raise ValueError("Timing before readiness. Check the single-launch log.")
            segments.append(_timing_segment(_object(event.removeprefix("timing "), "timing")))
        elif event.startswith("refused:"):
            if snapshot is not None or ready != UNKNOWN:
                raise ValueError("Multiple launches. Use one Godot log per card.")
            refused = True
            ready = "launch refused"
            message = event.removeprefix("refused: ")
            for prefix, reason in (
                    ("OpenXR is unavailable.", "OpenXR unavailable"),
                    ("This experiment requires --rendering-method", "Mobile Vulkan required"),
                    ("This experiment requires two OpenXR views.", "two OpenXR views required"),
                    ("could not prepare pilot view.", "pilot view unavailable"),
                    ("use the separate OpenRC Simulator VR edition.", "VR edition required")):
                if message.startswith(prefix):
                    failure = reason
                    break
        elif match := re.fullmatch(r"ready tick=([0-9]{1,18})", event):
            if ready != UNKNOWN:
                raise ValueError("Multiple ready markers. Use one Godot log per card.")
            ready = f"tick {match[1]}"
        elif match := re.fullmatch(r"hold tick=[0-9]+ reason=(.+)", event):
            holds[HOLDS.get(match[1], "other")] += 1
        elif match := re.fullmatch(r"focus tick=[0-9]+ session=([0-8]) window=(true|false)", event):
            counts["focus"] += 1
            counts["xr_unfocused"] += match[1] != "5"
            counts["window_unfocused"] += match[2] == "false"
        elif match := re.fullmatch(r"(recovered|resumed|restarted) tick=[0-9]+ paused=(true|false)", event):
            counts[match[1], match[2]] += 1
        elif re.fullmatch(r"paused tick=[0-9]+", event):
            counts["paused"] += 1
        elif re.fullmatch(r"menu_recalled tick=[0-9]+", event):
            counts["menu_recalled"] += 1
        elif event == "tracking=engine_only position_flags=unavailable":
            tracking = "engine only, position flags unavailable"
        elif match := re.fullmatch(r"location tick=[0-9]+ flags=(-?[0-9]+)", event):
            counts["full" if match[1] == "15" else "limited"] += 1
            tracking = f"fully tracked {counts['full']}, incomplete or unavailable {counts['limited']}"
        elif match := re.fullmatch(r"request_exit result=(-?[0-9]{1,10})", event):
            request = match[1]
        elif match := re.fullmatch(r"exit stopping_seen=(true|false) running=(true|false)", event):
            shutdown = f"STOPPING seen {match[1]}, session running {match[2]}"
        elif event == "exit=engine_teardown reason=helper_unavailable":
            shutdown = "engine teardown, helper unavailable"
        elif event.startswith("stopped:"):
            shutdown = "runtime ended the session"
            cause = event.removeprefix("stopped: ").split(".", 1)[0]
            if cause in ("session_stopping", "session_loss_pending", "instance_exiting"):
                shutdown += " (" + cause + ")"
    if snapshot is None and ready == UNKNOWN and not (counts or holds):
        raise ValueError("No pilot launch found. Check the log from the VR flight.")
    rows = details(snapshot or {}) + [
        ("Ready marker", ready),
        ("Startup refusal reason", failure if refused else "none logged"),
        ("Tracking markers", tracking),
        ("Focus markers", f"{counts['focus']} total, XR unfocused {counts['xr_unfocused']}, "
                          f"window unfocused {counts['window_unfocused']}"),
        ("Hold reasons", ", ".join(f"{reason} {n}" for reason, n in holds.items()) or "none logged"),
        ("Recoveries", f"paused {counts['recovered', 'true']}, unpaused {counts['recovered', 'false']}"),
        ("Pause panels, resumes and restarts",
         f"{counts['paused']}, {counts['resumed', 'false']}, {counts['restarted', 'true']}"),
        ("Menu recalls logged", str(counts["menu_recalled"])),
        ("Exit request result", request),
        ("Shutdown", shutdown),
    ]
    return rows, segments


def card(lines):
    rows, segments = _observations(lines)
    table = "\n".join(f"| {key} | {value} |" for key, value in rows)
    return _render(f"""## One launch

A log cannot establish physical use or pilot acceptance. Only VR_PILOT markers are counted. Missing markers leave events unconfirmed. Render targets do not establish what reached either eye.

| Logged observation | Value |
| --- | --- |
{table}""" + _timing_table(segments, "single launch"))


def comparison(first, repeat):
    left, a = _observations(first)
    right, b = _observations(repeat)
    rows = []
    for (key, one), (_, two) in zip(left, right):
        change = UNKNOWN if UNKNOWN in one or UNKNOWN in two else ("yes" if one != two else "no")
        rows.append(f"| {key} | {one} | {two} | {change} |")
    return """# X-PERC-9.3 · Two launches

Compare the logged values only. Verify the headset, connection, controls and physical observations on each pilot card.
Matching values cannot establish identical hardware, a cold launch or headset compatibility.

| Logged observation | First | Repeat | Changed |
| --- | --- | --- | --- |
""" + "\n".join(rows) + _timing_table(a, "first") + _timing_table(b, "repeat") + "\n"


def blank_card() -> str:
    """Return a printable checklist for one launch without reading a log."""
    return _render("""## Manual observations

Use a fresh copy for each launch. Mark unavailable readings as unknown.

- Active runtime and version, renderer, driver and flight backend ______
- Actual per-eye render target (pixels) and reference space ______
- Startup, focus, tracking, interruptions and recovery ______
- Quit behavior and errors ______""")


def _render(observations: str) -> str:
    return f"""# X-PERC-9.3 pilot card

**Highly experimental. Headset behavior is unverified.**

{observations}

## Setup to record

Requested settings, hardware, timing and pilot observations remain unknown until recorded below. Omit device IDs, paths and personal details.

- Date, clean build identity, OS, CPU, GPU and driver version ______
- Requested runtime, renderer, driver, eye size and refresh (Hz) ______
- Headset model, connection, runtime selection, actual refresh (Hz) and audio output ______
- Physical headset or simulator ______  Wired, wireless or direct display ______
- Transmitter model, connection, calibration and control profile ______
- Aircraft, field, paint, scale, weather and scene settings ______
- Measured station and runway references ______  Field estimates ______

## 9.3b Flight and recovery

**Stop if uncomfortable.** Record failures and skipped checks beside each item.

- [ ] Stationary scale, near geometry, both eyes, sound direction and transmitter reach ______
- [ ] Pause and recenter with the headset on. Check menu access ______
- [ ] Take off, cross both ways and bank against sky and ground ______
- [ ] Pass overhead if comfortable, look away and reacquire ______
- [ ] Approach, land, restart and quit ______
- [ ] While safely paused, try headset removal, runtime overlay and radio disconnect separately. Check fresh controls and deliberate resume each time ______
- [ ] Record unexpected camera motion, control input, double images or discomfort ______

## 9.3c Comparison and evaluation

Repeat from a cold launch with a separate card. Compare unaided VR with the matched X-PERC-3 desktop baseline. Enter VR and desktop observations in each cell.

| Range | Measured or estimated | Direction | Bank | Misses | Reacquisition (s) |
| --- | --- | --- | --- | --- | --- |
| 50 m | | | | | |
| 100 m | | | | | |
| 200 m | | | | | |

- Timing source and interval, app CPU/GPU and compositor frame times (ms) ______
- Missed submissions, dropped and synthesized frames, longest miss streak and visible hitches ______
- Cold repeat, attitude readability at 100 m and pacing at the selected refresh ______
- With the optional spotting inset, record any blocked view, distraction or change in reacquisition time ______
- Failures, pilot comfort, willingness to fly again and owner evaluation ______
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--repeat", type=Path, help="Compare a second launch from a different log.")
    parser.add_argument("--out", type=Path, help="Create a new Markdown file instead of printing the card.")
    args = parser.parse_args()
    try:
        with args.log.open(encoding="utf-8-sig", errors="replace") as stream:
            if args.repeat:
                if args.repeat.samefile(args.log):
                    raise ValueError("Use two different launch logs for a comparison.")
                with args.repeat.open(encoding="utf-8-sig", errors="replace") as repeat:
                    report = comparison(stream, repeat)
            else:
                report = card(stream)
        if args.out:
            with args.out.open("x", encoding="utf-8") as output:
                output.write(report)
        else:
            print(report, end="")
    except OSError:
        parser.error("Check that the input is readable and the optional output file is new and writable.")
    except ValueError as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
