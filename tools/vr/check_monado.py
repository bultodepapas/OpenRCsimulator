"""Check a private Linux OpenXR flight, focus recovery, shutdown and exact replay."""

import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import secrets
import signal
import subprocess
import sys
import tempfile
import time


ROOT = Path(__file__).resolve().parents[2]
MOTION = ROOT / "tools/vr/monado_motion.py"


@contextmanager
def child(command, log, env, stop=signal.SIGTERM):
    with log.open("wb") as output, subprocess.Popen(
        command, env=env, stdin=subprocess.PIPE, stdout=output, stderr=subprocess.STDOUT
    ) as process:
        try:
            yield process
        finally:
            if process.poll() is None:
                process.send_signal(stop)
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()


def wait_for(process, ready, log):
    deadline = time.monotonic() + 30
    while not ready():
        if process.poll() is not None or time.monotonic() >= deadline:
            raise RuntimeError(f"Startup failed. See {log}")
        time.sleep(0.05)


def listening(path):
    # The Remote driver binds before the compositor is ready for clients.
    return path.is_socket() and any(
        line.endswith(" " + str(path)) and int(line.split()[3], 16) & 0x10000
        for line in Path("/proc/net/unix").read_text().splitlines()[1:]
    )


def check_service(pid, endpoint):
    fds = {p.readlink().name for p in Path(f"/proc/{pid}/fd").iterdir() if p.is_symlink()}
    for proto in ("tcp", "tcp6", "udp", "udp6"):
        for row in Path("/proc/net", proto).read_text().splitlines()[1:]:
            if f"socket:[{row.split()[9]}]" in fds:
                raise RuntimeError("Unexpected IP socket on Monado Remote")
    for row in Path("/proc/net/unix").read_text().splitlines()[1:]:
        if row.endswith(" " + str(endpoint)) and f"socket:[{row.split()[6]}]" in fds:
            return
    raise RuntimeError("Missing private Monado Remote endpoint")


def switch_windows(display, server, engine, log, env):
    def xdotool(*args):
        if server.poll() is not None or int(Path(f"/tmp/.X{display}-lock").read_text()) != server.pid:
            raise RuntimeError("Private Xvfb display lost")
        return subprocess.check_output(["xdotool", *args], env=env, text=True, timeout=5).strip()

    # Only change focus on the Xvfb instance started for this probe.
    deadline = time.monotonic() + 300
    for focused in ("false", "true"):
        while not log.is_file() or f"VR_PROBE request_window_focus={focused}" not in log.read_text(errors="replace"):
            if engine.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError(f"Missing focus cue {focused}. See {log}")
            time.sleep(0.1)
        app = xdotool("search", "--onlyvisible", "--name", "DEBUG|OpenRC Simulator")
        mono = xdotool("search", "--onlyvisible", "--name", "^Monado$")
        if not app.isdecimal() or not mono.isdecimal() or app == mono:
            raise RuntimeError("Expected one Godot and one Monado window")
        if focused == "false":
            xdotool("windowfocus", app)
            time.sleep(0.5)
        xdotool("windowfocus", app if focused == "true" else mono)


def run_flight(args, out, runtime, env):
    display = 100 + secrets.randbelow(10000)
    if Path(f"/tmp/.X11-unix/X{display}").exists() or Path(f"/tmp/.X{display}-lock").exists():
        raise RuntimeError("X display in use. Retry with a new run.")
    auth = runtime / "authority"
    auth.touch(mode=0o600)
    sockets = runtime / "sockets"
    sockets.mkdir(mode=0o700)
    env.pop("WAYLAND_DISPLAY", None)
    env.update(DISPLAY=f":{display}", XAUTHORITY=str(auth), XDG_RUNTIME_DIR=str(runtime),
               SOCKET_WRAPPER_DIR=str(sockets), LD_PRELOAD=str(args.wrapper.resolve(strict=True)),
               XRT_COMPOSITOR_FORCE_XCB="1", OPENRC_VR_CAPTURE_EYES="1", OPENRC_VR_MOTION="1",
               OPENRC_VR_FOCUS="1")
    subprocess.run([sys.executable, MOTION, "--check"], env=env, check=True)
    subprocess.run(["xauth", "-q"], input=f"add :{display} MIT-MAGIC-COOKIE-1 {secrets.token_hex(16)}\n",
                   env=env, text=True, check=True)
    config = Path(env["XDG_CONFIG_HOME"]) / "monado"
    config.mkdir()
    (config / "config_v0.json").write_text(json.dumps(
        {"active": "remote", "remote": {"version": 0, "port": 43971, "view_count": 2}}))
    markers = ["VR_PILOT ready tick=0", "VR_PROBE eye=0 size=", "VR_PROBE eye=1 size=",
               "VR_PROBE focus_resumed tick=", "VR_PROBE completed 1200 ticks",
               "VR_PILOT request_exit result=0", "VR_PILOT exit stopping_seen=true running=false"]
    runner = [sys.executable, "tools/godot/run_checked.py", "--timeout", "300", "--out-dir", out / "check"]
    for marker in markers:
        runner.extend(["--require-text", marker])
    runner.extend(["--", args.godot, "--path", "app", "--audio-driver", "Dummy", "--display-driver", "x11",
                   "--resolution", "1920x1080", "--xr-mode", "on", "--rendering-method", "mobile",
                   "--rendering-driver", "vulkan", "--script", "res://tests/probe_vr_runtime.gd", "--",
                   "--vr-pilot", "--quick-flight", "--start=runway"])
    log = out / "profile/godot/app_userdata/OpenRC Simulator/logs/godot.log"
    xvfb = ["Xvfb", f":{display}", "-screen", "0", "1920x1080x24", "-auth", auth, "-nolisten", "tcp", "-noreset"]
    with child(xvfb, out / "xvfb.log", env) as server:
        wait_for(server, Path(f"/tmp/.X11-unix/X{display}").exists, out / "xvfb.log")
        with child(["monado-service"], out / "monado.log", dict(env, P_OVERRIDE_ACTIVE_CONFIG="remote")) as service:
            endpoint = sockets / "T01ABC3"
            wait_for(service, lambda: listening(endpoint), out / "monado.log")
            check_service(service.pid, endpoint)
            wait_for(service, lambda: listening(runtime / "monado_comp_ipc"), out / "monado.log")
            with child([sys.executable, MOTION, "--log", log], out / "motion.log", env) as driver:
                # run_checked handles SIGINT and reaps its Godot process group.
                with child(runner, out / "checked.log", env, signal.SIGINT) as engine:
                    switch_windows(display, server, engine, log, env)
                    if engine.wait(timeout=90) or driver.wait(timeout=5):
                        raise RuntimeError(f"Flight failed. See {out}")


def verify(args, out, env):
    engine, = (out / "check").glob("*/engine.log")
    text = engine.read_text(errors="replace")
    if "XR_ERROR_" in text or "OpenXR: Failed to end session" in text:
        raise RuntimeError(f"OpenXR reported a runtime error. See {engine}")
    summary, = re.findall(r"^VR_PROBE flight (.+)$", text, re.MULTILINE)
    flight = json.loads(summary)
    if (flight["backend"] != args.backend or flight["backend_ok"] is not True or
            flight["accepted_ticks"] != 1200 or flight["native_ticks"] != (1200 if args.backend == "native" else 0)
            or flight["numeric_sha256"] != args.digest or flight["aircraft_reacquired"] is not True):
        raise RuntimeError("Unexpected solver, flight or head movement")
    recording, = (out / "profile").rglob("*.orfl")
    subprocess.run([sys.executable, "tools/flight_log/flight_log.py", "replay", recording, "--out", out / "replay"],
                   env=dict(env, GODOT=str(args.godot)), check=True)
    replay = json.loads((out / "replay/replay.json").read_text())
    if (replay["mode"] != "exact" or replay["status"] != "ok" or not replay["complete"]
            or replay["rows"] != 1201 or replay["first_tick"] != 0 or replay["final_tick"] != 1200):
        raise RuntimeError("Exact replay failed")
    print(f"Matched {args.backend} and 1200 ticks. Focus, shutdown and exact replay passed. Inspect eyes in {out}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--wrapper", type=Path, default=Path("/usr/lib/x86_64-linux-gnu/libsocket_wrapper.so"))
    parser.add_argument("--digest", required=True)
    parser.add_argument("--backend", choices=("gdscript_reference", "native"), required=True)
    args = parser.parse_args()
    args.godot = args.godot.resolve(strict=True)
    os.chdir(ROOT)
    if not re.fullmatch("[0-9a-f]{64}", args.digest) or not Path(os.getenv("XR_RUNTIME_JSON", "")).is_file():
        parser.error("Set XR_RUNTIME_JSON to the private Monado manifest and supply the paired flight digest")
    if not Path("app/native/vr_exit/vr_exit.gdextension").is_file():
        parser.error("Build the optional shutdown helper before this strict test")
    Path("tmp").mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="vr-check-", dir=ROOT / "tmp"))
    print(f"OpenXR evidence in {out}", flush=True)
    env = dict(os.environ, OPENRC_TELEMETRY_DISABLE="1", OPENRC_SCENERY="off", OPENRC_RUNWAY_MEADOW="off",
               OPENRC_SCENERY_BIRDS="off", OPENRC_SCENERY_AUDIO="off", OPENRC_LAKE_LIFE="0",
               OPENRC_SCENE_DETAIL="low", OPENRC_NATURAL_LIGHT="off")
    for key, name in (("HOME", "home"), ("XDG_DATA_HOME", "profile"), ("XDG_CACHE_HOME", "cache"),
                      ("XDG_CONFIG_HOME", "config")):
        (out / name).mkdir(mode=0o700)
        env[key] = str(out / name)
    with tempfile.TemporaryDirectory(prefix="vr-xr-") as folder:
        run_flight(args, out, Path(folder), env.copy())
    verify(args, out, env)


if __name__ == "__main__":
    main()
