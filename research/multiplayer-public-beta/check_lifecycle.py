"""MP-PUB-01c/Q3. Independent frame grammar for the reliable trial controls."""
from struct import Struct
import subprocess
import sys

from check_wire import GOLDEN, HEADER, PLANE, decode as decode_group, decode_record

SHORT = Struct("!HBBIQII")
LONG = Struct("!HBBIQIIBBBB")


def decode(direction, frame):
    if len(frame) not in (SHORT.size, LONG.size + PLANE.size):
        return None
    length, kind, schema, number, room, first, second = SHORT.unpack_from(frame)
    allowed = (16, 18) if direction == 1 else (17, 19)
    if length + 2 != len(frame) or schema != 1 or kind not in allowed or not number or not room:
        return None
    if kind in (18, 19):
        if len(frame) == SHORT.size and first and second:
            return [kind, number, room, first, second]
        return None
    if len(frame) == SHORT.size:
        return None

    aircraft, paint, status, action = frame[24:28]
    pose = decode_record(frame[LONG.size:], True)
    if not pose or aircraft not in (1, 2) or paint != 1 or status not in (1, 2, 3):
        return None
    subject, epoch, sequence, capture, tick = pose[:5]
    previous, request = first, second
    if action == 6:
        valid = kind == 17 and previous == request == 0
    elif (kind == 17) != bool(request):
        return None
    elif action == 1:
        valid = previous == tick == 0 and status == epoch == sequence == 1
    elif action in (2, 3):
        valid = (0 < previous < 0xffffffff and sequence == 1
                 and epoch == previous + int(kind == 17)
                 and (status == 2 if action == 2 else status == 1 and tick == 0))
    else:
        valid = previous == epoch and (action, status) in ((4, 1), (5, 3))
    if valid:
        return [kind, number, room, subject, epoch, previous, request, aircraft, paint,
                status, action, sequence, capture, tick]
    return None


def examples():
    # Build valid proposals and results separately from the acceptance rules.
    room = 0xfedcba9876543210
    for direction, kind in [(1, 18), (2, 19)]:
        yield direction, SHORT.pack(22, kind, 1, 42, room, 3, 2)
    for action, status, previous, epoch, sequence, tick in [
            (1, 1, 0, 1, 1, 0), (2, 2, 7, 8, 1, 360), (3, 1, 8, 9, 1, 0),
            (4, 1, 8, 8, 31, 360), (5, 3, 8, 8, 31, 360),
            (6, 1, 0, 7, 30, 360), (6, 2, 0, 8, 1, 360), (6, 3, 0, 8, 31, 360)]:
        for direction, kind in [(1, 16), (2, 17)]:
            if action == 6 and direction == 1:
                continue
            request = 37 if direction == 2 and action != 6 else 0
            current = previous if direction == 1 and previous else epoch
            header = LONG.pack(74, kind, 1, 42, room, previous, request, 2, 1, status, action)
            yield direction, header + PLANE.pack(3, current, sequence, 1500, tick,
                                                 *PLANE.unpack(GOLDEN[16:])[5:])


def cases():
    for direction, frame in examples():
        if decode(direction, frame) is None:
            raise ValueError("Invalid lifecycle fixture")
        yield direction, frame
        yield 3 - direction, frame
        yield direction, frame + b"\0"
        for offset, width in [(4, 4), (8, 8), (16, 4), (20, 4)]:
            for fill in (0, 255):
                yield direction, frame[:offset] + bytes([fill]) * width + frame[offset+width:]
        if len(frame) > SHORT.size:
            for offset in (24, 25, 26, 27):
                for value in range(8):
                    yield direction, frame[:offset] + bytes([value]) + frame[offset+1:]
            # No resume or reset from the final epoch, even on the upstream
            # side where the proposed pose still references the old epoch.
            if direction == 1 and frame[27] in (2, 3):
                yield direction, frame[:16] + b"\xff"*4 + frame[20:32] + b"\xff"*4 + frame[36:]
        for length in range(len(frame)):
            yield direction, frame[:length]
        for i, value in enumerate(frame):
            for bit in range(8):
                yield direction, frame[:i] + bytes([value ^ (1 << bit)]) + frame[i+1:]


def compare(executable):
    vectors = list(cases())
    data = b"".join(bytes((d, len(frame))) + frame for d, frame in vectors)
    output = subprocess.run([executable, "--decode-cases"], input=data,
                            stdout=subprocess.PIPE, check=True).stdout.splitlines()
    if len(output) != len(vectors):
        raise ValueError("Missing native control responses")
    refused = 0
    for i, ((direction, frame), line) in enumerate(zip(vectors, output)):
        expected = decode(direction, frame)
        if expected is None:
            refused += 1
        actual = None if line == b"reject" else list(map(int, line.split()))
        if actual != expected:
            raise ValueError(f"Control {i} disagrees: {actual} vs {expected}")
    print(f"MP-PUB independent control decoder agreed on {len(vectors)} frames ({refused} rejected)")


def compare_admissions(executable):
    """Replay valid but misrouted frames against consecutive independent seat bindings."""
    data = bytearray()
    expected = []
    # Same slot, first reassigned in the original room and then reused by a
    # restarted room. Retain the old frames and vary one identity at a time.
    room_a = 0xfedcba9876543210
    for direction in (1, 2):
        old = []
        for visit, (room, subject) in enumerate([(room_a, 3), (room_a, 4), (room_a + 1, 4)]):
            generation = 2**55 + visit
            data.extend(f"B {generation} {room} {subject} {direction}\n".encode())
            empty = (0, 0, 0, 0, 0)
            held = (1, subject, 1, 1, 0)
            active = (2, subject, 2, 1, 0)
            moved = (2, subject, 2, 2, 12)
            stopped = (1, subject, 2, 3, 24)
            reset = (1, subject, 3, 1, 0)

            def send(packet, state, result="reject", owner=generation):
                op, revision, frame = packet
                parsed = decode(direction, frame) if op == "C" else decode_group(frame, 64)
                if parsed is None:
                    raise ValueError("Admission fixtures must pass the wire grammar")
                data.extend(f"{op} {owner} {revision} {len(frame)}:".encode() + frame + b"\n")
                expected.append(" ".join(map(str, (result, *state))))

            def messages(target, member, aircraft=1):
                def pose(epoch, sequence, ms, tick):
                    return PLANE.pack(member, epoch, sequence, ms, tick, *PLANE.unpack(GOLDEN[16:])[5:])

                def event(request, previous, status, action, body):
                    revision = 100 + request
                    number, origin = (request, 0) if direction == 1 else (revision, request)
                    head = LONG.pack(74, 15 + direction, 1, number, target, previous, origin,
                                     aircraft, 1, status, action)
                    return "C", revision, head + body

                ready = event(1, 0, 1, 1, pose(1, 1, 1000, 0))
                resume = event(2, 1, 2, 2, pose(direction, 1, 1100, 0))
                motion = ("M", 0, HEADER.pack(1, direction, 1, 0, target, 1) + pose(2, 2, 1150, 12))
                hold = event(3, 2, 1, 4, pose(2, 3, 1200, 24))
                restart = event(4, 2, 1, 3, pose(1 + direction, 1, 1300, 0))
                return ready, resume, motion, hold, restart

            packets = messages(room, subject)
            ready, resume, motion, hold, restart = packets
            for packet in old:
                send(packet, empty)
            send(motion, empty)
            send(messages(room, subject, 2)[0], empty)
            for packet, before, after in zip(packets, [empty, held, active, moved, stopped],
                                             [held, active, moved, stopped, reset], strict=True):
                send(packet, before, owner=generation - 1)
                send(packet, after, "move" if packet == motion else "change")
                send(packet, after, "reject" if packet == motion else "retry")
                if packet == resume:
                    for stale in old:
                        send(stale, active)
            send(motion, reset)
            send(hold, reset)
            for packet in old:
                send(packet, reset)
            old = list(packets)
            if direction == 2:
                remove = ("C", 105, SHORT.pack(22, 19, 1, 105, room, subject, 3))
                send(remove, reset, owner=generation - 1)
                send(remove, empty, "change")
                send(remove, empty, "retry")
                send(ready, empty)
                send(motion, empty)
                # A higher revision and an otherwise valid active snapshot cannot
                # reinstate a removed pilot without a new roster binding.
                snapshot = LONG.pack(74, 17, 1, 106, room, 0, 0, 1, 1, 2, 6)
                send(("C", 106, snapshot + motion[2][HEADER.size:]), empty)
                old.append(remove)

    lines = subprocess.run([executable, "--admission-cases"], input=data,
                           stdout=subprocess.PIPE, check=True).stdout.decode().splitlines()
    for i, (actual, want) in enumerate(zip(lines, expected, strict=True)):
        if actual != want:
            raise ValueError(f"Admission case {i} disagrees: {actual} vs {want}")
    print(f"MP-PUB six seat bindings agreed on {len(lines)} decisions and retained states")


if __name__ == "__main__":
    compare(sys.argv[1])
    compare_admissions(sys.argv[1])
