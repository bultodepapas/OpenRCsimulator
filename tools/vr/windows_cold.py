"""X-PERC-9.2 cold launch of a debug export inside the Windows VR partition."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import suppress
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import struct
import time
from unittest.mock import patch

from tools.debug import debugctl
from tools.godot.run_checked import run_checked
from tools.testqueue import common
from . import windows_focus
from .windows_simulator import COLD_ARGS, COLD_SIMULATOR, EYE_SIZE, standard_command, startup_hold


READY = "VR_PILOT ready tick=0"
START = "VR_PILOT resumed tick=0 paused=false"
STOP = "VR_PILOT request_exit result=0"
EXIT = "VR_PILOT exit stopping_seen=true running=false"
PANEL_TOLERANCE_M = 0.02


def projection(simulator: Path, name: str) -> dict:
    """Read a correlated stereo frame from the simulator, never the desktop."""
    status = simulator / f"screenshot_status.{name}.json"
    image = simulator / f"screenshot.{name}.bmp"
    if status.exists() or image.exists():
        raise RuntimeError("Expected a fresh simulator capture directory")
    request = {"capture_id": name, "eye": "both", "layer": "projection_native"}
    common.write_json(simulator / "screenshot_request.json", request)
    deadline = time.monotonic() + 10
    while not status.is_file():
        if time.monotonic() >= deadline:
            raise TimeoutError(f"Missing simulator projection {name}")
        time.sleep(0.05)
    meta = json.loads(status.read_text(encoding="utf-8"))
    width, height = EYE_SIZE[0] * 2, EYE_SIZE[1]
    if (any(meta.get(k) != value for k, value in request.items())
            or (meta["width"], meta["height"]) != (width, height)
            or not 0 < meta["requestFrame"] <= meta["capturedFrame"]):
        raise RuntimeError(f"Unexpected simulator projection status for {name}")
    # v1.7.1 writes uncompressed 24-bit BMPs. The pair width is a multiple of four.
    data = image.read_bytes()
    if (len(data) != 54 + width * height * 3 or data[:2] != b"BM"
            or struct.unpack_from("<IIHH", data, 18) != (width, height, 1, 24)):
        raise RuntimeError(f"Invalid simulator projection for {name}")
    return {"capture": name, "frame": meta["capturedFrame"], "sha256": sha256(data).hexdigest()}


def exercise_panel(call, simulator: Path) -> dict:
    """Measure the initial placement before trying the pilot's Recenter action."""
    def error():
        return call("eval", expr="app.flight.vr_view.camera.to_local(app.pause_menu._panel.global_position)"
                    ".distance_to(Vector3(0, 0, -1.65))")

    arrival = projection(simulator, "arrival")
    arrival["panel_error_m"] = error()
    arrival["aligned"] = 0 <= arrival["panel_error_m"] <= PANEL_TOLERANCE_M
    print("Start panel error (m)", arrival["panel_error_m"], flush=True)
    call("key", name="Down")
    call("wait", until="app.pause_menu._buttons[1].has_focus()")
    call("key", name="Enter")
    call("wait", until='app.pause_menu._note == "View centered"')
    call("key", name="Up")
    call("wait", until="app.pause_menu.continue_button.has_focus()")
    call("wait", frames=4)
    arrival["after_recenter_m"] = error()
    if not 0 <= arrival["after_recenter_m"] <= PANEL_TOLERANCE_M:
        raise RuntimeError(f"Panel still misplaced after Recenter: {arrival}")
    return arrival


def exercise_look(call, simulator: Path):
    # Check the transform that came back through OpenXR. A command file by
    # itself proves neither camera movement nor the direction of the axes.
    head = "app.flight.vr_view.camera.transform"
    initial = projection(simulator, "pilot")
    call("mouse", action="drag", button="right", x=650, y=460, to_x=1100, to_y=360)
    call("wait", until=f"{head}.basis.z.x < -0.4 and {head}.basis.z.y < -0.08")
    call("mouse", action="wheel", x=650, y=460, amount=2)
    call("wait", until=f"{head}.origin.x > 0.15 and {head}.basis.z.x < -0.4")
    call("wait", frames=4)
    turned = projection(simulator, "turn")
    if turned["frame"] <= initial["frame"] or turned["sha256"] == initial["sha256"]:
        raise RuntimeError("Simulator did not display a new view during the turn")
    call("key", name="Home")
    call("wait", until=f"{head}.origin.length() < 0.02 and {head}.basis.z.z > 0.995")
    flight = call("state", fresh=True)["flight"]
    if flight["tick"] != 0 or not flight["paused"]:
        raise RuntimeError("The simulator look controls started the flight")
    return [initial, turned]


def toggle_spotter(call, *, enable: bool, tick: int) -> None:
    """Use keyboard navigation from Start or Resume, without advancing the flight."""
    button = "app.pause_menu._spotter_button"
    spotter = "app.flight._vr_spotter"
    off = f'{spotter} == null and {button}.text.ends_with("Off")'
    on = f'{spotter} != null and {button}.text.ends_with("On")'
    call("wait", until="app.pause_menu.continue_button.has_focus()")
    call("wait", until=off if enable else on)
    for index in (1, 2, 3):
        call("key", name="Down")
        call("wait", until=f"app.pause_menu._buttons[{index}].has_focus()")
    call("wait", until=f"{button}.has_focus()")
    call("key", name="Enter")
    call("wait", until=on if enable else off)
    if enable:
        check_spotter_visible(call, False)
        for index in (2, 1, 0):
            call("key", name="Up")
            call("wait", until=f"app.pause_menu._buttons[{index}].has_focus()")
    flight = call("state", fresh=True)["flight"]
    if not flight["paused"] or flight["tick"] != tick:
        raise RuntimeError("Toggling the spotting inset advanced the flight")


def check_spotter_visible(call, visible: bool) -> None:
    spotter = "app.flight._vr_spotter"
    # SubViewport.UPDATE_DISABLED is zero. Check the actual quad and feed too.
    for expression in (f"{spotter}.shown", f"{spotter}.screen.is_visible_in_tree()",
                       f"{spotter}._viewport.render_target_update_mode != 0"):
        if call("eval", expr=expression) is not visible:
            raise RuntimeError(f"Expected {expression} to be {visible}")


def exercise_focus(call, wait_for, simulator: Path, *, check_spotter=False) -> int:
    # The runtime changes session state. The Windows desktop keeps focus.
    target = simulator / "session_focus_command.json"
    common.write_json(target, {"focused": False})
    held = int(wait_for(r"VR_PILOT hold tick=([1-9]\d*) reason=Waiting for headset focus")[1])
    if held < 24:
        raise RuntimeError("Expected an interruption during a running flight")
    wait_for(rf"VR_PILOT focus tick={held} session=4 window=true")
    if check_spotter:
        check_spotter_visible(call, False)
    call("key", name="Enter")
    for restored in (False, True):
        if restored:
            common.write_json(target, {"focused": True})
            wait_for(rf"VR_PILOT recovered tick={held} paused=true")
        call("wait", frames=3)
        flight = call("state", fresh=True)["flight"]
        if not flight["paused"] or flight["tick"] != held:
            raise RuntimeError("The flight advanced before explicit focus recovery")
    call("key", name="Enter")
    wait_for(rf"VR_PILOT resumed tick={held} paused=false")
    call("wait", until=f"app.flight.session.sim.tick >= {held + 24}")
    if check_spotter:
        check_spotter_visible(call, True)
    return held


def _exercise(job, bridge_log: Path, port: int, *, spotter=None) -> tuple[int, int, list, dict]:
    # The bridge flushes this private JSONL file while the checked runner
    # buffers stdout. Wait for our listener before sending the session token.
    def wait_for(pattern, timeout=20):
        deadline = time.monotonic() + timeout
        waiting = ""
        checked_preview = False
        while time.monotonic() < deadline:
            if job.done():
                raise RuntimeError(f"Export exited before {pattern}. See {job.result()['log']}")
            if bridge_log.is_file():
                text = bridge_log.read_text(encoding="utf-8", errors="replace")
                match = re.search(pattern, text)
                if match:
                    return match
                if pattern == READY:
                    reason = startup_hold(text)
                    if reason and reason != waiting:
                        detail = ""
                        if reason == windows_focus.WINDOW_HOLD and not checked_preview:
                            checked_preview = True
                            detail = " (" + windows_focus.request_focus(pid, call) + ")"
                        print("Cold launch waiting at tick zero:", reason + detail, flush=True)
                    waiting = reason
            time.sleep(0.1)
        if waiting:
            raise TimeoutError(f"Cold launch held at tick zero: {waiting}. See {bridge_log}")
        raise TimeoutError(f"Missing {pattern} in {bridge_log}")

    def call(command, **args):
        return debugctl.result_of(command, args, timeout=15, to_port=port)

    listener = wait_for(windows_focus.listener_pattern(port), 120)
    pid = windows_focus.owner(call, listener, bridge_log.parent)
    try:
        wait_for(READY, 100)
        call("wait", frames=3)
        initial = call("state", fresh=True)["flight"]
        if initial["tick"] != 0 or not initial["paused"] or initial["radio_connected"]:
            raise RuntimeError("Expected a held keyboard start at tick zero")
        simulator = bridge_log.parent / COLD_SIMULATOR
        arrival = exercise_panel(call, simulator)
        projections = exercise_look(call, simulator)
        if spotter is not None:
            toggle_spotter(call, enable=True, tick=0)
        call("key", name="Enter")
        wait_for(START)
        call("wait", until="app.flight.session.sim.tick >= 24")
        if spotter is not None:
            check_spotter_visible(call, True)
            spotter.update(projection(simulator, "spotter"))
            if spotter["frame"] <= projections[-1]["frame"]:
                raise RuntimeError("Stale spotting inset capture")
        held = exercise_focus(call, wait_for, simulator, check_spotter=spotter is not None)
        call("key", name="Escape")
        tick = int(wait_for(rf"VR_PILOT paused tick=(?!{held}\b)([1-9]\d*)")[1])
        paused = call("state", fresh=True)["flight"]
        if tick <= held or paused["tick"] != tick or not paused["paused"] or paused["fault"] or paused["crashed"]:
            raise RuntimeError("The exported flight did not pause cleanly")
        if spotter is not None:
            check_spotter_visible(call, False)
            toggle_spotter(call, enable=False, tick=tick)
        # The bridge's generic quit skips AppRoot and its OpenXR exit helper.
        call("press", text="Quit", mode="signal", frames=0)
        return held, tick, projections, arrival
    except Exception:
        if not job.done():
            with suppress(Exception):
                call("quit", code=1)
        raise


def drive(exe: Path, folder: Path, env: dict, *, check_spotter=False) -> dict:
    """The caller holds exclusive desktop admission and supplies a private simulator."""
    profile = folder.resolve()
    bridge_log = profile / "bridge.jsonl"
    port = debugctl.free_port()
    child = dict(env, APPDATA=str(profile), LOCALAPPDATA=str(profile), OPENRC_TELEMETRY_DISABLE="1",
                 OPENRC_VR_DEMO_LOOK="1", **windows_focus.bridge_env(profile, port))
    command = standard_command(exe) + COLD_ARGS
    required = ["OpenXR Simulator Runtime", "VR_PILOT diagnostics ", "VR_PILOT demo_look=enabled",
                "VR_PILOT location tick=0 flags=15",
                READY, START, STOP, EXIT]
    with patch.dict(os.environ, child, clear=True), ThreadPoolExecutor(max_workers=1) as runner:
        job = runner.submit(run_checked, command, folder / "checks", label="cold", timeout=300, required=required)
        spotter = {} if check_spotter else None
        held, tick, projections, arrival = _exercise(job, bridge_log, port, spotter=spotter)
        result = job.result()
    log = Path(result["log"])
    text = log.read_text(encoding="utf-8", errors="replace")
    if (not result["ok"] or not result["complete"] or "XR_ERROR_" in text
            or "OpenXR: Failed to end session" in text):
        raise RuntimeError(f"Cold flight or shutdown failed. See {log}")
    events = re.findall(r"^VR_PILOT (?:ready|resumed|paused|request_exit|exit|timeout).*$", text, re.M)
    holds = re.findall(r"^VR_PILOT hold .*$", text[text.find(START):], re.M)
    if holds != [f"VR_PILOT hold tick={held} reason=Waiting for headset focus"] or events[-7:] != [
            READY, START, f"VR_PILOT paused tick={held}", f"VR_PILOT resumed tick={held} paused=false",
            f"VR_PILOT paused tick={tick}", STOP, EXIT]:
        raise RuntimeError(f"Unexpected flight sequence {events}. See {log}")
    diagnostics, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    xr = json.loads(diagnostics)
    if (xr["system"]["XRRuntimeName"] != "OpenXR Simulator Runtime"
            or xr["template"] is not True or xr["debug"] is not True or xr["use_xr"] is not True
            or xr["renderer"] != "mobile" or xr["driver"] != "vulkan" or xr["view_count"] != 2
            or xr["session"] != 5 or xr["space"] != 4 or xr["window_focused"] is not True):
        raise RuntimeError(f"Expected a focused stereo debug export in Stage space. See {log}")
    return {**({"spotter": spotter} if check_spotter else {}),
            "log": str(log), "report": result["report"], "paused_tick": tick, "arrival": arrival,
            "xr_focus_hold_tick": held, "projections": projections, "demo_look": ["turn", "tilt", "lean", "reset"],
            "gpu": xr["gpu"], "backend": xr["backend"]}
