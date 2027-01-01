#!/usr/bin/env python3
"""Drive a running OpenRC app through its debug bridge (PT1h-R7/R8). Standard library only.
Guide: tools/debug/README.md (the "I want to..." table). Task index for every other tool: docs/tools/README.md.

Session
  launch [--headless] [--resolution WxH] [--port N] [--app DIR | --exported] [--script-profile] [--verbose]
         [--rendering-method METHOD] [--rendering-driver DRIVER] [--render-thread safe|separate] [--fullscreen]
         [--profile DIR | --real-profile] [--import] [-- <app args>]
                                                            start the app; prints its port (isolated user:// profile);
                                                            --import first refreshes the import cache (new assets)
                                                            --exported uses OPENRC_GODOT as the packaged debug executable
         Renderer/driver/fullscreen overrides require a local or inherited session;
         the managed preset parser currently rejects those three options.
  status | ready [--timeout S] | stop [--force]            alive? / wait for it / quit it (prints crash + exit leaks)
  clean [--keep N]                                          delete old run folders (never a live session)
Drive the app (any bridge command; `help` asks the app for its list). Agents: start with `look`.
  look | choose ref=<ref> value=<v> | press ref=<ref> | catalog | setup aircraft=<id> start=airborne
  ui | press text="Fly" | select text=X item="Y" | open screen=settings | close | type text=… into=…
  fly aircraft=<id> start=airborne | home | restart | key name=Shift+C | control name=gear_toggle
  sticks pitch=0.3 throttle=0.8 for_s=2 | drive throttle=0.6 for_s=1 | pause | step ticks=240
Observe and hunt bugs
  state | logs [--since N] [--level …] [--follow] [--summary] | objects [baseline|diff=true]
  frames [target_fps=60] [reset=true] [window=N]  stutters, FPS lows, budget; configure/reset before reproduction
  frames [window=N] --out NEW_DIR               preserve one capture as HTML, CSV, JSON and Perfetto
  frames --input frames.json --out NEW_DIR [sustained_frames=30]  analyze a saved capture offline
  frames watch --out NEW_DIR [duration_s=600] [triggers=stall,stutter,sustained,drop,hang] [target_fps=N]
                                                watch a session; save each FPS drop/stutter/freeze as an incident
  break expr="-s[2] < 1" wait=true | profile (launch --script-profile) | screenshot max_width=960 format=jpg
  render | layers | ablate [targets=Field,@fog] | viewmode name=overdraw    inspect render-cost observations
  rewind arm=true | rewind seconds=2 [attempt=previous]                       go back in flight time and try again
  gizmos show=all | gizmos off=true                          flight-model lines: velocity, air, wind, forces, trail
  bugit [--note TEXT] [--out DIR] | bugitgo DIR [--resume]   a reproducible report folder / restore its exact flight
  watch [--every TICKS] [--count N] [--csv FILE] name=expr …   live values every n simulation ticks
  timeline [--hitch|--stutter] [--since N] [--until N] [--top N]  log gaps around a recorded event (launch --verbose)
Scripts and checks
  run FILE|- [--keep-going] [--fail-on-error]                  a repro script, one command per line
  crawl [--shots]                                              open/list/close every screen; report errors
  soak FILE [--cycles N] [--warmup N] [--tolerance N]          repeat a scenario; report what keeps growing
  monkey [--steps N] [--seed S] [--keys] [--out FILE]          seeded random UI walk; a failure leaves a repro script
  smoke [--seed S] [--steps N] [--cycles N] [--app DIR]        own headless session: everything above, one verdict
  repl                                                         interactive prompt (same syntax as run scripts)

Values are JSON when they parse (true, 3, 0.5, [1,2], {"a":"b"}), else strings; quoted values stay strings.
Output flags: --pretty, --json, --paths. Exit status: 0 ok, 1 refused or a check failed, 2 usage or connection error.
Port: OPENRC_DEBUG_BRIDGE, else the last launch on this machine (another agent's, if one launched after you: set
OPENRC_DEBUG_BRIDGE=<your port> on every command when sharing the machine). OPENRC_GODOT overrides the engine.
"""
from __future__ import annotations

import contextlib
import csv
import datetime
import errno
import io
import json
import math
import os
import random
import re
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.testqueue import common as admission

DEFAULT_PORT = 47870
REPO = Path(__file__).resolve().parents[2]
RUNS = REPO / "tmp" / "debug-bridge"
CURRENT = RUNS / "current.json"  # the last launch on this machine (any agent): the default target
SESSIONS = RUNS / "sessions"  # one 0600 file per live session, by port, holding its token and process ids
# A long-lived caller such as smoke must reap the children it launched itself.
# Other CLI invocations discover sessions through the files above instead.
_OWNED_PROCESSES: dict[int, subprocess.Popen] = {}


class Refused(Exception):
    """The bridge answered ok=false."""


@contextlib.contextmanager
def _session_claim_lock():
    """Serialize claim creation, replacement, stale takeover and cleanup across clients.

    The lock file is persistent: removing it would let another client lock a different inode.
    The OS releases the lock if a client exits, so a later client can recover a stale claim.
    """
    SESSIONS.mkdir(parents=True, exist_ok=True)
    with (SESSIONS / ".claims.lock").open("a+b") as guard:
        if os.name == "nt":
            import msvcrt
            # LK_LOCK gives up after ten attempts; match flock's blocking
            # behavior by retrying only an actual lock violation.
            while True:
                guard.seek(0)
                try:
                    msvcrt.locking(guard.fileno(), msvcrt.LK_NBLCK, 1)
                    break
                except OSError as error:
                    if error.errno != errno.EACCES:
                        raise
                    time.sleep(0.1)
            try:
                yield
            finally:
                guard.seek(0)
                msvcrt.locking(guard.fileno(), msvcrt.LK_UNLCK, 1)
        else:
            import fcntl
            fcntl.flock(guard.fileno(), fcntl.LOCK_EX)
            try:
                yield
            finally:
                fcntl.flock(guard.fileno(), fcntl.LOCK_UN)


def _session_for_unlocked(port_number: int) -> dict:
    try:
        return json.loads((SESSIONS / f"{port_number}.json").read_text())
    except (OSError, ValueError):
        return {}


def session_for(port_number: int) -> dict:
    if not SESSIONS.exists():
        return {}
    with _session_claim_lock():
        return _session_for_unlocked(port_number)


def current_session() -> dict:
    """The session the commands address: OPENRC_DEBUG_BRIDGE's port, else the last launch."""
    explicit = env_port()
    if explicit is not None:
        return session_for(explicit)
    pointer = current_pointer()
    return session_for(int(pointer["port"])) or pointer if pointer.get("port") else {}


def current_pointer() -> dict:
    try:
        return json.loads(CURRENT.read_text())
    except (OSError, ValueError):
        return {}


def env_port() -> int | None:
    """OPENRC_DEBUG_BRIDGE as a port; 1/on/true only enable the bridge (as in the engine) and name no port."""
    value = os.environ.get("OPENRC_DEBUG_BRIDGE", "")
    return int(value) if value.isdigit() and int(value) > 1 else None


def port() -> int:
    return env_port() or int(current_pointer().get("port", DEFAULT_PORT))


def token(port_number: int | None = None) -> str:
    """OPENRC_DEBUG_TOKEN, else the secret of the session on that port (by default the addressed one). Never the
    last launch's: another agent's concurrent launch may have replaced it."""
    if os.environ.get("OPENRC_DEBUG_TOKEN"):
        return os.environ["OPENRC_DEBUG_TOKEN"]
    target = port_number or port()
    session = session_for(target) or current_pointer()
    return session.get("token", "") if int(session.get("port", 0)) == target else ""


def parse_value(text: str):
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "\"'":
        if text[0] == '"':
            try:
                decoded = json.loads(text)  # "\n", "\u00d7" and \" escapes, as json.dumps writes them
                if isinstance(decoded, str):
                    return decoded
            except json.JSONDecodeError:
                pass
        return text[1:-1]  # quoted in a script: always a string ("2" names the key, not the number)
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


def parse_args(items: list[str]) -> dict:
    args = {}
    for item in items:
        if "=" not in item:
            raise ValueError(f"expected key=value, got '{item}'")
        key, value = item.split("=", 1)
        args[key] = parse_value(value)
    return args


def _bind_client_port(client: socket.socket, target: int) -> bool:
    # A loopback connect to a closed ephemeral port can connect to itself on Linux.
    # Bind first so the probe never occupies both ends while the engine is starting.
    client.bind(("127.0.0.1", 0))
    return client.getsockname()[1] != target


def request(cmd: str, args: dict | None = None, timeout: float = 900.0, to_port: int | None = None) -> dict:
    if admission.enabled() and not admission.inherited("control"):
        from tools.testqueue.integration import request as managed_request
        return managed_request(cmd, args, timeout, to_port or env_port())
    payload = {"id": 1, "cmd": cmd, **(args or {})}
    secret = token(to_port)
    if secret:
        payload["token"] = secret
    target = to_port or port()
    with socket.socket() as conn:
        conn.settimeout(timeout)
        if not _bind_client_port(conn, target):
            raise ConnectionRefusedError(f"bridge port {target} is not listening yet")
        conn.connect(("127.0.0.1", target))
        conn.sendall((json.dumps(payload) + "\n").encode())
        data = b""
        while not data.endswith(b"\n"):
            chunk = conn.recv(65536)
            if not chunk:
                break
            data += chunk
    if not data:
        raise ConnectionError("the bridge closed the connection without a reply")
    return json.loads(data)


def result_of(cmd: str, args: dict | None = None, **kwargs):
    reply = request(cmd, args, **kwargs)
    if not reply.get("ok"):
        raise Refused(reply.get("error", "refused"))
    return reply.get("result")


class PortTaken(RuntimeError):
    """The launched engine could not listen: another process holds (or is still releasing) the port."""


def wait_ready(timeout: float, process: subprocess.Popen | None = None, to_port: int | None = None,
               log: Path | None = None) -> dict:
    """Ping until the bridge answers. With `process`, the answer must come from that launch: a bridge of another
    app on the same port (with another token) is refused instead of being mistaken for ours."""
    deadline = time.monotonic() + timeout
    last = None
    while time.monotonic() < deadline:
        if process is not None and process.poll() is not None:
            raise RuntimeError(f"the app exited with status {process.returncode} before the bridge answered")
        if log is not None and "debug bridge: cannot listen" in log.read_text(errors="replace"):
            raise PortTaken(f"port {to_port} is taken")
        try:
            reply = request("ping", timeout=2.0, to_port=to_port)
        except OSError as error:
            last = error
            time.sleep(0.25)
            continue
        if not reply.get("ok"):
            raise RuntimeError(f"another bridge answered on port {to_port}: {reply.get('error')}")
        if process is not None and hasattr(os, "getpgid"):
            try:
                ours = os.getpgid(reply["result"]["pid"]) == process.pid  # the launcher leads its process group
            except OSError:
                ours = False
            if not ours:
                raise RuntimeError(f"pid {reply['result']['pid']} answered on port {to_port}, not the launched app")
        return reply
    raise TimeoutError(f"no bridge on 127.0.0.1:{to_port or port()} after {timeout:.0f} s ({last})")


def port_free(number: int) -> bool:
    with socket.socket() as probe:
        return not _bind_client_port(probe, number) or probe.connect_ex(("127.0.0.1", number)) != 0


def free_port() -> int:
    with socket.create_server(("127.0.0.1", 0)) as server:
        return server.getsockname()[1]


def alive(pid: int | None) -> bool:
    if not pid:
        return False
    owned = _OWNED_PROCESSES.get(pid)
    if owned is not None:
        return owned.poll() is None  # poll also reaps an exited child on POSIX
    if os.name == "nt":  # os.kill(pid, 0) would terminate the process on Windows
        import ctypes
        from ctypes import wintypes
        try:
            kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        except (AttributeError, OSError):
            return True  # unavailable status is not proof that the process exited
        kernel32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
        kernel32.OpenProcess.restype = wintypes.HANDLE
        kernel32.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
        kernel32.GetExitCodeProcess.restype = wintypes.BOOL
        kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
        kernel32.CloseHandle.restype = wintypes.BOOL
        handle = kernel32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not handle:
            return ctypes.get_last_error() != 87  # ERROR_INVALID_PARAMETER: no such PID
        code = wintypes.DWORD()
        try:
            if not kernel32.GetExitCodeProcess(handle, ctypes.byref(code)):
                return True  # access or query failure leaves liveness unknown
            return code.value == 259  # STILL_ACTIVE
        finally:
            kernel32.CloseHandle(handle)
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    if sys.platform == "darwin":
        # macOS has no /proc; kill(pid, 0) also succeeds for zombies. An
        # unrelated CLI process cannot reap the child, so query its state.
        try:
            state = subprocess.run(["/bin/ps", "-p", str(pid), "-o", "stat="],
                                   capture_output=True, text=True, timeout=1.0)
            if state.returncode == 0 and state.stdout.strip():
                return not state.stdout.strip().startswith("Z")
        except (OSError, subprocess.TimeoutExpired):
            pass
        return True  # a failed state query does not prove the process has exited
    try:  # an exited child that its parent (e.g. this process, under smoke) has not reaped yet is a zombie: gone
        return Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[0] != "Z"
    except (OSError, IndexError):
        return True


def godot() -> str:
    if os.environ.get("OPENRC_GODOT"):
        return os.environ["OPENRC_GODOT"]
    if os.name == "nt":
        candidate = REPO / ".tools" / "Godot_v4.8-beta2_win64_console.exe"
        if candidate.is_file():
            return str(candidate)
        raise ValueError("install the pinned Godot 4.8-beta2 with app/get-godot.sh (Git Bash), or set OPENRC_GODOT")
    return subprocess.run([str(REPO / "app" / "get-godot.sh")], check=True, capture_output=True, text=True).stdout.strip()


def launch(argv: list[str]) -> int:
    engine_argv = argv[:argv.index("--")] if "--" in argv else argv
    if admission.enabled() and not admission.inherited("headless" if "--headless" in engine_argv else "rendered"):
        from tools.testqueue.integration import open_debug
        return open_debug(argv, REPO)
    return _launch_local(argv)


def _launch_local(argv: list[str]) -> int:
    app_args: list[str] = []
    if "--" in argv:
        split = argv.index("--")
        argv, app_args = argv[:split], argv[split + 1:]
    headless = "--headless" in argv
    exported = "--exported" in argv
    exported_exe = None
    if exported:
        if "--import" in argv:
            raise ValueError("--import cannot be used with --exported")
        if "--app" in argv:
            raise ValueError("--app cannot be used with --exported; set OPENRC_GODOT to the exported executable")
        override = os.environ.get("OPENRC_GODOT", "")
        if not override.strip():
            raise ValueError("--exported requires OPENRC_GODOT to name the exported executable")
        exported_exe = Path(override).expanduser().resolve()
        if not exported_exe.is_file():
            raise ValueError(f"exported executable does not exist: {exported_exe}")
    # Rendered sessions open at 1920x1080, the primary display target (AGENTS.md); --resolution 1280x720 is faster.
    options = {"--out": None, "--timeout": "180", "--port": None, "--profile": None, "--resolution": "1920x1080",
               "--app": str(REPO / "app"), "--rendering-method": None, "--rendering-driver": None, "--render-thread": None}
    for i, arg in enumerate(argv):
        if arg in options and i + 1 < len(argv):
            options[arg] = argv[i + 1]
    for name, choices in (
            ("--render-thread", {"safe", "separate"}),
            ("--rendering-method", {"gl_compatibility", "mobile", "forward_plus"}),
            ("--rendering-driver", {"metal", "vulkan", "d3d12", "opengl3", "opengl3_es", "opengl3_angle"})):
        if name in argv:
            if argv.count(name) != 1 or options[name] not in choices:
                raise ValueError(f"{name} requires one supported value: {', '.join(sorted(choices))}")
    explicit_port = int(options["--port"]) if options["--port"] else env_port()
    chosen = reserve_port(explicit_port)
    if chosen is None:
        print(f"port {explicit_port} is in use or has a live session: stop it or pass another --port", file=sys.stderr)
        return 2
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    out = Path(options["--out"]).resolve() if options["--out"] else RUNS / f"{stamp}-{chosen}"
    if not options["--out"]:
        suffix = 1
        while out.exists():  # two launches in the same second
            suffix += 1
            out = RUNS / f"{stamp}-{chosen}-{suffix}"
    out.mkdir(parents=True, exist_ok=False)
    # Exported templates can forbid --path; their executable locates its packaged resources itself.
    # --app runs a source copy (it needs the import cache and sibling folders, as app/ has them).
    command = [str(exported_exe)] if exported else [godot(), "--path", str(Path(options["--app"]).resolve())]
    for name in ("--rendering-method", "--rendering-driver", "--render-thread"):
        if options[name] is not None:
            command += [name, options[name]]
    if "--fullscreen" in argv:
        command += ["--fullscreen"]
    if "--import" in argv:  # assets pulled since the last import load as "Unable to open file: …ctex"
        imported = subprocess.run([command[0], "--headless", "--path", command[2], "--audio-driver", "Dummy", "--import"],
                                  capture_output=True, text=True, timeout=1800, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
        if imported.returncode != 0:
            print("import failed:\n" + imported.stdout[-2000:], file=sys.stderr)
            return 2
    if "--script-profile" in argv:
        # The local debugger prints a per-function GDScript profile about once a second; `profile` parses it.
        command += ["-d", "--profiling", "--ignore-error-breaks"]
    if "--verbose" in argv:
        command += ["--verbose"]  # names each ObjectDB instance leaked at exit (stop reports them)
    if headless:
        command += ["--headless", "--audio-driver", "Dummy"]
    else:
        width, _, height = options["--resolution"].lower().partition("x")
        if not (width.isdigit() and height.isdigit()):
            print("--resolution must look like 1920x1080", file=sys.stderr)
            return 2
        command += ["--resolution", f"{width}x{height}"]
        if sys.platform.startswith("linux") and not os.environ.get("DISPLAY") and os.environ.get("WAYLAND_DISPLAY"):
            # Godot defaults to X11 and does not fall back on a Wayland-only session.
            command += ["--display-driver", "wayland"]
        elif (sys.platform.startswith("linux") and not os.environ.get("DISPLAY")
                and not os.environ.get("WAYLAND_DISPLAY")):
            xvfb = shutil.which("xvfb-run")
            if xvfb is None:
                print("no display and no xvfb-run: use --headless (no screenshots)", file=sys.stderr)
                return 2
            screen = f"{max(int(width), 1920)}x{max(int(height), 1080)}x24"
            command = [xvfb, "-a", "-s", f"-screen 0 {screen}"] + command + ["--audio-driver", "Dummy"]
    # --mute: a rendered session without sound (the Dummy audio driver), for test and review runs on a desk.
    if "--mute" in argv and "--audio-driver" not in command:
        command += ["--audio-driver", "Dummy"]
    if app_args:
        command += ["--"] + app_args
    # A fresh secret per session: other local users and web pages (which can POST to 127.0.0.1) cannot drive it.
    secret = os.environ.get("OPENRC_DEBUG_TOKEN") or secrets.token_hex(16)
    env = dict(os.environ, OPENRC_DEBUG_BRIDGE=str(chosen), OPENRC_DEBUG_LOG=str(out / "log.jsonl"),
               OPENRC_DEBUG_OUT=str(out), OPENRC_DEBUG_TOKEN=secret)
    profile = None
    if "--real-profile" not in argv:
        # user:// (preferences, flight logs, caches) under the run, so a session never edits the player's settings.
        profile = Path(options["--profile"]).resolve() if options["--profile"] else out / "profile"
        profile.mkdir(parents=True, exist_ok=True)
        env["XDG_DATA_HOME"] = str(profile)  # Linux/BSD
        env["APPDATA"] = str(profile)  # Windows; macOS keeps ~/Library (use --real-profile knowingly there)
    for attempt in range(2):
        env["OPENRC_DEBUG_BRIDGE"] = str(chosen)
        with open(out / "engine.log", "wb") as engine_log:
            process = subprocess.Popen(command, cwd=REPO, env=env, stdout=engine_log, stderr=subprocess.STDOUT,
                                       stdin=subprocess.DEVNULL, start_new_session=True, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
        _OWNED_PROCESSES[process.pid] = process
        session = {"port": chosen, "launcher_pid": process.pid, "out": str(out),
                   "profile": str(profile) if profile else "real", "command": command, "attempt": attempt + 1}
        (out / "launch.json").write_text(json.dumps(session, indent=2) + "\n")
        session["token"] = secret
        write_private(SESSIONS / f"{chosen}.json", session)  # before waiting: status/stop --force can find it
        write_private(CURRENT, session)
        try:
            ready = wait_ready(float(options["--timeout"]), process, chosen, out / "engine.log")
            break
        except PortTaken:
            kill_group(process.pid)
            forget_session(chosen, process.pid)
            if explicit_port or attempt == 1:
                print(f"port {chosen} is taken; the launched app was stopped (pass another --port)", file=sys.stderr)
                return 2
            chosen = reserve_port(None)  # the default port was still being released: retry once elsewhere
        except (RuntimeError, TimeoutError, KeyboardInterrupt) as error:
            kill_group(process.pid)  # never leave a 2-3 GB engine behind
            forget_session(chosen, process.pid)
            print(f"{error or 'interrupted'}; the launched app was stopped; see {out / 'engine.log'}", file=sys.stderr)
            if exported:
                print("exported bridge sessions require a debug template with the debug bridge enabled", file=sys.stderr)
            tail(out / "engine.log")
            # 130 keeps the operator's interruption distinct from a launch failure, so a
            # supervising campaign cancels instead of starting its next case.
            return 130 if isinstance(error, KeyboardInterrupt) else 2
    _OWNED_PROCESSES[process.pid] = process
    session["pid"] = ready["result"]["pid"]
    write_private(SESSIONS / f"{chosen}.json", session)
    write_private(CURRENT, session)
    shown = {k: v for k, v in session.items() if k not in ("command", "token")}
    shown["use"] = f"OPENRC_DEBUG_BRIDGE={chosen} python3 tools/debug/debugctl.py <command>"
    print(json.dumps({"ok": True, **shown, **ready["result"]}))
    return 0


def reserve_port(explicit: int | None) -> int | None:
    """Claim a port for a new session with an exclusive file create, so two agents launching at the same moment
    never share one. A stale claim (its processes are gone) is taken over."""
    candidates = [explicit] if explicit else [DEFAULT_PORT] + [free_port() for _ in range(5)]
    with _session_claim_lock():
        for candidate in candidates:
            claim = SESSIONS / f"{candidate}.json"
            holder = _session_for_unlocked(candidate)
            if holder and (alive(holder.get("pid")) or alive(holder.get("launcher_pid"))):
                continue
            claim.unlink(missing_ok=True)
            try:
                descriptor = os.open(claim, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            except FileExistsError:
                continue
            with os.fdopen(descriptor, "w") as handle:
                handle.write(json.dumps({"port": candidate, "launcher_pid": os.getpid(), "claimed": True}) + "\n")
            if port_free(candidate):
                return candidate
            claim.unlink(missing_ok=True)  # something else listens there
    return None


def live_sessions() -> list[int]:
    ports = []
    for claim in sorted(SESSIONS.glob("*.json")) if SESSIONS.exists() else []:
        holder = session_for(int(claim.stem)) if claim.stem.isdigit() else {}
        if holder.get("pid") and alive(holder.get("pid")):
            ports.append(int(claim.stem))
    return ports


def ambiguous_target() -> list[int]:
    """Several live sessions and no OPENRC_DEBUG_BRIDGE: the last launch may belong to another agent."""
    if env_port() is not None:
        return []
    live = live_sessions()
    return live if len(live) > 1 else []


def refuse_ambiguous() -> bool:
    others = ambiguous_target()
    if others:
        print(f"debugctl: {len(others)} live sessions on ports {others}: set OPENRC_DEBUG_BRIDGE=<your port>",
              file=sys.stderr)
    return bool(others)


def forget_session(port_number: int, launcher_pid: int | None = None) -> None:
    """Remove a session's files, only if they still describe that launch (another agent may own the port now)."""
    with _session_claim_lock():
        claim = SESSIONS / f"{port_number}.json"
        holder = _session_for_unlocked(port_number)
        if launcher_pid is None or holder.get("launcher_pid") in (launcher_pid, None):
            claim.unlink(missing_ok=True)
        pointer = current_pointer()
        if pointer.get("port") == port_number and (launcher_pid is None or pointer.get("launcher_pid") == launcher_pid):
            CURRENT.unlink(missing_ok=True)


def write_private(path: Path, value: dict) -> None:
    """The session file holds the token: readable by this user only."""
    path.parent.mkdir(parents=True, exist_ok=True)
    lock = _session_claim_lock() if path.parent == SESSIONS or path == CURRENT else contextlib.nullcontext()
    with lock:
        descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(descriptor, "w") as handle:
            handle.write(json.dumps(value, indent=2) + "\n")
        if os.name != "nt":
            os.chmod(path, 0o600)


def kill_group(pid: int | None) -> None:
    """Kill a process this tool launched, with its children (xvfb-run, Xvfb, Godot)."""
    if not pid:
        return
    if admission.enabled() and admission.inherited("control"):
        owned = _OWNED_PROCESSES.get(pid)
        if owned is None:
            raise ValueError("cannot prove ownership of launcher; supervisor cleanup required")
        if owned.poll() is None:
            owned.kill()  # retained process handle; the supervisor owns descendant teardown
        return
    try:
        if hasattr(os, "killpg"):
            os.killpg(pid, signal.SIGKILL)  # the launcher leads its own session/process group
        else:
            subprocess.run(["taskkill", "/F", "/T", "/PID", str(pid)], capture_output=True, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
    except OSError:
        pass


def tail(path: Path, lines: int = 15) -> None:
    try:
        text = path.read_text(errors="replace").splitlines()[-lines:]
    except OSError:
        return
    for line in text:
        print(f"  | {line}", file=sys.stderr)


def clean(argv: list[str]) -> int:
    keep = int(argv[argv.index("--keep") + 1]) if "--keep" in argv else 3
    removed, stale = 0, 0
    with _session_claim_lock():
        live_outs = set()
        pending = False
        holders = [current_pointer()]
        for claim in SESSIONS.glob("*.json"):
            if not claim.stem.isdigit():
                continue
            holder = _session_for_unlocked(int(claim.stem))
            if alive(holder.get("pid")) or alive(holder.get("launcher_pid")):
                holders.append(holder)
            else:
                claim.unlink(missing_ok=True)
                stale += 1
        for holder in holders:
            if alive(holder.get("pid")) or alive(holder.get("launcher_pid")):
                if holder.get("out"):
                    live_outs.add(Path(holder["out"]).resolve())
                else:
                    pending = True  # a launch has claimed a port but has not published its output yet
        runs = sorted((p for p in RUNS.glob("*") if p.is_dir() and p != SESSIONS),
                      key=lambda p: p.stat().st_mtime, reverse=True)
        for run in runs[keep:]:
            if pending or run.resolve() in live_outs or not (run / "launch.json").exists():
                continue  # only folders this tool created, never a live or not-yet-identified run
            shutil.rmtree(run)
            removed += 1
    print(json.dumps({"removed": removed, "kept": len(runs) - removed, "stale_sessions": stale}))
    return 0


def status() -> int:
    if refuse_ambiguous():
        return 2
    session = current_session()
    report = {"port": port(), "session": session.get("out"), "pid": session.get("pid"),
              "alive": alive(session.get("pid"))}
    try:
        report.update(result_of("ping", timeout=3.0))
        report["bridge"] = True
    except (OSError, Refused):
        report["bridge"] = False
    print(json.dumps(report))
    if not report["bridge"] and session.get("out"):
        ended = exit_report(Path(session["out"]) / "engine.log")
        if ended:
            print(json.dumps({"engine_exit": ended}, indent=1))
        print(f"no bridge; last lines of {session['out']}/engine.log:", file=sys.stderr)
        tail(Path(session["out"]) / "engine.log")
    return 0 if report["bridge"] else 1


def stop(argv: list[str]) -> int:
    if admission.enabled() and not admission.inherited("control"):
        from tools.testqueue.integration import close_debug
        return close_debug()
    others = ambiguous_target()
    if others:
        print(f"debugctl: {len(others)} live sessions (ports {others}); stop yours with OPENRC_DEBUG_BRIDGE=<port>",
              file=sys.stderr)
        return 2
    session = current_session()
    pid = session.get("pid") or session.get("launcher_pid")
    if not pid and env_port() is None:
        print("debugctl: no launched session to stop (tmp/debug-bridge/current.json is missing)", file=sys.stderr)
        return 1
    launcher_pid = session.get("launcher_pid")
    owned = _OWNED_PROCESSES.get(launcher_pid)

    def running() -> bool:
        return alive(pid) or (launcher_pid != pid and alive(launcher_pid))

    # An already exited child can be reaped and reported without contacting a
    # port that may since have been reused by another session.
    if not pid or running():
        try:
            result_of("quit", timeout=5.0)
        except (OSError, Refused) as error:
            if "--force" not in argv and (not pid or running()):
                print(f"debugctl: no bridge answered ({error}); use stop --force to kill the launched process", file=sys.stderr)
                return 2
    deadline = time.monotonic() + 60.0  # saving an active trace or flight log can take a while
    while running() and time.monotonic() < deadline:
        time.sleep(0.2)
    forced = False
    if running() and "--force" in argv:
        kill_group(launcher_pid)
        forced = True
        time.sleep(0.5)
    if running():
        print(f"debugctl: pid {pid} still running; use stop --force", file=sys.stderr)
        return 1
    launcher_exit_code = owned.poll() if owned is not None else None
    if launcher_exit_code is not None:
        _OWNED_PROCESSES.pop(launcher_pid, None)
    if session:
        forget_session(int(session.get("port", port())), launcher_pid)
    report = exit_report(Path(session["out"]) / "engine.log") if session.get("out") else {}
    print(json.dumps({"stopped": True, "pid": pid, "forced": forced, "launcher_exit_code": launcher_exit_code, **report}))
    return 1 if report.get("crash") or (not forced and launcher_exit_code not in (None, 0)) else 0


def exit_report(path: Path) -> dict:
    """What the engine said when it ended: leaked objects/resources at exit, and a crash with its script stack."""
    try:
        text = path.read_text(errors="replace")
    except OSError:
        return {}
    report: dict = {"crash": None, "leaked_objects": 0}
    leaked = re.search(r"(\d+) ObjectDB instances? (?:were|was) leaked at exit", text)
    if leaked:
        report["leaked_objects"] = int(leaked.group(1))
        instances = re.findall(r"Leaked instance: ([^\n]+)", text)
        if instances:
            report["leaked_instances"] = instances[:30]
    resources = re.search(r"(\d+) resources? still in use at exit", text)
    if resources:
        report["resources_in_use_at_exit"] = int(resources.group(1))
    crash = re.search(r"handle_crash: (.+)", text)
    if crash:
        script = re.search(r"END OF C\+\+ BACKTRACE --\s*=+\s*GDScript backtrace[^\n]*\n(.*?)-- END OF GDSCRIPT", text, re.S)
        before = text[:crash.start()].strip().splitlines()[-6:]
        report["crash"] = {"reason": crash.group(1).strip(), "last_lines": before,
                           "gdscript_backtrace": [l.strip() for l in script.group(1).splitlines() if l.strip()] if script else []}
    return report


def logs(argv: list[str]) -> int:
    if refuse_ambiguous():
        return 2
    since = 0
    level = None
    follow = "--follow" in argv
    for i, arg in enumerate(argv):
        if arg == "--since":
            since = int(argv[i + 1])
        elif arg == "--level":
            level = argv[i + 1]
    if "--summary" in argv:
        args = {"since": since, "summary": True}
        if level:
            args["level"] = level
        result = result_of("logs", args, timeout=10.0)
        for group in result["groups"]:
            where = f" [{group['script']}]" if group["script"] else ""
            print(f"{group['count']:>6}x {group['level']:<12} {group['text']}{where}  (seq {group['first_seq']}…{group['last_seq']})")
        print(f"# {len(result['groups'])} distinct messages up to seq {result['last_seq']}", file=sys.stderr)
        return 0
    while True:
        args = {"since": since, "limit": 2000}
        if level:
            args["level"] = level
        try:
            result = result_of("logs", args, timeout=10.0)
        except OSError:
            if follow:
                return 0  # the app quit
            raise
        for record in result["records"]:
            print(format_record(record), flush=True)
            since = record["seq"]
        if not follow:
            print(f"# last_seq {result['last_seq']}, dropped {result['dropped']}", file=sys.stderr)
            return 0
        time.sleep(0.25)


def timeline(argv: list[str]) -> int:
    """Phase attribution inside long frames: the largest wall-time gaps between consecutive log lines, with the line
    before (what had just finished) and after. Launch with --verbose for one line per resource load."""
    if refuse_ambiguous():
        return 2
    option = lambda name, default: int(argv[argv.index(name) + 1]) if name in argv else default  # noqa: E731
    if "--hitch" in argv and "--stutter" in argv:
        raise ValueError("choose --hitch or --stutter")
    longest = None
    since, until = option("--since", 0), option("--until", 1 << 62)
    if "--hitch" in argv or "--stutter" in argv:
        key = "stutters" if "--stutter" in argv else "hitches"
        frame_report = result_of("frames", {"events": 200})
        events = frame_report.get(key, [])
        if "--stutter" in argv:
            # The compatibility hitch ring can retain older details than the combined ring.
            events = list({(event.get("epoch"), event.get("sequence", event["frame"])): event
                           for event in frame_report.get("hitches", []) + events}.values())
        if not events:
            print(f"no {key} retained in the current window (frames lists them)", file=sys.stderr)
            return 1
        longest = max(events, key=lambda h: h["ms"])
        since = option("--since", longest.get("log_since", 0))
        until = option("--until", longest.get("log_until", 1 << 62))
    records = [r for r in result_of("logs", {"since": since, "limit": 2000})["records"]
               if r["level"] != "event" and r["seq"] <= until]
    if longest is not None:
        records = [r for r in records if longest["frame"] - 1 <= r["frame"] <= longest["frame"]]
        print(f"# longest retained event at frame {longest['frame']}: {longest['ms']} ms; "
              f"{', '.join(longest['causes']) or 'no counter evidence'}")
    if len(records) < 2:
        print("timeline needs at least two log lines after the cursor (launch --verbose for resource loads)", file=sys.stderr)
        return 1
    gaps = sorted(((b["time_ms"] - a["time_ms"], a, b) for a, b in zip(records, records[1:])), key=lambda g: -g[0])
    span = records[-1]["time_ms"] - records[0]["time_ms"]
    print(f"# {len(records)} lines over {span} ms (frames {records[0]['frame']}..{records[-1]['frame']}); largest gaps:")
    for gap, before, after in gaps[:option("--top", 12)]:
        print(f"{gap:>7} ms  {gap * 100 / max(span, 1):4.1f} %  after: {before['text'][:100]}")
        print(f"{'':>17}  next:  {after['text'][:100]}")
    return 0


def watch_frames(argv: list[str]) -> int:
    """PT1h-R15-S2: watch the owned session with cheap passive polls; never resets or reconfigures the recorder."""
    if (argv.count("--out") != 1 or argv.index("--out") + 1 >= len(argv)
            or argv[argv.index("--out") + 1].startswith("--")):
        raise ValueError("frames watch --out requires one new output directory")
    index = argv.index("--out")
    destination = Path(argv[index + 1]).expanduser().resolve()
    if destination.exists():
        raise ValueError(f"watch directory already exists: {destination}")
    rest = argv[:index] + argv[index + 2:]
    as_json = "--json" in rest
    from tools.debug.frame_watch import Watcher, WatchError, policy_from_args
    policy = policy_from_args(parse_args([value for value in rest if value != "--json"]))

    def fetch(cmd: str, args: dict, timeout: float) -> dict:
        try:
            return result_of(cmd, args, timeout=timeout)
        except Refused as error:
            # A managed (test-queue) session reports an unanswered bridge request as a refusal; it is a timeout.
            if "timed out" in str(error).lower() or "timeout" in str(error).lower():
                raise TimeoutError(str(error)) from error
            raise WatchError(f"bridge refused {cmd}: {error}") from error

    def log(text: str) -> None:
        print(f"[{time.strftime('%H:%M:%S')}] {text}", file=sys.stderr, flush=True)

    log(f"watching for {policy.duration_s:g} s (Ctrl+C stops and keeps the results) -> {destination}")
    summary = Watcher(policy, fetch, destination, now=time.monotonic, sleep=time.sleep, log=log).run()
    if as_json:
        print(json.dumps({"watch": str(destination), "outcome": summary["outcome"], "error": summary.get("error"),
                          "incidents": len(summary["incidents"]), "gaps": len(summary["gaps"]),
                          "hangs": len(summary["hangs"])}, ensure_ascii=False))
        return 0
    print(f"Watch {summary['outcome']} after {summary['elapsed_s']:.0f} s: {len(summary['incidents'])} incident(s), "
          f"{len(summary['hangs'])} freeze(s), {len(summary['gaps'])} coverage gap(s)")
    if summary.get("error"):
        print(f"  stopped by: {summary['error']} (results gathered until then are kept)")
    for segment in summary["segments"]:
        for route, stats in [("all", segment["overall"])] + sorted(segment["routes"].items()):
            if stats.get("frames"):
                print(f"  segment {segment['index']} {route:<12} {stats['frames']:>7} frames  FPS {stats['fps_mean']:>7}  "
                      f"1% low {stats['fps_1pct_low']}  max {stats['max_ms']} ms  over budget {stats['over_budget_percent']}%  "
                      f"stutters {stats['relative_stutter_frames']}  stalls {stats['stall_frames']}")
    for incident in summary["incidents"]:
        print(f"  incident {incident['id']}: {incident['outcome']} {incident['trigger_counts']} worst "
              f"{incident.get('worst_ms')} ms -> {destination / ('incident-%03d' % incident['id'])}")
    if summary["triggers_not_captured"]:
        print(f"  not captured (max_incidents reached): {summary['triggers_not_captured']}")
    print("Report: " + str(destination / "report.html"))
    return 0


def capture_frames(argv: list[str]) -> int:
    """Export one live or saved snapshot; analyze outside the simulator's frame loop."""
    if (argv.count("--out") != 1 or argv.index("--out") + 1 >= len(argv)
            or argv[argv.index("--out") + 1].startswith("--")):
        raise ValueError("frames --out requires one new output directory")
    index = argv.index("--out")
    destination = Path(argv[index + 1]).expanduser().resolve()
    if destination.exists():
        raise ValueError(f"capture directory already exists: {destination}")
    rest = argv[:index] + argv[index + 2:]
    source = None
    if "--input" in rest:
        if (rest.count("--input") != 1 or rest.index("--input") + 1 >= len(rest)
                or rest[rest.index("--input") + 1].startswith("--")):
            raise ValueError("frames --input requires one raw frames.json file")
        index = rest.index("--input")
        source = Path(rest[index + 1]).expanduser()
        rest = rest[:index] + rest[index + 2:]
    flags = [value for value in rest if value in ("--pretty", "--json")]
    args = parse_args([value for value in rest if value not in flags])
    from tools.debug.frame_capture import DEFAULT_SUSTAINED_FRAMES, MAX_FRAMES, read_capture, write_capture
    sustained = args.pop("sustained_frames", DEFAULT_SUSTAINED_FRAMES)
    if type(sustained) is not int or not 1 <= sustained <= MAX_FRAMES:
        raise ValueError(f"sustained_frames must be an integer in [1, {MAX_FRAMES}]")
    configuration = {"reset", "target_fps", "budget_tolerance_ms", "stutter_factor",
                     "stutter_min_extra_ms", "stall_ms", "hitch_ms", "factor"}
    if configuration.intersection(args):
        raise ValueError("frames --out cannot reset or configure the recorder; configure frames first, "
                         "reproduce the problem, then export to preserve the recorded history")
    if source is not None:
        if args:
            raise ValueError("offline capture accepts sustained_frames only; the recorded window and policy are preserved")
        report = read_capture(source)
    else:
        args.update(samples=True, events=200)
        report = result_of("frames", args)
    paths = write_capture(report, destination, sustained_frames=sustained)
    if "--json" in flags:
        print(json.dumps({"capture": paths, "frames": report.get("frames"), "capture_id": report.get("capture_id")},
                         ensure_ascii=False))
    else:
        if source is None:
            show("frames", report, "--pretty" in flags, False)
        else:
            print(f"Offline analysis: {report['frames']} frames, sequences "
                  f"{report['first_sequence']}–{report['last_sequence']}; sustained screen {sustained} frames")
        print("Capture: " + str(destination))
        for name, path in paths.items():
            print(f"  {name}: {path}")
    return 0


def format_record(record: dict) -> str:
    where = f" [{record['script']}]" if "script" in record else ""
    tick = f" @tick {record['detail']['tick']}" if "tick" in record.get("detail", {}) else ""
    return f"{record['seq']:>6} {record['level']:<12} {record['text']}{tick}{where}"


def watch(argv: list[str]) -> int:
    if refuse_ambiguous():
        return 2
    every, count, csv_path = 24, 0, None
    exprs = {}
    i = 0
    while i < len(argv):
        if argv[i] in ("--every", "--count", "--csv"):
            value = argv[i + 1]
            if argv[i] == "--every":
                every = int(value)
            elif argv[i] == "--count":
                count = int(value)
            else:
                csv_path = value
            i += 2
            continue
        name, _, expr = argv[i].partition("=")
        exprs[name] = expr or name
        i += 1
    if not exprs:
        print("watch needs name=expression arguments, e.g. height=-s[2] tick=sim.tick", file=sys.stderr)
        return 2
    sinks = [csv.writer(sys.stdout)]
    handle = open(csv_path, "w", newline="") if csv_path else None
    if handle:
        sinks.append(csv.writer(handle))
    printed, header = 0, False
    try:
        while count == 0 or printed < count:
            chunk = 10 if count == 0 else min(10, count - printed)
            result = result_of("sample", {"exprs": exprs, "every_ticks": every, "count": chunk})
            for sink in sinks:
                if not header:
                    sink.writerow(result["columns"])
                for row in result["rows"]:
                    sink.writerow([json.dumps(v) if isinstance(v, (list, dict)) else v for v in row])
            header = True
            printed += len(result["rows"])
            sys.stdout.flush()
            if handle:
                handle.flush()
    except KeyboardInterrupt:
        pass
    finally:
        if handle:
            handle.close()
    return 0


def split_line(line: str) -> list[str]:
    """Shell-like words, but JSON inside {...} or [...] keeps its quotes: exprs={"h":"-s[2]"} stays valid JSON.
    Quotes outside brackets group words and are kept around the value (name="2" stays the string "2"; parse_value
    removes them); # starts a comment between words."""
    words: list[str] = []
    word, depth, quote, started, escaped = "", 0, None, False, False
    for ch in line:
        if quote:
            if escaped:
                word, escaped = word + ch, False
            elif ch == "\\":
                escaped = True
                word += ch  # kept: parse_value decodes JSON escapes in double quotes
            elif ch == quote:
                quote = None
                word += ch
            else:
                word += ch
            continue
        if ch in "\"'":
            quote, started = ch, True
            word += ch
            continue
        if ch == "#" and not depth and not started:
            break
        if ch.isspace() and not depth:
            if started:
                words.append(word)
            word, started = "", False
            continue
        if ch in "{[":
            depth += 1
        elif ch in "}]":
            depth = max(0, depth - 1)
        word, started = word + ch, True
    if quote:
        raise ValueError(f"unclosed {quote} quote")
    if started:
        words.append(word)
    return words


def crawl(argv: list[str]) -> int:
    """UI smoke test of the current route: every screen opens, lists its controls and closes back to where it
    started, without new errors. In a flight the second pass starts from the pause menu, as a pilot reaches them."""
    if refuse_ambiguous():
        return 2
    shots = "--shots" in argv
    since = result_of("logs", {"since": 0, "limit": 1})["last_seq"]
    state = result_of("state")
    print(f"# route {state['route']}, screens {state['screens']}")
    names = result_of("open")
    failures, reached = crawl_pass(names, state["screens"], shots, set())
    if state["route"] == "flight" and "pause" in reached:
        result_of("open", {"screen": "pause"})
        paused = result_of("state")["screens"]
        print(f"# from the pause menu, screens {paused}")
        more, _ = crawl_pass([n for n in names if n != "pause"], paused, shots, reached)
        failures += more
        result_of("close")
    records = result_of("logs", {"since": since, "level": "error,script_error,shader_error,warning"})["records"]
    for record in records:
        print(format_record(record))
    errors = sum(1 for r in records if r["level"] != "warning")
    print(f"# {failures} screen failures, {errors} errors, {len(records) - errors} warnings")
    return 1 if failures or errors else 0


def crawl_pass(names: list[str], base: list, shots: bool, skip: set) -> tuple[int, set]:
    failures, reached = 0, set()
    for name in names:
        if name in skip:
            continue
        try:
            result_of("open", {"screen": name})
        except Refused:
            print(f"{name:<15} unavailable here")
            continue
        reached.add(name)
        controls = result_of("ui")["controls"]
        disabled = sum(1 for c in controls if c.get("disabled"))
        shot = result_of("screenshot", {"max_width": 960})["path"] if shots else ""
        status = "ok"
        for _ in range(4):  # nested dialogs close one level at a time
            if result_of("state")["screens"] == base:
                break
            try:
                result_of("close")
            except Refused as error:
                status = f"close refused: {error}"
                break
        after = result_of("state")["screens"]
        if after != base:
            status = f"did not return: screens {after}"
        failures += status != "ok"
        print(f"{name:<15} {status:<10} {len(controls):>3} controls ({disabled} disabled) {shot}")
    return failures, reached


def execute_line(line: str, pretty: bool = False) -> None:
    """One command line as in a run script; raises Refused / OSError / ValueError."""
    words = split_line(line)
    if not words:
        return
    command, rest = words[0], words[1:]
    if command == "sleep":
        if len(rest) != 1:
            raise ValueError("sleep needs one number of seconds")
        time.sleep(float(rest[0]))
        return
    if command == "echo":
        print(" ".join(parse_value(w) if isinstance(parse_value(w), str) else w for w in rest))
        return
    display = ("--pretty", "--json", "--paths")
    flags = [w for w in rest if w in display]
    # Other --name flags become name=true, so `logs --summary` in a script means what it means on the command line.
    args = parse_args([w for w in rest if not w.startswith("--")] + [w[2:] + "=true" for w in rest
                                                                     if w.startswith("--") and w not in display])
    result = result_of(command, args)
    show(command, result, pretty or "--pretty" in flags, "--json" in flags, "--paths" in flags)


def run_script(argv: list[str]) -> int:
    if refuse_ambiguous():
        return 2
    if not argv:
        print("run needs a file (or - for stdin)", file=sys.stderr)
        return 2
    keep_going = "--keep-going" in argv
    fail_on_error = "--fail-on-error" in argv
    files = [a for a in argv if a not in ("--keep-going", "--fail-on-error")]
    if len(files) != 1:
        print("run needs exactly one file (or - for stdin)", file=sys.stderr)
        return 2
    source = sys.stdin if files[0] == "-" else open(files[0], encoding="utf-8")
    cleanup = Path(files[0]).with_suffix(".cleanup") if files[0] != "-" else None
    if cleanup == Path(files[0]):
        cleanup = None  # Executing a cleanup file directly must not execute it twice.
    status, cleanup_status = 0, 0
    try:
        with source:
            for number, line in enumerate(source, 1):
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                print(f"> {line.rstrip()}", flush=True)
                try:
                    seq = result_of("ping")["log_seq"] if fail_on_error else 0
                    execute_line(line)
                    if fail_on_error:
                        new = new_errors(seq)
                        if new:
                            raise Refused("new engine errors: " + " | ".join(format_record(r) for r in new[:5]))
                except (Refused, ValueError) as error:
                    status = 1
                    print(f"line {number}: {error}", file=sys.stderr)
                    if not keep_going:
                        break
                except OSError as error:
                    status = 2
                    print(f"line {number}: connection: {error}", file=sys.stderr)
                    break
    finally:
        if cleanup is not None:
            cleanup_status = _run_cleanup(cleanup, fail_on_error)
    return status or cleanup_status


def _run_cleanup(path: Path, fail_on_error: bool) -> int:
    """Attempt each cleanup command even if an earlier command or log check failed."""
    try:
        source = path.open(encoding="utf-8")
    except FileNotFoundError:
        return 0
    except OSError as error:
        print(f"cleanup {path}: {error}", file=sys.stderr)
        return 2
    status = 0
    try:
        with source:
            for number, line in enumerate(source, 1):
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                print(f"> cleanup: {line.rstrip()}", flush=True)
                seq = None
                if fail_on_error:
                    try:
                        seq = result_of("ping")["log_seq"]
                    except (Refused, ValueError, OSError) as error:
                        status = max(status, 2 if isinstance(error, OSError) else 1)
                        print(f"cleanup line {number}: log check: {error}", file=sys.stderr)
                try:
                    execute_line(line)
                    if seq is not None:
                        new = new_errors(seq)
                        if new:
                            raise Refused("new engine errors: " + " | ".join(format_record(r) for r in new[:5]))
                except (Refused, ValueError, OSError) as error:
                    status = max(status, 2 if isinstance(error, OSError) else 1)
                    print(f"cleanup line {number}: {error}", file=sys.stderr)
    except (OSError, UnicodeError) as error:
        print(f"cleanup {path}: {error}", file=sys.stderr)
        status = 2
    return status


def new_errors(since: int) -> list:
    return result_of("logs", {"since": since, "level": "error,script_error,shader_error", "limit": 50})["records"]


def soak(argv: list[str]) -> int:
    """Repeat a scenario script; after a warm-up, every cycle is compared with the first measured baseline. A class
    or total that grows in every cycle is reported with its growth per cycle (a leak suspect, not a proof)."""
    if refuse_ambiguous():
        return 2
    files = [a for a in argv if not a.startswith("--") and not a.isdigit()]
    if len(files) != 1:
        print("soak needs one scenario script", file=sys.stderr)
        return 2
    option = lambda name, default: int(argv[argv.index(name) + 1]) if name in argv else default  # noqa: E731
    cycles, warmup, tolerance = option("--cycles", 5), option("--warmup", 1), option("--tolerance", 0)
    lines = [l for l in Path(files[0]).read_text(encoding="utf-8").splitlines()
             if l.strip() and not l.lstrip().startswith("#")]
    since = result_of("ping")["log_seq"]
    history: list[dict] = []
    for cycle in range(warmup + cycles):
        for line in lines:
            execute_quiet(line)
        result_of("wait", {"frames": 5})
        measured = cycle >= warmup
        census = result_of("objects", {"baseline": cycle == warmup, "diff": cycle > warmup, "top": 400})
        rss = rss_mib(current_session().get("pid"))
        label = "warm-up" if not measured else ("baseline" if cycle == warmup else f"cycle {cycle - warmup}")
        totals = census["totals"]
        print(f"{label:<9} nodes {totals['nodes']:>7.0f}  orphans {totals['orphans']:>5.0f}  resources {totals['resources']:>6.0f}  "
              f"static {totals['static_memory_mib']:>8.1f} MiB  rss {rss if rss is not None else '?':>7} MiB", flush=True)
        if cycle > warmup:
            diff = census["diff"]
            history.append({"totals": dict(diff["totals"]), "classes": dict(diff["classes"]), "orphans": dict(diff["orphans"])})
    suspects = []
    if len(history) >= 2:
        for section in ("totals", "classes", "orphans"):
            keys = set().union(*(h[section] for h in history))
            for key in sorted(keys):
                series = [h[section].get(key, 0) for h in history]
                if all(b > a for a, b in zip(series, series[1:])) and series[-1] > tolerance and key != "static_memory_mib":
                    suspects.append(f"{section}: {key} +{series[-1]:g} after {len(series)} cycles ({series})")
    errors = new_errors(since)
    for line in suspects:
        print("GROWS " + line)
    for record in errors[:10]:
        print("ERROR " + format_record(record))
    print(f"# {len(suspects)} growing counters, {len(errors)} errors: baseline + {max(cycles - 1, 0)} compared cycles "
          f"(after {warmup} warm-up)")
    return 1 if suspects or errors else 0


def rss_mib(pid) -> float | None:
    if sys.platform == "darwin":
        # Use the same PID-identity-checked sampler as the checked runner. psutil
        # is optional for this debug-only display; missing support stays unknown.
        if type(pid) is not int or pid <= 0:
            return None
        path = str(REPO / "tools" / "godot")
        inserted = path not in sys.path
        try:
            if inserted:
                sys.path.insert(0, path)
            from resource_samples import ResourceSampler, load_backend
            sampler = ResourceSampler(pid, max_samples=2, backend=load_backend())
            sampler.poll()
            report = sampler.finish()
            sample = report["samples"][0] if report["samples"] else {}
            value = sample.get("rss_bytes") if sample.get("field_status", {}).get("rss_bytes") == "ok" else None
            return round(value / 1048576, 1) if value is not None else None
        except (ImportError, ValueError, OSError):
            return None
        finally:
            if inserted:
                sys.path.remove(path)
    try:
        for line in Path(f"/proc/{pid}/status").read_text().splitlines():
            if line.startswith("VmRSS:"):
                return round(int(line.split()[1]) / 1024, 1)
    except (OSError, ValueError, TypeError):
        return None
    return None


# Leaving the app or the machine is out of bounds; "End flight" and "Return to Home" are fair game.
MONKEY_AVOID = re.compile(r"\bquit\b|\bsalir\b|desktop|escritorio|download|descargar|website|github|browser|navegador|"
                          r"open folder|report a bug|delete|borrar|uninstall", re.IGNORECASE)


def monkey_allowed(control: dict) -> bool:
    return (not control.get("disabled") and control["type"] not in ("LineEdit", "TextEdit")
            and not MONKEY_AVOID.search(control["text"]) and control["path"].rsplit("/", 1)[-1] != "Quit")


def monkey(argv: list[str]) -> int:
    """Seeded random walk over what is on screen. Every step is written as a `run` line; a step that logs a new
    error, or an app that stops answering, ends the walk and leaves the trail as a repro script."""
    if refuse_ambiguous():
        return 2
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default  # noqa: E731
    steps, seed = int(option("--steps", 200)), int(option("--seed", random.randrange(1 << 30)))
    out = Path(option("--out", str(RUNS / f"monkey-{seed}.txt")))
    rng = random.Random(seed)
    keys = []
    trail = [f"# debugctl.py monkey --seed {seed}: replay with debugctl.py run {out.name}"]
    started_at: list[tuple[int, str]] = []  # (frame when the action was sent, action)
    visited: set[str] = set()
    failure, failure_status, connected = None, 0, True
    try:
        if "--keys" in argv:
            table = result_of("shortcuts")
            keys = [k for row in table["shortcuts"] for k in row["keys"] if k not in ("Escape", "F10")]
        since = result_of("ping")["log_seq"]
        route = result_of("ping")["route"]
    except OSError as error:
        failure = f"the app stopped answering before the first step ({error})"
        failure_status, connected = 2, False
    for step in range(steps):
        if failure:
            break
        try:
            listing = result_of("ui")
            controls = [c for c in listing["controls"] if monkey_allowed(c)]
            visited.add(f"{route}:{short_path(listing['scope'] or '/root', '')}")
            line = monkey_action(rng, controls, keys)
            ping = result_of("ping")
            route = ping["route"]
            trail.append(line)
            started_at.append((ping["frame"], line))
            try:
                execute_quiet(line)
            except (Refused, ValueError) as error:
                # A refused action changed nothing: comment it out so a replay follows the same path.
                trail[-1] = f"# refused: {trail[-1]}  ({error})"
            errors = new_errors(since)
        except OSError as error:
            failure = f"step {step + 1}: the app stopped answering ({error})"
            failure_status, connected = 2, False
            break
        if errors:
            failure = f"step {step + 1}: new errors: " + " | ".join(format_record(r) for r in errors[:3])
            failure_status = 1
            break
    try:
        slow = slow_actions(started_at) if connected else {}
    except (OSError, Refused) as error:
        slow = {}
        connected = not isinstance(error, OSError)
        if failure is None:
            failure = (f"the app stopped answering while reading frame hitches ({error})" if not connected
                       else f"the bridge refused the frame hitches request ({error})")
            failure_status = 2 if not connected else 1
    for action, frames_ms in slow.items():
        trail.append(f"# slow: {action} -> {', '.join(f'{ms:.0f} ms' for ms in frames_ms)}")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(trail) + "\n", encoding="utf-8")
    for action, frames_ms in sorted(slow.items(), key=lambda item: -max(item[1]))[:10]:
        print(f"slow after {action}: {', '.join(f'{ms:.0f} ms' for ms in frames_ms)}")
    final_route = None
    if connected:
        try:
            final_route = result_of("state")["route"]
        except (OSError, Refused) as error:
            if failure is None:
                failure = (f"the app stopped answering while reading its final state ({error})" if isinstance(error, OSError)
                           else f"the bridge refused the final state request ({error})")
                failure_status = 2 if isinstance(error, OSError) else 1
    print(json.dumps({"seed": seed, "steps": len([l for l in trail if not l.startswith("#")]),
                      "refused": len([l for l in trail if l.startswith("# refused")]), "failure": failure,
                      "visited": sorted(visited), "route": final_route,
                      "trail": str(out)}))
    return failure_status


def monkey_action(rng: random.Random, controls: list, keys: list) -> str:
    roll = rng.random()
    if roll < 0.12 or not controls:
        return "close" if roll < 0.08 or not keys else key_line(rng.choice(keys))
    if keys and roll < 0.25:
        return key_line(rng.choice(keys))
    control = rng.choice(controls)
    labels = [c["text"] for c in controls]
    # Literal UTF-8 (×, ·, ñ): a JSON \\u escape would not survive the run-script reader.
    target = (f"text={json.dumps(control['text'], ensure_ascii=False)}" if labels.count(control["text"]) == 1
              else f"path={json.dumps(control['path'], ensure_ascii=False)}")
    if "items" in control and control["items"]:
        return f"select {target} index={rng.randrange(len(control['items']))}"
    if "value" in control:
        value = control["min"] + rng.random() * (control["max"] - control["min"])
        return f"set_value {target} value={value:.3f}"
    return f"press {target}"


def slow_actions(started_at: list[tuple[int, str]]) -> dict:
    """Attribute each recorded hitch to the last action sent at or before its frame."""
    slow: dict = {}
    if not started_at:
        return slow
    for hitch in result_of("frames")["hitches"]:
        earlier = [line for frame, line in started_at if frame <= hitch["frame"]]
        if earlier and hitch["frame"] >= started_at[0][0]:
            slow.setdefault(earlier[-1], []).append(hitch["ms"])
    return slow


SCENARIOS = Path(__file__).resolve().parent / "scenarios"


def smoke(argv: list[str]) -> int:
    """A self-contained regression pass in its own headless session (own port; other agents are untouched)."""
    option = lambda name, default: argv[argv.index(name) + 1] if name in argv else default  # noqa: E731
    seed, steps, cycles = option("--seed", "20261024"), option("--steps", "150"), option("--cycles", "3")
    launch_args = ["--headless", "--timeout", "300"] + (["--app", option("--app", "")] if "--app" in argv else [])
    capture = io.StringIO()
    with contextlib.redirect_stdout(capture):
        status = launch(launch_args)
    if status != 0:
        print("smoke: launch failed", file=sys.stderr)
        return 2
    session = json.loads(capture.getvalue().strip().splitlines()[-1])
    os.environ["OPENRC_DEBUG_BRIDGE"] = str(session["port"])
    results: list[tuple[str, int]] = []

    def step(name: str, function, args: list[str]) -> int:
        print(f"== {name}", flush=True)
        try:
            code = function(args)
        except (Refused, OSError, ValueError) as error:
            print(f"   {error}")
            code = 1
        results.append((name, code))
        return code

    def from_home(name: str, function, args: list[str]) -> None:
        if step(f"Home before {name}", home_reset, []) == 0:
            step(name, function, args)

    try:
        step("crawl from Home", crawl, [])
        for scenario in sorted(SCENARIOS.glob("*.txt")):
            from_home(f"scenario {scenario.stem}", run_script, [str(scenario), "--fail-on-error"])
        from_home("fly", lambda _: run_lines(["fly start=airborne", "wait frames=10"]), [])
        step("crawl from the pause menu", crawl, [])
        step("back to Home", lambda _: run_lines(["home"]), [])
        step(f"monkey seed {seed}", monkey, ["--steps", steps, "--seed", seed, "--keys"])
        step("back to Home", home_reset, [])
        soak_file = Path(session["out"]) / "smoke-soak.txt"
        # These registries normally sweep dead WeakRefs every 64 new registrations.
        # Settle that bounded bookkeeping before each census; live objects and
        # the soak's zero-tolerance growth check are unchanged.
        soak_file.write_text("fly aircraft=jensen-das-ugly-stik-60 start=airborne\nwait frames=30\nhome\nwait frames=5\n"
                             'eval expr=\'ResourceLoader.load("res://render/atmosphere.gd")._prune_shadow_lighting()\'\n'
                             'eval expr=\'ResourceLoader.load("res://render/cloud_shadow_map.gd")._prune_consumers()\'\n')
        print("   settle: sweep dead shadow-lighting and cloud-shadow WeakRefs before each census", flush=True)
        step(f"soak fly/Home x{cycles}", soak, [str(soak_file), "--cycles", cycles, "--warmup", "1"])
        hitches = result_of("frames")["hitch_total"]
        home_reset()
    finally:
        capture = io.StringIO()
        with contextlib.redirect_stdout(capture):
            stop_status = stop([])
            if stop_status != 0 and alive(session.get("launcher_pid")):
                stop(["--force"])  # this smoke's own session only
        ended = json.loads(capture.getvalue().strip().splitlines()[-1]) if capture.getvalue().strip() else {}
        if stop_status != 0 or ended.get("stopped") is not True or ended.get("launcher_exit_code") != 0:
            results.append(("engine exit (shutdown)", stop_status or 1))
    if ended.get("crash"):
        results.append(("engine exit (crash)", 1))
    failed = [name for name, code in results if code != 0]
    print(json.dumps({"ok": not failed, "failed": failed, "steps": len(results), "hitches": hitches,
                      "launcher_exit_code": ended.get("launcher_exit_code"),
                      "leaked_objects_at_exit": ended.get("leaked_objects"), "out": session["out"]}))
    return 1 if failed else 0


def home_reset(_args: list[str] | None = None) -> int:
    """Back to a bare Home from wherever a step left the app: end flights and the truck, close dialogs and menus,
    and discard unsaved Workshop edits."""
    for _ in range(12):
        state = result_of("state")
        ui = result_of("ui")
        # Closing Workshop successfully opens its guard; another close cancels
        # that guard and loops forever. Only this known editor guard may discard.
        if ui.get("window") and str(ui.get("scope", "")).endswith("/UnsavedBuildDialog"):
            label = result_of("eval", {"expr": 'tr("Discard changes")'})
            result_of("press", {"text": label})
            result_of("wait", {"frames": 3})
            continue
        if state["route"] == "flight":
            attempt = ["home"]
        elif state["route"] == "ground_vehicle":
            attempt = ["call node=AppRoot method=end_ground_vehicle"]
        elif state["screens"] != ["home"] or ui.get("window"):
            attempt = ["close"]
        else:
            return 0
        try:
            run_lines(attempt)
        except Refused:
            pass
        result_of("wait", {"frames": 3})
    print("   could not return to Home: " + json.dumps(result_of("state")["screens"]))
    return 1


def run_lines(lines: list[str]) -> int:
    for line in lines:
        execute_quiet(line)
    return 0


def key_line(name: str) -> str:
    return f"key name={json.dumps(name, ensure_ascii=False)}"  # "Kp Enter" has a space


def execute_quiet(line: str) -> None:
    words = split_line(line)
    result_of(words[0], parse_args(words[1:]))


def repl() -> int:
    try:
        import readline  # noqa: F401  (history and line editing where available)
    except ImportError:
        pass
    print(f"debug bridge on 127.0.0.1:{port()}; `help` lists commands, Ctrl-D quits", file=sys.stderr)
    while True:
        try:
            line = input("openrc> ")
        except EOFError:
            print()
            return 0
        except KeyboardInterrupt:
            print()
            continue
        try:
            execute_line(line, pretty=True)
        except (Refused, ValueError) as error:
            print(f"error: {error}", file=sys.stderr)
        except OSError as error:
            print(f"connection: {error}", file=sys.stderr)


def format_look(result: dict) -> str:
    """The look snapshot as short lines an agent (or a person) reads at a glance: one control per line, its ref first."""
    out = [f"# route {result['route']} · screens {result['screens']} · scope {result['scope']} · focus {result['focus'] or '-'}"]
    if "window" in result:
        out.append(f"# dialog {result['window'].get('type')}: {result['window'].get('title', '')!r} "
                   f"{result['window'].get('items', '')}")
    flight = result.get("flight")
    if flight:
        out.append(f"# flight {flight['aircraft']} tick {flight['tick']} h {flight['height_m']} m v {flight['speed_mps']} m/s "
                   f"paused {flight['paused']} {flight.get('pause_reason') or ''} holds {flight.get('holds')} "
                   f"crashed {flight['crashed']}")
    for row in result["controls"]:
        line = f"{row['ref']:<13} {row['role']:<8} {json.dumps(row['name'], ensure_ascii=False)}"
        if row.get("field"):
            line += f" ({row['field']})"
        if "value" in row:
            line += f" = {json.dumps(row['value'], ensure_ascii=False)}"
        if row.get("range"):
            line += f" in {row['range'][0]:g}..{row['range'][1]:g}"
        if row.get("options"):
            shown = row["options"][:12]
            line += "  [" + " | ".join(shown) + (" | …" if len(row["options"]) > 12 else "") + "]"
        for flag in ("disabled", "focused"):
            if row.get(flag):
                line += f"  {flag}"
        out.append(line)
    out += [f"> {hint}" for hint in result.get("next", [])]
    return "\n".join(out)


def _finite_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _gpu_reading(value) -> str:
    """Zero and invalid GPU timestamps do not establish a measurement."""
    return f"{value:g}" if _finite_number(value) and value > 0 else "unavailable"


def _raw_number(value) -> str:
    return f"{value:g}" if _finite_number(value) else "unavailable"


def _gpu_status(status) -> str:
    if status == "unverified_freshness":
        return "delayed, freshness unverified"
    if status == "mixed_or_unavailable":
        return "mixed or unavailable readings; freshness unverified"
    if status == "unavailable_or_zero":
        return "unavailable or zero"
    if status == "synthetic_valid":
        return "synthetic test data"
    return "legacy or unknown status; freshness unverified"


def print_ablation(result: dict) -> None:
    """Show raw A-B-A observations without treating unverified timings as GPU savings."""
    base = result["baseline"]
    status = result.get("gpu_timing_status")
    base_status = base.get("gpu_timing_status", status)
    noise_status = result.get("noise_timing_status", base_status)
    scope = "root" if result.get("gpu_ms_scope") == "root_only_freshness_unverified" else "reported (scope unknown)"
    aggregate_available = base_status not in ("unavailable_or_zero", "mixed_or_unavailable")
    base_gpu = _gpu_reading(base.get("gpu_ms")) if aggregate_available else "unavailable"
    if base_gpu == "unavailable":
        range_text, drift, noise = "unavailable", "unavailable", "unavailable"
    else:
        range_text = f"{_gpu_reading(base.get('min_ms'))}..{_gpu_reading(base.get('max_ms'))}"
        drift = _raw_number(base.get("drift_ms"))
        noise = (_raw_number(result.get("noise_ms")) if noise_status not in ("unavailable_or_zero", "mixed_or_unavailable")
                 else "unavailable")
    freeze = (f"owned simulation freeze {result['frozen']}; paused at start {result['paused_at_start']}"
              if "paused_at_start" in result else f"reported frozen {result['frozen']} (ownership unknown)")
    print(f"# baseline GPU {scope} {base_gpu} ms ({_gpu_status(base_status)}); {base['draw_calls']} draw calls; "
          f"raw range {range_text}, drift {drift}, noise {noise} ms; "
          f"{result['frames']} frames per phase after {result['warmup']}; {freeze}"
          + (f" ({result['freeze_scope']})" if result.get("freeze_scope") else ""))
    print(f"{'raw ms':>9} {'raw %':>6}  sig  {'draws':>6} {'prims':>9} {'cpu ms':>7}  target")
    for row in result["rows"]:
        row_status = row.get("gpu_timing_status")
        baseline = row.get("baseline_gpu_ms", base.get("gpu_ms"))
        # Old responses omit per-phase readings. Their numeric delta can be inspected only as legacy data.
        phase = row.get("gpu_ms", baseline)
        available = (_gpu_reading(baseline) != "unavailable" and _gpu_reading(phase) != "unavailable"
                     and row_status not in ("unavailable_or_zero", "mixed_or_unavailable")
                     and _finite_number(row.get("saved_gpu_ms")) and _finite_number(row.get("saved_pct")))
        delta = f"{row['saved_gpu_ms']:.3f}" if available else "n/a"
        percent = f"{row['saved_pct']:.1f}" if available else "n/a"
        flag = "*" if (status == "synthetic_valid" and row_status == "synthetic_valid"
                       and available and row.get("significant") and not row.get("overridden")) else " "
        note = "  (app turned it back on: not trustworthy)" if row["overridden"] else ""
        phases = ""
        if all(key in row for key in ("baseline_before_gpu_ms", "gpu_ms", "baseline_after_gpu_ms",
                                      "baseline_before_gpu_timing_status", "target_gpu_timing_status",
                                      "baseline_after_gpu_timing_status")):
            readings = []
            for label, field, state_field in (("before", "baseline_before_gpu_ms", "baseline_before_gpu_timing_status"),
                                              ("target", "gpu_ms", "target_gpu_timing_status"),
                                              ("after", "baseline_after_gpu_ms", "baseline_after_gpu_timing_status")):
                phase_status = row[state_field]
                reading = (_gpu_reading(row[field]) if phase_status not in ("unavailable_or_zero", "mixed_or_unavailable")
                           else "unavailable")
                readings.append(f"{label} {reading} ({_gpu_status(phase_status)})")
            phases = " [raw phase ms: " + ", ".join(readings) + "]"
        print(f"{delta:>9} {percent:>6}   {flag}  {row['saved_draw_calls']:>6} "
              f"{row['saved_primitives']:>9} {row['saved_cpu_ms']:>7.3f}  {row['name']} "
              f"({_gpu_status(row_status)}){phases}{note}")
    if result.get("skipped"):
        reasons = result.get("skipped_reasons", {})
        print("# skipped: " + ", ".join(f"{name} ({reasons[name]})" if name in reasons else name
                                      for name in result["skipped"]))
    if result.get("pause_restore"):
        print(f"# pause restore: {json.dumps(result['pause_restore'], ensure_ascii=False)}")


def show(command: str, result, pretty: bool, raw_json: bool, full_paths: bool = False) -> None:
    if command == "ui" and not raw_json and isinstance(result, dict):
        print_ui(result, full_paths)
    elif command == "help" and not raw_json and isinstance(result, dict):
        width = max(map(len, result))
        for name, text in result.items():
            print(f"{name:<{width}}  {text}")
    elif command == "shortcuts" and not raw_json and isinstance(result, dict):
        print(f"# {result['vehicle']}: key name=<key> presses one; control name=<action> runs a controller action")
        for title in ("sticks", "shortcuts"):
            for row in result[title]:
                print(f"{' / '.join(row['keys']):<36} {row['action']}")
        print("# controller actions: " + ", ".join(result["controller_actions"]))
        for action, events in result["input_actions"].items():
            print(f"# input action {action}: {', '.join(events)}")
    elif command == "control" and not raw_json and isinstance(result, list):
        for action in result:
            print(f"{action['id']:<20} {action['context']:<7} {action['mode']:<6} {action['label']}")
    elif command == "frames" and not raw_json and isinstance(result, dict) and "p50_ms" in result:
        if result.get("format") == "openrc-debug-frames v1":
            print(f"{result['frames']} frames / {result['duration_s']:.2f} s; target {result['target_fps']:g} FPS "
                  f"({result['budget_ms']:.2f} ms), epoch {result['epoch']}")
            print(f"FPS {result['fps_mean']}; 1% low {result['fps_1pct_low']} (tail n={result['low_1pct_frames']}); "
                  f"0.1% low {result['fps_01pct_low']} (tail n={result['low_01pct_frames']})")
            if result["frames"] < 1000:
                print("  Short sample: 0.1% low needs at least 1000 frames for a full 0.1% tail; inspect the tail count.")
            print(f"Frame ms: p50 {result['p50_ms']}, p95 {result['p95_ms']}, p99 {result['p99_ms']}, "
                  f"p99.9 {result['p999_ms']}, max {result['max_ms']}; adjacent-change p95 {result['adjacent_delta_p95_ms']}")
            print(f"Stutters {result['relative_stutter_frames']}; stalls >{result['stall_ms']:g} ms: {result['stall_frames']}; "
                  f"legacy hitches {result['hitch_frames']} in window / {result['hitch_total']} since reset")
            print(f"Over {result['slow_threshold_ms']:.2f} ms (budget + tolerance): {result['over_budget_frames']} frames "
                  f"({result['over_budget_percent']:.1f}%); {result['slow_time_percent']:.1f}% of observed time; "
                  f"{result['budget_excess_ms']:.1f} ms excess")
            print(f"Longest slow run: {result['longest_slow_run_frames']} frames / {result['longest_slow_run_ms']:.1f} ms; "
                  f"physics catch-up {result['physics_catch_up_frames']}; diagnostic-query intervals {result['diagnostic_query_frames']}")
            print(f"Event details: {result['event_returned']} returned, {result['event_details_omitted_in_window']} omitted "
                  "in window; exact detections remain in samples=true / --out. Wall intervals are not presentation timing.")
        else:
            print(f"{result['frames']} frames: mean {result['mean_ms']} ms, p50 {result['p50_ms']}, p95 {result['p95_ms']}, "
                  f"p99 {result['p99_ms']}, max {result['max_ms']} ms; {result['fps_mean']} fps, 1 % low {result['fps_1pct_low']} fps; "
                  f"physics catch-up frames {result['physics_catch_up_frames']}; hitches {result['hitch_total']} "
                  f"(> max({result['hitch_ms']} ms, {result['factor']}x typical {result['typical_ms']} ms))")
        if isinstance(result.get("gpu"), dict):
            gpu = result["gpu"]
            print(f"GPU root ({_gpu_status(gpu.get('status', result.get('gpu_timing_status')))}): "
                  f"p50 {_gpu_reading(gpu.get('p50_ms'))}, p95 {_gpu_reading(gpu.get('p95_ms'))}, "
                  f"p99 {_gpu_reading(gpu.get('p99_ms'))}, max {_gpu_reading(gpu.get('max_ms'))} ms")
        else:
            print("GPU root: unavailable")
        for hitch in result.get("stutters", result["hitches"]):
            causes = ", ".join(f"{cause} [legacy claim; freshness unverified]" if cause.startswith("GPU-bound") else cause
                               for cause in hitch["causes"]) or "no counter changed"
            print(f"  frame {hitch['frame']}: {hitch['ms']} ms, {hitch['physics_ticks']} ticks; {causes}; deltas {hitch['deltas']}")
            for text in hitch["log"][:3]:
                print(f"      log: {text}")
    elif command == "look" and not raw_json and isinstance(result, dict) and "controls" in result:
        print(format_look(result))
    elif command == "ablate" and not raw_json and isinstance(result, dict) and "rows" in result:
        print_ablation(result)
    elif command == "render" and not raw_json and isinstance(result, dict) and result.get("measuring"):
        status = _gpu_status(result.get("gpu_timing_status"))
        scope = "root" if result.get("gpu_ms_scope") == "root_only_freshness_unverified" else "reported (scope unknown)"
        print(f"# {result['frames']} frames, {result['statistic']}: GPU {scope} {_gpu_reading(result.get('gpu_ms'))} ms "
              f"(p95 {_gpu_reading(result.get('gpu_p95_ms'))}; {status}), frame {result['frame_ms']} ms = {result['fps']} fps")
        if result.get("gpu_ms_scope") != "root_only_freshness_unverified":
            print(f"root GPU reading: {_gpu_reading(result.get('root_gpu_ms'))} ms (freshness unverified)")
        sub_note = ("not included in root; may not have drawn" if result.get("sub_gpu_ms_scope") ==
                    "last_readings_unverified_may_not_have_drawn" else "legacy or unknown scope")
        print(f"SubViewport last-reading sum: {_gpu_reading(result.get('sub_gpu_ms'))} ms "
              f"(freshness unverified; {sub_note})")
        print("bound: unknown (GPU timestamp freshness does not establish a bottleneck)")
        print(f"draw calls {result['draw_calls']:g} (shadow {result['shadow_draw_calls']:g}, canvas {result['canvas_draw_calls']:g}), "
              f"objects {result['objects']:g}, primitives {result['primitives']:g}; GPU budget unavailable")
        config = result["config"]
        print(f"{config['renderer']} on {config['adapter']}, {config['size'][0]}x{config['size'][1]}, vsync {config['vsync']}, "
              f"MSAA {config['msaa_3d']}, 3D scale {config['scaling_3d_scale']}, view {config['debug_draw']}")
        for row in result["viewports"]:
            print(f"  {_gpu_reading(row.get('gpu_ms')):>11} ms  {row['size'][0]}x{row['size'][1]} "
                  f"{row['update']:<8} {row['path']} ({_gpu_status(row.get('gpu_timing_status'))}; may not have drawn)")
    elif command == "layers" and not raw_json and isinstance(result, dict) and "layers" in result:
        print(f"# {result['root']} (depth {result['depth']}): geometry  multimesh  shadow  lights  path")
        for row in result["layers"]:
            hidden = "" if row["visible"] else "  (hidden)"
            print(f"{row['geometry']:>9} {row['multimesh_instances']:>10} {row['shadow_casters']:>7} {row['lights']:>7}  "
                  f"{'  ' * (row['level'] - 1)}{row['path']}{hidden}")
    elif command == "objects" and not raw_json and isinstance(result, dict):
        print("totals " + ", ".join(f"{k} {v:g}" for k, v in result["totals"].items()))
        for title in ("diff",):
            for section, rows in result.get(title, {}).items():
                for key, change in rows:
                    print(f"  diff {section:<8} {change:+g}  {key}")
        print("classes: " + ", ".join(f"{k} {v}" for k, v in result["classes"][:15]))
        if result["orphans"]:
            print("orphans: " + ", ".join(f"{k} {v}" for k, v in result["orphans"]))
    elif command == "profile" and not raw_json and isinstance(result, dict):
        print(f"# {result['samples']} samples: frame {result['frame_ms_per_sample']} ms, script {result['script_ms_per_sample']} ms per sample")
        for row in result["functions"]:
            print(f"{row['self_ms_per_sample']:>9.3f} self {row['total_ms_per_sample']:>9.3f} total ms  {row['calls']:>8} calls  {row['function']}")
    elif command == "logs" and not raw_json and isinstance(result, dict) and "groups" in result:
        for group in result["groups"]:
            where = f" [{group['script']}]" if group["script"] else ""
            print(f"{group['count']:>6}x {group['level']:<12} {group['text']}{where}")
    elif command == "methods" and not raw_json and isinstance(result, dict):
        print(f"# {result['node']} ({result['script']})")
        print("\n".join(result["methods"]))
    else:
        print(json.dumps(result, indent=1 if pretty else None, ensure_ascii=False))


def short_path(path: str, scope: str) -> str:
    """The path below the scope, generated @Type@123 segments elided: readable and cheap; --paths prints it whole."""
    if scope and path.startswith(scope + "/"):
        path = path[len(scope) + 1:]
    parts = [p for p in path.split("/") if not (p.startswith("@") and p.count("@") >= 2)]
    return "/".join(parts[-3:]) if len(parts) > 3 else "/".join(parts)


def print_ui(result: dict, full_paths: bool = False) -> None:
    """One line per control: focus mark, type, quoted label, state, path. Labels are what press text= takes."""
    print(f"# scope {result['scope'] or '/root'}  focus {result['focus'] or '-'}")
    for item in result["controls"]:
        state = []
        if item.get("disabled"):
            state.append("disabled")
        if "pressed" in item:
            state.append("on" if item["pressed"] else "off")
        if "value" in item:
            state.append(f"value={item['value']:g} [{item['min']:g}..{item['max']:g}]")
        if "items" in item:
            state.append(f"selected={item['selected']} of {item['items']}")
        mark = "*" if item["focused"] else " "
        shown = item["path"] if full_paths else short_path(item["path"], result["scope"])
        print(f"{mark} {item['type']:<13} {json.dumps(item['text'], ensure_ascii=False):<34} {' '.join(state):<16} {shown}")


def _flag_value(argv: list[str], name: str, default: str | None = None) -> str | None:
    return argv[argv.index(name) + 1] if name in argv and argv.index(name) + 1 < len(argv) else default


def bugit(argv: list[str]) -> int:
    """BugIt (after Unreal's BugIt/BugItGo): one folder with what is on screen now and how to get back to it.
    report.json holds every reading; REPORT.md is the short human summary; checkpoint.json is the exact flight
    state that `bugitgo` restores. Nothing is written into the repository (the default folder is under tmp/)."""
    note = _flag_value(argv, "--note", "") or ""
    out = _flag_value(argv, "--out")
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    folder = Path(out).resolve() if out else RUNS / "bugit" / stamp
    folder.mkdir(parents=True, exist_ok=True)
    report: dict = {"format": "openrc-bugit v1", "note": note,
                    "created": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
                    "port": port()}

    def grab(key: str, cmd: str, args: dict | None = None, timeout: float = 60.0):
        try:
            report[key] = result_of(cmd, args or {}, timeout=timeout)
        except Refused as error:
            report[key] = {"unavailable": str(error)}
        return report[key]

    ping = grab("ping", "ping")
    state = grab("state", "state", {"fresh": True})
    grab("perf", "perf")
    grab("frames", "frames", {"window": 600})
    grab("problems", "logs", {"summary": True, "level": "error,warning,script_error"})
    since = max(0, int(ping.get("log_seq", 0)) - 200) if isinstance(ping, dict) else 0
    grab("recent_log", "logs", {"since": since, "limit": 200})
    grab("render", "render", {"frames": 30})
    grab("objects", "objects", {"top": 15})
    grab("prefs", "prefs")
    grab("graphics", "graphics_auto")  # VQ-07h-A5: detected hardware, Automatic's decisions and calibration
    grab("rewind", "rewind", {"list": True})
    if isinstance(state, dict) and state.get("route") == "flight":
        grab("view", "view")
        grab("gizmo_values", "eval", {"expr": "bridge._gizmos.last if bridge._gizmos != null else {}"})
        grab("checkpoint", "checkpoint", {"action": "save", "path": str(folder / "checkpoint.json")})
    grab("screenshot", "screenshot", {"path": str(folder / "screenshot.jpg"), "format": "jpg"}, timeout=120.0)
    report["git"] = _git_identity()
    (folder / "report.json").write_text(json.dumps(report, indent=1, default=str), encoding="utf-8")
    (folder / "REPORT.md").write_text(_bugit_markdown(report, folder), encoding="utf-8")
    flight = state.get("flight", {}) if isinstance(state, dict) else {}
    print(json.dumps({"folder": str(folder), "route": state.get("route") if isinstance(state, dict) else None,
                      "aircraft": flight.get("aircraft"), "tick": flight.get("tick"),
                      "checkpoint": "path" in report.get("checkpoint", {}),
                      "screenshot": "path" in report.get("screenshot", {}),
                      "problems": len(report["problems"].get("groups", [])) if isinstance(report["problems"], dict) else None,
                      "replay": f"debugctl.py bugitgo {folder}"}))
    return 0


def _git_identity() -> dict:
    def git(*args: str) -> str:
        try:
            return subprocess.run(["git", *args], cwd=REPO, capture_output=True, text=True, timeout=20, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            return ""
    changed = [line for line in git("status", "--short").splitlines() if line.strip()]
    return {"head": git("rev-parse", "HEAD"), "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
            "changed_files": len(changed), "changed": changed[:200]}


def _bugit_markdown(report: dict, folder: Path) -> str:
    state = report.get("state", {}) if isinstance(report.get("state"), dict) else {}
    flight = state.get("flight", {}) or {}
    lines = [f"# BugIt {report['created']}", ""]
    if report["note"]:
        lines += [report["note"], ""]
    git = report["git"]
    lines.append(f"- Source: `{git['head'][:12]}` on `{git['branch']}`, {git['changed_files']} changed files")
    ping = report.get("ping", {})
    lines.append(f"- Engine: {ping.get('godot')}, display {ping.get('display')}; route `{state.get('route')}`, "
                 f"screens {state.get('screens')}")
    if flight:
        attitude = flight.get("attitude_deg", {})
        lines.append(f"- Flight: `{flight.get('aircraft')}` tick {flight.get('tick')} ({flight.get('time_s')} s), "
                     f"height {flight.get('height_m')} m, speed {flight.get('speed_mps')} m/s, "
                     f"attitude {attitude}, paused {flight.get('paused')} {flight.get('pause_reason') or ''}, "
                     f"crashed {flight.get('crashed')}")
    frames = report.get("frames", {})
    if "p50_ms" in frames:
        lines.append(f"- Frames: p50 {frames['p50_ms']} ms, p95 {frames['p95_ms']} ms, max {frames['max_ms']} ms, "
                     f"{frames['hitch_total']} hitches")
    render = report.get("render", {})
    if render.get("measuring"):
        lines.append(f"- Render: GPU {render['gpu_ms']} ms, {render['draw_calls']:g} draw calls; {render['bound']}")
    graphics = report.get("graphics", {})
    if isinstance(graphics, dict) and isinstance(graphics.get("inputs"), dict):
        inputs, decisions = graphics["inputs"], graphics.get("decisions", {}) or {}
        gpu = inputs.get("gpu", {}) or {}
        calibration = (graphics.get("applied", {}) or {}).get("calibration", {}) or {}
        measured = (f"; calibrated GPU p95 {calibration.get('gpu_p95_ms')} ms, offset {calibration.get('scene_offset')}"
                    if calibration else "; not calibrated")
        lines.append(f"- Graphics: {inputs.get('adapter')} (`{gpu.get('id') or 'unknown'}`, {gpu.get('provenance')}), "
                     f"running {inputs.get('rendering_method')}; Automatic → {decisions.get('renderer')}, "
                     f"Scene detail {decisions.get('scene_detail')}{measured}")
    problems = report.get("problems", {})
    groups = problems.get("groups", []) if isinstance(problems, dict) else []
    lines.append(f"- Errors and warnings: {len(groups)} distinct")
    for group in groups[:10]:
        lines.append(f"  - {group['count']}× {group['level']}: {group['text'][:200]} ({group.get('script', '')})")
    lines.append("")
    if (folder / "screenshot.jpg").exists():
        lines += ["![screenshot](screenshot.jpg)", ""]
    if "path" in report.get("checkpoint", {}):
        lines += ["Reproduce: `python3 tools/debug/debugctl.py bugitgo " + str(folder) + "` (a running app; it flies "
                  "the same aircraft and restores this exact state, paused).", ""]
    lines.append("Everything else: `report.json`.")
    return "\n".join(lines) + "\n"


def bugitgo(argv: list[str]) -> int:
    """BugItGo: restore a bugit folder's exact flight state in the running app (same aircraft, field and weather)."""
    if not argv or argv[0].startswith("--"):
        print("usage: bugitgo FOLDER [--resume]", file=sys.stderr)
        return 2
    folder = Path(argv[0]).resolve()
    report = json.loads((folder / "report.json").read_text(encoding="utf-8"))
    checkpoint = folder / "checkpoint.json"
    flight = (report.get("state") or {}).get("flight") or {}
    if not checkpoint.exists() or not flight.get("aircraft"):
        print(f"bugitgo: {folder} holds no flight checkpoint (the report was taken on {report.get('state', {}).get('route')})",
              file=sys.stderr)
        return 1
    state = result_of("state", {"fresh": True})
    current = (state.get("flight") or {}).get("aircraft")
    if state.get("route") != "flight" or current != flight["aircraft"]:
        if state.get("route") not in ("home", None):
            result_of("home", timeout=120.0)
        result_of("fly", {"aircraft": flight["aircraft"], "start": "airborne"}, timeout=300.0)
    for _ in range(3):  # the launch review / pause menu holds the flight
        if not result_of("state", {"fresh": True}).get("screens"):
            break
        try:
            result_of("close")
        except Refused:
            break
    loaded = result_of("checkpoint", {"action": "load", "path": str(checkpoint), "pause": True})
    view = report.get("view", {})
    if isinstance(view, dict) and view.get("view"):
        with contextlib.suppress(Refused):
            result_of("view", {"name": view["view"]})
    if "--resume" in argv:
        with contextlib.suppress(Refused):
            result_of("resume")
    restored = loaded.get("flight", {})
    print(json.dumps({"restored": str(checkpoint), "aircraft": restored.get("aircraft"), "tick": restored.get("tick"),
                      "height_m": restored.get("height_m"), "paused": restored.get("paused"),
                      "recorded_tick": flight.get("tick"), "note": report.get("note", "")}))
    return 0


def main(argv: list[str]) -> int:
    if not argv or "-h" in argv or "--help" in argv:  # never contacts an app, whatever comes before it
        print(__doc__)
        return 0 if argv else 2
    command, rest = argv[0], argv[1:]
    try:
        if command == "launch":
            return launch(rest)
        if command == "status":
            return status()
        if command == "clean":
            return clean(rest)
        if command == "stop":
            return stop(rest)
        if command == "logs":
            return logs(rest)
        if command == "watch":
            return watch(rest)
        if command == "timeline":
            return timeline(rest)
        if command == "run":
            return run_script(rest)
        if command == "repl":
            return repl()
        if command == "crawl":
            return crawl(rest)
        if command == "soak":
            return soak(rest)
        if command == "monkey":
            return monkey(rest)
        if command == "smoke":
            if admission.enabled() and not admission.inherited("headless"):
                from tools.testqueue.integration import run as managed_run
                return managed_run("debug-smoke", rest, REPO)
            return smoke(rest)
        if command == "ready":
            timeout = float(rest[rest.index("--timeout") + 1]) if "--timeout" in rest else 60.0
            print(json.dumps(wait_ready(timeout)["result"]))
            return 0
        if command == "frames" and "--input" in rest:
            return capture_frames(rest)  # Offline: never discover or contact live sessions.
        others = ambiguous_target()
        if others:
            print(f"debugctl: {len(others)} live sessions on ports {others}: which one is yours? Repeat with "
                  f"OPENRC_DEBUG_BRIDGE=<port> {Path(sys.argv[0]).name} {command} …", file=sys.stderr)
            return 2
        if command == "bugit":
            return bugit(rest)
        if command == "bugitgo":
            return bugitgo(rest)
        if command == "frames" and rest[:1] == ["watch"]:
            return watch_frames(rest[1:])
        if command == "frames" and "--out" in rest:
            return capture_frames(rest)
        flags = [w for w in rest if w in ("--pretty", "--json", "--paths")]
        result = result_of(command, parse_args([w for w in rest if w not in flags]))
    except Refused as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    except BrokenPipeError:
        raise
    except (OSError, TimeoutError, ValueError) as error:
        print(f"debugctl: {error}", file=sys.stderr)
        return 2
    show(command, result, "--pretty" in flags, "--json" in flags, "--paths" in flags)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except BrokenPipeError:  # e.g. `watch ... | head`: the reader left; that is not an error
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        sys.exit(0)
