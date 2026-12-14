"""Verify pixel-aligned runway shadows on real accepted poses and recovery."""
import os
import re
import subprocess
import sys

import damage
import runway
from flight import direct_draws, require


def main():
    producer, host, source, device, direct, *options = sys.argv[1:]
    require(options in ([], ["low"]), "unknown light")
    low = bool(options)
    mode = "flight-low" if low else "flight-contact"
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
        ticks = [row.split()[5] for row in frames]
        withdrawn = [i for i, row in enumerate(frames, 1) if row.startswith("STIKH")]
        require(text.count("roster=withdrawn") == len(withdrawn), "lost terminal withdrawal")
        stage = "rendered" if fast else "verified"
        require(re.findall(stage + r"=.* tick=(\d+)", text) == ticks, "lost contact pose")
        if fast:
            direct_draws(text.splitlines(), [row.startswith("STIKR1") for row in frames], ground=True, withdrawn=withdrawn)
        else:
            if low:
                require(text.count("sun_x=0.996195 ") == len(ticks)-len(withdrawn), "wrong grazing light")
            comparisons = re.findall(r"tile_reference_errors=(\d+).* ground_errors=(\d+)", text)
            require(len(comparisons) == len(ticks)-len(withdrawn) and all(int(a) > 2*int(b) for a, b in comparisons),
                    "no measured ground improvement")
        return text

    frames = damage.approach(producer)
    checked = render(mode, frames)
    fast = render(mode, frames, True)
    for text in (checked, fast):
        require("tick=4708 strike=4708" in text and "held=gear_limit" in text, "lost contact strike")
    lowered = frames[3].split()
    lowered[9] = str(float(lowered[9]) + .035)
    render(mode, [frames[0], frames[1], " ".join(lowered) + "\n"])
    for heading in ("east", "west"):
        rows = runway.approach(producer, heading)
        selected = (0, 4550, 4707, 4720, 5400)
        render(mode+"-north", list(rows.values()) if low else [rows[i] for i in selected])
        if low:
            render(mode+"-north", [rows[i] for i in (0, 5401, 6186, 6187)], True)


if __name__ == "__main__":
    main()
