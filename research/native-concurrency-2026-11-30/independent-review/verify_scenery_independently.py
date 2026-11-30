"""Audit already-retained OpenRC scenery experiment outputs without running Godot.

Usage: python verify_scenery_independently.py EXTRACTED_OUTPUT --report review.json
The optional --smoke47 mode covers correctness only on the explicitly older editor.
Python standard library only. The verifier does not import production or experiment code.
"""

import argparse
from collections import Counter
from ctypes import c_float
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import zipfile


SOURCE = "d2203ae6201db9bfaed8649d77181bb6d54869f0"
ENGINE = "cafc17a192acf67903910a68aeb3c076c0907a4b"
LINUX_SHA512 = (
    "428dca05774fb1b163d13a362bb00d0eb82a447634bf717d24fca9944d9f10e7"
    "5a8bca30222b648ec87da7125339895d8c6985de0a8767b4df5a44d00de35dc9"
)
PINNED = {
    "app/data/fields/default.json": "a631028d482bd77a300496652004fe915c7ae9e3",
    "app/data/scenery/default.json": "26d169a73df3b823c1fc7c7dbf3c68b57e24da4b",
    "app/scenery/scenery_loader.gd": "772b11cfe548500ec9799996006fd502a164ed8c",
    "app/scenery/prefabs.gd": "e62ff5d84e18f8aa19093a829e9564974a53293b",
    "app/scenery/models.gd": "1a14e2d76c41e40e23b05e251fde7ea42ddc0d63",
}
ORDERS = [["A1", "B", "A2"], ["B", "A2", "A1"], ["A2", "A1", "B"]]
CELLS = ["stock/validate", "stock/load_from", "shuffled/validate", "shuffled/load_from"]
PUBLIC_PAIRS = {
    "stock-valid", "shuffled-valid", "pilot-offset-baseline-semantics", "no-trees",
    "wrong-root", "wrong-format", "missing-metadata", "negative-clearance",
    "ordered-group-refusals", "actual-tree-refusal-first-placement", "runway-before-tree-refusal",
    "malformed-placement-width", "unknown-fleet-metadata", "valid-after-refusals",
}
DIRECTED = {
    "strict-equality": False, "radius-double-above": True, "radius-double-below": False,
    "projected-query": True, "rounded-subtraction": True, "admitted-tree-double-bound-trap": True,
    "zero-radius": False, "negative-coordinate": True, "huge-radius": True,
    "infinite-query-fallback": False, "nan-query-fallback": False, "nan-radius-fallback": False,
    "infinite-radius-fallback": True,
}


def require(condition, explanation):
    if not condition:
        raise ValueError(explanation)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_json(path):
    return json.loads(path.read_bytes())


def f32(number):
    return c_float(number).value


class VariantReader:
    """Subset of pinned core/io/marshalls.cpp actually present in these outputs."""

    def __init__(self, data):
        self.buffer = memoryview(data)
        self.position = 0

    def unpack(self, fmt):
        layout = struct.Struct("<" + fmt)
        result = layout.unpack_from(self.buffer, self.position)
        self.position += layout.size
        return result[0] if len(result) == 1 else result

    def string(self):
        n = self.unpack("I")
        stop = self.position + n
        require(stop <= len(self.buffer), "String extends past the encoded Variant")
        text = bytes(self.buffer[self.position:stop]).decode("utf-8")
        self.position = (stop + 3) & ~3
        return text.removesuffix("\0")

    def container_type(self, kind):
        if kind == 1:
            self.unpack("I")  # builtin typed container element/key/value
        elif kind:
            self.string()    # class or script identifier

    def value(self):
        header = self.unpack("I")
        kind = header & 255
        wide = bool(header & (1 << 16))
        real = "d" if wide else "f"
        if kind == 0:
            return None
        if kind == 1:
            return bool(self.unpack("I"))
        if kind == 2:
            return self.unpack("q" if wide else "i")
        if kind == 3:
            return self.unpack(real)
        if kind in (4, 21):
            return self.string()
        if kind in (5, 9):
            return self.unpack(real * {5: 2, 9: 3}[kind])
        if kind in (27, 28):
            self.container_type((header >> 16) & 3)
            if kind == 27:
                self.container_type((header >> 18) & 3)
            count = self.unpack("I") & 0x7fffffff
            if kind == 28:
                return [self.value() for _ in range(count)]
            result = {}
            for _ in range(count):
                key = self.value()
                require(key not in result, f"Repeated dictionary key {key!r}")
                result[key] = self.value()
            return result
        count = self.unpack("I")
        if kind == 34:
            return [self.string() for _ in range(count)]
        if kind in (35, 36):
            return [self.unpack(real * {35: 2, 36: 3}[kind]) for _ in range(count)]
        if kind in (29, 30, 31, 32, 33):
            fmt = {29: "B", 30: "i", 31: "q", 32: "f", 33: "d"}[kind]
            result = [self.unpack(fmt) for _ in range(count)]
            self.position = (self.position + 3) & ~3
            return result
        raise ValueError(f"Unexpected Variant tag {kind} at byte {self.position}")

    def whole(self):
        value = self.value()
        require(self.position == len(self.buffer), "Partial or trailing typed Variant")
        return value


def file_inputs(root):
    manifest = read_json(root / "inputs.json")
    require(manifest["source_commit"] == SOURCE, "Wrong source stamp")
    require(manifest["source_app_tree"] == "2094b1b095318a655315f7f50b429300d31d23d2",
            "Wrong app tree")
    require(manifest["source_assets_tree"] == "7cf388f18270d9d18f589b165ed1d07fc1c43c5c",
            "Wrong assets tree")
    with zipfile.ZipFile(root / "source.zip") as archive:
        require(len(archive.namelist()) == len(set(archive.namelist())), "Duplicate ZIP path")
        for path, row in manifest["fixture_files"].items():
            data = archive.read("fixture/" + path)
            require(len(data) == row["bytes"] and sha(data) == row["sha256"], path)
        for path, row in manifest["source_files"].items():
            data = archive.read("fixture/" + path.removeprefix("app/"))
            body = f"blob {len(data)}\0".encode() + data
            require(hashlib.sha1(body).hexdigest() == row["git_blob"], path)
        inputs = {k: archive.read("fixture/" + k.removeprefix("app/")) for k in PINNED}
    for path, expected in PINNED.items():
        require(manifest["source_files"][path]["git_blob"] == expected, path)
    return inputs, manifest


def fnv(text):
    word = 2166136261
    for ch in text.encode():
        word = ((word ^ ch) * 16777619) & 0xffffffff
    return word


def stock_placements(scenery, raw):
    require(scenery["theme"] == raw["theme"], "Theme mismatch")
    require([g["id"] for g in scenery["groups"]] == [g["id"] for g in raw["groups"]],
            "Normalized group IDs or order differ from the pinned source")
    roster = Counter()
    placements = Counter()
    queries = []
    for authored, group in zip(raw["groups"], scenery["groups"]):
        kind = authored["type"]
        require(group["type"] == kind and group["zone"] == authored["zone"] and
                group["seed"] == fnv(authored["id"]), "Group header mismatch")
        roster[kind] += 1
        if kind in ("hedge", "fence", "track", "patch"):
            expected = [tuple(map(f32, v)) for v in authored["points"]["value"]]
            require(group["points"] == expected, "Authored line points differ")
        if kind not in ("instances", "fleet"):
            continue
        coords = authored["placements"]["value"]
        require(len(coords) == len(group["placements"]), "Missing placement")
        placements[kind] += len(coords)
        for i, (row, item) in enumerate(zip(coords, group["placements"])):
            require(tuple(row[:3]) == tuple(item[k] for k in ("north", "east", "heading")),
                    "Authored placement coordinate differs")
            if kind == "instances":
                choices = authored["prefabs"] if "prefabs" in authored else [authored["prefab"]]
                prefab = choices[fnv(f"{authored['id']}/{i}") % len(choices)]
                require(item["prefab"] == prefab and
                        item["seed"] == ((group["seed"] + i * 7919) & 0x7fffffff),
                        "Prefab choice or deterministic seed differs")
                queries.append((f32(row[0]), f32(row[1]), prefab))
            else:
                require(item["aircraft"] == authored["aircraft"][row[3]] and
                        item["configuration"] == authored.get("configuration", "assembled") and
                        item["scale"] == authored.get("scale", {"value": 1})["value"] and
                        item["elevation"] == authored.get("elevation", {"value": 0})["value"],
                        "Fleet placement differs")
    require(roster == {"instances": 41, "fleet": 7, "patch": 1, "track": 3, "hedge": 2, "fence": 10}
            and placements == {"instances": 170, "fleet": 13}, "Unexpected stock roster")
    return queries, dict(roster), dict(placements)


def distance_squared(p, tree):
    dx = f32(p[0] - tree[0])
    dy = f32(p[1] - tree[1])
    return f32(f32(dx * dx) + f32(dy * dy))


def shuffled(points):
    rows = points.copy()
    state = 230117
    for i in range(len(rows) - 1, 0, -1):
        state = (1664525 * state + 1013904223) & 0xffffffff
        j = (state * (i + 1)) >> 32
        rows[i], rows[j] = rows[j], rows[i]
    return rows


def trace_counts(queries, points, sizes, clearance):
    blocks = [points[i:i + 32] for i in range(0, len(points), 32)]
    boxes = [(min(p[0] for p in block), max(p[0] for p in block),
              min(p[1] for p in block), max(p[1] for p in block)) for block in blocks]
    linear, bounds, leaves, survivors = 0, 0, 0, 0
    for n, e, prefab in queries:
        x, z = sizes[prefab]
        radius = 0.5 * f32(math.sqrt(f32(f32(x * x) + f32(z * z)))) + clearance
        threshold = radius * radius
        for tree in points:
            linear += 1
            require(distance_squared((n, e), tree) >= threshold, "Unexpected stock hit")
        for block, (x0, x1, y0, y1) in zip(blocks, boxes):
            bounds += 1
            nearest = (min(x1, max(x0, n)), min(y1, max(y0, e)))
            if distance_squared((n, e), nearest) >= threshold:
                continue
            survivors += 1
            for tree in block:
                leaves += 1
                require(distance_squared((n, e), tree) >= threshold, "Unexpected candidate hit")
    return {"linear_tests": linear, "bounds_tests": bounds, "exact_leaf_tests": leaves,
            "surviving_blocks": survivors, "trees": len(points), "queries": len(queries),
            "blocks": len(blocks), "linear_hits": 0, "chunk_hits": 0}


def inspect_correctness(root, inputs, smoke):
    original = read_json(root / "correctness/result.json")
    version = original["engine"]
    if smoke:
        require(version["major"] == 4 and version["minor"] == 7, "Wrong smoke engine")
    else:
        require(version["hash"] == ENGINE and version["status"] == "beta2", "Wrong engine")
    require(original["ok"] and not original["failures"] and original["mode"] == "correctness",
            "Correctness command failed")
    detail = original["correctness"]
    labels = {v["label"]: v for v in detail["public_cases"]}
    require(set(labels) == PUBLIC_PAIRS | {"res://probe/invalid.json", "res://probe/missing.json"},
            "Missing or extra public result")
    oracles = root / "correctness/oracles"
    for arm in ("A", "B"):
        actual = {p.name.removesuffix(f".{arm}.bin") for p in oracles.glob(f"*.{arm}.bin")}
        require(actual == PUBLIC_PAIRS | {"predicate"}, "Incorrect binary roster")
    decoded = {}
    for label in sorted(PUBLIC_PAIRS):
        data = (oracles / f"{label}.A.bin").read_bytes()
        require(data == (oracles / f"{label}.B.bin").read_bytes(), f"Typed A/B differs: {label}")
        row = labels[label]
        value = VariantReader(data).whole()
        require(len(data) == row["bytes"] and sha(data) == row["sha256"] and row["equal"] and
                value["ok"] == row["ok"] and value["errors"] == row["errors"], label)
        if not value["ok"]:
            require(value["errors"] and not value["scenery"], "Invalid data returned scenery")
        decoded[label] = value
    raw = json.loads(inputs["app/data/scenery/default.json"])
    queries, roster, placements = stock_placements(decoded["stock-valid"]["scenery"], raw)
    for key in ("shuffled-valid", "no-trees", "valid-after-refusals"):
        require(labels[key]["sha256"] == labels["stock-valid"]["sha256"], key)
    require("treeline tree" in decoded["actual-tree-refusal-first-placement"]["errors"][0],
            "Actual tree refusal missing")
    require("runway" in decoded["runway-before-tree-refusal"]["errors"][0],
            "Runway refusal precedence missing")
    require([s.split(".")[0] for s in decoded["ordered-group-refusals"]["errors"]] ==
            ["groups[0]", "groups[1]"], "Refusal order differs")
    corpus = (oracles / "predicate-inputs.bin").read_bytes()
    tape = VariantReader(corpus).whole()
    replayed = bytearray()
    for index, n, e, radius in tape["queries"]:
        p = (f32(n), f32(e))
        any_hit = any(distance_squared(p, t) < radius * radius for t in tape["sets"][index])
        replayed.append(int(any_hit))
    require(bytes(replayed) == (oracles / "predicate.A.bin").read_bytes() ==
            (oracles / "predicate.B.bin").read_bytes(), "Independent float32 replay differs")
    pr = detail["predicates"]
    require(len(replayed) == pr["generated"] == 4160 and
            sum(replayed) == pr["hits"] == 1029 and sha(replayed) == pr["sha256"],
            "Predicate receipt differs")
    directed = pr["named"]
    require({v["label"] for v in directed} == set(DIRECTED) and len(directed) == len(DIRECTED) and
            all(v["baseline"] == v["candidate"] == v["expected"] == DIRECTED[v["label"]]
                for v in directed),
            "Directed predicates differ")
    trees = [tuple(map(f32, v[:2])) for obj in json.loads(inputs["app/data/fields/default.json"])["objects"]
             for v in obj["positions"]["value"]]
    sizes = {}
    for path in ("app/scenery/prefabs.gd", "app/scenery/models.gd"):
        for name, numbers in re.findall(r'^\s*"([^"]+)":\s*\{size = Vector3\(([^)]*)\)',
                                        inputs[path].decode(), flags=re.MULTILINE):
            x, _, z = map(float, numbers.split(","))
            sizes[name] = (f32(x), f32(z))
    counted = {}
    for layout, points in (("stock", trees), ("shuffled", shuffled(trees))):
        counts = trace_counts(queries, points, sizes, raw["profile"]["tree_clearance_m"]["value"])
        equal = {k: v for k, v in counts.items() if k != "surviving_blocks"}
        require(equal == detail[layout + "_counts"], f"{layout} independent counts differ")
        counted[layout] = counts
    return {
        "engine": version, "typed_public_pairs": len(PUBLIC_PAIRS),
        "public_results_including_two_file_refusals": len(labels),
        "field_group_types": roster, "placements": placements, "counts_from_source": counted,
        "public_output_sha256": labels["stock-valid"]["sha256"],
        "public_output_bytes": labels["stock-valid"]["bytes"],
        "off_origin_stock_fixture_refusal": decoded["pilot-offset-baseline-semantics"]["errors"],
        "predicate_input_bytes": len(corpus), "predicate_input_sha256": sha(corpus),
        "predicates": {"directed": len(directed), "generated": len(replayed), "hits": sum(replayed),
                       "misses": len(replayed) - sum(replayed), "bit_vector_sha256": sha(replayed)},
    }


def inspect_timings(root, typed_sha):
    env = read_json(root / "environment.json")
    summary = read_json(root / "summary.json")
    require(env["source_zip_sha256"] == sha((root / "source.zip").read_bytes()) and
            env["engine_sha512"] == LINUX_SHA512 and env["orders"] == ORDERS, "Environment identity")
    checked = {}
    for path in (root / "checks").glob("*/report.json"):
        receipt = read_json(path)
        label = receipt["label"]
        require(label not in checked, f"Duplicate checked run {label}")
        log = (path.parent / Path(receipt["log"]).name).read_bytes()
        require(receipt["ok"] and receipt["complete"] and receipt["counts"]["error"] == 0 and
                receipt["process_exit"] == receipt["exit_code"] == 0 and
                not receipt["missing_required_text"] and len(log) == receipt["log_bytes"] and
                sha(log) == receipt["log_sha256"], f"Checked command or log differs: {label}")
        if label.startswith("block-"):
            arm = label.split("-")[2]
            require(f"SCENERY_COMPONENT_COMPLETE mode=timing arm={arm} ".encode() in log,
                    f"Timing completion missing: {label}")
            require([f"--arm={arm}", "--mode=timing"] ==
                    sorted(x for x in receipt["command"] if x.startswith(("--arm=", "--mode="))),
                    f"Timing command differs: {label}")
        checked[label] = receipt
    labels = {"component-import", "correctness"} | {
        f"block-{b}-{arm}" for b in (1, 2, 3) for arm in ("A1", "A2", "B")}
    require(set(checked) == labels, "Checked command roster")
    cells, ids, pids = {}, {}, []
    for block, order in enumerate(ORDERS, 1):
        for pos, arm in enumerate(order, 1):
            directory = root / "runs" / f"block-{block}-{arm}"
            run = read_json(directory / "result.json")
            require(read_json(directory / "order.json") == {"block": block, "position": pos, "arm": arm},
                    "Raw order differs")
            require(run["ok"] and not run["failures"] and run["mode"] == "timing" and
                    run["arm"] == arm and run["engine"]["hash"] == ENGINE, "Run identity")
            pids.append(run["pid"])
            require([v["layout"] + "/" + v["mode"] for v in run["measurements"]] == CELLS,
                    "Within-process cell order differs")
            for row in run["measurements"]:
                key = row["layout"] + "/" + row["mode"]
                values = sorted(row["durations_us"])
                require(len(values) == row["samples"] == 60 and row["warmup"] == 10 and
                        all(type(x) is int and x > 0 for x in values), "Timing roster")
                require(row["output_sha256"] == typed_sha, "Timing and typed output differ")
                ids.setdefault(row["layout"], set()).add((row["field_sha256"], row["raw_sha256"]))
                cells[block, arm, key] = {
                    "p50_us": (values[29] + values[30]) / 2, "p95_us": values[56],
                    "min_us": values[0], "max_us": values[-1]}
    require(len(set(pids)) == 9 and all(len(v) == 1 for v in ids.values()), "Process/input mismatch")
    stock, shuffled_id = (next(iter(ids[layout])) for layout in ("stock", "shuffled"))
    require(stock[0] != shuffled_id[0] and stock[1] == shuffled_id[1], "Layout identity mismatch")
    by_cell = {v["cell"]: v for v in summary["comparisons"]}
    require(set(by_cell) == set(CELLS), "Summary cell roster")
    findings = {}
    for key in CELLS:
        comparisons = []
        for block in (1, 2, 3):
            a1, a2, b = (cells[block, arm, key] for arm in ("A1", "A2", "B"))
            denominator = (a1["p50_us"] + a2["p50_us"]) / 2
            baseline_tail = (a1["p95_us"] + a2["p95_us"]) / 2
            expected = by_cell[key]["blocks"][block - 1]
            for arm, truth in zip(("A1", "A2", "B"), (a1, a2, b)):
                require(all(expected[arm][k] == v for k, v in truth.items()), "Summary quantiles")
            metrics = {
                "aa_difference_fraction": abs(a1["p50_us"] - a2["p50_us"]) / denominator,
                "p50_saving_fraction": 1 - b["p50_us"] / denominator,
                "p95_saving_fraction": 1 - b["p95_us"] / baseline_tail,
            }
            require(all(abs(expected[k] - v) < 1e-12 for k, v in metrics.items()), "Summary ratios")
            comparisons.append({"block": block, "A1": a1, "A2": a2, "B": b, **metrics})
        hurdle = max(0.05, 2 * max(row["aa_difference_fraction"] for row in comparisons))
        passed = all(row["p50_saving_fraction"] > hurdle and row["p95_saving_fraction"] >= 0
                     for row in comparisons)
        require(abs(hurdle - by_cell[key]["screening_hurdle_fraction"]) < 1e-12 and
                passed is by_cell[key]["passes_component_screen"], "Threshold disposition")
        findings[key] = {"hurdle": hurdle, "passed": passed, "blocks": comparisons}
    return {"processes": len(set(pids)), "checked_commands": len(checked),
            "checked_warnings": {label: v["counts"]["warning"] for label, v in sorted(checked.items())},
            "timed_calls": len(cells) * 60, "cells": findings, "orders": ORDERS,
            "archive_sha256": env["source_zip_sha256"], "sha512_of_engine": env["engine_sha512"],
            "host": env["platform"], "availability": {"displayed_frame": False, "physical_host": False}}


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("input", type=Path)
    cli.add_argument("--report", type=Path)
    cli.add_argument("--smoke47", action="store_true",
                     help="Earlier editor, partial diagnostic correctness only. Never scores performance.")
    args = cli.parse_args()
    root = args.input.resolve()
    inputs, manifest = file_inputs(root)
    evidence = inspect_correctness(root, inputs, args.smoke47)
    review = {"format": "openrc-independent-scenery-review-v1",
              "scope": "earlier-4.7-smoke-correctness-only" if args.smoke47 else "pinned-component",
              "source_commit": SOURCE, "source_files_checked": len(manifest["source_files"]),
              "verifier_sha256": sha(Path(__file__).read_bytes()), "correctness": evidence}
    if not args.smoke47:
        review["timings"] = inspect_timings(root, evidence["public_output_sha256"])
    content = json.dumps(review, indent=2, allow_nan=False) + "\n"
    if args.report:
        args.report.write_text(content, encoding="utf-8")
        print(f"Independent audit passed, receipt {sha(content.encode())}")
    else:
        print(content, end="")


if __name__ == "__main__":
    main()
