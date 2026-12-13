"""Check V1d pilot PNGs and vertical TLAS masks against independent held draws."""
import argparse
import hashlib
import json
import struct
from pathlib import Path


def digest(data):
    return hashlib.sha256(data).hexdigest()


def scan(raw, instances):
    if len(raw) != 512 * 128 * 4:
        raise ValueError("Truncated top view")
    total = hits = 0
    for cell, (item,) in enumerate(struct.iter_unpack("<I", raw)):
        if item > instances:
            raise ValueError("Instance outside the published TLAS")
        if item:
            hits += 1
            total += cell % 512
    if not hits:
        raise ValueError("No aircraft hits")
    return (total / hits + 0.5 - 256) * 12 / 512, hits


def measure(root):
    data = json.loads((root / "result.json").read_text(encoding="utf-8"))
    if data["failure"] or data["step"] != "VQ-RTL-V1d" or data["msaa"] != 2:
        raise ValueError("Incomplete 4x MSAA pass")
    frames = data["frames"]
    traced = "--rt=full" in data["args"]
    if data["flags"] != (3389128 if traced else 0) or (not traced and "--rt=off" not in data["args"]):
        raise ValueError("Expected combined or Off")
    result = {key: data[key] for key in ("path", "camera", "centre", "fov", "flags")}
    result["args"] = [a for a in data["args"] if not a.startswith("--out=")]
    expected = set()
    images, masks, counts = {}, {}, []
    last = 0
    for rate in (30, 60, 120, 10, 0):
        for i in range(-12, 13, 120 // rate if rate else 1):
            key = f"{rate}_{i}"
            expected.add(key)
            row = frames[key]
            still = frames[f"0_{i}"]
            if row["offset_m"] != i * 0.25 or any(row[k] != still[k] for k in ("root", "cg_px")):
                raise ValueError(f"Pose mismatch at {key}")
            png = (root / (key + ".png")).read_bytes()
            images[key] = digest(png)
            if images[key] != row["sha256"] or struct.unpack(">II", png[16:24]) != (896, 464):
                raise ValueError(f"Capture mismatch at {key}")
            if traced:
                raw = (root / (key + ".bin")).read_bytes()
                if row["generation"] <= last:
                    raise ValueError(f"Stale publication at {key}")
                last = row["generation"]
                masks[key] = digest(raw)
                x, count = scan(raw, row["instances"])
                counts.append(count)
                if abs(x - row["offset_m"]) >= 0.25:
                    raise ValueError(f"Top view outside aircraft at {key}")
    if set(frames) != expected or len(set(images.values())) < 25:
        raise ValueError("Missing motion or unexpected frames")
    for signal, values in (("pilot", images), ("hits", masks)):
        if not values:
            continue
        changed = [k for k, value in values.items() if value != values["0_" + k.split("_")[1]]]
        result[signal] = {"draws": len(values), "changed": sorted(changed),
                          "ordered_sha256": digest("".join(values.values()).encode("ascii"))}
    if counts:
        result["hits"]["count_range"] = [min(counts), max(counts)]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="+", type=Path)
    args = parser.parse_args()
    results = [measure(path) for path in args.paths]
    print(json.dumps(results, indent=2))
    if any(r[key]["changed"] for r in results for key in ("pilot", "hits") if key in r):
        raise SystemExit("First draw differs from held reference")


if __name__ == "__main__":
    main()
