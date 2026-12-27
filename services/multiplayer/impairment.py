"""MP-PUB-02c. A loopback-only, two-hop QUIC impairment fixture and motion check."""
from bisect import bisect_right
from heapq import heappush, heappop
import json
import math
from pathlib import Path
from random import Random
import select
import signal
import socket
import sys
import tempfile
import time
from typing import NamedTuple

HOST = "127.0.0.1" if sys.platform == "darwin" else "127.0.0.2"
SEED = 20261227
TICK_RATE = 240
MAX_TURN = 12  # rad/s, provisional Club limit shared with club.hpp
INTERRUPTIONS = {"burst": .2, "outage": 1.}
DOWNLINK_CUTS = ("receipt-loss", "baseline-loss")
ROLLS = ("roll", "request-loss", "admission-loss", *DOWNLINK_CUTS)


def p95(values):
    return sorted(values)[math.ceil(len(values) * .95) - 1]


def delivery_times(mode, link, ordinal, jittered):
    """Seconds from receipt. Keep the original random stream for each path."""
    if mode == "asymmetric":
        # Opposite biases on the two pilots, unchanged mean round-trip time.
        return (jittered + (.020 if link in (0, 3) else -.020),)
    if mode == "duplicates":
        # Delay selected originals beyond their successors. Send a second
        # copy of other packets late enough to exercise duplicate rejection.
        if ordinal % 9 == 0:
            return (jittered + .090,)
        if ordinal % 5 == 0:
            return (jittered, jittered + .075)
    return (jittered,)


def bridge(port, mode):
    """One dedicated socket per pilot. Delay the sealed packets, including joins."""
    relay = (HOST, port)
    paths = [socket.socket(socket.AF_INET, socket.SOCK_DGRAM) for _ in range(2)]
    for path in paths:
        path.bind((HOST, 0))
    clients = {}
    randoms = [Random(SEED + i) for i in range(4)]
    dropped = [0] * 4
    delays = [[] for _ in randoms]
    originals = [0] * 4
    latest = [0] * 4
    reordered = [0] * 4
    duplicates = [0] * 4
    queue = []
    blackout = None
    blocked = [0, 0]
    targeted_loss = mode in DOWNLINK_CUTS or mode in ("request-loss", "admission-loss")
    serial = 0
    running = True

    def stop(_signum, _frame):
        nonlocal running
        running = False

    signal.signal(signal.SIGTERM, stop)
    print("PORTS", *(p.getsockname()[1] for p in paths), flush=True)
    while running:
        now = time.monotonic()
        while queue and queue[0][0] <= now:
            _, _, start, path, target, data, link, ordinal, copy = heappop(queue)
            path.sendto(data, target)
            if copy:
                duplicates[link] += 1
            else:
                reordered[link] += ordinal < latest[link]
                latest[link] = max(latest[link], ordinal)
            delays[link].append((time.monotonic() - start) * 1000)
        timeout = min(.1, max(0, queue[0][0] - now)) if queue else .1
        for path in select.select(paths, [], [], timeout)[0]:
            data, source = path.recvfrom(2048)
            start = time.monotonic()
            if source[0] not in ("127.0.0.1", HOST):
                continue
            down = source == relay
            if not down:
                clients.setdefault(path, source)
                if source != clients[path]:
                    continue
            if path not in clients:
                continue
            link = paths.index(path) * 2 + int(down)
            if mode in INTERRUPTIONS and link >= 2:
                if blackout is None and Path("pilot2/outage").exists():
                    blackout = start
                if blackout is not None and start < blackout + INTERRUPTIONS[mode]:
                    blocked[int(down)] += 1
                    continue
            rng = randoms[link]
            # Cut one direction for 8 ms from the local proposal or relay
            # acceptance. An ACK can be the first encrypted packet.
            if targeted_loss:
                if mode == "admission-loss" and link == 2 and admission_blackout(start, Path("relay.log").read_text()):
                    dropped[link] += 1
                    continue
                if down and mode in DOWNLINK_CUTS and downlink_blackout(
                        link, start, Path("relay.log").read_text(), mode):
                    dropped[link] += 1
                    continue
                if mode == "request-loss" and not down and request_blackout(link, start):
                    dropped[link] += 1
                    continue
            elif rng.random() < .02:
                dropped[link] += 1
                continue
            originals[link] += 1
            target = clients[path] if down else relay
            times = (.050,) if targeted_loss else delivery_times(mode, link, originals[link], rng.uniform(.030, .070))
            for copy, delay in enumerate(times):
                if len(queue) >= 256:
                    raise RuntimeError("Impairment fixture saturated")
                serial += 1
                heappush(queue, (start + delay, serial, start, path, target, data, link, originals[link], copy))
    if mode in INTERRUPTIONS:
        if blackout is None or not all(blocked):
            raise RuntimeError("No two-way outage")
        Path("outage-start").write_text(str(round(blackout * 1_000_000)))
        print(f"MP-PUB blocked pilot=2 duration_ms={round(INTERRUPTIONS[mode]*1000)} "
              f"up={blocked[0]} down={blocked[1]}")
    if mode in DOWNLINK_CUTS and not (dropped[1] and dropped[3]):
        raise RuntimeError("Missing resume downlink loss")
    if mode == "request-loss" and not (dropped[0] and dropped[2]):
        raise RuntimeError("Missing owner uplink loss")
    if mode == "admission-loss" and not dropped[2]:
        raise RuntimeError("Missing admission uplink loss")
    for i, times in enumerate(delays):
        if not times:
            raise RuntimeError("Missing traffic on a link")
        if mode == "duplicates" and not (duplicates[i] and reordered[i]):
            raise RuntimeError("Missing duplicates or reordered originals")
        print(f"MP-PUB link={i} seed={SEED+i} forwarded={len(times)} lost={dropped[i]} "
              f"duplicates={duplicates[i]} reordered={reordered[i]} "
              f"delay_ms min={min(times):.2f} p95={p95(times):.2f} max={max(times):.2f}")
    for path in paths:
        path.close()


def admission_blackout(now, log):
    # The second pilot receives its own held admission one 50 ms leg later.
    prefix = "START 2 admitted 1 "
    for line in log.splitlines():
        if line.startswith(prefix) and line[len(prefix):].isdigit():
            return 50000 <= round(now * 1_000_000) - int(line[len(prefix):]) < 58000
    return False


def request_blackout(link, now, directory=Path(".")):
    marker = directory / f"pilot{link // 2 + 1}" / "resume-start"
    if not marker.exists():
        return False
    stamp = marker.read_text()
    return stamp.isdigit() and 0 <= round(now * 1_000_000) - int(stamp) < 8000


def downlink_blackout(link, now, log, mode):
    # The same acceptance goes to the owner and the other pilot. Only
    # interrupt the selected recipient, even on simultaneous starts.
    pilot = link // 2 + 1
    subject = pilot if mode == "receipt-loss" else 3 - pilot
    prefix = f"START {subject} accepted 1 "
    for line in log.splitlines():
        if line.startswith(prefix) and line[len(prefix):].isdigit():
            return 0 <= round(now * 1_000_000) - int(line[len(prefix):]) < 8000
    return False


def rolls(samples):
    """Integrate incremental body-axis twist without an Euler pitch singularity."""
    result = []
    previous = None
    roll = 0.
    for current in samples:
        if not .999 <= math.hypot(*current) <= 1.001:
            raise RuntimeError("Invalid measured orientation")
        if previous is not None:
            # Scalar and forward (-Z) components of inverse(previous) * current.
            # Projection onto this axis isolates twist from nose movement.
            a, b, c, d = previous
            x, y, z, w = current
            scalar = a*x + b*y + c*z + d*w
            forward = c*w - d*z + a*y - b*x
            if abs(scalar) < 1e-8:
                raise RuntimeError("Ambiguous half-turn between adjacent frames")
            roll += math.remainder(2 * math.atan2(forward, scalar), math.tau)
        result.append(roll)
        previous = current
    return result


def rotation_rates(truth):
    """Check both body rates and the actual arc between accepted ticks."""
    reported = peak_arc = 0.
    previous = None
    for row in truth:
        q = row[4:8]
        length = math.hypot(*q)
        if not .999 <= length <= 1.001 or not 0 <= row[8] <= MAX_TURN:
            raise RuntimeError("Outside the trial rotation envelope")
        reported = max(reported, row[8])
        current = [v / length for v in q]
        if previous is not None:
            alignment = abs(sum(x*y for x, y in zip(previous, current)))
            peak_arc = max(peak_arc, 2 * math.acos(min(1, alignment)) * TICK_RATE)
        previous = current
    if peak_arc > MAX_TURN:
        raise RuntimeError("Accepted orientation outside the trial rotation envelope")
    return reported, peak_arc


def initial_frames(viewer):
    initial = viewer["initial"]
    count = initial[3] if len(initial) == 4 else 0
    if not isinstance(count, int) or not 0 <= count < len(viewer["view"]):
        raise RuntimeError("Invalid initial hold length")
    return count


def playback(viewer):
    """Invert the replica's timestamp interpolation using received capture pairs."""
    if not viewer.get("initial"):
        raise RuntimeError("Missing initial pose for displayed motion")
    points = [viewer["initial"], *viewer["arrivals"]]
    terminal = viewer.get("terminal")
    correction = None
    if terminal:
        points.append(terminal)
    ticks, stamps = [], []
    for index, point in enumerate(points):
        tick, stamp = point[:2]
        if not isinstance(tick, int) or not isinstance(stamp, int) or min(tick, stamp) < 0:
            raise RuntimeError("Invalid motion timestamp")
        if terminal and index == len(points)-1 and stamp == stamps[-1] and tick >= ticks[-1]:
            # Never retroactively change a frame displayed before the final poll.
            correction = terminal
            continue
        if stamps and (stamp <= stamps[-1] or tick <= ticks[-1]):
            raise RuntimeError("Reordered motion timeline")
        ticks.append(tick)
        stamps.append(stamp)
    held = initial_frames(viewer)
    for index, row in enumerate(viewer["view"]):
        if index < held:
            # The held start is identical to tick zero on resume. Never
            # interpolate from its old wall clock across the epoch boundary.
            if ticks[0] or row[2] != row[11] or not 0 <= row[2] <= stamps[0] or row[3]:
                raise RuntimeError("Invalid initial hold presentation")
            yield 0, 0, 0., 0
            continue
        if correction and row[13] >= correction[2]:
            ticks[-1] = correction[0]
            correction = None
        shown = row[2]
        if not isinstance(shown, int) or not isinstance(row[11], int):
            raise RuntimeError("Invalid presentation timestamp")
        i = bisect_right(stamps, shown) - 1
        if i < 0 or shown > stamps[-1] or shown > row[11]:
            raise RuntimeError("Displayed pose outside captured history")
        latest = bisect_right(stamps, row[11]) - 1
        fraction = 0.
        right = i
        if shown > stamps[i]:
            if stamps[i+1] > row[11]:
                raise RuntimeError("Displayed pose before its right bracket")
            fraction = (shown - stamps[i]) / (stamps[i+1] - stamps[i])
            right += 1
        if stamps[latest] != row[11]:
            raise RuntimeError("Unknown latest capture")
        yield ticks[i], ticks[right], fraction, ticks[latest]


def displayed_ticks(viewer):
    result = []
    for left, right, fraction, _ in playback(viewer):
        tick = left + (right - left) * fraction
        if result and tick < result[-1]:
            raise RuntimeError("Displayed flight ran backwards")
        result.append(tick)
    return result


class SourceAges(NamedTuple):
    displayed_ms: float
    latest_ms: float
    frames: int
    missing_start: int
    missing_later: int

    @property
    def miss_rate(self):
        return (self.missing_start + self.missing_later) / self.frames


def source_ages(viewer, sender):
    """Map each bracket to accepted times on the shared monotonic clock."""
    # The scripted flight resumes from tick zero. Blend the endpoint clocks
    # by the replica's weight, without assuming a constant wall-time tick rate.
    times = [sender["resume"], *(row[0] for row in sender["truth"])]
    ages, latest_ages = [], []
    missing_start = missing_later = 0
    for row, (left, right, fraction, latest) in zip(viewer["view"], playback(viewer)):
        target = row[0] - viewer["delay"]
        if not times[1] <= target <= times[-1]:
            continue
        shown = times[left] + (times[right] - times[left]) * fraction
        ages.append((row[0] - shown) / 1000)
        latest_ages.append((row[0] - times[latest]) / 1000)
        if times[latest] < target:
            if latest == 0:
                missing_start += 1
            else:
                missing_later += 1
    return SourceAges(p95(ages), p95(latest_ages), len(ages), missing_start, missing_later)


def rotation_report(viewer, sender):
    """Report skipped simulation time even when the renderer keeps drawing."""
    speed, arc = rotation_rates(sender["truth"])
    ticks = displayed_ticks(viewer)
    if len(ticks) < 2 or ticks[-1] > len(sender["truth"]):
        raise RuntimeError("Incomplete displayed tick coverage")
    gaps = [b - a for a, b in zip(ticks, ticks[1:])]
    return dict(peak_body_rad_s=round(speed, 4), peak_arc_rad_s=round(arc, 4),
                max_display_step_ticks=round(max(gaps), 2),
                ambiguous_steps=sum(gap * MAX_TURN >= math.pi * TICK_RATE for gap in gaps))


def check_roll(viewer, sender, direction):
    """Require a complete signed turn and fresh visible inversion in the same pass."""
    truth = sender["truth"]
    stamps = [row[0] for row in truth]
    accepted = rolls(row[4:8] for row in truth)
    speed, _ = rotation_rates(truth)
    view = viewer["view"]
    shown = rolls(row[7:11] for row in view)
    pairs = [(i, bisect_right(stamps, row[0] - viewer["delay"]) - 1)
             for i, row in enumerate(view)
             if stamps[0] <= row[0] - viewer["delay"] <= stamps[-1]]
    peak = max(direction * angle for angle in accepted)
    if peak < math.tau or not pairs:
        raise RuntimeError(f"Incomplete local roll ({peak / math.tau:.3f} turns)")
    visible = [(i, j) for i, j in pairs if view[i][12] and not view[i][3]]
    # Render +Y is up. Require a bank beyond 120 degrees in both tracks.
    def inverted(q):
        x, _, z, _ = q
        return 1 - 2 * (x*x + z*z) < -.5

    displayed = max((direction * shown[i] for i, _ in visible), default=0)
    error = max(abs(shown[i] - accepted[j]) for i, j in pairs)
    if displayed < math.tau or error >= math.pi:
        raise RuntimeError(f"Lost roll ({displayed / math.tau:.3f} visible turns, "
                           f"{math.degrees(error):.1f} degrees peak error)")
    # Matching final attitudes can hide missing motion. Require each turn's
    # inversion and reject any gap long enough to conceal a half-turn.
    for turn in range(int(peak / math.tau)):
        middle = (turn + .5) * math.tau
        if not any(abs(direction * accepted[j] - middle) < math.pi/2
                   and inverted(truth[j][4:8]) and inverted(view[i][7:11]) for i, j in visible):
            raise RuntimeError(f"Missing visible inverted flight on turn {turn + 1}")
    ticks = displayed_ticks(viewer)
    if any(max(b - a, ticks[j] - ticks[i]) * MAX_TURN >= math.pi * TICK_RATE
           for (i, a), (j, b) in zip(visible, visible[1:])):
        raise RuntimeError("Unobserved turn between visible frames")
    return peak / math.tau, displayed / math.tau, speed


def check_taxi(viewer, sender):
    """Require real wheel contact and a visible roll after the shared spawn."""
    truth = sender["truth"]
    if len(truth) < 240:
        raise RuntimeError("Missing taxi")
    grounded = sum(row[9] >= 2 for row in truth) / len(truth)
    distance = math.dist(truth[0][1:4], truth[-1][1:4])
    peak = max(math.dist(a[1:4], b[1:4]) * 10 for a, b in zip(truth, truth[24:]))
    if grounded < .99 or distance < 6 or peak > 7 or any(abs(r[2] - truth[0][2]) > .12 for r in truth):
        raise RuntimeError(f"Invalid taxi ({distance:.2f} m, {peak:.2f} m/s, {grounded:.2%} on wheels)")
    visible = [row for row in viewer["view"] if row[12] and not row[3]
               and truth[0][0] <= row[0] - viewer["delay"] <= truth[-1][0]]
    if len(visible) < 30 or any(abs(row[5] - truth[0][2]) > .12 for row in visible):
        raise RuntimeError("Missing visible taxi on the runway")
    shown = math.dist(visible[0][4:7], visible[-1][4:7])
    if shown < 3 or math.dist(visible[-1][4:7], truth[-1][1:4]) > .5:
        raise RuntimeError("Incomplete visible taxi")
    return distance, shown, peak, grounded


def check_landing(viewer, sender):
    """Check a Club runway hop from the first unloaded wheel set to rollout."""
    truth = sender["truth"]
    ticks = [row[0] for row in truth]
    up = next((i for i, r in enumerate(truth) if not r[9]), None)
    if not up or max(r[2] for r in truth) - truth[0][2] < 1.5:
        raise RuntimeError("Missing takeoff")
    down = next((i for i in range(up, len(truth)) if truth[i][9]), None)
    if not down or down - up < 720 or len(truth) - down < 120 or any(r[9] < 2 for r in truth[-60:]):
        raise RuntimeError("Missing sustained flight or rollout")
    # Render x is east, -z is north. The stock strip is 100 by 12 m.
    if any(abs(r[1]) > 50 or abs(-r[3] - 15) > 6 for r in truth):
        raise RuntimeError("Left Club runway bounds")
    start, end = truth[down-24][1:4], truth[down][1:4]
    speed = math.dist(start, end) * 10
    sink = (start[1] - end[1]) * 10
    if not 9 <= speed <= 13 or not 0 < sink <= 1:
        raise RuntimeError(f"Expected slow touchdown ({speed:.2f} m/s, sink {sink:.2f} m/s)")
    # Require a continuous view from the last second through the first
    # half-second of rollout. Compare CG height with the actual delayed tick.
    first, last = ticks[down] - 1_000_000, ticks[down] + 500_000
    previous = first
    errors = []
    for row in viewer["view"]:
        target = row[0] - viewer["delay"]
        if not first <= target <= last:
            continue
        if row[3] or not row[12] or not 0 <= target - previous <= 100_000:
            raise RuntimeError("Lost view of touchdown")
        errors.append(abs(row[5] - truth[bisect_right(ticks, target)-1][2]))
        previous = target
    if last - previous > 100_000 or not errors or max(errors) > .10:
        raise RuntimeError("Missing or displaced runway contact")
    return down + 1, end[0], speed, sink, max(errors)


def check_crossing(viewer, sender):
    """Measure the simultaneous pass and the one seen against the local airplane."""
    local, peer = viewer["truth"], sender["truth"]
    own = [r[0] for r in local]
    other = [r[0] for r in peer]
    start = max(own[0], other[0])
    end = min(own[-1], other[-1])
    accepted, displayed = [], []
    # At either pilot's tick use both latest accepted positions. Otherwise
    # the measured minimum would depend on whose tick list we sampled.
    for now in sorted(set(own).union(other)):
        if start <= now <= end:
            aircraft = local[bisect_right(own, now)-1]
            remote = peer[bisect_right(other, now)-1]
            accepted.append((now, aircraft[1:4], remote[1:4]))
    for row in viewer["view"]:
        if start <= row[0] <= end and row[12] and not row[3]:
            aircraft = local[bisect_right(own, row[0])-1]
            displayed.append((row[0], aircraft[1:4], row[4:7]))

    def measure(path):
        if not path:
            raise RuntimeError("Missing crossing")
        times = [r[0] for r in path]
        separation = [math.dist(a, b) for _, a, b in path]
        # The shared start can be closer than the pass, even several
        # seconds later. Arm only after the airplanes have separated.
        apart = next((i for i, gap in enumerate(separation) if gap >= 9), None)
        if apart is None:
            raise RuntimeError("Never separated from common start")
        nearest = min(range(apart, len(path)), key=separation.__getitem__)
        now, a, b = path[nearest]
        left = bisect_right(times, now - 750_000) - 1
        right = bisect_right(times, now + 750_000)
        if (left < 0 or right >= len(path) or min(separation[left], separation[right]) < 9
                or any(not 0 <= times[i+1] - times[i] <= 100_000 for i in range(left, right))):
            raise RuntimeError("Missing continuous approach or separation")
        if not 2 <= separation[nearest] <= 10 or abs(a[1] - b[1]) < 1.5:
            raise RuntimeError("Missing close pass on separate vertical tracks")
        before = path[bisect_right(times, now - 150_000)-1]
        after = path[bisect_right(times, now + 150_000)]
        headings = []
        for index in (1, 2):
            dx, dz = (after[index][k] - before[index][k] for k in (0, 2))
            if math.hypot(dx, dz) < 3:
                raise RuntimeError("Stationary aircraft at crossing")
            headings.append(math.atan2(dz, dx))
        angle = abs(math.degrees(math.remainder(headings[1] - headings[0], math.tau)))
        if not 45 <= angle <= 135:
            raise RuntimeError("Not a transverse crossing")
        return now, separation[nearest], angle

    actual, seen = measure(accepted), measure(displayed)
    if any((r[3] or not r[12]) and abs(r[0] - seen[0]) <= 750_000 for r in viewer["view"]):
        raise RuntimeError("Hidden aircraft at crossing")
    if abs(seen[0] - actual[0]) > viewer["delay"] + 100_000:
        raise RuntimeError("Misplaced crossing in time")
    return actual[1], seen[1], actual[2], seen[2], (seen[0] - actual[0]) / 1000


def check_circuit(viewer, sender):
    """Require a full left orbit in both local truth and the visible replica."""
    truth = sender["truth"]
    start = truth[0][0] + 7_000_000  # Exclude the takeoff roll and climb into bank.
    end = truth[-1][0]
    if end - start < 20_000_000:
        raise RuntimeError("Missing sustained flight after departure")
    # Compute one horizontal center from the sender. The viewer must travel
    # around that same point. Render x is east and negative z is north.
    accepted = [(row[0], row[1], -row[3], row[2]) for row in truth if row[0] >= start]
    displayed = [(row[0] - viewer["delay"], row[4], -row[6], row[5]) for row in viewer["view"]
                 if start <= row[0] - viewer["delay"] <= end and row[12] and not row[3]]
    east, north = zip(*(row[1:3] for row in accepted))
    cx, cy = (min(east) + max(east)) / 2, (min(north) + max(north)) / 2
    if min(max(east) - min(east), max(north) - min(north)) < 60:
        raise RuntimeError("Circuit too small to cover the expected field")

    def turns(samples):
        angle, last, previous = 0, None, start
        for timestamp, x, y, height in samples:
            if not (0 <= timestamp - previous <= 500_000 and height >= truth[0][2] + 15
                    and 20 <= math.hypot(x - cx, y - cy) <= 80):
                raise RuntimeError("Missing continuous airborne circuit")
            current = math.atan2(y - cy, x - cx)
            if last is not None:
                angle += math.remainder(current - last, math.tau)
            last, previous = current, timestamp
        if end - previous > 500_000 or angle < math.tau:
            raise RuntimeError("Did not observe a complete left circuit")
        return angle / math.tau

    return turns(accepted), turns(displayed), len(displayed)


def check_burst(viewer, sender, start):
    """A 200 ms interruption must not hide traffic or require another admission."""
    rows = viewer["view"]
    before = [r for r in rows if start - 500_000 <= r[0] < start and not r[3] and r[12]]
    during = [r for r in rows if start <= r[0] <= start + 1_000_000]
    if not before or not during or any(not r[12] for r in during):
        raise RuntimeError("Lost sight of peer during short burst")
    # In-flight packets from before the cut may still arrive. Require two
    # distinct post-cut captures on the model, on the shared host clock.
    end = start + round(INTERRUPTIONS["burst"] * 1_000_000)
    stamps = [stamp for tick, stamp, _, _ in viewer["arrivals"] if sender["truth"][tick-1][0] >= end]
    after = [r for r in during if not r[3] and stamps and stamps[0] <= r[2] <= r[11]]
    if (not after or after[-1][2] <= after[0][2] or
            math.dist(after[-1][4:7], after[0][4:7]) < .5):
        raise RuntimeError("Missing movement after short burst")
    return (after[0][0] - start) / 1000


def check_outage(viewer, start):
    # Each row contains the displayed pose and latest capture, both in
    # relay time. Compare intervals only, using local time for the outage.
    rows = viewer["view"]
    before = [r for r in rows if start - 500_000 <= r[0] < start and not r[3] and r[12]]
    hidden = [r for r in rows if start + 900_000 <= r[0] <= start + 1_500_000
              and r[3] and not r[12] and r[1] - r[2] >= 1_000_000]
    if not before or not hidden:
        raise RuntimeError("Missing live-to-hidden transition")
    stamp = hidden[0][2]
    frozen = [r for r in rows if start <= r[0] <= hidden[-1][0] and r[3]]
    if (not any(r[12] for r in frozen) or any(r[2] != stamp or r[4:11] != hidden[0][4:11] for r in frozen)):
        raise RuntimeError("Missing frozen stale pose")
    resumed = [r for r in rows if hidden[-1][0] < r[0] <= start + 2_000_000
               and r[12] and not r[3] and r[2] > stamp and r[11] >= r[2]]
    if not resumed or math.dist(resumed[0][4:7], resumed[-1][4:7]) < 1:
        raise RuntimeError("No fresh movement after outage")
    return (hidden[0][0] - start) / 1000, (resumed[0][0] - start) / 1000


def pose_error(row, expected):
    a, b = row[7:11], expected[4:8]
    dot = abs(sum(x * y for x, y in zip(a, b))) / (math.hypot(*a) * math.hypot(*b))
    return math.dist(row[4:7], expected[1:4]), math.degrees(2 * math.acos(min(1., dot)))


def check_dive(viewer, sender):
    """Measure approach speed from accepted positions, then check the frozen model."""
    truth = sender["truth"]
    start, end = truth[-25][1:4], truth[-1][1:4]
    speed = math.dist(start, end) * 10
    sink = (start[1] - end[1]) * 10
    if speed < 25 or sink < 10 or truth[0][2] - end[1] < 25:
        raise RuntimeError(f"Incomplete high-speed dive ({speed:.2f} m/s, sink {sink:.2f} m/s)")
    return speed, sink, *check_terminal(viewer, sender, crash=True)


def check_terminal(viewer, sender, crash=False):
    """Require the last accepted tick on the delayed timeline before a new epoch."""
    truth = sender["truth"]
    tick, stamp, received = viewer["terminal"]
    if tick != len(truth) or tick < 240 or received < truth[-1][0]:
        raise RuntimeError("Wrong terminal tick or arrival")
    # A reliable hold may repeat the latest motion timestamp.
    seen = [row for row in viewer["view"] if row[11] == stamp and row[0] >= received]
    if not seen or seen[-1][0] - viewer["delay"] < truth[-1][0]:
        raise RuntimeError("Missing end of delayed flight")
    frozen = []
    for row in seen:
        if row[1] - viewer["delay"] < stamp:
            if row[2] >= stamp:
                raise RuntimeError("Final pose displayed ahead of delayed time")
        else:
            if row[2] != stamp or row[3] or (crash and not row[12]):
                raise RuntimeError("Missing frozen model")
            frozen.append(row)
    if not frozen or (crash and frozen[-1][0] - frozen[0][0] < 500_000):
        raise RuntimeError("Missing final pose or insufficient time on screen")
    distance, angle = pose_error(frozen[0], truth[-1])
    if distance > .002 or angle > .02 or any(row[4:11] != frozen[0][4:11] for row in frozen):
        raise RuntimeError("Remote final pose moved or disagreed with accepted tick")
    return distance, angle


def timing_sensitivity(rows, truth, ticks, delay, radius):
    """Worst per-frame errors over all accepted poses in each timing window."""
    distances, angles = [], []
    for row in rows:
        target = row[0] - delay
        if not ticks[0] <= target <= ticks[-1]:
            continue
        # A pose remains current up to the next accepted tick, so include
        # the tick immediately preceding the lower end of the window.
        first = max(0, bisect_right(ticks, target - radius) - 1)
        end = bisect_right(ticks, target + radius)
        position, attitude = zip(*(pose_error(row, truth[j]) for j in range(first, end)))
        distances.append(max(position))
        angles.append(max(attitude))
    return p95(distances), p95(angles)


def passing_radius(rows, truth, ticks, delay, failed_radius):
    """Largest whole microsecond radius below a known pose failure.

    Each wider window retains all previous candidates, so neither p95 can
    improve. Only diagnose a change in verdict. Never adjust the scored radius.
    """
    low, high = 0, failed_radius
    while high - low > 1:
        mid = (low + high) // 2
        distance, angle = timing_sensitivity(rows, truth, ticks, delay, mid)
        if distance <= .5 and angle <= 2:
            low = mid
        else:
            high = mid
    return low


def compare_unshifted(viewer, truth, ticks, radius):
    """Replay the same polls with no half-step adjustment, including initial holds."""
    view = viewer["view"]
    held = initial_frames(viewer)
    if not any(len(row) > 16 for row in view):
        return None  # Original captures did not include a comparison.
    if any(len(row) != 23 or not all(map(math.isfinite, row[16:]))
           or not .999 <= math.hypot(*row[19:23]) <= 1.001 for row in view[held:]):
        raise RuntimeError("Incomplete unshifted model comparison")
    previous = view[:held] + [row[:4] + row[16:23] for row in view[held:]]
    return (*timing_sensitivity(previous, truth, ticks, viewer["delay"], 0),
            *timing_sensitivity(previous, truth, ticks, viewer["delay"], radius))


def start_report(viewer, sender, subject, lines, mode=None):
    """Compare both ends with the first resume transaction on the same host."""
    stages = {}
    viewer_events = {}
    for line in lines:
        if line.startswith((f"START {3-subject} admitted ", f"START {3-subject} ready ")):
            _, _, stage, sequence, timestamp = line.split()
            if sequence != "1" or stage in viewer_events:
                raise RuntimeError("Unexpected viewer admission event")
            viewer_events[stage] = int(timestamp)
        if not line.startswith(f"START {subject} "):
            continue
        _, _, stage, sequence, timestamp = line.split()
        stages.setdefault(stage, []).append((int(sequence), int(timestamp)))
    start = sender["resume"]
    if any(len(stages.get(key, [])) != 1 for key in ("accepted", "applied")):
        raise RuntimeError("Missing first resume transaction")
    accepted, applied = stages["accepted"][0][1], stages["applied"][0][1]
    received = viewer["arrivals"][0][2]
    # The worker applies the reliable resume before accepting any movement.
    # Its receipt may take longer to reach the relay. Older traces recorded
    # only the receipt and used a relay that waited for it before sending.
    initial = viewer.get("initial", [])
    installed = initial[2] if len(initial) >= 3 else applied
    if not (0 < start <= accepted <= sender["confirmed_poll"]
            and accepted <= installed <= min(applied, received)):
        raise RuntimeError("Invalid first resume timing")
    incoming = stages.get("incoming", [])
    queued = stages.get("queued", [])
    arrivals = dict(incoming)
    earliest = accepted if len(initial) >= 3 else applied
    for seq, stamp in queued:
        if seq not in arrivals or arrivals[seq] < accepted or stamp < max(earliest, arrivals[seq]):
            raise RuntimeError("Motion queued before acceptance or arrival")
    first = viewer["first_sequence"]
    if first <= 10 and (first not in dict(queued) or received < dict(queued)[first]):
        raise RuntimeError("Unexpected first motion sequence")
    # If all nine initial updates went missing this bounded trace may be empty.
    def event(rows):
        return f"{rows[0][0]}@{rows[0][1]-start}" if rows else "none"

    report = dict(accepted_us=accepted-start, owner_poll_us=sender["confirmed_poll"]-start,
                  viewer_applied_us=applied-start, incoming=event(incoming), queued=event(queued),
                  received=f"{first}@{received-start}")
    if viewer_events or mode == "admission-loss":
        if (set(viewer_events) != {"admitted", "ready"}
                or not 0 < viewer_events["admitted"] <= viewer_events["ready"] <= (queued[0][1] if queued else received)):
            raise RuntimeError("Missing or late viewer admission receipt")
        # A packet count alone might reflect an unrelated ACK. With two
        # fixed 50 ms legs, the receipt cannot return before the cut ends
        # plus the return leg.
        if mode == "admission-loss" and subject == 1 and viewer_events["ready"] - viewer_events["admitted"] < 108000:
            raise RuntimeError("Admission receipt preceded the end of the uplink cut")
        report.update(viewer_admitted_us=viewer_events["admitted"]-start,
                      viewer_ready_us=viewer_events["ready"]-start)
    if len(initial) >= 3:
        report["viewer_installed_us"] = installed-start
    request = stages.get("request", [])
    recovered = stages.get("recovered", [])
    if request or recovered:
        proposals = request + recovered
        if len(proposals) != 1 or proposals[0][0] != 1 or not start <= proposals[0][1] <= accepted:
            raise RuntimeError("Invalid resume request timing")
        report.update(request_us=proposals[0][1]-start, recovered=bool(recovered))
        if "enqueued" in sender:
            if not start <= sender["enqueued"] <= proposals[0][1]:
                raise RuntimeError("Invalid resume enqueue timing")
            report["enqueued_us"] = sender["enqueued"] - start
    matches = stages.get("matched", [])
    if recovered or matches:
        if (not recovered or len(matches) != 1 or matches[0][0] != 1
                or matches[0][1] < accepted):
            raise RuntimeError("Missing or invalid ordered resume match")
        report["matched_us"] = matches[0][1] - start
    copies = stages.get("copy", [])
    if copies:
        if len(copies) != 1 or copies[0][0] != 1 or copies[0][1] < accepted:
            raise RuntimeError("Invalid resume copy")
        report["copy_queued_us"] = copies[0][1]-start
    if mode == "receipt-loss":
        if not (copies and incoming and copies[0][1] < incoming[0][1] < sender["confirmed_poll"]):
            raise RuntimeError("Missing movement ahead of ordered owner confirmation")
    if mode == "baseline-loss" and len(initial) < 3:
        raise RuntimeError("Missing baseline installation time")
    if mode == "request-loss" and not recovered:
        raise RuntimeError("No early resume accepted from a copy")
    if mode in ("request-loss", "receipt-loss") and received > start + viewer["delay"]:
        raise RuntimeError("First movement missed the playback deadline")
    return report


def timing_report(viewer, sender, relay_origin):
    """Only valid for the shared steady clock in the local two-hop trial."""
    truth = sender["truth"]
    stamps, path, queue = [], [], []
    previous = 0
    for tick, capture, received, poll in viewer["arrivals"]:
        if not previous < tick <= len(truth):
            raise RuntimeError("Missing or unordered source tick")
        actual = truth[tick-1][0]
        if not actual <= received <= poll:
            raise RuntimeError("Invalid arrival time")
        stamps.append(abs(actual - relay_origin - capture))
        path.append(received - actual)
        queue.append(poll - received)
        previous = tick
    offsets, draw, spread = [], [], []
    for row in viewer["view"]:
        presented, room, poll = row[0], row[1], row[13]
        if presented < poll:
            raise RuntimeError("Presentation before poll")
        offsets.append(abs(poll - relay_origin - room))
        draw.append(presented - poll)
        spread.append(row[14])
    if not stamps or not offsets:
        raise RuntimeError("Missing clock coverage")
    return dict(updates=len(path), max_stamp_error_us=max(stamps), max_poll_error_us=max(offsets),
                max_probe_spread_us=max(spread), p95_to_worker_us=p95(path),
                p95_worker_to_poll_us=p95(queue), p95_poll_to_model_us=p95(draw))


def clock_record(pilot):
    clock = pilot.get("clock")
    if "clock" not in pilot:
        return None  # Original v1 captures used probes only.
    if (not isinstance(clock, dict) or type(clock.get("utc")) is not bool
            or any(type(clock.get(k)) not in (int, float) or not 0 <= clock[k] <= 1_000_000
                   or int(clock[k]) != clock[k] for k in ("probe_radius_us", "slew_remaining_us"))):
        raise ValueError("Invalid Club clock evidence")
    result = dict(utc=clock["utc"], probe_radius_us=int(clock["probe_radius_us"]),
                  slew_remaining_us=int(clock["slew_remaining_us"]))
    if "stable_phase_us" in clock or "max_mapping_error_us" in clock:
        phase, error = clock.get("stable_phase_us"), clock.get("max_mapping_error_us")
        if (not result["utc"] or type(phase) is not int or not -1 <= phase < 60_000_000
                or type(error) is not int or not 0 <= error <= 30_000_000):
            raise ValueError("Invalid Club phase evidence")
        result.update(stable_phase_us=phase, max_mapping_error_us=error)
    return result


def common_phase(a, b):
    return a.get("stable_phase_us", -1) >= 0 and a["stable_phase_us"] == b.get("stable_phase_us")


def sensitivity_radius(viewer, sender, presentation_error, stamp_error):
    # Only the shared-host fixture can directly observe these errors. Include
    # the sender even when the viewer happens to have a perfect clock.
    observed = presentation_error + stamp_error
    a, b = clock_record(viewer), clock_record(sender)
    if (a is None) != (b is None) or (a and a["utc"] != b["utc"]):
        raise ValueError("Mismatched Club clock modes")
    if not a or not a["utc"]:
        return observed
    # Conditional sensitivity case, not a measurement of UTC accuracy.
    # A single fixed relay origin cancels when subtracting capture time
    # from presentation time. Keep both independent 1 ms client allowances
    # and 25 us per clock read (40 us bracket plus rounding margin).
    # Older or changing origins retain the two 2.5 ms pair allowances.
    base = 1025 if common_phase(a, b) else 2500
    presentation_lag = max(row[0] - row[13] for row in viewer["view"])
    display = max(presentation_error, base + max(a["slew_remaining_us"], a.get("max_mapping_error_us", 0))
                  + presentation_lag)
    capture = max(stamp_error, base + max(b["slew_remaining_us"], b.get("max_mapping_error_us", 0)) + 500)
    return display + capture


def grade(viewer, sender, pilot, relay_origin, mode, blackout, *, worst=None, number=1):
    # Both clients and the dedicated relay run on the same monotonic clock.
    # Compare with the last accepted tick at actual presentation time minus
    # the configured delay. Never infer wall time from a tick or packet time.
    truth = sender["truth"]
    ticks = [row[0] for row in truth]
    if len(ticks) < 240 or ticks != sorted(ticks):
        raise RuntimeError("Missing ordered truth")
    errors, angles, ages, offsets = [], [], [], []
    latest_ages = []
    true_roll = rolls(row[4:8] for row in truth)
    view = viewer["view"]
    held = initial_frames(viewer)
    late_start = view[0][0] > ticks[0] + viewer["delay"]
    shown_roll = rolls(row[7:11] for row in view)
    misses = holds = guarded = awaiting_resume = 0
    captures = []
    elapsed = stale_time = max_roll_error = 0
    for i, row in enumerate(view):
        now, estimate, shown, faded = row[:4]
        target = now - viewer["delay"]
        if not ticks[0] <= target <= ticks[-1]:
            continue
        index = bisect_right(ticks, target) - 1
        expected = truth[index]
        max_roll_error = max(max_roll_error, abs(shown_roll[i] - true_roll[index]))
        distance, angle = pose_error(row, expected)
        errors.append(distance)
        angles.append(angle)
        offsets.append(abs(now - relay_origin - estimate))
        ages.append((estimate - shown) / 1000)
        latest_ages.append((estimate - row[11]) / 1000)
        if i >= held and (not captures or row[11] != captures[-1]):
            captures.append(row[11])
        awaiting_resume += i < held
        # Count actual interpolation holds separately from the half-step
        # shift. Keep the original deadline for misses, ages and all errors.
        deadline = estimate - viewer["delay"]
        playhead = row[15] if i >= held and len(row) > 15 else deadline
        if not isinstance(playhead, int) or not 0 <= deadline - playhead <= round(500000 / TICK_RATE):
            raise RuntimeError("Invalid interpolation target")
        misses += i < held or row[11] < deadline
        holds += i < held or shown < playhead
        guarded += i >= held and shown < playhead <= row[11]
        if i + 1 < len(view):
            dt = min(view[i+1][0] - now, ticks[-1] - target)
            elapsed += dt
            if faded:
                stale_time += dt
    n = len(errors)
    if n < 30 or elapsed <= 0 or not all(map(math.isfinite, errors + angles + ages + true_roll + shown_roll)):
        raise RuntimeError("Missing motion coverage")
    gaps = [(b - a) / 1000 for a, b in zip(captures, captures[1:])]
    if not gaps or min(gaps) <= 0:
        raise RuntimeError("No advancing capture clock")
    timing = timing_report(viewer, sender, relay_origin)
    if awaiting_resume or late_start:
        print(f"MP-PUB departure viewer={pilot} awaiting_resume_frames={awaiting_resume} "
              f"missing_start_us={max(0, view[0][0] - ticks[0] - viewer['delay'])}")
    print(f"MP-PUB timing viewer={pilot}", *(f"{k}={v}" for k, v in timing.items()))
    rotation = rotation_report(viewer, sender)
    print(f"MP-PUB rotation viewer={pilot}", *(f"{k}={v}" for k, v in rotation.items()))
    source = source_ages(viewer, sender)
    print(f"MP-PUB source clock viewer={pilot} p95_age_ms={source.displayed_ms:.1f} "
          f"latest_p95_ms={source.latest_ms:.1f} bracket_miss={source.miss_rate:.2%} "
          f"missing_start={source.missing_start} missing_later={source.missing_later} frames={source.frames}")
    print(f"MP-PUB presented updates viewer={pilot} distinct_latest={len(captures)} "
          f"p95_gap_ms={p95(gaps):.1f} max_gap_ms={max(gaps):.1f} held_with_bracket={guarded/n:.2%}")
    print(f"MP-PUB delayed truth viewer={pilot} ticks={len(ticks)} frames={n} delay_us={viewer['delay']} "
          f"p95_m={p95(errors):.3f} p95_deg={p95(angles):.3f} p95_age_ms={p95(ages):.1f} "
          f"latest_p95_ms={p95(latest_ages):.1f} max_clock_error_ms={max(offsets)/1000:.1f} "
          f"bracket_miss={misses/n:.2%} held={holds/n:.2%} stale={stale_time/elapsed:.2%} "
          f"max_unwrapped_roll_error_deg={math.degrees(max_roll_error):.2f}")
    radius = sensitivity_radius(viewer, sender, max(offsets), timing["max_stamp_error_us"])
    clock = clock_record(viewer)
    if clock:
        print(f"MP-PUB clock viewer={pilot} mode={'utc' if clock['utc'] else 'probes'} "
              f"max_probe_radius_us={clock['probe_radius_us']} max_slew_us={clock['slew_remaining_us']}")
        if "stable_phase_us" in clock:
            print(f"MP-PUB reference viewer={pilot} common={common_phase(clock, clock_record(sender))} "
                  f"max_mapping_error_us={clock['max_mapping_error_us']}")
    distance, angle = timing_sensitivity(view, truth, ticks, viewer["delay"], radius)
    if worst is not None:
        # A maximum for each metric retains the viewer and flight that set
        # it. Never average away a short landing or the first missed resume.
        metrics = dict(age_ms=max(source.displayed_ms, source.latest_ms, p95(ages), p95(latest_ages)),
                       missing_pct=100*max(source.miss_rate, misses/n), stale_pct=100*stale_time/elapsed,
                       position_m=distance, attitude_deg=angle, radius_us=radius)
        for key, value in metrics.items():
            if key not in worst or value > worst[key][0]:
                worst[key] = value, number, pilot
    print(f"MP-PUB timing sensitivity viewer={pilot} radius_us={radius} "
          f"worst_p95_m={distance:.3f} worst_p95_deg={angle:.3f}")
    if mode in ROLLS:
        previous = compare_unshifted(viewer, truth, ticks, radius)
        if previous:
            print(f"MP-PUB unshifted viewer={pilot} p95_m={previous[0]:.3f} p95_deg={previous[1]:.3f} "
                  f"worst_p95_m={previous[2]:.3f} worst_p95_deg={previous[3]:.3f}")
    if mode == "burst":
        resumed = check_burst(viewer, sender, blackout)
        print(f"MP-PUB burst viewer={pilot} moving_ms={resumed:.1f} "
              "full trace includes the intentional interruption")
    elif mode == "outage":
        hidden, resumed = check_outage(viewer, blackout)
        print(f"MP-PUB outage viewer={pilot} hidden_ms={hidden:.1f} moving_ms={resumed:.1f} "
              "full trace includes the intentional interruption")
    elif (p95(errors) > .5 or p95(angles) > 2 or p95(ages) > 300 or p95(latest_ages) > 300
            or source.displayed_ms > 300 or source.latest_ms > 300 or source.miss_rate >= .01
            or misses/n >= .01 or stale_time/elapsed >= .01 or max_roll_error >= math.pi
            or late_start or rotation["ambiguous_steps"]):
        print(f"MP-PUB Q5 threshold missed viewer={pilot}")
        return False
    elif distance > .5 or angle > 2:
        limit = passing_radius(view, truth, ticks, viewer["delay"], radius)
        print(f"MP-PUB Q5 pose verdict sensitive to observed clock error "
              f"viewer={pilot} max_passing_radius_us={limit} required_reduction_us={radius-limit}")
        return False
    return mode not in INTERRUPTIONS


TRACE_FORMAT = "openrc-club-motion-v1"
MODES = ("impaired", "circuit", "crossing", *ROLLS, "dive", "taxi", "landing",
         "asymmetric", "duplicates", *INTERRUPTIONS)


def capture(mode, directory, number=None):
    # Keep only scripted measurements. The runner also holds private keys,
    # endpoint files, session logs and executable code in this directory.
    fields = ("truth", "view", "arrivals", "initial", "terminal", "delay", "resume",
              "confirmed_poll", "first_sequence")
    pilots = []
    for i in (1, 2):
        name = "motion.json" if number is None else f"motion-{number}.json"
        raw = json.loads((directory / f"pilot{i}" / name).read_bytes())
        pilot = {key: raw[key] for key in fields}
        if number is not None:
            pilot["epoch"] = raw["epoch"]
        if "enqueued" in raw and number in (None, 1):
            pilot["enqueued"] = raw["enqueued"]
        if "clock" in raw:
            pilot["clock"] = clock_record(raw)
        pilots.append(pilot)
    lines = (directory / "relay.log").read_text().splitlines()
    origin = int(next(line.split()[1] for line in lines if line.startswith("ORIGIN ")))
    events = [line for line in lines if line.startswith("START ")] if number in (None, 1) else []
    blackout = int((directory / "outage-start").read_text()) if mode in INTERRUPTIONS else None
    return dict(format=TRACE_FORMAT, mode=mode, origin=origin, relay=events, blackout=blackout, pilots=pilots)


def save_motion(trace, directory):
    encoded = json.dumps(trace, separators=(",", ":"), allow_nan=False)
    with tempfile.NamedTemporaryFile(mode="w", dir=directory, prefix="mp-motion-", suffix=".json",
                                     delete=False, encoding="utf-8") as out:
        out.write(encoded)
        return Path(out.name)


def report(trace, *, number=1, worst=None):
    if trace["format"] != TRACE_FORMAT or trace["mode"] not in MODES or len(trace["pilots"]) != 2:
        raise ValueError("Expected a two-pilot Club motion capture")
    mode, origin, relay, pilots = trace["mode"], trace["origin"], trace["relay"], trace["pilots"]
    if (mode in INTERRUPTIONS) != (trace["blackout"] is not None):
        raise ValueError("Inconsistent outage record")
    within_limits = True
    for i in range(2):
        # The relay's START trace is intentionally limited to epoch 2.
        if number == 1:
            start = start_report(pilots[i], pilots[1-i], 2-i, relay, mode)
            print(f"MP-PUB resume viewer={i+1}", *(f"{k}={v}" for k, v in start.items()))
        if not grade(pilots[i], pilots[1-i], i + 1, origin, mode, trace["blackout"], worst=worst, number=number):
            within_limits = False
        if mode == "dive":
            speed, sink, distance, angle = check_dive(pilots[i], pilots[1-i])
            print(f"MP-PUB impact viewer={i+1} approach_m_s={speed:.2f} sink_m_s={sink:.2f} "
                  f"frozen_error_m={distance:.6f} frozen_error_deg={angle:.5f}")
        else:
            distance, angle = check_terminal(pilots[i], pilots[1-i])
            print(f"MP-PUB hold viewer={i+1} frozen_error_m={distance:.6f} frozen_error_deg={angle:.5f}")
        if mode == "taxi":
            flown, shown, speed, grounded = check_taxi(pilots[i], pilots[1-i])
            print(f"MP-PUB taxi viewer={i+1} accepted_m={flown:.3f} visible_m={shown:.3f} "
                  f"peak_m_s={speed:.3f} grounded={grounded:.2%}")
        if mode == "landing":
            tick, east, speed, sink, error = check_landing(pilots[i], pilots[1-i])
            print(f"MP-PUB landing viewer={i+1} tick={tick} east_m={east:.3f} "
                  f"speed_m_s={speed:.3f} sink_m_s={sink:.3f} peak_height_error_m={error:.4f}")
        if mode == "crossing":
            gap, shown, angle, observed, shift = check_crossing(pilots[i], pilots[1-i])
            print(f"MP-PUB crossing viewer={i+1} actual_m={gap:.3f} visible_m={shown:.3f} "
                  f"actual_deg={angle:.1f} visible_deg={observed:.1f} shift_ms={shift:.1f}")
        if mode in ROLLS:
            flown, shown, speed = check_roll(pilots[i], pilots[1-i], -1 if i == 0 else 1)
            print(f"MP-PUB roll viewer={i+1} accepted_turns={flown:.3f} "
                  f"visible_turns={shown:.3f} max_angular_speed_rad_s={speed:.3f}")
        if mode == "circuit":
            flown, shown, frames = check_circuit(pilots[i], pilots[1-i])
            print(f"MP-PUB circuit viewer={i+1} accepted_turns={flown:.3f} "
                  f"visible_turns={shown:.3f} visible_frames={frames}")
    return within_limits


SERIES_FORMAT = "openrc-club-series-v1"
REPEATABLE = ("impaired", "circuit", "crossing", "roll", "taxi", "landing", "dive", "duplicates", "asymmetric")


def series(mode, count, directory, *, regrade=False, save=None):
    """Read one paired flight at a time. Every pilot and pass must qualify."""
    if mode not in REPEATABLE or type(count) is not int or not 2 <= count <= 1200:
        raise ValueError("Expected a repeatable maneuver and 2 to 1200 passes")
    if save:
        # Save all flights before grading, even when a hard maneuver check
        # such as a missing inverted turn stops the first pass.
        output = Path(tempfile.mkdtemp(prefix="mp-series-", dir=save))
        for number in range(1, count+1):
            trace = capture(mode, directory, number)
            (output / f"pass-{number}.json").write_text(json.dumps(trace, separators=(",", ":"), allow_nan=False))
        (output / "series.json").write_text(json.dumps(dict(format=SERIES_FORMAT, mode=mode, count=count)))
        print("MP-PUB saved series", output, flush=True)
        directory, regrade = output, True
    origin = first = previous = None
    active = [0, 0]
    failed = []
    worst = {}
    for number in range(1, count+1):
        name = f"pass-{number}.json"
        trace = (json.loads((directory / name).read_bytes()) if regrade
                 else capture(mode, directory, number))
        if number == 1:
            origin = trace["origin"]
            first = min(p["resume"] for p in trace["pilots"])
            previous = origin
        if trace["origin"] != origin or trace["mode"] != mode or len(trace["pilots"]) != 2:
            raise ValueError("Changed room, maneuver or pilot count")
        for i, pilot in enumerate(trace["pilots"]):
            start = pilot["resume"]
            ticks = pilot["truth"]
            if (pilot["epoch"] != 2 * number or not ticks or not previous < start <= ticks[0][0]
                    or not start <= pilot["confirmed_poll"] <= ticks[-1][0]
                    or pilot["initial"][0] != 0):
                raise ValueError(f"Invalid or overlapping pass {number} pilot {i+1}")
            active[i] += ticks[-1][0] - start
        previous = max(p["view"][-1][0] for p in trace["pilots"])
        print(f"MP-PUB pass={number} epoch={number*2} maneuver={mode}")
        if not report(trace, number=number, worst=worst):
            failed.append(number)
    for key, (value, number, pilot) in worst.items():
        print(f"MP-PUB worst maneuver={mode} pass={number} viewer={pilot} {key}={value:.4f}")
    print(f"MP-PUB series passes={count} span_s={(previous-first)/1e6:.3f} "
          f"active_s={active[0]/1e6:.3f},{active[1]/1e6:.3f} failed={failed}")
    return not failed


def regrade(path):
    if not path.is_dir():
        return report(json.loads(path.read_bytes()))
    meta = json.loads((path / "series.json").read_bytes())
    if meta["format"] != SERIES_FORMAT or len(list(path.glob("pass-*.json"))) != meta["count"]:
        raise ValueError("Expected a Club series")
    return series(meta["mode"], meta["count"], path, regrade=True)


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "bridge" and sys.argv[3] in MODES:
        bridge(int(sys.argv[2]), sys.argv[3])
    elif len(sys.argv) in (4, 5) and sys.argv[1] == "series":
        series(sys.argv[2], int(sys.argv[3]), Path.cwd(), save=sys.argv[4] if len(sys.argv) == 5 else None)
    elif len(sys.argv) in (3, 4) and sys.argv[1] == "grade" and sys.argv[2] in MODES:
        trace = capture(sys.argv[2], Path.cwd())
        if len(sys.argv) == 4:
            print("MP-PUB saved motion", save_motion(trace, sys.argv[3]))
        report(trace)
    elif sys.argv[1:2] == ["regrade"] and len(sys.argv) >= 3 and sys.argv[3:] in ([], ["--strict"]):
        within_limits = regrade(Path(sys.argv[2]))
        if not within_limits and sys.argv[3:]:
            raise SystemExit("Motion thresholds missed, uncertain or inapplicable to an interruption.")
    else:
        raise SystemExit("Use regrade FILE [--strict] to inspect a local scripted motion capture.")
