"""Bind keyboard dispatch and producer events to the displayed subset of a sealed flight."""
import math
import re

from flight import require
from incidents import outcomes
from window_resume import presentation_times


def source_times(text, poses):
    history = outcomes(text)
    commits = [r for r in history if r[4] == "commit"]
    commands = [bytes.fromhex(r[-1]).decode("ascii") for r in history if r[3] == "command"]
    dispatch = re.findall(r"^pilot_input=(\d+) dispatch_ns=(\d+) command=(.+)$", text, re.M)
    require(commands and [f"{i} {cmd}" for i, _, cmd in dispatch] == commands and
            all(int(i) == n and int(ns) > 0 for n, (i, ns, _) in enumerate(dispatch, 1)) and
            all(int(a[1]) <= int(b[1]) for a, b in zip(dispatch, dispatch[1:])), "changed key dispatch")
    endpoints, inputs, visual = {}, {}, {}
    previous = 0
    strike = None
    current = None
    for line in text.splitlines():
        if not line.startswith(("input_ns ", "endpoint_ns ", "visual_ns ")):
            continue
        tag, *key, start, end = line.split()
        request = int(key[0])
        start, end = int(start), int(end)
        # The step bracket starts before owner.step invokes its synchronous
        # strike callback. Only this next step can contain the strike time.
        if strike and tag == "endpoint_ns" and key[:3] == strike[0] and int(key[4]) == strike[1]+1:
            require(0 < strike[2] <= start <= previous <= end, "step did not enclose strike")
        else:
            require(0 < start <= end and start >= previous, "regressed source clock")
        strike = None
        prior = previous
        previous = end
        if tag == "input_ns":
            require(request == len(inputs)+1 and request <= len(dispatch) and
                    key[1:] == current and int(dispatch[request-1][1]) <= start == end, "late or wrong dispatch")
            inputs[request] = start
        elif tag == "endpoint_ns":
            require(len(endpoints) < len(commits), "surplus endpoint")
            row = commits[len(endpoints)]
            require(key == row[2:3]+row[6:10] and
                    int(key[3]) == len(endpoints)+1 and (request in inputs or request == 0), "wrong endpoint")
            if row[3] == "strike":
                require(start == end, "invalid strike instant")
                strike = (key[:3], int(key[4]), prior)
            current = key[1:]
            endpoints[int(key[3])] = (start, end)
        else:
            require(len(key) == 6 and key[1:5] == current and request in inputs and start == end
                    and tuple(key) not in visual, "stale wreck publication")
            visual[tuple(key)] = end
    require(len(commits) == len(endpoints) and len(inputs) == len(commands), "missing producer times")
    publications = []
    for pose in poses:
        header, request, run, branch, operation, tick, *rest = pose.split()
        key = (request, run, branch, operation, tick)
        edit, frame = "", None
        begin, end = endpoints[int(operation)]
        if header.startswith("STIKV"):
            kind, _, edit = rest[0].partition(":")
            frame = kind[1:]
            stamp = visual.pop((*key, frame), None)
            require(stamp is not None and stamp >= end, "missing wreck time")
            begin = end = stamp
        elif header.startswith("STIKD"):
            frame = "0"
        elif header == "STIKR2":
            edit = rest[0]
        end = max(end, inputs[int(request)] if request != "0" else 0)
        view = {"": None, "w": "wide", "h": "high", "b": "wide-high"}[edit]
        publications.append(((*key, frame, view), begin, end))
    require(not visual, "extra visual records")
    return publications, [int(row[1]) for row in dispatch]


def join(text, poses, bounds=None):
    require("incomplete pilot telemetry" not in text and "FAIL " not in text, "failed flight")
    source, dispatch = source_times(text, poses)
    lines = [line for line in text.splitlines() if line.startswith(("pilot_frame=", "submitted=", "rendered="))]
    rows = [dict(word.split("=") for word in line.split()) for line in lines]
    count = len(rows)//3
    require(count > 1 and len(rows) == 3*count, "incomplete viewer times")
    if bounds is not None:
        require(len(bounds) >= 3 and all(a <= b for a, b in bounds), "missing display calibration")
        low, high = min(a for a, _ in bounds), max(b for _, b in bounds)
        require(high-low <= 100_000, "uncertain display calibration")
        times = presentation_times(text, count)
    else:
        require("presented=" not in text and f"PASS {count} submissions, presentation queued, display unmeasured"
                in text, "unexpected presentation path")
    available = iter(source)
    last = 0
    results = []
    for n, (timing, submission, frame) in enumerate(zip(rows[::3], rows[1::3], rows[2::3]), 1):
        require(timing.get("pilot_frame") == submission.get("submitted") == frame.get("rendered") == str(n),
                "reordered frame receipt")
        key = tuple(frame.get(k) for k in ("input", "run", "branch", "operation", "tick", "visual_frame", "view_edit"))
        for identity, begin, end in available:
            if identity == key:
                break
        else:
            raise ValueError(f"unmatched publication at submission {n}")
        ready, done = int(timing["ready_ns"]), int(timing["receipt_ns"])
        require(max(last, end) <= ready <= done and (n != 1 or key == source[0][0]), "causally invalid frame")
        last = done
        if bounds is not None:
            shown = times[n-1]*1e9
            require(math.floor(shown)+low >= ready, "display before pose")
            last = max(last, math.ceil(shown)+high)
        results.append((key, begin, ready, done))
    require(results[-1][0] == source[-1][0], "missing last publication")
    first = {}
    for n, (key, _, _, done) in enumerate(results):
        request = int(key[0])
        if request:
            upper = done if bounds is None else math.ceil(times[n]*1e9)+high
            first.setdefault(request, upper-dispatch[request-1])
    require(first, "no command reached viewer")
    return results, first


def window_events(text):
    """Bind window callbacks to dispatch, keeping automatic pauses separate."""
    dispatch = re.findall(r"^pilot_input=(\d+) dispatch_ns=(\d+) command=(.+)$", text, re.M)
    pattern = r"window_key=(\d+) down=([01]) event_ns=(\d+) first_input=(\d+) last_input=(\d+)"
    events = {}
    previous = mask = 0
    actions = {8: ["resume", "keys 0"], 9: ["pause"], 10: ["reset"], 12: ["redraw"],
               13: ["redraw wide"], 14: ["redraw high"], 15: ["redraw wide-high"],
               16: ["save"], 17: ["restore"]}
    for line in text.splitlines():
        if not line.startswith("window_key="):
            continue
        record = re.fullmatch(pattern, line)
        require(record is not None, "malformed window event")
        key, down, when, start, end = map(int, record.groups())
        require(previous < start <= end <= len(dispatch) and
                0 < when <= int(dispatch[start-1][1]) and
                (start == 1 or when >= int(dispatch[start-2][1])), "invalid event order")
        if key < 8:
            bit = 1 << key
            require(bool(mask & bit) != bool(down), "repeated key edge")
            mask ^= bit
            expected = ["keys "+str(mask)]
        else:
            require(down and key in actions, "unexpected command key")
            if key in (8, 9, 10, 17):
                mask = 0
            expected = actions[key]
        require([cmd for _, _, cmd in dispatch[start-1:end]] == expected, "wrong event commands")
        for request in range(start, end+1):
            events[request] = (key, down, when)
        previous = end
    require(events and all(int(i) in events or cmd == "pause" for i, _, cmd in dispatch),
            "missing window event")
    return events
