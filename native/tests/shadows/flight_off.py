"""Match camera coverage and accepted IDs with both shadow maps absent."""
import os
import re
import subprocess
import sys

from damage import approach
from flight import direct_draws, require


def main():
    producer, host, source, device, direct = sys.argv[1:]
    env = os.environ.copy()
    if device == "metal":
        env["MTL_DEBUG_LAYER"] = "1"

    def render(mode, frames, fast=False):
        result = subprocess.run([host, source, mode]+([direct] if fast else []), input="".join(frames),
                                env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=40)
        text = result.stdout
        print(text)
        require(result.returncode == 0 and f"PASS {len(frames)} submissions" in text and
                not re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", text),
                "invalid flight run")
        if device == "metal":
            require("Metal API Validation Enabled" in text, "no Metal validation")
        disabled = mode.startswith("flight-off")
        require(("shadow_maps=0 shadow_bytes=0 camera_depth=D32F" in text) == disabled, "wrong shadow targets")
        ids = re.findall(r"^(?:verified|rendered)=\d+ (.+)$", text, re.M)
        require(len(ids) == len(frames), "missing frame")
        if fast:
            direct_draws(text.splitlines(), [line.startswith("STIKR1") for line in frames], shadows=False)
            return ids
        draws = re.findall(r"^submitted=.* world_draws=(\d+).* eye_px=(\d+) shadow_px=(\d+)", text, re.M)
        require(len(draws) == len(frames) and all(int(eye) > 1000 and
                (int(count) == int(shadow) == 0 if disabled else int(count) == 5 and int(shadow) > 1000)
                for count, eye, shadow in draws), "wrong caster counts or coverage")
        return ids, [eye for _, eye, _ in draws]

    poses = approach(producer)
    cases = [("", [poses[i] for i in (0, 1, 2, 7, 8, 9)])]
    for direction in ("east", "west"):
        run = subprocess.run([producer, "--final-"+direction, "--view"], input="1 step 0 0 0 0.2\n",
                             capture_output=True, text=True, check=True, timeout=10)
        cases.append(("-north", run.stdout.splitlines(True)))
    for suffix, rows in cases:
        lit = render("flight"+suffix, rows)
        clear = render("flight-off"+suffix, rows)
        require(lit == clear and render("flight-off"+suffix, rows, True) == clear[0],
                "camera coverage or flight state changed")
    print("PASS flight without shadow maps")


if __name__ == "__main__":
    main()
