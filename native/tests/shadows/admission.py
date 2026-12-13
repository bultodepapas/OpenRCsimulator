"""Independent v1 byte layout, digest and failure controls for the shelter tape."""
from hashlib import sha256
from pathlib import Path
import struct
import subprocess
import sys
import tempfile


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check_layout(data):
    require(sha256(data).hexdigest() == "9ae46f9216665f7b1a4041b629812acc127973cad256aa01c9a6aae9bc808db4",
            "changed shelter tape")
    magic, version, xyz, length = struct.unpack_from("<8sIIQ", data)
    require((magic, version, xyz, length) == (b"ORCSHDW1", 1, 1, len(data)), "header")
    require(data[24:56] == sha256(data[56:184]).digest(), "manifest")
    cursor = 184
    for offset, kind, stride, count in [(56, 1, 64, 16), (120, 2, 80, 126)]:
        descriptor = struct.unpack_from("<IIQQQ32s", data, offset)
        end = cursor + count * stride
        require(descriptor == (kind, stride, cursor, end - cursor, count,
                               sha256(data[cursor:end]).digest()), "chunk")
        cursor = end
    require(cursor == len(data), "trailing data")
    require(struct.unpack_from("<3Q", data, 184) == (1, 1, 0), "first stamp")
    require(struct.unpack_from("<II3d", data, 1208) == (1, 0, -12, 0, -12), "first vertex")


def faults(clean):
    yield clean[:-1], "file length mismatch"
    yield clean + b"\0", "file length mismatch"
    for length in (0, 8, 16, 24, 56, 120, 183):
        yield clean[:length], "invalid tape length"
    bad = bytearray(clean)
    bad[-1] ^= 1
    yield bad, "digest mismatch"
    # Re-sign changed content to distinguish structural rejection from a bad hash.
    for offset, fmt, value, error in [
        (8, "I", 2, "unsupported tape"),
        (12, "I", 2, "unsupported tape"),
        (56, "I", 2, "invalid chunk type or stride"),
        (60, "I", 63, "invalid chunk type or stride"),
        (128, "Q", 184, "noncanonical chunk offset"),
        (136, "Q", 2**64 - 1, "invalid chunk length"),
        (144, "Q", 2**64 - 1, "invalid chunk length"),
        (184, "Q", 0, "zero generation"),
        (208, "d", 0, "invalid light"),
        (232, "Q", 1, "aliased triangle range"),
        (240, "Q", 2**64 - 1, "invalid draw range"),
        (256, "Q", 1, "stale frame"),
        (1208, "I", 0, "invalid surface"),
        (1212, "I", 2, "invalid surface"),
        (1216, "d", float("nan"), "invalid coordinate"),
        (1232, "d", 12, "degenerate triangle"),
    ]:
        bad = bytearray(clean)
        struct.pack_into("<" + fmt, bad, offset, value)
        if offset >= 184:
            bad[88:120] = sha256(bad[184:1208]).digest()
            bad[152:184] = sha256(bad[1208:]).digest()
        bad[24:56] = sha256(bad[56:184]).digest()
        yield bad, error


def main(executable, tape):
    data = Path(tape).read_bytes()
    check_layout(data)
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "candidate.bin"
        for number, (candidate, error) in enumerate(faults(data), start=1):
            path.write_bytes(candidate)
            result = subprocess.run([executable, "read", path], timeout=10, text=True, capture_output=True)
            require(result.returncode == 1 and result.stderr.strip() == error,
                    f"fault {number}, expected {error}, got {result}")
    print(f"PASS layout and {number} malformed tapes")


if __name__ == "__main__":
    main(*sys.argv[1:])
