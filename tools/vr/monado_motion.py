"""Drive a private Debian Monado 25.0.0 Remote HMD from the VR probe's live log."""

import argparse
import math
import os
from pathlib import Path
import socket
import struct
import time

# Debian trixie x86-64, drivers/remote/r_interface.h. The Remote driver sends
# reset + current r_remote_data. Preserve the eye and controller bytes.
PACKET = 376
CENTER = 8 + 2 * 48
POSE = struct.Struct("<7f")
HOME = POSE.pack(0, 0, 0, 1, 0, 1.6, 0)
MOVES = (
    ("move=lean", 0.2, 0),
    ("move=away", 0.2, 130),
    ("move=return", 0, 0),
    ("tick=480 ", 0, 95),
    ("tick=720 ", 0, -30),
    ("tick=960 ", 0, -115),
)


def check_transport(client):
    """Require socket_wrapper's Unix transport before starting the private service."""
    directory = Path(os.environ.get("SOCKET_WRAPPER_DIR", ""))
    if not directory.is_absolute() or directory.owner() != Path("/proc/self").owner() or directory.stat().st_mode & 0o077:
        raise ValueError("Use a private, absolute SOCKET_WRAPPER_DIR with mode 0700")
    client.bind(("127.0.0.1", 0))
    inode = os.fstat(client.fileno()).st_ino
    for line in Path("/proc/net/unix").read_text().splitlines()[1:]:
        fields = line.split(maxsplit=7)
        if len(fields) == 8 and fields[6] == str(inode) and Path(fields[7]).parent == directory:
            return
    raise ValueError("Missing socket_wrapper Unix transport. Do not start Monado Remote.")


def initial_frame(client):
    packets = bytearray()
    while len(packets) < 2 * PACKET:
        chunk = client.recv(2 * PACKET - len(packets))
        if not chunk:
            raise ValueError(f"Monado closed during the initial pose after {len(packets)} bytes")
        packets.extend(chunk)
    if packets[:PACKET] != packets[PACKET:]:
        raise ValueError("Monado reset and current HMD packets differ")
    if packets[CENTER:CENTER + POSE.size] != HOME:
        raise ValueError("Expected a fresh Monado 25.0.0 Remote HMD at its default pose")
    return packets[PACKET:]


def drive(client, log, deadline):
    frame = initial_frame(client)
    while not log.is_file():
        if time.monotonic() > deadline:
            raise TimeoutError("No Godot log")
        time.sleep(0.05)
    with log.open(encoding="utf-8", errors="replace") as stream:
        for marker, x, yaw in MOVES:
            while True:
                if time.monotonic() > deadline:
                    raise TimeoutError(f"Waiting for {marker}")
                line = stream.readline()
                if not line:
                    time.sleep(0.03)
                elif line.startswith("VR_PROBE " + marker):
                    break
                elif "ERROR: VR_PROBE" in line or "VR_PROBE completed" in line:
                    raise ValueError(f"Probe stopped before {marker}")
            angle = math.radians(yaw) / 2
            POSE.pack_into(frame, CENTER, 0, math.sin(angle), 0, math.cos(angle), x, 1.6, 0)
            client.sendall(frame)
            print(f"{marker} x={x} m yaw={yaw} degrees", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true", help="verify the Unix transport only")
    group.add_argument("--log", type=Path, help="new godot.log path, before launching the probe")
    parser.add_argument("--timeout", type=int, default=300)
    args = parser.parse_args()
    with socket.socket() as client:
        check_transport(client)
        if args.check:
            print("Private Unix transport verified")
            return
        if args.log.exists():
            parser.error("Use a new profile without a stale log")
        client.settimeout(5)
        client.connect(("127.0.0.1", 43971))
        drive(client, args.log, time.monotonic() + args.timeout)


if __name__ == "__main__":
    main()
