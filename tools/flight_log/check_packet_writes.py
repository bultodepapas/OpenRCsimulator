#!/usr/bin/env python3
"""Exercise ORFL write failures on Linux using a child-only file size limit."""
import argparse
import os
import struct
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.godot.run_checked import run_checked
from tools.testqueue.common import enabled, inherited


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if sys.platform != "linux":
        parser.error("the child file size limit requires Linux")
    if enabled() and not inherited("rendered"):
        parser.error("run through the admitted Linux integration suite")
    engine = args.godot.resolve(strict=True)
    checks = args.out.resolve()
    checks.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="orfl-files-", dir=checks) as directory:
        for mode in ("control", "limited", "magic", "initial-row"):
            # A process-wide file limit also affects Godot's logs and user data.
            profile = Path(directory) / mode
            for key, child_dir in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
                os.environ[key] = str(profile / child_dir)
            command = [str(engine), "--headless", "--audio-driver", "Dummy", "--path", str(ROOT / "app"),
                       "--script", "res://tests/probe_orfl_packet_write_error.gd", "--", mode, directory]
            if mode != "control":
                limit = 65538
                if mode == "magic":
                    limit = 2
                elif mode == "initial-row":
                    # Permit the entire fixed-wing header and two bytes of its initial snapshot's length.
                    with (Path(directory) / "control-airplane-2.orfl").open("rb") as stream:
                        assert stream.read(8) == b"ORFL0001"
                        limit = 8 + 36 + struct.unpack("<I", stream.read(4))[0] + 2
                command = [sys.executable, str(Path(__file__).resolve()), "--limit-child", str(limit), *command]
            result = run_checked(command, checks, label=f"orfl-{mode}", timeout=180,
                                 required=[f"ORFL write probe {mode}: 0 failures"])
            print(f"{mode}: {result['reason']} ({result['report']})", flush=True)
            if not result["ok"]:
                return 1
    return 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["--limit-child"]:
        import resource
        import signal
        limit = int(sys.argv[2])
        resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))
        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
        os.execv(sys.argv[3], sys.argv[3:])
    sys.exit(main())
