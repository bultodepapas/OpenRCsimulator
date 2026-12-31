"""Validate capture-free VR spotting trials from both desktop simulators."""

import json
import math
import re
from statistics import median


ORDER = ["off", "visible", "hidden", "hidden", "visible", "off"]


def timing_summary(text):
    """Pool the two 90-frame blocks per mode. Preserve counters from both blocks."""
    line, = re.findall(r"^VR_PROBE timing (.+)$", text, re.M)
    blocks = json.loads(line)
    if (not isinstance(blocks, list) or any(not isinstance(b, dict) for b in blocks)
            or [b.get("mode") for b in blocks] != ORDER):
        raise ValueError("Unexpected spotter timing order")
    for block in blocks:
        frames = block.get("frame_us")
        if (not isinstance(frames, list) or len(frames) != 90
                or any(type(n) is not int or n <= 0 for n in [*frames, block.get("draws"), block.get("primitives")])):
            raise ValueError("Invalid spotter frame intervals or rendering counters")
    summary = {}
    for mode in dict.fromkeys(ORDER):
        pair = [block for block in blocks if block["mode"] == mode]
        frames = sorted(n for block in pair for n in block["frame_us"])
        summary[mode] = dict(count=len(frames), median_us=median(frames),
                             p95_us=frames[math.ceil(0.95 * len(frames)) - 1],
                             draws=[block["draws"] for block in pair],
                             primitives=[block["primitives"] for block in pair])
    if any(on <= off for on, off in zip(summary["visible"]["draws"], summary["off"]["draws"])):
        raise ValueError("Expected more draw calls with the screen visible")
    return summary
