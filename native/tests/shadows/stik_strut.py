"""Replay the original seven circuit views on both light axes. Preserve the five failures."""
import gzip
from hashlib import sha256
import json
import os
import re
from pathlib import Path
import subprocess
import sys


INDICES = (0, 768, 891, 1629, 1953, 2017, 4034)
FIRST_HITS = ((81, 0, 0, 0, 0, 0, 27), (142, 13, 47, 133, 46, 29, 0))


def circuit(tape, indices=INDICES):
    data = gzip.decompress(Path(tape).read_bytes())
    if sha256(data).hexdigest() != "8d2981f6c56c8344315698ddf4c1fd710592651f7d4c6b88d81552370be817aa":
        raise ValueError("unreviewed Stik circuit")
    poses = data.decode("ascii").splitlines()
    return [
        f"STIKA1 {i} 1 1 {4*i+1} {4*i} {'step' if i else 'initialize'} {poses[i]}\n"
        for i in indices
    ]


def device_check(host, asset, tape, device):
    from window_pair import offscreen
    frames = circuit(tape)
    env = dict(os.environ, MTL_DEBUG_LAYER="1") if device == "metal" else os.environ
    marker = "Metal API Validation Enabled" if device == "metal" else "Khronos validation active with synchronization"
    for axis, mode in enumerate(("flight", "flight-north")):
        visible = []
        for frame, count in zip(frames, FIRST_HITS[axis]):
            if count:
                visible.append(frame)
                continue
            # The checked renderer must preserve the original missing-witness
            # failure. The CPU ray test independently explains those zeroes.
            result = subprocess.run([host, asset, mode, "--audit"], input=frames[0]+frame,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, env=env, timeout=30)
            text = result.stdout
            print(text)
            if (result.returncode != 1 or marker not in text or "FAIL no observable nose strut" not in text
                    or text.count("verified=") != 1 or "verified=1 input=0 " not in text
                    or not re.search(r"^submitted=2 .* strut_errors=0/0 ", text, re.M)
                    or re.search("VUID-|SYNC-HAZARD|Validation Error|Metal Validation|MTLDebug", text)):
                raise ValueError(f"unexpected occlusion control at {mode} {frame.split()[1]}")
        checked = offscreen(host, asset, mode, visible, False, device)
        direct = offscreen(host, asset, mode, visible, True, device)
        if checked != direct or len(set(checked)) != len(visible):
            raise ValueError(f"strut views diverged or froze on {mode}")


def run(executable, asset, tape):
    payload = "".join(circuit(tape))
    output = subprocess.run([executable, asset], input=payload, text=True, stdout=subprocess.PIPE,
                            timeout=60, check=True)
    parts = json.loads(Path(asset).with_suffix(".json").read_text(encoding="utf-8"))["parts"]
    lines = output.stdout.splitlines()
    if len(lines) != 2 * len(INDICES):
        raise ValueError("incomplete strut views")
    north_hits = wire_losses = 0
    for number, line in enumerate(lines):
        row = dict(item.split("=") for item in line.split())
        axis, pose = divmod(number, len(INDICES))
        index = INDICES[pose]
        if row["beam"] != ("east", "north")[axis] or int(row["pose"]) != pose:
            raise ValueError(f"wrong view at {index}: {line}")
        hits, isolated = int(row["first"]), int(row["isolated"])
        wire, lost = int(row["wire"]), int(row["lost_over_1mm"])
        faces, probes = map(int, row["face_hits"].split("/"))
        phases = int(row["phases"])
        owners = {int(k[5:]): int(v) for k, v in row.items() if k.startswith("slot_")}
        if (hits + sum(owners.values()) != isolated or not 0 <= lost <= wire <= hits <= isolated
                or not 0 <= faces <= probes or not 0 < probes or not 0 <= phases <= 64
                or (hits > 0 and phases == 0)):
            raise ValueError(f"inconsistent witnesses at {index}: {line}")
        reason = "visible" if hits else ("between_taps" if faces or phases else "blocked_at_samples")
        print(f"index={index} {line} result={reason}")
        for slot, count in owners.items():
            print(f"  {count} taps at slot {slot} {parts[slot]['path']}")
        if hits != FIRST_HITS[axis][pose]:
            raise ValueError(f"first-hit count changed at {index} on {row['beam']}")
        if not hits and (faces or phases or not isolated):
            raise ValueError(f"expected occlusion at all sampled positions at {index}")
        if axis == 0 and not hits and not {1, 3}.issubset(owners):
            raise ValueError(f"missing fuselage or left wing blocker at {index}")
        if lost != wire:
            raise ValueError(f"wire fault undetected at {index}")
        if axis == 1 and not FIRST_HITS[0][pose]:
            north_hits += hits
        wire_losses += lost
    if not north_hits or not wire_losses:
        raise ValueError("missing alternate light or wire-only depth control")
    print(f"PASS east_empty=5 north_hits={north_hits} wire_losses={wire_losses}")


if __name__ == "__main__":
    if len(sys.argv) == 5:
        device_check(*sys.argv[1:])
    else:
        run(*sys.argv[1:])
