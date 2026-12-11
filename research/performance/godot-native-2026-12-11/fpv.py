"""DR-16b component screen. Run from an imported source tree with a new --out."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
from statistics import median
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SIM = Path("sim/simulation.gd")
LEAF = "\treturn var_to_bytes(left) == var_to_bytes(right)"
CALL = "\tvar result: Variant = model.stage_sampled.call(body, extra, stage_t, detached)"
SWITCH = """\tif audit_candidate:
\t\tmatch typeof(left):
\t\t\tTYPE_BOOL, TYPE_INT:
\t\t\t\treturn left == right
\t\t\tTYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY:
\t\t\t\treturn left.to_byte_array() == right.to_byte_array()
"""


def transform(source, mode):
    for item in (LEAF, CALL, "\nextends Node\n"):
        if source.count(item) != 1:
            raise ValueError(f"Unexpected source near {item!r}")
    if mode == "pristine":
        return source
    if mode == "count":
        fields = "static var audit_serializations := 0\nstatic var audit_stages := 0\n"
        source = source.replace(CALL, "\taudit_stages += 1\n" + CALL)
        source = source.replace(LEAF, "\taudit_serializations += 2\n" + LEAF)
    elif mode == "payload":
        fields = ("static var audit_serializations := 0\nstatic var audit_stages := 0\n"
                  "static var audit_bytes := {}\n")
        source = source.replace(CALL, "\taudit_stages += 1\n" + CALL)
        source = source.replace(LEAF, """	var a := var_to_bytes(left)
	var b := var_to_bytes(right)
	var kind := type_string(typeof(left))
	var record: Array = audit_bytes.get(kind, [0, 0, 0, 0])
	record[0] += 2
	record[1] += a.size() + b.size()
	record[2] = maxi(record[2], maxi(a.size(), b.size()))
	record[3] += int(a.is_empty()) + int(b.is_empty())
	audit_bytes[kind] = record
	audit_serializations += 2
	return a == b""")
    elif mode == "switch":
        fields = "static var audit_candidate := false\n"
        source = source.replace(LEAF, SWITCH + LEAF)
    else:
        raise ValueError(mode)
    return source.replace("\nextends Node\n", "\nextends Node\n" + fields)


def run(engine, out, mode, app):
    child = out / mode
    child.mkdir()
    cmd = [sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--out-dir", str(child),
           "--timeout", "180", "--require-text", "FPV_RESULT ", "--", engine, "--headless",
           "--path", str(app), "--audio-driver", "Dummy", "--script", str(HERE / "fpv_probe.gd"), "--", mode]
    subprocess.run(cmd, cwd=ROOT, check=True)
    log, = child.glob("*/engine.log")
    result, = [line.split("FPV_RESULT ", 1)[1] for line in log.read_text().splitlines() if "FPV_RESULT " in line]
    return json.loads(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--payload", action="store_true", help="Count actual encoded bytes instead of timing the switch")
    args = parser.parse_args()
    out = args.out.resolve()
    if out == ROOT or ROOT in out.parents:
        raise ValueError("Use a fresh output directory outside the repository")
    out.mkdir(parents=True)
    engine = subprocess.check_output([str(ROOT / "app/get-godot.sh")], text=True).strip()
    source = (ROOT / "app" / SIM).read_text()
    rows = {}
    with tempfile.TemporaryDirectory(dir=out) as temp:
        app = Path(temp) / "app"
        # A few scenery dependencies preload resources even though this flight uses a flat fixture.
        for f in (ROOT / "app").rglob("*.gd"):
            if f.is_symlink() or ".godot" in f.parts or "native" == f.relative_to(ROOT / "app").parts[0]:
                continue
            dest = app / f.relative_to(ROOT / "app")
            dest.parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(f, dest)
        for shader in (ROOT / "app/render").rglob("*.gdshader*"):
            dest = app / shader.relative_to(ROOT / "app")
            dest.parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(shader, dest)
        for area in ("flightline", "windsock", "power-lines"):
            path = Path("assets/landscape") / area
            shutil.copytree(ROOT / "app" / path, app / path, dirs_exist_ok=True)
            for meta in (app / path).glob("*.import"):
                for resource in (ROOT / "app/.godot/imported").glob(meta.stem + "-*"):
                    dest = app / resource.relative_to(ROOT / "app")
                    dest.parent.mkdir(exist_ok=True, parents=True)
                    shutil.copyfile(resource, dest)
        cache = Path(".godot/global_script_class_cache.cfg")
        (app / cache).parent.mkdir(exist_ok=True)
        shutil.copyfile(ROOT / "app" / cache, app / cache)
        (app / "project.godot").write_text("config_version=5\n[physics]\ncommon/physics_ticks_per_second=240\n")
        modes = ("pristine", "count", "payload") if args.payload else ("pristine", "count", "switch")
        for mode in modes:
            (app / SIM).write_text(transform(source, mode))
            rows[mode] = run(engine, out, mode, app)
    if len({r["digest"] for group in rows.values() for r in group}) != 1:
        raise ValueError("Fingerprint mismatch")
    if [len(rows[m]) for m in modes] != [1, 1, 1 if args.payload else 24]:
        raise ValueError("Incomplete runs")
    histogram = rows["count"][0]["histogram"]
    if sum(histogram.values()) != 482 or any(min(map(int, k.split("/"))) <= 0 for k in histogram):
        raise ValueError("Counter coverage")
    for key in histogram:
        stages, calls = map(int, key.split("/"))
        if stages % 4 or calls < 168 + 8 * stages:
            raise ValueError(f"Check RK or leaf-count assumptions for {key}")
    if args.payload:
        probe = rows["payload"][0]
        payload = probe["payload"]
        calls = sum(f * int(k.split("/")[1]) for k, f in histogram.items())
        if (probe["histogram"] != histogram or sum(v[0] for v in payload.values()) != calls
                or any(count <= 0 or total < high or high <= 0 or empty
                       for count, total, high, empty in payload.values())):
            raise ValueError("Payload counters inconsistent")
        result = dict(digest=probe["digest"], histogram=histogram, calls=calls,
                      bytes=sum(v[1] for v in payload.values()), by_type=payload,
                      columns=["calls", "bytes", "max_per_call", "empty_results"],
                      engine=subprocess.check_output([engine, "--version"], text=True).strip(),
                      simulation_sha256=hashlib.sha256(source.encode()).hexdigest())
        (out / "payload.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
        print("Guard byte counts", result)
        return
    deltas = []
    for i in range(12):
        pair = rows["switch"][2*i:2*i+2]
        if any(r["pair"] != i for r in pair) or [r["candidate"] for r in pair] != [bool(i % 2), not i % 2]:
            raise ValueError("Unexpected arm order")
        a, b = sorted(pair, key=lambda r: r["candidate"])
        deltas.append((a["elapsed_us"] - b["elapsed_us"]) / 360)
    center = median(deltas)
    result = dict(rows=rows, paired_us_per_tick=deltas, median_us=center,
                  mad_us=median(abs(t - center) for t in deltas), faster=sum(t > 0 for t in deltas),
                  engine=subprocess.check_output([engine, "--version"], text=True).strip(),
                  simulation_sha256=hashlib.sha256(source.encode()).hexdigest(),
                  head=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip())
    (out / "fpv.json").write_text(json.dumps(result, indent=2) + "\n")
    print(histogram, "median saved us/tick", center, "MAD", result["mad_us"], "positive", result["faster"])


if __name__ == "__main__":
    main()
