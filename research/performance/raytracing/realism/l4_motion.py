"""Compare the L4 off-screen sweep with held draws and the hit-class view."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image


def image(path, entry):
    if hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
        raise ValueError(f"PNG changed at {path}")
    with Image.open(path) as frame:
        if frame.size != (1280, 520):
            raise ValueError("Wrong lake crop")
        return np.asarray(frame.convert("RGB"), dtype=np.int16)


def changed(a, b):
    return np.max(np.abs(a - b), axis=2) > 3


def compare(lit, classes, short):
    common = None
    poses = {}
    inputs = []
    arms = []
    switches = []
    for root, flags, reach in [(lit, 3389128, 100), (classes, 3405512, 100), (short, 3389128, 2.5)]:
        raw = (root / "result.json").read_bytes()
        data = json.loads(raw)
        receipt = json.loads((root / "receipt.json").read_bytes())
        if (receipt["engine_exit"] != 0 or receipt["stop_reason"] != "completed"
                or receipt["engine_sha256"] != data["editor"] or data["seed"] != "VQ-RTL"
                or data["flags"] != flags or data["reach"] != reach or len(data["frames"]) != 30):
            raise ValueError("Invalid L4 run")
        setup = {k: receipt[k] for k in ("gpu", "driver", "engine_sha256")}
        setup["arguments"] = [x for x in data["arguments"]
                              if not x.startswith(("--rt_debug_flags=", "--rt_specular_range=", "--out="))]
        if common is not None and setup != common:
            raise ValueError("Mixed settings")
        common = setup
        inputs.append(dict(flags=flags, reach=reach, started=receipt["started_utc"],
                           result_sha256=hashlib.sha256(raw).hexdigest()))
        for i, draw in enumerate(data["frames"]):
            step = (list(range(13)) + [0, 6])[i // 2]
            identity = [draw[k] for k in ("time", "model", "camera", "sun", "instances", "lit")]
            if (draw["step"] != step or draw["draw"] != 2 * (i % 2)
                    or abs(draw["time"] - (1.5 + step / 60)) > 1e-6
                    or poses.setdefault(step, identity) != identity or draw["camera"] != poses[0][2]):
                raise ValueError(f"Unmatched pose {step} in {root}")
        for old, seek in [(0, 26), (12, 28)]:
            if data["frames"][old]["sha256"] != data["frames"][seek]["sha256"]:
                raise ValueError(f"Changed reflection on seek at {root}")
        if flags == 3389128:
            if len(data["switches"]) != 6:
                raise ValueError("Missing water transitions")
            restored = image(root / "14-2.png", data["frames"][-1])
            counts = []
            for i, draw in enumerate(data["switches"]):
                mode = 3356360 if i < 3 else 3389128
                if draw["flags"] != mode or draw["draw"] != i % 3:
                    raise ValueError("Unexpected water mode")
                frame = image(root / f"switch-{mode}-{i%3}.png", draw)
                if not i:
                    fallback = frame
                counts.append(dict(vs_lake=int(changed(frame, restored).sum()),
                                   vs_first_probe=int(changed(frame, fallback).sum()),
                                   black=int((frame.max(axis=2) <= 3).sum())))
            if (not counts[0]["vs_lake"] or any(row["black"] for row in counts)
                    or any(row["vs_first_probe"] for row in counts[:3])
                    or any(row["vs_lake"] for row in counts[3:])):
                raise ValueError(f"Missing or unstable water transition at {root}")
            switches.append(counts)
        arms.append((root, data["frames"]))
    if len({pose[1] for pose in poses.values()}) != 13:
        raise ValueError("Stationary or repeated model transform")
    rows = []
    for i in range(15):
        first, held = [[image(root / f"{i}-{draw}.png", entries[2*i + draw//2])
                        for root, entries in arms] for draw in (0, 2)]
        delta = changed(first[0], first[2])
        hit = first[1][:, :, 0] > first[1][:, :, 1:].max(axis=2) + 70
        if not hit.any() or not delta.any():
            raise ValueError(f"Missing reflected target at {i}")
        rows.append(dict(hits=int(hit.sum()), centre_x=round(float(np.nonzero(hit)[1].mean()), 3),
                         changed=int(delta.sum()), outside=int((delta & ~hit).sum()), missed=int((hit & ~delta).sum()),
                         vs_held=[int(changed(a, b).sum()) for a, b in zip(first, held)],
                         exact=[np.array_equal(a, b) for a, b in zip(first, held)]))
    if any(row["outside"] or not all(row["exact"]) for row in rows):
        raise ValueError("Unexpected changes outside the hit class or between held draws")
    if any(a["centre_x"] >= b["centre_x"] for a, b in zip(rows[:12], rows[1:13])):
        raise ValueError("Reflected silhouette did not follow the aircraft")
    return dict(setup=common, arms=inputs, steps=list(range(13)) + [0, 6], frames=rows, switches=switches)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", nargs=3, type=Path, metavar="ARM", help="Lit, classes, short")
    print(json.dumps(compare(*parser.parse_args().directories), indent=2, allow_nan=False))
