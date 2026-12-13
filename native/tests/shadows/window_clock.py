"""Match a short clocked motion run to the original accepted endpoints."""
import ctypes
import math
import time

from flight import require


def now():
    return time.clock_gettime_ns(time.CLOCK_MONOTONIC)


def calibrate():
    # Bracket the Core Animation host clock with the producer's POSIX clock.
    # Retain the tightest bracket at each calibration site.
    host = ctypes.CDLL("/System/Library/Frameworks/QuartzCore.framework/QuartzCore").CACurrentMediaTime
    host.restype = ctypes.c_double
    resolution = max(1000, math.ceil(1e9*time.clock_getres(time.CLOCK_MONOTONIC)))

    def pair():
        before = now()
        displayed = host()*1e9
        after = now()
        require(math.isfinite(displayed) and displayed > 0 and after >= before, "invalid host clock")
        return before-math.ceil(displayed)-resolution, after-math.floor(displayed)+resolution
    return min((pair() for _ in range(9)), key=lambda p: p[1]-p[0])


def join(lines, poses, times, bounds, sent):
    require(len(bounds) >= 3, "missing clock brackets")
    low = min(p[0] for p in bounds)
    high = max(p[1] for p in bounds)
    require(all(a <= b for a, b in bounds) and high-low <= 100_000,
            "uncertain host clock")
    endpoints = {}
    inputs = {}
    last = 0
    for line in lines:
        kind, *values = line.split()
        request, run, branch, operation, tick, earliest, stamp = map(int, values)
        require(stamp >= earliest >= last and earliest > 0, "regressed source clock")
        last = stamp
        key = (run, branch, operation, tick)
        if kind == "input_ns":
            require(request == len(inputs)+1 and earliest == stamp, "missing or duplicate input")
            inputs[request] = (key, stamp)
        else:
            require(kind == "endpoint_ns" and operation == len(endpoints)+1 and
                    key not in endpoints, "missing or duplicate endpoint")
            require(request == 0 or request in inputs, "pose preceded command")
            endpoints[key] = (request, stamp, earliest)
    ticks = poses[-3][-1]
    held = (1,1,ticks+1,ticks)
    require(len(endpoints) == ticks+2 and len(inputs) == 4 and
            [key for key, _ in inputs.values()] == [(1,1,1,0),held,held,held],
            "wrong command boundaries")
    for tick in range(ticks+1):
        require(endpoints[(1,1,tick+1,tick)][0] == int(tick != 0), "wrong motion source")
    require(endpoints[(1,1,1,0)][1] <= sent <= inputs[1][1] and
            endpoints[held][1] <= inputs[2][1] <= inputs[3][1], "invalid command time")

    # A redraw has a newer request ID, but still uses the previous endpoint.
    ages = []
    require(len(poses) == len(times), "missing display time")
    for pose, shown in zip(poses, times):
        request, *key = pose
        source, stamp, begin = endpoints[tuple(key)]
        require(source == (1 if request == 3 else request), "wrong display source")
        earliest = math.floor(shown*1e9)+low
        require(earliest >= stamp and (not request or earliest >= inputs[request][1]),
                "display preceded endpoint or command")
        ages.append((math.ceil(shown*1e9)+high-begin)/1e6)
    motion = sorted(ages[1:-2])
    first = math.ceil(times[1]*1e9)+high
    require(math.ceil(times[0]*1e9)+high <= sent, "command before initial display")
    return dict(samples=len(motion), clock_span_ns=high-low,
                step_span_max_ms=max(end-begin for _,end,begin in endpoints.values())/1e6,
                age_p95_ms=motion[math.ceil(.95*len(motion))-1], age_max_ms=motion[-1],
                redraw_age_ms=ages[-2], write_to_display_ms=(first-sent)/1e6,
                sampled_to_display_ms=(first-inputs[1][1])/1e6)
