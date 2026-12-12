"""Check the release inspector's embedded-pack boundary, without signing anything."""
from io import BytesIO
from pathlib import Path
import struct
import sys

sys.path.insert(0, str(Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()))
from tools.telemetry import release_gate  # noqa: E402


def probe():
    name = b"build_info.json"
    data = b'{"version":"fixture"}'
    directory = (struct.pack("<II", 1, len(name)) + name
                 + struct.pack("<QQ16sI", 0, len(data), b"", 0))
    pack = (struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 6, 0, 2, 40, 40 + len(data))
            + data + directory)
    embedded = b"fixture" + pack + struct.pack("<Q4s", len(pack), b"GDPC")
    if release_gate.resources(BytesIO(embedded), len(embedded)) != {name: {"version": "fixture"}}:
        raise RuntimeError("unexpected control result")
    print("PASS embedded control")
    changed = embedded + b"synthetic suffix"
    try:
        release_gate.resources(BytesIO(changed), len(changed))
    except ValueError as exc:
        if str(exc) != "missing embedded Godot pack":
            raise
        print("OBSERVED trailing bytes change admission:", exc)
    else:
        raise RuntimeError("inspector behavior changed, re-evaluate the signing experiment")


if __name__ == "__main__":
    probe()
