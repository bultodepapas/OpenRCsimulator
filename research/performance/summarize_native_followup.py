"""Build per-run JSON and Markdown tables from verified native follow-up receipts.

Usage: python summarize_native_followup.py INDEX.json NEW_DIRECTORY
The JSON index has a "runs" array. Each entry has key, review (path relative to
the index), run_id, artifact_id, source_commit and comparison. Optional
baseline_commit and review_sha256 are checked when supplied. Output is
performance.json and performance.md. Only the Python standard library is used.
"""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

BLOCKS = ("1-baseline", "2-candidate", "3-candidate", "4-baseline")
PAIRS = ((BLOCKS[0], BLOCKS[1]), (BLOCKS[3], BLOCKS[2]))
ORIGINAL = "a46dc92c99e9ac8d7780548cb2d06139e6e3ce92"
ORIGINAL_RAIN = "f8c384e073ee2e862cada8188915984b6889d67b4df3fd553340f71decf9994c"
MIB = 1024 ** 2
SCOPE = (
    "Each run compares held 1920×1080 component views on one hosted Mesa software renderer. "
    "The four fresh processes ran in A/B/B/A order and exited naturally.",
    "Each block uses 30 wall intervals after one bootstrap interval. Throughput is 30 divided by their "
    "total duration. CPU and GPU columns report medians of positive viewport polls. GPU query freshness "
    "is unverified, and the CPU viewport timer can include waits.",
    "The direct process was sampled at 1 Hz across startup, static captures, benchmarking and shutdown. "
    "RSS is the largest observed sample. CPU seconds sum sampled user and system counter changes. "
    "Coverage describes that sampling window. Engine video allocation is the engine-reported total.",
    "Each paired percentage compares candidate throughput with the indicated baseline on that job. "
    "Physical GPU throughput and causation remain unqualified. Hosted run IDs, artifact IDs and comparison names "
    "come from the explicit index. Measurement values and candidate identities come from the checked receipts.",
)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def positive_id(value):
    return str(value).isdigit() and int(value) > 0


def read_run(entry, index_dir):
    key = entry["key"]
    require(isinstance(key, str) and key.strip(), "Expected a nonempty run key")
    require(isinstance(entry["comparison"], str) and entry["comparison"].strip(), f"{key}: empty comparison")
    require(positive_id(entry["run_id"]) and positive_id(entry["artifact_id"]), f"{key}: invalid hosted IDs")
    receipt_bytes = (index_dir / entry["review"]).read_bytes()
    receipt = json.loads(receipt_bytes)
    receipt_sha = sha(receipt_bytes)
    require(entry.get("review_sha256", receipt_sha) == receipt_sha, f"{key}: review SHA-256 differs")
    candidate = receipt["candidate"]
    require(re.fullmatch("[0-9a-f]{40}", candidate) and candidate == entry["source_commit"],
            f"{key}: indexed candidate differs from the verified commit")
    baseline = receipt.get("baseline")
    if baseline is None:
        # The first width-only review receipts predate the explicit baseline field.
        source = receipt["git_verified_source_hashes"]["base"]
        require(source["app/render/lens/rain_streaks.gdshader"] == ORIGINAL_RAIN,
                f"{key}: missing baseline identity for this receipt version")
        baseline = ORIGINAL
    require(re.fullmatch("[0-9a-f]{40}", baseline) and entry.get("baseline_commit", baseline) == baseline,
            f"{key}: indexed baseline differs from the verified commit")
    require(tuple(receipt["order"]) == BLOCKS and set(receipt["blocks"]) == set(BLOCKS),
            f"{key}: incomplete or unordered A/B/B/A run")
    blocks = {}
    for block in BLOCKS:
        metrics = receipt["blocks"][block]["metrics"]
        process = receipt["blocks"][block]["process"]
        require(process["natural_exit"] is True and metrics["samples_after_bootstrap"] == 30,
                f"{key}/{block}: expected natural exit and 30 wall intervals")
        require(process["coverage"] in ("complete", "partial") and process["sample_count"] >= 2,
                f"{key}/{block}: incomplete sampler record")
        for prefix, median_name in (
                ("viewport_cpu", "viewport_cpu_positive_poll_ms_median"),
                ("viewport_gpu", "viewport_gpu_poll_ms_median_freshness_unverified")):
            polls = metrics[prefix + "_positive_polls"]
            median = metrics[median_name]
            require(0 <= polls <= 30 and ((polls == 0 and median is None) or
                    (polls > 0 and median is not None and math.isfinite(median) and median > 0)),
                    f"{key}/{block}: inconsistent viewport polls")
        blocks[block] = {"metrics": metrics, "process": process,
                         "sampled_peak_rss_mib": process["sampled_peak_rss_bytes"] / MIB,
                         "engine_video_allocation_mib": metrics["engine_video_memory_bytes"] / MIB}
    pairs = []
    require(len(receipt["pairs"]) == len(PAIRS), f"{key}: expected two independent comparisons")
    for pair, (base, cand) in zip(receipt["pairs"], PAIRS):
        require((pair["baseline"], pair["candidate"]) == (base, cand), f"{key}: wrong pair order")
        fps = [blocks[name]["metrics"]["throughput_fps"] for name in (base, cand)]
        change = 100 * (fps[1] / fps[0] - 1)
        require(math.isclose(change, pair["throughput_change_percent"], abs_tol=1.e-10, rel_tol=1.e-12),
                f"{key}: pair percentage disagrees with block throughput")
        pairs.append({"baseline": base, "candidate": cand, "throughput_change_percent": change})
    return {"key": key, "comparison": entry["comparison"], "run_id": str(entry["run_id"]),
            "artifact_id": str(entry["artifact_id"]), "baseline_commit": baseline, "source_commit": candidate,
            "workload": receipt["workload"], "renderer": receipt["renderer"], "archive": receipt["archive"],
            "review": entry["review"], "review_sha256": receipt_sha, "summary_sha256": receipt["summary_sha256"],
            "git_verified_source_hashes": receipt["git_verified_source_hashes"], "blocks": blocks, "pairs": pairs}


def cell(value):
    return " ".join(str(value).splitlines()).replace("|", r"\|")


def poll(metrics, name, count):
    median = metrics[name]
    return "— (0)" if median is None else f"{median:.3f} ({metrics[count]})"


def markdown(runs):
    lines = ["# Native follow-up performance", "", *[paragraph + "\n" for paragraph in SCOPE],
             "## Within-run throughput changes", "",
             "| Key | Workload | Renderer | Comparison | 2 vs 1 | 3 vs 4 |",
             "| --- | --- | --- | --- | ---: | ---: |"]
    for run in runs:
        first, second = [pair["throughput_change_percent"] for pair in run["pairs"]]
        lines.append(f"| {cell(run['key'])} | {run['workload']} | {run['renderer']} | {cell(run['comparison'])} "
                     f"| {first:+.3f}% | {second:+.3f}% |")
    lines += ["", "## Individual blocks", "",
              "The CPU and GPU timing columns show milliseconds followed by the number of positive polls. "
              "Memory uses MiB (1,048,576 bytes).", ""]
    for run in runs:
        lines += [f"### {cell(run['key'])}", "",
                  f"Run {run['run_id']}, artifact {run['artifact_id']}. "
                  f"Baseline `{run['baseline_commit']}`, candidate `{run['source_commit']}`.", "",
                  "| Block | FPS | Wall p50 ms | Wall p95 ms | Viewport CPU ms | GPU ms (freshness unverified) "
                  "| Peak RSS MiB | Engine allocation MiB | Process CPU s | Sampler coverage (samples) |",
                  "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |"]
        for name, block in run["blocks"].items():
            m, p = block["metrics"], block["process"]
            cpu = poll(m, "viewport_cpu_positive_poll_ms_median", "viewport_cpu_positive_polls")
            gpu = poll(m, "viewport_gpu_poll_ms_median_freshness_unverified", "viewport_gpu_positive_polls")
            lines.append(f"| {name} | {m['throughput_fps']:.3f} | {m['wall_ms_p50']:.3f} | {m['wall_ms_p95']:.3f} "
                         f"| {cpu} | {gpu} | {block['sampled_peak_rss_mib']:.2f} "
                         f"| {block['engine_video_allocation_mib']:.2f} | {p['sampled_cpu_seconds']:.2f} "
                         f"| {p['coverage']} ({p['sample_count']}) |")
        lines.append("")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("index", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.output.exists():
        parser.error("Output directory already exists")
    raw = args.index.read_bytes()
    entries = json.loads(raw)["runs"]
    require(isinstance(entries, list) and len(entries) > 0, "Expected at least one indexed run")
    runs = [read_run(entry, args.index.parent) for entry in entries]
    for field in ("key", "artifact_id", "review_sha256", "summary_sha256"):
        require(len({r[field] for r in runs}) == len(runs), "Duplicate " + field + " in the run index")
    report = {"format": "openrc-native-followup-performance-v1", "index_sha256": sha(raw),
              "generator_sha256": sha(Path(__file__).read_bytes()), "scope": SCOPE, "runs": runs}
    data = json.dumps(report, indent=2, allow_nan=False) + "\n"
    tables = markdown(runs)
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "performance.json").write_text(data, encoding="utf-8")
    (args.output / "performance.md").write_text(tables, encoding="utf-8")
    print(f"Summarized {len(runs)} runs, {4 * len(runs)} blocks and {2 * len(runs)} within-run pairs")


if __name__ == "__main__":
    main()
