"""X-PERC-9.2 cold launch of a debug export inside the Windows VR partition."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import suppress
import json
import os
from pathlib import Path
import re
import secrets
import time
from unittest.mock import patch

from tools.debug import debugctl
from tools.godot.run_checked import run_checked
from .windows_simulator import standard_command


READY = "VR_PILOT ready tick=0"
START = "VR_PILOT resumed tick=0 paused=false"
STOP = "VR_PILOT request_exit result=0"
EXIT = "VR_PILOT exit stopping_seen=true running=false"


def _exercise(job, bridge_log: Path, port: int) -> int:
    # The bridge flushes this private JSONL file while the checked runner
    # buffers stdout. Wait for our listener before sending the session token.
    def wait_for(pattern, timeout=20):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if job.done():
                raise RuntimeError(f"Export exited before {pattern}. See {job.result()['log']}")
            if bridge_log.is_file():
                match = re.search(pattern, bridge_log.read_text(encoding="utf-8", errors="replace"))
                if match:
                    return match
            time.sleep(0.1)
        raise TimeoutError(f"Missing {pattern} in {bridge_log}")

    def call(command, **args):
        return debugctl.result_of(command, args, timeout=15, to_port=port)

    listener = wait_for(rf"debug bridge: listening on 127\.0\.0\.1:{port} \(pid (\d+)\)", 120)
    ping = call("ping")
    if ping["pid"] != int(listener[1]) or Path(ping["out_dir"]) != bridge_log.parent:
        raise RuntimeError("Unexpected debug bridge owner")
    try:
        wait_for(READY, 100)
        call("wait", frames=3)
        initial = call("state", fresh=True)["flight"]
        if initial["tick"] != 0 or not initial["paused"] or initial["radio_connected"]:
            raise RuntimeError("Expected a held keyboard start at tick zero")
        call("key", name="Enter")
        wait_for(START)
        call("wait", until="app.flight.session.sim.tick >= 24")
        call("key", name="Escape")
        tick = int(wait_for(r"VR_PILOT paused tick=([1-9]\d*)")[1])
        paused = call("state", fresh=True)["flight"]
        if tick < 24 or paused["tick"] != tick or not paused["paused"] or paused["fault"] or paused["crashed"]:
            raise RuntimeError("The exported flight did not pause cleanly")
        # The bridge's generic quit skips AppRoot and its OpenXR exit helper.
        call("press", text="Quit", mode="signal", frames=0)
        return tick
    except Exception:
        if not job.done():
            with suppress(Exception):
                call("quit", code=1)
        raise


def drive(exe: Path, folder: Path, env: dict) -> dict:
    """The caller holds exclusive desktop admission and supplies a private simulator."""
    profile = folder.resolve() / "profile"
    profile.mkdir(parents=True)
    bridge_log = profile / "bridge.jsonl"
    port = debugctl.free_port()
    child = dict(env, APPDATA=str(profile), LOCALAPPDATA=str(profile), OPENRC_TELEMETRY_DISABLE="1",
                 OPENRC_DEBUG_BRIDGE=str(port), OPENRC_DEBUG_TOKEN=secrets.token_hex(32),
                 OPENRC_DEBUG_LOG=str(bridge_log), OPENRC_DEBUG_OUT=str(profile))
    command = standard_command(exe) + [
        "--audio-driver", "Dummy", "--resolution", "1920x1080", "--xr-mode", "on",
        "--rendering-method", "mobile", "--rendering-driver", "vulkan", "--", "--vr-pilot",
    ]
    required = ["OpenXR Simulator Runtime", "VR_PILOT diagnostics ", READY, START, STOP, EXIT]
    with patch.dict(os.environ, child, clear=True), ThreadPoolExecutor(max_workers=1) as runner:
        job = runner.submit(run_checked, command, folder / "checks", label="cold", timeout=300, required=required)
        tick = _exercise(job, bridge_log, port)
        result = job.result()
    log = Path(result["log"])
    text = log.read_text(encoding="utf-8", errors="replace")
    if (not result["ok"] or not result["complete"] or "XR_ERROR_" in text
            or "OpenXR: Failed to end session" in text or "VR_PILOT hold tick=" in text[text.find(START):]):
        raise RuntimeError(f"Cold flight or shutdown failed. See {log}")
    events = re.findall(r"^VR_PILOT (?:ready|resumed|paused|request_exit|exit|timeout).*$", text, re.M)
    if events[-5:] != [READY, START, f"VR_PILOT paused tick={tick}", STOP, EXIT]:
        raise RuntimeError(f"Unexpected flight sequence {events}. See {log}")
    diagnostics, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    xr = json.loads(diagnostics)
    if (xr["system"]["XRRuntimeName"] != "OpenXR Simulator Runtime"
            or xr["template"] is not True or xr["debug"] is not True or xr["use_xr"] is not True
            or xr["renderer"] != "mobile" or xr["driver"] != "vulkan" or xr["view_count"] != 2
            or xr["session"] != 5 or xr["space"] != 4 or xr["window_focused"] is not True):
        raise RuntimeError(f"Expected a focused stereo debug export in Stage space. See {log}")
    return {"log": str(log), "report": result["report"], "paused_tick": tick,
            "gpu": xr["gpu"], "backend": xr["backend"]}
