"""Verify pixel-aligned runway shadows on real accepted poses and recovery."""
import os
import re
import subprocess
import sys

import damage
import runway
from flight import require


def main():
    producer, host, source, device, direct = sys.argv[1:]
    env = os.environ.copy()
    if device == "metal":
        env["MTL_DEBUG_LAYER"] = "1"

    def render(mode, frames, fast=False):
        command = [host, source, mode] + ([direct] if fast else [])
        result = subprocess.run(command, input="".join(frames), env=env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
        text = result.stdout
        print(text)
        require(result.returncode == 0 and
                not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", text),
                "invalid contact draw")
        if device == "metal":
            require("Metal API Validation Enabled" in text, "no Metal validation")
        ticks = [row.split()[5] for row in frames if not row.startswith("STIKH")]
        stage = "rendered" if fast else "verified"
        require(re.findall(stage + r"=.* tick=(\d+)", text) == ticks, "lost contact pose")
        if fast:
            require(text.count("ground_draws=5 caster_draws=5 eye_draws=6 color_targets=1 readback_bytes=0")
                    == len(ticks), "wrong contact pass count")
        else:
            comparisons = re.findall(r"tile_reference_errors=(\d+).* ground_errors=(\d+)", text)
            require(len(comparisons) == len(ticks) and all(int(a) > 2*int(b) for a, b in comparisons),
                    "no measured ground improvement")
        return text

    frames = damage.approach(producer)
    checked = render("flight-contact", frames)
    fast = render("flight-contact", frames, True)
    for text in (checked, fast):
        require("tick=4708 strike=4708" in text and "held=gear_limit" in text, "lost contact strike")
    lowered = frames[3].split()
    lowered[9] = str(float(lowered[9]) + .035)
    render("flight-contact", [frames[0], frames[1], " ".join(lowered) + "\n"])
    for heading in ("east", "west"):
        rows = runway.approach(producer, heading)
        render("flight-contact-north", [rows[i] for i in (0, 4550, 4707, 4720, 5400)])


if __name__ == "__main__":
    main()
