"""MP-PUB-01c/Q3. Independent v1 packet checks against the native test executable."""
from hashlib import sha256
import json
from math import copysign, floor, hypot, isclose
from pathlib import Path
from struct import Struct
import subprocess
import sys

from model import HEADER, LIMIT, PLANE

MAX_SIZE = HEADER.size + LIMIT * PLANE.size
GOLDEN = bytes.fromhex(
    "01010100000000000000000100000001"
    "000000010000000100000002000003e8000000f0"
    "000003e8fffff830fffff4487fff000000000000177002fe03001f00")


def decode_record(data, upstream):
    row = PLANE.unpack(data)
    subject, epoch, sequence, capture, tick = row[:5]
    position = row[5:8]
    rotation = row[8:12]
    channels = row[12:17]
    mask, tier = row[17:]
    length = hypot(*rotation)
    if (not subject or not epoch or not sequence or capture >= 86_400_000
            or any(abs(v) > 20_000_000 for v in position)
            or -32768 in rotation or not 0.999 <= length / 32767 <= 1.001
            or -128 in channels or mask > 31 or tier > (0 if upstream else 2)):
        return None
    values = [subject, epoch, sequence, capture, tick]
    values.extend(v / 1000 for v in position)
    values.extend(v / length for v in rotation)
    for index, value in enumerate(channels):
        if mask & (1 << index):
            values.append(value if index == 0 else value / 2)
        elif value:
            return None
        else:
            values.append(None)
    return [*values, tier]


def decode(data, limit):
    if not HEADER.size <= len(data) <= min(limit, MAX_SIZE):
        return None
    version, direction, count, flags, room, group = HEADER.unpack_from(data)
    if (version != 1 or flags or not room or not group or direction not in (1, 2)
            or count == 0 or (direction == 1 and count != 1)
            or len(data) != HEADER.size + count * PLANE.size):
        return None
    result = [direction, room, group]
    for offset in range(HEADER.size, len(data), PLANE.size):
        row = decode_record(data[offset:offset + PLANE.size], direction == 1)
        if row is None:
            return None
        result.extend(row)
    return result


def cases():
    # Mutate every bit independently. Many remain valid, so compare decoded
    # values as well as rejection, including identifiers above 2**53.
    yield GOLDEN, 64
    for i, byte in enumerate(GOLDEN):
        for bit in range(8):
            yield GOLDEN[:i] + bytes([byte ^ (1 << bit)]) + GOLDEN[i+1:], MAX_SIZE
    for size in range(len(GOLDEN)):
        yield GOLDEN[:size], MAX_SIZE
    for mask in range(32):
        channels = [v if mask & (1 << i) else 0 for i, v in enumerate([65535, -127, 127, -1, 1])]
        body = PLANE.pack(1, 2, 3, 86_399_999, 0, -20_000_000, 1, -1,
                          16384, -16384, 16384, -16384, *channels, mask, 0)
        yield GOLDEN[:HEADER.size] + body, 64
    batch = HEADER.pack(1, 2, 20, 0, 2**64 - 1, 2**32 - 1) + b"".join(
        PLANE.pack(i + 1, 2, 3, 0, 0, i, -i, 0, 32767, 0, 0, 0, 0, 0, 0, 0, 0, 0, i % 3)
        for i in range(20))
    yield batch, MAX_SIZE
    yield batch, MAX_SIZE - 1
    yield batch + b"0", MAX_SIZE + 1
    yield batch[:-1] + b"\x03", MAX_SIZE
    yield GOLDEN, 63


def legacy_cases(executable):
    """Reuse field semantics only. Even valid LAN bytes must be refused."""
    source = Path(__file__).resolve().parents[1] / "multiplayer" / "packet-vectors.json"
    vectors = json.loads(source.read_text())["packets"]
    names = [v["id"] for v in vectors if v["outer_guard_expectation"] == "pass"]
    if len(vectors) != 26 or names != ["identity", "yaw_90", "paused_before_host_start"]:
        raise ValueError("Review the changed LAN fixtures")

    def nearest(x):
        return int(copysign(floor(abs(x) + .5), x))

    lines, current = [], []
    for vector in vectors:
        old = bytes.fromhex(vector["hex"])
        if sha256(old).hexdigest() != vector["sha256"] or decode(old, MAX_SIZE) is not None:
            raise ValueError(f"Unexpected LAN packet {vector['id']}")
        yield old, MAX_SIZE
        if vector["id"] not in names:
            continue
        data = vector["input_fields"]
        room = data["room_high_u32"] << 32 | data["room_low_u32"]
        # Rebase the origin to the oldest sample and reserve sequence zero.
        ids = [data["entity_id"], data["epoch"], data["sequence"] or 1,
               (int(data["sample_time_us"]) + 250_000) // 1000, int(data["sim_tick"])]
        pos, q = data["position_datum_ned_m"], data["body_to_ned_wxyz"]
        rpm = data["rpm"]
        surfaces = [x / 100 for x in data["surfaces_centidegrees"]]
        lines.append(" ".join(map(str, [room, *ids, *pos, *q, rpm, *surfaces])) + "\n")
        body = PLANE.pack(*ids, *(nearest(x * 1000) for x in pos),
                          *(nearest(x * 32767 / hypot(*q)) for x in q), nearest(rpm),
                          *(nearest(x * 2) for x in surfaces), 31, 0)
        current.append(HEADER.pack(1, 1, 1, 0, room, 1) + body)
    native = subprocess.run([executable, "--encode-cases"], input="".join(lines).encode(),
                            stdout=subprocess.PIPE, check=True)
    if native.stdout != b"".join(current):
        raise ValueError("Native encoding differs on the LAN scalar fixtures")
    for packet in current:
        yield packet, 64


def compare(executable, packets):
    payload = b"".join(f"{limit} {len(packet)}\n".encode() + packet for packet, limit in packets)
    result = subprocess.run([executable, "--decode-cases"], input=payload, stdout=subprocess.PIPE, check=True)
    lines = result.stdout.splitlines()
    if len(lines) != len(packets):
        raise ValueError("Missing native decoder responses")
    refused = 0
    for index, ((packet, limit), line) in enumerate(zip(packets, lines)):
        reference = decode(packet, limit)
        if reference is None and line == b"reject":
            refused += 1
            continue
        if reference is None or line == b"reject" or len(line.split()) != len(reference):
            raise ValueError(f"Datagram {index} acceptance or size mismatch")
        for field, (expected, token) in enumerate(zip(reference, line.split())):
            if expected is None:
                equal = token == b"-"
            elif isinstance(expected, int):
                equal = int(token) == expected
            else:
                equal = isclose(float(token), expected, rel_tol=1e-14, abs_tol=1e-15)
            if not equal:
                raise ValueError(f"Datagram {index} field {field} mismatch")
    print(f"MP-PUB independent pose decoder agreed on {len(packets)} datagrams ({refused} rejected)")


def check_sample(row, expected, sample):
    # Compare motion to full precision input, before either QUIC hop.
    if not row or row[:5] != [1, *expected, sample[0]] or row[-1] != 0:
        raise ValueError("Unexpected subject, epoch, sequence, time, tick or tier")
    tolerances = [.000501] * 3 + [.0001] * 4 + [.5] + [.25] * 4
    for actual, value, tolerance in zip(row[5:-1], sample[1:], tolerances):
        if actual is None or not abs(actual - value) <= tolerance:
            raise ValueError(f"Pose disagrees with Club tape at tick {sample[0]}")


def check_capture(directory):
    tape = [[float(v) for v in line.split()] for line in Path(__file__).with_name("club-pass.txt").read_text().splitlines()]
    if len(tape) != 81 or any(len(row) != 13 or row[0] != i * 12 for i, row in enumerate(tape)):
        raise ValueError("Unexpected Club tape")
    motion = (directory / "viewer.bin").read_bytes()
    states = (directory / "states.bin").read_bytes()
    if len(motion) != 80 * 64 or len(states) != 6 * 76 + 24:
        raise ValueError("Incomplete receiver evidence")
    for i in range(1, 81):
        packet = motion[(i-1)*64:i*64]
        group = decode(packet, 64)
        if not group or group[:3] != [2, 1, i]:
            raise ValueError("Unexpected viewer group")
        check_sample(group[3:], [2, i+1, 2000 + i*50], tape[i])
        yield packet, 64

    # Held start, resume, hold, late resume, crash and reset. Admission of
    # a third viewer consumes revision 5 without changing the held sample.
    header = Struct("!HBBIQIIBBBB")
    events = [(2, 0, 1, 1, 1, 1, 1000, 0), (3, 1, 2, 2, 2, 1, 2000, 0),
              (4, 2, 1, 4, 2, 82, 6000, 80), (6, 2, 2, 2, 3, 1, 15050, 80),
              (7, 3, 3, 5, 3, 2, 15050, 80), (8, 3, 1, 3, 4, 1, 15100, 0)]
    for i, (revision, previous, status, action, epoch, seq, stamp, sample) in enumerate(events):
        offset = i * 76
        if header.unpack_from(states, offset) != (74, 17, 1, revision, 1, previous, i+1, 1, 1, status, action):
            raise ValueError(f"Invalid lifecycle event {i}")
        pose = decode_record(states[offset+header.size:offset+76], True)
        check_sample(pose, [epoch, seq, stamp], tape[sample])
    if Struct("!HBBIQII").unpack(states[-24:]) != (22, 19, 1, 9, 1, 1, 4):
        raise ValueError("Invalid removal")
    print("MP-PUB independent two-hop check passed for 80 movements and 7 lifecycle events")


if __name__ == "__main__":
    packets = list(cases())
    packets.extend(legacy_cases(sys.argv[1]))
    if len(sys.argv) == 3:
        packets.extend(check_capture(Path(sys.argv[2])))
    compare(sys.argv[1], packets)
