"""Exercise the engine's loading, cancel and offline paths on a local fixture."""
from pathlib import Path
import os
import socket
import subprocess
import sys
import time

HOST = "127.0.0.1" if sys.platform == "darwin" else "127.0.0.2"
APP = os.environ.get("OPENRC_MP_APP", "app")
LOG = Path("recovery-relay.log")


def wait_for(relay, prefix, count):
    deadline = time.monotonic() + 8
    while relay.poll() is None and time.monotonic() < deadline:
        lines = LOG.read_text().splitlines()
        if sum(row.startswith(prefix) for row in lines) >= count:
            return lines
        time.sleep(.025)
    raise RuntimeError(f"Missing relay receipt for {prefix} ({count})")


def check_releases(lines, cycles):
    seats = [row.split() for row in lines if row.startswith(("Admitted subject ", "Released subject "))]
    if len(seats) != 2 * cycles:
        raise RuntimeError("Wrong admission or release count")
    previous = 0
    for admit, leave in zip(seats[::2], seats[1::2]):
        if (admit[0] != "Admitted" or int(admit[2]) <= previous
                or leave != ["Released", "subject", admit[2]]):
            raise RuntimeError("Seat reused or a new admission overtook departure")
        previous = int(admit[2])
    print(f"MP-PUB relay confirmed {cycles} consecutive admissions and releases")


def pilot(root, engine, case, port, relay=None):
    script = Path.cwd() / "pilot1" / "room_runner.gd"
    with subprocess.Popen(
        [sys.executable, "tools/godot/run_checked.py", "--timeout", "90", "--label", f"mp-{case}",
         "--require-text", f"MP-PUB {case} ok=true", "--", engine, "--path", APP, "--headless",
         "--audio-driver", "Dummy", "--script", str(script), "--", "--check", "--pilot=1",
         f"--address={HOST}", f"--port={port}"],
        cwd=root, env={**os.environ, "OPENRC_MP_CHECK": "recovery", "OPENRC_MP_RECOVERY_CHECK": case},
    ) as task:
        if relay:
            marker = script.with_name("flying")
            while task.poll() is None and not marker.exists():
                time.sleep(.025)
            if not marker.exists() or relay.poll() is not None:
                raise RuntimeError("Missing active flight before relay shutdown")
            relay.terminate()
            relay.wait()
        if task.wait():
            raise RuntimeError(f"Pilot failed {case} check")


def main(root, mode="recovery"):
    engine = os.environ["OPENRC_GODOT"]
    with LOG.open("w") as log, subprocess.Popen(["./club", HOST], stdout=log) as relay:
        try:
            line = wait_for(relay, "PORT ", 1)[0]
            if not line.startswith("PORT "):
                raise RuntimeError("Could not start the private relay")
            port = int(line.split()[1])
            if mode in ("check", "cycles", "home-check", "home-cycles"):
                entry = "home" if mode.startswith("home-") else "lobby"
                Path("pilot1/endpoint").write_text(f"{HOST}\n{port}\n")
                cycles = 50 if mode.endswith("cycles") else 2
                subprocess.run(
                    [sys.executable, "tools/godot/run_checked.py", "--timeout", str(120 + 30 * cycles), "--label", f"mp-{entry}",
                     "--warnings-as-errors", "--require-text", f"MP-PUB {entry} ok=true cycles={cycles} ", "--", engine,
                     "--path", APP, "--headless", "--resolution", "1920x1080", "--audio-driver", "Dummy",
                     "--script", str(Path.cwd() / f"{entry}_check.gd")],
                    cwd=root, check=True, env={**os.environ, "OPENRC_MP_CHECK": mode},
                )
                if any(Path.cwd().glob("club-*")):
                    raise RuntimeError("Leaked private credentials")
                check_releases(wait_for(relay, "Released subject ", cycles), cycles)
                return
            pilot(root, engine, "cancel", port)
            time.sleep(0.5)
            pilot(root, engine, "baseline", port)
            check_releases(wait_for(relay, "Released subject ", 1), 1)
            pilot(root, engine, "leave", port)
            time.sleep(0.5)
            pilot(root, engine, "radio", port)
            time.sleep(0.5)
            pilot(root, engine, "outage", port, relay)
        finally:
            relay.terminate()
    # The socket remains bound and silent throughout the handshake. Verify
    # that the client really sent its Initial before crediting a timeout.
    for case in ("handshake", "blocked"):
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as silent:
            silent.bind((HOST, 0))
            pilot(root, engine, case, silent.getsockname()[1])
            silent.settimeout(1)
            if len(silent.recv(2048)) < 1200:
                raise RuntimeError(f"Missing QUIC Initial for {case}")


if __name__ == "__main__":
    main(Path(sys.argv[1]), *sys.argv[2:])
