"""Post-run analysis: preserve the frozen reducer; explicitly accept all four observed active-control fields."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import statistics


METRICS = ("overview_us", "first_expand_us", "immediate_first_total_us",
           "second_page_us", "through_second_total_us", "home_cold_us", "home_cache_hit_us")
SIGNATURES = ("ledger_sha256", "overview_sha256", "first_page_sha256", "second_page_sha256", "home_sha256")
SOURCE = "6461011b7dee6e0f3fa19c01600baea4a7f312db"
ENGINE = "cafc17a192acf67903910a68aeb3c076c0907a4b"
ENGINE_SHA256 = "34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564"


def read(path):
    return json.loads(path.read_text())


def require(condition, message):
    if not condition:
        raise ValueError(message)


def reduce(root):
    schedule = read(root / "schedule.json")
    expected_orders = [("A1", "B", "A2"), ("B", "A2", "A1"), ("A2", "A1", "B")]
    expected = []
    for block, order in enumerate(expected_orders, 1):
        sizes = [0, 100, 1000, 10000]
        sizes = sizes[block-1:] + sizes[:block-1]
        for size in sizes:
            for role in order:
                expected.append({"block": block, "size": size, "variant": role, "seed": 731,
                                 "samples": 1, "warmups": 0, "id": f"b{block}-n{size}-{role}"})
    require(schedule == expected, "unexpected schedule/order/count")
    require(read(root / "complete.json")["processes"] == 36, "incomplete process roster")
    require(read(root / "complete.json")["ok"] is True, "failed campaign")
    host = read(root / "host.json")
    require(host["source_commit"] == SOURCE and host["engine_version"] == "4.8.beta2.official.cafc17a19", "source or engine mismatch")
    require(host["engine_sha256"] == ENGINE_SHA256, "host binary hash")
    manifest = read(root / "fixture/inputs.json")
    require(manifest["revision"] == SOURCE and manifest["engine_commit"] == ENGINE, "fixture manifest mismatch")
    require(manifest == read(Path(__file__).resolve().parent / "statistics/inputs.json"), "unrecognized six-input manifest")
    checks = [read(p) | {"_directory": p.parent} for p in sorted((root / "checks").glob("*/report.json"))]
    labels = [c["label"] for c in checks]
    require(len(labels) == len(set(labels)) == 37 and set(labels) == {x["id"] for x in schedule} | {"statistics-import"}, "checked-runner roster")
    for check in checks:
        require(check["ok"] is True and check["complete"] is True and check["exit_code"] == check["process_exit"] == 0, "failed checked runner")
        require(check["counts"]["error"] == 0 and not check["diagnostics"] and not check["missing_required_text"], "engine diagnostic")
        payload = (check["_directory"] / "engine.log").read_bytes()
        require(hashlib.sha256(payload).hexdigest() == check["log_sha256"] and len(payload) == check["log_bytes"], "engine log identity")
        require(b"4.8.beta2.official.cafc17a19" in payload, "missing engine banner")
        if check["label"] != "statistics-import":
            require(b"STATISTICS_LATENCY_COMPONENT_OK" in payload, "missing completion marker")
    checks_by_label = {check["label"]: check for check in checks}
    results = {}
    identities = {}
    for item in schedule:
        name = item["id"]
        receipt = read(root / (name + ".json"))
        proc = read(root / (name + ".process.json"))
        check = checks_by_label[name]
        payload = (check["_directory"] / "engine.log").read_bytes()
        markers = re.findall(rb"^STATISTICS_RECEIPT_SHA256 ([a-f0-9]{64})$", payload, re.M)
        require(markers == [hashlib.sha256((root / (name + ".json")).read_bytes()).hexdigest().encode()], "result/log binding")
        argv = check["command"]
        tail = argv[argv.index("--")+1:]
        expected_tail = [f"--out={str(Path(tail[0].split('=', 1)[1]).parent / (name + '.json'))}",
                         f"--variant={item['variant']}", f"--size={item['size']}", f"--seed={item['seed']}",
                         "--samples=1", "--warmups=0"]
        require(tail == expected_tail, "logged case arguments")
        require(Path(argv[0]).name == "Godot_v4.8-beta2_linux.x86_64" and "--headless" in argv and
                argv[argv.index("--script")+1] == "res://harness.gd", "wrong engine command")
        require(proc["command"][proc["command"].index("--")+1:] == argv, "process/check command disagreement")
        require(proc["exit_code"] == 0 and proc["elapsed_seconds"] > 0, "failed process receipt")
        require(receipt["format"] == "openrc-statistics-latency-v1" and receipt["source"] == manifest, "receipt source")
        require(receipt["engine"]["hash"] == ENGINE and receipt["os"] == "Linux", "receipt platform/engine")
        require(receipt["variant"] == item["variant"] and receipt["flights"] == item["size"] and receipt["seed"] == item["seed"], "case mismatch")
        require(receipt["samples"] == 1 and receipt["warmups"] == 0 and not receipt["failures"], "failed or different sample contract")
        require(receipt["event_details"] == item["size"] * 10, "event payload count")
        require(receipt["first_page_size"] == min(50, item["size"]) and receipt["second_page_size"] == min(50, max(0, item["size"]-50)), "page count")
        require(receipt["active_cache_negative"] == {"cached_query_airborne_seconds": 4.125, "cached_pilot_airborne_seconds": 4.125, "live_summary_airborne_seconds": 4.25, "live_pilot_airborne_seconds": 4.25}, "lost active-state counterexample")
        identity = {key: receipt[key] for key in SIGNATURES}
        require(all(isinstance(value, str) and re.fullmatch(r"[a-f0-9]{64}", value) for value in identity.values()), "invalid signature syntax")
        identity["home_values"] = receipt["home_values"]
        if item["size"] in identities:
            require(identities[item["size"]] == identity, "cross-process semantic disagreement")
        identities[item["size"]] = identity
        require(len(receipt["rows"]) == 1, "timed row count")
        row = receipt["rows"][0]
        require(row["iteration"] == 0 and row["warmup"] is False, "row phase")
        for metric in METRICS:
            number = row[metric]
            require(type(number) in (int, float) and math.isfinite(number) and number == int(number), "invalid timing")
            if item["size"] <= 50 and metric in ("second_page_us", "through_second_total_us"):
                require(number == -1, "unexpected absent-page timing")
            else:
                require(number >= 0 and (item["size"] == 0 or number > 0), "nonpositive timing for nontrivial case")
        require(row["immediate_first_total_us"] == row["overview_us"] + row["first_expand_us"], "inconsistent first-ready endpoint")
        if item["size"] > 50:
            require(row["through_second_total_us"] == row["immediate_first_total_us"] + row["second_page_us"], "inconsistent second-ready endpoint")
        # Each actual evaluated result is emitted separately from the stock reference.
        actual = row["actual_sha256"]
        require(actual == {"overview": receipt["overview_sha256"], "first_page": receipt["first_page_sha256"],
                           "second_page": receipt["second_page_sha256"], "home": receipt["home_sha256"], "home_warm": receipt["home_sha256"]}, "actual arm differs from reference")
        require(0 < receipt["ledger_bytes"] < 64 * 1024 * 1024 and receipt["ledger_within_64_mib"] is True, "unbounded serialized fixture")
        results[(item["block"], item["size"], item["variant"])] = {"row": row, "process": proc}
    summary = {"format": "openrc-statistics-latency-summary-v1", "source": SOURCE,
               "host": host, "processes": 36, "timed_rows": 36, "checked_runs": 37,
               "scope": "Synthetic valid closed-ledger data paths, six pinned production inputs. No UI/physical frame, native-flight, worker scaling or query-only allocation claim.",
               "uncertainty": "Three paired blocks per size. Descriptive medians/ranges and A/A spreads only; no p95/p99 inference from three independent samples.",
               "cases": []}
    for size in [0, 100, 1000, 10000]:
        case = {"flights": size, "event_details": size * 10, "identities": identities[size], "metrics": {}}
        for metric in METRICS:
            paired = []
            for block in [1, 2, 3]:
                a1, b, a2 = [results[(block, size, role)]["row"][metric] for role in ["A1", "B", "A2"]]
                if a1 == b == a2 == -1:
                    continue
                baseline = (a1 + a2) / 2
                paired.append({"block": block, "a1_us": a1, "b_us": b, "a2_us": a2,
                               "a_mean_us": baseline,
                               "aa_spread_percent": 100 * abs(a1-a2) / baseline if baseline else None,
                               "candidate_reduction_percent": 100 * (baseline-b) / baseline if baseline else None})
            if not paired:
                case["metrics"][metric] = {"applicable": False}
                continue
            aa = [p["aa_spread_percent"] for p in paired if p["aa_spread_percent"] is not None]
            case["metrics"][metric] = {"applicable": True, "pairs": paired,
                "baseline_median_us": statistics.median([p[k] for p in paired for k in ["a1_us", "a2_us"]]),
                "candidate_median_us": statistics.median(p["b_us"] for p in paired),
                "aa_max_spread_percent": max(aa) if aa else None,
                "stable_5_percent_screen": bool(aa) and max(aa) <= 5,
                "candidate_reduction_range_percent": [min(p["candidate_reduction_percent"] for p in paired), max(p["candidate_reduction_percent"] for p in paired)] if all(p["candidate_reduction_percent"] is not None for p in paired) else None}
        case["process_max_rss_kib_range"] = [min(results[(b,size,r)]["process"]["max_rss_kib"] for b in [1,2,3] for r in ["A1","B","A2"]), max(results[(b,size,r)]["process"]["max_rss_kib"] for b in [1,2,3] for r in ["A1","B","A2"])]
        summary["cases"].append(case)
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    args = parser.parse_args()
    summary = reduce(args.root)
    (args.root / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print("STATISTICS_LATENCY_REDUCER_OK")


if __name__ == "__main__":
    main()
