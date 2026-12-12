"""LU-28. Compare a blocked planting direction with the retained bake in scratch.

No simulator edits. Run with --test to run the repository's offline suite on
the alternative. Use --map to write the explanatory diagram to standard output.
"""
import argparse
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[3]
BAKE = Path("tools/scenery/bake_countryside.py")
TEST = BAKE.with_name("test_countryside.py")
DATA = Path("app/data/scenery/countryside.json")
INPUTS = ("app/data/fields/default.json", "app/data/fields/horizon.json",
          "app/data/scenery/default.json")
OLD = "rotate=(ni + ei) % 2 == 0"
NEW = "rotate=(ni // 3 + ei // 2) % 2 == 0"


def require(test, reason):
    if not test:
        raise ValueError(reason)


def variant(folder, run_tests):
    for name in [BAKE, TEST, *INPUTS]:
        (folder / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, folder / name)
    path = folder / BAKE
    code = path.read_text(encoding="utf-8")
    require(code.count(OLD) == 1, "Review the updated generator before comparing")
    path.write_text(code.replace(OLD, NEW), encoding="utf-8")
    for script in ([BAKE, TEST] if run_tests else [BAKE]):
        subprocess.run([sys.executable, str(script)], cwd=folder, check=True, stdout=sys.stderr)
    return (folder / DATA).read_bytes()


def grid(data):
    result = {}
    for p in data["parcels"]:
        if p["shear"] == 0:
            continue  # Two hand-placed entrance parcels and the berry bed.
        n, e = p["bounds_ne_m"][:2]
        require((n + 1188) % 220 == (e + 1188) % 220 == 0, "Grid origin changed")
        result[(n + 1188) // 220, (e + 1188) // 220] = p
    require(len(result) == 51 and len(data["parcels"]) == 54, "Review sample definition")
    return result


def check_pair(a, b):
    for key in ("roads", "triangles", "surface_style", "source_sha256"):
        require(a[key] == b[key], f"Changed {key}")
    require(a["cells"].keys() == b["cells"].keys(), "Changed batches")
    for cell, first in a["cells"].items():
        second = b["cells"][cell]
        require(first["indices"] == second["indices"], "Changed indices")
        for v, w in zip(first["vertices"], second["vertices"], strict=True):
            require(v[:3] + v[5:6] + v[7:] == w[:3] + w[5:6] + w[7:], "Changed mesh or tint")
    for p, q in zip(a["parcels"], b["parcels"], strict=True):
        require(dict(p, row_axis=q["row_axis"]) == q, "Changed parcel definition")
        require(p["shear"] or p == q, "Changed hand-placed parcel")
    x, y = grid(a), grid(b)
    require(Counter(p["row_axis"] for p in x.values()) ==
            Counter(p["row_axis"] for p in y.values()), "Changed overall axis balance")
    require(any(x[k] != y[k] for k in x), "No treatment")


def scores(data):
    plots = grid(data)
    axes = {k: p["row_axis"] for k, p in plots.items()}
    pairs = [axes[i, j] == axes[k] for i, j in plots
             for k in ((i + 1, j), (i, j + 1)) if k in plots]
    counts = {cover: [sum(p["row_axis"] == v and p["cover"] == cover
                          for p in plots.values()) for v in (0, 1)]
              for cover in sorted({p["cover"] for p in plots.values()})}
    return sum(pairs), len(pairs), sum(max(c) for c in counts.values()), counts


def ends_area(data):
    total = 0
    for p in grid(data).values():
        n, e, n1, e1 = p["bounds_ne_m"]
        total += 2 * p["headland_m"] * (n1 - n if p["row_axis"] == 0 else e1 - e)
    return total


def diagram(arms):
    # Each glyph encodes the principal axis in unsheared parcel coordinates.
    print('<svg xmlns="http://www.w3.org/2000/svg" width="960" height="556" viewBox="0 0 960 556">')
    print('<title>Club planting direction by grid position, north up</title>')
    print('<rect width="960" height="556" fill="#f8f7f1"/><g font-family="sans-serif" fill="#173b37">')
    for offset, (label, data) in enumerate(arms):
        x0 = 44 + 471 * offset
        same, total, _, _ = scores(data)
        print(f'<text x="{x0}" y="42" font-size="23" font-weight="bold">{label}</text>')
        print(f'<text x="{x0}" y="69" font-size="16">{same} of {total} adjacent pairs share an axis</text>')
        for (i, j), p in grid(data).items():
            x, y = x0 + 38*j, 83 + 38*(10-i)
            color = ["#236459", "#ad542e"][p["row_axis"]]
            print(f'<g transform="translate({x} {y})"><rect width="34" height="34" rx="3" fill="{color}"/>')
            lines = "M7 10h20 M7 17h20 M7 24h20" if not p["row_axis"] else "M10 7v20 M17 7v20 M24 7v20"
            print(f'<path d="{lines}" stroke="white" stroke-width="2.25"/></g>')
    print('<text x="44" y="533" font-size="15">North up   /   51 grid parcels   /   Green = east–west   ·   Rust = north–south   /   Blank = outside the sample</text></g></svg>')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--test", action="store_true")
    parser.add_argument("--map", action="store_true")
    opts = parser.parse_args()
    subprocess.run([sys.executable, str(BAKE), "--check"], cwd=ROOT, check=True, stdout=sys.stderr)
    retained = (ROOT / DATA).read_bytes()
    with TemporaryDirectory() as tmp:
        changed = variant(Path(tmp), opts.test)
    arms = [("A   Retained layout", json.loads(retained)), ("B   Grouped control", json.loads(changed))]
    check_pair(arms[0][1], arms[1][1])
    if opts.map:
        if hasattr(sys.stdout, "reconfigure"):
            sys.stdout.reconfigure(encoding="utf-8", newline="\n")
        diagram(arms)
    else:
        x, y = (grid(data) for _, data in arms)
        print("Changed grid axes", sum(x[k]["row_axis"] != y[k]["row_axis"] for k in x))
        for (label, data), raw in zip(arms, (retained, changed), strict=True):
            same, count, predicted, by_cover = scores(data)
            print(label, sha256(raw).hexdigest())
            print(f"Adjacent same axis {same}/{count}. Cover-majority matches {predicted}/51.")
            print("Counts [east-west, north-south]", by_cover)
            print("Nominal grid headlands, square metres", ends_area(data))


if __name__ == "__main__":
    main()
