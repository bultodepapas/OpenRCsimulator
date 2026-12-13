"""Mutate disposable copies of the reviewed stock installation, checking the exact refusal."""
from hashlib import sha256
from pathlib import Path
import struct
import subprocess
import sys
import tempfile


def cases(source, landing):
    yield source[:-10], "Stik digest mismatch"
    # Walk the surface descriptors independently to find the first main-leg witness.
    start = 48
    parts = []
    for _ in range(135):
        role, vertices, indices, channels = struct.unpack_from("<4I", source, start)
        parts.append((role, vertices, channels))
        start += 16 + 12 * vertices * (1 + channels) + 4 * indices
    main = start + (96 if landing else 0)
    for role, vertices, channels in parts:
        if role == 4:
            break
        main += 48 + 4 * channels + (12 * vertices if channels else 0)
    count, = struct.unpack_from("<I", source, 52)
    mutations = [
        (48 + 12, "I", 2**32-1, "bad channel layout"),
        (48 + 16, "f", float("nan"), "invalid Stik scalar"),
        (48 + 16 + 12*count, "I", count, "Stik index outside surface"),
        (main + 72, "f", .9, "Stik vertex mismatch"),
    ]
    if landing:
        mutations.extend([
            (start, "I", 2164, "wrong landing tick"),
            (start + 12, "d", 40., "wrong landing trajectory"),
            (start + 28, "d", float("nan"), "nonfinite Stik endpoint"),
            (start + 36, "d", .01, "wrong landing contact"),
            (start + 64, "f", .11, "wrong landing axle"),
            (start + 28, "d", 1., "unreviewed landing payload"),
        ])
    else:
        mutations.extend([
            (main + 52, "f", .2, "left strap"),
            (48 + 16, "f", .123, "unreviewed Stik payload"),
        ])
    for offset, fmt, value, reason in mutations:
        changed = bytearray(source)
        struct.pack_into("<" + fmt, changed, offset, value)
        changed[8:40] = sha256(changed[40:]).digest()
        yield changed, reason
    changed = bytearray(source[:-4])
    changed[8:40] = sha256(changed[40:]).digest()
    yield changed, "truncated Stik data"


def run(executable, fixture, profile="stik"):
    with tempfile.TemporaryDirectory() as destination:
        path = Path(destination) / "stik.bin"
        for number, (data, expected) in enumerate(cases(Path(fixture).read_bytes(), profile == "landing"), 1):
            path.write_bytes(data)
            result = subprocess.run([executable, profile, path], capture_output=True, text=True, timeout=30)
            if result.returncode != 1 or result.stderr.strip() != expected:
                raise RuntimeError(f"case {number} expected {expected}, got {result}")
    print(f"PASS {number} rejected Stik mutations")


if __name__ == "__main__":
    run(*sys.argv[1:])
