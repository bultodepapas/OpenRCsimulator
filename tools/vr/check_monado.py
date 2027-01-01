"""Check a private Linux OpenXR flight, focus recovery, shutdown and exact replay."""

import argparse
from contextlib import contextmanager, nullcontext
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
if __name__ == "__main__":
    sys.path.insert(0, str(ROOT))
from tools.testqueue import snapshots
from tools.vr import windows_edition
from tools.vr.flight_match import REPLAY_MARKER, baseline, replay_args, verify_replay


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


def private_keyboard(display, server, env):
    def xdotool(*args):
        if server.poll() is not None or int(Path(f"/tmp/.X{display}-lock").read_text()) != server.pid:
            raise RuntimeError("Private Xvfb display lost")
        return subprocess.check_output(["xdotool", *args], env=env, text=True, timeout=5).strip()

    return xdotool


def switch_windows(display, server, engine, log, env, timeout=300):
    xdotool = private_keyboard(display, server, env)
    # Only change focus on the Xvfb instance started for this probe.
    deadline = time.monotonic() + timeout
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


def focus_package(xdotool, exe):
    window = xdotool("search", "--onlyvisible", "--name", "OpenRC Simulator|DEBUG")
    if not window.isdecimal():
        raise RuntimeError("Expected one packaged game window")
    pid = xdotool("getwindowpid", window)
    if not pid.isdecimal() or Path(f"/proc/{pid}/exe").resolve(strict=True) != exe:
        raise RuntimeError("Window does not belong to this executable")
    xdotool("windowfocus", window)
    return window, pid


def drive_package(exe, display, server, engine, log, compositor, env, *, edition=False):
    """Use the visible app on our Xvfb display, without a test script or bridge."""
    xdotool = private_keyboard(display, server, env)
    deadline = time.monotonic() + 280

    def wait(predicate, label):
        while not predicate():
            if engine.poll() is not None or time.monotonic() >= deadline:
                raise RuntimeError(f"Missing {label}. See {log}")
            time.sleep(0.1)

    def cue(pattern):
        wait(lambda: log.is_file() and re.search("^VR_PILOT " + pattern, log.read_text(errors="replace"), re.M),
             pattern)

    def frames():
        return compositor.read_bytes().count(b"[pa_mark_gpu_done] Delivered frame")

    def settle(count):
        # The first cold shader draw may still be compiling at the ready marker.
        target = frames() + count
        wait(lambda: frames() >= target, "compositor frames")

    cue("paused tick=0")
    window, pid = focus_package(xdotool, exe)

    def key(name):
        if xdotool("getwindowfocus", "-f") != window or xdotool("getwindowpid", window) != pid:
            raise RuntimeError("Lost the private game window")
        xdotool("keydown", name)
        time.sleep(0.14)
        xdotool("keyup", name)

    cue("ready tick=0")
    settle(3)
    if edition:
        key("End")
        cue("menu_recalled tick=0")
    key("Return")
    cue("resumed tick=0 paused=false")
    settle(5)
    key("Escape")
    cue(r"paused tick=[1-9]\d*")
    # Restart returns focus to Resume. Spotting inset sits between Restart and Quit.
    for count in (2, 4):
        settle(2)
        for _ in range(count):
            key("Down")
            settle(2)
        key("Return")
        if count == 2:
            cue("restarted tick=0 paused=true")


def with_position_layer(env, runtime, log, library):
    # Only the source probe's loader sees this explicit API layer. No
    # installation, activation, or changes to the Monado service or replay.
    name = "XR_APILAYER_OPENRC_position_test"
    folder = runtime / "layers"
    folder.mkdir(mode=0o700)
    manifest = {"file_format_version": "1.0.0", "api_layer": {
        "name": name, "library_path": str(library), "api_version": "1.0",
        "implementation_version": "1", "description": "OpenRC test-only VIEW position loss"}}
    (folder / "position.json").write_text(json.dumps(manifest))
    return dict(env, XR_API_LAYER_PATH=str(folder), XR_ENABLE_API_LAYERS=name,
                OPENRC_VR_POSITION_TEST=str(log.parent.parent / "vr-position-test"))


PACK_HELPERS = (
    "tools/vr/check_edition_pack.gd", "tools/vr/probe_edition_pack.gd", "tools/vr/check_monado.py",
    "tools/vr/monado_motion.py", "tools/vr/flight_match.py", "app/tests/test_vr_flight.gd",
    "app/tests/probe_vr_runtime.gd", "app/tests/vr_flight_observations.gd", "app/tests/vr_eye_capture.gd",
    "app/app_state/vr_flight_timing.gd",
    "app/native/vr_exit/vr_exit.gdextension", "app/native/vr_exit/libopenrc_vr_exit.so",
)


@contextmanager
def pack_inputs(pack, out, *, spotter=False):
    """Pin both the game and the external tests, including the Linux bridge."""
    files = {name: ROOT / name for name in PACK_HELPERS}
    if spotter:
        for name in ("app/render/camera/vr_spotter.gd", "app/render/camera/magnifier.gd"):
            files[name] = ROOT / name
    files["pack"] = pack
    before = {key: snapshots._file_stat(path) for key, path in files.items()}
    pins = {key: snapshots._read_hash(path, before[key]) for key, path in files.items()}
    print(f"VR pack SHA-256 {pins['pack']}", flush=True)
    yield
    # Each process reopens the pack. Reject replacements, even with identical bytes.
    for key, path in files.items():
        if snapshots._read_hash(path, before[key]) != pins[key]:
            raise ValueError(f"VR test input changed during the flight: {path}")
    (out / "inputs.json").write_text(json.dumps(pins, indent=2) + "\n")


def pack_baseline(args, out, env):
    """Check the embedded edition and derive the reference on this editor and OS."""
    checked = out / "paired"
    # The pose driver refuses a pre-existing game log. Keep the reference
    # flight's profile separate so the rendered launch is genuinely fresh.
    profile = checked / "profile"
    profile.mkdir(parents=True, mode=0o700, exist_ok=True)
    subprocess.run([sys.executable, "tools/godot/run_checked.py", "--out-dir", checked, "--timeout", "180",
                    "--require-text", "VR_EDITION verified", "--require-text", "VR flight:",
                    "--require-text", ", 0 failed", "--", args.godot, "--headless", "--audio-driver", "Dummy",
                    "--xr-mode", "off", "--main-pack", args.pack, "--script", ROOT / "tools/vr/check_edition_pack.gd"],
                   env=dict(env, XDG_DATA_HOME=str(profile)), check=True)
    log, = checked.glob("*/engine.log")
    backend, numeric = baseline(log.read_text(errors="replace"))
    if backend != args.backend or (args.digest and numeric != args.digest):
        raise RuntimeError("Packed flight differs from the requested backend or digest")
    if any(profile.rglob("*.orfl")):
        raise RuntimeError("Unexpected recording before the rendered flight")
    return numeric


def flight_command(args, out):
    probe = "res://tests/probe_vr_runtime.gd"
    if args.pack:
        command = [args.godot, "--main-pack", args.pack]
        probe = str(ROOT / "tools/vr/probe_edition_pack.gd")
    else:
        command = [args.package] if args.package else [args.godot, "--path", "app"]
    command += ["--audio-driver", "Dummy", "--display-driver", "x11", "--resolution", "1920x1080"]
    if args.edition or args.pack:
        # Overriding XR mode here would hide missing multiview shaders in the preset.
        log = out / "profile" / windows_edition.PRODUCT / "logs/godot.log"
    else:
        command += ["--xr-mode", "on", "--rendering-method", "mobile", "--rendering-driver", "vulkan"]
        log = out / "profile/godot/app_userdata/OpenRC Simulator/logs/godot.log"
    if not args.package:
        command += ["--script", probe, "--", "--vr-pilot", "--quick-flight", "--start=runway"]
    elif not args.edition:
        command += ["--", "--vr-pilot"]
    return command, log


def private_environment(out):
    env = dict(os.environ, OPENRC_TELEMETRY_DISABLE="1", OPENRC_SCENERY="off", OPENRC_RUNWAY_MEADOW="off",
               OPENRC_SCENERY_BIRDS="off", OPENRC_SCENERY_AUDIO="off", OPENRC_LAKE_LIFE="0",
               OPENRC_SCENE_DETAIL="low", OPENRC_NATURAL_LIGHT="off")
    for key in list(env):
        if key.startswith(("OPENRC_DEBUG_", "OPENRC_VR_")):
            env.pop(key)
    for key, name in (("HOME", "home"), ("XDG_DATA_HOME", "profile"), ("XDG_CACHE_HOME", "cache"),
                      ("XDG_CONFIG_HOME", "config")):
        (out / name).mkdir(mode=0o700)
        env[key] = str(out / name)
    return env


@contextmanager
def private_remote(out, runtime, env, wrapper, *, pacing=False):
    """Start a private X display and Monado Remote with verified Unix transport."""
    display = 100 + secrets.randbelow(10000)
    if Path(f"/tmp/.X11-unix/X{display}").exists() or Path(f"/tmp/.X{display}-lock").exists():
        raise RuntimeError("X display in use. Retry with a new run.")
    auth = runtime / "authority"
    auth.touch(mode=0o600)
    sockets = runtime / "sockets"
    sockets.mkdir(mode=0o700)
    env.pop("WAYLAND_DISPLAY", None)
    env.update(DISPLAY=f":{display}", XAUTHORITY=str(auth), XDG_RUNTIME_DIR=str(runtime),
               SOCKET_WRAPPER_DIR=str(sockets), LD_PRELOAD=str(wrapper.resolve(strict=True)),
               XRT_COMPOSITOR_FORCE_XCB="1")
    subprocess.run([sys.executable, MOTION, "--check"], env=env, check=True)
    subprocess.run(["xauth", "-q"], input=f"add :{display} MIT-MAGIC-COOKIE-1 {secrets.token_hex(16)}\n",
                   env=env, text=True, check=True)
    config = Path(env["XDG_CONFIG_HOME"]) / "monado"
    config.mkdir()
    (config / "config_v0.json").write_text(json.dumps(
        {"active": "remote", "remote": {"version": 0, "port": 43971, "view_count": 2}}))
    xvfb = ["Xvfb", f":{display}", "-screen", "0", "1920x1080x24", "-auth", auth, "-nolisten", "tcp", "-noreset"]
    with child(xvfb, out / "xvfb.log", env) as server:
        wait_for(server, Path(f"/tmp/.X11-unix/X{display}").exists, out / "xvfb.log")
        service_env = dict(env, P_OVERRIDE_ACTIVE_CONFIG="remote")
        if pacing:
            service_env["U_PACING_APP_LOG"] = "debug"
        with child(["monado-service"], out / "monado.log", service_env) as service:
            endpoint = sockets / "T01ABC3"
            wait_for(service, lambda: listening(endpoint), out / "monado.log")
            check_service(service.pid, endpoint)
            wait_for(service, lambda: listening(runtime / "monado_comp_ipc"), out / "monado.log")
            yield display, server


def run_flight(args, out, runtime, env):
    if not args.package:
        env.update(OPENRC_VR_MOTION="1", OPENRC_VR_FOCUS="1")
        if not args.time_spotter:
            env.update(OPENRC_VR_CAPTURE_EYES="1", OPENRC_VR_CAPTURE_LEAN="1")
    markers = ["VR_PILOT location tick=0 flags=15", "VR_PILOT ready tick=0", "VR_PILOT request_exit result=0",
               "VR_PILOT exit stopping_seen=true running=false"]
    if args.package:
        markers.extend(["VR_PILOT resumed tick=0 paused=false", "VR_PILOT restarted tick=0 paused=true"])
    else:
        markers.extend(["VR_PROBE focus_resumed tick=", "VR_PROBE completed 1200 ticks"])
        if not args.time_spotter:
            markers.extend(["VR_PROBE eye=0 size=", "VR_PROBE eye=1 size=",
                            "VR_PROBE lean_eye=0 size=", "VR_PROBE lean_eye=1 size="])
    env.pop("OPENRC_VR_VISIBILITY", None)
    env.pop("OPENRC_VR_PROBE_MSAA", None)
    timeout = 900 if args.moving or args.spotter or args.spotter_pass or args.time_spotter else 300
    if args.pilot_timing:
        env["OPENRC_VR_TIMING"] = "1"
        markers.append("VR_PILOT timing ")
    if args.time_spotter:
        env["OPENRC_VR_VISIBILITY"] = "spotter-timing"
        markers.extend(["VR_PROBE timing ", "VR_PROBE pass complete tick=0"])
    if args.spotter_pass:
        env["OPENRC_VR_VISIBILITY"] = "spotter-pass"
        markers.extend(["VR_PROBE pass complete tick=0", "VR_PROBE pass flight suspended tick=1200"])
    if args.spotter:
        env["OPENRC_VR_VISIBILITY"] = "spotter"
        markers.append("VR_PROBE spotter complete tick=0")
    if args.moving:
        env["OPENRC_VR_VISIBILITY"] = "moving"
        if args.silhouette:
            env["OPENRC_VR_VISIBILITY"] = "silhouette"
            markers.append("VR_PROBE silhouette factory")
            if args.msaa is not None:
                env["OPENRC_VR_PROBE_MSAA"] = args.msaa
        elif args.compare_honeybee:
            env["OPENRC_VR_VISIBILITY"] = "honeybee"
            markers.append("VR_PROBE paint pair=factory,honeybee")
        markers.append("VR_PROBE moving complete tick=0 frames=60")
    if args.visibility:
        env["OPENRC_VR_VISIBILITY"] = "1"
        markers.append("VR_PROBE visibility complete tick=0")
    if args.position_layer:
        markers.extend(["VR_LAYER position test active",
                        "VR_PROBE position=I flags=7", "VR_PROBE position=L flags=5",
                        "VR_PROBE position_resumed=I", "VR_PROBE position_resumed=L"])
    runner = [sys.executable, "tools/godot/run_checked.py", "--timeout", str(timeout), "--out-dir", out / "check"]
    for marker in markers:
        runner.extend(["--require-text", marker])
    runner.append("--")
    command, log = flight_command(args, out)
    runner.extend(command)
    with private_remote(out, runtime, env, args.wrapper, pacing=bool(args.package)) as (display, server):
        if args.package:
            with child(runner, out / "checked.log", env, signal.SIGINT) as engine:
                drive_package(args.package, display, server, engine, log, out / "monado.log", env,
                              edition=args.edition)
                if engine.wait(timeout=45):
                    raise RuntimeError(f"Package failed. See {out}")
            return
        with child([sys.executable, MOTION, "--log", log, "--timeout", str(timeout)], out / "motion.log", env) as driver:
            # run_checked handles SIGINT and reaps its Godot process group.
            probe_env = with_position_layer(env, runtime, log, args.position_layer) if args.position_layer else env
            with child(runner, out / "checked.log", probe_env, signal.SIGINT) as engine:
                switch_windows(display, server, engine, log, env, timeout)
                if engine.wait(timeout=90) or driver.wait(timeout=5):
                    raise RuntimeError(f"Flight failed. See {out}")


def verify_position_loss(text):
    # A failure that Godot already detects would not exercise the bridge's
    # distinguishing case. Both transitions must keep engine confidence high.
    for mode, flags in (("I", 7), ("L", 5)):
        samples = re.findall(rf"^VR_PROBE position={mode} flags={flags} tick=(\d+) engine_tracking=true$", text, re.M)
        recoveries = re.findall(rf"^VR_PROBE position_resumed={mode} held=(\d+) tick=(\d+)$", text, re.M)
        if len(samples) != 1 or len(recoveries) != 1:
            raise RuntimeError(f"Expected one position loss with high engine confidence and one recovery for {mode}")
        held, resumed = recoveries[0]
        if int(held) <= 0 or held != samples[0] or int(resumed) <= int(held):
            raise RuntimeError(f"Invalid position recovery for {mode}")


def verify_pilot_timing(text, backend):
    """Check the in-game segment against the independent 1,200-tick probe."""
    first, _, _ = text.partition("VR_PROBE flight ")
    rows = re.findall(r"^VR_PILOT timing (.+)$", first, re.M)
    if len(rows) != 1:
        raise RuntimeError("Expected one pilot segment before the first flight report")
    row = json.loads(rows[0])
    ticks = row["accepted_ticks"]
    if (row["ended"] != "pause" or row["backend"] != backend or row["backend_ok"] is not True
            or not 0 < ticks <= 1200 or row["start_tick"] + ticks != 1200
            or row["native_ticks"] != (ticks if backend == "native" else 0)
            or row["elapsed_usec"] <= 0 or row["interval_ms"]["samples"] < 1 or row["skipped_samples"] != 0
            or row["gpu_freshness"] != "unknown"
            or any(row[k] is not None for k in ("compositor_misses", "dropped_frames", "synthesized_frames"))):
        raise RuntimeError("Inconsistent pilot timing or unsupported presentation evidence")


def verify_space(text, expected, packaged):
    diagnostics, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    xr = json.loads(diagnostics)
    # Godot reports its play area enum, distinct from the project's OpenXR setting.
    actual = {2: "local", 4: "stage"}.get(xr["space"])
    if not actual or (expected and expected != actual):
        raise RuntimeError(f"Expected {expected or 'Stage or Local'}, got play area {xr['space']}")
    if not packaged:
        moves = re.findall(r"^VR_PROBE observed=(\w+) ", text, re.M)
        recenters = text.count("VR_PROBE recenter before=")
        if moves != ["lean", "away", "return"] or recenters != (2 if actual == "stage" else 0):
            raise RuntimeError(f"Unexpected motion or recenter sequence in {actual}")
    return xr


def verify(args, out, env):
    engine, = (out / "check").glob("*/engine.log")
    text = engine.read_text(errors="replace")
    if "XR_ERROR_" in text or "OpenXR: Failed to end session" in text:
        raise RuntimeError(f"OpenXR reported a runtime error. See {engine}")
    xr = verify_space(text, args.expect_space, args.package)
    if (xr["template"] is not bool(args.package) or xr["debug"] is not True or xr["backend"] != args.backend
            or xr["renderer"] != "mobile" or xr["driver"] != "vulkan" or not xr["use_xr"]
            or xr["view_count"] != 2 or not xr["system"]["XRRuntimeName"].startswith("Monado")):
        raise RuntimeError(f"Unexpected OpenXR session. See {engine}")
    if args.package:
        print(f"Cold {args.backend} package started, paused, restarted and shut down. See {out}.")
        return
    if args.position_layer:
        verify_position_loss(text)
    if args.pilot_timing:
        verify_pilot_timing(text, args.backend)
    summary, = re.findall(r"^VR_PROBE flight (.+)$", text, re.MULTILINE)
    flight = json.loads(summary)
    if (flight["backend"] != args.backend or flight["backend_ok"] is not True or
            flight["accepted_ticks"] != 1200 or flight["native_ticks"] != (1200 if args.backend == "native" else 0)
            or flight["numeric_sha256"] != args.digest or flight["aircraft_out_of_view"] is not True
            or flight["aircraft_reacquired"] is not True):
        raise RuntimeError("Unexpected solver, flight or head movement")
    recording, = (out / "profile").rglob("*.orfl")
    if (args.edition or args.pack) and (out / "profile" / windows_edition.PRODUCT) not in recording.parents:
        raise RuntimeError("Recording escaped the VR edition profile")
    if args.pack:
        # Exercise the embedded reader without the probe or any source project.
        dest = out / "replay"
        dest.mkdir()
        subprocess.run([sys.executable, "tools/godot/run_checked.py", "--out-dir", dest / "checks",
                        "--timeout", "180", "--require-text", REPLAY_MARKER, "--", args.godot,
                        "--main-pack", args.pack, *replay_args(recording, dest)], env=env, check=True)
    else:
        subprocess.run([sys.executable, "tools/flight_log/flight_log.py", "replay", recording, "--out", out / "replay"],
                       env=dict(env, GODOT=str(args.godot)), check=True)
    verify_replay(out / "replay/replay.json", recording, args.backend)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--godot", type=Path)
    mode.add_argument("--package", type=Path, help="Cold Linux debug executable with the exit helper")
    project = parser.add_mutually_exclusive_group()
    project.add_argument("--pack", type=Path, help="Render and replay a trusted VR debug pack in the Linux editor")
    project.add_argument("--edition", action="store_true",
                         help="Use VR edition defaults in a private source copy or a cold Linux VR executable")
    capture = parser.add_mutually_exclusive_group()
    capture.add_argument("--moving", action="store_true",
                         help="Capture a 100 m roll in the desktop camera and both eyes before the packed flight")
    capture.add_argument("--pilot-timing", action="store_true",
                         help="Check opt-in in-game timing on a scripted source or pack flight")
    capture.add_argument("--visibility", action="store_true",
                        help="Capture the stock Ugly Stik at 50, 100 and 200 m before the packed flight")
    capture.add_argument("--time-spotter", action="store_true",
                         help="Measure the packed screen on an exclusive host without eye captures")
    capture.add_argument("--spotter-pass", action="store_true",
                         help="Check the packed spotting screen through a banked turn and low pass")
    capture.add_argument("--spotter", action="store_true",
                         help="Compare the VR spotting screen on and off at 100 m before the packed flight")
    comparison = parser.add_mutually_exclusive_group()
    comparison.add_argument("--compare-honeybee", action="store_true",
                            help="With --moving, also capture Honeybee at every factory pose")
    comparison.add_argument("--silhouette", action="store_true",
                            help="With --moving, isolate wing and tail contributions at each factory pose")
    parser.add_argument("--msaa", choices=("2", "4", "8"),
                        help="Change only the paused silhouette capture to this many MSAA samples")
    parser.add_argument("--wrapper", type=Path, default=Path("/usr/lib/x86_64-linux-gnu/libsocket_wrapper.so"))
    parser.add_argument("--digest")
    parser.add_argument("--expect-space", choices=("stage", "local"), help="Reject a silent reference space fallback")
    parser.add_argument("--position-layer", type=Path, help="Explicit Linux test layer for inferred and lost position")
    parser.add_argument("--backend", choices=("gdscript_reference", "native"), required=True)
    args = parser.parse_args(argv)
    if args.msaa is not None and not args.silhouette:
        parser.error("--msaa requires --silhouette")
    if (args.compare_honeybee or args.silhouette) and not args.moving:
        parser.error("--compare-honeybee and --silhouette require --moving")
    if (args.visibility or args.moving or args.spotter or args.spotter_pass or args.time_spotter) and not args.pack:
        parser.error("Visibility tests require --godot and --pack")
    if args.package:
        if args.pilot_timing:
            parser.error("--pilot-timing requires the scripted --godot flight")
        if args.pack:
            parser.error("--pack requires --godot")
        args.package = args.package.resolve(strict=True)
        if args.digest or args.position_layer or not args.package.with_name("libopenrc_vr_exit.so").is_file():
            parser.error("--package needs its exit library and takes no flight digest or test layer")
    else:
        args.godot = args.godot.resolve(strict=True)
        if args.pack:
            args.pack = args.pack.resolve(strict=True)
            if not args.pack.is_file():
                parser.error("Supply an embedded VR debug executable for --pack")
        if args.position_layer:
            args.position_layer = args.position_layer.resolve(strict=True)
            if not args.position_layer.is_file():
                parser.error("Supply a compiled test_position_layer.cpp library")
        if (not args.pack or args.digest is not None) and not re.fullmatch("[0-9a-f]{64}", args.digest or ""):
            parser.error("Supply the paired flight digest for --godot")
    os.chdir(ROOT)
    if not Path(os.getenv("XR_RUNTIME_JSON", "")).is_file():
        parser.error("Set XR_RUNTIME_JSON to the private Monado manifest")
    if not args.package and not Path("app/native/vr_exit/vr_exit.gdextension").is_file():
        parser.error("Build the optional shutdown helper before this strict test")
    Path("tmp").mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="vr-check-", dir=ROOT / "tmp"))
    print(f"OpenXR evidence in {out}", flush=True)
    env = private_environment(out)
    inputs = pack_inputs(args.pack, out, spotter=args.spotter) if args.pack else nullcontext()
    with inputs:
        if args.pack:
            args.digest = pack_baseline(args, out, env)
        preset = windows_edition.staged(ROOT / "app") if args.edition and not args.package else nullcontext()
        with preset, tempfile.TemporaryDirectory(prefix="vr-xr-") as folder:
            run_flight(args, out, Path(folder), env.copy())
        verify(args, out, env)
    if args.time_spotter:
        from tools.vr.spotter_timing import timing_summary

        engine, = (out / "check").glob("*/engine.log")
        text = engine.read_text(errors="replace")
        if re.search(r"^VR_PROBE (?:.*_)?eye=", text, re.M) or any((out / "profile").rglob("*.png")):
            raise ValueError("Unexpected readback during spotter timing")
        (out / "timing.json").write_text(json.dumps(timing_summary(text), indent=2) + "\n")
    if not args.package:
        print(f"Matched {args.backend} and 1200 ticks. Focus, shutdown and exact replay passed. Evidence in {out}.")
    return out


if __name__ == "__main__":
    main()
