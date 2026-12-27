"""MP-PUB-00. Offline capacity and interpolation sizing. No sockets or game code."""
from argparse import ArgumentParser
from math import ceil
from random import Random
from struct import Struct

HEADER = Struct("!BBBBQI")
PLANE = Struct("!IIIIIiii4hH4bBB")
LIMIT = 20
SEND_HZ = 20
TICK_MS = 1000 // SEND_HZ


def packet_bytes(records, overhead):
    return records * PLANE.size + ceil(records / LIMIT) * (HEADER.size + overhead)


def counts(n, tiered):
    other = n - 1
    if not tiered:
        return [other] * SEND_HZ
    return [min(other, 8) if tick % 2 else min(other, 24) if tick % 10 else other
            for tick in range(SEND_HZ)]


def egress(n, tiered, overhead):
    return n * sum(packet_bytes(k, overhead) for k in counts(n, tiered))


def capacity(overhead, hours):
    print(f"IP/transport allowance per group: {overhead} B, occupied hours: {hours:g}")
    print("pilots  scheme   Mbit/s    GiB    peak B/50ms   groups/s    kbit/s per client down")
    for n in (4, 8, 16, 24, 32, 48, 64, 96, 128):
        for tiered in (False, True):
            due = counts(n, tiered)
            rate = egress(n, tiered, overhead)
            peak = n * packet_bytes(max(due), overhead)
            groups = n * sum(ceil(k / LIMIT) for k in due)
            print(f"{n:6}  {'tiered' if tiered else 'full':6}  {rate * 8 / 1e6:7.3f}"
                  f" {rate * hours * 3600 / 2**30:7.2f} {peak:12} {groups:10}"
                  f" {rate * 8 / (n * 1000):12.2f}")


def samples(seed, hz, seconds, loss):
    """Received (arrival, capture) in ms. Newest only, no stale restamping."""
    rng = Random(seed)
    phase = rng.random() * TICK_MS
    arrivals = []
    for t in range(0, seconds * 1000, TICK_MS):
        if rng.random() >= loss:
            arrivals.append((t + rng.uniform(30, 70), t))
    arrivals.sort()
    received = []
    newest = last_attempt = -1
    index = 0
    for i in range(seconds * hz):
        now = phase + i * (1000 // hz)
        while index < len(arrivals) and arrivals[index][0] <= now:
            newest = max(newest, arrivals[index][1])
            index += 1
        if newest > last_attempt:
            last_attempt = newest
            if rng.random() >= loss:
                received.append((now + rng.uniform(30, 70), newest))
    return sorted(received)


def ages(received, seconds, viewer_phase=0.0):
    """Age of newest received observation at 60 Hz after two seconds of warmup."""
    index = 0
    newest = None
    for frame in range(120, 60 * seconds):
        now = frame * 1000 / 60 + viewer_phase
        while index < len(received) and received[index][0] <= now:
            t = received[index][1]
            newest = t if newest is None else max(newest, t)
            index += 1
        yield float("inf") if newest is None else now - newest


def delay_table():
    print("Synthetic two-hop path. Newest capture age, then % frames without right bracket")
    print(" Hz   fresh/s  p95 ms  p99 ms    >200    >250    >300    >350    >500    >750")
    for hz in (20, 10, 2):
        values = []
        fresh = 0
        for seed in range(1000, 1064):
            arrivals = samples(seed, hz, 120, 0.02)
            fresh += sum(2000 <= t < 120000 for t, _ in arrivals)
            phase = Random(seed + 9999).uniform(0, 1000 / 60)
            values.extend(ages(arrivals, 120, phase))
        values.sort()
        assert len(values) == 453120
        p95, p99 = (values[ceil(q * len(values)) - 1] for q in (.95, .99))
        misses = [100 * sum(age > ms for age in values) / len(values)
                  for ms in (200, 250, 300, 350, 500, 750)]
        print(f"{hz:3} {fresh / (64 * 118):8.2f}{p95:8.1f}{p99:8.1f}" + "".join(f"{v:8.3f}" for v in misses))


def check():
    assert (HEADER.size, PLANE.size) == (16, 48)
    assert packet_bytes(0, 80) == 0
    assert packet_bytes(20, 0) == 976 and packet_bytes(21, 0) == 1040
    assert egress(1, True, 80) == 0
    assert egress(4, False, 80) == 4 * 20 * (3 * 48 + 96)
    assert sorted(counts(64, True)) == [8] * 10 + [24] * 8 + [63] * 2
    for n in range(2, 129):
        assert egress(n, False, 80) == n * 20 * packet_bytes(n - 1, 80)
        assert egress(n, True, 80) <= egress(n, False, 80)
    assert samples(9, 20, 4, 1) == []
    assert all(t == float("inf") for t in ages([], 3))
    for hz in (2, 10, 20):
        assert max(ages(samples(7, hz, 12, 0), 12)) <= 70 + 70 + 50 + 1000 / hz
    # Fixed test flight with nonzero IDs and signed coordinates, network byte order.
    header = HEADER.pack(1, 1, 1, 0, 1, 1)
    plane = PLANE.pack(1, 1, 2, 1000, 240, 1000, -2000, -3000,
                       32767, 0, 0, 0, 6000, 2, -2, 3, 0, 31, 0)
    expected = bytes.fromhex(
        "01010100000000000000000100000001"
        "000000010000000100000002000003e8000000f0"
        "000003e8fffff830fffff4487fff000000000000177002fe03001f00")
    assert header + plane == expected
    print("Checks passed. One upstream datagram:", expected.hex())


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--hours", type=float, default=60.0, help="occupied room hours")
    parser.add_argument("--overhead", type=int, default=80, help="IP and transport B/group")
    args = parser.parse_args()
    if not (0 <= args.hours <= 8760 and 0 <= args.overhead <= 2048):
        parser.error("expected 0..8760 hours and 0..2048 overhead bytes")
    if not __debug__:
        parser.error("run without -O to enable model checks")
    check()
    capacity(args.overhead, args.hours)
    delay_table()
